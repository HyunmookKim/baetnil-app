import Foundation
import FirebaseFirestore

/*
 * ★ 9 — 선원 · 등급 · 참여 신청 (옛 앱 www/index.html 그대로 옮김)
 *   PERM_LEVELS · PERMS · rankList · ownerRank · myPos · canTouchRank · canTouchMember · addRank · editRank · delRank ·
 *   setPerm · assignRank (20114~20300) · DUES_CYCLES · rosterOf · setRoster · nextDueDate · duesDue · addDay · payDues ·
 *   isAway · rosterAlerts · ownerCount · memberRows · removeMember (24600~24770) · rankSummary (24991) ·
 *   window.__invites.pending · close (53418)
 *   배 문서는 고친 새 문서를 돌려준다. 못 고치면 까닭을 알리고 nil. 안드로이드 Crew.kt 와 같다.
 */
struct CrewLv: Sendable {
    let v: String
    let name: String
    let sub: String
}

struct CrewMem: Identifiable {
    let uid: String
    let rankId: String
    let rank: J?
    let rankName: String
    let pos: Int
    let name: String
    let me: Bool
    var id: String { uid }
}

@MainActor
enum Crew {
    static let LEVELS = [
        CrewLv(v: "none", name: "없음", sub: "화면이 보이지 않음"),
        CrewLv(v: "view", name: "보기@@권한", sub: "보기만 가능"),
        CrewLv(v: "write", name: "쓰기", sub: "추가·수정 가능"),
        CrewLv(v: "full", name: "전체 권한", sub: "삭제까지 가능")
    ]
    private static let ORDER = ["none": 0, "view": 1, "write": 2, "full": 3]
    static let PERMS: [(String, String)] = [
        ("stow", "적재표 (물품)"), ("diagram", "도면·수납칸 편집"), ("maint", "정비·수리"), ("voyage", "항해일지"),
        ("fuel", "연료·엔진 기록"), ("contact", "연락처·문서"), ("check", "체크리스트"), ("sched", "일정"),
        ("task", "담당자 지정"), ("board", "게시판"), ("roster", "회원 명부 보기"), ("dues", "회비·개인 메모"),
        ("boat", "배 정보·제원"), ("members", "구성원 관리"), ("ranks", "등급 관리"), ("backup", "파일 저장·불러오기"),
        ("publish", "배 공개 설정"), ("report", "신고·차단")
    ]

    private static func me() -> String { Me.uid() }
    private static func ranks(_ b: J?) -> [String: Any] { b?.o["ranks"] as? [String: Any] ?? [:] }
    private static func members(_ b: J?) -> [String: Any] { b?.o["members"] as? [String: Any] ?? [:] }
    private static func names(_ b: J?) -> [String: Any] { b?.o["memberNames"] as? [String: Any] ?? [:] }
    private static func pos(_ r: J?) -> Int { r?.n("pos").map { Int($0) } ?? 999 }

    // 순위대로 늘어놓은 등급 목록 (옛 앱 rankList)
    static func rankList(_ b: J?) -> [J] {
        ranks(b).values.compactMap { $0 as? [String: Any] }.map { J(o: $0) }.sorted { pos($0) < pos($1) }
    }
    static func rankOf(_ b: J?, _ id: String?) -> J? {
        guard let id, !id.isEmpty, let d = ranks(b)[id] as? [String: Any] else { return nil }
        return J(o: d)
    }
    // 내 순위. 낮을수록 높은 자리다 (0 = 선주)
    static func myPos(_ b: J?) -> Int { Perm.myRank(b).map { pos($0) } ?? Int.max }
    // 이 등급을 건드릴 수 있는가 — 나보다 낮은 순위만 된다
    static func canTouchRank(_ b: J?, _ id: String?) -> Bool {
        guard let r = rankOf(b, id) else { return false }
        if r.b("owner") { return false }
        if !Perm.can(b, "ranks", "write") { return false }
        return pos(r) > myPos(b)
    }
    // 이 사람을 건드릴 수 있는가 — 나보다 낮은 등급인 사람만, 나 자신은 안 된다
    static func canTouchMember(_ b: J?, _ uid: String) -> Bool {
        let m = me()
        if m.isEmpty || uid == m { return false }
        if !Perm.can(b, "members", "write") { return false }
        guard let r = rankOf(b, Val.str(members(b)[uid])) else { return false }
        return pos(r) > myPos(b)
    }
    static func ownerCount(_ b: J?) -> Int {
        members(b).values.filter { rankOf(b, Val.str($0))?.b("owner") == true }.count
    }

