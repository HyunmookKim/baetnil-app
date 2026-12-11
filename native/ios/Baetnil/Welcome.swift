import SwiftUI

// ★ 첫 화면 — 옛 앱 openWelcome 과 같은 글·같은 차례 (사장님 2026-10-02 「앱을 처음 켜면 로그인 화면부터」).
struct WelcomeView: View {
    var onDone: () -> Void
    @State private var err: String?
    @State private var email = false
    @State private var em = ""
    @State private var pw = ""

    private func go(_ f: @escaping @MainActor () async throws -> Void) {
        Task { @MainActor in
            err = nil
            do { try await f(); onDone() } catch { err = error.localizedDescription }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(I18n.t("뱃일")).font(.largeTitle.bold())
                Text(I18n.t("배 한 척의 물품·정비·항해를 기록하고, 배 타는 사람들과 나누는 앱입니다."))
                Text(I18n.t("먼저 로그인해 주세요.")).bold()
                Text(I18n.t("로그인하면 사용하던 배와 기록을 그대로 불러오고, 휴대폰과 컴퓨터에서 같은 내용을 볼 수 있습니다."))
                Button(I18n.t("Google로 계속하기")) { go { try await Login.google() } }.buttonStyle(.borderedProminent).frame(maxWidth: .infinity)
                Button(I18n.t("Apple로 계속하기")) { go { try await Login.apple() } }.buttonStyle(.borderedProminent).frame(maxWidth: .infinity)
                Text(I18n.t("이용약관") + " · " + I18n.t("개인정보처리방침") + I18n.t("· 만 14세 미만은 가입할 수 없습니다.")).font(.footnote)
                Text(I18n.t("또는")).font(.footnote)
                Button(I18n.t("이메일로 시작하기")) { email.toggle() }.buttonStyle(.bordered).frame(maxWidth: .infinity)
                if email {
                    TextField(I18n.t("이메일"), text: $em).textInputAutocapitalization(.never).keyboardType(.emailAddress).textFieldStyle(.roundedBorder)
                    SecureField(I18n.t("비밀번호"), text: $pw).textFieldStyle(.roundedBorder)
                    HStack {
                        Button(I18n.t("로그인")) { go { try await Login.emailIn(em.trimmingCharacters(in: .whitespaces), pw) } }.buttonStyle(.borderedProminent)
                        Button(I18n.t("가입")) { go { try await Login.emailUp(em.trimmingCharacters(in: .whitespaces), pw) } }.buttonStyle(.bordered)
                        Button(I18n.t("비밀번호 찾기")) { go { try await Login.reset(em.trimmingCharacters(in: .whitespaces)) } }
                    }
                }
                Text(I18n.t("구글(gmail) 계정이 없어도 됩니다.") + " " + I18n.t("사용 중인 어떤 이메일로도 가입할 수 있습니다."))
                Text(I18n.t("바다에서는 인터넷이 안 될 때가 있습니다. 그럴 때는 로그인 없이 이 기기에서만 사용하다가 나중에 로그인하셔도 됩니다."))
                if let e = err { Text(e).foregroundStyle(.red) }
                Button(I18n.t("나중에 하기"), action: onDone).frame(maxWidth: .infinity)
            }.padding(20)
        }
    }
}
