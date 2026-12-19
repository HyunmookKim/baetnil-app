package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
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
//   ※ 옛 앱은 중간 기록(log:)에도 같은 날씨 · 좌표를 붙인다. 새 앱에는 중간 기록 칸이 아직 없어 출발 · 도착만이다.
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
    // 옛 engineHoursFromLogs — 중간 기록(엔진 켜고 끔)이 없으면 출발부터 도착까지 켜 둔 것으로 본다
    fun engineHours(o: JsonObject): Double? = sailHours(o)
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
    fun pos(o: JsonObject, slot: String): JsonObject? = (o[posKey(slot)] as? JsonObject)?.takeIf { it.n("lat") != null && it.n("lon") != null }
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
            else -> { Say.tell(t("날씨 지점이 설정되지 않았습니다. 날씨 탭에서 지점을 먼저 지정해 주세요.")); return o[wxKey(slot)] ?: JsonNull }
        }
        val ts = if (slot == "in") inMs(o) else outMs(o)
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

// 옛 fmtDeg — N 34°44.123'
private fun fmtDeg(v: Double, ns: Pair<String, String>): String {
    val d = Math.floor(Math.abs(v)).toInt(); val m = (Math.abs(v) - d) * 60
    return (if (v < 0) ns.second else ns.first) + " " + d + "°" + "%.3f".format(java.util.Locale.US, m) + "'"
}

