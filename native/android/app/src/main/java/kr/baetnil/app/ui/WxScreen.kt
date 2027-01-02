package kr.baetnil.app.ui

import androidx.compose.ui.draw.clip
import android.content.Context
import androidx.compose.foundation.background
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
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.data.*
import kr.baetnil.app.I18n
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

// 날씨를 볼 자리 — 옛 앱 wxCur: 보던 곳(bt_wxcur, 계정 칸) → 지점 목록 첫 것 → 없음.
//   배를 열 때 그 배 홈포트로 날씨 지점을 맞추는 일(syncPortSpot)은 Shell 이 한다(옛 앱 — 켤 때 · 배를 바꿀 때 · 배를 고칠 때).
data class WxPlace(val id: String, val name: String, val lat: Double, val lon: Double)
fun wxPlace(c: Context, boat: JsonObject?): WxPlace? {
    val o = Spots.cur() ?: return null
    return WxPlace(o.s("id") ?: "", o.s("name") ?: "", o.n("lat") ?: return null, o.n("lon") ?: return null)
}

// 옛 앱 wxGeoTried — 지점이 없으면 한 번만 곧바로 현재 위치로 시작한다(묻지 않는다)
internal var wxGeoTried = false     // 오늘 화면 「현재 위치 날씨 보기」 가 다시 false 로 돌려 한 번 더 묻게 한다

