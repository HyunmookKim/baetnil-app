import SwiftUI

// 옛 앱 mrDetail contact — 사이트 줄 밑에 「전화 걸기 · 메일 쓰기 · 사이트 열기」 (적힌 것만)
struct ContactLinks: View {
    let o: J
    @Environment(\.openURL) private var openURL

    private func v(_ k: String) -> String { (o.s(k) ?? "").trimmingCharacters(in: .whitespaces) }

    private var siteURL: URL? {
        let st = v("site")
        let full = (st.hasPrefix("http://") || st.hasPrefix("https://")) ? st : "https://" + st
        return URL(string: full)
    }

    var body: some View {
        let ph = v("phone"), em = v("email"), st = v("site")
        if !ph.isEmpty || !em.isEmpty || !st.isEmpty {
            HStack(spacing: 8) {
                if !ph.isEmpty {
                    Button(I18n.t("전화 걸기")) { go("tel:" + ph.replacingOccurrences(of: " ", with: "")) }
                        .buttonStyle(.borderedProminent)
                }
                if !em.isEmpty {
                    Button(I18n.t("메일 쓰기")) { go("mailto:" + em) }.buttonStyle(.bordered)
                }
                if !st.isEmpty {
                    Button(I18n.t("사이트 열기")) { if let u = siteURL { openURL(u) } }.buttonStyle(.bordered)
                }
            }
        }
    }

    private func go(_ s: String) { if let u = URL(string: s) { openURL(u) } }
}

// 옛 renderContacts — 목록 한 줄 오른쪽 「전화 걸기」 · 「메일」 · 「사이트」 (.mrbtn.callb, 적힌 것만)
struct ContactRowBtns: View {
    let o: J
    @Environment(\.openURL) private var openURL
    var body: some View {
        let ph = o.s("phone") ?? "", em = o.s("email") ?? "", st = o.s("site") ?? ""
        HStack(spacing: 6) {
            if !ph.isEmpty { Button(I18n.t("전화 걸기")) { dial("tel:" + ph.replacingOccurrences(of: " ", with: "")) }.buttonStyle(.bordered) }
            if !em.isEmpty { Button(I18n.t("메일")) { dial("mailto:" + em) }.buttonStyle(.bordered) }
            if !st.isEmpty { Button(I18n.t("사이트")) { dial((st.hasPrefix("http://") || st.hasPrefix("https://")) ? st : "https://" + st) }.buttonStyle(.bordered) }
        }
        .font(.system(size: 13))
    }
    private func dial(_ s: String) { if let u = URL(string: s) { openURL(u) } }
}
