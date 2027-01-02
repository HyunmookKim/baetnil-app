import SwiftUI

// ★ 옛 앱 항해일지 출발 · 도착 칸 (legRow 43297 · departNow · arriveNow · voyResume · voyDateIn ·
//   wxLine · wxCapture · posLine · posHere · posStampTime · posPick · posClear · sailHours · engineHoursFromLogs) 그대로.
//   안드로이드 LegUi.kt 와 같다. 중간 기록(log:<번호>)도 같은 날씨 · 좌표 줄을 쓴다 (옛 logRows · posOf · posPut · wxCapture 의 log: 갈래).
@MainActor
enum Leg {
    private static func hm(_ s: String?) -> (Int, Int)? {
        let t = (s ?? "").trimmingCharacters(in: .whitespaces)
        guard let r = t.range(of: "^\\d{1,2}:\\d{2}", options: .regularExpression) else { return nil }
        let p = t[r].split(separator: ":")
        guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]), h < 24, m < 60 else { return nil }
        return (h, m)
    }
    private static func day(_ s: String?) -> DateComponents? {
        let t = String((s ?? "").trimmingCharacters(in: .whitespaces).prefix(10))
        let p = t.split(separator: "-")
        guard t.count == 10, p.count == 3, let y = Int(p[0]), let mo = Int(p[1]), let d = Int(p[2]) else { return nil }
        return DateComponents(year: y, month: mo, day: d)
    }
    private static func ms(_ d: DateComponents, _ t: (Int, Int)) -> Double? {
        var c = d; c.hour = t.0; c.minute = t.1
        return Calendar.current.date(from: c).map { $0.timeIntervalSince1970 * 1000 }
    }
    static func outMs(_ o: J) -> Double? { guard let d = day(o.s("date")), let t = hm(o.s("timeOut")) else { return nil }; return ms(d, t) }
    // 옛 voyInMs
    static func inMs(_ o: J) -> Double? {
        guard let d = day(o.s("date")), let tin = hm(o.s("timeIn")) else { return nil }
        let a = outMs(o)
        if let di = day(o.s("dateIn")), let x = ms(di, tin), a == nil || x >= a! { return x }
        guard let x = ms(d, tin) else { return nil }
        if let a, x < a { return x + 86_400_000 }      // 자정을 넘긴 항해
        return x
    }
    static func multiDay(_ o: J) -> Bool {
        let a = String((o.s("dateIn") ?? "").prefix(10)), b = String((o.s("date") ?? "").prefix(10))
        return !a.isEmpty && a != b
    }
    private static func r1(_ v: Double) -> Double { (v * 10).rounded() / 10 }
    // 옛 sailHours
    static func sailHours(_ o: J) -> Double? {
        if multiDay(o), let a = outMs(o), let b = inMs(o), b >= a { return r1((b - a) / 3_600_000) }
        guard let a = hm(o.s("timeOut")), let b = hm(o.s("timeIn")) else { return nil }
        var d = Double((b.0 * 60 + b.1) - (a.0 * 60 + a.1)) / 60
        if d < 0 { d += 24 }
        return r1(d)
    }
    // ── 중간 기록 (옛 LOG_KINDS_COMMON · LOG_KINDS_BY_TYPE · SAIL_ENGINE · logEngine · logKinds · isFishing)
    private static let LOG_COMMON = ["엔진ON", "엔진OFF", "기항", "묘박", "급유", "고장", "관측", "기타"]
    private static let LOG_BY_TYPE: [String: [String]] = ["sail": ["세일 올림", "세일 내림", "리프"], "power": [], "fishing": ["포인트", "투망", "양망", "어군탐지"], "other": []]
    // 세일을 올리면 엔진을 끈 것으로, 내리면 켠 것으로 본다 (짐작일 뿐이라 기록마다 직접 켬/끔/그대로를 고를 수 있다)
    static let SAIL_ENGINE: [String: String] = ["세일 올림": "엔진OFF", "세일 내림": "엔진ON"]
    static func logEngine(_ g: J?) -> String {
        guard let g else { return "keep" }
        if let e = g.s("eng"), ["on", "off", "keep"].contains(e) { return e }   // 직접 정한 값이 먼저
        let k = g.s("kind") ?? ""
        if k == "엔진ON" { return "on" }; if k == "엔진OFF" { return "off" }
        switch SAIL_ENGINE[k] { case "엔진ON": return "on"; case "엔진OFF": return "off"; default: return "keep" }
    }
    // 옛 boatType — 배 종류 (MAINT_BY_TYPE 에 없는 종류는 other)
    static func boatType(_ b: J?) -> String { let t = typeBase(b?.s("type")); return ["sail", "power", "fishing"].contains(t) ? t : "other" }
    static func logKinds(_ b: J?) -> [String] { (LOG_BY_TYPE[boatType(b)] ?? []) + LOG_COMMON }
    static func logs(_ o: J) -> [J] { o.arr("logs").compactMap { ($0 as? [String: Any]).map { J(o: $0) } } }
    static func logOf(_ o: J, _ id: String) -> J? { logs(o).first { $0.id == id } }
    static func putLog(_ o: J, _ id: String, _ f: (J) -> J) -> J {
        o.with(["logs": o.arr("logs").map { e -> Any in if let g = e as? [String: Any], Val.str(g["id"]) == id { return f(J(o: g)).o }; return e }])
    }
    static func isLog(_ slot: String) -> Bool { slot.hasPrefix("log:") }
    private static func lid(_ slot: String) -> String { String(slot.dropFirst(4)) }
    // 옛 voyLogMs — 중간 기록이 실제로 언제였나 (며칠짜리 항해). 기록을 만든 때(id 앞자리)에 가장 가까운 날을 고른다
    static func logMs(_ o: J, _ g: J?, _ after: Double? = nil) -> Double? {
        guard let a = outMs(o), let tm = hm(g?.s("time")) else { return nil }
        let b = inMs(o)
        let idS = g?.id ?? ""
        let made: Double? = idS.range(of: "^\\d{12,14}", options: .regularExpression).flatMap { Double(idS[$0]) }
        let cal = Calendar.current
        let d0 = cal.startOfDay(for: Date(timeIntervalSince1970: a / 1000))
        let days = Int(ceil(((b ?? a) - d0.timeIntervalSince1970 * 1000) / 86_400_000)) + 1
        var best: Double? = nil
        for k in 0...max(0, days) {
            guard let dk = cal.date(byAdding: .day, value: k, to: d0) else { continue }
            let c = cal.dateComponents([.year, .month, .day], from: dk)
            guard let x = ms(c, tm) else { continue }
            if x < a || (b != nil && x > b!) { continue }
            if let made, made > 0 { if best == nil || abs(x - made) < abs(best! - made) { best = x } }
            else if after == nil || x >= after! { best = x; break }
        }
        return best
    }
    // 옛 engineHoursFromLogs — 중간 기록의 엔진ON/OFF(세일 올림·내림 포함)로 켠 시간을 더한다. 아무 기록도 없으면 내내 켠 것으로 본다
    static func engineHours(_ o: J) -> Double? {
        if multiDay(o) {
            // 옛 engineHoursMultiDay — 셈은 같고 시각 대신 진짜 때(ms)로 센다
            guard let a = outMs(o), let b = inMs(o), b >= a else { return nil }
            var prev = a
            var evs: [(Double, Bool)] = []
            for g in logs(o) {
                let e = logEngine(g); if e == "keep" { continue }
                if let m = logMs(o, g, prev) { prev = m; evs.append((m, e == "on")) }
            }
            evs.sort { $0.0 < $1.0 }
            var on = true, last = a, total = 0.0
            for (t, e) in evs { if on { total += t - last }; on = e; last = t }
            if on { total += b - last }
            return r1(max(0, min(b - a, total) / 3_600_000))
        }
        guard let ta = hm(o.s("timeOut")), let tb = hm(o.s("timeIn")) else { return nil }
        let a = Double(ta.0) + Double(ta.1) / 60, b0 = Double(tb.0) + Double(tb.1) / 60
        let end = b0 < a ? b0 + 24 : b0
        var evs: [(Double, Bool)] = []
        for g in logs(o) {
            let e = logEngine(g); if e == "keep" { continue }        // 엔진을 건드리지 않은 기록은 넘긴다
            guard let tg = hm(g.s("time")) else { continue }
            var t = Double(tg.0) + Double(tg.1) / 60
            if t < a { t += 24 }                                      // 자정 넘김
            evs.append((max(a, min(end, t)), e == "on"))
        }
        evs.sort { $0.0 < $1.0 }
        var on = true, last = a, total = 0.0                          // 출발 시점에는 켜 놓고 나간다
        for (t, e) in evs { if on { total += t - last }; on = e; last = t }
        if on { total += end - last }
        return r1(max(0, min(end - a, total)))
    }
    // 옛 navEngine — 엔진ON/OFF 표시(세일 올림 · 내림은 빼고)로 잰 엔진 시간. 도착도 없고 표시도 없으면 잴 수 없다
    struct NavEng { let h: Double; let marks: Int }
    static func navEngine(_ o: J) -> NavEng? {
        guard let t0 = outMs(o) else { return nil }
        let t1 = inMs(o), md = multiDay(o)
        var marks: [(Double, Bool)] = []
        for g in logs(o) where g.s("kind") == "엔진ON" || g.s("kind") == "엔진OFF" {
            let ms: Double? = md ? logMs(o, g) : day(o.s("date")).flatMap { d in hm(g.s("time")).flatMap { Leg.ms(d, $0) } }
            if let ms, ms >= t0 { marks.append((ms, g.s("kind") == "엔진ON")) }
        }
        marks.sort { $0.0 < $1.0 }
        let end: Double? = (t1 != nil && t1! > t0) ? t1 : nil
        if end == nil && marks.isEmpty { return nil }
        var on = true, from = t0, ms = 0.0                      // 출발 = 엔진 ON
        for (t, mOn) in marks { if on && !mOn { ms += t - from; on = false } else if !on && mOn { from = t; on = true } }
        if on { guard let end else { return nil }; ms += end - from }   // 아직 항해 중 — 확정할 수 없다
        return NavEng(h: ms / 3_600_000, marks: marks.count)
    }
    static func withHours(_ o: J) -> J {
        var m: [String: Any] = [:]
        if let h = sailHours(o) { m["hours"] = h }
        if let e = engineHours(o) { m["engineH"] = e }
        return o.with(m)
    }
    static func posKey(_ s: String) -> String { s == "out" ? "posOut" : "posIn" }
    static func wxKey(_ s: String) -> String { s == "out" ? "wxOut" : "wxIn" }
    static func timeKey(_ s: String) -> String { s == "out" ? "timeOut" : "timeIn" }
    static func nowHm() -> String { let c = Calendar.current.dateComponents([.hour, .minute], from: Date()); return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0) }
    static func todayS() -> String { let c = Calendar.current.dateComponents([.year, .month, .day], from: Date()); return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0) }
    // 자리마다 읽고 쓰는 문 하나 (옛 posOf · posPut) — 중간 기록이면 그 기록 안
    static func timeOf(_ o: J, _ slot: String) -> String { (isLog(slot) ? logOf(o, lid(slot))?.s("time") : o.s(timeKey(slot))) ?? "" }
    static func putTime(_ o: J, _ slot: String, _ v: String) -> J { isLog(slot) ? putLog(o, lid(slot)) { $0.with(["time": v]) } : o.with([timeKey(slot): v]) }
    static func wxOf(_ o: J, _ slot: String) -> Any? { isLog(slot) ? logOf(o, lid(slot))?.o["wx"] : o.o[wxKey(slot)] }
    static func putWx(_ o: J, _ slot: String, _ v: Any) -> J { isLog(slot) ? putLog(o, lid(slot)) { $0.with(["wx": v]) } : o.with([wxKey(slot): v]) }
    static func putPos(_ o: J, _ slot: String, _ v: Any) -> J { isLog(slot) ? putLog(o, lid(slot)) { $0.with(["pos": v]) } : o.with([posKey(slot): v]) }
    static func pos(_ o: J, _ s: String) -> (Double, Double, Double?)? {
        guard let p = (isLog(s) ? logOf(o, lid(s))?.o["pos"] : o.o[posKey(s)]) as? [String: Any], let la = (p["lat"] as? NSNumber)?.doubleValue, let lo = (p["lon"] as? NSNumber)?.doubleValue else { return nil }
        return (la, lo, (p["acc"] as? NSNumber)?.doubleValue)
    }
    static func fmtWhen(_ ts: Double) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: Date(timeIntervalSince1970: ts / 1000))
        return String(format: "%04d-%02d-%02d %02d:%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }
    static func numS(_ v: Double) -> String { v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int64(v)) : String(v) }
    static func fmtDeg(_ v: Double, _ ns: (String, String)) -> String {
        let d = Int(abs(v).rounded(.down)); let m = (abs(v) - Double(d)) * 60
        return (v < 0 ? ns.1 : ns.0) + " \(d)°" + String(format: "%.3f", m) + "'"
    }

    // 옛 wxCapture — 좌표가 있으면 그 자리, 없으면 보던 날씨 지점의 그 시각 예보 (바람 · 돌풍 · 파고 · 조위 · 기온)
    static func capture(_ o: J, _ slot: String) async -> Any {
        let cur = Spots.shared.cur()
        var lat = 0.0, lon = 0.0, name = "", isPos = 0
        if let p = pos(o, slot) { lat = p.0; lon = p.1; isPos = 1 }
        else if let c = cur, let la = (c["lat"] as? NSNumber)?.doubleValue, let lo = (c["lon"] as? NSNumber)?.doubleValue { lat = la; lon = lo; name = c["name"] as? String ?? "" }
        else { Say.tell(I18n.t("날씨 지점이 설정되지 않았습니다. 날씨 탭에서 지점을 먼저 지정해 주세요.")); return wxOf(o, slot) ?? NSNull() }
        // ★ 도착은 도착 날짜로, 며칠짜리 항해의 중간 기록은 그 기록의 날로 (옛 wxCapture 5.24)
        let tsv: Double?
        if slot == "in" { tsv = inMs(o) }
        else if isLog(slot) && multiDay(o) { tsv = logMs(o, logOf(o, lid(slot))) }
        else if isLog(slot) { tsv = day(o.s("date")).flatMap { d in hm(logOf(o, lid(slot))?.s("time")).flatMap { ms(d, $0) } } }
        else { tsv = outMs(o) }
        guard let ts = tsv else { return ["text": I18n.t("시각을 먼저 입력해 주세요"), "at": "", "spot": ""] as [String: Any] }
        guard let d = await Wx.shared.atPoint(lat, lon) else {
            return ["text": I18n.tsub("불러오지 못함: {why}", ["why": I18n.t("인터넷 확인")]), "at": "", "spot": ""] as [String: Any]
        }
        let w = d["w"] as? [String: Any], m = d["m"] as? [String: Any]
        let i = Wx.hourIndex(w, ts)
        if i < 0 { return ["text": I18n.tsub("불러오지 못함: {why}", ["why": I18n.t("해당 시각의 예보 자료가 없습니다")]), "at": "", "spot": ""] as [String: Any] }
        let dir = Wx.hourVal(w, "wind_direction_10m", i)
        let kt = Wx.hourVal(w, "wind_speed_10m", i).map { $0.rounded() }
        let gust = Wx.hourVal(w, "wind_gusts_10m", i).map { $0.rounded() }
        let temp = Wx.hourVal(w, "temperature_2m", i).map { $0.rounded() }
        let j = Wx.hourIndex(m, ts)
        let wave = j >= 0 ? Wx.hourVal(m, "wave_height", j) : nil
        let ta = Berth.tideAtPlace(lat, lon, ts)
        let tide = ta.map { ($0.v * 100).rounded() }
        var parts: [String] = []
        if let kt {
            let g = gust.map { I18n.tsub("(돌풍 {n})", ["n": numS($0)]) } ?? ""
            parts.append((dir.map { dirName($0) } ?? "") + " " + numS(kt) + "kt" + g)
        }
        if let wave { parts.append(I18n.tsub("파고 {n}m", ["n": String(format: "%.1f", wave)])) }
        if let tide { parts.append(I18n.tsub("조위 {n}cm", ["n": numS(tide)])) }
        if let temp { parts.append(numS(temp) + "℃") }
        var r: [String: Any] = ["text": parts.isEmpty ? I18n.t("자료 없음") : parts.joined(separator: " · "), "at": fmtWhen(ts), "spot": name,
                                "pos": isPos, "lat": lat, "lon": lon, "tideSpot": ta?.spot ?? ""]
        if let dir { r["dir"] = dir }
        if let kt { r["kt"] = kt }
        if let gust { r["gust"] = gust }
        if let wave { r["wave"] = wave }
        if let tide { r["tide"] = tide }
        if let temp { r["temp"] = temp }
        return r
    }
}

