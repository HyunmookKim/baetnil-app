import Foundation
import SwiftUI
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore

// ★ 남의 배 · 배 둘러보기 · 배 페이지 · 신고 · 숨기기 · 차단 · 참여 신청 — 옛 앱 index.html
//   21100~21420(신고·차단) · 21625(목록 5분) · 23200~23910(둘러보기·배 페이지) · 25158(joinBoat) 그대로.
//   안드로이드 Others.kt · OthersUi.kt 와 같다.
//   ★ 남이 쓴 글을 기계로 옮기는 단추(trBar · trIn)는 아직 없다 — 쓴 말 그대로 보인다.
//   ★ 기록마다의 댓글 · 추천(bpSocial)은 커뮤니티 댓글과 같이 붙인다.

// ── 개인 칸 (옛 앱 pKey · pGet · pSet · pMigrate) — 로그인했으면 '<칸>_<uid>', 아니면 접미사 없는 칸
@MainActor
enum PStore {
    private static let ud = UserDefaults.standard
    private static var uid: String? { FirebaseApp.app() != nil ? Auth.auth().currentUser?.uid : nil }
    static func pKey(_ k: String) -> String { uid.map { k + "_" + $0 } ?? k }
    // 옛 앱 pMigrate — 기기 칸을 이 계정으로 옮기고 기기 칸은 반드시 지운다
    private static func migrate(_ k: String) {
        guard let u = uid, let old = ud.string(forKey: k) else { return }
        if ud.string(forKey: k + "_" + u) == nil { ud.set(old, forKey: k + "_" + u) }
        ud.removeObject(forKey: k)
    }
    static func get(_ k: String) -> String? { migrate(k); return ud.string(forKey: pKey(k)) }
    static func set(_ k: String, _ v: String) { migrate(k); ud.set(v, forKey: pKey(k)) }
}

// ── 숨긴 배 · 차단한 사람 (이 기기에만)
@MainActor
final class Hide: ObservableObject {
    static let shared = Hide()
    @Published private(set) var ver = 0
    private static func strs(_ k: String) -> [String] {
        guard let s = PStore.get(k), let a = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [Any] else { return [] }
        return a.map { Val.str($0) }
    }
    private static func put(_ k: String, _ l: [String]) {
        let s = (try? JSONSerialization.data(withJSONObject: l)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        PStore.set(k, s); shared.ver += 1
    }
    // 배 (옛 앱 hiddenBoats · hideBoat · unhideBoat · filterHidden)
    static func hiddenBoats() -> [String] { strs("bt_hidden") }
    static func isHidden(_ id: String) -> Bool { hiddenBoats().contains(id) }
    static func hideBoat(_ id: String) { var l = hiddenBoats(); if !l.contains(id) { l.append(id) }; put("bt_hidden", l) }
    static func unhideBoat(_ id: String) { put("bt_hidden", hiddenBoats().filter { $0 != id }) }
    static func filterHidden(_ list: [J]) -> [J] { let h = hiddenBoats(); return list.filter { !h.contains($0.id) } }
    // 사람 (옛 앱 hiddenPeople · mutePerson · unmutePerson · isMuted · filterMuted)
    static func hiddenPeople() -> [String] { strs("bt_hideby") }
    static func isMuted(_ uid: String?) -> Bool { guard let uid, !uid.isEmpty else { return false }; return hiddenPeople().contains(uid) }
    static func mutePerson(_ uid: String) { var l = hiddenPeople(); if !uid.isEmpty && !l.contains(uid) { l.append(uid) }; put("bt_hideby", l) }
    static func unmutePerson(_ uid: String) { put("bt_hideby", hiddenPeople().filter { $0 != uid }) }
    static func filterMuted(_ list: [J]) -> [J] {
        let h = hiddenPeople(); if h.isEmpty { return list }
        return list.filter { !h.contains(Val.str($0.o["by"])) }
    }
    // 이름은 마지막에 본 것을 기억해 둔다 (옛 앱 mutedName · mutedNameKeep)
    static func mutedName(_ uid: String) -> String {
        guard let s = PStore.get("bt_hidenm"), let m = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any] else { return "" }
        return Val.str(m[uid])
    }
    static func mutedNameKeep(_ uid: String, _ name: String) {
        if uid.isEmpty || name.isEmpty { return }
        var m: [String: Any] = [:]
        if let s = PStore.get("bt_hidenm"), let o = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any] { m = o }
        m[uid] = String(name.prefix(40))
        PStore.set("bt_hidenm", JSONText.str(m))
    }
    // 옛 앱 mutePersonUI
    static func mutePersonUI(_ uid: String?, _ name: String?, after: @escaping () -> Void = {}) {
        guard let uid, !uid.isEmpty else { Say.tell(I18n.t("누가 올렸는지 알 수 없습니다")); return }
        if uid == (Login.user?.uid ?? "") { Say.tell(I18n.t("내 글은 숨길 수 없습니다")); return }
        Task { @MainActor in
            let nm = (name ?? "").isEmpty ? I18n.t("이 사람") : name!
            let ok = await Say.ask(I18n.tsub("{name} 님의 글과 댓글을 이 기기에서 숨길까요?", ["name": nm])
                + "\n\n" + I18n.t("언제든 해제할 수 있습니다. 메뉴 › 설정 › 차단한 사람"), ok: I18n.t("차단하기"))
            if !ok { return }
            mutedNameKeep(uid, name ?? "")
            mutePerson(uid)
            Say.tell(I18n.t("이제 이 사람의 글이 표시되지 않습니다."), kind: "good")
            after()
        }
    }
}

