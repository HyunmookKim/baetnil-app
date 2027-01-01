import SwiftUI
import UIKit

// ★ 앱 틀 — 옛 앱 머리줄(배 이름 ▾ · 동기화 글자 · 편집 중 · ☰) + 위 갈래 줄 + 아래 탭 넷 그대로. 안드로이드 Shell.kt 와 같다.
enum MainTab: String, CaseIterable, Identifiable {
    case home = "오늘", boat = "내 배", others = "남의 배", community = "커뮤니티"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .home: return "house"
        case .boat: return "sailboat"
        case .others: return "ferry"
        case .community: return "person.3"
        }
    }
    // 옛 앱 #tabbar 그림 (TabIcons.swift)
    var iconKey: String {
        switch self {
        case .home: return "home"
        case .boat: return "boat"
        case .others: return "others"
        case .community: return "community"
        }
    }
    var subs: [(String, String)] {
        switch self {
        case .home: return [("today","오늘"),("cal","달력"),("wx","날씨 · 물때"),("news","뉴스"),("check","체크리스트")]
        // ★ 옛 5.72 — 정비를 맨 앞에 둔다. 처음은 정비, 쓰던 분은 마지막에 보던 칸(bt_boatsub)
        case .boat: return [("maint","정비"),("stow","적재표"),("gear","장비"),("voyage","항해일지"),("docs","문서")]
        // 옛 앱 OTHERSUB_TITLES · COMSUB_TITLES (게시판 · 정박지 · 중고 장터는 8c 에서 채운다)
        case .others: return [("voyage","항해일지"),("maint","정비수첩"),("review","제품리뷰"),("boatrv","배 리뷰")]
        case .community: return [("talk","게시판"),("spots","정박지@@탭"),("market","중고 장터"),("explore","배 둘러보기@@탭")]
        }
    }
}

struct ShellView: View {
    // ★ 옛 boatSubTab · comSub · expSub — 내 배(bt_boatsub) · 커뮤니티(bt_comsub, 옛 「뉴스」 는 오늘 탭으로 갔으니 게시판) · 남의 배(bt_expsub)
    nonisolated static func boatSub0() -> [MainTab: String] {
        var out: [MainTab: String] = [:]
        let d = UserDefaults.standard
        if let k = d.string(forKey: "bt_boatsub"), MainTab.boat.subs.contains(where: { $0.0 == k }) { out[.boat] = k }
        if var k = d.string(forKey: "bt_comsub") {
            if k == "news" { k = "talk" } else if k == "biz" { k = "explore" }
            if MainTab.community.subs.contains(where: { $0.0 == k }) { out[.community] = k }
        }
        if let k = d.string(forKey: "bt_expsub"), MainTab.others.subs.contains(where: { $0.0 == k }) { out[.others] = k }
        return out
    }
    // ★ 옛 mntSub · gearView · docSub — 정비 · 장비 · 문서 안의 갈래도 마지막에 보던 것부터
    nonisolated static let INNER_KEYS: [(String, String)] = [("maint", "bt_mntsub"), ("gear", "bt_gearsub"), ("docs", "bt_docsub")]
    nonisolated static func inner0() -> [String: String] {
        var out: [String: String] = [:]
        for (k, key) in INNER_KEYS {
            if let v = UserDefaults.standard.string(forKey: key), BoatSubView.INNER[k]?.contains(where: { $0.0 == v }) == true { out[k] = v }
        }
        return out
    }
    var onSignOut: () -> Void
    @StateObject private var st = Store.shared
    @ObservedObject private var nw = News.shared
    @ObservedObject private var feat = Feat.shared
    // 사진 찍기(ci/native-ios.sh shots)만 실행 인자 -bt_shot_tab 으로 첫 탭을 고른다. 인자는 그 실행에만 있고 저장되지 않는다.
    @State private var main: MainTab = ["boat": .boat, "others": .others, "community": .community][UserDefaults.standard.string(forKey: "bt_shot_tab") ?? ""] ?? .home
    // ★ 옛 boatSubTab — 내 배는 마지막에 보던 칸(bt_boatsub)부터 (옛 5.72)
    @State private var sub: [MainTab: String] = ShellView.boatSub0()
    @State private var inner: [String: String] = ShellView.inner0()
    @State private var setup = false
    // 사진 찍기만 -bt_shot_open menu 로 ☰ 메뉴를 연 채 시작한다(옛 openDrawer 와 대조). 인자는 그 실행에만 있다.
    @State private var settings = false
    @State private var tasks = false
    @State private var drawer = UserDefaults.standard.string(forKey: "bt_shot_open") == "menu"      // 옛 앱 #drawerOv — ☰ 오른쪽 서랍
    @State private var setStart = ""       // 서랍에서 연 자리 (계정 · 계류장 · 운영자 · 설정 첫 화면)
    @State private var support = false     // 옛 앱 openSupport — 서랍 「고객센터 · 건의하기」
    @ObservedObject private var go = Go.shared

    // ★ 2026-12-17 #106 사진 대조 — 시스템 TabView 는 새 iOS 에서 떠 있는 유리 알약 탭줄이 되어 옛 앱 #tabbar 와 달랐다.
    //   옛 앱처럼 화면 아래에 붙은 줄을 직접 그린다. 한 번 연 탭은 살려 두어(TabView 처럼) 돌아와도 그 자리 그대로다.
    @State private var seen: Set<MainTab> = []
    @State private var kbd = false        // 글자판이 뜨면 탭줄을 감춘다 (옛 body.kbdrs #tabbar{display:none})

