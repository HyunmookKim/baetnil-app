import Foundation

// ★ 나라 목록 — 옛 앱 CC_ALL · CC_NAME_SRC · ccLang · ccName · ccValid · ccOptions 그대로
//   (ci/cc-extract.js 가 빌드 때 옛 앱에서 글자 그대로 뽑은 i18n/cc.json)
enum Cc {
    private static let data: ([String], [String: [String]]) = {
        guard let u = Bundle.main.url(forResource: "cc", withExtension: "json", subdirectory: "i18n") ?? Bundle.main.url(forResource: "cc", withExtension: "json"),
              let d = try? Data(contentsOf: u), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              let all = o["all"] as? [String], let names = o["names"] as? [String: [String]] else { return ([], [:]) }
        return (all, names)
    }()
    static var all: [String] { data.0 }
    // 옛 ccLang — 그 말의 이름표가 없으면 영어
    private static func lang() -> String { let l = I18n.lang(); return data.1[l] != nil ? l : "en" }
    static func name(_ cc: String?) -> String {
        let k = (cc ?? "").lowercased(); if k.isEmpty { return "" }
        guard let i = all.firstIndex(of: k), let arr = data.1[lang()], i < arr.count else { return k.uppercased() }
        return arr[i]
    }
    static func valid(_ cc: String?) -> Bool { all.contains((cc ?? "").lowercased()) }
    // 옛 ccOptions — 내 나라 · 한국 · 일본 · 러시아를 앞에, 나머지는 지금 말의 가나다(ABC) 순
    static func options(_ me: String) -> [(String, String)] {
        var top: [String] = []
        for c in [me, "kr", "jp", "ru"] where !c.isEmpty && !top.contains(c) { top.append(c) }
        let loc = Locale(identifier: lang())
        let rest = all.filter { !top.contains($0) }.sorted { name($0).compare(name($1), locale: loc) == .orderedAscending }
        return (top + rest).map { ($0, name($0)) }
    }
}