@MainActor final class LegRef { var o: J? = nil }

// ★ 옛 addVoyage · planStart — 「+ 기록」(지금 나간다)이나 「출항했습니다」 를 누르면 출발 위치를 먼저 잡고(실패해도 조용히),
//   그 좌표로 출항 시각 날씨를 받는다. 기록 창의 출발 칸(LegBox)이 이 항해 번호를 보면 그 일을 한다. 안드로이드 LegAuto 와 같다
@MainActor
final class LegAuto: ObservableObject {
    static let shared = LegAuto()
    @Published var want: String? = nil
}
// 옛 trkempty 「현재 위치를 출발 위치로 설정」 — posHere('wxOut') (조용하지 않게). 출발 칸이 이 항해 번호를 보면 그 일을 한다
@MainActor
final class LegHere: ObservableObject {
    static let shared = LegHere()
    @Published var want: String? = nil
}

/// 출발(slot "out") · 도착("in") 칸에 딸린 것. 기록 창(Recs)이 시각 칸 바로 밑에 그린다
struct LegBox: View {
    let o: J
    let slot: String
    let edit: Bool
    let set: (J) -> Void
    var tail: AnyView? = nil      // 옛 legRow 끝 — 그 자리 사진(vphBox) 도 칸 안에
    // 무엇에 쓰려고 — 위치정보 확인자료에 그대로 남는다 (안드로이드 LegBox 의 rememberFix 와 같은 글)
    @StateObject private var gate: FixGate
    init(o: J, slot: String, edit: Bool, tail: AnyView? = nil, set: @escaping (J) -> Void) {
        self.o = o; self.slot = slot; self.edit = edit; self.set = set; self.tail = tail
        _gate = StateObject(wrappedValue: FixGate(slot.hasPrefix("log:") ? "항해일지 중간 기록 위치" : slot == "out" ? "항해일지 출발 위치" : "항해일지 도착 위치"))
    }
    private var log: Bool { Leg.isLog(slot) }
    @State private var pick = false
    @State private var dt = ""
    // 늦게 돌아오는 일(위치 · 날씨)이 그사이 고친 것을 덮지 않게 — 기록 창이 가진 지금 것을 들고 있는다
    @State private var ref = LegRef()
    @ObservedObject private var auto = LegAuto.shared
    @ObservedObject private var hereReq = LegHere.shared
    private var cur: J { ref.o ?? o }