    var body: some View {
        VStack(spacing: 0) {
          ZStack {
            ForEach(MainTab.allCases) { m in
              if seen.contains(m) || m == main {
                VStack(spacing: 0) {
                    header
                    if !m.subs.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {   // 옛 마지막 .hsub margin-right 8
                                ForEach(subsOf(m), id: \.0) { k, label in
                                    let on = (sub[m] ?? m.subs[0].0) == k
                                    // ★ 옛 앱 comSubList — 운영자가 닫은 곳은 탭에서 뺀다. 운영자에게는 「(닫힘)」 을 붙여 보여 준다
                                    let closed = m == .community && Feat.FEATURES.contains { $0.k == k } && feat.off.contains(k)
                                    Button { sub[m] = k } label: {
                                        HStack(spacing: 4) {
                                            Text(closed ? I18n.tsub("{name} (닫힘)", ["name": I18n.t(label)]) : I18n.t(label))
                                            // 옛 앱 .dot — 새 소식 · 특보가 있으면 「뉴스」 옆에 붉은 점
                                            if k == "news" && (nw.fresh || nw.wxOn) { Circle().fill(Color(hex: 0xE0574C)).frame(width: 7, height: 7) }
                                        }
                                    }
                                    // ★ 옛 앱 .hsub(마지막) — 15px · -.02em · 글씨만 있는 탭. 고른 것은 var(--th) 550 · 강조색 2px 밑줄, 나머지는 var(--tm) 450 · 안 9 6 8 · 사이 8
                                    .font(.bt(size: 15, weight: on ? .semibold : .regular)).kerning(-0.3).foregroundStyle(on ? OldColor.of(0xF1F7FC, Store.shared.theme) : Sem.cur.muted)
                                    .padding(.horizontal, 6).padding(.top, 9).padding(.bottom, 8)
                                    .overlay(alignment: .bottom) { if on { Rectangle().fill(Sem.cur.accent).frame(height: 2) } }
                                }
                            }.padding(.horizontal, 20).frame(minHeight: 40)   // 옛 #hNav — 높이 40 · 양옆 20
                        }
                    }
                    content(m).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        // 옛 앱 #fabHost — 화면이 알린 「+」 단추 (Fab.swift)
                        .overlayPreferenceValue(FabKey.self) { acts in OldFab(acts: acts) }
                }
                .opacity(main == m ? 1 : 0)
                .allowsHitTesting(main == m)
                .accessibilityHidden(main != m)
              }
            }
          }
          // 옛 #mobFab — 항해 중에만 뜨는 「사람 빠짐」 (Mob.swift)
          .overlay(alignment: .bottomTrailing) { MobFab() }
          if !kbd { tabBar }
        }
        .background { LookBg(theme: st.theme) }
        .onAppear { seen.insert(main) }
        .onChange(of: main) { m in seen.insert(m) }
        .onChange(of: sub[.boat] ?? "") { v in if !v.isEmpty { UserDefaults.standard.set(v, forKey: "bt_boatsub") } }
        .onChange(of: sub[.community] ?? "") { v in if !v.isEmpty { UserDefaults.standard.set(v, forKey: "bt_comsub") } }
        .onChange(of: sub[.others] ?? "") { v in if !v.isEmpty { UserDefaults.standard.set(v, forKey: "bt_expsub") } }
        .onChange(of: inner) { m in for (k, key) in ShellView.INNER_KEYS { if let v = m[k] { UserDefaults.standard.set(v, forKey: key) } } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in kbd = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in kbd = false }
        .environment(\.toLogin, onSignOut)
        // 앱을 켤 때 · 배를 바꿀 때 새 소식 · 특보를 본다 (옛 앱 checkNewsBadge)
        .task(id: "\(st.boat?.id ?? "")|\(st.boat?.n("lat") ?? -999)|\(st.boat?.n("lon") ?? -999)") { await nw.checkBadge(st.boat) }
        // 날씨 지점 — 옛 앱 syncPortSpot(켤 때 · 배를 바꿀 때 · 홈포트를 고칠 때) · wxPrefPull(누구인지 정해진 그때)
        .task(id: "\(st.boat?.id ?? "")|\(st.boat?.n("lat") ?? -999)|\(st.boat?.n("lon") ?? -999)|\(st.boat?.s("port") ?? "")|\(st.boat?.s("name") ?? "")") { Spots.shared.syncPortSpot(st.boat) }
        .task(id: Login.user?.uid ?? "") { Spots.shared.pullOnce() }
        // 기능 잠금 · 운영자 여부 — 누구인지 정해진 그때 받는다 (옛 앱 loadFeat · loadAdmin)
        .task(id: "feat|" + (Login.user?.uid ?? "")) {
            await feat.load()
            await nw.loadAdmin()
            nw.supBadgeCheck()     // 옛 paintAdminMenu — 운영자가 된 그때 한 번 센다
        }
        .sheet(isPresented: $setup) {
            BoatSetupView { setup = false }
                .environment(\.toLogin, { setup = false; onSignOut() })
                .modifier(LookRoot(theme: st.theme, size: st.size))
        }
        // 다른 화면이 부탁한 자리로 (옛 앱 switchTab('check') · openMyTasks())
        .onChange(of: go.tab) { v in
            guard let v else { return }
            if v == "check" {
                settings = false
                tasks = false
                main = .home
                sub[.home] = "check"
            } else if v == "tasks" {
                tasks = true
            } else if v.hasPrefix("pin:") {
                // 옛 pinGoMap — 그 갈래의 도면 화면으로 (장비 · 정기점검은 「장비」 통, 수리는 「정비」 통)
                settings = false; tasks = false
                main = .boat
                let k = String(v.dropFirst(4))
                if k == "repair" { sub[.boat] = "maint"; inner["maint"] = "repair" } else { sub[.boat] = "gear"; inner["gear"] = k }
            }
            go.tab = nil
        }
        .fullScreenCover(isPresented: $tasks) {
            NavigationStack { MyTasksScreen { tasks = false } }
                .modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .fullScreenCover(isPresented: $settings) {
            SettingsView(onClose: { settings = false }, onSignOut: onSignOut, onNewBoat: { settings = false; setup = true }, start: setStart)
                .environment(\.toLogin, { settings = false; onSignOut() })
                .modifier(LookRoot(theme: st.theme, size: st.size))
        }
        // 옛 supportInfo 「보던 곳」 — curTab/sub (home · boat · others · community)
        .fullScreenCover(isPresented: $support) {
            SupportView(wh: String(describing: main) + "/" + (sub[main] ?? main.subs.first?.0 ?? "")) { support = false }
                .modifier(LookRoot(theme: st.theme, size: st.size))
        }
        // 옛 앱 ☰ → openDrawer — 오른쪽 서랍 (로그인 · 계류장 · 내 승선 이력 · 운영자 | 설정 | 판 번호)
        .overlay {
            if drawer {
                DrawerView(boatName: st.boat?.s("name"), onClose: { drawer = false }) { k in
                    drawer = false
                    if k == "crew" { main = .boat; sub[.boat] = "docs"; inner["docs"] = "papers" }
                    else if k == "support" { support = true }
                    else { setStart = k; settings = true }
                }
            }
        }
    }

    @ViewBuilder private func content(_ m: MainTab) -> some View {
        let s = sub[m] ?? m.subs.first?.0
        if m == .boat && st.boat == nil {
            // ★ 2026-12-17 #98 사진 대조 — 옛 앱 needBoatCard(what) 그대로: 그 화면 이름(굵게) · 「배를 등록해야 …」 · [배 등록하기]
            let c = Sem.cur.dark ? Color(hex: 0x7C93A8) : Color(hex: 0x2C4962)
            VStack(alignment: .leading, spacing: 0) {
                // 옛 .mrnone 왼쪽 — 12.5px · 줄 1.7 · 위 26
                Text(I18n.t(m.subs.first { $0.0 == s }?.1 ?? "이 화면")).font(.bt(size: 12.5, weight: .bold)).foregroundStyle(c)
                Text(I18n.t("배를 등록해야 사용할 수 있습니다. 등록하면 이 화면이 바로 열립니다.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(c).padding(.top, 4)
                Button(I18n.t("배 등록하기")) { setup = true }.buttonStyle(.ok).padding(.top, 21)
            }.padding(.horizontal, 16).padding(.top, 26).padding(.bottom, 20).frame(maxWidth: .infinity, alignment: .leading)
        } else if m == .boat && s == "stow" {
            StowView()
        } else if m == .boat {
            BoatSubView(sub: s ?? "stow", inner: $inner)
        } else if m == .home && s == "cal" {
            CalView()
        } else if m == .home && s == "check" {
            CheckView()
        } else if m == .home && s == "news" {
            NewsView()
        } else if m == .home && s == "wx" {
            WxView(onLogin: onSignOut)
        } else if m == .home && s == "today" {
            TodayView(newBoat: { setup = true }, onLogin: { setStart = "acct"; settings = true }) { mt, sb, i in main = mt; sub[mt] = sb; if let i { inner[sb] = i } }
        } else if m == .others {
            OthersView(kind: s ?? "voyage")
        } else if m == .community && s == "talk" {
            TalkView()
        } else if m == .community && s == "market" {
            MarketView()
        } else if m == .community && s == "spots" {
            SpotsView()
        } else if m == .community && s == "explore" {
            ExploreView()
        } else {
            Text(I18n.t(m.subs.first { $0.0 == s }?.1 ?? m.rawValue)).font(.title2.bold()).padding(20)
        }
    }

    // 옛 앱 #tabbar — 바탕 linear-gradient(rgba(c,.35) → rgba(c,.86)) · 위 줄 1px rgba(255,255,255,.05)
    //   그림 22px · 글자 아래 3 · 고른 탭 var(--ac), 나머지 var(--td) · 새 소식 · 특보가 있으면 「오늘」 위에 붉은 점 7px (#e0574c)
    private var tabBar: some View {
        let s = Sem.cur
        let black = s.bg == Sem.black.bg
        let c: Color = !s.dark ? .white : black ? .black : Color(red: 4 / 255, green: 12 / 255, blue: 21 / 255)
        // ★ 옛 5.71 — 검정에서는 아래 탭 아이콘도 푸른 기를 뺀다 (#4A5F72 → 옛 black() #5A5D5F)
        let dim = !s.dark ? Color(hex: 0x61778A) : (s.bg == Sem.black.bg ? Color(hex: 0x5A5D5F) : Color(hex: 0x4A5F72))
        return HStack(spacing: 0) {
            ForEach(MainTab.allCases) { m in
                let on = main == m
                Button { main = m } label: {
                    VStack(spacing: 3) {
                        Image(uiImage: TabIcons.image(m.iconKey)).renderingMode(.template)
                            .overlay(alignment: .topTrailing) {
                                if m == .home && (nw.fresh || nw.wxOn) {
                                    Circle().fill(Color(hex: 0xE0574C)).frame(width: 7, height: 7).offset(x: 6, y: -1)
                                }
                            }
                        // 옛 #tabbar button{9.5px; 500; .02em} — 글자를 키워도 11px 로만 (크기표를 거쳐 11 이 되는 값: 크게 9.5 · 아주 크게 8.5)
                        Text(I18n.t(m.rawValue)).font(.bt(size: st.size == "bigger" ? 8.5 : 9.5, weight: .medium)).kerning(0.02 * 9.5).lineLimit(1)
                    }
                    .foregroundStyle(on ? s.accent : dim)
                    .frame(maxWidth: .infinity).padding(.top, 7).padding(.bottom, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .background(LinearGradient(colors: [c.opacity(0.35), c.opacity(0.86)], startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill((s.dark ? Color.white : Color.black).opacity(0.05)).frame(height: 1) }
    }

    private func subsOf(_ m: MainTab) -> [(String, String)] {
        if m != .community { return m.subs }
        let adm = nw.admin != nil && nw.isAdmin(nil)
        return m.subs.filter { k, _ in
            let closed = Feat.FEATURES.contains { $0.k == k } && feat.off.contains(k)
            return !closed || adm
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            // 옛 applyBoatName — 「배 이름 · 홈포트 ▾」, 배가 없으면 「배 등록하기 ▸」. 누르면 계류장 (옛 #boatSub onclick="openFleet()")
            //   옛 마지막 .sub{12px} · #boatSub{var(--th); 450; 넘치면 …}
            let port = st.boat?.s("port") ?? ""
            let bn: String = st.boat?.s("name") ?? ""
            let tail: String = port.isEmpty ? "" : " · " + port
            let nm: String = st.boat == nil ? I18n.t("배 등록하기") + " ▸" : bn + tail + " ▾"
            Button { setStart = "berth"; settings = true } label: {
                Text(nm).font(.bt(size: 12)).foregroundStyle(OldColor.of(0xF1F7FC, st.theme)).lineLimit(1)
            }.buttonStyle(.plain)
            // 옛 #syncState onclick="syncTap()" — 실패 이유가 있으면 보여 주고 다시 시도, 없으면 바로 다시 맞춘다
            Text(st.status.isEmpty ? "" : I18n.t(st.status)).font(.bt(size: 10.5, weight: .medium)).foregroundStyle(OldColor.of(0x8AA0B4, st.theme)).lineLimit(1)
                // ★ 옛 5.72 syncTap — 로그인 안 한 사람이 누르면 계정 화면(로그인)으로
                .contentShape(Rectangle()).onTapGesture { if Login.user == nil { setStart = "acct"; settings = true } else { st.syncTap() } }
            Spacer()
            Button(I18n.t(st.locked ? "보기 전용" : "편집 중")) { st.setLocked(!st.locked) }.buttonStyle(LockStyle(locked: st.locked, look: st.theme))
                .accessibilityHint(I18n.t(st.locked ? "누르면 편집할 수 있습니다" : "누르면 보기 전용으로 바뀝니다"))   // 옛 applyLock 의 b.title
            // 옛 앱 #menuBtn.tab.iconb — .mrbtn 과 같은 유리 바탕 · 테두리, 최소 44×40, 줄 셋 19px
            Button { drawer = true } label: { Image(systemName: "line.3.horizontal").font(.bt(size: 17, weight: .semibold)).frame(width: 44, height: 40)
                // 옛 #menuDot (.bdot) — 새 소식 · 특보 · 운영자의 안 본 고객센터 글이 있으면 붉은 점 (#F05B52, 8px, 위 2 · 오른쪽 6)
                .overlay(alignment: .topTrailing) {
                    if nw.fresh || nw.wxOn || nw.supNew > 0 { Circle().fill(Color(hex: 0xF05B52)).frame(width: 8, height: 8).padding(.top, 2).padding(.trailing, 6) }
                } }
                .buttonStyle(PlainStyle(tight: true)).accessibilityLabel(I18n.t("메뉴"))
        }.padding(.horizontal, 20).padding(.top, 5).padding(.bottom, 2)   // 옛 마지막 .hrow{padding:5px 20px 2px}
    }
}

struct BoatSetupView: View {
    // ★ 옛 앱 openBoatSetup 그대로 — 이름 · 종류 · 홈포트 · 지도(40vh, 누르면 홈포트 자리) · 제조사 · 모델 + 연식 · 안내 둘 · 저장.
    //   지도는 열리자마자 현재 위치를 기본값으로 잡는다(대부분 지금 있는 곳이 홈포트다). 로그인·권한은 여기서 캐묻지 않는다.
    var onDone: () -> Void
    @State private var name = ""
    @State private var type = "sail"
    @State private var port = ""
    @State private var maker = ""
    @State private var model = ""
    @State private var year: Int? = nil
    @State private var err = false
    @State private var hint = "현재 위치를 확인하는 중입니다…"
    @State private var started = false
    @StateObject private var map = SeaMapState()
    @StateObject private var gate = FixGate("배 등록 — 홈포트 위치")
    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(I18n.t("이 앱은 배 한 척을 기준으로 기록을 관리합니다.") + "\n" + I18n.t("먼저 배를 등록해 주세요. 입력한 내용은 언제든 수정할 수 있습니다."))
                            .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
                        SetupField(label: "이름", ph: "예: 여수 Sunshine", text: $name)
                        if err { Text(I18n.t("배 이름을 입력해 주세요.")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0xE4756A, Store.shared.theme)) }
                        TypePick(type: type, enabled: true) { type = $0 }
                        SetupField(label: "홈포트", ph: "예: 여수 원형마리나", text: $port)
                        SeaMap(st: map, pickMode: true).frame(height: geo.size.height * 0.40)
                        Text(I18n.t(hint)).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
                        SetupField(label: "제조사", ph: "예: Beneteau", text: $maker)
                        // 옛 .mrrow — [모델 칸][연식 칸 86px] 이 한 줄
                        MrRowV(label: I18n.t("모델"), look: Store.shared.theme) {
                            HStack(spacing: 8) {
                                MrText(ph: "예: First 45f5", text: $model)
                                YearPick(year: year, enabled: true) { year = $0 }.frame(width: 110)
                            }
                        } under: { EmptyView() }
                        Text(I18n.t("제조사·모델·연식은 나중에 도움을 요청할 때 상대방이 배를 파악하는 데 쓰입니다. 지금 모르시면 나중에 입력하셔도 됩니다."))
                            .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
                        Text(I18n.t("배를 둘러보기에 공개합니다 · 공개 설정에서 언제든 끌 수 있습니다")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
                        HStack {
                            Spacer()
                            Button {
                                let n = name.trimmingCharacters(in: .whitespaces)
                                if n.isEmpty { err = true; return }
                                let p = map.pick
                                Store.shared.createBoat(name: n, type: type, port: port.trimmingCharacters(in: .whitespaces), lat: p?.lat, lon: p?.lon,
                                                        maker: maker.trimmingCharacters(in: .whitespaces), model: model.trimmingCharacters(in: .whitespaces), year: year)
                                onDone()
                            } label: { Text(I18n.t("저장")) }      // 옛 .mrbtn.ok
                            .buttonStyle(.ok)
                        }
                        Spacer(minLength: 40)
                    }.padding(.horizontal, 20)
                }
            }
            .navigationTitle(I18n.t("배 등록"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onDone) } }
            .onChange(of: name) { _ in err = false }
            .onAppear {
                if started { return }
                started = true
                gate.fix(true, 300000) { ll in
                    if let ll { map.pickAt(LL(lat: fix5(ll.lat), lon: fix5(ll.lon)), 14); hint = "현재 위치를 홈포트로 지정했습니다. 다른 곳이면 지도를 눌러 옮겨 주세요." }
                    else { hint = "위치를 가져오지 못했습니다. 지도를 눌러 홈포트 위치를 지정해 주세요." }
                }
            }
        }
    }
}

