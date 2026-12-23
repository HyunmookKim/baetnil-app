import Foundation
import FirebaseCore
import FirebaseFirestore

/*
 * 운영자 화면이 서버와 주고받는 것 — 옛 앱 window.__report · __boatIndex · __people · __admin · __bans · __support ·
 *   e2eUids · e2eHideAdmin 그대로. 안드로이드 Admin.kt 와 같다. 읽기·쓰기를 막는 것은 서버 규칙이다 (운영자만 읽힌다).
 * ★★★ 5.30 — 자동검사 계정 것은 운영자 화면(회원·신고·배·고객센터)에도 안 보인다 (사장님 2026-10-01).
 *   검사 계정은 명부(users)에 e2e 표를 남기고, 표가 생기기 전 것은 이름(「자동검사」)으로 알아본다. 검사 계정끼리는 서로 보인다.
 */
@MainActor
enum Adm {
    // ── 서버와 글(JSON)로만 주고받는다
    nonisolated private static func fsAll(_ coll: String, _ idKey: String) async throws -> String {
        let snap = try await Firestore.firestore().collection(coll).getDocuments()
        let rows: [[String: Any]] = snap.documents.map { d in
            var o = Talk.plain(d.data()) as? [String: Any] ?? [:]
            o[idKey] = d.documentID
            return o
        }
        return JSONText.str(["rows": rows])
    }
    nonisolated private static func fsOne(_ coll: String, _ id: String, _ idKey: String) async throws -> String? {
        let d = try await Firestore.firestore().collection(coll).document(id).getDocument()
        guard d.exists else { return nil }
        var o = Talk.plain(d.data() ?? [:]) as? [String: Any] ?? [:]
        o[idKey] = id
        return JSONText.str(o)
    }
    nonisolated private static func fsSet(_ coll: String, _ id: String, _ txt: String) async throws {
        try await Firestore.firestore().collection(coll).document(id).setData(JSONText.obj(txt), merge: true)
    }
    nonisolated private static func fsDel(_ coll: String, _ id: String) async throws {
        try await Firestore.firestore().collection(coll).document(id).delete()
    }
    nonisolated private static func fsStatus(_ id: String, _ s: String) async throws {
        try await Firestore.firestore().collection("reports").document(id).updateData(["status": s])
    }
    nonisolated private static func fsSupport() async throws -> String {
        let snap = try await Firestore.firestore().collection("support").order(by: "ts", descending: true).limit(to: 300).getDocuments()
        let rows: [[String: Any]] = snap.documents.map { d in Talk.plain(d.data()) as? [String: Any] ?? [:] }
        return JSONText.str(["rows": rows])
    }
    private static func rows(_ s: String) -> [J] {
        ((JSONText.obj(s)["rows"] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) }
    }
    private static func all(_ coll: String, _ idKey: String) async throws -> [J] { rows(try await fsAll(coll, idKey)) }

    private static func e2eNamed(_ x: J) -> Bool {
        let snap = (x.o["snap"] as? [String: Any]).map { J(o: $0) }
        return [x.s("name"), x.s("title"), x.s("boatName"), x.s("byName"), x.s("ownerName"), snap?.s("title")]
            .contains { ($0 ?? "").contains("자동검사") || ($0 ?? "").contains("심사용") }   // ★ 옛 5.73 — 심사용도 이름으로
    }
    private static var uidCache: Set<String>?
    private static var uidAt = Date.distantPast
    private static func e2eUids() async -> Set<String> {
        if let c = uidCache, Date().timeIntervalSince(uidAt) < 60 { return c }
        var set = Set<String>()
        if let u = try? await all("users", "uid") { u.filter { $0.b("e2e") }.forEach { set.insert($0.s("uid") ?? "") } }
        if let b = try? await all("boatIndex", "id") {
            b.forEach { d in
                let o = d.s("owner") ?? ""
                if ((d.s("name") ?? "").contains("자동검사") || (d.s("name") ?? "").contains("심사용")) && !o.isEmpty { set.insert(o) }
            }
        }
        set.remove("")
        uidCache = set; uidAt = Date()
        return set
    }
    // 운영자 화면용 — 검사 계정 것을 뺀다 (검사 계정이 보면 그대로 둔다) (옛 앱 e2eHideAdmin)
    private static func hide(_ rows: [J], _ keys: [String]) async -> [J] {
        if Pages.amE2E() { return rows }
        let set = await e2eUids()
        return rows.filter { x in
            if x.b("e2e") || e2eNamed(x) { return false }
            return !keys.contains { k in let v = x.s(k) ?? ""; return !v.isEmpty && set.contains(v) }
        }
    }

    // ── 신고함 (옛 앱 __report.list · done)
    static func reports() async throws -> [J] { await hide(try await all("reports", "id"), ["by"]) }
    static func reportDone(_ id: String, _ on: Bool) async throws { try await fsStatus(id, on ? "done" : "new") }
    // ── 공개하지 않은 배도 있다는 것은 보인다 — 이름·선종·선주·인원·만든 날만 (옛 앱 __boatIndex.list)
    static func boatIndex() async throws -> [J] { await hide(try await all("boatIndex", "id"), ["owner"]) }
    // ── 사람 명부 (옛 앱 __people)
    static func people() async throws -> [J] { await hide(try await all("users", "uid"), ["uid"]) }
    static func person(_ uid: String) async throws -> J? { try await fsOne("users", uid, "uid").map { J(o: JSONText.obj($0)) } }
    // ── 운영자 (옛 앱 __admin)
    static func admins() async throws -> [J] { try await all("admins", "uid") }
    static func adminOne(_ uid: String) async throws -> J? { try await fsOne("admins", uid, "uid").map { J(o: JSONText.obj($0)) } }
    static func adminSet(_ uid: String, _ body: [String: Any]) async throws { try await fsSet("admins", uid, JSONText.str(body)) }
    static func adminRemove(_ uid: String) async throws { try await fsDel("admins", uid) }
    // ── 글쓰기 차단 (옛 앱 __bans)
    static func bans() async throws -> [J] { try await all("bans", "uid") }
    static func banOne(_ uid: String) async throws -> J? { try await fsOne("bans", uid, "uid").map { J(o: JSONText.obj($0)) } }
    static func banSet(_ uid: String, _ body: [String: Any]) async throws { try await fsSet("bans", uid, JSONText.str(body)) }
    static func banRemove(_ uid: String) async throws { try await fsDel("bans", uid) }
    // ── 고객센터 (옛 앱 __support.list · edit)
    static func support() async throws -> [J] { await hide(rows(try await fsSupport()), ["by"]) }
    static func supportEdit(_ id: String, _ patch: [String: Any]) async throws { try await fsSet("support", id, JSONText.str(patch)) }

    // 사람을 가리키는 짧은 표 — 이메일 대신 이것을 쓴다 (옛 앱 uidTail)
    nonisolated static func uidTail(_ u: String?) -> String { guard let u, !u.isEmpty else { return "" }; return "·" + String(u.suffix(6)) }
}
