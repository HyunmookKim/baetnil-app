package kr.baetnil.app.ui

import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.unit.dp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density

// ★ 세 테마 — 옛 앱 노을 · 흰색 · 검정 (사장님 5.20 「흰 화면도 있었으면」 · 「글 크기는 사용자가 정하게」).
//   옛 앱은 노을 색을 OKLab 규칙(btLook light·black)으로 바꿔 흰색·검정을 만든다.
//   아래 색은 그 규칙을 옛 앱 코드 그대로 돌려서 나온 값이다(노을 → 흰색 / 검정).
enum class Look { Sunset, Black, Light }
fun lookOf(k: String) = when (k) { "light" -> Look.Light; "black" -> Look.Black; else -> Look.Sunset }

// 뜻이 있는 색 (지남·임박·좋음) — 테마마다 옛 앱 규칙으로 바꾼 값
data class Sem(val red: Color, val amber: Color, val green: Color, val muted: Color, val card: Color, val line: Color, val look: Look = Look.Sunset)
val LocalSem = staticCompositionLocalOf { Sem(Color(0xFFF05B52), Color(0xFFE8B33C), Color(0xFF46B87C), Color(0xFF8AA0B4), Color(0xCC0E1D2B), Color(0xFF1B2E3E)) }

// ★ 2026-12-17 #93 사진 대조 — 카드는 옛 앱 마지막 규칙 .hcard{background:rgba(255,255,255,.05)} 를 btLook 으로 바꾼 값.
//   흰색 → rgba(1,1,1,.05)(흰 바탕 위 #F2F2F2), 검정 → rgba(255,255,255,.05)(검정 바탕 위 #0D0D0D). 옛 사진에서 잰 값과 같다.
private fun semOf(l: Look) = when (l) {
    Look.Sunset -> Sem(Color(0xFFF05B52), Color(0xFFE8B33C), Color(0xFF46B87C), Color(0xFF8AA0B4), Color(0x0DFFFFFF), Color(0xFF1B2E3E), Look.Sunset)
    // ★ 옛 5.71 — 검정에서 밝은 글씨의 푸른 기를 뺀다 (#8AA0B4 → #9B9DA0 · #D6E2EC → #DFE0E1 · #9CC6E8 → #BCC1C5 · #F1F7FC → #F5F6F7, 옛 black() 셈 그대로)
    Look.Black -> Sem(Color(0xFFF05B52), Color(0xFFE8B33C), Color(0xFF46B87C), Color(0xFF9B9DA0), Color(0x0DFFFFFF), Color(0xFF101214), Look.Black)
    Look.Light -> Sem(Color(0xFF830007), Color(0xFF461000), Color(0xFF004F0F), Color(0xFF233E55), Color(0x0D010101), Color(0xFFDAF0FF), Look.Light)
}

