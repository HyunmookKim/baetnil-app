import Foundation
import UserNotifications

/*
 * 알림 설정 — 옛 앱 NOTI_KEY · NOTI_DEF · notiGet · notiSet · notiSubOn · notiCatOn · notiQuietNow ·
 *   maintNotiOn · maintSnoozed · SNOOZE · BEFORE_OPT · AGAIN_OPT · AGAIN_TIMES · maintBeforeName · maintAgainName · maintWhenText 그대로.
 *   기기 칸 "bt_noti" (계정마다 갈리지 않는다 — 옛 앱 localStorage 와 같다). 안드로이드 Noti.kt 와 같다.
 *   ★ 없는 칸은 기본값으로 메운다. 모르는 칸은 지우지 않고 그대로 둔다.
 */
struct NotiCfg: Equatable, Sendable {
    var on = false
    var myComment = true
    var maint = true
    var quiet = true
    var from = "22:00"
    var to = "06:00"
    var maintBefore = 7
    var maintAgain = 3
    var maintAt = "09:00"
    var boatPlan = true
    var series: [String] = []
    var krCats: [String] = []
    var wwCats: [String] = []
}

@MainActor
final class Noti: ObservableObject {
    static let shared = Noti()
    static let KEY = "bt_noti"
    static let BEFORE_OPT = [0, 1, 3, 7, 14, 30]
    static let AGAIN_OPT = [0, 1, 3, 7]
    static let AGAIN_TIMES = 3
    // 옛 앱 SNOOZE — 미루기 단추
    static let SNOOZE: [(Int, String)] = [(3, "3일 뒤"), (7, "1주 뒤"), (14, "2주 뒤"), (30, "한 달 뒤")]

    @Published private(set) var cfg: NotiCfg
    // 설정이 바뀌면 걸어 둔 알람 · 서버 것도 같이 바뀌어야 한다 (옛 앱 notiSet → maintAlarmSoon · fcmSoon)
    var after: [() -> Void] = []

    private static func raw() -> [String: Any] {
        guard let s = UserDefaults.standard.string(forKey: KEY), let d = s.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return o
    }

    private init() {
        let o = Noti.raw()
        var c = NotiCfg()
        func b(_ k: String, _ v: Bool) -> Bool { (o[k] as? Bool) ?? v }
        func s(_ k: String, _ v: String) -> String { (o[k] as? String) ?? v }
        func n(_ k: String, _ v: Int) -> Int { (o[k] as? NSNumber).map { Int(truncating: $0) } ?? v }
        func l(_ k: String) -> [String] { (o[k] as? [Any] ?? []).compactMap { $0 as? String } }
        c.on = b("on", c.on)
        c.myComment = b("myComment", c.myComment)
        c.maint = b("maint", c.maint)
        c.quiet = b("quiet", c.quiet)
        c.from = s("from", c.from)
        c.to = s("to", c.to)
        c.maintBefore = n("maintBefore", c.maintBefore)
        c.maintAgain = n("maintAgain", c.maintAgain)
        c.maintAt = s("maintAt", c.maintAt)
        c.boatPlan = b("boatPlan", c.boatPlan)
        c.series = l("series")
        c.krCats = l("krCats")
        c.wwCats = l("wwCats")
        cfg = c
    }

    @discardableResult
    func set(_ c: NotiCfg) -> NotiCfg {
        var o = Noti.raw()
        o["on"] = c.on
        o["myComment"] = c.myComment
        o["maint"] = c.maint
        o["quiet"] = c.quiet
        o["from"] = c.from
        o["to"] = c.to
        o["maintBefore"] = c.maintBefore
        o["maintAgain"] = c.maintAgain
        o["maintAt"] = c.maintAt
        o["boatPlan"] = c.boatPlan
        o["series"] = c.series
        o["krCats"] = c.krCats
        o["wwCats"] = c.wwCats
        if let d = try? JSONSerialization.data(withJSONObject: o), let s = String(data: d, encoding: .utf8) {
            UserDefaults.standard.set(s, forKey: Noti.KEY)
        }
        cfg = c
        after.forEach { $0() }
        return c
    }

    // ── 구독 · 관심 (옛 앱 notiCatKey · notiSubOn · notiCatOn)
    nonisolated static func cats(_ c: NotiCfg, _ kind: String) -> [String] { kind == "ww" ? c.wwCats : c.krCats }
    nonisolated static func withCats(_ c: NotiCfg, _ kind: String, _ v: [String]) -> NotiCfg {
        var x = c
        if kind == "ww" { x.wwCats = v } else { x.krCats = v }
        return x
    }
    func subOn(_ name: String?) -> Bool {
        let n = (name ?? "").trimmingCharacters(in: .whitespaces)
        return !n.isEmpty && cfg.series.contains(n)
    }
    func catOn(_ kind: String, _ cat: String?) -> Bool {
        let c = (cat ?? "").trimmingCharacters(in: .whitespaces)
        return !c.isEmpty && Noti.cats(cfg, kind).contains(c)
    }

