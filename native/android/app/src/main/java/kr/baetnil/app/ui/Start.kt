package kr.baetnil.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 오늘 맨 위의 「시작하기」 — 옛 앱 startCard · crewCard · cvOfferCard 그대로 (4.122 · 4.125 · 4.126 · 4.128).
//   배가 있으면 걸음 넷 (① 배 등록은 이미 끝나 있다 ② 계류 위치 ③ 출항 전 점검 한 번 ④ 정비 한 건), 다음 할 것 하나에만 단추.
//   배가 없고 「타기만 합니다」 를 고르셨으면 크루의 걸음 셋 (현재 위치 날씨 · 빈자리 찾기 · 타는 배에 참여).
//   한 번 해 본 것은 그대로 한 것으로 둔다 (bt_startmark · bt_crewmark) — 점검 주기가 돌아 체크가 지워져도 걸음은 안 되돌아간다.
//   「다시 보지 않기」 는 bt_start = hide. 다 마치면 마무리 말을 한 번 하고 사라진다 (bt_startend).
//   기록이 셋을 넘으면 배 이력서를 한 번 권한다 (bt_cvoff · bt_cvdone).

private fun marks(key: String): JsonObject = runCatching { Json.parse(PStore.get(key) ?: "{}").jsonObject }.getOrDefault(JsonObject(emptyMap()))
private fun marked(key: String, k: String) = marks(key)[k] != null
private fun mark(key: String, k: String) {
    val o = marks(key)
    if (o[k] != null) return
    PStore.set(key, Json.str(JsonObject(o + (k to JsonPrimitive(1)))))
}
fun crewMark(k: String) = mark("bt_crewmark", k)

// 옛 앱 .stprow — 동그라미(된 것은 초록 ✓) · 이름 · 곁말 · 다음 할 것에만 단추
@Composable
private fun StepRow(done: Boolean, name: String, sub: String, first: Boolean, btn: (@Composable () -> Unit)?) {
    val sem = LocalSem.current
    Column {
        if (!first) HorizontalDivider(color = sem.line)
        Row(Modifier.fillMaxWidth().padding(vertical = 9.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.size(22.dp).then(if (done) Modifier.background(Color(0xFF2C6E52), CircleShape) else Modifier.border(1.5.dp, sem.line, CircleShape)),
                contentAlignment = Alignment.Center) {
                if (done) Text("✓", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.ExtraBold)
            }
            Column(Modifier.weight(1f)) {
                Text(t(name), fontSize = 14.sp, fontWeight = if (done) FontWeight.SemiBold else FontWeight.Bold,
                    color = if (done) OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)) else OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))   // 옛 .stpb b · .stprow.on .stpb b
                Text(sub, fontSize = 11.5.sp, color = OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)))   // 옛 .stpb span
            }
            if (!done && btn != null) btn()
        }
    }
}

@Composable
private fun StartBox(title: String, count: String, body: @Composable ColumnScope.() -> Unit) {
    Card(Modifier.fillMaxWidth(), shape = OldCardShape, colors = oldCardColors()) {
        Column(Modifier.padding(18.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, fontWeight = FontWeight.Bold, fontSize = 16.sp, modifier = Modifier.weight(1f))
                Text(count, fontSize = 11.sp, color = Color(0xFF8AA0B4))
            }
            Spacer(Modifier.height(6.dp))
            body()
        }
    }
}

// 옛 앱 .hmute + .stpskip — 흐린 한 줄과 밑줄 친 「다시 보지 않기」
@Composable
private fun SkipLine(say: String, onSkip: () -> Unit) {
    Spacer(Modifier.height(10.dp))
    Text(say, fontSize = 12.sp, color = OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)))
    TextButton(onSkip, Modifier.heightIn(min = 44.dp)) {
        Text(t("다시 보지 않기"), fontSize = 11.5.sp, color = OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)), textDecoration = TextDecoration.Underline)
    }
}

