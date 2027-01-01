import SwiftUI

/**
 * ★ 날씨 화면 「다리 통과높이」 — 옛 앱 renderWeather 의 bridgeCard · hatList · hatCurrent · hatPanel · hatPick · hatAddOne ·
 *   hatEditOne · hatDelOne · quickClrInput · bridgeTInput · bridgeTNow · tideSource · tidePoints · tideInput · tideHiLo 그대로.
 *   (안드로이드 BridgeUi.kt 와 같다)
 *
 *   통과 높이 = 해도 높이 + (기준값 − 그 시각 조위)
 *   ★ 물때는 관 물때표(가까운 조위관측소, 150km 안) 또는 손으로 넣은 오늘 물때만 쓴다 (옛 tideSource 의 첫 두 갈래).
 *     기본수준면이 없는 물때로 숫자를 내면 그것을 믿고 배가 다리에 부딪힌다.
 */
@MainActor final class Bridge: ObservableObject {
    static let shared = Bridge()
    @Published var tick = 0          // 손으로 바꾼 것이 있으면 화면을 다시 그린다
    private func bump() { tick += 1 }
    private func get(_ k: String) -> Any? { UserDefaults.standard.string(forKey: k).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8), options: [.fragmentsAllowed]) } }
    private func put(_ k: String, _ v: Any) {
        if let d = try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed]), let s = String(data: d, encoding: .utf8) { UserDefaults.standard.set(s, forKey: k) }
    }

    // ── 물때 (옛 tideSource)
    struct Src {
        let pts: [Wx.TP]; let name: String; let dist: Double?; let manual: Bool
        var hc = false; var safe = true; var model = false; var pad = 0.0; var hat: Double? = nil
        var est = false; var cal: HcJs.Cal? = nil
    }
    static func today() -> String { let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date()) }
    // 옛 tidePoints — 손으로 넣은 오늘 물때 (bt_tide {date, rows:[{time, cm}]}). 오늘 것이 아니면 안 쓴다
    func manualRows() -> [String: Any]? { get("bt_tide") as? [String: Any] }
    func manualPts() -> [Wx.TP]? {
        guard let raw = manualRows(), Val.str(raw["date"]) == Bridge.today() else { return nil }
        let rows = (raw["rows"] as? [Any]) ?? []
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        let f = DateFormatter(); f.calendar = cal; f.dateFormat = "yyyy-MM-dd"
        guard let day = f.date(from: Val.str(raw["date"])) else { return nil }
        let pts: [(Double, Double)] = rows.compactMap { r in
            guard let o = r as? [String: Any] else { return nil }
            let p = Val.str(o["time"]).split(separator: ":").map { Int($0) ?? 0 }
            guard let cm = bnum(o["cm"]) else { return nil }
            let d = cal.date(bySettingHour: min(23, max(0, p.first ?? 0)), minute: min(59, max(0, p.count > 1 ? p[1] : 0)), second: 0, of: day) ?? day
            return (d.timeIntervalSince1970 * 1000, cm / 100)
        }.sorted { $0.0 < $1.0 }
        // 옛 tideHiLo — 손으로 넣은 것도 만조·간조를 가려 준다 (이웃과 견준다)
        return pts.enumerated().map { i, x in
            let a: Double? = i > 0 ? pts[i - 1].1 : nil, b: Double? = i + 1 < pts.count ? pts[i + 1].1 : nil
            let hi: Bool
            if let a, let b { hi = x.1 >= a && x.1 >= b } else if let a { hi = x.1 > a } else if let b { hi = x.1 > b } else { hi = false }
            return Wx.TP(t: x.0, v: x.1, hi: hi)
        }
    }
    func source(_ lat: Double, _ lon: Double) -> Src? {
        if let ns = Wx.shared.nearestSpot(lat, lon), ns.1 <= Berth.HC_NEAR_KM {
            let p = Wx.tidePts(ns.0); if p.count >= 2 { return Src(pts: p, name: Val.str(ns.0["name"]), dist: ns.1, manual: false) }
        }
        if let m = manualPts(), m.count >= 2 { return Src(pts: m, name: "직접 입력", dist: nil, manual: true) }
        // ★ 옛 5.2 — 관 물때표도 손입력도 없으면 조화상수로 직접 셈한다 (가까운 관측소 150km 안 · 위성 조석 모형 점)
        //   셈이 끝나면 HcJs.ver 가 바뀐다 — 화면이 want 를 부른다
        if let h = HcJs.shared.cached(lat, lon), h.pts.count >= 4 {
            return Src(pts: h.pts, name: h.name, dist: h.dist, manual: false, hc: true, safe: h.safe, model: h.model, pad: h.pad, hat: h.hat)
        }
        // ★ 옛 5.0 — 관측소도 손입력도 조화상수도 없으면 참고용 물때(어림). est 를 달아 두면 다리 · 수심 쪽이 스스로 물러선다
        //   조화상수 셈을 해 본 뒤에만 (먼저 내려가면 셈을 부탁하지 않게 된다)
        if HcJs.shared.tried(lat, lon) {
            let cal = HcJs.shared.calOf(lat, lon)
            if let e = Wx.shared.omTidePts(lat, lon, cal) { return Src(pts: e, name: "관측소 없음", dist: nil, manual: false, est: true, cal: cal) }
        }
        return nil
    }
    // 옛 tideInput 의 글 — 한 줄에 하나씩 · 시각,높이cm
    static func parseRows(_ txt: String) -> [[String: Any]] {
        guard let re = try? NSRegularExpression(pattern: "(\\d{1,2})\\s*[:\u{C2DC}]\\s*(\\d{1,2}).*?(-?\\d{2,4})") else { return [] }
        return txt.components(separatedBy: CharacterSet(charactersIn: "\n/")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.compactMap { x in
            guard let m = re.firstMatch(in: x, range: NSRange(x.startIndex..., in: x)),
                  let a = Range(m.range(at: 1), in: x), let b = Range(m.range(at: 2), in: x), let c = Range(m.range(at: 3), in: x) else { return nil }
            let h = String(x[a]), mi = String(x[b])
            return ["time": String(repeating: "0", count: max(0, 2 - h.count)) + h + ":" + String(repeating: "0", count: max(0, 2 - mi.count)) + mi, "cm": Int(String(x[c])) ?? 0]
        }
    }
    func saveManual(_ rows: [[String: Any]]) { put("bt_tide", ["date": Bridge.today(), "rows": rows] as [String: Any]); bump() }

    // ── 지역 기준값 HAT (옛 hatList · hatCurrent)
    struct Hat { let name: String; let hat: Double; let lat: Double?; let lon: Double?; let cc: String; let builtin: Bool }
    func hatList() -> [Hat] {
        let custom = (get("bt_hatlist") as? [[String: Any]]) ?? []
        let over = (get("bt_hat") as? [String: Any]) ?? [:]
        func ov(_ n: String, _ d: Double) -> Double { bnum(over[n]) ?? d }
        var merged: [Hat] = Seeds.hatBuiltin().compactMap { b in
            let n = Val.str(b["name"]); guard !n.isEmpty, let h = bnum(b["hat"]) else { return nil }
            return Hat(name: n, hat: ov(n, h), lat: bnum(b["lat"]), lon: bnum(b["lon"]), cc: Val.str(b["cc"]), builtin: true)
        }
        // ★ 나라 자료에 실려 온 기준값을 얹는다 (일본 最高水面). hat 이 없는 지점은 안 싣는다 — 「없음」 이 「0」 으로 읽히면 배가 다리에 부딪힌다
        for sp in (Wx.shared.tide?["spots"] as? [[String: Any]]) ?? [] {
            guard let h = bnum(sp["hat"]), h > 0 else { continue }
            let n = Val.str(sp["name"]); if n.isEmpty || merged.contains(where: { $0.name == n }) { continue }
            merged.append(Hat(name: n, hat: ov(n, h), lat: bnum(sp["lat"]), lon: bnum(sp["lon"]), cc: Val.str(sp["cc"]), builtin: true))
        }
        for x in custom {
            let n = Val.str(x["name"]); guard !n.isEmpty, let h = bnum(x["hat"]), !merged.contains(where: { $0.name == n }) else { continue }
            merged.append(Hat(name: n, hat: h, lat: bnum(x["lat"]), lon: bnum(x["lon"]), cc: Val.str(x["cc"]), builtin: false))
        }
        return merged
    }
    func sel() -> [String: Any] { (get("bt_hatsel") as? [String: Any]) ?? ["mode": "auto"] }
    // 자동: 지금 보는 지점에서 가장 가까운 기준지역
    func current(_ lat: Double?, _ lon: Double?) -> (Hat, Bool)? {
        let list = hatList(); guard !list.isEmpty else { return nil }
        let s = sel()
        if Val.str(s["mode"]) == "manual", let f = list.first(where: { $0.name == Val.str(s["name"]) }) { return (f, false) }
        var best = list[0], bd = 1e9
        if let lat, let lon {
            for x in list { guard let la = x.lat, let lo = x.lon else { continue }
                let d = (la - lat) * (la - lat) + (lo - lon) * (lo - lon); if d < bd { bd = d; best = x } }
        }
        return (best, true)
    }
    func pick(_ name: String?) { put("bt_hatsel", name.map { ["mode": "manual", "name": $0] } ?? ["mode": "auto"]); bump() }
    func addHat(_ name: String, _ hat: Double, _ lat: Double?, _ lon: Double?) {
        var l = (get("bt_hatlist") as? [[String: Any]]) ?? []
        l.append(["name": name, "hat": hat, "lat": lat ?? NSNull(), "lon": lon ?? NSNull()]); put("bt_hatlist", l); bump()
    }
    func editHat(_ x: Hat, _ hat: Double) {
        if x.builtin { var o = (get("bt_hat") as? [String: Any]) ?? [:]; o[x.name] = hat; put("bt_hat", o) }
        else { let l = ((get("bt_hatlist") as? [[String: Any]]) ?? []).map { e -> [String: Any] in var e = e; if Val.str(e["name"]) == x.name { e["hat"] = hat }; return e }; put("bt_hatlist", l) }
        bump()
    }
    func delHat(_ name: String) {
        put("bt_hatlist", ((get("bt_hatlist") as? [[String: Any]]) ?? []).filter { Val.str($0["name"]) != name })
        let s = sel(); if Val.str(s["mode"]) == "manual" && Val.str(s["name"]) == name { put("bt_hatsel", ["mode": "auto"]) }
        bump()
    }
    // 옛 boatSpec — 배 제원에서 읽는다. 배마다 다르다 (여유는 기본 1.0)
    static func spec(_ boat: J?, _ k: String, _ def: Double = 0) -> Double {
        let sp = boat?.o["spec"] as? [String: Any]
        if let v = bnum(sp?[k]) ?? Double(Val.str(sp?[k])), v.isFinite, v > 0 { return v }
        return def
    }
}

