import SwiftUI

/*
 * ===== 항해일지 목록 머리 (옛 renderVoyage · voyPerRow · voyStats · voyPer · voyPerRange · voyPerSet · voyPerMove · voyPerNext ·
 *       voyPerPick · voyPerTitle · voyHit · voyFilterUI · voyKey · voyNewFirst · voySoonFirst · kwNorm 그대로)
 *
 * ★★ 5.42 · 5.43 — 항해 · 거리 · 엔진 시간을 보는 기간을 사람이 고른다: 「1일 · 1개월 · 1년 · 전체 · 직접 입력」.
 *   처음은 올해(1년). 고른 칩은 기기에 기억하고(bt_voyper), 넘긴 자리는 다시 켜면 오늘로 돌아온다(Apple 건강과 같음).
 * ★ 예정 항해는 아직 안 나간 것이다. 항해 수에 넣으면 거짓말이 된다.
 * ★ 예정은 날짜가 가까운 것이 위로 온다 (지난 항해는 최근 것이 위).
 */
@MainActor final class VoyPer: ObservableObject {
    static let shared = VoyPer()
    struct P: Equatable { var k: String; var a = ""; var b = "" }
    struct R: Equatable { let a: String; let b: String }
    nonisolated private static let KEY = "bt_voyper"
    @Published var per: P = VoyPer.load()
    @Published var at = ""      // 옛 voyAt — 1일 · 1개월 · 1년에서 넘겨 본 자리. 비면 오늘
    @Published var q = ""       // 옛 voyQ

