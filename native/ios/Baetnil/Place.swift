import Foundation

// ★★★ 옛 5.69 — 지역은 나라를 먼저 고르고, 그 나라 안의 지역을 고른다 (사장님 2026-12-18
//   「이거 지역 한국바께 없는건 또 머냐」 · 「지역은 나라먼저 정하고 그다음 지역이 나오게해야지」)
//   옛 ccRegions · regionLabel · placeCcOfRegion · placeCc · placeText · placeDefaultCc · placeDefaultRegion ·
//   placeCcsIn · placeRegionsIn · placeMatch · placeClean 그대로 (안드로이드 Place.kt 와 같다).
//   러시아 연방 주체(RU_SUBJ)와 일본 현(JP_PREF 차례)은 ci/cc-extract.js 가 옛 앱에서 뽑은 i18n/cc.json 에 있다.
@MainActor
enum Place {
    private static let extra: ([[String: String]], [String]) = {
        guard let u = Bundle.main.url(forResource: "cc", withExtension: "json", subdirectory: "i18n") ?? Bundle.main.url(forResource: "cc", withExtension: "json"),
              let d = try? Data(contentsOf: u), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return ([], []) }
        return ((o["ru"] as? [[String: String]]) ?? [], (o["jp"] as? [String]) ?? [])
    }()
    private static func lang() -> String { let l = I18n.lang(); return ["ko", "en", "ja", "ru"].contains(l) ? l : "en" }

    static func regions(_ cc: String?) -> [(String, String)] {
        switch (cc ?? "").lowercased() {
        case "kr": return Talk.REGIONS.filter { $0 != "그 밖" }.map { ($0, I18n.t($0)) }
        case "jp": return extra.1.map { ($0, I18n.t($0)) }
        case "ru":
            let l = lang(), loc = Locale(identifier: l)
            let rows: [(String, String)] = extra.0.map { ($0["c"] ?? "", $0[l] ?? $0["en"] ?? "") }
            return rows.sorted { $0.1.compare($1.1, locale: loc) == .orderedAscending }
        default: return []
        }
    }
    static func ccOfRegion(_ r: String?) -> String {
        let v = r ?? ""
        if v.isEmpty || v == "그 밖" { return "" }
        if Talk.REGIONS.contains(v) { return "kr" }
        let jp = Seeds.table("JP_PREF")
        if jp[v] != nil || jp.values.contains(where: { ($0 as? String) == v }) { return "jp" }
        if v.hasPrefix("RU-") { return "ru" }
        return ""
    }
    static func label(_ cc: String?, _ r: String?) -> String {
        let v = r ?? ""
        if v.isEmpty || v == "그 밖" { return "" }
        var k = (cc ?? "").lowercased()
        if k.isEmpty { k = ccOfRegion(v) }
        if let hit = regions(k).first(where: { $0.0 == v }) { return hit.1 }
        return Berth.regionName(v)
    }
    static func cc(_ x: J?) -> String {
        guard let x else { return "" }
        let c = (x.s("cc") ?? "").lowercased()
        if Cc.valid(c) { return c }
        return ccOfRegion(x.s("region"))
    }
    static func text(_ x: J?) -> String {
        let c = cc(x), l = label(c, x?.s("region"))
        return !l.isEmpty ? l : (c.isEmpty ? "" : Cc.name(c))
    }
    // 옛 placeDefaultCc — 지난번에 고른 나라 → 배의 나라 → 말의 나라
    static func defaultCc() -> String {
        if let v = PStore.get("bt_talkcc"), Cc.valid(v) { return v }
        let b = Store.shared.cc
        if Cc.valid(b) { return b }
        let g = ["ko": "kr", "ja": "jp", "ru": "ru"][I18n.lang()] ?? ""
        return Cc.valid(g) ? g : ""
    }
    static func defaultRegion(_ cc: String, _ boat: J?) -> String {
        let last = PStore.get("bt_talkreg") ?? ""
        if !last.isEmpty && regions(cc).contains(where: { $0.0 == last }) { return last }
        if cc == "kr" { let r = News.boatRegion(boat); if !r.isEmpty { return r } }
        return ""
    }
    static func ccsIn(_ rows: [J]) -> [String] {
        var seen: [String] = []
        for x in rows { let c = cc(x); if !c.isEmpty && !seen.contains(c) { seen.append(c) } }
        let order = Cc.options(Store.shared.cc).map { $0.0 }
        return seen.sorted { (order.firstIndex(of: $0) ?? -1) < (order.firstIndex(of: $1) ?? -1) }
    }
    static func regionsIn(_ rows: [J], _ c: String) -> [(String, String)] {
        let seen = Set(rows.filter { cc($0) == c }.compactMap { $0.s("region") }.filter { !$0.isEmpty })
        return regions(c).filter { seen.contains($0.0) }
    }
    static func match(_ x: J, _ c: String, _ rg: String) -> Bool {
        if !c.isEmpty && cc(x) != c { return false }
        if !rg.isEmpty && (x.s("region") ?? "") != rg { return false }
        return true
    }
    static func clean(_ c: String?, _ rg: String?) -> (String, String) {
        let cc2 = Cc.valid(c) ? (c ?? "").lowercased() : ""
        let r = (!cc2.isEmpty && regions(cc2).contains(where: { $0.0 == rg })) ? (rg ?? "") : ""
        return (cc2, r)
    }
}