@Composable
fun BaetnilTheme(look: Look, size: String = "normal", content: @Composable () -> Unit) {
    val scheme = when (look) {
        // 노을 — 옛 앱 :root (--bg #081521 --sf #0E1D2B --sf2 #132633 --bd #1B2E3E --tx #D6E2EC --tm #8AA0B4 --ac #9CC6E8 --acd #08131F --acs #16344C --red #E4756A)
        Look.Sunset -> darkColorScheme(background = Color(0xFF081521), surface = Color(0xFF0E1D2B), surfaceVariant = Color(0xFF132633),
            surfaceContainer = Color(0xFF0E1D2B), surfaceContainerHigh = Color(0xFF132633), outline = Color(0xFF1B2E3E), outlineVariant = Color(0xFF1B2E3E),
            onBackground = Color(0xFFD6E2EC), onSurface = Color(0xFFD6E2EC), onSurfaceVariant = Color(0xFF8AA0B4),
            primary = Color(0xFF9CC6E8), onPrimary = Color(0xFF08131F), primaryContainer = Color(0xFF16344C), onPrimaryContainer = Color(0xFFF1F7FC),
            secondaryContainer = Color(0xFF16344C), onSecondaryContainer = Color(0xFFF1F7FC), error = Color(0xFFE4756A))
        // 검정 — 같은 색을 옛 앱 black() 으로
        Look.Black -> darkColorScheme(background = Color(0xFF000000), surface = Color(0xFF040505), surfaceVariant = Color(0xFF090B0C),
            surfaceContainer = Color(0xFF1D1E20), surfaceContainerHigh = Color(0xFF1D1E20), outline = Color(0xFF101214), outlineVariant = Color(0xFF101214),
            onBackground = Color(0xFFDFE0E1), onSurface = Color(0xFFDFE0E1), onSurfaceVariant = Color(0xFF9B9DA0),
            primary = Color(0xFFBCC1C5), onPrimary = Color(0xFF010101), primaryContainer = Color(0xFF14171A), onPrimaryContainer = Color(0xFFF5F6F7),
            secondaryContainer = Color(0xFF14171A), onSecondaryContainer = Color(0xFFF5F6F7), error = Color(0xFFE4756A))
        // 흰색 — 같은 색을 옛 앱 light() 로
        Look.Light -> lightColorScheme(background = Color(0xFFFFFFFF), surface = Color(0xFFEBEFF4), surfaceVariant = Color(0xFFDDF3FF),
            surfaceContainer = Color(0xFFDDF3FF), surfaceContainerHigh = Color(0xFFDDF3FF), outline = Color(0xFFDAF0FF), outlineVariant = Color(0xFFDAF0FF),
            onBackground = Color(0xFF040E17), onSurface = Color(0xFF040E17), onSurfaceVariant = Color(0xFF233E55),
            primary = Color(0xFF002347), onPrimary = Color(0xFFEDF1F6), primaryContainer = Color(0xFFD0EFFF), onPrimaryContainer = Color(0xFF010305),
            secondaryContainer = Color(0xFFD0EFFF), onSecondaryContainer = Color(0xFF010305), error = Color(0xFF7D0000))
    }
    // 글자 크기 — 옛 앱 LOOK_SIZES: 보통 15px · 크게 19px · 더 크게 23px
    val d = LocalDensity.current
    // ★ 옛 btLook fsMap — 한 배로 키우지 않고 FS_BIG · FS_BIGGER 표대로 (작은 글씨는 더, 큰 글씨는 덜, 30 이상 그대로)
    CompositionLocalProvider(LocalDensity provides (if (size == "big" || size == "bigger") OldDensity(d, size) else d), LocalSem provides semOf(look)) {
        MaterialTheme(colorScheme = scheme) {
            Box(Modifier.fillMaxSize()) {
                if (look == Look.Sunset) SunsetSky() else Canvas(Modifier.fillMaxSize()) { drawRect(scheme.background) }
                // 글자색을 정하지 않은 Text 가 검정(기본값)이 되지 않게 — 옛 앱 body{color:var(--tx)}
                CompositionLocalProvider(LocalContentColor provides scheme.onBackground) { content() }
            }
        }
    }
}

// ★ 옛 btLook fsMap · FS_BIG · FS_BIGGER (안드로이드 14 FontScaleConverter 표) — 글씨 크기(sp)를 표대로 바꾼 뒤 휴대폰 글꼴 배율을 얹는다
private val FS_BIG = arrayOf(8f to 9.2f, 10f to 11.5f, 12f to 13.8f, 14f to 16.4f, 18f to 19.8f, 20f to 21.8f, 24f to 25.2f, 30f to 30f)
private val FS_BIGGER = arrayOf(8f to 10.4f, 10f to 13f, 12f to 15.6f, 14f to 18.8f, 18f to 21.6f, 20f to 23.6f, 24f to 26.4f, 30f to 30f)
fun oldFs(px: Float, size: String): Float {
    val t = when (size) { "big" -> FS_BIG; "bigger" -> FS_BIGGER; else -> return px }
    if (px >= 30f) return px
    if (px <= t[0].first) return Math.round(px * t[0].second / t[0].first * 2) / 2f
    for (i in 0 until t.size - 1) {
        val (a0, b0) = t[i]; val (a1, b1) = t[i + 1]
        if (px >= a0 && px <= a1) return Math.round((b0 + (b1 - b0) * (px - a0) / (a1 - a0)) * 2) / 2f
    }
    return px
}
private class OldDensity(private val base: Density, private val size: String) : Density {
    override val density: Float get() = base.density
    override val fontScale: Float get() = base.fontScale
    override fun androidx.compose.ui.unit.TextUnit.toDp(): androidx.compose.ui.unit.Dp {
        val me = this
        if (me.type != androidx.compose.ui.unit.TextUnitType.Sp) return with(base) { me.toDp() }
        return with(base) { oldFs(me.value, size).sp.toDp() }
    }
}

