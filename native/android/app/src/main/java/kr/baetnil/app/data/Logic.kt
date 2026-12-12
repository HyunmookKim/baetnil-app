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

    // ── 엔진 시간 (옛 앱 runOn · runAt · runMins · voyDay · voyOutMs · engHoursSince · engineHours)
    data class VR(val voy: List<JsonObject> = emptyList(), val runs: List<JsonObject> = emptyList())
    // 지금 배의 항해일지 · 엔진 가동 — Shell 이 늘 채워 둔다 (정기점검 상태 · 오늘 화면 · 달력이 같이 읽는다)
    val vrFlow = kotlinx.coroutines.flow.MutableStateFlow(VR())
    private val DAY = Regex("^\\d{4}-\\d{2}-\\d{2}$")
    private val HM = Regex("^\\d{2}:\\d{2}$")
    fun isDay(s: String?) = s != null && DAY.matches(s)
    // 옛 앱 hm — 「9:5」·「9시 5」 를 「09:05」 로. 못 읽으면 받은 그대로
    fun hm(v: String?): String {
        val m = Regex("^(\\d{1,2})\\s*[:시]?\\s*(\\d{1,2})$").find((v ?: "").trim()) ?: return v ?: ""
        val h = minOf(23, m.groupValues[1].toInt()); val mi = minOf(59, m.groupValues[2].toInt())
        return "%02d:%02d".format(java.util.Locale.US, h, mi)
    }
    // 옛 앱 parseFloat — 앞에 붙은 숫자만 읽는다
    fun pf(o: JsonObject?, k: String): Double? {
        val p = o?.get(k) as? JsonPrimitive ?: return null
        if (p is JsonNull) return null
        p.doubleOrNull?.let { return if (it.isFinite()) it else null }
        return Regex("^[+-]?(\\d+\\.?\\d*|\\.\\d+)([eE][+-]?\\d+)?").find(p.content.trim())?.value?.toDoubleOrNull()
    }
    // 옛 앱 parseInt
    fun pi(o: JsonObject?, k: String): Int? = pf(o, k)?.let { if (it < 0) kotlin.math.ceil(it).toInt() else kotlin.math.floor(it).toInt() }
    // 날짜·시각 → 때(ms). 이 기기의 시간대로 (옛 앱 new Date(d + 'T' + t + ':00'))
    fun ms(d: String, tm: String): Long? = runCatching {
        java.time.LocalDateTime.parse(d + "T" + tm + ":00").atZone(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
    }.getOrNull()
    fun runOn(r: JsonObject?) = r?.b("on") == true
    // 옛 앱 runAt — 켠 때 · 끈 때를 진짜 시각으로
    fun runAt(date: String?, time: String?): Long? {
        val d = date ?: ""; val t2 = hm(time ?: "")
        if (!DAY.matches(d) || !HM.matches(t2)) return null
        return ms(d, t2)
    }
    // 옛 앱 runMins — 돌고 있으면 지금까지, 껐으면 켠 때~끈 때
    fun runMins(r: JsonObject?, now: Long = System.currentTimeMillis()): Long? {
        val a = runAt(r?.s("date"), r?.s("time")) ?: return null
        if (runOn(r)) return maxOf(0L, Math.round((now - a) / 60000.0))
        val b = runAt(r?.s("endDate")?.ifEmpty { null } ?: r?.s("date"), r?.s("endTime")) ?: return null
        var m = Math.round((b - a) / 60000.0)
        if (m < 0 && r?.s("endDate").isNullOrEmpty()) m += 1440
        return if (m >= 0) m else null
    }
    // 옛 앱 voyDay · voyOutMs
    fun voyDay(v: String?): String = (v ?: "").trim().let { if (DAY.matches(it)) it else "" }
    fun voyOutMs(v: JsonObject?): Long? {
        if (v == null || voyDay(v.s("date")).isEmpty() || (v.s("timeOut") ?: "").trim().isEmpty()) return null
        val t2 = hm(v.s("timeOut")); if (t2.isEmpty()) return null
        return ms(voyDay(v.s("date")), t2)
    }
    data class EH(val total: Double, val voyage: Double, val run: Double)
    // 옛 앱 engineHours — 항해일지 엔진 시간 + 엔진만 가동 (돌고 있는 것도 지금까지 센다)
    fun engineHours(vr: VR, now: Long = System.currentTimeMillis()): EH {
        val v = vr.voy.sumOf { pf(it, "engineH") ?: 0.0 }
        val r = vr.runs.sumOf { x -> if (runOn(x)) (runMins(x, now) ?: 0L) / 60.0 else pf(x, "hours") ?: 0.0 }
        return EH(v + r, v, r)
    }
    // 옛 앱 engHoursSince — 그날(완료 처리를 누른 날이면 누른 때) 뒤로 엔진을 몇 시간 돌렸나
    fun engHoursSince(vr: VR, dayISO: String?, atMs: Long?): Double? {
        val day = (dayISO ?: "").take(10)
        if (!DAY.matches(day)) return null
        val gn = ms(day, "00:00") ?: return null
        var from = gn
        if (atMs != null && atMs >= gn && atMs < gn + 86_400_000L) from = atMs
        var h = 0.0
        vr.voy.forEach { v ->
            val d = voyDay(v.s("date")); if (d.isEmpty()) return@forEach
            val out = voyOutMs(v) ?: ms(d, "00:00") ?: return@forEach
            if (out >= from) h += pf(v, "engineH") ?: 0.0
        }
        vr.runs.forEach { r ->
            val date = r.s("date") ?: ""
            val nal = if (DAY.matches(date)) ms(date, "00:00") else null
            val a = runAt(r.s("date"), r.s("time")) ?: nal ?: return@forEach
            if (a < from) return@forEach
            h += if (runOn(r)) (runMins(r) ?: 0L) / 60.0 else pf(r, "hours") ?: 0.0
        }
        return Math.round(h * 10) / 10.0
    }
    // 옛 앱 mHoursUsed · mHourLeft · mHasMonths
    fun mHoursUsed(it: JsonObject, vr: VR): Double? =
        if (!it.s("lastDate").isNullOrEmpty()) engHoursSince(vr, it.s("lastDate"), pf(it, "lastAt")?.toLong()) else null
    fun mHourLeft(it: JsonObject, vr: VR): Double? {
        val per = pf(it, "hrs") ?: return null
        if (!(per > 0)) return null
        val used = mHoursUsed(it, vr) ?: return null
        return per - used
    }
    fun mHasMonths(it: JsonObject): Boolean = (pi(it, "months") ?: 0) > 0

    data class MS(val k: String, val days: Long?, val next: LocalDate?, val hrsLeft: Double? = null, val text: String = "")
    // 옛 앱 mStatus — 달력과 엔진 시간, 먼저 오는 쪽. 글자(t)까지 여기서 짓는다
    fun mStatus(it: JsonObject, vr: VR = VR()): MS {
        val ts = { k: String, n: Long -> kr.baetnil.app.I18n.tsub(k, mapOf("n" to n)) }
        val hl = mHourLeft(it, vr)
        val last = it.s("lastDate")?.ifEmpty { null }
        if ((last == null || !mHasMonths(it)) && hl == null) return MS("none", null, null, text = kr.baetnil.app.t("미기록"))
        var days: Long? = null; var nd: LocalDate? = null
        if (last != null && mHasMonths(it)) {
            nd = addPeriod(last, pi(it, "months") ?: 0, it.s("unit")?.ifEmpty { null } ?: "m")
            // 옛 앱 Math.floor((nd - new Date())/864e5) — nd 는 그날 0시
            nd?.let { x -> days = Math.floorDiv(x.atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli() - System.currentTimeMillis(), 86_400_000L) }
        }
        if (days == null) {
            val h = hl!!
            if (h < 0) return MS("late", null, null, h, ts("{n}시간 지남", Math.round(-h)))
            if (h <= 20) return MS("soon", null, null, h, ts("{n}시간 남음", Math.round(h)))
            return MS("ok", null, null, h, ts("{n}시간 남음", Math.round(h)))
        }
        val d = days!!
        val cal = if (d < 0) MS("late", d, nd, text = ts("{n}일 지남", -d))
            else if (d <= soonDays(it)) MS("soon", d, nd, text = ts("{n}일 남음", d))
            else MS("ok", d, nd, text = ts("{n}일 남음", d))
        if (hl == null) return cal
        val tm = if (hl < 0) MS("late", d, nd, hl, ts("{n}시간 지남", Math.round(-hl)))
            else if (hl <= 20) MS("soon", d, nd, hl, ts("{n}시간 남음", Math.round(hl)))
            else MS("ok", d, nd, hl, ts("{n}시간 남음", Math.round(hl)))
        val rank = mapOf("late" to 0, "soon" to 1, "ok" to 2, "none" to 3)
        if (rank[tm.k] != rank[cal.k]) return if (rank[tm.k]!! < rank[cal.k]!!) tm else cal
        return if (hl <= d) tm else cal
    }

    // 소수 한 자리 — 옛 앱 Math.round(x*10)/10 를 글로 (정수면 소수점 없이)
    fun n1(x: Double): String { val r = Math.round(x * 10) / 10.0; return if (r % 1.0 == 0.0) r.toLong().toString() else r.toString() }

    // 옛 앱 durText — 0.8 시간은 48분
    fun durText(h: Double?): String {
        if (h == null || !h.isFinite() || h < 0) return ""
        val m = Math.round(h * 60)
        val hh = m / 60; val mm = m % 60
        return if (hh > 0 && mm > 0) kr.baetnil.app.I18n.tsub("{h}시간 {m}분", mapOf("h" to hh, "m" to mm))
            else if (hh > 0) kr.baetnil.app.I18n.tsub("{h}시간", mapOf("h" to hh))
            else kr.baetnil.app.I18n.tsub("{m}분", mapOf("m" to mm))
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
