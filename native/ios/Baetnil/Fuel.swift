import Foundation

// ★ 연료 셈 — 옛 앱 fuelAt · fuelUses · fuelHoursIn · fuelLegacyAt · fuelEvents · fuelSplit · fuelModel ·
//   fuelRate · fuelLeft · fuelSet · fuelLphSet · fuelMarkRaw · fuelMark · fuelHow · fuelSinceFull · ehSince · ehTotal 을 그대로.
//   (옛 앱 5.24 「기록이 빠져도 잔량이 맞게」 — 진짜 양을 아는 때마다 잔량을 다시 맞추고 소비율을 다시 잰다)
//   안드로이드 Fuel.kt 와 같다.
enum Fuel {
    struct Use { let s: Double; let e: Double; let h: Double; let idle: Bool }
    struct Hrs { let all: Double; let idle: Double }
    struct Ev {
        let ms: Double; let k: String; let kind: String
        var level: Double? = nil; var liters: Double = 0
        var rec: J? = nil; var date: String = ""; var time: String = ""; var gauge: String = ""; var legacy: Bool = false
    }
    final class Seg {
        let from: Ev; let to: Ev; let used: Double?; let h: Double; let hIdle: Double; let added: Double; let before: Double?
        var lph: Double? = nil
        var pred: Double? = nil
        var diff: Double? = nil
        init(_ from: Ev, _ to: Ev, _ used: Double?, _ h: Double, _ hIdle: Double, _ added: Double, _ before: Double?) {
            self.from = from; self.to = to; self.used = used; self.h = h; self.hIdle = hIdle; self.added = added; self.before = before
        }
    }
    struct Split { let voy: Double; let idle: Double }
    struct Left {
        let left: Double; let used: Double; let since: Double; let added: Double; let from: String; let time: String
        let fromKind: String; let rate: Double?; let mine: Bool; let gauge: String
    }
    struct Model {
        let segs: [Seg]; let good: [Seg]; let recent: [Seg]; let rate: Double?; let split: Split?
        let safe: Double?; let use: Double?; let left: Left?; let last: Ev?; let tank: Double; let uses: [Use]; let now: Double
        let events: [Ev]
        func H(_ a: Double, _ b: Double) -> Hrs { Fuel.hoursIn(uses, a, b) }
    }

    // 옛 앱 boatSpec('fuelTank') — 모르면 0
    static func tank(_ boat: J?) -> Double { let t = Logic.pfo(boat?.o["spec"] as? [String: Any], "fuelTank") ?? 0; return t > 0 ? t : 0 }
    // 옛 앱 fuelSet · fuelLphSet · fuelHow
    static func set(_ boat: J?) -> J { J(o: boat?.o["fuelSet"] as? [String: Any] ?? [:]) }
    static func lphSet(_ boat: J?) -> Double? { Logic.pf(set(boat), "lph").flatMap { $0 > 0 ? $0 : nil } }
    static func how(_ boat: J?) -> String { set(boat).s("how") == "gauge" ? "gauge" : "est" }
    // 옛 앱 fuelSetHas — 사람이 적은 것이 있나 (_at 만 있는 빈 껍데기는 아니다)
    static func setHas(_ fs: J?) -> Bool { guard let fs else { return false }; return fs.o.contains { k, v in k != "_at" && !(v is NSNull) } }
    // 옛 앱 fuelSetPut — 고친 때(_at)를 함께 적고 배를 저장한다(뒤에서 올라간다)
    @MainActor static func setPut(_ boat: J, _ o: [String: Any]) {
        var fs = set(boat).o
        for (k, v) in o { fs[k] = v }
        fs["_at"] = Int64(Date().timeIntervalSince1970 * 1000)
        Store.shared.saveBoat(boat.with(["fuelSet": fs]))
    }
    static let GAUGE: [(String, Double)] = [("E", 0), ("1/4", 0.25), ("1/2", 0.5), ("3/4", 0.75), ("F", 1)]
    static func gaugeShow(_ g: String?) -> String { ["E": "E", "1/4": "¼", "1/2": "½", "3/4": "¾", "F": "F"][g ?? ""] ?? "" }
    static let IDLE = ["충전"]
    // 지금 배의 탱크 용량 — 연료 화면이 채워 둔다 (잔량 확인 창이 눈금을 리터로 바꿀 때 쓴다)
    nonisolated(unsafe) static var tankNow = 0.0
    static let RECENT = 3

