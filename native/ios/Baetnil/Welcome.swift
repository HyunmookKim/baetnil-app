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

    @State private var legal: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(I18n.t("뱃일")).font(.largeTitle.bold())
                // 옛 앱 .mrnone — 흐린 글씨 · 줄 사이 넓게
                (Text(I18n.t("배 한 척의 물품·정비·항해를 기록하고, 배 타는 사람들과 나누는 앱입니다.")) + Text("\n\n")
                 + Text(I18n.t("먼저 로그인해 주세요.")).bold().foregroundColor(Sem.cur.text)
                 + Text(I18n.t("로그인하면 사용하던 배와 기록을 그대로 불러오고, 휴대폰과 컴퓨터에서 같은 내용을 볼 수 있습니다.")))
                    .foregroundStyle(Sem.cur.muted).lineSpacing(5)
                // ★ 옛 앱 loginBtns — 아이폰에서는 애플이 먼저 (구글도 애플도 「내 단추가 남의 것보다 덜 눈에 띄면 안 된다」. 크기와 모양은 똑같이)
                LoginBtn(apple: true) { go { try await Login.apple() } }.modifier(MrRow())
                LoginBtn(apple: false) { go { try await Login.google() } }.modifier(MrRow())
                // 이용약관 · 개인정보처리방침 — 누르면 옛 앱 openLegal 화면
                HStack(spacing: 6) {
                    Button(I18n.t("이용약관")) { legal = "terms" }.buttonStyle(MiniStyle(blu: true))
                    Text("·").foregroundStyle(Sem.cur.muted)
                    Button(I18n.t("개인정보처리방침")) { legal = "privacy" }.buttonStyle(MiniStyle(blu: true))
                }
                Text(I18n.t("· 만 14세 미만은 가입할 수 없습니다.")).foregroundStyle(Sem.cur.muted)
                Text(I18n.t("또는")).foregroundStyle(Sem.cur.muted).frame(maxWidth: .infinity)
                Button { email.toggle() } label: { Text(I18n.t("이메일로 시작하기")).frame(maxWidth: .infinity) }.buttonStyle(MiniStyle(big: true)).modifier(MrRow())
                if email {
                    TextField(I18n.t("이메일"), text: $em).textInputAutocapitalization(.never).keyboardType(.emailAddress).textFieldStyle(.roundedBorder)
                    SecureField(I18n.t("비밀번호"), text: $pw).textFieldStyle(.roundedBorder)
                    HStack {
                        Button(I18n.t("로그인")) { go { try await Login.emailIn(em.trimmingCharacters(in: .whitespaces), pw) } }.buttonStyle(.ok)
                        Button(I18n.t("가입")) { go { try await Login.emailUp(em.trimmingCharacters(in: .whitespaces), pw) } }.buttonStyle(.bordered)
                        Button(I18n.t("비밀번호 찾기")) { go { try await Login.reset(em.trimmingCharacters(in: .whitespaces)) } }
                    }
                }
                (Text(I18n.t("구글(gmail) 계정이 없어도 됩니다.")).bold().foregroundColor(Sem.cur.text) + Text(" " + I18n.t("사용 중인 어떤 이메일로도 가입할 수 있습니다.")) + Text("\n\n")
                 + Text(I18n.t("바다에서는 인터넷이 안 될 때가 있습니다. 그럴 때는 로그인 없이 이 기기에서만 사용하다가 나중에 로그인하셔도 됩니다.")))
                    .foregroundStyle(Sem.cur.muted).lineSpacing(5)
                if let e = err { Text(e).foregroundStyle(.red) }
                Button(I18n.t("나중에 하기"), action: onDone).buttonStyle(MiniStyle()).frame(maxWidth: .infinity)
            }.padding(20)
        }
        .sheet(isPresented: Binding(get: { legal != nil }, set: { if !$0 { legal = nil } })) {
            NavigationStack {
                LegalView(legal ?? "terms")
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("닫기")) { legal = nil } } }
            }
        }
    }
}

// ★ 로그인 단추 — 옛 앱 .lgbtn · .lg-g · .lg-a 그대로. 구글 · 애플이 정해 둔 모양에서 벗어나면 안 된다.
//   높이 50 · 모서리 10 · 15pt 굵게 · 왼쪽에 로고 20, 글씨는 가운데. 두 단추의 크기 · 모서리 · 글자 크기를 똑같이 둔다.
//   구글 어두운 테마 #131314 · 글씨 #E3E3E3 · 테두리 #8E918F / 애플 검정 #000 · 흰 글씨
// ★ 2026-12-17 #93 사진 대조 — 옛 로그인 화면은 단추마다 줄 칸에 들어 있다:
//   #mrPanel.full .mrrow{border-radius:14px;padding:13px 15px} 의 마지막 바탕 rgba(9,24,39,.5) 를 btLook 으로
private struct MrRow: ViewModifier {
    func body(content: Content) -> some View {
        let k = UserDefaults.standard.string(forKey: "bt_theme") ?? "sunset"
        let bg = k == "light" ? Color(hex: 0xEBF0F6).opacity(0.5) : k == "black" ? Color(hex: 0x1D1E20).opacity(0.92) : Color(hex: 0x091827).opacity(0.5)
        return content.padding(.horizontal, 15).padding(.vertical, 13).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 14).fill(bg))
    }
}

