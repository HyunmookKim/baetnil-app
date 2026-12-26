package kr.baetnil.app.ui

import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kr.baetnil.app.data.Tr
import kr.baetnil.app.data.Store
import kr.baetnil.app.t

/** 글 위에 붙는 번역 한 줄 (옛 앱 trBar · .trbar) — src 는 글, cmt 는 댓글을 다 이어 붙인 것 (어느 말로 쓰였나 가릴 때만 쓴다) */
@Composable
fun TrBar(coll: String, id: String, src: String, cmt: String = "") {
    Tr.ver.collectAsState().value
    when (Tr.bar(coll, id, src, cmt)) {
        // 옛 .trbar{padding:8px 14px; #8a97a8; 12.5px; border-bottom #12283e} · 단추 .minib(원문 보기) · .minib.blu(번역 보기)
        "on" -> TrLine { Text(t("자동 번역된 글입니다"), fontSize = 12.5.sp, color = OldColor.of(0x8A97A8, lookOf(Store.theme.value)), modifier = Modifier.weight(1f))
            MiniBtn(t("원문 보기")) { Tr.off(coll, id) } }
        "busy" -> TrLine { Text(t("번역하는 중…"), fontSize = 12.5.sp, color = OldColor.of(0x8A97A8, lookOf(Store.theme.value))) }
        "go" -> TrLine { Spacer(Modifier.weight(1f)); MiniBtn(t("번역 보기"), blu = true) { Tr.go(coll, id) } }
        else -> {}
    }
}


@Composable
private fun TrLine(content: @Composable RowScope.() -> Unit) {
    Column(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp), content = content)
        HorizontalDivider(color = OldColor.of(0x12283E, lookOf(Store.theme.value)))
    }
}
