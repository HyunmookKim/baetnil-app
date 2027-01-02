package kr.baetnil.app.ui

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
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.t

/*
 * ★ 계류장 › 배 소개 (옛 앱 openBoat('intro') · introInner · editIntro · addIntro('video') · moveIntro · delIntro · saveIntro 그대로)
 *   · 글과 사진을 한 편집기에서 섞어 쓴다 (소개글 쓰기 / 소개글 수정). 유튜브 줄은 편집기가 다루지 못해 따로 떼어 두고 뒤에 그대로 붙인다.
 *   · 줄마다 ↑ ↓ 삭제 (보기 전용이거나 공개(publish) 권한이 없으면 감춘다).
 *   · 사진은 창고로 보내고 주소만 배 문서에 남긴다 (배 문서는 동기화할 때마다 오간다).
 *   · 저장하면 배 문서와 공개 사본(boatPublic)이 함께 바뀐다 (Store.saveBoat → Pub.refresh).
 */
@Composable
fun IntroScreen(boatId: String, onPublish: () -> Unit, onClose: () -> Unit) {
    val boats by Store.boats.collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    val sem = LocalSem.current
    val scope = rememberCoroutineScope()
    val b = boats.firstOrNull { it.s("id") == boatId }
    var writing by remember { mutableStateOf(false) }
    var video by remember { mutableStateOf(false) }
    if (b == null) { LaunchedEffect(Unit) { onClose() }; return }
    val intro = b.arr("intro").mapNotNull { it as? JsonObject }
    val canEd = Perm.can(b, "publish", "write") && !locked
    fun save(list: List<JsonObject>) = Store.saveBoat(JsonObject(b + ("intro" to JsonArray(list))))
    if (writing) { IntroWrite(b, intro, { writing = false }) { save(it); writing = false }; return }
    FullPane(t("배 소개"), onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            // ★ 꼬리표(<b>)가 든 문장은 통째로 사전에 넣는다 (옛 앱 그대로)
            // 옛 .mrnone 왼쪽(12.5 · #7C93A8 · 줄 1.7 · 위 26) — 두 줄을 <br> 로 잇는다
            Text(androidx.compose.ui.text.buildAnnotatedString {
                append(Rich.safe(t("배를 소개하는 글입니다. <b>글과 사진을 함께 복사해 붙여넣으면 사진도 그 위치에</b> 들어갑니다.")))
                append("\n")
                append(Rich.safe(t(if (Pub.pubOn(b, "intro")) "지금은 <b>공개</b> 상태라 배 소개 페이지에 실립니다."
                    else "지금은 <b>꺼져 있어</b> 다른 사람에게 보이지 않습니다. 공개 설정에서 켤 수 있습니다.")))
            }, Modifier.fillMaxWidth().padding(top = 16.dp), fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))
            if (intro.isEmpty()) NoneText(t("아직 아무것도 없습니다"))   // 옛 .mrnone
            intro.forEachIndexed { i, x ->
                // 옛 .introrow — 한 조각 + ↑ ↓ 삭제
                val ln = OldColor.of(0x12283E, lookOf(Store.theme.collectAsState().value))
                // 옛 .introrow{padding 12 14 · 밑줄 #12283e}
                Column(Modifier.fillMaxWidth().drawBehind { drawLine(ln, androidx.compose.ui.geometry.Offset(0f, size.height - 0.5f), androidx.compose.ui.geometry.Offset(size.width, size.height - 0.5f), 1.dp.toPx()) }
                    .padding(horizontal = 14.dp, vertical = 12.dp)) {
                    Blocks(listOf(x))
                    if (canEd) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.End)) {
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
            if (canEd) {
                Row(Modifier.fillMaxWidth().padding(vertical = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally)) {
                    // 옛 .mrbtn.big.ok (14 · 20/11 · 높이 46 · 모서리 9)
                    MiniBtn(t(if (intro.isNotEmpty()) "소개글 수정" else "소개글 쓰기"), blu = true, big = true) { scope.launch {
                        // 옛 editIntro — 권한부터 본다 (누른 사이에 바뀌었을 수 있다)
                        if (!Perm.can(boats.firstOrNull { it.s("id") == boatId }, "publish", "write")) { Say.tell(t("수정할 권한이 없습니다")); return@launch }
                        if (needEdit("배 소개글을 수정합니다.")) writing = true } }
                    PlainButton({ scope.launch { if (needEdit("배 소개에 추가합니다.")) video = true } }) { Text("+ " + t("유튜브")) }
                }
                Row(Modifier.fillMaxWidth().padding(bottom = 14.dp), horizontalArrangement = Arrangement.Center) {
                    PlainButton(onPublish) { Text(t("공개 설정 열기")) }
                }
            } else {
                Text(Rich.safe(t("수정하려면 <b>공개(publish)</b> 권한이 있어야 합니다.") + "\n" +
                    t(if (kr.baetnil.app.Auth.user() != null) "등급 설정에서 권한을 켜 주세요." else "먼저 로그인해 주세요. (메뉴 › 로그인)")),
                    Modifier.fillMaxWidth().padding(top = 26.dp), color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, lineHeight = 21.25.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center)   // 옛 .mrnone
            }
            Spacer(Modifier.height(40.dp))
        }
    }
    // 옛 addIntro('video') — 유튜브 주소 한 칸
    if (video) AskText(t("유튜브 링크"), "", label = "유튜브 주소", ph = "https://youtu.be/...", ok = "추가",
        form = true, check = { v -> val s = v.trim(); if (s.isEmpty()) t("내용을 입력해 주세요") else if (!Regex("^https?://").containsMatchIn(s)) t("주소는 https:// 로 시작해야 합니다") else null }) { v ->
        video = false
        val s = v?.trim() ?: return@AskText
        if (!Pub.badOk(listOf(s))) return@AskText          // ★ 밖으로 나가는 글 — 배 둘러보기에 그대로 실린다 (옛 openForm filter)
        save(intro + buildJsonObject { put("t", "video"); put("v", s) })
    }
}

