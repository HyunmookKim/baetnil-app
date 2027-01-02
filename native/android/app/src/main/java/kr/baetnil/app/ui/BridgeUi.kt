package kr.baetnil.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.border
import androidx.compose.foundation.background
import android.content.Context
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.foundation.text.KeyboardOptions
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.data.Json
import kr.baetnil.app.t
import java.time.*

/**
 * ★ 날씨 화면 「다리 통과높이」 — 옛 앱 renderWeather 의 bridgeCard · hatList · hatCurrent · hatPanel · hatPick · hatAddOne ·
 *   hatEditOne · hatDelOne · quickClrInput · bridgeTInput · bridgeTNow · tideSource · tidePoints · tideInput · tideHiLo 그대로.
 *
 *   통과 높이 = 해도 높이 + (기준값 − 그 시각 조위) − 여유(조석 모형일 때만)
 *   ★ 물때는 관 물때표(가까운 조위관측소, 150km 안) 또는 손으로 넣은 오늘 물때만 쓴다 (옛 tideSource 의 첫 두 갈래).
 *     옛 앱의 조화상수 셈 · 참고용 어림은 새 앱에 아직 없다 — 그때는 「물때 자료가 아직 없습니다」 와 직접 입력.
 *     기본수준면이 없는 물때로 숫자를 내면 그것을 믿고 배가 다리에 부딪힌다.
 */
object Bridge {
    private fun prefs(c: Context) = c.getSharedPreferences("baetnil", 0)
    private fun get(c: Context, k: String): JsonElement? = runCatching { prefs(c).getString(k, null)?.let { Json.parse(it) } }.getOrNull()
    private fun set(c: Context, k: String, v: JsonElement) { runCatching { prefs(c).edit().putString(k, Json.str(v)).apply() } }
    val tick = MutableStateFlow(0)          // 손으로 바꾼 것이 있으면 화면을 다시 그린다
    private fun bump() { tick.value = tick.value + 1 }

    // ── 물때 (옛 tideSource)
    data class Src(val pts: List<Wx.TP>, val name: String, val dist: Double?, val manual: Boolean,
                   val hc: Boolean = false, val safe: Boolean = true, val model: Boolean = false, val pad: Double = 0.0, val hat: Double? = null,
                   val est: Boolean = false, val cal: HcJs.Cal? = null)
    fun today(): String = LocalDate.now().toString()
    // 옛 tidePoints — 손으로 넣은 오늘 물때 (bt_tide {date, rows:[{time, cm}]}). 오늘 것이 아니면 안 쓴다
    fun manualRows(c: Context): JsonObject? = get(c, "bt_tide") as? JsonObject
    fun manualPts(c: Context): List<Wx.TP>? {
        val raw = manualRows(c) ?: return null
        if (raw.s("date") != today()) return null
        val day = LocalDate.parse(raw.s("date"))
        val pts = raw.arr("rows").mapNotNull { r ->
            val o = r as? JsonObject ?: return@mapNotNull null
            val p = (o.s("time") ?: return@mapNotNull null).split(":")
            val hh = p.getOrNull(0)?.toIntOrNull() ?: 0; val mm = p.getOrNull(1)?.toIntOrNull() ?: 0
            val ms = day.atTime(hh.coerceIn(0, 23), mm.coerceIn(0, 59)).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
            (o.n("cm") ?: return@mapNotNull null).let { ms to it / 100 }
        }.sortedBy { it.first }
        // 옛 tideHiLo — 손으로 넣은 것도 만조·간조를 가려 준다 (이웃과 견준다)
        return pts.mapIndexed { i, (t0, v) ->
            val a = pts.getOrNull(i - 1)?.second; val b = pts.getOrNull(i + 1)?.second
            Wx.TP(t0, v, when { a != null && b != null -> v >= a && v >= b; a != null -> v > a; b != null -> v > b; else -> false })
        }
    }
    fun source(c: Context, lat: Double, lon: Double): Src? {
        Wx.nearestSpot(lat, lon)?.let { (sp, d) ->
            if (d <= Berth.HC_NEAR_KM) { val p = Wx.tidePts(sp); if (p.size >= 2) return Src(p, sp.s("name") ?: "", d, false) }
        }
        val m = manualPts(c)
        if (m != null && m.size >= 2) return Src(m, "직접 입력", null, true)
        // ★ 옛 5.2 — 관 물때표도 손입력도 없으면 조화상수로 직접 셈한다 (가까운 관측소 150km 안 · 위성 조석 모형 점)
        //   셈은 숨은 화면에서 돌고 끝나면 HcJs.ver 가 바뀐다 — 화면이 want 를 부른다
        HcJs.cached(lat, lon)?.let { h -> if (h.pts.size >= 4) return Src(h.pts, h.name, h.dist, false, true, h.safe, h.model, h.pad, h.hat) }
        // ★ 옛 5.0 — 관측소도 손입력도 조화상수도 없으면 참고용 물때(어림). est 를 달아 두면 다리 · 수심 쪽이 스스로 물러선다
        //   조화상수 셈을 해 본 뒤에만 (먼저 내려가면 셈을 부탁하지 않게 된다)
        if (HcJs.tried(lat, lon)) {
            val cal = HcJs.calOf(lat, lon)
            Wx.omTidePts(lat, lon, cal)?.let { return Src(it, "관측소 없음", null, false, est = true, cal = cal) }
        }
        return null
    }
    // 옛 tideInput 의 글 — 한 줄에 하나씩 · 시각,높이cm
    fun parseRows(txt: String): List<JsonObject> = txt.split(Regex("[\\n/]+")).map { it.trim() }.filter { it.isNotEmpty() }.mapNotNull { x ->
        val m = Regex("(\\d{1,2})\\s*[:\\uC2DC]\\s*(\\d{1,2}).*?(-?\\d{2,4})").find(x) ?: return@mapNotNull null
        buildJsonObject { put("time", m.groupValues[1].padStart(2, '0') + ":" + m.groupValues[2].padStart(2, '0')); put("cm", m.groupValues[3].toInt()) }
    }
    fun saveManual(c: Context, rows: List<JsonObject>) { set(c, "bt_tide", buildJsonObject { put("date", today()); put("rows", JsonArray(rows)) }); bump() }

