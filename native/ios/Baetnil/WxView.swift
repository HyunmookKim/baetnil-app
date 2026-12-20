import SwiftUI

// ★ 날씨 · 물때 — 안드로이드 WxScreen.kt 와 같다 (옛 앱 renderWeather).
private let WD = ["월","화","수","목","금","토","일"]

// 옛 앱 wxGeoTried — 지점이 없으면 한 번만 곧바로 현재 위치로 시작한다(묻지 않는다)
@MainActor var wxGeoTried = false     // 오늘 화면 「현재 위치 날씨 보기」 가 다시 false 로 돌려 한 번 더 묻게 한다

struct WxView: View {
    var onLogin: () -> Void
    @ObservedObject private var st = Store.shared
    @ObservedObject private var w = Wx.shared
    @ObservedObject private var sp = Spots.shared
    @StateObject private var gate = FixGate("현재 위치 날씨·물때")
    @State private var sel = 0
    // "" 날씨 · "list" 날씨 지점(지점 관리) · "pick" 지점 추가·수정 — 옛 앱 wxSpotList · wxSpotPick
    @State private var page = ""
    @State private var editing: J? = nil
    @State private var busy = false
    @State private var tried = false
    @State private var specOpen = false      // 옛 airDraftEdit · marginEdit → openBoat('spec')
    @ObservedObject private var br = Bridge.shared
    @ObservedObject private var hcj = HcJs.shared

    private var place: WxPlace? { _ = sp.ver; return wxPlace(st.boat) }

    // 옛 앱 wxUseGPS — 받으면 「현재 위치」 를 보는 곳으로 둔다(목록에는 넣지 않는다). 못 받으면 화면이 까닭을 말한다.
    private func useGps() {
        busy = true
        gate.fix(false, 300000) { ll in
            busy = false
            if let ll { Spots.shared.useGps(ll.lat, ll.lon, I18n.t("현재 위치")) }
        }
    }

    var body: some View {
        Group {
            if page == "list" {
                SpotList(locked: st.locked, curId: place?.id, spots: sp.list().map { J(o: $0) }, onBack: { page = "" },
                         onAdd: { editing = nil; page = "pick" }, onEdit: { editing = $0; page = "pick" })
            } else if page == "pick" {
                SpotPick(cur: editing, onCancel: { page = "list" }, onSaved: { page = "" })
            } else {
                main
            }
        }
        .loginAsk(gate)
        .task(id: place) {
            if let p = place { await w.load(p.lat, p.lon); await w.loadTide() }
            else if !wxGeoTried { wxGeoTried = true; tried = true; useGps() }
        }
    }