    // 화면에 뿌릴 구성원 목록. 등급 순위대로 (옛 앱 memberRows)
    static func rows(_ b: J?) -> [CrewMem] {
        let nm = names(b)
        let m = me()
        return members(b).map { kv -> CrewMem in
            let uid = kv.key
            let rid = Val.str(kv.value)
            let r = rankOf(b, rid)
            let n = Val.str(nm[uid])
            return CrewMem(uid: uid, rankId: rid, rank: r, rankName: r?.s("name") ?? t("등급 없음"), pos: r.map { pos($0) } ?? 999,
                           name: n.isEmpty ? t("이름 미등록") : n, me: uid == m)
        }.sorted { $0.pos < $1.pos }
    }
    static func memberCount(_ b: J?, _ rankId: String) -> Int { members(b).values.filter { Val.str($0) == rankId }.count }

    // 등급을 한 줄로 요약한다 (옛 앱 rankSummary)
    static func summary(_ r: J?) -> String {
        guard let r else { return "" }
        if r.b("owner") { return t("모든 권한 · 고정") }
        func nm(_ n: String) -> String { t(n).replacingOccurrences(of: "\\s*\\(.*\\)", with: "", options: .regularExpression) }
        let w = PERMS.filter { (ORDER[Perm.permOf(r, $0.0)] ?? 0) >= 2 }
        let v = PERMS.filter { Perm.permOf(r, $0.0) == "view" }
        func few(_ l: [(String, String)]) -> String {
            l.prefix(3).map { nm($0.1) }.joined(separator: "·") + (l.count > 3 ? " " + I18n.tsub("외 {n}", ["n": l.count - 3]) : "")
        }
        var bits: [String] = []
        if !w.isEmpty { bits.append(few(w) + " " + t("쓰기")) }
        if !v.isEmpty { bits.append(v.count > 3 ? I18n.tsub("{n}가지 보기", ["n": v.count]) : few(v) + " " + t("보기@@권한")) }
        return bits.isEmpty ? t("권한 없음") : bits.joined(separator: " · ")
    }

    private static func withRank(_ b: J, _ r: J) -> J {
        var all = ranks(b)
        all[r.id] = r.o
        return b.with(["ranks": all])
    }

