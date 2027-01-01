import SwiftUI

// ★ 오늘 — 옛 앱 renderHome 카드 차례 그대로 (안드로이드 Today.kt 와 같다).
private var RED: Color { Sem.cur.red }       // 테마마다 옛 앱 규칙으로 바꾼 색
private var AMBER: Color { Sem.cur.amber }

struct TodayView: View {
    var newBoat: () -> Void = {}
    var onLogin: () -> Void = {}
    var go: (MainTab, String, String?) -> Void
    @ObservedObject private var st = Store.shared
    @ObservedObject private var ck = CheckState.shared
    @ObservedObject private var wx = Wx.shared
    @StateObject private var items = RecList()
    @StateObject private var checkt = RecList()
    @StateObject private var vdocs = RecList()
    @ObservedObject private var spots = Spots.shared   // 날씨 지점이 바뀌면 다시 그린다
    @StateObject private var maint = RecList()
    @ObservedObject private var hub = VRHub.shared     // 정기점검 상태가 엔진 가동 기록을 따라 바뀐다
    @StateObject private var repair = RecList()
    @StateObject private var voyages = RecList()
    @StateObject private var fuelRecs = RecList()       // 옛 renderHome 「연료」
    @ObservedObject private var br = Bridge.shared     // 옛 renderHome 「물때」 — 이 자리의 물때(옛 tideSource)
    @ObservedObject private var hcj = HcJs.shared
    @ObservedObject private var news = News.shared
    // 옛 앱 introSide — 고르는 줄의 쪽이 크루 걸음(crewCard)을 펼지 정한다 (bt_introside, 이 기기에만)
    @AppStorage("bt_introside") private var side = "own"
    // 옛 앱 startGoPort(openPortPick) · crewGoJoin(joinByCode) — 그 화면을 띄운다
    @State private var portPick = false
    @State private var join = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                // ★ 옛 앱 renderHome — 배가 없으면 소개 칸(introCard)이 날씨보다 먼저 (4.125)
                // ★ 옛 앱 renderHome — 배가 있으면 첫 걸음(startCard)과 배 이력서 권유(cvOfferCard)가 맨 위 (4.122)
                if let b = st.boat {
                    StartCard(boat: b, maint: maint.rows, checkt: checkt.rows,
                              onPort: { if st.locked { needEdit() } else { portPick = true } },
                              onCheck: { go(.home, "check", nil) },
                              onMlog: { if st.locked { needEdit() } else { go(.boat, "maint", "mlog") } }, onLogin: onLogin)
                    CvOfferCard(maint: maint.rows, repairN: repair.rows.count, voyages: voyages.rows) { go(.boat, "docs", "docs") }
                }
                if st.boat == nil { IntroCards(newBoat: newBoat) { go(.community, MainTab.community.subs.first?.0 ?? "", nil) } }
                // ★ 배가 없으면 소개 칸 밑에 크루의 걸음 — 「타기만 합니다」 를 고르셨을 때만 (4.128)
                if st.boat == nil && side == "crew" {
                    CrewCard(hasWx: wxPlace(st.boat) != nil,
                             onWx: { wxGeoTried = false; go(.home, "wx", nil) },
                             onRide: { go(.community, "talk", nil) },
                             onJoin: {
                                 if Login.user == nil { Say.tell(I18n.t("참여하려면 먼저 로그인해 주세요")) }
                                 else { if st.locked { st.setLocked(false) }; join = true }
                             })
                }
                card(I18n.t("출항 가능 여부"), I18n.t("날씨 · 물때"), { go(.home, "wx", nil) }) {
                    let place = wxPlace(st.boat)
                    if place == nil {
                        hmute(I18n.t("날씨를 볼 위치를 아직 선택하지 않았습니다.") + "\n" + I18n.t("배를 등록하지 않아도 날씨와 물때는 볼 수 있습니다."))
                        // ★ 옛 앱 homeUseGPS — 켜자마자 위치를 묻지 않는다. 무엇에 쓰는지 적어 두고 누른 사람에게만 묻는다 (날씨 화면이 묻는다)
                        // 옛 .mrrow(padding 10 0 2) [현재 위치 날씨 보기](.mrbtn 폭 100%)
                        Button { wxGeoTried = false; go(.home, "wx", nil) } label: { Text(I18n.t("현재 위치 날씨 보기")).frame(maxWidth: .infinity) }
                            .buttonStyle(.mr).padding(.top, 10).padding(.bottom, 2)
                    } else if let n = wx.now() {
                        // 옛 앱 — 한계를 넘으면 「출항하지 마세요」, 주의만 있으면 「조심하세요」, 없으면 「출항해도 좋습니다」
                        // ★ 옛 wxAt — 조류(10km 안 조류예보)도 함께 본다
                        let spec = st.boat?.o["spec"] as? [String: Any]
                        let hts: Double? = homeTs()
                        let warns = Wx.warnings(spec, n, homeCur(place, hts))
                        let bad = warns.contains { $0.high }
                        // 옛 .hbig(38 · 250 · -.035em) — 「출항하지 마세요」 #F05B52 · 「조심하세요」 #E8B33C · 「출항해도 좋습니다」 #46B87C
                        Text(I18n.t(bad ? "출항하지 마세요" : warns.isEmpty ? "출항해도 좋습니다" : "조심하세요"))
                            .font(.bt(size: 38, weight: .light)).kerning(-0.035 * 38).lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(OldColor.of(bad ? 0xF05B52 : warns.isEmpty ? 0x46B87C : 0xE8B33C, st.theme)).padding(.top, 6 - 6).padding(.bottom, 4)
                        wxRow2(n)
                        // 옛 wxWhenText · wxAgeText — 어느 시각 자료인지 (이것이 없어서 아침 값이 '지금' 인 줄 알았다)
                        if let wl = homeWhen(hts) { hmute(wl) }
                        // 옛 reefText — 리프 단수
                        if let rl = homeReef(spec, n.wind) { hmute(rl) }
                        // 옛 .hwarn — 넘은 것을 한 줄씩
                        if !warns.isEmpty {      // 옛 .hwarn{12.5px · #E9A79E · 줄 1.65 · 위 7}
                            Text(warns.map { I18n.t($0.text) }.joined(separator: "\n")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.65 - 3)
                                .foregroundStyle(OldColor.of(0xE9A79E, st.theme)).padding(.top, 7 - 6)
                        }
                    } else {
                        hmute(I18n.t(wx.err ? "날씨 정보를 불러오지 못했습니다" : "날씨 정보를 불러오는 중입니다…"))
                        // ★ 옛 5.20 wxRetryHome — 못 받았으면 [다시 시도] (.mrbtn 폭 100%)
                        if wx.err, let p = place {
                            Button { Task { await wx.load(p.lat, p.lon, force: true) } } label: { Text(I18n.t("다시 시도")).frame(maxWidth: .infinity) }
                                .buttonStyle(.mr).padding(.top, 10).padding(.bottom, 2)
                        }
                    }
                }
                .task(id: wxPlace(st.boat)) {
                    if let p = wxPlace(st.boat) {
                        await wx.load(p.lat, p.lon); await Cur.shared.load(p.lat, p.lon); await wx.tidePackSync(p.lat, p.lon)   // 옛 tidePackSync
                        if br.source(p.lat, p.lon) == nil && !hcj.tried(p.lat, p.lon) { await hcj.want(p.lat, p.lon) }
                    }
                }
                tideCard()
                if st.boat != nil {
                    let lists = Logic.ckLists(checkt.rows)
                    if let cur = lists.first {
                        let its = Logic.ckItems(checkt.rows, cur.id)
                        let d = ck.done(cur.id, cur.s("cycle"))
                        card(cur.s("name") ?? I18n.t("체크리스트"), I18n.t("점검하기"), { go(.home, "check", nil) }) {
                            // 옛 .hbig · .hmute
                            Text("\(its.filter { d.contains($0.id) }.count) / \(its.count)").font(.bt(size: 38, weight: .light)).kerning(-0.035 * 38).monospacedDigit()
                                .foregroundStyle(OldColor.of(0xF1F7FC, st.theme)).padding(.bottom, 4)
                            hmute(I18n.tsub("{n}개 목록 중", ["n": lists.count]))
                        }
                    }
                    let dsoon = vdocs.rows.compactMap { d -> (J, (k: String, days: Int))? in guard let x = Logic.vdocDue(d), x.k != "ok" else { return nil }; return (d, x) }.sorted { $0.1.days < $1.1.days }
                    if !dsoon.isEmpty {
                        card(I18n.t("곧 만료되는 서류"), I18n.t("문서"), { go(.boat, "docs", "docs") }) {
                            ForEach(Array(dsoon.prefix(4).enumerated()), id: \.offset) { _, p in
                                line(p.1.k == "late" ? I18n.tsub("{n}일 지남", ["n": -p.1.days]) : I18n.tsub("{n}일 남음", ["n": p.1.days]), p.1.k == "late" ? RED : AMBER,
                                     (p.0.s("title") ?? "").isEmpty ? I18n.t("서류") : p.0.s("title")!)
                            }
                        }
                    }
                    fuelCard()
                    let low = Logic.stockLow(items.rows)
                    if !low.isEmpty {
                        card(I18n.t("재고 부족"), I18n.t("적재표"), { go(.boat, "stow", nil) }) {
                            ForEach(Array(low.prefix(4).enumerated()), id: \.offset) { _, o in
                                let u = o.it.s("unit") ?? ""
                                line(o.have == 0 ? I18n.t("없음") : num(o.have) + u, o.have == 0 ? RED : AMBER,
                                     o.it.s("name") ?? "", mute: I18n.tsub("(최소 {n})", ["n": num(o.need) + u]))
                            }
                        }
                    }
                    let soon = maint.rows.filter { ($0.s("typ") ?? "").isEmpty }.map { ($0, Logic.mStatus($0, hub.vr)) }.filter { $0.1.k == "late" || $0.1.k == "soon" }
                    if !soon.isEmpty {
                        card(I18n.t("곧 해야 할 정비"), I18n.t("정기점검"), { go(.boat, "gear", "maint") }) {
                            ForEach(Array(soon.prefix(4).enumerated()), id: \.offset) { _, p in
                                line(I18n.t(p.1.k == "late" ? "기한 지남" : "임박"), p.1.k == "late" ? RED : AMBER, p.0.s("name") ?? "")
                            }
                        }
                    }
                    // 옛 앱 — 오늘 할 일 (myTasks · openMyTasks)
                    let mine = Tasks.mine(maint.rows, checkt.rows, hub.vr)
                    if !mine.isEmpty {
                        card(I18n.t("내 할 일"), I18n.t("할 일"), { Go.shared.tab = "tasks" }) {
                            ForEach(Array(mine.prefix(4))) { tk in Text(tk.name).font(.bt(size: 13.5)).foregroundStyle(OldColor.of(0xD6E2EC, st.theme)).padding(.vertical, 3) }     // .hrow2
                        }
                    }
                    let rp = repair.rows.filter { $0.s("status") != "done" }
                    if !rp.isEmpty {
                        card(I18n.t("수리 필요"), I18n.t("수리"), { go(.boat, "maint", "repair") }) {
                            ForEach(Array(rp.prefix(4).enumerated()), id: \.offset) { _, x in
                                line(I18n.t(x.s("status") == "progress" ? "진행중" : "고장"), x.s("status") == "progress" ? AMBER : RED,
                                     x.s("name") ?? ((x.s("title") ?? "").isEmpty ? I18n.t("(이름 없음)") : x.s("title")!))
                            }
                        }
                    }
                    // ── 최근 항해 (★ 예정 항해는 거른다 — 아직 가지도 않은 항해가 「마지막 항해」 로 뜨지 않게)
                    if let v = lastVoy() {
                        card(I18n.t("마지막 항해"), I18n.t("항해일지"), { go(.boat, "voyage", nil) }) {
                            // 옛 .hrow2 — <b>날짜</b> 항해 이름 (13.5px var(--tx) · 줄 1.9)
                            (Text(v.s("date") ?? "").bold() + Text(" " + Kinds.voyName(v)))
                                .font(.bt(size: 13.5)).foregroundStyle(OldColor.of(0xD6E2EC, st.theme)).padding(.vertical, 3)
                        }
                    }
                }
            }.padding(12)
        }
        .onAppear { watch() }
        .fullScreenCover(isPresented: $portPick) { if let b = st.boat { PortPick(b: b) { portPick = false }.modifier(LookRoot(theme: st.theme, size: st.size)) } }
        .sheet(isPresented: $join) { NavigationStack { JoinByCode { join = false } }.modifier(LookRoot(theme: st.theme, size: st.size)) }
        .onChange(of: st.cur) { _ in watch() }
    }

    private func watch() {
        let b = st.boat?.id
        items.watch(b, "items"); checkt.watch(b, "checkt"); vdocs.watch(b, "vdocs"); maint.watch(b, "maint"); repair.watch(b, "repair"); voyages.watch(b, "voyage"); fuelRecs.watch(b, "fuel")
    }
    // 바람 · 돌풍 · 파고 한 줄 (식을 나눠 둔다 — 한 줄로 쓰면 스위프트 컴파일러가 못 푼다)
    private func homeTs() -> Double? {
        let now: Double = Date().timeIntervalSince1970 * 1000
        let hs = wx.hours()
        return hs.last(where: { $0.0 <= now })?.0 ?? hs.first?.0
    }
    private func homeCur(_ p: WxPlace?, _ ts: Double?) -> Double? {
        guard let p, let ts else { return nil }
        let cn = Cur.shared.nearAt(p.lat, p.lon)
        return Cur.kt(ts, cn, p.lat, p.lon)
    }
    private func homeReef(_ spec: [String: Any]?, _ wind: Double?) -> String? {
        let t0: String = st.boat?.s("type") ?? ""
        let ty: String = t0 == "fishery" ? "fishing" : t0
        guard let rf = Wx.reef(ty, spec, wind) else { return nil }
        if rf == 0 { return I18n.t("리프 없이 갈 수 있는 바람입니다") }
        return I18n.tsub("메인세일 {n}단 리프", ["n": rf])
    }
    // 옛 weekDay — 요일 일곱 자를 한 덩이로 옮긴다 (말에 따라 띄어 쓴 것은 낱말로)
    private func weekDay(_ i: Int) -> String {
        let w: String = I18n.t("일월화수목금토")
        let a: [String] = w.contains(" ") ? w.split(separator: " ").map(String.init) : w.map { String($0) }
        return i >= 0 && i < a.count ? a[i] : ""
    }
    // 옛 wxWhenText + wxAgeText — 「{m}/{d}({w}) {h}시 기준 · {n}시간 전 예보」 (자료에 적힌 그 자리 시각)
    private func homeWhen(_ ts: Double?) -> String? {
        guard let ts else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: wx.offset) ?? .current
        let c = cal.dateComponents([.month, .day, .hour, .weekday], from: Date(timeIntervalSince1970: ts / 1000))
        let wd: String = weekDay((c.weekday ?? 1) - 1)
        let hh: String = String(format: "%02d", c.hour ?? 0)
        var s: String = I18n.tsub("{m}/{d}({w}) {h}시 기준", ["m": c.month ?? 0, "d": c.day ?? 0, "w": wd, "h": hh])
        if let at = (wx.wx?["at"] as? NSNumber)?.doubleValue {
            let h: Int = Int((Date().timeIntervalSince1970 * 1000 - at) / 3_600_000)
            if h >= 1 { s += " · " + I18n.tsub("{n}시간 전 예보", ["n": h]) }
        }
        return s
    }
    // 옛 .hmute{12px · 400 · var(--tm) · 위 5}
    private func hmute(_ s: String) -> some View {
        Text(s).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, st.theme)).padding(.top, 5 - 6)
    }
    // 옛 .hrow2 — 「바람 <b>12kt</b> · 돌풍 <b>18kt</b> · 파고 <b>0.8m</b>」 13.5px var(--tx) · 줄 1.9 (글자 잇기는 줄마다 나눈다)
    private func wxRow2(_ n: Wx.Now) -> some View {
        let kt: (Double?) -> String = { v in v.map { Oth.nU(String(Int($0.rounded())), "kt") } ?? "—" }
        var out: Text = Text(I18n.t("바람") + " ")
        out = out + Text(kt(n.wind)).bold()
        out = out + Text(" · " + I18n.t("돌풍") + " ")
        out = out + Text(kt(n.gust)).bold()
        out = out + Text(" · " + I18n.t("파고") + " ")
        out = out + Text(n.wave.map { Oth.nU(String(format: "%.1f", $0), "m") } ?? "—").bold()
        return out.font(.bt(size: 13.5)).foregroundStyle(OldColor.of(0xD6E2EC, st.theme)).lineSpacing(13.5 * 0.9 - 4)
    }
    private func needEdit() { Say.tell(I18n.t("먼저 오른쪽 위 [보기 전용]을 [편집 중]으로 바꿔 주세요.")) }
    private func num(_ d: Double) -> String { d == d.rounded() ? String(Int64(d)) : String(d) }
    // mute — 뒤에 붙는 span.hmute(12px var(--tm)), 옛 재고 부족 「(최소 n)」
    private func line(_ tag: String, _ c: Color, _ text: String, mute: String = "") -> some View {
        // 옛 마지막 .hrow2{13.5px; 400; line-height 1.9; var(--tx)} — 앞 말은 굵게 제 색
        HStack(spacing: 6) {
            Text(tag).bold().foregroundStyle(c); Text(text).foregroundStyle(OldColor.of(0xD6E2EC, st.theme))
            if !mute.isEmpty { Text(mute).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, st.theme)) }
            Spacer()
        }
            .font(.bt(size: 13.5)).padding(.vertical, 3)
    }
    // ── 연료 잔량 (★ 잔량은 「오늘 나갈 수 있나」 에 속한다. 탱크 용량을 안 적었거나 만탱크 기록이 없으면 아무것도 안 뜬다)
    @ViewBuilder private func fuelCard() -> some View {
        let fm = Fuel.model(st.boat, voyages.rows, hub.vr.runs, fuelRecs.rows)
        let gaugeOn = Fuel.how(st.boat) == "gauge"       // ★ 5.24 G — 계기판 게이지를 보는 배는 마지막으로 본 눈금
        if gaugeOn, let mk = fm.last {
            card(I18n.t("연료"), I18n.t("연료 기록"), { go(.boat, "maint", "fuel") }) {
                HStack(spacing: 4) {
                    Text(fuelEye(mk)).font(.bt(size: 13.5, weight: .bold)).foregroundStyle(OldColor.of(0x7FD1AC, st.theme))   // 옛 .hrow2 b
                    Text(gaugeWhen(mk)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, st.theme))   // 옛 span.hmute
                }
            }
        } else if !gaugeOn, let fl = fm.left {
            let pct = fuelPct(fl)
            card(I18n.t("연료"), I18n.t("연료 기록"), { go(.boat, "maint", "fuel") }) {
                HStack(spacing: 4) {
                    Text(Oth.nU(String(Int(fl.left.rounded())), "L")).font(.bt(size: 13.5, weight: .bold)).foregroundStyle(fuelCol(pct))   // 옛 .hrow2 b
                    if let pct { Text(I18n.tsub("탱크의 {n}%", ["n": pct])).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, st.theme)) }   // 옛 span.hmute
                }
                // ★ 5.24 — 셈이 만탱크가 아니라 잔량 확인에서 시작하면 그렇게 말한다
                hmute(fuelSince(fl))      // 옛 .hrow2.hmute
                if let pct, pct <= 20 { Text(I18n.t("출항 전에 입력해 두는 것이 좋습니다.")).font(.bt(size: 13.5)).foregroundStyle(OldColor.of(0xF05B52, st.theme)) }   // 옛 .hrow2
            }
        }
    }
    private func fuelEye(_ mk: Fuel.Ev) -> String {
        if mk.kind == "full" { return "F" }
        if !mk.gauge.isEmpty { return Fuel.gaugeShow(mk.gauge) }
        return Oth.nU(String(Int((mk.level ?? 0).rounded())), "L")
    }
    private func gaugeWhen(_ mk: Fuel.Ev) -> String {
        let w = mk.time.isEmpty ? mk.date : mk.date + " " + mk.time
        return I18n.t("연료 게이지") + " · " + w
    }
    private func fuelPct(_ fl: Fuel.Left) -> Int? {
        let tank = Fuel.tank(st.boat)
        return tank > 0 ? Int((fl.left / tank * 100).rounded()) : nil
    }
    private func fuelCol(_ pct: Int?) -> Color {
        guard let pct else { return Color(hex: 0x7FD1AC) }
        return pct <= 20 ? Color(hex: 0xF05B52) : pct <= 40 ? Color(hex: 0xE8B33C) : Color(hex: 0x7FD1AC)
    }
    private func fuelSince(_ fl: Fuel.Left) -> String {
        let h = Logic.durText(fl.since)
        let k = fl.fromKind == "level" ? "{d} 잔량 확인 후 {h} 가동" : "{d} 만탱크 후 {h} 가동"
        return I18n.tsub(k, ["d": fl.from, "h": h.isEmpty ? I18n.t("0분") : h])
    }
    private func lastVoy() -> J? {
        var best: J? = nil
        for v in voyages.rows where !Ride.isPlan(v) { if best == nil || (v.s("date") ?? "") > (best?.s("date") ?? "") { best = v } }
        return best
    }
    // ── 물때 (★ 4.127 — 가리지 못한 점은 「물때」 라고만 적는다)
    @ViewBuilder private func tideCard() -> some View {
        let nx = tideNext()
        if !nx.isEmpty {
            card(I18n.t("물때"), I18n.t("자세히"), { go(.home, "wx", nil) }) {
                // 옛 .hrow2 — 「만조 <b>16:21</b> · 320cm」
                ForEach(Array(nx.enumerated()), id: \.offset) { _, x in
                    tideLine(x).font(.bt(size: 13.5)).foregroundStyle(OldColor.of(0xD6E2EC, st.theme)).lineSpacing(13.5 * 0.9 - 4)
                }
            }
        }
    }
    private func tideNext() -> [Wx.TP] {
        guard let p = wxPlace(st.boat) else { return [] }
        _ = br.tick; _ = hcj.ver; _ = news.kr
        let now = Date().timeIntervalSince1970 * 1000
        return Array((br.source(p.lat, p.lon)?.pts ?? []).filter { $0.t > now }.prefix(2))
    }
    private func tideLine(_ x: Wx.TP) -> Text {
        let d = Date(timeIntervalSince1970: x.t / 1000)
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        let hm = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        let cm = Oth.nU(String(Int((x.v * 100).rounded())), "cm")
        let name: String = I18n.t(x.hi ? "만조" : "간조")
        var out: Text = Text(name + " ")
        out = out + Text(hm).bold()
        out = out + Text(" · " + cm)
        return out
    }
    private func card<C: View>(_ title: String, _ btn: String, _ action: @escaping () -> Void, @ViewBuilder _ body: () -> C) -> some View {
        // 옛 homeCard · 마지막 .hcard{바탕 rgba(9,24,39,.55); 테두리 없음; 모서리 18; 안쪽 17×18} · .hct b{14.5px; 500; -.02em; var(--th); 아래 10}
        //   .minib.blu — .tab.on 과 같은 바탕 · 글 · 안쪽 선, 12.5px
        let look = Store.shared.theme
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.bt(size: 14.5, weight: .medium)).kerning(-0.02 * 14.5).foregroundStyle(OldColor.of(0xF1F7FC, look))
                Spacer()
                Button(btn, action: action).buttonStyle(OldTab(on: true, look: look, size: 12.5))
            }.padding(.bottom, 4)
            body()
        }
        .padding(.horizontal, 18).padding(.vertical, 17).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(OldColor.of(0x091827, 0.55, look)))
        .onTapGesture(perform: action)
    }
}

