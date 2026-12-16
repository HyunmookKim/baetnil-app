import SwiftUI

// ★ 세 테마 — 옛 앱 노을 · 흰색 · 검정, 글자 크기 보통 · 크게 · 더 크게 (안드로이드 Theme.kt 와 같은 값).
//   색은 옛 앱 btLook(OKLab 규칙)을 옛 앱 코드 그대로 돌려서 나온 값이다.
//   테마를 바꾸면 앱 뿌리에 .id(테마) 를 걸어 화면 전체를 새로 그린다 — 그래서 아래 Sem.cur 는 그때의 테마를 읽으면 된다.
struct Sem {
    let bg: Color, card: Color, line: Color, text: Color, muted: Color, accent: Color, red: Color, amber: Color, green: Color, tab: Color
    let dark: Bool

    static let sunset = Sem(bg: Color(hex: 0x081521), card: Color(hex: 0x0E1D2B).opacity(0.8), line: Color(hex: 0x1B2E3E), text: Color(hex: 0xD6E2EC),
        muted: Color(hex: 0x8AA0B4), accent: Color(hex: 0x9CC6E8), red: Color(hex: 0xF05B52), amber: Color(hex: 0xE8B33C), green: Color(hex: 0x46B87C),
        tab: Color(hex: 0x081020), dark: true)
    static let black = Sem(bg: Color(hex: 0x010102), card: Color(hex: 0x1D1E20), line: Color(hex: 0x101214), text: Color(hex: 0xD6E2EC),
        muted: Color(hex: 0x8AA0B4), accent: Color(hex: 0x9CC6E8), red: Color(hex: 0xF05B52), amber: Color(hex: 0xE8B33C), green: Color(hex: 0x46B87C),
        tab: Color(hex: 0x0B0D0F), dark: true)
    static let light = Sem(bg: Color(hex: 0xEDF1F6), card: Color(hex: 0xDDF3FF), line: Color(hex: 0xDAF0FF), text: Color(hex: 0x040E17),
        muted: Color(hex: 0x233E55), accent: Color(hex: 0x002347), red: Color(hex: 0x830007), amber: Color(hex: 0x461000), green: Color(hex: 0x004F0F),
        tab: Color(hex: 0xEBEFF4), dark: false)

    static func of(_ k: String) -> Sem { k == "light" ? light : k == "black" ? black : sunset }
    static var cur: Sem { of(UserDefaults.standard.string(forKey: "bt_theme") ?? "sunset") }
}

// 글자 크기 — 옛 앱 LOOK_SIZES 15 · 19 · 23px. 아이폰 글자 단계에서 가장 가까운 것(본문 17 → 21 · 28).
func typeSize(_ k: String) -> DynamicTypeSize { k == "big" ? .xxLarge : k == "bigger" ? .accessibility1 : .large }

// 앱 뿌리에 거는 것 — 바탕 · 글자 색 · 강조색 · 밝음/어둠 · 글자 크기
struct LookRoot: ViewModifier {
    let theme: String, size: String
    func body(content: Content) -> some View {
        let s = Sem.of(theme)
        content
            .tint(s.accent)
            .foregroundStyle(s.text)
            .preferredColorScheme(s.dark ? .dark : .light)
            .dynamicTypeSize(typeSize(size))
            .background { if theme == "sunset" { SunsetSky() } else { s.bg.ignoresSafeArea() } }
            .id(theme + "/" + size)
    }
}

// 탭 한 장마다 까는 바탕 — 아이폰 TabView 는 탭마다 불투명한 시스템 바탕을 깔아 뿌리(LookRoot)의 노을이 가려진다
//   (2026-12-16 12번 화면 대조: 노을 테마 홈이 검정과 똑같이 새까맣게 나옴). 그래서 탭 안에도 같은 바탕을 깐다.
struct LookBg: View {
    let theme: String
    var body: some View { if theme == "sunset" { SunsetSky() } else { Sem.of(theme).bg.ignoresSafeArea() } }
}

// 노을 바탕 — 옛 앱 body 배경 SVG 그대로 (360×780, 폭에 맞춰 늘림): 하늘 띠 · 해 번짐 · 물에 비친 빛 · 아래 어둠
struct SunsetSky: View {
    var body: some View {
        Canvas { g, sz in
            g.fill(Path(CGRect(origin: .zero, size: sz)), with: .color(Color(hex: 0x040C15)))
            let k = sz.width / 360
            var c = g
            c.scaleBy(x: k, y: k)
            let stops: [Gradient.Stop] = [.init(color: Color(hex: 0x122A44), location: 0), .init(color: Color(hex: 0x2C5F86), location: 0.1063),
                .init(color: Color(hex: 0x7FA8C0), location: 0.1530), .init(color: Color(hex: 0xE6B48F), location: 0.1670), .init(color: Color(hex: 0x10304C), location: 0.1706),
                .init(color: Color(hex: 0x0C2437), location: 0.32), .init(color: Color(hex: 0x08192A), location: 0.56), .init(color: Color(hex: 0x06121F), location: 0.80),
                .init(color: Color(hex: 0x040C15), location: 1)]
            c.fill(Path(CGRect(x: 0, y: 0, width: 360, height: max(780, sz.height / k))),
                   with: .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: 0, y: 780)))
            var glow = c
            glow.opacity = 0.62
            glow.fill(Path(ellipseIn: CGRect(x: 126 - 166, y: 131 - 66, width: 332, height: 132)),
                      with: .radialGradient(Gradient(stops: [.init(color: Color(red: 1, green: 0.851, blue: 0.659, opacity: 0.95), location: 0),
                                                             .init(color: Color(red: 0.941, green: 0.643, blue: 0.388, opacity: 0.45), location: 0.45),
                                                             .init(color: Color(red: 0.941, green: 0.643, blue: 0.388, opacity: 0), location: 1)]),
                                            center: CGPoint(x: 126, y: 131), startRadius: 0, endRadius: 166))
            let refl: [(CGFloat, CGFloat, CGFloat, Double)] = [(95, 143, 61, 0.15), (85, 147, 96, 0.13), (90, 153, 45, 0.11), (82, 159, 128, 0.10),
                (65, 164, 69, 0.085), (79, 170, 160, 0.07), (39, 177, 94, 0.06), (79, 185, 187, 0.04), (12, 193, 120, 0.03)]
            for (x, y, w, a) in refl {
                c.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: 4), cornerRadius: 2.5), with: .color(Color(hex: 0xFFE0BD).opacity(a)))
            }
            // 옛 앱 위 겹 — 26vw 부터 78vw 사이를 어둡게 (글이 묻히지 않게)
            let h = max(sz.height, 1), w = sz.width, dk = Color(hex: 0x040C15)
            let ov: [Gradient.Stop] = [.init(color: dk.opacity(0), location: 0), .init(color: dk.opacity(0), location: min(1, w * 0.26 / h)),
                .init(color: dk.opacity(0.66), location: min(1, w * 0.33 / h)), .init(color: dk.opacity(0.6), location: min(1, w * 0.50 / h)),
                .init(color: dk.opacity(0), location: min(1, w * 0.78 / h)), .init(color: dk.opacity(0), location: 1)]
            g.fill(Path(CGRect(origin: .zero, size: sz)), with: .linearGradient(Gradient(stops: ov), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        }
        .ignoresSafeArea()
    }
}