    static func addRank(_ b: J, _ name: String) -> J? {
        if !Perm.can(b, "ranks", "write") {
            Say.tell(t("등급을 만들 권한이 없습니다"))
            return nil
        }
        let nm = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if nm.isEmpty { return nil }
        let p = (rankList(b).map { pos($0) }.max() ?? 0) + 1
        let id = Store.newId()
        let over = ["members": "none", "ranks": "none", "backup": "none", "publish": "none", "dues": "none"]
        var perms: [String: Any] = [:]
        for (k, _) in PERMS { perms[k] = over[k] ?? "view" }
        return withRank(b, J(o: ["id": id, "pos": p, "name": nm, "owner": false, "perms": perms]))
    }
    static func renameRank(_ b: J, _ id: String, _ name: String) -> J? {
        guard let r = rankOf(b, id) else { return nil }
        let nm = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if r.b("owner") {
            if !Perm.can(b, "ranks", "write") {
                Say.tell(t("등급을 바꿀 권한이 없습니다"))
                return nil
            }
            if myPos(b) != 0 {
                Say.tell(t("선주 등급은 선주만 바꿀 수 있습니다"))
                return nil
            }
        } else if !canTouchRank(b, id) {
            Say.tell(t("이 등급은 바꿀 수 없습니다"))
            return nil
        }
        if nm.isEmpty { return nil }
        return withRank(b, r.with(["name": nm]))
    }
    static func delRank(_ b: J, _ id: String) -> J? {
        guard let r = rankOf(b, id) else { return nil }
        if r.b("owner") {
            Say.tell(t("선주 등급은 삭제할 수 없습니다"))
            return nil
        }
        if !canTouchRank(b, id) {
            Say.tell(t("이 등급은 삭제할 수 없습니다"))
            return nil
        }
        if rankList(b).count <= 2 {
            Say.tell(t("등급은 최소 하나 이상 있어야 합니다."))
            return nil
        }
        var all = ranks(b)
        all.removeValue(forKey: id)
        let nb = MemAt.stamp(b.with(["ranks": all]), id, true)      // 웹 5.74 memStamp — 삭제한 등급
        // 이 등급이던 사람은 맨 아래 등급으로 내린다 — 아무 등급도 없으면 앱이 막힌다
        let last = rankList(nb).last?.id ?? ""
        var mem = members(nb)
        var moved: [String] = []
        for (k, v) in mem where Val.str(v) == id { mem[k] = last; moved.append(k) }
        var out = nb.with(["members": mem])
        for u in moved { out = MemAt.stamp(out, u, false) }          // 웹 5.74 — 등급을 바꾼 사람
        return out
    }
    static func setPerm(_ b: J, _ id: String, _ key: String, _ level: String) -> J? {
        guard let r = rankOf(b, id) else { return nil }
        if !PERMS.contains(where: { $0.0 == key }) || ORDER[level] == nil { return nil }
        if r.b("owner") {
            Say.tell(t("선주 권한은 낮출 수 없습니다"))
            return nil
        }
        if !canTouchRank(b, id) {
            Say.tell(t("이 등급은 바꿀 수 없습니다"))
            return nil
        }
        var p = r.o["perms"] as? [String: Any] ?? [:]
        p[key] = level
        return withRank(b, r.with(["perms": p]))
    }
    // 사람에게 등급 매기기
    static func assignRank(_ b: J, _ uid: String, _ rankId: String) -> J? {
        guard let r = rankOf(b, rankId) else { return nil }
        if members(b)[uid] == nil { return nil }
        if !canTouchMember(b, uid) {
            Say.tell(t("이 사람의 등급은 바꿀 수 없습니다"))
            return nil
        }
        // 나보다 높거나 같은 자리를 남에게 줄 수 없다
        if pos(r) <= myPos(b) {
            Say.tell(t("내 등급보다 높은 등급은 지정할 수 없습니다"))
            return nil
        }
        let cur = rankOf(b, Val.str(members(b)[uid]))
        // 선주가 한 명뿐인데 그 사람을 내리면 아무도 관리할 수 없게 된다
        if cur?.b("owner") == true && ownerCount(b) <= 1 {
            Say.tell(t("선주가 한 명뿐입니다.\n선주 넘기기를 먼저 해 주세요."))
            return nil
        }
        var mem = members(b)
        mem[uid] = rankId
        return MemAt.stamp(b.with(["members": mem]), uid, false)     // 웹 5.74 memStamp
    }
    static func removeMember(_ b: J, _ uid: String) -> J? {
        if members(b)[uid] == nil { return nil }
        if !canTouchMember(b, uid) {
            Say.tell(t("이 사람은 내보낼 수 없습니다"))
            return nil
        }
        let r = rankOf(b, Val.str(members(b)[uid]))
        if r?.b("owner") == true && ownerCount(b) <= 1 {
            Say.tell(t("마지막 선주는 내보낼 수 없습니다."))
            return nil
        }
        var mem = members(b)
        mem.removeValue(forKey: uid)
        var nm = names(b)
        nm.removeValue(forKey: uid)
        return MemAt.stamp(b.with(["members": mem, "memberNames": nm]), uid, true)   // 웹 5.74 memStamp — 내보냈다
    }
    // 참여 신청 받기 (옛 앱 approveJoin 의 등록 부분)
    static func admit(_ b: J, _ uid: String, _ rankId: String, _ name: String) -> J {
        var mem = members(b)
        mem[uid] = rankId
        var nm = names(b)
        nm[uid] = name.isEmpty ? "이름 미등록" : name
        // 웹 5.74 memStamp — 전에 내보낸 사람을 다시 받아도 이 순간부터는 회원이다
        return MemAt.stamp(b.with(["members": mem, "memberNames": nm]), uid, false)
    }
    // 내가 줄 수 있는 등급 — 나보다 낮은 자리만
    static func lower(_ b: J?) -> [J] { rankList(b).filter { pos($0) > myPos(b) } }

