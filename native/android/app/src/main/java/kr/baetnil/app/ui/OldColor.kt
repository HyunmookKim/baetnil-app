package kr.baetnil.app.ui

import androidx.compose.ui.graphics.Color
import kotlin.math.*

// ★ 옛 앱 btLook 의 색 바꾸기 규칙(OKLab light() · black())을 한 줄도 안 바꾸고 옮긴 것.
//   옛 앱은 흰색·검정 화면에서 스타일·SVG 의 모든 색을 이 규칙으로 바꿨다(노을은 그대로).
//   지도 위 항적선·점·도면 칸·도형 같은 「옛 앱이 색을 박아 둔 것」은 여기를 거쳐 칠한다 → 세 테마가 옛 앱과 같은 색이 된다.
object OldColor {
    private fun s2l(c: Double) = if (c <= 0.04045) c / 12.92 else Math.pow((c + 0.055) / 1.055, 2.4)
    private fun l2s(c: Double) = if (c <= 0.0031308) 12.92 * c else 1.055 * Math.pow(c, 1 / 2.4) - 0.055
    private fun toOklab(r: Int, g: Int, b: Int): DoubleArray {
        val R = s2l(r / 255.0); val G = s2l(g / 255.0); val B = s2l(b / 255.0)
        val l = Math.cbrt(0.4122214708 * R + 0.5363325363 * G + 0.0514459929 * B)
        val m = Math.cbrt(0.2119034982 * R + 0.6806995451 * G + 0.1073969566 * B)
        val s = Math.cbrt(0.0883024619 * R + 0.2817188376 * G + 0.6299787005 * B)
        return doubleArrayOf(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }
    private fun fromOklab(L: Double, a: Double, b: Double): IntArray {
        val l = Math.pow(L + 0.3963377774 * a + 0.2158037573 * b, 3.0)
        val m = Math.pow(L - 0.1055613458 * a - 0.0638541728 * b, 3.0)
        val s = Math.pow(L - 0.0894841775 * a - 1.2914855480 * b, 3.0)
        val r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
        val g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
        val bb = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        fun cl(v: Double) = max(0, min(255, jsRound(l2s(max(0.0, min(1.0, v))) * 255)))
        return intArrayOf(cl(r), cl(g), cl(bb))
    }
    // 옛 앱 Math.round — .5 는 위로
    private fun jsRound(v: Double): Int = floor(v + 0.5).toInt()

    private fun light(r: Int, g: Int, b: Int, a: Double): Pair<IntArray, Double> {
        val (L, A, B) = toOklab(r, g, b).let { Triple(it[0], it[1], it[2]) }
        val C = hypot(A, B); val h = atan2(B, A)
        var L2 = 1.0 - L * 0.93; var C2 = C
        if (L < 0.25) { L2 = 0.985 - L * 0.15; C2 = C * 0.25 }
        else if (L < 0.40) { L2 = 0.955 - (L - 0.25) * 0.25; C2 = min(0.05, C * 0.9) }
        else if (L2 > 0.9) C2 = C * 0.25
        else if (L2 < 0.5) C2 = min(0.16, C * 1.35)
        return fromOklab(L2, C2 * cos(h), C2 * sin(h)) to a
    }
    private fun black(r: Int, g: Int, b: Int, a: Double): Pair<IntArray, Double> {
        val (L, A, B) = toOklab(r, g, b).let { Triple(it[0], it[1], it[2]) }
        // ★ 옛 5.71 — 검정 화면에서 밝은 글씨·아이콘이 노을의 푸른 회색 그대로였다. 푸른 기(색상 200~290°, 채도 0.1 아래)만 뺀다.
        //   빨강·초록·노랑(경고·완료·주의)은 뜻이 있는 색이라 그대로 둔다
        if (L > 0.42) {
            val C0 = hypot(A, B); val deg = (Math.toDegrees(atan2(B, A)) + 360) % 360
            if (C0 < 0.1 && deg >= 200 && deg <= 290) return fromOklab(L, A * 0.12, B * 0.12) to a
            return intArrayOf(r, g, b) to a
        }
        val C = hypot(A, B); val h = atan2(B, A)
        if (a < 0.999 && L > 0.05) return fromOklab(0.235, C * 0.10 * cos(h), C * 0.10 * sin(h)) to max(a, 0.92)
        val L2 = max(0.0, (L - 0.12) * 1.05); val C2 = C * 0.12
        return fromOklab(L2, C2 * cos(h), C2 * sin(h)) to a
    }
    private val memo = HashMap<String, Color>()

    // rgb 0xRRGGBB · 투명도 a(0~1) — 옛 앱에 적힌 그 색 그대로 넘긴다
    fun of(rgb: Int, a: Double, look: Look): Color {
        val key = "${look.name}/$rgb/$a"
        memo[key]?.let { return it }
        val r = (rgb shr 16) and 255; val g = (rgb shr 8) and 255; val b = rgb and 255
        val (c, a2) = when (look) { Look.Sunset -> intArrayOf(r, g, b) to a; Look.Light -> light(r, g, b, a); Look.Black -> black(r, g, b, a) }
        // 옛 앱 fmt — 투명도는 소수 셋째 자리
        val aa = if (a2 >= 0.999) 1.0 else Math.round(a2 * 1000) / 1000.0
        return Color(c[0], c[1], c[2], jsRound(aa * 255).coerceIn(0, 255)).also { memo[key] = it }
    }
    fun of(rgb: Int, look: Look) = of(rgb, 1.0, look)
}
