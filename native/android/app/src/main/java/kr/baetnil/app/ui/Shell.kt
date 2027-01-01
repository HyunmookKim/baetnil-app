package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import kotlinx.coroutines.launch
import androidx.compose.ui.Alignment
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.foundation.content.contentReceiver
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.foundation.content.consume
import androidx.compose.foundation.content.hasMediaType
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.border
import androidx.compose.ui.unit.em
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.data.Feat
import kr.baetnil.app.data.Store
import kr.baetnil.app.data.s
import kr.baetnil.app.t

// ★ 앱 틀 — 옛 앱 머리줄(배 이름 ▾ · 동기화 글자 · 편집 중 · ☰) + 위 갈래 줄 + 아래 탭 넷 그대로.
enum class Main(val label: String, val icon: ImageVector, val subs: List<Pair<String, String>>) {
    Home("오늘", TabIcons.home, listOf("today" to "오늘", "cal" to "달력", "wx" to "날씨 · 물때", "news" to "뉴스", "check" to "체크리스트")),
    // ★ 옛 5.72 — 정비를 맨 앞에 둔다 (첫 화면 글이 「정비수첩이 중심입니다」 인데 적재표가 먼저였다). 처음은 정비, 쓰던 분은 마지막에 보던 칸(bt_boatsub)
    Boat("내 배", TabIcons.boat, listOf("maint" to "정비", "stow" to "적재표", "gear" to "장비", "voyage" to "항해일지", "docs" to "문서")),
    Others("남의 배", TabIcons.others, listOf("voyage" to "항해일지", "maint" to "정비수첩", "review" to "제품리뷰", "boatrv" to "배 리뷰")),
    Community("커뮤니티", TabIcons.community, listOf("talk" to "게시판", "spots" to "정박지@@탭", "market" to "중고 장터", "explore" to "배 둘러보기@@탭")),
}

