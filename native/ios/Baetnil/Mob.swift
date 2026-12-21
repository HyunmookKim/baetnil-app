import SwiftUI

/*
 * ===== 사람 빠짐 (옛 mobMark · mobLastKnown · mobLog · mobPaint · mobClose · sosCc · sosInfo · mobFabSync, 4.66~4.110) =====
 *
 * ★ 눌렸다. 묻지 않는다.
 *   사람이 빠지면 배는 계속 가고, 눈을 떼면 바다에서 사람을 다시 찾기가 거의 불가능하다.
 *   확인창을 띄우는 몇 초가 그대로 거리가 된다. 잘못 눌렀으면 끄면 된다.
 *   ① 이미 아는 자리(항적 마지막 점 · 항해일지 자리)로 곧바로 찍고 화면을 연다
 *   ② 그다음 새 위치를 받아 고친다. GPS 를 기다리며 빈 화면을 보여 주지 않는다
 * ★ 단추는 항해 중(항적 기록 중)에만 뜬다 — 옛 mobFabSync(trkOn()).
 * ★ 걸 번호는 사람이 빠진 그 자리의 나라로 정한다 (한국 119 · 일본 118 · 러시아 112), 자리를 모르면 쓰는 말로, 그것도 모르면 112.
 */
@MainActor final class Mob: ObservableObject {
    static let shared = Mob()
    struct At: Equatable { var lat: Double?; var lon: Double?; var at: Date; var from: String; var logged = false }
    struct Known { let lat: Double; let lon: Double; let from: String }
    @Published var at: At? = nil

    private static func idMs(_ j: J) -> Int64 { Int64(j.id.split(separator: "-").first.map(String.init) ?? "") ?? 0 }
    // 옛 앱은 voyage 배열 끝이 가장 나중에 만든 항해다. 새 앱 목록은 차례가 없어 만든 차례로 다시 줄 세운다
    static func ordered(_ vs: [J]) -> [J] {
        vs.sorted { a, b in
            let da = a.s("date") ?? "", db = b.s("date") ?? ""
            if da != db { return da < db }
            let ta = a.s("timeOut") ?? "", tb = b.s("timeOut") ?? ""
            if ta != tb { return ta < tb }
            return idMs(a) < idMs(b)
        }
    }
    static func voyages() -> [J] {
        guard let b = Store.shared.boat?.id else { return [] }
        return ordered(Store.shared.allRecs(b, "voyage"))
    }
    private static func ll(_ v: Any?) -> (Double, Double)? {
        guard let o = v as? [String: Any] else { return nil }
        let j = J(o: o)
        guard let la = j.n("lat"), let lo = j.n("lon"), la.isFinite, lo.isFinite else { return nil }
        return (la, lo)
    }
    // 옛 mobLastKnown — 새로 받지 않고 지금 손에 있는 것 중 제일 최근 것
    static func lastKnown() -> Known? {
        if let p = Trk.now?.pts.last, p.la.isFinite, p.lo.isFinite { return Known(lat: p.la, lon: p.lo, from: "항적") }
        for v in voyages().reversed() {
            let logs = v.arr("logs").compactMap { $0 as? [String: Any] }
            for g in logs.reversed() { if let q = ll(g["pos"]) { return Known(lat: q.0, lon: q.1, from: "중간 기록") } }
            if let q = ll(v.o["posIn"]) ?? ll(v.o["posOut"]) { return Known(lat: q.0, lon: q.1, from: "항해일지") }
        }
        return nil
    }
    func mark() {
        let k = Mob.lastKnown()
        at = At(lat: k?.lat, lon: k?.lon, at: Date(), from: k?.from ?? "")
    }
    func close() { at = nil }

