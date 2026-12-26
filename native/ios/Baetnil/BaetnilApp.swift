import SwiftUI
import FirebaseCore
import FirebaseAuth
import GoogleSignIn

// ★ 켜자마자 그린다 — 로그인은 폰(키체인)에 저장된 것(Auth.auth().currentUser)을 바로 읽는다.
//   서버 답을 기다리지 않는다. 옛 앱이 「로그인」·「클라우드 연결 안 됨」 을 보여 주던 것을 근본에서 없앤다.
@main
struct BaetnilApp: App {
    // 애플 기기 토큰을 받는 자리 (서버 알림)
    @UIApplicationDelegateAdaptor(PushAppDelegate.self) private var appDel
    init() {
        // GoogleService-Info.plist 가 들어간 빌드(깃허브 비밀 칸)에서만 켠다. 없어도 폰 안 기록만으로 앱은 돈다.
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        }
        // ★★★ 5.34 — 아이폰이 앱을 껐다가 위치 때문에 뒤에서 다시 켠 것일 수 있다 — 기록 장치부터 다시 붙인다 (옛 AppDelegate)
        BaetnilTrackRec.shared.resumeIfNeeded()
        // 사진 — 인터넷이 있나 지켜본다 (옛 navigator.onLine — 없으면 사진을 받으러 가지 않는다)
        Photos.start()
        // 위치정보 동의 — 로그인하지 않았으면 로그인 화면으로 (옛 openAccount)
        Loc.toLogin = { UserDefaults.standard.set(false, forKey: "bt_welcome") }
        // 기록 중이던 항해가 있으면 이어 붙인다 (옛 trkResume)
        Trk.resume()
        // 정비 · 점검 기한 알람 — 기한 · 배 · 설정이 바뀌면 다시 건다 (옛 maintAlarmSoon)
        Alarm.shared.start()
        // 서버 알림(푸시) — 로그인 · 설정이 바뀌면 이 폰을 서버에 적는다 (옛 fcmSoon)
        Push.shared.start()
        // 스토어 평가 문턱(실행 횟수) — 옛 reviewLaunch
        Rate.launch()
    }
    @Environment(\.scenePhase) private var phase
    @AppStorage("bt_welcome") private var welcomed = false
    // ★ HANDOFF 11 — 옛 앱이 이 기기에 남긴 자료를 처음 한 번 옮긴다. 옮기는 동안은 빈 바탕만 (첫 화면 · 배 목록이 옛 자료를 보고 정해진다)
    @State private var moved = !OldData.needed()
    @State private var setupNow = false
    @StateObject private var look = Store.shared
    var body: some Scene {
        WindowGroup {
            // 처음 켤 때만 첫 화면(로그인). 한 번 지나가면 다시 안 띄운다 — 옛 앱 bt_welcome
            Group {
                if !moved {
                    Color.clear.onAppear {
                        OldWeb.read { s in
                            if let s { OldData.apply(s) }
                            moved = true
                            Store.shared.kick()
                        }
                    }
                } else if setupNow && welcomed {
                    // ★ 5.31 — 처음 켠 분: 로그인 화면 → (로그인 또는 나중에 하기) → 말 · 나라 고르기 (옛 afterWelcome · openSetup)
                    SetupView { setupNow = false }
                } else if welcomed || Login.user != nil { ShellView { welcomed = false } } else {
                    WelcomeView { welcomed = true; Store.shared.kick(); Task { await Loc.pushAgree() }; if !setupDone() { setupNow = true } }
                }
            }
            // 옛 #mobOv — 사람 빠짐 화면은 어느 화면 위에서든 덮는다
            .overlay { MobLayer() }
            .modifier(LookRoot(theme: look.theme, size: look.size, panel: false))   // 노을 · 흰색 · 검정, 글자 크기
            .onOpenURL { GIDSignIn.sharedInstance.handle($0) }   // 구글 로그인에서 돌아오는 주소
            // ★★★ 4.124 — 화면을 끈 동안 위치가 정말 들어왔는지 잰다 (옛 trkBgHide · trkBgShow)
            .onChange(of: phase) { p in
                if p == .active { Trk.appVisible(); News.shared.supBadgeCheck() } else if p == .background { Trk.appHidden() }
            }
        }
    }
}

