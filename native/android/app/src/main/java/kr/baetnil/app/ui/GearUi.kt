package kr.baetnil.app.ui

import androidx.compose.ui.draw.drawBehind
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.data.Json
import kr.baetnil.app.t

// ★ 장비 연결 · 정비수첩 단계 — 옛 앱 gearPickRow · gearPick · gearMakeFor · mlogBody · howBlock · gearBody ·
//   gearStatePick · gearRepairAsk · gearTieBlock · gearFindBlock · gearHistBlock · mrActs(장비) · gearReplace 를 그대로.
//   옛 앱 openMR(kind, id) 처럼 다른 기록을 그 자리에서 연다 — 지금 창은 밑에 그대로 둔다.

class Opener {
    var k by mutableStateOf<Kind?>(null)
    var o by mutableStateOf<JsonObject?>(null)
    var isNew by mutableStateOf(false)
    fun open(kind: Kind, rec: JsonObject, new: Boolean = false) { k = kind; o = rec; isNew = new }
}

@Composable
fun OpenerHost(op: Opener) {
    val locked by Store.locked.collectAsState()
    val k = op.k; val o = op.o
    if (k != null && o != null) RecEdit(k, o, op.isNew, locked) { op.k = null; op.o = null }
}

private val KO = java.text.Collator.getInstance(java.util.Locale.KOREAN)

// 옛 앱 .mrrow — 라벨 80 · 값 · 작은 단추
@Composable
private fun LinkRow(label: String, value: String, btn: String?, onBtn: () -> Unit) {
    MrRow(t(label)) {   // 옛 .mrrow .mrlbl
        Text(value, Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))   // 옛 b.mrv
        if (btn != null) MiniBtn(t(btn), blu = true) { onBtn() }      // 옛 .minib.blu
    }
}

// 옛 앱 .ghead — 머리 · 개수 (누르면 펼치는 것은 ▾ ▸)
@Composable
private fun Head(title: String, n: Int?, arrow: String? = null, onClick: (() -> Unit)? = null) {
    // 옛 앱 .ghead (마지막 규칙) — 위 30 · 밑 8 · 밑줄 var(--bd2) · b{11.5 700 #8FA6BA .04em} · .gcnt{10.5 #7C93A8 · 오른쪽}
    //   n 이 null 이면 개수 자리에 화살표만 (옛 gearFind 머리) · 아니면 개수 뒤 화살표(#7b8794)
    val lk = lookOf(Store.theme.collectAsState().value)
    val line = OldColor.of(0x132433, lk)
    Row(Modifier.fillMaxWidth().padding(bottom = 2.dp).then(if (onClick != null) Modifier.clickable { onClick() } else Modifier)
        .drawBehind { drawLine(line, androidx.compose.ui.geometry.Offset(0f, size.height - 0.5f), androidx.compose.ui.geometry.Offset(size.width, size.height - 0.5f), 1.dp.toPx()) }
        .padding(start = 2.dp, end = 2.dp, top = 30.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(t(title), Modifier.weight(1f), fontSize = 11.5.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.46.sp, color = OldColor.of(0x8FA6BA, lk))
        if (n != null) Text(n.toString(), fontSize = 10.5.sp, color = OldColor.of(0x7C93A8, lk))
        if (arrow != null) Text(arrow, fontSize = if (n == null) 10.5.sp else 15.sp, color = OldColor.of(if (n == null) 0x7C93A8 else 0x7B8794, lk))
    }
}

// 옛 앱 .mrbtn.gbtn — 제목 단추, 오른쪽에 상태 글자
@Composable
private fun GBtn(title: String, st: String, k: String, onClick: () -> Unit) {
    val sem = LocalSem.current
    PlainButton(onClick, Modifier.fillMaxWidth()) {
        Text(title, Modifier.weight(1f))
        if (st.isNotEmpty()) Text(st, fontSize = 13.sp, fontWeight = FontWeight.Bold,
            color = when (k) { "late" -> sem.red; "soon" -> sem.amber; "ok" -> sem.green; else -> sem.muted })
    }
}

// 옛 앱 openForm 의 pick — 누르면 고른다 (옛 앱 「선택」 단추 대신 누르는 그 자리에서)
data class Opt(val v: String, val name: String, val sub: String = "", val tr: Boolean = true)

@Composable
fun PickList(title: String, opts: List<Opt>, cur: String, onPick: (String?) -> Unit) {
    AlertDialog({ onPick(null) }, title = { Text(title) },
        // 옛 openForm pick — .fopt 상자(b 14.5 · 700 · span 12 #8a97a8, 고른 것 #12314a · 선 #4ad9ff)
        text = { Column(Modifier.verticalScroll(rememberScrollState())) { FoptPick("", opts, cur) { onPick(it) } } },
        confirmButton = {}, dismissButton = { TextButton({ onPick(null) }) { Text(t("취소")) } })
}

// 옛 앱 askText · openForm 의 글 칸 하나
@Composable
fun AskText(title: String, init: String, sub: String = "", label: String = "", ph: String = "", ok: String = "확인",
            check: (String) -> String? = { null }, form: Boolean = false, onDone: (String?) -> Unit) {
    var v by remember { mutableStateOf(init) }
    var err by remember { mutableStateOf("") }
    val field: @Composable () -> Unit = {
        if (sub.isNotEmpty()) Text(sub, color = MaterialTheme.colorScheme.onSurfaceVariant)
        OutlinedTextField(v, { v = it; err = "" }, Modifier.fillMaxWidth(), singleLine = true,
            label = if (label.isNotEmpty()) ({ Text(t(label)) }) else null, placeholder = if (ph.isNotEmpty()) ({ Text(t(ph)) }) else null,
            isError = err.isNotEmpty(), supportingText = if (err.isNotEmpty()) ({ Text(err) }) else null,
            textStyle = LocalTextStyle.current.copy(fontSize = 17.sp), shape = OldFieldShape, colors = oldFieldColors())
    }
    // ★ 옛 openForm 의 글 칸 하나(form) — 화면 전체 쓰기 창, 맨 아래 [취소] [ok]. 옛 askText(작은 창)는 그대로 작은 창
    if (form) FullPane(title, { onDone(null) }, foot = { FormFoot(ok, { val e = check(v); if (e != null) err = e else onDone(v) }, { onDone(null) }) }) {
        // 옛 #formBody — #formSub · .frow(칸 이름 위 · 어두운 칸)
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 12.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            if (sub.isNotEmpty()) FormSub(sub)
            FField(label, v, { v = it; err = "" }, ph = ph, err = err)
        }
    }
    // 옛 askText — tellShow 상자(.tellbox) 안 입력칸 .tellinp · [취소] [확인(.ok)]
    else TellBox({ onDone(null) }, title = title, msg = sub, extra = {
        TellInput(v, { v = it; err = "" }, if (ph.isNotEmpty()) t(ph) else "")
        if (err.isNotEmpty()) Text(err, Modifier.padding(top = 5.dp), fontSize = 12.5.sp, color = MaterialTheme.colorScheme.error)
    }) {
        TellBtn(t("취소")) { onDone(null) }
        TellBtn(t(ok), "ok") { val e = check(v); if (e != null) err = e else onDone(v) }
    }
}

