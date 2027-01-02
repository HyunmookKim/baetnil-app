package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.core.content.ContextCompat
import kotlinx.coroutines.delay
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.data.*
import kotlinx.coroutines.launch
import kr.baetnil.app.data.Json
import kr.baetnil.app.t

// ★ 홈포트 — 옛 앱 openBoatSetup 의 지도 · setupUseGPS · 배 정보(info)의 위치 줄 · openPortPick · portUseGPS · syncPortSpot.
//   이름만으로는 어디인지 알기 어렵고 부르는 이름도 사람마다 다르다 → 지도에서 찍어 두면 날씨·물때 지점으로도 바로 쓴다.
//   위치는 옛 앱 locMay 처럼 로그인한 분만 받는다. 화면이 열릴 때 저절로 부르는 것(quiet)은 아무것도 캐묻지 않는다.

// 로그인 화면으로 가는 길 (Shell 의 「로그인」 과 같은 곳)
val LocalToLogin = staticCompositionLocalOf<() -> Unit> { {} }

// 옛 앱 fmtDeg — 「N 34°44.820'」
fun fmtDeg(v: Double?, ns: Pair<String, String>): String {
    if (v == null) return "—"
    val d = Math.floor(Math.abs(v)).toInt(); val m = (Math.abs(v) - d) * 60
    return (if (v < 0) ns.second else ns.first) + " " + d + "°" + String.format(java.util.Locale.ROOT, "%.3f", m) + "'"
}

// 한 번 위치 읽기 — maxAge 안의 마지막 위치가 있으면 그것, 아니면 새로 받는다(시간이 지나면 못 받음)
@SuppressLint("MissingPermission")
fun oneFix(c: Context, maxAgeMs: Long, timeoutMs: Long, cb: (LL?) -> Unit) {
    val lm = c.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    val last = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER, LocationManager.PASSIVE_PROVIDER)
        .mapNotNull { runCatching { lm.getLastKnownLocation(it) }.getOrNull() }.maxByOrNull { it.time }
    if (last != null && System.currentTimeMillis() - last.time <= maxAgeMs) { cb(LL(last.latitude, last.longitude)); return }
    val provs = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER).filter { runCatching { lm.isProviderEnabled(it) }.getOrDefault(false) }
    if (provs.isEmpty()) { cb(null); return }
    val h = Handler(Looper.getMainLooper())
    var done = false
    lateinit var ls: LocationListener
    fun fin(l: Location?) {
        if (done) return; done = true
        runCatching { lm.removeUpdates(ls) }; h.removeCallbacksAndMessages(null)
        cb(l?.let { LL(it.latitude, it.longitude) })
    }
    ls = object : LocationListener {
        override fun onLocationChanged(l: Location) = fin(l)
        override fun onProviderEnabled(provider: String) {}
        override fun onProviderDisabled(provider: String) {}
        @Deprecated("옛 기기용") override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
    }
    provs.forEach { p -> runCatching { lm.requestLocationUpdates(p, 0L, 0f, ls, Looper.getMainLooper()) } }
    h.postDelayed({ fin(null) }, timeoutMs)
}

/**
 * 위치를 읽는 문 — 옛 앱 geoGet(locMay).
 * 반환하는 함수: (quiet, maxAge, 받으면) — quiet 이면 로그인·권한을 캐묻지 않고 조용히 못 받는다.
 */
@Composable
fun rememberFix(why: String = ""): (Boolean, Long, (LL?) -> Unit) -> Unit {
    val c = LocalContext.current
    val scope = rememberCoroutineScope()
    val toLogin = LocalToLogin.current
    var askLogin by remember { mutableStateOf(false) }
    var wait by remember { mutableStateOf<Pair<Long, (LL?) -> Unit>?>(null) }
    val perm = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { g ->
        val w = wait; wait = null
        if (w != null) { if (g.values.any { it }) oneFix(c, w.first, 15000L, w.second) else w.second(null) }
    }
    if (askLogin) AlertDialog({ askLogin = false },
        confirmButton = { TextButton({ askLogin = false; toLogin() }) { Text(t("로그인")) } },
        dismissButton = { TextButton({ askLogin = false }) { Text(t("취소")) } },
        text = { Text(t("현재 위치는 로그인하신 분만 사용할 수 있습니다.\n\n로그인하시겠습니까?\n(로그인하지 않아도 지도에서 위치를 직접 지정할 수 있습니다.)")) })
    return remember(c) {
        { quiet: Boolean, maxAge: Long, cb0: (LL?) -> Unit ->
            // ★ 실제로 받았을 때만 확인자료에 남긴다. 권한을 거절했으면 수집한 것이 없다 (옛 geoGet)
            val cb: (LL?) -> Unit = { ll -> if (ll != null && why.isNotEmpty()) runCatching { kr.baetnil.app.Loc.lgAdd("수집", why) }; cb0(ll) }
            if (Auth.user() == null) { if (!quiet) askLogin = true; cb(null) }
            // ★ 로그인과 동의가 먼저다. 기기 권한이 있어도 동의가 없으면 안 읽는다 (옛 locAsk)
            else if (!kr.baetnil.app.Loc.ok()) {
                if (quiet) cb(null)
                else scope.launch {
                    if (!kr.baetnil.app.Loc.ask(false)) cb(null)
                    else if (ContextCompat.checkSelfPermission(c, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) oneFix(c, maxAge, 15000L, cb)
                    else { wait = maxAge to cb; perm.launch(arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION)) }
                }
            }
            else if (ContextCompat.checkSelfPermission(c, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED)
                oneFix(c, maxAge, if (quiet) 10000L else 15000L, cb)
            else if (quiet) cb(null)
            else { wait = maxAge to cb; perm.launch(arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION)) }
        }
    }
}

