package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import androidx.compose.ui.draw.drawBehind
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ── 배별 게시판 (옛 앱 POST_KINDS · canNotice · canEditPost · addPost · editPost · delPost · postList ·
//    addComment · delComment · openBoard · writePost · openPost · writeComment · delCommentUI · reportBoatPost)
//    글은 배 문서의 posts 배열에 든다 — 저장하면 공개 사본도 함께 바뀐다 (Store.saveBoat → Pub.refresh)
object Board {
    val KINDS = listOf(Opt("notice", "공지", "맨 위에 고정됩니다"), Opt("hand", "인수인계", "교대 시 인계 사항"), Opt("free", "일반", "자유게시판"))
    fun kindName(v: String?) = KINDS.firstOrNull { it.v == v }?.name ?: "일반"
    fun me(): String? = Auth.user()?.uid
    fun meName(): String = Auth.user()?.let { u -> u.displayName?.ifEmpty { null } ?: u.email?.ifEmpty { null } } ?: t("이름 미등록")
    fun canNotice(b: JsonObject) = Perm.can(b, "board", "full")
    fun canEdit(b: JsonObject, p: JsonObject?): Boolean {
        val m = me() ?: return false
        if (p == null) return false
        return if (p.s("by") == m) Perm.can(b, "board", "write") else Perm.can(b, "board", "full")
    }
    fun posts(b: JsonObject): List<JsonObject> = b.arr("posts").mapNotNull { it as? JsonObject }
    // 공지가 맨 위, 나머지는 최신순
    fun list(b: JsonObject): List<JsonObject> = posts(b).sortedWith(compareBy<JsonObject> { if (it.s("kind") == "notice") 0 else 1 }
        .thenByDescending { it.s("ts") ?: "" })
    fun hit(p: JsonObject, q: String): Boolean {
        val w = Kw.norm(q); if (w.isEmpty()) return true
        val hay = Kw.norm(listOf(p.s("title"), p.s("byName")).joinToString(" "))
        return w.split(Regex("\\s+")).all { hay.contains(it) }
    }
    fun save(b: JsonObject, list: List<JsonObject>) = Store.saveBoat(JsonObject(b + ("posts" to JsonArray(list))))
    fun comments(p: JsonObject): List<JsonObject> = p.arr("comments").mapNotNull { it as? JsonObject }
    // 옛 blocksFromText — 덩이가 없는 옛 글은 글 한 덩이 + 사진
    fun blocksOf(p: JsonObject): List<JsonObject> {
        val bl = p.arr("blocks").mapNotNull { it as? JsonObject }
        if (bl.isNotEmpty()) return bl
        val out = ArrayList<JsonObject>()
        p.s("body")?.trim()?.ifEmpty { null }?.let { out.add(buildJsonObject { put("t", "text"); put("v", it) }) }
        p.arr("photos").mapNotNull { (it as? JsonPrimitive)?.contentOrNull }.forEach { u -> out.add(buildJsonObject { put("t", "photo"); put("v", u) }) }
        return out
    }
    fun date(x: JsonObject) = (x.s("ts") ?: "").take(10)
}

@Composable
fun BoardScreen(boatId: String, onClose: () -> Unit) {
    val boats by Store.boats.collectAsState(initial = emptyList())
    val b = boats.firstOrNull { it.s("id") == boatId }
    val sem = LocalSem.current
    val scope = rememberCoroutineScope()
    var q by remember { mutableStateOf("") }
    var open by remember { mutableStateOf<String?>(null) }
    var write by remember { mutableStateOf<String?>(null) }     // "" = 새 글
    if (b == null) { LaunchedEffect(Unit) { onClose() }; return }
    if (write != null) { PostWrite(b, write!!.ifEmpty { null }, { write = null }) { id -> write = null; open = id }; return }
    open?.let { id -> PostView(b, id, { open = null }) { write = id }; return }
    // 옛 .edt · actSet edit — 보기 전용이면 쓰는 단추는 감춘다
    val lockedL by Store.locked.collectAsState()
    val canW = Perm.can(b, "board", "write") && !lockedL
    val rows = Board.list(b).filter { Board.hit(it, q) }
    FullPane(t("게시판"), onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SearchBox(t("제목 · 올린 사람으로 찾기"), q) { q = it }      // 옛 .qbox
            if (canW) Row(Modifier.fillMaxWidth().padding(top = 4.dp), horizontalArrangement = Arrangement.Center) {
                MiniBtn(t("+ 글쓰기"), big = true) { scope.launch { if (needEdit("배 게시판에 글을 씁니다.")) write = "" } }   /* 옛 .mrbtn.big */
            }
            rows.forEach { p ->
                val nc = Board.comments(p).size
                // 옛 .fleet{padding:11px 12px} · .fname{14.5px; 700; #dfe8f2} · .fsub{12px; #8a97a8}
                val look = lookOf(Store.theme.collectAsState().value)
                Column(Modifier.fillMaxWidth().clickable { open = p.s("id") }.padding(vertical = 11.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        OChip(t(Board.kindName(p.s("kind"))), if (p.s("kind") == "notice") "notice" else "")
                        Text(p.s("title") ?: "", Modifier.weight(1f, false), fontWeight = FontWeight.Bold, fontSize = 14.5.sp, color = OldColor.of(0xDFE8F2, look))
                        if (nc > 0) OChip(t("댓글 {n}").replace("{n}", nc.toString()))
                    }
                    Text((p.s("byName") ?: "") + " · " + Board.date(p), Modifier.padding(top = 3.dp), fontSize = 12.sp, color = OldColor.of(0x8A97A8, look))
                }
                HorizontalDivider()
            }
            if (rows.isEmpty()) Text(if (q.isNotBlank()) t("'{q}' 로 찾은 글이 없습니다").replace("{q}", q.trim()) else t("아직 글이 없습니다"),
                Modifier.fillMaxWidth().padding(top = 22.dp), color = sem.muted, fontSize = 12.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
            Spacer(Modifier.height(40.dp))
        }
    }
}

@Composable
private fun PostView(b: JsonObject, id: String, onClose: () -> Unit, onEdit: () -> Unit) {
    val sem = LocalSem.current
    val scope = rememberCoroutineScope()
    val p = Board.posts(b).firstOrNull { it.s("id") == id }
    var cmt by remember { mutableStateOf(false) }
    var report by remember { mutableStateOf(false) }
    Like.ver.collectAsState().value
    if (p == null) { LaunchedEffect(Unit) { onClose() }; return }
    // 옛 .edt · actSet edit — 보기 전용이면 수정 · 댓글 쓰기 · 댓글 ✕ 는 감춘다
    val lockedNow by Store.locked.collectAsState()
    val canW = Perm.can(b, "board", "write") && !lockedNow
    val me = Board.me()
    fun writeCmt() = scope.launch { if (needEdit("배 게시판 글에 댓글을 씁니다.")) cmt = true }
    // ★ 4.120 — 할 일은 머리줄에 모은다 (옛 actSet — 하나뿐이면 그 단추, 여럿이면 [⋯])
    val acts: List<Pair<String, () -> Unit>> = listOfNotNull(
        if (Board.canEdit(b, p) && !lockedNow) ("수정" to { onEdit() }) else null,
        if (canW) ("댓글 쓰기" to { writeCmt(); Unit }) else null,
        // 남이 쓴 글만 신고한다. 신고는 안전장치라 보기 전용이어도 된다.
        if (!p.s("by").isNullOrEmpty() && p.s("by") != me) ("신고" to {
            if (Auth.user() == null) Say.tell(t("신고하려면 로그인이 필요합니다")) else report = true
        }) else null
    )
    var menu by remember { mutableStateOf(false) }
    FullPane(p.s("title") ?: "", onClose, right = {
        // 옛 actHead — 하나면 .tab 단추, 여럿이면 [⋯] → 아래에서 올라오는 칸(.actbox)
        ActHead(acts.map { HeadAct(it.first, false, it.second) })
    }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            // 옛 .postmeta{padding:10px 14px; #8a97a8; 12.5px; border-bottom #12283e}
            val plook = lookOf(Store.theme.collectAsState().value)
            Column {
                Row(Modifier.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OChip(t(Board.kindName(p.s("kind"))), if (p.s("kind") == "notice") "notice" else "")
                    if (p["pub"]?.jsonPrimitive?.booleanOrNull == true) OChip(t("공개"))
                    Text((p.s("byName") ?: "") + " · " + Board.date(p), fontSize = 12.5.sp, color = OldColor.of(0x8A97A8, plook))
                }
                HorizontalDivider(color = OldColor.of(0x12283E, plook))
            }
            Blocks(Board.blocksOf(p))
            // 옛 likeBtn('post') — 배 게시판은 배 자료라 배 문서에 숫자를 둔다
            PlainButton({
                val was = Like.on("post", id)
                val n = ((p["likeN"] as? JsonPrimitive)?.doubleOrNull ?: 0.0) + if (was) -1 else 1
                Like.mark("post", id, !was)
                Board.save(b, Board.posts(b).map { x -> if (x.s("id") == id) JsonObject(x + ("likeN" to JsonPrimitive(maxOf(0.0, n)))) else x })
            }) { Text(Like.text("post", id, (p["likeN"] as? JsonPrimitive)?.doubleOrNull)) }
            val cs = Board.comments(p)
            OldGHead(t("댓글"), cs.size)
            cs.forEach { c ->
                val mine = c.s("by") == me
                val canDel = !lockedNow && (if (mine) canW else Perm.can(b, "board", "full"))
                // 옛 .cmt{padding:10px 14px; border-bottom #12283e} · .cmthead{12.5px 600; span #93AABD} · .cmtbody{#dfe8f2; 14px; 1.6} · .ckdel{var(--td); 15px}
                Column(Modifier.fillMaxWidth().drawBehind { drawLine(OldColor.of(0x12283E, plook), androidx.compose.ui.geometry.Offset(0f, size.height),
                    androidx.compose.ui.geometry.Offset(size.width, size.height), 1.dp.toPx()) }.padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        // 옛 whoLink — 이름을 누르면 그 사람 프로필
                        WhoLink(c.s("by"), c.s("byName"), c["gone"]?.jsonPrimitive?.booleanOrNull == true, fontSize = 12.5.sp)
                        Text("  " + Board.date(c), fontSize = 12.5.sp, color = OldColor.of(0x93AABD, plook), modifier = Modifier.weight(1f))
                        if (canDel) TextButton({ scope.launch {
                            if (!needEdit("댓글을 삭제합니다.")) return@launch
                            if (!Say.ask(t("이 댓글을 삭제할까요?"), ok = t("삭제"), warn = true)) return@launch
                            // 옛 delComment — 누른 사이에 권한이 바뀌었을 수 있으니 지울 때 다시 본다 (내 댓글은 쓰기, 남의 댓글은 전체 권한)
                            if (!(if (mine) Perm.can(b, "board", "write") else Perm.can(b, "board", "full"))) { Say.tell(t("이 댓글은 삭제할 수 없습니다")); return@launch }
                            Board.save(b, Board.posts(b).map { x -> if (x.s("id") == id)
                                JsonObject(x + ("comments" to JsonArray(Board.comments(x).filter { it.s("id") != c.s("id") }))) else x })
                        } }) { Text("✕", color = OldColor.of(0x6B8298, plook), fontSize = 15.sp) }
                    }
                    Text(c.s("text") ?: "", fontSize = 14.sp, lineHeight = 1.6.em, color = OldColor.of(0xDFE8F2, plook))
                }
            }
            if (canW) MiniBtn(t("댓글 쓰기"), Modifier.fillMaxWidth(), big = true) { writeCmt() }   /* 옛 .mrbtn.big */
            Spacer(Modifier.height(40.dp))
        }
    }
    if (cmt) CommentWrite({ cmt = false }) { txt ->
        cmt = false
        if (!Perm.can(b, "board", "write")) { Say.tell(t("댓글을 쓸 권한이 없습니다")); return@CommentWrite }
        val c = buildJsonObject { put("id", Store.newId()); put("text", txt); put("by", Board.me() ?: ""); put("byName", Board.meName()); put("ts", News.isoNow()) }
        Board.save(b, Board.posts(b).map { x -> if (x.s("id") == id) JsonObject(x + ("comments" to JsonArray(Board.comments(x) + c))) else x })
    }
    if (report) ReportForm("boatPost", b.s("id") ?: "", buildJsonObject {
        put("postId", id); put("boatName", b.s("name") ?: "")
        put("snap", buildJsonObject { put("title", (p.s("title") ?: "").take(200)); put("body", (p.s("body") ?: "").take(3000))
            put("by", p.s("by") ?: ""); put("byName", p.s("byName") ?: ""); put("ts", p.s("ts") ?: "") })
    }, good = "신고했습니다.\n확인 후 조치하겠습니다.", more = "운영자에게는 신고하신 이 글만 전해집니다.") { report = false }
}

