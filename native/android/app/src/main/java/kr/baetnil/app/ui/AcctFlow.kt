package kr.baetnil.app.ui

import android.app.Activity
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.google.firebase.FirebaseNetworkException
import com.google.firebase.FirebaseTooManyRequestsException
import com.google.firebase.auth.FirebaseAuthException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.Loc
import kr.baetnil.app.t
import kr.baetnil.app.data.Store

// ★ 옛 authMsg 그대로 — 파이어베이스 오류 이름(ERROR_INVALID_EMAIL …)을 옛 앱의 code(invalid-email …) 꼴로 맞춰 본다.
//   알 수 없는 오류는 원인을 알 수 있게 코드를 함께 보여 준다. 문의를 받을 때도 이 코드가 있어야 원인을 찾을 수 있다.
object AuthMsg {
    fun code(e: Throwable): String = when {
        e is FirebaseAuthException -> e.errorCode.lowercase().removePrefix("error_").replace('_', '-')
        e is FirebaseTooManyRequestsException -> "too-many-requests"
        e is FirebaseNetworkException -> "network-request-failed"
        e.javaClass.simpleName.contains("Cancellation") -> "popup-closed"     // 구글 창을 닫았다
        else -> ""
    }
    fun of(e: Throwable): String {
        val c = code(e)
        if (c.contains("invalid-email")) return "이메일 형식을 확인해 주세요."
        if (c.contains("missing-password")) return "비밀번호를 입력해 주세요."
        if (c.contains("weak-password")) return "비밀번호는 6자 이상이어야 합니다."
        if (c.contains("email-already-in-use")) return "이미 가입된 이메일입니다. 로그인을 눌러 주세요."
        if (c.contains("invalid-credential") || c.contains("wrong-password") || c.contains("user-not-found")) return "이메일 또는 비밀번호가 맞지 않습니다."
        if (c.contains("too-many-requests")) return "시도가 많아 잠시 제한되었습니다. 잠시 후 다시 시도해 주세요."
        if (c.contains("network")) return "인터넷 연결을 확인해 주세요."
        if (c.contains("popup-closed")) return "로그인 창이 닫혔습니다."
        if (c.contains("operation-not-allowed")) return "해당 로그인 방식이 꺼져 있습니다."
        if (c.contains("user-disabled")) return "사용이 중지된 계정입니다."
        return if (c.isNotEmpty()) I18n.tsub("로그인하지 못했습니다. ({code})", mapOf("code" to c)) else "로그인하지 못했습니다."
    }
}