// 옛 앱 syncPortSpot — 배의 홈포트로 날씨 지점(port@배id)을 만들거나 고친다 (data/Spots.kt)
fun syncPortSpot(c: Context, b: JsonObject) = kr.baetnil.app.data.Spots.syncPortSpot(b)

// 연식 — 숫자를 치지 않고 눌러서 고른다 (1900~2100, 옛 앱 입력칸 범위)
@Composable
fun YearPick(year: Int?, enabled: Boolean, modifier: Modifier = Modifier, onPick: (Int?) -> Unit) {
    var open by remember { mutableStateOf(false) }
    PlainButton({ if (enabled) open = true }, modifier.heightIn(min = 56.dp)) {
        Text(year?.let { t("{y}년").replace("{y}", it.toString()) } ?: t("연식"), fontSize = 16.sp,
            color = if (year == null) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface)
    }
    if (open) Dialog({ open = false }) {
        Surface(shape = MaterialTheme.shapes.large) {
            val years = (2100 downTo 1900).toList()
            val now = java.time.LocalDate.now().year
            val ls = rememberLazyListState(initialFirstVisibleItemIndex = (years.indexOf(year ?: now) - 3).coerceAtLeast(0))
            Column(Modifier.heightIn(max = (LocalConfiguration.current.screenHeightDp * 0.7f).dp)) {
                Text(t("연식"), Modifier.padding(16.dp), fontWeight = FontWeight.Bold, fontSize = 17.sp)
                TextButton({ onPick(null); open = false }, Modifier.fillMaxWidth().heightIn(min = 52.dp)) { Text(t("없음"), fontSize = 17.sp) }
                HorizontalDivider()
                LazyColumn(state = ls) {
                    items(years) { y ->
                        Text(y.toString(), Modifier.fillMaxWidth().clickable { onPick(y); open = false }.padding(vertical = 14.dp),
                            textAlign = TextAlign.Center, fontSize = 18.sp, fontWeight = if (y == year) FontWeight.Bold else FontWeight.Normal,
                            color = if (y == year) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface)
                    }
                }
            }
        }
    }
}

// 종류 고르기 — 옛 앱 select
@Composable
fun TypePick(type: String, enabled: Boolean, onPick: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    // 옛 .mrrow — .mrlbl 「종류」 · select(바탕 없음 · 오른쪽 꺾쇠) (#mrPanel.full)
    val lk = lookOf(Store.theme.collectAsState().value)
    MrRow(t("종류")) {
        Box(Modifier.weight(1f)) {
            Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable(enabled = enabled) { open = true }, verticalAlignment = Alignment.CenterVertically) {
                Text(t(Store.BOAT_TYPES[type] ?: ""), Modifier.weight(1f), fontSize = 16.sp, color = OldColor.of(0xF1F7FC, lk), maxLines = 1)
                Text("▾", fontSize = 11.sp, color = OldColor.of(0x6E8497, lk))
            }
            DropdownMenu(open, { open = false }) {
                Store.BOAT_TYPES.forEach { (k, v) -> DropdownMenuItem({ Text(t(v), fontSize = 16.sp) }, { onPick(k); open = false }) }
            }
        }
    }
}

// 위치 줄 — 「📍 N 34°44.820' E 127°45.120'」 + [지도에서 변경]
@Composable
fun PosRow(b: JsonObject, locked: Boolean, onPick: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val la = b.n("lat"); val lo = b.n("lon")
    // 옛 .posrow{padding 2 0 8 74; 12px; #B9C6D2; 줄 1.6; 사이 6}
    Row(Modifier.fillMaxWidth().padding(start = 74.dp, top = 2.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        if (la != null && lo != null) Text("📍 " + fmtDeg(la, "N" to "S") + " " + fmtDeg(lo, "E" to "W"), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0xB9C6D2, look))
        else Text(t("위치 미지정 — 날씨·물때가 이 위치를 기준으로 표시됩니다"), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x7B8794, look))
        if (!locked) MiniBtn(t(if (la != null) "지도에서 변경" else "지도에서 지정"), blu = true, onClick = onPick)   // 옛 .posrow .minib.blu.edt
    }
}