// 옛 writeComment — 내용 한 칸 (3줄)
@Composable
private fun CommentWrite(onClose: () -> Unit, onOk: (String) -> Unit) {
    var v by remember { mutableStateOf("") }
    var err by remember { mutableStateOf("") }
    // 옛 openForm — 맨 아래 [취소] [올리기]
    val okGo: () -> Unit = okGo@{
            val s = v.trim()
            if (s.isEmpty()) { err = t("내용을 입력해 주세요"); return@okGo }
            if (!Pub.badOk(listOf(s))) return@okGo          // ★ 밖으로 나가는 글 (옛 openForm filter)
            onOk(s)
    }
    FullPane(t("댓글"), onClose, foot = { FormFoot("올리기", okGo, onClose) }) {
        Column(Modifier.padding(16.dp)) {
            OutlinedTextField(v, { v = it; err = "" }, Modifier.fillMaxWidth(), minLines = 3, label = { Text(t("내용")) },
                textStyle = LocalTextStyle.current.copy(fontSize = 16.sp), placeholder = { Text(t("댓글을 입력해 주세요")) },
                isError = err.isNotEmpty(), supportingText = if (err.isNotEmpty()) ({ Text(err) }) else null, shape = OldFieldShape, colors = oldFieldColors())
        }
    }
}

