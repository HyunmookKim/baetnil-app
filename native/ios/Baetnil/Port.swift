import SwiftUI
import CoreLocation

// ★ 홈포트 — 옛 앱 openBoatSetup 의 지도 · setupUseGPS · 배 정보(info)의 위치 줄 · openPortPick · portUseGPS · syncPortSpot (안드로이드 Port.kt 와 같다).
//   이름만으로는 어디인지 알기 어렵고 부르는 이름도 사람마다 다르다 → 지도에서 찍어 두면 날씨·물때 지점으로도 바로 쓴다.
//   위치는 옛 앱 locMay 처럼 로그인한 분만 받는다. 화면이 열릴 때 저절로 부르는 것(quiet)은 아무것도 캐묻지 않는다.

// 로그인 화면으로 가는 길 (앱 틀의 「로그인」 과 같은 곳)
private struct ToLoginKey: EnvironmentKey { nonisolated(unsafe) static let defaultValue: () -> Void = {} }
extension EnvironmentValues {
    var toLogin: () -> Void { get { self[ToLoginKey.self] } set { self[ToLoginKey.self] = newValue } }
}

// 옛 앱 fmtDeg — 「N 34°44.820'」
func fmtDeg(_ v: Double?, _ ns: (String, String)) -> String {
    guard let v else { return "—" }
    let d = Int(floor(abs(v))), m = (abs(v) - Double(d)) * 60
    return (v < 0 ? ns.1 : ns.0) + " " + String(d) + "°" + String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), m) + "'"
}

// 한 번 위치 읽기 — maxAge 안의 마지막 위치가 있으면 그것, 아니면 새로 받는다(시간이 지나면 못 받음)
@MainActor
final class GeoFix: NSObject, CLLocationManagerDelegate {
    private static var live: [GeoFix] = []
    private let m = CLLocationManager()
    private var cb: ((LL?) -> Void)?
    private let timeout: Double
    private var armed = false
    private init(_ timeout: Double, _ cb: @escaping (LL?) -> Void) { self.timeout = timeout; self.cb = cb }

    static func one(quiet: Bool, maxAgeMs: Double, timeoutMs: Double, _ cb: @escaping (LL?) -> Void) {
        let probe = CLLocationManager()
        let st = probe.authorizationStatus
        if st == .denied || st == .restricted || (quiet && st == .notDetermined) || !CLLocationManager.locationServicesEnabled() { cb(nil); return }
        if st != .notDetermined, let l = probe.location, Date().timeIntervalSince(l.timestamp) * 1000 <= maxAgeMs {
            cb(LL(lat: l.coordinate.latitude, lon: l.coordinate.longitude)); return
        }
        let f = GeoFix(timeoutMs, cb)
        live.append(f)
        f.m.delegate = f; f.m.desiredAccuracy = kCLLocationAccuracyHundredMeters
        if st == .notDetermined { f.m.requestWhenInUseAuthorization() } else { f.ask() }
    }
    private func ask() {
        if armed { return }
        armed = true
        m.requestLocation()
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout / 1000) { [weak self] in self?.fin(nil) }
    }
    private func fin(_ l: CLLocation?) {
        guard let c = cb else { return }
        cb = nil; m.delegate = nil
        GeoFix.live.removeAll { $0 === self }
        c(l.map { LL(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) })
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let st = manager.authorizationStatus
        MainActor.assumeIsolated {
            switch st {
            case .authorizedWhenInUse, .authorizedAlways: ask()
            case .denied, .restricted: fin(nil)
            default: break
            }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        let last = l.last
        MainActor.assumeIsolated { fin(last) }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { fin(nil) }
    }
}

/**
 * 위치를 읽는 문 — 옛 앱 geoGet(locMay).
 * fix(quiet, maxAge, 받으면) — quiet 이면 로그인·권한을 캐묻지 않고 조용히 못 받는다.
 */