/** 옛 앱 startCard — 배가 있을 때 (배가 없을 때 크루 쪽은 CrewCard) */
@Composable
fun StartCard(boat: JsonObject, maint: List<JsonObject>, checkt: List<JsonObject>, onPort: () -> Unit, onCheck: () -> Unit, onMlog: () -> Unit, onLogin: () -> Unit = {}) {
    var hide by remember { mutableStateOf(PStore.get("bt_start") == "hide") }
    var ended by remember { mutableStateOf(PStore.get("bt_startend") == "done") }
    if (hide) return
    // 옛 앱 startState
    val 자리0 = boat.n("lat") != null && boat.n("lon") != null
    val 정기N = maint.count { it.s("typ").isNullOrEmpty() }
    val lists = Logic.ckLists(checkt)
    val cur = lists.firstOrNull()
    val its = cur?.let { Logic.ckItems(checkt, it.s("id")!!) } ?: emptyList()
    val done = cur?.let { Store.ckDone(it.s("id")!!, it.s("cycle")) } ?: emptyList()
    val 점검N = its.size
    val 점검한N = its.count { it.s("id") in done }
    val 정비N = maint.count { it.s("typ") == "log" } + maint.count { it.s("typ").isNullOrEmpty() && (!it.s("lastDate").isNullOrEmpty() || ((it["history"] as? kotlinx.serialization.json.JsonArray)?.size ?: 0) > 0) }
    if (자리0) mark("bt_startmark", "port")
    if (점검한N > 0) mark("bt_startmark", "ck")
    if (정비N > 0) mark("bt_startmark", "mlog")
    val 자리 = 자리0 || marked("bt_startmark", "port")
    val 점검 = marked("bt_startmark", "ck"); val 정비 = marked("bt_startmark", "mlog")
    val n = listOf(true, 자리, 점검, 정비).count { it }
    val 항구 = boat.s("port") ?: ""
    if (n >= 4) {
        if (ended) return
        StartBox(t("첫 단계를 모두 마치셨습니다"), "4/4") {
            Text(t("이제 뱃일에 이 배가 등록되었습니다."), fontSize = 13.5.sp)
            Text(t("다음은 출항입니다. 출항을 기록하면 항적이 지도에 남습니다."), fontSize = 12.sp, color = OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)))
            Spacer(Modifier.height(12.dp))
            OkButton({ PStore.set("bt_startend", "done"); ended = true }, Modifier.fillMaxWidth()) { Text(t("알겠습니다")) }
        }
        return
    }
    // ★ 다음에 할 것 하나에만 단추를 둔다. 넷 다 달아 두면 할 일 목록이 되어 버린다
    val next = if (!자리) "port" else if (!점검) "ck" else "mlog"
    StartBox(t("시작하기@@카드"), "$n/4") {
        // ★ 옛 5.72 — 로그인하지 않고 만든 배는 이 기기에만 있다(남의 배에도 안 나오고 게시판·장터에도 글을 못 쓴다). 맨 위에 로그인 한 줄
        val noLogin = kr.baetnil.app.Auth.user() == null
        if (noLogin) StepRow(false, "로그인", t("로그인하면 사용하던 배와 기록을 그대로 불러오고, 휴대폰과 컴퓨터에서 같은 내용을 볼 수 있습니다."), true,
            { MiniBtn(t("로그인"), blu = true, onClick = onLogin) })
        StepRow(true, "배 등록", I18n.tsub("정기점검 {n}건과 출항 전 점검 {m}건이 함께 들어와 있습니다", mapOf("n" to 정기N, "m" to 점검N)), !noLogin, null)
        StepRow(자리, "계류 위치 지정",
            if (자리) (if (항구.isNotEmpty()) I18n.tsub("{p}: 날씨와 물때가 이 위치를 기준으로 표시됩니다", mapOf("p" to 항구)) else t("날씨와 물때가 이 위치를 기준으로 표시됩니다"))
            else t("지도에서 위치를 한 번 눌러 주시면 됩니다"), false,
            if (next == "port") ({ MiniBtn(t("위치 지정"), blu = true, onClick = onPort) }) else null)
        StepRow(점검, "출항 전 점검 한 번 해 보기",
            if (점검) I18n.tsub("{d}/{n} · 출항할 때마다 이 목록을 사용하시면 됩니다", mapOf("d" to 점검한N, "n" to 점검N))
            else t("입력할 것은 없습니다. 항목을 눌러 넘기기만 하시면 됩니다"), false,
            if (next == "ck") ({ MiniBtn(t("점검하기"), blu = true, onClick = onCheck) }) else null)
        StepRow(정비, "정비 기록 추가",
            if (정비) I18n.tsub("{n}건 · 다음에도 그대로 따라 하실 수 있습니다", mapOf("n" to 정비N))
            else t("사진 한 장과 한 줄이면 됩니다. 예전에 한 작업이어도 괜찮습니다"), false,
            if (next == "mlog") ({ MiniBtn(t("기록하기"), blu = true, onClick = onMlog) }) else null)
        SkipLine(t("이 앱의 기본 사용법은 여기까지입니다. 나머지는 기록이 쌓이면서 자동으로 채워집니다.")) { PStore.set("bt_start", "hide"); hide = true }
    }
}