// ── 정기점검 · 수리의 「장비」 줄 (옛 앱 gearPickRow · gearPick · gearMakeFor)
//   등록 안 한 장비는 이름만 쳐 둘 수 있다 (gearName). 장비 목록 끝에 「직접 입력」 · 「장비 추가」.
@Composable
fun GearPickRow(o: JsonObject, edit: Boolean, set: (JsonObject) -> Unit) {
    val d by Gear.db.collectAsState()
    val op = remember { Opener() }
    var pick by remember { mutableStateOf(false) }
    var typing by remember { mutableStateOf(false) }
    val now = Gear.gearOf(d, o.s("gearId"))
    val typed = if (now == null) (o.s("gearName") ?: "").trim() else ""
    val v = when { now != null -> t(Gear.sysOf(now)) + " · " + Gear.label(now); typed.isNotEmpty() -> typed; else -> t("선택 안 함") }
    MrRow(t("장비")) {   // 옛 .mrrow .mrlbl
        if (edit) PlainButton({ pick = true }, Modifier.weight(1f)) { Text(v) }
        else Text(now?.let { Gear.label(it) } ?: typed.ifEmpty { "—" }, Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))
        if (now != null) MiniBtn(t("장비 보기"), blu = true) { op.open(Kinds.gear, now) }      // 옛 .minib.blu
    }
    if (pick) {
        val pri = Gear.sysFor(o.s("grp") ?: "")
        fun rank(g: JsonObject) = Gear.SYS.indexOf(Gear.sysOf(g)).let { if (it < 0) 99 else it }
        val cmp = Comparator<JsonObject> { a, b -> (rank(a) - rank(b)).takeIf { it != 0 } ?: KO.compare(Gear.label(a), Gear.label(b)) }
        val rows = Gear.gearRows(d)
        val list = rows.filter { Gear.sysOf(it) in pri }.sortedWith(cmp) + rows.filter { Gear.sysOf(it) !in pri }.sortedWith(cmp)
        val opts = listOf(Opt("", "선택 안 함")) + list.map { Opt(it.s("id") ?: "", Gear.label(it), Gear.sysOf(it), tr = false) } +
            listOf(Opt("__type", "직접 입력"), Opt("__add", "장비 추가"))
        // 옛 gearPick openForm — 칸 하나(「장비」 .fopt), 맨 아래 [취소] [선택]
        PickPane(o.s("name")?.ifEmpty { null } ?: o.s("title")?.ifEmpty { null } ?: t("장비"), "장비", opts,
            if (typed.isNotEmpty()) "__type" else (o.s("gearId") ?: "")) { x ->
            pick = false
            when (x) {
                null -> {}
                "__add" -> { val (g, r) = Gear.makeFor(o); Store.put("maint", g); set(r) }
                "__type" -> typing = true
                else -> set(JsonObject(o + ("gearId" to JsonPrimitive(x)) + (if (x.isNotEmpty()) mapOf("gearName" to JsonPrimitive("")) else emptyMap())))
            }
        }
    }
    if (typing) AskText(t("장비"), o.s("gearName") ?: "") { s ->
        typing = false
        if (s != null) set(JsonObject(o + mapOf("gearId" to JsonPrimitive(""), "gearName" to JsonPrimitive(s.trim()))))
    }
    OpenerHost(op)
}