// ── 배 정보 — 옛 앱 openBoat('info') 의 위쪽(이름 · 종류 · 홈포트 · 위치 · 제조사 · 모델 · 연식)
@Composable
fun BoatInfo(boatId: String, onNew: () -> Unit = {}, onJoin: () -> Unit = {}, onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val boats by Store.boats.collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    val b = boats.firstOrNull { it.s("id") == boatId }
    var pick by remember { mutableStateOf(false) }
    var pub by remember { mutableStateOf(false) }
    var crew by remember { mutableStateOf("") }
    val maintAll by Store.recs("maint").collectAsState(initial = emptyList())
    if (b == null) { Column(Modifier.fillMaxSize().statusBarsPadding()) { IconButton(onClose) { Icon(Icons.Outlined.ArrowBack, t("뒤로")) } }; return }
    if (pick) { PortPick(b) { pick = false }; return }
    // 옛 앱 openPublish — 뒤로 가면 배 정보로 (data-up="openBoat('info')")
    if (pub) { PublishScreen(boatId) { pub = false }; return }
    // 옛 앱 BOAT_TABS2 — 회원명부 · 등급 설정 · 할일 · 참여신청 · 공개설정
    if (crew.isNotEmpty()) {
        when (crew) {
            "roster" -> RosterScreen(boatId) { crew = "" }
            "ranks" -> RanksScreen(boatId) { crew = "" }
            "board" -> BoardScreen(boatId) { crew = "" }      // 옛 openBoard — 배 게시판
            "tasks" -> MyTasksScreen { crew = "" }
            "joins" -> JoinReqsScreen(boatId) { crew = "" }
            "spec" -> SpecScreen(boatId) { crew = "" }       // 옛 계류장 › 제원 (openBoat('spec'))
            "intro" -> IntroScreen(boatId, { crew = ""; pub = true }) { crew = "" }   // 옛 계류장 › 배 소개 (openBoat('intro'))
            "ci" -> CiEditScreen(b) { crew = "" }            // 옛 openCiEdit — 연락처 수정
            else -> PublishScreen(boatId) { crew = "" }
        }
        return
    }
    fun field(k: String, v: JsonElement) = Store.saveBoat(JsonObject(b + (k to v)))
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClose) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
            Text(t("배 정보"), style = MaterialTheme.typography.titleLarge)
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            // 옛 boatHead — 기본정보 · 제원 · … (제원은 그 배의 칸 편집기, SpecUi.kt)
            // 옛 boatHead .bsubs — [배 목록 ▾](.fleetc) · 기본정보(지금 화면 .on) · 제원 · 배 소개 · 회원명부 … 한 묶음
            Box(Modifier.layout { m, c ->   // 옛 .bsubs 안쪽 10 = 바깥 16 - 6
                val p = m.measure(c.copy(maxWidth = c.maxWidth + 12.dp.roundToPx())); layout(c.maxWidth, p.height) { p.place(-6.dp.roundToPx(), 0) } }) {
                CrewTabs(b, head = listOf("fleet" to "배 목록", "info" to "기본정보", "spec" to "제원", "intro" to "배 소개"), cur = "info") { k ->
                    if (k == "fleet") onClose() else if (k != "info") crew = k
                }
            }
            BoatText(b, "name", "이름", "예: 여수 Sunshine", locked) { field("name", JsonPrimitive(it)) }
            if (locked) RoRow(t("종류"), t(Store.BOAT_TYPES[b.s("type")] ?: ""))
            else TypePick(b.s("type") ?: "other", true) { val was = b.s("type"); field("type", JsonPrimitive(it)); BoatType.changed(was, it, maintAll) }
            BoatText(b, "port", "홈포트", "예: 여수 원형마리나", locked) { field("port", JsonPrimitive(it)) }
            PosRow(b, locked) { pick = true }
            BoatText(b, "maker", "제조사", "예: Beneteau", locked) { field("maker", JsonPrimitive(it)) }
            val year = b.n("year")?.toInt()
            if (locked) RoRow(t("모델"), (b.s("model")?.ifBlank { null } ?: "—") + (year?.let { " · " + t("{y}년").replace("{y}", it.toString()) } ?: ""), help = "model")
            // 옛 .mrrow — 모델(+도움말) [모델 칸][연식 칸] 이 한 줄
            else MrRow(t("모델"), "model") {
                BoatInput(b, "model", "예: First 45f5", Modifier.weight(1f)) { field("model", JsonPrimitive(it)) }
                Spacer(Modifier.width(8.dp))
                YearPick(year, true, Modifier.width(110.dp)) { y -> field("year", y?.let { JsonPrimitive(it) } ?: JsonNull) }
            }
            // 옛 앱 openBoat('info') — 연락처 줄 (전화 · 이메일 · 인스타그램 · 카카오톡 … 맨 위가 대표)
            BoatCiRow(b, locked) { crew = "ci" }
            // 옛 앱 openBoat('info') — 배 둘러보기 · 영업용 줄
            BoatPubRows(b) { pub = true }
            // 옛 앱 openBoat('info') — 참여 코드 · 신청 받기 · 함께 관리
            CrewInfoRows(b)
            // 옛 앱 openBoat('info') — 기록 수 · 배 등록 · 참여 코드 · 여러 척 안내
            BoatTail(onNew, onJoin)
            Spacer(Modifier.height(40.dp))
        }
    }
}

