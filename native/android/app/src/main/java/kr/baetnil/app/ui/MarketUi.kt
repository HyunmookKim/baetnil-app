package kr.baetnil.app.ui

import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

/*
 * ★ 커뮤니티 › 중고 장터 — 옛 앱 renderMarket · marketRowsHtml · marketFilter · marketFind · marketForList · setMarketCat ·
 *   marketNotice · marketSafety · openItem · writeItem · itemForm · itemSet · itemPhoto · itemSave · setItemState · delItem · reportItem
 *   그대로 (index.html 39686~40110).
 *   ★ 로그인 없이도 읽는다(4.20). 보기 전용(잠금)이면 쓰는 단추는 안 보인다 (옛 앱 .edt).
 */

private fun mLikeN(m: JsonObject): Int = (m["likeN"] as? JsonPrimitive)?.doubleOrNull?.toInt() ?: 0
private fun mDay10(m: JsonObject?): String = (m?.s("ts") ?: "").take(10)
private fun JsonObject.mWith(k: String, v: JsonElement): JsonObject = JsonObject(this + (k to v))
private fun mFlag(m: JsonObject, k: String): Boolean = Pub.truthy(m[k])
// 목록에 보일 작은 사진. 없으면 원본을 쓴다 (옛 앱 thumbOf — 옛 글은 썸네일이 없다)
private fun thumbOf(o: JsonObject, i: Int = 0): String =
    Photos.strs(o["thumbs"]).getOrNull(i)?.takeIf { it.isNotEmpty() } ?: Photos.strs(o["photos"]).getOrNull(i) ?: ""

// ★ 법으로 정해진 고지. 목록에도, 물건 하나하나에도 보인다 (옛 앱 marketNotice)
@Composable
private fun MarketNotice() {
    val sem = LocalSem.current
    Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp)) {
        HorizontalDivider(color = sem.line)
        Spacer(Modifier.height(10.dp))
        Text(t("뱃일은 거래의 당사자가 아닙니다."), fontWeight = FontWeight.Bold, fontSize = 13.sp, color = sem.muted)
        Text(t("뱃일은 장터 공간만 제공하는 중개자이며, 물건과 거래에 관한 책임은 판매자와 구매자에게 있습니다. 물건 정보와 거래 조건은 반드시 직접 확인해 주세요."),
            fontSize = 13.sp, color = sem.muted)
    }
}
// ★ 선입금이 사기의 거의 전부다. 물건 화면에 늘 붙인다 (옛 앱 marketSafety)
@Composable
private fun MarketSafety() {
    val sem = LocalSem.current
    Column(Modifier.fillMaxWidth().padding(vertical = 10.dp).border(1.dp, sem.amber, RoundedCornerShape(8.dp)).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(t("거래 전에 꼭 확인하세요"), fontWeight = FontWeight.Bold, color = sem.amber)
        Text(Rich.safe(t("· 물건을 보기 전에 <b>선입금하지 마세요</b>. 계약금도 마찬가지입니다.")), fontSize = 14.sp)
        Text(Rich.safe(t("· 배·엔진은 직접 가서 <b>시운전</b>까지 보고 판단하세요.")), fontSize = 14.sp)
        Text(t("· 배는 등록·저당·압류가 남아 있을 수 있습니다. 서류를 확인하세요."), fontSize = 14.sp)
        Text(t("· 시세보다 크게 싸면 한 번 더 의심하세요."), fontSize = 14.sp)
    }
}

