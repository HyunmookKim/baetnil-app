package kr.baetnil.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.data.Json
import kr.baetnil.app.t

// ★ 연료 화면 — 옛 앱 renderFuel 그대로.
//   위: 추정 잔량(또는 게이지 눈금) · 항해 가능 시간 · L/시간 / 만탱크 후 가동 · 총 가동시간 (4.120 · 5.42 · 5.43)
//   그 밑: 「L/시간과 잔량은 눌러서 수정할 수 있습니다」 · 잔량 확인 방법(앱 추정 / 연료 게이지) · 셈 설명 줄들
//   아래: 주유 · 잔량 확인 · 엔진 가동을 한 목록에 날짜 차례로. 오른쪽 아래 「+ 주유」 · 「+ 엔진가동」.
private fun fmtNum(n: Double): String {
    val v = Math.round(n * 10) / 10.0
    val nf = java.text.NumberFormat.getInstance(if (I18n.lang() == "ru") java.util.Locale("ru", "RU") else java.util.Locale.KOREA)
    nf.maximumFractionDigits = 1
    return nf.format(v)
}
private fun f1(v: Double) = String.format(java.util.Locale.US, "%.1f", v)   // 옛 앱 toFixed(1)

private class FForm(val kind: String)

@Composable
fun FuelScreen() {
    val boat by Store.boat.collectAsState(initial = null)
    val fuel by Store.recs("fuel").collectAsState(initial = emptyList())
    val runs by Store.recs("runs").collectAsState(initial = emptyList())
    val voy by Store.recs("voyage").collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    val look = lookOf(Store.theme.collectAsState().value)
    val scope = rememberCoroutineScope()
    var tick by remember { mutableStateOf(0) }
    var spec by remember { mutableStateOf(false) }
    boat?.s("id")?.let { id -> if (spec) { SpecScreen(id) { spec = false }; return } }
    // 돌고 있는 엔진은 「지금까지」 라 1분마다 다시 셈한다
    LaunchedEffect(Unit) { while (true) { delay(60_000); tick++ } }
    val bid = boat?.s("id")
    val vr = Logic.VR(voy, runs)
    val m = remember(boat, fuel, runs, voy, tick) { Fuel.model(boat, voy, runs, fuel) }
    SideEffect { Fuel.tankNow = m.tank }
    var form by remember { mutableStateOf<FForm?>(null) }
    var open by remember { mutableStateOf<Pair<Kind, JsonObject>?>(null) }
    var isNew by remember { mutableStateOf(false) }

    val mineLph = Fuel.lphSet(boat); val mineLeft = Fuel.mark(m)
    val rate = m.rate; val left = m.left
    val lphShow = mineLph ?: rate
    val full = remember(m) { Fuel.sinceFull(m) }; val goH = remember(m) { Fuel.hoursLeft(m) }
    val ehf = remember(bid, tick) { Fuel.ehFrom(bid) }
    val run = remember(m, ehf) { Fuel.ehSince(m, ehf) }
    val totD = remember(bid, tick) { Fuel.ehTot(bid) }
    val tot = remember(voy, runs, totD, tick) { Fuel.ehTotal(vr, totD) }
    val gauge = Fuel.how(boat) == "gauge"
    val last = m.last
    val mark = if (last == null) "—" else if (last.kind == "full") "F"
        else if (last.gauge.isNotEmpty()) Fuel.gaugeShow(last.gauge) else Math.round(last.level ?: 0.0).toString() + " L"

    // 옛 body.locked .stat.tapstat — 보기 전용이면 숫자 칸은 눌리지 않는다
    fun editLeft() { if (locked) return; scope.launch { if (needEdit("현재 잔량을 입력합니다.")) form = FForm("left") } }
    fun editLph() { if (locked) return; scope.launch { if (needEdit("연료 소비량을 수정합니다.")) form = FForm("lph") } }

    // 셈 설명 줄들 (옛 notes)
    val notes = remember(m, boat, voy, mineLph, mineLeft, gauge, goH) {
        buildList<Pair<String, Int>> {
            val eh = Logic.engineHours(vr)
            if (eh.total > 0) add(I18n.tsub("항해 {v}h · 엔진만 사용 {r}h", mapOf("v" to f1(eh.voyage), "r" to f1(eh.run))) to 0)
            if (full != null && full.added > 0) add(I18n.tsub("{d} 만탱크 이후 {L}L를 추가 주유하셨습니다.", mapOf("d" to full.date, "L" to fmtNum(full.added))) to 0)
            runCatching {
                val end = m.segs.lastOrNull()
                if (end != null && end.to === last && end.diff != null && m.tank > 0) {
                    val lim = maxOf(20.0, (if (end.to.gauge.isNotEmpty()) 0.3 else 0.15) * m.tank)
                    if (Math.abs(end.diff!!) >= lim) {
                        add(I18n.tsub(if (end.lph != null) "{d} {what} 때 추정 잔량은 {p}L, 실제 잔량은 {a}L였습니다. 이 차이를 반영해 연료 소비량을 다시 계산했습니다."
                            else "{d} {what} 때 추정 잔량은 {p}L, 실제 잔량은 {a}L였습니다. 그 사이의 주유 기록이 누락되었을 수 있습니다.",
                            mapOf("d" to end.to.date.ifEmpty { "—" }, "what" to t(if (end.to.kind == "full") "만탱크 주유" else "잔량 확인"),
                                "p" to Math.round(end.pred ?: 0.0), "a" to Math.round(end.before ?: 0.0))) to 1)
                        val empty = voy.count { v ->
                            if (v.b("plan") || (v["engineH"]?.let { e -> if (e is JsonNull) "" else (e as? JsonPrimitive)?.content ?: "" } ?: "").trim().isNotEmpty()) return@count false
                            if ((v.s("timeOut") ?: "").trim().isEmpty() || (v.s("timeIn") ?: "").trim().isEmpty()) return@count false
                            val x = Fuel.at(v.s("date"), v.s("timeOut"), "23:59")
                            x != null && x > end.from.ms && x <= end.to.ms
                        }
                        if (empty > 0) add(I18n.tsub("그 사이에 엔진 시간이 입력되지 않은 항해가 {n}개 있습니다. 항해일지에서 입력해 주세요.", mapOf("n" to empty)) to 0)
                    }
                }
            }
            if (!gauge && goH != null && goH > 0)
                add(I18n.tsub("연료 1/3을 남기려면 {h} 안에 귀항하는 것이 좋습니다(1/3 규칙).", mapOf("h" to Logic.durText(goH * 2 / 3))) to 0)
            if (mineLph != null) add((I18n.tsub("L/시간을 {v}로 입력하셨습니다.", mapOf("v" to f1(mineLph))) +
                (if (rate != null) " " + I18n.tsub("앱 계산값은 {v}입니다.", mapOf("v" to f1(rate))) else "")) to 2)
            else if (rate != null) {
                add(I18n.tsub("만탱크 주유·잔량 확인 사이에 실제로 사용한 연료를 그 기간의 엔진 가동 시간으로 나눈 값입니다. 최근 {n}개 구간: {v} L/h.",
                    mapOf("n" to m.recent.size, "v" to f1(rate))) to 0)
                m.split?.let { add(I18n.tsub("충전과 항해를 따로 계산합니다. 항해 {a} L/h · 충전 {b} L/h.", mapOf("a" to f1(it.voy), "b" to f1(it.idle))) to 0) }
                if (!gauge && goH != null && (m.safe ?: 0.0) > rate + 0.05)
                    add(I18n.tsub("항해 가능 시간은 최근 구간 중 소비량이 가장 많았던 {v} L/h로 계산했습니다.", mapOf("v" to f1(m.safe!!))) to 0)
            } else add(t("연료 소비량은 만탱크 주유나 잔량 확인이 두 번 이상 있고 그 사이에 엔진을 돌린 기록이 있어야 계산됩니다. 부분 주유만으로는 얼마나 사용했는지 알 수 없습니다.") to 0)
            if (gauge) add(t("이 배는 연료 게이지로 확인하도록 설정되어 있습니다. 출항·입항 때 게이지 눈금을 눌러 주세요.") to 0)
            else if (left != null && left.mine)
                add(I18n.tsub(if (left.added > 0) "잔량은 {d}에 입력하신 {L}L에 이후 주유량 {a}L를 더하고, {h}시간 가동한 사용량을 뺀 값입니다."
                    else "잔량은 {d}에 입력하신 {L}L에서 이후 {h}시간 가동한 사용량을 뺀 값입니다.",
                    mapOf("d" to (left.from.ifEmpty { "—" } + if (left.time.isNotEmpty()) " " + left.time else ""), "L" to Math.round(mineLeft?.left ?: 0.0),
                        "a" to fmtNum(left.added), "h" to f1(left.since))) to 3)
            else if (left != null)
                add(I18n.tsub("잔량은 {d} 만탱크 이후 {h}시간 가동을 기준으로 추정한 값입니다. 실제 잔량은 연료 게이지로 확인해 주세요.", mapOf("d" to left.from, "h" to f1(left.since))) to 0)
            else add(if (m.tank > 0) t("[만탱크] 주유 기록이 두 번 이상 있어야 잔량 추정이 계산됩니다.") to 0 else t("연료 탱크 용량을 입력하면 잔량을 추정합니다.") to 4)
        }
    }

    val rows = remember(fuel, runs) {
        (fuel.map { "fuel" to it } + runs.map { "run" to it }).sortedByDescending { it.second.s("date") ?: "" }
    }
    // 옛 앱 fabActs: mntSub === 'fuel' → [['+ 주유','addFuel()'], ['+ 엔진가동','addRun()']] — 둘이라 「+」 를 누르면 펼친다
    FabActs(if (locked) emptyList() else listOf(
        "+ 주유" to { isNew = true; open = Kinds.fuel to Kinds.fuel.fresh() },
        "+ 엔진가동" to { isNew = true; open = Kinds.run to Kinds.run.fresh() }))
    Box(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 12.dp), contentPadding = PaddingValues(bottom = 110.dp)) {
            item {
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (gauge) Stat(mark, t("연료 게이지"), Modifier.weight(1f)) { editLeft() }
                    else {
                        Stat(left?.let { Math.round(it.left).toString() } ?: "—", t("추정 잔량 L"), Modifier.weight(1f), mine = mineLeft != null) { editLeft() }
                        Stat(goH?.let { Logic.durText(it) } ?: "—", t("항해 가능 시간"), Modifier.weight(1f))
                    }
                    Stat(lphShow?.let { f1(it) } ?: "—", t("L/시간"), Modifier.weight(1f), mine = mineLph != null) { editLph() }
                }
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Stat(run?.let { Logic.durText(it.h) } ?: "—", Fuel.ehFromName(ehf) + " ▾", Modifier.weight(1f)) { form = FForm("from") }
                    Stat(Logic.durText(tot.h).ifEmpty { t("0분") }, tot.name + " ▾", Modifier.weight(1f), sub = tot.sub) { form = FForm("tot") }
                }
                if (!locked) {
                    Text(t("L/시간과 잔량은 눌러서 수정할 수 있습니다."), Modifier.padding(top = 8.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(t("잔량 확인 방법"), color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            listOf(false to "앱 추정", true to "연료 게이지").forEach { (g, l) ->
                                val pick = { boat?.let { Fuel.setPut(it, mapOf("how" to if (g) JsonPrimitive("gauge") else JsonNull)) }; Unit }
                                if (g == gauge) OkButton(pick, Modifier.weight(1f)) { Text(t(l)) } else OutlinedButton(pick, Modifier.weight(1f)) { Text(t(l)) }
                            }
                        }
                    }
                }
                Column(Modifier.padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    notes.forEach { (txt, kind) ->
                        when (kind) {
                            1 -> Text(txt, fontWeight = FontWeight.Bold, color = OldColor.of(0xE8B33C, look))
                            else -> Text(txt, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        // 옛 앱 「계산값으로 되돌리기」 (보기 전용이면 감춘다 — 5.42)
                        if (kind == 2 && !locked) OutlinedButton({ boat?.let { Fuel.setPut(it, mapOf("lph" to JsonNull)) } }) { Text(t("계산값으로 되돌리기")) }
                        // 옛 앱 — 탱크 용량이 없으면 [연료 탱크 입력] → 배 제원 (openBoat('spec'))
                        if (kind == 4) OutlinedButton({ spec = true }) { Text(t("연료 탱크 입력")) }
                        if (kind == 3 && !locked) OutlinedButton({
                            val mk = Fuel.mark(m) ?: return@OutlinedButton
                            if (mk.legacy) boat?.let { Fuel.setPut(it, mapOf("mark" to JsonNull)) }
                            else mk.rec?.let { Store.deleteRec("fuel", "fuel", it) }
                        }) { Text(t("계산값으로 되돌리기")) }
                    }
                }
                HorizontalDivider()
            }
            if (rows.isEmpty()) item {
                Text(t("기록이 없습니다. 주유와 엔진 가동을 기록하면 소비량과 잔량이 계산됩니다."), Modifier.fillMaxWidth().padding(18.dp), textAlign = TextAlign.Center)
            }
            items(rows, key = { it.first + (it.second.s("id") ?: "") }) { (k, o) ->
                Column(Modifier.fillMaxWidth().clickable { isNew = false; open = (if (k == "fuel") Kinds.fuel else Kinds.run) to o }.padding(vertical = 10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        when {
                            k == "fuel" && o.s("kind") == "level" -> {
                                Text("⛽ " + I18n.tsub("잔량 {L} L", mapOf("L" to fmtNum(Logic.pf(o, "level") ?: 0.0))), Modifier.weight(1f, false), fontWeight = FontWeight.SemiBold)
                                o.s("gauge")?.ifEmpty { null }?.let { Tag(Fuel.gaugeShow(it)) }
                                Spacer(Modifier.weight(1f)); Tag(t("잔량 확인"))
                            }
                            k == "fuel" -> {
                                Text("⛽ " + (Logic.pf(o, "liters")?.let { fmtNum(it) + " L" } ?: "—"), fontWeight = FontWeight.SemiBold)
                                if (o.b("full")) Tag(t("만탱크"))
                                Spacer(Modifier.weight(1f))
                                (Logic.pf(o, "cost") ?: 0.0).takeIf { it > 0 }?.let { c ->
                                    val cur = (o["cur"] as? JsonPrimitive)?.takeIf { it.isString }?.content?.let { if (it.isEmpty()) "" else t(it) } ?: t("원")
                                    Tag(java.text.NumberFormat.getInstance(java.util.Locale.KOREA).format(c) + cur)
                                }
                            }
                            else -> {
                                val on = Logic.runOn(o)
                                Text("⚙ " + (if (on) Logic.durText((Logic.runMins(o) ?: 0L) / 60.0).ifEmpty { t("0분") }
                                    else Logic.pf(o, "hours")?.let { Logic.durText(it).ifEmpty { "$it " + t("시간") } } ?: "—"), fontWeight = FontWeight.SemiBold)
                                Spacer(Modifier.weight(1f))
                                if (on) Tag(t("가동 중"), OldColor.of(0xD9AE63, look))
                                Tag(o.s("purpose")?.trim()?.ifEmpty { null }?.let { t(it) } ?: t("기타"))
                            }
                        }
                    }
                    val sub = (o.s("date")?.ifEmpty { null } ?: "—") + (o.s("time")?.ifEmpty { null }?.let { " " + Logic.hm(it) } ?: "") +
                        (if (k == "run") o.s("endTime")?.ifEmpty { null }?.let { " → " + Logic.hm(it) } ?: "" else "") +
                        (o.s("note")?.ifEmpty { null }?.let { " · " + it.take(40) } ?: "")
                    Text(sub, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                HorizontalDivider()
            }
        }
    }
    open?.let { (k, o) -> RecEdit(k, o, isNew, locked) { open = null } }
    when (form?.kind) {
        "lph" -> LphForm(boat, rate, mineLph, m.recent.size) { form = null }
        "left" -> LeftForm(boat, m, fuel, gauge) { form = null }
        "from" -> PickForm(listOf("full" to "만탱크 후", "fuel" to "주유 후", "date" to "직접 입력"), ehf.first, ehf.second.ifEmpty { today() }) { k, d ->
            form = null
            if (k != null) { Store.prefSet(Fuel.ehFromKey(bid), if (k == "date") Json.str(buildJsonObject { put("k", "date"); put("d", d) }) else Json.str(buildJsonObject { put("k", if (k == "fuel") "fuel" else "full") })); tick++ }
        }
        "tot" -> PickForm(listOf("all" to "전체", "date" to "직접 입력"), if (totD != null) "date" else "all", totD ?: Fuel.ehFirstDay(vr).ifEmpty { today() }) { k, d ->
            form = null
            if (k != null) { Store.prefSet(Fuel.ehTotKey(bid), if (k == "date") Json.str(buildJsonObject { put("k", "date"); put("d", d) }) else null); tick++ }
        }
    }
}

@Composable
private fun Stat(big: String, label: String, mod: Modifier, mine: Boolean = false, sub: String = "", onTap: (() -> Unit)? = null) {
    Card(mod.then(if (onTap != null) Modifier.clickable { onTap() } else Modifier)) {
        Column(Modifier.fillMaxWidth().padding(10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(big, fontSize = 22.sp, fontWeight = FontWeight.Bold, maxLines = 1)
            Text(label, fontSize = 13.sp, textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
            if (mine) Text(t("직접 입력"), fontSize = 12.sp, color = MaterialTheme.colorScheme.primary)
            if (sub.isNotEmpty()) Text(sub, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun Tag(s: String, c: androidx.compose.ui.graphics.Color? = null) {
    Surface(shape = MaterialTheme.shapes.small, color = MaterialTheme.colorScheme.surfaceVariant) {
        Text(s, Modifier.padding(horizontal = 6.dp, vertical = 2.dp), fontSize = 12.sp, color = c ?: MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

// 옛 앱 fuelEditLph — L/시간 창
@Composable
private fun LphForm(boat: JsonObject?, rate: Double?, mine: Double?, n: Int, onClose: () -> Unit) {
    var v by remember { mutableStateOf(mine?.let { if (it % 1.0 == 0.0) it.toLong().toString() else it.toString() } ?: "") }
    var err by remember { mutableStateOf("") }
    AlertDialog(onClose, title = { Text(t("L/시간")) },
        text = { Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(if (rate != null) I18n.tsub("앱 계산값은 {v} L/h입니다 (구간 {n}개). 실제 값이 다르면 여기에 입력해 주세요.", mapOf("v" to f1(rate), "n" to n))
                 else t("만탱크 주유 기록이 2회 이상 있으면 자동으로 계산됩니다. 그 전에는 여기에 입력해 주세요."))
            OutlinedTextField(v, { v = it; err = "" }, label = { Text(t("L/시간")) }, placeholder = { Text(rate?.let { f1(it) } ?: "3.0") },
                singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), isError = err.isNotEmpty(),
                supportingText = if (err.isNotEmpty()) ({ Text(err) }) else null, textStyle = LocalTextStyle.current.copy(fontSize = 17.sp))
        } },
        confirmButton = { TextButton({
            val b = boat ?: return@TextButton onClose()
            if (v.isBlank()) { Fuel.setPut(b, mapOf("lph" to JsonNull)); onClose(); return@TextButton }
            val x = v.trim().toDoubleOrNull()
            if (x == null || !(x > 0)) { err = t("0보다 큰 값을 입력해 주세요."); return@TextButton }
            Fuel.setPut(b, mapOf("lph" to JsonPrimitive(x))); onClose()
        }) { Text(t("저장")) } },
        dismissButton = { TextButton(onClose) { Text(t("취소")) } })
}

// 옛 앱 fuelEditLeft — 현재 잔량 창 (게이지 배는 눈금을 누른다). 덮어쓰지 않고 「잔량 확인」 으로 쌓는다
@Composable
private fun LeftForm(boat: JsonObject?, m: Fuel.Model, fuel: List<JsonObject>, gaugeHow: Boolean, onClose: () -> Unit) {
    val tank = m.tank
    val now = m.left
    val gauge = gaugeHow && tank > 0
    val td = today()
    val todayFill = fuel.filter { it.s("kind") != "level" && (Logic.pf(it, "liters") ?: 0.0) > 0 && (it.s("date") ?: "") == td }
        .maxByOrNull { Fuel.key(it) }
    var v by remember { mutableStateOf(if (now != null && !gauge) Math.round(now.left).toString() else "") }
    var g by remember { mutableStateOf("") }
    var err by remember { mutableStateOf("") }
    val sub = t("연료계나 눈으로 확인한 현재 연료 잔량을 입력해 주세요. 이후 잔량은 이 값을 기준으로 계산됩니다.") +
        (if (tank > 0) " " + I18n.tsub("탱크 {L}L.", mapOf("L" to Math.round(tank))) else "") +
        (todayFill?.let { " " + I18n.tsub("오늘 {t}에 주유하신 {L}L를 포함한 현재 잔량을 입력해 주세요.",
            mapOf("t" to Logic.hm(it.s("time") ?: "").ifEmpty { "—" }, "L" to fmtNum(Logic.pf(it, "liters") ?: 0.0))) } ?: "")
    AlertDialog(onClose, title = { Text(t("현재 잔량")) },
        text = { Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(sub)
            if (gauge) {
                Text(t("연료 게이지"), color = MaterialTheme.colorScheme.onSurfaceVariant)
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Fuel.GAUGE.forEach { (k, fr) ->
                        val on = g == k
                        val lab: @Composable () -> Unit = { Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text(Fuel.gaugeShow(k), fontSize = 17.sp); Text(Math.round(tank * fr).toString() + " L", fontSize = 11.sp) } }
                        if (on) OkButton({ g = k }, Modifier.weight(1f), contentPadding = PaddingValues(2.dp)) { lab() }
                        else OutlinedButton({ g = k }, Modifier.weight(1f), contentPadding = PaddingValues(2.dp)) { lab() }
                    }
                }
            }
            OutlinedTextField(v, { v = it; err = "" }, label = { Text(t("연료 잔량 (L)")) },
                placeholder = { Text(if (tank > 0) Math.round(tank).toString() else "") }, singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), isError = err.isNotEmpty(),
                supportingText = if (err.isNotEmpty()) ({ Text(err) }) else null, textStyle = LocalTextStyle.current.copy(fontSize = 17.sp))
        } },
        confirmButton = { TextButton({
            val fr = Fuel.GAUGE.firstOrNull { it.first == g }?.second
            val n = if (fr != null && v.isBlank()) Math.round(tank * fr).toDouble() else v.trim().toDoubleOrNull()
            if (n == null || !n.isFinite() || n < 0) { err = t("0 이상의 값을 입력해 주세요."); return@TextButton }
            if (tank > 0 && n > tank) { err = I18n.tsub("탱크 용량({L}L)보다 많습니다.", mapOf("L" to Math.round(tank))); return@TextButton }
            Fuel.levelAdd(n, if (fr != null) g else ""); onClose()
        }) { Text(t("저장")) } },
        dismissButton = { TextButton(onClose) { Text(t("취소")) } })
}

// 옛 앱 ehFromPick · ehTotPick — 「시작 시점」 고르기, 「직접 입력」 이면 「시작일」 을 한 번 더
@Composable
private fun PickForm(opts: List<Pair<String, String>>, cur: String, day0: String, onDone: (String?, String) -> Unit) {
    var step by remember { mutableStateOf(0) }
    var d by remember { mutableStateOf(day0) }
    var err by remember { mutableStateOf("") }
    if (step == 0) AlertDialog({ onDone(null, "") }, title = { Text(t("시작 시점")) },
        text = { Column {
            opts.forEach { (k, l) -> Row(Modifier.fillMaxWidth().clickable { if (k == "date") step = 1 else onDone(k, "") }.padding(vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically) { RadioButton(k == cur, null); Spacer(Modifier.width(8.dp)); Text(t(l), fontSize = 17.sp) } }
        } },
        confirmButton = {}, dismissButton = { TextButton({ onDone(null, "") }) { Text(t("취소")) } })
    else AlertDialog({ onDone(null, "") }, title = { Text(t("직접 입력")) },
        text = { OutlinedTextField(d, { d = it; err = "" }, label = { Text(t("시작일")) }, singleLine = true, isError = err.isNotEmpty(),
            supportingText = if (err.isNotEmpty()) ({ Text(err) }) else null, textStyle = LocalTextStyle.current.copy(fontSize = 17.sp)) },
        confirmButton = { TextButton({ if (!Logic.isDay(d.trim())) err = t("시작일을 입력해 주세요") else onDone("date", d.trim()) }) { Text(t("적용")) } },
        dismissButton = { TextButton({ onDone(null, "") }) { Text(t("취소")) } })
}
