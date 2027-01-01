import SwiftUI

// ★ 세 테마 — 옛 앱 노을 · 흰색 · 검정, 글자 크기 보통 · 크게 · 더 크게 (안드로이드 Theme.kt 와 같은 값).
//   색은 옛 앱 btLook(OKLab 규칙)을 옛 앱 코드 그대로 돌려서 나온 값이다.
//   테마를 바꾸면 앱 뿌리에 .id(테마) 를 걸어 화면 전체를 새로 그린다 — 그래서 아래 Sem.cur 는 그때의 테마를 읽으면 된다.
// ★ 2026-12-17 #93 사진 대조 — 바탕은 옛 btThemeCss 가 흰 · 검정으로 칠하고(body{background:#FFFFFF/#000000}),
//   카드는 옛 마지막 규칙 .hcard{background:rgba(255,255,255,.05)} 를 btLook 으로 바꾼 값(흰색은 rgba(1,1,1,.05)).
struct Sem {
    let bg: Color, card: Color, line: Color, text: Color, muted: Color, accent: Color, red: Color, amber: Color, green: Color, tab: Color
    let dark: Bool

    static let sunset = Sem(bg: Color(hex: 0x081521), card: Color.white.opacity(0.05), line: Color(hex: 0x1B2E3E), text: Color(hex: 0xD6E2EC),
        muted: Color(hex: 0x8AA0B4), accent: Color(hex: 0x9CC6E8), red: Color(hex: 0xF05B52), amber: Color(hex: 0xE8B33C), green: Color(hex: 0x46B87C),
        tab: Color(hex: 0x081020), dark: true)
    // ★ 옛 5.71 — 검정에서 밝은 글씨의 푸른 기를 뺀다 (옛 black() 셈 그대로: #D6E2EC → #DFE0E1 · #8AA0B4 → #9B9DA0 · #9CC6E8 → #BCC1C5)
    static let black = Sem(bg: Color(hex: 0x000000), card: Color.white.opacity(0.05), line: Color(hex: 0x101214), text: Color(hex: 0xDFE0E1),
        muted: Color(hex: 0x9B9DA0), accent: Color(hex: 0xBCC1C5), red: Color(hex: 0xF05B52), amber: Color(hex: 0xE8B33C), green: Color(hex: 0x46B87C),
        tab: Color(hex: 0x0B0D0F), dark: true)
    static let light = Sem(bg: Color(hex: 0xFFFFFF), card: Color(hex: 0x010101).opacity(0.05), line: Color(hex: 0xDAF0FF), text: Color(hex: 0x040E17),
        muted: Color(hex: 0x233E55), accent: Color(hex: 0x002347), red: Color(hex: 0x830007), amber: Color(hex: 0x461000), green: Color(hex: 0x004F0F),
        tab: Color(hex: 0xEBEFF4), dark: false)

    // 옛 마지막 .hcard,.wxbox,…{background:rgba(9,24,39,.55)} — 노을 그대로 · 흰색 · 검정은 btLook 값 (PlainStyle 과 같은 셈)
    var glass: Color { !dark ? Color(hex: 0xEBF0F6).opacity(0.55) : bg == Sem.black.bg ? Color(hex: 0x1D1E20).opacity(0.92) : Color(hex: 0x091827).opacity(0.55) }
    static func of(_ k: String) -> Sem { k == "light" ? light : k == "black" ? black : sunset }
    static var cur: Sem { of(UserDefaults.standard.string(forKey: "bt_theme") ?? "sunset") }
}