    private func put(_ x: J) { ref.o = x; set(x) }
    // 그 자리 날씨를 받아 넣는다 — 받는 동안 「불러오는 중…」
    private func wx(_ x: J) {
        put(Leg.putWx(x, slot, ["text": I18n.t("불러오는 중…"), "at": "", "spot": ""] as [String: Any]))
        Task { @MainActor in
            let w = await Leg.capture(x, slot)
            let y = Leg.putWx(cur, slot, w); put(y); Trk.saveVoyage(y)
        }
    }
    // 옛 posHere — quiet 는 앱이 스스로 부른 것(출항 · 입항 단추). 아니면 비어 있는 시각을 지금으로 넣고 날씨도 받는다
    private func here(_ quiet: Bool, after: ((J) -> Void)? = nil) {
        if !edit { after?(cur); return }
        gate.fix(quiet, 10_000) { ll in
            let x = cur
            guard let ll else {
                if !quiet { Say.tell(I18n.t("위치를 가져오지 못했습니다.\n설정에서 위치 권한을 허용해 주세요."), kind: "bad") }
                after?(x); return
            }
            var y = Leg.putPos(x, slot, ["lat": fix5(ll.lat), "lon": fix5(ll.lon), "acc": NSNull()] as [String: Any]).with(["seed": false])
            var stamped = ""
            // 옛 posStampTime — 비어 있는 시각을 지금으로 (중간 기록이면 그 기록의 시각), 항해 · 엔진 시간도 다시
            if !quiet && Leg.timeOf(y, slot).trimmingCharacters(in: .whitespaces).isEmpty { stamped = Leg.nowHm(); y = Leg.withHours(Leg.putTime(y, slot, stamped)) }
            put(y); Trk.saveVoyage(y)
            if !stamped.isEmpty {
                wx(y)
                Say.tell(I18n.tsub("{what} 시각도 {t}로 함께 입력했습니다.", ["what": I18n.t(log ? "중간 기록" : slot == "out" ? "출발" : "도착"), "t": stamped]), kind: "good")
            }
            after?(y)
        }
    }
    private func departNow() {
        // 옛 departNow — 시각을 넣고, 위치를 잡고, 그 좌표로 날씨, 그리고 항적
        let x = o.with(["timeOut": Leg.nowHm(), "seed": false])
        put(x); Trk.saveVoyage(x)
        here(true) { y in wx(y) }
        if !x.id.isEmpty { Trk.startSay(x.id) }
    }
    private func arriveNow() {
        // 옛 arriveNow — 도착 시각 · 오늘 날짜 · 항해 시간 · 엔진 시간, 그리고 위치 · 날씨 (저장하면 항적이 멈추고 도착 뒤 점이 잘린다)
        let x = Leg.withHours(o.with(["timeIn": Leg.nowHm(), "dateIn": Leg.todayS(), "seed": false]))
        put(x); Trk.saveVoyage(x)
        if let sh = Leg.sailHours(x), let eh = Leg.engineHours(x) {
            let a = Logic.durText(sh).isEmpty ? I18n.t("0분") : Logic.durText(sh)
            let b = Logic.durText(eh).isEmpty ? I18n.t("0분") : Logic.durText(eh)
            Say.tell(I18n.tsub("항해 {a} · 엔진 {b}을 입력했습니다. 다르면 아래 칸에서 수정해 주세요.", ["a": a, "b": b]), kind: "good")
        }
        here(true) { y in wx(y) }
        Rate.soon()   // ★ 옛 5.46 — 항해를 마친 때가 스토어 평가를 물을 자연스러운 때다
    }
    // 옛 voyTime — 시각을 넣고, 도착 시각이면 그것이 도착(저장하면 항적이 멈춘다), 항해 · 엔진 시간을 다시, 비우면 그 자리 날씨를 지운다
    private func voyTime(_ v: String) {
        let tk = Leg.timeKey(slot)
        var x = Leg.withHours(cur.with([tk: v, "seed": false]))
        if v.isEmpty { x = x.with([Leg.wxKey(slot): NSNull()]) }
        put(x); Trk.saveVoyage(x)
        if !v.isEmpty { wx(x) }
    }
    private func resume() {
        var m = o.o; m["timeIn"] = ""; m["posIn"] = NSNull(); m["wxIn"] = NSNull(); m["seed"] = false; m.removeValue(forKey: "dateIn")
        let x = J(o: m); put(x); Trk.saveVoyage(x)
        if !x.id.isEmpty { Trk.startSay(x.id) }
    }