@Composable
fun WxScreen(onLogin: () -> Unit) {
    val c = LocalContext.current
    val scope = rememberCoroutineScope()
    val boat by Store.boat.collectAsState(initial = null)
    val ver by Spots.ver.collectAsState()
    val locked by Store.locked.collectAsState()
    val wx by Wx.wx.collectAsState()
    val tide by Wx.tide.collectAsState()
    val tpk by Wx.tidePack.collectAsState()      // 옛 tidePackSpots — 나라 물때 (일본)
    val err by Wx.err.collectAsState()
    val loadingWx by Wx.loading.collectAsState()
    val place = remember(boat, ver) { wxPlace(c, boat) }
    val spots = remember(ver) { Spots.list() }
    // "" 날씨 · "list" 날씨 지점(지점 관리) · "pick" 지점 추가·수정 — 옛 앱 wxSpotList · wxSpotPick
    var page by remember { mutableStateOf("") }
    var editing by remember { mutableStateOf<JsonObject?>(null) }
    var busy by remember { mutableStateOf(false) }
    var specOpen by remember { mutableStateOf(false) }      // 옛 airDraftEdit · marginEdit → openBoat('spec')
    val btick by Bridge.tick.collectAsState()
    val fix = rememberFix("현재 위치 날씨·물때")
    // 옛 앱 wxUseGPS — 받으면 「현재 위치」 를 보는 곳으로 둔다(목록에는 넣지 않는다). 못 받으면 화면이 까닭을 말한다.
    fun useGps() { busy = true; fix(false, 300000L) { ll -> busy = false; if (ll != null) Spots.useGps(ll.lat, ll.lon, t("현재 위치")) } }
    LaunchedEffect(place) { place?.let { p -> scope.launch { Wx.load(p.lat, p.lon) }; if (Wx.needKr(p.lat, p.lon, Store.boatNowOrNull())) scope.launch { Wx.loadTide() }; scope.launch { Cur.load(p.lat, p.lon) }
        scope.launch { Wx.tidePackSync(p.lat, p.lon) } } }     // ★★★ 5.10 — 보고 있는 날씨 지점이 그 나라 물이면 그 나라 물때도 받는다
    LaunchedEffect(place == null) { if (place == null && !wxGeoTried) { wxGeoTried = true; useGps() } }

    if (page == "list") { SpotList(locked, place?.id, spots, onBack = { page = "" }, onAdd = { editing = null; page = "pick" },
        onEdit = { editing = it; page = "pick" }); return }
    if (page == "pick") { SpotPick(editing, onCancel = { page = "list" }, onSaved = { page = "" }); return }
    if (specOpen && boat?.s("id") != null) { SpecScreen(boat!!.s("id")!!) { specOpen = false }; return }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (place == null) {
            if (busy || !wxGeoTried) { NoneText(t("현재 위치를 확인하는 중입니다…")); return@Column }
            // ★ 옛 앱 — 못 받은 까닭이 셋이다(로그인 · 앱 안 동의 · 기기 권한). 까닭이 다르면 하는 말도 단추도 달라야 한다.
            val noIn = Auth.user() == null
            val noYes = !noIn && !kr.baetnil.app.Loc.ok()
            Card(Modifier.fillMaxWidth(), shape = OldCardShape, colors = oldCardColors()) { Column(Modifier.padding(16.dp).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(t("날씨 · 물때"), fontWeight = FontWeight.Bold, fontSize = 17.sp)
                Text(when {
                    noIn -> t("현재 위치는 로그인하신 분만 사용할 수 있습니다.") + "\n" + t("로그인하시거나, 지점을 직접 추가해 주세요.")
                    noYes -> t("위치정보 이용에 아직 동의하지 않으셨습니다.") + "\n" + t("앱에서 동의하시거나, 지점을 직접 추가해 주세요.")
                    else -> t("현재 위치를 가져오지 못했습니다.") + "\n" + t("설정에서 위치 권한을 허용하시거나, 지점을 직접 추가해 주세요.")
                }, textAlign = TextAlign.Center)
                Row(Modifier.padding(top = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    when {
                        noIn -> OkButton(onLogin, Modifier.heightIn(min = 48.dp)) { Text(t("로그인"), fontSize = 16.sp) }
                        noYes -> OkButton({ useGps() }, Modifier.heightIn(min = 48.dp)) { Text(t("동의하기"), fontSize = 16.sp) }
                        else -> PlainButton({ useGps() }, Modifier.heightIn(min = 48.dp)) { Text(t("현재 위치 다시 시도"), fontSize = 16.sp) }
                    }
                    // 옛 body.locked [onclick*="needEdit("] — 보기 전용이면 감춘다
                    if (!locked) PlainButton({ scope.launch { if (needEdit("날씨 지점을 추가합니다.")) { editing = null; page = "pick" } } },
                        Modifier.heightIn(min = 48.dp)) { Text(t("지점 직접 추가"), fontSize = 16.sp) }
                }
            } }
            return@Column
        }
        // 머리 — 옛 앱 .wxspots: 「현재 위치」 · 지점마다 하나(이름은 nameFor) · 「지점 관리」(편집 중일 때만)
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OldFilter(place.id == "gps", { useGps() }, { Text(t("현재 위치"), fontSize = 16.sp) })
            spots.forEach { s2 -> val id = s2.s("id") ?: ""
                OldFilter(place.id == id, { Spots.pick(id) }, { Text(Names.nameFor(s2.s("name")), fontSize = 16.sp) }) }
            if (!locked) OldFilter(false, { page = "list" }, { Text(t("지점 관리"), fontSize = 16.sp) })
        }
        // 옛 wxUseGPS — 「현재 위치」 를 누르고 받는 동안
        if (busy) NoneText(t("현재 위치 확인 중…"))   // 옛 #wxStatus .mrnone
        // ★ 옛 renderWeather — 받아 둔 날씨가 이 지점 것이 아니면(다른 지점 것이면) 그 날씨를 이 이름으로 붙이지 않는다
        val mine = Wx.isFor(wx, place.lat, place.lon)
        val hours = remember(wx) { Wx.hours() }
        if (!mine || hours.isEmpty()) {
            if (!err || loadingWx) NoneText(t("날씨 불러오는 중…"))   // 옛 #wxStatus .mrnone
            // 옛 .mrnone — 두 줄 · 빈 줄 · [다시 시도](.tab)
            else Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                NoneText(t("날씨를 불러오지 못했습니다.") + "\n" + t("인터넷 연결을 확인한 뒤 다시 시도해 주세요."))
                OldFilter(false, { scope.launch { Wx.load(place.lat, place.lon, force = true) } }, { Text(t("다시 시도")) }, modifier = Modifier.padding(top = 17.dp))
            }
            return@Column
        }
        // 옛 W._noWx — 해상만 받고 날씨는 못 받았다
        // 옛 .mrnone 왼쪽(margin 4 0 0 · padding 6 16) · [다시 시도](.minib.blu)
        if (wx?.get("w") !is JsonObject) Row(Modifier.padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(t("날씨 데이터를 받지 못했습니다"), fontSize = 12.5.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))
            MiniBtn(t("다시 시도"), blu = true) { scope.launch { Wx.load(place.lat, place.lon, force = true) } }
        }
        // 옛 wxAgeText — 한 시간 넘은 예보면 몇 시간 전 것인지, 뒤에서 새로 받는 중이면 그것도
        Wx.ageH(wx)?.let { h ->
            Text(I18n.tsub("{n}시간 전 예보", mapOf("n" to h)) + (if (loadingWx) " · " + t("최신 예보를 불러오는 중…") else ""),
                Modifier.padding(top = 4.dp), fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 왼쪽(margin 4 0 0)
        }
        // 해상 특보 — 옛 앱 wxAlertBox (머리 바로 밑)
        WxAlertBox(place.lat, place.lon, boat)
        // ★ 옛 tideSource — 관 물때표는 가까운 관측소(150km 안)만, 없으면 손으로 넣은 오늘 물때. 먼 관측소 물때를 이 자리 것으로 보이면 안 된다
        val hcv by HcJs.ver.collectAsState()
        val src = remember(tide, tpk, place, btick, hcv) { place?.let { Bridge.source(c, it.lat, it.lon) } }
        // 관 물때표도 손입력도 없으면 조화상수 셈을 부탁한다 (옛 tideSource 의 셋째 갈래)
        LaunchedEffect(place, src == null) { val p = place; if (src == null && p != null && !HcJs.tried(p.lat, p.lon)) HcJs.want(c, p.lat, p.lon) }
        val spot = remember(tide, tpk, place, src) { if (src != null && !src.manual && !src.hc && !src.est) place?.let { Wx.nearestSpot(it.lat, it.lon) } else null }
        val tp = src?.pts ?: emptyList()
        val nowIdx = hours.indexOfLast { it.first <= System.currentTimeMillis() }.coerceAtLeast(0)
        var sel by remember(wx) { mutableIntStateOf(nowIdx) }
        val off = ((wx?.get("w") as? JsonObject ?: wx?.get("m") as? JsonObject)?.get("utc_offset_seconds") as? JsonPrimitive)?.intOrNull ?: 0
        val zo = ZoneOffset.ofTotalSeconds(off)
        fun ldt(ms: Long) = LocalDateTime.ofEpochSecond(ms / 1000, 0, zo)
        val (ts, n) = hours[sel]
        val d = ldt(ts)
        // 고른 시각 머리 — 옛 앱 「12/12(토) 08시 · 조위 14cm」
        // 옛 .selbar — 유리 칸 · 모서리 14 · 안쪽 9×10 · 높이 52↑ · 사이 8 · [◀](.mrbtn.selmv) .selmid [▶]
        //   .selmid{12.5px #C4C8CD 줄 1.55} · >b{13.5px #F2F3F5} · .selw{11.5px #9BA1A9}
        val slk = lookOf(Store.theme.collectAsState().value)
        Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).background(OldColor.of(0x091827, 0.55, slk), androidx.compose.foundation.shape.RoundedCornerShape(14.dp))
            .padding(horizontal = 10.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            PlainButton({ if (sel > 0) sel-- }, contentPadding = PaddingValues(0.dp), modifier = Modifier.size(44.dp)) { Text("◀") }
            Column(Modifier.weight(1f)) {
                val tv = tideAt(ts, tp)
                Text(androidx.compose.ui.text.buildAnnotatedString {
                    pushStyle(androidx.compose.ui.text.SpanStyle(fontSize = 13.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xF2F3F5, slk)))
                    append("${d.monthValue}/${d.dayOfMonth}(${t(WD[d.dayOfWeek.value - 1])}) ${"%02d".format(d.hour)}" + t("시")); pop()
                    if (tv != null) {
                        pushStyle(androidx.compose.ui.text.SpanStyle(fontSize = 12.5.sp, color = OldColor.of(0xC4C8CD, slk))); append(" · " + t("조위") + " ")
                        pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append(Oth.nU(Math.round(tv * 100).toString(), "cm")); pop(); pop()
                    }
                }, lineHeight = (12.5 * 1.55).sp)
                sun(wx, d.toLocalDate())?.let { (a, b) -> Text(t("일출") + " " + a + " · " + t("일몰") + " " + b, fontSize = 11.5.sp, color = OldColor.of(0x9BA1A9, slk)) }
                // 옛 renderWxSel — 예보를 못 받은 칸(null)은 「—」 로 둔다 (파고 칸과 같게)
                val wl = t("바람") + " " + (n.wind?.let { Math.round(it).toString() + "kt" } ?: "—") + (n.dir?.let { x -> " " + dirName(x) } ?: "") +
                    " · " + I18n.tsub("돌풍 {g}", mapOf("g" to (n.gust?.let { Math.round(it).toString() } ?: "—"))) +
                    " · " + t("파고") + " " + (n.wave?.let { "%.1f".format(it) + "m" } ?: "—") + (n.temp?.let { " · " + Math.round(it) + "°" } ?: "")
                Text(wl, fontSize = 11.5.sp, color = OldColor.of(0x9BA1A9, slk))
            }
            PlainButton({ if (sel < hours.size - 1) sel++ }, contentPadding = PaddingValues(0.dp), modifier = Modifier.size(44.dp)) { Text("▶") }
        }
        // ★ 옛 boatWxCard — 배 기준 경고 카드 (고른 시각으로 판단한다 — 지금이 아니라 내가 나갈 시각). 기준을 하나도 안 넣었으면 넣으라고 한 번 알려 준다
        // 옛 krCurrentKt — 조류예보(시계열)가 10km 안에 있으면 그것을 쓴다
        val curData by Cur.data.collectAsState()
        val cn = remember(place, curData) { Cur.nearAt(place.lat, place.lon) }
        val krv by News.kr.collectAsState()
        boat?.let { b -> BoatWxCard(b, n, ts, d, remember(ts, cn, krv) { Cur.kt(ts, cn, place.lat, place.lon) }, cn != null) { specOpen = true } }
        // ── 조류 (5.10): 10km 안에 조류예보 지점이 있고, 값이 하나라도 있을 때만
        val curs = remember(hours, cn) { hours.map { Cur.at(it.first, cn) } }
        val curOn = curs.any { it != null }
        // 시각별 가로 표
        val hs = rememberScrollState()
        LaunchedEffect(wx) { hs.scrollTo((nowIdx * 34 * c.resources.displayMetrics.density).toInt()) }   // 옛 COLW 34
        Row {
            // 옛 .wlbl — 폭 62(러시아어 84) · 10px 600 var(--tm) · 안쪽 6 · 높이 26, 단위는 <i> 9px var(--td)
            Column(Modifier.width(if (I18n.lang() == "ru") 84.dp else 62.dp)) {
                Spacer(Modifier.height(18.dp))   // 옛 .wdrow 날짜 머리 줄 자리(18)
                Wlbl("시각"); Wlbl("바람"); Wlbl("풍속", Oth.uSym("kt")); Wlbl("돌풍"); Wlbl("파고", Oth.uSym("m")); Wlbl("기온"); Wlbl("비", Oth.uSym("mm"))
                if (curOn) { Wlbl("조류"); Wlbl("", Oth.uSym("kt")) }
                Wlbl("조위", h = 44); Wlbl("", Oth.uSym("cm"))
            }
            Column(Modifier.horizontalScroll(hs)) {
            // 옛 rowDate — 날짜 머리 (0시마다 새 칸). 8칸 이상이면 그날 일출·일몰을 곁들인다
            val spans = remember(hours, off) {
                val out = ArrayList<Triple<LocalDateTime, Int, Int>>()
                hours.forEachIndexed { i, (tt, _) -> val x = ldt(tt); if (x.hour == 0 || i == 0) out.add(Triple(x, i, 1)) else if (out.isNotEmpty()) out[out.size - 1] = out.last().let { Triple(it.first, it.second, it.third + 1) } }
                out
            }
            Row {
                spans.forEach { (x, _, cnt) ->
                    // 옛 마지막 .wdate{10px · 600 · #8FA6B8 · 왼쪽 선 rgba(255,255,255,.09) · 왼쪽 6} · .wsun{500 · #9AA7B4 · 왼쪽 8}
                    val dlk = lookOf(Store.theme.collectAsState().value)
                    Row(Modifier.width((cnt * 34).dp).height(18.dp).drawBehind { drawLine(OldColor.of(0xFFFFFF, 0.09, dlk), Offset(0f, 0f), Offset(0f, size.height), 1.dp.toPx()) }
                        .padding(start = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(mdW(x), fontSize = 10.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, color = OldColor.of(0x8FA6B8, dlk))
                        if (cnt >= 8) sun(wx, x.toLocalDate())?.let { (a, b) ->
                            Text(t("일출") + " " + a + " · " + t("일몰") + " " + b, Modifier.padding(start = 8.dp), fontSize = 10.sp, fontWeight = FontWeight.Medium,
                                color = OldColor.of(0x9AA7B4, dlk), maxLines = 1)
                        }
                    }
                }
            }
            Row {
                hours.forEachIndexed { i, (tt, h) ->
                    Column(Modifier.width(34.dp).clickable { sel = i }   // 옛 COLW 34
                        .then(if (i == sel) Modifier.border(1.dp, MaterialTheme.colorScheme.onSurface, RoundedCornerShape(8.dp)) else Modifier),
                        horizontalAlignment = Alignment.CenterHorizontally) {
                        // ★ 5.36 — 밤 칸은 그 날 실제 일출·일몰로 칠한다. 일출·일몰을 못 받았으면 6시 전·20시 뒤로 어림
                        // 옛 .wch — 10px 500 var(--tm)
                        Box(Modifier.height(26.dp).fillMaxWidth().background(if (isNight(wx, ldt(tt))) Color.Black.copy(alpha = .22f) else Color.Transparent), contentAlignment = Alignment.Center) {
                            Text("%02d".format(ldt(tt).hour), fontSize = 10.sp, fontWeight = FontWeight.Medium, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.value)))
                        }
                        Box(Modifier.height(26.dp), contentAlignment = Alignment.Center) {
                            h.dir?.let { Text("➤", Modifier.rotate((it + 90).toFloat()), color = windColor(h.wind ?: 0.0), fontSize = 12.sp) }   // 옛 .wxarrow.sm 12px
                        }
                        // 옛 표 — 값 칸은 굵게(.wcv), 돌풍·기온은 흐리게(.wcv.dim), 빈 칸은 「·」, 풍속은 그 색을 옅게 바탕에
                        val dimC = OldColor.of(0x84898F, lookOf(Store.theme.value)); val noneC = OldColor.of(0x5A5F66, lookOf(Store.theme.value))
                        h.wind?.let { k -> Box(Modifier.background(windColor(k).copy(alpha = 0x22 / 255f))) { Cell(Math.round(k).toString(), color = windColor(k), w = FontWeight.Bold) } }
                            ?: Cell("·", color = noneC)
                        Cell(h.gust?.let { Math.round(it).toString() } ?: "·", color = dimC, w = FontWeight.SemiBold)
                        Cell(h.wave?.let { Oth.decL("%.1f".format(java.util.Locale.US, it)) } ?: "·", color = h.wave?.let { waveColor(it) } ?: noneC, w = FontWeight.Bold)
                        Cell(h.temp?.let { Math.round(it).toString() + "°" } ?: "·", color = dimC, w = FontWeight.SemiBold)
                        // 옛 wxRainStyle — 안 오면 흐리게, 1mm · 5mm 를 넘을수록 짙게 (5mm 넘으면 바탕까지)
                        val rn = h.rain ?: 0.0
                        Box(Modifier.padding(horizontal = 4.dp).then(if (rn >= 5) Modifier.background(Color(0x292E86D4), RoundedCornerShape(5.dp)) else Modifier)) {
                            Cell(if (rn > 0) Oth.decL("%.1f".format(java.util.Locale.US, rn)) else "·", w = if (rn >= 1) FontWeight.Bold else FontWeight.SemiBold,
                                color = Color(if (rn <= 0) 0xFF3A4652 else if (rn < 1) 0xFF7FA8C9 else if (rn < 5) 0xFF4FA3E3 else 0xFF2E86D4))
                        }
                        if (curOn) {
                            val cc = curs[i]
                            Box(Modifier.height(26.dp), contentAlignment = Alignment.Center) {
                                val cd = cc?.dir
                                if (cd != null) Text("➤", Modifier.rotate((cd - 90).toFloat()), color = OldColor.of(0x7FC8C2, lookOf(Store.theme.value)), fontSize = 11.sp) else Text("·")
                            }
                            Cell(cc?.let { Oth.decL("%.1f".format(java.util.Locale.US, it.kt)) } ?: "·", color = OldColor.of(0x7FC8C2, lookOf(Store.theme.value)))
                        }
                        val tv = tideAt(tt, tp)
                        Box(Modifier.height(44.dp).fillMaxWidth()) {   // 옛 조위 줄 높이 44
                            if (tv != null) {
                                val lo = tp.minOf { it.v }; val hi = tp.maxOf { it.v }
                                Canvas(Modifier.fillMaxSize()) {
                                    val y = size.height * (1 - ((tv - lo) / (hi - lo).coerceAtLeast(0.01)).toFloat())
                                    drawCircle(OldColor.of(0x7FA8C9, lookOf(Store.theme.value)), 3f, Offset(size.width / 2, y))
                                }
                            }
                        }
                        Cell(tv?.let { Math.round(it * 100).toString() } ?: "—")
                    }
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
            // ★ 옛 tideFromLine — 지금 보고 있는 자리의 물때가 어느 자료에서 왔는지 밝힌다. 라이선스 의무다. 지우지 마십시오.
            //   한국 자료는 「국립해양조사원」 한 줄 그대로, 나라 물때(일본 気象庁)는 「지점 · 출처」 (政府標準利用規約)
            val from = Wx.tideSpotFrom(spot.first)
            if (from.isEmpty() || from.contains("국립해양조사원")) (tide?.s("source"))?.let { Text(it, fontSize = 11.sp, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.value))   /* 옛 .wxfoot 11px var(--tm) */) }
            else Text(Names.nameFor(spot.first.s("name")) + " · " + from, fontSize = 11.sp, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.value))   /* 옛 .wxfoot 11px var(--tm) */)
        } }
        // 옛 bridgeCard — 표 밑 「다리 통과높이」 (기본 시각은 고른 시각)
        BridgeCard(place, src, hours[sel].first, boat, locked) { specOpen = true }
        HcNote(src)
        // 옛 wxfoot — 조류 출처 (공공누리 제1유형)
        if (curOn && cn != null) Text(I18n.tsub("조류 — {spot} 조류예보 지점({km}km) · 해양수산부 국립해양조사원 조류예보",
            mapOf("spot" to Names.nameFor(cn.s.s("n")), "km" to "%.1f".format(java.util.Locale.US, Math.round(cn.dist * 10) / 10.0))),
            fontSize = 11.sp, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.value))   /* 옛 .wxfoot 11px var(--tm) */)
        // ★★★ 4.139 — Open-Meteo 출처. 지우지 마십시오 — 면허(CC BY 4.0) 조건입니다
        Text(t("날씨·해상 예보 자료") + " — Open-Meteo.com (CC BY 4.0)", fontSize = 11.sp, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.value))   /* 옛 .wxfoot 11px var(--tm) */)
    }
}