// ★ 옛 btLook fsMap · FS_BIG · FS_BIGGER — 「크게」 · 「아주 크게」 는 글자 크기를 표대로 바꾼다 (안드로이드 14 FontScaleConverter 표).
//   작은 글씨는 더, 큰 글씨는 덜 커지고 30 이상은 그대로. 옛 앱 처음 값은 「크게」(big) 다.
//   .system(size:) 는 아이폰 글자 단계(dynamicTypeSize)를 안 따르므로 모든 자리를 .bt(size:) 로 부른다.
enum FS {
    static let big: [(CGFloat, CGFloat)] = [(8, 9.2), (10, 11.5), (12, 13.8), (14, 16.4), (18, 19.8), (20, 21.8), (24, 25.2), (30, 30)]
    static let bigger: [(CGFloat, CGFloat)] = [(8, 10.4), (10, 13), (12, 15.6), (14, 18.8), (18, 21.6), (20, 23.6), (24, 26.4), (30, 30)]
    static func map(_ px: CGFloat) -> CGFloat {
        let fs = UserDefaults.standard.string(forKey: "bt_fs") ?? "big"
        guard let T = fs == "big" ? big : fs == "bigger" ? bigger : nil else { return px }
        if px >= 30 { return px }
        if px <= T[0].0 { return (px * T[0].1 / T[0].0 * 2).rounded() / 2 }
        for i in 0..<(T.count - 1) {
            let (a0, b0) = T[i], (a1, b1) = T[i + 1]
            if px >= a0 && px <= a1 { return ((b0 + (b1 - b0) * (px - a0) / (a1 - a0)) * 2).rounded() / 2 }
        }
        return px
    }
}
extension Font {
    static func bt(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        .system(size: FS.map(size), weight: weight, design: design)
    }
}

// 글자 크기 — 옛 앱 LOOK_SIZES 15 · 19 · 23px. 아이폰 글자 단계에서 가장 가까운 것(본문 17 → 21 · 28).
//   ★ 옛 본문 16px 은 표를 거쳐 크게 18.1 · 아주 크게 20.2 (1.13 · 1.26배) — 아이폰 본문 17 에 맞추면 19(xLarge) · 21(xxLarge)
func typeSize(_ k: String) -> DynamicTypeSize { k == "big" ? .xLarge : k == "bigger" ? .xxLarge : .large }

// 앱 뿌리에 거는 것 — 바탕 · 글자 색 · 강조색 · 밝음/어둠 · 글자 크기
struct LookRoot: ViewModifier {
    let theme: String, size: String
    // ★ 옛 판(#panel · #mrPanel) 은 불투명하다 — 노을 #071522 · 흰색 #FFFFFF · 검정 #000000. 창(시트)은 판, 앱 뿌리만 노을 그림
    var panel = true
    func body(content: Content) -> some View {
        let s = Sem.of(theme)
        content
            .tint(s.accent)
            .foregroundStyle(s.text)
            .preferredColorScheme(s.dark ? .dark : .light)
            .dynamicTypeSize(typeSize(size))
            .background { if theme == "sunset" && !panel { SunsetSky() } else if theme == "sunset" { Color(hex: 0x071522).ignoresSafeArea() } else { s.bg.ignoresSafeArea() } }
            .id(theme + "/" + size)
    }
}

// 옛 앱 .mrbtn.ok — 연한 강조 바탕(--acs, 강조색 19%) 위에 강조색 글씨. 아이폰 기본 .borderedProminent 는 뿌리의 글자 색
//   (LookRoot foregroundStyle)에 글씨가 덮여, 흰색 테마는 진한 바탕에 진한 글씨 · 검정 테마는 연한 바탕에 연한 글씨가 되어
//   안 보였다 (2026-12-16 12번 화면 대조). 그래서 앱 전체의 .borderedProminent 를 이것(.ok)으로 바꿨다.
struct OkStyle: ButtonStyle {
    @Environment(\.isEnabled) private var on
    @Environment(\.controlSize) private var size
    @Environment(\.font) private var envFont      // 밖에서 .font 를 주면 그것을 따른다
    func makeBody(configuration c: Configuration) -> some View {
        // ★ 2026-12-17 #93 사진 대조 — 옛 마지막 규칙(2231줄) .mrbtn.ok{background:rgba(22,58,86,.82);color:#CFE6F7;
        //   box-shadow:inset 0 0 0 1px rgba(156,198,232,.45)} 를 btLook 으로 바꾼 값. 옛 단추는 테두리가 있다.
        let k = UserDefaults.standard.string(forKey: "bt_theme") ?? "sunset"
        let bg = k == "light" ? Color(hex: 0xCEEDFF).opacity(0.82) : k == "black" ? Color(hex: 0x1C1E21).opacity(0.92) : Color(hex: 0x163A56).opacity(0.82)
        let fg = k == "light" ? Color(hex: 0x000D1C) : Color(hex: 0xCFE6F7)
        let bd = k == "light" ? Color(hex: 0x002347).opacity(0.45) : Color(hex: 0x9CC6E8).opacity(0.45)
        let small = size == .small || size == .mini
        return c.label
            .font(envFont ?? .bt(size: small ? 12 : 13, weight: .semibold))     // 옛 .mrbtn.ok{13px; 550}
            .foregroundStyle(fg)
            .padding(.horizontal, small ? 10 : 15).padding(.vertical, small ? 5 : 9)
            .background(RoundedRectangle(cornerRadius: 11).fill(bg).opacity(c.isPressed ? 0.8 : 1))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(bd, lineWidth: 1))
            .opacity(on ? 1 : 0.45)
    }
}