// 배 등록 글 칸 — 이름표 + 16px 글
private struct SetupField: View {
    let label: String, ph: String
    @Binding var text: String
    var body: some View {
        // 옛 openBoatSetup .mrrow — 왼쪽 .mrlbl · 오른쪽 칸 (#mrPanel.full 줄 모양 = MrRowV)
        MrRowV(label: I18n.t(label), look: Store.shared.theme) {
            MrText(ph: ph, text: $text)
        } under: { EmptyView() }
    }
}

// ★ 내 배 갈래 안의 작은 갈래 — 옛 앱 그대로: 정비(정비수첩·수리·연료) · 장비(장비 목록·정기점검·리뷰) · 문서(문서·연락처)
struct Chips: View {
    let list: [(String, String)]; let sel: String; var tags: [String: DueTag] = [:]
    var padH: CGFloat = 20; var padT: CGFloat = 12; var padB: CGFloat = 4     // 휴지통 .trchips 처럼 자리만 다른 것
    let onSel: (String) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(list, id: \.0) { k, l in
                    Button { onSel(k) } label: { HStack(spacing: 5) { Text(I18n.t(l)); if let g = tags[k] { DueBadge(g: g) } } }
                        .buttonStyle(OldTab(on: k == sel, look: Store.shared.theme))
                }
            }.padding(.horizontal, padH).padding(.top, padT).padding(.bottom, padB)
        }
    }
}

