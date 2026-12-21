package kr.baetnil.app.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.Trk
import kr.baetnil.app.data.*
import kr.baetnil.app.t

/*
 * ===== 사람 빠짐 (옛 mobMark · mobLastKnown · mobLog · mobPaint · mobClose · sosCc · sosInfo · mobFabSync, 4.66~4.110) =====
 *
 * ★ 눌렸다. 묻지 않는다.
 *   사람이 빠지면 배는 계속 가고, 눈을 떼면 바다에서 사람을 다시 찾기가 거의 불가능하다.
 *   확인창을 띄우는 몇 초가 그대로 거리가 된다. 잘못 눌렀으면 끄면 된다.
 *   ① 이미 아는 자리(항적 마지막 점 · 항해일지 자리)로 곧바로 찍고 화면을 연다
 *   ② 그다음 새 위치를 받아 고친다. GPS 를 기다리며 빈 화면을 보여 주지 않는다
 * ★ 단추는 항해 중(항적 기록 중)에만 뜬다 — 옛 mobFabSync(trkOn()).
 * ★ 걸 번호는 사람이 빠진 그 자리의 나라로 정한다 (한국 119 · 일본 118 · 러시아 112), 자리를 모르면 쓰는 말로, 그것도 모르면 112.
 */
object Mob {
    data class At(val lat: Double?, val lon: Double?, val at: String, val from: String, val acc: Int? = null, val logged: Boolean = false)
    data class LL2(val lat: Double, val lon: Double, val from: String)
    val at = MutableStateFlow<At?>(null)

    // 옛 앱은 voyage 배열 끝이 가장 나중에 만든 항해다. 새 앱 목록은 고친 차례라 만든 차례로 다시 줄 세운다
    fun ordered(vs: List<JsonObject>): List<JsonObject> =
        vs.sortedWith(compareBy({ it.s("date") ?: "" }, { it.s("timeOut") ?: "" }, { (it.s("id") ?: "").substringBefore("-").toLongOrNull() ?: 0L }))

    private fun ll(e: JsonElement?): Pair<Double, Double>? {
        val o = e as? JsonObject ?: return null
        val la = o.n("lat") ?: return null; val lo = o.n("lon") ?: return null
        return if (la.isFinite() && lo.isFinite()) la to lo else null
    }
    // 옛 mobLastKnown — 새로 받지 않고 지금 손에 있는 것 중 제일 최근 것
    fun lastKnown(vs: List<JsonObject>): LL2? {
        runCatching {
            val p = Trk.now?.pts?.lastOrNull()
            if (p != null && p.la.isFinite() && p.lo.isFinite()) return LL2(p.la, p.lo, "항적")
        }
        runCatching {
            val l = ordered(vs)
            for (i in l.indices.reversed()) {
                val v = l[i]
                val logs = v.arr("logs").mapNotNull { it as? JsonObject }
                for (j in logs.indices.reversed()) ll(logs[j]["pos"])?.let { return LL2(it.first, it.second, "중간 기록") }
                (ll(v["posIn"]) ?: ll(v["posOut"]))?.let { return LL2(it.first, it.second, "항해일지") }
            }
        }
        return null
    }
    fun mark(vs: List<JsonObject>) {
        val k = lastKnown(vs)
        at.value = At(k?.lat, k?.lon, Track.iso(System.currentTimeMillis()), k?.from ?: "")
    }
    fun close() { at.value = null }

    // 옛 mobLog — 항해일지에 한 줄로 남긴다 (마지막 항해에, 한 번만)
    suspend fun log() {
        runCatching {
            val a = at.value ?: return
            if (a.logged) return
            val boat = Store.cur.value ?: return
            val vs = ordered(Store.allRecs(boat, "voyage"))
            val v = vs.lastOrNull() ?: return
            val hm = java.time.Instant.parse(a.at).atZone(java.time.ZoneId.systemDefault())
            val p2 = { n: Int -> n.toString().padStart(2, '0') }
            val g = buildJsonObject {
                put("id", Store.newId()); put("time", p2(hm.hour) + ":" + p2(hm.minute))
                put("kind", "사람 빠짐"); put("text", t("사람 빠짐 — 위치를 표시했습니다"))
                if (a.lat != null && a.lon != null) put("pos", buildJsonObject { put("lat", a.lat); put("lon", a.lon) }) else put("pos", JsonNull)
            }
            at.value = a.copy(logged = true)
            Trk.saveVoyage(JsonObject(v + ("logs" to JsonArray(v.arr("logs") + g))))
        }
    }

