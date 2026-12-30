import SwiftUI
import FirebaseAuth
import AuthenticationServices

// ★ 옛 authMsg 그대로 — 파이어베이스 오류 번호를 옛 앱의 code(invalid-email …) 꼴로 맞춰 본다.
//   알 수 없는 오류는 원인을 알 수 있게 코드를 함께 보여 준다. 문의를 받을 때도 이 코드가 있어야 원인을 찾을 수 있다.
enum AuthMsg {
    static func code(_ e: Error) -> String {
        let n = e as NSError
        if n.domain == ASAuthorizationError.errorDomain && n.code == ASAuthorizationError.Code.canceled.rawValue { return "popup-closed" }
        if n.domain == "com.google.GIDSignIn" && n.code == -5 { return "popup-closed" }     // 구글 창을 닫았다
        guard n.domain == "FIRAuthErrorDomain", let c = AuthErrorCode(rawValue: n.code) else { return "" }
        switch c {
        case .invalidEmail: return "invalid-email"
        case .missingEmail: return "missing-email"
        case .weakPassword: return "weak-password"
        case .emailAlreadyInUse: return "email-already-in-use"
        case .invalidCredential: return "invalid-credential"
        case .wrongPassword: return "wrong-password"
        case .userNotFound: return "user-not-found"
        case .tooManyRequests: return "too-many-requests"
        case .networkError: return "network-request-failed"
        case .operationNotAllowed: return "operation-not-allowed"
        case .userDisabled: return "user-disabled"
        default: return "auth-" + String(n.code)
        }
    }
    static func of(_ e: Error) -> String {
        let c = code(e)
        if c.contains("invalid-email") { return "이메일 형식을 확인해 주세요." }
        if c.contains("missing-password") { return "비밀번호를 입력해 주세요." }
        if c.contains("weak-password") { return "비밀번호는 6자 이상이어야 합니다." }
        if c.contains("email-already-in-use") { return "이미 가입된 이메일입니다. 로그인을 눌러 주세요." }
        if c.contains("invalid-credential") || c.contains("wrong-password") || c.contains("user-not-found") { return "이메일 또는 비밀번호가 맞지 않습니다." }
        if c.contains("too-many-requests") { return "시도가 많아 잠시 제한되었습니다. 잠시 후 다시 시도해 주세요." }
        if c.contains("network") { return "인터넷 연결을 확인해 주세요." }
        if c.contains("popup-closed") { return "로그인 창이 닫혔습니다." }
        if c.contains("operation-not-allowed") { return "해당 로그인 방식이 꺼져 있습니다." }
        if c.contains("user-disabled") { return "사용이 중지된 계정입니다." }
        if c.isEmpty { return "로그인하지 못했습니다." }
        return I18n.tsub("로그인하지 못했습니다. ({code})", ["code": c])
    }
}

// 가입 칸에 적은 값 — 동의를 다녀와도 그대로 (옛 doSignup 의 openAgree(()=>{ … 값을 다시 채우고 doSignup() }))
@MainActor final class SuVals: ObservableObject {
    @Published var em = ""
    @Published var pw = ""
    @Published var pw2 = ""
    var redo = false
}

// ★ 로그인 전의 화면들 — 옛 openWelcome · openAccount(로그인 전) · openAgree · drawSignup 을 한 줄기로.
//   동의는 로그인 앞에 선다. 로그인하는 순간부터 개인정보가 서버로 간다. next 는 동의를 마친 뒤에 이어서 할 일이다.
struct AuthFlowView: View {
    let start: String
    var onDone: () -> Void
    var onExit: (() -> Void)? = nil
    @State private var pg: String = ""
    @State private var next: (@MainActor () -> Void)? = nil
    @State private var legal: String? = nil
    @State private var acMsg = ""           // 옛 #acMsg
    @State private var welErr: String? = nil
    // 로그인 화면에 적어 둔 값 — 동의를 다녀와도 그대로 손에 쥐고 간다 (옛 5.15 사장님 지적)
    @State private var em = ""
    @State private var pw = ""
    @StateObject private var su = SuVals()