// 옛 .seg — 막대(안쪽 2 · 모서리 9 · 바탕 rgba(255,255,255,.06) · 테두리 var(--bd)) 안 같은 폭 칸(13px 600 var(--tm) · 높이 38 · 모서리 7),
//   고른 칸은 바탕 var(--acs) · 글 var(--th), 고르지 않은 칸 사이에만 가는 금
struct OldSeg: View {
    let opts: [(String, String)]; let sel: String; let onSel: (String) -> Void
    @ObservedObject private var st = Store.shared
    var body: some View {
        let look = st.theme
        let bd = OldColor.of(0x1B2E3E, look)
        HStack(spacing: 0) {
            ForEach(Array(opts.enumerated()), id: \.offset) { i, p in
                let on = p.0 == sel
                if i > 0 && !on && opts[i - 1].0 != sel { Rectangle().fill(bd).frame(width: 1, height: 16) }
                Button { onSel(p.0) } label: {
                    Text(I18n.t(p.1)).font(.bt(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(OldColor.of(on ? 0xF1F7FC : 0x8AA0B4, look))
                        .frame(maxWidth: .infinity, minHeight: 38).padding(.horizontal, 4)
                        .background(RoundedRectangle(cornerRadius: 7).fill(on ? OldColor.of(0x16344C, look) : Color.clear))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 9).fill(OldColor.of(0xFFFFFF, 0.06, look)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(bd, lineWidth: 1))
    }
}

// 옛 마지막 규칙 .tab — 테두리 없음 · 13px 450 · 안쪽 9×15 · 모서리 11 · 높이 40↑ · 바탕 rgba(9,24,39,.62) · 안쪽 흰 1px(.10) · 글 var(--tx)
//   .tab.on — 바탕 rgba(22,58,86,.82) · 글 #CFE6F7 · 550 · 안쪽 선 rgba(156,198,232,.45)
struct OldTab: ButtonStyle {
    let on: Bool; let look: String      // 테마는 부르는 쪽(메인 스레드)에서 넘긴다
    var size: CGFloat = 13; var fg = 0xD6E2EC
    // onBg · onFg — 옛 #lkEditTab.on(#2a5a8a · #dff2ff) · .lkt.lock.on(#3a2a14 · #f0c98a) 처럼 .tab.on 바탕만 바꾸는 것
    var onBg = 0x163A56; var onA = 0.82; var onFg = 0xCFE6F7
    var offA = 0.45                                // 못 누를 때 흐리게 (옛 .lkt:disabled 는 .35, 안드로이드 OldFilter 와 같다)
    var padH: CGFloat = 15; var padV: CGFloat = 9  // 옛 .lkt.st 처럼 .tab 안쪽만 바꾸는 것 (5 10)
    @Environment(\.font) private var envFont      // 밖에서 .font 를 주면 그것을 따른다
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label
            .font(envFont ?? .bt(size: size, weight: on ? .semibold : .regular)).lineLimit(1)
            .foregroundStyle(OldColor.of(on ? onFg : fg, look))
            .padding(.horizontal, padH).padding(.vertical, padV).frame(minHeight: 40)
            .background(RoundedRectangle(cornerRadius: 11).fill(on ? OldColor.of(onBg, onA, look) : OldColor.of(0x091827, 0.62, look)))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(on ? OldColor.of(0x9CC6E8, 0.45, look) : OldColor.of(0xFFFFFF, 0.10, look), lineWidth: 1))
            .opacity(c.isPressed ? 0.7 : 1).opacity(enabled ? 1 : offA)
    }
}

struct BoatSubView: View {
    let sub: String
    @Binding var inner: [String: String]
    nonisolated static let INNER: [String: [(String, String)]] = [
        "maint": [("mlog","정비수첩"),("repair","수리"),("fuel","연료")],
        "gear": [("gear","장비 목록"),("maint","정기점검"),("review","리뷰")],
        "docs": [("docs","문서"),("papers","이력"),("contact","연락처")],
    ]
    var body: some View {
        let opts = BoatSubView.INNER[sub]
        let cur = inner[sub] ?? opts?.first?.0 ?? sub
        VStack(spacing: 0) {
            if let opts { BoatChips(list: opts, sel: cur) { inner[sub] = $0 } }
            switch cur {
            case "mlog": MlogRecScreen()        // 옛 renderMLog — 찾기 칸
            case "repair": RepairRecScreen()       // 옛 renderRepairList — 찾기 · 완료된 수리 접기
            case "fuel": FuelView()
            case "gear": GearRecScreen()        // 옛 renderGear — 찾기 · 계통 묶음(접기)
            case "maint": MaintRecScreen()       // 옛 renderMaintList — 전체 · 기한 초과 · 임박 · 계통 묶음 · 찾기
            case "review": ReviewRecScreen()       // 옛 renderReviews — 찾아 들어오는 문
            case "voyage": VoyRecScreen()
            case "docs": RecScreen(k: Kinds.vdoc)
            case "papers": PapersView()
            case "contact": RecScreen(k: Kinds.contact)
            default: EmptyView()
            }
        }
    }
}

// ★ 옛 앱 #drawer (2974) · openDrawer · paintVer · paintAdminMenu · 계정 이름(acctBtn).
//   #drawerOv 바탕 #000a, 서랍 오른쪽 min(290px, 82vw), .dhead 15px 800 · ✕, .ditem 14.5px 650 · 13/20, .ddiv 1px 8 위아래, .dver 11.5px.
//   옛 앱의 「홈 화면에 추가」 · 「앱 업데이트」 는 앱(isNative)에서는 감춘다 — 그래서 여기도 없다.
struct DrawerView: View {
    let boatName: String?
    let onClose: () -> Void
    let onPick: (String) -> Void
    @ObservedObject private var nw = News.shared
    private func item(_ label: String, _ k: String) -> some View {
        Button { onPick(k) } label: {
            Text(label).font(.bt(size: 14.5, weight: .semibold)).foregroundStyle(Sem.cur.text)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 13).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .trailing) {
                Color.black.opacity(0.67).ignoresSafeArea().onTapGesture { onClose() }
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        // .dhead — 배 이름(옛 updateHeader 가 서랍 머리에도 적는다), 배가 없으면 「뱃일」
                        HStack {
                            Text(boatName ?? I18n.t("뱃일")).font(.bt(size: 15, weight: .heavy)).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme)).lineLimit(1)   // .dhead var(--th)
                            Spacer()
                            Button { onClose() } label: { Text("✕").font(.bt(size: 14)).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme)).padding(.horizontal, 8).padding(.vertical, 4) }
                                .buttonStyle(.plain)
                        }.padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 14)
                        Rectangle().fill(OldColor.of(0x1F2226, Store.shared.theme)).frame(height: 1).padding(.bottom, 6)   // .dhead 아랫줄 #1F2226 · 아래 6
                        // 옛 acctBtn — 로그인했으면 앱 안 이름(없으면 「계정」), 메일 주소는 띄우지 않는다
                        if let u = Login.user {
                            let nm = MyName.set().isEmpty ? (u.displayName ?? "").trimmingCharacters(in: .whitespaces) : MyName.set()
                            item(nm.isEmpty ? I18n.t("계정") : nm, "acct")
                        } else { item(I18n.t("로그인"), "acct") }
                        item(I18n.t("계류장"), "berth")
                        item(I18n.t("내 승선 이력"), "crew")
                        // 옛 paintSupDot — 「운영자 (n)」
                        if nw.admin != nil && nw.isAdmin(nil) && !nw.amSeriesOnly() { item(I18n.t("운영자") + (nw.supNew > 0 ? " (\(nw.supNew))" : ""), "admin") }
                        Rectangle().fill(OldColor.of(0x1F2226, Store.shared.theme)).frame(height: 1).padding(.vertical, 8)   // .ddiv 1px #1F2226 · 위아래 8
                        item(I18n.t("설정"), "")
                        item(I18n.t("고객센터 · 건의하기"), "support")
                        Rectangle().fill(OldColor.of(0x1F2226, Store.shared.theme)).frame(height: 1).padding(.vertical, 8)   // .ddiv 1px #1F2226 · 위아래 8
                        // .dver — 옛 paintVer: t('뱃일') + ' ' + APP_VER
                        Text(I18n.t("뱃일") + " " + ((Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""))
                            .font(.bt(size: 11.5)).lineSpacing(3).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme)).padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 14)   // 옛 .dver · 마지막 규칙 #8AA0B4
                    }.padding(.vertical, 14)
                }
                .frame(width: min(290, g.size.width * 0.82))
                .frame(maxHeight: .infinity)
                // 옛 마지막 #drawer{background:#071522; border-left:1px solid var(--bd)}
                .background(OldColor.of(0x071522, Store.shared.theme).ignoresSafeArea())
                .overlay(alignment: .leading) { Rectangle().fill(OldColor.of(0x1B2E3E, Store.shared.theme)).frame(width: 1).ignoresSafeArea() }
            }
        }
    }
}

