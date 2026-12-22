import Foundation
import UIKit
import StoreKit

// ★ 옛 앱 reviewLaunch · reviewDue · reviewSoon (5.46) 그대로 — 스토어 평가는 항해를 마친 때 · 정비를 끝낸 때 묻는다.
//   문턱: 처음 켠 지 7일 · 10번 켬 · 지난번 물은 지 120일. 저장 알림이 먼저 보이게 2.5초 뒤에 묻는다.
//   (옛 앱은 Capacitor InAppReview 부품 — 아이폰은 앱스토어 평가 창. 띄울지 말지는 애플이 마지막으로 정한다)
@MainActor
enum Rate {
    private static let KEY = "bt_review", MIN_DAYS = 7.0, MIN_LAUNCH = 10, GAP_DAYS = 120.0, D = 86_400_000.0
    private static var ud: UserDefaults { .standard }
    private static func nowMs() -> Double { Date().timeIntervalSince1970 * 1000 }

    // 옛 reviewLaunch — 앱을 켤 때 한 번
    static func launch() {
        if ud.double(forKey: KEY + ".first") == 0 { ud.set(nowMs(), forKey: KEY + ".first") }
        ud.set(ud.integer(forKey: KEY + ".launches") + 1, forKey: KEY + ".launches")
    }

    // 옛 reviewDue
    private static func due() -> Bool {
        let now = nowMs(), first = ud.double(forKey: KEY + ".first"), last = ud.double(forKey: KEY + ".last")
        if first == 0 || now - first < MIN_DAYS * D { return false }
        if ud.integer(forKey: KEY + ".launches") < MIN_LAUNCH { return false }
        if last != 0 && now - last < GAP_DAYS * D { return false }
        return true
    }

    // 옛 reviewSoon — 조건이 맞을 때만, 조용히
    static func soon() {
        if !due() { return }
        ud.set(nowMs(), forKey: KEY + ".last")
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            let sc = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
            if let sc { AppStore.requestReview(in: sc) }
        }
    }
}