    // 지금 밤 시간인가 (옛 앱 notiQuietNow) — 22:00~06:00 처럼 자정을 넘는 구간이 보통이다
    nonisolated static func quietAt(_ h: Int, _ m: Int, _ c: NotiCfg) -> Bool {
        if !c.quiet { return false }
        func mm(_ v: String) -> Int {
            let a = v.split(separator: ":")
            return (a.count > 0 ? Int(a[0]) ?? 0 : 0) * 60 + (a.count > 1 ? Int(a[1]) ?? 0 : 0)
        }
        let x = h * 60 + m
        let f = mm(c.from)
        let tt = mm(c.to)
        if f == tt { return false }
        return f < tt ? (x >= f && x < tt) : (x >= f || x < tt)
    }

    // ── 항목마다 (옛 앱 maintNotiOn · maintSnoozed)
    nonisolated static func itemOn(_ it: J?) -> Bool { (it?.o["noti"] as? Bool) != false }
    nonisolated static func snoozed(_ it: J?, _ now: Date = Date()) -> Bool {
        guard let s = it?.s("snooze"), !s.isEmpty else { return false }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        guard let d = f.date(from: String(s.prefix(10)) + " 23:59:59") else { return false }
        return now <= d
    }

    // ── 말 (옛 앱 maintBeforeName · maintAgainName · maintWhenText)
    nonisolated static func beforeName(_ n: Int) -> String { n > 0 ? I18n.tsub("{n}일 전", ["n": n]) : I18n.t("당일에만") }
    nonisolated static func againName(_ n: Int) -> String { n > 0 ? I18n.tsub("{n}일마다", ["n": n]) : I18n.t("안 함") }
    nonisolated static func whenText(_ c: NotiCfg) -> String {
        [beforeName(c.maintBefore), I18n.t("당일"), againName(c.maintAgain), c.maintAt].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // 알림 허락 — 사람이 켜겠다고 한 그 순간에만 청한다 (옛 앱 notiAsk)
    static func ask() async -> String {
        let c = UNUserNotificationCenter.current()
        let st = await c.notificationSettings()
        switch st.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return "granted"
        case .denied: return "denied"
        default: break
        }
        let ok = (try? await c.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        return ok ? "granted" : "denied"
    }
}

/*
 * 시각 칸 — 옛 앱 hm · hmParse · hmType · hmSay 그대로.
 *   ★ 바늘시계를 쓰지 않는다. 숫자 자판으로 네 자리를 치고, 친 것을 말로 되비친다 (사장님 지적, 4.128).
 */
enum Hm {
    static func norm(_ v: String?) -> String {
        let s = (v ?? "").trimmingCharacters(in: .whitespaces)
        guard let r = s.range(of: "^(\\d{1,2})\\s*[:시]?\\s*(\\d{1,2})$", options: .regularExpression) else { return v ?? "" }
        let x = String(s[r])
        let digits = x.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
        guard digits.count == 2 else { return v ?? "" }
        let h = min(23, Int(digits[0]) ?? 0)
        let mi = min(59, Int(digits[1]) ?? 0)
        return String(format: "%02d:%02d", h, mi)
    }
    // nil = 잘못 친 것, "" = 비운 것
    static func parse(_ v: String?) -> String? {
        let d = (v ?? "").filter { $0.isASCII && $0.isNumber }
        if d.isEmpty { return "" }
        let h = d.count <= 2 ? Int(d) ?? -1 : Int(d.dropLast(2)) ?? -1
        let m = d.count <= 2 ? 0 : Int(d.suffix(2)) ?? -1
        if !(0...23).contains(h) || !(0...59).contains(m) { return nil }
        return String(format: "%02d:%02d", h, m)
    }
    static func type(_ v: String) -> String {
        let d = String(v.filter { $0.isASCII && $0.isNumber }.prefix(4))
        return d.count > 2 ? String(d.prefix(2)) + ":" + String(d.dropFirst(2)) : d
    }
    static func say(_ v: String?) -> String {
        let s = norm(v)
        guard s.range(of: "^\\d{2}:\\d{2}$", options: .regularExpression) != nil else { return "" }
        if I18n.lang() == "ru" { return "" }
        let hh = Int(s.prefix(2)) ?? 0
        let mm = Int(s.suffix(2)) ?? 0
        var h = hh % 12
        if h == 0 { h = 12 }
        let arg: [String: Any] = ["h": h, "m": String(format: "%02d", mm)]
        if hh == 0 { return mm == 0 ? I18n.t("밤 12시") : I18n.tsub("밤 12시 {m}분", arg) }
        if hh == 12 { return mm == 0 ? I18n.t("낮 12시") : I18n.tsub("낮 12시 {m}분", arg) }
        let pm = hh >= 12
        return mm == 0 ? I18n.tsub(pm ? "오후 {h}시" : "오전 {h}시", arg)
            : I18n.tsub(pm ? "오후 {h}시 {m}분" : "오전 {h}시 {m}분", arg)
    }
}
