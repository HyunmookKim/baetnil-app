package kr.baetnil.app.ui

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch
import kr.baetnil.app.data.*
import kr.baetnil.app.t

/*
 * 운영자 화면 — 옛 앱 ADMIN_TABS · openAdmin · setAdminTab · adminFeat · setFeat 그대로.
 * ★ 운영자가 아니면 화면 자체를 열지 않는다. 갈래는 권한이 있는 것만 보인다.
 * ★ 이 화면에서 바꾸는 것은 서버 규칙이 다시 막는다. 여기서 통과시켜도 권한이 없으면 서버가 거절한다.
 */
private val adminScope = MainScope()

// 옛 앱 ADMIN_TABS — (k, 이름, 필요한 권한)
private val ADMIN_TABS = listOf(Triple("feat", "기능 잠금", "admin"))

@Composable
fun AdminScreen(onClose: () -> Unit) {
    val adm by News.admin.collectAsState()
    if (adm == null || !News.isAdmin(null) || News.amSeriesOnly()) {
        LaunchedEffect(Unit) { Say.tell(t("운영자만 볼 수 있습니다")); onClose() }
        return
    }
    val tabs = ADMIN_TABS.filter { it.third.isEmpty() || News.isAdmin(it.third) }
    var tab by rememberSaveable { mutableStateOf("") }
    if (tabs.none { it.first == tab }) tab = tabs.firstOrNull()?.first ?: ""
    FullPane(t("운영자"), onClose) {
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            tabs.forEach { (k, n, _) -> FilterChip(tab == k, { tab = k }, { Text(t(n)) }) }
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 40.dp)) {
            when (tab) {
                "feat" -> AdminFeat()
            }
        }
    }
}

// ── 기능 잠금 (옛 앱 adminFeat · setFeat)
@Composable
private fun AdminFeat() {
    val off by Feat.off.collectAsState()
    Text(t("문제가 생긴 기능을 즉시 잠글 수 있습니다. 앱을 업데이트하지 않아도 모든 사용자에게 바로 적용됩니다.") + "\n" +
        t("잠가도 이미 올린 자료는 삭제되지 않습니다. 잠금을 해제하면 그대로 다시 보입니다."),
        Modifier.padding(16.dp), fontSize = 13.sp, color = LocalSem.current.muted)
    Feat.FEATURES.forEach { f ->
        val on = f.k !in off
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(t(f.name), fontWeight = FontWeight.SemiBold)
                Text(t(f.why), fontSize = 12.5.sp, color = LocalSem.current.muted)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                FilterChip(!on, { setFeat(f.k, false) }, { Text(t("잠금")) })
                FilterChip(on, { setFeat(f.k, true) }, { Text(t("열림")) })
            }
        }
    }
}
private fun setFeat(k: String, on: Boolean) {
    if (!News.isAdmin(null)) { Say.tell(t("운영자만 바꿀 수 있습니다")); return }
    adminScope.launch {
        runCatching { Feat.set(k, on) }.onFailure { e -> Say.tell(t("변경하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad") }
    }
}