// ★ 옛 앱 보통 단추 .mrbtn (2228줄) — background:rgba(9,24,39,.62); box-shadow:inset 0 0 0 1px rgba(255,255,255,.10); 글씨 --tx
struct PlainStyle: ButtonStyle {
    @Environment(\.isEnabled) private var on
    var tight = false      // 안쪽 여백 없이 (그림 단추 — 옛 .tab.iconb 처럼 크기를 밖에서 정한다)
    @Environment(\.font) private var envFont      // 밖에서 .font 를 주면 그것을 따른다
    func makeBody(configuration c: Configuration) -> some View {
        let k = UserDefaults.standard.string(forKey: "bt_theme") ?? "sunset"
        let bg = k == "light" ? Color(hex: 0xEBF0F6).opacity(0.62) : k == "black" ? Color(hex: 0x1D1E20).opacity(0.92) : Color(hex: 0x091827).opacity(0.62)
        let bd = k == "light" ? Color(hex: 0x010101).opacity(0.10) : Color.white.opacity(0.10)
        // 옛 마지막 .tab,.mrbtn{font-size:13px; font-weight:450} · 높이 40↑ (2419줄)
        return c.label
            .font(envFont ?? .bt(size: 13))
            .foregroundStyle(Sem.cur.text)
            .padding(.horizontal, tight ? 0 : 15).padding(.vertical, tight ? 0 : 9)
            .frame(minHeight: tight ? 0 : 40)
            .background(RoundedRectangle(cornerRadius: 11).fill(bg).opacity(c.isPressed ? 0.8 : 1))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(bd, lineWidth: 1))
            .opacity(on ? 1 : 0.45)
    }
}
extension ButtonStyle where Self == PlainStyle { static var mr: PlainStyle { PlainStyle() } }
extension ButtonStyle where Self == OkStyle { static var ok: OkStyle { OkStyle() } }

// 옛 앱 .mrbtn.warn — 바탕 없이 어두운 붉은 테두리 · 붉은 글씨 (지우기 · 철회처럼 되돌리기 어려운 일)
struct WarnStyle: ButtonStyle {
    @Environment(\.font) private var envFont
    func makeBody(configuration c: Configuration) -> some View {
        // 옛 .mrbtn.warn 마지막 규칙(2236줄) — rgba(52,24,26,.7) · #F0958C · 안쪽 rgba(228,117,106,.35) · 13px 450 · 높이 40↑
        let s = Sem.cur
        let lk = !s.dark ? "light" : (s.bg == Sem.black.bg ? "black" : "sunset")
        return c.label
            .font(envFont ?? .bt(size: 13))
            .foregroundStyle(OldColor.of(0xF0958C, lk))
            .padding(.horizontal, 15).padding(.vertical, 9).frame(minHeight: 40)
            .background(RoundedRectangle(cornerRadius: 11).fill(OldColor.of(0x34181A, 0.7, lk)))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(OldColor.of(0xE4756A, 0.35, lk), lineWidth: 1))
            .opacity(c.isPressed ? 0.7 : 1)
    }
}
extension ButtonStyle where Self == WarnStyle { static var warn: WarnStyle { WarnStyle() } }