/** 옛 앱 crewCard — 배가 없고 「타기만 합니다」 를 고르셨을 때 */
@Composable
fun CrewCard(hasWx: Boolean, onWx: () -> Unit, onRide: () -> Unit, onJoin: () -> Unit) {
    var hide by remember { mutableStateOf(PStore.get("bt_start") == "hide") }
    if (hide) return
    if (hasWx) crewMark("wx")
    val 날씨 = marked("bt_crewmark", "wx"); val 타기 = marked("bt_crewmark", "ride")
    val n = listOf(날씨, 타기).count { it }
    val next = if (!날씨) "wx" else if (!타기) "ride" else "join"
    val sem = LocalSem.current
    StartBox(t("시작하기@@카드"), "$n/3") {
        StepRow(날씨, "현재 위치 날씨 보기",
            if (날씨) t("바람·돌풍·파고·물때가 이 위치를 기준으로 표시됩니다") else t("배가 없어도 그대로 사용하실 수 있습니다"), true,
            if (next == "wx") ({ MiniBtn(t("날씨 보기"), blu = true, onClick = onWx) }) else null)
        StepRow(타기, "빈자리 찾기",
            if (타기) t("같이 탈 사람을 찾는 배들입니다") else t("빈자리가 있는 배를 볼 수 있습니다"), false,
            if (next == "ride") ({ MiniBtn(t("보러 가기"), blu = true) { crewMark("ride"); onRide() } }) else null)
        StepRow(false, "타는 배에 참여하기",
            t("선장님께 받은 참여 코드를 입력하시면 그 배의 정비수첩과 항해일지를 함께 사용하실 수 있습니다"), false,
            if (next == "join") ({ MiniBtn(t("코드 입력"), blu = true, onClick = onJoin) }) else null)
        // ★ 4.126 — 크루에게 남는 것 (승선 이력)
        Spacer(Modifier.height(10.dp))
        Text(t("배에 참여하시면 승선한 항해가 「내 승선 이력」에 기록됩니다."), fontSize = 13.5.sp, lineHeight = 20.25.sp, color = OldColor.of(0xD6E2EC, lookOf(Store.theme.collectAsState().value)))   // 옛 .introsay
        Text(t("언제, 어느 배로, 몇 해리를 항해했는지 한 장으로 출력할 수 있습니다. 직접 입력하는 것이 아니라 배의 항해일지에서 그대로 가져옵니다."), fontSize = 12.sp, color = sem.muted)
        SkipLine(t("배가 생기면 그때 등록하시면 됩니다. 여기까지는 배가 없어도 모두 사용하실 수 있습니다.")) { PStore.set("bt_start", "hide"); hide = true }
    }
}

/** 옛 앱 cvOfferCard — 기록이 셋을 넘으면 배 이력서를 한 번 권한다 (CV_OFFER_MIN = 3) */
@Composable
fun CvOfferCard(maint: List<JsonObject>, repairN: Int, voyages: List<JsonObject>, onGo: () -> Unit) {
    var hide by remember { mutableStateOf(PStore.get("bt_cvoff") == "hide" || PStore.get("bt_cvdone") == "1") }
    if (hide) return
    val n = maint.count { it.s("typ") == "log" } + repairN + voyages.count { v -> (v["plan"] as? JsonPrimitive)?.content.let { it == null || it == "false" || it == "" || it == "0" || it == "null" } } +
        maint.count { it.s("typ").isNullOrEmpty() && (!it.s("lastDate").isNullOrEmpty() || ((it["history"] as? kotlinx.serialization.json.JsonArray)?.size ?: 0) > 0) }
    if (n < 3) return
    StartBox(t("배 이력서"), "$n") {
        Text(I18n.tsub("기록이 {n}건이 되었습니다.", mapOf("n" to n)), fontSize = 13.5.sp)
        Text(t("이제 장비·정비·수리·항해 기록을 한 장의 문서로 출력할 수 있습니다. 배를 넘길 때 그대로 전해 주시면 됩니다."), fontSize = 12.sp, color = OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)))
        Spacer(Modifier.height(12.dp))
        OkButton(onGo, Modifier.fillMaxWidth()) { Text(t("만들어 보기")) }
        TextButton({ PStore.set("bt_cvoff", "hide"); hide = true }, Modifier.heightIn(min = 44.dp)) {
            Text(t("다시 보지 않기"), fontSize = 11.5.sp, color = OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)), textDecoration = TextDecoration.Underline)
        }
    }
}