    nonisolated private static func okD(_ d: String?) -> Bool { Logic.isDay(d) }
    // 옛 voyPer
    nonisolated private static func load() -> P {
        guard let s = UserDefaults.standard.string(forKey: KEY), let d = s.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let k = o["k"] as? String else { return P(k: "y") }
        if ["d", "m", "y", "all"].contains(k) { return P(k: k) }
        if k == "c", let a = o["a"] as? String, let b = o["b"] as? String, okD(a), okD(b) { return P(k: "c", a: a, b: b) }
        if ["y1", "y3", "y5"].contains(k) { return P(k: "y") }      // 5.42 에 기억된 것 — 1년(올해)으로
        return P(k: "y")
    }
    private func save(_ p: P) {
        var o: [String: Any] = ["k": p.k]
        if p.k == "c" { o["a"] = p.a; o["b"] = p.b }
        if let d = try? JSONSerialization.data(withJSONObject: o), let s = String(data: d, encoding: .utf8) { UserDefaults.standard.set(s, forKey: VoyPer.KEY) }
        per = p
    }
    private static let fmt: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; f.calendar = Calendar(identifier: .gregorian); return f }()
    static func day(_ s: String) -> Date? { fmt.date(from: s) }
    static func str(_ d: Date) -> String { fmt.string(from: d) }
    private var anchor: Date { VoyPer.okD(at) ? (VoyPer.day(at) ?? Date()) : Date() }
    // 고른 기간의 처음 · 끝 ('YYYY-MM-DD', 양 끝 포함). 전체면 nil
    func range(_ p: P) -> R? {
        let cal = Calendar(identifier: .gregorian)
        let d = anchor
        switch p.k {
        case "d": return R(a: VoyPer.str(d), b: VoyPer.str(d))
        case "m":
            let s = cal.date(from: cal.dateComponents([.year, .month], from: d)) ?? d
            let e = cal.date(byAdding: DateComponents(month: 1, day: -1), to: s) ?? s
            return R(a: VoyPer.str(s), b: VoyPer.str(e))
        case "y":
            let y = cal.component(.year, from: d)
            return R(a: String(format: "%04d-01-01", y), b: String(format: "%04d-12-31", y))
        case "c": return p.a <= p.b ? R(a: p.a, b: p.b) : R(a: p.b, b: p.a)
        default: return nil
        }
    }
    // 칩을 누르면 오늘이 든 기간부터 (Apple 건강과 같음)
    func set(_ k: String) { at = ""; save(P(k: k)) }
    func setC(_ a: String, _ b: String) { save(P(k: "c", a: a, b: b)) }
    // 오늘이 든 기간보다 뒤로는 안 간다(앞날의 항해는 아직 없다)
    func next(_ p: P) -> Bool { guard let r = range(p) else { return false }; return r.b < today() }
    func move(_ p: P, _ n: Int) {
        guard ["d", "m", "y"].contains(p.k) else { return }
        if n > 0 && !next(p) { return }
        let cal = Calendar(identifier: .gregorian)
        let x: Date
        if p.k == "d" { x = cal.date(byAdding: .day, value: n, to: anchor) ?? anchor }
        else if p.k == "m" { let s = cal.date(from: cal.dateComponents([.year, .month], from: anchor)) ?? anchor; x = cal.date(byAdding: .month, value: n, to: s) ?? s }
        else { let y = cal.component(.year, from: anchor) + n; x = cal.date(from: DateComponents(year: y, month: 1, day: 1)) ?? anchor }
        let s = VoyPer.str(x)
        at = s > today() ? today() : s
    }
    // 옛 voyPerTitle — 달은 달력 머리 줄과 같은 글, 날은 각 언어의 날짜 글
    func title(_ p: P, _ r: R) -> String {
        let cal = Calendar(identifier: .gregorian)
        let d = VoyPer.day(r.a) ?? Date()
        if p.k == "m" { return Cal.title(cal.component(.year, from: d), cal.component(.month, from: d)) }
        if p.k == "y" { return I18n.tsub("{y}년", ["y": cal.component(.year, from: d)]) }
        if p.k == "d" {
            let ids = ["ja": "ja_JP", "en": "en_US", "ru": "ru_RU"]
            let f = DateFormatter(); f.locale = Locale(identifier: ids[I18n.lang()] ?? "ko_KR"); f.dateStyle = .long; f.timeStyle = .none
            return f.string(from: d)
        }
        let a = r.a.replacingOccurrences(of: "-", with: "."), b = r.b.replacingOccurrences(of: "-", with: ".")
        return r.a == r.b ? a : a + " – " + b
    }
    struct St { let cnt: Int; let nm: Double; let eh: Double }
    private static func lead(_ s: String?) -> Double {
        let v = (s ?? "").trimmingCharacters(in: .whitespaces)
        guard let m = v.range(of: "^-?\\d*\\.?\\d+", options: .regularExpression) else { return 0 }
        return Double(v[m]) ?? 0
    }
    // 옛 voyStats — 예정은 빼고, 고른 기간 안의 것만
    func stats(_ vs: [J], _ p: P) -> St {
        let r = range(p)
        let arr = vs.filter { v in
            if Ride.isPlan(v) { return false }
            guard let r else { return true }
            let d = String((v.s("date") ?? "").prefix(10))
            return d >= r.a && d <= r.b
        }
        let nm = arr.reduce(0.0) { $0 + Oth.voyNmNum($1) }
        let eh = arr.reduce(0.0) { $0 + VoyPer.lead($1.s("engineH")) }
        return St(cnt: arr.count, nm: nm, eh: eh)
    }
    // 옛 kwNorm · voyHit — 제목 · 출발 · 도착 · 메모에서, 날짜는 그대로
    nonisolated static func kwNorm(_ s: String?) -> String {
        let pat = "[^0-9a-z가-힣ㄱ-ㅎㅏ-ㅣ\\x{3040}-\\x{30ff}\\x{4e00}-\\x{9fff}\\x{0400}-\\x{04ff}]+"
        return (s ?? "").lowercased().replacingOccurrences(of: pat, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    nonisolated static func hit(_ v: J, _ q: String) -> Bool {
        if kwNorm(q).isEmpty { return true }
        let raw = q.trimmingCharacters(in: .whitespaces).lowercased()
        let date = v.s("date") ?? ""
        let hay = kwNorm([v.s("title"), v.s("from"), v.s("to"), v.s("note")].map { $0 ?? "" }.joined(separator: " "))
        return raw.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).allSatisfy { w in
            hay.contains(kwNorm(String(w))) || date.contains(String(w))
        }
    }
    // 옛 voyKey — 날짜 + 출항 시각 + 만든 차례 (시각이 없으면 00:00)
    nonisolated static func key(_ v: J) -> String {
        let hm = v.s("timeOut") ?? ""
        let tm = hm.range(of: "^\\d{1,2}:\\d{2}$", options: .regularExpression) != nil ? String(("0" + hm).suffix(5)) : "00:00"
        return (v.s("date") ?? "") + " " + tm + " " + v.id
    }
}

// 옛 fmtNum — 소수 한 자리, 러시아어는 1 234,5
private func voyNum(_ n: Double) -> String {
    let f = NumberFormatter(); f.numberStyle = .decimal; f.maximumFractionDigits = 1
    f.locale = Locale(identifier: I18n.lang() == "ru" ? "ru_RU" : "ko_KR")
    return f.string(from: NSNumber(value: (n * 10).rounded() / 10)) ?? ""
}

