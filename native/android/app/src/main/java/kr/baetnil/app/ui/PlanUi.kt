package kr.baetnil.app.ui

import androidx.compose.foundation.background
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

// ===== 출항 예정 알림 · 탄 사람 고르기 (옛 앱 planNotiBox · crewPickRow · planWhoPaint — www/index.html 20824 · 35483 · 35618)
//   ★ 고르는 화면은 하나뿐이다 (옛 4.128). 「알릴 사람」 과 「동승자」 가 같은 화면을 쓰고, 다른 것은 제목과 넣는 곳뿐.

private fun isPlan(o: JsonObject) = (o["plan"] as? JsonPrimitive)?.booleanOrNull == true

// 고르는 중인 것 (옛 planPick) — what: "noti" | "crew"
private data class Pick(val what: String, val who: List<String>)

// 예정의 알림 설정을 기록과 서버에 같이 넣는다 (옛 planNotiSet 의 saveMR + planNotiSync)
//   ★ 창은 [저장] 을 눌러야 기록에 들어가지만, 알림은 남의 폰을 울리는 일이라 서버와 기록이 어긋나면 안 된다.
//     그래서 알림 칸만은 옛 앱처럼 그 자리에서 기록에도 넣는다.
private suspend fun planPersist(o: JsonObject): String {
    val boatId = Store.cur.value ?: return "login"
    val vid = o.s("id") ?: return "login"
    Store.getRec(boatId, "voyage", vid)?.let { db -> o["pnoti"]?.let { Store.putRec(boatId, "voyage", JsonObject(db + ("pnoti" to it)), push = true) } }
    return PlanNoti.sync(Store.boatDoc(boatId), o)
}

// ── 예정 항해에 붙는 줄 (옛 planNotiBox)
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun PlanNotiBox(o: JsonObject, set: (JsonObject) -> Unit) {
    if (!isPlan(o)) return
    val look = lookOf(Store.theme.collectAsState().value)
    val grey = OldColor.of(0x7B8794, look)
    val scope = rememberCoroutineScope()
    val d = PlanNoti.get(o)
    val n = d.who.size
    var pick by remember { mutableStateOf<Pick?>(null) }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(t("출항 예정 알림"), Modifier.width(80.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(if (n > 0) I18n.tsub("{n}명에게 · {when}", mapOf("n" to n.toString(), "when" to PlanNoti.beforeName(d.before))) else t("선택한 사람이 없습니다"),
                Modifier.weight(1f), color = grey)
            PlainButton({ pick = Pick("noti", d.who) }) { Text(t("알릴 사람 선택")) }
        }
        if (n > 0) {
            Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(t("출항 전에"), Modifier.width(80.dp).padding(top = 8.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
                FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    PlanNoti.BEFORE.forEach { h ->
                        val on = h == d.before
                        // 옛 planSetBefore
                        val go = { val no = PlanNoti.with(o, before = h); set(no); scope.launch { planPersist(no) }; Unit }
                        if (on) OkButton(go) { Text(PlanNoti.beforeName(h)) } else PlainButton(go) { Text(PlanNoti.beforeName(h)) }
                    }
                }
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                // 옛 planNotiNow — 누를 때마다 새 표시를 남긴다. 서버는 그 표시가 바뀌었을 때만 보낸다.
                OkButton({ scope.launch {
                    val cur = PlanNoti.get(o)
                    if (cur.who.isEmpty()) { Say.tell(t("알릴 사람을 먼저 선택해 주세요.")); return@launch }
                    if (!Say.ask(I18n.tsub("{n}명에게 지금 알릴까요?", mapOf("n" to cur.who.size.toString())), ok = t("지금 알리기"))) return@launch
                    val no = PlanNoti.with(o, now = PlanNoti.nowIso()); set(no)
                    val why = planPersist(no)
                    if (why.isNotEmpty()) { Say.tell(t("알림을 보내지 못했습니다.") + "\n\n" + PlanNoti.whyText(why), kind = "bad"); return@launch }
                    Say.tell(t("알림을 보냈습니다."), kind = "good")
                } }) { Text(t("지금 알리기")) }
            }
        }
        Text(t("선택한 분의 휴대폰으로 전송됩니다. 받는 분이 설정에서 알림을 끄면 전송되지 않습니다."), fontSize = 13.sp, lineHeight = 20.sp, color = grey)
    }
    pick?.let { p -> WhoPicker(o, p, { pick = null }) { who ->
        pick = null
        // 옛 planWhoDone (noti)
        val no = PlanNoti.with(o, who = who); set(no)
        scope.launch {
            val why = planPersist(no)
            if (why.isNotEmpty()) Say.tell(t("알림 예약을 저장하지 못했습니다.") + "\n\n" + PlanNoti.whyText(why), kind = "bad")
        }
    } }
}

