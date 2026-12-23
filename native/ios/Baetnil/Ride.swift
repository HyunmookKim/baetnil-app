import Foundation
import FirebaseFirestore

// ===== 같이 타기 · 예정 항해 (옛 앱 rideBox · rideInfo · rideTitle · rideLines · rideEdit · ridePush · rideStop · rideDeadline
//       · planPast · planWhen · planStart · planLate — www/index.html 21387~21430 · 35674~35905 · 안드로이드 data/Ride.kt)
// ★ 돈을 받고 사람을 태우려면 신고·등록이 있어야 한다. 그래서 금액 칸을 아예 만들지 않는다 (옛 앱 그대로).
@MainActor
enum Ride {
    nonisolated private static func nz(_ s: String?) -> String? { (s ?? "").isEmpty ? nil : s }
    static func isPlan(_ o: J?) -> Bool { (o?.o["plan"] as? Bool) == true }
    static func want(_ o: J) -> [String] { o.arr("rideWant").map { Val.str($0) }.filter { !$0.isEmpty } }
    private static func nOf(_ o: J) -> Int { let n = Int(o.n("rideN") ?? 0); return n <= 0 ? 1 : n }

    private static func day(_ s: String?) -> Date? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s ?? "")
    }
    // 마감 날짜 — 출항일에서 며칠 앞인가. 여기 한 곳에서만 센다 (옛 rideDeadline)
    static func deadline(_ date: String?, _ close: Int) -> String {
        guard let d = day(date), let x = Calendar(identifier: .gregorian).date(byAdding: .day, value: -close, to: d) else { return "" }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: x)
    }
    // ★ 모집 내용을 담는 자리를 한 곳에서만 만든다 (옛 rideInfo) — 항해일지에도 글판 글에도 같은 것이 들어간다
    static func info(_ o: J, _ b: J?) -> [String: Any] {
        let type: String = b?.s("type") ?? ""
        let bt: String = Store.BOAT_TYPES.first { $0.0 == type }?.1 ?? ""
        let trip: String = nz(o.s("rideTrip")) ?? "air"
        let cost: String = nz(o.s("rideCost")) ?? "none"
        return ["vid": o.id, "date": o.s("date") ?? "", "from": o.s("from") ?? "", "to": o.s("to") ?? "",
                "n": nOf(o), "trip": trip, "want": want(o), "cost": cost, "until": o.s("rideUntil") ?? "",
                "open": o.b("rideOn"), "boatType": bt, "port": b?.s("homeport") ?? ""]
    }
    // 옛 rideTitle
    static func title(_ o: J, _ b: J?) -> String {
        let d: String = o.s("date") ?? ""
        let md: String = d.count >= 5 ? String(d.dropFirst(5)).replacingOccurrences(of: "-", with: "/") : ""
        let whr: String = nz(o.s("from")) ?? b?.s("homeport") ?? ""
        let trip: String = Talk.rideName(Talk.RIDE_TRIP, o.s("rideTrip"))
        let seats: String = I18n.tsub("{n}자리", ["n": nOf(o)])
        let s: String = md + " " + whr + " " + trip + " · " + seats
        return s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    // 옛 rideLines
    static func lines(_ o: J) -> [String] {
        let w: String = want(o).map { Talk.rideName(Talk.RIDE_WANT, $0) }.joined(separator: " · ")
        let from: String = o.s("from") ?? "", to: String = o.s("to") ?? ""
        var out: [String] = []
        out.append(I18n.t("{d} 출항 예정입니다.").replacingOccurrences(of: "{d}", with: o.s("date") ?? ""))
        out.append(I18n.t("자리") + " — " + String(nOf(o)))
        out.append(I18n.t("항해 종류") + " — " + Talk.rideName(Talk.RIDE_TRIP, o.s("rideTrip")))
        if !from.isEmpty || !to.isEmpty {
            let a: String = from.isEmpty ? "—" : from, z: String = to.isEmpty ? "—" : to
            out.append(I18n.t("항로") + " — " + a + " → " + z)
        }
        out.append(I18n.t("모집 대상") + " — " + (w.isEmpty ? I18n.t("누구나") : w))
        out.append(I18n.t("비용") + " — " + Talk.rideName(Talk.RIDE_COST, o.s("rideCost")))
        if let u = nz(o.s("rideUntil")) { out.append(I18n.t("{d}까지 모집합니다").replacingOccurrences(of: "{d}", with: u)) }
        out.append(o.s("rideNote") ?? "")
        return out.filter { !$0.isEmpty }
    }
    // ★ 금액이 적히면 안 된다 — 무등록 유상 운송이 된다 (옛 rideEdit 의 검사)
    static let MONEY = "[0-9][0-9,.]*\\s*(원|만원|천원|만 원|천 원)"
    static func hasMoney(_ s: String) -> Bool { s.range(of: MONEY, options: .regularExpression) != nil }

    // 옛 ridePush — 글판에 올리거나 고친다. 돌려주는 것: 새 ridePost 가 붙은 기록(올렸으면) · 못 올렸으면 까닭
    static func push(_ o: J, _ b: J?) async -> (J, String) {
        let ls = lines(o)
        let blocks: [J] = [J(o: ["t": "text", "v": ls.joined(separator: "\n")])]
        let ti = title(o, b)
        do {
            if let pid = nz(o.s("ridePost")) {
                let patch: [String: Any] = ["title": ti, "blocks": blocks.map { $0.o }, "body": ls.joined(separator: "\n\n"),
                                            "ride": info(o, b), "kw": Kw.of(ti, Me.name())]
                try await Talk.edit(pid, patch)
                return (o, "")
            }
            // 옛 5.69 — cc: boatCc(), region: boatRegion()
            var post = Talk.body("ride", Store.ccFor(b?.n("lat"), b?.n("lon")), News.boatRegion(b), ti, blocks, b)
            post["ride"] = info(o, b)
            let id = try await Talk.add(post)
            return (o.with(["ridePost": id]), "")
        } catch {
            return (o, error.localizedDescription)
        }
    }
    // 옛 rideStop 의 글판 쪽 — 글은 마감 상태로 바꾼다
    static func closePost(_ o: J, _ b: J?) async {
        guard let pid = nz(o.s("ridePost")) else { return }
        var inf = info(o, b); inf["open"] = false
        try? await Talk.edit(pid, ["ride": inf])
    }
    // 옛 rideGoPost — 글을 받아 온다
    nonisolated private static func fsGet(_ id: String) async -> String? {
        guard let d = try? await Firestore.firestore().collection("community").document(id).getDocument(), d.exists, let m = d.data() else { return nil }
        var o = Talk.plain(m) as? [String: Any] ?? [:]
        if o["id"] == nil { o["id"] = d.documentID }
        return JSONText.str(o)
    }
    static func post(_ id: String) async -> J? {
        guard let s = await fsGet(id) else { return nil }
        return J(o: JSONText.obj(s))
    }

    // ── 예정 → 진짜 항해 (옛 planPast · planWhen)
    // 예정 시각이 이미 지났는가 (시각이 없으면 그 날 23:59)
    static func past(_ o: J) -> Bool {
        guard let d = day(o.s("date")) else { return false }
        let tm: String = o.s("timeOut") ?? ""
        var h = 23, m = 59
        if tm.range(of: "^\\d{1,2}:\\d{2}$", options: .regularExpression) != nil {
            let p = tm.split(separator: ":"); h = Int(p[0]) ?? 23; m = Int(p[1]) ?? 59
        }
        let at = Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: d) ?? d
        return at < Date()
    }
    static func whenText(_ o: J) -> String {
        guard let d = day(o.s("date")) else { return o.s("date") ?? "" }
        let f = DateFormatter()
        let lang = I18n.lang()
        f.locale = Locale(identifier: lang == "ja" ? "ja_JP" : lang == "en" ? "en_US" : lang == "ru" ? "ru_RU" : "ko_KR")
        f.dateStyle = .long; f.timeStyle = .none
        let s = f.string(from: d)
        let tm: String = o.s("timeOut") ?? ""
        return tm.range(of: "^\\d{2}:\\d{2}$", options: .regularExpression) != nil ? s + " " + tm : s
    }
}