    // ── 지역 기준값 HAT (옛 hatList · hatCurrent)
    data class Hat(val name: String, val hat: Double, val lat: Double?, val lon: Double?, val cc: String, val builtin: Boolean)
    fun hatList(c: Context): List<Hat> {
        val custom = (get(c, "bt_hatlist") as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()
        val over = get(c, "bt_hat") as? JsonObject
        fun ov(n: String, d: Double) = over?.n(n) ?: d
        val merged = Seeds.hatBuiltin().mapNotNull { b -> val n = b.s("name") ?: return@mapNotNull null
            Hat(n, ov(n, b.n("hat") ?: return@mapNotNull null), b.n("lat"), b.n("lon"), b.s("cc") ?: "", true) }.toMutableList()
        // ★ 나라 자료에 실려 온 기준값을 얹는다 (일본 最高水面). hat 이 없는 지점은 안 싣는다 — 「없음」 이 「0」 으로 읽히면 배가 다리에 부딪힌다
        ((Wx.tide.value?.get("spots") as? JsonArray) ?: JsonArray(emptyList())).mapNotNull { it as? JsonObject }.forEach { sp ->
            val h = sp.n("hat") ?: return@forEach; if (!(h > 0)) return@forEach
            val n = sp.s("name") ?: return@forEach
            if (merged.any { it.name == n }) return@forEach
            merged.add(Hat(n, ov(n, h), sp.n("lat"), sp.n("lon"), sp.s("cc") ?: "", true))
        }
        custom.forEach { x -> val n = x.s("name") ?: return@forEach; val h = x.n("hat") ?: return@forEach
            if (merged.none { it.name == n }) merged.add(Hat(n, h, x.n("lat"), x.n("lon"), x.s("cc") ?: "", false)) }
        return merged
    }
    fun sel(c: Context): JsonObject = get(c, "bt_hatsel") as? JsonObject ?: buildJsonObject { put("mode", "auto") }
    // 자동: 지금 보는 지점에서 가장 가까운 기준지역
    fun current(c: Context, lat: Double?, lon: Double?): Pair<Hat, Boolean>? {
        val list = hatList(c); if (list.isEmpty()) return null
        val s = sel(c)
        if (s.s("mode") == "manual") list.firstOrNull { it.name == s.s("name") }?.let { return it to false }
        var best = list[0]; var bd = 1e9
        if (lat != null && lon != null) list.forEach { x ->
            val la = x.lat ?: return@forEach; val lo = x.lon ?: return@forEach
            val d = (la - lat) * (la - lat) + (lo - lon) * (lo - lon)
            if (d < bd) { bd = d; best = x }
        }
        return best to true
    }
    fun pick(c: Context, name: String?) { set(c, "bt_hatsel", buildJsonObject { if (name != null) { put("mode", "manual"); put("name", name) } else put("mode", "auto") }); bump() }
    fun addHat(c: Context, name: String, hat: Double, lat: Double?, lon: Double?) {
        val l = (get(c, "bt_hatlist") as? JsonArray)?.toMutableList() ?: mutableListOf()
        l.add(buildJsonObject { put("name", name); put("hat", hat); put("lat", lat); put("lon", lon) })
        set(c, "bt_hatlist", JsonArray(l)); bump()
    }
    fun editHat(c: Context, x: Hat, hat: Double) {
        if (x.builtin) { val o = (get(c, "bt_hat") as? JsonObject) ?: JsonObject(emptyMap()); set(c, "bt_hat", JsonObject(o + (x.name to JsonPrimitive(hat)))) }
        else {
            val l = ((get(c, "bt_hatlist") as? JsonArray) ?: JsonArray(emptyList())).map { e ->
                val o = e as? JsonObject; if (o?.s("name") == x.name) JsonObject(o + ("hat" to JsonPrimitive(hat))) else e }
            set(c, "bt_hatlist", JsonArray(l))
        }
        bump()
    }
    fun delHat(c: Context, name: String) {
        set(c, "bt_hatlist", JsonArray(((get(c, "bt_hatlist") as? JsonArray) ?: JsonArray(emptyList())).filter { (it as? JsonObject)?.s("name") != name }))
        val s = sel(c); if (s.s("mode") == "manual" && s.s("name") == name) set(c, "bt_hatsel", buildJsonObject { put("mode", "auto") })
        bump()
    }
    // 옛 boatSpec — 배 제원에서 읽는다. 배마다 다르다 (여유는 기본 1.0)
    fun spec(boat: JsonObject?, k: String, def: Double = 0.0): Double {
        val sp = boat?.get("spec") as? JsonObject
        val v = sp?.n(k) ?: sp?.s(k)?.toDoubleOrNull()
        return if (v != null && v.isFinite() && v > 0) v else def
    }
}

private fun f2(v: Double): String = "%.2f".format(java.util.Locale.ROOT, v).let { if (I18n.lang() == "ru") it.replace('.', ',') else it }

// 옛 bridgeCard — 해도 높이 + 통과 시각 → 통과 높이 숫자
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun BridgeCard(place: WxPlace, src: Bridge.Src?, defTs: Long, boat: JsonObject?, locked: Boolean, onSpec: () -> Unit) {
    val c = LocalContext.current
    val look = lookOf(Store.theme.collectAsState().value)
    val tk by Bridge.tick.collectAsState()
    val tideV by Wx.tide.collectAsState()
    var quick by rememberSaveable { mutableStateOf("") }                 // 옛 quickClr — 즉석 입력한 해도 높이(m)
    var bridgeT by rememberSaveable { mutableStateOf<Long?>(null) }      // 옛 bridgeT — 통과 예정 시각(ms)
    var hatOpen by remember { mutableStateOf(false) }
    var tideOpen by remember { mutableStateOf(false) }
    // ★ 옛 5.2 — 조화상수 관측소는 그 자리의 약최고고조위(HAT)를 스스로 안다. 조위와 기준면이 같은 자료여야 다리 셈이 맞는다
    val cur = remember(tk, place, tideV, src) {
        if (src != null && src.hc && src.safe && src.hat != null) Bridge.Hat(src.name, src.hat, null, null, "", true) to true
        else Bridge.current(c, place.lat, place.lon)
    }
    val ad = Bridge.spec(boat, "airDraft"); val mg = Bridge.spec(boat, "margin", 1.0)
    val bt = bridgeT ?: defTs
    val quickClr = quick.replace(',', '.').toDoubleOrNull()?.takeIf { it > 0 }
    val good = OldColor.of(0x5FB894, look); val warn = OldColor.of(0xD9AE63, look); val bad = OldColor.of(0xE4756A, look)
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    val th = OldColor.of(0xF1F7FC, look); val tm = OldColor.of(0x8AA0B4, look)
    val qb = OldColor.of(0xC4C8CD, look); val qc = OldColor.of(0x84898F, look); val qs = OldColor.of(0x9BA1A9, look); val mrm = OldColor.of(0x8098AD, look)
    // 옛 .wxtide — 유리 칸 rgba(9,24,39,.55) · 모서리 16 · 안쪽 13 14 8
    Column(Modifier.fillMaxWidth().background(OldColor.of(0x091827, 0.55, look), RoundedCornerShape(16.dp)).padding(start = 14.dp, end = 14.dp, top = 13.dp, bottom = 8.dp)) {
        // 옛 .wxtidetop — b 「다리 통과높이」(14 · 500 · var(--th)) · span(11px var(--tm)) 「기준 <b>이름 값</b>(자동)」 [지역](.mrbtn)
        FlowRow(Modifier.fillMaxWidth().padding(bottom = 6.dp), horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.Start), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(t("다리 통과높이"), Modifier.weight(1f).align(Alignment.CenterVertically), fontSize = 14.sp, fontWeight = FontWeight.Medium, color = th)
            Row(Modifier.align(Alignment.CenterVertically), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                if (cur != null) Text(buildAnnotatedString {
                    withStyle(SpanStyle(fontSize = 11.sp, color = tm)) { append(t("기준") + " ") }
                    withStyle(SpanStyle(fontSize = 14.sp, fontWeight = FontWeight.Medium, color = th)) { append(cur.first.name + " " + f2(cur.first.hat)) }
                    if (cur.second) withStyle(SpanStyle(fontSize = 11.sp, color = tm)) { append(t("(자동)")) }
                })
                PlainButton({ hatOpen = true }) { Text(t("지역")) }
            }
        }
        // 옛 .qrow — 13px #C4C8CD · 칸(폭 80 · #181B1F · 선 #2B2F35 · 모서리 10 · 750 가운데) · 위 4 아래 8
        Row(Modifier.padding(top = 4.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(t("해도 높이"), fontSize = 13.sp, color = qb)
            androidx.compose.foundation.text.BasicTextField(quick, { quick = it }, Modifier.width(80.dp).background(OldColor.of(0x181B1F, look), RoundedCornerShape(10.dp))
                .border(1.dp, OldColor.of(0x2B2F35, look), RoundedCornerShape(10.dp)).padding(horizontal = 10.dp, vertical = 8.dp), singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                textStyle = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.ExtraBold, textAlign = TextAlign.Center, color = OldColor.of(0xF2F3F5, look)),   // 칸 글은 16 이상
                cursorBrush = SolidColor(th),
                decorationBox = { inner -> Box(contentAlignment = Alignment.Center) { if (quick.isEmpty()) Text("20.0", fontSize = 16.sp, fontWeight = FontWeight.ExtraBold, color = OldColor.of(0x7C93A8, look)); inner() } })
            Text("m", fontSize = 13.sp, color = qb)
        }
        Row(Modifier.padding(top = 4.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(t("통과 시각"), fontSize = 13.sp, color = qb)
            val dt = Instant.ofEpochMilli(bt).atZone(ZoneId.systemDefault())
            PlainButton({
                android.app.DatePickerDialog(c, { _, y, m, d ->
                    bridgeT = dt.withYear(y).withMonth(m + 1).withDayOfMonth(d).toInstant().toEpochMilli()
                }, dt.year, dt.monthValue - 1, dt.dayOfMonth).show()
            }) { Text("%d-%02d-%02d".format(dt.year, dt.monthValue, dt.dayOfMonth)) }
            HmField("%02d:%02d".format(dt.hour, dt.minute)) { v ->
                val p = v.split(":"); val h = p.getOrNull(0)?.toIntOrNull(); val mi = p.getOrNull(1)?.toIntOrNull()
                if (h != null && mi != null) bridgeT = dt.withHour(h.coerceIn(0, 23)).withMinute(mi.coerceIn(0, 59)).toInstant().toEpochMilli()
            }
            // 옛 .mrbtn.edt2
            if (!locked) PlainButton({ bridgeT = System.currentTimeMillis() }) { Text(t("지금")) }
        }
        // 옛 bridgeResult — .qres(유리 칸 · 모서리 14 · 안쪽 12 14 · 가운데 · 위 10 아래 12)
        //   .qbig 34 · 850 · -.02em (i 17 · 700) · .qsub 12 #9BA1A9 위 6 (b 800) · .qsub2 10.5 #8AA0B4 위 4
        if (quickClr != null && !(ad > 0)) {
            QRes(look) {
                Text(Rich.safe(t("배 높이(공기흘수)를 먼저 입력해 주세요. 아래 <b>변경</b>에서 안테나 끝까지의 실측값을 입력합니다.")), color = warn, fontSize = 12.sp, textAlign = TextAlign.Center)
                Text(t("입력하지 않으면 통과 여부를 계산할 수 없습니다."), color = warn, fontSize = 12.sp, textAlign = TextAlign.Center)
            }
        } else if (quickClr != null && src != null && (src.est || (src.hc && !src.safe))) {
            // ★ 5.0 — 참고용 물때에는 기본수준면이 없다. 여기서 숫자를 내면 그것을 믿고 배가 들어간다
            // ★ 5.2 — 조화상수 물때에는 기준면이 있지만, 관측소가 멀면 그 기준면도 이 자리 것이 아니다
            QRes(look) {
                Text(if (src.est) t("이 위치는 참고용 물때라 다리 통과를 계산하지 않습니다.") else if (src.model) t("조석 모형으로 계산한 물때라 다리 통과를 계산하지 않습니다.")
                    else I18n.tsub("가장 가까운 조위관측소가 {km}km 떨어져 있어 다리 통과를 계산하지 않습니다.", mapOf("km" to Math.round(src.dist ?: 0.0).toString())),
                    color = warn, fontSize = 12.sp, textAlign = TextAlign.Center)
                Text(t(if (src.model) "만조·간조를 직접 입력하시면 계산해 드립니다." else "참고용 물때에는 기본수준면이 없습니다. 만조·간조를 직접 입력하시면 계산해 드립니다."),
                    color = warn, fontSize = 12.sp, textAlign = TextAlign.Center)
            }
        } else if (quickClr != null && src != null && cur != null) {
            val tv = tideAt(bt, src.pts)
            if (tv != null) {
                // ★ 5.10 — 조석 모형 값이면 통과 높이를 여유(pad)만큼 낮게 잡는다 (안전한 쪽)
                val pad = src.pad
                val clr = quickClr + (cur.first.hat - tv) - pad
                val m = clr - ad
                val col = if (m >= mg) good else if (m >= 0) warn else bad
                val verdict = t(if (m >= mg) "통과 가능" else if (m >= 0) "여유 부족 · 위험" else "통과 불가")
                QRes(look) {
                    Text(buildAnnotatedString {
                        withStyle(SpanStyle(fontSize = 34.sp, fontWeight = FontWeight.Black, letterSpacing = (-0.02 * 34).sp)) { append(if (I18n.lang() == "ru") f2(clr).replace('.', ',') else f2(clr)) }
                        withStyle(SpanStyle(fontSize = 17.sp, fontWeight = FontWeight.Bold)) { append(Oth.uSym("m")) }
                    }, color = col, lineHeight = (34 * 1.1).sp)
                    Text(buildAnnotatedString {
                        withStyle(SpanStyle(color = qs)) { append(I18n.tsub("해당 시각 조위 {t}cm · 배 높이 {h}m", mapOf("t" to Math.round(tv * 100).toString(), "h" to f2(ad))) + " · " + t("여유") + " ") }
                        withStyle(SpanStyle(color = col, fontWeight = FontWeight.ExtraBold)) { append(Oth.nU(f2(m), "m")) }
                        withStyle(SpanStyle(color = qs)) { append(" — ") }
                        withStyle(SpanStyle(color = col, fontWeight = FontWeight.ExtraBold)) { append(verdict) }
                    }, fontSize = 12.sp, textAlign = TextAlign.Center)
                    Text("%.1f + (%s − %s)".format(java.util.Locale.ROOT, quickClr, f2(cur.first.hat), f2(tv)) + (if (pad > 0) " − " + "%.1f".format(java.util.Locale.ROOT, pad) else "") + " = " + f2(clr),
                        fontSize = 10.5.sp, color = tm, textAlign = TextAlign.Center)
                    if (pad > 0) Text(I18n.tsub("조석 모형 값이라 {m}m 더 낮게 잡았습니다", mapOf("m" to "%.1f".format(java.util.Locale.ROOT, pad))), fontSize = 10.5.sp, color = tm, textAlign = TextAlign.Center)
                }
            } else QRes(look) { Text(t("해당 시각의 조위 자료가 없습니다 (물때 제공 범위를 벗어남)"), fontSize = 12.sp, color = qs, textAlign = TextAlign.Center) }
        }
        // 옛 .qcfg — 11.5px #84898F · b #C4C8CD · 사이 6
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(buildAnnotatedString { withStyle(SpanStyle(color = qc)) { append(t("배 높이") + " ") }
                withStyle(SpanStyle(color = qb, fontWeight = FontWeight.Bold)) { append(if (ad > 0) Oth.nU(f2(ad), "m") else t("미입력")) } }, Modifier.align(Alignment.CenterVertically), fontSize = 11.5.sp)
            if (!locked && boat != null) PlainButton(onSpec) { Text(t("변경")) }
            Text(buildAnnotatedString { withStyle(SpanStyle(color = qc)) { append(t("· 여유")) }
                withStyle(SpanStyle(color = qb, fontWeight = FontWeight.Bold)) { append("%.1f".format(java.util.Locale.ROOT, mg) + "m") } }, Modifier.align(Alignment.CenterVertically), fontSize = 11.5.sp)
            if (!locked && boat != null) PlainButton(onSpec) { Text(t("변경")) }
        }
        // 옛 .mrm(12px #8098AD · 위 7) 물때 출처 + [직접 입력] · [수정](.mrbtn.edt)
        val srcTxt: Pair<String, String>? = when {
            src == null -> t("물때 자료가 아직 없습니다. 만조·간조를 직접 입력할 수도 있습니다.") to "직접 입력"
            src.manual -> t("직접 입력한 만조·간조 사용 중") to "수정"
            src.est -> t("참고용 물때를 사용하고 있습니다. 정확한 값을 아시면 직접 입력해 주세요. 입력한 값을 사용합니다.") to "직접 입력"
            src.hc -> I18n.tsub(if (src.model) "위성 조석 모형(EOT20)의 {spot} 부근({km}km) 조화상수로 계산한 물때입니다." else "{spot} 조위관측소({km}km)의 조화상수로 계산한 물때입니다.",
                    mapOf("spot" to Names.nameFor(src.name), "km" to Math.round(src.dist ?: 0.0).toString())) to "직접 입력"
            else -> null
        }
        srcTxt?.let { (txt, btn) ->
            FlowRow(Modifier.padding(top = 7.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(txt, Modifier.align(Alignment.CenterVertically), fontSize = 12.sp, color = mrm)
                if (!locked) PlainButton({ tideOpen = true }) { Text(t(btn)) }
            }
        }
    }
    if (hatOpen) HatPanel(place, locked) { hatOpen = false }
    if (tideOpen) TideInput { tideOpen = false }
}

// 옛 hatPanel — 자동 · 지역마다 하나(수정 · 더한 것은 삭제) · 「+ 지역 추가」, 나라가 둘 이상이면 나라별로 묶는다
@Composable
private fun HatPanel(place: WxPlace, locked: Boolean, onClose: () -> Unit) {
    val c = LocalContext.current
    val tk by Bridge.tick.collectAsState()
    val scope = rememberCoroutineScope()
    val all = remember(tk) { Bridge.hatList(c) }
    val sel = remember(tk) { Bridge.sel(c) }
    val cur = remember(tk) { Bridge.current(c, place.lat, place.lon) }
    var form by remember { mutableStateOf<Bridge.Hat?>(null) }      // 고치는 것
    var adding by remember { mutableStateOf(false) }
    // ★ 옛 #hatPanelOv 는 창이 아니라 「화면」 이다 (screenPush · 머리줄 이름 = .mrtop > b · 머리줄 ← 로 닫기)
    FullPane(t("기준값 (약최고고조위 HAT)"), onClose) {
        // 옛 #hatPanelBody — .mrtop(b · [닫기]) · .hexp · .hrowi(라디오 · <b>이름</b> 값 · [수정][삭제](.edt)) · .vsec 나라 묶음 · [+ 지역 추가](.tab.edt)
        val lk = lookOf(Store.theme.collectAsState().value)
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, top = 14.dp, bottom = 26.dp)) {   // 옛 화면 여백 14px 20px
            Row(Modifier.padding(bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                // 옛 마지막 .mrtop b{10px · 600 · .16em · var(--td) #6B8298}
                Text(t("기준값 (약최고고조위 HAT)"), Modifier.weight(1f), fontWeight = FontWeight.SemiBold, fontSize = 10.sp, letterSpacing = 0.16.em, color = OldColor.of(0x6B8298, lk))
                PlainButton(onClose) { Text(t("닫기")) }
            }
            // 옛 .hexp{11.5px · #84898F · 줄 1.6 · 위 4 아래 12}
            Text(t("해도의 교량 높이는 이 기준면을 기준으로 표기됩니다. 통과 높이 = 해도 높이 + (기준값 − 조위). 기준값은 지역마다 다르므로 항해하는 지역에 맞게 선택해 주세요."),
                Modifier.padding(top = 4.dp, bottom = 12.dp), fontSize = 11.5.sp, lineHeight = (11.5 * 1.6).sp, color = OldColor.of(0x8AA0B4, lk))   // 마지막 .hexp #8AA0B4
            // 옛 .hrowi{위아래 9 · 아래 선 rgba(255,255,255,.06)} · label{14px · 450 · var(--tx) · 사이 9} · 라디오 #9CC6E8
            @Composable fun hrowi(on: Boolean, pick: () -> Unit, label: androidx.compose.ui.text.AnnotatedString, tail: @Composable RowScope.() -> Unit = {}) {
                Row(Modifier.fillMaxWidth().drawBehind { drawRect(OldColor.of(0xFFFFFF, 0.06, lk), topLeft = androidx.compose.ui.geometry.Offset(0f, size.height - 1.dp.toPx()),
                        size = androidx.compose.ui.geometry.Size(size.width, 1.dp.toPx())) }.padding(vertical = 9.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(Modifier.weight(1f).clickable(onClick = pick), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
                        RadioButton(on, pick, Modifier.size(20.dp), colors = RadioButtonDefaults.colors(selectedColor = OldColor.of(0x9CC6E8, lk), unselectedColor = OldColor.of(0x9CC6E8, lk)))
                        Text(label, fontSize = 14.sp, fontWeight = FontWeight(450), color = OldColor.of(0xD6E2EC, lk))
                    }
                    tail()
                }
            }
            fun lab(b: String, rest: String) = buildAnnotatedString { withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(b) }; append(rest) }
            hrowi(sel.s("mode") != "manual", { Bridge.pick(c, null) },
                lab(t("자동"), " " + (cur?.let { I18n.tsub("— 현재 위치에서 가장 가까운 지역 (지금: {n} {v})", mapOf("n" to it.first.name, "v" to f2(it.first.hat))) } ?: "")))
            @Composable fun one(x: Bridge.Hat) = hrowi(sel.s("mode") == "manual" && sel.s("name") == x.name, { Bridge.pick(c, x.name) }, lab(t(x.name), " " + f2(x.hat))) {
                // 옛 [수정](.mrbtn.edt) · [삭제](.mrbtn.warn.edt) — 보기 전용이면 감춘다
                if (!locked) {
                    PlainButton({ form = x }) { Text(t("수정")) }
                    if (!x.builtin) WarnButton({
                        scope.launch { if (Say.ask(I18n.tsub("\"{name}\" 기준값을 삭제할까요?", mapOf("name" to x.name)), ok = t("삭제"), warn = true)) Bridge.delHat(c, x.name) }
                    }) { Text(t("삭제")) }
                }
            }
            // 옛 .vsec{padding 14 20 4 · var(--tm) · 12.5px · .02em}
            @Composable fun vsec(n: String) = Text(n, Modifier.padding(start = 20.dp, end = 20.dp, top = 14.dp, bottom = 4.dp), fontSize = 12.5.sp,
                letterSpacing = (0.02 * 12.5).sp, color = OldColor.of(0x8AA0B4, lk))
            val ofX = { x: Bridge.Hat -> Berth.countryOf(buildJsonObject { put("cc", x.cc); put("lat", x.lat); put("lon", x.lon) }) }
            val cs = Berth.COUNTRIES.filter { cn -> all.any { ofX(it) == cn.k } }
            if (cs.size < 2) all.forEach { one(it) }
            else {
                cs.forEach { cn -> vsec(t(cn.name)); all.filter { ofX(it) == cn.k }.forEach { one(it) } }
                val rest = all.filter { ofX(it).isEmpty() }
                if (rest.isNotEmpty()) { vsec(t("그 밖")); rest.forEach { one(it) } }
            }
            // 옛 .tab.edt — 보기 전용이면 감춘다
            if (!locked) Box(Modifier.padding(vertical = 10.dp)) {
                Text(t("+ 지역 추가"), Modifier.oldTab(false, lk) { adding = true }, fontSize = 13.sp, color = OldColor.of(0xD6E2EC, lk))
            }
        }
    }
    form?.let { x -> HatForm(x.name, t("약최고고조위 (m)"), x, all) { v -> form = null; if (v != null) Bridge.editHat(c, x, v.second) } }
    if (adding) HatForm(t("약최고고조위 추가"), t("다리 통과 높이를 계산할 때 사용하는 기준값입니다"), null, all) { v ->
        adding = false; if (v != null) Bridge.addHat(c, v.first, v.second, place.lat, place.lon)
    }
}

