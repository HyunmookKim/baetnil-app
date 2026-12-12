import Foundation
import Combine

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
    // ── 엔진 시간 (옛 앱 runOn · runAt · runMins · voyDay · voyOutMs · engHoursSince · engineHours)
    struct VR: @unchecked Sendable { var voy: [J] = []; var runs: [J] = [] }
    nonisolated(unsafe) private static let DAY = try! NSRegularExpression(pattern: "^\\d{4}-\\d{2}-\\d{2}$")
    nonisolated(unsafe) private static let HM = try! NSRegularExpression(pattern: "^\\d{2}:\\d{2}$")
    private static func full(_ re: NSRegularExpression, _ s: String) -> Bool { re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
    static func isDay(_ s: String?) -> Bool { guard let s else { return false }; return full(DAY, s) }
    static func isHM(_ s: String?) -> Bool { guard let s else { return false }; return full(HM, s) }
    // 옛 앱 hm — 「9:5」·「9시 5」 를 「09:05」 로. 못 읽으면 받은 그대로
    static func hm(_ v: String?) -> String {
        let x = (v ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let re = try? NSRegularExpression(pattern: "^(\\d{1,2})\\s*[:시]?\\s*(\\d{1,2})$"),
              let m = re.firstMatch(in: x, range: NSRange(x.startIndex..., in: x)),
              let r1 = Range(m.range(at: 1), in: x), let r2 = Range(m.range(at: 2), in: x) else { return v ?? "" }
        let h = min(23, Int(x[r1]) ?? 0), mi = min(59, Int(x[r2]) ?? 0)
        return String(format: "%02d:%02d", h, mi)
    }
    // 옛 앱 parseFloat — 앞에 붙은 숫자만 읽는다
    static func pf(_ o: J?, _ k: String) -> Double? {
        guard let v = o?.o[k], !(v is NSNull) else { return nil }
        if let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { let d = n.doubleValue; return d.isFinite ? d : nil }
        guard let s0 = v as? String else { return nil }
        let s = s0.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let re = try? NSRegularExpression(pattern: "^[+-]?(\\d+\\.?\\d*|\\.\\d+)([eE][+-]?\\d+)?"),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range, in: s) else { return nil }
        return Double(s[r])
    }
    static func pfo(_ o: [String: Any]?, _ k: String) -> Double? { o.flatMap { pf(J(o: $0), k) } }
    // 옛 앱 parseInt
    static func pi(_ o: J?, _ k: String) -> Int? { pf(o, k).map { $0 < 0 ? Int($0.rounded(.up)) : Int($0.rounded(.down)) } }
    // 날짜·시각 → 때(ms). 이 기기의 시간대로 (옛 앱 new Date(d + 'T' + t + ':00'))
    static func ms(_ d: String, _ tm: String) -> Double? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone.current; f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: d + " " + tm).map { ($0.timeIntervalSince1970 * 1000).rounded() }
    }
    static func nowMs() -> Double { (Date().timeIntervalSince1970 * 1000).rounded() }
    static func runOn(_ r: J?) -> Bool { r?.b("on") == true }
    // 옛 앱 runAt — 켠 때 · 끈 때를 진짜 시각으로
    static func runAt(_ date: String?, _ time: String?) -> Double? {
        let d = date ?? "", t2 = hm(time ?? "")
        guard isDay(d), isHM(t2) else { return nil }
        return ms(d, t2)
    }
    // 옛 앱 runMins — 돌고 있으면 지금까지, 껐으면 켠 때~끈 때
    static func runMins(_ r: J?, _ now: Double = nowMs()) -> Double? {
        guard let a = runAt(r?.s("date"), r?.s("time")) else { return nil }
        if runOn(r) { return max(0, ((now - a) / 60000).rounded()) }
        let ed = (r?.s("endDate") ?? "").isEmpty ? r?.s("date") : r?.s("endDate")
        guard let b = runAt(ed, r?.s("endTime")) else { return nil }
        var m = ((b - a) / 60000).rounded()
        if m < 0 && (r?.s("endDate") ?? "").isEmpty { m += 1440 }
        return m >= 0 ? m : nil
    }
    // 옛 앱 voyDay · voyOutMs
    static func voyDay(_ v: String?) -> String { let x = (v ?? "").trimmingCharacters(in: .whitespacesAndNewlines); return isDay(x) ? x : "" }
    static func voyOutMs(_ v: J?) -> Double? {
        guard let v, !voyDay(v.s("date")).isEmpty, !(v.s("timeOut") ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let t2 = hm(v.s("timeOut")); if t2.isEmpty { return nil }
        return ms(voyDay(v.s("date")), t2)
    }
    struct EH { let total: Double; let voyage: Double; let run: Double }
    // 옛 앱 engineHours — 항해일지 엔진 시간 + 엔진만 가동 (돌고 있는 것도 지금까지 센다)
    static func engineHours(_ vr: VR, _ now: Double = nowMs()) -> EH {
        let v = vr.voy.reduce(0.0) { $0 + (pf($1, "engineH") ?? 0) }
        let r = vr.runs.reduce(0.0) { $0 + (runOn($1) ? (runMins($1, now) ?? 0) / 60 : (pf($1, "hours") ?? 0)) }
        return EH(total: v + r, voyage: v, run: r)
    }
    // 옛 앱 engHoursSince — 그날(완료 처리를 누른 날이면 누른 때) 뒤로 엔진을 몇 시간 돌렸나
    static func engHoursSince(_ vr: VR, _ dayISO: String?, _ atMs: Double?) -> Double? {
        let day = String((dayISO ?? "").prefix(10))
        guard isDay(day), let gn = ms(day, "00:00") else { return nil }
        var from = gn
        if let a = atMs, a >= gn, a < gn + 86_400_000 { from = a }
        var h = 0.0
        for v in vr.voy {
            let d = voyDay(v.s("date")); if d.isEmpty { continue }
            guard let out = voyOutMs(v) ?? ms(d, "00:00") else { continue }
            if out >= from { h += pf(v, "engineH") ?? 0 }
        }
        for r in vr.runs {
            let date = r.s("date") ?? ""
            let nal = isDay(date) ? ms(date, "00:00") : nil
            guard let a = runAt(r.s("date"), r.s("time")) ?? nal else { continue }
            if a < from { continue }
            h += runOn(r) ? (runMins(r) ?? 0) / 60 : (pf(r, "hours") ?? 0)
        }
        return (h * 10).rounded() / 10
    }
    // 옛 앱 mHoursUsed · mHourLeft · mHasMonths
    static func mHoursUsed(_ it: J, _ vr: VR) -> Double? {
        guard let l = it.s("lastDate"), !l.isEmpty else { return nil }
        return engHoursSince(vr, l, pf(it, "lastAt"))
    }
    static func mHourLeft(_ it: J, _ vr: VR) -> Double? {
        guard let per = pf(it, "hrs"), per > 0, let used = mHoursUsed(it, vr) else { return nil }
        return per - used
    }
    static func mHasMonths(_ it: J) -> Bool { (pi(it, "months") ?? 0) > 0 }

    struct MS { let k: String; let days: Int?; let next: Date?; var hrsLeft: Double? = nil; var text: String = "" }
    // 옛 앱 Math.round
    static func jsRound(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
    // 옛 앱 mStatus — 달력과 엔진 시간, 먼저 오는 쪽. 글자(t)까지 여기서 짓는다
    static func mStatus(_ it: J, _ vr: VR = VR()) -> MS {
        let ts = { (k: String, n: Int) in I18n.tsub(k, ["n": n]) }
        let hl = mHourLeft(it, vr)
        let last = (it.s("lastDate") ?? "").isEmpty ? nil : it.s("lastDate")
        if (last == nil || !mHasMonths(it)) && hl == nil { return MS(k: "none", days: nil, next: nil, text: I18n.t("미기록")) }
        var days: Int? = nil; var nd: Date? = nil
        if let last, mHasMonths(it) {
            nd = addPeriod(last, pi(it, "months") ?? 0, (it.s("unit") ?? "").isEmpty ? "m" : it.s("unit")!)
            // 옛 앱 Math.floor((nd - new Date())/864e5) — nd 는 그날 0시
            if let x = nd { days = Int((x.timeIntervalSince(Date()) / 86400).rounded(.down)) }
        }
        guard let d = days else {
            let h = hl!
            if h < 0 { return MS(k: "late", days: nil, next: nil, hrsLeft: h, text: ts("{n}시간 지남", jsRound(-h))) }
            if h <= 20 { return MS(k: "soon", days: nil, next: nil, hrsLeft: h, text: ts("{n}시간 남음", jsRound(h))) }
            return MS(k: "ok", days: nil, next: nil, hrsLeft: h, text: ts("{n}시간 남음", jsRound(h)))
        }
        let cal = d < 0 ? MS(k: "late", days: d, next: nd, text: ts("{n}일 지남", -d))
            : d <= soonDays(it) ? MS(k: "soon", days: d, next: nd, text: ts("{n}일 남음", d))
            : MS(k: "ok", days: d, next: nd, text: ts("{n}일 남음", d))
        guard let h = hl else { return cal }
        let tm = h < 0 ? MS(k: "late", days: d, next: nd, hrsLeft: h, text: ts("{n}시간 지남", jsRound(-h)))
            : h <= 20 ? MS(k: "soon", days: d, next: nd, hrsLeft: h, text: ts("{n}시간 남음", jsRound(h)))
            : MS(k: "ok", days: d, next: nd, hrsLeft: h, text: ts("{n}시간 남음", jsRound(h)))
        let rank = ["late": 0, "soon": 1, "ok": 2, "none": 3]
        if rank[tm.k] != rank[cal.k] { return rank[tm.k]! < rank[cal.k]! ? tm : cal }
        return h <= Double(d) ? tm : cal
    }
    // 옛 앱 mStatus 의 next — 다음 할 날 (달력이 이 날에 올린다)
    static func mNext(_ it: J) -> Date? {
        let months = pi(it, "months") ?? 0
        guard let last = it.s("lastDate"), !last.isEmpty, months > 0 else { return nil }
        return addPeriod(last, months, (it.s("unit") ?? "").isEmpty ? "m" : it.s("unit")!)
    }
    // 옛 앱 durText — 0.8 시간은 48분
    static func durText(_ h: Double?) -> String {
        guard let h, h.isFinite, h >= 0 else { return "" }
        let m = jsRound(h * 60), hh = m / 60, mm = m % 60
        if hh > 0 && mm > 0 { return I18n.tsub("{h}시간 {m}분", ["h": hh, "m": mm]) }
        if hh > 0 { return I18n.tsub("{h}시간", ["h": hh]) }
        return I18n.tsub("{m}분", ["m": mm])
    }
    // 소수 한 자리 — 옛 앱 Math.round(x*10)/10 를 글로 (정수면 소수점 없이)
    static func n1(_ x: Double) -> String { let r = (x * 10).rounded() / 10; return r == r.rounded() ? String(Int(r)) : String(r) }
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

// 지금 배의 항해일지 · 엔진 가동 — 정기점검 상태 · 오늘 화면 · 연료 화면이 같이 읽는다 (안드로이드 Logic.vrFlow)
@MainActor
final class VRHub: ObservableObject {
    static let shared = VRHub()
    @Published var vr = Logic.VR()
    private let voy = RecList()
    private let runs = RecList()
    private var bag: Set<AnyCancellable> = []
    private init() {
        voy.$rows.combineLatest(runs.$rows).sink { [weak self] a, b in
            MainActor.assumeIsolated { self?.vr = Logic.VR(voy: a, runs: b) }
        }.store(in: &bag)
        Store.shared.$cur.combineLatest(Store.shared.$boats).sink { [weak self] _, _ in
            Task { @MainActor in self?.watch() }
        }.store(in: &bag)
        watch()
    }
    func watch() { let b = Store.shared.boat?.id; voy.watch(b, "voyage"); runs.watch(b, "runs") }
}