// 옛 docDueTag · mntDueTag — 기한이 지났거나 다가온 것이 있으면 갈래 이름 옆에 수를 붙인다
//   (안 그러면 연락처를 보고 있는 동안 만료된 선박검사증이 안 보인다). 지난 것이 있으면 그 수(빨강), 없으면 임박 수(노랑)
struct DueTag { let n: Int; let late: Bool }

private struct DueBadge: View {
    let g: DueTag
    var body: some View {
        Text(String(g.n)).font(.bt(size: 10.5, weight: .heavy)).padding(.horizontal, 5)
            .foregroundStyle(g.late ? Color.white : Color(red: 0x1B / 255.0, green: 0x1B / 255.0, blue: 0x1B / 255.0))
            .background(Capsule().fill(g.late ? Color(red: 0xF0 / 255.0, green: 0x5B / 255.0, blue: 0x52 / 255.0) : Color(red: 0xE8 / 255.0, green: 0xB3 / 255.0, blue: 0x3C / 255.0)))
    }
}

private struct BoatChips: View {
    let list: [(String, String)]; let sel: String; let onSel: (String) -> Void
    @ObservedObject private var st = Store.shared
    @ObservedObject private var hub = VRHub.shared
    @StateObject private var docsL = RecList()
    @StateObject private var maintL = RecList()
    var body: some View {
        Chips(list: list, sel: sel, tags: tags(), onSel: onSel)
            .onAppear { watch() }
            .onChange(of: st.cur) { _ in watch() }
    }
    private func watch() { docsL.watch(st.cur, "vdocs"); maintL.watch(st.cur, "maint") }
    private func tag(_ late: Int, _ soon: Int) -> DueTag? { late > 0 ? DueTag(n: late, late: true) : soon > 0 ? DueTag(n: soon, late: false) : nil }
    private func tags() -> [String: DueTag] {
        var out: [String: DueTag] = [:]
        let dk = docsL.rows.compactMap { Logic.vdocDue($0)?.k }
        out["docs"] = tag(dk.filter { $0 == "late" }.count, dk.filter { $0 == "soon" }.count)
        var late = 0, soon = 0
        for m in maintL.rows where (m.s("typ") ?? "").isEmpty {
            guard let d = Logic.mStatus(m, hub.vr).days else { continue }
            if d < 0 { late += 1 } else if d <= Logic.soonDays(m) { soon += 1 }
        }
        out["maint"] = tag(late, soon)
        return out
    }
}


