import Foundation
import FirebaseCore
import FirebaseAuth

// ★ 등급 권한 — 옛 앱 rankOf · ownerRank · myRank · permOf · can · permOk 그대로 (안드로이드 Perm.kt 와 같다).
enum Perm {
    private static let ORDER = ["none": 0, "view": 1, "write": 2, "full": 3]
    // 새로 생긴 항목이 옛 등급에 없을 때 따를 항목 (클라우드 규칙 allowedSched 와 같다)
    private static let FALLBACK = ["sched": "boat"]
    // 옛 앱 PERM_NAME
    static let NAME = ["stow": "적재표 (물품)", "diagram": "도면·수납칸 편집", "maint": "정비·수리", "voyage": "항해일지",
        "fuel": "연료·엔진 기록", "contact": "연락처·문서", "check": "체크리스트", "board": "게시판", "sched": "일정"]

    private static func ranks(_ b: J?) -> [String: J] {
        guard let r = b?.o["ranks"] as? [String: Any] else { return [:] }
        var out: [String: J] = [:]
        for (k, v) in r { if let d = v as? [String: Any] { out[k] = J(o: d) } }
        return out
    }
    private static func me() -> String? { FirebaseApp.app() != nil ? Auth.auth().currentUser?.uid : nil }

    static func myRank(_ b: J?) -> J? {
        guard let b else { return nil }
        let mem = b.o["members"] as? [String: Any] ?? [:]
        // 로그인 없이 혼자 쓰는 배에는 명부가 없다 — 명부가 없으면 내가 선주다
        if mem.isEmpty { return ranks(b).values.sorted { ($0.n("pos") ?? 0) < ($1.n("pos") ?? 0) }.first { $0.b("owner") } }
        guard let u = me(), let rid = mem[u] else { return nil }
        return ranks(b)[Val.str(rid)]
    }
    static func permOf(_ r: J?, _ key: String) -> String {
        guard let r else { return "none" }
        if r.b("owner") { return "full" }
        let p = r.o["perms"] as? [String: Any] ?? [:]
        let v = (p[key] != nil || FALLBACK[key] == nil) ? p[key] : p[FALLBACK[key]!]
        let s = v.map { Val.str($0) } ?? ""
        return ORDER[s] != nil ? s : "none"
    }
    static func can(_ b: J?, _ key: String, _ need: String = "view") -> Bool {
        guard let r = myRank(b) else { return false }
        return (ORDER[permOf(r, key)] ?? 0) >= (ORDER[need] ?? 1)
    }
    // 등급을 안 쓰는 배는 다 된다
    static func ok(_ b: J?, _ key: String) -> Bool { b == nil || ranks(b).isEmpty || can(b, key, "write") }
    // 옛 앱 schedSee — 「일정」 이 「없음」 이면 일정이 안 보인다
    static func schedSee(_ b: J?) -> Bool { b == nil || ranks(b).isEmpty || can(b, "sched", "view") }
}