@Composable
fun Shell(onSignOut: () -> Unit) {
    var main by rememberSaveable { mutableStateOf(Main.Home) }
    // ★ 옛 boatSubTab — 내 배는 마지막에 보던 칸(bt_boatsub)부터. 처음 여는 분은 정비 (옛 5.72)
    // ★ 옛 comSub · expSub — 커뮤니티(bt_comsub, 옛 「뉴스」 는 오늘 탭으로 갔으니 게시판) · 남의 배(bt_expsub)도 마지막에 보던 칸부터
    val subSel = remember { mutableStateMapOf<Main, String>().apply {
        Store.prefGet("bt_boatsub")?.takeIf { k -> Main.Boat.subs.any { it.first == k } }?.let { put(Main.Boat, it) }
        Store.prefGet("bt_comsub")?.let { if (it == "news") "talk" else if (it == "biz") "explore" else it }
            ?.takeIf { k -> Main.Community.subs.any { it.first == k } }?.let { put(Main.Community, it) }
        Store.prefGet("bt_expsub")?.takeIf { k -> Main.Others.subs.any { it.first == k } }?.let { put(Main.Others, it) } } }
    LaunchedEffect(subSel[Main.Boat]) { subSel[Main.Boat]?.let { Store.prefSet("bt_boatsub", it) } }
    LaunchedEffect(subSel[Main.Community]) { subSel[Main.Community]?.let { Store.prefSet("bt_comsub", it) } }
    LaunchedEffect(subSel[Main.Others]) { subSel[Main.Others]?.let { Store.prefSet("bt_expsub", it) } }
    // ★ 옛 mntSub · gearView · docSub — 정비 · 장비 · 문서 안의 갈래도 마지막에 보던 것부터 (bt_mntsub · bt_gearsub · bt_docsub)
    val innerSel = remember { mutableStateMapOf<String, String>().apply {
        INNER_KEYS.forEach { (k, key) -> Store.prefGet(key)?.takeIf { v -> INNER[k]?.any { it.first == v } == true }?.let { put(k, it) } } } }
    INNER_KEYS.forEach { (k, key) -> LaunchedEffect(innerSel[k]) { innerSel[k]?.let { Store.prefSet(key, it) } } }
    var setup by remember { mutableStateOf(false) }
    val boats by Store.boats.collectAsState(initial = emptyList())
    val boat by Store.boat.collectAsState(initial = null)

    var settings by remember { mutableStateOf(false) }
    var setStart by remember { mutableStateOf("") }      // 서랍에서 연 자리 (계정 · 계류장 · 운영자 · 설정 첫 화면)
    var drawer by remember { mutableStateOf(false) }     // 옛 앱 #drawerOv — ☰ 오른쪽 서랍
    var support by remember { mutableStateOf(false) }    // 옛 앱 openSupport — 서랍 「고객센터 · 건의하기」
    // 다른 화면이 부탁한 자리로 (옛 앱 switchTab('check') · openMyTasks())
    var tasks by remember { mutableStateOf(false) }
    val go by Go.tab.collectAsState()
    LaunchedEffect(go) {
        when (go) {
            "check" -> {
                settings = false
                tasks = false
                main = Main.Home
                subSel[Main.Home] = "check"
            }
            "tasks" -> tasks = true
            // 옛 pinGoMap — 그 갈래의 도면 화면으로 (장비 · 정기점검은 「장비」 통, 수리는 「정비」 통)
            "pin:repair", "pin:gear", "pin:maint" -> {
                settings = false; tasks = false
                main = Main.Boat
                val k = go!!.removePrefix("pin:")
                if (k == "repair") { subSel[Main.Boat] = "maint"; innerSel["maint"] = "repair" }
                else { subSel[Main.Boat] = "gear"; innerSel["gear"] = k }
            }
        }
        if (go != null) Go.tab.value = null
    }
    // 새 소식 · 특보 (옛 앱 checkNewsBadge — 켤 때 · 배를 바꿀 때)
    LaunchedEffect(boat?.s("id"), boat?.get("lat"), boat?.get("lon")) { kr.baetnil.app.data.News.checkBadge(boat) }
    // 날씨 지점 — 옛 앱 syncPortSpot(켤 때 · 배를 바꿀 때 · 홈포트를 고칠 때) · wxPrefPull(누구인지 정해진 그때)
    LaunchedEffect(boat?.s("id"), boat?.get("lat"), boat?.get("lon"), boat?.s("port"), boat?.s("name")) { kr.baetnil.app.data.Spots.syncPortSpot(boat) }
    LaunchedEffect(kr.baetnil.app.Auth.user()?.uid) { kr.baetnil.app.data.Spots.pullOnce() }
    // 운영자가 닫은 기능 · 운영자 권한 (옛 앱 loadFeatures · loadAdmin — 켤 때)
    LaunchedEffect(kr.baetnil.app.Auth.user()?.uid) {
        kr.baetnil.app.data.Feat.load()
        kr.baetnil.app.data.News.loadAdmin()
        kr.baetnil.app.data.News.supBadgeCheck()     // 옛 paintAdminMenu — 운영자가 된 그때 한 번 센다
    }
    // 정기점검의 엔진 시간 셈이 읽는 항해일지 · 엔진 가동 (배를 바꾸면 따라 바뀐다)
    LaunchedEffect(Unit) {
        kotlinx.coroutines.flow.combine(Store.recs("voyage"), Store.recs("runs")) { v, r -> kr.baetnil.app.data.Logic.VR(v, r) }
            .collect { kr.baetnil.app.data.Logic.vrFlow.value = it }
    }
    // 장비 · 정기점검 · 수리 · 리뷰 · 부품 · 보관함 (장비 연결 · 정비수첩이 함께 읽는다)
    LaunchedEffect(Unit) {
        kotlinx.coroutines.flow.combine(
            Store.recs("maint"), Store.recs("repair"), Store.recs("reviews"), Store.recs("items"), Store.recs("lockers")
        ) { m, r, v, i, l -> kr.baetnil.app.data.Gear.Db(m, r, v, i, l) }
            .collect { kr.baetnil.app.data.Gear.db.value = it }
    }
    // 옛 앱 navNativeBack · navBackKind — 맨 아래 받는 자리. 위에 뜬 화면은 저마다의 BackHandler 가 먼저 받는다.
    //   첫 탭(오늘)이 아니면 오늘로, 오늘이면 2초 안에 한 번 더 눌러야 앱이 닫힌다 (navExitAt · navSayExit)
    val act = androidx.compose.ui.platform.LocalContext.current as? android.app.Activity
    var exitAt by remember { mutableStateOf(0L) }
    BackHandler {
        if (main != Main.Home) { main = Main.Home; return@BackHandler }
        val now = System.currentTimeMillis()
        if (now - exitAt < 2000) { act?.finish(); return@BackHandler }
        exitAt = now
        Say.snack(t("한 번 더 누르면 앱이 닫힙니다"))
    }
    if (setup) { BackHandler { setup = false }; BoatSetup(onDone = { setup = false }); return }
    if (tasks) {
        MyTasksScreen { tasks = false }
        return
    }
    if (settings) { Settings(onClose = { settings = false }, onSignOut = onSignOut, onNewBoat = { settings = false; setup = true }, start = setStart); return }

    // ★ 2026-12-17 #93 사진 — 바탕을 투명으로 두면 Scaffold 가 글자색을 못 정해 검정이 된다(검정·노을에서 머리줄 배 이름 · ☰ · 카드 제목이 안 보였다).
    Scaffold(containerColor = androidx.compose.ui.graphics.Color.Transparent, contentColor = MaterialTheme.colorScheme.onBackground,
        topBar = {
            Column(Modifier.statusBarsPadding()) {
                // 옛 applyBoatName — 「배 이름 · 홈포트 ▾」, 배가 없으면 「배 등록하기 ▸」. 누르면 계류장 (옛 #boatSub onclick="openFleet()")
                Header(boat?.let { b -> b.s("name")?.let { n -> n + (b.s("port")?.takeIf { it.isNotEmpty() }?.let { " · $it" } ?: "") } },
                    onFleet = { setStart = "berth"; settings = true }, onMenu = { drawer = true }, onAcct = { setStart = "acct"; settings = true })
                if (main.subs.isNotEmpty()) {
                    val sel = subSel[main] ?: main.subs.first().first
                    Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp).heightIn(min = 40.dp), verticalAlignment = Alignment.CenterVertically) {   // 옛 #hNav — 높이 40 · 양옆 20
                        val fresh by kr.baetnil.app.data.News.fresh.collectAsState()
                        val wxOn by kr.baetnil.app.data.News.wxOn.collectAsState()
                        val featOff by kr.baetnil.app.data.Feat.off.collectAsState()
                        val adm by kr.baetnil.app.data.News.admin.collectAsState()
                        main.subs.forEach { (k, label) ->
                            // ★ 옛 앱 comSubList — 운영자가 닫은 곳은 탭에서 뺀다. 운영자에게는 「(닫힘)」 을 붙여 보여 준다
                            val feat = main == Main.Community && kr.baetnil.app.data.Feat.FEATURES.any { it.k == k }
                            val closed = feat && k in featOff
                            if (closed && (adm == null || !kr.baetnil.app.data.News.isAdmin(null))) return@forEach
                            val on = k == sel
                            // ★ 옛 앱 .hsub — 글씨만 있는 탭. 고른 것은 진한 글씨(550) · 강조색 2px 밑줄, 나머지는 흐린 글씨(450). 탭 사이 18
                            val ac = MaterialTheme.colorScheme.primary
                            Row(Modifier.padding(end = 8.dp).clickable { subSel[main] = k }
                                .drawBehind { if (on) drawRect(ac, topLeft = androidx.compose.ui.geometry.Offset(0f, size.height - 2.dp.toPx()), size = androidx.compose.ui.geometry.Size(size.width, 2.dp.toPx())) }
                                .padding(start = 6.dp, end = 6.dp, top = 9.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                                // ★ 옛 마지막 .hsub — 15px · -.02em · 안 9 6 8 · 사이 8 (#hNav 높이 40)
                                Text(if (closed) kr.baetnil.app.I18n.tsub("{name} (닫힘)", mapOf("name" to t(label))) else t(label), fontSize = 15.sp, letterSpacing = (-0.3).sp,
                                    fontWeight = androidx.compose.ui.text.font.FontWeight(if (on) 550 else 450),
                                    color = if (on) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurfaceVariant)
                                // 옛 앱 .dot — 새 소식 · 특보가 있으면 붉은 점 (#e0574c, 7px)
                                if (k == "news" && (fresh || wxOn)) Box(Modifier.padding(start = 4.dp).size(7.dp)
                                    .background(androidx.compose.ui.graphics.Color(0xFFE0574C), androidx.compose.foundation.shape.CircleShape))
                            }
                        }
                    }
                }
            }
        },
        bottomBar = {
            // 옛 앱 #tabbar — 노을 #081020. 흰색 · 검정은 btThemeCss 가 화면 바탕색(흰 · 검정)으로 비치게 한다(5.39)
            // ★ 옛 5.71 — 검정에서는 아래 탭 아이콘도 푸른 기를 뺀다 (#4A5F72 → 옛 black() #5A5D5F)
            val lkNow = lookOf(Store.theme.collectAsState().value)
            val tabDim = androidx.compose.ui.graphics.Color(if (lkNow == Look.Light) 0xFF61778A else if (lkNow == Look.Black) 0xFF5A5D5F else 0xFF4A5F72)
            NavigationBar(containerColor = when (lookOf(Store.theme.collectAsState().value)) { Look.Sunset -> androidx.compose.ui.graphics.Color(0xFF081020); Look.Black -> androidx.compose.ui.graphics.Color(0xFF000000); else -> androidx.compose.ui.graphics.Color(0xFFFFFFFF) }) {
                val newsDot = kr.baetnil.app.data.News.fresh.collectAsState().value || kr.baetnil.app.data.News.wxOn.collectAsState().value
                Main.entries.forEach { m ->
                    val dotOn = m == Main.Home && newsDot
                    NavigationBarItem(selected = main == m, onClick = { main = m },
                        icon = { BadgedBox(badge = { if (dotOn) Badge(Modifier.size(7.dp), containerColor = androidx.compose.ui.graphics.Color(0xFFE0574C)) }) {
                            Icon(m.icon, contentDescription = t(m.label)) } },
                        // 옛 #tabbar button{9.5px; 500; .02em} — 글자를 키워도 탭 줄은 11px 로만 (옛 btLook: 「아래 탭 줄은 키우지 않는다」).
                        //   글자 크기 표(OldDensity)를 거쳐 11 이 되는 값: 크게 9.5 · 아주 크게 8.5
                        label = { Text(t(m.label), fontSize = (if (Store.size.collectAsState().value == "bigger") 8.5 else 9.5).sp,
                            fontWeight = androidx.compose.ui.text.font.FontWeight.Medium, letterSpacing = 0.02.em, maxLines = 1) },
                        // 옛 앱 #tabbar button{color:var(--td)} · .on{color:var(--ac);background:transparent} — 고른 탭에 알약 바탕이 없다
                        colors = NavigationBarItemDefaults.colors(indicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                            selectedIconColor = MaterialTheme.colorScheme.primary, selectedTextColor = MaterialTheme.colorScheme.primary,
                            unselectedIconColor = tabDim, unselectedTextColor = tabDim))
                }
            }
        }
    ) { pad ->
        Box(Modifier.padding(pad).fillMaxSize()) {
            val sub = subSel[main] ?: main.subs.firstOrNull()?.first
            when {
                main == Main.Boat && boat == null -> NoBoat(main.subs.firstOrNull { it.first == sub }?.second) { setup = true }
                main == Main.Boat && sub == "stow" -> Stow()
                main == Main.Boat -> BoatSub(sub ?: "stow", innerSel)
                main == Main.Home && sub == "cal" -> CalScreen()
                main == Main.Home && sub == "check" -> Check()
                main == Main.Home && sub == "wx" -> WxScreen(onLogin = onSignOut)
                main == Main.Home && sub == "news" -> NewsScreen()
                main == Main.Others -> OthersScreen(sub ?: "voyage")
                main == Main.Community && sub == "explore" -> ExploreScreen()
                main == Main.Community && sub == "talk" -> TalkScreen()
                main == Main.Community && sub == "market" -> MarketScreen()
                main == Main.Community && sub == "spots" -> SpotScreen()
                main == Main.Home && sub == "today" -> Today(onNewBoat = { setup = true }, onLogin = { setStart = "acct"; settings = true }) { m, s, i -> main = m; subSel[m] = s; if (i != null) innerSel[s] = i }
                else -> Column(Modifier.padding(20.dp)) { Text(t(main.subs.firstOrNull { it.first == sub }?.second ?: main.label), style = MaterialTheme.typography.titleLarge) }
            }
            // 옛 앱 #fabHost — 화면이 알린 「+」 단추 (Fab.kt)
            OldFab()
            // 옛 #mobFab — 항해 중에만 뜨는 「사람 빠짐」 (Mob.kt)
            MobFab()
        }
    }
    // 옛 supportInfo 「보던 곳」 — curTab/sub (home · boat · others · community)
    if (support) SupportScreen(main.name.lowercase() + "/" + (subSel[main] ?: main.subs.firstOrNull()?.first ?: "")) { support = false }
    // 옛 앱 ☰ → openDrawer — 오른쪽 서랍 (로그인 · 계류장 · 내 승선 이력 · 운영자 | 설정 · 고객센터 | 판 번호)
    if (drawer) {
        BackHandler { drawer = false }
        Drawer(boat?.s("name"), onClose = { drawer = false }) { k ->
            drawer = false
            when (k) {
                "crew" -> { main = Main.Boat; subSel[Main.Boat] = "docs"; innerSel["docs"] = "papers" }
                "support" -> support = true
                else -> { setStart = k; settings = true }
            }
        }
    }
}

