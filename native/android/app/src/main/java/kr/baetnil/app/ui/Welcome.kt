package kr.baetnil.app.ui

import android.app.Activity
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import kr.baetnil.app.Auth
import kr.baetnil.app.t

// ★ 첫 화면 — 옛 앱 openWelcome 과 같은 글·같은 차례 (사장님 2026-10-02 「앱을 처음 켜면 로그인 화면부터」).
@Composable
fun Welcome(onDone: () -> Unit) {
    val a = LocalContext.current as Activity
    val scope = rememberCoroutineScope()
    var err by remember { mutableStateOf<String?>(null) }
    var email by remember { mutableStateOf(false) }
    fun go(f: suspend () -> Unit) = scope.launch { err = null; runCatching { f() }.onSuccess { onDone() }.onFailure { err = it.message } }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(t("뱃일"), style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
        Text(t("배 한 척의 물품·정비·항해를 기록하고, 배 타는 사람들과 나누는 앱입니다."))
        Text(t("먼저 로그인해 주세요."), fontWeight = FontWeight.Bold)
        Text(t("로그인하면 사용하던 배와 기록을 그대로 불러오고, 휴대폰과 컴퓨터에서 같은 내용을 볼 수 있습니다."))
        Button({ go { Auth.google(a) } }, Modifier.fillMaxWidth()) { Text(t("Google로 계속하기")) }
        Button({ go { Auth.apple(a) } }, Modifier.fillMaxWidth()) { Text(t("Apple로 계속하기")) }
        Text(t("이용약관") + " · " + t("개인정보처리방침") + t("· 만 14세 미만은 가입할 수 없습니다."), style = MaterialTheme.typography.bodySmall)
        Text(t("또는"), Modifier.fillMaxWidth(), style = MaterialTheme.typography.bodySmall)
        OutlinedButton({ email = !email }, Modifier.fillMaxWidth()) { Text(t("이메일로 시작하기")) }
        if (email) EmailBox(::go)
        Text(t("구글(gmail) 계정이 없어도 됩니다.") + " " + t("사용 중인 어떤 이메일로도 가입할 수 있습니다."))
        Text(t("바다에서는 인터넷이 안 될 때가 있습니다. 그럴 때는 로그인 없이 이 기기에서만 사용하다가 나중에 로그인하셔도 됩니다."))
        err?.let { Text(it, color = MaterialTheme.colorScheme.error) }
        TextButton(onDone, Modifier.align(androidx.compose.ui.Alignment.CenterHorizontally)) { Text(t("나중에 하기")) }
    }
}

@Composable
private fun EmailBox(go: (suspend () -> Unit) -> Unit) {
    var em by remember { mutableStateOf("") }; var pw by remember { mutableStateOf("") }
    OutlinedTextField(em, { em = it }, label = { Text(t("이메일")) }, singleLine = true, modifier = Modifier.fillMaxWidth())
    OutlinedTextField(pw, { pw = it }, label = { Text(t("비밀번호")) }, singleLine = true,
        visualTransformation = PasswordVisualTransformation(), modifier = Modifier.fillMaxWidth())
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button({ go { Auth.emailIn(em.trim(), pw) } }) { Text(t("로그인")) }
        OutlinedButton({ go { Auth.emailUp(em.trim(), pw) } }) { Text(t("가입")) }
        TextButton({ go { Auth.reset(em.trim()) } }) { Text(t("비밀번호 찾기")) }
    }
}
