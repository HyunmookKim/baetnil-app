import Foundation

// ★ 옛 앱이 새 배에 까는 기본값 — 옛 앱과 한 글자도 다르면 안 된다(서버 규칙이 이 모양을 본다). 안드로이드 Seeds.kt 와 같다.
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
    // ── 옛 앱 기본 목록 (ci/seeds-extract.js 가 빌드 때 옛 앱에서 그대로 뽑은 i18n/seeds.json)
    //    옛 앱이 t('…') 로 감싼 글자는 앞에 \u{1} 이 붙어 있다 → 깔 때 지금 말로 바꾼다(옛 앱도 깔 때 바꿨다).
    private static let raw: [String: Any] = {
        guard let u = Bundle.main.url(forResource: "seeds", withExtension: "json", subdirectory: "i18n"),
              let d = try? Data(contentsOf: u), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return o
    }()
    private static func tr(_ v: Any) -> Any {
        if let s = v as? String, s.hasPrefix("\u{1}") { return I18n.t(String(s.dropFirst())) }
        if let a = v as? [Any] { return a.map(tr) }
        if let o = v as? [String: Any] { return o.mapValues(tr) }
        return v
    }
    private static func list(_ v: Any?) -> [[String: Any]] { ((v as? [Any]) ?? []).compactMap { tr($0) as? [String: Any] } }
    // 옛 앱 maintDefaults — 공통 + 선종별
    static func maint(_ type: String) -> [[String: Any]] {
        let by = raw["MAINT_BY_TYPE"] as? [String: Any] ?? [:]
        var tb = type == "fishery" ? "fishing" : type
        if by[tb] == nil { tb = "other" }
        return list(raw["MAINT_COMMON"]) + list(by[tb])
    }
    // 옛 앱 checkDefaults — 그 나라 것만(cc 없는 줄은 모두)
    static func checkAll() -> [[String: Any]] { list(raw["CHECK_DEFAULTS"]) }      // 옛 CK_HOME 을 셀 때 (나라 거르기 없이)
    static func checks(_ cc: String) -> [[String: Any]] { list(raw["CHECK_DEFAULTS"]).filter { ($0["cc"] as? String).map { $0 == cc } ?? true } }
    // 옛 앱 contactDefaults — 공통 + 나라별
    static func contacts(_ cc: String) -> [[String: Any]] { list(raw["CONTACT_COMMON"]) + list((raw["CONTACT_BY_CC"] as? [String: Any])?[cc]) }

    // 옛 앱 SPOT_SEED (정박지 152곳 — i 아이디 · n 이름 · la 위도 · lo 경도 …) · HAT_BUILTIN (약최고고조위 기준지역 — name · lat · lon)
    static func spotSeed() -> [[String: Any]] { list(raw["SPOT_SEED"]) }
    static func hatBuiltin() -> [[String: Any]] { list(raw["HAT_BUILTIN"]) }
    // 옛 앱 표 그대로 (정박지 — SPOT_NM · SPOT_NOTE · JP_PREF · BORDER · KANA_어두 · KANA_어중). 말을 바꾸지 않고 날것으로 준다
    static func table(_ k: String) -> [String: Any] { (raw[k] as? [String: Any]) ?? [:] }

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
