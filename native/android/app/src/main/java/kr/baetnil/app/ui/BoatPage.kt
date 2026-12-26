package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ArrowBack
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 남의 배 페이지 — 옛 앱 openBoatPage · paintBoatPage · boatPageBody · pubHowBody · pubTrail 그대로.
//   위에 붙어 남는 탭 줄(5.35), [⋯] 안의 신고 · 차단하기(4.122), 목록에서 누른 그 자리로 바로 가기(expJump),
//   실제로 선 자리만 적는 뒤로 가기(4.102). 아이폰 BoatPage.swift 와 같다.
//   댓글 · 추천(bpSocial)은 ProfUi.kt 의 BpSocial.


private data class Pv(val list: List<String>, val start: Int)

private fun nz(s: String?): String? = if (s.isNullOrEmpty()) null else s
private fun joinDot(a: List<String?>): String = a.filter { !it.isNullOrEmpty() }.joinToString(" · ")
private fun JsonObject.id(): String = s("id") ?: ""

/** 옛 앱 .mrrow — 칸 이름 + 값 */
@Composable
private fun LRow(lbl: String, v: String, color: Color? = null) {
    if (v.isEmpty()) return
    val look = lookOf(Store.theme.collectAsState().value)
    val w = when (I18n.lang()) { "ru" -> 100.dp; "en" -> 76.dp; else -> 58.dp }
    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (lbl.isNotEmpty()) Text(t(lbl), fontSize = 11.sp, color = OldColor.of(0x8FB6D2, look), modifier = Modifier.width(w).alignByBaseline())
        Text(v, fontWeight = FontWeight.SemiBold, color = color ?: MaterialTheme.colorScheme.onSurface, modifier = Modifier.weight(1f).alignByBaseline())
    }
}
@Composable
private fun Para(s: String, color: Color? = null) {
    val look = lookOf(Store.theme.collectAsState().value)
    Text(s, fontSize = 14.5.sp, lineHeight = 22.sp, color = color ?: OldColor.of(0xDFE8F2, look), modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp))
}
@Composable
private fun SecL(s: String) {
    Text(t(s), fontSize = 11.5.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 1.1.sp, color = LocalSem.current.muted,
        modifier = Modifier.fillMaxWidth().padding(top = 16.dp))
}
@Composable
private fun PicRow(list: List<String>, big: Boolean = false, open: (Int) -> Unit) {
    if (list.isEmpty()) return
    if (big) Column(Modifier.padding(vertical = 4.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        list.forEachIndexed { i, u ->
            PhotoImg(u, Modifier.fillMaxWidth().height(220.dp).clip(RoundedCornerShape(10.dp)).clickable { open(i) }, 1200)
        }
    } else Row(Modifier.horizontalScroll(rememberScrollState()).padding(vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        list.forEachIndexed { i, u ->
            PhotoImg(u, Modifier.size(90.dp).clip(RoundedCornerShape(8.dp)).clickable { open(i) }, 400)
        }
    }
}

@OptIn(ExperimentalFoundationApi::class, ExperimentalMaterial3Api::class)
@Composable
fun BoatPage(o: BoatOpen, onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val boats by Store.boats.collectAsState(initial = emptyList())
    val look = lookOf(Store.theme.collectAsState().value)
    var x by remember { mutableStateOf<JsonObject?>(null) }
    var tab by remember { mutableStateOf("intro") }
    var voyId by remember { mutableStateOf("") }
    var howId by remember { mutableStateOf("") }
    val trail = remember { mutableStateListOf<String>() }
    var report by remember { mutableStateOf(false) }
    var join by remember { mutableStateOf(false) }
    var pv by remember { mutableStateOf<Pv?>(null) }
    var focus by remember { mutableStateOf("") }
    var menu by remember { mutableStateOf(false) }
    val map = remember { SeaMapState() }
    val list = rememberLazyListState()
    val scope = rememberCoroutineScope()

    fun curTab(x: JsonObject, want: String): String {
        val secs = Oth.secs(x)
        return if (secs.any { it.first == want }) want else (secs.firstOrNull()?.first ?: "intro")
    }
    // ── 지나온 자리 (옛 앱 pubTrail · pubMark · pubBack)
    fun spot() = listOf(tab, voyId, howId).joinToString("|")
    fun mark() {
        val now = spot()
        if (trail.lastOrNull() == now) return
        trail.add(now)
        if (trail.size > 20) trail.removeAt(0)
    }
    fun apply(sp: String) {
        val a = sp.split("|")
        tab = a.firstOrNull()?.ifEmpty { "intro" } ?: "intro"
        voyId = a.getOrElse(1) { "" }
        howId = a.getOrElse(2) { "" }
        x?.let { tab = curTab(it, tab) }
    }
    fun pubBack(): Boolean {
        if (trail.size < 2) return false
        trail.removeAt(trail.size - 1)
        apply(trail[trail.size - 1])
        return true
    }
    fun back() { if (!pubBack()) onClose() }
    fun setTab(k: String) { tab = k; voyId = ""; howId = ""; mark() }
    fun voyOpen(id: String) { voyId = id; mark() }
    fun voyBack() { if (voyId.isEmpty()) return; if (pubBack()) return; voyId = ""; mark() }
    fun howOpen(id: String) { howId = id; mark() }
    fun howBack() { if (howId.isEmpty()) return; if (pubBack()) return; howId = ""; mark() }

    // ── 불러오기 (옛 앱 openBoatPage)
    LaunchedEffect(o) {
        val r = try { Pub.one(o.boatId) } catch (e: Exception) { Say.tell(t("불러오지 못했습니다"), kind = "bad"); onClose(); return@LaunchedEffect }
        if (r == null) { Say.tell(t("공개된 자료가 없습니다")); onClose(); return@LaunchedEffect }
        var tt = "intro"; var v = ""; var h = ""
        // ★ 목록에서 기록 한 줄을 눌러 들어왔으면 그 자리로 바로 간다
        if (o.sec.isNotEmpty()) {
            tt = o.sec
            if (o.sec == "voyage") v = o.rid
            if (o.sec == "maint") {
                // 새 정비수첩이면 그 갈래로, 옛 판이 올린 것이면 정비 기록 갈래로
                val inNew = objsOf(r["mlog"]).any { it.id() == o.rid }
                tt = if (inNew) "mlog" else "maint"
                h = o.rid
            }
            if (o.sec == "review") focus = o.rid
        }
        x = r; tab = curTab(r, tt); voyId = v; howId = h
        // ★ 들른 자리는 여기 하나다
        trail.clear(); trail.add(spot())
        // 이 배 기록들의 댓글·추천 숫자를 한 번에 받는다 (옛 앱 loadBpMeta)
        runCatching { Bp.loadMeta(r) }
    }
    LaunchedEffect(voyId, howId) { if (x != null && list.firstVisibleItemIndex > 1) list.scrollToItem(1) }

    // ── 신고 · 차단 (옛 앱 reportBoat · hideBoatUI)
    fun reportUI() {
        if (Auth.user() == null) { Say.tell(t("신고하려면 로그인이 필요합니다")); return }
        report = true
    }
    fun hideUI() = scope.launch {
        if (!Say.ask(t("이 배를 목록에서 숨길까요?\n\n이 기기에서만 숨겨집니다.\n언제든 다시 볼 수 있습니다."), ok = t("숨기기"))) return@launch
        Hide.hideBoat(o.boatId)
        onClose()
    }
    // 옛 앱 joinBoat
    fun joinUI() {
        if (Auth.user() == null) { Say.tell(t("참여하려면 먼저 로그인해 주세요")); return }
        if (boats.any { it.id() == o.boatId }) { Say.tell(t("이미 이 배의 구성원입니다")); return }
        join = true
    }

    Dialog({ back() }, DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = panelBg()) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    IconButton({ back() }) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
                    Text(x?.let { Names.nameFor(it.s("name")) } ?: "", Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 17.sp,
                        maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (x != null) Box {
                        IconButton({ menu = true }) { Icon(Icons.Outlined.MoreHoriz, contentDescription = null) }
                        DropdownMenu(menu, { menu = false }) {
                            DropdownMenuItem({ Text(t("신고")) }, { menu = false; reportUI() })
                            DropdownMenuItem({ Text(t("차단하기"), color = LocalSem.current.red) }, { menu = false; hideUI() })
                        }
                    }
                }
                val cur = x
                if (cur == null) Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
                else {
                    val secs = Oth.secs(cur)
                    val k = curTab(cur, tab)
                    val mine = boats.any { it.id() == cur.id() }
                    val rvRows = remember(cur) {
                        objsOf(cur["review"]).sortedWith(compareByDescending<JsonObject> { numOf(it["full"]) ?: 0.0 }.thenByDescending { it.s("date") ?: "" })
                    }
                    LaunchedEffect(focus, k) {
                        if (focus.isEmpty() || k != "review") return@LaunchedEffect
                        val i = rvRows.indexOfFirst { it.id() == focus }
                        if (i < 0) return@LaunchedEffect
                        delay(300)
                        list.animateScrollToItem(i + 2)
                    }
                    CompositionLocalProvider(LocalBoatId provides cur.id()) {
                    LazyColumn(Modifier.fillMaxSize(), state = list) {
                        item("meta") {
                            Column(Modifier.padding(horizontal = 14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Row(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                                    OChip(t(cur.s("typeName") ?: ""))
                                    if (Pub.truthy(cur["biz"])) OChip(t("영업"), "notice")
                                    Text(Names.nameFor(cur.s("port")), fontSize = 13.sp, color = OldColor.of(0x8A97A8, look))
                                }
                                // ★ 4.70 — 내 말이 아닌 배 소개는 알아서 옮긴다. 단추는 「원문 보기」
                                if (k == "intro" && cur.arr("intro").isNotEmpty()) { Tr.keepDoc("boatPublic", cur.id(), cur); TrBar("boatPublic", cur.id(), Tr.pubBoatText(cur)) }
                                if (mine) NoneText(t("이미 이 배의 구성원입니다"))
                                else OkButton({ joinUI() }, Modifier.fillMaxWidth().padding(vertical = 12.dp).heightIn(min = 48.dp)) {
                                    Text(t("이 배에 참여 신청"), fontWeight = FontWeight.Bold)
                                }
                                if (secs.isEmpty()) NoneText(t("아직 공개한 자료가 없습니다."))
                            }
                        }
                        if (secs.isNotEmpty()) {
                            stickyHeader("tabs") {
                                Row(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.surface).horizontalScroll(rememberScrollState()).padding(horizontal = 10.dp),
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    secs.forEach { s ->
                                        val on = s.first == k
                                        Column(Modifier.clickable { setTab(s.first) }, horizontalAlignment = Alignment.CenterHorizontally) {
                                            Text(t(s.second), fontSize = 14.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Normal,
                                                color = if (on) MaterialTheme.colorScheme.primary else LocalSem.current.muted,
                                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp))
                                            Box(Modifier.height(2.dp).width(40.dp).background(if (on) MaterialTheme.colorScheme.primary else Color.Transparent))
                                        }
                                    }
                                }
                            }
                            if (k == "review") itemsIndexed(rvRows, key = { _, r -> "pubrv_" + r.id() }) { _, r ->
                                Box(Modifier.padding(horizontal = 14.dp)) { ReviewRow(r, x!!.id(), focus == r.id()) { l, i -> pv = Pv(l, i) } }
                            } else item("body") {
                                Column(Modifier.padding(horizontal = 14.dp).padding(bottom = 30.dp)) {
                                    SecBody(cur, k, voyId, howId, map, { pv = Pv(it.list, it.start) },
                                        { voyOpen(it) }, { voyBack() }, { howOpen(it) }, { howBack() })
                                }
                            }
                        }
                    }
                    }
                }
            }
        }
    }
    if (report) ReportForm("boat", o.boatId) { report = false }
    if (join) JoinForm(o.boatId, x?.s("name") ?: "") { join = false }
    pv?.let { p -> PhotoViewer(p.list, p.start) { pv = null } }
}

