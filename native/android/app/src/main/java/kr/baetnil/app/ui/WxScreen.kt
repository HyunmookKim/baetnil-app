package kr.baetnil.app.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.LocationManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.data.*
import kr.baetnil.app.t
import java.time.*
import java.time.format.DateTimeFormatter

// ★ 날씨 · 물때 — 옛 앱 renderWeather: 「현재 위치」·지점 · 고른 시각 머리(날짜·시·조위, 일출·일몰, 바람·돌풍·파고·기온) ◀ ▶
//   · 시각별 가로 표(시각·바람 화살·풍속 kt·돌풍·파고 m·기온·비 mm·조위 곡선 cm) — 색 단계도 옛 앱 그대로(wxWindColor·wxWaveColor)
//   · 물때는 가장 가까운 관측소, 시각은 +09:00 (옛 앱 5.64)
//   · 「현재 위치」는 옛 앱처럼 로그인하신 분만.
private val DIRS = listOf("북","북북동","북동","동북동","동","동남동","남동","남남동","남","남남서","남서","서남서","서","서북서","북서","북북서")
fun dirName(d: Double) = t(DIRS[(Math.round((d % 360) / 22.5).toInt()) % 16])
fun windColor(kt: Double) = Color(when { kt < 8 -> 0xFF5FB894; kt < 14 -> 0xFF9CC08A; kt < 20 -> 0xFFD9AE63; kt < 27 -> 0xFFDE9068; else -> 0xFFE4756A })
fun waveColor(m: Double) = Color(when { m < 0.5 -> 0xFF5FB894; m < 1.0 -> 0xFF9CC08A; m < 1.5 -> 0xFFD9AE63; m < 2.5 -> 0xFFDE9068; else -> 0xFFE4756A })
private val WD = listOf("월","화","수","목","금","토","일")

// 옛 앱 tideAt — 이웃한 만조·간조 사이를 반주기 코사인으로 잇는다. 자료 밖은 비운다.
fun tideAt(ts: Long, p: List<Wx.TP>): Double? {
    if (p.size < 2 || ts < p.first().t || ts > p.last().t) return null
    for (i in 0 until p.size - 1) if (ts >= p[i].t && ts <= p[i + 1].t) {
        val f = (ts - p[i].t).toDouble() / (p[i + 1].t - p[i].t)
        return p[i].v + (p[i + 1].v - p[i].v) * (1 - Math.cos(Math.PI * f)) / 2
    }
    return null
}

// 날씨를 볼 자리 — 사람이 고른 것(bt_wxcur) → 배 홈포트(lat·lon) → 없음
data class WxPlace(val id: String, val name: String, val lat: Double, val lon: Double)
fun wxPlace(c: Context, boat: JsonObject?): WxPlace? {
    val p = c.getSharedPreferences("baetnil", Context.MODE_PRIVATE).getString("bt_wxcur", null)
    p?.let { runCatching { val o = kr.baetnil.app.data.Json.parse(it).jsonObject; return WxPlace(o.s("id") ?: "", o.s("name") ?: "", o.n("lat")!!, o.n("lon")!!) } }
    val la = boat?.n("lat"); val lo = boat?.n("lon")
    if (la != null && lo != null) return WxPlace("port@" + boat.s("id"), boat.s("port")?.ifBlank { null } ?: t("홈포트"), la, lo)
    return null
}
fun setWxPlace(c: Context, p: WxPlace) = c.getSharedPreferences("baetnil", Context.MODE_PRIVATE).edit()
    .putString("bt_wxcur", kr.baetnil.app.data.Json.str(buildJsonObject { put("id", p.id); put("name", p.name); put("lat", p.lat); put("lon", p.lon) })).apply()

@SuppressLint("MissingPermission")
fun lastFix(c: Context): Pair<Double, Double>? {
    val lm = c.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    return listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER, LocationManager.PASSIVE_PROVIDER)
        .mapNotNull { runCatching { lm.getLastKnownLocation(it) }.getOrNull() }.maxByOrNull { it.time }?.let { it.latitude to it.longitude }
}