    var body: some View {
        let _ = { ref.o = o }()
        let time = Leg.timeOf(o, slot).trimmingCharacters(in: .whitespaces)
        let grey = Sem.cur.muted
        let lkc = Store.shared.theme
        VStack(alignment: .leading, spacing: 6) {
            // 옛 .legh — ● 출발 / ● 도착 (16 · 800 · #DFE6EE), 보기 전용이면 오른쪽 .lsub 시각(11.5 · 500 · #7b8794)
            if !log {
                HStack(spacing: 8) {
                    Circle().fill(OldColor.of(slot == "out" ? 0x4ADE80 : 0xFF5A3C, lkc)).frame(width: 11, height: 11)
                    Text(I18n.t(slot == "out" ? "출발" : "도착")).font(.bt(size: 16, weight: .heavy)).foregroundStyle(OldColor.of(0xDFE6EE, lkc))
                    Spacer(minLength: 0)
                    if !edit {
                        let multi: String = slot == "in" && Leg.multiDay(o) ? String((o.s("dateIn") ?? "").prefix(10)) + " " : ""
                        let tsay: String = time.isEmpty ? I18n.t("시각 없음") : Logic.hm(time)
                        Text(multi + tsay).font(.bt(size: 11.5, weight: .medium)).foregroundStyle(OldColor.of(0x7B8794, lkc))
                    }
                }.padding(.horizontal, 2).padding(.top, 9).padding(.bottom, 6)
            }
            // 「한 번에」 단추 — 칸 안 맨 위. 이미 적어 둔 시각이 있으면 안 내민다
            if !log && edit && time.isEmpty {
                Button { slot == "out" ? departNow() : arriveNow() } label: {
                    Text(I18n.t(slot == "out" ? "지금 출발 (시각·위치·날씨)" : "지금 도착 (시각·위치·날씨)")).frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.ok)      // 옛 .mrbtn.big.ok
            }
            // 옛 voyCanResume — 오늘 도착한 것이면 도착을 되돌리고 항적을 다시 켠다
            let dIn = String(((o.s("dateIn") ?? "").isEmpty ? (o.s("date") ?? "") : (o.s("dateIn") ?? "")).prefix(10))
            if slot == "in" && edit && !time.isEmpty && !Ride.isPlan(o) && dIn == Leg.todayS() {
                Button { resume() } label: { Text(I18n.t("다시 시작")).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.mr)
            }
            // 옛 legRow — .mrrow [지명 칸(flex 1)] [시각 칸 hmField] (이름표 없음)
            if !log {
                let pk = slot == "out" ? "from" : "to"
                MrRowV(label: "", look: lkc) {
                    if edit {
                        TextField("", text: Binding(get: { cur.s(pk) ?? "" }, set: { v in put(cur.with([pk: v, "seed": false])) }),
                                  prompt: Text(I18n.t("지명")).foregroundColor(OldColor.of(0x7C93A8, lkc)))
                            .font(.bt(size: 16)).foregroundStyle(OldColor.of(0xF1F7FC, lkc)).frame(minWidth: 60, minHeight: 44)
                        RecHm(value: time) { v in voyTime(v) }
                    } else {
                        Text((o.s(pk) ?? "").isEmpty ? "—" : o.s(pk)!).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, lkc)).frame(maxWidth: .infinity, alignment: .leading)
                        Text(time.isEmpty ? "—" : Logic.hm(time)).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, lkc))
                    }
                } under: { EmptyView() }
            }
            // 옛 voyDateIn — 도착 날짜 (며칠짜리 항해). 도착 시각이 있을 때만
            if slot == "in" && edit && !time.isEmpty {
                // 옛 .mrrow — .mrlbl 「날짜」 · 날짜 칸
                MrRowV(label: I18n.t("날짜"), look: Store.shared.theme) {
                    RecDate(value: dIn) { v in dt = v; dateIn() }   // 옛 input[type=date] onchange="voyDateIn(this.value)"
                    Spacer(minLength: 0)
                } under: { EmptyView() }
            }
            // 옛 voyGaugeRow — 계기판 게이지를 보는 배: 출항 · 입항 때 눈금을 누른다 (한 번 누르면 끝)
            if !log { VoyGaugeRow(o: o, leg: slot, edit: edit) }
            // 옛 wxLine — .posrow(12px #B9C6D2 · 사이 6 · 아래 8): 굵은 #dfe6ee 날씨 · 흐린 「 · 시각 · {곳} 예보」 · .minib.grn [날씨 불러오기 / 새로고침]
            let w = Leg.wxOf(o, slot) as? [String: Any]
            let wt = Oth.wxText(Leg.wxOf(o, slot))
            let lk = Store.shared.theme
            let dim = OldColor.of(0x7B8794, lk)
            FlowWrap(sp: 6) {
                if w == nil || wt.isEmpty { Text(I18n.t("날씨 —")).foregroundStyle(dim) }
                else {
                    let isPos = (w?["pos"] as? NSNumber)?.intValue == 1
                    let where0 = isPos ? I18n.t("이 위치") : (w?["spot"] as? String ?? "")
                    let at = w?["at"] as? String ?? ""
                    let tail: String = (at.isEmpty ? "" : " · " + at) + (where0.isEmpty ? "" : " · " + I18n.tsub("{s} 예보", ["s": where0]))
                    (Text(wt).fontWeight(.bold).foregroundColor(OldColor.of(0xDFE6EE, lk)) + Text(tail).foregroundColor(dim))
                }
                if edit && !time.isEmpty {
                    Button(I18n.t(w != nil && !wt.isEmpty ? "새로고침" : "날씨 불러오기")) { wx(o) }.buttonStyle(MiniStyle(grn: true))
                }
            }
            .font(.bt(size: 12)).foregroundStyle(OldColor.of(0xB9C6D2, lk)).lineSpacing(12 * 0.6 - 2)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2).padding(.bottom, 8)
            // 옛 posLine — .posrow: 📍 좌표 · 흐린 ±오차 · .minib.grn [지금 여기 / 다시] · .minib.blu [지도에서] · .minib [삭제]
            let p = Leg.pos(o, slot)
            FlowWrap(sp: 6) {
                if let p {
                    let acc: String = p.2.map { " ±" + String(Int($0.rounded())) + "m" } ?? ""
                    (Text("📍 " + Leg.fmtDeg(p.0, ("N", "S")) + " " + Leg.fmtDeg(p.1, ("E", "W"))) + Text(acc).foregroundColor(dim))
                } else { Text(I18n.t("위치 —")).foregroundStyle(dim) }
                if edit {
                    Button(I18n.t(p != nil ? "다시" : "지금 여기")) { here(false) }.buttonStyle(MiniStyle(grn: true))
                    Button(I18n.t("지도에서")) { pick = true }.buttonStyle(MiniStyle(blu: true))
                    if p != nil { Button(I18n.t("삭제")) { let x = Leg.putPos(o, slot, NSNull()); put(x); Trk.saveVoyage(x) }.buttonStyle(MiniStyle()) }
                }
            }
            .font(.bt(size: 12)).foregroundStyle(OldColor.of(0xB9C6D2, lk)).lineSpacing(12 * 0.6 - 2)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2).padding(.bottom, 8)
            if let tail { tail }
        }
        .modifier(LegCardMod(on: !log, slot: slot))   // 옛 .legc.out / .legc.in 칸
        .loginAsk(gate)
        .onAppear { autoGo() }
        .onChange(of: auto.want) { _ in autoGo() }
        .onChange(of: hereReq.want) { w in if slot == "out", let w, w == o.id { hereReq.want = nil; here(false) } }
        .fullScreenCover(isPresented: $pick) {
            LegPick(start: p0()) { ll in
                pick = false
                guard let ll else { return }
                let x = Leg.putPos(cur, slot, ["lat": fix5(ll.lat), "lon": fix5(ll.lon), "acc": NSNull(), "manual": true] as [String: Any]).with(["seed": false])
                put(x); Trk.saveVoyage(x)
            }
        }
    }
    private func autoGo() {
        guard slot == "out", let w = auto.want, w == o.id else { return }
        auto.want = nil
        here(true) { y in wx(y) }
    }
    private func p0() -> LL? { Leg.pos(o, slot).map { LL(lat: $0.0, lon: $0.1) } }
    private func dateIn() {
        let d = dt.trimmingCharacters(in: .whitespaces)
        guard d.range(of: "^\\d{4}-\\d{2}-\\d{2}$", options: .regularExpression) != nil else { return }
        let d0 = String((o.s("date") ?? "").prefix(10))
        if !d0.isEmpty && d < d0 { Say.tell(I18n.t("도착 날짜가 출발 날짜보다 앞입니다."), kind: "bad"); return }
        let x = Leg.withHours(o.with(["dateIn": d, "seed": false]))
        put(x); Trk.saveVoyage(x); wx(x)
    }
}