    static func key(_ f: J?) -> String {
        let t = f?.s("time") ?? ""
        return (f?.s("date") ?? "") + "\u{0}" + (t.isEmpty ? "" : Logic.hm(t)) + "\u{0}" + (f?.s("id") ?? "")
    }

    // 옛 앱 fuelAt — 시각이 없으면 dflt
    static func at(_ dateStr: String?, _ hhmm: String?, _ dflt: String = "00:00") -> Double? {
        let d = String((dateStr ?? "").prefix(10))
        guard Logic.isDay(d) else { return nil }
        var tm = Logic.hm(hhmm ?? "")
        if !Logic.isHM(tm) { tm = dflt }
        return Logic.ms(d, tm)
    }
    private static func tr(_ s: String?) -> String { (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    // 옛 앱 fuelUses — 엔진이 돈 것들 (언제부터 언제까지 몇 시간)
    static func uses(_ voy: [J], _ runs: [J], _ now: Double) -> [Use] {
        var out: [Use] = []
        for v in voy {
            let h = Logic.pf(v, "engineH") ?? 0
            if !(h > 0) { continue }
            let ch = tr(v.s("timeOut")), dc = tr(v.s("timeIn"))
            guard let s = at(v.s("date"), ch.isEmpty ? dc : ch, "23:59") else { out.append(Use(s: now, e: now, h: h, idle: false)); continue }
            var e = s
            if !ch.isEmpty && !dc.isEmpty {
                let dIn = tr(v.s("dateIn"))
                let multi = Logic.isDay(dIn)
                e = (multi ? at(dIn, dc) : at(v.s("date"), dc)) ?? s
                if e < s { e = multi ? s : e + 86_400_000 }
            }
            out.append(Use(s: s, e: e, h: h, idle: false))
        }
        for r in runs {
            guard let s = at(r.s("date"), r.s("time"), "23:59") else { continue }
            let idle = IDLE.contains(r.s("purpose") ?? "")
            if Logic.runOn(r) {
                let h = max(0, (now - s) / 3_600_000)
                if h > 0 { out.append(Use(s: s, e: now, h: h, idle: idle)) }
                continue
            }
            let h = Logic.pf(r, "hours") ?? 0
            if !(h > 0) { continue }
            var e: Double? = tr(r.s("endTime")).isEmpty ? nil : at((r.s("endDate") ?? "").isEmpty ? r.s("date") : r.s("endDate"), r.s("endTime"))
            if let x = e, x < s, (r.s("endDate") ?? "").isEmpty { e = x + 86_400_000 }
            if e == nil || e! < s { e = s + (h * 3_600_000).rounded(.down) }
            out.append(Use(s: s, e: e!, h: h, idle: idle))
        }
        return out
    }

    // 옛 앱 fuelHoursIn — (a, b] 사이에 돈 엔진 시간
    static func hoursIn(_ uses: [Use], _ a: Double, _ b: Double) -> Hrs {
        var all = 0.0, idle = 0.0
        for u in uses {
            var x = 0.0
            if u.e > u.s {
                let ov = min(u.e, b) - max(u.s, a)
                if ov > 0 { x = u.h * ov / (u.e - u.s) }
            } else if u.s > a && u.s <= b { x = u.h }
            all += x; if u.idle { idle += x }
        }
        return Hrs(all: all, idle: idle)
    }

    struct Mark { let left: Double; let hours: Double; let date: String; let at: Double? }
    // 옛 앱 fuelMarkRaw — 옛(4.98~5.23) 「지금 잔량」 하나
    static func markRaw(_ boat: J?) -> Mark? {
        guard let m0 = set(boat).o["mark"] as? [String: Any] else { return nil }
        let m = J(o: m0)
        guard let l = Logic.pf(m, "left"), let h = Logic.pf(m, "hours"), l >= 0 else { return nil }
        return Mark(left: l, hours: h, date: m.s("date") ?? "", at: Logic.pf(m, "at"))
    }

    // 옛 앱 fuelLegacyAt — 옛 「지금 잔량」 이 적힌 때를 그날 안에서 되살린다
    static func legacyAt(_ mk: Mark, _ uses: [Use], _ fuel: [J]) -> Double? {
        let d = String(mk.date.prefix(10))
        guard let d0 = at(d, "00:00") else { return nil }
        let d1 = d0 + 86_400_000 - 60_000
        let hc = { (x: Double) in hoursIn(uses, -Double.greatestFiniteMagnitude, x).all }
        let goal = mk.hours
        var atMs: Double
        if hc(d0) >= goal - 1e-6 { atMs = d0 }
        else if hc(d1) < goal - 1e-6 { atMs = d1 }
        else {
            var lo = d0, hi = d1, i = 0
            while i < 40 && hi - lo > 30_000 { let mid = ((lo + hi) / 2).rounded(.down); if hc(mid) >= goal - 1e-6 { hi = mid } else { lo = mid }; i += 1 }
            atMs = hi
        }
        for f in fuel {
            if f.s("kind") == "level" || !((Logic.pf(f, "liters") ?? 0) > 0) { continue }
            if String((f.s("date") ?? "").prefix(10)) != d { continue }
            if let x = at(f.s("date"), f.s("time"), "00:00"), x - 60_000 < atMs { atMs = x - 60_000 }
        }
        return (atMs / 60_000).rounded() * 60_000
    }

    // 옛 앱 fuelEvents — 진짜 양을 아는 때와 부분 주유를 때 순서로
    static func events(_ boat: J?, _ fuel: [J], _ uses: [Use]) -> [Ev] {
        let tank = Fuel.tank(boat)
        var ev: [Ev] = []
        for f in fuel {
            guard let date = f.s("date"), !date.isEmpty, let ms = at(date, f.s("time"), "00:00") else { continue }
            if f.s("kind") == "level" {
                guard let l = Logic.pf(f, "level"), l >= 0 else { continue }
                ev.append(Ev(ms: ms, k: key(f), kind: "level", level: tank > 0 ? min(tank, l) : l, rec: f, date: String(date.prefix(10)),
                             time: Logic.hm(f.s("time") ?? ""), gauge: f.s("gauge") ?? ""))
                continue
            }
            let l = Logic.pf(f, "liters") ?? 0
            if !(l > 0) { continue }
            if f.b("full") {
                ev.append(Ev(ms: ms, k: key(f), kind: "full", level: tank > 0 ? tank : nil, liters: l, rec: f, date: String(date.prefix(10)), time: Logic.hm(f.s("time") ?? "")))
            } else {
                ev.append(Ev(ms: ms, k: key(f), kind: "part", liters: l, rec: f))
            }
        }
        if let mk = markRaw(boat), let atMs = mk.at ?? legacyAt(mk, uses, fuel) {
            ev.append(Ev(ms: atMs, k: "", kind: "level", level: tank > 0 ? min(tank, mk.left) : mk.left, date: mk.date, legacy: true))
        }
        return ev.enumerated().sorted { a, b in
            a.element.ms != b.element.ms ? a.element.ms < b.element.ms : a.element.k != b.element.k ? a.element.k < b.element.k : a.offset < b.offset
        }.map(\.element)
    }

    // 옛 앱 fuelSplit — 충전(공회전)과 항해를 따로 (최소제곱)
    static func split(_ segs: [Seg]) -> Split? {
        let s = segs.filter { $0.lph != nil }
        if s.count < 3 { return nil }
        var suu = 0.0, sui = 0.0, sii = 0.0, syu = 0.0, syi = 0.0, hu = 0.0, hi = 0.0
        for x in s {
            let u = x.h - x.hIdle, i = x.hIdle, y = x.used ?? 0
            suu += u * u; sui += u * i; sii += i * i; syu += y * u; syi += y * i; hu += u; hi += i
        }
        if hu < 3 || hi < 3 { return nil }
        let det = suu * sii - sui * sui
        if !(det > 0.05 * suu * sii) { return nil }
        let a = (syu * sii - syi * sui) / det, b = (syi * suu - syu * sui) / det
        if !(a > 0) || !(b > 0) || !(b < a) { return nil }
        return Split(voy: a, idle: b)
    }

    // 옛 앱 fuelModel — 연료 셈은 여기 한 곳에서 한다
    static func model(_ boat: J?, _ voy: [J], _ runs: [J], _ fuel: [J], _ now: Double = Logic.nowMs()) -> Model {
        let tank = Fuel.tank(boat)
        let uses = Fuel.uses(voy, runs, now)
        let H = { (a: Double, b: Double) in hoursIn(uses, a, b) }
        let mine = lphSet(boat)
        var segs: [Seg] = [], good: [Seg] = []
        var cur: Ev? = nil
        var added = 0.0
        let evs = events(boat, fuel, uses)
        for ev in evs {
            if ev.kind == "part" { if cur != nil { added += ev.liters }; continue }
            if let c = cur {
                let before: Double? = ev.kind == "full" ? (tank > 0 ? max(0, tank - ev.liters) : nil) : ev.level
                var used: Double? = nil
                if c.kind == "full" && ev.kind == "full" && !(tank > 0) { used = added + ev.liters }
                else if let cl = c.level, let bf = before { used = cl + added - bf }
                let hh = H(c.ms, ev.ms)
                let seg = Seg(c, ev, used, hh.all, hh.idle, added, before)
                let ap = Array(good.suffix(RECENT))
                let apRate: Double? = mine ?? (ap.isEmpty ? nil : ap.reduce(0.0) { $0 + ($1.used ?? 0) } / ap.reduce(0.0) { $0 + $1.h })
                if let r = apRate, let cl = c.level, let bf = before {
                    let p = max(0, cl + added - r * hh.all)
                    seg.pred = p; seg.diff = bf - p
                }
                if let u = used, u > 0, hh.all > 0.1 { seg.lph = u / hh.all; good.append(seg) }
                segs.append(seg)
            }
            cur = ev; added = 0
        }
        let recent = Array(good.suffix(RECENT))
        let rate: Double? = recent.isEmpty ? nil : recent.reduce(0.0) { $0 + ($1.used ?? 0) } / recent.reduce(0.0) { $0 + $1.h }
        let sp = split(Array(good.suffix(6)))
        let most: Double? = recent.isEmpty ? nil : recent.map { $0.lph ?? 0 }.max()
        let safe: Double? = mine ?? (rate == nil ? nil : max(sp?.voy ?? rate!, most ?? 0))
        let use = mine ?? rate
        var left: Left? = nil
        if tank > 0, let r = cur, let rl = r.level {
            let since = H(r.ms, now)
            let after = added
            var used = 0.0
            var rateUsed: Double? = nil
            if let m = mine { used = since.all * m; rateUsed = m }
            else if let s = sp { used = (since.all - since.idle) * s.voy + since.idle * s.idle; rateUsed = rate }
            else if let rt = rate { used = since.all * rt; rateUsed = rt }
            if rateUsed != nil || r.kind == "level" {
                left = Left(left: max(0, min(tank, rl + after - used)), used: used, since: since.all, added: after, from: r.date, time: r.time,
                            fromKind: r.kind, rate: rateUsed, mine: r.kind == "level", gauge: r.gauge)
            }
        }
        return Model(segs: segs, good: good, recent: recent, rate: rate, split: sp, safe: safe, use: use, left: left, last: cur,
                     tank: tank, uses: uses, now: now, events: evs)
    }

    // 옛 앱 fuelMark — 지금 잔량 셈이 사람이 확인한 양에서 시작하면 그 확인
    struct MarkNow { let left: Double; let date: String; let time: String; let gauge: String; let legacy: Bool; let rec: J? }
    static func mark(_ m: Model) -> MarkNow? {
        guard let r = m.last, r.kind == "level" else { return nil }
        return MarkNow(left: r.level ?? 0, date: r.date, time: r.time, gauge: r.gauge, legacy: r.legacy, rec: r.rec)
    }
    // 옛 앱 fuelHoursLeft — 최근 구간 가운데 가장 많이 쓴 값으로
    static func hoursLeft(_ m: Model) -> Double? { guard let l = m.left, let s = m.safe, s > 0 else { return nil }; return l.left / s }

    struct Since { let h: Double; let date: String; let added: Double }
    // 옛 앱 fuelSinceFull — 마지막 만탱크 뒤로 몇 시간, 그 뒤 더 넣은 기름
    static func sinceFull(_ m: Model) -> Since? {
        guard let f = m.events.last(where: { $0.kind == "full" }) else { return nil }
        let h = m.H(f.ms, m.now).all
        if !(h >= 0) { return nil }
        let more = m.events.filter { $0.kind == "part" && $0.ms > f.ms }.reduce(0.0) { $0 + $1.liters }
        return Since(h: h, date: f.date, added: more)
    }

    // 옛 앱 ehFrom · ehSince — 「만탱크 후 / 주유 후 / 직접 입력」 (기기에, 배마다)
    static func ehFromKey(_ boatId: String?) -> String { "bt_ehfrom@" + (boatId ?? "") }
    static func ehFrom(_ boatId: String?) -> (k: String, d: String) {
        if let s = UserDefaults.standard.string(forKey: ehFromKey(boatId)) {
            let o = J(o: JSONText.obj(s))
            if o.s("k") == "fuel" || (o.s("k") == "date" && Logic.isDay(o.s("d"))) { return (o.s("k") ?? "full", o.s("d") ?? "") }
        }
        return ("full", "")
    }
    static func ehFromName(_ o: (k: String, d: String)) -> String {
        switch o.k {
        case "fuel": return I18n.t("주유 후 가동")
        case "date": return I18n.tsub("{d} 이후 가동", ["d": o.d])
        default: return I18n.t("만탱크 후 가동")
        }
    }
    static func ehSince(_ m: Model, _ o: (k: String, d: String)) -> Since? {
        if o.k == "full" { return sinceFull(m) }
        var ms: Double? = nil
        var date = ""
        if o.k == "fuel" {
            for ev in m.events where ev.kind == "full" || ev.kind == "part" { ms = ev.ms; date = ev.rec?.s("date") ?? ev.date }
        } else if let x = Logic.ms(o.d, "00:00") { ms = x; date = o.d }
        guard let from = ms else { return nil }
        let h = m.H(from, m.now).all
        return h >= 0 ? Since(h: h, date: date, added: 0) : nil
    }
    // 옛 앱 ehTot · ehFirstDay · ehTotal — 「전체 / 직접 입력」
    static func ehTotKey(_ boatId: String?) -> String { "bt_ehtot@" + (boatId ?? "") }
    static func ehTot(_ boatId: String?) -> String? {
        guard let s = UserDefaults.standard.string(forKey: ehTotKey(boatId)) else { return nil }
        let o = J(o: JSONText.obj(s))
        return o.s("k") == "date" && Logic.isDay(o.s("d")) ? o.s("d") : nil
    }
    static func ehFirstDay(_ vr: Logic.VR) -> String {
        var f = ""
        let see = { (d0: String?) in let d = String((d0 ?? "").prefix(10)); if Logic.isDay(d) && (f.isEmpty || d < f) { f = d } }
        for v in vr.voy where (Logic.pf(v, "engineH") ?? 0) > 0 { see(v.s("date")) }
        for r in vr.runs where (Logic.pf(r, "hours") ?? 0) > 0 || Logic.runOn(r) { see(r.s("date")) }
        return f
    }
    struct Tot { let h: Double; let name: String; let sub: String }
    static func ehTotal(_ vr: Logic.VR, _ d: String?) -> Tot {
        if let d {
            let h = Logic.engHoursSince(vr, d, nil) ?? 0
            return Tot(h: h > 0 ? h : 0, name: I18n.tsub("{d} 이후 가동", ["d": d]), sub: "")
        }
        let f = ehFirstDay(vr)
        return Tot(h: Logic.engineHours(vr).total, name: I18n.t("총 가동시간"), sub: f.isEmpty ? "" : I18n.tsub("{d}부터", ["d": f]))
    }

    // 옛 앱 fuelLevelAdd — 잔량 확인을 하나 쌓는다 (주유 기록 옆에)
    @MainActor static func levelAdd(_ n: Double, _ gauge: String) {
        Store.shared.put("fuel", J(o: ["id": Store.newId(), "kind": "level", "date": today(), "time": nowHM(),
                                       "level": n, "gauge": gauge, "liters": "", "full": false, "cost": "", "note": ""]))
    }
}