    private var cur: String { pg.isEmpty ? start : pg }
    private func gate(_ f: @escaping @MainActor () -> Void) {
        if Loc.need() { next = f; pg = "agree" } else { f() }
    }
    private func sign(_ back: String, _ f: @escaping @MainActor () async throws -> Void) {
        pg = back
        if back == "acct" { acMsg = "" } else { welErr = nil }
        Task { @MainActor in
            do { try await f(); onDone() } catch {
                let m: String = AuthMsg.of(error)
                if back == "acct" { acMsg = m } else { welErr = I18n.t(m) }
            }
        }
    }
    private func google(_ back: String) { gate { sign(back) { try await Login.google() } } }
    private func apple(_ back: String) { gate { sign(back) { try await Login.apple() } } }
    private func leave() { if start == "welcome" { pg = "welcome" } else { onExit?() } }
    private func agreed() {
        let n = next; next = nil
        if let n { n() } else { pg = "acct" }
    }
    // 옛 doEmail(false)
    private func emailIn() {
        let e1 = em.trimmingCharacters(in: .whitespaces)
        if e1.isEmpty { acMsg = "이메일을 입력해 주세요."; return }
        if pw.isEmpty { acMsg = "비밀번호를 입력해 주세요."; return }
        let p = pw
        gate {
            pg = "acct"; acMsg = "처리 중…"
            Task { @MainActor in
                do { try await Login.emailIn(e1, p); onDone() } catch { acMsg = AuthMsg.of(error) }
            }
        }
    }
    // 옛 doPwReset — 적어 둔 이메일로 재설정 메일을 보낸다
    private func pwReset() {
        let e1 = em.trimmingCharacters(in: .whitespaces)
        if e1.isEmpty { acMsg = "이메일을 입력해 주세요."; return }
        acMsg = "처리 중…"
        Task { @MainActor in
            do { try await Login.reset(e1); acMsg = "비밀번호 재설정 메일을 보냈습니다. 메일함을 확인해 주세요." } catch { acMsg = AuthMsg.of(error) }
        }
    }

    var body: some View {
        Group {
            switch cur {
            case "agree":
                AgreeView(onLegal: { legal = $0 }, onCancel: { next = nil; pg = "acct" }, onOk: { agreed() })
            case "signup":
                SignupView(su: su, onCancel: { pg = "acct" }, regate: { gate { su.redo = true; pg = "signup" } }, onDone: onDone)
            case "acct":
                AcctLoginView(em: $em, pw: $pw, msg: acMsg, onGoogle: { google("acct") }, onApple: { apple("acct") },
                              onLegal: { legal = $0 }, onEmail: { emailIn() }, onSignup: { gate { pg = "signup" } }, onReset: { pwReset() }, onBack: { leave() })
            default:
                WelcomeBody(err: welErr, onGoogle: { google("welcome") }, onApple: { apple("welcome") },
                            onLegal: { legal = $0 }, onEmail: { pg = "acct" }, onLater: onDone)
            }
        }
        .sheet(isPresented: Binding(get: { legal != nil }, set: { if !$0 { legal = nil } })) {
            NavigationStack {
                LegalView(legal ?? "terms")
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("닫기")) { legal = nil } } }
            }
        }
    }
}

// 옛 .mrnone — 흐린 글씨 · 줄 사이 넓게
private struct Note: View {
    let s: String
    var size: CGFloat = 15
    // ★ 옛 마지막 규칙은 크기 하나 — 12.5px #7C93A8 · 줄 1.7 (size 는 예전 부르는 곳 그대로 두려고 남김)
    var body: some View { Text(s).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).lineSpacing(4).frame(maxWidth: .infinity, alignment: .leading) }
}

// 옛 .suf — 이름표 위, 칸 아래. 잘못된 것은 그 칸 바로 밑에 빨간 줄로 (옛 fieldErr)
private struct SuField: View {
    let label: String
    @Binding var v: String
    let ph: String
    var secret = false
    var mail = false
    var err: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.bt(size: 14, weight: .semibold))
            if secret {
                SecureField(ph, text: $v).font(.bt(size: 16)).textFieldStyle(.oldBox)
            } else {
                TextField(ph, text: $v).font(.bt(size: 16)).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .keyboardType(mail ? .emailAddress : .default).textFieldStyle(.oldBox)
            }
            if let err { Text(I18n.t(err)).font(.bt(size: 13)).foregroundStyle(Sem.cur.red) }
        }
    }
}

