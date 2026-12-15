import Foundation
import Combine
import UserNotifications

/*
 * 정비 · 점검 기한 알람 — 폰이 스스로 건다 (서버 없음). 옛 앱 MAINT_ALARM_MAX · maintAlarmId · maintAlarmAt ·
 *   maintAlarmPlan · vdocAlarmPlan · maintAlarmClear · maintAlarmSync · maintAlarmSoon · maintAlarmLast 그대로. 안드로이드 Alarm.kt 와 같다.
 * ★ 문 하나(sync)에서 통째로 지우고 다시 건다. 기한이 바뀌거나, 배를 바꾸거나, 설정을 만지면 부른다.
 * ★ 조용히 실패하지 않는다 — 못 걸었으면 왜 못 걸었는지 알림 화면에 적는다 (last).
 * ★ 아이폰은 걸어 둘 수 있는 알림이 64개까지다. 옛 앱처럼 60개에서 자른다.
 */
struct AlarmLast: Equatable {
    var n = 0
    var why = ""
    var at = ""
}

@MainActor
final class Alarm: ObservableObject {
    static let shared = Alarm()
    static let MAX = 60
    private static let PFX = "maint-"     // 우리가 건 것만 지운다 (옛 앱 extra.bt === 'maint')

    @Published var last = AlarmLast()

    struct Plan { let id: Int; let at: Date; let body: String }

    private let maint = RecList()
    private let vdocs = RecList()
    private var bag: Set<AnyCancellable> = []
    private var started = false

    // 알림 번호 — 같은 항목이면 늘 같은 수가 나와야 다시 걸 때 겹치지 않는다 (옛 앱 maintAlarmId)
    nonisolated static func id(_ itemId: String, _ slot: Int) -> Int {
        var h: Int32 = 0
        for u in itemId.utf16 { h = h &* 31 &+ Int32(u) }
        return abs(Int(h) % 200000) * 10 + slot
    }

    nonisolated private static let cal = Calendar.current

    // 그날 몇 시에 울릴까 — 밤 시간에 걸리면 아침(밤이 끝나는 시각)으로 민다 (옛 앱 maintAlarmAt)
    nonisolated static func at(_ day: Date, _ d: NotiCfg) -> Date {
        func hm(_ v: String) -> (Int, Int) {
            let a = v.split(separator: ":")
            return (min(23, max(0, a.count > 0 ? Int(a[0]) ?? 0 : 0)), min(59, max(0, a.count > 1 ? Int(a[1]) ?? 0 : 0)))
        }
        let (hh, mm) = hm(d.maintAt.isEmpty ? "09:00" : d.maintAt)
        let x = cal.date(bySettingHour: hh, minute: mm, second: 0, of: day) ?? day
        if !Noti.quietAt(hh, mm, d) { return x }
        let (th, tm) = hm(d.to.isEmpty ? "06:00" : d.to)
        var y = cal.date(bySettingHour: th, minute: tm, second: 0, of: day) ?? day
        if y <= x { y = cal.date(byAdding: .day, value: 1, to: y) ?? y }
        return y
    }