// 지금 연 배 (옛 앱 boatPageData.id) — 기록 안의 글을 옮겨 볼 때 어느 배 것인지 안다
private val LocalBoatId = staticCompositionLocalOf { "" }
// 배 문서 안의 기록 글 (옛 앱 trIn) — 옮겨 보는 중이면 옮긴 글, 아니면 적은 그대로
@Composable
private fun trIn(arr: String, id: String, field: String, orig: String?): String {
    Tr.ver.collectAsState().value
    return Tr.inArr(arr, id, field, orig, LocalBoatId.current)
}

// ── 탭마다 (옛 앱 boatPageBody)
@Composable
private fun SecBody(x: JsonObject, k: String, voyId: String, howId: String, map: SeaMapState, pv: (Pv) -> Unit,
                    voyOpen: (String) -> Unit, voyBack: () -> Unit, howOpen: (String) -> Unit, howBack: () -> Unit) {
    when (k) {
        "intro" -> {
            // 옮겨 보는 중이면 글자만 갈아 끼운다 — 사진 · 영상은 제자리에 남는다
            Tr.ver.collectAsState().value
            val tv = Tr.view("boatPublic", x.id())
            Blocks(if (tv != null) Tr.blocks(objsOf(x["intro"]), tv.s("intro")) else objsOf(x["intro"]))
        }
        "spec" -> SpecBody(x)
        "voyage" -> VoyBody(x, voyId, map, pv, voyOpen, voyBack)
        "mlog" -> MlogBody(x, howId, pv, howOpen, howBack)
        "maint" -> MaintBody(x, howId, pv, howOpen, howBack)
        "gear" -> GearBody(x)
        "roster" -> RosterBody(x)
        "board" -> BoardBody(x, pv)
        "phone" -> PhoneBody(x)
        else -> {}
    }
}

