package kr.baetnil.app.data

import kotlinx.serialization.json.JsonObject
import kr.baetnil.app.t
import kotlin.math.floor
import kotlin.math.sin

// ★ 물때 — 옛 앱 「===== 물때 =====」 를 한 줄도 안 바꾸고 옮긴 것.
//   삭(신월) 시각을 Meeus 49장으로 계산해 음력일을 구하고, 표로 물때 이름을 정한다(옛 앱이 USNO 값과 1분 이내로 맞춰 둔 식).
//   · 서해식(7물때식) — 음력 1일 7물, 8일 조금, 9일 무시, 10일 1물, 15일 6물
//   · 남해식(8물때식) — 음력 1일 8물, 8일 조금, 9일 1물,  15일 7물
//   · 일본식 潮名 · 사리·조금 식 (영어·러시아어) — 옛 앱 4.110 · 5.45
object Moon {
    private val MOON_A = arrayOf(
        doubleArrayOf(299.77, 0.107408, 0.000325), doubleArrayOf(251.88, 0.016321, 0.000165),
        doubleArrayOf(251.83, 26.651886, 0.000164), doubleArrayOf(349.42, 36.412478, 0.000126),
        doubleArrayOf(84.66, 18.206239, 0.000110), doubleArrayOf(141.74, 53.303771, 0.000062),
        doubleArrayOf(207.14, 2.453732, 0.000060), doubleArrayOf(154.84, 7.306860, 0.000056),
        doubleArrayOf(34.52, 27.261239, 0.000047), doubleArrayOf(207.19, 0.121824, 0.000042),
        doubleArrayOf(291.34, 1.844379, 0.000040), doubleArrayOf(161.72, 24.198154, 0.000037),
        doubleArrayOf(239.56, 25.513099, 0.000035), doubleArrayOf(331.55, 3.592518, 0.000023))

    // k 번째 삭의 율리우스일(UT). k 는 2000년 1월 삭부터 센 번호다.
    fun newMoonJD(k: Int): Double {
        fun S(d: Double) = sin(d * Math.PI / 180)
        val T = k / 1236.85
        var J = 2451550.09766 + 29.530588861 * k + 0.00015437 * T * T - 0.000000150 * T * T * T + 0.00000000073 * T * T * T * T
        val E = 1 - 0.002516 * T - 0.0000074 * T * T
        val M = 2.5534 + 29.10535670 * k - 0.0000014 * T * T - 0.00000011 * T * T * T
        val Mp = 201.5643 + 385.81693528 * k + 0.0107582 * T * T + 0.00001238 * T * T * T - 0.000000058 * T * T * T * T
        val F = 160.7108 + 390.67050284 * k - 0.0016118 * T * T - 0.00000227 * T * T * T + 0.000000011 * T * T * T * T
        val O = 124.7746 - 1.56375588 * k + 0.0020672 * T * T + 0.00000215 * T * T * T
        J += -0.40720 * S(Mp) + 0.17241 * E * S(M) + 0.01608 * S(2 * Mp) +
            0.01039 * S(2 * F) + 0.00739 * E * S(Mp - M) - 0.00514 * E * S(Mp + M) +
            0.00208 * E * E * S(2 * M) - 0.00111 * S(Mp - 2 * F) - 0.00057 * S(Mp + 2 * F) +
            0.00056 * E * S(2 * Mp + M) - 0.00042 * S(3 * Mp) + 0.00042 * E * S(M + 2 * F) +
            0.00038 * E * S(M - 2 * F) - 0.00024 * E * S(2 * Mp - M) - 0.00017 * S(O) -
            0.00007 * S(Mp + 2 * M) + 0.00004 * S(2 * Mp - 2 * F) + 0.00004 * S(3 * M) +
            0.00003 * S(Mp + M - 2 * F) + 0.00003 * S(2 * Mp + 2 * F) - 0.00003 * S(Mp + M + 2 * F) +
            0.00003 * S(Mp - M + 2 * F) - 0.00002 * S(Mp - M - 2 * F) - 0.00002 * S(3 * Mp + M) +
            0.00002 * S(4 * Mp)
        for (i in MOON_A.indices) {
            val a = MOON_A[i]
            J += a[2] * S(a[0] + a[1] * k - (if (i == 0) 0.009173 * T * T else 0.0))
        }
        return J - 69.0 / 86400   // 역학시 → 세계시 (2026년 ΔT ≈ 69초)
    }

