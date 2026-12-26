package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.util.Base64
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t
import java.io.ByteArrayOutputStream

/*
 * ★ 커뮤니티 › 게시판 — 옛 앱 renderTalk · talkRow · talkFilterUI · talkFind · setTalkSort · setTalkKind · setTalkRegion ·
 *   listFoot · writeTalk · openTalk · rideHead · writeTalkComment · delTalkComment · reportTalk · delTalk · toggleLike ·
 *   talkPickRecord · recPickTake · talkRecordBlocks · talkRecordText · boatLine · loaText · pinShot 그대로 (index.html 21640~22680).
 *   ★ 로그인 없이도 읽는다(4.20). 쓰는 것(글·댓글·좋아요·신고)은 Me.needLogin 이 막는다.
 *   ★ 보기 전용(잠금)이면 쓰는 단추는 안 보인다 (옛 앱 body.locked .edt).
 */

private val REP_LABEL = mapOf("open" to "고장", "progress" to "진행중", "done" to "완료")    // 옛 앱 RP_LABEL
private val UNIT_LABEL = mapOf("d" to "일", "w" to "주", "m" to "개월")                    // 옛 앱 UNIT_LABEL

private fun likeN(po: JsonObject): Int = (po["likeN"] as? JsonPrimitive)?.doubleOrNull?.toInt() ?: 0
private fun cmtCount(po: JsonObject): Int = po.arr("comments").size + ((po["cmtN"] as? JsonPrimitive)?.doubleOrNull?.toInt() ?: 0)
private fun day10(po: JsonObject?): String = (po?.s("ts") ?: "").take(10)
private fun JsonObject.with(k: String, v: JsonElement): JsonObject = JsonObject(this + (k to v))

// ── 목록 (옛 앱 renderTalk)
@Composable
fun TalkScreen() {
    val scope = rememberCoroutineScope()
    val off by Feat.off.collectAsState()
    val adm by News.admin.collectAsState()
    val lv by Lists.ver.collectAsState()
    val hv by Hide.ver.collectAsState()
    val sort by Talk.sort.collectAsState()
    val locked by Store.locked.collectAsState()
    Tr.ver.collectAsState().value
    var kind by remember { mutableStateOf("") }
    var region by remember { mutableStateOf("") }
    var tcc by remember { mutableStateOf("") }      // ★ 옛 5.69 talkCc — 나라 ('' 는 전체). 지역은 나라를 고른 뒤에 고른다
    var q by remember { mutableStateOf("") }
    var found by remember { mutableStateOf<List<JsonObject>?>(null) }
    var finding by remember { mutableStateOf(false) }
    var err by remember { mutableStateOf("") }
    var open by remember { mutableStateOf<JsonObject?>(null) }
    var write by remember { mutableStateOf<JsonObject?>(null) }
    var writeNew by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        Feat.load()
        News.loadAdmin()
        Bans.loadMine()
    }
    // 받아 둔 것이 낡았으면 처음부터 받는다 (옛 앱 listFresh · listSet)
    LaunchedEffect(lv, sort, off) {
        if (!Feat.on("talk") || Lists.fresh("talk")) return@LaunchedEffect
        err = ""
        try {
            val r = Talk.list(false, sort)
            Lists.set("talk", r.rows, r.done)
        } catch (e: Exception) {
            err = I18n.tsub("불러오지 못했습니다: {why}", mapOf("why" to (e.message ?: e.toString())))
        }
    }
    // 한 글자 칠 때마다 서버에 물어보면 돈이 샌다. 손을 멈추면 그때 물어본다 (옛 앱 talkFilterUI · talkFind)
    LaunchedEffect(q) {
        val qq = q.trim()
        if (qq.isEmpty()) {
            found = null
            finding = false
            return@LaunchedEffect
        }
        delay(350)
        finding = true
        found = try {
            Talk.find(Kw.query(qq), 60).filter { Kw.hit(it, qq) }.sortedByDescending { it.s("ts") ?: "" }
        } catch (_: Exception) {
            emptyList()
        }
        finding = false
    }

    // 옛 앱 writeTalk — 머리줄 「글쓰기」 와 떠 있는 「+ 글쓰기」 가 같은 일을 한다
    fun startWrite() {
        scope.launch {
            if (!needEdit("커뮤니티에 글을 씁니다.")) return@launch
            if (Me.needLogin("로그인해야 글을 쓸 수 있습니다")) return@launch
            if (Bans.me != null) {
                Say.tell(Bans.notice())
                return@launch
            }
            writeNew = true
        }
    }
    // 옛 앱 fabActs: comSub === 'talk' → [['+ 글쓰기', 'writeTalk()']] (보기 전용이면 없다)
    FabActs(if (!locked && Feat.on("talk")) listOf("+ 글쓰기" to { startWrite() }) else emptyList())

    Column(Modifier.fillMaxSize()) {
        if (!Feat.on("talk")) {
            Column(Modifier.padding(16.dp)) {
                Text(Feat.closedTitle("talk"), fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(12.dp))
                Text(Feat.closedBody(), color = LocalSem.current.muted)
            }
            return@Column
        }
        val got = Lists.fresh("talk") || Lists.rows("talk").isNotEmpty()
        val canMod = adm != null && News.isAdmin("postDel")
        val all = remember(lv, hv) { Hide.filterMuted(Lists.rows("talk")) }
        val rows = remember(all, kind, region, tcc, adm) {
            all.filter { !Talk.isHidden(it) || canMod }
                .filter { kind.isEmpty() || it.s("kind") == kind }
                .filter { Place.match(it, tcc, region) }
        }
        // ★ 4.79 — 목록도 옮긴다. 제목만 보고 뭘 열지 고르는 것이라 여기가 먼저다
        LaunchedEffect(rows) { Tr.listAuto("community", rows) { po -> (po.s("title") ?: "") + " " + (po.s("text") ?: "") } }
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 88.dp)) {   // 옛 body.hasfab — 「+」 가 맨 아래 줄을 가리지 않게
            item("q") {
                Box(Modifier.padding(horizontal = 14.dp, vertical = 8.dp)) { SearchBox(t("제목 · 올린 사람으로 찾기"), q) { q = it } }
            }
            if (q.trim().isNotEmpty()) {
                // 찾는 중이면 찾은 것만 보여 준다 (말머리·지역·정렬은 찾을 때 뜻이 없다)
                val f = (found ?: emptyList()).filter { !Talk.isHidden(it) || canMod }
                when {
                    finding || found == null -> item("finding") { Box(Modifier.padding(horizontal = 14.dp)) { NoneText(t("찾는 중…")) } }
                    f.isEmpty() -> item("none") {
                        Box(Modifier.padding(horizontal = 14.dp)) {
                            NoneText(I18n.tsub("'{q}' 로 찾은 글이 없습니다.", mapOf("q" to q.trim())) + "\n\n" + t("제목과 올린 사람 이름에서 찾습니다. 글 내용은 찾지 않습니다."))
                        }
                    }
                    else -> items(f, key = { "f_" + (it.s("id") ?: "") }) { po ->
                        TalkRow(po) { open = po }
                        HorizontalDivider()
                    }
                }
                return@LazyColumn
            }
            item("chips") {
                Column {
                    Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 2.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        OldFilter(kind.isEmpty(), { kind = "" }, { Text(t("전체")) })
                        Talk.KINDS.forEach { k -> OldFilter(kind == k.v, { kind = k.v }, { Text(t(k.name)) }) }
                    }
                    // ★ 옛 5.69 placeBar — 나라 띠 → (나라를 고르면) 그 나라 지역 띠. 글이 있는 나라·지역만 올린다
                    val pcs = remember(all) { Place.ccsIn(all) }
                    if (pcs.isNotEmpty()) Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 2.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        OldFilter(tcc.isEmpty(), { tcc = ""; region = "" }, { Text(t("전체")) })
                        pcs.forEach { c -> OldFilter(tcc == c, { tcc = c; region = "" }, { Text(Cc.name(c)) }) }
                    }
                    val prs = remember(all, tcc) { if (tcc.isEmpty()) emptyList() else Place.regionsIn(all, tcc) }
                    if (prs.isNotEmpty()) Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 2.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        OldFilter(region.isEmpty(), { region = "" }, { Text(t("전 지역")) })
                        prs.forEach { (v, nm) -> OldFilter(region == v, { region = v }, { Text(nm) }) }
                    }
                    Row(Modifier.padding(horizontal = 12.dp, vertical = 2.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        // 줄 세우기가 바뀌면 받아 둔 것은 못 쓴다 (옛 앱 setTalkSort)
                        OldFilter(sort == "ts", {
                            Talk.sort.value = "ts"
                            Lists.drop("talk")
                        }, { Text(t("최신순")) })
                        OldFilter(sort == "likeN", {
                            Talk.sort.value = "likeN"
                            Lists.drop("talk")
                        }, { Text(t("도움이 된 순")) })
                    }
                    if (sort == "likeN") Text(t("「도움됐어요」를 많이 받은 순서입니다. 아주 오래된 글은 여기에 표시되지 않을 수 있습니다."),
                        fontSize = 13.sp, color = LocalSem.current.muted, modifier = Modifier.padding(horizontal = 14.dp, vertical = 6.dp))
                    if (!locked) Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), horizontalArrangement = Arrangement.End) {
                        OkButton({ startWrite() }) { Text(t("글쓰기")) }
                    }
                }
            }
            when {
                err.isNotEmpty() && !got -> item("err") { Box(Modifier.padding(horizontal = 14.dp)) { NoneText(err) } }
                !got -> item("loading") { Box(Modifier.padding(horizontal = 14.dp)) { NoneText(t("불러오는 중…")) } }
                rows.isEmpty() -> item("empty") { Box(Modifier.padding(horizontal = 14.dp)) { NoneText(t("아직 글이 없습니다. 첫 글을 써 보세요.")) } }
                else -> items(rows, key = { "t_" + (it.s("id") ?: "") }) { po ->
                    TalkRow(po) { open = po }
                    HorizontalDivider()
                }
            }
            if (got) item("foot") { ListFoot("talk", { scope.launch { Talk.more() } }) }
        }
    }
    open?.let { po ->
        TalkOpen(po, onClose = { open = null }, onEdit = { write = it })
    }
    if (writeNew) TalkWrite(null, onClose = { writeNew = false }) { saved ->
        writeNew = false
        open = saved
    }
    write?.let { po ->
        TalkWrite(po, onClose = { write = null }, onDeleted = {
            write = null
            open = null
        }) { saved ->
            write = null
            open = saved
        }
    }
}