@Composable
fun WxScreen(onLogin: () -> Unit) {
    val c = LocalContext.current
    val scope = rememberCoroutineScope()
    val boat by Store.boat.collectAsState(initial = null)
    val wx by Wx.wx.collectAsState()
    val tide by Wx.tide.collectAsState()
    val err by Wx.err.collectAsState()
    var place by remember(boat) { mutableStateOf(wxPlace(c, boat)) }
    var msg by remember { mutableStateOf<String?>(null) }
    val perm = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { g ->
        if (g.values.any { it }) lastFix(c)?.let { (la, lo) -> place = WxPlace("gps", t("현재 위치"), la, lo).also { setWxPlace(c, it) } }
            ?: run { msg = t("위치를 가져오지 못했습니다.") }
    }
    LaunchedEffect(place) { place?.let { p -> scope.launch { Wx.load(p.lat, p.lon) }; scope.launch { Wx.loadTide() } } }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedButton({
                if (Auth.user() == null) { msg = "login"; return@OutlinedButton }
                if (ContextCompat.checkSelfPermission(c, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED)
                    lastFix(c)?.let { (la, lo) -> place = WxPlace("gps", t("현재 위치"), la, lo).also { setWxPlace(c, it) } } ?: run { msg = t("위치를 가져오지 못했습니다.") }
                else perm.launch(arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION))
            }) { Text(t("현재 위치")) }
            place?.let { Text(it.name, Modifier.align(Alignment.CenterVertically), fontWeight = FontWeight.SemiBold) }
        }
        if (msg == "login") Card { Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(t("현재 위치는 로그인하신 분만 사용할 수 있습니다.") + "\n" + t("로그인하시거나, 지점을 직접 추가해 주세요."))
            Button(onLogin) { Text(t("로그인")) }
        } } else msg?.let { Text(it, color = MaterialTheme.colorScheme.error) }
        // 해상 특보 — 옛 앱 wxAlertBox (머리 바로 밑)
        WxAlertBox(place?.lat, place?.lon, boat)
        if (place == null) {
            Text(t("날씨를 볼 위치를 아직 선택하지 않았습니다.") + "\n" + t("배를 등록하지 않아도 날씨와 물때는 볼 수 있습니다."), color = MaterialTheme.colorScheme.onSurfaceVariant)
            return@Column
        }
        val hours = remember(wx) { Wx.hours() }
        if (hours.isEmpty()) { Text(t(if (err) "날씨 정보를 불러오지 못했습니다" else "날씨 정보를 불러오는 중입니다…")); return@Column }
        val spot = remember(tide, place) { place?.let { Wx.nearestSpot(it.lat, it.lon) } }
        val tp = remember(spot) { spot?.first?.let { Wx.tidePts(it) } ?: emptyList() }
        val nowIdx = hours.indexOfLast { it.first <= System.currentTimeMillis() }.coerceAtLeast(0)
        var sel by remember(wx) { mutableIntStateOf(nowIdx) }
        val off = ((wx?.get("w") as? JsonObject ?: wx?.get("m") as? JsonObject)?.get("utc_offset_seconds") as? JsonPrimitive)?.intOrNull ?: 0
        val zo = ZoneOffset.ofTotalSeconds(off)
        fun ldt(ms: Long) = LocalDateTime.ofEpochSecond(ms / 1000, 0, zo)
        val (ts, n) = hours[sel]
        val d = ldt(ts)
        // 고른 시각 머리 — 옛 앱 「12/12(토) 08시 · 조위 14cm」
        Card { Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedButton({ if (sel > 0) sel-- }, contentPadding = PaddingValues(0.dp), modifier = Modifier.size(44.dp)) { Text("◀") }
            Column(Modifier.weight(1f).padding(horizontal = 8.dp)) {
                val tv = tideAt(ts, tp)
                Text("${d.monthValue}/${d.dayOfMonth}(${t(WD[d.dayOfWeek.value - 1])}) ${"%02d".format(d.hour)}" + t("시") +
                    (tv?.let { " · " + t("조위") + " " + Math.round(it * 100) + "cm" } ?: ""), fontWeight = FontWeight.Bold, fontSize = 17.sp)
                sun(wx, d.toLocalDate())?.let { (a, b) -> Text(t("일출") + " " + a + " · " + t("일몰") + " " + b, fontSize = 13.sp) }
                Text(listOfNotNull(n.wind?.let { t("바람") + " " + Math.round(it) + "kt" + (n.dir?.let { x -> " " + dirName(x) } ?: "") },
                    n.gust?.let { t("돌풍") + " " + Math.round(it) }, n.wave?.let { t("파고") + " " + "%.1f".format(it) + "m" },
                    n.temp?.let { Math.round(it).toString() + "°" }).joinToString(" · "), fontSize = 13.sp)
            }
            OutlinedButton({ if (sel < hours.size - 1) sel++ }, contentPadding = PaddingValues(0.dp), modifier = Modifier.size(44.dp)) { Text("▶") }
        } }
        // 출항 가능 여부 (배에 한계를 정해 둔 것만)
        val spec = boat?.get("spec") as? JsonObject
        val warns = Wx.warnings(spec, n)
        if (boat != null && spec != null) Card { Column(Modifier.padding(14.dp)) {
            val bad = warns.any { it.high }
            Text(t(if (bad) "출항하지 마세요" else if (warns.isNotEmpty()) "조심하세요" else "출항해도 좋습니다"), fontWeight = FontWeight.Bold,
                color = Color(if (bad) 0xFFF05B52 else if (warns.isNotEmpty()) 0xFFE8B33C else 0xFF46B87C))
            warns.forEach { Text(t(it.text), fontSize = 13.sp) }
        } }
        // 시각별 가로 표
        val hs = rememberScrollState()
        LaunchedEffect(wx) { hs.scrollTo((nowIdx * 54 * c.resources.displayMetrics.density).toInt()) }
        Row {
            Column(Modifier.width(58.dp)) { listOf("시각", "바람", "풍속 kt", "돌풍", "파고 m", "기온", "비 mm", "조위", "cm").forEach { Cell(t(it), bold = true) } }
            Row(Modifier.horizontalScroll(hs)) {
                hours.forEachIndexed { i, (tt, h) ->
                    Column(Modifier.width(54.dp).clickable { sel = i }
                        .then(if (i == sel) Modifier.border(1.dp, MaterialTheme.colorScheme.onSurface, RoundedCornerShape(8.dp)) else Modifier),
                        horizontalAlignment = Alignment.CenterHorizontally) {
                        Cell("%02d".format(ldt(tt).hour))
                        Box(Modifier.height(28.dp), contentAlignment = Alignment.Center) {
                            h.dir?.let { Text("➤", Modifier.rotate((it + 90).toFloat()), color = windColor(h.wind ?: 0.0)) }
                        }
                        Cell(h.wind?.let { Math.round(it).toString() } ?: "—", color = h.wind?.let { windColor(it) })
                        Cell(h.gust?.let { Math.round(it).toString() } ?: "—")
                        Cell(h.wave?.let { "%.1f".format(it) } ?: "—", color = h.wave?.let { waveColor(it) })
                        Cell(h.temp?.let { Math.round(it).toString() + "°" } ?: "—")
                        Cell(h.rain?.takeIf { it > 0 }?.let { "%.1f".format(it) } ?: "·")
                        val tv = tideAt(tt, tp)
                        Box(Modifier.height(28.dp).fillMaxWidth()) {
                            if (tv != null) {
                                val lo = tp.minOf { it.v }; val hi = tp.maxOf { it.v }
                                Canvas(Modifier.fillMaxSize()) {
                                    val y = size.height * (1 - ((tv - lo) / (hi - lo).coerceAtLeast(0.01)).toFloat())
                                    drawCircle(Color(0xFF7FA8C9), 3f, Offset(size.width / 2, y))
                                }
                            }
                        }
                        Cell(tv?.let { Math.round(it * 100).toString() } ?: "—")
                    }
                }
            }
        }
        // 물때 — 가까운 관측소의 만조·간조 (오늘·내일)
        if (spot != null) Card { Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(t("물때") + " · " + (spot.first.s("name") ?: "") + " (" + Math.round(spot.second) + "km)", fontWeight = FontWeight.Bold)
            val now = System.currentTimeMillis()
            tp.filter { it.t >= now - 3 * 3600_000L }.take(8).forEach { p ->
                val x = LocalDateTime.ofEpochSecond(p.t / 1000, 0, ZoneOffset.of(spot.first.s("tz") ?: "+09:00"))
                Text("${x.monthValue}/${x.dayOfMonth} ${"%02d:%02d".format(x.hour, x.minute)}  " + t(if (p.hi) "만조" else "간조") + "  " + Math.round(p.v * 100) + "cm")
            }
            (tide?.s("source"))?.let { Text(it, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant) }
        } }
        Text("Open-Meteo", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun Cell(s: String, bold: Boolean = false, color: Color? = null) =
    Box(Modifier.height(28.dp).fillMaxWidth(), contentAlignment = Alignment.Center) {
        Text(s, fontSize = 13.sp, fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal, color = color ?: MaterialTheme.colorScheme.onSurface, textAlign = TextAlign.Center, maxLines = 1)
    }

// 그날 일출·일몰 (옛 앱 — 예보의 daily.sunrise / sunset)
private fun sun(wx: JsonObject?, day: LocalDate): Pair<String, String>? {
    val d = (wx?.get("w") as? JsonObject)?.get("daily") as? JsonObject ?: return null
    val days = (d["time"] as? JsonArray)?.map { it.jsonPrimitive.content } ?: return null
    val i = days.indexOf(day.toString()); if (i < 0) return null
    fun hm(k: String) = ((d[k] as? JsonArray)?.getOrNull(i) as? JsonPrimitive)?.content?.substringAfter("T")?.take(5)
    return (hm("sunrise") ?: return null) to (hm("sunset") ?: return null)
}
