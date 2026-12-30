package kr.baetnil.app.ui

import android.app.Activity
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.sp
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
import kr.baetnil.app.data.Store

// ★ 첫 화면 — 옛 앱 openWelcome 과 같은 글·같은 차례 (사장님 2026-10-02 「앱을 처음 켜면 로그인 화면부터」).
//   로그인 단추 · 이메일은 AuthFlow 가 맡는다 — 동의(openAgree)가 로그인 앞에 선다.
@Composable
fun Welcome(onDone: () -> Unit) = AuthFlow("welcome", onDone)

@Composable
internal fun WelcomeBody(err: String?, onGoogle: () -> Unit, onApple: () -> Unit, onLegal: (String) -> Unit,
                         onEmail: () -> Unit, onLater: () -> Unit) {
    // 옛 .mrnone — 12.5px #7C93A8 · 줄 1.7 · 굵은 글도 같은 색
    val nc = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value))
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(t("뱃일"), style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
        // 옛 앱 .mrnone — 흐린 글씨 · 줄 사이 넓게
        Text(buildAnnotatedString {
            append(t("배 한 척의 물품·정비·항해를 기록하고, 배 타는 사람들과 나누는 앱입니다.")); append("\n\n")
            withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(t("먼저 로그인해 주세요.")) }
            append(" " + t("로그인하면 사용하던 배와 기록을 그대로 불러오고, 휴대폰과 컴퓨터에서 같은 내용을 볼 수 있습니다."))   // 옛 5.72 — 굵은 글 뒤 한 칸
        }, Modifier.padding(top = 14.dp), color = nc, fontSize = 12.5.sp, lineHeight = 21.25.sp)
        // ★ 옛 앱 loginBtns — 아이폰이 아니면 구글이 먼저 (구글도 애플도 「내 단추가 남의 것보다 덜 눈에 띄면 안 된다」. 크기와 모양은 똑같이)
        //   애플은 안드로이드에도 낸다 — 안드로이드 쓰는 사람도 애플 아이디를 쓴다 (사장님 지적)
        MrRow { LoginBtn(apple = false, onClick = onGoogle) }
        MrRow { LoginBtn(apple = true, onClick = onApple) }
        // 이용약관 · 개인정보처리방침 — 누르면 옛 앱 openLegal 화면
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            MiniBtn(t("이용약관"), blu = true) { onLegal("terms") }
            Text("·", color = nc, fontSize = 12.5.sp)
            MiniBtn(t("개인정보처리방침"), blu = true) { onLegal("privacy") }
        }
        Text(t("· 만 14세 미만은 가입할 수 없습니다."), color = nc, fontSize = 12.5.sp)
        Text(t("또는"), Modifier.fillMaxWidth().padding(vertical = 6.dp), color = nc, fontSize = 12.5.sp, textAlign = TextAlign.Center)   // 옛 .mrnone 가운데 (padding 6 0)
        // 옛 openAccount() — 이메일 로그인 화면으로 (로그인과 회원가입은 다른 화면 — 5.15)
        MrRow { MiniBtn(t("이메일로 시작하기"), Modifier.fillMaxWidth(), big = true, onClick = onEmail) }
        Text(buildAnnotatedString {
            withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(t("구글(gmail) 계정이 없어도 됩니다.")) }
            append(" " + t("사용 중인 어떤 이메일로도 가입할 수 있습니다.")); append("\n\n")
            append(t("바다에서는 인터넷이 안 될 때가 있습니다. 그럴 때는 로그인 없이 이 기기에서만 사용하다가 나중에 로그인하셔도 됩니다."))
        }, color = nc, fontSize = 12.5.sp, lineHeight = 21.25.sp)
        err?.let { Text(it, color = MaterialTheme.colorScheme.error) }
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { MiniBtn(t("나중에 하기"), onClick = onLater) }
    }
}

// ★ 2026-12-17 #93 사진 대조 — 옛 로그인 화면은 단추마다 줄 칸에 들어 있다:
//   #mrPanel.full .mrrow{border-radius:14px;padding:13px 15px} 의 마지막 바탕 rgba(9,24,39,.5) 를 btLook 으로
@Composable
internal fun MrRow(content: @Composable () -> Unit) {
    val bg = when (LocalSem.current.look) { Look.Light -> Color(0x80EBF0F6); Look.Black -> Color(0xEB1D1E20); else -> Color(0x80091827) }
    Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(bg).padding(horizontal = 15.dp, vertical = 13.dp)) { content() }
}

