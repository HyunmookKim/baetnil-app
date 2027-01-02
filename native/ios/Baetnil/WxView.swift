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
    @ObservedObject private var cur = Cur.shared
    @ObservedObject private var news = News.shared

    private var place: WxPlace? { _ = sp.ver; return wxPlace(st.boat) }

    // 옛 앱 wxUseGPS — 받으면 「현재 위치」 를 보는 곳으로 둔다(목록에는 넣지 않는다). 못 받으면 화면이 까닭을 말한다.
    // 옛 renderWxSel — 예보를 못 받은 칸(null)은 「—」 로 둔다 (파고 칸과 같게)
    // 옛 .selmid >b(13.5 · #F2F3F5) 「날짜 시각」 + 「 · 조위 <b>14cm</b>」(12.5 · #C4C8CD) — 글자 잇기는 줄마다 나눈다 (맥 셈틀 시간)
    private func selHead(_ head: String, _ tv: Double?, _ lk: String) -> Text {
        var out: Text = Text(head).font(.bt(size: 13.5, weight: .bold)).foregroundColor(OldColor.of(0xF2F3F5, lk))
        if let tv {
            out = out + Text(" · " + I18n.t("조위") + " ").font(.bt(size: 12.5)).foregroundColor(OldColor.of(0xC4C8CD, lk))
            out = out + Text(Oth.nU(String(Int((tv * 100).rounded())), "cm")).font(.bt(size: 12.5, weight: .bold)).foregroundColor(OldColor.of(0xC4C8CD, lk))
        }
        return out
    }
    private func selLine(_ n: Wx.Now) -> String {
        let wind = n.wind.map { "\(Int($0.rounded()))kt" } ?? "—"
        let dir = n.dir.map { " " + dirName($0) } ?? ""
        let gust = I18n.tsub("돌풍 {g}", ["g": n.gust.map { "\(Int($0.rounded()))" } ?? "—"])
        let wave = n.wave.map { String(format: "%.1fm", $0) } ?? "—"
        let temp = n.temp.map { " · \(Int($0.rounded()))°" } ?? ""
        return I18n.t("바람") + " " + wind + dir + " · " + gust + " · " + I18n.t("파고") + " " + wave + temp
    }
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
            if let p = place { await w.load(p.lat, p.lon); if Wx.needKr(p.lat, p.lon, st.boat) { await w.loadTide() }; await cur.load(p.lat, p.lon)
                await w.tidePackSync(p.lat, p.lon) }     // ★★★ 5.10 — 보고 있는 날씨 지점이 그 나라 물이면 그 나라 물때도 받는다
            else if !wxGeoTried { wxGeoTried = true; tried = true; useGps() }
        }
    }

    private var main: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let p = place {
                    // 머리 — 옛 앱 .wxspots: 「현재 위치」 · 지점마다 하나(이름은 nameFor) · 「지점 관리」(편집 중일 때만)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {   // 옛 .wxspots{gap 7}
                            Button(I18n.t("현재 위치")) { useGps() }.buttonStyle(OldTab(on: p.id == "gps", look: Store.shared.theme)).font(.bt(size: 16))
                            ForEach(sp.list().map { J(o: $0) }) { s2 in
                                Button(Names.nameFor(s2.s("name"))) { Spots.shared.pick(s2.id) }.buttonStyle(OldTab(on: p.id == s2.id, look: Store.shared.theme)).font(.bt(size: 16))
                            }
                            if !st.locked { Button(I18n.t("지점 관리")) { page = "list" }.buttonStyle(OldTab(on: false, look: Store.shared.theme)).font(.bt(size: 16)) }   // 옛 .tab.edt
                        }
                    }
                    // 옛 wxUseGPS — 「현재 위치」 를 누르고 받는 동안
                    if busy { ONone(s: I18n.t("현재 위치 확인 중…")) }   // 옛 #wxStatus .mrnone
                    // ★ 옛 renderWeather — 받아 둔 날씨가 이 지점 것이 아니면(다른 지점 것이면) 그 날씨를 이 이름으로 붙이지 않는다
                    if !Wx.isFor(w.wx, p.lat, p.lon) || w.hours().isEmpty {
                        loadBox(p)
                    } else {
                        wxNotes(p)
                        // 해상 특보 — 옛 앱 wxAlertBox (머리 바로 밑)
                        WxAlertBox(la: p.lat, lo: p.lon, boat: st.boat).padding(.horizontal, -12)
                        content
                    }
                } else if busy || !(tried || wxGeoTried) {
                    ONone(s: I18n.t("현재 위치를 확인하는 중입니다…"))   // 옛 .mrnone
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
            Text(I18n.t("날씨 · 물때")).font(.bt(size: 17, weight: .bold))
            Text(msg).multilineTextAlignment(.center)
            HStack(spacing: 8) {
                if noIn {
                    Button { onLogin() } label: { Text(I18n.t("로그인")).font(.bt(size: 16)).frame(minHeight: 44) }.buttonStyle(.ok)
                } else if noYes {
                    Button { useGps() } label: { Text(I18n.t("동의하기")).font(.bt(size: 16)).frame(minHeight: 44) }.buttonStyle(.ok)
                } else {
                    Button { useGps() } label: { Text(I18n.t("현재 위치 다시 시도")).font(.bt(size: 16)).frame(minHeight: 44) }.buttonStyle(.mr)
                }
                // 옛 body.locked [onclick*="needEdit("] — 보기 전용이면 감춘다
                if !st.locked { Button {
                    Task { @MainActor in if await needEdit("날씨 지점을 추가합니다.") { editing = nil; page = "pick" } }
                } label: { Text(I18n.t("지점 직접 추가")).font(.bt(size: 16)).frame(minHeight: 44) }.buttonStyle(.mr) }
            }.padding(.top, 6)
        }.padding(16).frame(maxWidth: .infinity).background(RoundedRectangle(cornerRadius: 18).fill(Sem.cur.glass))
    }

    // 옛 renderWeather — 불러오는 중 · 못 불러옴(다시 시도)
    @ViewBuilder private func loadBox(_ p: WxPlace) -> some View {
        if !w.err || w.loading {
            ONone(s: I18n.t("날씨 불러오는 중…"))   // 옛 #wxStatus .mrnone
        } else {
            // 옛 .mrnone — 두 줄 · 빈 줄 · [다시 시도](.tab)
            VStack(spacing: 0) {
                ONone(s: I18n.t("날씨를 불러오지 못했습니다.") + "\n" + I18n.t("인터넷 연결을 확인한 뒤 다시 시도해 주세요."))
                Button(I18n.t("다시 시도")) { Task { await Wx.shared.load(p.lat, p.lon, force: true) } }.buttonStyle(OldTab(on: false, look: Store.shared.theme)).padding(.top, 21)
            }.frame(maxWidth: .infinity)
        }
    }
    // 옛 W._noWx (해상만 받고 날씨는 못 받음) · wxAgeText (몇 시간 전 예보 · 뒤에서 새로 받는 중)
    @ViewBuilder private func wxNotes(_ p: WxPlace) -> some View {
        if !(w.wx?["w"] is [String: Any]) {
            // 옛 .mrnone 왼쪽(margin 4 0 0 · padding 6 16) · [다시 시도](.minib.blu)
            HStack(spacing: 10) {
                Text(I18n.t("날씨 데이터를 받지 못했습니다")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))
                Button(I18n.t("다시 시도")) { Task { await Wx.shared.load(p.lat, p.lon, force: true) } }.buttonStyle(MiniStyle(blu: true))
            }.padding(.horizontal, 16).padding(.vertical, 6).padding(.top, 4)
        }
        if let h = Wx.ageH(w.wx) {
            let more = w.loading ? " · " + I18n.t("최신 예보를 불러오는 중…") : ""
            Text(I18n.tsub("{n}시간 전 예보", ["n": h]) + more).font(.bt(size: 12.5)).lineSpacing(4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).padding(.top, 4)   // 옛 .mrnone 왼쪽(margin 4 0 0)
        }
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
            // 옛 .selbar — 유리 칸 · 모서리 14 · 안쪽 9×10 · 높이 52↑ · 사이 8 · [◀](.mrbtn.selmv) .selmid [▶]
            //   .selmid{12.5px #C4C8CD 줄 1.55} · >b{13.5px #F2F3F5} · .selw{11.5px #9BA1A9}
            let lk = Store.shared.theme
            HStack(spacing: 8) {
                Button("◀") { sel = max(0, i - 1) }.buttonStyle(.mr)
                VStack(alignment: .leading, spacing: 2) {
                    let tv = Wx.tideAt(ts, tp)
                    selHead("\(comp.month!)/\(comp.day!)(\(I18n.t(WD[(comp.weekday! + 5) % 7]))) \(String(format: "%02d", comp.hour!))" + I18n.t("시"), tv, lk)
                    // 옛 renderWxSel wsunsel — 고른 시각이 든 날의 일출·일몰
                    if let s = sun(dayKey(cal, ts)) { Text(I18n.t("일출") + " " + s.0 + " · " + I18n.t("일몰") + " " + s.1).font(.bt(size: 11.5)).foregroundStyle(OldColor.of(0x9BA1A9, lk)) }
                    Text(selLine(n)).font(.bt(size: 11.5)).foregroundStyle(OldColor.of(0x9BA1A9, lk))
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button("▶") { sel = min(hours.count - 1, i + 1) }.buttonStyle(.mr)
            }.padding(.horizontal, 10).padding(.vertical, 9).frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 14).fill(OldColor.of(0x091827, 0.55, lk)))
            // ★ 옛 boatWxCard — 배 기준 경고 카드 (고른 시각으로 판단한다). 기준을 하나도 안 넣었으면 넣으라고 한 번 알려 준다
            // 옛 krCurrentKt — 조류예보(시계열)가 10km 안에 있으면 그것을 쓴다
            let cn: Cur.Near? = curNear()
            let curs: [Cur.At?] = hours.map { Cur.at($0.0, cn) }
            let curOn: Bool = curs.contains { $0 != nil }
            if let b = st.boat { BoatWxCard(boat: b, n: n, comp: comp, cur: curKt(ts, cn), curNear: cn != nil, onSpec: { specOpen = true }) }
            HStack(alignment: .top, spacing: 0) {
                // 옛 .wlbl — 폭 62(러시아어 84) · 10px 600 var(--tm) · 안쪽 6 · 높이 26, 단위는 <i> 9px var(--td)
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 18)   // 옛 .wdrow 날짜 머리 줄 자리(18)
                    wlbl("시각"); wlbl("바람"); wlbl("풍속", Oth.uSym("kt")); wlbl("돌풍"); wlbl("파고", Oth.uSym("m")); wlbl("기온"); wlbl("비", Oth.uSym("mm"))
                    // ── 조류 (5.10): 10km 안에 조류예보 지점이 있고, 값이 하나라도 있을 때만
                    if curOn { wlbl("조류"); wlbl("", Oth.uSym("kt")) }
                    wlbl("조위").frame(height: 44); wlbl("", Oth.uSym("cm"))
                }.frame(width: I18n.lang() == "ru" ? 84 : 62)
                ScrollViewReader { pr in
                    ScrollView(.horizontal, showsIndicators: false) {
                      VStack(alignment: .leading, spacing: 0) {
                        // 옛 rowDate — 날짜 머리 (0시마다 새 칸). 8칸 이상이면 그날 일출·일몰을 곁들인다
                        HStack(spacing: 0) {
                            ForEach(Array(daySpans(hours, cal).enumerated()), id: \.offset) { _, s in
                                // 옛 마지막 .wdate{10px · 600 · #8FA6B8 · 왼쪽 선 rgba(255,255,255,.09) · 왼쪽 6} · .wsun{500 · #9AA7B4 · 왼쪽 8}
                                let lk = Store.shared.theme
                                HStack(spacing: 8) {
                                    Text(s.label).font(.bt(size: 10, weight: .semibold)).foregroundStyle(OldColor.of(0x8FA6B8, lk))
                                    if s.n >= 8, let su = sun(s.key) {
                                        Text(I18n.t("일출") + " " + su.0 + " · " + I18n.t("일몰") + " " + su.1).font(.bt(size: 10, weight: .medium)).foregroundStyle(OldColor.of(0x9AA7B4, lk)).lineLimit(1)
                                    }
                                }.padding(.leading, 6).frame(width: CGFloat(s.n * 34), height: 18, alignment: .leading)   // 옛 COLW 34 · .wdrow 18
                                .overlay(alignment: .leading) { Rectangle().fill(OldColor.of(0xFFFFFF, 0.09, lk)).frame(width: 1) }
                                .overlay(Rectangle().frame(width: 1).foregroundStyle(Color.primary.opacity(0.15)), alignment: .leading)
                                .clipped()
                            }
                        }
                        HStack(spacing: 0) {
                            ForEach(Array(hours.enumerated()), id: \.offset) { k, x in
                                let h = x.1
                                VStack(spacing: 0) {
                                    // 옛 .wch — 10px 500 var(--tm)
                                    Text(String(format: "%02d", cal.component(.hour, from: Date(timeIntervalSince1970: x.0 / 1000))))
                                        .font(.bt(size: 10, weight: .medium)).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme)).frame(height: 26)
                                        .frame(maxWidth: .infinity).background(isNight(x.0, cal) ? Color.black.opacity(0.22) : Color.clear)
                                    Text("➤").font(.bt(size: 12)).rotationEffect(.degrees((h.dir ?? 0) + 90)).foregroundStyle(windColor(h.wind ?? 0)).frame(height: 26).opacity(h.dir == nil ? 0 : 1)   // 옛 .wxarrow.sm 12px
                                    // 옛 표 — 값 칸은 굵게(.wcv), 돌풍·기온은 흐리게(.wcv.dim), 빈 칸은 「·」, 풍속은 그 색을 옅게 바탕에
                                    if let k = h.wind { cell("\(Int(k.rounded()))", windColor(k), bold: true).frame(maxWidth: .infinity).background(windColor(k).opacity(Double(0x22) / 255.0)) }
                                    else { cell("·", Self.noneC) }
                                    cell(h.gust.map { "\(Int($0.rounded()))" } ?? "·", Self.dimC)
                                    cell(h.wave.map { Oth.decL(String(format: "%.1f", $0)) } ?? "·", h.wave.map { waveColor($0) } ?? Self.noneC, bold: true)
                                    cell(h.temp.map { "\(Int($0.rounded()))°" } ?? "·", Self.dimC)
                                    // 옛 wxRainStyle — 안 오면 흐리게, 1mm · 5mm 를 넘을수록 짙게 (5mm 넘으면 바탕까지)
                                    rainCell(h.rain ?? 0)
                                    if curOn { curCells(curs[k]) }
                                    // 옛 조위 줄(높이 44) — 그 시각 물높이를 점으로, 밑 줄에 cm 숫자
                                    TideDot(v: Wx.tideAt(x.0, tp), lo: tp.map(\.v).min() ?? 0, hi: tp.map(\.v).max() ?? 1)
                                    cell(Wx.tideAt(x.0, tp).map { "\(Int(($0 * 100).rounded()))" } ?? "—")
                                }
                                .frame(width: 34)   // 옛 COLW 34
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(k == i ? Color.primary : Color.clear))
                                .onTapGesture { sel = k }
                                .id(k)
                            }
                        }
                      }
                    }.onAppear { pr.scrollTo(nowIdx, anchor: .leading) }
                }
            }
            if let spot {
                VStack(alignment: .leading, spacing: 4) {
                    Text(spotTitle(spot)).bold()
                    ForEach(Array(tideNext(tp).enumerated()), id: \.offset) { _, p in Text(tideLine(p)) }
                    // ★ 옛 tideFromLine — 지금 보고 있는 자리의 물때가 어느 자료에서 왔는지 밝힌다. 라이선스 의무다. 지우지 마십시오.
                    //   한국 자료는 「국립해양조사원」 한 줄 그대로, 나라 물때(일본 気象庁)는 「지점 · 출처」 (政府標準利用規約)
                    let from = w.tideSpotFrom(spot.0)
                    if from.isEmpty || from.contains("국립해양조사원") {
                        if let s = w.tide?["source"] as? String { Text(s).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme))   /* 옛 .wxfoot 11px var(--tm) */ }
                    } else { Text(Names.nameFor(spot.0["name"] as? String) + " · " + from).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme))   /* 옛 .wxfoot 11px var(--tm) */ }
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 18).fill(Sem.cur.glass))
            }
            // 옛 bridgeCard — 표 밑 「다리 통과높이」 (기본 시각은 고른 시각)
            BridgeCard(place: place!, src: src, defTs: ts, boat: st.boat, locked: st.locked) { specOpen = true }
                // 관 물때표도 손입력도 없으면 조화상수 셈을 부탁한다 (옛 tideSource 의 셋째 갈래)
                .task(id: "\(place!.lat),\(place!.lon),\(src == nil)") { if src == nil, let p = place, !hcj.tried(p.lat, p.lon) { await hcj.want(p.lat, p.lon) } }
                .sheet(isPresented: $specOpen) {
                    if let bid = st.boat?.id {
                        NavigationStack { SpecScreen(boatId: bid).toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("닫기")) { specOpen = false } } } }
                    }
                }
            HcNote(src: src)
            // 옛 wxfoot — 조류 출처 (공공누리 제1유형)
            if curOn, let cn { Text(curFoot(cn)).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme))   /* 옛 .wxfoot 11px var(--tm) */ }
            // ★★★ 4.139 — Open-Meteo 출처. 지우지 마십시오 — 면허(CC BY 4.0) 조건입니다
            Text(I18n.t("날씨·해상 예보 자료") + " — Open-Meteo.com (CC BY 4.0)").font(.bt(size: 11)).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme))   /* 옛 .wxfoot 11px var(--tm) */
        }
    }

    private func curKt(_ ts: Double, _ cn: Cur.Near?) -> Double? {
        _ = news.kr
        guard let p = place else { return nil }
        return Cur.kt(ts, cn, p.lat, p.lon)
    }
    private func curNear() -> Cur.Near? {
        _ = cur.data
        guard let p = place else { return nil }
        return cur.nearAt(p.lat, p.lon)
    }
    @ViewBuilder private func curCells(_ c: Cur.At?) -> some View {
        let teal = OldColor.of(0x7FC8C2, Store.shared.theme)
        if let d = c?.dir {
            Text("➤").font(.bt(size: 11)).rotationEffect(.degrees(d - 90)).foregroundStyle(teal).frame(height: 26)
        } else {
            cell("·")
        }
        if let c {
            cell(Oth.decL(String(format: "%.1f", c.kt)), teal)
        } else {
            cell("·")
        }
    }
    private func curFoot(_ cn: Cur.Near) -> String {
        let nm: String = Names.nameFor(cn.s["n"] as? String)
        let km: String = String(format: "%.1f", (cn.dist * 10).rounded() / 10)
        return I18n.tsub("조류 — {spot} 조류예보 지점({km}km) · 해양수산부 국립해양조사원 조류예보", ["spot": nm, "km": km])
    }
    // ★ 줄을 나눈다 — 한 식에 길게 이으면 맥의 셈틀이 시간 안에 못 푼다 (e1eb5a0 빌드 실패)
    private func spotOf(_ src: Bridge.Src?) -> ([String: Any], Double)? {
        guard let src, !src.manual, !src.hc, !src.est, let p = place else { return nil }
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
    // 옛 wxSunDays · wxSunOf — 예보의 daily.sunrise / sunset (그 자리 시각 「HH:MM」)
    private func sun(_ day: String) -> (String, String)? {
        guard let d = (w.wx?["w"] as? [String: Any])?["daily"] as? [String: Any],
              let days = d["time"] as? [String], let i = days.firstIndex(of: day) else { return nil }
        func hm(_ k: String) -> String? {
            guard let a = d[k] as? [Any], i < a.count, let s = a[i] as? String, let r = s.range(of: "T") else { return nil }
            return String(s[r.upperBound...].prefix(5))
        }
        guard let a = hm("sunrise"), let b = hm("sunset") else { return nil }
        return (a, b)
    }
    private func dayKey(_ cal: Calendar, _ ms: Double) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: ms / 1000))
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    // ★ 5.36 — 밤 칸은 그 날 실제 일출·일몰로 칠한다. 일출·일몰을 못 받았으면 6시 전·20시 뒤로 어림
    private func isNight(_ ms: Double, _ cal: Calendar) -> Bool {
        let c = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: ms / 1000))
        let m = c.hour! * 60 + c.minute! + 30
        guard let s = sun(dayKey(cal, ms)) else { return c.hour! < 6 || c.hour! >= 20 }
        func mins(_ x: String) -> Int { let p = x.split(separator: ":"); return (Int(p.first ?? "") ?? 0) * 60 + (Int(p.count > 1 ? p[1] : "") ?? 0) }
        return m < mins(s.0) || m >= mins(s.1)
    }
    private struct DaySpan { let label: String; let key: String; var n: Int }
    // 옛 rowDate · fmtMD — 러시아어 일.월 (요일), 영어 월/일 (요일), 그 밖 월/일(요일)
    private func daySpans(_ hours: [(Double, Wx.Now)], _ cal: Calendar) -> [DaySpan] {
        var out: [DaySpan] = []
        for (i, x) in hours.enumerated() {
            let c = cal.dateComponents([.month, .day, .hour, .weekday], from: Date(timeIntervalSince1970: x.0 / 1000))
            if c.hour == 0 || i == 0 {
                let wd = I18n.t(WD[(c.weekday! + 5) % 7]), L = I18n.lang()
                let lab = L == "ru" ? "\(c.day!).\(c.month!) (\(wd))" : L == "en" ? "\(c.month!)/\(c.day!) (\(wd))" : "\(c.month!)/\(c.day!)(\(wd))"
                out.append(DaySpan(label: lab, key: dayKey(cal, x.0), n: 1))
            } else if !out.isEmpty { out[out.count - 1].n += 1 }
        }
        return out
    }
    private static let dimC = Color(red: Double(0x84) / 255.0, green: Double(0x89) / 255.0, blue: Double(0x8F) / 255.0)
    private static let noneC = Color(red: Double(0x5A) / 255.0, green: Double(0x5F) / 255.0, blue: Double(0x66) / 255.0)
    private func rainCell(_ rn: Double) -> some View {
        let c: UInt32 = rn <= 0 ? 0x3A4652 : rn < 1 ? 0x7FA8C9 : rn < 5 ? 0x4FA3E3 : 0x2E86D4
        let col = Color(red: Double((c >> 16) & 0xFF) / 255, green: Double((c >> 8) & 0xFF) / 255, blue: Double(c & 0xFF) / 255)
        return cell(rn > 0 ? Oth.decL(String(format: "%.1f", rn)) : "·", col, bold: rn >= 1)
            .padding(.horizontal, 4)
            .background(rn >= 5 ? Color(red: 46.0 / 255.0, green: 134.0 / 255.0, blue: 212.0 / 255.0).opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 5))
    }
    // 옛 .wc{34 · 높이 26 · 11px} · .wcv{750} · .wcv.dim{#84898F · 600}
    private func wlbl(_ k: String, _ unit: String = "") -> some View {
        let lk = Store.shared.theme
        return HStack(spacing: 2) {
            if !k.isEmpty { Text(I18n.t(k)).font(.bt(size: 10, weight: .semibold)).foregroundStyle(OldColor.of(0x8AA0B4, lk)) }
            if !unit.isEmpty { Text(unit).font(.bt(size: 9)).foregroundStyle(OldColor.of(0x6B8298, lk)) }
        }.lineLimit(1).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 26, maxHeight: 26, alignment: .leading)
    }
    private func cell(_ s: String, _ c: Color? = nil, bold: Bool = false) -> some View {
        Text(s).font(.bt(size: 11, weight: bold ? .heavy : (c == Self.dimC ? .semibold : .regular))).monospacedDigit().foregroundStyle(c ?? .primary).lineLimit(1).frame(height: 26)
    }
}