// 목록 아래에 붙는 줄 — 한 곳에서만 만든다 (옛 앱 listFoot)
@Composable
fun ListFoot(k: String, more: () -> Unit) {
    if (Lists.done(k)) {
        Row(Modifier.fillMaxWidth().padding(12.dp), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
            Text(t("여기까지입니다 ·"), color = LocalSem.current.muted)
            TextButton({ Lists.drop(k) }) { Text(t("새로고침")) }
        }
    } else {
        Row(Modifier.fillMaxWidth().padding(12.dp), horizontalArrangement = Arrangement.Center) {
            PlainButton(more) { Text(t("더 불러오기")) }
            Spacer(Modifier.width(8.dp))
            PlainButton({ Lists.drop(k) }) { Text(t("새로고침")) }
        }
    }
}

// ★ 글 한 줄 — 목록과 찾은 결과가 같은 모양이어야 한다. 한 군데서 그린다 (옛 앱 talkRow)
@Composable
private fun TalkRow(po: JsonObject, onOpen: () -> Unit) {
    val sem = LocalSem.current
    val id = po.s("id") ?: ""
    val rd = po["ride"] as? JsonObject
    // ★ 같이 타기는 날짜가 지나면 흐리게 두고 「마감」 을 붙인다
    val dim = Talk.rideDim(rd)
    val n = cmtCount(po)
    val ln = likeN(po)
    // 옛 .fleet{padding:11px 12px} · .fname{14.5px; 700; #dfe8f2} · .fsub{12px; #8a97a8; 위 3}
    val look = lookOf(Store.theme.collectAsState().value)
    Column(Modifier.fillMaxWidth().clickable(onClick = onOpen).padding(horizontal = 12.dp, vertical = 11.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp)) {
        val a = if (dim) 0.5f else 1f
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            OChip(Talk.kindName(po.s("kind")))
            Text(Tr.row("community", id, "title", po.s("title")).ifEmpty { t("(제목 없음)") }, fontWeight = FontWeight.Bold, maxLines = 2, fontSize = 14.5.sp,
                overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false), color = OldColor.of(0xDFE8F2, look).copy(alpha = a))
            if (rd != null) {
                if (dim) OChip(t("마감"))
                else OChip(I18n.tsub("{n}자리", mapOf("n" to ((rd["n"] as? JsonPrimitive)?.doubleOrNull?.toInt()?.takeIf { it > 0 } ?: 1))), "good")
            }
            if (n > 0) TNum(n.toString())
            if (ln > 0) TNum(ln.toString(), good = true)
            if (Talk.isHidden(po)) OChip(t("숨김"), "notice")
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            WhoOf(po, 12.sp, FontWeight.Normal)
            Text(listOf(po.s("boatName") ?: "", Place.text(po)).filter { it.isNotEmpty() }.joinToString("") { " · $it" } +
                " · " + day10(po), fontSize = 12.sp, color = OldColor.of(0x8A97A8, look).copy(alpha = a))
        }
    }
}

