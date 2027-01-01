package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ── 공개 설정 › 소개 페이지 (옛 앱 INTRO_KINDS · openIntro · addIntro · moveIntro · delIntro · saveIntro)
//   배 소개(IntroUi.kt)와 같은 intro 를 고친다. 여기서는 글 · 사진 · 유튜브를 한 조각씩 붙인다.
@Composable
fun IntroPage(boatId: String, onClose: () -> Unit) {
    BackHandler { onClose() }
    val boats by Store.boats.collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    val sem = LocalSem.current
    val scope = rememberCoroutineScope()
    val b = boats.firstOrNull { it.s("id") == boatId }
    var add by remember { mutableStateOf("") }        // "text" · "video"
    if (b == null) { LaunchedEffect(Unit) { onClose() }; return }
    val intro = b.arr("intro").mapNotNull { it as? JsonObject }
    fun save(list: List<JsonObject>) = Store.saveBoat(JsonObject(b + ("intro" to JsonArray(list))))
    val picker = rememberPicker(false) { files ->
        scope.launch {
            // 도면과 같은 방식으로 줄여서 넣는다 — 원본은 너무 커서 저장이 안 된다
            val url = withContext(Dispatchers.Default) { files.firstOrNull()?.let { Photos.resize(it) } } ?: return@launch
            val st = Photos.store(listOf(url))
            save(intro + buildJsonObject { put("t", "photo"); put("v", st.photos.firstOrNull() ?: url) })
        }
    }
    if (add == "text") { IntroText({ add = "" }) { blocks -> add = ""; save(intro + blocks) }; return }
    FullPane(t("소개 페이지"), onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            // 옛 .mrnone 왼쪽(12.5 · #7C93A8 · 줄 1.7 · 위 26) — 꺼져 있으면 줄바꿈 뒤 굵게
            Text(androidx.compose.ui.text.buildAnnotatedString {
                append(t("글과 사진을 섞어서 쓰시면 됩니다."))
                if (!Pub.pubOn(b, "intro")) {
                    append("\n")
                    pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append(t("소개 페이지가 꺼져 있어 다른 사람에게 보이지 않습니다.")); pop()
                }
            }, Modifier.fillMaxWidth().padding(top = 16.dp), fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))
            if (intro.isEmpty()) NoneText(t("아직 아무것도 없습니다"))   // 옛 .mrnone
            intro.forEachIndexed { i, x ->
                val ln = OldColor.of(0x12283E, lookOf(Store.theme.collectAsState().value))
                // 옛 .introrow{padding 12 14 · 밑줄 #12283e}
                Column(Modifier.fillMaxWidth().drawBehind { drawLine(ln, androidx.compose.ui.geometry.Offset(0f, size.height - 0.5f), androidx.compose.ui.geometry.Offset(size.width, size.height - 0.5f), 1.dp.toPx()) }
                    .padding(horizontal = 14.dp, vertical = 12.dp)) {
                    Blocks(listOf(x))
                    // ★ 보기 전용일 때는 손대는 단추를 감춘다
                    if (!locked) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.End)) {
                        MiniBtn("↑") { scope.launch {
                            if (!needEdit("배 소개 순서를 변경합니다.") || i == 0) return@launch
                            save(intro.toMutableList().also { val k = it[i]; it[i] = it[i - 1]; it[i - 1] = k })
                        } }
                        MiniBtn("↓") { scope.launch {
                            if (!needEdit("배 소개 순서를 변경합니다.") || i >= intro.size - 1) return@launch
                            save(intro.toMutableList().also { val k = it[i]; it[i] = it[i + 1]; it[i + 1] = k })
                        } }
                        MiniBtn(t("삭제"), red = true) { scope.launch {
                            if (!needEdit("배 소개에서 삭제합니다.")) return@launch
                            if (!Say.ask(t("이 부분을 삭제할까요?"), ok = t("삭제"), warn = true)) return@launch
                            save(intro.filterIndexed { j, _ -> j != i })
                            if (x.s("t") == "photo") x.s("v")?.let { Photos.drop(listOf(it)) }
                        } }
                    }
                }
            }
            if (!locked) Row(Modifier.fillMaxWidth().padding(vertical = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally)) {
                PlainButton({ scope.launch { if (needEdit("배 소개에 추가합니다.")) add = "text" } }) { Text(t("+ 글")) }
                PlainButton({ scope.launch { if (needEdit("배 소개에 추가합니다.")) picker.album() } }) { Text(t("+ 사진")) }
                PlainButton({ scope.launch { if (needEdit("배 소개에 추가합니다.")) add = "video" } }) { Text(t("+ 유튜브")) }
            }
            Spacer(Modifier.height(40.dp))
        }
    }
    if (add == "video") AskText(t("유튜브 링크"), "", label = "유튜브 주소", ph = "https://youtu.be/...", ok = "추가",
        form = true, check = { v -> val s = v.trim(); if (s.isEmpty()) t("내용을 입력해 주세요") else if (!Regex("^https?://").containsMatchIn(s)) t("주소는 https:// 로 시작해야 합니다") else null }) { v ->
        add = ""
        val s = v?.trim() ?: return@AskText
        if (!Pub.badOk(listOf(s))) return@AskText          // ★ 밖으로 나가는 글 — 배 둘러보기에 그대로 실린다 (옛 openForm filter)
        save(intro + buildJsonObject { put("t", "video"); put("v", s) })
    }
}