// ★ 로그인 전의 화면들 — 옛 openWelcome · openAccount(로그인 전) · openAgree · drawSignup 을 한 줄기로.
//   동의는 로그인 앞에 선다. 로그인하는 순간부터 개인정보가 서버로 간다. next 는 동의를 마친 뒤에 이어서 할 일이다.
@Composable
fun AuthFlow(start: String, onDone: () -> Unit, onExit: (() -> Unit)? = null) {
    val a = LocalContext.current as Activity
    val scope = rememberCoroutineScope()
    var pg by remember { mutableStateOf(start) }
    var next by remember { mutableStateOf<(() -> Unit)?>(null) }
    var legal by remember { mutableStateOf<String?>(null) }
    var acMsg by remember { mutableStateOf("") }           // 옛 #acMsg
    var welErr by remember { mutableStateOf<String?>(null) }
    // 로그인 화면에 적어 둔 값 — 동의를 다녀와도 그대로 손에 쥐고 간다 (옛 5.15 사장님 지적)
    var em by remember { mutableStateOf("") }; var pw by remember { mutableStateOf("") }
    fun gate(f: () -> Unit) { if (Loc.need()) { next = f; pg = "agree" } else f() }
    fun sign(back: String, f: suspend () -> Unit) = scope.launch {
        pg = back
        if (back == "acct") acMsg = "" else welErr = null
        try { f(); onDone() } catch (e: CancellationException) { throw e } catch (e: Exception) {
            if (back == "acct") acMsg = AuthMsg.of(e) else welErr = t(AuthMsg.of(e)) }
    }
    fun google(back: String) = gate { sign(back) { Auth.google(a) } }
    fun apple(back: String) = gate { sign(back) { Auth.apple(a) } }
    val su = remember { SuVals() }
    fun leave() { if (start == "welcome") pg = "welcome" else onExit?.invoke() }

    legal?.let { k -> LegalScreen(k) { legal = null }; return }
    when (pg) {
        "agree" -> {
            AgreeScreen(onLegal = { legal = it }, onCancel = { next = null; pg = "acct" }) {
                val n = next; next = null
                if (n != null) n() else pg = "acct"
            }
        }
        "signup" -> SignupScreen(su, onCancel = { pg = "acct" }, regate = { gate { su.redo = true; pg = "signup" } }, onDone = onDone)
        "acct" -> {
            BackHandler { leave() }
            AcctLogin(em, { em = it }, pw, { pw = it }, acMsg,
                onGoogle = { google("acct") }, onApple = { apple("acct") }, onLegal = { legal = it },
                onEmail = {
                    // 옛 doEmail(false)
                    val e1 = em.trim()
                    when {
                        e1.isEmpty() -> acMsg = "이메일을 입력해 주세요."
                        pw.isEmpty() -> acMsg = "비밀번호를 입력해 주세요."
                        else -> gate { pg = "acct"; acMsg = "처리 중…"
                            scope.launch {
                                try { Auth.emailIn(e1, pw); onDone() } catch (e: CancellationException) { throw e } catch (e: Exception) { acMsg = AuthMsg.of(e) }
                            } }
                    }
                },
                onSignup = { gate { pg = "signup" } },
                onReset = {
                    // 옛 doPwReset — 적어 둔 이메일로 재설정 메일을 보낸다
                    val e1 = em.trim()
                    if (e1.isEmpty()) acMsg = "이메일을 입력해 주세요."
                    else { acMsg = "처리 중…"
                        scope.launch {
                            try { Auth.reset(e1); acMsg = "비밀번호 재설정 메일을 보냈습니다. 메일함을 확인해 주세요." }
                            catch (e: CancellationException) { throw e } catch (e: Exception) { acMsg = AuthMsg.of(e) }
                        } }
                })
        }
        else -> WelcomeBody(welErr, onGoogle = { google("welcome") }, onApple = { apple("welcome") },
            onLegal = { legal = it }, onEmail = { pg = "acct" }, onLater = onDone)
    }
}

// 옛 .mrnone — 흐린 글씨 · 줄 사이 넓게
@Composable
private fun Note(s: String, @Suppress("UNUSED_PARAMETER") size: Int = 15) {
    // ★ 옛 마지막 규칙은 크기 하나 — .mrnone 12.5px #7C93A8 · 줄 1.7 (size 는 예전 부르는 곳 그대로 두려고 남김)
    Text(s, Modifier.fillMaxWidth(), color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, lineHeight = 21.25.sp)
}