// 숫자 하나 (NSNumber · 글자) — 「없음」 은 nil
private func bnum(_ v: Any?) -> Double? {
    if let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.doubleValue }
    if let s = v as? String { return Double(s) }
    return nil
}
private func f2(_ v: Double) -> String { let s = String(format: "%.2f", v); return I18n.lang() == "ru" ? s.replacingOccurrences(of: ".", with: ",") : s }

// 옛 bridgeCard — 해도 높이 + 통과 시각 → 통과 높이 숫자
struct BridgeCard: View {
    let place: WxPlace
    let src: Bridge.Src?
    let defTs: Double
    let boat: J?
    let locked: Bool
    let onSpec: () -> Void
    @ObservedObject private var br = Bridge.shared
    @ObservedObject private var w = Wx.shared
    @State private var quick = ""                  // 옛 quickClr — 즉석 입력한 해도 높이(m)
    @State private var bridgeT: Date? = nil        // 옛 bridgeT — 통과 예정 시각
    @State private var hatOpen = false
    @State private var tideOpen = false

    var body: some View {
        let look = Store.shared.theme
        _ = br.tick; _ = w.tide
        // ★ 옛 5.2 — 조화상수 관측소는 그 자리의 약최고고조위(HAT)를 스스로 안다. 조위와 기준면이 같은 자료여야 다리 셈이 맞는다
        let cur: (Bridge.Hat, Bool)? = (src?.hc == true && src?.safe == true && src?.hat != nil)
            ? (Bridge.Hat(name: src!.name, hat: src!.hat!, lat: nil, lon: nil, cc: "", builtin: true), true) : br.current(place.lat, place.lon)
        let ad = Bridge.spec(boat, "airDraft"), mg = Bridge.spec(boat, "margin", 1.0)
        let bt = bridgeT ?? Date(timeIntervalSince1970: defTs / 1000)
        let quickClr = Double(quick.replacingOccurrences(of: ",", with: ".")).flatMap { $0 > 0 ? $0 : nil }
        let good = OldColor.of(0x5FB894, look), warn = OldColor.of(0xD9AE63, look), bad = OldColor.of(0xE4756A, look)
        let mrm = OldColor.of(0x8098AD, look), qc = OldColor.of(0x84898F, look), qb = OldColor.of(0xC4C8CD, look)
        // 옛 .wxtide — 유리 칸 rgba(9,24,39,.55) · 모서리 16 · 안쪽 13 14 8
        return VStack(alignment: .leading, spacing: 0) {
            // 옛 .wxtidetop — b 「다리 통과높이」(14 · 500 · var(--th)) · span(11px var(--tm)) 「기준 <b>이름 값</b>(자동)」 [지역](.mrbtn)
            FlowWrap(sp: 6) {
                Text(I18n.t("다리 통과높이")).font(.bt(size: 14, weight: .medium)).foregroundStyle(OldColor.of(0xF1F7FC, look))
                HStack(spacing: 6) {
                    if let cur {
                        (Text(I18n.t("기준") + " ").font(.bt(size: 11)).foregroundColor(OldColor.of(0x8AA0B4, look))
                         + Text(cur.0.name + " " + f2(cur.0.hat)).font(.bt(size: 14, weight: .medium)).foregroundColor(OldColor.of(0xF1F7FC, look))
                         + Text(cur.1 ? I18n.t("(자동)") : "").font(.bt(size: 11)).foregroundColor(OldColor.of(0x8AA0B4, look)))
                    }
                    Button(I18n.t("지역")) { hatOpen = true }.buttonStyle(.mr)
                }
            }.padding(.bottom, 6)
            // 옛 .qrow — 13px #C4C8CD · 칸(폭 80 · #181B1F · 선 #2B2F35 · 모서리 10 · 750 가운데) · 위 4 아래 8
            HStack(spacing: 8) {
                Text(I18n.t("해도 높이")).font(.bt(size: 13)).foregroundStyle(qb)
                TextField("20.0", text: $quick).keyboardType(.decimalPad)
                    .font(.bt(size: 16, weight: .heavy)).multilineTextAlignment(.center).foregroundStyle(OldColor.of(0xF2F3F5, look))   // 칸 글은 16 이상
                    .padding(.horizontal, 10).padding(.vertical, 8).frame(width: 80)
                    .background(RoundedRectangle(cornerRadius: 10).fill(OldColor.of(0x181B1F, look)))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(OldColor.of(0x2B2F35, look), lineWidth: 1))
                Text("m").font(.bt(size: 13)).foregroundStyle(qb)
            }.padding(.top, 4).padding(.bottom, 8)
            HStack(spacing: 8) {
                Text(I18n.t("통과 시각")).font(.bt(size: 13)).foregroundStyle(qb)
                DatePicker("", selection: Binding(get: { bt }, set: { bridgeT = $0 }), displayedComponents: [.date, .hourAndMinute]).labelsHidden()
                // 옛 .mrbtn.edt2
                if !locked { Button(I18n.t("지금")) { bridgeT = Date() }.buttonStyle(.mr) }
            }.padding(.top, 4).padding(.bottom, 8)
            result(quickClr, cur, ad, mg, bt, good, warn, bad)
            // 옛 .qcfg — 11.5px #84898F · b #C4C8CD · 사이 6
            FlowWrap(sp: 6) {
                (Text(I18n.t("배 높이") + " ").foregroundColor(qc) + Text(ad > 0 ? Oth.nU(f2(ad), "m") : I18n.t("미입력")).bold().foregroundColor(qb)).font(.bt(size: 11.5))
                if !locked && boat != nil { Button(I18n.t("변경"), action: onSpec).buttonStyle(.mr) }
                (Text(I18n.t("· 여유")).foregroundColor(qc) + Text(String(format: "%.1f", mg) + "m").bold().foregroundColor(qb)).font(.bt(size: 11.5))
                if !locked && boat != nil { Button(I18n.t("변경"), action: onSpec).buttonStyle(.mr) }
            }
            // 옛 .mrm(12px #8098AD · 위 7) 물때 출처 + [직접 입력] · [수정](.mrbtn.edt)
            Group {
                if src == nil {
                    srcRow(I18n.t("물때 자료가 아직 없습니다. 만조·간조를 직접 입력할 수도 있습니다."), "직접 입력", mrm)
                } else if src?.manual == true {
                    srcRow(I18n.t("직접 입력한 만조·간조 사용 중"), "수정", mrm)
                } else if src?.est == true {
                    srcRow(I18n.t("참고용 물때를 사용하고 있습니다. 정확한 값을 아시면 직접 입력해 주세요. 입력한 값을 사용합니다."), "직접 입력", mrm)
                } else if let s = src, s.hc {
                    srcRow(I18n.tsub(s.model ? "위성 조석 모형(EOT20)의 {spot} 부근({km}km) 조화상수로 계산한 물때입니다." : "{spot} 조위관측소({km}km)의 조화상수로 계산한 물때입니다.",
                                     ["spot": Names.nameFor(s.name), "km": String(Int((s.dist ?? 0).rounded()))]), "직접 입력", mrm)
                }
            }.padding(.top, 7)
        }
        .padding(.horizontal, 14).padding(.top, 13).padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(OldColor.of(0x091827, 0.55, look)))
        // ★ 옛 #hatPanelOv 는 창이 아니라 「화면」 이다 (screenPush · 머리줄 이름 = .mrtop > b · 머리줄 ← 로 닫기)
        .fullScreenCover(isPresented: $hatOpen) {
            NavigationStack {
                HatPanel(place: place, locked: locked)
                    .navigationTitle(I18n.t("기준값 (약최고고조위 HAT)")).navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button { hatOpen = false } label: { Image(systemName: "chevron.left") }.accessibilityLabel(I18n.t("뒤로"))
                        }
                    }
            }.modifier(LookRoot(theme: Store.shared.theme, size: Store.shared.size))
        }
        .sheet(isPresented: $tideOpen) { TideInputSheet() }
    }

    // ★ 글자 잇기는 줄마다 나눈다 — 한 줄에 길게 이으면 맥의 셈틀이 시간 안에 못 푼다 (c4167aa 빌드 실패)
    private func curLine(_ cur: (Bridge.Hat, Bool)) -> String {
        var s: String = I18n.t("기준")
        s += " " + cur.0.name
        s += " " + f2(cur.0.hat)
        if cur.1 { s += I18n.t("(자동)") }
        return s
    }
    private func sumLine(_ q: Double, _ hat: Double, _ tv: Double, _ pad: Double, _ clr: Double) -> String {
        var s: String = String(format: "%.1f", q)
        s += " + (" + f2(hat)
        s += " − " + f2(tv) + ")"
        if pad > 0 { s += " − " + String(format: "%.1f", pad) }
        s += " = " + f2(clr)
        return s
    }
    // 옛 bridgeResult
    // 옛 .qsub — 「해당 시각 조위 … · 여유 <b>m</b> — <b>판정</b>」 (글자 잇기는 줄마다 나눈다 — 맥 셈틀 시간)
    private func qsubLine(_ tv: Double, _ ad: Double, _ m: Double, _ verdict: String, _ qs: Color, _ col: Color) -> Text {
        var head: String = I18n.tsub("해당 시각 조위 {t}cm · 배 높이 {h}m", ["t": String(Int((tv * 100).rounded())), "h": f2(ad)])
        head += " · " + I18n.t("여유") + " "
        var out: Text = Text(head).foregroundColor(qs)
        out = out + Text(Oth.nU(f2(m), "m")).fontWeight(.heavy).foregroundColor(col)
        out = out + Text(" — ").foregroundColor(qs)
        out = out + Text(verdict).fontWeight(.heavy).foregroundColor(col)
        return out
    }
    // 옛 .mrm 한 줄 + [직접 입력/수정](.mrbtn.edt)
    private func srcRow(_ txt: String, _ btn: String, _ c: Color) -> some View {
        FlowWrap(sp: 6) {
            Text(txt).font(.bt(size: 12)).foregroundStyle(c)
            if !locked { Button(I18n.t(btn)) { tideOpen = true }.buttonStyle(.mr) }
        }
    }
    // 옛 bridgeResult — .qres(유리 칸 · 모서리 14 · 안쪽 12 14 · 가운데 · 위 10 아래 12)
    //   .qbig 34 · 850 · -.02em (i 17 · 700) · .qsub 12 #9BA1A9 위 6 (b 800) · .qsub2 10.5 #8AA0B4 위 4
    @ViewBuilder private func result(_ quickClr: Double?, _ cur: (Bridge.Hat, Bool)?, _ ad: Double, _ mg: Double, _ bt: Date, _ good: Color, _ warn: Color, _ bad: Color) -> some View {
        let look = Store.shared.theme
        let qs = OldColor.of(0x9BA1A9, look), q2 = OldColor.of(0x8AA0B4, look)
        if quickClr != nil && !(ad > 0) {
            QRes {
                Text(Rich.safe(I18n.t("배 높이(공기흘수)를 먼저 입력해 주세요. 아래 <b>변경</b>에서 안테나 끝까지의 실측값을 입력합니다."), nil)).font(.bt(size: 12)).foregroundStyle(warn)
                Text(I18n.t("입력하지 않으면 통과 여부를 계산할 수 없습니다.")).font(.bt(size: 12)).foregroundStyle(warn)
            }
        } else if quickClr != nil, let src, src.est || (src.hc && !src.safe) {
            // ★ 5.0 — 참고용 물때에는 기본수준면이 없다. 여기서 숫자를 내면 그것을 믿고 배가 들어간다
            // ★ 5.2 — 조화상수 물때에는 기준면이 있지만, 관측소가 멀면 그 기준면도 이 자리 것이 아니다
            QRes {
                Text(src.est ? I18n.t("이 위치는 참고용 물때라 다리 통과를 계산하지 않습니다.")
                     : src.model ? I18n.t("조석 모형으로 계산한 물때라 다리 통과를 계산하지 않습니다.")
                     : I18n.tsub("가장 가까운 조위관측소가 {km}km 떨어져 있어 다리 통과를 계산하지 않습니다.", ["km": String(Int((src.dist ?? 0).rounded()))]))
                    .font(.bt(size: 12)).foregroundStyle(warn)
                Text(I18n.t(src.model ? "만조·간조를 직접 입력하시면 계산해 드립니다." : "참고용 물때에는 기본수준면이 없습니다. 만조·간조를 직접 입력하시면 계산해 드립니다."))
                    .font(.bt(size: 12)).foregroundStyle(warn)
            }
        } else if let q = quickClr, let src, let cur {
            if let tv = Wx.tideAt(bt.timeIntervalSince1970 * 1000, src.pts) {
                // ★ 5.10 — 조석 모형 값이면 통과 높이를 여유(pad)만큼 낮게 잡는다 (안전한 쪽)
                let pad = src.pad
                let clr = q + (cur.0.hat - tv) - pad
                let m = clr - ad
                let col = m >= mg ? good : m >= 0 ? warn : bad
                let verdict = I18n.t(m >= mg ? "통과 가능" : m >= 0 ? "여유 부족 · 위험" : "통과 불가")
                QRes {
                    (Text(I18n.lang() == "ru" ? f2(clr).replacingOccurrences(of: ".", with: ",") : f2(clr)).font(.bt(size: 34, weight: .black)).kerning(-0.02 * 34)
                     + Text(Oth.uSym("m")).font(.bt(size: 17, weight: .bold))).foregroundStyle(col)
                    qsubLine(tv, ad, m, verdict, qs, col).font(.bt(size: 12))
                    Text(sumLine(q, cur.0.hat, tv, pad, clr)).font(.bt(size: 10.5)).monospacedDigit().foregroundStyle(q2).padding(.top, 4 - 6)
                    if pad > 0 { Text(I18n.tsub("조석 모형 값이라 {m}m 더 낮게 잡았습니다", ["m": String(format: "%.1f", pad)])).font(.bt(size: 10.5)).foregroundStyle(q2).padding(.top, 4 - 6) }
                }
            } else {
                QRes { Text(I18n.t("해당 시각의 조위 자료가 없습니다 (물때 제공 범위를 벗어남)")).font(.bt(size: 12)).foregroundStyle(qs) }
            }
        }
    }
}