    // 옛 mobLog — 항해일지에 한 줄로 남긴다 (마지막 항해에, 한 번만)
    func log() {
        guard var a = at, !a.logged, let v = Mob.voyages().last else { return }
        let c = Calendar.current.dateComponents([.hour, .minute], from: a.at)
        let hm = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        var g: [String: Any] = ["id": Store.newId(), "time": hm, "kind": "사람 빠짐", "text": I18n.t("사람 빠짐 — 위치를 표시했습니다")]
        if let la = a.lat, let lo = a.lon { g["pos"] = ["lat": la, "lon": lo] } else { g["pos"] = NSNull() }
        a.logged = true
        at = a
        Trk.saveVoyage(v.with(["logs": v.arr("logs") + [g as Any]]))
    }

    // 옛 mobBearing — 두 자리 사이의 방위 (도, 0=북 90=동)
    nonisolated static func bearing(_ la1: Double, _ lo1: Double, _ la2: Double, _ lo2: Double) -> Double {
        let r = Double.pi / 180
        let y = sin((lo2 - lo1) * r) * cos(la2 * r)
        let x = cos(la1 * r) * sin(la2 * r) - sin(la1 * r) * cos(la2 * r) * cos((lo2 - lo1) * r)
        let d = atan2(y, x) / r
        return (d + 360).truncatingRemainder(dividingBy: 360)
    }
    // 옛 mobCompass — 16방위로 읽어 준다. 배 위에서는 「237도」보다 「남서」가 빠르다
    private static let N = ["북", "북북동", "북동", "동북동", "동", "동남동", "남동", "남남동", "남", "남남서", "남서", "서남서", "서", "서북서", "북서", "북북서"]
    nonisolated static func compass(_ deg: Double) -> String {
        let d = (deg.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return N[Int((d / 22.5).rounded()) % 16]
    }

    // 옛 SOS_BY_CC · sosCc · sosInfo
    private static let SOS: [String: (String, String)] = ["kr": ("119", "해경 119"), "jp": ("118", "해상보안청 118"), "ru": ("112", "긴급 112")]
    private static let CC_BY_LANG = ["ko": "kr", "ja": "jp", "ru": "ru"]
    func sosCc() -> String {
        var spots: [(Double, Double)] = []
        if let a = at, let la = a.lat, let lo = a.lon { spots.append((la, lo)) }
        if let k = Mob.lastKnown() { spots.append((k.lat, k.lon)) }
        for p in spots { let c = Berth.countryAt(p.0, p.1); if Mob.SOS[c] != nil { return c } }
        let c = Mob.CC_BY_LANG[I18n.lang()] ?? ""
        return Mob.SOS[c] != nil ? c : ""
    }
    func sosInfo() -> (String, String) { Mob.SOS[sosCc()] ?? ("112", "긴급 112") }
}

// 옛 #mobFab — 항해 중에만, 어느 탭에 있든 오른쪽 아래 (탭 막대 바로 위)
struct MobFab: View {
    @ObservedObject private var tick = TrkTick.shared
    @StateObject private var gate = FixGate("사람 빠짐 — 자리 표시")
    var body: some View {
        Group {
            if tick.n >= 0 && Trk.on() { fab }
        }
        .loginAsk(gate)
    }
    private func press() {
        Mob.shared.mark()
        // 그다음 새 위치를 받아 고친다 (받으면 더 정확해지고, 못 받아도 위의 자리는 남는다)
        gate.fix(false, 0) { p in
            if var a = Mob.shared.at, let p { a.lat = p.lat; a.lon = p.lon; a.from = "GPS"; Mob.shared.at = a }
            Mob.shared.log()
        }
    }
    private var fab: some View {
        Button(action: press) {
            HStack(spacing: 8) {
                Circle().fill(Color(hex: 0x2A0E0C)).frame(width: 11, height: 11)
                Text(I18n.t("사람 빠짐")).font(.system(size: 16, weight: .black)).tracking(0.32).foregroundStyle(Color(hex: 0x2A0E0C))
            }
            .padding(.horizontal, 20).frame(minHeight: 54)
            .background(Capsule().fill(Color(hex: 0xE4756A).opacity(0.92)))
            .shadow(color: .black.opacity(0.45), radius: 11, y: 8)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 12).padding(.bottom, 12)
    }
}

// 옛 #mobOv — 화면 전체를 덮는다 (어느 화면 위에서든)
struct MobLayer: View {
    @ObservedObject private var mob = Mob.shared
    @Environment(\.openURL) private var openURL
    @State private var beat = 0
    private let timer = Timer.publish(every: 3, on: .main, in: .common).autoconnect()
    var body: some View {
        if let a = mob.at {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x3A1414).opacity(0.94), Color(hex: 0x1E0A0C).opacity(0.96)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                box(a).frame(maxWidth: 420).padding(20)
            }
            .contentShape(Rectangle())
            .onReceive(timer) { _ in beat += 1 }   // 옛 mobTimer — 3초마다 지금 자리에서 방위 · 거리를 다시 잰다
        }
    }
    private func clock(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: d)
        return String(format: "%02d:%02d:%02d", c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }
    private func place(_ a: Mob.At) -> String {
        guard let la = a.lat, let lo = a.lon else { return I18n.t("위치를 받지 못했습니다") }
        return String(format: "%.5f, %.5f", la, lo)
    }
    private func dir(_ a: Mob.At) -> String {
        guard beat >= 0, let now = Mob.lastKnown(), let la = a.lat, let lo = a.lon else { return "" }
        let d = Wx.hav(now.lat, now.lon, la, lo) * 1000
        if d <= 5 { return "" }
        let deg = Mob.bearing(now.lat, now.lon, la, lo)
        let v: [String: Any] = ["c": I18n.t(Mob.compass(deg)), "d": Int(deg.rounded()), "m": Int(d.rounded())]
        return I18n.tsub("{c} {d}° · {m}m", v)
    }
    @ViewBuilder private func box(_ a: Mob.At) -> some View {
        let dv = dir(a)
        VStack(spacing: 0) {
            Text(I18n.t("사람 빠짐 — 이 자리")).font(.system(size: 22, weight: .black)).tracking(0.44).foregroundStyle(.white).padding(.bottom, 14)
            Text(clock(a.at)).font(.system(size: 44, weight: .black).monospacedDigit()).foregroundStyle(.white)
            Text(place(a)).font(.system(size: 19, weight: .bold).monospacedDigit()).foregroundStyle(Color(hex: 0xF0B9B2)).padding(.top, 8)
            if !dv.isEmpty {
                Text(dv).font(.system(size: 30, weight: .black)).foregroundStyle(.white).padding(.top, 12)
            }
            Text(I18n.t("이 위치를 확인하면서 돌아가세요. 익수자에게서 눈을 떼지 마세요.")).font(.system(size: 14)).lineSpacing(8)
                .foregroundStyle(Color(hex: 0xE8AEA7)).padding(.top, 16)
            buttons.padding(.top, 22)
        }
        .multilineTextAlignment(.center)
    }
    private var buttons: some View {
        let s = mob.sosInfo()
        return HStack(spacing: 10) {
            pill(I18n.t(s.1), Color(hex: 0xE4756A), Color(hex: 0x2A0E0C)) { if let u = URL(string: "tel:" + s.0) { openURL(u) } }
            pill(I18n.t("끄기@@사람빠짐"), Color.white.opacity(0.16), .white) { mob.close() }
        }
    }
    private func pill(_ s: String, _ bg: Color, _ fg: Color, _ on: @escaping () -> Void) -> some View {
        Button(action: on) {
            Text(s).font(.system(size: 16, weight: .heavy)).foregroundStyle(fg)
                .padding(.horizontal, 22).padding(.vertical, 14).frame(minHeight: 52)
                .background(Capsule().fill(bg))
        }
        .buttonStyle(.plain)
    }
}