// ★ 옛 voyGaugeRow · voyGauge · voyGaugeRec — 출항 · 입항 칸의 게이지 눈금 줄 (안드로이드 LegUi 와 같다).
//   게이지를 보는 배(연료 설정 how=gauge, 탱크 용량이 있을 때)에서만. 누르면 그 때의 「잔량 확인」 이 연료 기록에 쌓인다(다시 누르면 고친다).
private struct VoyGaugeRow: View {
    let o: J; let leg: String; let edit: Bool
    @ObservedObject private var st = Store.shared
    @StateObject private var fuel = RecList()
    var body: some View {
        let tank = Fuel.tank(st.boat)
        Group {
            if Fuel.how(st.boat) == "gauge" && tank > 0 && !Ride.isPlan(o) && !o.id.isEmpty {
                let r = fuel.rows.first { $0.s("kind") == "level" && $0.s("vid") == o.id && $0.s("leg") == leg }
                // 옛 voyGaugeRow — .mrrow(.mrlbl 연료 게이지) · 잠겨 있으면 b.mrv(기록 없으면 줄도 없음) · 풀려 있으면 .minib / 고른 것 .minib.grn
                if edit || r != nil {
                    MrRowV(label: I18n.t("연료 게이지"), look: st.theme) {
                        if !edit {
                            if let r { Text(Fuel.gaugeShow(r.s("gauge")).isEmpty ? Leg.numS(r.n("level") ?? 0) + " L" : Fuel.gaugeShow(r.s("gauge"))).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, st.theme)) }
                        } else {
                            ForEach(Fuel.GAUGE, id: \.0) { g, fr in
                                Button(Fuel.gaugeShow(g)) { if r?.s("gauge") != g { put(r, g, fr, tank) } }.buttonStyle(MiniStyle(grn: r?.s("gauge") == g))
                            }
                        }
                        Spacer(minLength: 0)
                    } under: { EmptyView() }
                }
            }
        }
        .onAppear { fuel.watch(st.boat?.id, "fuel") }
        .onChange(of: st.cur) { _ in fuel.watch(st.boat?.id, "fuel") }
    }
    // 옛 voyGauge — 날짜 · 시각은 그 칸의 것(없으면 지금), 잔량 = 탱크 × 눈금
    private func put(_ r: J?, _ g: String, _ fr: Double, _ tank: Double) {
        let d0 = String((o.s("date") ?? "").prefix(10)), di = String((o.s("dateIn") ?? "").prefix(10))
        let day = leg == "in" ? (!di.isEmpty ? di : !d0.isEmpty ? d0 : today()) : (!d0.isEmpty ? d0 : today())
        let tm = ((leg == "in" ? o.s("timeIn") : o.s("timeOut")) ?? "").trimmingCharacters(in: .whitespaces)
        let base = r ?? J(o: ["id": Store.newId(), "kind": "level", "level": 0, "gauge": "", "liters": "", "full": false,
                              "cost": "", "note": "", "vid": o.id, "leg": leg])
        st.put("fuel", base.with(["date": day, "time": tm.isEmpty ? Leg.nowHm() : tm, "gauge": g, "level": (tank * fr).rounded()]))
        // ★ 다른 기록(연료 기록)에 들어가는 것은 말 없이 넣지 않는다
        if r == nil { Say.snack(I18n.t("연료 기록에 추가했습니다"), "good") }
    }
}