// 옛 .qres 상자
private struct QRes<C: View>: View {
    @ViewBuilder let c: () -> C
    var body: some View {
        VStack(spacing: 6) { c() }.multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 14).fill(OldColor.of(0x091827, 0.55, Store.shared.theme)))
            .padding(.top, 10).padding(.bottom, 12)
    }
}

// 옛 hatPanel — 자동 · 지역마다 하나(수정 · 더한 것은 삭제) · 「+ 지역 추가」, 나라가 둘 이상이면 나라별로 묶는다
private struct HatPanel: View {
    let place: WxPlace
    let locked: Bool
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var br = Bridge.shared
    @State private var form: Bridge.Hat? = nil
    @State private var adding = false

    private func ofX(_ x: Bridge.Hat) -> String { Berth.countryOf(J(o: ["cc": x.cc, "lat": x.lat ?? NSNull(), "lon": x.lon ?? NSNull()])) }
    var body: some View {
        _ = br.tick
        let all = br.hatList(), sel = br.sel(), cur = br.current(place.lat, place.lon)
        let cs = Berth.COUNTRIES.filter { cn in all.contains { ofX($0) == cn.k } }
        return ScrollView {
            // 옛 #hatPanelBody — .mrtop(b · [닫기]) · .hexp · .hrowi(라디오 · <b>이름</b> 값 · [수정][삭제](.edt)) · .vsec 나라 묶음 · [+ 지역 추가](.tab.edt)
            VStack(alignment: .leading, spacing: 0) {
                let lk = Store.shared.theme
                HStack {
                    // 옛 마지막 .mrtop b{10px · 600 · .16em · var(--td) #6B8298}
                    Text(I18n.t("기준값 (약최고고조위 HAT)")).font(.bt(size: 10, weight: .semibold)).tracking(1.6).foregroundStyle(OldColor.of(0x6B8298, lk)).frame(maxWidth: .infinity, alignment: .leading)
                    Button(I18n.t("닫기")) { dismiss() }.buttonStyle(.mr)      // 옛 .mrtop .mrbtn
                }.padding(.bottom, 8)
                // 옛 .hexp{11.5px · 줄 1.6 · 위 4 아래 12}
                Text(I18n.t("해도의 교량 높이는 이 기준면을 기준으로 표기됩니다. 통과 높이 = 해도 높이 + (기준값 − 조위). 기준값은 지역마다 다르므로 항해하는 지역에 맞게 선택해 주세요."))
                    .font(.bt(size: 11.5)).lineSpacing(11.5 * 0.6 - 3).foregroundStyle(OldColor.of(0x8AA0B4, lk)).padding(.top, 4).padding(.bottom, 12)   // 마지막 .hexp #8AA0B4
                hrowi {
                    radio(Val.str(sel["mode"]) != "manual") { br.pick(nil) } label: {
                        Text(I18n.t("자동")).bold() + Text(" " + (cur.map { I18n.tsub("— 현재 위치에서 가장 가까운 지역 (지금: {n} {v})", ["n": $0.0.name, "v": f2($0.0.hat)]) } ?? ""))
                    }
                }
                if cs.count < 2 { ForEach(all, id: \.name) { one($0, sel) } }
                else {
                    ForEach(cs, id: \.k) { cn in
                        vsec(I18n.t(cn.name))
                        ForEach(all.filter { ofX($0) == cn.k }, id: \.name) { one($0, sel) }
                    }
                    let rest = all.filter { ofX($0).isEmpty }
                    if !rest.isEmpty { vsec(I18n.t("그 밖")); ForEach(rest, id: \.name) { one($0, sel) } }
                }
                // 옛 .tab.edt — 보기 전용이면 감춘다 (body.locked .edt)
                if !locked { Button(I18n.t("+ 지역 추가")) { adding = true }.buttonStyle(OldTab(on: false, look: lk)).padding(.vertical, 10) }
            }.padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 26)   // 옛 화면 여백 14px 20px
        }
        .sheet(item: Binding(get: { form.map { HatBox(h: $0) } }, set: { form = $0?.h })) { b in
            HatFormSheet(title: b.h.name, sub: I18n.t("약최고고조위 (m)"), edit: b.h, all: all) { v in if let v { br.editHat(b.h, v.1) } }
        }
        .sheet(isPresented: $adding) {
            HatFormSheet(title: I18n.t("약최고고조위 추가"), sub: I18n.t("다리 통과 높이를 계산할 때 사용하는 기준값입니다"), edit: nil, all: all) { v in
                if let v { br.addHat(v.0, v.1, place.lat, place.lon) }
            }
        }
    }
    private func one(_ x: Bridge.Hat, _ sel: [String: Any]) -> some View {
        hrowi {
            radio(Val.str(sel["mode"]) == "manual" && Val.str(sel["name"]) == x.name) { br.pick(x.name) } label: {
                Text(I18n.t(x.name)).bold() + Text(" " + f2(x.hat))
            }
            // 옛 [수정](.mrbtn.edt) · [삭제](.mrbtn.warn.edt) — 보기 전용이면 감춘다
            if !locked {
                Button(I18n.t("수정")) { form = x }.buttonStyle(.mr)
                if !x.builtin {
                    Button(I18n.t("삭제")) {
                        Task { if await Say.ask(I18n.tsub("\"{name}\" 기준값을 삭제할까요?", ["name": x.name]), ok: I18n.t("삭제"), warn: true) { br.delHat(x.name) } }
                    }.buttonStyle(.warn)
                }
            }
        }
    }
    // 옛 .hrowi{위아래 9 · 아래 선 rgba(255,255,255,.06)} · label{14px · 450 · var(--tx) · 사이 9} · 라디오 17px #9CC6E8
    private func hrowi<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 8) { c() }.padding(.vertical, 9)
            .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0xFFFFFF, 0.06, Store.shared.theme)).frame(height: 1) }
    }
    private func radio(_ on: Bool, _ act: @escaping () -> Void, label: () -> Text) -> some View {
        let lk = Store.shared.theme
        return Button(action: act) {
            HStack(spacing: 9) {
                Image(systemName: on ? "largecircle.fill.circle" : "circle").font(.system(size: 17)).foregroundStyle(OldColor.of(0x9CC6E8, lk))
                label().font(.bt(size: 14)).foregroundStyle(OldColor.of(0xD6E2EC, lk)).multilineTextAlignment(.leading)
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    // 옛 .vsec{padding 14 20 4 · var(--tm) · 12.5px · .02em}
    private func vsec(_ t: String) -> some View {
        Text(t).font(.bt(size: 12.5)).kerning(0.02 * 12.5).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme))
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 4)
    }
}
private struct HatBox: Identifiable { let h: Bridge.Hat; var id: String { h.name } }

