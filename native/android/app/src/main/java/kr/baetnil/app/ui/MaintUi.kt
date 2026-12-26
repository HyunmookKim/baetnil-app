package kr.baetnil.app.ui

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
        if (used != null) Text(t("가동시간") + " " + numU(used, t("시간")), color = MaterialTheme.colorScheme.onSurfaceVariant)
        Spacer(Modifier.weight(1f))
        Text(s.text, fontWeight = FontWeight.Bold, color = when (s.k) { "late" -> sem.red; "soon" -> sem.amber; "ok" -> sem.green; else -> sem.muted })
    }
    val next = buildList {
        s.next?.let { add(it.toString()) }
        if (hrsOn && left != null) add(if (left < 0) I18n.tsub("{n}시간 지남", mapOf("n" to Logic.n1(-left)))
            else I18n.tsub("{n}시간 남음", mapOf("n" to Logic.n1(left))))
    }
    if (next.isNotEmpty()) Row(verticalAlignment = Alignment.CenterVertically) {
        Text(t("다음"), Modifier.width(80.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(next.joinToString(" · "))
    }
}

// ★ 옛 앱 정기점검 창 아래 — 이력 (그때 날짜들)
@Composable
fun MaintFoot(o: JsonObject) {
    val h = o.arr("history").mapNotNull { (it as? JsonObject)?.s("date") }
    if (h.isNotEmpty()) Text(t("이력") + ": " + h.joinToString(" · "), fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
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
    Card(Modifier.fillMaxWidth(), shape = OldCardShape, colors = oldCardColors()) {
        Column(Modifier.fillMaxWidth().padding(14.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(t("엔진 가동 중"), color = OldColor.of(0xD9AE63, look), fontWeight = FontWeight.Bold)
            Text(if (min != null) Logic.durText(min / 60.0).ifEmpty { t("0분") } else "—", fontSize = 30.sp, fontWeight = FontWeight.Bold)
            Text(I18n.tsub("{d} {t}부터", mapOf("d" to (o.s("date") ?: ""), "t" to Logic.hm(o.s("time") ?: ""))), color = MaterialTheme.colorScheme.onSurfaceVariant)
            if (long) Text(I18n.tsub("{h}시간이 넘었습니다. 엔진 끄는 것을 잊으셨다면 시각을 수정해 주세요.", mapOf("h" to Kinds.RUN_MAXH)), color = OldColor.of(0xE4756A, look))
            if (!locked) OkButton({ scope.launch {
                if (!needEdit("엔진 가동을 마칩니다.")) return@launch
                // 옛 앱 runStop — 끈 시각을 찍고 가동시간을 셈해 넣고 바로 저장한다
                val x = Kinds.runSync(JsonObject(o + mapOf("endDate" to JsonPrimitive(today()), "endTime" to JsonPrimitive(nowHM()), "on" to JsonPrimitive(false))))
                Store.put("runs", x); set(x)
                Logic.runMins(x)?.let { Say.tell(I18n.tsub("엔진을 껐습니다. 가동 시간 {v}", mapOf("v" to Logic.durText(it / 60.0))), kind = "good") }
            } }, Modifier.fillMaxWidth()) { Text(t("지금 껐습니다")) }
        }
    }
}
