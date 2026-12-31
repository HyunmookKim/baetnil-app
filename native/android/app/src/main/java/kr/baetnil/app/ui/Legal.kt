package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kr.baetnil.app.data.Store
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.data.Json
import kr.baetnil.app.Loc
import kr.baetnil.app.t

// ★ 약관 및 정책 — 옛 앱 openLegal 그대로 (이용약관 · 개인정보처리방침 · 위치정보 이용약관, 위치정보 동의 · 철회).
//   글은 ci/legal-extract.js 가 빌드 때 옛 앱 LEGAL_DOCS 를 legalText 로 말마다 다 채워 뽑은 assets/i18n/legal.json (손으로 옮겨 적지 않는다).
//   ★ 법이 「앱 안에서 언제든 볼 수 있게」 하라는 것이다. 첫 화면 · 설정 › 앱 › 약관 · 개인정보 두 곳에서 연다.
object LegalDocs {
    private val raw: JsonObject by lazy {
        runCatching { Json.parse(I18n.app().assets.open("i18n/legal.json").bufferedReader().use { it.readText() }).jsonObject }.getOrDefault(JsonObject(emptyMap()))
    }
    val keys: List<String> get() = runCatching { raw["keys"]!!.jsonArray.map { it.jsonPrimitive.content } }.getOrDefault(emptyList())
    /** 옛 앱 legalSet — 고른 말의 판, 없으면 한국어(정본) */
    fun doc(k: String): Pair<String, String> {
        val d = (raw[I18n.lang()] as? JsonObject)?.get(k) as? JsonObject ?: (raw["ko"] as? JsonObject)?.get(k) as? JsonObject
        return (d?.get("title")?.jsonPrimitive?.content ?: "") to (d?.get("body")?.jsonPrimitive?.content ?: "")
    }
    // 옛 앱 legalText 뒤의 replace — 별 두 개로 감싼 말(**굵게**)을 굵은 글씨로
    fun bold(s: String): AnnotatedString = buildAnnotatedString {
        val re = Regex("\\*\\*([^*\\n]+)\\*\\*")
        var at = 0
        re.findAll(s).forEach { m ->
            append(s.substring(at, m.range.first))
            withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(m.groupValues[1]) }
            at = m.range.last + 1
        }
        append(s.substring(at))
    }
}

@Composable
fun LegalScreen(start: String = "terms", onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val keys = LegalDocs.keys
    var key by remember { mutableStateOf(if (start in keys) start else "terms") }
    val scope = rememberCoroutineScope()
    var on by remember { mutableStateOf(Loc.ok()) }
    val cs = MaterialTheme.colorScheme
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
            IconButton(onClose) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
            // 옛 머리줄 이름 #hNav .htit{19px; 500; -.03em; var(--th)} (FullPane 과 같다)
            Text(t("약관 및 정책"), fontWeight = FontWeight.Medium, fontSize = 19.sp, letterSpacing = (-0.03).em, color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))
        }
        // 옛 .subrow(사이 8 · 안 12 20 0) .tab — .subrow button 15px 450(고른 것 550) -.015em · 글 var(--tm), 고른 것 var(--th) · 바탕은 .tab
        val lk = lookOf(Store.theme.collectAsState().value)
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(start = 40.dp, end = 40.dp, top = 26.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            keys.forEach { k ->
                val sel = k == key
                Box(Modifier.oldTab(sel, lk) { key = k }, contentAlignment = androidx.compose.ui.Alignment.Center) {
                    Text(LegalDocs.doc(k).first, fontSize = 15.sp, fontWeight = if (sel) FontWeight(550) else FontWeight(450), letterSpacing = (-0.015).em,
                        maxLines = 1, color = OldColor.of(if (sel) 0xF1F7FC else 0x8AA0B4, lk))
                }
            }
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp)) {   // 옛 #mrPanel.full 안 여백 20
            SelectionContainer {
                // 옛 .postbody{#dfe8f2 · 14.5px} + 줄 1.65 · padding 12
                Text(LegalDocs.bold(LegalDocs.doc(key).second), Modifier.padding(12.dp).fillMaxWidth(), fontSize = 14.5.sp, lineHeight = (14.5 * 1.65).sp,
                    color = OldColor.of(0xDFE8F2, lookOf(Store.theme.collectAsState().value)))
            }
            if (key == "location") {
                // 옛 앱 .lgnote — 지금 동의 상태와 동의 · 철회 단추 (법 제24조 제1항 제1호)
                // 옛 .lgnote{margin 10 12; padding 11 12; 테두리 var(--bd); 모서리 10; 바탕 var(--sf); 14px; 줄 1.65}
                Column(Modifier.padding(horizontal = 12.dp, vertical = 10.dp).fillMaxWidth().background(LocalSem.current.card, RoundedCornerShape(10.dp))
                    .border(1.dp, LocalSem.current.line, RoundedCornerShape(10.dp)).padding(horizontal = 12.dp, vertical = 11.dp)) {
                    Text(when {
                        Auth.user() == null -> t("현재 위치는 로그인하신 분만 사용할 수 있습니다.")
                        on -> t("지금은 위치정보 수집에 동의하신 상태입니다.")
                        else -> t("현재 동의하지 않으신 상태이므로 위치정보를 수집하지 않습니다.")
                    })
                    Spacer(Modifier.height(10.dp))
                    // 옛 lgToggleConsent
                    val act: () -> Unit = {
                        scope.launch {
                            if (Loc.ok()) {
                                if (!Say.ask(t("위치정보 수집 동의를 철회할까요?\n\n철회하면 「지금 여기」, 현재 위치 날씨 등의 기능을 사용할 수 없습니다.\n이미 저장된 좌표는 그대로 남습니다. 항해 기록에서 따로 삭제하실 수 있습니다."), ok = t("철회"), warn = true)) return@launch
                                Loc.set(false)
                            } else {
                                if (Auth.user() == null) { Say.tell(t("현재 위치는 로그인하신 분만 사용할 수 있습니다.")); return@launch }
                                Loc.set(true)
                            }
                            on = Loc.ok()
                        }
                    }
                    if (on) WarnButton(act, Modifier.fillMaxWidth()) { Text(t("위치정보 수집 동의 철회")) }   // 옛 .mrbtn.warn
                    else OkButton(act, Modifier.fillMaxWidth()) { Text(t("위치정보 수집에 동의하기")) }
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}
