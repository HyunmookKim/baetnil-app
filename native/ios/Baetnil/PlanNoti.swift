import Foundation
import FirebaseCore
import FirebaseFirestore

// ===== 출항 예정 알림 (옛 앱 4.39 — www/index.html 35330~35470 · 안드로이드 PlanNoti.kt) =====
//
// ★ 이것은 남의 폰을 울린다. 잘못 보내면 되돌릴 수 없다. 그래서 세 겹으로 막는다 (옛 앱 그대로).
//   ① 예정을 잡은 사람이 「누구에게」를 직접 고른다. 기본은 아무도 아니다.
//   ② 언제 알릴지도 사람이 고른다.
//   ③ 받는 쪽도 설정에서 끌 수 있다 (알림 설정 「우리 배 출항 예정」).
// ★ 서버로 내보내는 문은 sync 하나다 (옛 planNotiSync).
@MainActor
enum PlanNoti {
    static let BEFORE = [0, 1, 3, 6, 12, 24, 48]     // 옛 PLAN_BEFORE — 시간. 0 = 안 함
    static let WHO_MAX = 100                         // 옛 PLAN_WHO_MAX

    struct D { let who: [String]; let before: Int; let now: String }

    // 옛 planBeforeName
    static func beforeName(_ h: Int) -> String {
        if h <= 0 { return I18n.t("안 함") }
        if h >= 24 && h % 24 == 0 { return I18n.tsub("{n}일 전", ["n": String(h / 24)]) }
        return I18n.tsub("{n}시간 전", ["n": String(h)])
    }
    // 옛 planDepartAt — 날짜나 시각이 없으면 nil. 시각이 비면 09:00
    static func departAt(_ o: J) -> Date? {
        let ds = (o.s("date") ?? "").trimmingCharacters(in: .whitespaces)
        guard ds.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { return nil }
        let tm = (o.s("timeOut") ?? "").isEmpty ? "09:00" : (o.s("timeOut") ?? "")
        guard tm.range(of: #"^\d{1,2}:\d{2}$"#, options: .regularExpression) != nil else { return nil }
        let hm = tm.split(separator: ":").compactMap { Int($0) }
        let ymd = ds.split(separator: "-").compactMap { Int($0) }
        guard hm.count == 2, ymd.count == 3 else { return nil }
        var c = DateComponents()
        c.year = ymd[0]; c.month = ymd[1]; c.day = ymd[2]; c.hour = hm[0]; c.minute = hm[1]; c.second = 0
        return Calendar.current.date(from: c)
    }
    // 옛 planNotiGet
    static func get(_ o: J?) -> D {
        let d = o?.o["pnoti"] as? [String: Any] ?? [:]
        let who = (d["who"] as? [Any] ?? []).map { Val.str($0) }
        let before = (d["before"] as? NSNumber)?.intValue ?? Int(Val.str(d["before"])) ?? 0
        return D(who: who, before: before, now: Val.str(d["now"]))
    }
    // 옛 planNotiSet — 창이 들고 있는 사본에 넣는다 (저장은 부른 쪽이 한다)
    static func with(_ o: J, who: [String]? = nil, before: Int? = nil, now: String? = nil) -> J {
        let d = get(o)
        return o.with(["pnoti": ["who": who ?? d.who, "before": before ?? d.before, "now": now ?? d.now] as [String: Any]])
    }
    static func nowIso() -> String { Track.iso(Int64(Date().timeIntervalSince1970 * 1000)) }
    // 옛 planFireAt — 못 보낼 때는 '' (조용히 거짓말하지 않는다)
    static func fireAt(_ o: J) -> String {
        let d = get(o)
        guard d.before > 0, let at0 = departAt(o) else { return "" }
        let at = at0.addingTimeInterval(-Double(d.before) * 3600)
        if at <= Date() { return "" }                 // 이미 지난 때는 안 건다
        return Track.iso(Int64(at.timeIntervalSince1970 * 1000))
    }
    static func id(_ boatId: String, _ vid: String) -> String { boatId + "_" + vid }

    nonisolated private static func fsSave(_ id: String, _ txt: String) async throws {
        try await Firestore.firestore().collection("planNoti").document(id).setData(JSONText.obj(txt), merge: true)
    }
    nonisolated private static func fsDrop(_ id: String) async {
        try? await Firestore.firestore().collection("planNoti").document(id).delete()
    }
    // 옛 window.__plannoti.drop
    static func drop(_ id: String) async {
        guard FirebaseApp.app() != nil, Login.user != nil, !id.isEmpty else { return }
        await fsDrop(id)
    }
    // ★ 서버로 내보내는 단 하나의 문 (옛 planNotiSync). "" 이면 됐다, 아니면 까닭
    static func sync(_ b: J?, _ o: J) async -> String {
        let uid = Me.uid()
        guard let b, !uid.isEmpty, !b.id.isEmpty, !o.id.isEmpty else { return "login" }
        guard FirebaseApp.app() != nil else { return "net" }
        let key = Self.id(b.id, o.id)
        let d = get(o)
        // 나 자신은 뺀다 — 내가 잡은 예정이 내 폰을 울릴 까닭이 없다
        let who = Array(d.who.filter { !$0.isEmpty && $0 != uid }.prefix(WHO_MAX))
        let fire = fireAt(o)
        if who.isEmpty || (d.now.isEmpty && fire.isEmpty) { await drop(key); return "" }
        let body: [String: Any] = ["id": key, "boatId": b.id, "vid": o.id, "by": uid, "who": who,
            "boatName": b.s("name") ?? "",
            "what": (o.s("title") ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            "date": o.s("date") ?? "", "timeOut": o.s("timeOut") ?? "",
            "now": d.now, "fireAt": fire, "ts": nowIso()]
        if Login.user == nil { return "login" }
        do { try await fsSave(key, JSONText.str(body)); return "" } catch { return error.localizedDescription }
    }
    // 옛 planWhyText
    static func whyText(_ w: String) -> String {
        switch w {
        case "login": return I18n.t("로그인하셔야 알림을 보낼 수 있습니다.")
        case "net": return I18n.t("인터넷에 연결되어 있지 않습니다")
        default: return w
        }
    }

    // ── 같이 타기 신청자 (옛 planNotiRide) — 모집 글(ridePost)에 댓글 단 사람
    static func ride(_ o: J) async -> [String] {
        guard let pid = o.s("ridePost"), !pid.isEmpty else { return [] }
        guard let arr = try? await Cmt.list("community", pid) else { return [] }
        let me = Me.uid()
        var out: [String] = []
        for c in arr { let u = c.s("by") ?? ""; if !u.isEmpty && u != me && !out.contains(u) { out.append(u) } }
        return out
    }

    // ── 자주 쓰는 묶음 (옛 crewSetList · crewSetSave · crewSetDel) — 배 문서에 둔다
    //    ★ 여기에는 uid 가 들어 있다. 공개 자료로 절대 내보내지 않는다 (BOAT_FIELDS 에 없다 — 옛 앱과 같다)
    struct CSet: Identifiable { let id: String; let name: String; let who: [String] }
    static func sets(_ b: J?) -> [CSet] {
        (b?.arr("crewSets") ?? []).compactMap { $0 as? [String: Any] }.filter { !Val.str($0["id"]).isEmpty }
            .map { x in CSet(id: Val.str(x["id"]), name: Val.str(x["name"]), who: (x["who"] as? [Any] ?? []).map { Val.str($0) }) }
    }
    private static func setsJson(_ l: [CSet]) -> [Any] { l.map { ["id": $0.id, "name": $0.name, "who": $0.who] as [String: Any] } }
    static func setSave(_ b: J, _ name: String, _ who: [String]) -> J? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines); if n.isEmpty { return nil }
        let w = Array(who.filter { !$0.isEmpty }.prefix(WHO_MAX))
        var l = sets(b)
        if let i = l.firstIndex(where: { $0.name.trimmingCharacters(in: .whitespaces) == n }) { l[i] = CSet(id: l[i].id, name: l[i].name, who: w) }
        else { l.append(CSet(id: Store.newId(), name: n, who: w)) }
        return b.with(["crewSets": setsJson(l)])
    }
    static func setDel(_ b: J, _ id: String) -> J? {
        let l = sets(b); if !l.contains(where: { $0.id == id }) { return nil }
        return b.with(["crewSets": setsJson(l.filter { $0.id != id })])
    }