// ★ 옛 앱 #drawer (2974) · openDrawer · paintVer · paintAdminMenu · 계정 이름(acctBtn) · 고객센터(openSupport).
//   #drawerOv 바탕 #000a, 서랍 오른쪽 min(290px, 82vw), .dhead 15px 800 · ✕, .ditem 14.5px 650 · 13/20, .ddiv 1px 8 위아래, .dver 11.5px.
//   옛 앱의 「홈 화면에 추가」 · 「앱 업데이트」 는 앱(isNative)에서는 감춘다 — 그래서 여기도 없다.
@Composable
private fun Drawer(boatName: String?, onClose: () -> Unit, onPick: (String) -> Unit) {
    val adm by kr.baetnil.app.data.News.admin.collectAsState()
    val user = kr.baetnil.app.Auth.user()
    BoxWithConstraints(Modifier.fillMaxSize().background(androidx.compose.ui.graphics.Color(0xAA000000)).clickable(
        interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, indication = null) { onClose() }) {
        val w = minOf(290.dp, maxWidth * 0.82f)
        Column(Modifier.align(Alignment.CenterEnd).fillMaxHeight().width(w).background(OldColor.of(0x071522, lookOf(Store.theme.collectAsState().value)))      // 옛 마지막 #drawer{background:#071522} · 왼쪽 선 var(--bd)
            .drawBehind { drawLine(OldColor.of(0x1B2E3E, lookOf(Store.theme.value)), androidx.compose.ui.geometry.Offset(0f, 0f), androidx.compose.ui.geometry.Offset(0f, size.height), 1.dp.toPx()) }
            .clickable(interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, indication = null) {}
            .statusBarsPadding().navigationBarsPadding().padding(vertical = 14.dp).verticalScroll(rememberScrollState())) {
            // .dhead — 배 이름(옛 updateHeader 가 서랍 머리에도 적는다), 배가 없으면 「뱃일」
            Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 6.dp, bottom = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(boatName ?: t("뱃일"), Modifier.weight(1f), fontSize = 15.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.ExtraBold,
                    maxLines = 1, overflow = TextOverflow.Ellipsis, color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))   // .dhead var(--th)
                Text("✕", Modifier.clickable { onClose() }.padding(horizontal = 8.dp, vertical = 4.dp), fontSize = 14.sp, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.collectAsState().value)))   // 옛 .dclose
            }
            HorizontalDivider(Modifier.padding(bottom = 6.dp), color = OldColor.of(0x1F2226, lookOf(Store.theme.collectAsState().value)))   // .dhead 아랫줄 #1F2226
            @Composable fun item(label: String, k: String) {
                Text(label, Modifier.fillMaxWidth().clickable { onPick(k) }.padding(horizontal = 20.dp, vertical = 13.dp),
                    fontSize = 14.5.sp, fontWeight = androidx.compose.ui.text.font.FontWeight(650))
            }
            // 옛 acctBtn — 로그인했으면 앱 안 이름(없으면 「계정」), 메일 주소는 띄우지 않는다 (옛 4.x 사장님 지적)
            item(if (user != null) kr.baetnil.app.data.MyName.set().ifBlank { user.displayName?.trim().orEmpty() }.ifBlank { t("계정") } else t("로그인"), "acct")
            item(t("계류장"), "berth")
            item(t("내 승선 이력"), "crew")
            // 옛 paintSupDot — 「운영자 (n)」
            val supN by kr.baetnil.app.data.News.supNew.collectAsState()
            if (adm != null && kr.baetnil.app.data.News.isAdmin(null) && !kr.baetnil.app.data.News.amSeriesOnly())
                item(t("운영자") + if (supN > 0) " ($supN)" else "", "admin")
            HorizontalDivider(Modifier.padding(vertical = 8.dp), color = OldColor.of(0x1F2226, lookOf(Store.theme.collectAsState().value)))   // .ddiv #1F2226
            item(t("설정"), "")
            item(t("고객센터 · 건의하기"), "support")
            HorizontalDivider(Modifier.padding(vertical = 8.dp), color = OldColor.of(0x1F2226, lookOf(Store.theme.collectAsState().value)))
            // .dver — 옛 paintVer: t('뱃일') + ' ' + APP_VER
            Text(t("뱃일") + " " + kr.baetnil.app.BuildConfig.VERSION_NAME, Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 14.dp), fontSize = 11.5.sp, lineHeight = 17.25.sp, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.collectAsState().value)))   // 옛 .dver · 마지막 규칙
        }
    }
}

@Composable
private fun Header(name: String?, onFleet: () -> Unit, onMenu: () -> Unit, onAcct: () -> Unit) {
    var menu by remember { mutableStateOf(false) }
    val status by Store.status.collectAsState()
    val locked by Store.locked.collectAsState()
    val scope = rememberCoroutineScope()
    Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 5.dp, bottom = 2.dp), verticalAlignment = Alignment.CenterVertically) {   // 옛 마지막 .hrow{padding:5px 20px 2px}
        // 옛 마지막 .sub{12px} · #boatSub{var(--th); 450; 넘치면 …; 폭 62% 까지} · #syncState{10.5px; 500; #8AA0B4; .02em}
        val look = lookOf(Store.theme.collectAsState().value)
        Text((name ?: t("배 등록하기")) + if (name != null) " ▾" else " ▸", fontSize = 12.sp, fontWeight = FontWeight(450),
            color = OldColor.of(0xF1F7FC, look), maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.widthIn(max = 220.dp).clickable { onFleet() })
        Spacer(Modifier.width(8.dp))
        Text(if (status.isEmpty()) "" else t(status), fontSize = 10.5.sp, fontWeight = FontWeight.Medium, letterSpacing = 0.02.em,
            maxLines = 1, overflow = TextOverflow.Ellipsis, color = OldColor.of(0x8AA0B4, look),
            // 옛 #syncState onclick="syncTap()" — 실패 이유가 있으면 보여 주고 다시 시도, 없으면 바로 다시 맞춘다
            modifier = Modifier.weight(1f).clickable {
                // ★ 옛 5.72 syncTap — 로그인 안 한 사람이 누르면 계정 화면(로그인)으로
                if (kr.baetnil.app.Auth.user() == null) { onAcct(); return@clickable }
                val e = Store.lastErr
                if (e == null) Store.kick()
                else scope.launch {
                    if (Say.ask(t("클라우드에 올리지 못했습니다.\n\n") + e + t("\n\n다시 시도할까요?"), ok = t("다시 시도"))) Store.kick()
                }
            })
        LockChip(locked) { Store.setLocked(!locked) }
        Spacer(Modifier.width(6.dp))
        // 옛 앱 #menuBtn.tab.iconb — .mrbtn 과 같은 유리 바탕 · 테두리, 최소 44×40, 줄 셋 19px
        // 옛 #menuDot (.bdot) — 새 소식 · 특보 · 운영자의 안 본 고객센터 글이 있으면 붉은 점 (#F05B52, 8px, 위 2 · 오른쪽 6)
        val fresh by kr.baetnil.app.data.News.fresh.collectAsState()
        val wxOn by kr.baetnil.app.data.News.wxOn.collectAsState()
        val supN by kr.baetnil.app.data.News.supNew.collectAsState()
        Box {
            PlainButton(onMenu, Modifier.size(width = 44.dp, height = 40.dp), contentPadding = PaddingValues(0.dp)) {
                Icon(Icons.Outlined.Menu, contentDescription = t("메뉴"), modifier = Modifier.size(19.dp))
            }
            if (fresh || wxOn || supN > 0) Box(Modifier.align(Alignment.TopEnd).padding(top = 2.dp, end = 6.dp).size(8.dp)
                .background(androidx.compose.ui.graphics.Color(0xFFF05B52), androidx.compose.foundation.shape.CircleShape))
        }
    }
}