// ★ 옛 openAccount — 로그인하지 않은 사람 (로그인 화면에는 로그인만 두고, 회원가입은 따로 연다 — 5.15)
private struct AcctLoginView: View {
    @Binding var em: String
    @Binding var pw: String
    let msg: String
    let onGoogle: () -> Void
    let onApple: () -> Void
    let onLegal: (String) -> Void
    let onEmail: () -> Void
    let onSignup: () -> Void
    let onReset: () -> Void
    let onBack: () -> Void
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Note(s: lead())
                    // 옛 loginBtns — 아이폰에서는 애플이 먼저
                    LoginBtn(apple: true, act: onApple).modifier(MrRow())
                    LoginBtn(apple: false, act: onGoogle).modifier(MrRow())
                    ConsentLine(onLegal: onLegal)
                    Text(I18n.t("또는 이메일로")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).frame(maxWidth: .infinity).padding(.vertical, 6)   // 옛 .mrnone 가운데 (padding 6 0)
                    SuField(label: I18n.t("이메일"), v: $em, ph: "name@example.com", mail: true)
                    SuField(label: I18n.t("비밀번호"), v: $pw, ph: I18n.t("6자 이상"), secret: true)
                    Button(action: onEmail) { Text(I18n.t("로그인")).frame(maxWidth: .infinity, minHeight: 46) }.buttonStyle(.ok)
                    if !msg.isEmpty { Note(s: I18n.t(msg), size: 14) }
                    HStack {
                        Button(I18n.t("회원가입"), action: onSignup).buttonStyle(MiniStyle(blu: true))
                        Spacer()
                        Button(I18n.t("비밀번호 찾기"), action: onReset).buttonStyle(MiniStyle(blu: true))
                    }
                    Spacer().frame(height: 24)
                }.padding(20)
            }
            .navigationTitle(I18n.t("로그인")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("닫기"), action: onBack) } }
        }
    }
    private func lead() -> String {
        var s: String = I18n.t("로그인하지 않아도 이 기기에서 앱을 모두 사용할 수 있습니다.")
        s += "\n"
        s += I18n.t("여러 기기에서 함께 보거나, 다른 사람과 배를 같이 관리하려면 로그인해 주세요.")
        return s
    }
}

// 옛 tsub('로그인하시면 {terms}과 {privacy}에 동의하신 것으로 간주합니다. …', {terms: 단추, privacy: 단추})
//   글 가운데 단추 둘 — 글은 글대로, 단추는 링크로 (누르면 약관 창)
private struct ConsentLine: View {
    let onLegal: (String) -> Void
    var body: some View {
        Text(line()).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).lineSpacing(4)   // 옛 .mrnone 왼쪽
            .environment(\.openURL, OpenURLAction { u in
                onLegal(u.host ?? "terms")
                return .handled
            })
    }
    private func line() -> AttributedString {
        let raw: String = I18n.t("로그인하시면 {terms}과 {privacy}에 동의하신 것으로 간주합니다. 만 14세 미만은 가입할 수 없습니다.")
        var out = AttributedString()
        var rest = Substring(raw)
        while let r = rest.range(of: "\\{(terms|privacy)\\}", options: .regularExpression) {
            out += AttributedString(String(rest[rest.startIndex..<r.lowerBound]))
            let k = String(rest[r].dropFirst().dropLast())
            var b = AttributedString(I18n.t(k == "terms" ? "이용약관" : "개인정보처리방침"))
            b.link = URL(string: "bt-legal://" + k)
            b.foregroundColor = Sem.cur.accent
            out += b
            rest = rest[r.upperBound...]
        }
        out += AttributedString(String(rest))
        return out
    }
}

