package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.t

/*
 * 연재 글 올리기 · 고치기 · 지우기 — 옛 앱 writeSeries · delSeries 그대로.
 * ★ 옮긴 글은 저자 · 매체 · 원문 링크가 반드시 있어야 한다 (허락 조건). 직접 쓴 글은 저자만 있으면 된다.
 * ★ 남이 올린 연재는 고치지 못한다 (규칙에서도 막혀 있다).
 */
@Composable
fun SeriesWrite(x: JsonObject?, rows: List<JsonObject>, onClose: () -> Unit, onSaved: (JsonObject) -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    var mine by remember { mutableStateOf(if (x != null) News.seriesMine(x) else true) }
    var sname by remember { mutableStateOf(x?.s("sname") ?: "") }
    var no by remember { mutableStateOf(x?.s("no")?.takeIf { it != "0" } ?: "") }
    var title by remember { mutableStateOf(x?.s("title") ?: "") }
    var author by remember { mutableStateOf(x?.s("author") ?: Me.name()) }
    var origTitle by remember { mutableStateOf(x?.s("origTitle") ?: "") }
    var source by remember { mutableStateOf(x?.s("source") ?: "") }
    var link by remember { mutableStateOf(x?.s("link") ?: "") }
    val doc = rememberRichDoc(if (x != null) News.seriesBody(x) else emptyList())
    var err by remember { mutableStateOf(mapOf<String, String>()) }
    var busy by remember { mutableStateOf(false) }

    fun ok() {
        if (busy) return
        fun bad(k: String, m: String) { err = mapOf(k to t(m)) }
        if (title.isBlank()) return bad("title", "제목을 넣어 주세요")
        if (author.isBlank()) return bad("author", "저자를 넣어 주세요")
        // ★ 옮긴 글일 때만 매체·원문 링크가 필수다. 그것이 허락 조건이다.
        if (!mine) {
            if (source.isBlank()) return bad("source", "매체 이름을 입력해 주세요.\n\n매체 이름 표기가 전재 허락 조건이므로 생략할 수 없습니다.")
            if (!Regex("^https?://", RegexOption.IGNORE_CASE).containsMatchIn(link.trim()))
                return bad("link", "원문 링크를 입력해 주세요 (https://로 시작).\n\n옮긴 글은 원문 링크가 게재 허락 조건이므로 반드시 있어야 합니다.")
        }
        // 편집기는 덩이를 그대로 돌려준다. 사진은 그 안에 섞여 있다.
        val blocks = doc.blocks()
        val plain = Txt.blocksText(blocks)
        val photos = blocks.filter { it.s("t") == "photo" }.mapNotNull { it.s("v") }
        if (plain.isBlank() && photos.isEmpty()) return bad("doc", "본문을 입력해 주세요")
        // ★ 밖으로 나가는 글 — 거른다 (옛 앱 openForm filter)
        if (!Pub.badOk(listOf(sname, title, author, origTitle, source, plain))) return
        err = emptyMap()
        busy = true
        scope.launch {
            try {
                // ★ 사진을 창고로 보내고 주소만 남긴다. 문서 안에 담으면 연재는 긴 글이라 금세 문서 한 개 크기(1MB)에 걸린다.
                val st = Photos.store(photos)
                if (!st.ok) Say.tell(Photos.shortMsg(st.dropped, t("한 연재 글")))
                val blocks2 = st.fix(blocks)
                val now = News.isoNow()
                val id = x?.s("id") ?: ("sr" + System.currentTimeMillis().toString(36) + java.util.UUID.randomUUID().toString().replace("-", "").take(4))
                val body = buildJsonObject {
                    put("id", id)
                    put("no", no.trim().toDoubleOrNull()?.let { if (it == Math.floor(it)) JsonPrimitive(it.toLong()) else JsonPrimitive(it) } ?: JsonPrimitive(0))
                    put("mine", mine)
                    put("sname", sname.trim())
                    put("title", title.trim())
                    put("origTitle", if (mine) "" else origTitle.trim())
                    put("author", author.trim())
                    put("source", if (mine) "" else source.trim())
                    put("link", if (mine) "" else link.trim())
                    // body 는 글자 그대로 남긴다 — 옛 판 앱이 이것을 읽는다
                    put("body", plain)
                    put("blocks", JsonArray(blocks2))
                    put("photos", JsonArray(st.photos.map { JsonPrimitive(it) }))
                    put("thumbs", JsonArray(st.thumbs.map { JsonPrimitive(it) }))
                    put("by", Me.uid())
                    put("byName", Me.name())
                    put("date", x?.s("date") ?: now)
                    put("ts", now)
                }
                News.seriesPut(body)
                News.loadSeries(true)
                onSaved(body)
            } catch (e: Exception) {
                // 쓴 글을 날리지 않는다 (옛 앱 formReopen) — 창은 그대로 둔다
                Say.tell(t("올리지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
            }
            busy = false
        }
    }
    @Composable
    fun Field(k: String, label: String, v: String, ph: String, onV: (String) -> Unit) {
        val e = err[k] ?: ""
        OutlinedTextField(v, { onV(it); err = emptyMap() }, Modifier.fillMaxWidth(), singleLine = true,
            label = { Text(t(label)) }, placeholder = { Text(t(ph)) }, isError = e.isNotEmpty(),
            supportingText = if (e.isNotEmpty()) ({ Text(e) }) else null,
            textStyle = LocalTextStyle.current.copy(fontSize = 16.sp), shape = OldFieldShape, colors = oldFieldColors())
    }
    // 옛 writeSeries openForm — 맨 아래 [취소] [올리기/저장]
    FullPane(t(if (x != null) "연재 수정" else "연재 글 올리기"), onClose,
        foot = { FormFoot(if (x != null) "저장" else "올리기", { ok() }, onClose, enabled = !busy) }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(t("옮긴 글은 저자 · 매체 · 원문 링크가 반드시 있어야 합니다 (허락 조건). 직접 쓴 글은 저자만 있으면 됩니다."), fontSize = 13.sp, color = sem.muted)
            PickField("글 종류", listOf(Opt("1", "직접 쓴 글", "기고 · 연재"), Opt("0", "옮긴 글", "원작자 허락을 받아 옮긴 글")), if (mine) "1" else "0") { mine = it == "1" }
            Field("sname", "연재 이름", sname, "예: 요트인을 위한 인공지능") { sname = it }
            val names = News.seriesNames(rows)
            if (names.isNotEmpty()) Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                names.forEach { n -> OldFilter(sname.trim() == n, { sname = n }, { Text(n) }) }
            }
            Field("no", "회차", no, "1") { no = it.filter { c -> c.isDigit() || c == '.' } }
            Field("title", "제목", title, "제목") { title = it }
            Field("author", "저자", author, "작성자") { author = it }
            Field("origTitle", "원제", origTitle, "옮긴 글일 때만") { origTitle = it }
            Field("source", "매체", source, "옮긴 글일 때만 · 예: Yacht Russia") { source = it }
            Field("link", "원문 링크", link, "옮긴 글일 때만 · https://…") { link = it }
            Text(t("본문"), fontSize = 13.sp, color = sem.muted)
            RichEdit(doc, t("본문"), isError = err.containsKey("doc"))
            err["doc"]?.let { Text(it, color = sem.red, fontSize = 13.sp) }
            if (busy) Text(t("사진 업로드 중…"), fontSize = 13.sp, color = sem.muted)
            Spacer(Modifier.height(30.dp))
        }
    }
}

// 연재 글 지우기 (옛 앱 delSeries) — true 면 지웠다
suspend fun seriesDelUI(x: JsonObject): Boolean {
    if (!needEdit("연재 글을 삭제합니다.")) return false
    if (!News.canDelSeries(x)) return false
    if (!Say.ask(t("이 연재 글을 삭제할까요?"), ok = t("삭제"), warn = true)) return false
    return try {
        News.seriesDel(x.s("id") ?: "")
        News.loadSeries(true)
        true
    } catch (e: Exception) {
        Say.tell(t("삭제하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        false
    }
}
