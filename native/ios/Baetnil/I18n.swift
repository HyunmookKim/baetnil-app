import Foundation

// ★ 화면 말 — 옛 앱 t() 와 같은 규칙(안드로이드 I18n.kt 와 같다). 사전은 옛 앱 I18N 을 빌드 때 그대로 뽑은 것. 자동 번역 없음.
enum I18n {
    static let langs = ["ko", "en", "ru", "ja"]
    nonisolated(unsafe) private static var dicts: [String: [String: String]] = [:]

    static func lang() -> String {
        if let v = UserDefaults.standard.string(forKey: "bt_lang"), langs.contains(v) { return v }
        for raw in Locale.preferredLanguages { let v = String(raw.prefix(2)).lowercased(); if langs.contains(v) { return v } }
        return "ko"
    }
    static func setLang(_ v: String) { if langs.contains(v) { UserDefaults.standard.set(v, forKey: "bt_lang") } }

    private static func dict(_ l: String) -> [String: String] {
        if let d = dicts[l] { return d }
        var d: [String: String] = [:]
        if let u = Bundle.main.url(forResource: l, withExtension: "json", subdirectory: "i18n") ?? Bundle.main.url(forResource: l, withExtension: "json"),
           let data = try? Data(contentsOf: u), let o = try? JSONSerialization.jsonObject(with: data) as? [String: String] { d = o }
        dicts[l] = d
        return d
    }

    static func t(_ k: String) -> String {
        let base = k.components(separatedBy: "@@").first ?? k
        let l = lang(); if l == "ko" { return base }
        let d = dict(l); return d[k] ?? d[base] ?? base
    }

    static func tsub(_ k: String, _ v: [String: Any]) -> String {
        v.reduce(t(k)) { s, kv in s.replacingOccurrences(of: "{\(kv.key)}", with: "\(kv.value)") }
    }
}

func t(_ k: String) -> String { I18n.t(k) }