// 제원 — BOAT_SPEC 한 곳에서 이름 · 단위를 가져온다 (4.73)
@Composable
private fun SpecBody(x: JsonObject) {
    val head = joinDot(listOf(nz(x.s("maker"))?.let { I18n.tsub("제조 {v}", mapOf("v" to it)) }, x.s("model"),
        if (Pub.truthy(x["year"])) I18n.tsub("{n}년", mapOf("n" to strOf(x["year"]))) else null))
    val sp = x["spec"] as? JsonObject ?: JsonObject(emptyMap())
    val rows = Oth.SPEC.filter { d -> val v = sp[d.k]; v != null && v !is JsonNull && strOf(v) != "" }
    if (head.isNotEmpty()) Para(head)
    rows.forEach { d -> LRow(d.label, Oth.specVal(sp[d.k]) + (if (d.unit.isEmpty()) "" else " " + Oth.uSym(t(d.unit)))) }
    if (rows.isEmpty() && head.isEmpty()) NoneText(t("아직 입력한 제원이 없습니다."))
}

// 항해일지 — 목록, 또는 연 항해 하나
@Composable
private fun VoyBody(x: JsonObject, voyId: String, map: SeaMapState, pv: (Pv) -> Unit, voyOpen: (String) -> Unit, voyBack: () -> Unit) {
    val all = objsOf(x["voyage"])
    if (voyId.isNotEmpty()) { all.firstOrNull { it.id() == voyId }?.let { VoyDetail(it, x.id(), map, pv, voyBack) }; return }
    all.sortedByDescending { it.s("date") ?: "" }.forEach { v ->
        val nm = Oth.pubVoyName(v)
        val nmT = trIn("voyage", v.id(), "title", nm.ifEmpty { v.s("date") ?: "" })
        Column(Modifier.fillMaxWidth().clickable { voyOpen(v.id()) }.padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(nmT, fontSize = 15.5.sp, fontWeight = FontWeight.SemiBold)
                if (v.arr("photos").isNotEmpty()) OChip(I18n.tsub("사진 {n}", mapOf("n" to v.arr("photos").size)))
            }
            if (nm.isNotEmpty()) Text(v.s("date") ?: "", fontSize = 12.sp, color = LocalSem.current.muted)
        }
        HorizontalDivider()
    }
}
private fun posLine(q: JsonElement?): String {
    val o = q as? JsonObject ?: return ""
    val la = numOf(o["lat"]); val lo = numOf(o["lon"])
    if (la != null && lo != null) return "📍 " + fmtDeg(la, "N" to "S") + " " + fmtDeg(lo, "E" to "W")
    val a = (o["area"] as? JsonPrimitive)?.takeIf { it.isString }?.content
    if (!a.isNullOrEmpty()) return t(a)
    return ""
}
@Composable
private fun WxLine(w: JsonElement?) {
    val s = Oth.wxText(w)
    if (s.isEmpty()) return
    val look = lookOf(Store.theme.collectAsState().value)
    val at = (w as? JsonObject)?.get("at")?.let { strOf(it) } ?: ""
    Row(Modifier.padding(bottom = 4.dp)) {
        Text(s, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xDFE6EE, look))
        if (at.isNotEmpty()) Text(" · $at", fontSize = 12.sp, color = OldColor.of(0x7B8794, look))
    }
}
@Composable
private fun PosView(q: JsonElement?) {
    val s = posLine(q)
    if (s.isEmpty()) return
    val look = lookOf(Store.theme.collectAsState().value)
    Text(s, fontSize = 12.sp, color = OldColor.of(if (s.startsWith("📍")) 0xB9C6D2 else 0x7B8794, look), modifier = Modifier.padding(bottom = 4.dp))
}
private fun logPos(g: JsonObject): JsonElement? {
    val p = g["pos"]; if (p != null && p !is JsonNull) return p
    return nz(g.s("area"))?.let { buildJsonObject { put("area", it) } }
}
@Composable
private fun legColor(c: String): Color = OldColor.of(if (c == "out") 0x4ADE80 else if (c == "in") 0xFF5A3C else 0xFFD24A, lookOf(Store.theme.collectAsState().value))
@Composable
private fun LegBox(c: String, inner: @Composable ColumnScope.() -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val bar = legColor(c)
    Row(Modifier.padding(vertical = 6.dp).fillMaxWidth().height(IntrinsicSize.Min).clip(RoundedCornerShape(12.dp))
        .background(OldColor.of(0x0C1E30, 0.55, look)).border(1.dp, OldColor.of(0x1E4060, look), RoundedCornerShape(12.dp))) {
        Box(Modifier.width(5.dp).fillMaxHeight().background(bar))
        Column(Modifier.weight(1f).padding(start = 10.dp, end = 10.dp, top = 2.dp, bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(2.dp), content = inner)
    }
}
@Composable
private fun LegHead(c: String, name: String, sub: String) {
    val look = lookOf(Store.theme.collectAsState().value)
    Row(Modifier.fillMaxWidth().padding(top = 9.dp, bottom = 6.dp, start = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.size(11.dp).background(legColor(c), CircleShape))
        Text(name, fontSize = 16.sp, fontWeight = FontWeight.ExtraBold, color = OldColor.of(0xDFE6EE, look), modifier = Modifier.weight(1f))
        Text(sub, fontSize = 11.5.sp, color = OldColor.of(0x7B8794, look))
    }
}
@Composable
private fun EndLeg(v: JsonObject, c: String, name: String, place: String?, time: String?, wx: JsonElement?, pos: JsonElement?, slot: String, pv: (Pv) -> Unit) {
    LegBox(c) {
        LegHead(c, t(name), if (time.isNullOrEmpty()) t("시각 없음") else Logic.hm(time))
        if (!place.isNullOrEmpty()) LRow("", place)
        WxLine(wx)
        PosView(pos)
        val l = Photos.slotGet(v, slot)
        PicRow(l, big = true) { i -> pv(Pv(l, i)) }
    }
}
@Composable
private fun VoyDetail(v: JsonObject, boatId: String, map: SeaMapState, pv: (Pv) -> Unit, voyBack: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val logs = objsOf(v["logs"]).sortedBy { it.s("time") ?: "" }
    val a = numOf(v["hours"]) ?: 0.0; val b = numOf(v["engineH"]) ?: 0.0
    val sail = if (a > 0 && a >= b) Logic.durText(a - b) else ""
    val fish = objsOf(v["fish"]).filter { Pub.truthy(it["n"]) }
    val line = objsOf(v["trk"]).mapNotNull { p -> val la = numOf(p["lat"]); val lo = numOf(p["lon"]); if (la != null && lo != null) MPt(la, lo) else null }
    val pts = logs.mapNotNull { g ->
        val pos = g["pos"] as? JsonObject ?: return@mapNotNull null
        val la = numOf(pos["lat"]); val lo = numOf(pos["lon"])
        if (la == null || lo == null || !la.isFinite() || !lo.isFinite()) null
        else MPt(la, lo, if ((g.s("kind") ?: "").isEmpty()) t("기록@@점") else t(g.s("kind")!!), g.s("time") ?: "")
    }
    val nm = Oth.pubVoyName(v)
    val sailTxt = if (sail.isEmpty()) "" else " " + I18n.tsub("(엔진 {e} · 세일 {s})", mapOf("e" to (nz(Logic.durText(b)) ?: t("0분")), "s" to sail))
    val hoursTxt = if (Pub.truthy(v["hours"])) Logic.durText(a) + sailTxt else ""
    Column(Modifier.fillMaxWidth()) {
        // ★ 4.128 — 「뒤로」 가 아니라 「이 배 안에서 한 걸음 위로」 다. 가는 곳을 이름으로 적는다
        PlainButton(voyBack, Modifier.padding(vertical = 8.dp)) { Text(t("이 배의 항해일지")) }
        Text(trIn("voyage", v.id(), "title", nm.ifEmpty { v.s("date") ?: "" }), fontSize = 17.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 6.dp))
        Text(v.s("date") ?: "", fontSize = 13.sp, color = OldColor.of(0x8A97A8, look), modifier = Modifier.padding(vertical = 6.dp))
        if (line.size >= 2) {
            SeaMap(map, Modifier.fillMaxWidth().height(260.dp).clip(RoundedCornerShape(10.dp)), pts = pts, line = line, track = true)
            Text(t("계류 위치 주변은 가려져 있습니다."), fontSize = 11.5.sp, color = LocalSem.current.muted, modifier = Modifier.padding(top = 2.dp, bottom = 10.dp))
        }
        EndLeg(v, "out", "출발", v.s("from"), v.s("timeOut"), v["wxOut"], v["posOut"], "out", pv)
        logs.forEach { g ->
            LegBox("mid") {
                Row(Modifier.padding(top = 9.dp, bottom = 6.dp, start = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Box(Modifier.size(11.dp).background(legColor("mid"), CircleShape))
                    Text(if ((g.s("time") ?: "").isEmpty()) t("시각 없음") else Logic.hm(g.s("time")), fontSize = 16.sp, fontWeight = FontWeight.ExtraBold)
                    Text(t(g.s("kind") ?: ""), fontSize = 13.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0x9ED0F5, look))
                    if (g.s("eng") == "on") OChip(t("엔진") + " " + t("켜짐"), "engon")
                    if (g.s("eng") == "off") OChip(t("엔진") + " " + t("꺼짐"), "engoff")
                }
                nz(g.s("text"))?.let { LRow("", it) }
                WxLine(g["wx"])
                PosView(logPos(g))
                val l = Photos.strs(g["photos"])
                PicRow(l, big = true) { i -> pv(Pv(l, i)) }
            }
        }
        EndLeg(v, "in", "도착", v.s("to"), v.s("timeIn"), v["wxIn"], v["posIn"], "in", pv)
        LRow("종류", nz(v.s("kind"))?.let { t(it) } ?: "")
        LRow("거리", if (Pub.truthy(v["nm"])) strOf(v["nm"]) + " NM" else "")
        LRow("항해 시간", hoursTxt)
        if (fish.isNotEmpty()) LRow("조과", fish.joinToString(" · ") { strOf(it["name"]) + " " + strOf(it["n"]) })
        nz(v.s("note"))?.let {
            LRow("메모", " ")
            Para(trIn("voyage", v.id(), "note", it))
        }
        if (v.arr("photos").isNotEmpty()) {
            SecL("이 항해 사진")
            val l = Photos.strs(v["photos"])
            PicRow(l, big = true) { i -> pv(Pv(l, i)) }
        }
        BpSocial(boatId, v.id())
    }
}