@MainActor
final class FixGate: ObservableObject {
    @Published var askLogin = false
    /// 무엇에 쓰려고 — 확인자료에 그대로 남는다 (옛 geoGet(why))
    let why: String
    init(_ why: String = "") { self.why = why }
    func fix(_ quiet: Bool, _ maxAgeMs: Double, _ cb0: @escaping (LL?) -> Void) {
        // ★ 실제로 받았을 때만 확인자료에 남긴다. 권한을 거절했으면 수집한 것이 없다 (옛 geoGet)
        let why = self.why
        let cb: (LL?) -> Void = { ll in if ll != nil && !why.isEmpty { Loc.lgAdd("수집", why) }; cb0(ll) }
        if Login.user == nil { if !quiet { askLogin = true }; cb(nil); return }
        // ★ 로그인과 동의가 먼저다. 기기 권한이 있어도 동의가 없으면 안 읽는다 (옛 locAsk)
        if !Loc.ok() {
            if quiet { cb(nil); return }
            Task { @MainActor in
                if await Loc.ask(false) { GeoFix.one(quiet: false, maxAgeMs: maxAgeMs, timeoutMs: 15000, cb) } else { cb(nil) }
            }
            return
        }
        GeoFix.one(quiet: quiet, maxAgeMs: maxAgeMs, timeoutMs: quiet ? 10000 : 15000, cb)
    }
}

private struct LoginAsk: ViewModifier {
    @ObservedObject var gate: FixGate
    @Environment(\.toLogin) private var toLogin
    func body(content: Content) -> some View {
        content.alert("", isPresented: $gate.askLogin) {
            Button(I18n.t("로그인")) { toLogin() }
            Button(I18n.t("취소"), role: .cancel) {}
        } message: {
            Text(I18n.t("현재 위치는 로그인하신 분만 사용할 수 있습니다.\n\n로그인하시겠습니까?\n(로그인하지 않아도 지도에서 위치를 직접 지정할 수 있습니다.)"))
        }
    }
}
extension View { func loginAsk(_ g: FixGate) -> some View { modifier(LoginAsk(gate: g)) } }

// 옛 앱 syncPortSpot — 배의 홈포트로 날씨 지점(port@배id)을 만들거나 고친다 (Spots.swift)
@MainActor func syncPortSpot(_ b: J) { Spots.shared.syncPortSpot(b) }

