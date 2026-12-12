import SwiftUI
import FirebaseCore
import FirebaseAuth
import GoogleSignIn

// ★ 켜자마자 그린다 — 로그인은 폰(키체인)에 저장된 것(Auth.auth().currentUser)을 바로 읽는다.
//   서버 답을 기다리지 않는다. 옛 앱이 「로그인」·「클라우드 연결 안 됨」 을 보여 주던 것을 근본에서 없앤다.
@main
struct BaetnilApp: App {
    init() {
        // GoogleService-Info.plist 가 들어간 빌드(깃허브 비밀 칸)에서만 켠다. 없어도 폰 안 기록만으로 앱은 돈다.
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        }
    }
    @AppStorage("bt_welcome") private var welcomed = false
    @StateObject private var look = Store.shared
    var body: some Scene {
        WindowGroup {
            // 처음 켤 때만 첫 화면(로그인). 한 번 지나가면 다시 안 띄운다 — 옛 앱 bt_welcome
            Group {
                if welcomed || Login.user != nil { ShellView { welcomed = false } } else { WelcomeView { welcomed = true; Store.shared.kick() } }
            }
            .modifier(LookRoot(theme: look.theme, size: look.size))   // 노을 · 흰색 · 검정, 글자 크기
            .onOpenURL { GIDSignIn.sharedInstance.handle($0) }   // 구글 로그인에서 돌아오는 주소
        }
    }
}

