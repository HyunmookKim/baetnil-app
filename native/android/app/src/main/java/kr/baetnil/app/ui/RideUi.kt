package kr.baetnil.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ===== 예정 항해 머리 줄 · 같이 타기 (옛 앱 rideBox · rideEdit · ridePush · rideStop · rideGoPost · planStart · planLate
//       — www/index.html 35674~35905 · 안드로이드 data/Ride.kt)
//   ★ 창이 들고 있는 사본(o)을 바꾸고 바로 기록에도 넣는다 — 옛 앱은 고치는 그대로 저장됐고,
//     글판 글(ridePost)은 기록과 어긋나면 안 된다.

// 기록에 바로 넣는다 (옛 saveMR)
private fun rideSave(o: JsonObject) { kr.baetnil.app.Trk.saveVoyage(o) }

@Composable
fun RideBox(o: JsonObject, edit: Boolean, set: (JsonObject) -> Unit) {
    if (!Ride.isPlan(o)) return
    val look = lookOf(Store.theme.collectAsState().value)
    val grey = OldColor.of(0x7B8794, look)
    val boat by Store.boat.collectAsState(initial = null)
    val scope = rememberCoroutineScope()
    var form by remember { mutableStateOf(false) }
    var post by remember { mutableStateOf<JsonObject?>(null) }
    fun put(x: JsonObject) { set(x); rideSave(x) }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(t("예정"), Modifier.width(80.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(t("아직 출항하지 않은 항해입니다"), Modifier.weight(1f), fontWeight = FontWeight.Bold)
            // 옛 .minib.grn — [출항했습니다]
            if (edit) Box(Modifier.heightIn(min = 34.dp).clip(RoundedCornerShape(11.dp)).background(OldColor.of(0x5FB894, 0.22, look))
                .clickable { scope.launch { planStart(o, boat, set) } }.padding(horizontal = 14.dp, vertical = 7.dp), contentAlignment = Alignment.Center) {
                Text(t("출항했습니다"), color = OldColor.of(0x5FB894, look), fontSize = 12.5.sp)
            }
        }
        if (!o.b("rideOn")) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(t("같이 타기"), Modifier.width(80.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(t("모집하면 게시판에 올라갑니다"), Modifier.weight(1f), color = grey)
                if (edit) OkButton({
                    // 옛 rideEdit 첫머리
                    if (Me.uid().isEmpty()) { Say.tell(t("로그인해야 같이 탈 사람을 구할 수 있습니다")); return@OkButton }
                    if ((o.s("date") ?: "").isEmpty()) { Say.tell(t("먼저 출항 날짜를 정해 주세요")); return@OkButton }
                    form = true
                }) { Text(t("크루 모집")) }
            }
        } else {
            val want = Ride.want(o).map { Talk.rideName(Talk.RIDE_WANT, it) }.joinToString(" · ").ifEmpty { t("누구나") }
            val until = o.s("rideUntil") ?: ""
            val over = until.isNotEmpty() && until < Talk.today()
            // 옛 .wxbox
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(MaterialTheme.colorScheme.surfaceVariant).padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(t("같이 타기") + if (over) " — " + t("마감됐습니다") else "", fontWeight = FontWeight.Bold)
                Text(I18n.tsub("{n}자리", mapOf("n" to ((o.n("rideN") ?: 1.0).toInt().coerceAtLeast(1)))) + " · " +
                    Talk.rideName(Talk.RIDE_TRIP, o.s("rideTrip")) + " · " + Talk.rideName(Talk.RIDE_COST, o.s("rideCost")))
                Text(t("모집 대상") + " — " + want)
                o.s("rideNote")?.ifEmpty { null }?.let { Text(it, color = grey, fontSize = 14.sp) }
                if (until.isNotEmpty()) Text(t("{d}까지 모집합니다").split("{d}").joinToString(until), color = grey, fontSize = 14.sp)
            }
            if (edit) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End)) {
                PlainButton({
                    if (Me.uid().isEmpty()) { Say.tell(t("로그인해야 같이 탈 사람을 구할 수 있습니다")); return@PlainButton }
                    if ((o.s("date") ?: "").isEmpty()) { Say.tell(t("먼저 출항 날짜를 정해 주세요")); return@PlainButton }
                    form = true
                }) { Text(t("모집 수정")) }
                // 옛 rideGoPost — 그 글을 연다
                if (!o.s("ridePost").isNullOrEmpty()) PlainButton({ scope.launch {
                    post = Ride.post(o.s("ridePost") ?: "") ?: run { Say.tell(t("게시판에 올리지 못했습니다.\n\n").trim()); null }
                } }) { Text(t("게시판에서 보기")) }
                // 옛 rideStop
                PlainButton({ scope.launch {
                    if (!Say.ask(t("모집을 마감할까요?\n\n게시판에 올린 글은 마감 상태로 바뀝니다."), ok = t("마감@@단추"), warn = true)) return@launch
                    val x = JsonObject(o + ("rideOn" to JsonPrimitive(false))); put(x)
                    Ride.closePost(x, boat)
                } }) { Text(t("모집 마감"), color = OldColor.of(0xE4756A, look)) }
            }
        }
    }
    if (form) RideForm(o, boat, { form = false }) { x ->
        form = false
        put(x)
        // 옛 ridePush — 게시판 길이 없으면(로그인 전) 저장만 했다고 말한다
        if (kr.baetnil.app.Auth.user() == null) { Say.tell(t("인터넷에 연결되면 게시판에 올라갑니다.\n\n모집 내용은 저장했습니다."), kind = "good"); return@RideForm }
        scope.launch {
            val (y, why) = Ride.push(x, boat)
            if (why.isNotEmpty()) { Say.tell(t("게시판에 올리지 못했습니다.\n\n") + why, kind = "bad"); return@launch }
            if (y !== x) put(y)
        }
    }
    post?.let { p ->
        Dialog({ post = null }, DialogProperties(usePlatformDefaultWidth = false)) {
            Surface(Modifier.fillMaxSize(), color = panelBg()) { TalkOpen(p, onClose = { post = null }, onEdit = {}) }
        }
    }
}