// ── 선장 · 동승자 줄 (옛 crewPickRow) — 보여 주기만 하고 고르는 일은 고르는 화면이 한다
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun CrewPickRow(o: JsonObject, edit: Boolean, set: (JsonObject) -> Unit) {
    val b by Store.boat.collectAsState(initial = null)
    val list = PlanNoti.crewList(b)
    // 혼자 쓰는 배에는 이 줄을 안 낸다 — 고를 사람이 나뿐이면 묻는 것이 성가시다.
    if (list.size < 2) return
    val look = lookOf(Store.theme.collectAsState().value)
    val grey = OldColor.of(0x7B8794, look)
    fun nameOf(u: String) = list.firstOrNull { it.uid == u }?.name ?: ""
    val rode = PlanNoti.crewIds(o).map { nameOf(it) }.filter { it.isNotEmpty() }
    val sk = PlanNoti.skipper(o, b)
    var pick by remember { mutableStateOf<Pick?>(null) }
    var open by remember { mutableStateOf(false) }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(t("선장"), Modifier.width(80.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
            if (edit) Box(Modifier.weight(1f)) {
                PlainButton({ open = true }, Modifier.fillMaxWidth()) { Text(nameOf(sk)) }
                DropdownMenu(open, { open = false }) {
                    list.forEach { m -> DropdownMenuItem({ Text(m.name) }, { open = false; set(JsonObject(o + ("skipper" to JsonPrimitive(m.uid)))) }) }
                }
            } else Text(nameOf(sk).ifEmpty { "—" }, Modifier.weight(1f), fontWeight = FontWeight.Bold)
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(t("동승자"), Modifier.width(80.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
            FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(5.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                if (rode.isEmpty()) Text(t("아직 선택하지 않았습니다"), color = grey)
                else rode.forEach { nm -> Text(nm, Modifier.clip(RoundedCornerShape(12.dp)).background(MaterialTheme.colorScheme.surfaceVariant).padding(horizontal = 10.dp, vertical = 4.dp), fontSize = 14.sp) }
            }
            // ★ 보기 전용이면 고른 사람만 보인다. 단추도 안 낸다 (옛 .edt)
            if (edit) MiniBtn(t("선택"), blu = true) { pick = Pick("crew", PlanNoti.crewIds(o)) }
        }
        if (edit) Text(t("여기서 선택한 사람의 앱 「내 승선 이력」에 이 항해가 기록됩니다. 명부에 없는 손님은 아래 「동승」에 이름을 입력해 주세요."),
            fontSize = 13.sp, lineHeight = 20.sp, color = grey)
    }
    // 옛 planWhoDone (crew) — 「탄 사람」 은 기록에 바로 넣는다. 알림 예약과는 상관이 없다.
    pick?.let { p -> WhoPicker(o, p, { pick = null }) { who -> pick = null; set(JsonObject(o + ("crewIds" to JsonArray(who.map { JsonPrimitive(it) })))) } }
}

// ── 고르는 화면 (옛 planWhoPaint)
@Composable
private fun WhoPicker(o: JsonObject, start: Pick, onClose: () -> Unit, onDone: (List<String>) -> Unit) {
    val boat by Store.boat.collectAsState(initial = null)
    val look = lookOf(Store.theme.collectAsState().value)
    val grey = OldColor.of(0x7B8794, look)
    val scope = rememberCoroutineScope()
    var who by remember { mutableStateOf(start.who) }
    var saveAsk by remember { mutableStateOf(false) }
    val crew = start.what == "crew"
    val me = Me.uid()
    // ★ 알림은 나에게 보낼 일이 없으니 나를 뺀다. 「탄 사람」 에는 내가 들어가야 한다 (옛 4.128).
    val uids = ((boat?.get("members") as? JsonObject)?.keys ?: emptySet()).filter { crew || it != me }
    val sets = PlanNoti.sets(boat)
    val locked by Store.locked.collectAsState()
    fun add(list: List<String>): Int { var n = 0; val w = who.toMutableList(); list.forEach { if (it.isNotEmpty() && it !in w) { w.add(it); n++ } }; who = w; return n }
    fun done() = onDone(who)
    // 옛 앱 — 뒤로 가기는 고른 것을 넣지 않고 닫는다 ([완료] 만 넣는다)
    Dialog({ onClose() }, DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = panelBg()) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(t(if (crew) "동승자 선택" else "알릴 사람 선택"), Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 17.sp)
                    OkButton({ done() }) { Text(t("완료")) }
                }
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(I18n.tsub("{n}명 선택됨", mapOf("n" to who.size.toString())) + if (crew) "\n" + t("선택한 분들의 앱 「내 승선 이력」에 이 항해가 기록됩니다.") else "",
                        color = grey, fontSize = 14.sp, lineHeight = 20.sp)
                    if (!o.s("ridePost").isNullOrEmpty()) {
                        Text(t("같이 타기 신청한 분"), fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp))
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(t("모집 글에 댓글을 남긴 분들입니다"), Modifier.weight(1f), color = grey)
                            // 옛 planWhoRide
                            PlainButton({ scope.launch {
                                val arr = PlanNoti.ride(o)
                                if (arr.isEmpty()) { Say.tell(t("같이 타기에 신청한 분이 없습니다.")); return@launch }
                                val n = add(arr)
                                Say.tell(if (n > 0) I18n.tsub("{n}명을 추가했습니다.", mapOf("n" to n.toString())) else t("이미 모두 선택하셨습니다."), kind = "good")
                            } }) { Text(t("한 번에 추가")) }
                        }
                    }
                    if (sets.isNotEmpty()) {
                        Text(t("저장해 둔 그룹"), fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp))
                        sets.forEach { x ->
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Text(x.name + "  · " + I18n.tsub("{n}명", mapOf("n" to x.who.size.toString())), Modifier.weight(1f))
                                PlainButton({ add(x.who) }) { Text(t("추가")) }
                                // 옛 planWhoDelSet
                                if (!locked) PlainButton({ scope.launch {
                                    if (!Say.ask(I18n.tsub("묶음 '{name}' 을 지울까요?", mapOf("name" to x.name)), ok = t("삭제"), warn = true)) return@launch
                                    val b = boat ?: return@launch
                                    PlanNoti.setDel(b, x.id)?.let { Store.saveBoat(it) }
                                } }) { Text(t("삭제"), color = OldColor.of(0xE4756A, look)) }
                            }
                        }
                    }
                    Text(t("배 명부"), fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp))
                    if (uids.isEmpty()) Text(t("이 배에 다른 구성원이 없습니다."), color = grey)
                    uids.forEach { u ->
                        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(PlanNoti.whoName(boat, u), Modifier.weight(1f))
                            Switch(u in who, { on -> who = if (on) who + u else who - u })
                        }
                    }
                    Row(Modifier.fillMaxWidth().padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End)) {
                        PlainButton({ who = emptyList() }) { Text(t("선택 해제")) }
                        // 옛 planWhoSaveSet
                        PlainButton({ if (who.isEmpty()) Say.tell(t("먼저 사람을 선택해 주세요.")) else saveAsk = true }) { Text(t("이대로 그룹으로 저장")) }
                    }
                    Spacer(Modifier.height(40.dp))
                }
            }
        }
    }
    if (saveAsk) {
        var name by remember { mutableStateOf("") }
        var err by remember { mutableStateOf(false) }
        AlertDialog({ saveAsk = false },
            title = { Text(t("그룹으로 저장")) },
            text = { Column {
                Text(t("그룹 이름"), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                OutlinedTextField(name, { name = it; err = false }, Modifier.fillMaxWidth(), singleLine = true,
                    textStyle = TextStyle(fontSize = 16.sp), placeholder = { Text(t("예: 주말 크루"), fontSize = 16.sp) }, shape = OldFieldShape, colors = oldFieldColors())
                if (err) Text(t("그룹 이름을 입력해 주세요"), color = MaterialTheme.colorScheme.error, fontSize = 13.sp)
            } },
            confirmButton = { TextButton({
                val n = name.trim()
                if (n.isEmpty()) { err = true; return@TextButton }
                val b = boat ?: return@TextButton
                PlanNoti.setSave(b, n, who)?.let { Store.saveBoat(it) }
                saveAsk = false
                Say.tell(t("그룹으로 저장했습니다."), kind = "good")
            }) { Text(t("저장")) } },
            dismissButton = { TextButton({ saveAsk = false }) { Text(t("취소")) } })
    }
}