// ★ 옛 boatWxCard 그대로 — 넘은 것 · 리프 · 자료가 없어 판단하지 못한 칸. 아무것도 없으면 「정해 둔 기준 안에 있습니다」
private struct BoatWxCard: View {
    let boat: J
    let n: Wx.Now
    let comp: DateComponents
    var cur: Double? = nil
    var curNear = false
    let onSpec: () -> Void
    private var spec: [String: Any]? { boat.o["spec"] as? [String: Any] }
    private var type: String {
        let t0: String = boat.s("type") ?? ""
        return t0 == "fishery" ? "fishing" : t0
    }
    var body: some View {
        let ws = Wx.warnings(spec, n, cur)
        let rf = Wx.reef(type, spec, n.wind)
        let anyLimit = Wx.LIMIT_KEYS.contains { Wx.lim(spec, $0) > 0 }
        if ws.isEmpty && rf == nil && !anyLimit {
            // 옛 .mrnone 왼쪽 — 글 + [배 길이 입력](.minib.blu)
            VStack(alignment: .leading, spacing: 8) {
                Text(lenAsk()).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).lineSpacing(4)
                Button(I18n.t("배 길이 입력"), action: onSpec).buttonStyle(MiniStyle(blu: true))
            }.padding(.top, 26)
        } else {
            card(ws, rf)
        }
    }
    private func card(_ ws: [Wx.Warn], _ rf: Int?) -> some View {
        let ms = Wx.missing(spec, n, cur, curNear)
        let bad = ws.contains { $0.high }
        let okAll = ws.isEmpty && rf == nil && ms.isEmpty
        let bd: Color = bad ? OldColor.of(0x7A3A30, Store.shared.theme) : OldColor.of(0x24486C, Store.shared.theme)
        return VStack(alignment: .leading, spacing: 0) {
            Text(whenLine()).font(.bt(size: 11.5)).foregroundStyle(OldColor.of(0x93AABD, Store.shared.theme)).padding(.horizontal, 13).padding(.top, 8)
            if let k = Wx.nearKm() {
                Text(I18n.tsub("파도 값은 {km}km 떨어진 먼바다 지점의 값입니다", ["km": k])).font(.bt(size: 11.5))
                    .foregroundStyle(OldColor.of(0x93AABD, Store.shared.theme)).padding(.horizontal, 13).padding(.top, 8)
            }
            // 옛 .bwrow — 줄 사이 밑줄 #12283e(마지막 없음) · b 14px(.high #FF9A8A · .mid #f0c98a · .ok #7aefaa · .nodata #9fb6cc 바탕 #0e1f30) · span 12px #8a97a8
            let rows = rowList(okAll, rf, ws, ms)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                row(r.0, r.1, r.2).overlay(alignment: .bottom) { if i < rows.count - 1 { Rectangle().fill(OldColor.of(0x12283E, Store.shared.theme)).frame(height: 1) } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OldColor.of(0x0A1828, Store.shared.theme)).clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(bd))
    }
    // ★ 값이 안 들어온 칸은 「못 쟀다」고 그대로 적는다. 조용히 넘기지 않는다
    private func rowList(_ okAll: Bool, _ rf: Int?, _ ws: [Wx.Warn], _ ms: [Wx.Miss]) -> [(String, String, String)] {
        if okAll { return [(I18n.t("정해 둔 기준 안에 있습니다"), windLine(), "ok")] }
        var out: [(String, String, String)] = []
        if let rf { out.append((reefHead(rf), windLine(), rf >= 2 ? "mid" : "ok")) }
        for w in ws { out.append((I18n.t(w.text), warnSub(w), w.high ? "high" : "mid")) }
        for m in ms { out.append((missHead(m), I18n.t(m.why), "nodata")) }
        return out
    }
    private func row(_ head: String, _ sub: String, _ k: String) -> some View {
        let c: Int = k == "high" ? 0xFF9A8A : k == "mid" ? 0xF0C98A : k == "ok" ? 0x7AEFAA : k == "nodata" ? 0x9FB6CC : 0xDFE8F2
        return VStack(alignment: .leading, spacing: 2) {
            Text(head).font(.bt(size: 14, weight: .bold)).foregroundStyle(OldColor.of(c, Store.shared.theme))
            Text(sub).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme))
        }.padding(.horizontal, 13).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
        .background(k == "nodata" ? OldColor.of(0x0E1F30, Store.shared.theme) : Color.clear)
    }
    // 옛 fmtMD + fmtHM — 「{when} 기준」
    private func whenLine() -> String {
        let m: Int = comp.month ?? 0
        let d: Int = comp.day ?? 0
        let wi: Int = ((comp.weekday ?? 2) + 5) % 7
        let w: String = I18n.t(WD[wi])
        var md: String
        if I18n.lang() == "ru" { md = "\(d).\(m) (\(w))" }
        else if I18n.lang() == "en" { md = "\(m)/\(d) (\(w))" }
        else { md = "\(m)/\(d)(\(w))" }
        let h: String = String(format: "%02d", comp.hour ?? 0)
        md += " "
        md += I18n.tsub("{h}시", ["h": h])
        return I18n.tsub("{when} 기준", ["when": md])
    }
    private func windLine() -> String {
        let w: Int = Int((n.wind ?? 0).rounded())
        return I18n.tsub("바람 {n}kt", ["n": w])
    }
    private func reefHead(_ rf: Int) -> String {
        if rf == 0 { return I18n.t("리프 없이 갈 수 있는 바람입니다") }
        return I18n.tsub("메인세일 {n}단 리프", ["n": rf])
    }
    private func missHead(_ m: Wx.Miss) -> String {
        let lb: String = I18n.t(m.label)
        return I18n.tsub("{what}: 자료가 없어 판단하지 못했습니다", ["what": lb])
    }
    // 옛 wxNum · wxUnit · wxNU — 파고 · 조류는 한 자리, 나머지는 정수
    private func num(_ v: Double, _ key: String) -> String {
        if key == "maxWave" || key == "maxCurrent" {
            let r: Double = (v * 10).rounded() / 10
            return r == r.rounded() ? String(Int(r)) : String(r)
        }
        return String(Int(v.rounded()))
    }
    private func unit(_ key: String) -> String {
        if key == "maxWave" { return "m" }
        if key == "maxPeriod" { return I18n.t("초") }
        if key == "minVis" { return "km" }
        return "kt"
    }
    private func warnSub(_ w: Wx.Warn) -> String {
        let a: String = Oth.nU(num(w.value, w.key), unit(w.key))
        let b: String = Oth.nU(num(w.limit, w.key), unit(w.key))
        var s: String = a
        s += " · "
        s += I18n.tsub("기준 {v}", ["v": b])
        return s
    }
    // 「배 길이를 입력해 두시면 …」 — <b>…</b> 는 굵게
    private func lenAsk() -> AttributedString {
        let w: String = I18n.t("배 길이를 입력해 두시면 그에 맞는 <b>출항 한계 풍속·파고</b>를 자동으로 설정하고, 기준을 넘으면 알려 드립니다.")
        var out = AttributedString()
        var rest = Substring(w)
        while let a = rest.range(of: "<b>"), let b = rest.range(of: "</b>", range: a.upperBound..<rest.endIndex) {
            out += AttributedString(String(rest[rest.startIndex..<a.lowerBound]))
            var x = AttributedString(String(rest[a.upperBound..<b.lowerBound]))
            x.inlinePresentationIntent = .stronglyEmphasized
            out += x
            rest = rest[b.upperBound...]
        }
        out += AttributedString(String(rest))
        return out
    }
}

// 옛 조위 줄 — 44 높이 안에 그 시각 물높이를 점(#7FA8C9 · 반지름 3)으로
private struct TideDot: View {
    let v: Double?; let lo: Double; let hi: Double
    var body: some View {
        Canvas { ctx, size in
            guard let v else { return }
            let y = size.height * (1 - CGFloat((v - lo) / max(hi - lo, 0.01)))
            ctx.fill(Path(ellipseIn: CGRect(x: size.width / 2 - 3, y: y - 3, width: 6, height: 6)), with: .color(OldColor.of(0x7FA8C9, Store.shared.theme)))
        }.frame(height: 44)
    }
}