// 옛 editIntro — 소개글을 통째로 한 화면에서 쓴다. 유튜브 줄은 떼어 두고 뒤에 그대로 붙인다
@Composable
private fun IntroWrite(b: JsonObject, intro: List<JsonObject>, onClose: () -> Unit, onSave: (List<JsonObject>) -> Unit) {
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    val vids = remember { intro.filter { it.s("t") == "video" } }
    val doc = rememberRichDoc(intro.filter { it.s("t") != "video" })
    var busy by remember { mutableStateOf(false) }
    fun ok() {
        if (busy) return
        val blocks = doc.blocks()
        if (!Pub.badOk(listOf(Txt.blocksText(blocks)))) return     // ★ 밖으로 나가는 글 (옛 openForm filter)
        busy = true
        scope.launch {
            // ★ 소개는 배 문서 본체에 들어간다 — 사진은 창고로 보내고 주소만 남긴다
            val st = Photos.store(blocks.filter { it.s("t") == "photo" }.mapNotNull { it.s("v") })
            if (!st.ok) Say.tell(Photos.shortMsg(st.dropped, t("소개 페이지")))
            onSave(st.fix(blocks) + vids)
            busy = false
        }
    }
    // 옛 editIntro openForm — 맨 아래 [취소] [저장]
    FullPane(t("배 소개글"), onClose, foot = { FormFoot("저장", { ok() }, onClose, enabled = !busy) }) {
        // 옛 #formBody — .frow
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 12.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            FLabel("내용")
            RichEdit(doc, t("배 소개, 연혁, 자랑거리를 자유롭게 쓰세요"))
            if (busy) Text(t("사진 업로드 중…"), Modifier.padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)))   /* 옛 .fhint */
        }
    }
}
