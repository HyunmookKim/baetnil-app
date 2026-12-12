import Foundation

// ★ 옛 앱이 새 배에 깔는 기본값 — 옛 앱과 한 글자도 다르면 안 된다(서버 규칙이 이 모양을 본다). 안드로이드 Seeds.kt 와 같다.
@MainActor
enum Seeds {
    // 옛 앱 PERMS 차례 그대로
    static let PERMS = ["stow","diagram","maint","voyage","fuel","contact","check","sched","task","board",
                        "roster","dues","boat","members","ranks","backup","publish","report"]
    private struct R { let pos: Int; let name: String; let all: String; var over: [String: String] = [:]; var owner = false }
    // 옛 앱 RANK_SEED
    private static let SEED: [R] = [
        R(pos: 0, name: "선주", all: "full", owner: true),
        R(pos: 1, name: "공동 관리자", all: "write", over: ["ranks": "none", "backup": "full", "members": "write", "dues": "write"]),
        R(pos: 2, name: "정비 담당", all: "view", over: ["maint": "full", "check": "full", "task": "write", "diagram": "write",
            "members": "none", "ranks": "none", "backup": "none", "publish": "none", "dues": "none"]),
        R(pos: 3, name: "크루", all: "view", over: ["check": "write", "task": "view", "board": "write",
            "members": "none", "ranks": "none", "backup": "none", "publish": "none", "dues": "none", "roster": "view"]),
        R(pos: 4, name: "손님", all: "none", over: ["stow": "view", "board": "view"]),
    ]
    // 옛 앱 seedRanks — 등급은 지도(id → 등급)
    static func ranks() -> [String: Any] {
        var out: [String: Any] = [:]
        for r in SEED {
            let id = Store.newId()
            var p: [String: Any] = [:]
            for k in PERMS { p[k] = r.over[k] ?? r.all }
            out[id] = ["id": id, "pos": r.pos, "name": I18n.t(r.name), "owner": r.owner, "perms": p]
        }
        return out
    }
}
