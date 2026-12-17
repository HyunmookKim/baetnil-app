package kr.baetnil.app.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.unit.dp

// ★ 2026-12-17 #98 사진 대조 — 옛 앱 #tabbar 의 그림 그대로 (svg viewBox 0 0 24 24 · 선 1.9 · 끝과 꺾임 둥글게 · 22px).
//   머티리얼 그림(집 · 돛배 · 배 · 사람들)과 모양이 달랐다. 색은 Icon 의 tint(옛 currentColor)를 따른다.
object TabIcons {
    private fun make(name: String, vararg d: String): ImageVector =
        ImageVector.Builder(name, 22.dp, 22.dp, 24f, 24f).apply {
            d.forEach {
                addPath(addPathNodes(it), fill = null, stroke = SolidColor(Color.Black), strokeLineWidth = 1.9f,
                    strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round)
            }
        }.build()

    val home: ImageVector = make("bt_tab_home", "M3 10.5 12 3l9 7.5", "M5 10v10h14V10")
    val boat: ImageVector = make("bt_tab_boat", "M3 17h18l-2.5 4H5.5z", "M5 17V9h14v8", "M12 9V3")
    val others: ImageVector = make("bt_tab_others", "M2 18h20l-2 3H4z", "M5 18v-6h9v6", "M14 12l4 6", "M9.5 12V8")
    // 동그라미(cx 9 cy 7 r 4)는 반원 둘로 그린다
    val community: ImageVector = make("bt_tab_community", "M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2",
        "M5 7a4 4 0 1 0 8 0a4 4 0 1 0-8 0", "M23 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75")
}
