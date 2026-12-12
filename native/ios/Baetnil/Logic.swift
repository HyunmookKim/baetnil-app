import Foundation

// ★ 옛 앱 계산을 그대로 옮긴 것 — 안드로이드 Logic.kt 와 같다.
enum Logic {
    static func day(_ s: String) -> Date? { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.date(from: String(s.prefix(10))) }
    static func daysFromToday(_ d: Date) -> Int { let c = Calendar.current; return c.dateComponents([.day], from: c.startOfDay(for: Date()), to: c.startOfDay(for: d)).day ?? 0 }

    // 옛 앱 stockNum — 숫자만 적힌 수량만 센다
    static func stockNum(_ it: J) -> Double? {
        guard let v = it.s("qty")?.trimmingCharacters(in: .whitespaces), v.range(of: "^\\d+(\\.\\d+)?$", options: .regularExpression) != nil else { return nil }
        return Double(v)
    }
    struct Low { let it: J; let have: Double; let need: Double }
    // 옛 앱 stockLow
    static func stockLow(_ list: [J]) -> [Low] {
        list.compactMap { o -> Low? in
            guard let min = o.n("min"), min > 0, let n = stockNum(o), n < min else { return nil }
            return Low(it: o, have: n, need: min)
        }.sorted { $0.have != $1.have ? $0.have < $1.have : ($0.need - $0.have) > ($1.need - $1.have) }
    }
    // 옛 앱 addPeriod
    static func addPeriod(_ iso: String, _ n: Int, _ unit: String) -> Date? {
        guard let d = day(iso) else { return nil }
        let c = Calendar.current
        switch unit { case "d": return c.date(byAdding: .day, value: n, to: d); case "w": return c.date(byAdding: .day, value: n * 7, to: d); default: return c.date(byAdding: .month, value: n, to: d) }
    }
    // 옛 앱 mSoonDays
    static func soonDays(_ it: J) -> Int { let n = Int(it.n("soonDays") ?? 0); return n > 0 ? min(365, n) : 30 }
    // 옛 앱 mStatus 의 달력 부분
    static func mStatus(_ it: J) -> (k: String, days: Int?) {
        let months = Int(it.n("months") ?? 0)
        guard let last = it.s("lastDate"), !last.isEmpty, months > 0, let nd = addPeriod(last, months, it.s("unit") ?? "m") else { return ("none", nil) }
        let days = daysFromToday(nd)
        return (days < 0 ? "late" : days <= soonDays(it) ? "soon" : "ok", days)
    }
    // 옛 앱 mStatus 의 next — 다음 할 날 (달력이 이 날에 올린다)
    static func mNext(_ it: J) -> Date? {
        let months = Int(it.n("months") ?? 0)
        guard let last = it.s("lastDate"), !last.isEmpty, months > 0 else { return nil }
        return addPeriod(last, months, it.s("unit") ?? "m")
    }
    // 옛 앱 vdocDue
    static func vdocDue(_ d: J) -> (k: String, days: Int)? {
        guard let s = d.s("expiry"), let b = day(s) else { return nil }
        let days = daysFromToday(b)
        let before = Int(d.n("before") ?? 0) > 0 ? Int(d.n("before")!) : 90
        return (days < 0 ? "late" : days <= before ? "soon" : "ok", days)
    }
    // 옛 앱 ckPeriod
    static func ckPeriod(_ cycle: String?) -> String {
        if cycle == "n" { return "fix" }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        if cycle == "w" {
            var c = Calendar(identifier: .gregorian); c.firstWeekday = 2
            let mon = c.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
            return "w" + f.string(from: mon)
        }
        return "d" + f.string(from: Date())
    }
    static let CK_ORDER = ["kl1", "kl2", "kl3"]
    static func ckLists(_ all: [J]) -> [J] {
        all.filter { $0.s("typ") == "list" }.enumerated().sorted { a, b in
            let x = CK_ORDER.firstIndex(of: a.element.id) ?? CK_ORDER.count, y = CK_ORDER.firstIndex(of: b.element.id) ?? CK_ORDER.count
            return x != y ? x < y : a.offset < b.offset
        }.map(\.element)
    }
    static func ckItems(_ all: [J], _ listId: String) -> [J] { all.filter { $0.s("typ") != "list" && $0.s("list") == listId } }
}

// 체크리스트 체크 상태 — 옛 앱처럼 이 기기에만, 배마다 따로 (bt_check2_<배>)
@MainActor
final class CheckState: ObservableObject {
    static let shared = CheckState()
    @Published var tick = 0
    private func key() -> String { "bt_check2_" + (Store.shared.cur ?? "x") }
    private func state() -> [String: Any] {
        guard let s = UserDefaults.standard.string(forKey: key()) else { return [:] }
        return JSONText.obj(s)
    }
    func done(_ listId: String, _ cycle: String?) -> [String] {
        guard let e = state()[listId] as? [String: Any], (e["p"] as? String) == Logic.ckPeriod(cycle) else { return [] }
        return (e["ids"] as? [Any] ?? []).map { Val.str($0) }
    }
    func set(_ listId: String, _ cycle: String?, _ ids: [String]) {
        var st = state(); st[listId] = ["p": Logic.ckPeriod(cycle), "ids": ids]
        UserDefaults.standard.set(JSONText.str(st), forKey: key()); tick += 1
    }
}