// ── 목록 (옛 앱 renderMarket · marketRowsHtml)
@Composable
fun MarketScreen() {
    val scope = rememberCoroutineScope()
    val off by Feat.off.collectAsState()
    val adm by News.admin.collectAsState()
    val lv by Lists.ver.collectAsState()
    val hv by Hide.ver.collectAsState()
    val locked by Store.locked.collectAsState()
    Tr.ver.collectAsState().value
    var cat by remember { mutableStateOf("") }
    var mcc by remember { mutableStateOf("") }; var mrg by remember { mutableStateOf("") }   // ★ 옛 5.69 marketCc · marketRegion — 나라 → 지역 거르기
    var q by remember { mutableStateOf("") }
    var found by remember { mutableStateOf<List<JsonObject>?>(null) }
    var finding by remember { mutableStateOf(false) }
    var err by remember { mutableStateOf("") }
    var open by remember { mutableStateOf<JsonObject?>(null) }
    var write by remember { mutableStateOf<JsonObject?>(null) }
    var writeNew by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        Feat.load()
        if (Feat.on("market")) Market.firstNotice()      // 처음 들어올 때 한 번은 눈으로 읽게 한다
        News.loadAdmin()
        Bans.loadMine()
    }
    LaunchedEffect(lv, off) {
        if (!Feat.on("market") || Lists.fresh("market")) return@LaunchedEffect
        err = ""
        try {
            val r = Market.list(false)
            Lists.set("market", r.rows, r.done)
        } catch (e: Exception) {
            err = I18n.tsub("불러오지 못했습니다: {why}", mapOf("why" to (e.message ?: e.toString())))
        }
    }
    // ── 장터 찾기 (정박지와 같은 길. 장터는 관 자료가 없어 서버가 전부다 — 옛 앱 marketFilter · marketFind)
    LaunchedEffect(q) {
        found = null
        val qq = q.trim()
        if (qq.isEmpty()) {
            finding = false
            return@LaunchedEffect
        }
        delay(350)
        finding = true
        found = try {
            Market.find(Kw.query(qq), 60).filter { Kw.hit(it, qq) }
        } catch (_: Exception) {
            emptyList()
        }
        finding = false
    }

    // 옛 앱 writeItem — 장터에는 머리줄 단추가 없고 떠 있는 「+ 내 물건 팔기」 하나다
    fun startWrite() {
        scope.launch {
            if (!needEdit("장터에 물건을 올리거나 수정합니다.")) return@launch
            if (Auth.user() == null) {
                Say.tell(t("로그인해야 올릴 수 있습니다"))
                return@launch
            }
            if (Bans.me != null) {
                Say.tell(Bans.notice())
                return@launch
            }
            writeNew = true
        }
    }
    // 옛 앱 fabActs: comSub === 'market' → [['+ 내 물건 팔기', 'writeItem()']] (보기 전용이면 없다)
    FabActs(if (!locked && Feat.on("market")) listOf("+ 내 물건 팔기" to { startWrite() }) else emptyList())

    Column(Modifier.fillMaxSize()) {
        if (!Feat.on("market")) {
            Column(Modifier.padding(16.dp)) {
                Text(Feat.closedTitle("market"), fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(12.dp))
                Text(Feat.closedBody(), color = LocalSem.current.muted)
            }
            return@Column
        }
        val got = Lists.fresh("market") || Lists.rows("market").isNotEmpty()
        val canMod = adm != null && News.isAdmin("postDel")
        val list = remember(lv, hv) { Hide.filterMuted(Lists.rows("market")) }
        // 받아 둔 것 + 서버에서 찾은 것 (옛 앱 marketForList)
        val rows = remember(list, found, cat, q, adm, mcc, mrg) {
            val f = found ?: emptyList()
            val have = list.map { it.s("id") }.toSet()
            (if (f.isEmpty()) list else list + f.filter { it.s("id") !in have })
                .filter { !Market.isHidden(it) || canMod }
                .filter { cat.isEmpty() || it.s("cat") == cat }
                .filter { Place.match(it, mcc, mrg) }
                .filter { Market.match(it, q) }
                // 판 물건은 뒤로 보낸다. 아직 살 수 있는 것이 먼저다
                .sortedWith(compareBy<JsonObject> { if (it.s("state") == "done") 1 else 0 }.thenByDescending { it.s("ts") ?: "" })
        }
        // ★ 4.79 — 목록도 옮긴다. 물건 이름이 남의 말이면 고를 수가 없다
        LaunchedEffect(rows) { Tr.listAuto("market", rows) { m -> (m.s("title") ?: "") + " " + (m.s("text") ?: "") } }
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 88.dp)) {   // 옛 body.hasfab
            item("chips") {
                Column {
                    Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 2.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        OldFilter(cat.isEmpty(), { cat = "" }, { Text(t("전체")) })
                        Market.CATS.forEach { c -> OldFilter(cat == c.v, { cat = c.v }, { Text(t(c.name)) }) }
                    }
                    // ★ 옛 5.69 placeBar — 나라 띠 → (나라를 고르면) 그 나라 지역 띠. 글이 있는 나라·지역만
                    val pcs = Place.ccsIn(list)
                    if (pcs.isNotEmpty()) Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 2.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        OldFilter(mcc.isEmpty(), { mcc = ""; mrg = "" }, { Text(t("전체")) })
                        pcs.forEach { c -> OldFilter(mcc == c, { mcc = c; mrg = "" }, { Text(Cc.name(c)) }) }
                    }
                    val prs = if (mcc.isEmpty()) emptyList() else Place.regionsIn(list, mcc)
                    if (prs.isNotEmpty()) Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 2.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        OldFilter(mrg.isEmpty(), { mrg = "" }, { Text(t("전 지역")) })
                        prs.forEach { (v, nm) -> OldFilter(mrg == v, { mrg = v }, { Text(nm) }) }
                    }
                    Box(Modifier.padding(horizontal = 14.dp, vertical = 8.dp)) { SearchBox(t("물건 이름 · 내용으로 찾기"), q) { q = it } }
                }
            }
            if (q.trim().isNotEmpty() && finding) item("busy") { Box(Modifier.padding(horizontal = 14.dp)) { NoneText(t("서버에서도 검색하는 중…")) } }
            when {
                err.isNotEmpty() && !got -> item("err") { Box(Modifier.padding(horizontal = 14.dp)) { NoneText(err) } }
                !got -> item("loading") { Box(Modifier.padding(horizontal = 14.dp)) { NoneText(t("불러오는 중…")) } }
                rows.isEmpty() -> item("empty") {
                    val s = if (q.isNotEmpty()) (if (finding) "" else t("검색된 물건이 없습니다. 물건 이름과 올린 사람으로 검색합니다."))
                        else t("아직 올라온 물건이 없습니다.")
                    if (s.isNotEmpty()) Box(Modifier.padding(horizontal = 14.dp)) { NoneText(s) }
                }
                else -> items(rows, key = { "m_" + (it.s("id") ?: "") }) { m ->
                    MarketRow(m) { open = m }
                    HorizontalDivider()
                }
            }
            if (got) item("foot") { ListFoot("market", { scope.launch { Market.more() } }) }
            item("notice") { MarketNotice() }
        }
    }
    open?.let { m ->
        MarketOpen(m, onClose = { open = null }, onEdit = { write = it })
    }
    if (writeNew) MarketWrite(null, onClose = { writeNew = false }) { saved ->
        writeNew = false
        open = saved
    }
    write?.let { m ->
        MarketWrite(m, onClose = { write = null }) { saved ->
            write = null
            open = saved
        }
    }
}

