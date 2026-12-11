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
    var body: some Scene {
        WindowGroup {
            // 처음 켤 때만 첫 화면(로그인). 한 번 지나가면 다시 안 띄운다 — 옛 앱 bt_welcome
            Group {
                if welcomed || Login.user != nil { RootView() } else { WelcomeView { welcomed = true } }
            }
            .onOpenURL { GIDSignIn.sharedInstance.handle($0) }   // 구글 로그인에서 돌아오는 주소
        }
    }
}

enum Tab: String, CaseIterable, Identifiable {
    case today = "오늘", myBoat = "내 배", others = "남의 배", community = "커뮤니티"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .today: return "house"
        case .myBoat: return "sailboat"
        case .others: return "ferry"
        case .community: return "person.3"
        }
    }
}

struct RootView: View {
    @State private var tab: Tab = .today
    private var signedIn: String? {
        guard FirebaseApp.app() != nil, let u = Auth.auth().currentUser else { return nil }
        return u.displayName ?? u.email
    }
    var body: some View {
        TabView(selection: $tab) {
            ForEach(Tab.allCases) { t in
                VStack(alignment: .leading, spacing: 8) {
                    Text(I18n.t(t.rawValue)).font(.title2.bold())
                    Text(signedIn ?? I18n.t("이 기기에 기록 중"))
                    Spacer()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .tabItem { Label(I18n.t(t.rawValue), systemImage: t.icon) }
                .tag(t)
            }
        }
    }
}
