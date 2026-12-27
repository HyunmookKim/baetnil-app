package kr.baetnil.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.ui.draw.clip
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
        // 옛 tellShow — .tellbox · .tellmsg · .tellbtns [닫기] [확인(.ok · warn 이면 .warn)]
        TellBox({ Say.done(j, false) }, msg = j.msg) {
            j.no?.let { n -> TellBtn(n) { Say.done(j, false) } }
            TellBtn(j.ok, if (j.warn) "warn" else "ok") { Say.done(j, true) }
        }
    }
    val ch by Say.choice.collectAsState()
    ch?.let { c ->
        fun fin(v: String?) { if (Say.choice.value === c) Say.choice.value = null; c.res.complete(v) }
        // 옛 tellShow({title, btns}) — 단추가 여럿이면 .tellbtns.col (한 줄에 하나, 너비 다 · 높이 46)
        TellBox({ fin(null) }, title = c.title, msg = c.msg, col = true) {
            c.btns.forEach { b -> TellBtn(b.name, when { b.ok -> "ok"; b.warn -> "warn"; else -> "" }, col = true) { fin(b.v) } }
        }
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


/** ★ 옛 #tellOv .tellbox — 바탕 --sf · 테두리 --bd · 모서리 16 · 안쪽 20 18 14 · 너비 340 까지.
 *  .telltit(--th 16px 800, 아래 8) · .tellmsg(--tx 14.5px · 줄 1.6 · 46vh 넘으면 굴림) · .tellbtns(오른쪽 · 사이 8 · 위 16) */
@Composable
fun TellBox(onDismiss: () -> Unit, title: String = "", msg: String = "", col: Boolean = false, extra: @Composable () -> Unit = {}, btns: @Composable () -> Unit) {
    val cs = MaterialTheme.colorScheme
    val shp = RoundedCornerShape(16.dp)
    androidx.compose.ui.window.Dialog(onDismiss, androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false, dismissOnClickOutside = false)) {
        Box(Modifier.fillMaxWidth().padding(22.dp), contentAlignment = Alignment.Center) {
            Column(Modifier.widthIn(max = 340.dp).fillMaxWidth().background(cs.surface, shp).border(1.dp, cs.outline, shp)
                .padding(start = 18.dp, end = 18.dp, top = 20.dp, bottom = 14.dp)) {
                if (title.isNotEmpty()) Text(title, Modifier.padding(bottom = 8.dp), color = cs.onSecondaryContainer, fontSize = 16.sp,
                    fontWeight = FontWeight.ExtraBold, lineHeight = 21.6.sp)
                if (msg.isNotEmpty()) Column(Modifier.heightIn(max = (androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp * 0.46f).dp)
                    .verticalScroll(rememberScrollState())) {
                    Text(msg, color = cs.onSurface, fontSize = 14.5.sp, lineHeight = 23.2.sp)
                }
                extra()
                if (col) Column(Modifier.fillMaxWidth().padding(top = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) { btns() }
                else Row(Modifier.fillMaxWidth().padding(top = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End)) { btns() }
            }
        }
    }
}

/** 옛 .tellbtns button — 둥근 알약 · 높이 42(.col 46, 너비 다) · 안쪽 10×17 · 14px 700.
 *  기본: 바탕 --sf2 · 테두리 --bd · 글 #C4C8CD / .ok: 바탕 · 테두리 --ac · 글 --acd / .warn: 바탕 없음 · 테두리 #5A3030 · 글 #E08A8A */
@Composable
fun TellBtn(label: String, kind: String = "", col: Boolean = false, onClick: () -> Unit) {
    val cs = MaterialTheme.colorScheme
    val look = lookOf(Store.theme.collectAsState().value)
    val shp = RoundedCornerShape(999.dp)
    val bg = when (kind) { "ok" -> cs.primary; "warn" -> androidx.compose.ui.graphics.Color.Transparent; else -> cs.surfaceVariant }
    val bd = when (kind) { "ok" -> cs.primary; "warn" -> OldColor.of(0x5A3030, look); else -> cs.outline }
    val fg = when (kind) { "ok" -> cs.onPrimary; "warn" -> OldColor.of(0xE08A8A, look); else -> OldColor.of(0xC4C8CD, look) }
    Box((if (col) Modifier.fillMaxWidth().heightIn(min = 46.dp) else Modifier.heightIn(min = 42.dp))
        .clip(shp).background(bg, shp).border(1.dp, bd, shp)
        .clickable(onClick = onClick).padding(horizontal = 17.dp, vertical = 10.dp), contentAlignment = Alignment.Center) {
        Text(label, color = fg, fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 2)
    }
}

/** 옛 .tellinp — askText 의 입력칸 (바탕 --sf2 · 테두리 --bd · 모서리 10 · 15px · 높이 44 · 안쪽 10×12 · 위 12) */
@Composable
fun TellInput(v: String, onV: (String) -> Unit, ph: String = "") {
    val cs = MaterialTheme.colorScheme
    val shp = RoundedCornerShape(10.dp)
    androidx.compose.foundation.text.BasicTextField(v, onV, Modifier.padding(top = 12.dp).fillMaxWidth().heightIn(min = 44.dp)
        .background(cs.surfaceVariant, shp).border(1.dp, cs.outline, shp).padding(horizontal = 12.dp, vertical = 10.dp),
        singleLine = true, textStyle = androidx.compose.ui.text.TextStyle(fontSize = 15.sp, color = cs.onSurface),
        cursorBrush = androidx.compose.ui.graphics.SolidColor(cs.onSurface),
        decorationBox = { inner -> Box(contentAlignment = Alignment.CenterStart) {
            if (v.isEmpty() && ph.isNotEmpty()) Text(ph, fontSize = 15.sp, color = cs.onSurfaceVariant)
            inner()
        } })
}