@Composable
private fun NoBoat(what: String?, onNew: () -> Unit) {
    // ★ 2026-12-17 #98 사진 대조 — 옛 앱 needBoatCard(what) 그대로: 그 화면 이름(굵게) · 「배를 등록해야 …」 · [배 등록하기]
    //   .mrnone{color:#7C93A8} — 막지 않고 알려만 준다. 다른 탭은 그대로 쓸 수 있다.
    val c = if (LocalSem.current.look == Look.Light) androidx.compose.ui.graphics.Color(0xFF2C4962) else androidx.compose.ui.graphics.Color(0xFF7C93A8)
    // 옛 .mrnone 왼쪽 — 12.5px · 줄 1.7 · 위 26
    Column(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 26.dp, bottom = 20.dp)) {
        Text(t(what ?: "이 화면"), color = c, fontSize = 12.5.sp, lineHeight = 21.25.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.Bold)
        Text(t("배를 등록해야 사용할 수 있습니다. 등록하면 이 화면이 바로 열립니다."), color = c, fontSize = 12.5.sp, lineHeight = 21.25.sp)
        Spacer(Modifier.height(21.dp))
        OkButton(onNew) { Text(t("배 등록하기")) }
    }
}

@Composable
fun BoatSetup(onDone: () -> Unit) {
    // ★ 옛 앱 openBoatSetup 그대로 — 이름 · 종류 · 홈포트 · 지도(40vh, 누르면 홈포트 자리) · 제조사 · 모델 + 연식 · 안내 둘 · 저장.
    //   지도는 열리자마자 현재 위치를 기본값으로 잡는다(대부분 지금 있는 곳이 홈포트다). 로그인·권한은 여기서 캐묻지 않는다.
    var name by remember { mutableStateOf("") }
    var type by remember { mutableStateOf("sail") }
    var port by remember { mutableStateOf("") }
    var maker by remember { mutableStateOf("") }
    var model by remember { mutableStateOf("") }
    var year by remember { mutableStateOf<Int?>(null) }
    var err by remember { mutableStateOf(false) }
    val st = remember { SeaMapState() }
    var hint by remember { mutableStateOf("현재 위치를 확인하는 중입니다…") }
    val fix = rememberFix("배 등록 — 홈포트 위치")
    val h = androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp
    LaunchedEffect(Unit) {
        fix(true, 300000L) { ll ->
            if (ll == null) hint = "위치를 가져오지 못했습니다. 지도를 눌러 홈포트 위치를 지정해 주세요."
            else { st.pickAt(LL(fix5(ll.lat), fix5(ll.lon)), 14); hint = "현재 위치를 홈포트로 지정했습니다. 다른 곳이면 지도를 눌러 옮겨 주세요." }
        }
    }
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onDone) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
            Text(t("배 등록"), style = MaterialTheme.typography.titleLarge)
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            // 옛 openBoatSetup — .mrnone 왼쪽 글 · .mrrow(왼쪽 .mrlbl · 오른쪽 칸, #mrPanel.full 줄 = MrRow) · .mrbtn.ok
            Text(t("이 앱은 배 한 척을 기준으로 기록을 관리합니다.") + "\n" + t("먼저 배를 등록해 주세요. 입력한 내용은 언제든 수정할 수 있습니다."), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))
            MrRow(t("이름"), under = if (err) ({ Text(t("배 이름을 입력해 주세요."), fontSize = 12.5.sp, color = OldColor.of(0xE4756A, lookOf(Store.theme.collectAsState().value))) }) else null) {
                MrInput(name, { name = it; err = false }, Modifier.weight(1f), true, ph = t("예: 여수 Sunshine"))
            }
            TypePick(type, true) { type = it }
            MrRow(t("홈포트")) { MrInput(port, { port = it }, Modifier.weight(1f), true, ph = t("예: 여수 원형마리나")) }
            SeaMap(st, Modifier.fillMaxWidth().height((h * 0.40f).dp), pickMode = true)
            Text(t(hint), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))
            MrRow(t("제조사")) { MrInput(maker, { maker = it }, Modifier.weight(1f), true, ph = t("예: Beneteau")) }
            // 옛 .mrrow — [모델 칸][연식 칸] 이 한 줄
            MrRow(t("모델")) {
                MrInput(model, { model = it }, Modifier.weight(1f), true, ph = t("예: First 45f5"))
                Spacer(Modifier.width(8.dp))
                YearPick(year, true, Modifier.width(110.dp)) { year = it }
            }
            Text(t("제조사·모델·연식은 나중에 도움을 요청할 때 상대방이 배를 파악하는 데 쓰입니다. 지금 모르시면 나중에 입력하셔도 됩니다."),
                fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))
            Text(t("배를 둘러보기에 공개합니다 · 공개 설정에서 언제든 끌 수 있습니다"), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.CenterEnd) {
                OkButton({
                    if (name.isBlank()) { err = true; return@OkButton }
                    val p = st.pick
                    Store.createBoat(name.trim(), type, port.trim(), p?.lat, p?.lon, maker.trim(), model.trim(), year)
                    onDone()
                }) { Text(t("저장")) }      // 옛 .mrbtn.ok
            }
            Spacer(Modifier.height(40.dp))
        }
    }
}

// ★ 내 배 갈래 안의 작은 갈래 — 옛 앱 그대로: 정비(정비수첩·수리·연료) · 장비(장비 목록·정기점검·리뷰) · 문서(문서·이력·연락처)
private val INNER_KEYS = listOf("maint" to "bt_mntsub", "gear" to "bt_gearsub", "docs" to "bt_docsub")
private val INNER = mapOf(
    "maint" to listOf("mlog" to "정비수첩", "repair" to "수리", "fuel" to "연료"),
    "gear" to listOf("gear" to "장비 목록", "maint" to "정기점검", "review" to "리뷰"),
    "docs" to listOf("docs" to "문서", "papers" to "이력", "contact" to "연락처"),
)

/** 옛 .seg — 막대(안쪽 2 · 모서리 9 · 바탕 rgba(255,255,255,.06) · 테두리 var(--bd)) 안 같은 폭 칸(13px 600 var(--tm) · 높이 38 · 모서리 7),
 *  고른 칸은 바탕 var(--acs) · 글 var(--th), 고르지 않은 칸 사이에만 가는 금 */
@Composable
fun OldSeg(opts: List<Pair<String, String>>, sel: String, mod: Modifier = Modifier, onSel: (String) -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val bd = OldColor.of(0x1B2E3E, look)
    Row(mod.clip(androidx.compose.foundation.shape.RoundedCornerShape(9.dp)).background(OldColor.of(0xFFFFFF, 0.06, look))
        .border(1.dp, bd, androidx.compose.foundation.shape.RoundedCornerShape(9.dp)).padding(2.dp).height(androidx.compose.foundation.layout.IntrinsicSize.Min),
        verticalAlignment = Alignment.CenterVertically) {
        opts.forEachIndexed { i, (k, l) -> val on = k == sel
            if (i > 0 && !on && opts[i - 1].first != sel) Box(Modifier.width(1.dp).fillMaxHeight(0.44f).background(bd))
            Box(Modifier.weight(1f).heightIn(min = 38.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(7.dp))
                .background(if (on) OldColor.of(0x16344C, look) else androidx.compose.ui.graphics.Color.Transparent).clickable { onSel(k) }
                .padding(horizontal = 4.dp, vertical = 7.dp), contentAlignment = Alignment.Center) {
                Text(t(l), fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, softWrap = false,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis, color = OldColor.of(if (on) 0xF1F7FC else 0x8AA0B4, look))
            }
        }
    }
}

/** 옛 .tab / .tchip 고르는 단추 (마지막 규칙 — .tchip 은 .tab 과 같은 유리 바탕 · 안쪽 선 · 고르면 .tab.on). 받는 값은 FilterChip 과 같은 차례 */
@Composable
fun OldFilter(selected: Boolean, onClick: () -> Unit, label: @Composable () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true,
              onBg: Int = 0x163A56, onA: Double = 0.82, onFg: Int = 0xCFE6F7, offAlpha: Float = 0.45f,
              padH: androidx.compose.ui.unit.Dp = 15.dp, padV: androidx.compose.ui.unit.Dp = 9.dp) {   // padH · padV — 옛 .lkt.st 처럼 안쪽만 바꾸는 것 (5 10)
    // onBg · onFg — 옛 #lkEditTab.on(#2a5a8a · #dff2ff) · .lkt.lock.on(#3a2a14 · #f0c98a) 처럼 .tab.on 바탕만 바꾸는 것. offAlpha — 옛 .lkt:disabled .35
    val look = lookOf(Store.theme.collectAsState().value)
    Box(modifier.alpha(if (enabled) 1f else offAlpha).oldTab(selected, look, onBg, onA, padH, padV) { if (enabled) onClick() }, contentAlignment = Alignment.Center) {
        androidx.compose.runtime.CompositionLocalProvider(androidx.compose.material3.LocalContentColor provides OldColor.of(if (selected) onFg else 0xD6E2EC, look)) {
            androidx.compose.material3.ProvideTextStyle(androidx.compose.ui.text.TextStyle(fontSize = 13.sp, letterSpacing = (-0.01).em,
                fontWeight = if (selected) FontWeight(550) else FontWeight(450))) { label() }
        }
    }
}