// ── 정비수첩 창의 이어진 것 (옛 앱 mlogBody — 정기점검 · 수리 · 장비 줄) 과 「정비 절차」 머리
@Composable
fun MlogLinks(o: JsonObject, edit: Boolean, set: (JsonObject) -> Unit) {
    val d by Gear.db.collectAsState()
    val op = remember { Opener() }
    val m = Gear.maintOf(d, o.s("maintId"))
    val rp = Gear.repairOf(d, o.s("repairId"))
    val gears = Gear.gearRows(d)
    val g = Gear.gearOf(d, o.s("gearId"))
    if (m != null) LinkRow("정기점검", m.s("name") ?: "", "항목 보기") { op.open(Kinds.maint, m) }
    if (rp != null) LinkRow("수리", rp.s("title") ?: "", "수리 보기") { op.open(Kinds.repair, rp) }
    if (gears.isNotEmpty()) {
        var menu by remember { mutableStateOf(false) }
        MrRow(t("장비")) {   // 옛 .mrrow .mrlbl
            if (edit) Box(Modifier.weight(1f)) {
                PlainButton({ menu = true }, Modifier.fillMaxWidth()) { Text(g?.let { t(Gear.sysOf(it)) + " · " + Gear.label(it) } ?: t("선택 안 함")) }
                DropdownMenu(menu, { menu = false }) {
                    DropdownMenuItem({ Text(t("선택 안 함")) }, { menu = false; set(JsonObject(o + ("gearId" to JsonPrimitive("")))) })
                    gears.sortedWith { a, b -> KO.compare(Gear.label(a), Gear.label(b)) }.forEach { x ->
                        DropdownMenuItem({ Text(t(Gear.sysOf(x)) + " · " + Gear.label(x)) }, { menu = false; set(JsonObject(o + ("gearId" to JsonPrimitive(x.s("id") ?: "")))) })
                    }
                }
            } else Text(g?.let { Gear.label(it) } ?: "—", Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))
            if (g != null) MiniBtn(t("장비 보기"), blu = true) { op.open(Kinds.gear, g) }      // 옛 .minib.blu
        }
    }
    // 옛 .secl(위 16) 「정비 절차」 · .mrm(padding 0 14 8 · #7b8794)
    Secl(t("정비 절차"))
    Text(t("한 단계 = 사진 한 장 + 설명 한 줄. 다음에 같은 작업을 할 때나 같은 배를 타는 다른 사람이 참고할 수 있습니다."),
        Modifier.padding(start = 14.dp, end = 14.dp, bottom = 8.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value)))
    OpenerHost(op)
}

// ── 정비 절차 단계들 (옛 앱 howBlock 의 단계 · howAdd · howDel · howMove · howText · howPhoto · howPhotoDel)
//   한 단계 = 사진 한 장 + 설명 한 줄. 고치는 단추는 보기 전용일 때 감춘다 (옛 4.69 edt).
@Composable
fun HowBlock(o: JsonObject, edit: Boolean, set: (JsonObject) -> Unit) {
    val cur by rememberUpdatedState(o)
    val alive = remember { booleanArrayOf(true) }
    DisposableEffect(Unit) { onDispose { alive[0] = false } }
    val steps = Gear.howSteps(o)
    fun save(a: List<JsonObject>) = set(JsonObject(cur + ("how" to JsonArray(a))))
    fun step(i: Int, f: (JsonObject) -> JsonObject) { val a = Gear.howSteps(cur).toMutableList(); if (i in a.indices) { a[i] = f(a[i]); save(a) } }
    steps.forEachIndexed { i, x -> key(i) {
        HowStep(i, x, edit,
            onText = { v -> step(i) { s -> JsonObject(s + ("v" to JsonPrimitive(v))) } },
            onPhoto = { files -> resizeEach(files.take(1)) { url ->
                Photos.scope.launch {
                    val u = Photos.store(listOf(url)).photos.firstOrNull() ?: url
                    withContext(Dispatchers.Main) {
                        if (alive[0]) step(i) { s -> JsonObject(s + ("p" to JsonPrimitive(u))) } else Photos.drop(listOf(u))
                    }
                }
            } },
            onPhotoDel = { step(i) { s -> JsonObject(s + ("p" to JsonPrimitive(""))) } },
            onMove = { dd -> val a = Gear.howSteps(cur).toMutableList(); val j = i + dd
                if (i in a.indices && j in a.indices) { val t0 = a[i]; a[i] = a[j]; a[j] = t0; save(a) } },
            onDel = { val a = Gear.howSteps(cur).toMutableList(); if (i in a.indices) { a.removeAt(i); save(a) } })
    } }
    if (edit) PlainButton({
        if (steps.size >= Gear.HOW_MAX) Say.tell(I18n.tsub("단계는 {n}개까지입니다.", mapOf("n" to Gear.HOW_MAX)))
        else save(steps + buildJsonObject { put("v", ""); put("p", "") })
    }, Modifier.fillMaxWidth()) { Text(I18n.tsub("+ 단계 추가 ({n}/{m})", mapOf("n" to steps.size, "m" to Gear.HOW_MAX))) }
}