// 노을 바탕 — 옛 앱 body 배경 SVG 그대로 (360×780, 위에 맞춰 폭으로 늘림): 하늘 띠 · 해 번짐 · 물에 비친 빛 · 아래 어둠
@Composable
fun SunsetSky() = Canvas(Modifier.fillMaxSize()) {
    drawRect(Color(0xFF040C15))
    val k = size.width / 360f
    scale(k, k, pivot = Offset.Zero) {
        val stops = arrayOf(0f to Color(0xFF122A44), 0.1063f to Color(0xFF2C5F86), 0.1530f to Color(0xFF7FA8C0), 0.1670f to Color(0xFFE6B48F),
            0.1706f to Color(0xFF10304C), 0.32f to Color(0xFF0C2437), 0.56f to Color(0xFF08192A), 0.80f to Color(0xFF06121F), 1f to Color(0xFF040C15))
        drawRect(Brush.verticalGradient(*stops, startY = 0f, endY = 780f), size = Size(360f, maxOf(780f, size.height / k)))
        drawOval(Brush.radialGradient(0f to Color(0xF2FFD9A8), 0.45f to Color(0x73F0A463), 1f to Color(0x00F0A463),
            center = Offset(126f, 131f), radius = 166f), topLeft = Offset(126f - 166f, 131f - 66f), size = Size(332f, 132f), alpha = 0.62f)
        listOf(Triple(95f, 143f, 61f) to 0.15f, Triple(85f, 147f, 96f) to 0.13f, Triple(90f, 153f, 45f) to 0.11f, Triple(82f, 159f, 128f) to 0.10f,
            Triple(65f, 164f, 69f) to 0.085f, Triple(79f, 170f, 160f) to 0.07f, Triple(39f, 177f, 94f) to 0.06f, Triple(79f, 185f, 187f) to 0.04f,
            Triple(12f, 193f, 120f) to 0.03f).forEach { (r, a) ->
            drawRoundRect(Color(0xFFFFE0BD), Offset(r.first, r.second), Size(r.third, 4f), CornerRadius(2.5f), alpha = a)
        }
    }
    // 옛 앱 위 겹 — 26vw 부터 78vw 사이를 어둡게 (글이 묻히지 않게)
    val w = size.width
    drawRect(Brush.verticalGradient(0f to Color(0x00040C15), (w * 0.26f / size.height) to Color(0x00040C15), (w * 0.33f / size.height) to Color(0xA8040C15),
        (w * 0.50f / size.height) to Color(0x99040C15), (w * 0.78f / size.height) to Color(0x00040C15), 1f to Color(0x00040C15)))
}

// ★ 옛 앱 .mrbtn.ok — 강조색 옅은 바탕 + 강조색 글씨, 모서리 11 (노을·검정 rgba(156,198,232,.19) · 흰색 --acs #D0EFFF).
//   머티리얼 Button 은 강조색 꽉 찬 바탕이라 흰색 테마에서 남색 덩어리가 되어 옛 앱과 달랐다 (#85 사진 비교).
//   그래서 화면의 「누르는 단추」 는 모두 이것으로 그린다. 받는 값은 Button 과 같다.
@Composable
fun OkButton(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true,
             contentPadding: androidx.compose.foundation.layout.PaddingValues = ButtonDefaults.ContentPadding,
             content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit) {
    // ★ 2026-12-17 #93 사진 대조 — 옛 앱 마지막 규칙(2231줄) .mrbtn.ok{background:rgba(22,58,86,.82);color:#CFE6F7;
    //   box-shadow:inset 0 0 0 1px rgba(156,198,232,.45)} 를 btLook(흰색 light() · 검정 black())으로 바꾼 값. 옛 단추는 테두리가 있다.
    val lk = LocalSem.current.look
    val bg = when (lk) { Look.Light -> Color(0xD1CEEDFF); Look.Black -> Color(0xEB1C1E21); else -> Color(0xD1163A56) }
    val fg = if (lk == Look.Light) Color(0xFF000D1C) else Color(0xFFCFE6F7)
    val bd = if (lk == Look.Light) Color(0x73002347) else Color(0x739CC6E8)
    Button(onClick, modifier, enabled, shape = androidx.compose.foundation.shape.RoundedCornerShape(11.dp),
        colors = ButtonDefaults.buttonColors(containerColor = bg, contentColor = fg,
            disabledContainerColor = bg.copy(alpha = bg.alpha * 0.45f), disabledContentColor = fg.copy(alpha = 0.45f)),
        border = androidx.compose.foundation.BorderStroke(1.dp, if (enabled) bd else bd.copy(alpha = bd.alpha * 0.45f)),
        elevation = null, contentPadding = contentPadding) { val rs = this
        // 옛 마지막 .tab.on,.mrbtn.ok{font-weight:550} · .tab,.mrbtn{13px; -.01em}
        ProvideTextStyle(MaterialTheme.typography.labelLarge.copy(fontSize = 13.sp, fontWeight = FontWeight(550), letterSpacing = (-0.01).em)) { rs.content() } }
}