// ★ 옛 openAccount — 로그인하지 않은 사람 (로그인 화면에는 로그인만 두고, 회원가입은 따로 연다 — 5.15)
@Composable
private fun AcctLogin(em: String, setEm: (String) -> Unit, pw: String, setPw: (String) -> Unit, msg: String,
                      onGoogle: () -> Unit, onApple: () -> Unit, onLegal: (String) -> Unit,
                      onEmail: () -> Unit, onSignup: () -> Unit, onReset: () -> Unit) {
    val sem = LocalSem.current
    Column(Modifier.fillMaxSize().statusBarsPadding().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(t("로그인"), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
        Note(t("로그인하지 않아도 이 기기에서 앱을 모두 사용할 수 있습니다.") + "\n" + t("여러 기기에서 함께 보거나, 다른 사람과 배를 같이 관리하려면 로그인해 주세요."))
        // 옛 loginBtns — 아이폰이 아니면 구글이 먼저
        MrRow { LoginBtn(apple = false, onClick = onGoogle) }
        MrRow { LoginBtn(apple = true, onClick = onApple) }
        ConsentLine(onLegal)
        Text(t("또는 이메일로"), Modifier.fillMaxWidth().padding(vertical = 6.dp), color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        SuField(t("이메일"), em, setEm, "name@example.com", kind = KeyboardType.Email)
        SuField(t("비밀번호"), pw, setPw, t("6자 이상"), secret = true)
        OkButton(onEmail, Modifier.fillMaxWidth().heightIn(min = 46.dp)) { Text(t("로그인"), fontWeight = FontWeight.SemiBold) }
        if (msg.isNotEmpty()) Note(t(msg), 14)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            MiniBtn(t("회원가입"), blu = true, onClick = onSignup)
            MiniBtn(t("비밀번호 찾기"), blu = true, onClick = onReset)
        }
        Spacer(Modifier.height(24.dp))
    }
}

// 옛 tsub('로그인하시면 {terms}과 {privacy}에 동의하신 것으로 간주합니다. …', {terms: 단추, privacy: 단추})
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ConsentLine(onLegal: (String) -> Unit) {
    val raw = t("로그인하시면 {terms}과 {privacy}에 동의하신 것으로 간주합니다. 만 14세 미만은 가입할 수 없습니다.")
    val parts = Regex("\\{(terms|privacy)\\}").split(raw)
    val keys = Regex("\\{(terms|privacy)\\}").findAll(raw).map { it.groupValues[1] }.toList()
    FlowRow(verticalArrangement = Arrangement.spacedBy(4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        parts.forEachIndexed { i, p ->
            p.split(" ").filter { it.isNotEmpty() }.forEach { w -> Text(w, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, modifier = Modifier.align(Alignment.CenterVertically)) }
            keys.getOrNull(i)?.let { k -> MiniBtn(t(if (k == "terms") "이용약관" else "개인정보처리방침"), blu = true) { onLegal(k) } }
        }
    }
}

// 옛 .suf — 이름표 위, 칸 아래. 잘못된 것은 그 칸 바로 밑에 빨간 줄로 (옛 fieldErr)
@Composable
private fun SuField(label: String, v: String, set: (String) -> Unit, ph: String, secret: Boolean = false,
                    kind: KeyboardType = KeyboardType.Password, err: String? = null) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(label, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
        OutlinedTextField(v, set, Modifier.fillMaxWidth(), singleLine = true, placeholder = { Text(ph) },
            isError = err != null, keyboardOptions = KeyboardOptions(keyboardType = if (secret) KeyboardType.Password else kind),
            visualTransformation = if (secret) PasswordVisualTransformation() else androidx.compose.ui.text.input.VisualTransformation.None, shape = OldFieldShape, colors = oldFieldColors())
        if (err != null) Text(t(err), color = MaterialTheme.colorScheme.error, fontSize = 13.sp)
    }
}

// ★ 옛 drawAgree — 알약 단추로는 무엇을 켰는지 한눈에 안 들어온다. 네모 체크로 (다른 앱들이 다 그 모양이다)
@Composable
fun AgreeScreen(onLegal: (String) -> Unit, onCancel: () -> Unit, onOk: () -> Unit) {
    BackHandler { onCancel() }
    var chk by remember { mutableStateOf(mapOf("terms" to false, "privacy" to false, "age" to false, "loc" to false)) }
    val ok = chk["terms"]!! && chk["privacy"]!! && chk["age"]!!
    val all = ok && chk["loc"]!!
    Column(Modifier.fillMaxSize().statusBarsPadding().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        // 옛 .mrhead.nvbar — 왼쪽 「취소」, 가운데 제목
        Box(Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
            TextButton(onCancel, Modifier.align(Alignment.CenterStart)) { Text(t("취소")) }
            Text(t("시작하기 전에"), Modifier.align(Alignment.Center), fontWeight = FontWeight.Bold, fontSize = 17.sp)
        }
        Note(t("뱃일을 이용하시려면 아래에 동의해 주세요. 내용은 언제든 메뉴 › 설정 › 약관 · 개인정보 에서 다시 보실 수 있습니다."))
        // 옛 agreeAll — 다 켜져 있으면 다 끄고, 아니면 다 켠다
        val allBtn = { val on = !all; chk = chk.mapValues { on } }
        if (all) OkButton(allBtn, Modifier.fillMaxWidth()) { Text(t("모두 동의")) }
        else PlainButton(allBtn, Modifier.fillMaxWidth()) { Text(t("모두 동의")) }
        val tog = { k: String -> chk = chk + (k to !chk[k]!!) }
        AgRow(chk["terms"]!!, t("이용약관"), true, { tog("terms") }) { onLegal("terms") }
        AgRow(chk["privacy"]!!, t("개인정보 수집·이용"), true, { tog("privacy") }) { onLegal("privacy") }
        AgRow(chk["age"]!!, t("만 14세 이상입니다"), true, { tog("age") }, null)
        AgRow(chk["loc"]!!, t("위치정보 이용"), false, { tog("loc") }) { onLegal("location") }
        Note(t("위치정보에 동의하지 않아도 앱을 모두 이용할 수 있습니다. 이 경우 지점을 직접 선택해 주세요.") + "\n" + t("나중에 「지금 여기」를 누르시면 그때 다시 여쭙니다."), 13)
        // 옛 .mrnone 주황 — <b>…</b> 는 굵게
        val warn = t("이 앱의 날씨·물때·수심은 <b>참고 자료</b>입니다. 출항 여부와 정박 위치의 판단과 책임은 이용자에게 있습니다. (이용약관 제6조)")
        Text(buildAnnotatedString {
            var at = 0
            Regex("<b>(.*?)</b>").findAll(warn).forEach { m ->
                append(warn.substring(at, m.range.first))
                withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(m.groupValues[1]) }
                at = m.range.last + 1
            }
            append(warn.substring(at))
        }, color = Color(0xFFF0803C), lineHeight = 24.sp)
        // 옛 doAgree — 필수 세 개가 다 켜져야 넘어간다
        val go = {
            if (!ok) Say.tell(t("필수 항목 세 개에 모두 동의해 주셔야 합니다."))
            else { Loc.agreeSave(chk["loc"]!!); onOk() }
        }
        val lbl = if (ok) t("동의하고 계속") else t("필수 항목에 동의해 주세요")
        if (ok) OkButton(go, Modifier.fillMaxWidth().padding(vertical = 14.dp).heightIn(min = 46.dp)) { Text(lbl, fontWeight = FontWeight.SemiBold) }
        else PlainButton(go, Modifier.fillMaxWidth().padding(vertical = 14.dp).heightIn(min = 46.dp)) { Text(lbl, fontWeight = FontWeight.SemiBold) }
        Spacer(Modifier.height(24.dp))
    }
}