@Composable
private fun HowStep(i: Int, x: JsonObject, edit: Boolean, onText: (String) -> Unit, onPhoto: (List<ByteArray>) -> Unit,
                    onPhotoDel: () -> Unit, onMove: (Int) -> Unit, onDel: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val p = x.s("p") ?: ""
    var view by remember { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    val pk = rememberPicker(false, onPhoto)
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Box(Modifier.size(28.dp).clip(CircleShape).background(OldColor.of(0x1B2E3E, look)), contentAlignment = Alignment.Center) {
            Text((i + 1).toString(), fontWeight = FontWeight.Bold, fontSize = 14.sp)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            if (p.isNotEmpty()) {
                PhotoImg(p, Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).clickable { view = true }, want = 1600, crop = false)
                if (edit) PlainButton(onPhotoDel) { Text(t("사진 삭제"), color = OldColor.of(0xE4756A, look)) }
            } else if (edit) Box {
                PlainButton({ menu = true }) { Text(t("사진 추가")) }
                DropdownMenu(menu, { menu = false }) {
                    DropdownMenuItem({ Text(t("촬영")) }, { menu = false; pk.cam() })
                    DropdownMenuItem({ Text(t("앨범")) }, { menu = false; pk.album() })
                }
            }
            OutlinedTextField(x.s("v") ?: "", { onText(it) }, Modifier.fillMaxWidth(), readOnly = !edit, minLines = 2,
                placeholder = { Text(t("이 단계의 작업 내용")) }, textStyle = LocalTextStyle.current.copy(fontSize = 16.sp), shape = OldFieldShape, colors = oldFieldColors())
            if (edit) Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                PlainButton({ onMove(-1) }) { Text("↑") }
                PlainButton({ onMove(1) }) { Text("↓") }
                PlainButton(onDel) { Text(t("삭제"), color = OldColor.of(0xE4756A, look)) }
            }
        }
    }
    if (view) PhotoViewer(listOf(p), 0) { view = false }
}

// ── 정기점검 · 수리 창 아래 「이 항목의 정비수첩」 · 「이 수리의 정비수첩」 과 「+ 정비수첩에 … 기록」
//   (옛 앱 openMR('maint' · 'repair') · addMlogForItem · addMlogForRepair — 제목·장비를 물려받는다)
@Composable
fun MlogList(o: JsonObject, edit: Boolean, repair: Boolean) {
    val d by Gear.db.collectAsState()
    val op = remember { Opener() }
    val id = o.s("id") ?: ""
    val rows = if (repair) Gear.mlogForRepair(d, id) else Gear.mlogForItem(d, id).sortedByDescending { it.s("date") ?: "" }
    if (rows.isNotEmpty()) {
        Head(if (repair) "이 수리의 정비수첩" else "이 항목의 정비수첩", rows.size)
        // 옛 .mr.gitem — .ct(.cn{16.5 · 450 · #F1F7FC} · .chip 「n단계」) · .mrm{12 · #8098AD · 위 7} · padding 17 2 · 밑줄 var(--bd2)
        val glk = lookOf(Store.theme.collectAsState().value)
        rows.forEach { x ->
            Column(Modifier.fillMaxWidth().clickable { op.open(Kinds.mlog, x) }.padding(horizontal = 2.dp, vertical = 17.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(Gear.mlogTitle(d, x), Modifier.weight(1f), fontSize = 16.5.sp, fontWeight = FontWeight(450), letterSpacing = (-0.33).sp, color = OldColor.of(0xF1F7FC, glk))
                    Gear.howSteps(x).size.takeIf { it > 0 }?.let { OChip(I18n.tsub("{n}단계", mapOf("n" to it))) }
                }
                Text(x.s("date") ?: "", Modifier.padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(0x8098AD, glk))
            }
            HorizontalDivider(color = OldColor.of(0x132433, glk))
        }
    }
    if (edit) PlainButton({
        val seed = if (repair) mapOf("repairId" to id, "gearId" to (o.s("gearId") ?: ""), "title" to (o.s("title") ?: ""))
            else mapOf("maintId" to id, "gearId" to (o.s("gearId") ?: ""), "title" to (o.s("name") ?: ""))
        op.open(Kinds.mlog, Gear.mlogNew(seed), new = true)
    }, Modifier.fillMaxWidth()) { Text(t(if (repair) "+ 정비수첩에 수리 방법 기록" else "+ 정비수첩에 작업 방법 기록")) }
    OpenerHost(op)
}

