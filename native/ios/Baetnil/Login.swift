import Foundation
import UIKit
import AuthenticationServices
import CryptoKit
import FirebaseCore
import FirebaseAuth
import GoogleSignIn

// ★ 로그인 — 옛 앱과 같은 세 가지: 구글 · 애플 · 이메일(+비밀번호 찾기). 같은 파이어베이스 계정이라 옛 앱 사용자가 그대로 들어온다.
//   켤 때는 폰(키체인)에 저장된 로그인(currentUser)을 바로 쓴다 — 서버를 기다리지 않는다.
@MainActor
enum Login {
    static var ready: Bool { FirebaseApp.app() != nil }
    static var user: User? { ready ? FirebaseAuth.Auth.auth().currentUser : nil }

    static func google() async throws {
        guard let cid = FirebaseApp.app()?.options.clientID else { throw NSError(domain: "baetnil", code: 1, userInfo: [NSLocalizedDescriptionKey: "구글 로그인 설정이 없는 빌드입니다"]) }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: cid)
        // ★ 옛 __auth.google — 「자격을 못 받았는데 조용히 넘어가면 사람은 로그인된 줄 안다」. 못 받으면 실패로 돌려 「로그인하지 못했습니다.」 가 뜨게 한다.
        guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { throw NSError(domain: "baetnil", code: 3) }
        let r = try await GIDSignIn.sharedInstance.signIn(withPresenting: root)
        guard let id = r.user.idToken?.tokenString else { throw NSError(domain: "baetnil", code: 3) }
        let c = GoogleAuthProvider.credential(withIDToken: id, accessToken: r.user.accessToken.tokenString)
        _ = try await FirebaseAuth.Auth.auth().signIn(with: c)
    }

    // 애플 — 애플 공식 「Sign in with Apple」 + 파이어베이스 (nonce 를 SHA256 으로 묶는다: 파이어베이스 공식 안내)
    static func apple() async throws {
        let nonce = UUID().uuidString + UUID().uuidString
        let req = ASAuthorizationAppleIDProvider().createRequest()
        req.requestedScopes = [.fullName, .email]
        req.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
        let cred = try await AppleFlow().run(req)
        guard let tok = cred.identityToken, let s = String(data: tok, encoding: .utf8) else { throw NSError(domain: "baetnil", code: 3) }
        let c = OAuthProvider.appleCredential(withIDToken: s, rawNonce: nonce, fullName: cred.fullName)
        _ = try await FirebaseAuth.Auth.auth().signIn(with: c)
    }

    static func emailIn(_ em: String, _ pw: String) async throws { _ = try await FirebaseAuth.Auth.auth().signIn(withEmail: em, password: pw) }
    static func emailUp(_ em: String, _ pw: String) async throws { _ = try await FirebaseAuth.Auth.auth().createUser(withEmail: em, password: pw) }
    static func reset(_ em: String) async throws { try await FirebaseAuth.Auth.auth().sendPasswordReset(withEmail: em) }
    static func out() { try? FirebaseAuth.Auth.auth().signOut() }
}

@MainActor
private final class AppleFlow: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var cont: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?
    func run(_ r: ASAuthorizationAppleIDRequest) async throws -> ASAuthorizationAppleIDCredential {
        try await withCheckedThrowingContinuation { c in
            cont = c
            let ctl = ASAuthorizationController(authorizationRequests: [r]); ctl.delegate = self; ctl.presentationContextProvider = self; ctl.performRequests()
        }
    }
    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization a: ASAuthorization) {
        MainActor.assumeIsolated {
            if let c = a.credential as? ASAuthorizationAppleIDCredential { cont?.resume(returning: c) } else { cont?.resume(throwing: NSError(domain: "baetnil", code: 2)) }
            cont = nil
        }
    }
    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError e: Error) {
        MainActor.assumeIsolated { cont?.resume(throwing: e); cont = nil }
    }
    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor() }
    }
}