// 옛 앱 .minib — 마지막 규칙(2228줄~): 유리 바탕 rgba(9,24,39,.62) · 안쪽 흰 1px(.10) · 글씨 var(--tx) · 모서리 11 · 12.5px 450 · 높이 40↑
//   .minib.blu = .tab.on{rgba(22,58,86,.82) · #CFE6F7 · 안쪽 rgba(156,198,232,.45)}
//   .minib.red{rgba(52,24,26,.7) · #F0958C · 안쪽 rgba(228,117,106,.35)} · .minib.grn{rgba(16,44,34,.72) · #6FB795 · 안쪽 rgba(95,184,148,.38)}
//   .mrbtn.big — 높이 46 · 모서리 9 · 14px → big
struct MiniStyle: ButtonStyle {
    var blu = false
    var big = false
    var red = false
    var grn = false
    static func sf2(_ s: Sem) -> Color { s.dark ? (s.bg == Sem.black.bg ? Color(hex: 0x1D1E20) : Color(hex: 0x132633)) : Color(hex: 0xDDF3FF) }
    func makeBody(configuration c: Configuration) -> some View {
        let s = Sem.cur
        let lk = !s.dark ? "light" : (s.bg == Sem.black.bg ? "black" : "sunset")
        let bg = red ? OldColor.of(0x34181A, 0.7, lk) : grn ? OldColor.of(0x102C22, 0.72, lk) : blu ? OldColor.of(0x163A56, 0.82, lk) : OldColor.of(0x091827, 0.62, lk)
        let ln = red ? OldColor.of(0xE4756A, 0.35, lk) : grn ? OldColor.of(0x5FB894, 0.38, lk) : blu ? OldColor.of(0x9CC6E8, 0.45, lk) : OldColor.of(0xFFFFFF, 0.10, lk)
        let fg = red ? OldColor.of(0xF0958C, lk) : grn ? OldColor.of(0x6FB795, lk) : blu ? OldColor.of(0xCFE6F7, lk) : OldColor.of(0xD6E2EC, lk)
        let r: CGFloat = big ? 9 : 11
        return c.label
            .font(.bt(size: big ? 14 : 12.5, weight: big ? .semibold : .regular))
            .foregroundStyle(fg)
            .padding(.horizontal, big ? 20 : 14).padding(.vertical, big ? 11 : 7)
            .frame(minHeight: big ? 46 : 40)
            .background(RoundedRectangle(cornerRadius: r).fill(bg))
            .overlay(RoundedRectangle(cornerRadius: r).strokeBorder(ln, lineWidth: 1))
            .opacity(c.isPressed ? 0.7 : 1)
    }
}