// 옛 .agrow — 네모 체크 · (필수)/(선택 사항) · 이름, 밑에 「내용 보기」
@Composable
private fun AgRow(on: Boolean, name: String, must: Boolean, onTog: () -> Unit, onDoc: (() -> Unit)?) {
    val cs = MaterialTheme.colorScheme
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.size(28.dp).clip(RoundedCornerShape(7.dp)).background(if (on) cs.primary else Color.Transparent)
            .border(2.dp, if (on) cs.primary else LocalSem.current.muted, RoundedCornerShape(7.dp)).clickable(onClick = onTog),
            contentAlignment = Alignment.Center) { if (on) Text("\u2713", color = cs.onPrimary, fontWeight = FontWeight.Bold) }
        Column(Modifier.weight(1f).clickable(onClick = onTog), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(buildAnnotatedString {
                withStyle(SpanStyle(fontWeight = FontWeight.Bold, color = if (must) Color(0xFFF0803C) else Color(0xFF7B8794))) {
                    append("(" + (if (must) t("필수") else t("선택 사항")) + ")")
                }
                append(" "); append(name)
            }, fontSize = 15.sp)
            if (onDoc != null) MiniBtn(t("내용 보기"), blu = true, onClick = onDoc)
        }
    }
}

// 가입 칸에 적은 값 — 동의를 다녀와도 그대로 (옛 doSignup 의 openAgree(()=>{ … 값을 다시 채우고 doSignup() }))
class SuVals {
    var em by mutableStateOf(""); var pw by mutableStateOf(""); var pw2 by mutableStateOf("")
    var redo = false
}