// ★ 옛 drawAgree — 알약 단추로는 무엇을 켰는지 한눈에 안 들어온다. 네모 체크로 (다른 앱들이 다 그 모양이다)
struct AgreeView: View {
    let onLegal: (String) -> Void
    let onCancel: () -> Void
    let onOk: () -> Void
    @State private var chk: [String: Bool] = ["terms": false, "privacy": false, "age": false, "loc": false]
    private func on(_ k: String) -> Bool { chk[k] ?? false }
    private var ok: Bool { on("terms") && on("privacy") && on("age") }
    private var all: Bool { ok && on("loc") }
    // 옛 agreeAll — 다 켜져 있으면 다 끄고, 아니면 다 켠다
    private func allTap() {
        let v = !all
        chk = ["terms": v, "privacy": v, "age": v, "loc": v]
    }
    private func tog(_ k: String) { chk[k] = !on(k) }
    // 옛 doAgree — 필수 세 개가 다 켜져야 넘어간다
    private func go() {
        if !ok { Say.tell(I18n.t("필수 항목 세 개에 모두 동의해 주셔야 합니다.")); return }
        Loc.agreeSave(on("loc"))
        onOk()
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Note(s: I18n.t("뱃일을 이용하시려면 아래에 동의해 주세요. 내용은 언제든 메뉴 › 설정 › 약관 · 개인정보 에서 다시 보실 수 있습니다."))
                    allBtn
                    AgRow(on: on("terms"), name: I18n.t("이용약관"), must: true, onTog: { tog("terms") }, onDoc: { onLegal("terms") })
                    AgRow(on: on("privacy"), name: I18n.t("개인정보 수집·이용"), must: true, onTog: { tog("privacy") }, onDoc: { onLegal("privacy") })
                    AgRow(on: on("age"), name: I18n.t("만 14세 이상입니다"), must: true, onTog: { tog("age") }, onDoc: nil)
                    AgRow(on: on("loc"), name: I18n.t("위치정보 이용"), must: false, onTog: { tog("loc") }, onDoc: { onLegal("location") })
                    Note(s: locNote(), size: 13)
                    Text(warn()).foregroundStyle(Color(hex: 0xF0803C)).lineSpacing(5)
                    goBtn.padding(.vertical, 14)
                    Spacer().frame(height: 24)
                }.padding(16)
            }
            .navigationTitle(I18n.t("시작하기 전에")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onCancel) } }
        }
    }
    @ViewBuilder private var allBtn: some View {
        if all { Button(action: { allTap() }) { Text(I18n.t("모두 동의")).frame(maxWidth: .infinity) }.buttonStyle(.ok) }
        else { Button(action: { allTap() }) { Text(I18n.t("모두 동의")).frame(maxWidth: .infinity) }.buttonStyle(.mr) }
    }
    @ViewBuilder private var goBtn: some View {
        if ok { Button(action: { go() }) { Text(I18n.t("동의하고 계속")).frame(maxWidth: .infinity, minHeight: 46) }.buttonStyle(.ok) }
        else { Button(action: { go() }) { Text(I18n.t("필수 항목에 동의해 주세요")).frame(maxWidth: .infinity, minHeight: 46) }.buttonStyle(.mr) }
    }
    private func locNote() -> String {
        var s: String = I18n.t("위치정보에 동의하지 않아도 앱을 모두 이용할 수 있습니다. 이 경우 지점을 직접 선택해 주세요.")
        s += "\n"
        s += I18n.t("나중에 「지금 여기」를 누르시면 그때 다시 여쭙니다.")
        return s
    }
    // 옛 .mrnone 주황 — <b>…</b> 는 굵게
    private func warn() -> AttributedString {
        let w: String = I18n.t("이 앱의 날씨·물때·수심은 <b>참고 자료</b>입니다. 출항 여부와 정박 위치의 판단과 책임은 이용자에게 있습니다. (이용약관 제6조)")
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

// 옛 .agrow — 네모 체크 · (필수)/(선택 사항) · 이름, 밑에 「내용 보기」
private struct AgRow: View {
    let on: Bool
    let name: String
    let must: Bool
    let onTog: () -> Void
    let onDoc: (() -> Void)?
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onTog) { box }.buttonStyle(.plain).accessibilityLabel(name)
            VStack(alignment: .leading, spacing: 6) {
                Button(action: onTog) { label }.buttonStyle(.plain)
                if let onDoc { Button(I18n.t("내용 보기"), action: onDoc).buttonStyle(MiniStyle(blu: true)) }
            }
            Spacer(minLength: 0)
        }
    }
    private var box: some View {
        let ac = Sem.cur.accent
        return ZStack {
            RoundedRectangle(cornerRadius: 7).fill(on ? ac : Color.clear)
            RoundedRectangle(cornerRadius: 7).strokeBorder(on ? ac : Sem.cur.muted, lineWidth: 2)
            if on { Text("\u{2713}").bold().foregroundStyle(Sem.cur.bg) }
        }.frame(width: 28, height: 28)
    }
    private var label: some View {
        let mc: Color = must ? Color(hex: 0xF0803C) : Color(hex: 0x7B8794)
        let tag: String = "(" + (must ? I18n.t("필수") : I18n.t("선택 사항")) + ")"
        return (Text(tag).bold().foregroundColor(mc) + Text(" " + name)).font(.bt(size: 15)).multilineTextAlignment(.leading)
    }
}