// 옛 무리 이름 .ghead — 마지막 규칙 margin-top 32px · padding-bottom 9px · b{10.5px; 600; #8FA6BA; .15em} · .gcnt{10.5px; #8AA0B4} · 아래 선
struct OldGHead: View {
    let name: String
    var n: Int? = nil
    @ObservedObject private var st = Store.shared
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(name).font(.bt(size: 10.5, weight: .semibold)).kerning(0.15 * 10.5).foregroundStyle(OldColor.of(0x8FA6BA, st.theme))
                Spacer()
                if let n { Text(String(n)).font(.bt(size: 10.5)).foregroundStyle(OldColor.of(0x8AA0B4, st.theme)) }
            }.padding(.horizontal, 2).padding(.bottom, 9)
            Rectangle().fill(OldColor.of(0xFFFFFF, 0.055, st.theme)).frame(height: 1)
        }.padding(.top, 32).padding(.bottom, 2)
    }
}

// ══ 옛 ACT_LIST · actHead · actOpen — 머리줄 할 일 (안드로이드 ActHead · ActBox 와 같다).
//   하나면 그대로 .tab 단추, 여럿이면 [⋯] 하나로 모아 아래에서 올라오는 칸(.actbox). 손가락으로 누르는 칸은 크게.
struct HeadAct {
    let name: String
    var warn = false
    let run: () -> Void
}
struct ActHead: View {
    let acts: [HeadAct]
    @State private var open = false
    @State private var pending: Int?          // 고른 할 일 — 칸이 다 내려간 뒤에 한다 (내려가는 동안 다른 창을 띄우면 안 뜬다)
    var body: some View {
        if acts.count == 1 {
            Button(I18n.t(acts[0].name)) { acts[0].run() }.buttonStyle(OldTab(on: false, look: Store.shared.theme))
        } else if !acts.isEmpty {
            Button { open = true } label: { Text(verbatim: "⋯") }.buttonStyle(OldTab(on: false, look: Store.shared.theme))
                .sheet(isPresented: $open, onDismiss: { if let i = pending, i < acts.count { acts[i].run() }; pending = nil }) {
                    ActBoxView(acts: acts, close: { open = false }, pick: { i in pending = i; open = false })
                }
        }
    }
}
/// 옛 .actbox — 바탕 var(--sf) · 손잡이 38×4 · 단추(.actlist button) 52↑ · 15.5px 700 · 모서리 12 · 바탕 var(--sf2) · 테두리 var(--bd) · 글 var(--th),
/// .warn #E08A8A / #5A3030 · 맨 끝 [닫기](.actcancel 50↑ · 바탕 없음 · #C4C8CD)
struct ActBoxView: View {
    let acts: [HeadAct]
    let close: () -> Void
    let pick: (Int) -> Void                   // 부르는 쪽이 칸을 닫고, 다 내려간 뒤(onDismiss)에 그 할 일을 한다
    var body: some View {
        let look = Store.shared.theme
        VStack(spacing: 0) {
            Capsule().fill(OldColor.of(0x1B2E3E, look)).frame(width: 38, height: 4).padding(.top, 4).padding(.bottom, 12)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(acts.indices, id: \.self) { i in
                        let a = acts[i]
                        Button { pick(i) } label: {
                            Text(I18n.t(a.name)).font(.bt(size: 15.5, weight: .bold)).foregroundStyle(OldColor.of(a.warn ? 0xE08A8A : 0xF1F7FC, look))
                                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).padding(.horizontal, 16)
                                .background(RoundedRectangle(cornerRadius: 12).fill(OldColor.of(0x132633, look)))
                                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(OldColor.of(a.warn ? 0x5A3030 : 0x1B2E3E, look), lineWidth: 1))
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
            Button(action: close) {
                Text(I18n.t("닫기")).font(.bt(size: 15, weight: .bold)).foregroundStyle(OldColor.of(0xC4C8CD, look))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(OldColor.of(0x1B2E3E, look), lineWidth: 1))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.top, 10)
        }
        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 14)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(OldColor.of(0x0E1D2B, look).ignoresSafeArea())
        .presentationDetents([.height(CGFloat(acts.count) * 60 + 120), .large])
        .presentationDragIndicator(.hidden)
    }
}

/// 옛 openForm .formFoot — 위 선 #1e3a5a · 안쪽 12 16 · 사이 9 (안드로이드 FormFoot 와 같다).
/// .fbtn(나눠 가짐 · 모서리 9 · 안쪽 13 · 15px 700 · 바탕 #14304a · 테두리 #2a5a8a · 글 #9ed0f5), .fbtn.go(테두리 #4ad9ff · 글 #cfefff),
/// .fbtn.del(제 너비 · 바탕 없음 · 테두리 #7A3A30 · 글 #FF9A8A 600) — [삭제] [취소] [확인] 차례
struct FormFoot: View {
    let okText: String
    let onOk: () -> Void
    let onCancel: () -> Void
    var enabled = true
    var delText: String? = nil
    var onDel: (() -> Void)? = nil
    var body: some View {
        let look = Store.shared.theme
        VStack(spacing: 0) {
            Rectangle().fill(OldColor.of(0x1E3A5A, look)).frame(height: 1)
            HStack(spacing: 9) {
                if let delText, let onDel { fb(delText, nil, 0x7A3A30, 0xFF9A8A, .semibold, grow: false, on: true, onDel) }
                fb("취소", 0x14304A, 0x2A5A8A, 0x9ED0F5, .bold, grow: true, on: true, onCancel)
                fb(okText, 0x14304A, 0x4AD9FF, 0xCFEFFF, .bold, grow: true, on: enabled, onOk)
            }.padding(.horizontal, 36).padding(.vertical, 12)   // 옛 .formBox 안 20 + .formFoot 안 16
        }.background(Sem.cur.bg)
    }
    private func fb(_ label: String, _ bg: Int?, _ bd: Int, _ fg: Int, _ w: Font.Weight, grow: Bool, on: Bool, _ f: @escaping () -> Void) -> some View {
        let look = Store.shared.theme
        return Button(action: f) {
            Text(I18n.t(label)).font(.bt(size: 15, weight: w)).foregroundStyle(OldColor.of(fg, look)).lineLimit(1)
                .padding(13).frame(maxWidth: grow ? .infinity : nil)
                .background(RoundedRectangle(cornerRadius: 9).fill(bg.map { OldColor.of($0, look) } ?? Color.clear))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(OldColor.of(bd, look), lineWidth: 1))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!on).opacity(on ? 1 : 0.45)
    }
}