/** 옛 마지막 .tab / .tab.on 바탕 · 안쪽 선 · 여백 (글자는 부르는 쪽) */
fun Modifier.oldTab(on: Boolean, look: Look, onBg: Int = 0x163A56, onA: Double = 0.82,
                    padH: androidx.compose.ui.unit.Dp = 15.dp, padV: androidx.compose.ui.unit.Dp = 9.dp, onClick: () -> Unit): Modifier {
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(11.dp)
    return this.heightIn(min = 40.dp).clip(sh)
        .background(if (on) OldColor.of(onBg, onA, look) else OldColor.of(0x091827, 0.62, look))
        .border(1.dp, if (on) OldColor.of(0x9CC6E8, 0.45, look) else OldColor.of(0xFFFFFF, 0.10, look), sh)
        .clickable(onClick = onClick).padding(horizontal = padH, vertical = padV)
}

@Composable
fun Chips(list: List<Pair<String, String>>, sel: String, tags: Map<String, Pair<Int, Boolean>> = emptyMap(), onSel: (String) -> Unit) {
    // 옛 마지막 규칙 .tab — 테두리 없음 · 13px 450 · 안쪽 9×15 · 모서리 11 · 높이 40↑ · 바탕 rgba(9,24,39,.62) · 안쪽 흰 1px(.10) · 글 var(--tx)
    //   .tab.on — 바탕 rgba(22,58,86,.82) · 글 #CFE6F7 · 550 · 안쪽 선 rgba(156,198,232,.45)
    val look = lookOf(Store.theme.collectAsState().value)
    Row(Modifier.horizontalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, top = 12.dp, bottom = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        list.forEach { (k, l) -> val on = k == sel
            Row(Modifier.oldTab(on, look) { onSel(k) }, verticalAlignment = Alignment.CenterVertically) {
            Text(t(l), fontSize = 13.sp, fontWeight = if (on) FontWeight(550) else FontWeight(450), letterSpacing = (-0.01).em,
                color = if (on) OldColor.of(0xCFE6F7, look) else OldColor.of(0xD6E2EC, look))
            // 옛 .dcnt — 지남은 빨강 바탕 흰 글자, 임박은 노랑 바탕 검은 글자
            tags[k]?.let { (n, late) ->
                Text(n.toString(), Modifier.padding(start = 5.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(999.dp))
                    .background(androidx.compose.ui.graphics.Color(if (late) 0xFFF05B52 else 0xFFE8B33C)).padding(horizontal = 5.dp),
                    color = androidx.compose.ui.graphics.Color(if (late) 0xFFFFFFFF else 0xFF1B1B1B), fontSize = 10.5.sp,
                    fontWeight = androidx.compose.ui.text.font.FontWeight.ExtraBold)
            }
        } }
    }
}

// 옛 docDueTag · mntDueTag — 기한이 지났거나 다가온 것이 있으면 갈래 이름 옆에 수를 붙인다
//   (안 그러면 연락처를 보고 있는 동안 만료된 선박검사증이 안 보인다). 지난 것이 있으면 그 수(빨강), 없으면 임박 수(노랑)
@Composable
private fun dueTags(): Map<String, Pair<Int, Boolean>> {
    val ds by remember { Store.recs("vdocs") }.collectAsState(emptyList())
    val ms by remember { Store.recs("maint") }.collectAsState(emptyList())
    val vr by kr.baetnil.app.data.Logic.vrFlow.collectAsState()
    fun tag(late: Int, soon: Int) = if (late > 0) late to true else if (soon > 0) soon to false else null
    val out = mutableMapOf<String, Pair<Int, Boolean>>()
    val dk = ds.mapNotNull { kr.baetnil.app.data.Logic.vdocDue(it)?.first }
    tag(dk.count { it == "late" }, dk.count { it == "soon" })?.let { out["docs"] = it }
    var late = 0; var soon = 0
    ms.filter { it.s("typ").isNullOrEmpty() }.forEach { m -> val d = kr.baetnil.app.data.Logic.mStatus(m, vr).days
        if (d != null && d < 0) late++ else if (d != null && d <= kr.baetnil.app.data.Logic.soonDays(m)) soon++ }
    tag(late, soon)?.let { out["maint"] = it }
    return out
}

@Composable
private fun BoatSub(sub: String, inner: MutableMap<String, String>) {
    val opts = INNER[sub]
    Column(Modifier.fillMaxSize()) {
        val cur = inner[sub] ?: opts?.first()?.first ?: sub
        val tags = dueTags()
        if (opts != null) Chips(opts, cur, tags) { inner[sub] = it }
        when (cur) {
            "mlog" -> {
                // 옛 renderMLog — 찾기 칸 (mrFindBox('mlog')) · 날짜 차례
                val mq by MrList.q.collectAsState()
                val q = mq["mlog"] ?: ""
                // 옛 renderMLog — 정비수첩이 하나도 없으면 찾기 칸 없이 빈 화면 안내만
                val lAll by Store.recs("maint").collectAsState(initial = emptyList())
                val lHead: (@Composable () -> Unit)? = if (lAll.any(Kinds.mlog.match)) { { MrFindBox("mlog") } } else null
                RecScreen(Kinds.mlog, header = lHead, hit = { MrList.hitQ(it, q) }, noHit = if (q.isNotBlank()) "검색 결과 없음" else "")
            }
            "repair" -> {
                // 옛 renderRepairList — 찾기 · 고장/진행 중이 위 · 완료된 수리는 접어 둔다
                val mq by MrList.q.collectAsState(); val sd by PinMv.showDone.collectAsState()
                val q = mq["repair"] ?: ""
                RecScreen(Kinds.repair, header = { MrFindBox("repair") }, hit = { MrList.hitQ(it, q) }, noHit = if (q.isNotBlank()) "검색 결과 없음" else "",
                    body = { rows, row -> MrList.repairBody(this, rows, q, sd, row) })
            }
            "fuel" -> FuelScreen()
            "gear" -> {
                // 옛 renderGear — 찾기 · 계통마다 묶음(접기, bt_gfold_gear)
                val mq by MrList.q.collectAsState(); val gf by MrList.gfold.collectAsState()
                val q = mq["gear"] ?: ""
                // 옛 renderGear — 장비가 하나도 없으면 찾기 칸 없이 빈 화면 안내만
                val gAll by Store.recs("maint").collectAsState(initial = emptyList())
                val gHead: (@Composable () -> Unit)? = if (gAll.any(Kinds.gear.match)) { { MrFindBox("gear") } } else null
                RecScreen(Kinds.gear, header = gHead, hit = { MrList.hitQ(it, q) }, noHit = if (q.isNotBlank()) "검색 결과 없음" else "",
                    body = { rows, row -> MrList.gearBody(this, rows, q, gf, row) })
            }
            "maint" -> {
                // 옛 renderMaintList — 전체 · 기한 초과 · 임박 · 찾기 · 계통마다 묶음(접기)
                val mAll by Store.recs("maint").collectAsState(initial = emptyList())
                LaunchedEffect(Unit) { Store.normalizeMaint() }     // 옛 renderMaintList — normalizeMaint()
                val mm by MrList.mode.collectAsState(); val mq by MrList.q.collectAsState(); val fd by MrList.fold.collectAsState()
                val q = mq["maint"] ?: ""
                val mHead: (@Composable () -> Unit)? = if (mAll.any(Kinds.maint.match)) { { MaintHead(mAll.filter(Kinds.maint.match)) } } else null
                RecScreen(Kinds.maint, header = mHead, hit = { MrList.hitMaint(it, mm, q) },
                    noHit = if (q.isNotBlank()) "검색 결과 없음" else if (mm != "all") "해당하는 항목이 없습니다" else "",
                    body = { rows, row -> MrList.maintBody(this, rows, mm, fd, row) })
            }
            "review" -> {
                // 옛 renderReviews — 찾아 들어오는 문(전체 · 내 배 관련 · 부품 종류 · 계통 · 제품)
                val rAll by Store.recs("reviews").collectAsState(initial = emptyList())
                val rd by RvDoor.door.collectAsState()
                RecScreen(Kinds.review, header = { ReviewHead(rAll.filter(Kinds.review.match)) }, hit = { RvDoor.hit(it, rd) },
                    noHit = if (rd != null) "해당하는 리뷰가 없습니다" else "")
            }
            "voyage" -> {
                // 옛 renderVoyage — 기간 · 항해 수 · 거리 · 엔진 시간 · 찾기 칸 · 「예정된 항해」 묶음
                val vAll by Store.recs("voyage").collectAsState(initial = emptyList())
                val vq by VoyPer.q.collectAsState()
                RecScreen(Kinds.voyage, header = { VoyHead(vAll) }, hit = { VoyPer.hit(it, vq) }, plans = { kr.baetnil.app.data.Ride.isPlan(it) },
                    noHit = if (vq.isNotBlank()) "찾은 항해가 없습니다." else "")
            }
            "docs" -> RecScreen(Kinds.vdoc)
            "papers" -> PapersScreen()
            "contact" -> RecScreen(Kinds.contact)
        }
    }
}