// ★ 옛 drawSignup · doSignup — 다른 앱들이 하는 순서 그대로: ① 약관 동의 ② 이메일·비밀번호·비밀번호 확인 ③ 가입하기
private struct SignupView: View {
    @ObservedObject var su: SuVals
    let onCancel: () -> Void
    let regate: () -> Void
    let onDone: () -> Void
    @State private var ferr: (Int, String)? = nil      // 옛 fieldErr — 몇째 칸 · 무엇
    @State private var msg = ""
    @State private var busy = false
    private func errAt(_ i: Int) -> String? {
        guard let f = ferr, f.0 == i else { return nil }
        return f.1
    }
    private func doSignup() {
        if busy { return }
        ferr = nil; msg = ""
        let e1 = su.em.trimmingCharacters(in: .whitespaces)
        let pw = su.pw
        if e1.isEmpty { ferr = (0, "이메일을 입력해 주세요."); return }
        if e1.range(of: "^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$", options: .regularExpression) == nil { ferr = (0, "이메일 형식을 확인해 주세요."); return }
        if pw.count < 6 { ferr = (1, "비밀번호는 6자 이상이어야 합니다."); return }
        if pw != su.pw2 { ferr = (2, "비밀번호가 일치하지 않습니다."); return }
        // ★ 동의는 이 화면에 오기 전에 받았다. 그래도 판이 바뀐 사이라면 한 번 더 — 값은 손에 쥐고 간다
        if Loc.need() { regate(); return }
        busy = true; msg = "처리 중…"
        Task { @MainActor in
            defer { busy = false }
            do { try await Login.emailUp(e1, pw); msg = ""; onDone() } catch { fail(error) }
        }
    }
    private func fail(_ e: Error) {
        let c = AuthMsg.code(e)
        msg = ""
        if c.contains("email-already-in-use") { ferr = (0, "이미 가입된 이메일입니다. 로그인을 눌러 주세요.") }
        else if c.contains("invalid-email") { ferr = (0, "이메일 형식을 확인해 주세요.") }
        else if c.contains("weak-password") { ferr = (1, "비밀번호는 6자 이상이어야 합니다.") }
        else { msg = AuthMsg.of(e) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    SuField(label: I18n.t("이메일"), v: $su.em, ph: "name@example.com", mail: true, err: errAt(0))
                    SuField(label: I18n.t("비밀번호"), v: $su.pw, ph: I18n.t("6자 이상"), secret: true, err: errAt(1))
                    SuField(label: I18n.t("비밀번호 확인"), v: $su.pw2, ph: I18n.t("비밀번호를 한 번 더 입력해 주세요"), secret: true, err: errAt(2))
                    Button(action: { doSignup() }) { Text(I18n.t("가입하기")).frame(maxWidth: .infinity, minHeight: 46) }.buttonStyle(.ok)
                    if !msg.isEmpty { Note(s: I18n.t(msg), size: 14) }
                    HStack(spacing: 6) {
                        Text(I18n.t("이미 계정이 있으신가요?")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, Store.shared.theme))   // 옛 .mrm
                        Button(I18n.t("로그인"), action: onCancel).buttonStyle(MiniStyle(blu: true))
                    }.frame(maxWidth: .infinity).padding(.top, 6)
                    Spacer().frame(height: 24)
                }.padding(16)
            }
            .navigationTitle(I18n.t("회원가입")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onCancel) } }
        }
        .onAppear { if su.redo { su.redo = false; doSignup() } }
    }
}
