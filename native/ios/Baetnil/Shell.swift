import SwiftUI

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
    var subs: [(String, String)] {
        switch self {
        case .home: return [("today","오늘"),("cal","달력"),("wx","날씨 · 물때"),("news","뉴스"),("check","체크리스트")]
        case .boat: return [("stow","적재표"),("maint","정비"),("gear","장비"),("voyage","항해일지"),("docs","문서")]
        default: return []
        }
    }
}

struct ShellView: View {
    var onSignOut: () -> Void
    @StateObject private var st = Store.shared
    @State private var main: MainTab = .home
    @State private var sub: [MainTab: String] = [:]
    @State private var setup = false

    var body: some View {
        TabView(selection: $main) {
            ForEach(MainTab.allCases) { m in
                VStack(spacing: 0) {
                    header
                    if !m.subs.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 18) {
                                ForEach(m.subs, id: \.0) { k, label in
                                    let on = (sub[m] ?? m.subs[0].0) == k
                                    Button(I18n.t(label)) { sub[m] = k }.font(.system(size: 17)).foregroundStyle(on ? .primary : .secondary)
                                }
                            }.padding(.horizontal, 16).padding(.vertical, 6)
                        }
                    }
                    content(m).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .tabItem { Label(I18n.t(m.rawValue), systemImage: m.icon) }
                .tag(m)
            }
        }
        .sheet(isPresented: $setup) { BoatSetupView { setup = false } }
    }

    @ViewBuilder private func content(_ m: MainTab) -> some View {
        let s = sub[m] ?? m.subs.first?.0
        if m == .boat && st.boat == nil {
            VStack(alignment: .leading, spacing: 12) {
                Text(I18n.t("이 앱은 배 한 척을 기준으로 기록을 관리합니다."))
                Button(I18n.t("배 등록")) { setup = true }.buttonStyle(.borderedProminent)
            }.padding(24)
        } else if m == .boat && s == "stow" {
            StowView()
        } else {
            Text(I18n.t(m.subs.first { $0.0 == s }?.1 ?? m.rawValue)).font(.title2.bold()).padding(20)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            if let b = st.boat {
                Menu {
                    ForEach(st.boats) { x in Button(x.s("name") ?? "") { st.pick(x.id) } }
                    Divider()
                    Button("+ " + I18n.t("배 등록")) { setup = true }
                } label: { Text((b.s("name") ?? "") + " ▾").foregroundStyle(.primary) }
            } else {
                Button(I18n.t("배 등록하기") + " ▸") { setup = true }.foregroundStyle(.primary)
            }
            Text(st.status.isEmpty ? "" : I18n.t(st.status)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            Spacer()
            Button(I18n.t(st.locked ? "보기 전용" : "편집 중")) { st.setLocked(!st.locked) }.buttonStyle(.bordered)
            Menu {
                ForEach(I18n.langs, id: \.self) { l in
                    Button(["ko": "한국어", "en": "English", "ru": "Русский", "ja": "日本語"][l]!) { I18n.setLang(l) }
                }
                Divider()
                if Login.user != nil { Button(I18n.t("로그아웃")) { Login.out(); onSignOut() } }
                else { Button(I18n.t("로그인")) { onSignOut() } }
            } label: { Image(systemName: "line.3.horizontal").padding(8) }
        }.padding(.horizontal, 12).padding(.vertical, 6)
    }
}

struct BoatSetupView: View {
    var onDone: () -> Void
    @State private var name = ""
    @State private var type = "sail"
    @State private var port = ""
    @State private var err = false
    var body: some View {
        NavigationStack {
            Form {
                Text(I18n.t("이 앱은 배 한 척을 기준으로 기록을 관리합니다.") + "\n" + I18n.t("먼저 배를 등록해 주세요. 입력한 내용은 언제든 수정할 수 있습니다."))
                TextField(I18n.t("예: 여수 Sunshine"), text: $name)
                if err { Text(I18n.t("배 이름을 입력해 주세요.")).foregroundStyle(.red) }
                Picker(I18n.t("종류"), selection: $type) { ForEach(Store.BOAT_TYPES, id: \.0) { k, v in Text(I18n.t(v)).tag(k) } }
                TextField(I18n.t("예: 여수 원형마리나"), text: $port)
                Button(I18n.t("등록")) {
                    let n = name.trimmingCharacters(in: .whitespaces)
                    if n.isEmpty { err = true; return }
                    Store.shared.createBoat(name: n, type: type, port: port.trimmingCharacters(in: .whitespaces)); onDone()
                }
            }
            .navigationTitle(I18n.t("배 등록"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onDone) } }
        }
    }
}