// 옛 hatAddOne · hatEditOne 의 창 — 새로 넣을 때는 지역 이름과 값, 고칠 때는 값만
@Composable
private fun HatForm(title: String, sub: String, edit: Bridge.Hat?, all: List<Bridge.Hat>, onDone: (Pair<String, Double>?) -> Unit) {
    var name by remember { mutableStateOf("") }
    var hat by remember { mutableStateOf(edit?.hat?.toString() ?: "") }
    var errN by remember { mutableStateOf("") }; var errH by remember { mutableStateOf("") }
    // 옛 약최고고조위 추가 · 수정 openForm — 화면 전체, 맨 아래 [취소] [추가/저장]
    val okGo: () -> Unit = okGo@{
        val n = hat.replace(',', '.').toDoubleOrNull()
        if (edit == null) {
            val nm = name.trim()
            if (nm.isEmpty()) { errN = t("지역 이름을 입력해 주세요"); return@okGo }
            if (n == null || !(n > 0)) { errH = t("약최고고조위를 미터 단위 숫자로 입력해 주세요"); return@okGo }
            if (all.any { it.name == nm }) { errN = t("이미 등록된 이름입니다."); return@okGo }
            onDone(nm to n)
        } else {
            if (n == null || !(n > 0)) { errH = t("미터 단위 숫자로 입력해 주세요"); return@okGo }
            onDone(edit.name to n)
        }
    }
    FullPane(title, { onDone(null) }, foot = { FormFoot(if (edit == null) "추가" else "저장", okGo, { onDone(null) }) }) {
        // 옛 #formBody — #formSub · .frow
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 12.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
                FormSub(sub)
                if (edit == null) FField("지역 이름", name, { name = it; errN = "" }, ph = "예: 사키토마리", err = errN)
                FField("약최고고조위 (m)", hat, { hat = it; errH = "" }, ph = "3.62", err = errH, num = true, phRaw = true)
        }
    }
}