private struct LoginBtn: View {
    let apple: Bool
    let act: () -> Void
    var body: some View {
        Button(action: act) {
            HStack(spacing: 0) {
                Group {
                    if apple { Image(systemName: "apple.logo").resizable().scaledToFit().foregroundStyle(Color.white) } else { GoogleG() }
                }.frame(width: 20, height: 20)
                Text(I18n.t(apple ? "Apple로 계속하기" : "Google로 계속하기"))
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity).padding(.trailing, 20)
            }
            .padding(.horizontal, 14).frame(height: 50)
            .foregroundStyle(apple ? Color.white : Color(hex: 0xE3E3E3))
            .background(RoundedRectangle(cornerRadius: 10).fill(apple ? Color.black : Color(hex: 0x131314)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(apple ? Color.black : Color(hex: 0x8E918F)))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

// ★ 구글 G — 옛 앱 SVG_G 그대로 (48×48 네 조각). 로고는 앱 안에 그려 넣는다 — 파일로 받으면 인터넷이 없을 때 안 뜬다.
//   크기 · 색 · 비율을 바꾸면 규정 위반이다. 손대지 말 것.
struct GoogleG: View {
    private static let parts: [(Int, String)] = [
        (0xEA4335, "M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"),
        (0x4285F4, "M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"),
        (0xFBBC05, "M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"),
        (0x34A853, "M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"),
    ]
    var body: some View {
        ZStack { ForEach(0..<GoogleG.parts.count, id: \.self) { i in SvgPath(d: GoogleG.parts[i].1, box: 48).fill(Color(hex: GoogleG.parts[i].0)) } }
    }
}

// SVG 경로 글자(d)를 그대로 그린다 — M L H V C S Z (작은 글자는 지금 자리에서 잰 값). box 는 viewBox 한 변.
struct SvgPath: Shape {
    let d: String
    let box: CGFloat
    func path(in r: CGRect) -> Path {
        let k = min(r.width, r.height) / box
        guard let re = try? NSRegularExpression(pattern: "[MmLlHhVvCcSsZz]|[-+]?(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][-+]?\\d+)?") else { return Path() }
        let toks: [String] = re.matches(in: d, range: NSRange(d.startIndex..., in: d)).compactMap { m in Range(m.range, in: d).map { String(d[$0]) } }
        var p = Path()
        var i = 0
        var cmd: Character = "M"
        var cur = CGPoint.zero, start = CGPoint.zero
        var lastC: CGPoint? = nil
        func num() -> CGFloat { let v = i < toks.count ? CGFloat(Double(toks[i]) ?? 0) : 0; i += 1; return v }
        func pt(_ q: CGPoint) -> CGPoint { CGPoint(x: r.minX + q.x * k, y: r.minY + q.y * k) }
        while i < toks.count {
            if let c = toks[i].first, c.isLetter {
                cmd = c; i += 1
                if c == "Z" || c == "z" { p.closeSubpath(); cur = start; lastC = nil; continue }
            }
            let rel = cmd.isLowercase
            let o = rel ? cur : CGPoint.zero
            switch cmd.uppercased() {
            case "M":
                let x = num(), y = num()
                cur = CGPoint(x: o.x + x, y: o.y + y); start = cur; p.move(to: pt(cur)); lastC = nil
                cmd = rel ? "l" : "L"            // M 뒤에 이어진 숫자는 L 이다
            case "L":
                let x = num(), y = num()
                cur = CGPoint(x: o.x + x, y: o.y + y); p.addLine(to: pt(cur)); lastC = nil
            case "H":
                cur.x = (rel ? cur.x : 0) + num(); p.addLine(to: pt(cur)); lastC = nil
            case "V":
                cur.y = (rel ? cur.y : 0) + num(); p.addLine(to: pt(cur)); lastC = nil
            case "C":
                let x1 = num(), y1 = num(), x2 = num(), y2 = num(), x = num(), y = num()
                let c1 = CGPoint(x: o.x + x1, y: o.y + y1), c2 = CGPoint(x: o.x + x2, y: o.y + y2)
                cur = CGPoint(x: o.x + x, y: o.y + y)
                p.addCurve(to: pt(cur), control1: pt(c1), control2: pt(c2)); lastC = c2
            case "S":
                let x2 = num(), y2 = num(), x = num(), y = num()
                let c1 = lastC.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                let c2 = CGPoint(x: o.x + x2, y: o.y + y2)
                cur = CGPoint(x: o.x + x, y: o.y + y)
                p.addCurve(to: pt(cur), control1: pt(c1), control2: pt(c2)); lastC = c2
            default:
                i += 1
            }
        }
        return p
    }
}