// ── 장비의 「상태」 줄 (옛 앱 gearBody 상태줄 · gearStatePick · gearRepairAsk)
//   상태는 연결된 고장 기록에서 나온다. 「고장」 을 고르면 내용을 받아 수리목록에 추가하고, 「이상 없음」 이면 그 고장들을 완료 처리한다.
@Composable
fun GearStateRow(o: JsonObject, edit: Boolean) {
    val d by Gear.db.collectAsState()
    val sem = LocalSem.current
    val scope = rememberCoroutineScope()
    val op = remember { Opener() }
    var pick by remember { mutableStateOf(false) }
    var asking by remember { mutableStateOf(false) }
    val id = o.s("id") ?: ""
    val open = Gear.gearRepair(d, id).filter { it.s("status") != "done" }
    val txt = if (open.isNotEmpty()) I18n.tsub("고장 {n}", mapOf("n" to open.size)) else t("이상 없음")
    val col = if (open.isNotEmpty()) sem.red else sem.green
    MrRow(t("상태")) {   // 옛 .mrrow .mrlbl
        if (edit) PlainButton({ pick = true }, Modifier.weight(1f)) { Text(txt, color = col, fontWeight = FontWeight.Bold) }
        else Text(txt, Modifier.weight(1f), color = col, fontWeight = FontWeight.Bold)
    }
    // 옛 gearStatePick openForm — 「상태」(.fopt 둘) · 맨 아래 [취소] [선택]
    if (pick) PickPane(Gear.label(o), "상태", listOf(Opt("ok", "이상 없음"), Opt("bad", "고장", "수리목록에 추가됩니다")), if (open.isNotEmpty()) "bad" else "ok") { v ->
        pick = false
        if (v == "bad") { if (open.isNotEmpty()) op.open(Kinds.repair, open[0]) else asking = true }
        else if (v == "ok" && open.isNotEmpty()) scope.launch {
            if (!Say.ask(I18n.tsub("이 장비의 고장 {n}건을 완료 처리할까요?", mapOf("n" to open.size)), ok = t("완료 처리"))) return@launch
            open.forEach { r -> Store.put("repair", JsonObject(r + mapOf("status" to JsonPrimitive("done"), "doneDate" to JsonPrimitive(today())))) }
        }
    }
    if (asking) RepairAsk(o) { asking = false }
    OpenerHost(op)
}

// 옛 앱 gearRepairAsk — 내용을 먼저 받는다 (빈 제목으로는 안 만든다)
@Composable
private fun RepairAsk(g: JsonObject, onClose: () -> Unit) {
    AskText(t("+ 고장"), "", sub = I18n.tsub("{gear} · 수리목록에 추가됩니다", mapOf("gear" to Gear.label(g))), label = "내용", ph = "고장·수리 내용", ok = "추가",
        form = true, check = { if (it.trim().isEmpty()) t("내용을 입력해 주세요") else null }) { v ->
        onClose()
        val s = v?.trim() ?: return@AskText
        val sys = Gear.sysOf(g)
        Store.put("repair", buildJsonObject {
            put("id", Store.newId()); put("grp", if (sys == "기타") "" else sys); put("title", s); put("status", "open"); put("gearId", g.s("id") ?: "")
            put("note", ""); put("photos", JsonArray(emptyList())); put("pin", JsonNull); put("created", today()); put("doneDate", "")
        })
        Say.tell(t("수리목록에 추가했습니다"), kind = "good")
    }
}

// ── 장비 창의 「종류」 · 「제조사」 고르기 (옛 앱 datalist — 고르거나 직접 입력)
@Composable
fun SuggestMenu(list: List<String>, tr: Boolean, onPick: (String) -> Unit) {
    if (list.isEmpty()) return
    var menu by remember { mutableStateOf(false) }
    Box {
        TextButton({ menu = true }) { Text(t("선택") + " ▾") }
        DropdownMenu(menu, { menu = false }) {
            list.forEach { v -> DropdownMenuItem({ Text(if (tr) t(v) else v) }, { menu = false; onPick(v) }) }
        }
    }
}