// ★ 옛 앱 #lockBtn 그대로 — 테두리 없이 옅게 채운 칩 (높이 40 · 글씨 12.5 · 6×12).
//   보기 전용: --sf2 바탕(작은 단추와 같은 바탕) · --tm 글씨.
//   편집 중: #12291F 바탕 · #86D6B0 글씨. 흰색은 옛 light() 로 바꾼 값(#DDF7EA · #00300A),
//   검정은 옛 유리 바탕 rgba(95,184,148,.16) 을 검은 바탕에 얹은 값(#101E18) · 글씨는 그대로.
@Composable
private fun LockChip(locked: Boolean, onClick: () -> Unit) {
    // 옛 마지막 규칙 — #lockBtn{바탕 rgba(9,24,39,.62) · 안쪽 흰 1px .10 · var(--tm)} (.tab 묶음)
    //   #lockBtn.unlocked{바탕 rgba(16,44,34,.72) · 안쪽 1px rgba(95,184,148,.38) · #86D6B0}
    val lk = lookOf(Store.theme.collectAsState().value)
    val bg = if (locked) OldColor.of(0x091827, 0.62, lk) else OldColor.of(0x102C22, 0.72, lk)
    val line = if (locked) OldColor.of(0xFFFFFF, 0.10, lk) else OldColor.of(0x5FB894, 0.38, lk)
    val fg = if (locked) OldColor.of(0x8AA0B4, lk) else OldColor.of(0x86D6B0, lk)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(11.dp)
    Box(Modifier.heightIn(min = 40.dp).clip(sh).background(bg).border(1.dp, line, sh)
        .clickable(onClickLabel = t(if (locked) "누르면 편집할 수 있습니다" else "누르면 보기 전용으로 바뀝니다"), onClick = onClick)   // 옛 applyLock 의 b.title
        .padding(horizontal = 12.dp, vertical = 6.dp), contentAlignment = Alignment.Center) {
        Text(t(if (locked) "보기 전용" else "편집 중"), color = fg, fontSize = 12.5.sp)
    }
}


// 옛 무리 이름 .ghead — 마지막 규칙 margin-top 32px · padding-bottom 9px · b{10.5px; 600; #8FA6BA; .15em} · .gcnt{10.5px; #8AA0B4} · 아래 선
@Composable
fun OldGHead(name: String, n: Int? = null) {
    val look = lookOf(Store.theme.collectAsState().value)
    Column(Modifier.fillMaxWidth().padding(top = 32.dp, bottom = 2.dp)) {
        Row(Modifier.fillMaxWidth().padding(start = 2.dp, end = 2.dp, bottom = 9.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(name, fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0x8FA6BA, look), letterSpacing = 0.15.em)
            Spacer(Modifier.weight(1f))
            if (n != null) Text(n.toString(), fontSize = 10.5.sp, color = OldColor.of(0x8AA0B4, look))
        }
        HorizontalDivider(color = OldColor.of(0xFFFFFF, 0.055, look))
    }
}

// ══ 옛 ACT_LIST · actHead · actOpen — 머리줄 할 일. 하나면 그대로 .tab 단추, 여럿이면 [⋯] 하나로 모아 아래에서 올라오는 칸(.actbox)
//   「위에 또는 아래만 버튼이 있으면 … 다시 올라가야한다」 — 할 일은 머리줄에 모은다. 손가락으로 누르는 칸은 크게.
data class HeadAct(val name: String, val warn: Boolean = false, val run: () -> Unit)

@Composable
fun ActHead(acts: List<HeadAct>) {
    if (acts.isEmpty()) return
    var open by remember { mutableStateOf(false) }
    if (acts.size == 1) OldFilter(false, acts[0].run, { Text(t(acts[0].name)) })
    else OldFilter(false, { open = true }, { Text("⋯") })
    if (open) ActBox(acts) { open = false }
}

/** 옛 .actbox — 바탕 var(--sf) · 위 선 var(--bd) · 위 모서리 18 · 안쪽 10×14 · 손잡이 38×4 · 단추(.actlist button) 52↑ · 15.5px 700 · 모서리 12 ·
 *  바탕 var(--sf2) · 테두리 var(--bd) · 글 var(--th), .warn #E08A8A / #5A3030 · 맨 끝 [닫기](.actcancel 50↑ · 바탕 없음 · #C4C8CD) */
@Composable
fun ActBox(acts: List<HeadAct>, onClose: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    androidx.compose.ui.window.Dialog(onClose, androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)) {
        Box(Modifier.fillMaxSize().clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null, onClick = onClose),
            contentAlignment = Alignment.BottomCenter) {
            val top = androidx.compose.foundation.shape.RoundedCornerShape(topStart = 18.dp, topEnd = 18.dp)
            Column(Modifier.widthIn(max = 520.dp).fillMaxWidth().clip(top).background(OldColor.of(0x0E1D2B, look)).border(1.dp, OldColor.of(0x1B2E3E, look), top)
                .clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null) {}
                .navigationBarsPadding().padding(start = 14.dp, end = 14.dp, top = 10.dp, bottom = 14.dp)) {
                Box(Modifier.padding(top = 4.dp, bottom = 12.dp).align(Alignment.CenterHorizontally).size(38.dp, 4.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(999.dp))
                    .background(OldColor.of(0x1B2E3E, look)))
                Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    acts.forEach { a ->
                        val sh = androidx.compose.foundation.shape.RoundedCornerShape(12.dp)
                        Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).clip(sh).background(OldColor.of(0x132633, look))
                            .border(1.dp, OldColor.of(if (a.warn) 0x5A3030 else 0x1B2E3E, look), sh)
                            .clickable { onClose(); a.run() }.padding(horizontal = 16.dp, vertical = 14.dp), contentAlignment = Alignment.CenterStart) {
                            Text(t(a.name), fontSize = 15.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(if (a.warn) 0xE08A8A else 0xF1F7FC, look))
                        }
                    }
                }
                val sh = androidx.compose.foundation.shape.RoundedCornerShape(12.dp)
                Box(Modifier.padding(top = 10.dp).fillMaxWidth().heightIn(min = 50.dp).clip(sh).border(1.dp, OldColor.of(0x1B2E3E, look), sh).clickable(onClick = onClose),
                    contentAlignment = Alignment.Center) {
                    Text(t("닫기"), fontSize = 15.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xC4C8CD, look))
                }
            }
        }
    }
}

// 옛 openForm 의 pick 칸 (.fpick · .fopt) — 고를 것이 6개 미만이거나 칸이 하나뿐인 창은 단추를 다 보여 준다.
//   .fpick{column;gap:7px}  .fopt{bg #0c1e30;border #24486c;radius 9;padding 11×13;min-height 40}
//   .fopt b{#dfe8f2 14.5px 700}  .fopt span{#8a97a8 12px}  .fopt.on{border #4ad9ff;bg #12314a} .fopt.on b{#cfefff}
@Composable
fun FoptPick(label: String, opts: List<Opt>, cur: String, onPick: (String) -> Unit) = FoptPickBy(label, opts, { it == cur }, onPick)