// 옛 logShowOnMap — 목록의 한 줄에서 항적 지도를 그 자리로 옮긴다 (지도가 이것을 본다)
@MainActor final class VoyMapGo: ObservableObject {
    static let shared = VoyMapGo()
    struct Want: Equatable { let key: String; let lat: Double; let lon: Double }
    @Published var want: Want? = nil
    // 옛 mapFlagTap · logAddAt → logFocus — 지도에서 깃발을 누르거나 선을 짚어 꽂으면 목록의 그 줄로 옮겨 가 잠깐(1.6초) 도드라지게
    @Published var focus: String? = nil      // 중간 기록 id
}

/**
 * 옛 logRows — 출발과 도착 사이의 「중간 기록」 칸들 + 「+ 중간 기록 추가」 (안드로이드 LogsBox 와 같다)
 *   고칠 때: 머리(중간 기록 · 삭제) · 시각 · 종류 / 내용 / 엔진 켜짐 · 꺼짐 · 그대로, 날씨 · 좌표 줄, 지도에서 보기
 *   볼 때: 머리(시각 · 종류 · 엔진 켜짐/꺼짐) · 내용
 *   낚시배의 「포인트」 에는 수심 · 수온 · 미끼 · 채비 · 조과 (FishView.swift). 항적 선을 눌러 꽂기는 VoyageMap(Recs.swift).
 */
struct LogsBox: View {
    let o: J
    let edit: Bool
    let set: (J) -> Void
    @ObservedObject private var store = Store.shared
    @StateObject private var gate = FixGate("항해일지 중간 기록 위치")
    @ObservedObject private var go = VoyMapGo.shared
    @State private var hotId: String? = nil      // 옛 .loghot
    @State private var ref = LegRef()
    private var cur: J { ref.o ?? o }
    private func light(_ id: String) {
        go.focus = nil; hotId = id
        Task { @MainActor in try? await Task.sleep(nanoseconds: 1_600_000_000); if hotId == id { hotId = nil } }
    }
    private func put(_ x: J) { ref.o = x; set(x) }