// 연식 — 숫자를 치지 않고 눌러서 고른다 (1900~2100, 옛 앱 입력칸 범위)
struct YearPick: View {
    let year: Int?
    let enabled: Bool
    let onPick: (Int?) -> Void
    @State private var open = false
    var body: some View {
        Button { if enabled { open = true } } label: {
            Text(year.map { I18n.t("{y}년").replacingOccurrences(of: "{y}", with: String($0)) } ?? I18n.t("연식"))
                .font(.bt(size: 16)).foregroundStyle(year == nil ? Sem.cur.muted : Sem.cur.text)
                .frame(maxWidth: .infinity, minHeight: 56)
        }
        .buttonStyle(.mr)
        .sheet(isPresented: $open) {
            let years = Array((1900...2100).reversed())
            let now = Calendar.current.component(.year, from: Date())
            VStack(spacing: 0) {
                Text(I18n.t("연식")).font(.bt(size: 17, weight: .bold)).frame(maxWidth: .infinity, alignment: .leading).padding(16)
                Button { onPick(nil); open = false } label: { Text(I18n.t("없음")).font(.bt(size: 17)).frame(maxWidth: .infinity, minHeight: 52) }
                Divider()
                ScrollViewReader { r in
                    List(years, id: \.self) { y in
                        Button { onPick(y); open = false } label: {
                            Text(String(y)).font(.bt(size: 18, weight: y == year ? .bold : .regular))
                                .foregroundStyle(y == year ? Sem.cur.accent : Sem.cur.text)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .id(y)
                    }
                    .listStyle(.plain)
                    .onAppear { r.scrollTo(year ?? now, anchor: .center) }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

// 종류 고르기 — 옛 앱 select
struct TypePick: View {
    let type: String
    let enabled: Bool
    let onPick: (String) -> Void
    var body: some View {
        // 옛 .mrrow — .mrlbl 「종류」 · select(바탕 없음 · 오른쪽 꺾쇠) (#mrPanel.full)
        let lk = Store.shared.theme
        MrRowV(label: I18n.t("종류"), look: lk) {
            Menu {
                ForEach(Store.BOAT_TYPES, id: \.0) { k, v in Button(I18n.t(v)) { onPick(k) } }
            } label: {
                HStack {
                    Text(I18n.t(Store.BOAT_TYPES.first { $0.0 == type }?.1 ?? "")).font(.bt(size: 16)).foregroundStyle(OldColor.of(0xF1F7FC, lk)).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.bt(size: 11, weight: .semibold)).foregroundStyle(OldColor.of(0x6E8497, lk))
                }.frame(minHeight: 44).contentShape(Rectangle())
            }
            .disabled(!enabled)
        } under: { EmptyView() }
    }
}

// 위치 줄 — 「📍 N 34°44.820' E 127°45.120'」 + [지도에서 변경]
struct PosRow: View {
    let b: J
    let locked: Bool
    let onPick: () -> Void
    @ObservedObject private var store = Store.shared
    var body: some View {
        // 옛 .posrow{padding 2 0 8 74; 12px; #B9C6D2; 줄 1.6; 사이 6}
        HStack(spacing: 6) {
            if let la = b.n("lat"), let lo = b.n("lon") {
                Text("📍 " + fmtDeg(la, ("N", "S")) + " " + fmtDeg(lo, ("E", "W"))).font(.bt(size: 12)).foregroundStyle(OldColor.of(0xB9C6D2, store.theme)).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(I18n.t("위치 미지정 — 날씨·물때가 이 위치를 기준으로 표시됩니다")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, store.theme))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !locked { Button(I18n.t(b.n("lat") != nil ? "지도에서 변경" : "지도에서 지정"), action: onPick).buttonStyle(MiniStyle(blu: true)) }   // 옛 .posrow .minib.blu.edt
        }.padding(.leading, 74).padding(.top, 2).padding(.bottom, 8)
    }
}

// ── 배 정보 — 옛 앱 openBoat('info') 의 위쪽(이름 · 종류 · 홈포트 · 위치 · 제조사 · 모델 · 연식)
struct BoatInfo: View {
    let boatId: String
    var onNew: () -> Void = {}
    var onJoin: () -> Void = {}
    @ObservedObject private var st = Store.shared
    @Environment(\.dismiss) private var dismiss      // 옛 「배 목록 ▾」 — 계류장(배 목록)으로 돌아간다
    @State private var pick = false
    @State private var pub = false
    @State private var crew: String? = nil
    @StateObject private var maintL = RecList()
    var body: some View {
        let locked = st.locked
        Group {
            if let b = st.boats.first(where: { $0.id == boatId }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        // 옛 앱 BOAT_TABS2 — 회원명부 · 등급 설정 · 참여신청 · 공개설정
                        // 옛 boatHead — 기본정보 · 제원 · … (제원은 그 배의 칸 편집기, SpecView.swift)
                        // 옛 boatHead .bsubs — [배 목록 ▾](.fleetc) · 기본정보(지금 화면 .on) · 제원 · 배 소개 · 회원명부 … 한 묶음
                        CrewTabs(b: b, head: [("fleet", "배 목록"), ("info", "기본정보"), ("spec", "제원"), ("intro", "배 소개")], cur: "info") { k in
                            if k == "fleet" { dismiss() } else if k != "info" { crew = k }
                        }.padding(.horizontal, -6)   // 옛 .bsubs 안쪽 10 = 바깥 16 - 6
                        BoatText(b: b, key: "name", label: "이름", ph: "예: 여수 Sunshine", locked: locked) { field(b, "name", $0) }
                        if locked { RoRow(label: I18n.t("종류"), v: I18n.t(Store.BOAT_TYPES.first { $0.0 == b.s("type") }?.1 ?? "")) }
                        else { TypePick(type: b.s("type") ?? "other", enabled: true) { v in field(b, "type", v); BoatType.changed(b.s("type"), v, maintL.rows) } }
                        BoatText(b: b, key: "port", label: "홈포트", ph: "예: 여수 원형마리나", locked: locked) { field(b, "port", $0) }
                        PosRow(b: b, locked: locked) { pick = true }
                        BoatText(b: b, key: "maker", label: "제조사", ph: "예: Beneteau", locked: locked) { field(b, "maker", $0) }
                        let year = b.n("year").map { Int($0) }
                        if locked {
                            RoRow(label: I18n.t("모델"), v: ((b.s("model") ?? "").isEmpty ? "—" : b.s("model")!)
                                  + (year.map { " · " + I18n.t("{y}년").replacingOccurrences(of: "{y}", with: String($0)) } ?? ""), help: "model")
                        } else {
                            // 옛 .mrrow — 모델(+도움말) [모델 칸][연식 칸] 이 한 줄
                            MrRowV(label: I18n.t("모델"), help: "model", look: Store.shared.theme) {
                                BoatModelField(b: b) { field(b, "model", $0) }
                                YearPick(year: year, enabled: true) { y in field(b, "year", y.map { $0 as Any } ?? NSNull()) }.frame(width: 110)
                            } under: { EmptyView() }
                        }
                        // 옛 앱 openBoat('info') — 연락처 줄 (전화 · 이메일 · 인스타그램 · 카카오톡 … 맨 위가 대표)
                        BoatCiRow(b: b, locked: locked) { crew = "ci" }
                        // 옛 앱 openBoat('info') — 배 둘러보기 · 영업용 두 줄
                        BoatPubRows(b: b) { pub = true }
                        // 옛 앱 openBoat('info') — 참여 코드 · 신청 받기 · 함께 관리
                        CrewInfoRows(b: b)
                        // 옛 앱 openBoat('info') — 기록 수 · 배 등록 · 참여 코드 · 여러 척 안내
                        BoatTail(boatId: boatId, onNew: onNew, onJoin: onJoin)
                        Spacer(minLength: 40)
                    }.padding(16)
                }
                .fullScreenCover(isPresented: $pick) { PortPick(b: b) { pick = false }.modifier(LookRoot(theme: st.theme, size: st.size)) }
            } else {
                EmptyView()
            }
        }
        .navigationTitle(I18n.t("배 정보"))
        .onAppear { maintL.watch(boatId, "maint") }
        .navigationDestination(isPresented: $pub) { PublishScreen(boatId: boatId) }
        .navigationDestination(isPresented: Binding(get: { crew != nil }, set: { if !$0 { crew = nil } })) {
            CrewDest(boatId: boatId, k: crew ?? "")
        }
    }
    private func field(_ b: J, _ k: String, _ v: Any) { Store.shared.saveBoat(b.with([k: v])) }
}

private struct RoRow: View {
    let label: String, v: String
    var help = ""
    var body: some View {
        // 옛 openBoat('info') .mrrow — .mrlbl · ro(b.mrv) (#mrPanel.full 줄 = MrRowV)
        MrRowV(label: label, help: help, look: Store.shared.theme) {
            Text(v.isEmpty ? "—" : v).font(.bt(size: 15)).foregroundStyle(Sem.cur.text).frame(maxWidth: .infinity, alignment: .leading)
        } under: { EmptyView() }
    }
}

// 모델 칸 — BoatText 와 같게 멈추면 저장, 줄 안 칸만 (옛 .mrrow 안 input)
private struct BoatModelField: View {
    let b: J
    let save: (String) -> Void
    @State private var v: String? = nil
    var body: some View {
        MrText(ph: "예: First 45f5", text: Binding(get: { v ?? (b.s("model") ?? "") }, set: { v = $0 }))
            .task(id: v) {
                guard let now = v, now != (b.s("model") ?? "") else { return }
                try? await Task.sleep(nanoseconds: 700_000_000)
                if !Task.isCancelled { save(now) }
            }
    }
}

// 글 칸 — 옛 앱 onchange 처럼 치는 동안이 아니라 멈추면 저장한다
private struct BoatText: View {
    let b: J, key: String, label: String, ph: String, locked: Bool
    let save: (String) -> Void
    @State private var v: String? = nil
    var body: some View {
        if locked { RoRow(label: I18n.t(label), v: b.s(key) ?? "") }
        else {
            // 옛 .mrrow — .mrlbl · 바탕 없는 칸 (#mrPanel.full input)
            MrRowV(label: I18n.t(label), look: Store.shared.theme) {
                MrText(ph: ph, text: Binding(get: { v ?? (b.s(key) ?? "") }, set: { v = $0 }))
            } under: { EmptyView() }
            .task(id: v) {
                guard let now = v, now != (b.s(key) ?? "") else { return }
                try? await Task.sleep(nanoseconds: 700_000_000)
                if !Task.isCancelled { save(now) }
            }
        }
    }
}

// ── 홈포트 위치 고르기 — 옛 앱 openPortPick (취소 · 홈포트 위치 · 저장 / 지도 52vh / 현재 위치로)
struct PortPick: View {
    let b: J
    let onClose: () -> Void
    @StateObject private var st = SeaMapState()
    @StateObject private var gate = FixGate("홈포트 위치 지정")
    @State private var picked: LL? = nil
    @State private var err: String? = nil
    @State private var started = false
    private var cur: LL? { b.n("lat").flatMap { la in b.n("lon").map { LL(lat: la, lon: $0) } } }

    private func gps(_ quiet: Bool) {
        gate.fix(quiet, 0) { ll in
            if let ll { let p = LL(lat: fix5(ll.lat), lon: fix5(ll.lon)); st.pickAt(p, 13); picked = p }
            else if !quiet { err = I18n.t("위치를 가져오지 못했습니다.\n설정에서 위치 권한을 허용해 주세요.") }
        }
    }
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                HStack {
                    Button(I18n.t("취소"), action: onClose)
                    Text(I18n.t("홈포트 위치")).fontWeight(.bold).frame(maxWidth: .infinity)
                    Button(I18n.t("저장")) {
                        guard let p = picked else { return }
                        let nb = b.with(["lat": p.lat, "lon": p.lon])
                        Store.shared.saveBoat(nb); syncPortSpot(nb); onClose()
                    }.disabled(picked == nil)
                }.padding(12)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        SeaMap(st: st, pickMode: true, onPick: { picked = $0 }).frame(height: geo.size.height * 0.52)
                        Text(I18n.t("지도를 누르면 위치가 지정됩니다 · 끌어서 이동 · 두 손가락으로 확대") + "\n" + I18n.t("정박지나 계류장 위치를 지정해 주세요."))
                            .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 18)   // 옛 .mrnone 왼쪽
                        if let e = err { Text(e).foregroundStyle(Sem.cur.red) }
                        Button { err = nil; gps(false) } label: { Text(I18n.t("현재 위치로")).font(.bt(size: 16)).frame(minHeight: 52) }
                            .buttonStyle(.mr).frame(maxWidth: .infinity)
                        Spacer(minLength: 40)
                    }.padding(.horizontal, 12)
                }
            }
        }
        .onAppear {
            if started { return }
            started = true
            picked = cur; st.pick = cur
            // 이미 정한 자리가 있으면 그 자리를 가운데에 두고 연다
            if let c = cur { st.go(c.lat, c.lon, fitView([c], 360, 300).z) } else { gps(true) }
        }
        .loginAsk(gate)
    }
}
