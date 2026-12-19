import SwiftUI

// ★ 옛 앱 항해일지 출발 · 도착 칸 (legRow 43297 · departNow · arriveNow · voyResume · voyDateIn ·
//   wxLine · wxCapture · posLine · posHere · posStampTime · posPick · posClear · sailHours · engineHoursFromLogs) 그대로.
//   안드로이드 LegUi.kt 와 같다. ※ 옛 앱은 중간 기록(log:)에도 같은 날씨 · 좌표를 붙인다. 새 앱에는 중간 기록 칸이 아직 없어 출발 · 도착만이다.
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
    // 옛 engineHoursFromLogs — 중간 기록(엔진 켜고 끔)이 없으면 출발부터 도착까지 켜 둔 것으로 본다
    static func engineHours(_ o: J) -> Double? { sailHours(o) }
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
    static func pos(_ o: J, _ s: String) -> (Double, Double, Double?)? {
        guard let p = o.o[posKey(s)] as? [String: Any], let la = (p["lat"] as? NSNumber)?.doubleValue, let lo = (p["lon"] as? NSNumber)?.doubleValue else { return nil }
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
        else { Say.tell(I18n.t("날씨 지점이 설정되지 않았습니다. 날씨 탭에서 지점을 먼저 지정해 주세요.")); return o.o[wxKey(slot)] ?? NSNull() }
        guard let ts = slot == "in" ? inMs(o) : outMs(o) else { return ["text": I18n.t("시각을 먼저 입력해 주세요"), "at": "", "spot": ""] as [String: Any] }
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

/// 출발(slot "out") · 도착("in") 칸에 딸린 것. 기록 창(Recs)이 시각 칸 바로 밑에 그린다
struct LegBox: View {
    let o: J
    let slot: String
    let edit: Bool
    let set: (J) -> Void
    @StateObject private var gate = FixGate("")
    @State private var pick = false
    @State private var dt = ""
    // 늦게 돌아오는 일(위치 · 날씨)이 그사이 고친 것을 덮지 않게 — 기록 창이 가진 지금 것을 들고 있는다
    @State private var ref = LegRef()
    @ObservedObject private var auto = LegAuto.shared
    private var tk: String { Leg.timeKey(slot) }
    private var wk: String { Leg.wxKey(slot) }
    private var pk: String { Leg.posKey(slot) }
    private var cur: J { ref.o ?? o }

    private func put(_ x: J) { ref.o = x; set(x) }
    // 그 자리 날씨를 받아 넣는다 — 받는 동안 「불러오는 중…」
    private func wx(_ x: J) {
        put(x.with([wk: ["text": I18n.t("불러오는 중…"), "at": "", "spot": ""]]))
        Task { @MainActor in
            let w = await Leg.capture(x, slot)
            let y = cur.with([wk: w]); put(y); Trk.saveVoyage(y)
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
            var y = x.with([pk: ["lat": fix5(ll.lat), "lon": fix5(ll.lon), "acc": NSNull()] as [String: Any], "seed": false])
            var stamped = ""
            if !quiet && (y.s(tk) ?? "").trimmingCharacters(in: .whitespaces).isEmpty { stamped = Leg.nowHm(); y = Leg.withHours(y.with([tk: stamped])) }
            put(y); Trk.saveVoyage(y)
            if !stamped.isEmpty {
                wx(y)
                Say.tell(I18n.tsub("{what} 시각도 {t}로 함께 입력했습니다.", ["what": I18n.t(slot == "out" ? "출발" : "도착"), "t": stamped]), kind: "good")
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
    }
    private func resume() {
        var m = o.o; m["timeIn"] = ""; m["posIn"] = NSNull(); m["wxIn"] = NSNull(); m["seed"] = false; m.removeValue(forKey: "dateIn")
        let x = J(o: m); put(x); Trk.saveVoyage(x)
        if !x.id.isEmpty { Trk.startSay(x.id) }
    }

    var body: some View {
        let _ = { ref.o = o }()
        let time = (o.s(tk) ?? "").trimmingCharacters(in: .whitespaces)
        let grey = Sem.cur.muted
        VStack(alignment: .leading, spacing: 6) {
            // 「한 번에」 단추 — 칸 안 맨 위. 이미 적어 둔 시각이 있으면 안 내민다
            if edit && time.isEmpty {
                Button { slot == "out" ? departNow() : arriveNow() } label: {
                    Text(I18n.t(slot == "out" ? "지금 출발 (시각·위치·날씨)" : "지금 도착 (시각·위치·날씨)")).frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.borderedProminent)
            }
            // 옛 voyCanResume — 오늘 도착한 것이면 도착을 되돌리고 항적을 다시 켠다
            let dIn = String(((o.s("dateIn") ?? "").isEmpty ? (o.s("date") ?? "") : (o.s("dateIn") ?? "")).prefix(10))
            if slot == "in" && edit && !time.isEmpty && !Ride.isPlan(o) && dIn == Leg.todayS() {
                Button { resume() } label: { Text(I18n.t("다시 시작")).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.bordered)
            }
            // 옛 voyDateIn — 도착 날짜 (며칠짜리 항해). 도착 시각이 있을 때만
            if slot == "in" && edit && !time.isEmpty {
                HStack {
                    Text(I18n.t("날짜")).foregroundStyle(grey).frame(width: 80, alignment: .leading)
                    TextField("", text: $dt).font(.system(size: 16)).textFieldStyle(.oldBox).frame(width: 160)
                        .onAppear { dt = dIn }
                        .onSubmit { dateIn() }
                }
            }
            // 옛 wxLine — 날씨 한 줄 + [날씨 불러오기 / 새로고침] (시각이 있을 때만)
            let w = o.o[wk] as? [String: Any]
            let wt = Oth.wxText(o.o[wk])
            HStack {
                if w == nil || wt.isEmpty { Text(I18n.t("날씨 —")).foregroundStyle(grey) }
                else {
                    let isPos = (w?["pos"] as? NSNumber)?.intValue == 1
                    let where0 = isPos ? I18n.t("이 위치") : (w?["spot"] as? String ?? "")
                    let at = w?["at"] as? String ?? ""
                    let sub = [at, where0.isEmpty ? "" : I18n.tsub("{s} 예보", ["s": where0])].filter { !$0.isEmpty }.joined(separator: " · ")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(wt).fontWeight(.bold)
                        if !sub.isEmpty { Text(sub).font(.system(size: 13)).foregroundStyle(grey) }
                    }
                }
                Spacer()
                if edit && !time.isEmpty {
                    Button(I18n.t(w != nil && !wt.isEmpty ? "새로고침" : "날씨 불러오기")) { wx(o) }.buttonStyle(.bordered)
                }
            }
            // 옛 posLine — 📍 좌표 ±오차 + [지금 여기 / 다시] · [지도에서] · [삭제]
            let p = Leg.pos(o, slot)
            if let p {
                let acc = p.2.map { " ±\(Int($0.rounded()))m" } ?? ""
                Text("📍 " + Leg.fmtDeg(p.0, ("N", "S")) + " " + Leg.fmtDeg(p.1, ("E", "W")) + acc)
            } else { Text(I18n.t("위치 —")).foregroundStyle(grey) }
            if edit {
                HStack(spacing: 6) {
                    Button(I18n.t(p != nil ? "다시" : "지금 여기")) { here(false) }.buttonStyle(.bordered)
                    Button(I18n.t("지도에서")) { pick = true }.buttonStyle(.bordered)
                    if p != nil { Button(I18n.t("삭제")) { let x = o.with([pk: NSNull()]); put(x); Trk.saveVoyage(x) }.buttonStyle(.bordered) }
                }
            }
        }
        .loginAsk(gate)
        .onAppear { autoGo() }
        .onChange(of: auto.want) { _ in autoGo() }
        .fullScreenCover(isPresented: $pick) {
            LegPick(start: p0()) { ll in
                pick = false
                guard let ll else { return }
                let x = cur.with([pk: ["lat": fix5(ll.lat), "lon": fix5(ll.lon), "acc": NSNull(), "manual": true] as [String: Any], "seed": false])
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
                    Button(I18n.t("취소")) { done(nil) }
                    Text(I18n.t("지도를 눌러 위치를 지정해 주세요")).fontWeight(.bold).frame(maxWidth: .infinity)
                    Button(I18n.t("저장")) { done(picked) }.disabled(picked == nil)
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