// ★ 옛 drawSignup · doSignup — 다른 앱들이 하는 순서 그대로: ① 약관 동의 ② 이메일·비밀번호·비밀번호 확인 ③ 가입하기
@Composable
private fun SignupScreen(su: SuVals, onCancel: () -> Unit, regate: () -> Unit, onDone: () -> Unit) {
    BackHandler { onCancel() }
    val scope = rememberCoroutineScope()
    val em = su.em; val pw = su.pw; val pw2 = su.pw2
    var ferr by remember { mutableStateOf<Pair<Int, String>?>(null) }      // 옛 fieldErr — 몇째 칸 · 무엇
    var msg by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    fun doSignup() {
        if (busy) return
        val em = su.em; val pw = su.pw; val pw2 = su.pw2
        ferr = null; msg = ""
        val e1 = em.trim()
        if (e1.isEmpty()) { ferr = 0 to "이메일을 입력해 주세요."; return }
        if (!Regex("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$").matches(e1)) { ferr = 0 to "이메일 형식을 확인해 주세요."; return }
        if (pw.length < 6) { ferr = 1 to "비밀번호는 6자 이상이어야 합니다."; return }
        if (pw != pw2) { ferr = 2 to "비밀번호가 일치하지 않습니다."; return }
        // ★ 동의는 이 화면에 오기 전에 받았다. 그래도 판이 바뀐 사이라면 한 번 더 — 값은 손에 쥐고 간다
        if (Loc.need()) { regate(); return }
        busy = true; msg = "처리 중…"
        scope.launch {
            try { Auth.emailUp(e1, pw); msg = ""; onDone() }
            catch (e: CancellationException) { throw e } catch (e: Exception) {
                val c = AuthMsg.code(e)
                msg = ""
                when {
                    c.contains("email-already-in-use") -> ferr = 0 to "이미 가입된 이메일입니다. 로그인을 눌러 주세요."
                    c.contains("invalid-email") -> ferr = 0 to "이메일 형식을 확인해 주세요."
                    c.contains("weak-password") -> ferr = 1 to "비밀번호는 6자 이상이어야 합니다."
                    else -> msg = AuthMsg.of(e)
                }
            } finally { busy = false }
        }
    }
    LaunchedEffect(Unit) { if (su.redo) { su.redo = false; doSignup() } }
    Column(Modifier.fillMaxSize().statusBarsPadding().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
            TextButton(onCancel, Modifier.align(Alignment.CenterStart)) { Text(t("취소")) }
            Text(t("회원가입"), Modifier.align(Alignment.Center), fontWeight = FontWeight.Bold, fontSize = 17.sp)
        }
        SuField(t("이메일"), em, { su.em = it }, "name@example.com", kind = KeyboardType.Email, err = ferr?.takeIf { it.first == 0 }?.second)
        SuField(t("비밀번호"), pw, { su.pw = it }, t("6자 이상"), secret = true, err = ferr?.takeIf { it.first == 1 }?.second)
        SuField(t("비밀번호 확인"), pw2, { su.pw2 = it }, t("비밀번호를 한 번 더 입력해 주세요"), secret = true, err = ferr?.takeIf { it.first == 2 }?.second)
        OkButton({ doSignup() }, Modifier.fillMaxWidth().heightIn(min = 46.dp)) { Text(t("가입하기"), fontWeight = FontWeight.SemiBold) }
        if (msg.isNotEmpty()) Note(t(msg), 14)
        Row(Modifier.fillMaxWidth().padding(top = 6.dp), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
            Text(t("이미 계정이 있으신가요?"), color = OldColor.of(0x8098AD, lookOf(Store.theme.collectAsState().value)), fontSize = 12.sp)   // 옛 .mrm
            Spacer(Modifier.width(6.dp))
            MiniBtn(t("로그인"), blu = true, onClick = onCancel)
        }
        Spacer(Modifier.height(24.dp))
    }
}