@Composable
private fun Cell(s: String, bold: Boolean = false, color: Color? = null, w: FontWeight? = null) =
    // 옛 .wc{34 · 높이 26 · 11px} · .wcv{750} · .wcv.dim{#84898F · 600}
    Box(Modifier.height(26.dp).fillMaxWidth(), contentAlignment = Alignment.Center) {
        Text(s, fontSize = 11.sp, fontWeight = w?.let { if (it == FontWeight.Bold) FontWeight.ExtraBold else it } ?: if (bold) FontWeight.ExtraBold else FontWeight.Normal,
            color = color ?: MaterialTheme.colorScheme.onSurface, textAlign = TextAlign.Center, maxLines = 1,
            style = androidx.compose.ui.text.TextStyle(fontFeatureSettings = "tnum"))
    }

@Composable
private fun Wlbl(k: String, unit: String = "", h: Int = 26) {
    val lk = lookOf(Store.theme.collectAsState().value)
    Row(Modifier.height(h.dp).fillMaxWidth().padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        if (k.isNotEmpty()) Text(t(k), fontSize = 10.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, color = OldColor.of(0x8AA0B4, lk))
        if (unit.isNotEmpty()) Text(unit, fontSize = 9.sp, maxLines = 1, color = OldColor.of(0x6B8298, lk))
    }
}