// 옛 앱 .subrow .tab — 고른 것은 강조색 옅은 바탕(--acs) · 테두리 #2A5673 · 강조색 글씨, 나머지는 테두리만 · 흐린 글씨
struct TabChip: ButtonStyle {
    let on: Bool
    func makeBody(configuration c: Configuration) -> some View {
        let s = Sem.cur
        return c.label
            .font(.bt(size: 13, weight: .semibold))
            .foregroundStyle(on ? s.accent : s.muted)
            .padding(.horizontal, 13).padding(.vertical, 8)
            .background(Capsule().fill(on ? (s.dark ? s.accent.opacity(0.19) : Color(hex: 0xD0EFFF)) : Color.clear))
            .overlay(Capsule().strokeBorder(on ? Color(hex: 0x2A5673) : s.line))
            .opacity(c.isPressed ? 0.7 : 1)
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

// ★ 옛 앱 #lockBtn 그대로 — 테두리 없이 옅게 채운 칩 (높이 40 · 글씨 12.5 · 6×12).
//   보기 전용: --sf2 바탕(작은 단추와 같은 바탕) · --tm 글씨.
//   편집 중: #12291F 바탕 · #86D6B0 글씨. 흰색은 옛 light() 로 바꾼 값(#DDF7EA · #00300A),
//   검정은 옛 유리 바탕 rgba(95,184,148,.16) 을 검은 바탕에 얹은 값(#101E18) · 글씨는 그대로. 안드로이드 Shell.kt LockChip 과 같다.
struct LockStyle: ButtonStyle {
    let locked: Bool; let look: String      // 테마는 부르는 쪽(메인 스레드)에서 넘긴다
    func makeBody(configuration c: Configuration) -> some View {
        // 옛 마지막 규칙 — #lockBtn{바탕 rgba(9,24,39,.62) · 안쪽 흰 1px .10 · var(--tm)} (.tab 묶음)
        //   #lockBtn.unlocked{바탕 rgba(16,44,34,.72) · 안쪽 1px rgba(95,184,148,.38) · #86D6B0} · 12.5px · 안 6 12 · 높이 40↑
        let lk = look
        let fill = locked ? OldColor.of(0x091827, 0.62, lk) : OldColor.of(0x102C22, 0.72, lk)
        let line = locked ? OldColor.of(0xFFFFFF, 0.10, lk) : OldColor.of(0x5FB894, 0.38, lk)
        let fg = locked ? OldColor.of(0x8AA0B4, lk) : OldColor.of(0x86D6B0, lk)
        return c.label
            .font(.bt(size: 12.5))
            .foregroundStyle(fg)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(minHeight: 40)
            .background(RoundedRectangle(cornerRadius: 11).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(line, lineWidth: 1))
            .opacity(c.isPressed ? 0.7 : 1)
    }
}

// ★ 2026-12-17 — 옛 앱 #mrPanel input · #panel input (창 안 입력칸): 바탕 rgba(0,0,0,.28) · 테두리 1px var(--bd) · 모서리 10 · 높이 44 이상 · 글자 16
//   .roundedBorder 는 어두운 테마(노을 · 검정)에서 시스템 검은 상자가 되어 옛 앱과 달랐다 (#98 사진 대조의 찾기 칸과 같은 까닭)
struct OldFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        let s = Sem.cur
        return configuration
            .font(.bt(size: 16))
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 10).fill(s.dark ? Color.black.opacity(0.28) : Color(hex: 0xFAFAFA).opacity(0.28)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(s.line, lineWidth: 1))
    }
}
extension TextFieldStyle where Self == OldFieldStyle { static var oldBox: OldFieldStyle { OldFieldStyle() } }


// 옛 flex-wrap — 한 줄에 안 들어가면 다음 줄로 (iOS 16 Layout)
struct FlowWrap: Layout {
    var sp: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, w: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > maxW { x = 0; y += rowH + sp; rowH = 0 }
            x += s.width + sp
            rowH = max(rowH, s.height)
            w = max(w, x - sp)
        }
        return CGSize(width: min(w, maxW), height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > bounds.width { x = 0; y += rowH + sp; rowH = 0 }
            v.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: ProposedViewSize(s))
            x += s.width + sp
            rowH = max(rowH, s.height)
        }
    }
}

// 옛 .fchip — 바탕 #12283e · 테두리 #24486c · 글 #9ed0f5 12px · 안쪽 5×11 · 모서리 14 (테마는 부르는 쪽에서 넘긴다)
struct FChipStyle: ButtonStyle {
    let look: String
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.bt(size: 12)).foregroundStyle(OldColor.of(0x9ED0F5, look))
            .padding(.horizontal, 11).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 14).fill(OldColor.of(0x12283E, look)))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(OldColor.of(0x24486C, look), lineWidth: 1))
            .opacity(c.isPressed ? 0.7 : 1)
    }
}

