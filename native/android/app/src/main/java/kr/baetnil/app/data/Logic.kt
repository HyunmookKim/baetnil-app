package kr.baetnil.app.data

import kotlinx.serialization.json.*
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.time.temporal.TemporalAdjusters

// ★ 옛 앱 계산을 그대로 옮긴 것 — 오늘 화면·정기점검·문서·적재표가 같이 쓴다.
object Logic {
    // 옛 앱 stockNum — 숫자만 적힌 수량만 센다
    fun stockNum(it: JsonObject): Double? = it.s("qty")?.trim()?.takeIf { Regex("^\\d+(\\.\\d+)?$").matches(it) }?.toDouble()

    data class Low(val it: JsonObject, val have: Double, val need: Double)
    // 옛 앱 stockLow — 최소 수량보다 적은 것, 적은 차례
    fun stockLow(list: List<JsonObject>): List<Low> = list.mapNotNull { o ->
        val min = o.n("min") ?: o.s("min")?.toDoubleOrNull() ?: return@mapNotNull null
        if (min <= 0) return@mapNotNull null
        val n = stockNum(o) ?: return@mapNotNull null
        if (n >= min) null else Low(o, n, min)
    }.sortedWith(compareBy<Low> { it.have }.thenByDescending { it.need - it.have })

    // 옛 앱 addPeriod — d·w 는 날로, m 은 달로
    fun addPeriod(iso: String, n: Int, unit: String): LocalDate? = runCatching {
        val d = LocalDate.parse(iso.take(10))
        when (unit) { "d" -> d.plusDays(n.toLong()); "w" -> d.plusWeeks(n.toLong()); else -> d.plusMonths(n.toLong()) }
    }.getOrNull()

    // 옛 앱 mSoonDays — 비우거나 0 이면 30, 최대 365
    fun soonDays(it: JsonObject): Int = (it.n("soonDays")?.toInt() ?: 0).let { if (it > 0) minOf(365, it) else 30 }

    data class MS(val k: String, val days: Long?, val next: LocalDate?)
    // 옛 앱 mStatus 의 달력 부분 (엔진 시간 부분은 엔진 가동 누계를 옮긴 뒤에 더한다)
    fun mStatus(it: JsonObject): MS {
        val months = it.n("months")?.toInt() ?: it.s("months")?.toIntOrNull() ?: 0
        val last = it.s("lastDate")?.ifBlank { null }
        if (last == null || months <= 0) return MS("none", null, null)
        val nd = addPeriod(last, months, it.s("unit") ?: "m") ?: return MS("none", null, null)
        val days = ChronoUnit.DAYS.between(LocalDate.now(), nd)
        return MS(if (days < 0) "late" else if (days <= soonDays(it)) "soon" else "ok", days, nd)
    }

    // 옛 앱 vdocDue — 만료일 90일 전부터 임박 (d.before 가 있으면 그것)
    fun vdocDue(d: JsonObject): Pair<String, Long>? {
        val s = d.s("expiry")?.take(10) ?: return null
        val b = runCatching { LocalDate.parse(s) }.getOrNull() ?: return null
        val days = ChronoUnit.DAYS.between(LocalDate.now(), b)
        val before = d.n("before")?.takeIf { it > 0 }?.toLong() ?: 90
        return (if (days < 0) "late" else if (days <= before) "soon" else "ok") to days
    }

    // 옛 앱 ckPeriod — 매일·매주(그 주 월요일)·반복 안 함
    fun ckPeriod(cycle: String?): String = when (cycle) {
        "n" -> "fix"
        "w" -> "w" + LocalDate.now().with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        else -> "d" + LocalDate.now()
    }
    // 옛 앱 CK_ORDER — 기본 목록 차례
    val CK_ORDER = listOf("kl1", "kl2", "kl3")
    fun ckLists(all: List<JsonObject>): List<JsonObject> = all.filter { it.s("typ") == "list" }
        .withIndex().sortedWith(compareBy<IndexedValue<JsonObject>> { v -> CK_ORDER.indexOf(v.value.s("id")).let { if (it < 0) CK_ORDER.size else it } }.thenBy { it.index })
        .map { it.value }
    fun ckItems(all: List<JsonObject>, listId: String) = all.filter { it.s("typ") != "list" && it.s("list") == listId }
}