    // ── 탄 사람 (옛 voyCrewIds · voySkipper · boatCrewList)
    static func crewIds(_ o: J?) -> [String] { (o?.arr("crewIds") ?? []).map { Val.str($0) } }
    struct Who: Identifiable { let uid: String; let name: String; var id: String { uid } }
    static func crewList(_ b: J?) -> [Who] {
        let nm = b?.o["memberNames"] as? [String: Any] ?? [:]
        let mem = b?.o["members"] as? [String: Any] ?? [:]
        return mem.keys.map { u in Who(uid: u, name: Val.str(nm[u]).isEmpty ? I18n.t("이름 미등록") : Val.str(nm[u])) }
            .sorted { $0.name.compare($1.name, locale: Locale(identifier: "ko")) == .orderedAscending }
    }
    static func skipper(_ o: J?, _ b: J?) -> String {
        if let s = o?.s("skipper"), !s.isEmpty { return s }
        let mem = b?.o["members"] as? [String: Any] ?? [:]
        return mem.first { Crew.rankOf(b, Val.str($0.value))?.b("owner") == true }?.key ?? ""
    }
    // 옛 planWhoName
    static func whoName(_ b: J?, _ uid: String) -> String {
        let v = Val.str((b?.o["memberNames"] as? [String: Any])?[uid])
        return v.isEmpty ? I18n.t("이름 미등록") : v
    }
}