// 옛 addIntro('text') — 내용(5줄) · 사진
@Composable
private fun IntroText(onClose: () -> Unit, onOk: (List<JsonObject>) -> Unit) {
    val sem = LocalSem.current
    val scope = rememberCoroutineScope()
    var v by remember { mutableStateOf("") }
    var err by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    val photos = remember { mutableStateListOf<String>() }
    val picker = rememberPicker(true) { files ->
        scope.launch { photos.addAll(withContext(Dispatchers.Default) { files.mapNotNull { Photos.resize(it) } }) }
    }
    fun ok() {
        if (busy) return
        val s = v.trim()
        if (s.isEmpty() && photos.isEmpty()) { err = t("내용을 입력해 주세요"); return }
        if (!Pub.badOk(listOf(s))) return                 // ★ 밖으로 나가는 글 (옛 openForm filter)
        busy = true
        scope.launch {
            // 소개 페이지는 배 문서 안에 들어간다 — 사진은 창고로 보내고 주소만
            val st = Photos.store(photos.toList())
            if (!st.ok) Say.tell(Photos.shortMsg(st.dropped, t("소개 페이지")))
            val out = ArrayList<JsonObject>()
            if (s.isNotEmpty()) out.add(buildJsonObject { put("t", "text"); put("v", s) })
            st.photos.forEach { u -> out.add(buildJsonObject { put("t", "photo"); put("v", u) }) }
            busy = false
            onOk(out)
        }
    }
    // 옛 introAdd openForm — 맨 아래 [취소] [추가]
    FullPane(t("글"), onClose, foot = { FormFoot("추가", { ok() }, onClose, enabled = !busy) }) {
        // 옛 #formBody — .frow
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 12.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            FField("내용", v, { v = it; err = "" }, ph = "배 소개, 연혁, 자랑거리 (사진과 함께 복사해 붙여넣어도 됩니다)", multi = true, rows = 5, err = err,
                onImages = { picker.paste(it) })   // 옛 onFormPaste
            // 옛 openForm 의 photos 칸 (label 「사진」 · 64 썸네일 · 번호 · ✕ · 「아직 사진이 없습니다」 · [+ 사진 추가])
            FLabel("사진")
            FormPhotos(photos, picker) { i -> photos.removeAt(i) }
            FHint()   // 옛 photos 칸 밑 .fhint
            if (busy) Text(t("사진 업로드 중…"), Modifier.padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)))   /* 옛 .fhint */
            Spacer(Modifier.height(40.dp))
        }
    }
}
