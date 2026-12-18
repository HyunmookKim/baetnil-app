package kr.baetnil.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kr.baetnil.app.data.Store
import kr.baetnil.app.t

/**
 * 옛 앱 ask · tell · snack 를 그대로 — 화면 어디서든(화면이 없는 Trk 같은 곳에서도) 부른다.
 *   · tell(글)            — 기본은 화면 아래 잠깐 알림 (옛 4.101). 3초, 글이 40자 넘으면 5초.
 *   · tell(글, big=true)  — 한가운데 창, 단추 「확인」 하나 (앱 밖에서 뭔가 해야 다음이 되는 것)
 *   · ask(글, ok)         — 한가운데 창, 단추 「닫기」(no) · ok. 뒤로 가기는 「아니오」.
 * 창은 옛 앱처럼 하나씩 차례로 뜬다(tellShow 줄).
 */
object Say {
    class Job(val msg: String, val ok: String, val no: String?, val warn: Boolean, val res: CompletableDeferred<Boolean>)
    val q = MutableStateFlow<List<Job>>(emptyList())
    class Snack(val msg: String, val kind: String, val n: Long, val actName: String? = null, val act: (() -> Unit)? = null)
    val snack = MutableStateFlow<Snack?>(null)
    private var seq = 0L

    fun snack(msg: String, kind: String = "") { snack.value = Snack(msg, kind, ++seq) }
    // 옛 snack(글, {act:{name, fn}}) — 알림에 단추 하나 (되돌리기)
    fun snack(msg: String, kind: String, actName: String, act: () -> Unit) { snack.value = Snack(msg, kind, ++seq, actName, act) }
    // 옛 tellShow({title, btns}) — 단추 여럿 중 하나. 닫으면 null
    // ok = 옛 kind:'ok' (초록 단추) · msg = 옛 tellShow 의 msg (제목 밑 글)
    class Btn(val name: String, val v: String?, val warn: Boolean = false, val ok: Boolean = false)
    class Choice(val title: String, val btns: List<Btn>, val res: CompletableDeferred<String?>, val msg: String = "")
    val choice = MutableStateFlow<Choice?>(null)
    suspend fun choose(title: String, btns: List<Btn>, msg: String = ""): String? {
        val c = Choice(title, btns, CompletableDeferred(), msg)
        choice.value = c
        return c.res.await()
    }
    fun tell(msg: String, big: Boolean = false, kind: String = "") {
        if (!big) { snack(msg, kind); return }
        q.value = q.value + Job(msg, t("확인"), null, false, CompletableDeferred())
    }
    suspend fun ask(msg: String, ok: String = t("확인"), no: String = t("닫기"), warn: Boolean = false): Boolean {
        val j = Job(msg, ok, no, warn, CompletableDeferred())
        q.value = q.value + j
        return j.res.await()
    }
    fun done(j: Job, v: Boolean) { q.value = q.value - j; j.res.complete(v) }

    // ── 권한 창 — 액티비티가 켤 때 걸어 둔다 (registerForActivityResult 는 화면이 뜨기 전에만 걸 수 있다)
    var permAsk: ((Array<String>, (Map<String, Boolean>) -> Unit) -> Unit)? = null
    suspend fun perms(arr: Array<String>): Map<String, Boolean> {
        val f = permAsk ?: return emptyMap()
        val d = CompletableDeferred<Map<String, Boolean>>()
        f(arr) { d.complete(it) }
        return d.await()
    }
}

/** 옛 앱 #tellOv · #snack — MainActivity 맨 위에 한 번 깐다 */
@Composable
fun SayHost() {
    val q by Say.q.collectAsState()
    val look = lookOf(Store.theme.collectAsState().value)
    q.firstOrNull()?.let { j ->
        AlertDialog({ Say.done(j, false) },
            text = { Column(Modifier.verticalScroll(rememberScrollState())) { Text(j.msg) } },
            confirmButton = { TextButton({ Say.done(j, true) }) {
                Text(j.ok, fontWeight = FontWeight.Bold, color = if (j.warn) OldColor.of(0xE4756A, look) else MaterialTheme.colorScheme.primary)
            } },
            dismissButton = j.no?.let { n -> { TextButton({ Say.done(j, false) }) { Text(n) } } })
    }
    val ch by Say.choice.collectAsState()
    ch?.let { c ->
        fun fin(v: String?) { if (Say.choice.value === c) Say.choice.value = null; c.res.complete(v) }
        AlertDialog({ fin(null) }, title = { Text(c.title) },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    if (c.msg.isNotEmpty()) Text(c.msg, Modifier.padding(bottom = 6.dp), lineHeight = 21.sp)
                    c.btns.forEach { b ->
                        if (b.ok) OkButton({ fin(b.v) }, Modifier.fillMaxWidth().heightIn(min = 46.dp)) { Text(b.name) }
                        else OutlinedButton({ fin(b.v) }, Modifier.fillMaxWidth().heightIn(min = 46.dp)) {
                            Text(b.name, color = if (b.warn) OldColor.of(0xE4756A, look) else MaterialTheme.colorScheme.onSurface)
                        }
                    }
                }
            }, confirmButton = {})
    }
    val s by Say.snack.collectAsState()
    s?.let { sn ->
        // 옛 snack — 단추가 붙거나 글이 길면 5초
        LaunchedEffect(sn.n) { delay(if (sn.act != null || sn.msg.length > 40) 5000L else 3000L); if (Say.snack.value === sn) Say.snack.value = null }
        Box(Modifier.fillMaxSize().navigationBarsPadding().padding(bottom = 70.dp), contentAlignment = Alignment.BottomCenter) {
            val bd = when (sn.kind) { "bad" -> OldColor.of(0xE4756A, 0.5, look); "good" -> OldColor.of(0x5FB894, 0.45, look); else -> OldColor.of(0x1B2E3E, look) }
            Row(Modifier.padding(horizontal = 14.dp).widthIn(max = 520.dp)
                .background(OldColor.of(0x132633, 0.96, look), RoundedCornerShape(14.dp))
                .border(1.dp, bd, RoundedCornerShape(14.dp)).padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(sn.msg, Modifier.weight(1f, fill = false),
                    color = if (sn.kind == "bad") OldColor.of(0xF0B9B2, look) else OldColor.of(0xD6E2EC, look), fontWeight = FontWeight.Medium)
                if (sn.act != null && sn.actName != null) TextButton({ Say.snack.value = null; sn.act.invoke() }) {
                    Text(sn.actName, color = OldColor.of(0x7FD1AC, look), fontWeight = FontWeight.Bold)
                }
            }
        }
    }
}