// 옛 openForm({ title:'같이 탈 사람 구하기' … }) — 고르는 칸은 눌러서 고른다
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun RideForm(o: JsonObject, boat: JsonObject?, onClose: () -> Unit, onOk: (JsonObject) -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val grey = OldColor.of(0x7B8794, look)
    val on = o.b("rideOn")
    var n by remember { mutableStateOf(((o.n("rideN") ?: 1.0).toInt().coerceAtLeast(1)).toString()) }
    var trip by remember { mutableStateOf(o.s("rideTrip")?.ifEmpty { null } ?: if (typeBase(boat?.s("type")) == "fishing") "fish" else "air") }
    var want by remember { mutableStateOf(Ride.want(o).ifEmpty { listOf("new") }) }
    var cost by remember { mutableStateOf(o.s("rideCost")?.ifEmpty { null } ?: "none") }
    var close by remember { mutableStateOf(o.n("rideClose")?.toInt()?.toString() ?: "1") }
    var note by remember { mutableStateOf(o.s("rideNote") ?: "") }
    var err by remember { mutableStateOf<Pair<String, String>?>(null) }
    @Composable fun Chips(opts: List<Talk.K>, isOn: (String) -> Boolean, tap: (String) -> Unit) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            opts.forEach { k ->
                val lbl = t(k.name) + if (k.sub.isNotEmpty()) " · " + t(k.sub) else ""
                if (isOn(k.v)) OkButton({ tap(k.v) }) { Text(lbl) } else PlainButton({ tap(k.v) }) { Text(lbl) }
            }
        }
    }
    @Composable fun Lbl(s: String) { Text(t(s), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 6.dp)) }
    @Composable fun Err(k: String) { err?.takeIf { it.first == k }?.let { Text(it.second, color = MaterialTheme.colorScheme.error, fontSize = 13.sp) } }
    Dialog({ onClose() }, DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = panelBg()) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    TextButton({ onClose() }) { Text(t("취소")) }
                    Text(t(if (on) "모집 수정" else "같이 탈 사람 구하기"), Modifier.weight(1f), fontWeight = FontWeight.Bold)
                    TextButton({
                        // 옛 onOk 검사
                        if (want.isEmpty()) { err = "want" to t("어떤 분을 구하시는지 하나 이상 선택해 주세요"); return@TextButton }
                        if (Ride.MONEY.containsMatchIn(note)) { err = "note" to t("금액은 입력할 수 없습니다.\n\n") + Talk.rideLaw(); return@TextButton }
                        // ★ 밖으로 나가는 글 — 글판에 그대로 올라간다 (옛 filter:true)
                        if (!Pub.badOk(listOf(note))) return@TextButton
                        val c = close.toIntOrNull() ?: 0
                        onOk(JsonObject(o + mapOf(
                            "rideOn" to JsonPrimitive(true), "rideN" to JsonPrimitive(n.toIntOrNull() ?: 1), "rideTrip" to JsonPrimitive(trip),
                            "rideWant" to JsonArray(want.map { JsonPrimitive(it) }), "rideCost" to JsonPrimitive(cost),
                            "rideClose" to JsonPrimitive(c), "rideUntil" to JsonPrimitive(Ride.deadline(o.s("date"), c)),
                            "rideNote" to JsonPrimitive(note.trim()))))
                    }) { Text(t(if (on) "저장" else "게시판에 올리기")) }
                }
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(Talk.rideLaw(), fontSize = 13.sp, lineHeight = 20.sp, color = grey)
                    Lbl("모집 인원")
                    Chips(listOf(Talk.K("1", "1자리", ""), Talk.K("2", "2자리", ""), Talk.K("3", "3자리", ""), Talk.K("4", "4자리", ""), Talk.K("5", "5자리 이상", "")),
                        { it == n }) { n = it }
                    Lbl("항해 종류")
                    Chips(Talk.RIDE_TRIP, { it == trip }) { trip = it }
                    Lbl("모집 대상")
                    Chips(Talk.RIDE_WANT, { it in want }) { v -> want = if (v in want) want - v else want + v; err = null }
                    Err("want")
                    Lbl("비용")
                    Chips(Talk.RIDE_COST, { it == cost }) { cost = it }
                    Lbl("모집 마감")
                    Chips(Talk.RIDE_CLOSE, { it == close }) { close = it }
                    Lbl("한마디")
                    OutlinedTextField(note, { note = it; err = null }, Modifier.fillMaxWidth().heightIn(min = 110.dp), minLines = 4,
                        textStyle = TextStyle(fontSize = 16.sp), placeholder = { Text(t("집결 장소, 준비물, 기타 전달 사항"), fontSize = 16.sp) }, shape = OldFieldShape, colors = oldFieldColors())
                    Err("note")
                    Spacer(Modifier.height(40.dp))
                }
            }
        }
    }
}