// 옛 openBoat('info') .mrrow — .mrlbl · ro(b.mrv) (#mrPanel.full 줄 = MrRow)
@Composable
private fun RoRow(label: String, v: String, help: String = "") = MrRow(label, help) {
    Text(v.ifBlank { "—" }, Modifier.weight(1f), fontSize = 15.sp)
}

// 글 칸 — 옛 앱 onchange 처럼 치는 동안이 아니라 멈추면 저장한다
@Composable
private fun BoatText(b: JsonObject, key: String, label: String, ph: String, locked: Boolean, modifier: Modifier = Modifier.fillMaxWidth(), save: (String) -> Unit) {
    if (locked) { RoRow(t(label), b.s(key) ?: ""); return }
    // 옛 .mrrow — .mrlbl · 바탕 없는 칸 (#mrPanel.full input)
    MrRow(t(label)) { BoatInput(b, key, ph, Modifier.weight(1f), save) }
}

// 줄 안 칸만 — 멈추면 저장 (옛 .mrrow 안 input)
@Composable
private fun BoatInput(b: JsonObject, key: String, ph: String, mod: Modifier, save: (String) -> Unit) {
    var v by remember(b.s("id")) { mutableStateOf(b.s(key) ?: "") }
    LaunchedEffect(v) { if (v != (b.s(key) ?: "")) { delay(700); save(v) } }
    MrInput(v, { v = it }, mod, true, ph = t(ph))
}

// ── 홈포트 위치 고르기 — 옛 앱 openPortPick (취소 · 홈포트 위치 · 저장 / 지도 52vh / 현재 위치로)
@Composable
fun PortPick(b: JsonObject, onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val c = LocalContext.current
    val st = remember { SeaMapState() }
    val cur = b.n("lat")?.let { la -> b.n("lon")?.let { lo -> LL(la, lo) } }
    var picked by remember { mutableStateOf(cur) }
    var err by remember { mutableStateOf<String?>(null) }
    val fix = rememberFix("홈포트 위치 지정")
    val h = LocalConfiguration.current.screenHeightDp
    fun gps(quiet: Boolean) = fix(quiet, 0L) { ll ->
        if (ll == null) { if (!quiet) err = t("위치를 가져오지 못했습니다.\n설정에서 위치 권한을 허용해 주세요.") }
        else { val p = LL(fix5(ll.lat), fix5(ll.lon)); st.pickAt(p, 13); picked = p }
    }
    LaunchedEffect(Unit) {
        st.pick = cur
        // 이미 정한 자리가 있으면 그 자리를 가운데에 두고 연다
        if (cur != null) st.go(cur.lat, cur.lon, fitView(listOf(cur), 360.0, 300.0).z)
        else gps(true)
    }
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
            TextButton(onClose) { Text(t("취소")) }
            Text(t("홈포트 위치"), Modifier.weight(1f), fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
            TextButton({
                val p = picked ?: return@TextButton
                val nb = JsonObject(b + ("lat" to JsonPrimitive(p.lat)) + ("lon" to JsonPrimitive(p.lon)))
                Store.saveBoat(nb); syncPortSpot(c, nb); onClose()
            }, enabled = picked != null) { Text(t("저장")) }
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SeaMap(st, Modifier.fillMaxWidth().height((h * 0.52f).dp), pickMode = true, onPick = { picked = it })
            Text(t("지도를 누르면 위치가 지정됩니다 · 끌어서 이동 · 두 손가락으로 확대") + "\n" + t("정박지나 계류장 위치를 지정해 주세요."),
                fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), modifier = Modifier.fillMaxWidth().padding(top = 18.dp))   // 옛 .mrnone 왼쪽
            err?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                PlainButton({ err = null; gps(false) }, Modifier.heightIn(min = 52.dp)) { Text(t("현재 위치로"), fontSize = 16.sp) }
            }
            Spacer(Modifier.height(40.dp))
        }
    }
}
