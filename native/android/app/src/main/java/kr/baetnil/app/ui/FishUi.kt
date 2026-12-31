package kr.baetnil.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.border
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

/*
 * ★ 낚시배 항해일지 (옛 앱 isFishing · tideRow · catchBox · fishRows · fishOf · fishField · catchAdd · catchN · catchCm · catchDel · catchTotal 그대로)
 *   · 낚시배일 때만 출발 칸 위에 물때(서해식 · 남해식 · 일본식 · 사리·조금)와 출조 전체 조과가 붙는다. 요트 · 보트 항해일지는 그대로다.
 *   · 중간 기록의 종류가 「포인트」 면 그 자리의 수심 · 수온 · 미끼 · 채비 · 잡은 것(어종을 누르면 한 마리씩, 가장 큰 것의 길이 cm).
 *   · 마릿수는 눌러서 센다 — 배 위에서 장갑 끼고 숫자를 타이핑할 수는 없다.
 */
object Fish {
    val SPECIES = listOf("광어", "우럭", "참돔", "감성돔", "농어", "갈치", "고등어", "삼치", "부시리", "방어", "한치", "오징어", "갑오징어", "주꾸미", "문어", "아나고", "기타")
    val BAITS = listOf("미꾸라지", "오징어살", "새우", "갯지렁이", "크릴", "메탈지그", "인치쿠", "타이라바", "에기", "웜")
    val RIGS = listOf("다운샷", "외줄", "편대", "카드채비", "지깅", "타이라바", "에깅", "텐야", "흘림", "원투")
    fun isFishing(b: JsonObject?) = Leg.boatType(b) == "fishing"
    // 옛 fishOf — 없으면 빈 것
    fun of(g: JsonObject?): JsonObject {
        val f = g?.get("fish") as? JsonObject ?: JsonObject(emptyMap())
        return JsonObject(mapOf("depth" to (f["depth"] ?: JsonPrimitive("")), "temp" to (f["temp"] ?: JsonPrimitive("")), "bait" to (f["bait"] ?: JsonPrimitive("")),
            "rig" to (f["rig"] ?: JsonPrimitive("")), "catches" to ((f["catches"] as? JsonArray) ?: JsonArray(emptyList()))))
    }
    fun catches(f: JsonObject) = f.arr("catches").mapNotNull { it as? JsonObject }
    private fun nOf(c: JsonObject) = (c.n("n") ?: c.s("n")?.toDoubleOrNull() ?: 0.0).toInt()
    // 옛 catchTotal — 출조 전체의 어종별 합계 (포인트 여러 곳을 모은다)
    data class Sum(val sp: String, val n: Int, val cm: Double)
    fun total(o: JsonObject): List<Sum> {
        val m = LinkedHashMap<String, Sum>()
        Leg.logs(o).forEach { g -> catches(of(g)).forEach { c ->
            val sp = (c.s("sp") ?: "").trim(); if (sp.isEmpty()) return@forEach
            val cur = m[sp] ?: Sum(sp, 0, 0.0)
            val cm = c.n("cm") ?: c.s("cm")?.toDoubleOrNull() ?: 0.0
            m[sp] = Sum(sp, cur.n + nOf(c), maxOf(cur.cm, cm))
        } }
        return m.values.filter { it.n > 0 }.sortedByDescending { it.n }
    }
    fun count(o: JsonObject) = total(o).sumOf { it.n }
    fun putFish(o: JsonObject, lid: String, f: (JsonObject) -> JsonObject): JsonObject =
        JsonObject(Leg.putLog(o, lid) { g -> JsonObject(g + ("fish" to f(of(g)))) } + ("seed" to JsonPrimitive(false)))
    fun numS(v: Double) = if (v % 1.0 == 0.0) v.toLong().toString() else v.toString()
}