// ── 장비 창의 이어진 기록들 (옛 앱 gearBody 의 hung · gearTieBlock · gearHistBlock · 이 장비의 부품)
@Composable
fun GearLinks(o: JsonObject, edit: Boolean) {
    val d by Gear.db.collectAsState()
    val vr by Logic.vrFlow.collectAsState()
    val op = remember { Opener() }
    val id = o.s("id") ?: ""
    val mts = Gear.gearMaint(d, id); val rps = Gear.gearRepair(d, id); val pts = Gear.gearParts(d, id)
    val logs = Gear.mlogForGear(d, id); val rvs = Gear.rvForGear(d, id)
    // 옛 gearBody — 보기 전용이면 설명서 칸 대신 [설명서 열기]
    val ctx = androidx.compose.ui.platform.LocalContext.current
    o.s("manual")?.trim()?.ifEmpty { null }?.let { u -> if (!edit) PlainButton({ openLink(ctx, u) }) { Text(t("설명서 열기")) } }
    if (mts.isNotEmpty()) { Head("이 장비의 정기점검", mts.size)
        mts.forEach { m -> val s = Logic.mStatus(m, vr); GBtn(m.s("name")?.ifEmpty { null } ?: t("(이름 없음)"), s.text, s.k) { op.open(Kinds.maint, m) } } }
    if (rps.isNotEmpty()) { Head("이 장비의 수리", rps.size)
        rps.forEach { r -> val st = r.s("status") ?: ""
            GBtn(r.s("title")?.ifEmpty { null } ?: t("(제목 없음)"), when (st) { "open" -> t("고장"); "progress" -> t("진행중"); "done" -> t("완료"); else -> "" },
                when (st) { "open" -> "late"; "progress" -> "soon"; "done" -> "ok"; else -> "none" }) { op.open(Kinds.repair, r) } } }
    if (logs.isNotEmpty()) { Head("이 장비의 정비수첩", logs.size)
        logs.forEach { x -> GBtn(Gear.mlogTitle(d, x), x.s("date") ?: "", "none") { op.open(Kinds.mlog, x) } } }
    if (rvs.isNotEmpty()) { Head("이 장비의 리뷰", rvs.size)
        rvs.forEach { r -> GBtn(Gear.rvTitle(r), if ((r.n("stars") ?: 0.0) != 0.0) Gear.rvStarText(r.n("stars")) else "", "none") { op.open(Kinds.review, r) } } }
    if (edit) GearTie(o)
    GearHist(o, op)
    if (pts.isNotEmpty()) { Head("이 장비의 부품", pts.size)
        val look = lookOf(Store.theme.collectAsState().value)
        pts.forEach { x ->
            // 옛 .mr.gitem — .cn · .chip(#E8B33C) 「재고 부족」 · .mrm 수량 · 보관함 · 밑줄 var(--bd2)
            Column(Modifier.fillMaxWidth().drawBehind { drawLine(OldColor.of(0x132433, look), androidx.compose.ui.geometry.Offset(0f, size.height - 0.5f), androidx.compose.ui.geometry.Offset(size.width, size.height - 0.5f), 1.dp.toPx()) }
                .padding(horizontal = 2.dp, vertical = 17.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(x.s("name") ?: "", Modifier.weight(1f), fontSize = 16.5.sp, fontWeight = FontWeight(450), letterSpacing = (-0.33).sp, color = OldColor.of(0xF1F7FC, look))
                    // 옛 앱 stockLow — 최소 수량보다 적으면
                    val min = x.n("min") ?: 0.0
                    val q = (x.s("qty") ?: "").trim().takeIf { Regex("^\\d+(\\.\\d+)?$").matches(it) }?.toDouble()
                    if (min > 0 && q != null && q < min) OChip(t("재고 부족"), "yel")
                }
                Text((x.s("qty") ?: "") + (x.s("unit") ?: "") + Gear.lockerName(d, x).let { if (it.isNotEmpty()) " · $it" else "" },
                    Modifier.padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(0x8098AD, look))
            }
        } }
    if (mts.isEmpty() && rps.isEmpty() && pts.isEmpty() && rvs.isEmpty() && logs.isEmpty())
        Text(t("아직 연결된 기록이 없습니다. 아래에서 찾아 연결하실 수 있습니다."), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 왼쪽
    OpenerHost(op)
}

// 옛 앱 gearTieBlock · gearFindBlock · gearTieGo · gearTieUndo — 고른 것만 매단다. 매단 뒤에도 되돌릴 수 있다.
@Composable
private fun GearTie(g: JsonObject) {
    val d by Gear.db.collectAsState()
    val gid = g.s("id") ?: ""
    val picked = remember { mutableStateMapOf<String, Boolean>() }
    var last by remember { mutableStateOf<List<Gear.Tie>>(emptyList()) }
    var findOpen by remember { mutableStateOf(false) }
    var q by remember { mutableStateOf("") }
    val cs = remember(d, g) { Gear.guess(d, g) }
    val find = remember(d, g, cs) { Gear.findRows(d, cs.map { it.key }.toSet()) }
    // 옛 .mrrow — b.mrv · .minib
    if (last.isNotEmpty()) MrRow("") {
        Text(I18n.tsub("방금 {n}건을 연결했습니다.", mapOf("n" to last.size)), Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))
        // 옛 gearTieUndo — .minib
        MiniBtn(t("되돌리기")) {
            last.forEach { c -> Gear.recOf(d, c.kind, c.id)?.takeIf { Gear.gid(it) == gid }?.let { r -> Store.put(Gear.collOf(c.kind), JsonObject(r + ("gearId" to JsonPrimitive("")))) } }
            last = emptyList()
        }
    }
    // 옛 label.mrrow.gtierow — checkbox · .mrlbl 종류 · b.mrv 제목 · .st 곁말
    val tlk = lookOf(Store.theme.collectAsState().value)
    @Composable fun TieRow(c: Gear.Tie) {
        Box(Modifier.padding(vertical = 4.5.dp).clickable { picked[c.key] = !(picked[c.key] ?: false) }) { MrRow("") {
            Checkbox(picked[c.key] ?: false, { picked[c.key] = it }, colors = CheckboxDefaults.colors(checkedColor = OldColor.of(0x5FB894, tlk)))
            Text(t(Gear.TIE_LBL[c.kind] ?: ""), Modifier.width(58.dp), fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.26.sp, color = OldColor.of(0x8398AC, tlk))
            Text(c.title.ifEmpty { t("(제목 없음)") }, Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, tlk))
            Text(c.side, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0x8AA0B4, tlk), maxLines = 1)
        } }
    }
    if (cs.isNotEmpty()) {
        Head("이 장비와 관련된 기록", cs.size)
        Text(t("선택한 것만 연결합니다. 연결한 뒤에도 되돌릴 수 있습니다."), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 왼쪽
        // ★ 「모두 선택」 은 후보 칸만 건드린다 (찾기 칸은 하나씩 고르는 자리)
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            MiniBtn(t("모두 선택")) { cs.forEach { picked[it.key] = true } }   // 옛 .minib
            MiniBtn(t("선택 해제")) { cs.forEach { picked[it.key] = false } }
        }
        cs.forEach { TieRow(it) }
    }
    if (find.isNotEmpty()) {
        Head("다른 기록에서 찾아 연결", null, if (findOpen) "▾" else "▸") { findOpen = !findOpen }
        if (findOpen) {
            val qn = Gear.norm(q)
            // 부품은 삼백 개가 넘어 처음엔 접어 둔다 — 글자를 치면 나온다
            val shown = find.filter { if (qn.isEmpty()) it.kind != "part" else Gear.norm(it.title).contains(qn) }
            // ★ 안 보이게 된 줄은 고른 것도 푼다 — 보이는 것만 매달린다
            LaunchedEffect(qn) { val vis = shown.map { it.key }.toSet(); find.forEach { if (it.key !in vis) picked.remove(it.key) } }
            // 옛 .mrrow — 칸(테두리 없음) · .st 개수
            MrRow("") {
                MrInput(q, { q = it }, Modifier.weight(1f), edit = true, ph = t("제목으로 검색 (부품은 검색어를 입력해야 표시됩니다)"))
                Text(shown.size.toString(), fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0x8AA0B4, tlk))
            }
            shown.forEach { TieRow(it) }
        }
    }
    if (cs.isNotEmpty() || find.isNotEmpty()) OkButton({
        val keys = picked.filterValues { it }.keys
        if (keys.isEmpty()) { Say.tell(t("연결할 항목을 선택해 주세요.")); return@OkButton }
        val done = (cs + find).filter { it.key in keys }.filter { c ->
            val r = Gear.recOf(d, c.kind, c.id)
            if (r != null && Gear.gid(r).isEmpty()) { Store.put(Gear.collOf(c.kind), JsonObject(r + ("gearId" to JsonPrimitive(gid)))); true } else false
        }
        last = done; picked.clear()
        Say.tell(I18n.tsub("{n}건을 이 장비에 연결했습니다.", mapOf("n" to done.size)), kind = "good")
    }, Modifier.fillMaxWidth()) { Text(t("선택 항목 연결")) }
}

