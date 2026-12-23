import SwiftUI

// ★ 옛 앱 btLook 의 색 바꾸기 규칙(OKLab light() · black())을 한 줄도 안 바꾸고 옮긴 것 (안드로이드 OldColor.kt 와 같다).
//   옛 앱은 흰색·검정 화면에서 스타일·SVG 의 모든 색을 이 규칙으로 바꿨다(노을은 그대로).
//   지도 위 항적선·점·도면 칸·도형 같은 「옛 앱이 색을 박아 둔 것」은 여기를 거쳐 칠한다 → 세 테마가 옛 앱과 같은 색이 된다.
enum OldColor {
    private static func s2l(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    private static func l2s(_ c: Double) -> Double { c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055 }
    private static func toOklab(_ r: Int, _ g: Int, _ b: Int) -> (Double, Double, Double) {
        let R = s2l(Double(r) / 255), G = s2l(Double(g) / 255), B = s2l(Double(b) / 255)
        let l = cbrt(0.4122214708 * R + 0.5363325363 * G + 0.0514459929 * B)
        let m = cbrt(0.2119034982 * R + 0.6806995451 * G + 0.1073969566 * B)
        let s = cbrt(0.0883024619 * R + 0.2817188376 * G + 0.6299787005 * B)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }
    private static func fromOklab(_ L: Double, _ a: Double, _ b: Double) -> (Int, Int, Int) {
        let l = pow(L + 0.3963377774 * a + 0.2158037573 * b, 3.0)
        let m = pow(L - 0.1055613458 * a - 0.0638541728 * b, 3.0)
        let s = pow(L - 0.0894841775 * a - 1.2914855480 * b, 3.0)
        let r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
        let g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
        let bb = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        func cl(_ v: Double) -> Int { max(0, min(255, jsRound(l2s(max(0.0, min(1.0, v))) * 255))) }
        return (cl(r), cl(g), cl(bb))
    }
    // 옛 앱 Math.round — .5 는 위로
    static func jsRound(_ v: Double) -> Int { Int(floor(v + 0.5)) }

    private static func light(_ r: Int, _ g: Int, _ b: Int, _ a: Double) -> ((Int, Int, Int), Double) {
        let (L, A, B) = toOklab(r, g, b)
        let C = hypot(A, B), h = atan2(B, A)
        var L2 = 1.0 - L * 0.93, C2 = C
        if L < 0.25 { L2 = 0.985 - L * 0.15; C2 = C * 0.25 }
        else if L < 0.40 { L2 = 0.955 - (L - 0.25) * 0.25; C2 = min(0.05, C * 0.9) }
        else if L2 > 0.9 { C2 = C * 0.25 }
        else if L2 < 0.5 { C2 = min(0.16, C * 1.35) }
        return (fromOklab(L2, C2 * cos(h), C2 * sin(h)), a)
    }
    private static func black(_ r: Int, _ g: Int, _ b: Int, _ a: Double) -> ((Int, Int, Int), Double) {
        let (L, A, B) = toOklab(r, g, b)
        // ★ 옛 5.71 — 검정 화면에서 밝은 글씨·아이콘이 노을의 푸른 회색 그대로였다. 푸른 기(색상 200~290°, 채도 0.1 아래)만 뺀다
        if L > 0.42 {
            let C0 = hypot(A, B)
            let deg = (atan2(B, A) * 180 / Double.pi + 360).truncatingRemainder(dividingBy: 360)
            if C0 < 0.1 && deg >= 200 && deg <= 290 { return (fromOklab(L, A * 0.12, B * 0.12), a) }
            return ((r, g, b), a)
        }
        let C = hypot(A, B), h = atan2(B, A)
        if a < 0.999 && L > 0.05 { return (fromOklab(0.235, C * 0.10 * cos(h), C * 0.10 * sin(h)), max(a, 0.92)) }
        let L2 = max(0.0, (L - 0.12) * 1.05), C2 = C * 0.12
        return (fromOklab(L2, C2 * cos(h), C2 * sin(h)), a)
    }
    nonisolated(unsafe) private static var memo: [String: (Int, Int, Int, Int)] = [:]
    private static let lock = NSLock()

    // 0~255 네 값 (r, g, b, 투명도) — 그림판(CGContext)에 칠할 때도 쓴다
    static func rgba(_ rgb: Int, _ a: Double, _ look: String) -> (Int, Int, Int, Int) {
        let key = "\(look)/\(rgb)/\(a)"
        lock.lock(); defer { lock.unlock() }
        if let m = memo[key] { return m }
        let r = (rgb >> 16) & 255, g = (rgb >> 8) & 255, b = rgb & 255
        let (c, a2) = look == "light" ? light(r, g, b, a) : look == "black" ? black(r, g, b, a) : ((r, g, b), a)
        // 옛 앱 fmt — 투명도는 소수 셋째 자리
        let aa = a2 >= 0.999 ? 1.0 : (a2 * 1000).rounded() / 1000
        let out = (c.0, c.1, c.2, min(255, max(0, jsRound(aa * 255))))
        memo[key] = out
        return out
    }
    // rgb 0xRRGGBB · 투명도 a(0~1) — 옛 앱에 적힌 그 색 그대로 넘긴다. look = sunset · light · black
    static func of(_ rgb: Int, _ look: String) -> Color { of(rgb, 1, look) }
    static func of(_ rgb: Int, _ a: Double, _ look: String) -> Color {
        let c = rgba(rgb, a, look)
        return Color(.sRGB, red: Double(c.0) / 255, green: Double(c.1) / 255, blue: Double(c.2) / 255, opacity: Double(c.3) / 255)
    }
    static func cg(_ rgb: Int, _ look: String) -> CGColor { cg(rgb, 1, look) }
    static func cg(_ rgb: Int, _ a: Double, _ look: String) -> CGColor {
        let c = rgba(rgb, a, look)
        return CGColor(srgbRed: CGFloat(c.0) / 255, green: CGFloat(c.1) / 255, blue: CGFloat(c.2) / 255, alpha: CGFloat(c.3) / 255)
    }
}