// 여러 개 고르기(옛 picks — 「하나 고르기와 생김새를 같게 둔다」)도 같은 단추를 쓴다 — 켜졌는지는 isOn 이 정한다
@Composable
fun FoptPickBy(label: String, opts: List<Opt>, isOn: (String) -> Boolean, onPick: (String) -> Unit) {
    // ★ 옛 앱은 밝은 테마에서 CSS 색을 다 바꿔 그린다 (OldColor) — 고르기 단추도 같이
    val look = lookOf(Store.theme.collectAsState().value)
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(7.dp)) {
        if (label.isNotEmpty()) FLabel(label, Modifier.padding(bottom = 0.dp))   // 옛 .frow label (아래 5px 는 .fpick gap 과 겹친다)
        opts.forEach { o ->
            val on = isOn(o.v)
            Column(Modifier.fillMaxWidth().heightIn(min = 40.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(9.dp))
                .background(OldColor.of(if (on) 0x12314A else 0x0C1E30, look))
                .border(1.dp, OldColor.of(if (on) 0x4AD9FF else 0x24486C, look), androidx.compose.foundation.shape.RoundedCornerShape(9.dp))
                .clickable { onPick(o.v) }.padding(horizontal = 13.dp, vertical = 11.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(if (o.tr) t(o.name) else o.name, color = OldColor.of(if (on) 0xCFEFFF else 0xDFE8F2, look), fontSize = 14.5.sp, fontWeight = FontWeight.Bold)
                if (o.sub.isNotEmpty()) Text(t(o.sub), color = OldColor.of(0x8A97A8, look), fontSize = 12.sp)
            }
        }
    }
}

// 옛 #formSub — 창 제목 밑 설명 줄 (#8a97a8 12.5px, 아래 6px)
@Composable
fun FormSub(text: String) {
    Text(t(text), Modifier.fillMaxWidth().padding(bottom = 6.dp), fontSize = 12.5.sp, color = OldColor.of(0x8A97A8, lookOf(Store.theme.collectAsState().value)))
}

// 옛 .frow label — 칸 이름은 칸 위에 (#8ab4d8 12.5px, 아래 5px)
@Composable
fun FLabel(text: String, mod: Modifier = Modifier.padding(bottom = 5.dp)) {
    Text(t(text), mod, fontSize = 12.5.sp, color = OldColor.of(0x8AB4D8, lookOf(Store.theme.collectAsState().value)))
}

// ★ 옛 openForm 의 글 칸 (.frow input · textarea) — 칸 이름 위 · 바탕 #0c1e30 · 테두리 #24486c(누르면 #4ad9ff, 틀리면 .frow.bad 빨강) ·
//   모서리 8 · 글자 #dfe8f2 16px · 안쪽 11×12 · 칸 사이 13px. 틀린 말(.ferr)은 칸 밑 12.5px 빨강.
//   밝은 테마는 옛 앱처럼 이 색들을 바꿔 그린다 (OldColor)
@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
fun FField(label: String, v: String, onV: (String) -> Unit, ph: String = "", multi: Boolean = false, rows: Int = 3, err: String = "",
           num: Boolean = false, max: Int = 0, mod: Modifier = Modifier, phRaw: Boolean = false, chips: List<String> = emptyList(),
           onImages: ((List<android.net.Uri>) -> Unit)? = null) {
    var focus by remember { mutableStateOf(false) }
    val look = lookOf(Store.theme.collectAsState().value)
    fun C(x: Long) = OldColor.of((x and 0xFFFFFF).toInt(), look)
    val shp = androidx.compose.foundation.shape.RoundedCornerShape(8.dp)
    Column(mod.fillMaxWidth().padding(bottom = 13.dp)) {
        if (label.isNotEmpty()) FLabel(label)
                if (onImages != null && multi) PasteField(v, onV, ph, rows, err, focus, { focus = it }, phRaw, onImages)
        else androidx.compose.foundation.text.BasicTextField(v, { onV(if (max > 0) it.take(max) else it) },
            Modifier.fillMaxWidth().onFocusChanged { focus = it.isFocused }.background(C(0xFF0C1E30), shp)
                .border(1.dp, C(when { err.isNotEmpty() -> 0xFFE4756A; focus -> 0xFF4AD9FF; else -> 0xFF24486C }), shp)
                .padding(horizontal = 12.dp, vertical = 11.dp),
            singleLine = !multi, minLines = if (multi) rows else 1,
            textStyle = androidx.compose.ui.text.TextStyle(fontSize = 16.sp, color = C(0xFFDFE8F2), lineHeight = if (multi) 24.sp else 20.sp),
            cursorBrush = androidx.compose.ui.graphics.SolidColor(C(0xFFDFE8F2)),
            keyboardOptions = if (num) androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Decimal)
                else androidx.compose.foundation.text.KeyboardOptions.Default,
            decorationBox = { inner -> Box {
                // 자리 글은 브라우저 기본(darkGray)
                if (v.isEmpty() && ph.isNotEmpty()) Text(if (phRaw) ph else t(ph), fontSize = 16.sp, color = C(0xFFA9A9A9), lineHeight = if (multi) 24.sp else 20.sp)
                inner()
            } })
        // 옛 .fchips · .fchip — 칸 밑 고를 거리(구역 등). 누르면 그 말이 칸에 들어간다 (formChip)
        if (chips.isNotEmpty()) androidx.compose.foundation.layout.FlowRow(Modifier.padding(top = 7.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            val cs = androidx.compose.foundation.shape.RoundedCornerShape(14.dp)
            chips.forEach { c -> Box(Modifier.clip(cs).background(C(0xFF12283E)).border(1.dp, C(0xFF24486C), cs).clickable { onV(c) }
                .padding(horizontal = 11.dp, vertical = 5.dp)) { Text(t(c), fontSize = 12.sp, color = C(0xFF9ED0F5)) } }
        }
        if (err.isNotEmpty()) Text(err, Modifier.padding(top = 5.dp), fontSize = 12.5.sp, color = C(0xFFE4756A), lineHeight = 18.sp)
    }
}

// ★ 옛 onFormPaste — 여러 줄 칸에 글과 사진을 같이 붙여넣으면 글은 칸에, 사진은 아래 사진 줄로 (사진만 골라 onImages).
//   붙여넣기를 받으려면 상태 칸(TextFieldState)이어야 해서 이 칸만 따로 둔다. 생김새는 FField 와 같다.
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
private fun PasteField(v: String, onV: (String) -> Unit, ph: String, rows: Int, err: String, focus: Boolean, onFocus: (Boolean) -> Unit,
                       phRaw: Boolean, onImages: (List<android.net.Uri>) -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    fun C(x: Long) = OldColor.of((x and 0xFFFFFF).toInt(), look)
    val shp = androidx.compose.foundation.shape.RoundedCornerShape(8.dp)
    val st = androidx.compose.foundation.text.input.rememberTextFieldState(v)
    // 밖에서 값이 바뀌면 칸도 · 칸에서 바뀌면 밖으로
    LaunchedEffect(v) { if (st.text.toString() != v) st.setTextAndPlaceCursorAtEnd(v) }
    LaunchedEffect(st) { androidx.compose.runtime.snapshotFlow { st.text.toString() }.collect { if (it != v) onV(it) } }
    androidx.compose.foundation.text.BasicTextField(st,
        Modifier.fillMaxWidth().onFocusChanged { onFocus(it.isFocused) }
            .contentReceiver { tc ->
                if (!tc.hasMediaType(androidx.compose.foundation.content.MediaType.Image)) return@contentReceiver tc
                val got = ArrayList<android.net.Uri>()
                val rest = tc.consume { item -> val u = item.uri; if (u != null) { got.add(u); true } else false }
                if (got.isNotEmpty()) onImages(got)
                rest        // 남은 글은 칸에 그대로 들어간다
            }
            .background(C(0xFF0C1E30), shp)
            .border(1.dp, C(when { err.isNotEmpty() -> 0xFFE4756A; focus -> 0xFF4AD9FF; else -> 0xFF24486C }), shp)
            .padding(horizontal = 12.dp, vertical = 11.dp),
        lineLimits = androidx.compose.foundation.text.input.TextFieldLineLimits.MultiLine(minHeightInLines = rows),
        textStyle = androidx.compose.ui.text.TextStyle(fontSize = 16.sp, color = C(0xFFDFE8F2), lineHeight = 24.sp),
        cursorBrush = androidx.compose.ui.graphics.SolidColor(C(0xFFDFE8F2)),
        decorator = { inner -> Box {
            if (st.text.isEmpty() && ph.isNotEmpty()) Text(if (phRaw) ph else t(ph), fontSize = 16.sp, color = C(0xFFA9A9A9), lineHeight = 24.sp)
            inner()
        } })
}