// ── 신고 (옛 앱 REPORT_REASONS · reportBody · window.__report.send)
@MainActor
enum Report {
    struct Reason { let v: String; let name: String; let sub: String }
    static let REASONS: [Reason] = [
        Reason(v: "spam", name: "광고·도배", sub: "같은 내용을 반복해서 올림"),
        Reason(v: "abuse", name: "욕설·비방", sub: "타인 비방·괴롭힘"),
        Reason(v: "adult", name: "선정적인 내용", sub: "보기 불편한 사진이나 글"),
        Reason(v: "fake", name: "거짓 정보", sub: "사실과 다른 영업 정보"),
        // ★ 5.18 — 배가 범죄에 쓰일 수 있다. 그 신고를 따로 받는다.
        Reason(v: "illegal", name: "불법·범죄", sub: "밀수·불법 조업처럼 법에 어긋나는 일"),
        Reason(v: "etc", name: "기타 사유", sub: "아래에 입력해 주세요")]
    static func body(_ kind: String, _ target: String, _ reason: String, _ note: String) -> [String: Any]? {
        guard let me = Login.user else { return nil }
        if target.isEmpty || !REASONS.contains(where: { $0.v == reason }) { return nil }
        return ["id": Store.newId(), "kind": kind.isEmpty ? "boat" : kind, "target": target, "reason": reason, "note": note,
                "by": me.uid, "byName": me.displayName ?? "", "ts": ISO8601DateFormatter.ms.string(from: Date()), "status": "new"]
    }
    nonisolated private static func fsSend(_ id: String, _ txt: String) async throws {
        try await Firestore.firestore().collection("reports").document(id).setData(JSONText.obj(txt))
    }
    static func send(_ b: [String: Any]) async throws { try await fsSend(Val.str(b["id"]), JSONText.str(b)) }
}

// ── 참여 신청 (옛 앱 window.__invites.request)
@MainActor
enum Invite {
    nonisolated private static func fsPut(_ id: String, _ txt: String) async throws {
        try await Firestore.firestore().collection("invites").document(id).setData(JSONText.obj(txt))
    }
    static func request(_ boatId: String, _ msg: String) async throws {
        guard let me = Login.user else { return }
        let id = "iv" + String(Int64(Date().timeIntervalSince1970 * 1000), radix: 36) + String(UUID().uuidString.lowercased().filter { $0.isLetter || $0.isNumber }.prefix(4))
        // ★ 이메일은 안 보낸다. 선주는 계정 번호와 한마디를 보고 판단한다.
        let doc: [String: Any] = ["id": id, "boatId": boatId, "uid": me.uid, "name": me.displayName ?? "", "msg": String(msg.prefix(500)),
                                  "status": "pending", "ts": ISO8601DateFormatter.ms.string(from: Date())]
        try await fsPut(id, JSONText.str(doc))
    }
}

