package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 옛 앱 항해일지 출발 · 도착 칸 (legRow 43297 · departNow · arriveNow · voyResume · voyDateIn · voyTime ·
//   wxLine · wxCapture · posLine · posHere · posStampTime · posPick · posClear · sailHours · engineHoursFromLogs) 그대로.
//   칸 안 맨 위 「지금 출발 / 지금 도착 (시각·위치·날씨)」 — 이미 시각을 적었으면 안 내민다(덮어쓸 일이 없어야 한다).
//   도착을 누른 뒤 오늘 도착한 것이면 「다시 시작」. 도착 시각이 있으면 도착 날짜 칸(며칠짜리 항해).
//   날씨 한 줄 + [날씨 불러오기 / 새로고침], 좌표 한 줄 + [지금 여기 / 다시] · [지도에서] · [삭제].
//   중간 기록(log:<번호>)도 같은 날씨 · 좌표 줄을 쓴다 (옛 logRows · posOf · posPut · wxCapture 의 log: 갈래).
object Leg {
    private fun hm(s: String?): java.time.LocalTime? =
        Regex("^(\\d{1,2}):(\\d{2})").find((s ?: "").trim())?.let { runCatching { java.time.LocalTime.of(it.groupValues[1].toInt(), it.groupValues[2].toInt()) }.getOrNull() }
    private fun day(s: String?): java.time.LocalDate? = (s ?: "").trim().take(10).takeIf { it.length == 10 }?.let { runCatching { java.time.LocalDate.parse(it) }.getOrNull() }
    private val z get() = java.time.ZoneId.systemDefault()
    fun outMs(o: JsonObject): Long? { val d = day(o.s("date")) ?: return null; val t0 = hm(o.s("timeOut")) ?: return null; return d.atTime(t0).atZone(z).toInstant().toEpochMilli() }
    // 옛 voyInMs
    fun inMs(o: JsonObject): Long? {
        val d = day(o.s("date")) ?: return null
        val tin = hm(o.s("timeIn")) ?: return null
        val a = outMs(o)
        day(o.s("dateIn"))?.let { di -> val x = di.atTime(tin).atZone(z).toInstant().toEpochMilli(); if (a == null || x >= a) return x }
        val x = d.atTime(tin).atZone(z).toInstant().toEpochMilli()
        return if (a != null && x < a) x + 86_400_000L else x      // 자정을 넘긴 항해
    }
    fun multiDay(o: JsonObject): Boolean { val di = day(o.s("dateIn")); return di != null && di != day(o.s("date")) }
    private fun r1(v: Double) = Math.round(v * 10) / 10.0
    // 옛 sailHours
    fun sailHours(o: JsonObject): Double? {
        if (multiDay(o)) { val a = outMs(o); val b = inMs(o); if (a != null && b != null && b >= a) return r1((b - a) / 3_600_000.0) }
        val a = hm(o.s("timeOut")) ?: return null; val b = hm(o.s("timeIn")) ?: return null
        var d = (b.toSecondOfDay() - a.toSecondOfDay()) / 3600.0
        if (d < 0) d += 24
        return r1(d)
    }
    // ── 중간 기록 (옛 LOG_KINDS_COMMON · LOG_KINDS_BY_TYPE · SAIL_ENGINE · logEngine · logKinds · isFishing)
    private val LOG_COMMON = listOf("엔진ON", "엔진OFF", "기항", "묘박", "급유", "고장", "관측", "기타")
    private val LOG_BY_TYPE = mapOf("sail" to listOf("세일 올림", "세일 내림", "리프"), "power" to emptyList(),
        "fishing" to listOf("포인트", "투망", "양망", "어군탐지"), "other" to emptyList())
    // 세일을 올리면 엔진을 끈 것으로, 내리면 켠 것으로 본다 (짐작일 뿐이라 기록마다 직접 켬/끔/그대로를 고를 수 있다)
    val SAIL_ENGINE = mapOf("세일 올림" to "엔진OFF", "세일 내림" to "엔진ON")
    fun logEngine(g: JsonObject?): String {
        if (g == null) return "keep"
        g.s("eng")?.let { if (it == "on" || it == "off" || it == "keep") return it }   // 직접 정한 값이 먼저
        val k = g.s("kind")
        if (k == "엔진ON") return "on"; if (k == "엔진OFF") return "off"
        return when (SAIL_ENGINE[k]) { "엔진ON" -> "on"; "엔진OFF" -> "off"; else -> "keep" }
    }
    // 옛 boatType — 배 종류 (MAINT_BY_TYPE 에 없는 종류는 other)
    fun boatType(b: JsonObject?): String = typeBase(b?.s("type")).let { if (it in setOf("sail", "power", "fishing")) it else "other" }
    fun logKinds(b: JsonObject?) = (LOG_BY_TYPE[boatType(b)] ?: emptyList()) + LOG_COMMON
    fun logs(o: JsonObject) = o.arr("logs").mapNotNull { it as? JsonObject }
    fun logOf(o: JsonObject, id: String) = logs(o).firstOrNull { it.s("id") == id }
    fun putLog(o: JsonObject, id: String, f: (JsonObject) -> JsonObject): JsonObject =
        JsonObject(o + ("logs" to JsonArray(o.arr("logs").map { e -> val g = e as? JsonObject; if (g != null && g.s("id") == id) f(g) else e })))
    fun isLog(slot: String) = slot.startsWith("log:")
    private fun lid(slot: String) = slot.removePrefix("log:")
    // 옛 voyLogMs — 중간 기록이 실제로 언제였나 (며칠짜리 항해). 기록을 만든 때(id 앞자리)에 가장 가까운 날을 고른다
    fun logMs(o: JsonObject, g: JsonObject?, after: Long? = null): Long? {
        val a = outMs(o) ?: return null; val b = inMs(o)
        val tm = hm(g?.s("time")) ?: return null
        val made = Regex("^(\\d{12,14})").find(g?.s("id") ?: "")?.groupValues?.get(1)?.toLongOrNull()
        val d0 = java.time.Instant.ofEpochMilli(a).atZone(z).toLocalDate()
        val days = Math.ceil(((b ?: a) - d0.atStartOfDay(z).toInstant().toEpochMilli()) / 86_400_000.0).toInt() + 1
        var best: Long? = null
        for (k in 0..days) {
            val x = d0.plusDays(k.toLong()).atTime(tm).atZone(z).toInstant().toEpochMilli()
            if (x < a || (b != null && x > b)) continue
            if (made != null && made > 0) { if (best == null || Math.abs(x - made) < Math.abs(best - made)) best = x }
            else if (after == null || x >= after) { best = x; break }
        }
        return best
    }
    // 옛 engineHoursFromLogs — 중간 기록의 엔진ON/OFF(세일 올림·내림 포함)로 켠 시간을 더한다. 아무 기록도 없으면 내내 켠 것으로 본다
    fun engineHours(o: JsonObject): Double? {
        if (multiDay(o)) {
            // 옛 engineHoursMultiDay — 셈은 같고 시각 대신 진짜 때(ms)로 센다
            val a = outMs(o) ?: return null; val b = inMs(o) ?: return null
            if (b < a) return null
            var prev = a
            val evs = logs(o).map { it to logEngine(it) }.filter { it.second != "keep" }.mapNotNull { (g, e) ->
                val ms = logMs(o, g, prev); if (ms != null) prev = ms
                ms?.let { it to (e == "on") } }.sortedBy { it.first }
            var on = true; var last = a; var total = 0L
            evs.forEach { (tt, e) -> if (on) total += tt - last; on = e; last = tt }
            if (on) total += b - last
            return r1(maxOf(0.0, minOf((b - a).toDouble(), total.toDouble()) / 3_600_000.0))
        }
        val a = hm(o.s("timeOut"))?.toSecondOfDay()?.div(3600.0) ?: return null
        val b0 = hm(o.s("timeIn"))?.toSecondOfDay()?.div(3600.0) ?: return null
        val end = if (b0 < a) b0 + 24 else b0
        val evs = logs(o).mapNotNull { g ->
            val e = logEngine(g); if (e == "keep") return@mapNotNull null      // 엔진을 건드리지 않은 기록은 넘긴다
            var tt = hm(g.s("time"))?.toSecondOfDay()?.div(3600.0) ?: return@mapNotNull null
            if (tt < a) tt += 24                                                 // 자정 넘김
            maxOf(a, minOf(end, tt)) to (e == "on")
        }.sortedBy { it.first }
        var on = true; var last = a; var total = 0.0                             // 출발 시점에는 켜 놓고 나간다
        evs.forEach { (tt, e) -> if (on) total += tt - last; on = e; last = tt }
        if (on) total += end - last
        return r1(maxOf(0.0, minOf(end - a, total)))
    }
    // 옛 navEngine — 엔진ON/OFF 표시(세일 올림 · 내림은 빼고)로 잰 엔진 시간. 도착도 없고 표시도 없으면 잴 수 없다
    data class NavEng(val h: Double, val marks: Int)
    fun navEngine(o: JsonObject): NavEng? {
        val t0 = outMs(o) ?: return null; val t1 = inMs(o)
        val md = multiDay(o)
        val marks = logs(o).filter { it.s("kind") == "엔진ON" || it.s("kind") == "엔진OFF" }.mapNotNull { g ->
            val ms = if (md) logMs(o, g) else { val d = day(o.s("date")); val tm = hm(g.s("time")); if (d == null || tm == null) null else d.atTime(tm).atZone(z).toInstant().toEpochMilli() }
            ms?.takeIf { it >= t0 }?.let { it to (g.s("kind") == "엔진ON") }
        }.sortedBy { it.first }
        val end = t1?.takeIf { it > t0 }
        if (end == null && marks.isEmpty()) return null
        var on = true; var from = t0; var ms = 0L                // 출발 = 엔진 ON
        marks.forEach { (tt, mOn) -> if (on && !mOn) { ms += tt - from; on = false } else if (!on && mOn) { from = tt; on = true } }
        if (on) { if (end == null) return null; ms += end - from }   // 아직 항해 중 — 확정할 수 없다
        return NavEng(ms / 3_600_000.0, marks.size)
    }
    fun withHours(o: JsonObject): JsonObject {
        val m = o.toMutableMap()
        sailHours(o)?.let { m["hours"] = JsonPrimitive(it) }
        engineHours(o)?.let { m["engineH"] = JsonPrimitive(it) }
        return JsonObject(m)
    }
    fun posKey(slot: String) = if (slot == "out") "posOut" else "posIn"
    fun wxKey(slot: String) = if (slot == "out") "wxOut" else "wxIn"
    fun timeKey(slot: String) = if (slot == "out") "timeOut" else "timeIn"
    fun nowHm(): String = java.time.LocalTime.now().let { "%02d:%02d".format(it.hour, it.minute) }
    // 자리마다 읽고 쓰는 문 하나 (옛 posOf · posPut) — 중간 기록이면 그 기록 안
    fun timeOf(o: JsonObject, slot: String): String = (if (isLog(slot)) logOf(o, lid(slot))?.s("time") else o.s(timeKey(slot))) ?: ""
    fun putTime(o: JsonObject, slot: String, v: String): JsonObject =
        if (isLog(slot)) putLog(o, lid(slot)) { JsonObject(it + ("time" to JsonPrimitive(v))) } else JsonObject(o + (timeKey(slot) to JsonPrimitive(v)))
    fun wxOf(o: JsonObject, slot: String): JsonElement? = if (isLog(slot)) logOf(o, lid(slot))?.get("wx") else o[wxKey(slot)]
    fun putWx(o: JsonObject, slot: String, v: JsonElement): JsonObject =
        if (isLog(slot)) putLog(o, lid(slot)) { JsonObject(it + ("wx" to v)) } else JsonObject(o + (wxKey(slot) to v))
    fun putPos(o: JsonObject, slot: String, v: JsonElement): JsonObject =
        if (isLog(slot)) putLog(o, lid(slot)) { JsonObject(it + ("pos" to v)) } else JsonObject(o + (posKey(slot) to v))
    fun pos(o: JsonObject, slot: String): JsonObject? = (if (isLog(slot)) logOf(o, lid(slot))?.get("pos") else o[posKey(slot)])
        .let { it as? JsonObject }?.takeIf { it.n("lat") != null && it.n("lon") != null }
    fun fmtWhen(ts: Long): String = java.time.Instant.ofEpochMilli(ts).atZone(z).toLocalDateTime().let {
        "%04d-%02d-%02d %02d:%02d".format(it.year, it.monthValue, it.dayOfMonth, it.hour, it.minute) }
    fun numS(v: Double) = if (v % 1.0 == 0.0) v.toLong().toString() else v.toString()

    // 옛 wxCapture — 좌표가 있으면 그 자리, 없으면 보던 날씨 지점의 그 시각 예보 (바람 · 돌풍 · 파고 · 조위 · 기온)
    suspend fun capture(o: JsonObject, slot: String): JsonElement {
        val p = pos(o, slot)
        val cur = Spots.cur()
        val src: Triple<Double, Double, Pair<String, Int>> = when {
            p != null -> Triple(p.n("lat")!!, p.n("lon")!!, "" to 1)
            cur?.n("lat") != null && cur.n("lon") != null -> Triple(cur.n("lat")!!, cur.n("lon")!!, (cur.s("name") ?: "") to 0)
            else -> { Say.tell(t("날씨 지점이 설정되지 않았습니다. 날씨 탭에서 지점을 먼저 지정해 주세요.")); return wxOf(o, slot) ?: JsonNull }
        }
        // ★ 도착은 도착 날짜로, 며칠짜리 항해의 중간 기록은 그 기록의 날로 (옛 wxCapture 5.24)
        val ts = when {
            slot == "in" -> inMs(o)
            isLog(slot) && multiDay(o) -> logMs(o, logOf(o, lid(slot)))
            isLog(slot) -> { val d = day(o.s("date")); val tm = hm(logOf(o, lid(slot))?.s("time")); if (d == null || tm == null) null else d.atTime(tm).atZone(z).toInstant().toEpochMilli() }
            else -> outMs(o)
        }
        if (ts == null) return buildJsonObject { put("text", t("시각을 먼저 입력해 주세요")); put("at", ""); put("spot", "") }
        return try {
            val d = Wx.atPoint(src.first, src.second) ?: throw Exception(t("인터넷 확인"))
            val w = d["w"] as? JsonObject; val m = d["m"] as? JsonObject
            val i = Wx.hourIndex(w, ts)
            if (i < 0) throw Exception(t("해당 시각의 예보 자료가 없습니다"))
            val dir = Wx.hourVal(w, "wind_direction_10m", i)
            val kt = Wx.hourVal(w, "wind_speed_10m", i)?.let { Math.round(it).toDouble() }
            val gust = Wx.hourVal(w, "wind_gusts_10m", i)?.let { Math.round(it).toDouble() }
            val temp = Wx.hourVal(w, "temperature_2m", i)?.let { Math.round(it).toDouble() }
            val j = Wx.hourIndex(m, ts)
            val wave = if (j >= 0) Wx.hourVal(m, "wave_height", j) else null
            val ta = runCatching { Berth.tideAtPlace(src.first, src.second, ts) }.getOrNull()
            val tide = ta?.let { Math.round(it.v * 100).toDouble() }
            val parts = ArrayList<String>()
            if (kt != null) parts.add((if (dir != null) dirName(dir) else "") + " " + numS(kt) + "kt" + (gust?.let { I18n.tsub("(돌풍 {n})", mapOf("n" to numS(it))) } ?: ""))
            if (wave != null) parts.add(I18n.tsub("파고 {n}m", mapOf("n" to "%.1f".format(java.util.Locale.US, wave))))
            if (tide != null) parts.add(I18n.tsub("조위 {n}cm", mapOf("n" to numS(tide))))
            if (temp != null) parts.add(numS(temp) + "℃")
            buildJsonObject {
                put("text", parts.joinToString(" · ").ifEmpty { t("자료 없음") }); put("at", fmtWhen(ts)); put("spot", src.third.first)
                put("pos", src.third.second); put("lat", src.first); put("lon", src.second)
                dir?.let { put("dir", it) }; kt?.let { put("kt", it) }; gust?.let { put("gust", it) }; wave?.let { put("wave", it) }
                tide?.let { put("tide", it) }; temp?.let { put("temp", it) }; put("tideSpot", ta?.spot ?: "")
            }
        } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) {
            buildJsonObject { put("text", I18n.tsub("불러오지 못함: {why}", mapOf("why" to (e.message ?: t("인터넷 확인"))))); put("at", ""); put("spot", "") }
        }
    }
}