// 옛 tideInput — 오늘 물때 입력 (한 줄에 하나씩 · 시각,높이cm)
@Composable
private fun TideInput(onClose: () -> Unit) {
    val c = LocalContext.current
    val cur = remember { Bridge.manualRows(c) }
    var txt by remember { mutableStateOf(if (cur?.s("date") == Bridge.today()) cur.arr("rows").mapNotNull { it as? JsonObject }
        .joinToString("\n") { (it.s("time") ?: "") + "," + (it.n("cm")?.toInt() ?: 0) } else "") }
    var err by remember { mutableStateOf("") }
    // 옛 tideInput openForm — 화면 전체, 맨 아래 [취소] [저장]
    val okGo: () -> Unit = okGo@{
        val rows = Bridge.parseRows(txt)
        if (rows.size < 2) { err = t("만조와 간조를 각각 하나 이상 입력해 주세요."); return@okGo }
        Bridge.saveManual(c, rows); onClose()
    }
    FullPane(t("오늘 물때 입력"), onClose, foot = { FormFoot("저장", okGo, onClose) }) {
        // 옛 #formBody — #formSub · .frow
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 12.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
                FormSub("한 줄에 하나씩 · 시각,높이cm")
                FField("만조·간조 시각과 높이", txt, { txt = it; err = "" }, ph = "04:08,88\n10:01,291\n15:59,56\n22:35,335", multi = true, rows = 6, err = err, phRaw = true)
        }
    }
}

