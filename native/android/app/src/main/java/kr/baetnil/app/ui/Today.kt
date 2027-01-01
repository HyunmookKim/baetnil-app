package kr.baetnil.app.ui

import kotlinx.coroutines.launch
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.em
import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.t
import kr.baetnil.app.I18n

// ★ 오늘 — 옛 앱 renderHome 카드 차례 그대로: 출항 가능 여부 → 체크리스트 → 곧 만료되는 서류 → 재고 부족 → 곧 해야 할 정비 → 수리 필요.
//   글자 색도 옛 앱 그대로(지남·없음 #F05B52, 임박·진행중 #E8B33C). 카드를 누르면 그 화면으로 간다.

@Composable
fun Today(onNewBoat: () -> Unit = {}, onLogin: () -> Unit = {}, go: (main: Main, sub: String, inner: String?) -> Unit) {
    val boat by Store.boat.collectAsState(initial = null)
    val vr by Logic.vrFlow.collectAsState()
    val items by Store.recs("items").collectAsState(initial = emptyList())
    val checkt by Store.recs("checkt").collectAsState(initial = emptyList())
    val vdocs by Store.recs("vdocs").collectAsState(initial = emptyList())
    val maint by Store.recs("maint").collectAsState(initial = emptyList())
    val repair by Store.recs("repair").collectAsState(initial = emptyList())
    val fuelRecs by Store.recs("fuel").collectAsState(initial = emptyList())     // 옛 renderHome 「연료」
    val tick by Store.ckTick.collectAsState()
    val sem = LocalSem.current
    val RED = sem.red; val AMBER = sem.amber
    val wxNow by Wx.wx.collectAsState()
    val wxErr by Wx.err.collectAsState()
    val ctx = androidx.compose.ui.platform.LocalContext.current
    val hscope = rememberCoroutineScope()
    val spotVer by kr.baetnil.app.data.Spots.ver.collectAsState()
    val place = remember(boat, spotVer) { wxPlace(ctx, boat) }
    LaunchedEffect(place) { place?.let { Wx.load(it.lat, it.lon); Cur.load(it.lat, it.lon); Wx.tidePackSync(it.lat, it.lon) } }   // 옛 tidePackSync — 나라별 물때도 같이 챙긴다
    val voyages by Store.recs("voyage").collectAsState(initial = emptyList())
    // 옛 앱 introSide — 고르는 줄의 쪽이 크루 걸음(crewCard)을 펼지 정한다 (bt_introside, 이 기기에만)
    var side by remember { mutableStateOf(if (Store.prefGet("bt_introside") == "crew") "crew" else "own") }
    // 옛 앱 startGoPort(openPortPick) · crewGoJoin(joinByCode) — 그 화면을 이 자리에 연다
    var portPick by remember { mutableStateOf(false) }
    var join by remember { mutableStateOf(false) }
    boat?.let { b -> if (portPick) { PortPick(b) { portPick = false }; return } }
    if (join) { JoinByCode { join = false }; return }
    val needEdit = { kr.baetnil.app.ui.Say.tell(t("먼저 오른쪽 위 [보기 전용]을 [편집 중]으로 바꿔 주세요.")) }
    // 옛 renderHome 「물때」 — 이 자리의 물때(옛 tideSource)에서 앞으로 올 두 번
    val krv by News.kr.collectAsState()
    val btick by Bridge.tick.collectAsState()
    val hcv by HcJs.ver.collectAsState()
    val tideSrc = remember(place, krv, btick, hcv) { place?.let { Bridge.source(ctx, it.lat, it.lon) } }
    LaunchedEffect(place, tideSrc == null) { val p = place; if (tideSrc == null && p != null && !HcJs.tried(p.lat, p.lon)) HcJs.want(ctx, p.lat, p.lon) }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp), contentPadding = PaddingValues(vertical = 8.dp)) {
        // ★ 옛 앱 renderHome — 배가 없으면 소개 칸(introCard)이 날씨보다 먼저 (4.125)
        // ★ 옛 앱 renderHome — 배가 있으면 첫 걸음(startCard)과 배 이력서 권유(cvOfferCard)가 맨 위 (4.122)
        boat?.let { b ->
            item(key = "start$tick") {
                StartCard(b, maint, checkt,
                    onPort = { if (Store.locked.value) needEdit() else portPick = true },
                    onCheck = { go(Main.Home, "check", null) },
                    onMlog = { if (Store.locked.value) needEdit() else go(Main.Boat, "maint", "mlog") }, onLogin = onLogin)
            }
            item(key = "cvoffer") { CvOfferCard(maint, repair.size, voyages) { go(Main.Boat, "docs", "docs") } }
        }
        if (boat == null) item(key = "intro") {
            IntroCards(side, { side = it; Store.prefSet("bt_introside", it) }, onNewBoat) { go(Main.Community, Main.Community.subs.firstOrNull()?.first ?: "", null) }
        }
        // ★ 배가 없으면 소개 칸 밑에 크루의 걸음 — 「타기만 합니다」 를 고르셨을 때만 (4.128)
        if (boat == null && side == "crew") item(key = "crew") {
            CrewCard(place != null,
                onWx = { wxGeoTried = false; go(Main.Home, "wx", null) },
                onRide = { go(Main.Community, "talk", null) },
                onJoin = { if (kr.baetnil.app.Auth.user() == null) Say.tell(t("참여하려면 먼저 로그인해 주세요")) else { if (Store.locked.value) Store.setLocked(false); join = true } })
        }
        item(key = "wx") {
            HomeCard(t("출항 가능 여부"), t("날씨 · 물때"), { go(Main.Home, "wx", null) }) {
                val n = if (place != null) Wx.now() else null
                when {
                    place == null -> {
                        HMute(t("날씨를 볼 위치를 아직 선택하지 않았습니다.") + "\n" + t("배를 등록하지 않아도 날씨와 물때는 볼 수 있습니다."))
                        // ★ 옛 앱 homeUseGPS — 켜자마자 위치를 묻지 않는다. 무엇에 쓰는지 적어 두고 누른 사람에게만 묻는다 (날씨 화면이 묻는다)
                        // 옛 .mrrow(padding 10 0 2) [현재 위치 날씨 보기](.mrbtn 폭 100%)
                        PlainButton({ wxGeoTried = false; go(Main.Home, "wx", null) }, Modifier.fillMaxWidth().padding(top = 10.dp, bottom = 2.dp)) { Text(t("현재 위치 날씨 보기")) }
                    }
                    n == null -> {
                        HMute(t(if (wxErr) "날씨 정보를 불러오지 못했습니다" else "날씨 정보를 불러오는 중입니다…"))
                        // ★ 옛 5.20 wxRetryHome — 못 받았으면 [다시 시도] (.mrbtn 폭 100%)
                        if (wxErr && place != null) PlainButton({ val p = place; hscope.launch { Wx.load(p.lat, p.lon, force = true) } }, Modifier.fillMaxWidth().padding(top = 10.dp, bottom = 2.dp)) { Text(t("다시 시도")) }
                    }
                    else -> {
                        // 옛 앱 — 한계를 넘은 것이 있으면 「출항하지 마세요」, 주의만 있으면 「조심하세요」, 없으면 「출항해도 좋습니다」
                        // ★ 옛 wxAt — 조류(10km 안 조류예보)도 함께 본다
                        val hr = Wx.hours().let { h -> h.lastOrNull { it.first <= System.currentTimeMillis() } ?: h.firstOrNull() }
                        val cn = place?.let { Cur.nearAt(it.lat, it.lon) }
                        val spec = boat?.get("spec") as? JsonObject
                        val warns = Wx.warnings(spec, n, hr?.let { Cur.kt(it.first, cn, place?.lat, place?.lon) })
                        val bad = warns.any { it.high }
                        // 옛 .hbig(38 · 250 · -.035em) — 「출항하지 마세요」 #F05B52 · 「조심하세요」 #E8B33C · 「출항해도 좋습니다」 #46B87C
                        Text(t(if (bad) "출항하지 마세요" else if (warns.isNotEmpty()) "조심하세요" else "출항해도 좋습니다"), Modifier.padding(bottom = 4.dp), fontSize = 38.sp, fontWeight = FontWeight.Light,
                            letterSpacing = (-0.035 * 38).sp, lineHeight = (38 * 1.05).sp, maxLines = 1,
                            color = OldColor.of(if (bad) 0xF05B52 else if (warns.isNotEmpty()) 0xE8B33C else 0x46B87C, lookOf(Store.theme.value)))
                        // 옛 .hrow2 — 「바람 <b>12kt</b> · 돌풍 <b>18kt</b> · 파고 <b>0.8m</b>」 13.5px var(--tx) · 줄 1.9
                        Text(androidx.compose.ui.text.buildAnnotatedString {
                            val b = androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)
                            append(t("바람") + " "); pushStyle(b); append(n.wind?.let { Oth.nU(Math.round(it).toString(), "kt") } ?: "—"); pop()
                            append(" · " + t("돌풍") + " "); pushStyle(b); append(n.gust?.let { Oth.nU(Math.round(it).toString(), "kt") } ?: "—"); pop()
                            append(" · " + t("파고") + " "); pushStyle(b); append(n.wave?.let { Oth.nU("%.1f".format(java.util.Locale.ROOT, it), "m") } ?: "—"); pop()
                        }, fontSize = 13.5.sp, lineHeight = (13.5 * 1.9).sp, color = OldColor.of(0xD6E2EC, lookOf(Store.theme.value)))
                        // 옛 wxWhenText · wxAgeText — 어느 시각 자료인지 (이것이 없어서 아침 값이 '지금' 인 줄 알았다)
                        homeWhen(hr?.first)?.let { HMute(it) }
                        // 옛 reefText — 리프 단수
                        val bt = (boat?.s("type") ?: "").let { if (it == "fishery") "fishing" else it }
                        Wx.reef(bt, spec, n.wind)?.let { rf ->
                            HMute(if (rf == 0) t("리프 없이 갈 수 있는 바람입니다") else kr.baetnil.app.I18n.tsub("메인세일 {n}단 리프", mapOf("n" to rf)))
                        }
                        // 옛 .hwarn — 넘은 것을 한 줄씩
                        // 옛 .hwarn{12.5px · #E9A79E · 줄 1.65 · 위 7}
                        if (warns.isNotEmpty()) Text(warns.joinToString("\n") { t(it.text) }, Modifier.padding(top = 7.dp), fontSize = 12.5.sp, lineHeight = (12.5 * 1.65).sp,
                            color = OldColor.of(0xE9A79E, lookOf(Store.theme.value)))
                    }
                }
            }
        }
        // ── 물때 (★ 4.127 — 가리지 못한 점은 「물때」 라고만 적는다)
        val nx = tideSrc?.pts?.filter { it.t > System.currentTimeMillis() }?.take(2) ?: emptyList()
        if (nx.isNotEmpty()) item(key = "tide") {
            HomeCard(t("물때"), t("자세히"), { go(Main.Home, "wx", null) }) {
                nx.forEach { x ->
                    val d = java.time.Instant.ofEpochMilli(x.t).atZone(java.time.ZoneId.systemDefault())
                    // 옛 .hrow2 — 「만조 <b>16:21</b> · 320cm」 13.5px var(--tx) · 줄 1.9
                    Text(androidx.compose.ui.text.buildAnnotatedString {
                        append(t(if (x.hi) "만조" else "간조") + " ")
                        pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append("%02d:%02d".format(d.hour, d.minute)); pop()
                        append(" · " + Oth.nU(Math.round(x.v * 100).toString(), "cm"))
                    }, fontSize = 13.5.sp, lineHeight = (13.5 * 1.9).sp, color = OldColor.of(0xD6E2EC, lookOf(Store.theme.value)))
                }
            }
        }
        if (boat == null) return@LazyColumn
        val lists = Logic.ckLists(checkt)
        lists.firstOrNull()?.let { cur ->
            item(key = "ck$tick") {
                val its = Logic.ckItems(checkt, cur.s("id")!!)
                val done = Store.ckDone(cur.s("id")!!, cur.s("cycle")).let { d -> its.count { it.s("id") in d } }
                HomeCard(cur.s("name") ?: t("체크리스트"), t("점검하기"), { go(Main.Home, "check", null) }) {
                    // 옛 .hbig · .hmute
                    Text("$done / ${its.size}", Modifier.padding(top = 6.dp, bottom = 4.dp), fontSize = 38.sp, fontWeight = FontWeight.Light, letterSpacing = (-0.035 * 38).sp,
                        lineHeight = (38 * 1.05).sp, color = OldColor.of(0xF1F7FC, lookOf(Store.theme.value)))
                    HMute(t("{n}개 목록 중").replace("{n}", lists.size.toString()))
                }
            }
        }
        val dsoon = vdocs.mapNotNull { d -> Logic.vdocDue(d)?.takeIf { it.first != "ok" }?.let { d to it } }.sortedBy { it.second.second }
        if (dsoon.isNotEmpty()) item {
            HomeCard(t("곧 만료되는 서류"), t("문서"), { go(Main.Boat, "docs", "docs") }) {
                dsoon.take(4).forEach { (d, due) -> Line(if (due.first == "late") t("{n}일 지남").replace("{n}", (-due.second).toString()) else t("{n}일 남음").replace("{n}", due.second.toString()),
                    if (due.first == "late") RED else AMBER, d.s("title")?.ifBlank { null } ?: t("서류")) }
            }
        }
        // ── 연료 잔량 (★ 잔량은 「오늘 나갈 수 있나」 에 속한다. 탱크 용량을 안 적었거나 만탱크 기록이 없으면 아무것도 안 뜬다)
        val fm = Fuel.model(boat, voyages, vr.runs, fuelRecs)
        val gaugeOn = Fuel.how(boat) == "gauge"       // ★ 5.24 G — 계기판 게이지를 보는 배는 마지막으로 본 눈금
        val mk = if (gaugeOn) fm.last else null
        val fl = if (!gaugeOn) fm.left else null
        if (mk != null) item(key = "fuelg") {
            HomeCard(t("연료"), t("연료 기록"), { go(Main.Boat, "maint", "fuel") }) {
                val eye = if (mk.kind == "full") "F" else if (mk.gauge.isNotEmpty()) Fuel.gaugeShow(mk.gauge) else Oth.nU(Math.round(mk.level ?: 0.0).toString(), "L")
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(eye, fontSize = 13.5.sp, fontWeight = FontWeight.Bold, color = Color(0xFF7FD1AC))   // 옛 .hrow2 b
                    Text(" " + t("연료 게이지") + " · " + mk.date + (if (mk.time.isNotEmpty()) " " + mk.time else ""), fontSize = 12.sp, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.value)))   // 옛 span.hmute
                }
            }
        }
        if (fl != null) item(key = "fuell") {
            val tank = Fuel.tank(boat)
            val pct = if (tank > 0) Math.round(fl.left / tank * 100).toInt() else null
            val col = if (pct == null) Color(0xFF7FD1AC) else if (pct <= 20) Color(0xFFF05B52) else if (pct <= 40) Color(0xFFE8B33C) else Color(0xFF7FD1AC)
            HomeCard(t("연료"), t("연료 기록"), { go(Main.Boat, "maint", "fuel") }) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(Oth.nU(Math.round(fl.left).toString(), "L"), fontSize = 13.5.sp, fontWeight = FontWeight.Bold, color = col)   // 옛 .hrow2 b
                    if (pct != null) Text(" " + I18n.tsub("탱크의 {n}%", mapOf("n" to pct)), fontSize = 12.sp, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.value)))   // 옛 span.hmute
                }
                // ★ 5.24 — 셈이 만탱크가 아니라 잔량 확인에서 시작하면 그렇게 말한다
                Text(I18n.tsub(if (fl.fromKind == "level") "{d} 잔량 확인 후 {h} 가동" else "{d} 만탱크 후 {h} 가동",
                    mapOf("d" to fl.from, "h" to Logic.durText(fl.since).ifEmpty { t("0분") })), Modifier.padding(top = 5.dp), fontSize = 12.sp, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.value)))   // 옛 .hrow2.hmute
                if (pct != null && pct <= 20) Text(t("출항 전에 입력해 두는 것이 좋습니다."), fontSize = 13.5.sp, lineHeight = (13.5 * 1.9).sp, color = Color(0xFFF05B52))   // 옛 .hrow2
            }
        }
        val low = Logic.stockLow(items)
        if (low.isNotEmpty()) item {
            HomeCard(t("재고 부족"), t("적재표"), { go(Main.Boat, "stow", null) }) {
                low.take(4).forEach { o ->
                    val u = o.it.s("unit") ?: ""
                    Line(if (o.have == 0.0) t("없음") else num(o.have) + u, if (o.have == 0.0) RED else AMBER,
                        o.it.s("name") ?: "", mute = t("(최소 {n})").replace("{n}", num(o.need) + u))
                }
            }
        }
        val soon = maint.filter { it.s("typ").isNullOrEmpty() }.map { it to Logic.mStatus(it, vr) }.filter { it.second.k == "late" || it.second.k == "soon" }
        if (soon.isNotEmpty()) item {
            HomeCard(t("곧 해야 할 정비"), t("정기점검"), { go(Main.Boat, "gear", "maint") }) {
                soon.take(4).forEach { (x, s) -> Line(t(if (s.k == "late") "기한 지남" else "임박"), if (s.k == "late") RED else AMBER, x.s("name") ?: "") }
            }
        }
        // 옛 앱 — 오늘 할 일 (myTasks · openMyTasks)
        val mine = Tasks.mine(maint, checkt, vr)
        if (mine.isNotEmpty()) item {
            HomeCard(t("내 할 일"), t("할 일"), { Go.tab.value = "tasks" }) {
                mine.take(4).forEach { Text(it.name, fontSize = 13.5.sp, lineHeight = 25.6.sp, color = OldColor.of(0xD6E2EC, lookOf(Store.theme.collectAsState().value))) }     // .hrow2
            }
        }
        val rp = repair.filter { it.s("status") != "done" }
        if (rp.isNotEmpty()) item {
            HomeCard(t("수리 필요"), t("수리"), { go(Main.Boat, "maint", "repair") }) {
                rp.take(4).forEach { x -> Line(t(if (x.s("status") == "progress") "진행중" else "고장"), if (x.s("status") == "progress") AMBER else RED,
                    x.s("name") ?: x.s("title")?.ifBlank { null } ?: t("(이름 없음)")) }
            }
        }
        // ── 최근 항해 (★ 예정 항해는 거른다 — 아직 가지도 않은 항해가 「마지막 항해」 로 뜨지 않게)
        val lastV = voyages.filter { !kr.baetnil.app.data.Ride.isPlan(it) }.maxByOrNull { it.s("date") ?: "" }
        if (lastV != null) item(key = "lastv") {
            HomeCard(t("마지막 항해"), t("항해일지"), { go(Main.Boat, "voyage", null) }) {
                // 옛 .hrow2 — <b>날짜</b> 항해 이름 (13.5px var(--tx) · 줄 1.9)
                Text(androidx.compose.ui.text.buildAnnotatedString {
                    pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append(lastV.s("date") ?: ""); pop(); append(" " + Kinds.voyName(lastV))
                }, fontSize = 13.5.sp, lineHeight = 25.6.sp, color = OldColor.of(0xD6E2EC, lookOf(Store.theme.collectAsState().value)))
            }
        }
    }
}