// 정비수첩 — 내 앱에서 적을 때와 같은 모양(칸 이름 + 값)으로 보여 준다 (옛 앱 pubHowBody)
@Composable
private fun HowBody(m: JsonObject, boatId: String, backName: String, pv: (Pv) -> Unit, back: () -> Unit) {
    val gname = nz(m.s("gear")) ?: joinDot(listOf(m.s("maker"), m.s("model"))).replace(" · ", " ")
    val steps = objsOf(m["how"])
    val pics = steps.mapNotNull { nz(it.s("p")) }
    Column(Modifier.fillMaxWidth()) {
        PlainButton(back, Modifier.padding(vertical = 8.dp)) { Text(backName) }
        Text(trIn("mlog", m.id(), "title", m.s("title") ?: ""), fontSize = 17.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(vertical = 8.dp))
        LRow("완료일", m.s("date") ?: "")
        LRow("장비", gname)
        LRow("부품 종류", nz(m.s("kind"))?.let { if (it != gname) t(it) else null } ?: "")
        LRow("계통", nz(m.s("sys"))?.let { t(it) } ?: "")
        LRow("난이도", if (Pub.truthy(m["hard"])) Gear.hardText((numOf(m["hard"]) ?: 0.0).toInt()) else "")
        LRow("소요 시간", if (Pub.truthy(m["work"])) Oth.durOf(m["work"]) else "")
        LRow("비용", if (Pub.truthy(m["cost"])) Oth.money(JsonPrimitive(strOf(m["cost"]).filter { it in "0123456789." })) + Gear.curOf(m) else "")
        LRow("부품·공구", m.s("used") ?: "")
        SecL("정비 절차")
        steps.forEachIndexed { i, s2 ->
            Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Box(Modifier.size(26.dp).background(LocalSem.current.card, CircleShape), contentAlignment = Alignment.Center) {
                    Text("${i + 1}", fontSize = 13.sp, fontWeight = FontWeight.Bold)
                }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    nz(s2.s("p"))?.let { p ->
                        val at = (steps.take(i + 1).count { nz(it.s("p")) != null } - 1).coerceAtLeast(0)
                        PhotoImg(p, Modifier.fillMaxWidth().height(200.dp).clip(RoundedCornerShape(8.dp)).clickable { pv(Pv(pics, at)) }, 1200)
                    }
                    nz(s2.s("v"))?.let { Text(trIn("mlog", m.id(), "h$i", it), fontSize = 14.5.sp, lineHeight = 21.sp) }
                }
            }
            HorizontalDivider()
        }
        nz(m.s("note"))?.let {
            SecL("메모")
            Para(trIn("mlog", m.id(), "note", it))
        }
        BpSocial(boatId, m.id())
    }
}
@Composable
private fun MlogBody(x: JsonObject, howId: String, pv: (Pv) -> Unit, howOpen: (String) -> Unit, howBack: () -> Unit) {
    val rows = objsOf(x["mlog"]).sortedByDescending { it.s("date") ?: "" }
    val m0 = if (howId.isNotEmpty()) rows.firstOrNull { it.id() == howId } else null
    if (m0 != null) { HowBody(m0, x.id(), t("이 배의 정비수첩"), pv, howBack); return }
    if (rows.isEmpty()) { NoneText(t("아직 공개된 정비수첩이 없습니다")); return }
    rows.forEach { m ->
        val n = m.arr("how").size
        val sub = joinDot(listOf(nz(m.s("gear")) ?: joinDot(listOf(m.s("maker"), m.s("model"))).replace(" · ", " "), m.s("date"),
            if (Pub.truthy(m["work"])) I18n.tsub("소요 시간 {v}", mapOf("v" to Oth.durOf(m["work"]))) else null))
        Column(Modifier.fillMaxWidth().clickable { howOpen(m.id()) }.padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(trIn("mlog", m.id(), "title", m.s("title") ?: ""), fontSize = 15.5.sp, fontWeight = FontWeight.SemiBold)
                if (n > 0) OChip(I18n.tsub("{n}단계", mapOf("n" to n)))
                if (Pub.truthy(m["hard"])) Text(Gear.hardText((numOf(m["hard"]) ?: 0.0).toInt()), fontSize = 12.5.sp, letterSpacing = 1.sp, color = OldColor.of(0xE8B33C, lookOf(Store.theme.value)))   /* 옛 .rvst */
            }
            Text(sub, fontSize = 12.sp, color = LocalSem.current.muted)
        }
        HorizontalDivider()
    }
}
@Composable
private fun MaintBody(x: JsonObject, howId: String, pv: (Pv) -> Unit, howOpen: (String) -> Unit, howBack: () -> Unit) {
    val all = objsOf(x["maint"])
    val m0 = if (howId.isNotEmpty()) all.firstOrNull { it.id() == howId && it.arr("how").isNotEmpty() } else null
    if (m0 != null) {
        val h = buildJsonObject {
            put("id", m0.id()); put("title", m0["name"] ?: JsonPrimitive("")); put("date", m0["lastDate"] ?: JsonPrimitive(""))
            put("sys", m0["grp"] ?: JsonPrimitive("")); put("how", m0["how"] ?: JsonArray(emptyList()))
            put("hard", m0["hard"] ?: JsonNull); put("work", m0["work"] ?: JsonNull); put("cost", m0["cost"] ?: JsonNull); put("used", m0["used"] ?: JsonPrimitive(""))
        }
        HowBody(h, x.id(), t("이 배의 정비 기록"), pv, howBack); return
    }
    val rows = all.sortedWith(compareByDescending<JsonObject> { it.arr("how").size }.thenByDescending { it.s("lastDate") ?: "" })
    rows.forEach { m ->
        val n = m.arr("how").size
        Column(Modifier.fillMaxWidth().clickable { if (n > 0) howOpen(m.id()) }.padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(m.s("name") ?: "", fontSize = 15.5.sp, fontWeight = FontWeight.SemiBold)
                if (n > 0) OChip(I18n.tsub("{n}단계", mapOf("n" to n)))
                Spacer(Modifier.weight(1f))
                Text(m.s("lastDate") ?: "", fontSize = 12.sp, color = LocalSem.current.green)
            }
            Text((nz(m.s("grp"))?.let { t(it) } ?: "") + (if (n > 0) " · " + t("눌러서 절차 보기") else ""), fontSize = 12.sp, color = LocalSem.current.muted)
        }
        HorizontalDivider()
    }
}