// 옛 앱 gearHistBlock — 설치 기간 · 교체 이력 · 정기점검 이력(접어 둔다)
@Composable
private fun GearHist(g: JsonObject, op: Opener) {
    val d by Gear.db.collectAsState()
    var open by remember { mutableStateOf(false) }
    val past = Gear.past(d, g)
    val (a, b) = Gear.span(d, g)
    if (Gear.isRetired(g)) Text(I18n.tsub("{a} ~ {b}에 설치돼 있던 장비입니다.", mapOf("a" to a.ifEmpty { "?" }, "b" to b.ifEmpty { "?" })) + "\n" +
        t("현재 설치된 장비는 「교체 이력」 위쪽에 있습니다."), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 왼쪽
    if (past.isNotEmpty()) {
        Head("교체 이력", past.size)
        past.forEach { x -> val (a2, b2) = Gear.span(d, x); GBtn(Gear.label(x), a2.ifEmpty { "?" } + " ~ " + b2.ifEmpty { "?" }, "none") { op.open(Kinds.gear, x) } }
    }
    val lines = mutableListOf<Pair<String, String>>()
    Gear.gearMaint(d, g.s("id") ?: "").forEach { m -> Gear.hist(d, g, m).forEach { lines.add(it to (m.s("name") ?: "")) } }
    // 교체된 장비는 점검이 새것으로 옮겨 갔다 — 새것 쪽에서 이 장비 몫을 가져온다
    if (Gear.isRetired(g) && !g.s("newId").isNullOrEmpty()) {
        var cur = Gear.gearOf(d, g.s("newId")); var n = 0
        while (cur != null && n++ < 30) {
            Gear.gearMaint(d, cur.s("id") ?: "").forEach { m -> Gear.hist(d, g, m).forEach { lines.add(it to (m.s("name") ?: "")) } }
            cur = Gear.gearOf(d, cur.s("newId"))
        }
    }
    lines.sortByDescending { it.first }
    if (lines.isNotEmpty()) {
        Head("정기점검 이력", lines.size, if (open) "▾" else "▸") { open = !open }
        // 옛 .mrrow — .mrlbl 날짜 · b.mrv 항목 이름
        if (open) lines.forEach { (dt, nm) -> MrRow(dt) { Text(nm, Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value))) } }
    }
}

