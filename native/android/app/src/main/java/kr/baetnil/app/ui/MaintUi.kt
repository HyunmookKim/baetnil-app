package kr.baetnil.app.ui

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.border
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// 옛 앱 numU — 영어·러시아어는 띄우고, 한국어·일본어는 붙인다
private fun numU(n: Double, u: String): String {
    return Logic.n1(n) + (if (I18n.lang() == "ru" || I18n.lang() == "en") " " else "") + u
}

// ★ 옛 앱 mLastRow — 「마지막」 날짜 밑: 그 뒤 가동시간(앱이 기록에서 센다) · 상태, 「다음」 줄
@Composable
fun MaintLast(o: JsonObject) {
    val vr by Logic.vrFlow.collectAsState()
    val sem = LocalSem.current
    val s = remember(o, vr) { Logic.mStatus(o, vr) }
    val hrsOn = (Logic.pf(o, "hrs") ?: 0.0) > 0
    val used = remember(o, vr) { if (hrsOn) Logic.mHoursUsed(o, vr) else null }
    val left = remember(o, vr) { Logic.mHourLeft(o, vr) }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        // 옛 mLastRow — .mrv2(12px var(--tm)) 「가동시간 n시간」 · .st(12.5 · 500, 지남 600) ok/none var(--td) · soon var(--yel) · late var(--red)
        val lk = lookOf(Store.theme.collectAsState().value)
        if (used != null) Text(t("가동시간") + " " + numU(used, t("시간")), fontSize = 12.sp, color = OldColor.of(0x8AA0B4, lk))
        Spacer(Modifier.weight(1f))
        Text(s.text, fontSize = 12.5.sp, fontWeight = if (s.k == "late") FontWeight.SemiBold else FontWeight.Medium, letterSpacing = (0.01 * 12.5).sp, maxLines = 1,
            color = when (s.k) { "late" -> sem.red; "soon" -> sem.amber; else -> OldColor.of(0x6B8298, lk) })
    }
    val next = buildList {
        s.next?.let { add(it.toString()) }
        if (hrsOn && left != null) add(if (left < 0) I18n.tsub("{n}시간 지남", mapOf("n" to Logic.n1(-left)))
            else I18n.tsub("{n}시간 남음", mapOf("n" to Logic.n1(left))))
    }
    if (next.isNotEmpty()) Row(verticalAlignment = Alignment.CenterVertically) {
        // 옛 .mrlbl 「다음」 · b.mrv(450)
        val lk = lookOf(Store.theme.collectAsState().value)
        Text(t("다음"), Modifier.width(80.dp), fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, letterSpacing = (0.12 * 10.5).sp, color = OldColor.of(0x8398AC, lk))
        Text(next.joinToString(" · "), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lk))
    }
}

// ★ 옛 앱 정기점검 창 아래 — 이력 (그때 날짜들)
@Composable
fun MaintFoot(o: JsonObject) {
    val h = o.arr("history").mapNotNull { (it as? JsonObject)?.s("date") }
    if (h.isNotEmpty()) Text(t("이력") + ": " + h.joinToString(" · "), Modifier.padding(vertical = 4.dp), fontSize = 11.sp,
        color = OldColor.of(0x8AA0B4, lookOf(Store.theme.collectAsState().value)))   // 옛 .mhist{11px · var(--tm) · 위아래 4}
}

// ★ 옛 앱 runOnBox — 엔진이 돌고 있을 때 창 맨 위. 「지금 껐습니다」 는 class edt 라 보기 전용이면 감춰진다 (옛 body.locked .edt)
@Composable
fun RunOnBox(o: JsonObject, set: (JsonObject) -> Unit) {
    if (!Logic.runOn(o)) return
    val look = lookOf(Store.theme.collectAsState().value)
    val scope = rememberCoroutineScope()
    val locked by Store.locked.collectAsState()
    var now by remember { mutableStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { delay(30_000); now = System.currentTimeMillis() } }
    val min = Logic.runMins(o, now)
    val long = min != null && min > Kinds.RUN_MAXH * 60
    // 옛 .runon — 바탕 var(--sf) · 선 #2F6B4E · 모서리 15 · 안쪽 16 14 · 가운데
    //   .runlab(12 · 700 · .06em · #5FB894) · .runbig(34 · 800 · var(--th) · 위 6 아래 2) · .runsub(12 · var(--tm)) · .runwarn(12 · var(--yel) · 위 8 · 줄 1.5)
    Column(Modifier.padding(vertical = 4.dp).fillMaxWidth().background(OldColor.of(0x0E1D2B, look), RoundedCornerShape(15.dp))
        .border(1.dp, OldColor.of(0x2F6B4E, look), RoundedCornerShape(15.dp)).padding(horizontal = 14.dp, vertical = 16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        run {
            Text(t("엔진 가동 중"), fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = (0.06 * 12).sp, color = OldColor.of(0x5FB894, look))
            Text(if (min != null) Logic.durText(min / 60.0).ifEmpty { t("0분") } else "—", Modifier.padding(top = 6.dp, bottom = 2.dp), fontSize = 34.sp, fontWeight = FontWeight.ExtraBold,
                color = OldColor.of(0xF1F7FC, look))
            Text(I18n.tsub("{d} {t}부터", mapOf("d" to (o.s("date") ?: ""), "t" to Logic.hm(o.s("time") ?: ""))), fontSize = 12.sp, color = OldColor.of(0x8AA0B4, look))
            if (long) Text(I18n.tsub("{h}시간이 넘었습니다. 엔진 끄는 것을 잊으셨다면 시각을 수정해 주세요.", mapOf("h" to Kinds.RUN_MAXH)), Modifier.padding(top = 8.dp),
                fontSize = 12.sp, lineHeight = 18.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center, color = OldColor.of(0xD9AE63, look))
            if (!locked) OkButton({ scope.launch {
                if (!needEdit("엔진 가동을 마칩니다.")) return@launch
                // 옛 앱 runStop — 끈 시각을 찍고 가동시간을 셈해 넣고 바로 저장한다
                val x = Kinds.runSync(JsonObject(o + mapOf("endDate" to JsonPrimitive(today()), "endTime" to JsonPrimitive(nowHM()), "on" to JsonPrimitive(false))))
                Store.put("runs", x); set(x)
                Logic.runMins(x)?.let { Say.tell(I18n.tsub("엔진을 껐습니다. 가동 시간 {v}", mapOf("v" to Logic.durText(it / 60.0))), kind = "good") }
            } }, Modifier.fillMaxWidth().padding(top = 12.dp).heightIn(min = 56.dp)) { Text(t("지금 껐습니다"), fontSize = 17.sp, fontWeight = FontWeight.Bold) }   // 옛 .runstop 17 · 700 · 높이 56
        }
    }
}
