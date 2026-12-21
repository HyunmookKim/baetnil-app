package kr.baetnil.app.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import kotlinx.serialization.json.JsonObject
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// 옛 앱 mrDetail contact — 사이트 줄 밑에 「전화 걸기 · 메일 쓰기 · 사이트 열기」 (적힌 것만)
@Composable
fun ContactLinks(o: JsonObject) {
    val ctx = LocalContext.current
    val ph = o.s("phone")?.trim().orEmpty()
    val em = o.s("email")?.trim().orEmpty()
    val st = o.s("site")?.trim().orEmpty()
    if (ph.isEmpty() && em.isEmpty() && st.isEmpty()) return
    fun go(i: Intent) { runCatching { ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } }
    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (ph.isNotEmpty()) Button({ go(Intent(Intent.ACTION_DIAL, Uri.parse("tel:" + ph))) }) { Text(t("전화 걸기")) }
        if (em.isNotEmpty()) OutlinedButton({ go(Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:" + em))) }) { Text(t("메일 쓰기")) }
        if (st.isNotEmpty()) OutlinedButton({
            openLink(ctx, if (st.startsWith("http://") || st.startsWith("https://")) st else "https://" + st)
        }) { Text(t("사이트 열기")) }
    }
}
