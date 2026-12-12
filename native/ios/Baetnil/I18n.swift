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
    static func setLang(_ v: String) {
        if langs.contains(v) { UserDefaults.standard.set(v, forKey: "bt_lang") }
        Task { @MainActor in Tr.shared.langChanged() }      // 옛 앱 trLangChanged
    }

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

    // [[하나|둘|여럿]] 갈래는 옛 앱 tsub 처럼 먼저 고른다 — 갈래마다 바로 앞의 자리표 수를 따른다 (옛 앱 5.6)
    static func tsub(_ k: String, _ v: [String: Any]) -> String {
        var out = t(k)
        if out.contains("[[") {
            let l = lang()
            let n0: Any = v["n"] ?? v.values.first ?? 0
            var res = ""; var rest = out[...]
            while let a = rest.range(of: "[["), let b = rest[a.upperBound...].range(of: "]]") {
                res += rest[..<a.lowerBound]
                let at = out.distance(from: out.startIndex, to: a.lowerBound)
                var use: Any = n0; var best = -1
                for (key, x) in v {
                    guard let num = Double("\(x)"), num.isFinite else { continue }
                    let head = String(out.prefix(at))
                    if let r = head.range(of: "{\(key)}", options: .backwards) {
                        let p = head.distance(from: head.startIndex, to: r.lowerBound)
                        if p > best { best = p; use = num }
                    }
                }
                let parts = rest[a.upperBound..<b.lowerBound].components(separatedBy: "|")
                res += parts[min(plForm(l, use), parts.count - 1)]
                rest = rest[b.upperBound...]
            }
            out = res + rest
        }
        return v.reduce(out) { s, kv in s.replacingOccurrences(of: "{\(kv.key)}", with: "\(kv.value)") }
    }

    // 옛 앱 plForm — CLDR: 러시아어 3갈래, 영어 2갈래, 한국어·일본어 1갈래. 소수는 영어·러시아어 둘째 꼴.
    static func plForm(_ l: String, _ n: Any) -> Int {
        let d = abs(Double("\(n)") ?? 0)
        if d != d.rounded(.down) { return (l == "ru" || l == "en") ? 1 : 0 }
        let x = Int(d)
        if l == "ru" {
            let d10 = x % 10, d100 = x % 100
            if d10 == 1 && d100 != 11 { return 0 }
            if (2...4).contains(d10) && (d100 < 12 || d100 > 14) { return 1 }
            return 2
        }
        if l == "en" { return x == 1 ? 0 : 1 }
        return 0
    }
}

func t(_ k: String) -> String { I18n.t(k) }