    // 옛 logField — 종류 · 시각 · 엔진이 바뀌면 엔진 시간도 따라 바뀐다 (사람이 두 번 계산하게 두면 반드시 어긋난다)
    private func field(_ id: String, _ k: String, _ v: Any) {
        var x = Leg.putLog(cur, id) { $0.with([k: v]) }.with(["seed": false])
        if k == "kind" || k == "time" || k == "eng" {
            var m: [String: Any] = [:]
            if let eh = Leg.engineHours(x) { m["engineH"] = eh }
            if let sh = Leg.sailHours(x), (x.s("hours") ?? "").isEmpty { m["hours"] = sh }
            x = x.with(m)
        }
        if k == "time" && Val.str(v).isEmpty { x = Leg.putWx(x, "log:" + id, NSNull()) }
        put(x); Trk.saveVoyage(x)
        if k == "time" && !Val.str(v).isEmpty { wx(x, "log:" + id) }
    }
    private func wx(_ x: J, _ slot: String) {
        guard !Leg.timeOf(x, slot).isEmpty else { return }
        put(Leg.putWx(x, slot, ["text": I18n.t("불러오는 중…"), "at": "", "spot": ""] as [String: Any]))
        Task { @MainActor in
            let w = await Leg.capture(x, slot)
            let y = Leg.putWx(cur, slot, w); put(y); Trk.saveVoyage(y)
        }
    }
    // 옛 logAdd — 지금 시각 · 종류(낚시배는 포인트, 아니면 세일). 위치를 먼저 잡고 그 좌표로 날씨 (중간 기록은 자리가 매번 다르다)
    private func legAddSub() -> String {
        let a = I18n.t("출발과 도착 사이에 있었던 일")
        return TrkView.line(cur) == nil ? a : a + " · " + I18n.t("지도에서 항적 선을 눌러도 됩니다")
    }
    private func add() {
        let id = Store.newId(), slot = "log:" + id
        let g: [String: Any] = ["id": id, "time": Leg.nowHm(), "kind": Leg.boatType(store.boat) == "fishing" ? "포인트" : "세일",
                                "text": "", "wx": NSNull(), "pos": NSNull()]
        let x = cur.with(["logs": cur.arr("logs") + [g], "seed": false])
        put(x); Trk.saveVoyage(x)
        gate.fix(true, 10_000) { ll in
            var y = cur
            if let ll {
                y = Leg.putPos(y, slot, ["lat": fix5(ll.lat), "lon": fix5(ll.lon), "acc": NSNull()] as [String: Any]).with(["seed": false])
                put(y); Trk.saveVoyage(y)
            }
            wx(y, slot)
        }
    }
    private func del(_ id: String) {
        let x = cur.with(["logs": cur.arr("logs").filter { Val.str(($0 as? [String: Any])?["id"]) != id }])
        put(x); Trk.saveVoyage(x)
    }