    // 옛 mobBearing — 두 자리 사이의 방위 (도, 0=북 90=동)
    fun bearing(la1: Double, lo1: Double, la2: Double, lo2: Double): Double {
        val r = Math.PI / 180
        val y = Math.sin((lo2 - lo1) * r) * Math.cos(la2 * r)
        val x = Math.cos(la1 * r) * Math.sin(la2 * r) - Math.sin(la1 * r) * Math.cos(la2 * r) * Math.cos((lo2 - lo1) * r)
        val d = Math.atan2(y, x) / r
        return (d + 360) % 360
    }
    // 옛 mobCompass — 16방위로 읽어 준다. 배 위에서는 「237도」보다 「남서」가 빠르다
    private val N = listOf("북", "북북동", "북동", "동북동", "동", "동남동", "남동", "남남동", "남", "남남서", "남서", "서남서", "서", "서북서", "북서", "북북서")
    fun compass(deg: Double): String { val d = ((deg % 360) + 360) % 360; return N[Math.round(d / 22.5).toInt() % 16] }

    // 옛 SOS_BY_CC · sosCc · sosInfo
    private val SOS = mapOf("kr" to ("119" to "해경 119"), "jp" to ("118" to "해상보안청 118"), "ru" to ("112" to "긴급 112"))
    private val CC_BY_LANG = mapOf("ko" to "kr", "ja" to "jp", "ru" to "ru")
    fun sosCc(vs: List<JsonObject>): String {
        val spots = ArrayList<Pair<Double, Double>>()
        at.value?.let { a -> if (a.lat != null && a.lon != null) spots.add(a.lat to a.lon) }
        lastKnown(vs)?.let { spots.add(it.lat to it.lon) }
        for (p in spots) { val c = runCatching { Berth.countryAt(p.first, p.second) }.getOrDefault(""); if (SOS.containsKey(c)) return c }
        val c = CC_BY_LANG[I18n.lang()] ?: ""
        return if (SOS.containsKey(c)) c else ""
    }
    fun sosInfo(vs: List<JsonObject>): Pair<String, String> = SOS[sosCc(vs)] ?: ("112" to "긴급 112")
}

// 옛 #mobFab — 항해 중에만, 어느 탭에 있든 오른쪽 아래 (탭 막대 바로 위)
@Composable
fun BoxScope.MobFab() {
    val tick by Trk.tick.collectAsState()
    val vs by Store.recs("voyage").collectAsState(initial = emptyList())
    val fix = rememberFix("사람 빠짐 — 자리 표시")
    val scope = rememberCoroutineScope()
    val on = remember(tick) { Trk.on() }
    if (!on) return
    Row(Modifier.align(Alignment.BottomEnd).padding(end = 12.dp, bottom = 12.dp).heightIn(min = 54.dp)
        .shadow(22.dp, RoundedCornerShape(999.dp)).clip(RoundedCornerShape(999.dp)).background(Color(0xEBE4756A))
        .clickable {
            Mob.mark(vs)
            // 그다음 새 위치를 받아 고친다 (받으면 더 정확해지고, 못 받아도 위의 자리는 남는다)
            fix(false, 0L) { p ->
                val a = Mob.at.value
                if (a != null && p != null) Mob.at.value = a.copy(lat = p.lat, lon = p.lon, from = "GPS")
                scope.launch { Mob.log() }
            }
        }.padding(horizontal = 20.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(11.dp).clip(CircleShape).background(Color(0xFF2A0E0C)))
        Spacer(Modifier.width(8.dp))
        Text(t("사람 빠짐"), color = Color(0xFF2A0E0C), fontSize = 16.sp, fontWeight = FontWeight.Black, letterSpacing = 0.32.sp)
    }
}

