package kr.baetnil.app.ui

import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 검수 1 — 계정 삭제 (옛 앱 openWipe · askWipe · doWipe · wipeSay · wipeLocal 그대로, 4.132 · 5.29 · 5.40 · 5.45)
//   1. 무엇이 사라지는지 숫자로 먼저 보여 준다 (배 몇 척, 글 몇 개)
//   2. 정해진 글자를 그대로 적어야 지운다 — 잘못 눌러서 지워지면 안 된다
//   3. 계정을 못 지웠으면 지웠다고 하지 않는다 (기기 기록도 그대로 둔다)
@Composable
fun WipeScreen(onClose: () -> Unit, onSignOut: () -> Unit) {
    BackHandler { onClose() }
    val c = LocalContext.current
    val scope = rememberCoroutineScope()
    val boats by Store.boats.collectAsState(initial = emptyList())
    val mine = boats.filter { BoatDel.canDel(it) }
    val guest = boats.filter { !BoatDel.canDel(it) }
    var cnt by remember { mutableStateOf<Wipe.Cnt?>(null) }
    var cntFail by remember { mutableStateOf(false) }
    var ask by remember { mutableStateOf(false) }
    // 진행 상태 — "" 처음 화면, run 삭제 중, relogin 다시 로그인, fail 못 지움, done 지움
    var st by remember { mutableStateOf("") }
    LaunchedEffect(Unit) {
        if (Auth.user() == null) { Say.tell(t("로그인한 상태에서만 삭제할 수 있습니다")); onClose(); return@LaunchedEffect }
        // 몇 개인지는 세어 봐야 안다 — 화면은 먼저 띄우고 숫자만 나중에 채운다
        runCatching { Wipe.minePosts(false) }.onSuccess { cnt = it }.onFailure { cntFail = true }
    }
    fun online(): Boolean = runCatching {
        @Suppress("DEPRECATION")
        (c.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager).activeNetworkInfo?.isConnected == true
    }.getOrDefault(true)
    fun restart() {
        // 옛 앱 location.reload — 앱을 처음부터 다시 띄운다
        val i = c.packageManager.getLaunchIntentForPackage(c.packageName)?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        if (i != null) c.startActivity(i)
        Runtime.getRuntime().exit(0)
    }
    fun doWipe() = scope.launch {
        // ★ 5.40 — 인터넷이 없으면 시작하지 않는다. 클라우드만 반쯤 지워지고 계정은 남는다.
        if (!online()) { Say.tell(t("인터넷에 연결되어 있지 않습니다") + "\n\n" + t("인터넷 연결을 확인한 뒤 다시 시도해 주세요.")); return@launch }
        st = "run"
        // 0) 전에 지우다 만 배부터 — 계정이 없어지면 다시는 못 지운다
        runCatching { BoatDel.retry() }
        // 1) 내가 선주인 배 — 클라우드와 기기 양쪽
        for (b in mine) { val id = b.s("id") ?: continue; runCatching { BoatDel.local(id) }; runCatching { BoatDel.cloud(id) } }
        // 2) 커뮤니티에 올린 것
        runCatching { Wipe.minePosts(true) }
        // 3) 내 명부 기록
        runCatching { Wipe.userDoc() }
        // 4) 로그인 계정 자체
        val r = runCatching { Wipe.removeAuth() }.getOrDefault("fail")
        if (r == "relogin") { st = "relogin"; return@launch }
        if (r != "ok") { st = "fail"; return@launch }
        // 5) 이 기기에 남은 것 — 여기까지 왔으면 계정은 없어졌다
        Wipe.local(c)
        st = "done"
        delay(4000); restart()
    }
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClose) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
            Text(t("계정 삭제"), style = MaterialTheme.typography.titleLarge)
        }
        val muted = MaterialTheme.colorScheme.onSurfaceVariant
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            when (st) {
                "run" -> Text(t("삭제 중입니다. 앱을 닫지 말아 주세요…"))
                "relogin" -> {
                    // ★ 파이어베이스는 오래된 로그인으로는 계정을 못 지우게 한다. 기기 자료까지 지우면 사람만 붕 뜬다 — 멈추고 알린다
                    Text(Rich.safe(t("보안을 위해 <b>다시 로그인한 뒤</b>에 삭제할 수 있습니다.")))
                    Text(t("클라우드에 저장된 배 기록은 이미 삭제했고, 커뮤니티 글·댓글은 「탈퇴한 회원」으로 표시됩니다."))
                    Text(t("로그아웃했다가 다시 로그인하신 뒤 한 번 더 눌러 주세요."))
                    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                        MiniBtn(t("로그아웃"), big = true) {   // 옛 .mrbtn.big
                            Auth.out(); Prof.drop(); Spots.wipeDevice(); kr.baetnil.app.Trk.boatChanged(); onSignOut()
                        }
                    }
                }
                "fail" -> {
                    // ★ 5.40 — 계정을 못 지웠으면 지웠다고 하지 않는다. 앞 단계는 여러 번 해도 같다
                    Text(t("삭제하지 못했습니다.\n\n").trim() + "\n\n" + t("인터넷 연결을 확인한 뒤 다시 시도해 주세요."))
                    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                        MiniBtn(t("다시 시도"), big = true, red = true) { doWipe() }   /* 옛 .mrbtn.big.warn */
                    }
                }
                "done" -> {
                    Text(t("계정을 지웠습니다.") + "\n\n" + t("그동안 이용해 주셔서 감사합니다."))
                    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { MiniBtn(t("새로고침"), big = true) { restart() }   /* 옛 .mrbtn.big */ }
                }
                else -> {
                    // 옛 .mrnone(text-align:left) — 12.5px #7C93A8 · 위 26 · 줄 1.7
                    Text(Rich.safe(wEsc(t("삭제하면")) + " <b>" + wEsc(t("되돌릴 수 없습니다.")) + "</b> " +
                        wEsc(t("먼저 파일로 저장해 두시길 권합니다.")), OldColor.of(0x7C93A8, lookOf(Store.theme.value))), Modifier.padding(top = 26.dp),
                        fontSize = 12.5.sp, lineHeight = (12.5 * 1.7).sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.value)))
                    // 옛 openWipe — <button class="mrbtn big" onclick="backupData()">파일로 먼저 저장하기</button> (가운데)
                    Box(Modifier.fillMaxWidth().padding(vertical = 10.dp, horizontal = 12.dp), contentAlignment = Alignment.Center) {
                        MiniBtn(t("파일로 먼저 저장하기"), big = true) { scope.launch { backupData() } }
                    }
                    Text(t("삭제되는 항목"), Modifier.padding(top = 14.dp, bottom = 2.dp), fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.15.em,
                        color = OldColor.of(0x8398AC, lookOf(Store.theme.value)))   /* 옛 마지막 #mrPanel.full .mrsecthead #8398AC */
                    Line(t("내 배"), if (mine.isNotEmpty()) mine.joinToString(", ") { it.s("name") ?: "" } else t("없음"),
                        I18n.tsub("{n}척", mapOf("n" to mine.size)))
                    Line(t("배 기록"), t("물품·정비·수리·항해일지·서류·도면·게시판"))
                    Line(t("커뮤니티"), t("내가 올린 정박지·중고 장터"),
                        if (cntFail) t("계산 불가") else cnt?.let { I18n.tsub("{n}개", mapOf("n" to it.del)) } ?: t("집계 중…"))
                    Line(t("계정"), Auth.user()?.email ?: t("로그인 계정"))
                    Line(t("이 기기"), t("기기에 저장된 기록도 함께 삭제"))
                    if (guest.isNotEmpty()) {
                        // 옛 .mrnone 왼쪽 — 두 줄
                        Text(Rich.safe(I18n.tsub("<b>남의 배 {n}척</b>에 참여 중입니다 —", mapOf("n" to guest.size)) + " " +
                            wEsc(guest.joinToString(", ") { it.s("name") ?: "" })), color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, lineHeight = 21.25.sp)
                        Text(t("그 배의 기록은 삭제되지 않습니다. 다만 명부에 이름이 남을 수 있으니, 먼저 그 배의 선주에게 내보내 달라고 요청하시는 것이 좋습니다."), color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, lineHeight = 21.25.sp)
                    }
                    Text(t("남는 것"), Modifier.padding(top = 14.dp, bottom = 2.dp), fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.15.em,
                        color = OldColor.of(0x8398AC, lookOf(Store.theme.value)))   /* 옛 마지막 #mrPanel.full .mrsecthead #8398AC */
                    Line(t("커뮤니티 글·댓글"), t("글쓴이는 「탈퇴한 회원」으로 보입니다"),
                        if (cntFail) t("계산 불가") else cnt?.let { I18n.tsub("글 {a}개 · 댓글 {b}개", mapOf("a" to it.keep, "b" to it.cmt)) } ?: t("집계 중…"))
                    Text(t("탈퇴해도 커뮤니티에 쓴 글과 댓글은 삭제되지 않습니다. 삭제하고 싶은 글·댓글은 탈퇴하기 전에 직접 삭제해 주세요."), fontSize = 12.5.sp, lineHeight = 1.7.em, color = OldColor.of(0x7C93A8, lookOf(Store.theme.value)))   /* 옛 .mrnone 왼쪽 */
                    Text(t("문의·신고 기록 등은 정한 기간 동안 따로 보관합니다 (개인정보처리방침 참고)."), fontSize = 12.5.sp, lineHeight = 1.7.em, color = OldColor.of(0x7C93A8, lookOf(Store.theme.value)))   /* 옛 .mrnone 왼쪽 */
                    Box(Modifier.fillMaxWidth().padding(vertical = 12.dp), contentAlignment = Alignment.Center) {
                        MiniBtn(t("계정 삭제"), big = true, red = true) { ask = true }   /* 옛 .mrbtn.big.warn */
                    }
                }
            }
            Spacer(Modifier.height(40.dp))
        }
    }
    // 옛 askWipe — 확인 창 한 번으로는 잘못 눌린다. 정해진 글자를 그대로 적게 한다
    if (ask) AskText(t("정말 삭제할까요"), "",
        I18n.tsub("되돌릴 수 없습니다. 계속하려면 아래에 «{word}»를 그대로 입력해 주세요.", mapOf("word" to t(Wipe.WORD))),
        "확인 문구", Wipe.WORD, "삭제",
        form = true, check = { v -> if (!Wipe.wordOk(v, t(Wipe.WORD))) t("입력한 문구가 일치하지 않아 삭제하지 않았습니다.") else null }) { v ->
        ask = false
        if (v != null) doWipe()
    }
}

private fun wEsc(s: String) = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")

@Composable
private fun Line(lbl: String, mid: String, right: String? = null) {
    // 옛 .mrrow — .mrlbl · .mrm(12 · #8098AD) · b.mrv(15 · 450 · var(--th))
    val lk = lookOf(Store.theme.collectAsState().value)
    MrRow(lbl) {
        Text(mid, Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x8098AD, lk))
        if (right != null) Text(right, fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lk))
    }
}