// 옛 openForm 의 pick 칸 (.fpick · .fopt) — 고를 것이 6개 미만이거나 칸이 하나뿐인 창은 단추를 다 보여 준다.
//   .fpick{column;gap:7px}  .fopt{bg #0c1e30;border #24486c;radius 9;padding 11×13;min-height 40}
//   .fopt b{#dfe8f2 14.5px 700}  .fopt span{#8a97a8 12px}  .fopt.on{border #4ad9ff;bg #12314a} .fopt.on b{#cfefff}
//   opts 는 (값, 이름, 설명) — 이름 · 설명은 이미 옮긴 글로 넘긴다.
// 옛 #formSub — 창 제목 밑 설명 줄 (#8a97a8 12.5px, 아래 6px)
struct FormSub: View {
    let text: String
    var body: some View {
        Text(I18n.t(text)).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 6)
    }
}
// 옛 .frow label — 칸 이름은 칸 위에 (#8ab4d8 12.5px)
struct FLabel: View {
    let text: String
    var body: some View { Text(I18n.t(text)).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x8AB4D8, Store.shared.theme)) }
}
// ★ 옛 openForm 의 글 칸 (.frow input · textarea) — 칸 이름 위(아래 5px) · 바탕 #0c1e30 · 테두리 #24486c(누르면 #4ad9ff, 틀리면 .frow.bad 빨강) ·
//   모서리 8 · 글자 #dfe8f2 16px · 안쪽 11×12 · 칸 사이 13px. 틀린 말(.ferr)은 칸 밑 12.5px 빨강. 테마와 상관없이 이 색이다
struct FField: View {
    let label: String
    @Binding var v: String
    var ph = ""; var multi = false; var rows = 3; var err = ""; var num = false; var max = 0
    var url = false          // 링크 칸 — 주소 자판 · 첫 글자 대문자 안 함
    var chips: [String] = [] // 옛 .fchips — 칸 밑 고를 거리(구역 등). 누르면 그 말이 칸에 들어간다 (formChip)
    var onImages: (([Data]) -> Void)? = nil   // 옛 onFormPaste — 붙여넣은 사진은 사진 줄로 (여러 줄 칸만)
    @FocusState private var on: Bool
    @State private var on2 = false      // 붙여넣기 칸(UITextView)은 FocusState 를 못 써서 따로
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if !label.isEmpty { FLabel(text: label) }
            ZStack(alignment: .topLeading) {
                // 자리 글은 브라우저 기본(darkGray)
                if v.isEmpty && !ph.isEmpty { Text(I18n.t(ph)).font(.bt(size: 16)).foregroundStyle(OldColor.of(0xA9A9A9, Store.shared.theme)).allowsHitTesting(false) }
                if multi, let onImages {
                    PasteTextArea(text: $v, rows: rows, onImages: onImages, on: { on2 = $0 })
                } else if multi {
                    TextField("", text: $v, axis: .vertical).lineLimit(rows...Swift.max(rows, 12))
                        .font(.bt(size: 16)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme)).tint(OldColor.of(0xDFE8F2, Store.shared.theme)).focused($on)
                } else {
                    TextField("", text: $v).keyboardType(num ? .decimalPad : (url ? .URL : .default))
                        .textInputAutocapitalization(url ? .never : .sentences).autocorrectionDisabled(url)
                        .font(.bt(size: 16)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme)).tint(OldColor.of(0xDFE8F2, Store.shared.theme)).focused($on)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 8).fill(OldColor.of(0x0C1E30, Store.shared.theme)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(OldColor.of(!err.isEmpty ? 0xE4756A : ((on || on2) ? 0x4AD9FF : 0x24486C), Store.shared.theme), lineWidth: 1))
            .onChange(of: v) { x in if max > 0 && x.count > max { v = String(x.prefix(max)) } }
            if !chips.isEmpty {
                FlowWrap(sp: 6) {
                    ForEach(chips, id: \.self) { c in
                        Button { v = c } label: {
                            Text(I18n.t(c)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x9ED0F5, Store.shared.theme))
                                .padding(.horizontal, 11).padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 14).fill(OldColor.of(0x12283E, Store.shared.theme)))
                                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(OldColor.of(0x24486C, Store.shared.theme), lineWidth: 1))
                        }.buttonStyle(.plain)
                    }
                }.padding(.top, 2)
            }
            if !err.isEmpty { Text(err).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0xE4756A, Store.shared.theme)) }
        }
        .padding(.bottom, 13)
    }
}

// ★ 옛 onFormPaste — 여러 줄 칸에 글과 사진을 같이 붙여넣으면 글은 칸에, 사진은 아래 사진 줄로.
//   SwiftUI TextField 는 붙여넣기를 못 가로채서 UITextView 로 둔다. 생김새는 FField 와 같다 (16 · #dfe8f2 · 바탕 없음).
final class PasteTV: UITextView {
    var onImages: (([Data]) -> Void)?
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(paste(_:)) && UIPasteboard.general.hasImages { return true }
        return super.canPerformAction(action, withSender: sender)
    }
    override func paste(_ sender: Any?) {
        let pb = UIPasteboard.general
        if pb.hasImages, let imgs = pb.images, !imgs.isEmpty {
            if pb.hasStrings, let s = pb.string, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { insertText(s) }
            let d = imgs.compactMap { $0.jpegData(compressionQuality: 0.92) }
            if !d.isEmpty { onImages?(d) }
            return
        }
        super.paste(sender)
    }
}
struct PasteTextArea: UIViewRepresentable {
    @Binding var text: String
    let rows: Int
    let onImages: ([Data]) -> Void
    let on: (Bool) -> Void
    @MainActor final class Co: NSObject, UITextViewDelegate {
        var p: PasteTextArea
        init(_ p: PasteTextArea) { self.p = p }
        func textViewDidChange(_ tv: UITextView) { p.text = tv.text }
        func textViewDidBeginEditing(_ tv: UITextView) { p.on(true) }
        func textViewDidEndEditing(_ tv: UITextView) { p.on(false) }
    }
    func makeCoordinator() -> Co { Co(self) }
    func makeUIView(context: Context) -> PasteTV {
        let tv = PasteTV()
        tv.delegate = context.coordinator
        tv.backgroundColor = .clear
        tv.font = UIFont.systemFont(ofSize: 16)
        tv.textColor = UIColor(OldColor.of(0xDFE8F2, Store.shared.theme))
        tv.tintColor = tv.textColor
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        tv.isScrollEnabled = false
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tv.text = text
        tv.onImages = onImages
        return tv
    }
    func updateUIView(_ tv: PasteTV, context: Context) {
        context.coordinator.p = self
        tv.onImages = onImages
        if tv.text != text { tv.text = text }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView tv: PasteTV, context: Context) -> CGSize? {
        let w = proposal.width ?? 300
        let h = tv.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height
        return CGSize(width: w, height: max(h, CGFloat(rows) * 24))
    }
}

// 옛 photos 칸 밑 .fhint (12px · --tm · 위 7) — 「[사진1]」 은 굵게
struct FHint: View {
    var body: some View {
        let c = OldColor.of(0x8AA0B4, Store.shared.theme)
        let parts = I18n.tsub("본문의 {mark} 표시 위치에 해당 번호의 사진이 들어갑니다. 표시는 옮기거나 삭제해도 됩니다.", ["mark": "\u{0}"]).components(separatedBy: "\u{0}")
        VStack(alignment: .leading, spacing: 0) {
            Text(I18n.t("글과 사진을 함께 복사해 본문 칸에 붙여넣으면 사진도 함께 들어갑니다.")).font(.bt(size: 12)).foregroundStyle(c)
            (Text(parts.first ?? "") + (parts.count > 1 ? Text(verbatim: "[사진1]").bold() + Text(parts[1]) : Text(verbatim: "")))
                .font(.bt(size: 12)).foregroundStyle(c)
        }.padding(.top, 7)
    }
}