    // ── 회원 명부 (옛 앱 DUES_CYCLES · rosterOf · setRoster · nextDueDate · duesDue · payDues · isAway · rosterAlerts)
    // ★ 회비 '금액' 은 앱에 담지 않는다. '언제 받을 때가 됐는지' 만 알려 준다.
    static let DUES = [CrewLv(v: "", name: "없음", sub: "회비 면제"), CrewLv(v: "m", name: "매월", sub: "한 달에 한 번"),
                       CrewLv(v: "q", name: "분기", sub: "3개월에 한 번"), CrewLv(v: "y", name: "매년", sub: "일 년에 한 번")]
    private static let MONTHS = ["m": 1, "q": 3, "y": 12]
    static func rosterOf(_ b: J?, _ uid: String) -> J {
        J(o: (b?.o["roster"] as? [String: Any])?[uid] as? [String: Any] ?? [:])
    }
    static func setRoster(_ b: J, _ uid: String, _ patch: [String: Any]) -> J? {
        if members(b)[uid] == nil { return nil }
        var all = b.o["roster"] as? [String: Any] ?? [:]
        all[uid] = rosterOf(b, uid).with(patch).o
        return b.with(["roster": all])
    }
    private static func dParts(_ s: String?) -> (Int, Int, Int)? {
        guard let s, s.range(of: "^\\d{4}-\\d{2}-\\d{2}$", options: .regularExpression) != nil else { return nil }
        let p = s.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? (p[0], p[1], p[2]) : nil
    }
    private static func dStr(_ y: Int, _ m: Int, _ d: Int) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        let first = c.date(from: DateComponents(year: y, month: m, day: 1))!
        let last = c.range(of: .day, in: .month, for: first)?.count ?? 28
        return String(format: "%04d-%02d-%02d", y, m, min(d, last))
    }
    // 시작일부터 주기를 더해 가며, 기준일 이후로 처음 오는 납부일을 찾는다
    static func nextDueDate(_ from: String?, _ cycle: String?, _ ref: String? = nil) -> String? {
        guard let step = MONTHS[cycle ?? ""], let f = dParts(from), let r = dParts(ref) ?? dParts(Talk.today()) else { return nil }
        let rs = dStr(r.0, r.1, r.2)
        var y = f.0
        var m = f.1
        for _ in 0..<600 {
            let cand = dStr(y, m, f.2)
            if cand >= rs { return cand }
            m += step
            while m > 12 {
                m -= 12
                y += 1
            }
        }
        return nil
    }
    static func addDay(_ s: String) -> String {
        guard let p = dParts(s) else { return s }
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        guard let d0 = c.date(from: DateComponents(year: p.0, month: p.1, day: p.2)),
              let d1 = c.date(byAdding: .day, value: 1, to: d0) else { return s }
        let x = c.dateComponents([.year, .month, .day], from: d1)
        return String(format: "%04d-%02d-%02d", x.year ?? 0, x.month ?? 0, x.day ?? 0)
    }
    // 마지막으로 낸 뒤 다음 납부일이 이미 지났는가
    static func duesDue(_ b: J?, _ uid: String, _ ref: String? = nil) -> Bool {
        let r = rosterOf(b, uid)
        let cyc = r.s("duesCycle") ?? ""
        let from = r.s("duesFrom") ?? ""
        if MONTHS[cyc] == nil || from.isEmpty { return false }
        let now = ref ?? Talk.today()
        let pays = r.arr("pays").compactMap { $0 as? [String: Any] }
        let last = pays.last.map { Val.str($0["date"]) }
        guard let due = last != nil ? nextDueDate(from, cyc, addDay(last!)) : nextDueDate(from, cyc, from) else { return false }
        return due <= now
    }
    static func payDues(_ b: J, _ uid: String, _ date: String? = nil) -> J? {
        var pays = rosterOf(b, uid).arr("pays").compactMap { $0 as? [String: Any] }
        pays.append(["id": Store.newId(), "date": date ?? Talk.today()])
        pays.sort { Val.str($0["date"]) < Val.str($1["date"]) }
        return setRoster(b, uid, ["pays": pays])
    }
    static func isAway(_ b: J?, _ uid: String, _ ref: String? = nil) -> Bool {
        let to = rosterOf(b, uid).s("awayTo") ?? ""
        if to.isEmpty { return false }
        return (ref ?? Talk.today()) <= to
    }
    // 명부 위에 띄울 알림 — 밀린 회비와 부재 중인 사람
    static func alerts(_ b: J?) -> [String] {
        let nmAll = names(b)
        var out: [String] = []
        for uid in members(b).keys.sorted() {
            let n = Val.str(nmAll[uid])
            let nm = n.isEmpty ? t("이름 미등록") : n
            if duesDue(b, uid) { out.append(nm + " · " + t("회비 납부일이 지났습니다")) }
            if isAway(b, uid) {
                let r = rosterOf(b, uid)
                let note = r.s("awayNote") ?? ""
                out.append(nm + " · " + I18n.tsub("{until}까지 부재", ["until": r.s("awayTo") ?? ""]) + (note.isEmpty ? "" : " (\(note))"))
            }
        }
        return out
    }

    // ── 참여 신청 (옛 앱 window.__invites.pending · close)
    nonisolated private static func fsPending(_ boatId: String) async throws -> String {
        let snap = try await Firestore.firestore().collection("invites")
            .whereField("boatId", isEqualTo: boatId).whereField("status", isEqualTo: "pending").getDocuments()
        let rows: [[String: Any]] = snap.documents.map { d in
            var o = Talk.plain(d.data()) as? [String: Any] ?? [:]
            o["id"] = d.documentID
            return o
        }
        return JSONText.str(["rows": rows])
    }
    static func pending(_ boatId: String) async throws -> [J] {
        let s = try await fsPending(boatId)
        return ((JSONText.obj(s)["rows"] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) }
    }
    nonisolated static func close(_ id: String, _ status: String = "done") async throws {
        try await Firestore.firestore().collection("invites").document(id).setData(["status": status], merge: true)
    }
}