/** 출발(slot "out") · 도착("in") 칸에 딸린 것. 기록 창(Recs)이 시각 칸 바로 밑에 그린다 */
@Composable
fun LegBox(o: JsonObject, slot: String, edit: Boolean, set: (JsonObject) -> Unit) {
    val scope = rememberCoroutineScope()
    val look = lookOf(Store.theme.collectAsState().value)
    val grey = OldColor.of(0x7B8794, look)
    val fix = rememberFix(if (slot == "out") "항해일지 출발 위치" else "항해일지 도착 위치")
    var pick by remember { mutableStateOf(false) }
    val tk = Leg.timeKey(slot); val wk = Leg.wxKey(slot); val pk = Leg.posKey(slot)
    val cur = rememberUpdatedState(o)
    // 그 자리 날씨를 받아 넣는다 — 받는 동안 「불러오는 중…」
    fun wx(x: JsonObject) = scope.launch {
        set(JsonObject(x + (wk to buildJsonObject { put("text", t("불러오는 중…")); put("at", ""); put("spot", "") })))
        val w = Leg.capture(x, slot)
        val y = JsonObject(cur.value + (wk to w)); set(y); kr.baetnil.app.Trk.saveVoyage(y)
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
                var y = JsonObject(x + (pk to at) + ("seed" to JsonPrimitive(false)))
                var stamped = ""
                if (!quiet && (y.s(tk) ?: "").isBlank()) { stamped = Leg.nowHm(); y = Leg.withHours(JsonObject(y + (tk to JsonPrimitive(stamped)))) }
                set(y); kr.baetnil.app.Trk.saveVoyage(y)
                if (stamped.isNotEmpty()) {
                    wx(y)
                    Say.tell(I18n.tsub("{what} 시각도 {t}로 함께 입력했습니다.", mapOf("what" to t(if (slot == "out") "출발" else "도착"), "t" to stamped)), kind = "good")
                }
                after?.invoke(y)
            }
        }
    }
    val time = (o.s(tk) ?: "").trim()
    val auto by LegAuto.want.collectAsState()
    LaunchedEffect(auto) {
        if (slot == "out" && auto != null && auto == o.s("id")) { LegAuto.want.value = null; here(cur.value, true) { y -> wx(y) } }
    }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        // 「한 번에」 단추 — 칸 안 맨 위. 이미 적어 둔 시각이 있으면 안 내민다
        if (edit && time.isEmpty()) OkButton({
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
            }
        }, Modifier.fillMaxWidth()) { Text(t(if (slot == "out") "지금 출발 (시각·위치·날씨)" else "지금 도착 (시각·위치·날씨)")) }
        // 옛 voyCanResume · voyResume — 오늘 도착한 것이면 도착을 되돌리고 항적을 다시 켠다
        if (slot == "in" && edit && time.isNotEmpty() && !Ride.isPlan(o) && (o.s("dateIn")?.ifBlank { null } ?: o.s("date"))?.take(10) == today())
            OutlinedButton({
                val x = JsonObject(o + mapOf("timeIn" to JsonPrimitive(""), "posIn" to JsonNull, "wxIn" to JsonNull, "seed" to JsonPrimitive(false)) - "dateIn")
                set(x); kr.baetnil.app.Trk.saveVoyage(x); x.s("id")?.let { kr.baetnil.app.Trk.startSay(it) }
            }, Modifier.fillMaxWidth()) { Text(t("다시 시작")) }
        // 옛 voyDateIn — 도착 날짜 (며칠짜리 항해). 도착 시각이 있을 때만
        if (slot == "in" && edit && time.isNotEmpty()) {
            val di = (o.s("dateIn")?.ifBlank { null } ?: o.s("date") ?: "").take(10)
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(t("날짜"), Modifier.width(80.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
                // 날짜 칸은 이 앱의 다른 날짜 칸과 같게 글자로 (2026-12-19), 다 치면 넣는다
                var dt by remember(di) { mutableStateOf(di) }
                OutlinedTextField(dt, { dt = it }, Modifier.width(160.dp), singleLine = true, textStyle = LocalTextStyle.current.copy(fontSize = 16.sp))
                LaunchedEffect(dt) {
                    val d = dt.trim()
                    if (d == di || !Regex("^\\d{4}-\\d{2}-\\d{2}$").matches(d)) return@LaunchedEffect
                    kotlinx.coroutines.delay(900)
                    if ((o.s("date") ?: "").take(10).let { it.isNotEmpty() && d < it }) { Say.tell(t("도착 날짜가 출발 날짜보다 앞입니다."), kind = "bad"); dt = di; return@LaunchedEffect }
                    val x = Leg.withHours(JsonObject(cur.value + mapOf("dateIn" to JsonPrimitive(d), "seed" to JsonPrimitive(false))))
                    set(x); kr.baetnil.app.Trk.saveVoyage(x); wx(x)
                }
            }
        }
        // 옛 wxLine — 날씨 한 줄 + [날씨 불러오기 / 새로고침] (시각이 있을 때만)
        val w = o[wk] as? JsonObject
        val wt = Oth.wxText(o[wk])
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (w == null || wt.isEmpty()) Text(t("날씨 —"), Modifier.weight(1f), color = grey)
            else {
                val where = if ((w["pos"] as? JsonPrimitive)?.intOrNull == 1) t("이 위치") else (w.s("spot") ?: "")
                Column(Modifier.weight(1f)) {
                    Text(wt, fontWeight = FontWeight.Bold)
                    val sub = listOfNotNull(w.s("at")?.ifBlank { null }, where.ifBlank { null }?.let { I18n.tsub("{s} 예보", mapOf("s" to it)) }).joinToString(" · ")
                    if (sub.isNotEmpty()) Text(sub, fontSize = 13.sp, color = grey)
                }
            }
            if (edit && time.isNotEmpty()) OutlinedButton({ wx(o) }) { Text(t(if (w != null && wt.isNotEmpty()) "새로고침" else "날씨 불러오기")) }
        }
        // 옛 posLine — 📍 좌표 ±오차 + [지금 여기 / 다시] · [지도에서] · [삭제]
        val p = Leg.pos(o, slot)
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (p != null) Text("📍 " + fmtDeg(p.n("lat")!!, "N" to "S") + " " + fmtDeg(p.n("lon")!!, "E" to "W") +
                (p.n("acc")?.let { " ±" + Math.round(it) + "m" } ?: ""), Modifier.weight(1f))
            else Text(t("위치 —"), Modifier.weight(1f), color = grey)
        }
        if (edit) Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            OutlinedButton({ here(o, false) }) { Text(t(if (p != null) "다시" else "지금 여기")) }
            OutlinedButton({ pick = true }) { Text(t("지도에서")) }
            if (p != null) OutlinedButton({ val x = JsonObject(o + (pk to JsonNull)); set(x); kr.baetnil.app.Trk.saveVoyage(x) }) { Text(t("삭제")) }
        }
    }
    // 옛 posPick — 지도를 눌러 그 자리를 찍는다 (manual)
    if (pick) LegPick(Leg.pos(o, slot)?.let { LL(it.n("lat")!!, it.n("lon")!!) }, { pick = false }) { ll ->
        pick = false
        val x = JsonObject(cur.value + (pk to buildJsonObject { put("lat", fix5(ll.lat)); put("lon", fix5(ll.lon)); put("acc", JsonNull); put("manual", true) }) + ("seed" to JsonPrimitive(false)))
        set(x); kr.baetnil.app.Trk.saveVoyage(x)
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
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    TextButton(onClose) { Text(t("취소")) }
                    Text(t("지도를 눌러 위치를 지정해 주세요"), Modifier.weight(1f), fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
                    TextButton({ picked?.let(onSave) }, enabled = picked != null) { Text(t("저장")) }
                }
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp)) {
                    SeaMap(st, Modifier.fillMaxWidth().height((h * 0.7f).dp), pickMode = true, onPick = { picked = it })
                }
            }
        }
    }
}