// ★ 옛 앱 introCard · INTRO_OPEN · INTRO_OWN(_JA) · introOwnTitle/Say/Foot 그대로.
//   고르는 줄(배가 있습니다 · 타기만 합니다)은 저장하지 않는 것처럼 보이지만 옛 앱도 bt_introside 에 둔다(다음에 켜도 같은 쪽).
private val INTRO_OPEN = listOf(
    "지금 나가도 되나" to "바람·돌풍·파고·물때를 한 화면에서 보고 판단합니다",
    "어디에 댈까" to "정박지 수심·요금·연락처를 다녀온 사람들이 직접 올립니다",
    "중고 장터" to "닻·세일·구명조끼… 배 장비를 사고팝니다",
    "게시판" to "배 타는 사람들끼리 묻고 답합니다. 해양 뉴스와 특보도 함께")
private val INTRO_OWN = listOf(
    "정비수첩" to "한 단계에 사진 한 장과 설명 한 줄. 다음에도 그대로 따라 할 수 있게 남습니다",
    "정기점검" to "주기마다 알려 드리고, 한 일은 그대로 이력이 됩니다",
    "장비 목록" to "제조사·모델·일련번호·설치일. 교체하면 지난 것도 이력에 남습니다",
    "배 이력서" to "장비·정비·수리·항해를 한 장으로. 배를 넘길 때 그대로 드리면 됩니다",
    "항해일지" to "출항·입항 시각과 그때 날씨·위치까지 함께 남습니다",
    "적재표" to "배 도면 위에 칸을 그려 두고 물건을 넣어 둡니다")