// ★ 옛 앱 introCard · INTRO_OPEN · INTRO_OWN(_JA) · introOwnTitle/Say/Foot 그대로 (안드로이드 Today.kt IntroCards 와 같다).
private let INTRO_OPEN: [(String, String)] = [
    ("지금 나가도 되나", "바람·돌풍·파고·물때를 한 화면에서 보고 판단합니다"),
    ("어디에 댈까", "정박지 수심·요금·연락처를 다녀온 사람들이 직접 올립니다"),
    ("중고 장터", "닻·세일·구명조끼… 배 장비를 사고팝니다"),
    ("게시판", "배 타는 사람들끼리 묻고 답합니다. 해양 뉴스와 특보도 함께")]
private let INTRO_OWN: [(String, String)] = [
    ("정비수첩", "한 단계에 사진 한 장과 설명 한 줄. 다음에도 그대로 따라 할 수 있게 남습니다"),
    ("정기점검", "주기마다 알려 드리고, 한 일은 그대로 이력이 됩니다"),
    ("장비 목록", "제조사·모델·일련번호·설치일. 교체하면 지난 것도 이력에 남습니다"),
    ("배 이력서", "장비·정비·수리·항해를 한 장으로. 배를 넘길 때 그대로 드리면 됩니다"),
    ("항해일지", "출항·입항 시각과 그때 날씨·위치까지 함께 남습니다"),
    ("적재표", "배 도면 위에 칸을 그려 두고 물건을 넣어 둡니다")]