private fun isNight(wx: JsonObject?, x: LocalDateTime): Boolean {
    val m = x.hour * 60 + x.minute + 30
    val s = sun(wx, x.toLocalDate()) ?: return x.hour < 6 || x.hour >= 20
    fun mins(v: String) = v.split(":").let { (it.getOrNull(0)?.toIntOrNull() ?: 0) * 60 + (it.getOrNull(1)?.toIntOrNull() ?: 0) }
    return m < mins(s.first) || m >= mins(s.second)
}
// 그날 일출·일몰 (옛 앱 — 예보의 daily.sunrise / sunset)
private fun sun(wx: JsonObject?, day: LocalDate): Pair<String, String>? {
    val d = (wx?.get("w") as? JsonObject)?.get("daily") as? JsonObject ?: return null
    val days = (d["time"] as? JsonArray)?.map { it.jsonPrimitive.content } ?: return null
    val i = days.indexOf(day.toString()); if (i < 0) return null
    fun hm(k: String) = ((d[k] as? JsonArray)?.getOrNull(i) as? JsonPrimitive)?.content?.substringAfter("T")?.take(5)
    return (hm("sunrise") ?: return null) to (hm("sunset") ?: return null)
}

// ★ 옛 boatWxCard 그대로 — 넘은 것 · 리프 · 자료가 없어 판단하지 못한 칸. 아무것도 없으면 「정해 둔 기준 안에 있습니다」
@Composable
private fun BoatWxCard(boat: JsonObject, n: Wx.Now, ts: Long, d: LocalDateTime, cur: Double?, curNear: Boolean, onSpec: () -> Unit) {
    val sem = LocalSem.current
    val spec = boat["spec"] as? JsonObject
    val ws = Wx.warnings(spec, n, cur)
    val type = (boat.s("type") ?: "").let { if (it == "fishery") "fishing" else it }
    val rf = Wx.reef(type, spec, n.wind)
    val anyLimit = Wx.LIMIT_LABEL.keys.any { Wx.lim(spec, it) > 0 }
    if (ws.isEmpty() && rf == null && !anyLimit) {
        // 옛 mrnone — 「배 길이를 입력해 두시면 …」 + [배 길이 입력]
        val raw = t("배 길이를 입력해 두시면 그에 맞는 <b>출항 한계 풍속·파고</b>를 자동으로 설정하고, 기준을 넘으면 알려 드립니다.")
        Column(Modifier.padding(top = 26.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(boldB(raw), color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, lineHeight = 21.25.sp)
            MiniBtn(t("배 길이 입력"), blu = true, onClick = onSpec)
        }
        return
    }
    // 옛 wxNum · wxUnit · wxNU — 파고 · 조류는 한 자리, 나머지는 정수
    fun num(v: Double, key: String) = if (key == "maxWave" || key == "maxCurrent") Oth.jsNum(Math.round(v * 10) / 10.0) else Math.round(v).toString()
    fun unit(key: String) = when (key) { "maxWave" -> "m"; "maxPeriod" -> t("초"); "minVis" -> "km"; else -> "kt" }
    fun nu(v: Double, key: String) = Oth.nU(num(v, key), unit(key))
    val ms = Wx.missing(spec, n, cur, curNear)
    val near = Wx.nearKm()
    val bad = ws.any { it.high }
    val okAll = ws.isEmpty() && rf == null && ms.isEmpty()
    val bd = if (bad) OldColor.of(0x7A3A30, lookOf(Store.theme.value)) else OldColor.of(0x24486C, lookOf(Store.theme.value))
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(OldColor.of(0x0A1828, lookOf(Store.theme.value))).border(1.dp, bd, RoundedCornerShape(10.dp))) {
        // 옛 .bwwhen — 「{when} 기준」 (고른 시각)
        Text(I18n.tsub("{when} 기준", mapOf("when" to mdW(d) + " " + I18n.tsub("{h}시", mapOf("h" to "%02d".format(d.hour))))),
            Modifier.padding(start = 13.dp, end = 13.dp, top = 8.dp), color = OldColor.of(0x93AABD, lookOf(Store.theme.value)), fontSize = 11.5.sp)
        if (near != null) Text(I18n.tsub("파도 값은 {km}km 떨어진 먼바다 지점의 값입니다", mapOf("km" to near)),
            Modifier.padding(start = 13.dp, end = 13.dp, top = 8.dp), color = OldColor.of(0x93AABD, lookOf(Store.theme.value)), fontSize = 11.5.sp)
        val wind = I18n.tsub("바람 {n}kt", mapOf("n" to Math.round(n.wind ?: 0.0)))
        val rows = buildList {
            if (okAll) add(Triple(t("정해 둔 기준 안에 있습니다"), wind, "ok"))
            else {
                if (rf != null) add(Triple(if (rf == 0) t("리프 없이 갈 수 있는 바람입니다") else I18n.tsub("메인세일 {n}단 리프", mapOf("n" to rf)), wind, if (rf >= 2) "mid" else "ok"))
                ws.forEach { w -> add(Triple(t(w.text), nu(w.value, w.key) + " · " + I18n.tsub("기준 {v}", mapOf("v" to nu(w.limit, w.key))), if (w.high) "high" else "mid")) }
                // ★ 값이 안 들어온 칸은 「못 쟀다」고 그대로 적는다. 조용히 넘기지 않는다
                ms.forEach { m -> add(Triple(I18n.tsub("{what}: 자료가 없어 판단하지 못했습니다", mapOf("what" to t(m.label))), t(m.why), "nodata")) }
            }
        }
        rows.forEachIndexed { i, r -> BwRow(r.first, r.second, r.third, i == rows.size - 1) }
    }
}