// 옛 hatAddOne · hatEditOne 의 창 — 새로 넣을 때는 지역 이름과 값, 고칠 때는 값만
private struct HatFormSheet: View {
    let title: String
    let sub: String
    let edit: Bridge.Hat?
    let all: [Bridge.Hat]
    let onDone: ((String, Double)?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var hat = ""
    @State private var errN = ""
    @State private var errH = ""
    var body: some View {
        NavigationStack {
            // 옛 #formBody — #formSub · .frow(칸 이름 위 · 어두운 칸)
            ScrollView { VStack(alignment: .leading, spacing: 0) {
                FormSub(text: sub)
                if edit == nil { FField(label: "지역 이름", v: $name, ph: "예: 사키토마리", err: errN) }
                FField(label: "약최고고조위 (m)", v: $hat, ph: "3.62", err: errH, num: true)
            }.padding(.horizontal, 36).padding(.vertical, 12) }   // 옛 .formBox 안 20 + #formBody 안 16
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            // 옛 약최고고조위 추가 · 수정 openForm — 맨 아래 [취소] [추가/저장]
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FormFoot(okText: edit == nil ? "추가" : "저장", onOk: { ok() }, onCancel: { onDone(nil); dismiss() })
            }
        }
        .onAppear { if let edit { hat = String(edit.hat) } }
    }
    private func ok() {
        let n = Double(hat.replacingOccurrences(of: ",", with: "."))
        if edit == nil {
            let nm = name.trimmingCharacters(in: .whitespaces)
            if nm.isEmpty { errN = I18n.t("지역 이름을 입력해 주세요"); return }
            guard let n, n > 0 else { errH = I18n.t("약최고고조위를 미터 단위 숫자로 입력해 주세요"); return }
            if all.contains(where: { $0.name == nm }) { errN = I18n.t("이미 등록된 이름입니다."); return }
            onDone((nm, n)); dismiss()
        } else {
            guard let n, n > 0 else { errH = I18n.t("미터 단위 숫자로 입력해 주세요"); return }
            onDone((edit!.name, n)); dismiss()
        }
    }
}