// 제품 리뷰 — 적는 화면과 같은 모양 (4.70)
@Composable
private fun ReviewRow(r: JsonObject, boatId: String, on: Boolean, pv: (List<String>, Int) -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val isB = r.s("typ") == "boat"
    val prod = listOf(r.s("maker"), r.s("model")).mapNotNull { nz(it) }.joinToString(" ")
    val title = nz(r.s("title")) ?: nz(prod) ?: (r.s("kind") ?: "")
    val again = boolOf(r["again"])
    Column(Modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth().background(if (on) MaterialTheme.colorScheme.primary.copy(alpha = 0.12f) else Color.Transparent, RoundedCornerShape(10.dp))
            .padding(vertical = 10.dp, horizontal = 6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(Modifier.padding(bottom = 4.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(trIn("review", r.id(), "title", title), fontSize = 15.5.sp, fontWeight = FontWeight.SemiBold)
                if ((numOf(r["stars"]) ?: 0.0) > 0) Text(Oth.rvStarText(r["stars"]), fontSize = 12.5.sp, letterSpacing = 1.sp, color = OldColor.of(0xE8B33C, lookOf(Store.theme.value)))   /* 옛 .rvst */
                if (isB) OChip(t("배"))
            }
            LRow("제품", if (prod.isNotEmpty() && prod != r.s("title")) prod else "")
            LRow("종류", nz(r.s("kind"))?.let { t(it) } ?: "")
            LRow("계통", nz(r.s("sys"))?.let { t(it) } ?: "")
            LRow("연식", if (Pub.truthy(r["year"])) strOf(r["year"]) else "")
            LRow("작성일", nz(r.s("date"))?.take(10) ?: "")
            LRow(if (isB) "승선 기간" else "사용 기간", nz(r.s("used"))?.let { Oth.rvUsedName(it) } ?: "")
            LRow("재구매 의사", if (again == true) t("재구매 의사 있음") else if (again == false) t("재구매 의사 없음") else "")
            val p = r["price"]
            LRow("구입 가격", if (p == null || p is JsonNull) "" else Oth.money(p) + t(nz(r.s("cur")) ?: "원"))
            nz(r.s("text"))?.let {
                LRow(if (isB) "승선 후기" else "사용 후기", " ")
                Para(trIn("review", r.id(), "text", it))
            }
            nz(r.s("bad"))?.let {
                LRow("아쉬운 점", " ")
                Para(trIn("review", r.id(), "bad", it), OldColor.of(0xC9A227, look))
            }
            nz(r.s("note"))?.let {
                LRow("메모", " ")
                Para(trIn("review", r.id(), "note", it))
            }
            val l = Photos.strs(r["photos"])
            PicRow(l) { i -> pv(l, i) }
            BpSocial(boatId, r.id())
        }
        HorizontalDivider()
    }
}

// 보유 장비 · 구성원 — 적은 것(수량 · 등급)이 있으면 그대로 (4.123)
@Composable
private fun GearBody(x: JsonObject) {
    val l = objsOf(x["gear"])
    if (l.isEmpty()) NoneText(t("아직 입력한 내용이 없습니다."))
    l.forEach { g ->
        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(g.s("name") ?: "", fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            if ((numOf(g["qty"]) ?: 1.0) > 1) OChip(strOf(g["qty"]))
        }
    }
}
@Composable
private fun RosterBody(x: JsonObject) {
    val l = objsOf(x["roster"])
    if (l.isEmpty()) NoneText(t("아직 입력한 내용이 없습니다."))
    l.forEach { r ->
        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(r.s("name") ?: "", fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            nz(r.s("rank"))?.let { OChip(t(it)) }
        }
    }
}
// 게시판 — 남이 볼 때도 적은 그대로 (4.123)
@Composable
private fun BoardBody(x: JsonObject, pv: (Pv) -> Unit) {
    objsOf(x["posts"]).forEach { p ->
        val kn = Oth.POST_KINDS.firstOrNull { it.first == p.s("kind") }?.second ?: ""
        Column(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(p.s("title") ?: "", fontSize = 15.5.sp, fontWeight = FontWeight.SemiBold)
                if (kn.isNotEmpty()) OChip(t(kn), if (p.s("kind") == "notice") "notice" else "")
            }
            Text(joinDot(listOf(p.s("byName"), nz(p.s("ts"))?.take(10))), fontSize = 12.sp, color = LocalSem.current.muted)
            if (p.arr("blocks").isNotEmpty()) Blocks(objsOf(p["blocks"]))
            else {
                Para(p.s("body") ?: "")
                val l = Photos.strs(p["photos"])
                PicRow(l, big = true) { i -> pv(Pv(l, i)) }
            }
        }
        HorizontalDivider()
    }
}
// 연락처 — 용도는 그 연락처 바로 위 이름 자리에 (5.36)
@Composable
private fun PhoneBody(x: JsonObject) {
    val uri = LocalUriHandler.current
    val ci = objsOf(x["cinfo"])
    val list = ci.ifEmpty { listOf(buildJsonObject { put("t", "tel"); put("v", x["phone"] ?: JsonPrimitive("")) }) }
    list.forEachIndexed { i, c ->
        val lab = Oth.ciLabName(c)
        Column(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(t(Oth.ciKindName(strOf(c["t"]))) + (if (lab.isEmpty()) "" else " · $lab"), fontSize = 12.sp, color = LocalSem.current.muted)
                if (i == 0 && list.size > 1) OChip(t("대표"), "good")
            }
            val h = Oth.ciHref(c)
            if (h != null) Text(Oth.ciShow(c), fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.clickable { runCatching { uri.openUri(h) } })
            else Text(Oth.ciShow(c), fontWeight = FontWeight.SemiBold)
        }
        HorizontalDivider()
    }
}