// 옛 마지막 .wxbox — 유리 칸 rgba(9,24,39,.55) · 테두리 없음 · 모서리 16 · 안쪽 13×15 · 13px var(--tx) · 줄 1.6
//   b{13px · 500 · var(--th) · 아래 4} · .wxfoot{11px · var(--tm) · 위 7} — 머리 · 줄 · 아래 글은 WxBoxHead / WxFoot 으로
struct WxBox<C: View>: View {
    let look: String
    @ViewBuilder let c: () -> C
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { c() }
            .font(.bt(size: 13)).lineSpacing(13 * 0.6 - 3).foregroundStyle(OldColor.of(0xD6E2EC, look))
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 15).padding(.vertical, 13)
            .background(RoundedRectangle(cornerRadius: 16).fill(OldColor.of(0x091827, 0.55, look)))
    }
}
struct WxBoxHead: View {
    let text: String; let look: String
    var body: some View { Text(text).font(.bt(size: 13, weight: .medium)).foregroundStyle(OldColor.of(0xF1F7FC, look)).padding(.bottom, 4) }
}
struct WxFoot: View {
    let text: String; let look: String
    var body: some View { Text(text).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x8AA0B4, look)).padding(.top, 7) }
}

// 옛 .mr 목록 한 줄 (마지막 규칙) — .ct(.cn{16.5 · 450 · #F1F7FC · 자간 -.02em} + .chip) · .mrm{12 · #8098AD · 위 7} · padding 17 2 · 밑줄 var(--bd2)
struct MrLine<T: View>: View {
    let title: String
    var chip = ""
    var sub = ""
    let tap: (() -> Void)?
    let tail: T      // .ct 안 .chip 뒤 — .rvst · .st 같은 것
    var body: some View {
        let lk = Store.shared.theme
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(title).font(.bt(size: 16.5)).kerning(-0.02 * 16.5).foregroundStyle(OldColor.of(0xF1F7FC, lk)).frame(maxWidth: .infinity, alignment: .leading)
                if !chip.isEmpty { OChip(s: chip) }
                tail
            }
            if !sub.isEmpty { Text(sub).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, lk)).padding(.top, 7) }
        }
        .padding(.horizontal, 2).padding(.vertical, 17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x132433, lk)).frame(height: 1) }
        .contentShape(Rectangle())
        .onTapGesture { tap?() }
    }
}
extension MrLine where T == EmptyView {
    init(title: String, chip: String = "", sub: String = "", tap: (() -> Void)?) {
        self.title = title; self.chip = chip; self.sub = sub; self.tap = tap; self.tail = EmptyView()
    }
}
extension MrLine {
    init(title: String, chip: String = "", sub: String = "", tap: (() -> Void)?, @ViewBuilder tail: () -> T) {
        self.title = title; self.chip = chip; self.sub = sub; self.tap = tap; self.tail = tail()
    }
}

// 옛 featClosedHtml — .mrnone 왼쪽: 굵은 「{이름} 지금 닫혀 있습니다.」 · 빈 줄 · 안내 두 줄 (12.5 · #7C93A8 · 줄 1.7 · 위 26)
struct FeatClosed: View {
    let k: String
    var body: some View {
        let c = OldColor.of(0x7C93A8, Store.shared.theme)
        (Text(Feat.closedTitle(k)).font(.bt(size: 12.5, weight: .bold)) + Text("\n\n" + Feat.closedBody()).font(.bt(size: 12.5)))
            .foregroundStyle(c).lineSpacing(4).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 26)
    }
}

// 옛 .fopt2 — var(--sf2) · 선 var(--bd) · 알약 · #C4C8CD · 8 12 · 12.5px 700 · 높이 38↑ / .on — var(--ac) 바탕 · var(--acd) 글
struct Fopt2Style: ButtonStyle {
    let on: Bool
    func makeBody(configuration: Configuration) -> some View {
        let s = Sem.cur
        let lk = !s.dark ? "light" : (s.bg == Sem.black.bg ? "black" : "sunset")   // MiniStyle 과 같다 (Store 는 메인 스레드 전용)
        return configuration.label.font(.bt(size: 12.5, weight: .bold))
            .foregroundStyle(OldColor.of(on ? 0x08131F : 0xC4C8CD, lk))
            .padding(.horizontal, 12).padding(.vertical, 8).frame(minHeight: 38)
            .background(Capsule().fill(OldColor.of(on ? 0x9CC6E8 : 0x132633, lk)))
            .overlay(Capsule().strokeBorder(OldColor.of(on ? 0x9CC6E8 : 0x1B2E3E, lk), lineWidth: 1))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