// 옛 tideInput — 오늘 물때 입력 (한 줄에 하나씩 · 시각,높이cm)
private struct TideInputSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var txt = ""
    @State private var err = ""
    var body: some View {
        NavigationStack {
            // 옛 #formBody — #formSub · .frow(칸 이름 위 · 어두운 칸)
            ScrollView { VStack(alignment: .leading, spacing: 0) {
                FormSub(text: "한 줄에 하나씩 · 시각,높이cm")
                FField(label: "만조·간조 시각과 높이", v: $txt, ph: "04:08,88\n10:01,291\n15:59,56\n22:35,335", multi: true, rows: 6, err: err)
            }.padding(.horizontal, 36).padding(.vertical, 12) }   // 옛 .formBox 안 20 + #formBody 안 16
            .navigationTitle(I18n.t("오늘 물때 입력")).navigationBarTitleDisplayMode(.inline)
            // 옛 tideInput openForm — 맨 아래 [취소] [저장]
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FormFoot(okText: "저장", onOk: {
                    let rows = Bridge.parseRows(txt)
                    if rows.count < 2 { err = I18n.t("만조와 간조를 각각 하나 이상 입력해 주세요."); return }
                    Bridge.shared.saveManual(rows); dismiss()
                }, onCancel: { dismiss() })
            }
        }
        .onAppear {
            if let cur = Bridge.shared.manualRows(), Val.str(cur["date"]) == Bridge.today() {
                txt = ((cur["rows"] as? [[String: Any]]) ?? []).map { Val.str($0["time"]) + "," + String(Int(bnum($0["cm"]) ?? 0)) }.joined(separator: "\n")
            }
        }
    }
}