    private nonisolated static func add(_ d: Date, _ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: d) ?? d }

    // 무엇을 언제 울릴지 (옛 앱 maintAlarmPlan) — ★ 장비는 기한이 없다. 알람에 안 든다
    static func maintPlan(_ now: Date, _ rows: [J], _ vr: Logic.VR, _ d: NotiCfg) -> [Plan] {
        var out: [Plan] = []
        if !d.on || !d.maint { return out }
        for o in rows {
            let iid = o.s("id") ?? ""
            if iid.isEmpty || !(o.s("typ") ?? "").isEmpty { continue }
            if !Noti.itemOn(o) { continue }               // 이 항목은 안 받겠다고 껐다
            if Noti.snoozed(o, now) { continue }          // 미뤄 뒀다
            guard let nx = Logic.mStatus(o, vr).next else { continue }   // 한 번도 안 한 것은 기한이 없다
            let nd = cal.startOfDay(for: nx)
            let nm = o.s("name") ?? ""
            func put(_ day: Date, _ slot: Int, _ body: String) {
                let a = at(day, d)
                if a <= now { return }                    // 지난 시각에는 못 건다
                out.append(Plan(id: id(iid, slot), at: a, body: body))
            }
            if d.maintBefore > 0 { put(add(nd, -d.maintBefore), 0, I18n.tsub("{name} · {n}일 뒤가 기한입니다", ["name": nm, "n": d.maintBefore])) }
            put(nd, 1, I18n.tsub("{name} · 오늘이 기한입니다", ["name": nm]))
            if d.maintAgain > 0 {
                // ★ 기한이 한참 지난 것도 잊히면 안 된다. 「지금 뒤에 오는 것」부터 센다.
                let step = d.maintAgain
                let past = cal.dateComponents([.day], from: nd, to: cal.startOfDay(for: now)).day ?? 0
                let k0 = past > 0 ? past / step + 1 : 1
                for j in 0..<Noti.AGAIN_TIMES { put(add(nd, step * (k0 + j)), 2 + j, I18n.tsub("{name} · 기한이 지났습니다", ["name": nm])) }
            }
        }
        return Array(out.sorted { $0.at < $1.at }.prefix(MAX))
    }

    // 서류 만료 (옛 앱 vdocAlarmPlan) — 정비 알림 스위치를 같이 쓴다
    static func vdocPlan(_ now: Date, _ rows: [J], _ d: NotiCfg) -> [Plan] {
        var out: [Plan] = []
        if !d.on || !d.maint { return out }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        for o in rows {
            let iid = o.s("id") ?? ""
            if iid.isEmpty { continue }
            guard let nd = f.date(from: String((o.s("expiry") ?? "").prefix(10))) else { continue }
            let nm0 = o.s("title") ?? ""
            let nm = nm0.isEmpty ? I18n.t("서류") : nm0
            let b0 = Int(o.n("before") ?? 0)
            let before = b0 > 0 ? b0 : 90
            func put(_ day: Date, _ slot: Int, _ body: String) {
                let a = at(day, d)
                if a <= now { return }
                out.append(Plan(id: id("vdoc:" + iid, slot), at: a, body: body))
            }
            put(add(nd, -before), 0, I18n.tsub("{name} · {n}일 뒤 만료입니다", ["name": nm, "n": before]))
            // 만료가 가까워지면 한 번 더 (기본값의 3분의 1 지점)
            let b1 = max(7, Logic.jsRound(Double(before) / 3))
            put(add(nd, -b1), 1, I18n.tsub("{name} · {n}일 뒤 만료입니다", ["name": nm, "n": b1]))
            put(nd, 2, I18n.tsub("{name} · 오늘 만료입니다", ["name": nm]))
            for j in 0..<Noti.AGAIN_TIMES { put(add(nd, 7 * (j + 1)), 3 + j, I18n.tsub("{name} · 만료되었습니다", ["name": nm])) }
        }
        return out.sorted { $0.at < $1.at }
    }

    // 옛 앱 maintAlarmSync — 통째로 지우고 다시 건다
    @discardableResult
    func sync() async -> AlarmLast {
        let c = UNUserNotificationCenter.current()
        // 전에 걸어 둔 것을 지운다 (우리가 건 것만) — 옛 앱 maintAlarmClear
        let pend = await c.pendingNotificationRequests()
        c.removePendingNotificationRequests(withIdentifiers: pend.map { $0.identifier }.filter { $0.hasPrefix(Alarm.PFX) })
        let now = Date()
        let cfg = Noti.shared.cfg
        let b = Store.shared.boat?.id
        let m = b.map { Store.shared.allRecs($0, "maint") } ?? []
        let v = b.map { Store.shared.allRecs($0, "vdocs") } ?? []
        // ★ 정비와 서류를 한 길로 내보낸다
        let plan = Array((Alarm.maintPlan(now, m, VRHub.shared.vr, cfg) + Alarm.vdocPlan(now, v, cfg)).sorted { $0.at < $1.at }.prefix(Alarm.MAX))
        var why = ""
        for p in plan {
            let ct = UNMutableNotificationContent()
            ct.title = I18n.t("정비 · 점검")
            ct.body = p.body
            ct.sound = .default
            let dc = Alarm.cal.dateComponents([.year, .month, .day, .hour, .minute], from: p.at)
            let rq = UNNotificationRequest(identifier: Alarm.PFX + String(p.id), content: ct, trigger: UNCalendarNotificationTrigger(dateMatching: dc, repeats: false))
            do { try await c.add(rq) } catch { why = String(error.localizedDescription.prefix(120)) }
        }
        last = why.isEmpty ? AlarmLast(n: plan.count, why: "", at: News.isoNow()) : AlarmLast(n: 0, why: why, at: "")
        return last
    }

    // 저장할 때마다 바로 걸면 한 번 저장에 여러 번 돈다. 조금 모았다가 한 번만 건다 (옛 앱 maintAlarmSoon)
    func start() {
        if started { return }
        started = true
        Store.shared.$cur.combineLatest(Store.shared.$boats).sink { [weak self] _, _ in
            Task { @MainActor in self?.watch() }
        }.store(in: &bag)
        maint.$rows.combineLatest(vdocs.$rows, VRHub.shared.$vr.map { _ in 0 }, Noti.shared.$cfg)
            .debounce(for: .milliseconds(900), scheduler: RunLoop.main)
            .sink { [weak self] _ in Task { @MainActor in await self?.sync() } }
            .store(in: &bag)
        watch()
    }
    private func watch() {
        let b = Store.shared.boat?.id
        maint.watch(b, "maint")
        vdocs.watch(b, "vdocs")
    }
}