    private var main: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let p = place {
                    // 머리 — 옛 앱 .wxspots: 「현재 위치」 · 지점마다 하나(이름은 nameFor) · 「지점 관리」(편집 중일 때만)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Button(I18n.t("현재 위치")) { useGps() }.buttonStyle(.bordered).tint(p.id == "gps" ? Color.accentColor : Color.gray).font(.system(size: 16))
                            ForEach(sp.list().map { J(o: $0) }) { s2 in
                                Button(Names.nameFor(s2.s("name"))) { Spots.shared.pick(s2.id) }.buttonStyle(.bordered)
                                    .tint(p.id == s2.id ? Color.accentColor : Color.gray).font(.system(size: 16))
                            }
                            if !st.locked { Button(I18n.t("지점 관리")) { page = "list" }.buttonStyle(.bordered).tint(.gray).font(.system(size: 16)) }
                        }
                    }
                    // 해상 특보 — 옛 앱 wxAlertBox (머리 바로 밑)
                    WxAlertBox(la: p.lat, lo: p.lon, boat: st.boat).padding(.horizontal, -12)
                    content
                } else if busy || !(tried || wxGeoTried) {
                    Text(I18n.t("현재 위치를 확인하는 중입니다…")).foregroundStyle(Sem.cur.muted)
                } else {
                    emptyBox
                }
            }.padding(12)
        }
    }

    // ★ 옛 앱 — 못 받은 까닭이 셋이다(로그인 · 앱 안 동의 · 기기 권한). 까닭이 다르면 하는 말도 단추도 달라야 한다.
    private var emptyBox: some View {
        let noIn = Login.user == nil
        let noYes = !noIn && !Loc.ok()
        let msg = noIn ? I18n.t("현재 위치는 로그인하신 분만 사용할 수 있습니다.") + "\n" + I18n.t("로그인하시거나, 지점을 직접 추가해 주세요.")
            : noYes ? I18n.t("위치정보 이용에 아직 동의하지 않으셨습니다.") + "\n" + I18n.t("앱에서 동의하시거나, 지점을 직접 추가해 주세요.")
            : I18n.t("현재 위치를 가져오지 못했습니다.") + "\n" + I18n.t("설정에서 위치 권한을 허용하시거나, 지점을 직접 추가해 주세요.")
        return VStack(spacing: 8) {
            Text(I18n.t("날씨 · 물때")).font(.system(size: 17, weight: .bold))
            Text(msg).multilineTextAlignment(.center)
            HStack(spacing: 8) {
                if noIn {
                    Button { onLogin() } label: { Text(I18n.t("로그인")).font(.system(size: 16)).frame(minHeight: 44) }.buttonStyle(.ok)
                } else if noYes {
                    Button { useGps() } label: { Text(I18n.t("동의하기")).font(.system(size: 16)).frame(minHeight: 44) }.buttonStyle(.ok)
                } else {
                    Button { useGps() } label: { Text(I18n.t("현재 위치 다시 시도")).font(.system(size: 16)).frame(minHeight: 44) }.buttonStyle(.bordered)
                }
                Button {
                    Task { @MainActor in if await needEdit("날씨 지점을 추가합니다.") { editing = nil; page = "pick" } }
                } label: { Text(I18n.t("지점 직접 추가")).font(.system(size: 16)).frame(minHeight: 44) }.buttonStyle(.bordered)
            }.padding(.top, 6)
        }.padding(16).frame(maxWidth: .infinity).background(RoundedRectangle(cornerRadius: 12).fill(Sem.cur.card))
    }

    @ViewBuilder private var content: some View {
        let hours = w.hours()
        if place == nil {
            EmptyView()
        } else if hours.isEmpty {
            Text(I18n.t(w.err ? "날씨 정보를 불러오지 못했습니다" : "날씨 정보를 불러오는 중입니다…"))
        } else {
            // ★ 옛 tideSource — 관 물때표는 가까운 관측소(150km 안)만, 없으면 손으로 넣은 오늘 물때. 먼 관측소 물때를 이 자리 것으로 보이면 안 된다
            let src = { () -> Bridge.Src? in _ = br.tick; _ = hcj.ver; return br.source(place!.lat, place!.lon) }()
            let spot: ([String: Any], Double)? = spotOf(src)
            let tp = src?.pts ?? []
            let nowIdx = max(0, (hours.lastIndex { $0.0 <= Date().timeIntervalSince1970 * 1000 } ?? 0))
            let i = min(max(0, sel == 0 ? nowIdx : sel), hours.count - 1)
            let (ts, n) = hours[i]
            let cal = { () -> Calendar in var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: w.offset)!; return c }()
            let d = Date(timeIntervalSince1970: ts / 1000)
            let comp = cal.dateComponents([.month, .day, .hour, .weekday], from: d)
            HStack {
                Button("◀") { sel = max(0, i - 1) }.buttonStyle(.bordered)
                VStack(alignment: .leading, spacing: 2) {
                    let tv = Wx.tideAt(ts, tp)
                    Text("\(comp.month!)/\(comp.day!)(\(I18n.t(WD[(comp.weekday! + 5) % 7]))) \(String(format: "%02d", comp.hour!))" + I18n.t("시")
                         + (tv.map { " · " + I18n.t("조위") + " \(Int(($0 * 100).rounded()))cm" } ?? "")).bold()
                    Text([n.wind.map { I18n.t("바람") + " \(Int($0.rounded()))kt" + (n.dir.map { " " + dirName($0) } ?? "") },
                          n.gust.map { I18n.t("돌풍") + " \(Int($0.rounded()))" }, n.wave.map { I18n.t("파고") + String(format: " %.1fm", $0) },
                          n.temp.map { "\(Int($0.rounded()))°" }].compactMap { $0 }.joined(separator: " · ")).font(.footnote)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button("▶") { sel = min(hours.count - 1, i + 1) }.buttonStyle(.bordered)
            }.padding(12).background(RoundedRectangle(cornerRadius: 12).fill(Sem.cur.card))
            if st.boat != nil, let spec = st.boat?.o["spec"] as? [String: Any] {
                let warns = Wx.warnings(spec, n)
                let bad = warns.contains { $0.high }
                VStack(alignment: .leading) {
                    Text(I18n.t(bad ? "출항하지 마세요" : warns.isEmpty ? "출항해도 좋습니다" : "조심하세요")).bold()
                        .foregroundStyle(bad ? Sem.cur.red : warns.isEmpty ? Sem.cur.green : Sem.cur.amber)
                    ForEach(Array(warns.enumerated()), id: \.offset) { _, x in Text(I18n.t(x.text)).font(.footnote) }
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 12).fill(Sem.cur.card))
            }
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) { ForEach(["시각","바람","풍속 kt","돌풍","파고 m","기온","비 mm","조위 cm"], id: \.self) { cell(I18n.t($0), bold: true) } }.frame(width: 58)
                ScrollViewReader { pr in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 0) {
                            ForEach(Array(hours.enumerated()), id: \.offset) { k, x in
                                let h = x.1
                                VStack(spacing: 0) {
                                    cell(String(format: "%02d", cal.component(.hour, from: Date(timeIntervalSince1970: x.0 / 1000))))
                                    Text("➤").rotationEffect(.degrees((h.dir ?? 0) + 90)).foregroundStyle(windColor(h.wind ?? 0)).frame(height: 28).opacity(h.dir == nil ? 0 : 1)
                                    cell(h.wind.map { "\(Int($0.rounded()))" } ?? "—", h.wind.map { windColor($0) })
                                    cell(h.gust.map { "\(Int($0.rounded()))" } ?? "—")
                                    cell(h.wave.map { String(format: "%.1f", $0) } ?? "—", h.wave.map { waveColor($0) })
                                    cell(h.temp.map { "\(Int($0.rounded()))°" } ?? "—")
                                    cell((h.rain ?? 0) > 0 ? String(format: "%.1f", h.rain!) : "·")
                                    cell(Wx.tideAt(x.0, tp).map { "\(Int(($0 * 100).rounded()))" } ?? "—")
                                }
                                .frame(width: 54)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(k == i ? Color.primary : Color.clear))
                                .onTapGesture { sel = k }
                                .id(k)
                            }
                        }
                    }.onAppear { pr.scrollTo(nowIdx, anchor: .leading) }
                }
            }
            if let spot {
                VStack(alignment: .leading, spacing: 4) {
                    Text(spotTitle(spot)).bold()
                    ForEach(Array(tideNext(tp).enumerated()), id: \.offset) { _, p in Text(tideLine(p)) }
                    if let s = w.tide?["source"] as? String { Text(s).font(.caption2).foregroundStyle(.secondary) }
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 12).fill(Sem.cur.card))
            }
            // 옛 bridgeCard — 표 밑 「다리 통과높이」 (기본 시각은 고른 시각)
            BridgeCard(place: place!, src: src, defTs: ts, boat: st.boat, locked: st.locked) { specOpen = true }
                // 관 물때표도 손입력도 없으면 조화상수 셈을 부탁한다 (옛 tideSource 의 셋째 갈래)
                .task(id: "\(place!.lat),\(place!.lon),\(src == nil)") { if src == nil, let p = place, !hcj.tried(p.lat, p.lon) { await hcj.want(p.lat, p.lon) } }
            if let src { HcNote(src: src) }
                .sheet(isPresented: $specOpen) {
                    if let bid = st.boat?.id {
                        NavigationStack { SpecScreen(boatId: bid).toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("닫기")) { specOpen = false } } } }
                    }
                }
            Text("Open-Meteo").font(.caption2).foregroundStyle(.secondary)
        }
    }

    // ★ 줄을 나눈다 — 한 식에 길게 이으면 맥의 셈틀이 시간 안에 못 푼다 (e1eb5a0 빌드 실패)
    private func spotOf(_ src: Bridge.Src?) -> ([String: Any], Double)? {
        guard let src, !src.manual, !src.hc, let p = place else { return nil }
        return w.nearestSpot(p.lat, p.lon)
    }
    // 관 물때표 — 세 시간 전부터 여덟 개
    private func tideNext(_ tp: [Wx.TP]) -> [Wx.TP] {
        let now: Double = Date().timeIntervalSince1970 * 1000
        let from: Double = now - 3 * 3600_000
        return Array(tp.filter { $0.t >= from }.prefix(8))
    }
    private func tideLine(_ p: Wx.TP) -> String {
        let f = DateFormatter(); f.dateFormat = "M/d HH:mm"; f.timeZone = TimeZone(secondsFromGMT: 9 * 3600)
        let hl: String = p.hi ? "만조" : "간조"
        let cm: Int = Int((p.v * 100).rounded())
        var s: String = f.string(from: Date(timeIntervalSince1970: p.t / 1000))
        s += "  "; s += I18n.t(hl); s += "  \(cm)cm"
        return s
    }
    private func spotTitle(_ spot: ([String: Any], Double)) -> String {
        var s: String = I18n.t("물때")
        s += " · " + Val.str(spot.0["name"])
        s += " (" + String(Int(spot.1.rounded())) + "km)"
        return s
    }
    private func cell(_ s: String, _ c: Color? = nil, bold: Bool = false) -> some View {
        Text(s).font(.system(size: 13, weight: bold ? .bold : .regular)).foregroundStyle(c ?? .primary).lineLimit(1).frame(height: 28)
    }
}