// 옛 tideRow — 물때 + (고칠 때) 부르는 법 고르기와 설명
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TideRow(o: JsonObject, edit: Boolean) {
    val boat by Store.boat.collectAsState(initial = null)
    val sem = LocalSem.current
    val date = o.s("date")?.take(10) ?: return
    if (date.isEmpty()) return
    val st = Moon.tideStyle(boat)
    val nm = Moon.tideName(date, st); val mk = Moon.tideMark(date, st)
    // 옛 tideRow — .mrrow(.mrlbl 물때 · b.mrv · .chip.notice · .mrv2 음력) · 고칠 때 빈 .mrlbl + .tchip 넷 · .mrm(padding 0 0 8 74 · #7b8794)
    val lk = lookOf(Store.theme.collectAsState().value)
    Column {
        MrRow(t("물때")) {
            Text(nm.ifEmpty { "—" }, fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lk))
            if (mk.isNotEmpty()) OChip(mk, "notice")
            Text(I18n.tsub("음력 {d}일", mapOf("d" to Moon.lunarDay(date))), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x6E8497, lk))
        }
        if (edit) {
            MrRow(" ") {
                FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("west" to "서해식", "south" to "남해식", "jp" to "일본식", "sn" to "사리·조금").forEach { (k, l) ->
                        OldFilter(st == k, { boat?.let { Store.saveBoat(JsonObject(it + ("tideStyle" to JsonPrimitive(k)))) } }, { Text(t(l), fontSize = 12.5.sp) })   // 옛 .tchip
                    }
                }
            }
            Text(t("지역마다 부르는 법이 다릅니다. 서해는 조금 다음이 무시, 남해는 바로 1물입니다.") + "\n" +
                t("일본은 大潮·中潮·小潮·長潮·若潮 다섯 가지로 부릅니다. 공식 기준표가 없어 자료마다 하루쯤 다를 수 있습니다.") + "\n" +
                t("음력 날짜는 달의 삭(朔) 시각으로 계산합니다."), Modifier.padding(start = 74.dp, bottom = 8.dp), fontSize = 12.sp, lineHeight = 19.2.sp, color = OldColor.of(0x7B8794, lk))
        }
    }
}

// 옛 catchBox — 출조 전체 조과
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun CatchBox(o: JsonObject, edit: Boolean) {
    val sem = LocalSem.current
    val tot = remember(o) { Fish.total(o) }
    // 옛 catchBox — .mrrow(.mrlbl 조과 · .mrm #7b8794 또는 b.mrv 총 · .mrv2 종) · .fchips(padding 0 12 10)
    val lk = lookOf(Store.theme.collectAsState().value)
    Column {
        MrRow(t("조과")) {
            if (tot.isEmpty()) Text(t(if (edit) "포인트에서 어종을 누르면 여기에 표시됩니다" else "기록 없음"), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x7B8794, lk))
            else {
                Text(I18n.tsub("총 {n}마리", mapOf("n" to Fish.count(o))), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lk))
                Text(I18n.tsub("{n}종", mapOf("n" to tot.size)), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x6E8497, lk))
            }
        }
        if (tot.isNotEmpty()) FlowRow(Modifier.padding(start = 12.dp, end = 12.dp, top = 7.dp, bottom = 10.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            tot.forEach { x -> OChip(t(x.sp) + " " + I18n.tsub("{n}마리", mapOf("n" to x.n)) + (if (x.cm > 0) " · " + t("최대") + " " + Fish.numS(x.cm) + "cm" else ""), "") }
        }
    }
}

