package kr.baetnil.app.ui

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.Modifier
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.unit.dp
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import kotlinx.serialization.json.JsonObject
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ── 문서 기록 (옛 앱 mrDetail vdoc · DOC_CYCLE · docCycleHint · vdocDue · VDOC_BEFORE)
object Vdoc {
    const val BEFORE = 90
    // ★ 나라마다 다른 주기 — 날짜는 앱이 채우지 않는다. 주기만 알려 준다 (지금은 일본만, 근거 있는 것만)
    private val CYCLE = mapOf("ja" to mapOf(
        "선박검사증서" to "정기검사(定期検査)는 6년마다입니다. 그 사이에 중간검사(中間検査)를 한 번 받습니다. 정기검사는 만료 3개월 전, 중간검사는 6개월 전부터 받을 수 있고, 그 기간에 받으면 다음 검사일이 앞당겨지지 않습니다.",
        "조종면허" to "소형선박조종면허증(小型船舶操縦免許証)은 5년마다 갱신합니다. 만료일 1년 전부터 갱신할 수 있습니다. 갱신 없이 만료되면 면허증이 실효되어 선장으로 탈 수 없습니다."))
    fun cycleHint(kind: String?): String = kind?.let { CYCLE[I18n.lang()]?.get(it) } ?: ""
}

// 종류 밑 — 그 나라 주기 안내 한 줄 (없으면 아무 말도 안 한다)
@Composable
fun VdocCycle(o: JsonObject) {
    val h = Vdoc.cycleHint(o.s("dkind")).ifEmpty { return }
    Text(t(h), Modifier.padding(start = 14.dp, end = 14.dp, bottom = 8.dp), fontSize = 12.sp, color = OldColor.of(0x8098AD, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrm · padding 0 14 8
}

// 만료일 밑 — 「{n}일 지남」 · 「{n}일 남음」 (지났으면 빨강, 미리 알림 안이면 노랑)
@Composable
fun VdocDue(o: JsonObject) {
    val (k, days) = Logic.vdocDue(o) ?: return
    // 옛 b.mrv — 15 · 450 · late #F05B52 · soon #E8B33C · 그 밖 #7b8794
    val c = OldColor.of(when (k) { "late" -> 0xF05B52; "soon" -> 0xE8B33C; else -> 0x7B8794 }, lookOf(Store.theme.collectAsState().value))
    Text(if (k == "late") I18n.tsub("{n}일 지남", mapOf("n" to -days)) else I18n.tsub("{n}일 남음", mapOf("n" to days)),
        fontWeight = FontWeight(450), color = c, fontSize = 15.sp)
}