// 옛 #mrPanel.full input — 바탕·테두리 없음 · var(--th) · 자리글 #7C93A8 (글자는 16 — 사장님 규칙). MrRowV 줄 안에 둔다
struct MrText: View {
    let ph: String
    @Binding var text: String
    var kb: UIKeyboardType = .default
    var disabled = false
    var body: some View {
        let lk = Store.shared.theme
        TextField("", text: $text, prompt: Text(I18n.t(ph)).foregroundColor(OldColor.of(0x7C93A8, lk)))
            .font(.bt(size: 16)).foregroundStyle(OldColor.of(0xF1F7FC, lk)).keyboardType(kb).disabled(disabled).frame(minHeight: 44)
    }
}

// 옛 .secl — 설정 · 처음 고르기 묶음 이름 (11.5px 800 · 자간 .1em · 마지막 규칙 #A8BCCC). 대문자로 바꾸지 않는다
struct Secl: View {
    let text: String
    var body: some View {
        Text(verbatim: text).font(.bt(size: 11.5, weight: .heavy)).tracking(1.15)
            .foregroundStyle(OldColor.of(0xA8BCCC, Store.shared.theme)).textCase(nil)
    }
}

// 옛 .notilbl — 설정 첫 화면(openSettings)의 묶음 이름 (12px · #7b8794 · 600). 대문자로 바꾸지 않는다
struct Notilbl: View {
    let text: String
    var body: some View {
        Text(verbatim: text).font(.bt(size: 12, weight: .semibold))
            .foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).textCase(nil)
    }
}

// 옛 openForm 의 날짜 칸 (.frow input[type=date]) — 글 칸과 같은 상자 안에 날짜 고르기
struct FDate: View {
    let label: String
    @Binding var d: Date
    var err = ""
    var body: some View {
        let look = Store.shared.theme
        VStack(alignment: .leading, spacing: 5) {
            if !label.isEmpty { FLabel(text: label) }
            HStack {
                DatePicker("", selection: $d, displayedComponents: .date).labelsHidden().datePickerStyle(.compact)
                    .tint(OldColor.of(0x4AD9FF, look))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 8).fill(OldColor.of(0x0C1E30, look)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(OldColor.of(err.isEmpty ? 0x24486C : 0xE4756A, look), lineWidth: 1))
            if !err.isEmpty { Text(err).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0xE4756A, look)) }
        }
        .padding(.bottom, 13)
    }
}

struct FoptPick: View {
    var label: String = ""
    let opts: [(String, String, String)]
    var cur: String = ""
    // 여러 개 고르기(옛 picks — 「하나 고르기와 생김새를 같게 둔다」)는 isOn 으로 켜진 것을 알린다
    var isOn: ((String) -> Bool)? = nil
    let pick: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if !label.isEmpty { FLabel(text: label) }   // 옛 .frow label
            ForEach(opts, id: \.0) { o in
                let on = isOn?(o.0) ?? (o.0 == cur)
                Button { pick(o.0) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(o.1).font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(on ? 0xCFEFFF : 0xDFE8F2, Store.shared.theme))
                        if !o.2.isEmpty { Text(o.2).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme)) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                    .padding(.horizontal, 13).padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 9).fill(OldColor.of(on ? 0x12314A : 0x0C1E30, Store.shared.theme)))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(OldColor.of(on ? 0x4AD9FF : 0x24486C, Store.shared.theme), lineWidth: 1))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }
}

// 옛 openForm 의 작은 창 — 제목 · sub · 칸들 · 맨 아래 [취소] [okText] (.formFoot). 알림창(.alert) 대신 쓴다.
struct OForm<Content: View>: View {
    let title: String
    var sub: String = ""
    let okText: String
    let onOk: () -> Void
    let onCancel: () -> Void
    @ViewBuilder var content: () -> Content
    var body: some View {
        NavigationStack {
            // 옛 #formBody — #formSub · .frow
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !sub.isEmpty { FormSub(text: sub) }
                    content()
                }.padding(.horizontal, 36).padding(.vertical, 12)   // 옛 .formBox 안 20 + #formBody 안 16
            }
            .navigationTitle(I18n.t(title)).navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: okText, onOk: onOk, onCancel: onCancel) }
        }
        .modifier(LookRoot(theme: Store.shared.theme, size: Store.shared.size))
    }
}

// 옛 openForm({ fields: [하나뿐인 pick] }) — 장비 · 계통 고르기처럼 칸이 하나뿐인 창. 접지 않고 .fopt 를 다 보이고, 맨 아래 [취소] [okText]
struct PickPane: View {
    let title: String
    var label: String = ""
    let opts: [GOpt]
    let cur: String
    var okText: String = "선택"
    var sub: String = ""
    let done: (String?) -> Void
    @State private var v: String? = nil
    var body: some View {
        NavigationStack {
            ScrollView {
                if !sub.isEmpty { FormSub(text: sub).padding(.horizontal, 36).padding(.top, 12) }   // 옛 .formBox 20 + #formSub 16
                FoptPick(label: label, opts: opts.map { ($0.v, $0.tr ? I18n.t($0.name) : $0.name, $0.sub.isEmpty ? "" : I18n.t($0.sub)) }, cur: v ?? cur) { v = $0 }
                    .padding(.horizontal, 36).padding(.vertical, 16)   // 옛 .formBox 안 20 + #formBody 안 16
            }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: okText, onOk: { done(v ?? cur) }, onCancel: { done(nil) }) }
        }
        .modifier(LookRoot(theme: Store.shared.theme, size: Store.shared.size))
    }
}

// 옛 openForm 의 pick 칸 (5.63) — 칸이 여럿인 창에서 고를 것이 6개 이상이면 접어 둔다(누르면 목록), 아니면 .fopt 를 다 보인다
struct FormPick: View {
    let label: String
    let opts: [GOpt]
    let cur: String
    let pick: (String) -> Void
    var body: some View {
        if opts.count >= 6 { PickField(label: label, opts: opts, cur: cur, onPick: pick) }
        else { FoptPick(label: label, opts: opts.map { ($0.v, $0.tr ? I18n.t($0.name) : $0.name, $0.sub.isEmpty ? "" : I18n.t($0.sub)) }, cur: cur, pick: pick) }
    }
}

// 옛 openForm({ fields: [글 칸 하나] }) 를 기다리는 꼴로 — Say.askText(작은 알림창) 대신 화면 전체 쓰기 창(AskSheet form)
//   쓰는 곳: @State var ask: FormAsk? · .formAsk($ask) · let v = await FormAsk.run($ask, …)
@MainActor final class FormAskDone { var done: ((String?) -> Void)?; func fire(_ v: String?) { let d = done; done = nil; d?(v) } }
struct FormAsk: Identifiable {
    let id = UUID()
    let title: String; var sub = ""; var label = ""; var ph = ""; var ok = "확인"
    let box: FormAskDone
    @MainActor static func run(_ b: Binding<FormAsk?>, title: String, sub: String = "", label: String = "", ph: String = "", ok: String = "확인") async -> String? {
        await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
            let box = FormAskDone()
            box.done = { v in c.resume(returning: v) }
            b.wrappedValue = FormAsk(title: title, sub: sub, label: label, ph: ph, ok: ok, box: box)
        }
    }
}
extension View {
    func formAsk(_ b: Binding<FormAsk?>) -> some View {
        let cur = b.wrappedValue
        return self.sheet(item: b, onDismiss: { cur?.box.fire(nil) }) { a in
            AskSheet(title: a.title, initial: "", sub: a.sub, label: a.label, ph: a.ph, ok: a.ok, form: true) { v in
                b.wrappedValue = nil
                a.box.fire(v)
            }
        }
    }
}