// ── 둘러보기 목록 — 전체와 영업을 따로 5분 기억한다 (옛 앱 listFresh · listSet · LIST_TTL · 'explore:0' · 'explore:1')
@MainActor
final class Explore: ObservableObject {
    static let shared = Explore()
    static let TTL: TimeInterval = 300
    // 옛 앱 exploreBiz — 남의 배 네 갈래와 배 둘러보기가 같은 「전체 / 영업」 을 쓴다
    @Published var biz = false
    @Published private(set) var rows: [Bool: [J]] = [:]
    @Published private(set) var err: [Bool: String] = [:]
    @Published private(set) var loading: Set<Bool> = []
    private var at: [Bool: Date] = [:]
    private var bustSeen = 0
    func fresh(_ biz: Bool) -> Bool {
        // 내 배 공개 사본을 고쳤으면 버린다 (옛 앱 bust('explore:0') · bust('explore:1'))
        if bustSeen != Pub.bust { at = [:]; bustSeen = Pub.bust }
        guard let a = at[biz] else { return false }
        return Date().timeIntervalSince(a) < Explore.TTL
    }
    func load(_ biz: Bool) async {
        if fresh(biz) || loading.contains(biz) { return }
        loading.insert(biz); err[biz] = nil
        do { let l = try await Pub.list(biz); rows[biz] = l.map { J(o: $0) }; at[biz] = Date() }
        catch { err[biz] = I18n.tsub("불러오지 못했습니다: {why}", ["why": error.localizedDescription]) }
        loading.remove(biz)
    }
    // 옛 앱 listRowsSeen — 'explore' 는 차단한 사람을 거르는 목록이다
    func seen(_ biz: Bool) -> [J] { Hide.filterMuted(rows[biz] ?? []) }
    // 운영자가 감춘 배는 뺀다 (운영자 화면은 9번에서)
    static func visible(_ l: [J]) -> [J] { l.filter { !Pub.truthy($0.o["adminHidden"]) } }
}