// 옛 앱 .minib — 마지막 규칙(2228줄~): 유리 바탕 rgba(9,24,39,.62) · 안쪽 흰 1px(.10) · 글씨 var(--tx) · 모서리 11 · 12.5px 450 · 높이 40↑
//   .minib.blu = .tab.on{rgba(22,58,86,.82) · #CFE6F7 · 안쪽 rgba(156,198,232,.45)}
//   .minib.red{rgba(52,24,26,.7) · #F0958C · 안쪽 rgba(228,117,106,.35)} · .minib.grn{rgba(16,44,34,.72) · #6FB795 · 안쪽 rgba(95,184,148,.38)}
//   .mrbtn.big — 높이 46 · 모서리 9 · 14px
@Composable
fun MiniBtn(label: String, modifier: Modifier = Modifier, blu: Boolean = false, big: Boolean = false, red: Boolean = false, grn: Boolean = false, onClick: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val bg = when { red -> OldColor.of(0x34181A, 0.7, look); grn -> OldColor.of(0x102C22, 0.72, look); blu -> OldColor.of(0x163A56, 0.82, look); else -> OldColor.of(0x091827, 0.62, look) }
    val ln = when { red -> OldColor.of(0xE4756A, 0.35, look); grn -> OldColor.of(0x5FB894, 0.38, look); blu -> OldColor.of(0x9CC6E8, 0.45, look); else -> OldColor.of(0xFFFFFF, 0.10, look) }
    val fg = when { red -> OldColor.of(0xF0958C, look); grn -> OldColor.of(0x6FB795, look); blu -> OldColor.of(0xCFE6F7, look); else -> OldColor.of(0xD6E2EC, look) }
    val sh = RoundedCornerShape(if (big) 9.dp else 11.dp)
    Box(modifier.heightIn(min = if (big) 46.dp else 40.dp).clip(sh).background(bg).border(1.dp, ln, sh)
        .clickable(onClick = onClick).padding(horizontal = if (big) 20.dp else 14.dp, vertical = if (big) 11.dp else 7.dp),
        contentAlignment = Alignment.Center) {
        Text(label, color = fg, fontSize = if (big) 14.sp else 12.5.sp, fontWeight = if (big) FontWeight.SemiBold else FontWeight(450))
    }
}

// ★ 로그인 단추 — 옛 앱 .lgbtn · .lg-g · .lg-a 그대로. 구글 · 애플이 정해 둔 모양에서 벗어나면 안 된다.
//   높이 50 · 모서리 10 · 15sp 굵게 · 왼쪽에 로고 20, 글씨는 가운데. 두 단추의 크기 · 모서리 · 글자 크기를 똑같이 둔다.
//   구글 어두운 테마 #131314 · 글씨 #E3E3E3 · 테두리 #8E918F / 애플 검정 #000 · 흰 글씨
@Composable
internal fun LoginBtn(apple: Boolean, onClick: () -> Unit) {
    val shape = RoundedCornerShape(10.dp)
    Row(Modifier.fillMaxWidth().height(50.dp).clip(shape).background(if (apple) Color.Black else Color(0xFF131314))
        .border(1.dp, if (apple) Color.Black else Color(0xFF8E918F), shape).clickable(onClick = onClick).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Canvas(Modifier.size(20.dp)) {
            val box = if (apple) 170f else 48f
            scale(size.minDimension / box, pivot = Offset.Zero) {
                if (apple) drawPath(PathParser().parsePathString(SVG_APPLE).toPath(), Color.White)
                else SVG_G.forEach { (c, d) -> drawPath(PathParser().parsePathString(d).toPath(), Color(c)) }
            }
        }
        Text(t(if (apple) "Apple로 계속하기" else "Google로 계속하기"), Modifier.weight(1f).padding(end = 20.dp),
            color = if (apple) Color.White else Color(0xFFE3E3E3), fontSize = 15.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
    }
}

// ★ 로고는 앱 안에 그려 넣는다 — 옛 앱 SVG_G · SVG_APPLE 그대로. 파일로 받아오면 인터넷이 없을 때 안 뜬다.
//   크기 · 색 · 비율을 바꾸면 양쪽 다 규정 위반이다. 손대지 말 것.
private val SVG_G = listOf(
    0xFFEA4335 to "M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z",
    0xFF4285F4 to "M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z",
    0xFFFBBC05 to "M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z",
    0xFF34A853 to "M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z",
)
// ★ 한 줄로 둔다 (옛 앱: 토막내 이어 붙였더니 숫자 두 개가 붙어 길이 깨졌다)
private const val SVG_APPLE = "M150.37 130.25c-2.45 5.66-5.35 10.87-8.71 15.66-4.58 6.53-8.33 11.05-11.22 13.56-4.48 4.12-9.28 6.23-14.42 6.35-3.69 0-8.14-1.05-13.32-3.18-5.2-2.12-9.98-3.17-14.34-3.17-4.58 0-9.49 1.05-14.75 3.17-5.26 2.13-9.5 3.24-12.74 3.35-4.93.21-9.84-1.96-14.75-6.52-3.13-2.73-7.05-7.41-11.74-14.04-5.03-7.08-9.17-15.29-12.41-24.65-3.47-10.11-5.21-19.9-5.21-29.38 0-10.86 2.35-20.22 7.05-28.07 3.69-6.3 8.61-11.27 14.76-14.92 6.15-3.65 12.79-5.51 19.95-5.63 3.91 0 9.05 1.21 15.43 3.59 6.36 2.39 10.45 3.6 12.24 3.6 1.34 0 5.88-1.42 13.57-4.24 7.27-2.62 13.41-3.7 18.44-3.27 13.63 1.1 23.87 6.47 30.68 16.15-12.19 7.39-18.22 17.73-18.1 31 .11 10.34 3.86 18.94 11.23 25.77 3.34 3.17 7.07 5.62 11.22 7.36-.9 2.61-1.85 5.11-2.86 7.51zM119.11 7.24c0 8.1-2.96 15.67-8.86 22.67-7.12 8.32-15.73 13.13-25.07 12.37a25.2 25.2 0 0 1-.19-3.07c0-7.78 3.39-16.1 9.4-22.91 3-3.45 6.82-6.31 11.45-8.6 4.62-2.25 8.99-3.5 13.1-3.71.12 1.08.17 2.17.17 3.24z"