@Composable
private fun BwRow(head: String, sub: String, k: String, last: Boolean) {
    // 옛 .bwrow — 줄 사이 밑줄 #12283e(마지막 없음) · b 14px(.high #FF9A8A · .mid #f0c98a · .ok #7aefaa · .nodata #9fb6cc 바탕 #0e1f30) · span 12px #8a97a8
    val c = when (k) { "high" -> 0xFF9A8A; "mid" -> 0xF0C98A; "ok" -> 0x7AEFAA; "nodata" -> 0x9FB6CC; else -> 0xDFE8F2 }   // 테마에 따라 OldColor 로 바꾼다
    Column(Modifier.fillMaxWidth().background(if (k == "nodata") OldColor.of(0x0E1F30, lookOf(Store.theme.value)) else Color.Transparent)
        .drawBehind { if (!last) drawLine(OldColor.of(0x12283E, lookOf(Store.theme.value)), androidx.compose.ui.geometry.Offset(0f, size.height - 0.5f), androidx.compose.ui.geometry.Offset(size.width, size.height - 0.5f), 1.dp.toPx()) }
        .padding(horizontal = 13.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(head, color = OldColor.of(c, lookOf(Store.theme.value)), fontWeight = FontWeight.Bold, fontSize = 14.sp)
        Text(sub, color = OldColor.of(0x8A97A8, lookOf(Store.theme.value)), fontSize = 12.sp)
    }
}

// 옛 fmtMD — 러시아어는 일.월 (요일), 영어는 월/일 (요일), 한국어는 월/일(요일)
private fun mdW(d: LocalDateTime): String {
    val w = t(WD[d.dayOfWeek.value - 1])
    return when (I18n.lang()) {
        "ru" -> "${d.dayOfMonth}.${d.monthValue} ($w)"
        "en" -> "${d.monthValue}/${d.dayOfMonth} ($w)"
        else -> "${d.monthValue}/${d.dayOfMonth}($w)"
    }
}

// <b>…</b> 는 굵게
private fun boldB(s: String) = androidx.compose.ui.text.buildAnnotatedString {
    var at = 0
    Regex("<b>(.*?)</b>").findAll(s).forEach { m ->
        append(s.substring(at, m.range.first))
        pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append(m.groupValues[1]); pop()
        at = m.range.last + 1
    }
    append(s.substring(at))
}