// ── 남의 배 셈 (옛 앱 pubVoyName · voyNm · rvUsedName · rvStarText · wxText · BOAT_SPEC · CI_KINDS …)
@MainActor
enum Oth {
    static let SUBS: [(String, String)] = [("voyage", "항해일지"), ("maint", "정비수첩"), ("review", "제품리뷰"), ("boatrv", "배 리뷰")]
    static let RV_USED: [(String, String)] = [("new", "설치한 지 얼마 안 됨"), ("y1", "1년 미만"), ("y3", "1~3년"), ("y3up", "3년 이상")]
    static func rvUsedName(_ k: String) -> String { RV_USED.first { $0.0 == k }.map { I18n.t($0.1) } ?? "" }
    static func rvStarText(_ n: Any?) -> String {
        let v = max(0, min(5, Int(((Pub.num(n) ?? 0)).rounded())))
        return String(repeating: "★", count: v) + String(repeating: "☆", count: 5 - v)
    }
    static func pubVoyName(_ v: J) -> String {
        let t = (v.s("title") ?? "").trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { return t }
        let f = v.s("from") ?? "", to = v.s("to") ?? ""
        if !f.isEmpty || !to.isEmpty { return (f.isEmpty ? "—" : f) + " → " + (to.isEmpty ? "—" : to) }
        return ""
    }
    private static func hav(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
        let R = 6371.0, r = Double.pi / 180
        let dLat = (c - a) * r, dLon = (d - b) * r
        let q = pow(sin(dLat / 2), 2) + cos(a * r) * cos(c * r) * pow(sin(dLon / 2), 2)
        return 2 * R * asin(sqrt(q))
    }
    private static func ll(_ p: Any?) -> (Double, Double)? {
        guard let o = p as? [String: Any] else { return nil }
        if let la = o["la"] as? NSNumber, let lo = o["lo"] as? NSNumber { return (la.doubleValue, lo.doubleValue) }
        if let la = o["lat"] as? NSNumber, let lo = o["lon"] as? NSNumber { return (la.doubleValue, lo.doubleValue) }
        return nil
    }
    private static func km(_ a: [(Double, Double)?]) -> Double {
        if a.count < 2 { return 0 }
        var k = 0.0
        for i in 1..<a.count { if let p = a[i - 1], let q = a[i] { k += hav(p.0, p.1, q.0, q.1) } }
        return k
    }
    // 옛 앱 voyNm → voyNmNum — 적은 거리 → 항적 → 찍은 자리 차례
    // 옛 앱 voyNm — 적은 거리 → 항적 → 찍은 자리 차례. from: typed · track · marks, pts: 쓴 점 수
    struct Nm { let nm: Double; let from: String; let pts: Int }
    static func voyNm(_ v: J) -> Nm? {
        let typed = (v.s("nm") ?? "").trimmingCharacters(in: .whitespaces)
        if !typed.isEmpty, let n = Double(typed.prefix { "0123456789.-".contains($0) }), n.isFinite, n > 0 { return Nm(nm: n, from: "typed", pts: 0) }
        let trk = v.arr("trk")
        if trk.count >= 2 { let k = km(trk.map { ll($0) }); if k > 0 { return Nm(nm: k / 1.852, from: "track", pts: trk.count) } }
        var marks: [(Double, Double)?] = []
        if let p = ll(v.o["posOut"]) { marks.append(p) }
        let logs = v.arr("logs").compactMap { $0 as? [String: Any] }.sorted { Val.str($0["time"]) < Val.str($1["time"]) }
        for g in logs { if let p = ll(g["pos"]) { marks.append(p) } }
        if let p = ll(v.o["posIn"]) { marks.append(p) }
        if marks.count >= 2 { let k = km(marks); if k > 0 { return Nm(nm: k / 1.852, from: "marks", pts: marks.count) } }
        return nil
    }
    static func voyNmNum(_ v: J) -> Double { voyNm(v)?.nm ?? 0 }
    // ★ 5.46 — 러시아어 화면은 키릴 기호와 소수 쉼표 (옛 앱 uSym · decL · nU)
    static let UNIT_RU = ["kt": "уз", "m": "м", "cm": "см", "mm": "мм", "km": "км", "h": "ч", "ft": "фт", "L": "л", "L/h": "л/ч"]
    static func uSym(_ u: String) -> String { I18n.lang() == "ru" ? (UNIT_RU[u] ?? u) : u }
    static func decL(_ v: String) -> String { I18n.lang() == "ru" ? v.replacingOccurrences(of: ".", with: ",") : v }
    static func nU(_ v: String, _ u: String) -> String {
        let w = (u == "L" || u == "L/h" || I18n.lang() == "ru" || I18n.lang() == "en") ? "\u{00a0}" : ""
        return decL(v) + w + uSym(u)
    }
    private static func numS(_ v: Any?) -> String {
        if let n = v as? NSNumber { let d = n.doubleValue; return d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(d) }
        return Val.str(v)
    }
    // 옛 앱 wxText — 남의 배는 옛 기록이 글자로 오거나 한 겹 더 싸여 온다
    static func wxText(_ w: Any?) -> String {
        guard Pub.truthy(w), let w else { return "" }
        if let s = w as? String { return I18n.t(s) }
        guard let o = w as? [String: Any] else { return "" }
        if let inner = o["text"] as? [String: Any] { return wxText(inner) }
        func has(_ k: String) -> Bool { o[k] != nil && !(o[k] is NSNull) }
        if !(has("kt") || has("wave") || has("tide") || has("temp")) { return I18n.t(Val.str(o["text"])) }
        var parts: [String] = []
        if has("kt") {
            parts.append((has("dir") ? dirName(Pub.num(o["dir"]) ?? 0) : "") + " " + nU(numS(o["kt"]), "kt")
                + (has("gust") ? I18n.tsub("(돌풍 {n})", ["n": numS(o["gust"])]) : ""))
        }
        if has("wave") { parts.append(I18n.tsub("파고 {n}m", ["n": decL(String(format: "%.1f", Pub.num(o["wave"]) ?? 0))])) }
        if has("tide") { parts.append(I18n.tsub("조위 {n}cm", ["n": numS(o["tide"])])) }
        if has("temp") { parts.append(numS(o["temp"]) + "\u{2103}") }
        return parts.isEmpty ? I18n.t("자료 없음") : parts.joined(separator: " \u{00b7} ")
    }
    // 옛 앱 BOAT_SPEC — 이름과 단위 (순서 그대로)
    static let SPEC: [(String, String, String)] = [
        ("loa", "전장(LOA)", "m"), ("draft", "흘수", "m"), ("airDraft", "공기흘수", "m"), ("margin", "교량 안전여유", "m"),
        ("fuelTank", "연료 탱크", "L"), ("maxWind", "출항 한계 풍속", "kt"), ("maxGust", "한계 돌풍", "kt"), ("maxWave", "출항 한계 파고", "m"),
        ("maxPeriod", "주의 파주기", "초"), ("minVis", "최소 시정", "km"), ("maxCurrent", "한계 조류", "kt"),
        ("reef1", "1단 리프 풍속", "kt"), ("reef2", "2단 리프 풍속", "kt"), ("reef3", "3단 리프 풍속", "kt"), ("jibDown", "헤드세일 교체 풍속", "kt"),
        ("sailArea", "메인세일 면적", "m²"), ("mastH", "마스트 높이", "m"), ("cruiseKt", "순항 속력", "kt"), ("burnLph", "순항 시 연료 소모량", "L/h"),
        ("planeKt", "활주 시작 속력", "kt"), ("maxPax", "승선 정원", "명"), ("fishDepth", "주 조업 수심", "m"), ("anchorRope", "앵커 로프 길이", "m"),
        ("liveTank", "활어창 용량", "L"), ("waterTank", "청수 탱크", "L"), ("engine", "엔진", "")]
    static func specVal(_ v: Any?) -> String { decL(numS(v)) }
    // 옛 앱 CI_KINDS · CI_LABS · ciHref · ciShow · ciLabName
    static let CI_KINDS: [(String, String)] = [("tel", "전화"), ("email", "이메일"), ("insta", "인스타그램"), ("kakao", "카카오톡"),
        ("fb", "페이스북"), ("yt", "유튜브"), ("web", "홈페이지"), ("etc", "기타")]
    static let CI_LABS: [(String, String)] = [("", "선택 안 함"), ("biz", "영업용"), ("office", "사무용"), ("etc", "기타"), ("custom", "직접 입력")]
    static func ciKindName(_ k: String) -> String { (CI_KINDS.first { $0.0 == k } ?? CI_KINDS[0]).1 }
    static func ciLabName(_ c: [String: Any]) -> String {
        let lab = Val.str(c["lab"]); if lab.isEmpty { return "" }
        if lab == "custom" { return Val.str(c["cl"]).trimmingCharacters(in: .whitespaces) }
        return CI_LABS.first { $0.0 == lab }.map { I18n.t($0.1) } ?? ""
    }
    static func ciHref(_ c: [String: Any]) -> URL? {
        let v = Val.str(c["v"]).trimmingCharacters(in: .whitespaces); if v.isEmpty { return nil }
        let t = Val.str(c["t"])
        if t == "tel" { return URL(string: "tel:" + v.filter { "0123456789+".contains($0) }) }
        if t == "email" { return URL(string: "mailto:" + v) }
        if t == "insta" { return URL(string: "https://www.instagram.com/" + (v.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? v) + "/") }
        return URL(string: v.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) != nil ? v : "https://" + v)
    }
    static func ciShow(_ c: [String: Any]) -> String {
        let v = Val.str(c["v"]), t = Val.str(c["t"])
        if t == "insta" { return "@" + v }
        if t == "tel" || t == "email" { return v }
        var s = v.replacingOccurrences(of: "^https?://", with: "", options: [.regularExpression, .caseInsensitive])
        if s.hasSuffix("/") { s.removeLast() }
        return s
    }
    // 옛 앱 POST_KINDS
    static let POST_KINDS: [(String, String)] = [("notice", "공지"), ("hand", "인수인계"), ("free", "일반")]
    static func durOf(_ v: Any?) -> String { let d = Logic.durText(Pub.num(v)); return d.isEmpty ? Val.str(v) : d }

    // 옛 앱 boatPageSecs — 공개로 켜 둔 것만 메뉴에 뜬다
    static func secs(_ x: J) -> [(String, String)] {
        let spec = !(x.s("maker") ?? "").isEmpty || !(x.s("model") ?? "").isEmpty || Pub.truthy(x.o["year"])
            || !((x.o["spec"] as? [String: Any]) ?? [:]).isEmpty
        let phone = !(x.s("phone") ?? "").isEmpty || !x.arr("cinfo").isEmpty
        let has: [String: Bool] = ["intro": !x.arr("intro").isEmpty, "spec": spec, "voyage": !x.arr("voyage").isEmpty,
            "mlog": !x.arr("mlog").isEmpty, "review": !x.arr("review").isEmpty, "gear": !x.arr("gear").isEmpty,
            "roster": !x.arr("roster").isEmpty, "board": !x.arr("posts").isEmpty, "phone": phone]
        return [("intro", "배 소개"), ("spec", "제원"), ("voyage", "항해일지"), ("mlog", "정비수첩"), ("review", "제품 리뷰"),
                ("gear", "보유 장비"), ("roster", "구성원"), ("board", "게시판"), ("phone", "연락처")].filter { has[$0.0] == true }
    }

    // ── 여러 배의 기록을 한 줄로 편다 (옛 앱 expFlat · expRows)
    struct Row { let b: J; let r: J; let old: Bool }
    static func flat(_ all: [J], _ kind: String) -> [Row] {
        Explore.visible(all).flatMap { x in x.arr(kind).compactMap { $0 as? [String: Any] }.map { Row(b: x, r: J(o: $0), old: false) } }
    }
    static func lvCom(_ r: J) -> Bool { (r.s("lv") ?? "com").isEmpty || (r.s("lv") ?? "com") == "com" }
    static func rows(_ all: [J], _ kind: String, _ q0: String) -> [Row] {
        let q = q0.trimmingCharacters(in: .whitespaces).lowercased()
        func hit(_ parts: [String?]) -> Bool { q.isEmpty || parts.compactMap { $0 }.joined(separator: " ").lowercased().contains(q) }
        if kind == "voyage" {
            // ★ 4.70 — 「내 배에 들어온 사람만」 은 목록에 안 싣는다. 배를 열어야 보인다.
            return flat(all, "voyage").filter { lvCom($0.r) }
                .filter { o in hit([o.r.s("title"), o.r.s("from"), o.r.s("to"), o.r.s("note"), o.b.s("name"), o.b.s("port")]) }
                .enumerated().sorted { a, b in
                    let x = a.element.r.s("date") ?? "", y = b.element.r.s("date") ?? ""
                    return x != y ? x > y : a.offset < b.offset
                }.map { $0.element }
        }
        if kind == "maint" {
            // ★ 정비수첩만 보여 준다. 옛 판(4.54~4.62)이 정기점검에 붙여 올린 절차도 같이 읽는다.
            let now = flat(all, "mlog").filter { lvCom($0.r) }
            let old = flat(all, "maint").filter { !$0.r.arr("how").isEmpty }.map { o in
                Row(b: o.b, r: J(o: ["id": o.r.o["id"] ?? NSNull(), "date": o.r.s("lastDate") ?? "", "title": o.r.s("name") ?? "",
                                     "how": o.r.arr("how"), "hard": o.r.o["hard"] ?? NSNull(), "work": o.r.o["work"] ?? NSNull(),
                                     "cost": o.r.o["cost"] ?? NSNull(), "used": o.r.o["used"] ?? NSNull(), "sys": o.r.s("grp") ?? ""]), old: true)
            }
            return (now + old)
                .filter { o in hit([o.r.s("title"), o.r.s("gear"), o.r.s("maker"), o.r.s("model"), o.r.s("kind"), o.r.s("sys"), o.b.s("name")]) }
                .enumerated().sorted { a, b in
                    let x = a.element.r.arr("how").count, y = b.element.r.arr("how").count
                    if x != y { return x > y }
                    let dx = a.element.r.s("date") ?? "", dy = b.element.r.s("date") ?? ""
                    return dx != dy ? dx > dy : a.offset < b.offset
                }.map { $0.element }
        }
        // 리뷰 — 잘 채운 것이 위로. 제품 리뷰와 배 리뷰를 갈라 준다.
        let wantBoat = kind == "boatrv"
        return flat(all, "review").filter { lvCom($0.r) }
            .filter { ($0.r.s("typ") == "boat") == wantBoat }
            .filter { o in hit([o.r.s("title"), o.r.s("maker"), o.r.s("model"), o.r.s("kind"), o.r.s("sys"), o.r.s("text")]) }
            .enumerated().sorted { a, b in
                let x = Pub.num(a.element.r.o["full"]) ?? 0, y = Pub.num(b.element.r.o["full"]) ?? 0
                if x != y { return x > y }
                let dx = a.element.r.s("date") ?? "", dy = b.element.r.s("date") ?? ""
                return dx != dy ? dx > dy : a.offset < b.offset
            }.map { $0.element }
    }
    // 옛 앱 exploreFilter
    static func boatFilter(_ list: [J], _ q0: String) -> [J] {
        let q = q0.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return list }
        return list.filter { x in ["name", "port", "maker", "model", "typeName"].contains { (x.s($0) ?? "").lowercased().contains(q) } }
    }
    // 옛 앱 JS 가 숫자를 글자로 낼 때 (12 → "12", 12.5 → "12.5")
    static func jsNum(_ d: Double) -> String { d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(d) }
    static func money(_ v: Any?) -> String {
        let n = Pub.num(v) ?? 0
        let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale.current; f.maximumFractionDigits = 3
        return f.string(from: NSNumber(value: n)) ?? String(n)
    }
}
