import Foundation
import Combine
import UIKit
import UserNotifications
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import FirebaseMessaging

/*
 * 서버 알림(푸시) 받기 — 옛 앱 FCM_TOK_KEY · fcmState · fcmBody · fcmWhyNow · fcmRegisterFire · fcmGot · fcmSync · fcmSoon ·
 *   fcmWhyText · fcmLineHtml · fcmNow · window.__fcm.save 그대로. 안드로이드 Push.kt 와 같다.
 * ★★★ 아이폰은 파이어베이스 열쇠(FCM 토큰)라야 한다 — 애플 기기 토큰을 주면 서버가 「없는 열쇠」라며 버린다 (옛 앱 2026-09-15).
 *   그래서 애플 기기 토큰은 파이어베이스에 넘기고, 서버에는 파이어베이스가 준 열쇠만 적는다.
 * ★ 어디가 막혔는지 화면에 적는다. 알림을 껐으면 서버에도 껐다고 알린다.
 */
struct PushSt: Equatable { var ok = false; var why = ""; var tok = "" }

@MainActor
final class Push: NSObject, ObservableObject {
    static let shared = Push()
    private static let TOK = "bt_pushtok"
    @Published var st = PushSt()
    private var timer: Task<Void, Never>?
    private var bag: Set<AnyCancellable> = []
    private var authH: AuthStateDidChangeListenerHandle?
    private var started = false
    private let hub = PushHub()   // 알림 센터 · 파이어베이스는 약하게 잡는다 — 여기서 붙들고 있는다

    private var ready: Bool { FirebaseApp.app() != nil }
    private var uid: String? { ready ? FirebaseAuth.Auth.auth().currentUser?.uid : nil }
    private var tokLocal: String { UserDefaults.standard.string(forKey: Push.TOK) ?? "" }
    private func tokKeep(_ v: String) { if v.isEmpty { UserDefaults.standard.removeObject(forKey: Push.TOK) } else { UserDefaults.standard.set(v, forKey: Push.TOK) } }

    // 서버가 보고 판단할 것만 (옛 앱 fcmBody)
    private func body() -> [String: Any] {
        let d = Noti.shared.cfg
        return ["on": d.on, "myComment": d.myComment, "boatPlan": d.boatPlan,
                "series": Array(d.series.prefix(80)), "krCats": Array(d.krCats.prefix(40)), "wwCats": Array(d.wwCats.prefix(40)),
                "quiet": d.quiet, "from": d.from, "to": d.to,
                "tz": TimeZone.current.identifier, "lang": I18n.lang()]
    }

    // ★ 왜 안 되는지 한 낱말로 (옛 앱 fcmWhyNow) — 파이어베이스 설정이 없는 빌드는 「부품 없음」
    private func whyNow() -> String {
        if !ready { return "noplug" }
        if uid == nil { return "login" }
        if !Noti.shared.cfg.on { return "off" }
        return ""
    }

    // 옛 앱 window.__fcm.save — push/{uid} 에 덧붙여 적는다 (열쇠는 목록에 더한다)
    private func save(_ b: [String: Any], _ tok: String?) async throws {
        guard let uid else { throw NSError(domain: "push", code: 1, userInfo: [NSLocalizedDescriptionKey: "login"]) }
        var m: [String: Any] = ["uid": uid, "at": News.isoNow()]
        for (k, v) in b { m[k] = v }
        if let tok, !tok.isEmpty { m["tokens"] = FieldValue.arrayUnion([tok]) }
        try await Firestore.firestore().collection("push").document(uid).setData(m, merge: true)
    }