// ★ 옛 addVoyage · planStart — 「+ 기록」(지금 나간다)이나 「출항했습니다」 를 누르면 출발 위치를 먼저 잡고(실패해도 조용히),
//   그 좌표로 출항 시각 날씨를 받는다: posHere('wxOut', id, true, () => wxCapture('wxOut', id)).
//   기록 창의 출발 칸(LegBox)이 이 항해 번호를 보면 그 일을 한다.
object LegAuto { val want = kotlinx.coroutines.flow.MutableStateFlow<String?>(null) }
// 옛 trkempty 「현재 위치를 출발 위치로 설정」 — posHere('wxOut') (조용하지 않게: 비어 있으면 출발 시각도, 날씨도). 출발 칸이 이 항해 번호를 보면 그 일을 한다
object LegHere { val want = kotlinx.coroutines.flow.MutableStateFlow<String?>(null) }

// 옛 fmtDeg — N 34°44.123'
private fun fmtDeg(v: Double, ns: Pair<String, String>): String {
    val d = Math.floor(Math.abs(v)).toInt(); val m = (Math.abs(v) - d) * 60
    return (if (v < 0) ns.second else ns.first) + " " + d + "°" + "%.3f".format(java.util.Locale.US, m) + "'"
}

/** 출발(slot "out") · 도착("in") 칸에 딸린 것. 기록 창(Recs)이 시각 칸 바로 밑에 그린다 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun LegBox(o: JsonObject, slot: String, edit: Boolean, tail: (@Composable () -> Unit)? = null, set: (JsonObject) -> Unit) {
    val scope = rememberCoroutineScope()
    val look = lookOf(Store.theme.collectAsState().value)
    val grey = OldColor.of(0x7B8794, look)
    val log = Leg.isLog(slot)
    val fix = rememberFix(if (log) "항해일지 중간 기록 위치" else if (slot == "out") "항해일지 출발 위치" else "항해일지 도착 위치")
    var pick by remember { mutableStateOf(false) }
    val cur = rememberUpdatedState(o)
    // 그 자리 날씨를 받아 넣는다 — 받는 동안 「불러오는 중…」
    fun wx(x: JsonObject) = scope.launch {
        set(Leg.putWx(x, slot, buildJsonObject { put("text", t("불러오는 중…")); put("at", ""); put("spot", "") }))
        val w = Leg.capture(x, slot)
        val y = Leg.putWx(cur.value, slot, w); set(y); kr.baetnil.app.Trk.saveVoyage(y)
    }
    // 옛 posHere — quiet 는 앱이 스스로 부른 것(출항 · 입항 단추). 아니면 비어 있는 시각을 지금으로 넣고 날씨도 받는다
    fun here(x0: JsonObject, quiet: Boolean, after: ((JsonObject) -> Unit)? = null) {
        if (!edit) { after?.invoke(x0); return }
        fix(quiet, 10_000L) { ll ->
            val x = cur.value
            if (ll == null) {
                if (!quiet) Say.tell(t("위치를 가져오지 못했습니다.\n설정에서 위치 권한을 허용해 주세요."), kind = "bad")
                after?.invoke(x)
            } else {
                val at = buildJsonObject { put("lat", fix5(ll.lat)); put("lon", fix5(ll.lon)); put("acc", JsonNull) }
                var y = JsonObject(Leg.putPos(x, slot, at) + ("seed" to JsonPrimitive(false)))
                var stamped = ""
                // 옛 posStampTime — 비어 있는 시각을 지금으로 (중간 기록이면 그 기록의 시각), 항해 · 엔진 시간도 다시
                if (!quiet && Leg.timeOf(y, slot).isBlank()) { stamped = Leg.nowHm(); y = Leg.withHours(Leg.putTime(y, slot, stamped)) }
                set(y); kr.baetnil.app.Trk.saveVoyage(y)
                if (stamped.isNotEmpty()) {
                    wx(y)
                    Say.tell(I18n.tsub("{what} 시각도 {t}로 함께 입력했습니다.", mapOf("what" to t(if (log) "중간 기록" else if (slot == "out") "출발" else "도착"), "t" to stamped)), kind = "good")
                }
                after?.invoke(y)
            }
        }
    }
    val time = Leg.timeOf(o, slot).trim()
    val auto by LegAuto.want.collectAsState()
    LaunchedEffect(auto) {
        if (slot == "out" && auto != null && auto == o.s("id")) { LegAuto.want.value = null; here(cur.value, true) { y -> wx(y) } }
    }
    val hereWant by LegHere.want.collectAsState()
    LaunchedEffect(hereWant) {
        if (slot == "out" && hereWant != null && hereWant == o.s("id")) { LegHere.want.value = null; here(cur.value, false) }
    }
    // 옛 voyTime — 시각을 넣고, 도착 시각이면 그것이 도착(저장하면 항적이 멈춘다), 항해 · 엔진 시간을 다시, 비우면 그 자리 날씨를 지운다
    fun voyTime(v: String) {
        var x = Leg.withHours(JsonObject(cur.value + mapOf(Leg.timeKey(slot) to JsonPrimitive(v), "seed" to JsonPrimitive(false))))
        if (v.isEmpty()) x = JsonObject(x + (Leg.wxKey(slot) to JsonNull))
        set(x); kr.baetnil.app.Trk.saveVoyage(x)
        if (v.isNotEmpty()) wx(x)
    }
    // 옛 .legc{margin 12 10 · 모서리 12 · 바탕 rgba(12,30,48,.55) · 선 #1e4060 · 왼쪽 5 (.out #4ade80 · .in #ff5a3c) · 안 2 10 8}
    val cardSh = androidx.compose.foundation.shape.RoundedCornerShape(12.dp)
    val band = OldColor.of(if (slot == "out") 0x4ADE80 else 0xFF5A3C, look)
    val cardMod = if (log) Modifier else Modifier.padding(horizontal = 10.dp, vertical = 12.dp).fillMaxWidth().clip(cardSh)
        .background(OldColor.of(0x0C1E30, 0.55, look)).border(1.dp, OldColor.of(0x1E4060, look), cardSh)
        .drawBehind { drawRect(band, size = androidx.compose.ui.geometry.Size(5.dp.toPx(), size.height)) }
        .padding(start = 15.dp, end = 10.dp, top = 2.dp, bottom = 8.dp)
    Column(cardMod, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        // 옛 .legh — ● 출발 / ● 도착 (16 · 800 · #DFE6EE), 보기 전용이면 오른쪽 .lsub 시각(11.5 · 500 · #7b8794)
        if (!log) Row(Modifier.fillMaxWidth().padding(start = 2.dp, end = 2.dp, top = 9.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.size(11.dp).clip(androidx.compose.foundation.shape.CircleShape).background(band))
            Text(t(if (slot == "out") "출발" else "도착"), Modifier.weight(1f), fontSize = 16.sp, fontWeight = FontWeight.ExtraBold, color = OldColor.of(0xDFE6EE, look))
            if (!edit) {
                val multi = if (slot == "in" && Leg.multiDay(o)) (o.s("dateIn") ?: "").take(10) + " " else ""
                Text(multi + (if (time.isEmpty()) t("시각 없음") else Logic.hm(time)), fontSize = 11.5.sp, fontWeight = FontWeight.Medium, color = grey)
            }
        }
        // 「한 번에」 단추 — 칸 안 맨 위. 이미 적어 둔 시각이 있으면 안 내민다
        if (!log && edit && time.isEmpty()) OkButton({
            val now = Leg.nowHm()
            if (slot == "out") {
                // 옛 departNow — 시각을 넣고, 위치를 잡고, 그 좌표로 날씨, 그리고 항적
                val x = JsonObject(o + mapOf("timeOut" to JsonPrimitive(now), "seed" to JsonPrimitive(false)))
                set(x); kr.baetnil.app.Trk.saveVoyage(x)
                here(x, true) { y -> wx(y) }
                x.s("id")?.let { kr.baetnil.app.Trk.startSay(it) }
            } else {
                // 옛 arriveNow — 도착 시각 · 오늘 날짜 · 항해 시간 · 엔진 시간, 그리고 위치 · 날씨 (저장하면 항적이 멈추고 도착 뒤 점이 잘린다)
                val x = Leg.withHours(JsonObject(o + mapOf("timeIn" to JsonPrimitive(now), "dateIn" to JsonPrimitive(today()), "seed" to JsonPrimitive(false))))
                set(x); kr.baetnil.app.Trk.saveVoyage(x)
                val sh = Leg.sailHours(x); val eh = Leg.engineHours(x)
                if (sh != null && eh != null) Say.tell(I18n.tsub("항해 {a} · 엔진 {b}을 입력했습니다. 다르면 아래 칸에서 수정해 주세요.",
                    mapOf("a" to Logic.durText(sh).ifEmpty { t("0분") }, "b" to Logic.durText(eh).ifEmpty { t("0분") })), kind = "good")
                here(x, true) { y -> wx(y) }
                kr.baetnil.app.Rate.soon()   // ★ 옛 5.46 — 항해를 마친 때가 스토어 평가를 물을 자연스러운 때다
            }
        }, Modifier.fillMaxWidth()) { Text(t(if (slot == "out") "지금 출발 (시각·위치·날씨)" else "지금 도착 (시각·위치·날씨)")) }
        // 옛 voyCanResume · voyResume — 오늘 도착한 것이면 도착을 되돌리고 항적을 다시 켠다
        if (slot == "in" && edit && time.isNotEmpty() && !Ride.isPlan(o) && (o.s("dateIn")?.ifBlank { null } ?: o.s("date"))?.take(10) == today())
            PlainButton({
                val x = JsonObject(o + mapOf("timeIn" to JsonPrimitive(""), "posIn" to JsonNull, "wxIn" to JsonNull, "seed" to JsonPrimitive(false)) - "dateIn")
                set(x); kr.baetnil.app.Trk.saveVoyage(x); x.s("id")?.let { kr.baetnil.app.Trk.startSay(it) }
            }, Modifier.fillMaxWidth()) { Text(t("다시 시작")) }
        // 옛 legRow — .mrrow [지명 칸(flex 1)] [시각 칸 hmField] (이름표 없음)
        if (!log) {
            val pk = if (slot == "out") "from" else "to"
            MrRow("") {
                if (edit) {
                    MrInput(o.s(pk) ?: "", { v -> set(JsonObject(cur.value + mapOf(pk to JsonPrimitive(v), "seed" to JsonPrimitive(false)))) }, Modifier.weight(1f).widthIn(min = 60.dp), true, t("지명"))
                    RecHm(time) { v -> voyTime(v) }
                } else {
                    Text(o.s(pk)?.ifEmpty { null } ?: "—", Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, look))
                    Text(if (time.isEmpty()) "—" else Logic.hm(time), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, look))
                }
            }
        }
        // 옛 voyDateIn — 도착 날짜 (며칠짜리 항해). 도착 시각이 있을 때만
        if (slot == "in" && edit && time.isNotEmpty()) {
            val di = (o.s("dateIn")?.ifBlank { null } ?: o.s("date") ?: "").take(10)
            // 옛 .mrrow — .mrlbl 「날짜」 · 날짜 칸
            MrRow(t("날짜")) {
                // 옛 input[type=date] onchange="voyDateIn(this.value)"
                RecDate(di) { d ->
                    if ((o.s("date") ?: "").take(10).let { it.isNotEmpty() && d < it }) { Say.tell(t("도착 날짜가 출발 날짜보다 앞입니다."), kind = "bad") }
                    else {
                        val x = Leg.withHours(JsonObject(cur.value + mapOf("dateIn" to JsonPrimitive(d), "seed" to JsonPrimitive(false))))
                        set(x); kr.baetnil.app.Trk.saveVoyage(x); wx(x)
                    }
                }
                Spacer(Modifier.weight(1f))
            }
        }
        // 옛 voyGaugeRow — 계기판 게이지를 보는 배: 출항 · 입항 때 눈금을 누른다 (한 번 누르면 끝)
        if (!log) VoyGaugeRow(o, slot, edit)
        // 옛 wxLine — .posrow(12px #B9C6D2 · 사이 6 · 아래 8): 굵은 #dfe6ee 날씨 · 흐린 「 · 시각 · {곳} 예보」 · .minib.grn [날씨 불러오기 / 새로고침]
        val w = Leg.wxOf(o, slot) as? JsonObject
        val wt = Oth.wxText(Leg.wxOf(o, slot))
        val posTxt = OldColor.of(0xB9C6D2, look)
        FlowRow(Modifier.fillMaxWidth().padding(top = 2.dp, bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            if (w == null || wt.isEmpty()) Text(t("날씨 —"), Modifier.align(Alignment.CenterVertically), fontSize = 12.sp, color = grey)
            else {
                val where = if ((w["pos"] as? JsonPrimitive)?.intOrNull == 1) t("이 위치") else (w.s("spot") ?: "")
                val tail = (w.s("at")?.ifBlank { null }?.let { " · $it" } ?: "") + (where.ifBlank { null }?.let { " · " + I18n.tsub("{s} 예보", mapOf("s" to it)) } ?: "")
                Text(androidx.compose.ui.text.buildAnnotatedString {
                    pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold, color = OldColor.of(0xDFE6EE, look))); append(wt); pop()
                    pushStyle(androidx.compose.ui.text.SpanStyle(color = grey)); append(tail); pop()
                }, Modifier.align(Alignment.CenterVertically), fontSize = 12.sp, lineHeight = 19.sp, color = posTxt)
            }
            if (edit && time.isNotEmpty()) MiniBtn(t(if (w != null && wt.isNotEmpty()) "새로고침" else "날씨 불러오기"), grn = true) { wx(o) }
        }
        // 옛 posLine — .posrow: 📍 좌표 · 흐린 ±오차 · .minib.grn [지금 여기 / 다시] · .minib.blu [지도에서] · .minib [삭제]
        val p = Leg.pos(o, slot)
        FlowRow(Modifier.fillMaxWidth().padding(top = 2.dp, bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            if (p != null) Text(androidx.compose.ui.text.buildAnnotatedString {
                append("📍 " + fmtDeg(p.n("lat")!!, "N" to "S") + " " + fmtDeg(p.n("lon")!!, "E" to "W"))
                p.n("acc")?.let { pushStyle(androidx.compose.ui.text.SpanStyle(color = grey)); append(" ±" + Math.round(it) + "m"); pop() }
            }, Modifier.align(Alignment.CenterVertically), fontSize = 12.sp, color = posTxt)
            else Text(t("위치 —"), Modifier.align(Alignment.CenterVertically), fontSize = 12.sp, color = grey)
            if (edit) {
                MiniBtn(t(if (p != null) "다시" else "지금 여기"), grn = true) { here(o, false) }
                MiniBtn(t("지도에서"), blu = true) { pick = true }
                if (p != null) MiniBtn(t("삭제")) { val x = Leg.putPos(o, slot, JsonNull); set(x); kr.baetnil.app.Trk.saveVoyage(x) }
            }
        }
        tail?.invoke()
    }
    // 옛 posPick — 지도를 눌러 그 자리를 찍는다 (manual)
    if (pick) LegPick(Leg.pos(o, slot)?.let { LL(it.n("lat")!!, it.n("lon")!!) }, { pick = false }) { ll ->
        pick = false
        val x = JsonObject(Leg.putPos(cur.value, slot, buildJsonObject { put("lat", fix5(ll.lat)); put("lon", fix5(ll.lon)); put("acc", JsonNull); put("manual", true) }) + ("seed" to JsonPrimitive(false)))
        set(x); kr.baetnil.app.Trk.saveVoyage(x)
    }
}

// ★ 옛 voyGaugeRow · voyGauge · voyGaugeRec — 출항 · 입항 칸의 게이지 눈금 줄. 게이지를 보는 배(연료 설정 how=gauge, 탱크 용량이 있을 때)에서만.
//   누르면 그 때의 「잔량 확인」 이 연료 기록에 쌓인다(항해와 이어 둔다 — 다시 누르면 고친다). 새로 넣으면 그렇다고 말한다.
@Composable
private fun VoyGaugeRow(o: JsonObject, leg: String, edit: Boolean) {
    val boat by Store.boat.collectAsState(initial = null)
    val fuel by Store.recs("fuel").collectAsState(initial = emptyList())
    val tank = Fuel.tank(boat)
    if (Fuel.how(boat) != "gauge" || tank <= 0 || Ride.isPlan(o)) return
    val vid = o.s("id") ?: return
    val r = fuel.firstOrNull { it.s("kind") == "level" && it.s("vid") == vid && it.s("leg") == leg }
    // 옛 voyGaugeRow — .mrrow(.mrlbl 연료 게이지) · 잠겨 있으면 b.mrv(기록 없으면 줄도 없음) · 풀려 있으면 .minib / 고른 것 .minib.grn
    if (!edit && r == null) return
    MrRow(t("연료 게이지")) {
        if (!edit) {
            if (r != null) Text(Fuel.gaugeShow(r.s("gauge")).ifEmpty { Leg.numS(r.n("level") ?: 0.0) + " L" }, fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))
            return@MrRow
        }
        Fuel.GAUGE.forEach { (g, fr) ->
            val on = r?.s("gauge") == g
            MiniBtn(Fuel.gaugeShow(g), grn = on) {
                if (on) return@MiniBtn
                // 옛 voyGauge — 날짜 · 시각은 그 칸의 것(없으면 지금), 잔량 = 탱크 × 눈금
                val day = if (leg == "in") (o.s("dateIn")?.take(10)?.ifBlank { null } ?: o.s("date")?.take(10)?.ifBlank { null } ?: today())
                    else (o.s("date")?.take(10)?.ifBlank { null } ?: today())
                val hmv = (if (leg == "in") o.s("timeIn") else o.s("timeOut"))?.trim()?.ifBlank { null } ?: Leg.nowHm()
                val base = r ?: buildJsonObject {
                    put("id", Store.newId()); put("kind", "level"); put("level", 0); put("gauge", ""); put("liters", ""); put("full", false)
                    put("cost", ""); put("note", ""); put("vid", vid); put("leg", leg)
                }
                Store.put("fuel", JsonObject(base + mapOf("date" to JsonPrimitive(day), "time" to JsonPrimitive(hmv), "gauge" to JsonPrimitive(g),
                    "level" to JsonPrimitive(Math.round(tank * fr)))))
                // ★ 다른 기록(연료 기록)에 들어가는 것은 말 없이 넣지 않는다
                if (r == null) Say.snack(t("연료 기록에 추가했습니다"), "good")
            }
        }
    }
}

// 옛 logShowOnMap — 목록의 한 줄에서 항적 지도를 그 자리로 옮긴다 (지도가 이것을 본다)
//   옛 mapFlagTap · logAddAt → logFocus — 지도에서 깃발을 누르거나 선을 짚어 꽂으면 목록의 그 줄로 옮겨 가 잠깐(1.6초) 도드라지게
object VoyMapGo {
    val want = kotlinx.coroutines.flow.MutableStateFlow<Pair<String, LL>?>(null)
    val focus = kotlinx.coroutines.flow.MutableStateFlow<String?>(null)     // 중간 기록 id
}

/**
 * 옛 logRows — 출발과 도착 사이의 「중간 기록」 칸들 + 「+ 중간 기록 추가」
 *   고칠 때: 머리(중간 기록 · 삭제) · 시각 · 종류 / 내용 / 엔진 켜짐 · 꺼짐 · 그대로, 날씨 · 좌표 줄, 지도에서 보기
 *   볼 때: 머리(시각 · 종류 · 엔진 켜짐/꺼짐) · 내용
 *   낚시배의 「포인트」 에는 수심 · 수온 · 미끼 · 채비 · 조과 (FishUi.kt). 항적 선을 눌러 꽂기는 VoyageMap(Recs.kt).
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun LogsBox(o: JsonObject, edit: Boolean, set: (JsonObject) -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val boat by Store.boat.collectAsState(initial = null)
    val grey = OldColor.of(0x7B8794, look)
    val cur = rememberUpdatedState(o)
    val fresh = remember { mutableStateOf<String?>(null) }   // 방금 더한 것 — 위치 · 날씨를 잡는다 (옛 logAdd → posHere(quiet) → wxCapture)
    // 옛 logField — 종류 · 시각 · 엔진이 바뀌면 엔진 시간도 따라 바뀐다 (사람이 두 번 계산하게 두면 반드시 어긋난다)
    fun field(id: String, k: String, v: JsonElement) {
        var x = JsonObject(Leg.putLog(cur.value, id) { JsonObject(it + (k to v)) } + ("seed" to JsonPrimitive(false)))
        if (k == "kind" || k == "time" || k == "eng") {
            val m = x.toMutableMap()
            Leg.engineHours(x)?.let { m["engineH"] = JsonPrimitive(it) }
            Leg.sailHours(x)?.let { if ((x.s("hours") ?: "").isBlank()) m["hours"] = JsonPrimitive(it) }
            x = JsonObject(m)
        }
        if (k == "time" && (v as? JsonPrimitive)?.content.isNullOrEmpty()) x = Leg.putWx(x, "log:$id", JsonNull)
        set(x); kr.baetnil.app.Trk.saveVoyage(x)
    }
    val list = Leg.logs(o).sortedBy { it.s("time") ?: "" }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (list.isEmpty() && !edit) Text(t("기록 없음"), Modifier.padding(horizontal = 12.dp), color = grey, fontSize = 11.sp)
        list.forEach { g ->
            val id = g.s("id") ?: return@forEach
            val slot = "log:$id"
            val eng = Leg.logEngine(g)
            // 옛 .legc.mid — 왼쪽 노란 띠 (지도의 중간 기록 깃발과 같은 색)
            val yel = OldColor.of(0xFFD24A, look)
            // 옛 logFocus — 그 줄로 옮겨 가 .loghot (rgba(156,198,232,.14)) 을 1.6초
            val biv = remember { androidx.compose.foundation.relocation.BringIntoViewRequester() }
            var hot by remember { mutableStateOf(false) }
            val fo by VoyMapGo.focus.collectAsState()
            LaunchedEffect(fo) {
                if (fo == id) { VoyMapGo.focus.value = null; runCatching { biv.bringIntoView() }; hot = true; kotlinx.coroutines.delay(1600); hot = false }
            }
            val hotC by androidx.compose.animation.animateColorAsState(if (hot) androidx.compose.ui.graphics.Color(156, 198, 232).copy(alpha = .14f)
                else androidx.compose.ui.graphics.Color.Transparent, androidx.compose.animation.core.tween(250), label = "loghot")
            Column(Modifier.fillMaxWidth().bringIntoViewRequester(biv).background(OldColor.of(0x0C1E30, 0.55, look), androidx.compose.foundation.shape.RoundedCornerShape(12.dp))
                .background(hotC, androidx.compose.foundation.shape.RoundedCornerShape(12.dp))
                .border(1.dp, OldColor.of(0x1E4060, look), androidx.compose.foundation.shape.RoundedCornerShape(12.dp))
                .drawBehind { drawRect(yel, size = androidx.compose.ui.geometry.Size(5.dp.toPx(), size.height)) }
                .padding(start = 15.dp, end = 10.dp, top = 2.dp, bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Row(Modifier.padding(top = 9.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    androidx.compose.foundation.layout.Box(Modifier.size(11.dp).background(yel, androidx.compose.foundation.shape.CircleShape))
                    if (edit) {
                        Text(t("중간 기록"), fontSize = 16.sp, fontWeight = FontWeight.ExtraBold, color = OldColor.of(0xDFE6EE, look))
                        Spacer(Modifier.weight(1f))
                        TextButton({ val x = JsonObject(cur.value + ("logs" to JsonArray(cur.value.arr("logs").filter { (it as? JsonObject)?.s("id") != id }))); set(x); kr.baetnil.app.Trk.saveVoyage(x) }) { Text(t("삭제")) }
                    } else {
                        Text(g.s("time")?.ifBlank { null } ?: t("시각 없음"), fontSize = 16.sp, fontWeight = FontWeight.ExtraBold, color = OldColor.of(0xDFE6EE, look))
                        Text(t(g.s("kind") ?: ""), fontSize = 13.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0x9ED0F5, look))
                        if (eng != "keep") Text(t("엔진") + " " + t(if (eng == "on") "켜짐" else "꺼짐"),
                            Modifier.background(OldColor.of(if (eng == "on") 0x14304A else 0x2A1A1A, look), androidx.compose.foundation.shape.RoundedCornerShape(10.dp)).padding(horizontal = 8.dp, vertical = 2.dp),
                            color = OldColor.of(if (eng == "on") 0x7AEFAA else 0xFF9A8A, look), fontSize = 12.sp)
                    }
                }
                if (edit) {
                    // ★ 고치는 칸은 한 줄에 몰아넣지 않는다 — 시각·종류 / 내용 / 엔진, 세 줄
                    // 옛 .logrow — .mrrow(gap 6) [hmField][.logkind 136 select] / .mrrow [.logtext] / .mrrow [.engsw]
                    MrRow("") {
                        RecHm(g.s("time") ?: "") { v -> field(id, "time", JsonPrimitive(v)); fresh.value = "wx:$id" }
                        var open by remember { mutableStateOf(false) }
                        androidx.compose.foundation.layout.Box(Modifier.weight(1f).widthIn(min = 136.dp)) {
                            Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable { open = true }, verticalAlignment = Alignment.CenterVertically) {
                                val kinds = Leg.logKinds(boat)
                                Text(t(if (g.s("kind") in kinds) g.s("kind")!! else kinds.first()), Modifier.weight(1f), fontSize = 16.sp, maxLines = 1, color = OldColor.of(0xF1F7FC, look))
                                Text("▾", fontSize = 11.sp, color = OldColor.of(0x6E8497, look))
                            }
                            DropdownMenu(open, { open = false }) {
                                Leg.logKinds(boat).forEach { k -> DropdownMenuItem({ Text(t(k)) }, { open = false; field(id, "kind", JsonPrimitive(k)) }) }
                            }
                        }
                    }
                    // 친 그대로 창의 기록에 넣는다 ([저장] 이 그대로 담는다)
                    MrRow("") {
                        MrInput(g.s("text") ?: "", { v -> set(JsonObject(Leg.putLog(cur.value, id) { JsonObject(it + ("text" to JsonPrimitive(v))) } + ("seed" to JsonPrimitive(false)))) },
                            Modifier.weight(1f), true, t("내용"))
                    }
                    // 옛 .engsw(12px #7b8794 · 사이 4) · .engb(높이 40 · 좌우 13 · 모서리 7)
                    MrRow("") {
                        Text(t("엔진"), Modifier.padding(end = 4.dp), color = grey, fontSize = 12.sp)
                        listOf("on" to "켜짐", "off" to "꺼짐", "keep" to "그대로").forEach { (v, l) ->
                            val on = eng == v
                            Box(Modifier.padding(end = 4.dp).heightIn(min = 40.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(7.dp))
                                .background(OldColor.of(if (on) 0x2A5A8A else 0x0C1E30, look))
                                .border(1.dp, OldColor.of(if (on) 0x4AD9FF else 0x24486C, look), androidx.compose.foundation.shape.RoundedCornerShape(7.dp))
                                .clickable { field(id, "eng", JsonPrimitive(v)) }.padding(horizontal = 13.dp), contentAlignment = Alignment.Center) {
                                Text(t(l), color = OldColor.of(if (on) 0xDFF2FF else 0x8AB4D8, look), fontSize = 11.5.sp)
                            }
                        }
                        Spacer(Modifier.weight(1f))
                    }
                } else if (!g.s("text").isNullOrBlank()) MrRow("") {   // 옛 보기 전용 — .mrrow > b.mrv(15 · 450)
                    Text(g.s("text")!!, Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, look))
                }
                // 날씨 · 좌표 줄 (옛 wxLine · posLine 의 log: 갈래)
                LegBox(o, slot, edit, set = set)   // tail 이 set 앞에 있어 이름을 붙인다
                if (Leg.pos(o, slot) != null) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    // 옛 logShowOnMap — 누를 때 위치를 다시 본다. 없으면 「이 기록에는 위치가 없습니다.」
                    MiniBtn(t("지도에서 보기"), blu = true) {   // 옛 .posrow · .minib.blu
                        val p = Leg.pos(o, slot); val la = p?.n("lat"); val lo = p?.n("lon")
                        if (la == null || lo == null) Say.tell(t("이 기록에는 위치가 없습니다.")) else VoyMapGo.want.value = slot to LL(la, lo)
                    }
                }
                // 낚시배의 포인트에는 수심 · 수온 · 미끼 · 채비 · 잡은 것이 따라붙는다 (옛 fishRows)
                if (Fish.isFishing(boat) && g.s("kind") == "포인트") FishRows(o, id, edit, set)
            }
        }
        // 옛 .legadd — 출발과 도착 사이에, 크게 (사장님 지적: 「중간기록 버튼도 찾기어렵고」)
        val dash = OldColor.of(0x2A5A8A, look)
        if (edit) Column(Modifier.fillMaxWidth().clip(androidx.compose.foundation.shape.RoundedCornerShape(12.dp))
            .background(OldColor.of(0x14304A, 0.35, look))
            .drawBehind {   // 옛 .legadd — 1.5px 점선 테두리
                drawRoundRect(dash, style = androidx.compose.ui.graphics.drawscope.Stroke(1.5.dp.toPx(),
                    pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx()))),
                    cornerRadius = androidx.compose.ui.geometry.CornerRadius(12.dp.toPx()))
            }
            .clickable {
                // 옛 logAdd — 지금 시각 · 종류(낚시배는 포인트, 아니면 세일)
                val g = buildJsonObject {
                    put("id", Store.newId()); put("time", Leg.nowHm()); put("kind", if (Leg.boatType(boat) == "fishing") "포인트" else "세일")
                    put("text", ""); put("wx", JsonNull); put("pos", JsonNull)
                }
                val x = JsonObject(cur.value + mapOf("logs" to JsonArray(cur.value.arr("logs") + g), "seed" to JsonPrimitive(false)))
                set(x); kr.baetnil.app.Trk.saveVoyage(x)
                fresh.value = "pos:" + g.s("id")
            }.padding(horizontal = 10.dp, vertical = 14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(t("+ 중간 기록 추가"), fontSize = 15.sp, fontWeight = FontWeight.ExtraBold, color = OldColor.of(0x9ED0F5, look))
            // 옛 .legadd span — 항적 선이 있으면 「지도에서 항적 선을 눌러도 됩니다」 를 잇는다 (trkLine)
            val hasLine = remember(cur.value) { kr.baetnil.app.data.TrkView.line(cur.value) != null }
            Text(t("출발과 도착 사이에 있었던 일") + (if (hasLine) " · " + t("지도에서 항적 선을 눌러도 됩니다") else ""), Modifier.padding(top = 4.dp), fontSize = 11.5.sp, color = grey)
        }
    }
    // ★ 위치를 먼저 잡고 그 좌표로 날씨를 받는다 (중간 기록은 자리가 매번 다르다). 시각을 고치면 그 시각 날씨를 다시
    val f = fresh.value
    if (f != null) LogAuto(cur.value, f, edit, set) { fresh.value = null }
}

// 방금 더한 중간 기록의 위치 · 날씨를 한 번 잡는다 (옛 logAdd 의 posHere('log:'+lid, id, true, () => wxCapture(…)) · logField('time') 의 wxCapture)
@Composable
private fun LogAuto(o: JsonObject, job: String, edit: Boolean, set: (JsonObject) -> Unit, done: () -> Unit) {
    val fix = rememberFix("항해일지 중간 기록 위치")
    val cur = rememberUpdatedState(o)
    LaunchedEffect(job) {
        val id = job.substringAfter(":"); val slot = "log:$id"
        suspend fun wx(x: JsonObject) {
            if (Leg.timeOf(x, slot).isBlank()) return
            set(Leg.putWx(x, slot, buildJsonObject { put("text", t("불러오는 중…")); put("at", ""); put("spot", "") }))
            val w = Leg.capture(x, slot)
            val y = Leg.putWx(cur.value, slot, w); set(y); kr.baetnil.app.Trk.saveVoyage(y)
        }
        if (job.startsWith("wx:")) { wx(cur.value); done(); return@LaunchedEffect }
        if (!edit) { done(); return@LaunchedEffect }
        val got = kotlinx.coroutines.CompletableDeferred<LL?>()
        fix(true, 10_000L) { ll -> got.complete(ll) }
        val ll = got.await()
        var x = cur.value
        if (ll != null) {
            x = JsonObject(Leg.putPos(x, slot, buildJsonObject { put("lat", fix5(ll.lat)); put("lon", fix5(ll.lon)); put("acc", JsonNull) }) + ("seed" to JsonPrimitive(false)))
            set(x); kr.baetnil.app.Trk.saveVoyage(x)
        }
        wx(x)
        done()
    }
}

@Composable
private fun LegPick(start: LL?, onClose: () -> Unit, onSave: (LL) -> Unit) {
    val st = remember { SeaMapState() }
    var picked by remember { mutableStateOf(start) }
    val h = LocalConfiguration.current.screenHeightDp
    LaunchedEffect(Unit) {
        st.pick = start
        if (start != null) st.go(start.lat, start.lon, fitView(listOf(start), 360.0, 300.0).z)
        else Spots.cur()?.let { c -> val la = c.n("lat"); val lo = c.n("lon"); if (la != null && lo != null) st.go(la, lo, 11) }
    }
    Dialog({ onClose() }, DialogProperties(usePlatformDefaultWidth = false)) {
        BackHandler { onClose() }
        Surface(Modifier.fillMaxSize(), color = panelBg()) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    // 옛 .nvbar — [취소](.tab.nvL) · 제목 · [저장](.tab.on.nvsave 800, 고르기 전에는 누를 수 없다)
                    OldFilter(false, onClose, { Text(t("취소")) })
                    Text(t("지도를 눌러 위치를 지정해 주세요"), Modifier.weight(1f), fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
                    OldFilter(true, { picked?.let(onSave) }, { Text(t("저장"), fontWeight = FontWeight.ExtraBold) }, enabled = picked != null)
                }
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp)) {
                    SeaMap(st, Modifier.fillMaxWidth().height((h * 0.7f).dp), pickMode = true, onPick = { picked = it })
                }
            }
        }
    }
}
