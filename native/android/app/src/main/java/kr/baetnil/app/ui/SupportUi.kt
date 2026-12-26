package kr.baetnil.app.ui

import android.content.Intent
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import kr.baetnil.app.I18n
import kr.baetnil.app.data.News
import kr.baetnil.app.t

// ★ 옛 앱 openSupport (서랍 「고객센터 · 건의하기」) 그대로 — openForm({ title:'고객센터', sub:'불편한 점, …',
//   okText:'보내기', fields: [문의 유형(pick, 기본 bug) · 내용(multi 6줄)] }) → sendSupport → 안 되면 메일(supportMail)
//   where 는 옛 supportInfo 의 「보던 곳」 (curTab/sub)
@Composable
fun SupportScreen(where: String, onClose: () -> Unit) {
    val ctx = LocalContext.current
    // ★ 창을 먼저 닫고 보낸다(옛 openForm). 창의 범위(rememberCoroutineScope)는 닫히면 같이 끊기므로 앱 범위로 돌린다
    val scope = remember { kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.SupervisorJob() + kotlinx.coroutines.Dispatchers.Main) }
    var kind by remember { mutableStateOf("bug") }
    var text by remember { mutableStateOf("") }
    var err by remember { mutableStateOf(false) }
    fun mail(k: String, msg: String) {
        runCatching { ctx.startActivity(Intent(Intent.ACTION_SENDTO, News.supportMailUri(k, msg, where)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
            .onFailure { Say.tell(t("메일 앱을 열지 못했습니다.") + "\n\n" + I18n.tsub("{addr}으로 보내 주세요.", mapOf("addr" to News.SUPPORT_MAIL)), kind = "bad") }
    }
    Dialog({ onClose() }, DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = panelBg()) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    TextButton({ onClose() }) { Text(t("취소")) }
                    Text(t("고객센터"), Modifier.weight(1f), fontWeight = FontWeight.Bold)
                    TextButton({
                        val msg = text.trim()
                        if (msg.isEmpty()) { err = true; return@TextButton }
                        val k = kind
                        onClose()
                        scope.launch {
                            when (val r = News.supportSend(k, msg, where)) {
                                null -> Say.tell(t("보내 주셔서 감사합니다.\n\n확인 후 수정하겠습니다."), kind = "good")
                                // 로그인 전이거나 인터넷이 없을 때 — 메일 길을 알려 준다
                                "" -> if (Say.ask(t("지금은 앱으로 보낼 수 없습니다.\n\n메일로 보내시겠습니까?"), t("보내기"))) mail(k, msg)
                                else -> if (Say.ask(t("보내지 못했습니다.\n\n") + r + t("\n\n메일로 보내시겠습니까?"), t("보내기"))) mail(k, msg)
                            }
                        }
                    }) { Text(t("보내기")) }
                }
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(t("불편한 점, 이상한 점, 필요한 기능을 알려 주세요"), fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text(t("문의 유형"), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 6.dp))
                    // 옛 .fpick · .fopt — 눌러서 고른다 (이름 · 설명)
                    News.SUPPORT_ASK.forEach { k ->
                        val on = kind == k.v
                        val body: @Composable () -> Unit = {
                            Column(Modifier.fillMaxWidth()) {
                                Text(t(k.name), fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
                                Text(t(k.sub), fontSize = 13.sp)
                            }
                        }
                        if (on) OkButton({ kind = k.v }, Modifier.fillMaxWidth()) { body() }
                        else PlainButton({ kind = k.v }, Modifier.fillMaxWidth()) { body() }
                    }
                    Text(t("내용"), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 6.dp))
                    OutlinedTextField(text, { text = it; err = false }, Modifier.fillMaxWidth().heightIn(min = 150.dp), minLines = 6,
                        textStyle = TextStyle(fontSize = 16.sp),
                        placeholder = { Text(t("어떤 화면에서 무엇을 하셨을 때 문제가 생겼는지 입력해 주시면 빨리 수정할 수 있습니다"), fontSize = 16.sp) }, shape = OldFieldShape, colors = oldFieldColors())
                    if (err) Text(t("내용을 입력해 주세요"), color = MaterialTheme.colorScheme.error, fontSize = 13.sp)
                    Spacer(Modifier.height(40.dp))
                }
            }
        }
    }
}
