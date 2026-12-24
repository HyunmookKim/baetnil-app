package kr.baetnil.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import kr.baetnil.app.data.Store
import kr.baetnil.app.t

// ── 옛 앱 .statrow · .stat — 계기 숫자 (요트 계기판처럼 크고 가늘게, 상자 없이 가는 선으로만 나눈다)
//   .statrow{margin:16px 20px 6px; border-top/bottom:1px solid var(--bd2)}
//   .stat{flex:1; padding:16px 4px 15px} · .stat + .stat::before — 왼쪽 세로줄(위아래 16px 띄움)
//   .stat b{31px; weight 250; var(--th); letter-spacing -.03em} · .stat b.sl{24px} · .stat b small{.48em; weight 500}
//   .stat span{9.5px; weight 600; var(--td); letter-spacing .16em; margin-top 7px}
//   .stat.tapstat b — 밑줄(#2a5a8a, 5px 띄움) · .stat.pickstat span em ▾(흐리게) · i.mine 「직접 입력」(#E8B33C) · .statsub
data class OldStatCell(val big: String, val label: String, val dur: Boolean = false, val sl: Boolean = false,
                       val tap: Boolean = false, val caret: Boolean = false, val mine: Boolean = false, val sub: String = "",
                       val onTap: (() -> Unit)? = null)

// 옛 statDur — 숫자 뒤에 붙은 단위(시간 · 분 · h …)는 작게
fun statDur(s: String): AnnotatedString = buildAnnotatedString {
    var last = 0
    Regex("(\\d+(?:\\.\\d+)?)\\s*([^\\d\\s.][^\\d\\s]*)").findAll(s).forEach { m ->
        append(s.substring(last, m.range.first))
        append(m.groupValues[1])
        pushStyle(SpanStyle(fontSize = 0.48.em, fontWeight = FontWeight.Medium, letterSpacing = 0.em)); append("\u200A" + m.groupValues[2] + "\u2009"); pop()
        last = m.range.last + 1
    }
    append(s.substring(last))
}

@Composable
fun OldStatRow(cells: List<OldStatCell>, modifier: Modifier = Modifier) {
    val look = lookOf(Store.theme.collectAsState().value)
    val bd = OldColor.of(0xFFFFFF, 0.055, look)     // 옛 마지막 규칙 .statrow · .stat+.stat::before — rgba(255,255,255,.055)
    val th = OldColor.of(0xF1F7FC, look); val td = OldColor.of(0x6B8298, look)
    val ul = OldColor.of(0x2A5A8A, look); val yel = OldColor.of(0xE8B33C, look)
    Row(modifier.fillMaxWidth().padding(top = 16.dp, bottom = 6.dp).height(IntrinsicSize.Min)
        .drawBehind {
            val w = 1.dp.toPx()
            drawLine(bd, Offset(0f, w / 2), Offset(size.width, w / 2), w)
            drawLine(bd, Offset(0f, size.height - w / 2), Offset(size.width, size.height - w / 2), w)
        }) {
        cells.forEachIndexed { i, c ->
            Column(Modifier.weight(1f).fillMaxHeight()
                .then(if (c.onTap != null) Modifier.clickable { c.onTap.invoke() } else Modifier)
                .drawBehind {
                    if (i > 0) { val w = 1.dp.toPx(); val pad = 16.dp.toPx(); drawLine(bd, Offset(w / 2, pad), Offset(w / 2, size.height - pad), w) }
                }
                .padding(start = 4.dp, end = 4.dp, top = 16.dp, bottom = 15.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                val txt = if (c.dur) statDur(c.big) else AnnotatedString(c.big)
                Text(txt, Modifier.then(if (c.tap) Modifier.drawBehind {
                        val w = 1.dp.toPx(); val y = size.height + 2.dp.toPx()
                        drawLine(ul, Offset(0f, y), Offset(size.width, y), w)
                    } else Modifier),
                    fontSize = if (c.sl) 24.sp else 31.sp, fontWeight = FontWeight(250), color = th, letterSpacing = (-0.03).em,
                    lineHeight = (if (c.sl) 24 else 31).sp * 1.05f, maxLines = 1, softWrap = false, textAlign = TextAlign.Center)
                Text(buildAnnotatedString {
                    append(c.label)
                    if (c.caret) { pushStyle(SpanStyle(color = td.copy(alpha = td.alpha * 0.7f))); append(" ▾"); pop() }
                }, Modifier.padding(top = 7.dp), fontSize = 9.5.sp, fontWeight = FontWeight.SemiBold, color = td, letterSpacing = 0.16.em,
                    textAlign = TextAlign.Center, maxLines = if (c.caret) 1 else 2, softWrap = !c.caret)
                if (c.mine) Text(t("직접 입력"), Modifier.padding(top = 2.dp), fontSize = 10.5.sp, color = yel)
                if (c.sub.isNotEmpty()) Text(c.sub, Modifier.padding(top = 3.dp), fontSize = 10.sp, fontWeight = FontWeight.SemiBold,
                    color = td.copy(alpha = td.alpha * 0.8f), letterSpacing = 0.04.em, maxLines = 1, softWrap = false)
            }
        }
    }
}