    // 옛 앱 fcmRegisterFire
    @discardableResult
    func register() async -> PushSt {
        let why = whyNow()
        if !why.isEmpty { st = PushSt(ok: false, why: why, tok: ""); return st }
        let s = await UNUserNotificationCenter.current().notificationSettings()
        switch s.authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        default: st = PushSt(ok: false, why: "denied", tok: ""); return st
        }
        // 애플에 이 폰을 등록한다 — 애플 기기 토큰이 오면 PushAppDelegate 가 파이어베이스에 넘긴다
        UIApplication.shared.registerForRemoteNotifications()
        do {
            let t = try await fcmToken()
            await got(t)
        } catch {
            st = PushSt(ok: false, why: "reg:" + String(error.localizedDescription.prefix(60)), tok: "")
        }
        return st
    }
    // ★ 애플 기기 토큰이 아직 안 왔으면 파이어베이스가 열쇠를 못 준다. 조금 기다렸다가 한 번 더 묻는다.
    private func fcmToken() async throws -> String {
        do { return try await Messaging.messaging().token() } catch {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            return try await Messaging.messaging().token()
        }
    }

    // 열쇠가 날아왔다 — 서버에 적어 둔다 (옛 앱 fcmGot)
    func got(_ tok: String?) async {
        let v = tok ?? ""
        if v.isEmpty { st = PushSt(ok: false, why: "notoken", tok: ""); return }
        do {
            try await save(body(), v)
            tokKeep(v)
            st = PushSt(ok: true, why: "", tok: v)
        } catch {
            st = PushSt(ok: false, why: "save:" + String(error.localizedDescription.prefix(60)), tok: v)
        }
    }

    // 설정만 바뀐 것 — 다시 등록할 것 없이 서버 것만 고친다 (옛 앱 fcmSync)
    @discardableResult
    func sync() async -> PushSt {
        let why = whyNow()
        if !why.isEmpty {
            // 알림을 껐으면 서버에도 껐다고 알려야 한다. 안 그러면 계속 온다.
            if why == "off" && uid != nil { try? await save(["on": false], nil) }
            st = PushSt(ok: false, why: why, tok: st.tok)
            return st
        }
        if tokLocal.isEmpty { return await register() }
        do {
            try await save(body(), tokLocal)
            st = PushSt(ok: true, why: "", tok: tokLocal)
        } catch {
            st = PushSt(ok: false, why: "save:" + String(error.localizedDescription.prefix(60)), tok: tokLocal)
        }
        return st
    }

    // 저장할 때마다 바로 올리면 한 번에 여러 번 간다. 조금 모았다가 한 번만 (옛 앱 fcmSoon)
    func soon() {
        timer?.cancel()
        timer = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            if Task.isCancelled { return }
            await self.sync()
        }
    }

    // ★ 로그인한 그때 이 폰을 등록한다 — 알림을 이미 켜 둔 사람만, 허락을 새로 묻지 않는다. 설정이 바뀌면 서버 것도 바뀐다.
    func start() {
        if started { return }
        started = true
        UNUserNotificationCenter.current().delegate = hub
        if ready {
            Messaging.messaging().delegate = hub
            authH = FirebaseAuth.Auth.auth().addStateDidChangeListener { _, u in
                if u != nil { Task { @MainActor in Push.shared.soon() } }
            }
        }
        Noti.shared.$cfg.dropFirst().sink { _ in Task { @MainActor in Push.shared.soon() } }.store(in: &bag)
    }

    // ★ 어디가 막혔는지 사람 말로 (옛 앱 fcmWhyText)
    nonisolated static func whyText(_ w: String) -> String {
        switch w {
        case "web": return I18n.t("앱에서만 받을 수 있습니다. 웹에서는 받을 수 없습니다.")
        case "noplug": return I18n.t("이 버전에는 알림 기능이 없습니다. 앱을 다시 설치해 주세요.")
        case "login": return I18n.t("로그인하셔야 받을 수 있습니다.")
        case "off": return I18n.t("맨 위 「알림 받기」가 꺼져 있습니다.")
        case "denied": return I18n.t("휴대폰에서 이 앱의 알림이 차단되어 있습니다.")
        case "notoken": return I18n.t("알림을 켜지 못했습니다. 인터넷 연결을 확인하고 다시 시도해 주세요.")
        default:
            if w.hasPrefix("save:") { return I18n.t("서버에 저장하지 못했습니다") + " — " + String(w.dropFirst(5)) }
            if w.hasPrefix("reg:") { return I18n.t("휴대폰에 등록하지 못했습니다") + " — " + String(w.dropFirst(4)) }
            return w
        }
    }
    func line() -> (Bool, String) {
        let ok = st.ok && !st.tok.isEmpty
        return (ok, ok ? I18n.t("이 휴대폰이 등록되었습니다. 서버에서 알림을 보내면 도착합니다.") : Push.whyText(st.why.isEmpty ? whyNow() : st.why))
    }
}

// 애플이 부르는 자리 — 애플 기기 토큰을 파이어베이스에 넘긴다 (서버에는 이것을 안 적는다) (옛 앱 AppDelegate)
@MainActor
final class PushAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        if FirebaseApp.app() != nil { Messaging.messaging().apnsToken = deviceToken }
    }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Push.shared.st = PushSt(ok: false, why: "reg:" + String(error.localizedDescription.prefix(60)), tok: "")
    }
}

// 파이어베이스 · 알림 센터가 부르는 자리 (옛 앱 @capacitor-firebase/messaging 의 tokenReceived · notificationReceived)
final class PushHub: NSObject, UNUserNotificationCenterDelegate, MessagingDelegate, Sendable {
    // ★ 열쇠는 나중에 저절로 바뀐다. 바뀌면 서버 것도 고친다.
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken else { return }
        Task { @MainActor in
            if Noti.shared.cfg.on && Login.user != nil { await Push.shared.got(fcmToken) }
        }
    }
    // ★ 앱을 켜 둔 채로 오면 폰이 알림을 안 그려 준다. 그때도 보이게 한다 (옛 앱 notificationReceived → 하나 띄우기)
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
