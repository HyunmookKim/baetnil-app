package kr.baetnil.app.ui

import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kr.baetnil.app.data.Tr
import kr.baetnil.app.t

/** 글 위에 붙는 번역 한 줄 (옛 앱 trBar · .trbar) — src 는 글, cmt 는 댓글을 다 이어 붙인 것 (어느 말로 쓰였나 가릴 때만 쓴다) */
@Composable
fun TrBar(coll: String, id: String, src: String, cmt: String = "") {
    Tr.ver.collectAsState().value
    when (Tr.bar(coll, id, src, cmt)) {
        "on" -> Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(t("자동 번역된 글입니다"), fontSize = 13.sp, color = LocalSem.current.muted, modifier = Modifier.weight(1f))
            OutlinedButton({ Tr.off(coll, id) }, contentPadding = PaddingValues(horizontal = 10.dp)) { Text(t("원문 보기"), fontSize = 13.sp) }
        }
        "busy" -> Text(t("번역하는 중…"), fontSize = 13.sp, color = LocalSem.current.muted, modifier = Modifier.padding(vertical = 4.dp))
        "go" -> Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), horizontalArrangement = Arrangement.End) {
            OutlinedButton({ Tr.go(coll, id) }, contentPadding = PaddingValues(horizontal = 10.dp)) { Text(t("번역 보기"), fontSize = 13.sp, color = MaterialTheme.colorScheme.primary) }
        }
        else -> {}
    }
}