private val INTRO_OWN_JA = listOf(
    "출항 전 점검" to "출항할 때마다 체크리스트로 점검하고, 한 일은 그 날짜로 기록됩니다.",
    "정비수첩" to "한 단계에 사진 한 장과 설명 한 줄. 다음에도 그대로 따라 할 수 있게 남습니다",
    "정기점검" to "주기마다 알려 드리고, 한 일은 그대로 이력이 됩니다",
    "항해일지" to "출항·입항 시각과 그때 날씨·위치까지 함께 남습니다",
    "적재표" to "배 도면 위에 칸을 그려 두고 물건을 넣어 둡니다",
    "배 이력서" to "장비·정비·수리·항해를 한 장으로. 배를 넘길 때 그대로 드리면 됩니다")

@Composable
private fun IntroCards(side: String, setSide: (String) -> Unit, onNewBoat: () -> Unit, onCommunity: () -> Unit) {
    val sem = LocalSem.current
    val own = side == "own"
    val ja = kr.baetnil.app.I18n.lang() == "ja"
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Card(Modifier.fillMaxWidth(), shape = OldCardShape, colors = oldCardColors()) {
            Column(Modifier.padding(18.dp)) {
                Text(t("어느 쪽에 해당하시나요?"), color = OldColor.of(0x8FB6D2, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, letterSpacing = 0.25.sp)   // 옛 .introq
                Spacer(Modifier.height(8.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for ((k, label) in listOf("own" to "배가 있습니다", "crew" to "타기만 합니다")) {
                        val pick = { setSide(k) }
                        if (side == k) OkButton(pick, Modifier.weight(1f)) { Text(t(label)) }
                        else PlainButton(pick, Modifier.weight(1f)) { Text(t(label)) }
                    }
                }
                Spacer(Modifier.height(8.dp))
                Text(t("아무것도 저장하지 않습니다. 언제든 바꿔 보실 수 있습니다."), color = OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)), fontSize = 12.sp)   // 옛 .hmute
            }
        }
        Card(Modifier.fillMaxWidth(), shape = OldCardShape, colors = oldCardColors()) {
            Column(Modifier.padding(18.dp)) {
                Text(t(if (!own) "배가 없어도" else if (ja) "출항 전 점검부터 정비와 항해까지" else "배 한 척의 기록을 한 곳에"), fontWeight = FontWeight.Medium, fontSize = 18.sp) // 옛 .hct b{font-weight:500}
                if (own) { Spacer(Modifier.height(4.dp)); Text(t(if (ja) "출항 전 점검은 법으로 정해진 의무입니다." else "정비수첩이 중심입니다."), fontSize = 13.5.sp, lineHeight = 20.sp, color = OldColor.of(0xD6E2EC, lookOf(Store.theme.collectAsState().value))) }   // 옛 .introsay
                Spacer(Modifier.height(6.dp))
                for ((k, v) in if (!own) INTRO_OPEN else if (ja) INTRO_OWN_JA else INTRO_OWN) {
                    // 옛 .introl — b{13.5 · 700 · #9ed3f5} · span{12.5 · #8AA0B4} · padding 7 0
                    Row(Modifier.padding(vertical = 7.dp)) {
                        Text(t(k), color = OldColor.of(0x9ED3F5, lookOf(Store.theme.collectAsState().value)), fontWeight = FontWeight.Bold, fontSize = 13.5.sp)
                        Spacer(Modifier.width(10.dp))
                        Text(t(v), color = OldColor.of(0x8AA0B4, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, lineHeight = 19.4.sp, modifier = Modifier.weight(1f))
                    }
                }
                Spacer(Modifier.height(10.dp))
                if (own) OkButton(onNewBoat, Modifier.fillMaxWidth()) { Text(t("배 등록하기")) }
                else PlainButton(onCommunity, Modifier.fillMaxWidth()) { Text(t("커뮤니티 둘러보기")) }
                Spacer(Modifier.height(8.dp))
                Text(t(if (!own) "여기까지는 배가 없어도 바로 사용할 수 있습니다." else if (ja) "기록은 이 기기에 저장되고, 파일로도 저장할 수 있습니다." else "등록하면 그 배 기준으로 날씨·물때·정비가 맞춰집니다."),
                    color = OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)), fontSize = 12.sp)   // 옛 .hmute
            }
        }
    }
}