/** 옛 .tnum — 댓글 수(파랑) · 도움됐어요 수(.good 초록) 작은 네모 */
@Composable
fun TNum(s: String, good: Boolean = false) {
    val look = lookOf(Store.theme.collectAsState().value)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(7.dp)
    Text(s, Modifier.background(OldColor.of(if (good) 0x143A2A else 0x1A4A7A, look), sh).border(1.dp, OldColor.of(0x2A6AA0, look), sh)
        .padding(horizontal = 5.dp), fontSize = 10.sp, lineHeight = 14.sp, color = OldColor.of(if (good) 0x8EE6B4 else 0xBFE6FF, look))
}

// ── 글 하나 (옛 앱 openTalk)
@Composable
fun TalkOpen(po0: JsonObject, onClose: () -> Unit, onEdit: (JsonObject) -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    val locked by Store.locked.collectAsState()
    val hv by Hide.ver.collectAsState()
    News.admin.collectAsState().value
    Like.ver.collectAsState().value
    Tr.ver.collectAsState().value
    val id = po0.s("id") ?: ""
    var po by remember(id) { mutableStateOf(po0) }
    var cmts by remember(id) { mutableStateOf<List<JsonObject>?>(null) }
    var comment by remember { mutableStateOf(false) }
    var report by remember { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    // 남이 고친 것 · 내가 고친 것이 목록에 새로 들어오면 따라간다
    val lv by Lists.ver.collectAsState()
    LaunchedEffect(lv) { Lists.rows("talk").firstOrNull { it.s("id") == id }?.let { po = it } }
    // 글 밖의 방에 든 댓글을 받아 온다 (옛 앱 loadTalkCmts)
    LaunchedEffect(id) { cmts = runCatching { Cmt.list("community", id) }.getOrDefault(emptyList()) }
    val me = Me.uid()
    val mine = me.isNotEmpty() && po.s("by") == me
    // ★ 옛 글은 댓글이 글 안에 배열로 들어 있다. 새 글은 글 밖의 방에 하나씩. 둘 다 읽어서 시간순으로 합친다
    val all = remember(po, cmts, hv) {
        (po.arr("comments").mapNotNull { it as? JsonObject }.map { it.with("old", JsonPrimitive(true)) } +
            Hide.filterMuted(cmts ?: emptyList())).sortedBy { it.s("ts") ?: "" }
    }
    val tv = Tr.view("community", id)

    fun delPost() = scope.launch {
        if (!needEdit("커뮤니티 글을 삭제합니다.")) return@launch
        if (!Talk.canDel(po)) {
            Say.tell(t("이 글은 삭제할 수 없습니다"))
            return@launch
        }
        if (!Say.ask(t("이 글을 삭제할까요?\n\n되돌릴 수 없습니다."), ok = t("삭제"), warn = true)) return@launch
        try {
            Talk.del(id)
            Photos.drop(Photos.urlsOf(po))          // 창고에 남은 사진도 함께 치운다
            onClose()
        } catch (e: Exception) {
            Say.tell(t("삭제하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        }
    }
    fun writeCmt() = scope.launch {
        if (!needEdit("커뮤니티 글에 댓글을 씁니다.")) return@launch
        if (Me.needLogin("로그인해야 댓글을 쓸 수 있습니다")) return@launch
        if (Bans.me != null) {
            Say.tell(Bans.notice())
            return@launch
        }
        comment = true
    }
    fun delCmt(c: JsonObject) = scope.launch {
        if (!needEdit("댓글을 삭제합니다.")) return@launch
        if (!Say.ask(t("이 댓글을 삭제할까요?"), ok = t("삭제"), warn = true)) return@launch
        val cid = c.s("id") ?: ""
        try {
            if ((c["old"] as? JsonPrimitive)?.booleanOrNull == true) {
                // 옛 글에 배열로 남아 있던 댓글은 배열에서 뺀다
                val next = JsonArray(po.arr("comments").filter { (it as? JsonObject)?.s("id") != cid })
                Talk.edit(id, buildJsonObject { put("comments", next) })
                po = po.with("comments", next)
            } else {
                Cmt.del("community", id, cid)
                cmts = (cmts ?: emptyList()).filter { it.s("id") != cid }
                po = po.with("cmtN", JsonPrimitive(maxOf(0, ((po["cmtN"] as? JsonPrimitive)?.doubleOrNull?.toInt() ?: 0) - 1)))
            }
            Tr.drop("community", id)
        } catch (e: Exception) {
            Say.tell(t("삭제하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        }
    }
    fun reportUI() {
        val m = Me.uid()
        if (m.isEmpty()) {
            Say.tell(t("로그인해야 신고할 수 있습니다"))
            return
        }
        if ((po["reports"] as? JsonObject)?.get(m) != null) {
            Say.tell(t("이미 신고하신 글입니다"))
            return
        }
        report = true
    }
    // 화면을 먼저 바꾼다. 인터넷을 기다리게 하면 안 눌린 줄 알고 또 누른다 (옛 앱 toggleLike)
    fun likeUI() = scope.launch {
        if (Me.needLogin("로그인해야 누를 수 있습니다")) return@launch
        val was = Like.on("talk", id)
        val before = likeN(po)
        val next = maxOf(0, before + if (was) -1 else 1)
        po = po.with("likeN", JsonPrimitive(next))
        Like.mark("talk", id, !was)
        try {
            Like.set("community", id, !was)
        } catch (e: Exception) {
            po = po.with("likeN", JsonPrimitive(before))
            Like.mark("talk", id, was)
            Say.tell(t("반영하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        }
    }

    // ★ 4.120 — 할 일은 머리줄에 모은다 (보기 전용이면 쓰는 일은 뺀다 — 옛 앱 actSet edit)
    data class Act(val name: String, val warn: Boolean, val run: () -> Unit)
    val acts = listOfNotNull(
        if (mine && !locked) Act("수정", false) { onEdit(po) } else null,
        if (Talk.canDel(po) && !locked) Act("삭제", true) { delPost() } else null,
        if (!locked) Act("댓글 쓰기", false) { writeCmt() } else null,
        Act("신고", false) { reportUI() },
        if (!po.s("by").isNullOrEmpty() && !Talk.isGone(po) && po.s("by") != me)
            Act("이 사람 차단", false) { scope.launch { Hide.mutePersonUI(po.s("by"), po.s("byName") ?: "") { onClose() } } } else null
    )
    FullPane(Tr.pick(tv, "title", po.s("title")), onClose, right = {
        if (acts.size == 1) TextButton(acts[0].run) { Text(t(acts[0].name), color = if (acts[0].warn) sem.red else MaterialTheme.colorScheme.primary) }
        else if (acts.isNotEmpty()) Box {
            IconButton({ menu = true }) { Icon(Icons.Outlined.MoreHoriz, contentDescription = null) }
            DropdownMenu(menu, { menu = false }) {
                acts.forEach { a -> DropdownMenuItem({ Text(t(a.name), color = if (a.warn) sem.red else MaterialTheme.colorScheme.onSurface) }, {
                    menu = false
                    a.run()
                } ) }
            }
        }
    }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 14.dp)) {
            // 옛 .postmeta{padding:10px 14px; #8a97a8; 12.5px; border-bottom #12283e}
            val tlook = lookOf(Store.theme.collectAsState().value)
            Row(Modifier.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OChip(Talk.kindName(po.s("kind")))
                Place.text(po).takeIf { it.isNotEmpty() }?.let { OChip(it) }
                WhoOf(po, 12.5.sp, FontWeight.Normal)
                Text(listOf(po.s("boatName") ?: "", po.s("boatType") ?: "").filter { it.isNotEmpty() }.joinToString("") { " · $it" } + " · " + day10(po),
                    fontSize = 12.5.sp, color = OldColor.of(0x8A97A8, tlook))
            }
            HorizontalDivider(color = OldColor.of(0x12283E, tlook))
            TrBar("community", id, (po.s("title") ?: "") + " " + (po.s("body") ?: ""), all.joinToString(" ") { it.s("text") ?: "" })
            if (Talk.isHidden(po)) Text(t("신고가 누적되어 목록에서 숨겨진 글입니다."), color = OldColor.of(0xE9A79E, lookOf(Store.theme.value)), fontSize = 12.5.sp, lineHeight = 1.65.em,   /* 옛 .hwarn */ modifier = Modifier.padding(vertical = 6.dp))
            RideHead(po)
            val blocks = Talk.objs(po["blocks"])
            Blocks(if (tv != null) Tr.blocks(blocks, tv.s("body")) else blocks)
            if (po.s("kind") == "ride") Text(buildAnnotatedString {
                append(Rich.safe(t("승선을 원하시면 아래 <b>댓글</b>로 알려 주세요. 모집자가 보고 결정합니다.")))
                append("\n" + Talk.rideLaw())
            }, fontSize = 13.sp, color = sem.muted, modifier = Modifier.padding(vertical = 8.dp))
            Row(Modifier.padding(vertical = 12.dp)) {
                val on = Like.on("talk", id)
                PlainButton({ likeUI() }) {
                    Text(Like.text("talk", id, likeN(po).toDouble()), color = if (on) sem.green else MaterialTheme.colorScheme.onSurface)
                }
            }
            OldGHead(t("댓글"), all.size)
            all.forEach { c ->
                val cm = me.isNotEmpty() && c.s("by") == me
                // 옛 .cmt{padding:10px 14px; border-bottom #12283e} · .cmthead{12.5px 600; span #93AABD 400} · .cmtbody{#dfe8f2; 14px; 1.6; margin-top 4px}
                Column(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        WhoOf(c, 12.5.sp, FontWeight.SemiBold)
                        Text(day10(c), fontSize = 12.5.sp, color = OldColor.of(0x93AABD, tlook))
                        Spacer(Modifier.weight(1f))
                        if ((cm || News.isAdmin("postDel")) && !locked) TextButton({ delCmt(c) }) { Text("✕", color = OldColor.of(0x6B8298, tlook), fontSize = 15.sp) }
                    }
                    Text(Tr.cmt(tv, c.s("id") ?: "", c.s("text")), fontSize = 14.sp, lineHeight = 1.6.em, color = OldColor.of(0xDFE8F2, tlook))
                }
                HorizontalDivider(color = OldColor.of(0x12283E, tlook))
            }
            if (!locked) MiniBtn(t("댓글 쓰기"), Modifier.fillMaxWidth().padding(vertical = 12.dp), big = true) { writeCmt() }   /* 옛 .mrbtn.big */
            Spacer(Modifier.height(30.dp))
        }
    }
    if (comment) TalkComment(onClose = { comment = false }) { c ->
        comment = false
        cmts = (cmts ?: emptyList()) + c
        po = po.with("cmtN", JsonPrimitive(((po["cmtN"] as? JsonPrimitive)?.doubleOrNull?.toInt() ?: 0) + 1))
        Tr.drop("community", id)        // 옮겨 둔 것에 이 댓글이 없다
        scope.launch {
            try {
                Cmt.add("community", id, c)
            } catch (e: Exception) {
                cmts = (cmts ?: emptyList()).filter { it.s("id") != c.s("id") }
                Say.tell(t("올리지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
            }
        }
    }
    if (report) TalkReport(po, onClose = { report = false }) { patch ->
        report = false
        scope.launch {
            try {
                Talk.edit(id, patch)
                val n = (patch["reportN"] as? JsonPrimitive)?.intOrNull ?: 0
                Say.tell(if ((patch["hidden"] as? JsonPrimitive)?.booleanOrNull == true) t("신고했습니다.\n\n신고가 누적되어 이 글은 목록에서 숨겨졌습니다.")
                    else I18n.tsub("신고했습니다. ({n}/{max})", mapOf("n" to n, "max" to Talk.HIDE_AT)), kind = "good")
                onClose()
            } catch (e: Exception) {
                Say.tell(t("신고하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
            }
        }
    }
}

// ★ 같이 타기 글 맨 위 요약 (옛 앱 rideHead) — 예정 항해에서 올린 글에만 붙는다
@Composable
private fun RideHead(po: JsonObject) {
    val r = po["ride"] as? JsonObject ?: return
    val sem = LocalSem.current
    val dim = Talk.rideDim(r)
    val want = r.arr("want").map { Talk.rideName(Talk.RIDE_WANT, (it as? JsonPrimitive)?.contentOrNull) }.filter { it.isNotEmpty() }
        .joinToString(" · ").ifEmpty { t("누구나") }
    val n = (r["n"] as? JsonPrimitive)?.doubleOrNull?.toInt()?.takeIf { it > 0 } ?: 1
    Column(Modifier.fillMaxWidth().padding(vertical = 8.dp).border(1.dp, sem.line, RoundedCornerShape(10.dp)).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text(t(if (dim) "마감된 모집입니다" else "같이 탈 사람을 구합니다"), fontWeight = FontWeight.Bold)
        Text(I18n.tsub("{d} 출항", mapOf("d" to (r.s("date") ?: ""))) + " · " + I18n.tsub("{n}자리", mapOf("n" to n)) + " · " +
            Talk.rideName(Talk.RIDE_TRIP, (r["trip"] as? JsonPrimitive)?.contentOrNull))
        if (!r.s("from").isNullOrEmpty() || !r.s("to").isNullOrEmpty())
            Text((r.s("from")?.ifEmpty { null } ?: "—") + " → " + (r.s("to")?.ifEmpty { null } ?: "—"))
        Text(t("모집 대상") + " — " + want)
        Text(t("비용") + " — " + Talk.rideName(Talk.RIDE_COST, (r["cost"] as? JsonPrimitive)?.contentOrNull))
        Text((r.s("boatType") ?: "") + (r.s("port")?.takeIf { it.isNotEmpty() }?.let { " · $it" } ?: ""), fontSize = 13.sp, color = sem.muted)
        if (!r.s("until").isNullOrEmpty() && !dim) Text(I18n.tsub("{d}까지 모집합니다", mapOf("d" to (r.s("until") ?: ""))), fontSize = 13.sp, color = sem.muted)
    }
}

// openForm 의 pick 칸 — 누르면 그 자리에서 고른다
@Composable
fun PickField(label: String, opts: List<Opt>, cur: String, onPick: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val sem = LocalSem.current
    Column(Modifier.fillMaxWidth()) {
        Text(t(label), fontSize = 13.sp, color = sem.muted)
        Row(Modifier.fillMaxWidth().clickable { open = true }.border(1.dp, sem.line, RoundedCornerShape(8.dp)).padding(horizontal = 12.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Text(opts.firstOrNull { it.v == cur }?.let { if (it.tr) t(it.name) else it.name } ?: cur, fontSize = 16.sp, modifier = Modifier.weight(1f))
            Text("▾", color = sem.muted)
        }
    }
    if (open) PickList(t(label), opts, cur) { v ->
        open = false
        if (v != null) onPick(v)
    }
}

// ── 글쓰기 · 고치기 (옛 앱 writeTalk)
@Composable
private fun TalkWrite(po: JsonObject?, onClose: () -> Unit, onDeleted: () -> Unit = {}, onSaved: (JsonObject) -> Unit) {
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    val ctx = LocalContext.current
    val boat by Store.boat.collectAsState(initial = null)
    var kind by remember { mutableStateOf(po?.s("kind") ?: "ask") }
    // ★ 옛 5.69 — 나라 먼저, 그다음 그 나라 지역. 고친 글이면 그 글의 나라·지역 그대로
    var pcc by remember { mutableStateOf(if (po != null) Place.cc(po) else Place.defaultCc()) }
    var region by remember {
        mutableStateOf(if (po != null) (po.s("region")?.takeIf { r -> Place.regions(Place.cc(po)).any { it.first == r } } ?: "") else Place.defaultRegion(pcc, boat))
    }
    var title by remember { mutableStateOf(po?.s("title") ?: "") }
    val doc = rememberRichDoc(if (po != null) Talk.objs(po["blocks"]) else emptyList())
    var errTitle by remember { mutableStateOf("") }
    var errDoc by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var picking by remember { mutableStateOf(false) }
    // 배가 바뀌어 지역을 처음 정할 때만 홈포트를 따른다
    LaunchedEffect(boat) {
        if (po == null && Talk.lastRegion().isEmpty() && region.isEmpty()) Place.defaultRegion(pcc, boat).takeIf { it.isNotEmpty() }?.let { region = it }
    }

    fun ok() {
        if (busy) return
        val tt = title.trim()
        if (tt.isEmpty()) {
            errTitle = t("제목을 넣어 주세요")
            return
        }
        val blocks = doc.blocks()
        if (blocks.isEmpty()) {
            errDoc = t("내용을 입력해 주세요")
            return
        }
        // 올리는 글은 거른다 (옛 앱 openForm filter)
        if (!Pub.badOk(listOf(tt, Txt.blocksText(blocks)))) return
        val (cc2, rg2) = Place.clean(pcc, region)
        PStore.set("bt_talkcc", cc2); Talk.setLastRegion(rg2)
        busy = true
        scope.launch {
            // ★ 사진을 창고로 보내고 주소만 남긴다. 글 안의 사진 자리와 사진 목록이 같은 것을 가리켜야 한다
            val st = Photos.store(blocks.filter { it.s("t") == "photo" }.mapNotNull { it.s("v") })
            if (!st.ok) Say.tell(Photos.shortMsg(st.dropped, t("한 글")))
            val blocks2 = st.fix(blocks)
            try {
                if (po != null) {
                    val patch = buildJsonObject {
                        put("kind", kind)
                        put("cc", cc2); put("region", rg2)
                        put("title", tt)
                        put("blocks", JsonArray(blocks2))
                        put("photos", JsonArray(st.photos.map { JsonPrimitive(it) }))
                        put("thumbs", JsonArray(st.thumbs.map { JsonPrimitive(it) }))
                        put("body", Txt.blocksText(blocks2))
                        put("kw", JsonArray(Kw.of(tt, po.s("byName") ?: Me.name()).map { JsonPrimitive(it) }))
                        put("edited", News.isoNow())
                    }
                    Talk.edit(po.s("id") ?: "", patch)
                    onSaved(JsonObject(po + patch))
                } else {
                    val body = JsonObject(Talk.body(kind, cc2, rg2, tt, blocks2, boat) + mapOf(
                        "photos" to JsonArray(st.photos.map { JsonPrimitive(it) }),
                        "thumbs" to JsonArray(st.thumbs.map { JsonPrimitive(it) })))
                    Talk.add(body)
                    onSaved(body)
                }
            } catch (e: Exception) {
                // 쓴 글을 날리지 않는다 (옛 앱 formReopen) — 창은 그대로 둔다
                Say.tell(t("올리지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
            }
            busy = false
        }
    }
    FullPane(t(if (po != null) "글 수정" else "새 글"), onClose, right = {
        TextButton({ ok() }, enabled = !busy) { Text(t(if (po != null) "저장" else "올리기")) }
    }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            // ★★★ 4.103 — 「올리면 누구나 본다」 를 올리기 전에 말한다
            Text(t("올린 글은 누구나 볼 수 있습니다. 이름·연락처를 입력하시면 함께 공개됩니다. 올린 뒤에도 직접 삭제할 수 있습니다."),
                fontSize = 13.sp, color = sem.muted)
            PickField("말머리", Talk.KINDS.map { Opt(it.v, it.name, it.sub) }, kind) { kind = it }
            // 옛 placeFields — 국가를 바꾸면 지역 목록이 그 나라 것으로 바뀐다. 지역이 없는 나라는 지역 칸을 감춘다
            PickField("국가", Cc.options(Store.cc()).map { Opt(it.first, it.second, tr = false) }, pcc) { v -> pcc = v; region = Place.defaultRegion(v, boat) }
            val rOpts = Place.regions(pcc)
            if (rOpts.isNotEmpty()) PickField("지역", rOpts.map { Opt(it.first, it.second, tr = false) }, region) { region = it }
            OutlinedTextField(title, {
                title = it
                errTitle = ""
            }, Modifier.fillMaxWidth(), singleLine = true,
                label = { Text(t("제목")) }, placeholder = { Text(t("제목")) }, isError = errTitle.isNotEmpty(),
                supportingText = if (errTitle.isNotEmpty()) ({ Text(errTitle) }) else null,
                textStyle = LocalTextStyle.current.copy(fontSize = 16.sp), shape = OldFieldShape, colors = oldFieldColors())
            Text(t("내용"), fontSize = 13.sp, color = sem.muted)
            RichEdit(doc, t("내용을 입력해 주세요"), isError = errDoc.isNotEmpty(),
                extra = if (boat != null) ({ PlainButton({ picking = true }) { Text(t("+ 내 배 정비 기록 추가"), fontSize = 14.sp) } }) else null)
            if (errDoc.isNotEmpty()) Text(errDoc, color = sem.red, fontSize = 13.sp)
            if (busy) Text(t("사진 업로드 중…"), fontSize = 13.sp, color = sem.muted)
            if (po != null && Talk.canDel(po)) TextButton({
                scope.launch {
                    if (!needEdit("커뮤니티 글을 삭제합니다.")) return@launch
                    if (!Say.ask(t("이 글을 삭제할까요?\n\n되돌릴 수 없습니다."), ok = t("삭제"), warn = true)) return@launch
                    try {
                        Talk.del(po.s("id") ?: "")
                        Photos.drop(Photos.urlsOf(po))
                        onDeleted()
                    } catch (e: Exception) {
                        Say.tell(t("삭제하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
                    }
                }
            }) { Text(t("글 삭제"), color = sem.red) }
            Spacer(Modifier.height(30.dp))
        }
    }
    if (picking) RecPick(onClose = { picking = false }) { k, rid ->
        picking = false
        scope.launch {
            val blocks = recordBlocks(ctx, k, rid)
            if (blocks.isEmpty()) {
                Say.tell(t("그 기록을 찾지 못했습니다"), kind = "bad")
                return@launch
            }
            // 사진까지 들어가므로 용량을 먼저 본다
            val bud = Photos.budget(blocks.filter { it.s("t") == "photo" }.mapNotNull { it.s("v") })
            if (!bud.ok) Say.tell(I18n.tsub("사진이 너무 많아 {n}장은 추가하지 못했습니다.", mapOf("n" to bud.dropped)) + "\n\n" + t("글을 올린 뒤 따로 올려 주세요."), big = true)
            doc.insert(blocks)      // 편집기 안 커서 자리에 넣는다
        }
    }
}

// ── 내 배 정비·수리 기록을 글에 붙인다 (옛 앱 talkPickRecord · recPickTake) — 내 배 것만
@Composable
private fun RecPick(onClose: () -> Unit, onTake: (String, String) -> Unit) {
    val maint0 by Store.recs("maint").collectAsState(initial = null)
    val repair0 by Store.recs("repair").collectAsState(initial = null)
    val loaded = maint0 != null && repair0 != null
    val maint = maint0 ?: emptyList()
    val repair = repair0 ?: emptyList()
    data class R(val k: String, val id: String, val name: String, val sub: String)
    val rows = remember(maint, repair) {
        val out = ArrayList<R>()
        maint.forEach { m ->
            val last = m.s("lastDate") ?: ""
            if (last.isEmpty()) return@forEach          // 한 번도 안 한 것은 쓸 이야기가 없다
            out.add(R("maint", m.s("id") ?: "", (m.s("name") ?: "").ifEmpty { t("(이름 없음)") },
                I18n.tsub("정기점검 · 마지막 {date}", mapOf("date" to last)) + (m.s("grp")?.takeIf { it.isNotEmpty() }?.let { " · " + t(it) } ?: "") +
                    (if (m["pin"] is JsonObject) " · " + t("도면 위치") else "") +
                    (if (m.arr("photos").isNotEmpty()) " · " + I18n.tsub("사진 {n}", mapOf("n" to m.arr("photos").size)) else "")))
        }
        repair.forEach { r ->
            out.add(R("repair", r.s("id") ?: "", (r.s("title") ?: "").ifEmpty { t("(제목 없음)") },
                t("수리") + " · " + t(REP_LABEL[r.s("status") ?: ""] ?: "") + (r.s("doneDate")?.takeIf { it.isNotEmpty() }?.let { " · $it" } ?: "") +
                    (if (r["pin"] is JsonObject) " · " + t("도면 위치") else "") +
                    (if (r.arr("photos").isNotEmpty()) " · " + I18n.tsub("사진 {n}", mapOf("n" to r.arr("photos").size)) else "")))
        }
        out
    }
    var told by remember { mutableStateOf(false) }
    LaunchedEffect(rows, loaded) {
        if (loaded && rows.isEmpty() && !told) {
            told = true
            Say.tell(t("추가할 정비·수리 기록이 없습니다.\n\n정기점검을 완료 처리하거나 수리 항목을 추가하면 여기에 표시됩니다."), big = true)
            onClose()
        }
    }
    FullPane(t("+ 내 배 정비 기록 추가"), onClose) {
        LazyColumn(Modifier.fillMaxSize()) {
            items(rows, key = { it.k + ":" + it.id }) { x ->
                // 하나를 눌러서 곧바로 넣는다. 고르고 또 「넣기」 를 누르게 할 이유가 없다
                Column(Modifier.fillMaxWidth().clickable { onTake(x.k, x.id) }.padding(horizontal = 16.dp, vertical = 10.dp)) {
                    Text(x.name, fontWeight = FontWeight.Bold)
                    Text(x.sub, fontSize = 13.sp, color = LocalSem.current.muted)
                }
                HorizontalDivider()
            }
        }
    }
}

// ★ 기록 하나를 글에 넣을 덩어리로 (옛 앱 talkRecordBlocks) — [글 + 도면에 핀을 찍은 그림 + 사진]
private suspend fun recordBlocks(ctx: Context, kind: String, id: String): List<JsonObject> {
    val it = Store.recs(kind).first().firstOrNull { x -> x.s("id") == id } ?: return emptyList()
    val boat = Store.boat.first()
    fun blk(tp: String, v: String) = buildJsonObject {
        put("t", tp)
        put("v", v)
    }
    val out = arrayListOf(blk("text", recordText(kind, it, boat)))
    (it["pin"] as? JsonObject)?.let { pin -> pinShot(ctx, pin)?.let { shot -> out.add(blk("photo", shot)) } }
    Photos.strs(it["photos"]).forEach { u -> if (u.isNotEmpty()) out.add(blk("photo", u)) }
    return out
}

// 해(年) 같은 숫자 칸은 숫자로도 글자로도 들어 있다. 2015.0 처럼 나오지 않게 한다
private fun strOf(e: JsonElement?): String {
    val p = e as? JsonPrimitive ?: return ""
    if (p.isString) return p.content
    return p.doubleOrNull?.let { Oth.jsNum(it) } ?: p.content
}
private fun numU(n: Double, u: String): String = Logic.n1(n) + (if (I18n.lang() == "ru" || I18n.lang() == "en") " " else "") + u
// 미터 → 피트. 배 크기는 요트 하는 사람들 사이에서 피트로 말한다 (옛 앱 mToFt · loaText)
private fun loaText(m: String?): String {
    val v = m?.toDoubleOrNull() ?: return ""
    if (v <= 0) return ""
    val ft = Math.round(v * 3.28084 * 10) / 10.0
    return Oth.nU(Oth.jsNum(ft), "ft") + " (" + Oth.nU(Oth.jsNum(v), "m") + ")"
}
// ★ 글에 붙일 「어떤 배인가」 한 줄 (옛 앱 boatLine)
private fun boatLine(b: JsonObject?): String {
    if (b == null) return ""
    val sp = b["spec"] as? JsonObject
    val bits = listOf(b.s("maker") ?: "", b.s("model") ?: "",
        if (Pub.truthy(b["year"])) I18n.tsub("{y}년", mapOf("y" to strOf(b["year"]))) else "",
        Store.BOAT_TYPES[b.s("type") ?: ""]?.let { t(it) } ?: "",
        loaText(strOf(b["loa"]))).filter { it.isNotEmpty() }
    val out = ArrayList<String>()
    if (bits.isNotEmpty()) out.add(t("배") + ": " + bits.joinToString(" · "))
    sp?.s("engine")?.takeIf { it.isNotEmpty() }?.let { out.add(t("엔진") + ": " + it) }
    return out.joinToString("\n")
}
// 기록 하나를 사람이 읽을 글로 (옛 앱 talkRecordText)
private fun recordText(kind: String, it: JsonObject, boat: JsonObject?): String {
    val l = ArrayList<String>()
    if (kind == "maint") {
        l.add(t("[정비 기록]") + " " + (it.s("name") ?: ""))
        boatLine(boat).takeIf { b -> b.isNotEmpty() }?.let { b -> l.add(b) }
        it.s("grp")?.takeIf { g -> g.isNotEmpty() }?.let { g -> l.add(t("계통") + ": " + t(g)) }
        val months = Logic.pf(it, "months") ?: 0.0
        val hrs = Logic.pf(it, "hrs") ?: 0.0
        l.add(t("주기") + ": " + listOf(if (Logic.mHasMonths(it)) numU(months, t(UNIT_LABEL[it.s("unit")?.ifEmpty { null } ?: "m"] ?: "")) else "",
            if (hrs > 0) I18n.tsub("엔진 {n}시간", mapOf("n" to Logic.n1(hrs))) else "").filter { s -> s.isNotEmpty() }.joinToString(" · "))
        l.add(t("마지막") + ": " + (it.s("lastDate")?.ifEmpty { null } ?: "—"))
        val hist = it.arr("history").mapNotNull { h -> (h as? JsonObject)?.s("date") }
        if (hist.isNotEmpty()) l.add(t("이력") + ": " + hist.takeLast(5).joinToString(", ") + " " + I18n.tsub("(총 {n}회)", mapOf("n" to it.arr("history").size)))
    } else {
        l.add(t("[수리 기록]") + " " + (it.s("title") ?: ""))
        boatLine(boat).takeIf { b -> b.isNotEmpty() }?.let { b -> l.add(b) }
        it.s("grp")?.takeIf { g -> g.isNotEmpty() }?.let { g -> l.add(t("계통") + ": " + t(g)) }
        l.add(t("상태") + ": " + t(REP_LABEL[it.s("status") ?: ""] ?: ""))
        l.add(t("발견") + ": " + (it.s("created")?.ifEmpty { null } ?: "—") +
            (it.s("doneDate")?.takeIf { d -> d.isNotEmpty() }?.let { d -> " · " + t("완료") + ": " + d } ?: ""))
    }
    (it["pin"] as? JsonObject)?.let { pin ->
        l.add(t("도면 위치") + ": " + (if (pin.s("map") == "side") t("측면도") else t("평면도")) + " " + t("(아래 그림)"))
    }
    if (it.arr("photos").isNotEmpty()) l.add(I18n.tsub("사진 {n}장", mapOf("n" to it.arr("photos").size)))
    it.s("note")?.takeIf { n -> n.isNotEmpty() }?.let { n ->
        l.add("")
        l.add(n)
    }
    return l.joinToString("\n")
}
// 도면 그림 위에 핀을 찍어 한 장으로 만든다 (옛 앱 pinShot) — 작은 사본(small)을 먼저 쓴다
private suspend fun pinShot(ctx: Context, pin: JsonObject): String? = withContext(Dispatchers.Default) {
    runCatching {
        val key = if (pin.s("map") == "side") "side" else "plan"
        val rec = Store.recs("dgimgs").first().firstOrNull { it.s("id") == key } ?: return@runCatching null
        val small = rec.s("small") ?: ""
        val src: Bitmap? = if (small.startsWith("data:")) {
            val b = Base64.decode(small.substringAfter(","), Base64.DEFAULT)
            BitmapFactory.decodeByteArray(b, 0, b.size)
        } else {
            // 그림(svg)으로 된 도면은 여기서 바로 못 그린다 — 그때는 핀 그림을 빼고 글만 넣는다
            (PicLoad.plan(ctx, rec) as? Pic.Bmp)?.img?.asAndroidBitmap()
        }
        if (src == null) return@runCatching null
        val w = minOf(900, src.width.takeIf { it > 0 } ?: 900)
        val h = Math.round(w * (src.height.takeIf { it > 0 } ?: 600).toFloat() / (src.width.takeIf { it > 0 } ?: 900)).toInt()
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val g = Canvas(out)
        g.drawColor(0xFF0B1A29.toInt())
        g.drawBitmap(Bitmap.createScaledBitmap(src, w, h, true), 0f, 0f, null)
        val x = w * ((pin["x"] as? JsonPrimitive)?.doubleOrNull ?: 0.0).toFloat() / 100f
        val y = h * ((pin["y"] as? JsonPrimitive)?.doubleOrNull ?: 0.0).toFloat() / 100f
        val r = maxOf(9, Math.round(w / 60f)).toFloat()
        // 바깥 흰 테두리 + 안쪽 주황. 어떤 도면 위에서도 눈에 띈다
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.color = 0xFFFFFFFF.toInt()
        g.drawCircle(x, y, r + 3f, p)
        p.color = 0xFFFF5A3C.toInt()
        g.drawCircle(x, y, r, p)
        val bo = ByteArrayOutputStream()
        out.compress(Bitmap.CompressFormat.JPEG, 80, bo)
        "data:image/jpeg;base64," + Base64.encodeToString(bo.toByteArray(), Base64.NO_WRAP)
    }.getOrNull()
}

// ── 댓글 쓰기 (옛 앱 writeTalkComment)
@Composable
private fun TalkComment(onClose: () -> Unit, onOk: (JsonObject) -> Unit) {
    var text by remember { mutableStateOf("") }
    var err by remember { mutableStateOf("") }
    FullPane(t("댓글"), onClose, right = {
        TextButton({
            val v = text.trim()
            if (v.isEmpty()) {
                err = t("내용을 입력해 주세요")
                return@TextButton
            }
            if (!Pub.badOk(listOf(v))) return@TextButton
            onOk(buildJsonObject {
                put("id", Store.newId())
                put("by", Me.uid())
                put("byName", Me.name())
                put("text", text)
                put("ts", News.isoNow())
            })
        }) { Text(t("올리기")) }
    }) {
        Column(Modifier.fillMaxSize().padding(16.dp)) {
            OutlinedTextField(text, {
                text = it
                err = ""
            }, Modifier.fillMaxWidth(), minLines = 4,
                label = { Text(t("내용")) }, placeholder = { Text(t("댓글을 입력해 주세요")) }, isError = err.isNotEmpty(),
                supportingText = if (err.isNotEmpty()) ({ Text(err) }) else null, textStyle = LocalTextStyle.current.copy(fontSize = 16.sp), shape = OldFieldShape, colors = oldFieldColors())
        }
    }
}

// ── 글 신고 (옛 앱 reportTalk) — 한 사람이 두 번 세지 않는다. 쌓이면 스스로 내려간다
@Composable
private fun TalkReport(po: JsonObject, onClose: () -> Unit, onOk: (JsonObject) -> Unit) {
    var why by remember { mutableStateOf("spam") }
    var memo by remember { mutableStateOf("") }
    val sem = LocalSem.current
    FullPane(t("글 신고"), onClose, right = {
        TextButton({
            val me = Me.uid()
            val next = (po["reports"] as? JsonObject ?: JsonObject(emptyMap())).toMutableMap()
            next[me] = JsonPrimitive(why.ifEmpty { "etc" })
            val n = next.size
            onOk(buildJsonObject {
                put("reports", JsonObject(next))
                put("reportN", n)
                put("hidden", n >= Talk.HIDE_AT)
            })
        }) { Text(t("신고")) }
    }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(t("신고 사유를 선택해 주세요"), color = sem.muted)
            PickField("사유", Report.REASONS.map { Opt(it.v, it.name, it.sub) }, why) { why = it }
            OutlinedTextField(memo, { memo = it }, Modifier.fillMaxWidth(), minLines = 3, label = { Text(t("추가 내용")) },
                placeholder = { Text(t("없으면 비워 두세요")) }, textStyle = LocalTextStyle.current.copy(fontSize = 16.sp), shape = OldFieldShape, colors = oldFieldColors())
        }
    }
}