// 옛 ACT_LIST · actOv — 기록 창 머리줄 [⋯] 이 열고 닫는다
object ActSheet { val open = kotlinx.coroutines.flow.MutableStateFlow(false); var del: (() -> Unit)? = null }

// ── 장비 창의 할 일 (옛 앱 mrActs: + 정비수첩 · + 정기점검 · + 고장 · + 제품 리뷰 · 교체)
@Composable
fun GearActs(o: JsonObject, edit: Boolean, set: (JsonObject) -> Unit) {
    if (!edit) return
    val d by Gear.db.collectAsState()
    val scope = rememberCoroutineScope()
    val op = remember { Opener() }
    var asking by remember { mutableStateOf(false) }
    val id = o.s("id") ?: ""
    // 옛 actOpen — 머리줄 [⋯] 을 누르면 단추 목록이 올라온다(제목 없음, 맨 끝 [닫기]). 삭제는 .warn
    val open by ActSheet.open.collectAsState()
    fun go(f: () -> Unit): () -> Unit = { ActSheet.open.value = false; f() }
    // 옛 .actbox — 공통 ActBox (아래에서 올라오는 칸 · 삭제는 .warn · 맨 끝 [닫기])
    if (open) ActBox(listOfNotNull(
            HeadAct("+ 정비수첩") { op.open(Kinds.mlog, Gear.mlogNew(mapOf("gearId" to id, "title" to "")), new = true) },
            HeadAct("+ 정기점검") { op.open(Kinds.maint, JsonObject(Kinds.maint.fresh() + mapOf("grp" to JsonPrimitive(Gear.sysOf(o)), "gearId" to JsonPrimitive(id))), new = true) },
            HeadAct("+ 고장") { asking = true },
            HeadAct("+ 제품 리뷰") { op.open(Kinds.review, JsonObject(Kinds.review.fresh() + mapOf("gearId" to JsonPrimitive(id), "maker" to JsonPrimitive(o.s("maker") ?: ""),
                "model" to JsonPrimitive(o.s("model") ?: ""), "kind" to JsonPrimitive(o.s("kind") ?: ""), "sys" to JsonPrimitive(o.s("sys") ?: ""))), new = true) },
            // 옛 앱 gearReplace — 지난 장비는 지우지 않고 「교체 이력」 에 남긴다. 점검 · 부품 · 계통 · 종류 · 도면 핀은 새것으로 옮긴다
            if (Gear.isRetired(o)) null else HeadAct("교체") { scope.launch {
                val mts = Gear.gearMaint(d, id); val pts = Gear.gearParts(d, id); val rps = Gear.gearRepair(d, id)
                if (!Say.ask(I18n.tsub("\"{name}\" 을(를) 새것으로 교체합니다.", mapOf("name" to Gear.label(o))) + "\n\n" +
                        t("기존 장비는 삭제되지 않고 「교체 이력」에 남습니다.") + "\n\n" +
                        I18n.tsub("새 장비로 옮겨지는 항목: 정기점검 {a}건 · 부품 {b}개 · 계통 · 종류 · 도면 핀", mapOf("a" to mts.size, "b" to pts.size)) + "\n" +
                        I18n.tsub("기존 장비에 남는 항목: 수리 {n}건 · 제조사 · 모델 · 일련번호 · 사진", mapOf("n" to rps.size)), ok = t("교체"))) return@launch
                val day = today()
                val pin = o["pin"] as? JsonObject
                val g = JsonObject(Gear.gearNew() + mapOf("sys" to JsonPrimitive(o.s("sys") ?: ""), "kind" to JsonPrimitive(o.s("kind") ?: ""),
                    "pin" to (pin?.let { p -> buildJsonObject { p["map"]?.let { put("map", it) }; p["x"]?.let { put("x", it) }; p["y"]?.let { put("y", it) } } } ?: JsonNull),
                    "since" to JsonPrimitive(day), "oldId" to JsonPrimitive(id)))
                val old = JsonObject(o + mapOf("retired" to JsonPrimitive(day), "newId" to JsonPrimitive(g.s("id") ?: "")))
                Store.put("maint", g); Store.put("maint", old); set(old)
                mts.forEach { m -> Store.put("maint", JsonObject(m + ("gearId" to JsonPrimitive(g.s("id") ?: "")))) }
                pts.forEach { x -> Store.put("items", JsonObject(x + ("gearId" to JsonPrimitive(g.s("id") ?: "")))) }
                op.open(Kinds.gear, g)
            } },
            ActSheet.del?.let { d -> HeadAct("삭제", true, d) }
    )) { ActSheet.open.value = false }
    if (asking) RepairAsk(o) { asking = false }
    OpenerHost(op)
}