// 물건 한 줄 (옛 앱 marketRowsHtml 의 .fleet)
@Composable
private fun MarketRow(m: JsonObject, onOpen: () -> Unit) {
    val sem = LocalSem.current
    val id = m.s("id") ?: ""
    // ★ 56픽셀 자리에 원본을 내려받지 않는다
    val tsrc = thumbOf(m, 0)
    // 옛 .fleet{padding:11px 12px; gap 8} · .fname{14.5px; 700; #dfe8f2} · .fsub{12px; #8a97a8} · 값은 굵게 #dfe8f2
    val look = lookOf(Store.theme.collectAsState().value)
    Row(Modifier.fillMaxWidth().clickable(onClick = onOpen).padding(horizontal = 12.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (tsrc.isNotEmpty()) PhotoImg(tsrc, Modifier.size(56.dp).clip(RoundedCornerShape(8.dp)), want = 160)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                if (Market.isHidden(m)) OChip(t("숨김"), "notice")
                val st = m.s("state") ?: ""
                if (st.isNotEmpty() && st != "sale") OChip(Market.stateName(st), if (st == "done") "late" else "notice")
                Text(Tr.row("market", id, "title", m.s("title")).ifEmpty { t("제목 없음") }, fontWeight = FontWeight.Bold, maxLines = 2,
                    overflow = TextOverflow.Ellipsis, fontSize = 14.5.sp, color = OldColor.of(0xDFE8F2, look))
            }
            Text(buildAnnotatedString {
                pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold, color = OldColor.of(0xDFE8F2, look)))
                append(Market.priceText(m).ifEmpty { t("가격 미정") })
                pop()
                append(" · " + Market.catName(m.s("cat")))
                Place.text(m).takeIf { it.isNotEmpty() }?.let { append(" · " + it) }      // 옛 5.69 placeText
                append(" · " + mDay10(m))
            }, fontSize = 12.sp, color = OldColor.of(0x8A97A8, look))
        }
    }
}