// 옛 photos 칸 밑 .fhint (12px · --tm · 위 7) — 「[사진1]」 은 굵게
@Composable
fun FHint() {
    val look = lookOf(Store.theme.collectAsState().value)
    Column(Modifier.padding(top = 7.dp)) {
        Text(t("글과 사진을 함께 복사해 본문 칸에 붙여넣으면 사진도 함께 들어갑니다."), fontSize = 12.sp, color = OldColor.of(0x8AA0B4, look))
        val raw = kr.baetnil.app.I18n.tsub("본문의 {mark} 표시 위치에 해당 번호의 사진이 들어갑니다. 표시는 옮기거나 삭제해도 됩니다.", mapOf("mark" to "\u0000"))
        val parts = raw.split("\u0000")
        Text(androidx.compose.ui.text.buildAnnotatedString {
            append(parts.getOrElse(0) { "" })
            if (parts.size > 1) { pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append("[사진1]"); pop(); append(parts[1]) }
        }, fontSize = 12.sp, color = OldColor.of(0x8AA0B4, look))
    }
}

// 옛 .fchip — 바탕 #12283e · 테두리 #24486c · 글 #9ed0f5 12px · 안쪽 5×11 · 모서리 14
@Composable
fun FChip(label: String, onClick: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(14.dp)
    Text(label, Modifier.clip(sh).background(OldColor.of(0x12283E, look)).border(1.dp, OldColor.of(0x24486C, look), sh).clickable(onClick = onClick)
        .padding(horizontal = 11.dp, vertical = 5.dp), fontSize = 12.sp, color = OldColor.of(0x9ED0F5, look))
}

// 옛 .notilbl — 묶음 이름 (12px · #7b8794 · 600 · padding 14 12 2)
@Composable
fun Notilbl(text: String) {
    val look = lookOf(Store.theme.collectAsState().value)
    Text(text, Modifier.padding(start = 12.dp, top = 14.dp, end = 12.dp, bottom = 2.dp), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0x7B8794, look))
}

// 옛 .secl — 묶음 이름 (11.5px 800 · 자간 .1em · 마지막 규칙 #A8BCCC · 위 16)
@Composable
fun Secl(text: String, top: androidx.compose.ui.unit.Dp = 16.dp, bottom: androidx.compose.ui.unit.Dp = 0.dp) {
    val look = lookOf(Store.theme.collectAsState().value)
    Text(text, Modifier.padding(top = top, bottom = bottom), fontSize = 11.5.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 1.15.sp, color = OldColor.of(0xA8BCCC, look))
}

// 옛 openForm 의 날짜 칸 (.frow input[type=date]) — 글 칸과 같은 상자, 누르면 날짜 고르기
@Composable
fun FDate(label: String, v: String, err: String = "", onClick: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val shp = androidx.compose.foundation.shape.RoundedCornerShape(8.dp)
    Column(Modifier.fillMaxWidth().padding(bottom = 13.dp)) {
        if (label.isNotEmpty()) FLabel(label)
        Box(Modifier.fillMaxWidth().clip(shp).background(OldColor.of(0x0C1E30, look), shp)
            .border(1.dp, OldColor.of(if (err.isNotEmpty()) 0xE4756A else 0x24486C, look), shp).clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 11.dp)) {
            Text(v.ifEmpty { "—" }, fontSize = 16.sp, color = OldColor.of(if (v.isEmpty()) 0xA9A9A9 else 0xDFE8F2, look), lineHeight = 20.sp)
        }
        if (err.isNotEmpty()) Text(err, Modifier.padding(top = 5.dp), fontSize = 12.5.sp, color = OldColor.of(0xE4756A, look), lineHeight = 18.sp)
    }
}

// 옛 openForm({ fields: [하나뿐인 pick] }) — 장비 · 계통 고르기처럼 칸이 하나뿐인 창. 접지 않고 .fopt 를 다 보이고, 맨 아래 [취소] [okText]
@Composable
fun PickPane(title: String, label: String, opts: List<Opt>, cur: String, okText: String = "선택", sub: String = "", onDone: (String?) -> Unit) {
    var v by remember { mutableStateOf(cur) }
    FullPane(title, { onDone(null) }, foot = { FormFoot(okText, { onDone(v) }, { onDone(null) }) }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            if (sub.isNotEmpty()) FormSub(sub)
            FoptPick(label, opts, v) { v = it }
        }
    }
}

// 옛 openForm 의 pick 칸 (5.63) — 칸이 여럿인 창에서 고를 것이 6개 이상이면 접어 둔다(누르면 목록), 아니면 .fopt 를 다 보인다
@Composable
fun FormPick(label: String, opts: List<Opt>, cur: String, onPick: (String) -> Unit) {
    if (opts.size >= 6) PickField(label, opts, cur, onPick) else FoptPick(label, opts, cur, onPick)
}

// 옛 마지막 .wxbox — 유리 칸 rgba(9,24,39,.55) · 테두리 없음 · 모서리 16 · 안쪽 13×15 · 13px var(--tx) · 줄 1.6
//   b{13px · 500 · var(--th) · 아래 4} · .wxfoot{11px · var(--tm) · 위 7} (아이폰 Look.swift WxBox 와 같다)
@Composable
fun WxBox(mod: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    val lk = lookOf(Store.theme.collectAsState().value)
    androidx.compose.material3.ProvideTextStyle(androidx.compose.ui.text.TextStyle(fontSize = 13.sp, lineHeight = (13 * 1.6).sp, color = OldColor.of(0xD6E2EC, lk))) {
        Column(mod.fillMaxWidth().background(OldColor.of(0x091827, 0.55, lk), androidx.compose.foundation.shape.RoundedCornerShape(16.dp))
            .padding(horizontal = 15.dp, vertical = 13.dp), content = content)
    }
}
@Composable
fun WxBoxHead(text: String) {
    Text(text, Modifier.padding(bottom = 4.dp), fontSize = 13.sp, fontWeight = FontWeight.Medium, color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))
}
@Composable
fun WxFoot(text: String) {
    Text(text, Modifier.padding(top = 7.dp), fontSize = 11.sp, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.collectAsState().value)))
}

// 옛 .mr 목록 한 줄 (마지막 규칙) — .ct(.cn{16.5 · 450 · #F1F7FC · 자간 -.02em} + .chip) · .mrm{12 · #8098AD · 위 7} · padding 17 2 · 밑줄 var(--bd2)
@Composable
fun MrLine(title: String, chip: String = "", sub: String = "", tail: @Composable RowScope.() -> Unit = {}, tap: () -> Unit) {   // tail — .ct 안 .chip 뒤 (.rvst · .st)
    val lk = lookOf(Store.theme.collectAsState().value)
    val line = OldColor.of(0x132433, lk)
    Column(Modifier.fillMaxWidth().clickable { tap() }
        .drawBehind { drawLine(line, androidx.compose.ui.geometry.Offset(0f, size.height - 0.5f), androidx.compose.ui.geometry.Offset(size.width, size.height - 0.5f), 1.dp.toPx()) }
        .padding(horizontal = 2.dp, vertical = 17.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(title, Modifier.weight(1f), fontSize = 16.5.sp, fontWeight = FontWeight(450), letterSpacing = (-0.33).sp, color = OldColor.of(0xF1F7FC, lk))
            if (chip.isNotEmpty()) OChip(chip)
            tail()
        }
        if (sub.isNotEmpty()) Text(sub, Modifier.padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(0x8098AD, lk))
    }
}

// 옛 featClosedHtml — .mrnone 왼쪽: 굵은 「{이름} 지금 닫혀 있습니다.」 · 빈 줄 · 안내 두 줄 (12.5 · #7C93A8 · 줄 1.7 · 위 26)
@Composable
fun FeatClosed(k: String) {
    val c = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value))
    Text(androidx.compose.ui.text.buildAnnotatedString {
        pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append(Feat.closedTitle(k)); pop()
        append("\n\n" + Feat.closedBody())
    }, Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 26.dp), fontSize = 12.5.sp, lineHeight = 21.25.sp, color = c)
}

// 옛 .fopt2 — var(--sf2) · 선 var(--bd) · 알약 · #C4C8CD · 8 12 · 12.5px 700 · 높이 38↑ / .on — var(--ac) 바탕 · var(--acd) 글
@Composable
fun Fopt2(label: String, on: Boolean, onClick: () -> Unit) {
    val lk = lookOf(Store.theme.collectAsState().value)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(999.dp)
    Box(Modifier.heightIn(min = 38.dp).clip(sh).background(OldColor.of(if (on) 0x9CC6E8 else 0x132633, lk), sh)
        .border(1.dp, OldColor.of(if (on) 0x9CC6E8 else 0x1B2E3E, lk), sh).clickable { onClick() }.padding(horizontal = 12.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center) {
        Text(label, fontSize = 12.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(if (on) 0x08131F else 0xC4C8CD, lk))
    }
}