// 옛 wxwarn · wxfoot 의 조화상수 갈래 — 안내와 출처. ★ 출처는 지우지 마십시오 — 면허(CC BY 4.0) 조건입니다.
struct HcNote: View {
    let src: Bridge.Src?
    var body: some View {
        if let src, src.est, let cal = src.cal { Text(Rich.safe(calText(cal), amb)).modifier(WxWarn()) }
        else if let src, src.est {
            // 옛 wxwarn 둘째 갈래 — 보정하지 못한 참고용 물때
            Text(Rich.safe(I18n.t("이 위치는 가까이에 조위관측소가 없어, 세계 조석 모형으로 계산한 <b>참고용</b> 물때입니다. 만조·간조 시각과 높이는 <b>해도나 해당 국가의 조석표에서 확인해 주세요.</b> 높이는 <b>최근 며칠 중 가장 낮은 수위를 0</b>으로 잡은 값이라 기본수준면이 아닙니다. <b>다리 통과와 수심 판단에는 사용하지 마세요.</b>"), amb))
                .modifier(WxWarn())
        }
        else if let src, src.hc { hc(src) }
        else {
            // 옛 wxwarn 마지막 갈래 — 조화상수 물때가 아닐 때 (나라 만조 · 간조 자료를 보간한 값)
            Text(Rich.safe(I18n.t("조위는 국립해양조사원 만조·간조 자료를 보간한 <b>근사값</b>입니다 (오차 ±10~20cm). 실제 교량 통과 전에는 반드시 VTS에 확인하고, 안테나를 포함한 실측 높이로 판단해 주세요."), amb))
                .modifier(WxWarn())
        }
    }
    private var amb: Color { OldColor.of(0xD9AE63, Store.shared.theme) }      // 옛 .wxwarn b
    // 옛 wxwarn 첫 갈래 — 가까운 조화상수 점에 맞춰 보정한 참고용 물때
    private func calText(_ cal: HcJs.Cal) -> String {
        let lag = (cal.lagMin > 0 ? "+" : "") + String(cal.lagMin)
        let m: [String: String] = ["ref": Names.nameFor(cal.ref), "km": String(Int(cal.refKm.rounded())), "lag": lag, "k": String(format: "%.2f", cal.k)]
        return I18n.tsub("이 위치는 가까이에 조위관측소가 없어, 세계 조석 모형 값을 <b>{ref}</b>({km}km)의 조화상수에 맞춰 <b>보정한 참고용</b> 물때입니다 (시각 {lag}분 · 조차 {k}배 보정). 높이는 그 지점의 기본수준면으로 환산한 값이라 이 위치의 기준면과 다를 수 있습니다. <b>다리 통과와 수심 판단에는 사용하지 않습니다.</b>", m)
    }
    private func hc(_ src: Bridge.Src) -> some View {
        let km = String(Int((src.dist ?? 0).rounded()))
        return VStack(alignment: .leading, spacing: 4) {
            Text(Rich.safe(I18n.tsub(src.model ? "이 물때는 위성 조석 모형 <b>EOT20</b>에서 추출한 <b>{spot}</b> 부근({km}km)의 <b>조화상수</b>로 계산한 것입니다. 높이는 <b>최저천문조위(LAT)</b> 위 높이입니다. 다리 밑을 지나기 전에는 <b>해도와 VTS로 확인해 주세요.</b>"
                : "이 물때는 <b>{spot}</b> 조위관측소({km}km)의 <b>조화상수</b>로 계산한 것입니다. 각국 수로 기관이 조석표를 만들 때와 같은 방식입니다. 높이는 그 관측소의 <b>기본수준면</b> 위 높이입니다. 다리 밑을 지나기 전에는 <b>해도와 VTS로 확인해 주세요.</b>",
                ["spot": Names.nameFor(src.name), "km": km]), amb)).modifier(WxWarn())
            Text(src.model ? I18n.t("조석 모형") + " — EOT20 (Hart-Davis et al. 2021 · DGFI-TUM · SEANOE, CC BY 4.0)"
                 : I18n.t("조위 조화상수") + " — Neaps tide database (NOAA · TICON-4, CC BY 4.0)").font(.bt(size: 11)).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme))   /* 옛 .wxfoot 11px var(--tm) */
        }
    }
}

// 옛 .wxwarn — 노란 옅은 바탕 rgba(217,174,99,.10) · 왼쪽 선 2px rgba(217,174,99,.5) · 오른쪽 모서리 8 · 안쪽 9×12 · 11px var(--tm) · 줄 1.65
private struct WxWarn: ViewModifier {
    func body(content: Content) -> some View {
        let lk = Store.shared.theme
        return content.font(.bt(size: 11)).lineSpacing(11 * 0.65 - 3).foregroundStyle(OldColor.of(0x8AA0B4, lk))
            .padding(.horizontal, 12).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
            .background(RightRound8().fill(OldColor.of(0xD9AE63, 0.10, lk)))
            .overlay(alignment: .leading) { Rectangle().fill(OldColor.of(0xD9AE63, 0.5, lk)).frame(width: 2) }
            .padding(.top, 12)
    }
}
// 옛 border-radius:0 8px 8px 0 (iOS 16 에는 UnevenRoundedRectangle 이 없다)
private struct RightRound8: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); let c: CGFloat = min(8, r.height / 2)
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - c, y: r.minY + c), radius: c, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addArc(center: CGPoint(x: r.maxX - c, y: r.maxY - c), radius: c, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}