// ── 물건 하나 (옛 앱 openItem)
@Composable
private fun MarketOpen(m0: JsonObject, onClose: () -> Unit, onEdit: (JsonObject) -> Unit) {
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    val locked by Store.locked.collectAsState()
    News.admin.collectAsState().value
    Like.ver.collectAsState().value
    Tr.ver.collectAsState().value
    val id = m0.s("id") ?: ""
    var m by remember(id) { mutableStateOf(m0) }
    var menu by remember { mutableStateOf(false) }
    var report by remember { mutableStateOf(false) }
    var view by remember { mutableStateOf<Int?>(null) }
    val lv by Lists.ver.collectAsState()
    LaunchedEffect(lv) { Lists.rows("market").firstOrNull { it.s("id") == id }?.let { m = it } }
    val mine = Market.canEdit(m)
    val tv = Tr.view("market", id)
    val photos = Photos.strs(m["photos"])

    fun delItem() = scope.launch {
        if (!needEdit("장터 글을 삭제합니다.")) return@launch
        if (!Market.canDel(m)) {
            Say.tell(t("작성자와 운영자만 삭제할 수 있습니다"))
            return@launch
        }
        if (!Say.ask(I18n.tsub("'{name}' 을 지울까요?", mapOf("name" to (m.s("title") ?: ""))) + "\n\n" + t("되돌릴 수 없습니다."), ok = t("삭제"), warn = true)) return@launch
        try {
            Market.del(id)
            Photos.drop(Photos.urlsOf(m))
            onClose()
        } catch (e: Exception) {
            Say.tell(t("삭제하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        }
    }
    fun reportUI() {
        val me = Me.uid()
        if (me.isEmpty()) {
            Say.tell(t("신고하려면 로그인이 필요합니다"))
            return
        }
        if ((m["reports"] as? JsonObject)?.get(me) != null) {
            Say.tell(t("이미 신고하신 글입니다"))
            return
        }
        report = true
    }
    // 팔렸는지 표시 — 올린 사람만 (옛 앱 setItemState)
    fun setState(st: String) = scope.launch {
        if (!Market.canEdit(m)) {
            Say.tell(t("작성자만 변경할 수 있습니다"))
            return@launch
        }
        try {
            Market.edit(id, buildJsonObject { put("state", st) })
            m = m.mWith("state", JsonPrimitive(st))
        } catch (e: Exception) {
            Say.tell(t("변경하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        }
    }
    // 화면을 먼저 바꾼다 (옛 앱 toggleLike)
    fun likeUI() = scope.launch {
        if (Me.needLogin("로그인해야 누를 수 있습니다")) return@launch
        val was = Like.on("market", id)
        val before = mLikeN(m)
        m = m.mWith("likeN", JsonPrimitive(maxOf(0, before + if (was) -1 else 1)))
        Like.mark("market", id, !was)
        try {
            Like.set("market", id, !was)
        } catch (e: Exception) {
            m = m.mWith("likeN", JsonPrimitive(before))
            Like.mark("market", id, was)
            Say.tell(t("반영하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        }
    }

    // ★ 4.122 — 신고·지우기는 [⋯] 안으로 (보기 전용이면 지우기는 뺀다 — 옛 앱 actSet edit)
    data class Act(val name: String, val warn: Boolean, val run: () -> Unit)
    val acts = listOfNotNull(
        Act("신고", false) { reportUI() },
        if (Market.canDel(m) && !locked) Act("삭제", true) { delItem() } else null
    )
    FullPane(Tr.pick(tv, "title", m.s("title")), onClose, right = {
        if (acts.size == 1) TextButton(acts[0].run) { Text(t(acts[0].name), color = if (acts[0].warn) sem.red else MaterialTheme.colorScheme.primary) }
        else Box {
            IconButton({ menu = true }) { Icon(Icons.Outlined.MoreHoriz, contentDescription = null) }
            DropdownMenu(menu, { menu = false }) {
                acts.forEach { a -> DropdownMenuItem({ Text(t(a.name), color = if (a.warn) sem.red else MaterialTheme.colorScheme.onSurface) }, {
                    menu = false
                    a.run()
                }) }
            }
        }
    }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 14.dp)) {
            // 옛 .postmeta{padding:10px 14px; #8a97a8; 12.5px; border-bottom #12283e}
            val mlook = lookOf(Store.theme.collectAsState().value)
            Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                val st = m.s("state") ?: ""
                if (st.isNotEmpty() && st != "sale") OChip(Market.stateName(st), if (st == "done") "late" else "notice")
                OChip(Market.catName(m.s("cat")))
                Place.text(m).takeIf { it.isNotEmpty() }?.let { OChip(it) }
                Text((m.s("byName") ?: "") + " · " + mDay10(m), fontSize = 12.5.sp, color = OldColor.of(0x8A97A8, mlook), modifier = Modifier.weight(1f))
                if (mine && !locked) PlainButton({ onEdit(m) }) { Text(t("수정")) }
            }
            HorizontalDivider(color = OldColor.of(0x12283E, mlook))
            TrBar("market", id, (m.s("title") ?: "") + " " + (m.s("note") ?: ""))
            if (Market.isHidden(m)) Text(t("신고가 누적되어 목록에서 숨겨진 글입니다."), color = OldColor.of(0xE9A79E, lookOf(Store.theme.value)), fontSize = 12.5.sp, lineHeight = 1.65.em,   /* 옛 .hwarn */ modifier = Modifier.padding(vertical = 6.dp))
            MRow(t("가격")) { Text(Market.priceText(m).ifEmpty { t("가격 미정") }, fontWeight = FontWeight.Bold, fontSize = 18.sp) }
            m.s("year")?.takeIf { it.isNotEmpty() }?.let { v -> MRow(t("연식")) { Text(v, fontWeight = FontWeight.Bold) } }
            m.s("hours")?.takeIf { it.isNotEmpty() }?.let { v ->
                MRow(t("사용 시간")) { Text(v + (if (I18n.lang() == "ru" || I18n.lang() == "en") " " else "") + t("시간"), fontWeight = FontWeight.Bold) }
            }
            m.s("place")?.takeIf { it.isNotEmpty() }?.let { v -> MRow(t("위치")) { Text(v, fontWeight = FontWeight.Bold) } }
            m.s("contact")?.takeIf { it.isNotEmpty() }?.let { v -> MRow(t("연락")) { Text(v, fontWeight = FontWeight.Bold) } }
            photos.forEachIndexed { i, u ->
                PhotoImg(u, Modifier.fillMaxWidth().padding(vertical = 6.dp).clip(RoundedCornerShape(8.dp)).clickable { view = i }, want = 1600, crop = false)
            }
            m.s("note")?.takeIf { it.isNotEmpty() }?.let { note ->
                Text(t("설명"), fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 12.dp, bottom = 4.dp))
                Text(Tr.pick(tv, "note", note), fontSize = 15.sp)
            }
            if (mine && !locked) {
                Row(Modifier.fillMaxWidth().padding(vertical = 10.dp).horizontalScroll(rememberScrollState()),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(t("상태"), color = sem.muted, modifier = Modifier.width(72.dp))
                    val cur = m.s("state")?.ifEmpty { null } ?: "sale"
                    Market.STATES.forEach { s2 -> OldFilter(cur == s2.v, { setState(s2.v) }, { Text(t(s2.name)) }) }
                }
            }
            MarketSafety()
            Row(Modifier.padding(vertical = 12.dp)) {
                val on = Like.on("market", id)
                PlainButton({ likeUI() }) { Text(Like.text("market", id, mLikeN(m).toDouble()), color = if (on) sem.green else MaterialTheme.colorScheme.onSurface) }
            }
            MarketNotice()
            Spacer(Modifier.height(30.dp))
        }
    }
    view?.let { PhotoViewer(photos, it) { view = null } }
    if (report) MarketReport(onClose = { report = false }) { why ->
        report = false
        val me = Me.uid()
        val next = (m["reports"] as? JsonObject ?: JsonObject(emptyMap())).toMutableMap()
        next[me] = JsonPrimitive(why)
        val n = next.size
        val patch = buildJsonObject {
            put("reports", JsonObject(next))
            put("reportN", n)
            put("hidden", n >= Market.HIDE_AT)
        }
        scope.launch {
            try {
                Market.edit(id, patch)
                m = JsonObject(m + patch)
                Say.tell(t("신고했습니다"), kind = "good")
            } catch (e: Exception) {
                Say.tell(t("신고하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
            }
        }
    }
}

// 이름표 + 값 한 줄 (옛 앱 .mrrow · .mrlbl)
@Composable
private fun MRow(label: String, value: @Composable () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = LocalSem.current.muted, modifier = Modifier.width(80.dp))
        Box(Modifier.weight(1f)) { value() }
    }
}

// ── 물건 신고 (옛 앱 reportItem — 사유 하나만 고른다)
@Composable
private fun MarketReport(onClose: () -> Unit, onOk: (String) -> Unit) {
    var why by remember { mutableStateOf(Report.REASONS.first().v) }
    FullPane(t("물건 신고"), onClose, right = { TextButton({ onOk(why) }) { Text(t("신고")) } }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(t("무엇이 잘못됐나요?"), color = LocalSem.current.muted)
            PickField("사유", Report.REASONS.map { Opt(it.v, it.name, it.sub) }, why) { why = it }
        }
    }
}

// ── 올리기 · 고치기 (옛 앱 writeItem · itemForm · itemSet · itemPhoto · itemSave)
@Composable
private fun MarketWrite(m: JsonObject?, onClose: () -> Unit, onSaved: (JsonObject) -> Unit) {
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    var title by remember { mutableStateOf(m?.s("title") ?: "") }
    var cat by remember { mutableStateOf(m?.s("cat")?.ifEmpty { null } ?: "etc") }
    var price by remember { mutableStateOf(m?.let { (it["price"] as? JsonPrimitive)?.doubleOrNull?.takeIf { p -> p > 0 }?.let { p -> Oth.jsNum(p) } } ?: "") }
    var free by remember { mutableStateOf(m?.let { mFlag(it, "free") } ?: false) }
    var offer by remember { mutableStateOf(m?.let { mFlag(it, "offer") } ?: false) }
    var year by remember { mutableStateOf(m?.s("year") ?: "") }
    var hours by remember { mutableStateOf(m?.s("hours") ?: "") }
    var place by remember { mutableStateOf(m?.s("place") ?: "") }
    var contact by remember { mutableStateOf(m?.s("contact") ?: "") }
    var note by remember { mutableStateOf(m?.s("note") ?: "") }
    var photos by remember { mutableStateOf(m?.let { Photos.strs(it["photos"]) } ?: emptyList()) }
    var errTitle by remember { mutableStateOf("") }
    var errPrice by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var photoMenu by remember { mutableStateOf(false) }
    // ★ 4.102 — 올릴 때 그 사람 나라의 화폐 단위를 함께 담는다. 안 담으면 볼 때 알 길이 없다
    // ★ 옛 5.69 — 나라 → 지역. 새 글은 배의 나라·지역, 옛 글은 그 글에 적힌 것(없으면 지역으로 나라를 안다)
    var mcc by remember { mutableStateOf(if (m != null) Place.cc(m) else Place.defaultCc()) }
    var mrg by remember { mutableStateOf(if (m != null) (m.s("region") ?: "") else Place.defaultRegion(Place.defaultCc(), Store.boatNowOrNull())) }
    var cur by remember { mutableStateOf(if (m != null) (m["cur"] as? JsonPrimitive)?.takeIf { it.isString }?.content else Gear.curNow()) }
    val pk = rememberPicker(true) { files ->
        resizeEach(files) { url -> photos = (photos + url).take(5) }
    }
    val big = LocalTextStyle.current.copy(fontSize = 16.sp)

    fun save() {
        if (busy) return
        val tt = title.trim()
        if (tt.isEmpty()) {
            errTitle = t("제목을 넣어 주세요")
            return
        }
        if (!free && !offer && !((price.toDoubleOrNull() ?: 0.0) > 0)) {
            errPrice = t("가격을 입력해 주세요.\n\n무료로 나눔하시거나 가격을 정하지 않으셨다면\n[무료 나눔] 또는 [가격 제안 받기]를 눌러 주세요.")
            return
        }
        // ★ 이 화면은 openForm 을 안 쓴다 — 여기서 거른다
        if (!Pub.badOk(listOf(tt, note, place))) return
        busy = true
        scope.launch {
            val nm = m?.s("byName") ?: Me.name()
            val (cc2, region) = Place.clean(mcc, mrg)
            // 사진은 창고로 보내고 주소만 문서에 남긴다
            val st = Photos.store(photos.take(5))
            if (!st.ok) {
                Say.tell(Photos.shortMsg(st.dropped, "한 글"))
                busy = false
                return@launch
            }
            val body = buildJsonObject {
                put("id", m?.s("id") ?: Market.newId())
                put("title", tt)
                put("cat", cat.ifEmpty { "etc" })
                put("state", m?.s("state")?.ifEmpty { null } ?: "sale")
                put("price", if (free || offer) 0.0 else (price.toDoubleOrNull() ?: 0.0))
                put("free", free)
                put("offer", offer)
                put("year", year.trim())
                put("hours", hours.trim())
                put("place", place.trim())
                put("contact", contact.trim())
                put("note", note.trim())
                put("photos", JsonArray(st.photos.map { JsonPrimitive(it) }))
                put("thumbs", JsonArray(st.thumbs.map { JsonPrimitive(it) }))
                put("likeN", if (m != null) mLikeN(m) else 0)
                put("cc", cc2); put("region", region)
                put("by", m?.s("by") ?: Me.uid())
                put("byName", nm)
                put("ts", m?.s("ts") ?: News.isoNow())
                put("reports", m?.get("reports") as? JsonObject ?: JsonObject(emptyMap()))
                put("reportN", (m?.get("reportN") as? JsonPrimitive)?.doubleOrNull?.toInt() ?: 0)
                put("hidden", m?.let { Market.isHidden(it) } ?: false)
                put("cur", cur ?: Gear.curNow())
                // ★ 찾기용 조각. 이것이 없으면 서버에서 영영 안 찾힌다 (옛 5.69 — 나라·지역 이름으로)
                put("kw", JsonArray(Kw.of(tt, nm, Place.text(JsonObject(mapOf("cc" to JsonPrimitive(cc2), "region" to JsonPrimitive(region))))).map { JsonPrimitive(it) }))
            }
            try {
                Market.put(body)
                onSaved(body)
            } catch (e: Exception) {
                Say.tell(t("올리지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
            }
            busy = false
        }
    }

    FullPane(t(if (m != null) "물건 수정" else "판매 글 올리기"), onClose, right = {
        TextButton({ save() }, enabled = !busy) { Text(t("올리기")) }
    }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(t("올린 글은 누구나 볼 수 있습니다. 이름·연락처를 입력하시면 함께 공개됩니다. 올린 뒤에도 직접 삭제할 수 있습니다."),
                fontSize = 13.sp, color = sem.muted, modifier = Modifier.padding(top = 8.dp))
            OutlinedTextField(title, {
                title = it
                errTitle = ""
            }, Modifier.fillMaxWidth(), label = { Text(t("제목")) }, placeholder = { Text(t("예: 야마하 9.9마력 선외기")) }, singleLine = true,
                isError = errTitle.isNotEmpty(), supportingText = if (errTitle.isNotEmpty()) ({ Text(errTitle) }) else null, textStyle = big, shape = OldFieldShape, colors = oldFieldColors())
            Text(t("품목"), color = sem.muted, fontSize = 13.sp)
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Market.CATS.forEach { c -> OldFilter(cat == c.v, { cat = c.v }, { Text(t(c.name)) }) }
            }
            // 옛 itemSetCc — 나라를 바꾸면 지역은 그 나라 것으로 새로 고른다. 돈 단위도 그 나라 것으로
            PickField("국가", Cc.options(Store.cc()).map { Opt(it.first, it.second, tr = false) }, mcc) { v ->
                mcc = v; mrg = Place.defaultRegion(v, Store.boatNowOrNull()); cur = if (v.isNotEmpty()) Gear.curForCc(v) else Gear.curNow() }
            if (Place.regions(mcc).isNotEmpty())
                PickField("지역", Place.regions(mcc).map { Opt(it.first, it.second, tr = false) }, mrg) { mrg = it }
            OutlinedTextField(if (free || offer) "" else price, {
                price = it.filter { ch -> ch.isDigit() || ch == '.' }
                errPrice = ""
            }, Modifier.fillMaxWidth(), label = { Text(t("가격")) }, placeholder = { Text(t("숫자만")) }, singleLine = true, enabled = !(free || offer),
                suffix = { Text(if (mcc.isNotEmpty()) Gear.curForCc(mcc) else Gear.curNow()) }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                isError = errPrice.isNotEmpty(), supportingText = if (errPrice.isNotEmpty()) ({ Text(errPrice) }) else null, textStyle = big, shape = OldFieldShape, colors = oldFieldColors())
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                // 무료 나눔과 가격 제안은 같이 켤 수 없다
                OldFilter(free, {
                    free = !free
                    if (free) offer = false
                    errPrice = ""
                }, { Text(t("무료 나눔")) })
                OldFilter(offer, {
                    offer = !offer
                    if (offer) free = false
                    errPrice = ""
                }, { Text(t("가격 제안 받기")) })
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedTextField(year, { year = it.filter { ch -> ch.isDigit() } }, Modifier.weight(1f), label = { Text(t("연식")) },
                    placeholder = { Text(t("예: 2015")) }, singleLine = true, suffix = { Text(t("년")) },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), textStyle = big, shape = OldFieldShape, colors = oldFieldColors())
                OutlinedTextField(hours, { hours = it.filter { ch -> ch.isDigit() || ch == '.' } }, Modifier.weight(1f), label = { Text(t("사용 시간")) },
                    placeholder = { Text(t("예: 450")) }, singleLine = true, suffix = { Text("h") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), textStyle = big, shape = OldFieldShape, colors = oldFieldColors())
            }
            Text(t("배와 엔진은 연식과 사용 시간이 가격을 좌우합니다. 아는 만큼 입력해 주세요."), fontSize = 13.sp, color = sem.muted)
            OutlinedTextField(place, { place = it }, Modifier.fillMaxWidth(), label = { Text(t("위치")) }, placeholder = { Text(t("예: 여수 원형마리나")) },
                singleLine = true, textStyle = big, shape = OldFieldShape, colors = oldFieldColors())
            OutlinedTextField(contact, { contact = it }, Modifier.fillMaxWidth(), label = { Text(t("연락")) },
                placeholder = { Text(t("예: 010-0000-0000 / 게시판 쪽지")) }, singleLine = true, textStyle = big, shape = OldFieldShape, colors = oldFieldColors())
            OutlinedTextField(note, { note = it }, Modifier.fillMaxWidth(), label = { Text(t("설명")) }, minLines = 5,
                placeholder = { Text(t("상태·수리 이력·구성품 등을 입력해 주세요")) }, textStyle = big, shape = OldFieldShape, colors = oldFieldColors())
            Box {
                PlainButton({ photoMenu = true }) { Text(I18n.tsub("+ 사진 추가 ({n}장)", mapOf("n" to photos.size))) }
                DropdownMenu(photoMenu, { photoMenu = false }) {
                    DropdownMenuItem({ Text(t("촬영")) }, {
                        photoMenu = false
                        pk.cam()
                    })
                    DropdownMenuItem({ Text(t("앨범")) }, {
                        photoMenu = false
                        pk.album()
                    })
                }
            }
            if (busy) Text(t("사진 업로드 중…"), fontSize = 13.sp, color = sem.muted)
            MarketSafety()
            Spacer(Modifier.height(30.dp))
        }
    }
}