// 옛 writePost — 말머리 · 제목 · 내용(글 편집기) · 외부 공개 · 글 삭제
@Composable
private fun PostWrite(b: JsonObject, id: String?, onClose: () -> Unit, onSaved: (String?) -> Unit) {
    BackHandler { onClose() }
    val sem = LocalSem.current
    val scope = rememberCoroutineScope()
    val p = id?.let { k -> Board.posts(b).firstOrNull { it.s("id") == k } }
    val kinds = Board.KINDS.filter { it.v != "notice" || Board.canNotice(b) }
    var kind by remember { mutableStateOf(p?.s("kind") ?: "free") }
    var title by remember { mutableStateOf(p?.s("title") ?: "") }
    var pub by remember { mutableStateOf(if (p?.get("pub")?.jsonPrimitive?.booleanOrNull == true) "1" else "0") }
    var err by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    val doc = rememberRichDoc(p?.let { Board.blocksOf(it) } ?: emptyList())
    fun ok() {
        if (busy) return
        val ttl = title.trim()
        if (ttl.isEmpty()) { err = t("제목을 넣어 주세요"); return }
        val blocks = doc.blocks()
        val photos = blocks.filter { it.s("t") == "photo" }.mapNotNull { it.s("v") }
        val plain = Txt.blocksText(blocks)
        if (plain.isBlank() && photos.isEmpty()) { Say.tell(t("내용을 입력해 주세요")); return }
        if (!Pub.badOk(listOf(ttl, plain))) return                 // ★ 밖으로 나가는 글 (옛 openForm filter)
        if (p == null && !Perm.can(b, "board", "write")) { Say.tell(t("글을 쓸 권한이 없습니다")); return }
        if (p != null && !Board.canEdit(b, p)) { Say.tell(t("이 글은 수정할 수 없습니다")); return }
        var k = if (Board.KINDS.any { it.v == kind }) kind else "free"
        if (k == "notice" && !Board.canNotice(b)) {
            if (p == null) Say.tell(t("공지는 게시판 관리 권한이 있어야 쓸 수 있습니다.\n일반 글로 올립니다."))
            k = if (p == null) "free" else (p.s("kind") ?: "free")
        }
        busy = true
        scope.launch {
            // ★ 사진을 창고로 보내고 주소만 남긴다 (글 하나에 700KB 가 들어가던 것)
            val st = Photos.store(photos)
            if (!st.ok) Say.tell(Photos.shortMsg(st.dropped, t("한 글")))
            val now = News.isoNow()
            val body = mapOf("kind" to JsonPrimitive(k), "title" to JsonPrimitive(ttl), "body" to JsonPrimitive(plain),
                "photos" to JsonArray(st.photos.map { JsonPrimitive(it) }), "thumbs" to JsonArray(st.thumbs.map { JsonPrimitive(it) }),
                "blocks" to JsonArray(st.fix(blocks)), "pub" to JsonPrimitive(pub == "1"))
            val all = Board.posts(b)
            val newId = p?.s("id") ?: Store.newId()
            val next = if (p != null) all.map { x -> if (x.s("id") == newId) JsonObject(x + body + ("edited" to JsonPrimitive(now))) else x }
                else all + JsonObject(body + mapOf("id" to JsonPrimitive(newId), "by" to JsonPrimitive(Board.me() ?: ""),
                    "byName" to JsonPrimitive(Board.meName()), "ts" to JsonPrimitive(now), "comments" to JsonArray(emptyList())))
            Board.save(b, next)
            busy = false
            onSaved(newId)
        }
    }
    // 옛 writePost openForm — del: 「글 삭제」(고칠 때) · 맨 아래 [글 삭제] [취소] [올리기/저장]
    val delGo: (() -> Unit)? = if (p != null) ({ scope.launch {
                if (!Say.ask(t("이 글을 삭제할까요?"), ok = t("삭제"), warn = true)) return@launch
                if (!Board.canEdit(b, p)) { Say.tell(t("이 글은 삭제할 수 없습니다")); return@launch }
                Photos.drop(Board.blocksOf(p).filter { it.s("t") == "photo" }.mapNotNull { it.s("v") } +
                    p.arr("thumbs").mapNotNull { (it as? JsonPrimitive)?.contentOrNull })
                Board.save(b, Board.posts(b).filter { it.s("id") != p.s("id") })
                onSaved(null)
    } ; Unit }) else null
    FullPane(t(if (p != null) "글 수정" else "새 글"), onClose,
        foot = { FormFoot(if (p != null) "저장" else "올리기", { ok() }, onClose, enabled = !busy, delText = "글 삭제", onDel = delGo) }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            PickField("말머리", kinds, kind) { kind = it }
            OutlinedTextField(title, { title = it; err = "" }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(t("제목")) },
                textStyle = LocalTextStyle.current.copy(fontSize = 16.sp), placeholder = { Text(t("제목")) },
                isError = err.isNotEmpty(), supportingText = if (err.isNotEmpty()) ({ Text(err) }) else null,
                keyboardOptions = KeyboardOptions.Default, shape = OldFieldShape, colors = oldFieldColors())
            Text(t("내용"), fontSize = 13.sp, color = sem.muted)
            RichEdit(doc, t("내용을 입력해 주세요"))
            PickField("외부 공개", listOf(Opt("0", "배 안에서만", "구성원만 볼 수 있습니다"),
                Opt("1", "공개", "배 소개 페이지에 실립니다 (게시판 공개가 켜져 있을 때)")), pub) { pub = it }
            if (busy) Text(t("사진 업로드 중…"), fontSize = 13.sp, color = sem.muted)
            Spacer(Modifier.height(40.dp))
        }
    }
}
