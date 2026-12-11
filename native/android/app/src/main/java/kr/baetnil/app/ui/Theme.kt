package kr.baetnil.app.ui

import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

// 세 테마 — 옛 앱의 노을·검정·흰과 같은 이름. 색은 옛 앱 index.html 의 테마 색에서 가져온다.
enum class Look { Sunset, Black, Light }

@Composable
fun BaetnilTheme(look: Look, content: @Composable () -> Unit) {
    val scheme = when (look) {
        Look.Sunset -> darkColorScheme(background = Color(0xFF0C2437), surface = Color(0xFF10304C),
            primary = Color(0xFFE6B48F), onBackground = Color(0xFFD7E6F2), onSurface = Color(0xFFD7E6F2))
        Look.Black -> darkColorScheme(background = Color(0xFF000000), surface = Color(0xFF121212),
            primary = Color(0xFF7FD1AC), onBackground = Color(0xFFE6E6E6), onSurface = Color(0xFFE6E6E6))
        Look.Light -> lightColorScheme(background = Color(0xFFFFFFFF), surface = Color(0xFFF3F6F9),
            primary = Color(0xFF1F5E8C))
    }
    MaterialTheme(colorScheme = scheme, content = content)
}