// 옛 voyPerRow + .statrow + .qbox
struct VoyHead: View {
    let all: [J]
    @ObservedObject private var vp = VoyPer.shared
    @State private var pick = false
    var body: some View {
        let r = vp.range(vp.per)
        let st = vp.stats(all, vp.per)
        VStack(alignment: .leading, spacing: 10) {
            seg
            if let r { nav(r) }
            // 옛 renderVoyage head — .statrow (항해 · 거리 NM · 엔진 h)
            OldStatRow(cells: [OldStatCell(big: String(st.cnt), label: I18n.t("항해")), OldStatCell(big: voyNum(st.nm), label: I18n.t("거리 NM")),
                               OldStatCell(big: voyNum(st.eh), label: I18n.t("엔진 h"))])
            // 옛 renderVoyage qbox — 돋보기 찾기 칸
            SearchBox(ph: I18n.t("제목 · 날짜 · 항로로 찾기"), q: $vp.q).padding(.top, 2)
        }
        .padding(.vertical, 6)
        .sheet(isPresented: $pick) { VoyPerPick(r: r) { a, b in pick = false; if let a, let b { vp.setC(a, b) } } }
    }
    private var seg: some View {
        let opts: [(String, String)] = [("d", "1일"), ("m", "1개월"), ("y", "1년"), ("all", "전체"), ("c", "직접 입력")]
        return OldSeg(opts: opts, sel: vp.per.k) { k in if k == "c" { pick = true } else { vp.set(k) } }      // 옛 .seg.perseg
    }
    @ViewBuilder private func nav(_ r: VoyPer.R) -> some View {
        let title = vp.title(vp.per, r)
        // 직접 입력은 넘기지 않는다 — 고른 기간만 보여 주고, 누르면 다시 고친다
        // 옛 .calhead.pernav — ‹ 제목 › (.calnav 26px var(--tx) · 누름 자리 44×44 · 못 누를 때 .25, .calym 17px 800 var(--th)) · 안쪽 8 10 0 · 사이 6
        let look = Store.shared.theme
        if vp.per.k == "c" {
            Button { pick = true } label: { Text(title).font(.bt(size: 17, weight: .heavy)).foregroundStyle(OldColor.of(0xF1F7FC, look)).padding(.vertical, 8) }
                .buttonStyle(.plain).padding(.horizontal, 10).padding(.top, 8)
        } else {
            let on = vp.next(vp.per)
            HStack(spacing: 6) {
                Button { vp.move(vp.per, -1) } label: { Text("‹").font(.bt(size: 26)).foregroundStyle(OldColor.of(0xD6E2EC, look)).frame(minWidth: 44, minHeight: 44) }.buttonStyle(.plain)
                Text(title).font(.bt(size: 17, weight: .heavy)).foregroundStyle(OldColor.of(0xF1F7FC, look)).lineLimit(1)
                Button { vp.move(vp.per, 1) } label: { Text("›").font(.bt(size: 26)).foregroundStyle(OldColor.of(0xD6E2EC, look)).frame(minWidth: 44, minHeight: 44) }
                    .buttonStyle(.plain).opacity(on ? 1 : 0.25).disabled(!on)
                Spacer()
            }.padding(.horizontal, 10).padding(.top, 8)
        }
    }

}

// 옛 voyPerPick — 시작일 · 종료일 (눌러서 고른다)
struct VoyPerPick: View {
    let r: VoyPer.R?
    let done: (String?, String?) -> Void
    @State private var a = Date()
    @State private var b = Date()
    var body: some View {
        NavigationStack {
            // 옛 #formBody — #formSub · .frow(칸 이름 위 · 어두운 칸)
            ScrollView { VStack(alignment: .leading, spacing: 0) {
                FDate(label: "시작일", d: $a)
                FDate(label: "종료일", d: $b)
            }.padding(.horizontal, 36).padding(.vertical, 12) }   // 옛 .formBox 안 20 + #formBody 안 16
            .navigationTitle(I18n.t("직접 입력")).navigationBarTitleDisplayMode(.inline)
            // 옛 voyPerPick openForm — 맨 아래 [취소] [적용]
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FormFoot(okText: "적용", onOk: { done(VoyPer.str(a), VoyPer.str(b)) }, onCancel: { done(nil, nil) })
            }
        }
        .onAppear {
            if let r, let x = VoyPer.day(r.a), let y = VoyPer.day(r.b) { a = x; b = y }
        }
    }
}

// 옛 .vsec — 「예정된 항해」 · 「지난 항해」
struct VoySec: View {
    let s: String
    var body: some View {
        // 옛 .vsec{padding 14 20 4 · var(--tm) · 12.5px · .02em}
        Text(I18n.t(s)).font(.bt(size: 12.5)).kerning(0.02 * 12.5).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme))
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 4)
    }
}

// 옛 renderVoyage — 기간 · 항해 수 · 거리 · 엔진 시간 · 찾기 칸 · 「예정된 항해」 묶음을 단 항해일지 목록
struct VoyRecScreen: View {
    @ObservedObject private var vp = VoyPer.shared
    var body: some View {
        let q = vp.q
        RecScreen(k: Kinds.voyage, header: { all in AnyView(VoyHead(all: all)) }, hit: { VoyPer.hit($0, q) }, plans: { Ride.isPlan($0) },
                  noHit: q.trimmingCharacters(in: .whitespaces).isEmpty ? "" : "찾은 항해가 없습니다.")
    }
}
