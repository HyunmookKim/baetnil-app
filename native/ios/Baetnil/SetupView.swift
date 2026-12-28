import SwiftUI

/*
 * ===== 처음 켤 때 — 말 · 나라 고르기 (옛 openSetup · setupPick · setupSave, 5.31: 로그인 화면 → 로그인 또는 나중에 하기 → 여기)
 *   ★ 말을 바꾸면 나라도 그 말의 나라로 미리 옮겨 준다 — 사람이 다시 고를 수 있다.
 *   ★ 나라를 고르면 그 나라의 긴급 연락처와 출항 전 점검표가 새 배에 기본으로 들어간다. 이미 있는 기록은 절대 안 건드린다.
 */
private let SETUP_LANG_NAMES = ["ko": "한국어", "en": "English", "ru": "Русский", "ja": "日本語"]
private let CC_BY_LANG = ["ko": "kr", "ja": "jp", "ru": "ru"]

func setupDone() -> Bool { UserDefaults.standard.string(forKey: "bt_setup") == "done" }

struct SetupView: View {
    let onDone: () -> Void
    @State private var lang = I18n.lang()
    @State private var cc = CC_BY_LANG[I18n.lang()] ?? ""
    private let top = ["kr", "jp", "ru"]
    var body: some View {
        NavigationStack {
            Form {
                Text(I18n.t("환영합니다. 두 가지만 선택해 주세요.")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
                Section {
                    ForEach(["ko", "en", "ru", "ja"], id: \.self) { l in
                        row(SETUP_LANG_NAMES[l] ?? l, l == lang) { I18n.setLang(l); lang = l; cc = CC_BY_LANG[l] ?? "" }
                    }
                } header: { Secl(text: I18n.t("언어 · Language")) }
                Section {
                    ForEach(top, id: \.self) { k in row(Cc.name(k), k == cc) { cc = k } }
                    Picker(I18n.t("다른 국가 또는 지역"), selection: $cc) {
                        Text(I18n.t("선택")).tag(top.contains(cc) || cc.isEmpty ? cc : "")
                        ForEach(others, id: \.0) { k, n in Text(n).tag(k) }
                    }.pickerStyle(.navigationLink)
                    row(I18n.t("선택 안 함"), cc.isEmpty) { cc = "" }
                } header: { Secl(text: I18n.t("어느 나라 바다에서 배를 타시나요?")) }
                Section {
                    Text(I18n.t("선택하신 국가에 맞는 긴급 연락처와 출항 전 점검표가 기본으로 입력됩니다. 나중에 자유롭게 수정할 수 있습니다.") + "\n"
                         + I18n.t("나중에 언어를 바꾸셔도 이 기록들은 그대로 유지됩니다.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4)
                        .foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
                    Button { save() } label: { Text(I18n.t("시작하기")).font(.bt(size: 14, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 46) }
                        .buttonStyle(.ok)      // 옛 .mrbtn.ok
                }
            }
            .scrollContentBackground(.hidden)      // 옛 판 바탕(#071522)이 보이게
            .navigationTitle(I18n.t("뱃일"))
            .id(lang)
        }
    }
    private var others: [(String, String)] { Cc.options(cc).filter { !top.contains($0.0) } }
    private func save() {
        I18n.setLang(lang); Store.shared.setCc(cc)
        UserDefaults.standard.set("done", forKey: "bt_setup")
        onDone()
    }
    private func row(_ name: String, _ on: Bool, _ pick: @escaping () -> Void) -> some View {
        HStack {
            Text(name).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, Store.shared.theme))   // 옛 .mrm (마지막 규칙 #8098AD)
            Spacer()
            // 옛 openSetup — 고른 것은 .minib.grn 「선택됨」, 나머지는 .minib.blu 「선택」
            Button(I18n.t(on ? "선택됨" : "선택"), action: pick).buttonStyle(MiniStyle(blu: !on, grn: on))
        }
    }
}