    // 그 날짜(한국 시각) 이전의 마지막 삭이 든 날. 그 날이 음력 1일이다 — 한국 음력은 삭이 든 날을 초하루로 삼는다.
    private fun noonMs(dateStr: String): Long? = runCatching {
        java.time.LocalDate.parse(dateStr.take(10)).atTime(12, 0).toInstant(java.time.ZoneOffset.UTC).toEpochMilli()
    }.getOrNull()
    private fun day(ms: Double) = floor((ms + 9 * 3600000) / 86400000).toLong()   // KST 기준 날짜 번호
    private fun jdMs(jd: Double) = (jd - 2440587.5) * 86400000

    // 음력 며칠인가 (1~30). 날짜가 아니면 0.
    fun lunarDay(dateStr: String): Int {
        val ms = noonMs(dateStr) ?: return 0
        val want = day(ms.toDouble())
        val year = dateStr.take(4).toIntOrNull() ?: return 0
        var k = floor((year - 2000) * 12.3685).toInt()
        var i = 0
        while (i < 40 && day(jdMs(newMoonJD(k))) > want) { k--; i++ }
        i = 0
        while (i < 40 && day(jdMs(newMoonJD(k + 1))) <= want) { k++; i++ }
        return (want - day(jdMs(newMoonJD(k))) + 1).toInt()
    }

    // 물때 이름표. 음력 1일이 첫 칸이고 15일마다 되풀이된다.
    private val WEST = listOf("7물", "8물", "9물", "10물", "11물", "12물", "13물", "조금", "무시", "1물", "2물", "3물", "4물", "5물", "6물")
    private val SOUTH = listOf("8물", "9물", "10물", "11물", "12물", "13물", "14물", "조금", "1물", "2물", "3물", "4물", "5물", "6물", "7물")
    private val JP = listOf("大潮", "大潮", "大潮", "中潮", "中潮", "中潮", "中潮", "小潮", "小潮", "小潮", "長潮", "若潮", "中潮", "中潮", "大潮")
    private val SN = listOf("sp", "sp", "sp", "", "", "", "", "np", "np", "np", "", "", "", "", "sp")
    private fun idx(ld: Int) = if (ld < 1) -1 else (ld - 1) % 15

    fun tideName(dateStr: String, style: String): String {
        val i = idx(lunarDay(dateStr)); if (i < 0) return ""
        // ★ 일본식은 이미 일본말이다. 사전을 거치면 안 된다.
        if (style == "jp") return JP[i]
        if (style == "sn") return if (SN[i] == "sp") t("사리@@사리조금식") else if (SN[i] == "np") t("조금@@사리조금식") else ""
        return t((if (style == "south") SOUTH else WEST)[i])
    }
    // 사리(음력 15·30일)인가 조금(음력 8·23일)인가. 일본식·사리조금식은 그 자리가 이미 그 이름이라 안 붙인다.
    fun tideMark(dateStr: String, style: String): String {
        if (style == "jp" || style == "sn") return ""
        val i = idx(lunarDay(dateStr))
        return if (i == 14) t("사리") else if (i == 7) t("조금") else ""
    }
    val STYLES = listOf("west", "south", "jp", "sn")
    // 배에 정한 방식 → 없으면 쓰는 말 (일본어 jp · 영어·러시아어 sn · 그 밖 west)
    fun tideStyle(boat: JsonObject?): String {
        boat?.s("tideStyle")?.let { if (it in STYLES) return it }
        val l = kr.baetnil.app.I18n.lang()
        return if (l == "ja") "jp" else if (l == "en" || l == "ru") "sn" else "west"
    }
}