// ── 예정 → 진짜 항해 (옛 planStart · planLate)
//   ★ 5.50 — 예정 시각이 지났으면 「지금 / 예정 시각대로 / 시각 직접 입력」 셋을 고른다.
private suspend fun planStart(o: JsonObject, boat: JsonObject?, set: (JsonObject) -> Unit) {
    if (!Ride.isPlan(o)) return
    var how = "now"
    if (Ride.past(o)) {
        how = Say.choose(t("언제 출항하셨습니까?"), listOf(
            Say.Btn(t("지금 출항"), "now", ok = true), Say.Btn(t("예정 시각으로 기록"), "plan"), Say.Btn(t("시각 직접 입력"), "set"), Say.Btn(t("닫기"), null)),
            msg = I18n.tsub("예정: {d}", mapOf("d" to Ride.whenText(o))) + "\n\n" + t("「지금 출항」을 선택하면 지금 시각·위치·날씨를 기록하고 항적 기록을 시작합니다.")) ?: return
    } else if (!Say.ask(t("지금 출항하셨습니까?\n\n이 예정을 항해일지로 바꾸고, 지금 시각·위치·날씨를 기록합니다."), ok = t("출항 기록"))) return
    var x = JsonObject(o + ("plan" to JsonPrimitive(false)))
    if (how == "now") x = JsonObject(x + mapOf("date" to JsonPrimitive(today()), "timeOut" to JsonPrimitive(nowHM())))
    val rideWas = x.b("rideOn")
    if (rideWas) x = JsonObject(x + ("rideOn" to JsonPrimitive(false)))      // 나갔으면 모집은 닫는다
    set(x); rideSave(x)
    if (rideWas) Ride.closePost(x, boat)
    // ★ 껍데기 앱이면 여기서부터 항적을 그린다 (옛 trkStartSay). 지난 항해로 적을 때는 켜지 않는다 (5.50)
    // 옛 planLate('set') — 출발 시각 칸으로 데려가 바로 고치게 한다
    if (how == "set") RecFocus.want.value = "timeOut"
    // 옛 planStart — 위치를 먼저 잡고, 그 좌표로 날씨를 받는다 (지금 출항일 때만. 지난 항해로 적을 때는 받지 않는다 5.50)
    if (how == "now") LegAuto.want.value = x.s("id")
    if (how == "now") kr.baetnil.app.Trk.startSay(x.s("id") ?: return)
}
