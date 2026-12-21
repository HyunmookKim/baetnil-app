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
