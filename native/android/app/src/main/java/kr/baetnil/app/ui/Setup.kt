package kr.baetnil.app.ui

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

/*
 * ===== 처음 켤 때 — 말 · 나라 고르기 (옛 openSetup · setupPick · setupSave, 5.31: 로그인 화면 → 로그인 또는 나중에 하기 → 여기)
 *   ★ 말을 바꾸면 나라도 그 말의 나라로 미리 옮겨 준다 — 사람이 다시 고를 수 있다.
 *   ★ 나라를 고르면 그 나라의 긴급 연락처와 출항 전 점검표가 새 배에 기본으로 들어간다. 이미 있는 기록은 절대 안 건드린다.
 */
private val SETUP_LANG_NAMES = mapOf("ko" to "한국어", "en" to "English", "ru" to "Русский", "ja" to "日本語")
private val CC_BY_LANG = mapOf("ko" to "kr", "ja" to "jp", "ru" to "ru")

fun setupDone(): Boolean = Store.prefGet("bt_setup") == "done"

@Composable
fun SetupScreen(onDone: () -> Unit) {
    var lang by remember { mutableStateOf(I18n.lang()) }
    var cc by remember { mutableStateOf(CC_BY_LANG[I18n.lang()] ?: "") }
    var other by remember { mutableStateOf(false) }
    val top = listOf("kr", "jp", "ru")
    key(lang) {
        Column(Modifier.fillMaxSize().statusBarsPadding().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(t("뱃일"), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
            Text(t("환영합니다. 두 가지만 선택해 주세요."), color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(t("언어 · Language"), Modifier.padding(top = 14.dp), fontWeight = FontWeight.Bold)
            I18n.LANGS.forEach { l ->
                PickRow(SETUP_LANG_NAMES[l] ?: l, l == lang) { I18n.setLang(l); lang = l; cc = CC_BY_LANG[l] ?: "" }
            }
            Text(t("어느 나라 바다에서 배를 타시나요?"), Modifier.padding(top = 14.dp), fontWeight = FontWeight.Bold)
            top.forEach { k -> PickRow(Cc.name(k), k == cc) { cc = k } }
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(t("다른 국가 또는 지역"), Modifier.weight(1f))
                OutlinedButton({ other = true }) { Text(if (cc.isNotEmpty() && cc !in top) Cc.name(cc) else t("선택"), fontSize = 16.sp) }
            }
            PickRow(t("선택 안 함"), cc.isEmpty()) { cc = "" }
            Text(t("선택하신 국가에 맞는 긴급 연락처와 출항 전 점검표가 기본으로 입력됩니다. 나중에 자유롭게 수정할 수 있습니다.") + "\n" +
                t("나중에 언어를 바꾸셔도 이 기록들은 그대로 유지됩니다."), Modifier.padding(top = 10.dp), fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            OkButton({
                I18n.setLang(lang); Store.setCc(cc); Store.prefSet("bt_setup", "done"); onDone()
            }, Modifier.fillMaxWidth().padding(top = 12.dp).height(56.dp)) { Text(t("시작하기"), fontSize = 17.sp) }
            Spacer(Modifier.height(30.dp))
        }
    }
    if (other) PickList(t("다른 국가 또는 지역"), Cc.options(cc).filter { it.first !in top }.map { Opt(it.first, it.second, tr = false) }, cc) { v ->
        other = false; if (v != null) cc = v
    }
}

@Composable
private fun PickRow(name: String, on: Boolean, pick: () -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(name, Modifier.weight(1f), fontSize = 16.sp)
        if (on) OkButton(pick) { Text(t("선택됨")) } else OutlinedButton(pick) { Text(t("선택")) }
    }
}