    var body: some View {
        let _ = { ref.o = o }()
        let look = store.theme
        let grey = OldColor.of(0x7B8794, look)
        let yel = OldColor.of(0xFFD24A, look)
        let list = Leg.logs(o).sorted { ($0.s("time") ?? "") < ($1.s("time") ?? "") }
        VStack(alignment: .leading, spacing: 12) {
            if list.isEmpty && !edit { Text(I18n.t("기록 없음")).font(.bt(size: 11)).foregroundStyle(grey).padding(.horizontal, 12) }
            ForEach(list) { g in
                let id = g.id, slot = "log:" + g.id
                let eng = Leg.logEngine(g)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Circle().fill(yel).frame(width: 11, height: 11)
                        if edit {
                            Text(I18n.t("중간 기록")).font(.bt(size: 16, weight: .heavy)).foregroundStyle(OldColor.of(0xDFE6EE, look))
                            Spacer()
                            Button(I18n.t("삭제")) { del(id) }.buttonStyle(.borderless)
                        } else {
                            Text((g.s("time") ?? "").isEmpty ? I18n.t("시각 없음") : (g.s("time") ?? "")).font(.bt(size: 16, weight: .heavy)).foregroundStyle(OldColor.of(0xDFE6EE, look))
                            Text(I18n.t(g.s("kind") ?? "")).font(.bt(size: 13.5, weight: .bold)).foregroundStyle(OldColor.of(0x9ED0F5, look))
                            if eng != "keep" {
                                Text(I18n.t("엔진") + " " + I18n.t(eng == "on" ? "켜짐" : "꺼짐")).font(.bt(size: 12))
                                    .foregroundStyle(OldColor.of(eng == "on" ? 0x7AEFAA : 0xFF9A8A, look))
                                    .padding(.horizontal, 8).padding(.vertical, 2)
                                    .background(OldColor.of(eng == "on" ? 0x14304A : 0x2A1A1A, look), in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }.padding(.top, 9).padding(.bottom, 6)
                    if edit {
                        // ★ 고치는 칸은 한 줄에 몰아넣지 않는다 — 시각·종류 / 내용 / 엔진, 세 줄
                        // 옛 .logrow — .mrrow(gap 6) [hmField][.logkind 136 select] / .mrrow [.logtext] / .mrrow [.engsw]
                        MrRowV(label: "", look: look) {
                            RecHm(value: g.s("time") ?? "") { v in field(id, "time", v) }
                            let kinds = Leg.logKinds(store.boat)
                            Menu {
                                ForEach(kinds, id: \.self) { k in Button(I18n.t(k)) { field(id, "kind", k) } }
                            } label: {
                                HStack {
                                    Text(I18n.t(kinds.contains(g.s("kind") ?? "") ? (g.s("kind") ?? "") : kinds[0])).font(.bt(size: 16)).foregroundStyle(OldColor.of(0xF1F7FC, look)).lineLimit(1)
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.down").font(.bt(size: 11, weight: .semibold)).foregroundStyle(OldColor.of(0x6E8497, look))
                                }.frame(minWidth: 136, minHeight: 44).contentShape(Rectangle())
                            }
                        } under: { EmptyView() }
                        // 친 그대로 창의 기록에 넣는다 ([저장] 이 그대로 담는다)
                        MrRowV(label: "", look: look) {
                            TextField("", text: Binding(get: { g.s("text") ?? "" }, set: { v in put(Leg.putLog(cur, id) { $0.with(["text": v]) }.with(["seed": false])) }),
                                      prompt: Text(I18n.t("내용")).foregroundColor(OldColor.of(0x7C93A8, look)))
                                .font(.bt(size: 16)).foregroundStyle(OldColor.of(0xF1F7FC, look)).frame(minHeight: 44)
                        } under: { EmptyView() }
                        // 옛 .engsw(12px #7b8794 · 사이 4) · .engb(높이 40 · 좌우 13 · 모서리 7)
                        MrRowV(label: "", look: look) {
                            HStack(spacing: 4) {
                                Text(I18n.t("엔진")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, look))
                                ForEach([("on", "켜짐"), ("off", "꺼짐"), ("keep", "그대로")], id: \.0) { v, l in
                                    let on = eng == v
                                    Button { field(id, "eng", v) } label: {
                                        Text(I18n.t(l)).font(.bt(size: 11.5)).foregroundStyle(OldColor.of(on ? 0xDFF2FF : 0x8AB4D8, look))
                                            .padding(.horizontal, 13).frame(minHeight: 40)
                                            .background(OldColor.of(on ? 0x2A5A8A : 0x0C1E30, look), in: RoundedRectangle(cornerRadius: 7))
                                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(OldColor.of(on ? 0x4AD9FF : 0x24486C, look), lineWidth: 1))
                                    }.buttonStyle(.plain)
                                }
                            }
                            Spacer(minLength: 0)
                        } under: { EmptyView() }
                    } else if !(g.s("text") ?? "").isEmpty {
                        // 옛 보기 전용 — .mrrow > b.mrv(15 · 450)
                        MrRowV(label: "", look: look) { Text(g.s("text") ?? "").font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, look)).frame(maxWidth: .infinity, alignment: .leading) } under: { EmptyView() }
                    }
                    // 날씨 · 좌표 줄 (옛 wxLine · posLine 의 log: 갈래)
                    LegBox(o: o, slot: slot, edit: edit, set: set)
                    if Leg.pos(o, slot) != nil {
                        // 옛 logShowOnMap — 누를 때 위치를 다시 본다. 없으면 「이 기록에는 위치가 없습니다.」
                        HStack { Spacer(); Button(I18n.t("지도에서 보기")) {
                            if let p = Leg.pos(o, slot) { VoyMapGo.shared.want = .init(key: slot, lat: p.0, lon: p.1) }
                            else { Say.tell(I18n.t("이 기록에는 위치가 없습니다.")) }
                        }.buttonStyle(MiniStyle(blu: true)) }   // 옛 .posrow · .minib.blu
                    }
                    // 낚시배의 포인트에는 수심 · 수온 · 미끼 · 채비 · 잡은 것이 따라붙는다 (옛 fishRows)
                    if Fish.isFishing(store.boat) && g.s("kind") == "포인트" { FishRows(o: o, lid: id, edit: edit, set: set) }
                }
                .padding(.leading, 15).padding(.trailing, 10).padding(.top, 2).padding(.bottom, 8)
                .background(OldColor.of(0x0C1E30, 0.55, look), in: RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .leading) { Rectangle().fill(yel).frame(width: 5) }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(OldColor.of(0x1E4060, look), lineWidth: 1))
                // 옛 logFocus — .loghot (rgba(156,198,232,.14)) 을 1.6초
                .background(Color(red: 156 / 255, green: 198 / 255, blue: 232 / 255).opacity(hotId == id ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 12))
                .animation(.easeInOut(duration: 0.25), value: hotId)
                .onChange(of: go.focus) { f in if f == id { light(id) } }
                .onAppear { if go.focus == id { light(id) } }
            }
            // 옛 .legadd — 출발과 도착 사이에, 크게 (사장님 지적: 「중간기록 버튼도 찾기어렵고」)
            if edit {
                Button { add() } label: {
                    VStack(spacing: 4) {
                        Text(I18n.t("+ 중간 기록 추가")).font(.bt(size: 15, weight: .heavy)).foregroundStyle(OldColor.of(0x9ED0F5, look))
                        // 옛 .legadd span — 항적 선이 있으면 「지도에서 항적 선을 눌러도 됩니다」 를 잇는다 (trkLine)
                        Text(legAddSub()).font(.bt(size: 11.5)).foregroundStyle(grey)
                    }
                    .frame(maxWidth: .infinity).padding(.horizontal, 10).padding(.vertical, 14)
                    .background(OldColor.of(0x14304A, 0.35, look), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(OldColor.of(0x2A5A8A, look), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                }.buttonStyle(.plain)
            }
        }
        .loginAsk(gate)
    }
}

// 옛 posPick — 지도를 눌러 그 자리를 찍는다 (manual)
private struct LegPick: View {
    let start: LL?
    let done: (LL?) -> Void
    @StateObject private var st = SeaMapState()
    @State private var picked: LL? = nil
    @State private var started = false
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                HStack {
                    // 옛 .nvbar — [취소](.tab.nvL) · 제목 · [저장](.tab.on.nvsave 800, 고르기 전에는 누를 수 없다)
                    Button(I18n.t("취소")) { done(nil) }.buttonStyle(OldTab(on: false, look: Store.shared.theme))
                    Text(I18n.t("지도를 눌러 위치를 지정해 주세요")).fontWeight(.bold).frame(maxWidth: .infinity)
                    Button { done(picked) } label: { Text(I18n.t("저장")).fontWeight(.heavy) }.buttonStyle(OldTab(on: true, look: Store.shared.theme)).disabled(picked == nil)
                }.padding(12)
                SeaMap(st: st, pickMode: true, onPick: { picked = $0 }).frame(height: geo.size.height * 0.8)
            }
        }
        .onAppear {
            if started { return }
            started = true
            picked = start; st.pick = start
            if let c = start { st.go(c.lat, c.lon, fitView([c], 360, 300).z) }
            else if let c = Spots.shared.cur(), let la = (c["lat"] as? NSNumber)?.doubleValue, let lo = (c["lon"] as? NSNumber)?.doubleValue { st.go(la, lo, 11) }
        }
    }
}

// 옛 .legc{margin 12 10 · 모서리 12 · 바탕 rgba(12,30,48,.55) · 선 #1e4060 · 왼쪽 5 (.out #4ade80 · .in #ff5a3c) · 안 2 10 8}
struct LegCardMod: ViewModifier {
    let on: Bool; let slot: String
    func body(content: Content) -> some View {
        if on {
            let lk = Store.shared.theme
            content
                .padding(.leading, 10 + 5).padding(.trailing, 10).padding(.top, 2).padding(.bottom, 8)
                .background(OldColor.of(0x0C1E30, 0.55, lk), in: RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .leading) { Rectangle().fill(OldColor.of(slot == "out" ? 0x4ADE80 : 0xFF5A3C, lk)).frame(width: 5) }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(OldColor.of(0x1E4060, lk), lineWidth: 1))
                .padding(.horizontal, 10).padding(.vertical, 12 - 4.5)
        } else { content }
    }
}
