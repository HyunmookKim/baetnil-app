package kr.baetnil.app.ui

import android.webkit.WebView
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 옛 앱 문서 › 이력 갈래 (4.128 docSub === 'papers') — 「넣어 둔 것」 과 「뽑는 것」 을 나눈다.
//   잠금(편집 중)을 안 붙인다 — 뽑아 보는 것은 고치는 일이 아니다.
@Composable
fun PapersScreen() {
    val scope = rememberCoroutineScope()
    var paper by remember { mutableStateOf<Pair<String, String>?>(null) }
    val look = lookOf(Store.theme.collectAsState().value)
    // 옛 cvExport
    fun cv() = scope.launch {
        val bid = Store.cur.value
        if (bid.isNullOrEmpty() || Store.boatDoc(bid) == null) { Say.tell(t("배를 먼저 등록해 주세요.")); return@launch }
        val p = runCatching { Paper.cvHtml(bid) }.getOrElse { e ->
            Say.tell(t("이력서를 만들지 못했습니다.") + "\n\n" + (e.message ?: e.toString()), kind = "bad"); return@launch }
        PStore.set("bt_cvdone", "1")   // ★ 뽑아 보신 것으로 친다
        paper = p
    }
    // 옛 crewCvExport
    fun crew() = scope.launch {
        val uid = Auth.user()?.uid
        if (uid.isNullOrEmpty()) { Say.tell(t("내 승선 이력을 출력하려면 먼저 로그인해 주세요.")); return@launch }
        val rows = runCatching { Paper.crewVoys(uid) }.getOrElse { e ->
            Say.tell(t("승선 이력을 만들지 못했습니다.") + "\n\n" + (e.message ?: e.toString()), kind = "bad"); return@launch }
        // ★ 4.138 — 문단이 나뉜 안내문은 큰 창으로 띄운다
        if (rows.isEmpty()) { Say.tell(t("아직 승선한 것으로 기록된 항해가 없습니다.") + "\n\n"
            + t("선장님이 항해일지의 「함께 탄 사람」에서 선택하시면 여기에 기록됩니다."), big = true); return@launch }
        paper = Paper.crewHtml(rows)
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp)) {
        PaperRow("배 이력서 만들기", "장비 · 정비 · 수리 · 항해를 한 장으로 정리합니다. 배를 팔거나 넘길 때 그대로 건네면 됩니다.") { cv() }
        HorizontalDivider()
        // ★ 배 이력서는 **배**의 종이고, 승선 이력은 **사람**의 종이다. 짝이라 나란히 둔다.
        PaperRow("내 승선 이력 출력", "언제, 어느 배로, 몇 해리를 항해했는지 한 장으로 출력합니다. 직접 입력하는 것이 아니라 배의 항해일지에서 그대로 가져옵니다.") { crew() }
        HorizontalDivider()
        Text(t("여기 있는 문서는 보관용 서류가 아니라 앱이 만들어 주는 문서입니다. 기록이 쌓일수록 내용이 채워집니다."),
            Modifier.fillMaxWidth().padding(top = 26.dp, bottom = 96.dp), fontSize = 12.5.sp, lineHeight = 21.sp,
            textAlign = TextAlign.Start, color = OldColor.of(0x7C93A8, look))   // 옛 .mrnone style="text-align:left"
    }
    paper?.let { (name, html) -> PaperView(name, html) { paper = null } }
}

@Composable
private fun PaperRow(title: String, sub: String, onClick: () -> Unit) {
    Column(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 2.dp, vertical = 17.dp)) {   // 옛 마지막 .mr{padding 17px 2px}
        Row(verticalAlignment = Alignment.CenterVertically) {
            // 옛 .mr 한 줄 — .cn{16.5 · 450 · #F1F7FC} + .chip 「한 장」 · .mrm{12 · #8098AD · 위 7}
            Text(t(title), fontSize = 16.5.sp, letterSpacing = (-0.02 * 16.5).sp, color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))
            Spacer(Modifier.width(6.dp))
            OChip(t("한 장"))
        }
        Text(t(sub), Modifier.padding(top = 7.dp), fontSize = 12.sp, lineHeight = 18.6.sp, color = OldColor.of(0x8098AD, lookOf(Store.theme.collectAsState().value)))
    }
}

// 옛 paperOpen — 뽑은 종이를 그 자리에서 보여 준다 (틀 안에 종이 HTML 그대로, 앱 화면과 안 섞인다)
//   ★ 옛 iframe sandbox="allow-same-origin" — 스크립트는 안 돈다. 여기 웹뷰도 스크립트를 끈 채로 둔다.
@Composable
fun PaperView(name: String, html: String, onClose: () -> Unit) {
    val scope = rememberCoroutineScope()
    val look = lookOf(Store.theme.collectAsState().value)
    BackHandler { onClose() }
    Dialog(onClose, DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = panelBg()) {
            Column(Modifier.fillMaxSize().statusBarsPadding().padding(12.dp)) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    TextButton(onClose) { Text(t("닫기")) }
                    Text(name, Modifier.weight(1f), fontWeight = FontWeight.Bold, maxLines = 1)
                    // 옛 paperSave — 파일에는 [인쇄] 단추를 그대로 둔다 (브라우저에서 열면 인쇄가 된다)
                    PlainButton({ scope.launch {
                        val fn = "$name.html"
                        tellSaved(Backup.saveHere(I18n.app(), "papers", fn, "text/html", html), fn)
                    } }) { Text(t("파일로 저장")) }
                }
                Spacer(Modifier.height(8.dp))
                val inApp = remember(html) { Paper.inApp(html) }
                AndroidView({ c -> WebView(c).apply {
                        settings.javaScriptEnabled = false
                        settings.allowFileAccess = false
                        setBackgroundColor(android.graphics.Color.WHITE)
                    } },
                    Modifier.fillMaxWidth().weight(1f).border(1.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(12.dp)),
                    update = { w -> w.loadDataWithBaseURL(null, inApp, "text/html", "utf-8", null) })
                Text(t("종이로 출력하거나 PDF로 만들려면 [파일로 저장]을 누른 뒤, 저장된 파일을 열어 인쇄해 주세요."),
                    Modifier.fillMaxWidth().padding(top = 12.dp), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, look))
            }
        }
    }
}