// ★ 옛 판(#panel · #mrPanel · 전체 화면 창) 바탕 — 노을 #071522(마지막 규칙 1783줄) · 흰색 #FFFFFF · 검정 #000000 (btLook)
@Composable
fun panelBg(): Color = when (LocalSem.current.look) { Look.Light -> Color(0xFFFFFFFF); Look.Black -> Color(0xFF000000); else -> Color(0xFF071522) }

// ★ 옛 마지막 .hcard,.wxbox,…{background:rgba(9,24,39,.55)} · 모서리 18 (.hcard)
val OldCardShape = androidx.compose.foundation.shape.RoundedCornerShape(18.dp)
@Composable
fun oldCardColors(): CardColors {
    val lk = LocalSem.current.look
    val bg = when (lk) { Look.Light -> Color(0x8CEBF0F6); Look.Black -> Color(0xEB1D1E20); else -> Color(0x8C091827) }
    return CardDefaults.cardColors(containerColor = bg, contentColor = MaterialTheme.colorScheme.onSurface)
}

// ★ 옛 앱 #mrPanel input · #panel input (창 안 입력칸): 바탕 rgba(0,0,0,.28) · 테두리 1px var(--bd) · 모서리 10 ·
//   고르면 테두리 rgba(156,198,232,.55) (#searchWrap input:focus) — 아이폰 OldFieldStyle 과 같다
val OldFieldShape = androidx.compose.foundation.shape.RoundedCornerShape(10.dp)
@Composable
fun oldFieldColors(): TextFieldColors {
    val sem = LocalSem.current
    val bg = if (sem.look == Look.Light) Color(0x47FAFAFA) else Color(0x47000000)
    val fc = if (sem.look == Look.Light) Color(0x8C002347) else Color(0x8C9CC6E8)
    return OutlinedTextFieldDefaults.colors(focusedContainerColor = bg, unfocusedContainerColor = bg, disabledContainerColor = bg,
        errorContainerColor = bg, unfocusedBorderColor = sem.line, focusedBorderColor = fc, disabledBorderColor = sem.line.copy(alpha = sem.line.alpha * 0.6f))
}

// ★ 옛 앱 보통 단추 .mrbtn (2228줄) — background:rgba(9,24,39,.62); box-shadow:inset 0 0 0 1px rgba(255,255,255,.10); 글씨 --tx
@Composable
fun PlainButton(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true,
                contentPadding: androidx.compose.foundation.layout.PaddingValues = ButtonDefaults.ContentPadding,
                content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit) {
    val lk = LocalSem.current.look
    val bg = when (lk) { Look.Light -> Color(0x9EEBF0F6); Look.Black -> Color(0xEB1D1E20); else -> Color(0x9E091827) }
    val bd = if (lk == Look.Light) Color(0x1A010101) else Color(0x1AFFFFFF)
    val fg = MaterialTheme.colorScheme.onSurface
    Button(onClick, modifier, enabled, shape = androidx.compose.foundation.shape.RoundedCornerShape(11.dp),
        colors = ButtonDefaults.buttonColors(containerColor = bg, contentColor = fg,
            disabledContainerColor = bg.copy(alpha = bg.alpha * 0.45f), disabledContentColor = fg.copy(alpha = 0.45f)),
        border = androidx.compose.foundation.BorderStroke(1.dp, bd),
        elevation = null, contentPadding = contentPadding) { val rs = this
        // 옛 마지막 .tab,.mrbtn{font-size:13px; font-weight:450; letter-spacing:-.01em}
        ProvideTextStyle(MaterialTheme.typography.labelLarge.copy(fontSize = 13.sp, fontWeight = FontWeight(450), letterSpacing = (-0.01).em)) { rs.content() } }
}


// ★ 옛 앱 .mrbtn.warn — 마지막 규칙(2236줄) background:rgba(52,24,26,.7); color:#F0958C; box-shadow:inset 0 0 0 1px rgba(228,117,106,.35)
@Composable
fun WarnButton(onClick: () -> Unit, modifier: Modifier = Modifier, content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit) {
    val lk = lookOf(kr.baetnil.app.data.Store.theme.collectAsState().value)
    val bg = OldColor.of(0x34181A, 0.7, lk); val bd = OldColor.of(0xE4756A, 0.35, lk); val fg = OldColor.of(0xF0958C, lk)
    Button(onClick, modifier, shape = androidx.compose.foundation.shape.RoundedCornerShape(11.dp),
        colors = ButtonDefaults.buttonColors(containerColor = bg, contentColor = fg),
        border = androidx.compose.foundation.BorderStroke(1.dp, bd), elevation = null) { val rs = this
        ProvideTextStyle(MaterialTheme.typography.labelLarge.copy(fontSize = 13.sp, fontWeight = FontWeight(450), letterSpacing = (-0.01).em)) { rs.content() } }
}