// 옛 #mobOv — 화면 전체를 덮는다 (어느 화면 위에서든)
@Composable
fun MobLayer() {
    val a by Mob.at.collectAsState()
    val vs by Store.recs("voyage").collectAsState(initial = emptyList())
    val ctx = LocalContext.current
    val a0 = a ?: return
    // 옛 mobTimer — 3초마다 지금 자리에서 방위 · 거리를 다시 잰다
    var beat by remember { mutableStateOf(0) }
    LaunchedEffect(Unit) { while (true) { delay(3000); beat++ } }
    val sos = remember(beat, vs, a0) { Mob.sosInfo(vs) }
    val at = runCatching { java.time.Instant.parse(a0.at).atZone(java.time.ZoneId.systemDefault()) }.getOrNull()
    val p2 = { n: Int -> n.toString().padStart(2, '0') }
    val when0 = at?.let { p2(it.hour) + ":" + p2(it.minute) + ":" + p2(it.second) } ?: ""
    val place = if (a0.lat != null && a0.lon != null) String.format(java.util.Locale.ROOT, "%.5f, %.5f", a0.lat, a0.lon) else t("위치를 받지 못했습니다")
    var dir = ""
    val now = remember(beat, vs, a0) { Mob.lastKnown(vs) }
    if (now != null && a0.lat != null && a0.lon != null) {
        val d = Wx.hav(now.lat, now.lon, a0.lat, a0.lon) * 1000
        if (d > 5) {
            val deg = Mob.bearing(now.lat, now.lon, a0.lat, a0.lon)
            dir = I18n.tsub("{c} {d}° · {m}m", mapOf("c" to t(Mob.compass(deg)), "d" to Math.round(deg), "m" to Math.round(d)))
        }
    }
    Box(Modifier.fillMaxSize()
        .background(Brush.verticalGradient(listOf(Color(0xF03A1414), Color(0xF51E0A0C))))
        .clickable(remember { MutableInteractionSource() }, null) {}
        .padding(20.dp), contentAlignment = Alignment.Center) {
        Column(Modifier.widthIn(max = 420.dp).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(t("사람 빠짐 — 이 자리"), Modifier.padding(bottom = 14.dp), color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.Black, letterSpacing = 0.44.sp, textAlign = TextAlign.Center)
            Text(when0, color = Color.White, fontSize = 44.sp, fontWeight = FontWeight.Black, lineHeight = 48.sp, textAlign = TextAlign.Center)
            Text(place, Modifier.padding(top = 8.dp), color = Color(0xFFF0B9B2), fontSize = 19.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
            if (dir.isNotEmpty()) Text(dir, Modifier.padding(top = 12.dp), color = Color.White, fontSize = 30.sp, fontWeight = FontWeight.Black, textAlign = TextAlign.Center)
            Text(t("이 위치를 확인하면서 돌아가세요. 익수자에게서 눈을 떼지 마세요."), Modifier.padding(top = 16.dp), color = Color(0xFFE8AEA7), fontSize = 14.sp, lineHeight = 22.sp, textAlign = TextAlign.Center)
            Row(Modifier.padding(top = 22.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                MobBtn(t(sos.second), Color(0xFFE4756A), Color(0xFF2A0E0C)) {
                    runCatching { ctx.startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:" + sos.first)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
                }
                MobBtn(t("끄기@@사람빠짐"), Color(0x29FFFFFF), Color.White) { Mob.close() }
            }
        }
    }
}

@Composable
private fun MobBtn(s: String, bg: Color, fg: Color, on: () -> Unit) =
    Box(Modifier.heightIn(min = 52.dp).clip(RoundedCornerShape(999.dp)).background(bg).clickable(onClick = on).padding(horizontal = 22.dp, vertical = 14.dp),
        contentAlignment = Alignment.Center) {
        Text(s, color = fg, fontSize = 16.sp, fontWeight = FontWeight.ExtraBold)
    }