// 옛 fishRows — 포인트 한 곳: 수심 · 수온 · 미끼 · 채비 · 잡은 것
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun FishRows(o: JsonObject, lid: String, edit: Boolean, set: (JsonObject) -> Unit) {
    val sem = LocalSem.current
    val cur = rememberUpdatedState(o)
    val f = Fish.of(Leg.logOf(o, lid))
    val cs = Fish.catches(f)
    var other by remember { mutableStateOf(false) }
    fun put(fn: (JsonObject) -> JsonObject) = set(Fish.putFish(cur.value, lid, fn))
    // 옛 catchAdd — 있던 어종이면 한 마리 더, 없으면 새 줄
    fun add(nm0: String) {
        val nm = nm0.trim(); if (nm.isEmpty()) return
        put { ff ->
            val l = Fish.catches(ff)
            val had = l.firstOrNull { it.s("sp") == nm }
            val nl = if (had != null) l.map { if (it === had) JsonObject(it + ("n" to JsonPrimitive(((it.n("n") ?: 0.0).toInt()) + 1))) else it }
                else l + buildJsonObject { put("id", Store.newId()); put("sp", nm); put("n", 1); put("cm", "") }
            JsonObject(ff + ("catches" to JsonArray(nl)))
        }
    }
    fun cput(cid: String, fn: (JsonObject) -> JsonObject?) = put { ff ->
        JsonObject(ff + ("catches" to JsonArray(Fish.catches(ff).mapNotNull { if (it.s("id") == cid) fn(it) else it })))
    }
    if (!edit) {
        val info = listOfNotNull(f.s("depth")?.ifBlank { null }?.let { "${it}m" }, f.s("temp")?.ifBlank { null }?.let { "$it℃" },
            f.s("bait")?.ifBlank { null }, f.s("rig")?.ifBlank { null }).joinToString(" · ")
        val got = cs.filter { (it.n("n") ?: 0.0) > 0 }
        if (info.isEmpty() && got.isEmpty()) return
        // 옛 .mrrow — 빈 .mrlbl · .mrm(12 · #7b8794)
        MrRow("") { Text(info.ifEmpty { "—" }, Modifier.weight(1f).padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value))) }
        if (got.isNotEmpty()) FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            got.forEach { c -> OChip(t(c.s("sp") ?: "") + " " + I18n.tsub("{n}마리", mapOf("n" to (c.n("n") ?: 0.0).toInt())) +
                ((c.n("cm") ?: c.s("cm")?.toDoubleOrNull())?.takeIf { it > 0 }?.let { " · " + t("최대") + " " + Fish.numS(it) + "cm" } ?: ""), "") }
        }
        return
    }
    // 옛 .fishbox — 바탕 #0b1a29 · 테두리 #12283e · 모서리 10 · 안 4 0 (안 칸들은 .mrrow 가 양옆 12)
    val fl = lookOf(Store.theme.collectAsState().value)
    Column(Modifier.padding(top = 2.dp, bottom = 10.dp).fillMaxWidth().background(OldColor.of(0x0B1A29, fl), RoundedCornerShape(10.dp))
        .border(1.dp, OldColor.of(0x12283E, fl), RoundedCornerShape(10.dp)).padding(horizontal = 12.dp, vertical = 4.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)) {
        // 옛 .fishbox .mrrow — .mrlbl 수심 · 칸 m · .mrlbl(width auto · 왼쪽 10) 수온 · 칸 ℃
        MrRow(t("수심")) {
            NumBox(f.s("depth") ?: "") { v -> put { JsonObject(it + ("depth" to JsonPrimitive(v))) } }
            Text("m")
            Text(t("수온"), Modifier.padding(start = 10.dp), fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.26.sp, color = OldColor.of(0x8398AC, lookOf(Store.theme.collectAsState().value)))
            NumBox(f.s("temp") ?: "") { v -> put { JsonObject(it + ("temp" to JsonPrimitive(v))) } }
            Text("℃")
        }
        // 미끼 · 채비 — 같은 것을 다시 누르면 해제 (옛 fishField)
        listOf("bait" to ("미끼" to Fish.BAITS), "rig" to ("채비" to Fish.RIGS)).forEach { (k, p) ->
            MrRow(t(p.first)) {}   // 옛 .mrrow .mrlbl
            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                p.second.forEach { x -> OldFilter(f.s(k) == x, { put { JsonObject(it + (k to JsonPrimitive(if (it.s(k) == x) "" else x))) } }, { Text(x) }) }
            }
        }
        // 옛 .mrrow — .mrlbl 조과 · .mrm(12 · #7b8794)
        MrRow(t("조과")) {
            Text(t("어종을 누르면 한 마리씩 추가 · 오른쪽 칸은 가장 큰 것의 길이(cm)"), Modifier.weight(1f).padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value)))
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            // 옛 .tchip (마지막 규칙 — .tab 과 같은 모양) — 미끼 · 채비와 같다
            Fish.SPECIES.forEach { x -> OldFilter(false, { if (x == "기타") other = true else add(x) }, { Text(t(x) + if (x == "기타") " " + t("직접") else "") }) }
        }
        cs.forEach { c ->
            val cid = c.s("id") ?: return@forEach
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(t(c.s("sp") ?: ""), Modifier.weight(1f), fontWeight = FontWeight.Bold)
                MiniBtn("−") { cput(cid) { JsonObject(it + ("n" to JsonPrimitive(maxOf(0, (it.n("n") ?: 0.0).toInt() - 1)))) } }
                Text(((c.n("n") ?: 0.0).toInt()).toString(), fontWeight = FontWeight.Bold)
                MiniBtn("+", grn = true) { cput(cid) { JsonObject(it + ("n" to JsonPrimitive((it.n("n") ?: 0.0).toInt() + 1))) } }
                NumBox(c.s("cm") ?: "", "cm") { v -> cput(cid) { JsonObject(it + ("cm" to JsonPrimitive(v))) } }
                MiniBtn("×", red = true) { cput(cid) { null } }   /* 옛 .catchrow .minib · .minib.grn · .minib.red */
            }
        }
    }
    // 목록에 없는 어종 — 직접 넣는다 (옛 openForm 어종 직접 입력)
    if (other) AskText(t("어종 직접 입력"), "", sub = t("목록에 없는 항목을 직접 입력해 주세요"), label = "어종", ph = "예: 열기", ok = "추가",
        form = true, check = { v -> if (v.trim().isEmpty()) t("어종을 입력해 주세요") else null }) { v -> other = false; v?.let { add(it) } }
}

// 숫자 칸 — 친 그대로 넣는다 (창의 [저장] 이 담는다)
@Composable
private fun NumBox(v: String, ph: String = "", onSet: (String) -> Unit) {
    OutlinedTextField(v, { s -> onSet(s.filter { it.isDigit() || it == '.' }) }, Modifier.width(80.dp), singleLine = true,
        placeholder = if (ph.isNotEmpty()) ({ Text(ph) }) else null,
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), textStyle = LocalTextStyle.current.copy(fontSize = 16.sp), shape = OldFieldShape, colors = oldFieldColors())
}