private let INTRO_OWN_JA: [(String, String)] = [
    ("출항 전 점검", "출항할 때마다 체크리스트로 점검하고, 한 일은 그 날짜로 기록됩니다."),
    ("정비수첩", "한 단계에 사진 한 장과 설명 한 줄. 다음에도 그대로 따라 할 수 있게 남습니다"),
    ("정기점검", "주기마다 알려 드리고, 한 일은 그대로 이력이 됩니다"),
    ("항해일지", "출항·입항 시각과 그때 날씨·위치까지 함께 남습니다"),
    ("적재표", "배 도면 위에 칸을 그려 두고 물건을 넣어 둡니다"),
    ("배 이력서", "장비·정비·수리·항해를 한 장으로. 배를 넘길 때 그대로 드리면 됩니다")]

private struct IntroCards: View {
    var newBoat: () -> Void
    var community: () -> Void
    @AppStorage("bt_introside") private var side = "own"
    var body: some View {
        let own = side != "crew"
        let ja = I18n.lang() == "ja"
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(I18n.t("어느 쪽에 해당하시나요?")).font(.bt(size: 12.5)).tracking(0.25).foregroundStyle(OldColor.of(0x8FB6D2, Store.shared.theme)).padding(.bottom, -2)   // 옛 .introq
                HStack(spacing: 8) {
                    ForEach([("own", "배가 있습니다"), ("crew", "타기만 합니다")], id: \.0) { k, label in
                        if (k == "own") == own {
                            Button { side = k } label: { Text(I18n.t(label)).frame(maxWidth: .infinity) }.buttonStyle(.ok)
                        } else {
                            Button { side = k } label: { Text(I18n.t(label)).frame(maxWidth: .infinity) }.buttonStyle(.mr)
                        }
                    }
                }
                Text(I18n.t("아무것도 저장하지 않습니다. 언제든 바꿔 보실 수 있습니다.")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme))   // 옛 .hmute
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Sem.cur.glass))
            VStack(alignment: .leading, spacing: 6) {
                Text(I18n.t(!own ? "배가 없어도" : ja ? "출항 전 점검부터 정비와 항해까지" : "배 한 척의 기록을 한 곳에")).font(.bt(size: 18, weight: .medium)) // 옛 .hct b{font-weight:500}
                if own { Text(I18n.t(ja ? "출항 전 점검은 법으로 정해진 의무입니다." : "정비수첩이 중심입니다.")).font(.bt(size: 13.5)).foregroundStyle(OldColor.of(0xD6E2EC, Store.shared.theme)).padding(.bottom, 6) }   // 옛 .introsay
                ForEach(!own ? INTRO_OPEN : ja ? INTRO_OWN_JA : INTRO_OWN, id: \.0) { k, v in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        // 옛 .introl — b{13.5 · 700 · #9ed3f5} · span{12.5 · #8AA0B4} · padding 7 0
                        Text(I18n.t(k)).font(.bt(size: 13.5, weight: .bold)).foregroundStyle(OldColor.of(0x9ED3F5, Store.shared.theme))
                        Text(I18n.t(v)).font(.bt(size: 12.5)).lineSpacing(3).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
                    }.padding(.vertical, 7)
                }
                if own {
                    Button(action: newBoat) { Text(I18n.t("배 등록하기")).frame(maxWidth: .infinity) }.buttonStyle(.ok).padding(.top, 8)
                } else {
                    Button(action: community) { Text(I18n.t("커뮤니티 둘러보기")).frame(maxWidth: .infinity) }.buttonStyle(.mr).padding(.top, 8)
                }
                Text(I18n.t(!own ? "여기까지는 배가 없어도 바로 사용할 수 있습니다." : ja ? "기록은 이 기기에 저장되고, 파일로도 저장할 수 있습니다." : "등록하면 그 배 기준으로 날씨·물때·정비가 맞춰집니다."))
                    .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme)).padding(.top, 8)   // 옛 .hmute
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Sem.cur.glass))
        }
    }
}