// 옛 wxwarn · wxfoot 의 조화상수 갈래 — 안내와 출처. ★ 출처는 지우지 마십시오 — 면허(CC BY 4.0) 조건입니다.
@Composable
fun HcNote(src: Bridge.Src?) {
    val lk = lookOf(Store.theme.collectAsState().value)
    val amb = OldColor.of(0xD9AE63, lk)      // 옛 .wxwarn b
    // 옛 wxwarn 첫 두 갈래 — 참고용 물때 (보정했으면 어디에 맞췄는지)
    src?.cal?.takeIf { src.est }?.let { cal ->
        Text(Rich.safe(I18n.tsub("이 위치는 가까이에 조위관측소가 없어, 세계 조석 모형 값을 <b>{ref}</b>({km}km)의 조화상수에 맞춰 <b>보정한 참고용</b> 물때입니다 (시각 {lag}분 · 조차 {k}배 보정). 높이는 그 지점의 기본수준면으로 환산한 값이라 이 위치의 기준면과 다를 수 있습니다. <b>다리 통과와 수심 판단에는 사용하지 않습니다.</b>",
            mapOf("ref" to Names.nameFor(cal.ref), "km" to Math.round(cal.refKm).toString(), "lag" to (if (cal.lagMin > 0) "+" else "") + cal.lagMin,
                "k" to "%.2f".format(java.util.Locale.ROOT, cal.k))), amb), Modifier.wxWarn(lk), fontSize = 11.sp, lineHeight = (11 * 1.65).sp, color = OldColor.of(0x8AA0B4, lk))
        return
    }
    if (src != null && src.est) {
        Text(Rich.safe(t("이 위치는 가까이에 조위관측소가 없어, 세계 조석 모형으로 계산한 <b>참고용</b> 물때입니다. 만조·간조 시각과 높이는 <b>해도나 해당 국가의 조석표에서 확인해 주세요.</b> 높이는 <b>최근 며칠 중 가장 낮은 수위를 0</b>으로 잡은 값이라 기본수준면이 아닙니다. <b>다리 통과와 수심 판단에는 사용하지 마세요.</b>"), amb),
            Modifier.wxWarn(lk), fontSize = 11.sp, lineHeight = (11 * 1.65).sp, color = OldColor.of(0x8AA0B4, lk))
        return
    }
    // 옛 wxwarn 마지막 갈래 — 조화상수 물때가 아닐 때 (나라 만조 · 간조 자료를 보간한 값)
    if (src == null || !src.hc) {
        Text(Rich.safe(t("조위는 국립해양조사원 만조·간조 자료를 보간한 <b>근사값</b>입니다 (오차 ±10~20cm). 실제 교량 통과 전에는 반드시 VTS에 확인하고, 안테나를 포함한 실측 높이로 판단해 주세요."), amb),
            Modifier.wxWarn(lk), fontSize = 11.sp, lineHeight = (11 * 1.65).sp, color = OldColor.of(0x8AA0B4, lk))
        return
    }
    val km = Math.round(src.dist ?: 0.0).toString()
    Text(Rich.safe(I18n.tsub(if (src.model) "이 물때는 위성 조석 모형 <b>EOT20</b>에서 추출한 <b>{spot}</b> 부근({km}km)의 <b>조화상수</b>로 계산한 것입니다. 높이는 <b>최저천문조위(LAT)</b> 위 높이입니다. 다리 밑을 지나기 전에는 <b>해도와 VTS로 확인해 주세요.</b>"
        else "이 물때는 <b>{spot}</b> 조위관측소({km}km)의 <b>조화상수</b>로 계산한 것입니다. 각국 수로 기관이 조석표를 만들 때와 같은 방식입니다. 높이는 그 관측소의 <b>기본수준면</b> 위 높이입니다. 다리 밑을 지나기 전에는 <b>해도와 VTS로 확인해 주세요.</b>",
        mapOf("spot" to Names.nameFor(src.name), "km" to km)), amb), Modifier.wxWarn(lk), fontSize = 11.sp, lineHeight = (11 * 1.65).sp, color = OldColor.of(0x8AA0B4, lk))
    Text(if (src.model) t("조석 모형") + " — EOT20 (Hart-Davis et al. 2021 · DGFI-TUM · SEANOE, CC BY 4.0)"
        else t("조위 조화상수") + " — Neaps tide database (NOAA · TICON-4, CC BY 4.0)", fontSize = 11.sp, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.value)))   // 옛 .wxfoot
}

// 옛 .qres 상자
@Composable
private fun QRes(look: Look, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.padding(top = 10.dp, bottom = 12.dp).fillMaxWidth().background(OldColor.of(0x091827, 0.55, look), RoundedCornerShape(14.dp))
        .padding(horizontal = 14.dp, vertical = 12.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp), content = content)
}

// 옛 .wxwarn — 노란 옅은 바탕 rgba(217,174,99,.10) · 왼쪽 선 2px rgba(217,174,99,.5) · 오른쪽 모서리 8 · 안쪽 9×12 · 위 12
internal fun Modifier.wxWarn(lk: Look): Modifier = this.padding(top = 12.dp).fillMaxWidth()
    .background(OldColor.of(0xD9AE63, 0.10, lk), RoundedCornerShape(topEnd = 8.dp, bottomEnd = 8.dp))
    .drawBehind { drawRect(OldColor.of(0xD9AE63, 0.5, lk), size = androidx.compose.ui.geometry.Size(2.dp.toPx(), size.height)) }
    .padding(horizontal = 12.dp, vertical = 9.dp)