private fun num(d: Double) = if (d % 1.0 == 0.0) d.toLong().toString() else d.toString()

@Composable
// 옛 마지막 .hrow2{13.5px; 400; line-height 1.9; var(--tx)} — 앞 말은 굵게 제 색
// mute — 뒤에 붙는 span.hmute(12px var(--tm)), 옛 재고 부족 「(최소 n)」
private fun Line(tag: String, c: Color, text: String, mute: String = "") = Row(verticalAlignment = Alignment.CenterVertically) {
    val lk = lookOf(Store.theme.collectAsState().value)
    val tx = OldColor.of(0xD6E2EC, lk)
    Text(tag, color = c, fontWeight = FontWeight.Bold, fontSize = 13.5.sp, lineHeight = 25.6.sp); Spacer(Modifier.width(6.dp))
    Text(text, color = tx, fontSize = 13.5.sp, lineHeight = 25.6.sp)
    if (mute.isNotEmpty()) { Spacer(Modifier.width(6.dp)); Text(mute, color = OldColor.of(0x8AA0B4, lk), fontSize = 12.sp) }
}

@Composable
private fun HomeCard(title: String, btn: String, onClick: () -> Unit, body: @Composable ColumnScope.() -> Unit) {
    // 옛 homeCard · 마지막 .hcard{바탕 rgba(9,24,39,.55); 테두리 없음; 모서리 18; 안쪽 17×18} · .hct b{14.5px; 500; -.02em; var(--th); 아래 10}
    //   .minib.blu{높이 40↑; 7×14; 모서리 11; 12.5px 450; 바탕 rgba(22,58,86,.82); 글 #CFE6F7; 안쪽 선 rgba(156,198,232,.45)}
    val look = lookOf(Store.theme.collectAsState().value)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(18.dp)
    Column(Modifier.fillMaxWidth().clip(sh).background(OldColor.of(0x091827, 0.55, look), sh).clickable(onClick = onClick)
        .padding(horizontal = 18.dp, vertical = 17.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.padding(bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(title, fontWeight = FontWeight.Medium, fontSize = 14.5.sp, letterSpacing = (-0.02).em, color = OldColor.of(0xF1F7FC, look), modifier = Modifier.weight(1f))
            val bs = androidx.compose.foundation.shape.RoundedCornerShape(11.dp)
            Text(btn, Modifier.heightIn(min = 40.dp).clip(bs).background(OldColor.of(0x163A56, 0.82, look), bs)
                .border(1.dp, OldColor.of(0x9CC6E8, 0.45, look), bs).clickable(onClick = onClick).padding(horizontal = 14.dp, vertical = 10.dp),
                fontSize = 12.5.sp, fontWeight = FontWeight(450), color = OldColor.of(0xCFE6F7, look))
        }
        body()
    }
}

// 옛 weekDay — 요일 일곱 자를 한 덩이로 옮긴다 (말에 따라 띄어 쓴 것은 낱말로)
private fun weekDay(i: Int): String {
    val w = t("일월화수목금토")
    val a = if (w.any { it.isWhitespace() }) w.trim().split(Regex("\\s+")) else w.map { it.toString() }
    return a.getOrNull(i) ?: ""
}
// 옛 wxWhenText + wxAgeText — 「{m}/{d}({w}) {h}시 기준 · {n}시간 전 예보」 (자료에 적힌 그 자리 시각)
private fun homeWhen(ts: Long?): String? {
    if (ts == null) return null
    val o = Wx.wx.value
    val off = (((o?.get("w") as? JsonObject) ?: (o?.get("m") as? JsonObject))?.get("utc_offset_seconds") as? JsonPrimitive)?.intOrNull ?: 0
    val d = java.time.LocalDateTime.ofEpochSecond(ts / 1000, 0, java.time.ZoneOffset.ofTotalSeconds(off))
    var s = kr.baetnil.app.I18n.tsub("{m}/{d}({w}) {h}시 기준", mapOf("m" to d.monthValue, "d" to d.dayOfMonth, "w" to weekDay(d.dayOfWeek.value % 7), "h" to "%02d".format(d.hour)))
    val at = o?.n("at")
    if (at != null) {
        val h = ((System.currentTimeMillis() - at.toLong()) / 3_600_000L).toInt()
        if (h >= 1) s += " · " + kr.baetnil.app.I18n.tsub("{n}시간 전 예보", mapOf("n" to h))
    }
    return s
}

// 옛 .hmute{12px · 400 · var(--tm) · 위 5}
@Composable
private fun HMute(s: String) {
    Text(s, Modifier.padding(top = 5.dp), fontSize = 12.sp, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.collectAsState().value)))
}
