package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import androidx.compose.ui.focus.onFocusChanged
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 기록 목록·기록 창 — 옛 앱 openMR(정비수첩·수리·연료·엔진 가동·장비·정기점검·리뷰·항해·연락처·문서·일정)을 한 틀로.
//   칸 이름·차례·고를 것은 옛 앱 창에서 그대로 옮겼다(Kinds.kt). 저장하면 고친 때(_m)가 찍히고 뒤에서 올라간다.
//   지우면 옛 앱처럼 휴지통(mrtrash: '<kind>_<id>')으로 간다.
enum class FT { Text, Multi, Date, Time, Num, Check, Select, Stars, YesNo, Dur, Grp }   // Grp — 옛 grpPick (정기점검 · 수리의 계통)

data class F(val key: String, val label: String, val type: FT = FT.Text, val opts: List<Pair<String, String>> = emptyList(),
             val ph: String = "", val unit: String = "", val hint: String = "", val int: Boolean = false,
             val help: String = "",  // 옛 helpBtn(key) — 칸 이름 옆 「?」
             val cells: Int = 0)     // 옛 TITLE_CELLS · wClip — 칸(한글 2 · 로마자 1)으로 재서 넘으면 자르고 「n/60」 을 보인다

// ★ 옛 wCells · wClip — 글자 수로 자르면 언어마다 폭이 딴판이 된다. 그래서 '칸' 으로 센다 — 한글·한자·가나는 2칸, 로마자·숫자·키릴은 1칸.
//   한글 30자 = 영문 60자 = 60칸. 어느 말로 써도 같은 폭이 된다.
fun wCells(str: String): Int {
    var n = 0; var i = 0
    while (i < str.length) {
        val c = str.codePointAt(i)
        n += if (c >= 0x1100 && (c <= 0x115F || (c in 0x2E80..0xA4CF) || (c in 0xAC00..0xD7A3) || (c in 0xF900..0xFAFF) ||
                (c in 0xFE30..0xFE6F) || (c in 0xFF00..0xFF60) || (c in 0xFFE0..0xFFE6) || (c in 0x1F300..0x1FAFF))) 2 else 1
        i += Character.charCount(c)
    }
    return n
}
fun wClip(str: String, max: Int = 60): String {
    var n = 0; val out = StringBuilder(); var i = 0
    while (i < str.length) {
        val c = str.codePointAt(i); val ch = String(Character.toChars(c))
        val w = wCells(ch)
        if (n + w > max) return out.toString()
        n += w; out.append(ch); i += Character.charCount(c)
    }
    return out.toString()
}

data class Kind(
    val kind: String, val coll: String, val title: String,
    val match: (JsonObject) -> Boolean = { true },
    val name: (JsonObject) -> String,
    val sub: (JsonObject) -> String = { "" },
    val fields: List<F>,
    val fresh: () -> JsonObject,
    val order: (List<JsonObject>) -> List<JsonObject> = { it },
    val emptyTitle: String = "", val emptyLines: List<String> = emptyList(), val addLabel: String = "",
    // 칸을 고칠 때 같이 바뀌어야 하는 것 (옛 앱 mrStatus: 완료면 doneDate 를 오늘로)
    val onSet: (JsonObject, String, JsonElement) -> JsonObject = { o, k, v -> JsonObject(o + (k to v)) },
    // 창 아래 단추 (옛 앱 완료 처리·지금 껐습니다 같은 것)
    val acts: (JsonObject) -> List<Pair<String, (JsonObject) -> JsonObject>> = { emptyList() },
    // 기록 모양에 따라 칸이 달라지는 갈래 (옛 앱 openMR 의 엔진 가동 · 잔량 확인)
    val fieldsOf: ((JsonObject) -> List<F>?)? = null,
    // 창 맨 위 틀 (옛 앱 runOnBox — 엔진 가동 중) · 칸 사이 줄 (옛 앱 정기점검의 다음 줄 같은 것)
    val top: (@Composable (JsonObject, (JsonObject) -> Unit) -> Unit)? = null,
    val after: (@Composable (F, JsonObject, Boolean, (JsonObject) -> Unit) -> Unit)? = null,
    // 목록 줄 오른쪽 상태 글자 (옛 앱 .st late · soon · ok · none)
    val badge: ((JsonObject) -> Pair<String, String>?)? = null,
    // 목록 줄 이름 옆 칩들 [글, 종류] (옛 앱 정기점검 담당자 whochip · 알림 꺼짐 · 미룸) — 지금 배를 함께 받는다
    val chip: ((JsonObject, JsonObject?) -> List<Pair<String, String>>)? = null,
    // 단추를 누르기 전에 물을 말 (옛 앱 mrComplete 「"{name}"을(를) 오늘({d}) 완료 처리할까요?」)
    val actAsk: ((JsonObject, String) -> String?)? = null,
    // 창 맨 아래 (옛 앱 정기점검의 이력 · 이 항목의 정비수첩)
    val foot: (@Composable (JsonObject, Boolean, (JsonObject) -> Unit) -> Unit)? = null,
    // 목록 한 줄 오른쪽 끝 (옛 renderContacts — 「전화 걸기」 · 「메일」 · 「사이트」, 눌러도 줄은 안 열린다)
    val rowEnd: (@Composable (JsonObject) -> Unit)? = null,
)

// 빈 화면 글 — 사전 글자 그대로 (<b>…</b> 는 굵게). boldJoin 으로 이은 줄은 앞 글자를 굵게, 뒤 글자를 이어 붙인다 (옛 emptybox)
fun boldJoin(a: String, b: String) = "\u0001" + a + "\u0002" + b
fun emptyLine(s: String): androidx.compose.ui.text.AnnotatedString {
    if (!s.startsWith("\u0001")) return Rich.safe(t(s))
    val a = s.substring(1).substringBefore("\u0002"); val b = s.substringAfter("\u0002")
    return Rich.safe("<b>" + t(a).replace("<", "&lt;") + "</b> " + t(b).replace("<", "&lt;"))
}

fun today(): String = java.time.LocalDate.now().toString()
fun nowHM(): String = java.time.LocalTime.now().let { "%02d:%02d".format(it.hour, it.minute) }

@Composable
fun RecScreen(k: Kind, header: (@Composable () -> Unit)? = null,
              // ★ 항해일지 — 찾기 칸(옛 voyHit) · 「예정된 항해」 · 「지난 항해」 묶음(옛 renderVoyage planBox)
              hit: ((JsonObject) -> Boolean)? = null, plans: ((JsonObject) -> Boolean)? = null, noHit: String = "",
              // ★ 정기점검 계통 묶음 · 수리 완료 묶음 — 줄을 어떻게 늘어놓을지를 밖에서 정한다 (옛 renderMaintList · renderRepairList)
              body: (LazyListScope.(List<JsonObject>, @Composable (JsonObject) -> Unit) -> Unit)? = null) {
    val all by Store.recs(k.coll).collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    val vr by Logic.vrFlow.collectAsState()      // 정기점검 상태가 엔진 가동 기록을 따라 바뀐다
    val gdb by Gear.db.collectAsState()          // 장비·정비수첩 줄이 서로를 찾는다 (옛 앱 gearState · mlogTitle)
    val boatNow by Store.boat.collectAsState(initial = null)
    val sem = LocalSem.current
    var open by remember { mutableStateOf<JsonObject?>(null) }
    var isNew by remember { mutableStateOf(false) }
    val rowsAll = k.order(all.filter(k.match)).filter { hit?.invoke(it) ?: true }
    // 예정은 날짜가 가까운 것이 위로 (옛 voySoonFirst), 지난 항해는 최근 것이 위
    val planRows = if (plans == null) emptyList() else rowsAll.filter(plans).reversed()
    val rows = if (plans == null) rowsAll else rowsAll.filterNot(plans)
    // ★ 옛 앱 정기점검 · 장비 · 수리 — 목록 / 도면 (옛 maintView · gearView2 · repairView · mrToggleView)
    val pinKind = k.kind in setOf("gear", "maint", "repair")
    val views by PinMv.view.collectAsState()
    val onMap = pinKind && (views[k.kind] ?: "list") == "map"
    // 핀을 찍고 나면 그 기록 창을 다시 연다 (옛 mrMapClick → openMR · mrOpenNew)
    val pinOpen by PinMv.open.collectAsState()
    var other by remember { mutableStateOf<JsonObject?>(null) }
    LaunchedEffect(pinOpen, all) {
        val po = pinOpen ?: return@LaunchedEffect
        if (po.type != k.kind) {
            // 정기점검 도면에는 장비가 찍혀 있다 — 장비 핀을 누르면 장비 창이 이 자리에서 열린다 (옛 openMR('gear', id))
            if (pinKind && po.type == "gear") Gear.db.value.maint.firstOrNull { it.s("id") == po.id }?.let { other = it; PinMv.open.value = null }
            return@LaunchedEffect
        }
        if (po.fresh != null) { isNew = true; open = po.fresh; PinMv.open.value = null; return@LaunchedEffect }
        all.firstOrNull { it.s("id") == po.id }?.let { isNew = false; open = it; PinMv.open.value = null }
    }
    // ★ 항해일지 [+] 는 「지금 나간다」 — 만들어 바로 저장하고, 열고, 항적을 켠다 (옛 앱 addVoyage → trkStartSay)
    fun add() {
        val v = k.fresh()
        if (k.kind == "voyage") { kr.baetnil.app.Trk.addVoyage(v); isNew = false; open = v; LegAuto.want.value = v.s("id") }   // 옛 addVoyage — 출발 위치 · 날씨
        else { isNew = true; open = v }
    }
    // 옛 앱 addPlan — 예정 항해. 기본 날짜는 이레 뒤, 시각·위치·날씨는 비워 둔다
    fun addPlan() {
        if (!Perm.ok(boatNow, "voyage")) {
            Say.tell(kr.baetnil.app.I18n.tsub("이 배에서 {what}을(를) 작성할 권한이 없습니다.", mapOf("what" to t(Perm.NAME["voyage"] ?: "voyage"))) + "\n\n" +
                t("작성해도 이 기기에만 저장되고 다른 사람에게는 보이지 않습니다.") + "\n" + t("선주에게 등급을 올려 달라고 요청하세요. 「등급 설정」에서 변경할 수 있습니다."),
                big = true, kind = "bad")
            return
        }
        val day = java.time.LocalDate.now().plusDays(7).toString()
        isNew = true
        open = JsonObject(k.fresh() + mapOf("plan" to JsonPrimitive(true), "date" to JsonPrimitive(day), "timeOut" to JsonPrimitive("")))
    }
    // 옛 addBoatReview — 내 배 리뷰 (제조사 · 모델 · 연식은 배 제원에서)
    fun addBoatReview() {
        val b = boatNow
        isNew = true
        open = JsonObject(k.fresh() + mapOf("typ" to JsonPrimitive("boat"), "maker" to JsonPrimitive(b?.s("maker") ?: ""),
            "model" to JsonPrimitive(b?.s("model") ?: ""), "year" to (b?.get("year") ?: JsonPrimitive("")),
            "kind" to JsonPrimitive(""), "sys" to JsonPrimitive("")))
    }
    // 옛 앱 fabActs — 내 배 하위 탭마다 떠 있는 「+」 (항해일지는 「+ 기록 · + 예정」 둘이라 펼친다)
    FabActs(when {
        locked || k.addLabel.isEmpty() -> emptyList()
        k.kind == "voyage" -> listOf("+ 기록" to { add() }, "+ 예정" to { addPlan() })
        // 옛 repairAdd · gearAddBtn — 도면을 보고 있으면 자리부터 찍게 한다 (pinAddStart)
        onMap -> listOf(k.addLabel to { PinMv.addStart(k.kind) })
        // 옛 앱 gearView === 'review' — 내 배 리뷰(brRows)가 아직 없으면 「+ 내 배 리뷰」 도 (옛 addBoatReview)
        k.kind == "review" && all.none { it.s("typ") == "boat" } -> listOf(k.addLabel to { add() }, "+ 내 배 리뷰" to { addBoatReview() })
        else -> listOf(k.addLabel to { add() })
    })
    // 옛 gearViewBtn · mntBar 도면쪽 — 「도면」/「목록」, 수리 도면이면 「완료된 수리」
    if (pinKind) Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Spacer(Modifier.weight(1f))
        if (onMap && k.kind == "repair") {
            val done by PinMv.showDone.collectAsState()
            OldFilter(done, { PinMv.showDone.value = !done }, { Text(t("완료된 수리")) }, Modifier.padding(end = 8.dp))
        }
        PlainButton({ PinMv.toggleView(k.kind) }) { Text(t(if (onMap) "목록" else "도면")) }
    }
    if (onMap) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 96.dp)) { MrMap(k.kind) }
        open?.let { o -> RecEdit(k, o, isNew, locked) { open = null } }
        other?.let { o -> RecEdit(Kinds.gear, o, false, locked) { other = null } }
        return
    }
    Box(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 12.dp), contentPadding = PaddingValues(bottom = 96.dp)) {
            header?.let { h -> item { h() } }
            if (planRows.isNotEmpty()) {
                item { VoySec("예정된 항해") }
                items(planRows, key = { "p" + (it.s("id") ?: "") }) { o -> RecRow(k, o, boatNow, vr, gdb) { isNew = false; open = o } }
                item { VoySec("지난 항해") }
            }
            if (rows.isEmpty() && noHit.isNotEmpty()) item {
                Text(t(noHit), Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 26.dp, bottom = 12.dp), fontSize = 12.5.sp, lineHeight = 21.sp,
                    textAlign = TextAlign.Center, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone
            }
            // 옛 .mrnone — 머리글이 없는 빈 화면(항해일지 · 연락처 · 문서)은 가운데 안내 한 줄뿐, 단추는 오른쪽 아래 + 하나
            else if (rows.isEmpty() && k.emptyTitle.isEmpty()) item {
                // 옛 마지막 .mrnone{#7C93A8; 12.5px; 가운데; margin-top 26; line-height 1.7}
                val lk = lookOf(Store.theme.collectAsState().value)
                Column(Modifier.fillMaxWidth().padding(top = 26.dp, bottom = 12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    k.emptyLines.forEach { Text(emptyLine(it), textAlign = TextAlign.Center, color = OldColor.of(0x7C93A8, lk), fontSize = 12.5.sp, lineHeight = 21.25.sp) }
                }
            }
            else if (rows.isEmpty()) item {
                // 옛 마지막 .emptybox — 바탕 rgba(255,255,255,.05) · 점선 1px rgba(255,255,255,.14) · 모서리 12 · 안쪽 22×16 · line-height 1.85
                //   > b 15px var(--th) 아래 10 · > div 12.5px var(--tx) · .emptysub(끝 줄) 11.5px var(--tm) 위 8 · .mrbtn 위 14
                val lk = lookOf(Store.theme.collectAsState().value)
                val dash = OldColor.of(0xFFFFFF, 0.14, lk)
                Column(Modifier.fillMaxWidth().padding(vertical = 6.dp).background(OldColor.of(0xFFFFFF, 0.05, lk), RoundedCornerShape(12.dp))
                    .drawBehind { drawRoundRect(dash, cornerRadius = androidx.compose.ui.geometry.CornerRadius(12.dp.toPx()),
                        style = androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx(), pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx())))) }
                    .padding(horizontal = 16.dp, vertical = 22.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        if (k.emptyTitle.isNotEmpty()) Text(t(k.emptyTitle), Modifier.padding(bottom = 10.dp), fontSize = 15.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xF1F7FC, lk))
                        val last = if (k.emptyTitle.isNotEmpty() && k.emptyLines.size >= 2) k.emptyLines.size - 1 else -1
                        k.emptyLines.forEachIndexed { i, s -> if (i == last) Text(emptyLine(s), Modifier.padding(top = 8.dp), textAlign = TextAlign.Center,
                                fontSize = 11.5.sp, lineHeight = 21.3.sp, color = OldColor.of(0x8AA0B4, lk))
                            else Text(emptyLine(s), textAlign = TextAlign.Center, fontSize = 12.5.sp, lineHeight = 23.1.sp, color = OldColor.of(0xD6E2EC, lk)) }
                        Spacer(Modifier.height(6.dp))
                        // 옛 빈 화면 단추 — 보기 전용이면 감춘다 (옛 body.locked [onclick*="needEdit("]). 리뷰는 「+ 내 배 리뷰」 도 (옛 renderReviews)
                        // 옛 renderContacts — 연락처 · 문서는 빈 줄 안내만 (단추는 오른쪽 아래 + 하나)
                        if (!locked && k.addLabel.isNotEmpty() && k.kind != "contact" && k.kind != "vdoc") {
                            Text(t(k.addLabel), Modifier.padding(top = 8.dp).oldTab(false, lk) { add() }, fontSize = 13.sp, color = OldColor.of(0xD6E2EC, lk))
                            if (k.kind == "review") Text(t("+ 내 배 리뷰"), Modifier.padding(top = 8.dp).oldTab(false, lk) { addBoatReview() }, fontSize = 13.sp, color = OldColor.of(0xD6E2EC, lk))
                        }
                    }
                }
            }
            if (body != null) body(rows) { o -> RecRow(k, o, boatNow, vr, gdb) { isNew = false; open = o } }
            else items(rows, key = { it.s("id") ?: "" }) { o -> RecRow(k, o, boatNow, vr, gdb) { isNew = false; open = o } }
        }
    }
    open?.let { o -> RecEdit(k, o, isNew, locked) { open = null } }
}

// 목록 한 줄 (이름 · 칩 · 상태 글자 · 아래 줄)
//   옛 마지막 규칙 — .mr{padding:17px 2px; border-bottom:1px solid rgba(255,255,255,.055)} · 급한 줄은 왼쪽 가는 띠(.mr.late/.soon::before 2.5px)
//   .cn{16.5px; weight 450; var(--th); -.02em} · .mrm{12px; #8098AD; margin-top 7px; line-height 1.55}
//   .st{12.5px; 500} · .st.late{var(--red); 600} · .st.soon{var(--yel)} · .st.ok/.none{var(--td)}
@Composable
private fun RecRow(k: Kind, o: JsonObject, boatNow: JsonObject?, vr: Any?, gdb: Any?, onOpen: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val red = OldColor.of(0xE4756A, look); val yel = OldColor.of(0xD9AE63, look); val td = OldColor.of(0x6B8298, look)
    val bad = remember(o, vr, gdb) { k.badge?.invoke(o) }
    val bar = when (bad?.second) { "late" -> red; "soon" -> yel; else -> null }
    Row(Modifier.fillMaxWidth().clickable(onClick = onOpen).drawBehind {
            if (bar != null) drawRoundRect(bar, topLeft = androidx.compose.ui.geometry.Offset(-8.dp.toPx(), 14.dp.toPx()),
                size = androidx.compose.ui.geometry.Size(2.5.dp.toPx(), size.height - 28.dp.toPx()),
                cornerRadius = androidx.compose.ui.geometry.CornerRadius(2.dp.toPx()))
        }, verticalAlignment = Alignment.CenterVertically) {
    Column(Modifier.weight(1f).padding(horizontal = 2.dp, vertical = 17.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            val chips = k.chip?.invoke(o, boatNow).orEmpty()
            // 「pre」 칩은 이름 앞 (옛 renderVoyage 의 「예정」)
            chips.filter { it.second == "pre" }.forEach { (c, _) -> OChip(c); Spacer(Modifier.width(6.dp)) }
            Text(k.name(o).ifBlank { t("(이름 없음)") }, Modifier.weight(1f, fill = false), fontSize = 16.5.sp, fontWeight = FontWeight(450),
                color = OldColor.of(0xF1F7FC, look), letterSpacing = (-0.02).em)
            // 옛 앱 정기점검 목록 — 이름 옆 「초안」 (seedb)
            if (k.kind == "maint" && o.b("seed")) { Spacer(Modifier.width(6.dp)); SeedBadge() }
            chips.filter { it.second != "pre" }.forEach { (c, ck) ->
                Spacer(Modifier.width(6.dp))
                OChip(c, ck)
            }
            Spacer(Modifier.weight(1f))
            bad?.let { (txt, kk) ->
                Text(txt, fontSize = 12.5.sp, fontWeight = if (kk == "late") FontWeight.SemiBold else FontWeight.Medium, maxLines = 1,
                    color = when (kk) { "late" -> red; "soon" -> yel; else -> td })
            }
        }
        k.sub(o).takeIf { it.isNotBlank() }?.let { Text(it, Modifier.padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(0x8098AD, look),
            letterSpacing = (-0.005).em, lineHeight = 18.6.sp) }
    }
    k.rowEnd?.invoke(o)
    }
    HorizontalDivider(color = OldColor.of(0xFFFFFF, 0.055, look))
}

@Composable
fun RecEdit(k: Kind, start: JsonObject, isNew: Boolean, locked: Boolean, onClose: () -> Unit) {
    var o by remember(start) { mutableStateOf(start) }
    val actScope = rememberCoroutineScope()
    // 옛 앱 mrField — 칸을 하나라도 고치면 초안 표시(seed)가 사라진다 (it[k]=v; it.seed=false)
    fun set(key: String, v: JsonElement) { o = k.onSet(o, key, v).let { if (it.b("seed")) JsonObject(it + ("seed" to JsonPrimitive(false))) else it } }
    val voy = k.kind == "voyage"
    // ★★★ 5.36 옛 mrNeedTitle · mrTitleErr — 이름(내용) 없는 기록은 저장하지 않는다. 칸 바로 아래에 알린다.
    //   옛 rvSetPrice — 산 값은 숫자만 받는다 (「50만원쯤」 을 그대로 담으면 값을 견주는 자리에서 못 쓴다)
    var errs by remember { mutableStateOf(mapOf<String, String>()) }
    fun needErr(x: JsonObject): Pair<String, String>? {
        if (k.kind == "repair" && (x.s("title") ?: "").isBlank()) return "title" to t("내용을 입력해 주세요")
        if (k.kind == "maint" && (x.s("name") ?: "").isBlank()) return "name" to t("점검 항목을 입력해 주세요")
        if (k.kind == "sched" && (x.s("title") ?: "").isBlank()) return "title" to t("제목을 입력해 주세요")
        // 옛 NUM_FIELD — 숫자여야 하는 칸과 그 성한 범위 (엔진 가동 -5시간, 주유 999999L 가 그대로 들어갔다)
        for ((key, spec) in NUM_FIELD) {
            val raw = (x[key] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content?.trim() ?: continue
            if (raw.isEmpty() || (k.fieldsOf?.invoke(x) ?: k.fields).none { it.key == key }) continue
            val n = raw.toDoubleOrNull()
            val nm = t(spec.second) + " — "
            if (n == null || !n.isFinite()) return key to nm + t("숫자를 입력해 주세요.")
            if (n < 0) return key to nm + t("0보다 작은 값은 입력할 수 없습니다.")
            if (n > spec.first) return key to nm + kr.baetnil.app.I18n.tsub("{n}까지 입력할 수 있습니다.", mapOf("n" to spec.first.toLong()))
        }
        if (k.coll == "reviews") {
            val raw = (x.s("price") ?: "").trim()
            if (raw.isNotEmpty() && Pub.rvPrice(JsonPrimitive(raw)) == null)
                return "price" to (t("구입 가격") + " — " + t("숫자만 입력해 주세요.") + "\n" + t("예: 120000"))
        }
        return null
    }
    fun priceFix(x: JsonObject): JsonObject {
        if (k.coll != "reviews") return x
        val raw = (x.s("price") ?: "").trim()
        val n = if (raw.isEmpty()) null else Pub.rvPrice(JsonPrimitive(raw))
        val s = if (n == null) "" else if (n % 1.0 == 0.0) n.toLong().toString() else n.toString()
        return if ((x.s("price") ?: "") == s) x else JsonObject(x + ("price" to JsonPrimitive(s)))
    }
    val boatE by Store.boat.collectAsState(initial = null)
    // ★ 항해일지 — 항적 칸(점 · 받은 수 · 화면 꺼짐 기록)은 기록 장치가 뒤에서 고친다. 창이 들고 있는 사본에 그것만 다시 읽어 온다
    //   (옛 앱은 창이 항해 그 자체를 보고 다시 그렸다 — renderVoyage · openMR)
    val tick by kr.baetnil.app.Trk.tick.collectAsState()
    if (voy) LaunchedEffect(tick) {
        val b = Store.cur.value ?: return@LaunchedEffect
        val id = o.s("id") ?: return@LaunchedEffect
        Store.getRec(b, k.coll, id)?.let { db ->
            val m = o.toMutableMap(); listOf("trk", "trkSvc", "trkBg", "trkStat", "trkRule").forEach { key -> db[key]?.let { m[key] = it } }
            o = JsonObject(m)
        }
    }
    // ★ 사진 — 옛 앱 mrPickPhoto · vphFilePick: 고르면 바로 줄여서 창고로 보내고 주소를 붙인다(기다리지 않는다).
    //   옛 앱 창은 고치는 그대로 저장됐다. 여기는 [저장]/[취소] 가 있으니 —
    //   창이 열려 있으면 창에, 저장하고 닫은 뒤에 올라온 것은 기록에 바로, 취소했으면 창고에서도 치운다.
    //   ✕ 로 뺀 사진은 저장할 때 창고에서 치운다 (옛 mrDelPhoto · vphDel 의 dropPhotos). 취소하면 그대로 둔다.
    val hasPhotos = k.kind in setOf("maint", "gear", "mlog", "review", "repair", "vdoc")
    val live = remember { booleanArrayOf(true, false) }      // [0] 창이 열려 있다 · [1] 저장하고 닫았다
    val startUrls = remember(start) { Photos.urlsOf(start) }
    // ★ 출항 예정 알림 — 알림 칸은 고르는 그 자리에서 서버로 나간다(옛 planNotiSync). 창에서 바꾼 날짜 · 시각은 [저장] 해야 들어가니
    //   저장하면 저장한 것으로 다시 맞추고, 취소하면 기록에 있는 것으로 되돌린다 (없는 기록이면 지운다). 남의 폰이 엉뚱한 때 울리지 않게.
    fun planSave(x: JsonObject) { if (voy && PlanNoti.get(x).who.isNotEmpty()) Photos.scope.launch { PlanNoti.sync(Store.boatDoc(Store.cur.value ?: ""), x) } }
    fun planBack() {
        if (!voy || PlanNoti.get(o).who.isEmpty()) return
        val bid = Store.cur.value ?: return; val vid = o.s("id") ?: return
        Photos.scope.launch { val db = Store.getRec(bid, k.coll, vid); if (db == null) PlanNoti.drop(PlanNoti.id(bid, vid)) else PlanNoti.sync(Store.boatDoc(bid), db) }
    }
    fun cancel() { live[0] = false; Photos.drop(Photos.urlsOf(o) - startUrls.toSet()); planBack(); onClose() }
    // 옛 mrLeaveOk (5.36) — 바뀐 것이 있으면 묻는다 (「수정한 내용을 저장하지 않고 나갈까요?」 · 계속 수정 / 나가기)
    fun askLeave() { actScope.launch { if (o != start && !Say.ask(t("수정한 내용을 저장하지 않고 나갈까요?"), t("나가기"), t("계속 수정"), warn = true)) return@launch; cancel() } }
    BackHandler { askLeave() } // 옛 앱처럼 뒤로 가기 = 취소
    fun addPhotos(slot: String, files: List<ByteArray>) {
        if (voy && Photos.slotGet(o, slot).size + files.size > Photos.VPH_MAX) {
            Say.tell(kr.baetnil.app.I18n.tsub("사진은 한 곳에 최대 {n}장까지 추가할 수 있습니다.", mapOf("n" to Photos.VPH_MAX))); return
        }
        val b = Store.cur.value ?: return; val id = o.s("id") ?: return
        resizeEach(files) { url ->
            Photos.scope.launch {
                val u = Photos.store(listOf(url)).photos.firstOrNull() ?: url
                kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Main) {
                    when {
                        live[0] -> { o = Photos.slotSet(o, slot, Photos.slotGet(o, slot) + u) }
                        live[1] -> Photos.scope.launch {
                            Store.getRec(b, k.coll, id)?.let { db -> Store.putRec(b, k.coll, Photos.slotSet(db, slot, Photos.slotGet(db, slot) + u), push = true) } }
                        else -> Photos.drop(listOf(u))
                    }
                    Unit
                }
            }
        }
    }
    // ★ 옛 pinBtns — 정기점검 · 장비 · 수리 창의 「도면」 줄. 핀을 찍으러 갈 때는 고친 것을 저장하고 창을 닫는다
    //   (옛 앱 창은 고치는 그대로 저장됐다. 여기는 [저장] 이 있으니 그 일을 대신 한다)
    val pinHere = k.kind in setOf("maint", "gear", "repair")
    fun leave() {
        live[0] = false; live[1] = true; Photos.drop(startUrls - Photos.urlsOf(o).toSet())
        Store.put(k.coll, o); onClose()
    }
    fun delPhoto(slot: String, i: Int) { val l = Photos.slotGet(o, slot); if (i in l.indices) o = Photos.slotSet(o, slot, l.filterIndexed { j, _ -> j != i }) }
    Dialog({ askLeave() }, DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = panelBg()) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                // 옛 openMR .mrtop.nvbar — [취소](.tab.nvL) · 제목 · [삭제](.tab.acthead.warn) · [저장](.tab.on.nvsave 800)
                Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    PlainButton({ askLeave() }) { Text(t("취소")) }
                    Text(t(k.title), fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f), textAlign = TextAlign.Center)
                    val delGo: () -> Unit = { actScope.launch {
                        // 옛 mrDelete — 묻고 휴지통으로 옮긴 뒤 「되돌리기」 를 단다
                        val nm = k.name(start).ifBlank { start.s("name") ?: start.s("title") ?: "" }.ifBlank { t("항목") }
                        if (!Say.ask(kr.baetnil.app.I18n.tsub("\"{name}\"을(를) 휴지통으로 옮길까요?\n\n휴지통에서 되돌릴 수 있습니다.", mapOf("name" to nm)), ok = t("휴지통으로"))) return@launch
                        live[0] = false; Photos.drop(Photos.urlsOf(o) - startUrls.toSet())
                        // ★★★ 4.139 — 기록 중인 항해를 지우면 먼저 멈춘다. 그래야 여태 모은 점이 휴지통 사본에도 들어간다 (옛 trkStopFor)
                        if (voy) kr.baetnil.app.Trk.beforeDelete(start.s("id") ?: "") { Store.deleteRec(k.coll, k.kind, start) }
                        else Store.deleteRec(k.coll, k.kind, start); onClose()
                        val te = buildJsonObject { put("id", k.kind + "_" + (start.s("id") ?: "")); put("kind", k.kind); put("data", start) }
                        Say.snack(t("휴지통으로 옮겼습니다"), "good", t("되돌리기")) { Store.mrRestore(te) }
                    } }
                    // 옛 actHead — 할 일이 하나(삭제)뿐이면 그 단추, 여럿(장비: + 정비수첩 · + 정기점검 · + 고장 · + 제품 리뷰 · 교체 · 삭제)이면 [⋯]
                    if (k.kind == "gear" && !locked) PlainButton({ ActSheet.del = if (isNew) null else delGo; ActSheet.open.value = true }) { Text("⋯") }
                    // .tab.acthead.warn — 옛 CSS 에 .tab.warn 규칙이 없어 보통 .tab 과 같은 색이다 (빨강은 [⋯] 칸 안의 .actlist button.warn 만)
                    else if (!isNew && !locked) OldFilter(false, delGo, { Text(t("삭제")) })
                    if (!locked) OkButton({
                        needErr(o)?.let { (key, msg) -> errs = mapOf(key to msg); RecFocus.want.value = key; return@OkButton }
                        o = priceFix(o)
                        live[0] = false; live[1] = true; Photos.drop(startUrls - Photos.urlsOf(o).toSet())
                        if (voy) { kr.baetnil.app.Trk.saveVoyage(o); planSave(o) } else Store.put(k.coll, o); onClose() }) { Text(t("저장"), fontWeight = FontWeight.ExtraBold) }
                }
                // 옛 #mrPanel.full{padding:14px 20px} · .mrrow{margin:9px 0}
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(9.dp)) {
                    k.top?.invoke(o) { x -> o = x }
                    val fields = k.fieldsOf?.invoke(o) ?: k.fields
                    fields.forEach { f ->
                        // 옛 앱 항해일지 — 위치 공개 바로 밑, 동승자 위에 항적 기록 줄 (trkBox)
                        if (voy && f.key == "crew") { TrkBox(o); TrkPubBox(o) { x -> o = x }; RideBox(o, !locked) { x -> o = x }; CrewPickRow(o, !locked) { x -> o = x } }
                        // 옛 앱 — 낚시배일 때만 출발 칸 위에 물때와 조과가 붙는다 (tideRow · catchBox). 요트 · 보트 항해일지는 그대로다
                        if (voy && !Ride.isPlan(o) && f.key == "from" && Fish.isFishing(boatE)) { TideRow(o, !locked); CatchBox(o, !locked) }
                        // 옛 앱 — 출발 칸과 도착 칸 사이에 중간 기록 (출발 → 중간 기록 → 도착 순서로 읽힌다)
                        if (voy && !Ride.isPlan(o) && f.key == "to") LogsBox(o, !locked) { x -> o = x }
                        // ★ 옛 앱 4.99 — 항해 전체를 말하는 숫자들도 제 묶음 「이 항해」 (출발·도착 칸 바로 밑에 이름표 없이 붙으면 「도착의 거리」 로 읽힌다)
                        // 옛 <div class="secl">이 항해</div> — .secl(11.5 · 800 · .1em · #A8BCCC · margin 16 18 0)
                        if (voy && !Ride.isPlan(o) && f.key == "nm") Box(Modifier.padding(start = 18.dp, bottom = 4.dp)) { Secl(t("이 항해")) }
                        // 옛 mCycleRow — 정기점검 「주기」 는 한 줄(주기 숫자 · 일/주/개월 · 엔진 n 시간) — 단위 · 엔진 칸은 그 줄 안에
                        if (k.kind == "maint" && (f.key == "unit" || f.key == "hrs" || f.key == "lastDate")) Unit   // 마지막 칸은 MaintLast 가 그린다
                        // 옛 legRow — 출발 · 도착의 지명 · 시각 칸은 그 칸(.legc) 안에 (LegBox 가 그린다)
                        else if (voy && !Ride.isPlan(o) && f.key in listOf("from", "timeOut", "to", "timeIn")) Unit
                        else if (k.kind == "maint" && f.key == "soonDays") SoonRow(o, !locked) { v -> set("soonDays", v) }
                        else if (k.kind == "maint" && f.key == "months") CycleRow(o, !locked, errs["months"] ?: errs["hrs"]) { key, v -> errs = errs - "months" - "hrs"; set(key, v) }
                        else {
                            // 옛 fillSailHours · fillEngineHours — durRow 끝의 .minib.blu 계산 단추 (그 칸 줄 안)
                            val eng = f.key == "engineH"
                            val calc: () -> Unit = calc@{
                                val h = if (eng) Leg.engineHours(o) else Leg.sailHours(o)
                                if (h == null) { Say.tell(t("출발 시각과 도착 시각을 먼저 입력해 주세요")); return@calc }
                                if (!eng) { set("hours", JsonPrimitive(h)); return@calc }
                                val n = Leg.logs(o).count { Leg.SAIL_ENGINE.containsKey(it.s("kind")) || it.s("kind") == "엔진ON" || it.s("kind") == "엔진OFF" }
                                if (n > 0) set("engineH", JsonPrimitive(h))
                                else actScope.launch {
                                    if (Say.ask(t("중간 기록에 엔진을 끄고 켠 기록이 없습니다.\n\n") +
                                            kr.baetnil.app.I18n.tsub("항해 내내 엔진을 켠 것으로 간주하고 {h}시간으로 입력할까요?", mapOf("h" to Leg.numS(h))) + "\n" +
                                            t("세일링을 하셨다면 중간 기록에 \"세일 올림\"을 먼저 추가해 주세요."), ok = t("추가"))) set("engineH", JsonPrimitive(h))
                                }
                            }
                            val trail: (@Composable () -> Unit)? = if (voy && !locked && !Ride.isPlan(o) && (f.key == "hours" || f.key == "engineH")) {
                                { MiniBtn(t(if (eng) "중간 기록으로 계산" else "출발·도착 시각으로 계산"), blu = true) { calc() } }
                            } else if (k.kind == "vdoc" && f.key == "expiry" && Logic.vdocDue(o) != null) { { VdocDue(o) } } else null
                            Field(f, o, !locked, seed = k.kind == "maint", err = errs[f.key], trail = trail) { v -> if (errs.containsKey(f.key)) errs = errs - f.key; set(f.key, v) }
                        }
                        if (voy && !Ride.isPlan(o) && f.key == "nm") VoyNmNote(o, !locked) { v -> set("nm", JsonPrimitive(v)) }
                        if (voy && !Ride.isPlan(o) && f.key == "engineH") VoyEngNote(o, !locked) { v -> set("engineH", JsonPrimitive(v)) }
                        // 옛 앱 — 동승 칸 바로 밑에 출항 예정 알림 (planNotiBox, 예정 항해에서만)
                        if (voy && f.key == "crew") PlanNotiBox(o) { x -> o = x }
                        // 옛 앱 항해일지 — 출발 · 도착 칸에 그 자리 사진 (phOut · phIn)
                        if (voy && !Ride.isPlan(o) && (f.key == "timeOut" || f.key == "timeIn")) {
                            val slot = if (f.key == "timeOut") "out" else "in"
                            // 옛 legRow — 지금 출발 / 도착 · 다시 시작 · 도착 날짜 · 날씨 · 좌표 (LegUi.kt)
                            // 옛 .legc 한 칸 — ● 출발/도착 · 단추 · [지명][시각] · 날짜 · 게이지 · 날씨 · 좌표 · 그 자리 사진
                            LegBox(o, slot, !locked, tail = { VoyPhotoBox(Photos.slotGet(o, slot), !locked, { addPhotos(slot, it) }, { delPhoto(slot, it) }) }) { x -> o = x }
                        }
                        // 옛 앱 항해일지 — 엔진 시간 바로 밑에 항적 지도 (점이 하나도 없어도 지도는 늘 있다)
                        //   기록 중이면 아직 저장 안 된 점까지 그린다 (옛 trkRaw)
                        if (voy && f.key == "engineH") {
                            // 옛 logAddAt — 항적 선을 짚으면 그 자리 · 그 시각으로 중간 기록 하나 (종류: 낚시배는 포인트, 아니면 세일), 날씨도 받아 둔다
                            VoyageMap(remember(o, tick) { kr.baetnil.app.Trk.withLive(o) }, if (locked) null else { la, lo, tm ->
                                val g = buildJsonObject {
                                    put("id", Store.newId()); put("time", tm); put("kind", if (Fish.isFishing(boatE)) "포인트" else "세일")
                                    put("text", ""); put("wx", JsonNull)
                                    put("pos", buildJsonObject { put("lat", la); put("lon", lo); put("acc", JsonNull); put("manual", true) })
                                }
                                val lid = g.s("id")!!; val slot = "log:$lid"
                                val x = JsonObject(o + mapOf("logs" to JsonArray(o.arr("logs") + g), "seed" to JsonPrimitive(false)))
                                o = x; kr.baetnil.app.Trk.saveVoyage(x)
                                // 그 자리 날씨도 받아 둔다. 실패해도 조용히 넘어간다 (옛 try{ wxCapture('log:'+g.id, it.id) }catch(e){})
                                if (tm.isNotBlank()) actScope.launch {
                                    runCatching {
                                        o = Leg.putWx(o, slot, buildJsonObject { put("text", t("불러오는 중…")); put("at", ""); put("spot", "") })
                                        val w = Leg.capture(o, slot)
                                        val y = Leg.putWx(o, slot, w); o = y; kr.baetnil.app.Trk.saveVoyage(y)
                                    }
                                }
                                slot
                            })
                            // ★ 옛 앱 4.99 — 자리와 상관없는 사진은 지도 밑 「이 항해 사진」
                            val look = lookOf(Store.theme.collectAsState().value)
                            Box(Modifier.padding(start = 18.dp)) { Secl(t("이 항해 사진")) }      // 옛 .secl(margin 16 18 0)
                            Text(t("출발·도착·중간 기록에 넣지 않은 사진입니다"), Modifier.padding(start = 14.dp, end = 14.dp, top = 2.dp, bottom = 6.dp),
                                fontSize = 12.sp, color = OldColor.of(0x7B8794, look))   // 옛 .mrm(padding 2 14 6)
                            VoyPhotoBox(Photos.slotGet(o, "all"), !locked, { addPhotos("all", it) }, { delPhoto("all", it) })
                        }
                        // 옛 앱 기록 창 — 메모 밑 「사진」 줄 (정기점검 · 장비 · 정비수첩 · 리뷰 · 수리 · 문서)
                        k.after?.invoke(f, o, !locked) { x -> o = x }
                        if (hasPhotos && f.key == "note") {
                            MrPhotoRow(Photos.slotGet(o, "all"), !locked, { addPhotos("all", it) }, { delPhoto("all", it) })
                            if (pinHere) PinRow(k.kind, o, !locked, { x -> o = x }) { leave() }
                        }
                    }
                    // 메모 칸이 없는 갈래라도 사진 줄은 있다
                    if (hasPhotos && fields.none { it.key == "note" }) {
                        MrPhotoRow(Photos.slotGet(o, "all"), !locked, { addPhotos("all", it) }, { delPhoto("all", it) })
                        if (pinHere) PinRow(k.kind, o, !locked, { x -> o = x }) { leave() }
                    }
                    // 옛 .mrrow.edt > .mrbtn.ok 「완료 처리」 · .mrbtn 「아직 가동 중입니다」
                    if (!locked) k.acts(o).forEach { (label, fn) ->
                        val go = {
                            val q = k.actAsk?.invoke(o, label)
                            if (q == null) o = fn(o) else actScope.launch { if (Say.ask(q, ok = t(label))) o = fn(o) }
                            Unit
                        }
                        if (label == "완료 처리") OkButton(go, Modifier.padding(vertical = 8.dp)) { Text(t(label)) }
                        else PlainButton(go, Modifier.padding(vertical = 8.dp)) { Text(t(label)) }
                    }
                    k.foot?.invoke(o, !locked) { x -> o = x }
                    Spacer(Modifier.height(40.dp))
                }
            }
        }
    }
}

// 옛 voyNm 설명 줄 · suggestRow(it, 'nm') — 거리를 어떻게 쟀는지, 비어 있으면 잰 값을 [적용]
@Composable
private fun VoyNmNote(o: JsonObject, edit: Boolean, fill: (String) -> Unit) {
    val muted = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value))   // 옛 .mrm(padding 0 0 8 74) · .posrow(12px · padding 2 0 8 74) 의 #7b8794
    val d = remember(o) { Oth.voyNm(o) } ?: return
    when (d.from) {
        "track" -> Text(kr.baetnil.app.I18n.tsub("항적 {n}개로 측정한 거리입니다", mapOf("n" to d.pts)), Modifier.padding(start = 74.dp, bottom = 8.dp), fontSize = 12.sp, color = muted)
        "marks" -> Text(kr.baetnil.app.I18n.tsub("기록한 위치 {n}곳을 직선으로 연결한 거리입니다. 실제 항로보다 짧습니다.", mapOf("n" to d.pts)), Modifier.padding(start = 74.dp, bottom = 8.dp), fontSize = 12.sp, color = muted)
    }
    if (!edit || (o.s("nm") ?: "").isNotBlank() || d.from == "typed") return
    val v = "%.1f".format(java.util.Locale.US, d.nm)
    Row(Modifier.padding(start = 74.dp, top = 2.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(kr.baetnil.app.I18n.tsub(if (d.from == "track") "항적 {p}개로 측정한 {v} NM" else "위치 {p}개를 직선으로 이은 거리 {v} NM · 실제 항로보다 짧음",
            mapOf("p" to d.pts, "v" to v)), Modifier.weight(1f), fontSize = 12.sp, lineHeight = 19.2.sp, color = muted)
        MiniBtn(t("적용"), grn = true) { fill(v) }   // 옛 .minib.grn
    }
}

// 옛 앱 — 엔진 시간 밑 설명 (세일링 · 엔진을 끈 시간) · suggestRow(it, 'engineH') (navEngine 으로 잰 값을 [적용])
@Composable
private fun VoyEngNote(o: JsonObject, edit: Boolean, fill: (String) -> Unit) {
    val muted = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value))   // 옛 .mrm(padding 0 0 8 74) · .posrow 의 #7b8794
    val boat by Store.boat.collectAsState(initial = null)
    val a = o.s("hours")?.toDoubleOrNull() ?: 0.0; val b = o.s("engineH")?.toDoubleOrNull() ?: 0.0
    val h = if (a > 0 && b >= 0 && a >= b) Logic.durText(a - b).ifEmpty { t("0분") } else "—"
    Text(t("엔진 시간은 항해 시간 안에 들어 있습니다.") + " " +
        kr.baetnil.app.I18n.tsub(if (Fish.isFishing(boat)) "엔진을 끈 시간은 {h}입니다." else "세일링 시간은 {h}입니다.", mapOf("h" to h)), Modifier.padding(start = 74.dp, bottom = 8.dp), fontSize = 12.sp, color = muted)
    if (!edit || (o.s("engineH") ?: "").isNotBlank()) return
    val e = remember(o) { Leg.navEngine(o) } ?: return
    val v = "%.1f".format(java.util.Locale.US, e.h)
    Row(Modifier.padding(start = 74.dp, top = 2.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(kr.baetnil.app.I18n.tsub("출발~도착 기준 {v} 시간", mapOf("v" to v)) + " · " +
            (if (e.marks > 0) kr.baetnil.app.I18n.tsub("엔진 표시 {n}개 반영", mapOf("n" to e.marks)) else t("계속 켜 둔 것으로 처리")),
            Modifier.weight(1f), fontSize = 12.sp, lineHeight = 19.2.sp, color = muted)
        MiniBtn(t("적용"), grn = true) { fill(v) }   // 옛 .minib.grn
    }
}

// ★ 옛 planLate('set') — 「시각 직접 입력」 이면 출발 시각 칸으로 데려가 바로 고치게 한다 (Medisafe 「Set Time」).
//   기록 창이 그 칸 열쇠를 보면 그 칸을 화면 가운데로 가져와 글자판을 띄운다.
private val NUM_FIELD = mapOf("liters" to (100000.0 to "주유량"), "cost" to (100000000.0 to "금액"), "hours" to (10000.0 to "시간"),
    "engineH" to (10000.0 to "엔진 시간"), "nm" to (100000.0 to "거리"), "soonDays" to (365.0 to "임박"))
object RecFocus { val want = kotlinx.coroutines.flow.MutableStateFlow<String?>(null) }

// 옛 마지막 #mrPanel.full .mrrow — 바탕 rgba(9,24,39,.5) · 모서리 14 · 안쪽 13×15 · 사이 12 · 높이 70↑(기록 창 .rec)
//   .mrlbl{58px(영 76 · 러 100); 10.5px; 600; .12em; #8398AC} · 입력 칸은 바탕 없이 15px 450 var(--th) (글자 크기는 16 — 사장님 규칙)
//   자리글 #7C93A8 · 안내 · 틀린 곳은 줄 밑에
@Composable
fun MrRow(label: String, help: String = "", under: (@Composable () -> Unit)? = null, lc: Int = 0x8398AC, body: @Composable RowScope.() -> Unit) {   // lc — 칸 이름 색 (옛 .mrrow.wxauto .mrlbl #d8b878)
    val look = lookOf(Store.theme.collectAsState().value)
    // 옛 btLook — 글자를 키우면 칸 이름 자리를 넓힌다 (wide = 아주 크게 96 · 크게 84, 러 +30 · 영 +12), 보통은 58 · 영 76 · 러 100
    val fsz by Store.size.collectAsState()
    val ln = remember { kr.baetnil.app.I18n.lang() }
    val wide = when (fsz) { "bigger" -> 96; "big" -> 84; else -> 0 }
    val lw = (if (wide > 0) wide + (when (ln) { "ru" -> 30; "en" -> 12; else -> 0 }) else when (ln) { "ru" -> 100; "en" -> 76; else -> 58 }).dp
    Column {
        Row(Modifier.fillMaxWidth().heightIn(min = 70.dp).background(OldColor.of(0x091827, 0.5, look), RoundedCornerShape(14.dp))
            .padding(horizontal = 15.dp, vertical = 13.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (label.isNotEmpty()) Row(Modifier.width(lw), verticalAlignment = Alignment.CenterVertically) {
                Text(label, Modifier.weight(1f, fill = false), fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.12.em,
                    color = OldColor.of(lc, look), lineHeight = 14.sp)
                if (help.isNotEmpty()) HelpBtn(help)
            }
            body()
        }
        under?.invoke()
    }
}

/** 옛 #mrPanel.full input — 바탕 · 테두리 없는 칸 (글자 16, var(--th) · 자리글 #7C93A8) */
@Composable
fun MrInput(v: String, onV: (String) -> Unit, mod: Modifier, edit: Boolean, ph: String = "", multi: Boolean = false, num: Boolean = false) {
    val look = lookOf(Store.theme.collectAsState().value)
    val th = OldColor.of(0xF1F7FC, look)
    androidx.compose.foundation.text.BasicTextField(v, onV, mod, enabled = edit, singleLine = !multi, minLines = if (multi) 3 else 1,
        textStyle = androidx.compose.ui.text.TextStyle(fontSize = 16.sp, fontWeight = FontWeight(450), color = th, lineHeight = if (multi) 25.6.sp else 20.sp),
        cursorBrush = androidx.compose.ui.graphics.SolidColor(th),
        keyboardOptions = if (num) androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Decimal)
            else androidx.compose.foundation.text.KeyboardOptions.Default,
        decorationBox = { inner -> Box(Modifier.heightIn(min = 44.dp).padding(vertical = 4.dp), contentAlignment = Alignment.CenterStart) {
            if (v.isEmpty() && ph.isNotEmpty()) Text(ph, fontSize = 16.sp, color = OldColor.of(0x7C93A8, look), maxLines = 1,
                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            inner()
        } })
}

@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
private fun Field(f: F, o: JsonObject, edit: Boolean, seed: Boolean = false, err: String? = null, trail: (@Composable () -> Unit)? = null, set: (JsonElement) -> Unit) {
    val cur = o.s(f.key) ?: ""
    val label = t(f.label)
    val look = lookOf(Store.theme.collectAsState().value)
    val tm = OldColor.of(0x8AA0B4, look); val th = OldColor.of(0xF1F7FC, look)
    @Composable fun note() {
        if (err != null) Text(err, Modifier.padding(start = 15.dp, top = 4.dp), fontSize = 12.sp, color = OldColor.of(0xE4756A, look))
        // 옛 문서 미리 알림 밑 .mrm{padding 0 0 8 74 · #7b8794} — 값 칸 줄에 맞춘다
        else if (f.hint.isNotEmpty() && f.key == "before") Text(t(f.hint), Modifier.padding(start = 74.dp, bottom = 8.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, look))
        else if (f.hint.isNotEmpty() && (edit || f.type != FT.Check)) Text(t(f.hint), Modifier.padding(start = 15.dp, top = 4.dp), fontSize = 12.sp, color = tm)
    }
    // 옛 수리 — 보기 전용이면 발견 · 완료 날짜 줄은 없고 상태 줄 .mrv2 에 붙는다
    if (!edit && f.type == FT.Date && (f.key == "created" || f.key == "doneDate")) return
    when (f.type) {
        // 옛 리뷰 「가격 공개」 — .permb [공개] [나만 보기] · 보기 전용이면 b.mrv · 밑 .mrm(#7b8794) 안내
        FT.Check -> if (f.key == "pubPrice") MrRow(label, f.help, {
            if (err != null) Text(err, Modifier.padding(start = 15.dp, top = 4.dp), fontSize = 12.sp, color = OldColor.of(0xE4756A, look))
            else if (f.hint.isNotEmpty()) Text(t(f.hint), Modifier.padding(start = 15.dp, top = 4.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, look))
        }) {
            if (edit) {
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    PermB(t("공개"), o.b(f.key)) { set(JsonPrimitive(true)) }
                    PermB(t("나만 보기"), !o.b(f.key)) { set(JsonPrimitive(false)) }
                }
                Spacer(Modifier.weight(1f))
            } else Text(t(if (o.b(f.key)) "공개" else "나만 보기"), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, look))
        } else MrRow(label, f.help, {
            if (err != null) Text(err, Modifier.padding(start = 15.dp, top = 4.dp), fontSize = 12.sp, color = OldColor.of(0xE4756A, look))
        }) {
            // 옛 만탱크 — 체크 칸 + 같은 줄 안내(13px #7b8794) · 보기 전용이면 b.mrv 예 / —
            if (edit) {
                OldCheck(o.b(f.key)) { set(JsonPrimitive(!o.b(f.key))) }
                if (f.hint.isNotEmpty()) Text(t(f.hint), Modifier.weight(1f).clickable { set(JsonPrimitive(!o.b(f.key))) }, fontSize = 13.sp, color = OldColor.of(0x7B8794, look))
                else Spacer(Modifier.weight(1f))
            } else Text(if (o.b(f.key)) t("예") else "—", fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, look))   // 옛 b.mrv
        }
        // 옛 잔량 확인 창 — 연료 게이지는 .minib 단추들(고른 것 .grn)
        FT.Select -> if (edit && f.key == "gauge") MrRow(label, f.help, { note() }) {
            FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                f.opts.filter { it.first.isNotEmpty() }.forEach { (v, l) -> MiniBtn(l, grn = cur == v) { set(JsonPrimitive(v)) } }
            }
        } else if (!edit && f.help == "status") {
            // 옛 수리 보기 전용 — .st(고장 빨강 · 진행중 노랑 · 완료 흐림) + .mrv2 「발견 {d} · 완료 {d}」
            val stv = o.s("status") ?: "open"
            MrRow(label, f.help) {
                Text(t(f.opts.firstOrNull { it.first == stv }?.second ?: "고장"), fontSize = 12.5.sp, fontWeight = if (stv == "open") FontWeight.SemiBold else FontWeight.Medium,
                    color = OldColor.of(if (stv == "open") 0xE4756A else if (stv == "progress") 0xD9AE63 else 0x6B8298, look))
                Text(t("발견") + " " + (o.s("created")?.ifEmpty { null } ?: "—") + (o.s("doneDate")?.ifEmpty { null }?.let { " · " + t("완료") + " " + it } ?: ""),
                    Modifier.weight(1f), fontSize = 12.sp, color = tm)
            }
        } else {
            var open by remember { mutableStateOf(false) }
            MrRow(label, f.help, { note() }) {
                Box(Modifier.weight(1f)) {
                    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable(enabled = edit) { open = true }, verticalAlignment = Alignment.CenterVertically) {
                        Text(t(f.opts.firstOrNull { it.first == cur }?.second ?: f.opts.firstOrNull()?.second ?: ""), Modifier.weight(1f),
                            fontSize = 16.sp, fontWeight = FontWeight(450), color = th, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                        Text("⌄", color = OldColor.of(0x6E8497, look), fontSize = 14.sp)       // 옛 select 오른쪽 꺾쇠
                    }
                    DropdownMenu(open, { open = false }) {
                        f.opts.forEach { (v, l) -> DropdownMenuItem({ Text(t(l)) }, {
                            open = false; set(if (f.int) JsonPrimitive(v.toIntOrNull() ?: 0) else JsonPrimitive(v))
                        }) }
                    }
                }
            }
        }
        FT.Grp -> {
            // ★ 옛 grpPick · mrPickBtn(.mrpickb) — 누르면 고르기 창(계통 하나 · [선택]). 목록에 없는 것은 「직접 입력」 → askText('계통').
            //   정기점검은 비우지 않는다(기본 「기타」), 수리는 비워 둘 수 있다(「선택 안 함」, opts 로 알린다) (옛 5.27)
            val rep = f.opts.isNotEmpty()
            val dflt = if (rep) "" else "기타"
            val all by Store.recs("maint").collectAsState(initial = emptyList())
            var pick by remember { mutableStateOf(false) }
            var typing by remember { mutableStateOf(false) }
            // 옛 allGrps (maintRows = 장비 · 정비수첩이 아닌 것) — 지금 값이 목록에 없으면 끝에 붙인다
            val gs = BoatType.allGrps(Store.boatNowOrNull()?.s("type"), all.filter(Kinds.maint.match)).let { if (cur.isNotEmpty() && cur !in it) it + cur else it }
            // 옛 mrGrpSet — 그 사람 말로 적은 것을 한국어 열쇠로 되돌려 저장 (keyBack(v, allGrps().concat(GEAR_SYS)))
            fun setG(v: String) {
                val back = (gs + Gear.SYS).firstOrNull { it == v || t(it) == v } ?: v
                set(JsonPrimitive(back.ifEmpty { dflt }))
            }
            MrRow(label, f.help, { note() }) {
                Row(Modifier.weight(1f).heightIn(min = 44.dp).clickable(enabled = edit) { pick = true }, verticalAlignment = Alignment.CenterVertically) {
                    Text(if (cur.isEmpty() && rep) (if (edit) t("선택 안 함") else "—") else t(cur.ifEmpty { dflt }), Modifier.weight(1f),
                        fontSize = 15.sp, fontWeight = FontWeight(450), color = th, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                    if (edit) Text("⌄", color = OldColor.of(0x6E8497, look), fontSize = 14.sp)       // 옛 .mrpickb 오른쪽 꺾쇠
                }
            }
            if (pick) PickPane((o.s("name") ?: o.s("title") ?: "").ifBlank { t(if (rep) "수리" else "정기점검") }, "계통",
                (if (rep) listOf(Opt("", "선택 안 함")) else emptyList()) + gs.map { Opt(it, it) } + Opt("__new", "직접 입력"), cur.ifEmpty { dflt }) { v ->
                pick = false
                when (v) { null -> Unit; "__new" -> typing = true; "" -> set(JsonPrimitive("")); else -> setG(v) }
            }
            if (typing) AskText(t("계통"), "") { v -> typing = false; v?.trim()?.ifEmpty { null }?.let { setG(it) } }
        }
        // 옛 리뷰 별점 — .rvstars 의 .rvsb(★ 23px · 꺼짐 #3a4653 · 켜짐 #E8B33C) · 별이 있으면 [초기화](.minib) · 보기 전용이면 b.mrv 별 글
        FT.Stars -> MrRow(label, f.help) {
            val n = o.n(f.key)?.toInt() ?: 0
            if (edit) {
                (1..5).forEach { i ->
                    Text("★", Modifier.clickable { set(JsonPrimitive(i)) }.padding(horizontal = 2.dp), fontSize = 23.sp, lineHeight = 23.sp,
                        color = OldColor.of(if (i <= n) 0xE8B33C else 0x3A4653, look))
                }
                if (n > 0) { Spacer(Modifier.width(8.dp)); MiniBtn(t("초기화")) { set(JsonPrimitive(0)) } }
            } else Text(if (n > 0) Oth.rvStarText(JsonPrimitive(n)) else "—", fontSize = 15.sp, color = OldColor.of(0xF1F7FC, look))
            Spacer(Modifier.weight(1f))
        }
        FT.YesNo -> MrRow(label, f.help, { note() }) {
            Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                f.opts.forEach { (v, l) ->
                    val on = (o[f.key] as? JsonPrimitive)?.let { if (it is JsonNull) null else it.content } == v
                    Text(t(l), Modifier.oldTab(on, look) { if (edit) set(JsonPrimitive(v.toBooleanStrict())) }, fontSize = 13.sp,
                        fontWeight = if (on) FontWeight(550) else FontWeight(450), color = OldColor.of(if (on) 0xCFE6F7 else 0xD6E2EC, look))
                }
            }
        }
        FT.Dur -> {
            // 옛 앱 durJoin — 시간 + 분/60, 소수 둘째 자리, 둘 다 0 이면 ''
            val h = o.n(f.key) ?: 0.0
            // 옛 durParts — 전체 분으로 반올림한 뒤 나눈다 (1.999 → 2시간 0분, 1시간 60분이 되지 않게)
            val t2 = Math.round(h * 60)
            var hh by remember { mutableStateOf(if (h > 0) (t2 / 60).toString() else "") }
            var mm by remember { mutableStateOf(if (h > 0) (t2 % 60).toString() else "") }
            fun push() {
                var a = hh.toIntOrNull()?.coerceAtLeast(0) ?: 0; var b = mm.toIntOrNull()?.coerceAtLeast(0) ?: 0
                if (b >= 60) { a += b / 60; b %= 60; hh = a.toString(); mm = b.toString() }
                set(if (a == 0 && b == 0) JsonPrimitive("") else JsonPrimitive(Math.round((a + b / 60.0) * 100) / 100.0))
            }
            MrRow(label, f.help, { note() }) {
                Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    MrInput(hh, { hh = it; push() }, Modifier.width(56.dp), edit, num = true); Text(t("시간"), color = tm, fontSize = 14.sp)
                    MrInput(mm, { mm = it; push() }, Modifier.width(56.dp), edit, num = true); Text(t("분"), color = tm, fontSize = 14.sp)
                    trail?.invoke()
                }
            }
        }
        // 옛 hmRow — .hmwrap(128 · 왼쪽 12) 숫자만 치는 시각 칸 + 밑 .hmsay, 안내가 있으면 같은 줄 .mrm(flex 1 · #7b8794)
        FT.Time -> if (edit) MrRow(label, f.help, {
            if (err != null) Text(err, Modifier.padding(start = 15.dp, top = 4.dp), fontSize = 12.sp, color = OldColor.of(0xE4756A, look))
        }) {
            RecHm(cur) { set(JsonPrimitive(it)) }
            if (f.hint.isNotEmpty()) Text(t(f.hint), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x7B8794, look))
            else Spacer(Modifier.weight(1f))
        } else MrRow(label, f.help) { Text(cur.ifEmpty { "—" }, Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = th) }
        // 옛 input[type=date] — 투명 칸(16 · th · 폭 142 이상), 누르면 휴대폰 날짜 고르기
        FT.Date -> if (edit) MrRow(label, f.help, { note() }) {
            RecDate(cur) { set(JsonPrimitive(it)) }
            trail?.invoke()   // 옛 문서 만료일 — 같은 줄 뒤 b.mrv 「{n}일 지남 · 남음」
            Spacer(Modifier.weight(1f))
        } else MrRow(label, f.help) {
            if (trail != null) { Text(cur.ifEmpty { "—" }, fontSize = 15.sp, fontWeight = FontWeight(450), color = th); trail(); Spacer(Modifier.weight(1f)) }
            else Text(cur.ifEmpty { "—" }, Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = th)
        }
        else -> {
            val fr = remember { androidx.compose.ui.focus.FocusRequester() }
            val biv = remember { androidx.compose.foundation.relocation.BringIntoViewRequester() }
            val want by RecFocus.want.collectAsState()
            LaunchedEffect(want) {
                if (want == f.key && edit) {
                    kotlinx.coroutines.delay(350)        // 옛 setTimeout 350 — 창이 다 그려진 뒤
                    runCatching { biv.bringIntoView(); fr.requestFocus() }
                    RecFocus.want.value = null
                }
            }
            MrRow(label, f.help, { note() }) {
                if (!edit && f.type != FT.Multi) {
                    // 옛 보기 전용 — b.mrv(15 · 450) 값, 비면 「—」 (점검 이름은 「(이름 없음)」 · 수리 내용은 「(제목 없음)」)
                    val empty = if (f.ph == "점검 항목 이름") t("(이름 없음)") else if (f.ph == "고장·수리 내용") t("(제목 없음)") else "—"
                    Text(cur.ifEmpty { empty }, Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = th)
                } else
                MrInput(cur, { v ->
                    set(when (f.type) {
                        FT.Num -> if (v.isBlank()) JsonPrimitive("") else v.toDoubleOrNull()?.let { d -> if (f.int || d % 1.0 == 0.0) JsonPrimitive(d.toLong()) else JsonPrimitive(d) } ?: JsonPrimitive(v)
                        else -> JsonPrimitive(if (f.cells > 0 && wCells(v) > f.cells) wClip(v, f.cells) else v)
                    })
                }, Modifier.weight(1f).focusRequester(fr).bringIntoViewRequester(biv), edit, if (f.ph.isNotEmpty()) t(f.ph) else "",
                    multi = f.type == FT.Multi, num = f.type == FT.Num)
                if (f.unit.isNotEmpty()) Text(t(f.unit), color = tm, fontSize = 14.sp)
                else if (f.cells > 0) Text(wCells(cur).toString() + "/" + f.cells, color = tm, fontSize = 12.sp)
                // 옛 앱 openMR('maint') 이름 줄 — 초안이면 「초안」 + helpBtn('seed')
                if (seed && f.key == "name" && o.b("seed")) { SeedBadge(); HelpBtn("seed") }
            }
        }
    }
}

/** 옛 .seedb — 작은 「초안」 표 (노란 글자 · 테두리) */
@Composable
fun SeedBadge() {
    val sem = LocalSem.current
    Text(t("초안"), fontSize = 12.sp, color = sem.amber,
        modifier = Modifier.border(1.dp, sem.amber.copy(alpha = 0.6f), RoundedCornerShape(4.dp)).padding(horizontal = 4.dp))
}

// ★ 항해일지 항적 — 옛 앱 openMR('voyage') 의 「항적」 줄 · 지도(44vh) · 끊긴 데 안내 · 해도 안내 · 출처.
//   끊긴 데는 「기록이 N곳에서 끊겼습니다」 와 몇 시부터 몇 시까지인지 적는다 (4.116 · 4.124, OsmAnd).
@Composable
private fun VoyageMap(o: JsonObject, onLine: ((Double, Double, String) -> String)? = null) {
    val look = lookOf(Store.theme.collectAsState().value)
    val h = androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp
    val vid = o.s("id") ?: ""
    val st = remember(vid) { SeaMapState() }
    val pts = remember(o) { TrkView.points(o) { t(it) }.map { MPt(it.lat, it.lon, it.label, it.time, it.key) } }
    val line = remember(o) { TrkView.line(o)?.map { MPt(it.lat, it.lon, brk = it.brk) } }
    val has = remember(o) { TrkView.has(o) { t(it) } }
    LaunchedEffect(vid) { st.fit() }
    // 옛 logShowOnMap — 목록의 중간 기록에서 「지도에서 보기」 를 누르면 지도를 그 자리로 옮기고 깃발을 도드라지게
    val go by VoyMapGo.want.collectAsState()
    //   지도가 화면 밖이면 지도 쪽으로 데려간다 (trkMap.scrollIntoView)
    val mapBiv = remember { androidx.compose.foundation.relocation.BringIntoViewRequester() }
    LaunchedEffect(go) { go?.let { (key, ll) -> st.go(ll.lat, ll.lon); st.hot = key; VoyMapGo.want.value = null; runCatching { mapBiv.bringIntoView() } } }
    Column(Modifier.bringIntoViewRequester(mapBiv), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        // 옛 .mrrow — .mrlbl 항적 · .mrm(#7b8794)
        MrRow(t("항적")) { Text(t(if (has) "끌어서 이동 · 두 손가락으로 확대" else "저장된 위치가 없습니다"), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x7B8794, look)) }
        // ★ 항적 선 위를 누르면 그 자리에 중간 기록을 꽂는다 — 사람은 몇 시였는지 기억 못 한다. 어디쯤이었는지를 기억한다 (옛 mapS.mode==='view' → trkNearOnLine → logAddAt)
        // 옛 mapFlagTap — 깃발을 누르면 목록의 그 줄로 · 옛 logAddAt — 방금 꽂은 것도 그 줄로 (logFocus)
        SeaMap(st, Modifier.fillMaxWidth().height((h * 0.44f).dp), pts, line, track = true,
            onFlag = { k -> if (k.startsWith("log:")) VoyMapGo.focus.value = k.removePrefix("log:") },
            onTap = onLine?.let { add -> { q -> trkNearOnLine(o, st, q.x.toDouble(), q.y.toDouble())?.let { hit ->
                val k = add(hit.first, hit.second, hit.third); st.hot = k; if (k.startsWith("log:")) VoyMapGo.focus.value = k.removePrefix("log:") } } })
        if (has) {
            val gaps = remember(o) { TrkView.gaps(o) }
            if (gaps.isNotEmpty()) Text(
                kr.baetnil.app.I18n.tsub("기록이 {n}곳에서 끊겼습니다. 끊긴 구간은 점선으로 표시됩니다.", mapOf("n" to gaps.size)) + "\n" +
                    gaps.joinToString("\n") { TrkView.gapText(it) { s -> t(s) } } + "\n" +
                    t("점선은 마지막으로 수신한 위치와 다시 수신한 위치를 연결한 선입니다."),
                Modifier.padding(top = 26.dp), fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0xD9AE63, look))   // 옛 .mrnone 왼쪽 · var(--yel)
            TrkBgRow(o, look)
            Text(t("기록 확인용 지도입니다. 실제 항해에는 공식 해도를 사용해 주세요.") + "\n" +
                t("지도 © OpenSeaMap (CC BY-SA) · © OpenStreetMap contributors (ODbL)"), Modifier.padding(top = 26.dp), fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0x7C93A8, look))   // 옛 .mrnone 왼쪽
        } else {
            // 옛 앱 .trkempty — 점선 틀 · 가운데 글
            val bd = OldColor.of(0x2A3B4C, look)
            Box(Modifier.fillMaxWidth().background(OldColor.of(0x0E1620, look), RoundedCornerShape(10.dp))
                .drawBehind { drawRoundRect(bd, style = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))),
                    cornerRadius = CornerRadius(10.dp.toPx())) }
                .padding(horizontal = 14.dp, vertical = 20.dp), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(t("위치를 기록하면 여기에 항적이 표시됩니다"), color = OldColor.of(0x9AA8B6, look), fontSize = px(12f), textAlign = TextAlign.Center)
                    // 옛 .trkempty — 어디를 누르면 되는지 · 「현재 위치를 출발 위치로 설정」
                    Text(Rich.safe(t("출발·도착·중간 기록에서 <b style=\"color:#6FD9A0\">지금 여기</b> 또는 <b style=\"color:#8ab4d8\">지도에서</b>를 누르면 됩니다"), ui = { OldColor.of(it, look) }),
                        color = OldColor.of(0x7B8794, look), fontSize = px(12f), textAlign = TextAlign.Center)
                    if (!Store.locked.collectAsState().value) PlainButton({ LegHere.want.value = vid }, Modifier.padding(top = 10.dp)) { Text(t("현재 위치를 출발 위치로 설정")) }
                }
            }
        }
    }
}


// ── 항적 선 위의 한 점 찾기 (옛 trkNearOnLine 그대로)
//   화면 좌표(x,y · dp)에서 가장 가까운 선분 위 점을 찾는다. TRK_TAP 안에 없으면 null.
//   좌표는 두 점 사이를 그 비율로, 시각도 두 점 사이를 그 비율로 나눈다.
private const val TRK_TAP = 26.0   // 손가락 굵기. 이보다 작으면 배 위에서 못 누른다.
private fun trkNearOnLine(o: JsonObject, st: SeaMapState, x: Double, y: Double): Triple<Double, Double, String>? {
    val raw = TrkView.raw(o)
    if (raw.size < 2) return null
    val left = st.cx - st.w / 2; val top = st.cy - st.h / 2; val z = st.z
    fun px(p: TrkView.Raw) = Merc.x(p.lo, z) - left
    fun py(p: TrkView.Raw) = Merc.y(p.la, z) - top
    var bd = Double.MAX_VALUE; var bi = -1; var bu = 0.0
    for (i in 1 until raw.size) {
        val a = raw[i - 1]; val b = raw[i]
        val ax = px(a); val ay = py(a); val bx = px(b); val by = py(b)
        val dx = bx - ax; val dy = by - ay
        val len2 = dx * dx + dy * dy
        // 두 점이 같은 자리면 나눗셈이 터진다
        val u = if (len2 > 0) (((x - ax) * dx + (y - ay) * dy) / len2).coerceIn(0.0, 1.0) else 0.0
        val qx = ax + dx * u; val qy = ay + dy * u
        val d = kotlin.math.hypot(x - qx, y - qy)
        if (bi < 0 || d < bd) { bd = d; bi = i; bu = u }
    }
    if (bi < 0 || bd > TRK_TAP) return null
    val a = raw[bi - 1]; val b = raw[bi]
    val lat = a.la + (b.la - a.la) * bu
    val lon = a.lo + (b.lo - a.lo) * bu
    val ta = runCatching { java.time.Instant.parse(a.t).toEpochMilli() }.getOrNull()
    val tb = runCatching { java.time.Instant.parse(b.t).toEpochMilli() }.getOrNull()
    var time = ""
    if (ta != null && tb != null) {
        val d = java.time.Instant.ofEpochMilli(ta + ((tb - ta) * bu).toLong()).atZone(java.time.ZoneId.systemDefault())
        time = "%02d:%02d".format(d.hour, d.minute)
    }
    return Triple(fix5(lat), fix5(lon), time)
}

// ★ 항적 기록 줄 — 옛 앱 trkBox. 기록 중이면 「기록 중 · 점 수」 와 [새로고침] [중지],
//   아직 안 켜진 항해(도착을 안 적은 것, 다른 항해를 기록하는 중이 아닌 것)에는 [항적 기록 시작].
//   켤 길이 화면에 없으면 사람은 켤 수가 없다.
@Composable
private fun TrkBox(o: JsonObject) {
    val look = lookOf(Store.theme.collectAsState().value)
    val tick by kr.baetnil.app.Trk.tick.collectAsState()
    val scope = rememberCoroutineScope()
    val id = o.s("id") ?: return
    val on = remember(tick, id) { kr.baetnil.app.Trk.isOn(id) }
    if (on) {
        // ★ 4.117 — 점 개수 글과 색은 countText · quietFor 한 군데서만 정한다
        val quiet = remember(tick) { kr.baetnil.app.Trk.quietFor() >= kr.baetnil.app.Trk.QUIET_S }
        val txt = remember(tick) { kr.baetnil.app.Trk.countText() }
        // 옛 trkBox — .mrrow(.mrlbl 항적 · b.mrv 기록 중 · .minib 새로고침 · .minib 중지) + .mrnone 왼쪽
        Column {
            MrRow(t("항적")) {
                Text(t("기록 중") + " · " + txt, Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450),
                    color = OldColor.of(if (quiet) 0xD9AE63 else 0x5FB894, look))
                MiniBtn(t("새로고침")) { scope.launch { kr.baetnil.app.Trk.drain(); kr.baetnil.app.Trk.bufStat(); kr.baetnil.app.Trk.tick.value = kr.baetnil.app.Trk.tick.value + 1 } }
                MiniBtn(t("중지")) { kr.baetnil.app.Trk.stopSay() }   // 옛 .minib.warn (따로 꾸밈 없음)
            }
            NoneText(t("알림이 떠 있는 동안 기록됩니다. 알림을 지우면 기록도 멈춥니다.") + "\n" + t("입항을 기록하면 자동으로 멈추고 저장됩니다."), left = true)
        }
        return
    }
    if ((o["plan"] as? JsonPrimitive)?.booleanOrNull == true) return   // 예정 항해 (옛 isPlan) — 켤 일이 없다
    if (o.s("timeIn")?.trim().orEmpty().isNotEmpty()) return
    if (kr.baetnil.app.Trk.on()) return                    // 다른 항해를 기록하는 중이다
    // 옛 .mrrow — .mrlbl 항적 · .mrm · .mrbtn.ok
    MrRow(t("항적")) {
        Text(t("아직 기록하지 않고 있습니다"), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x8098AD, look))
        OkButton({ kr.baetnil.app.Trk.startSay(id) }) { Text(t("항적 기록 시작")) }
    }
}

// 옛 앱 trkBgRow — 화면이 꺼진 동안 위치가 안 들어온 적이 있으면 늘 남겨 둔다 + [해결 방법 보기]
@Composable
private fun TrkBgRow(o: JsonObject, look: Look) {
    val b = o["trkBg"] as? JsonObject ?: return
    val n = b.n("n") ?: return
    if (!(n > 0)) return
    val min = maxOf(1, Math.round((b.n("sec") ?: 0.0) / 60).toInt())
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(kr.baetnil.app.I18n.tsub("화면이 꺼져 있는 동안 위치 정보가 수신되지 않은 경우가 {n}번 있었습니다 (총 {m}분).", mapOf("n" to n.toLong(), "m" to min)),
            color = OldColor.of(0xD9AE63, look))
        PlainButton({ kr.baetnil.app.Trk.wakeHelpSay() }) { Text(t("해결 방법 보기")) }
    }
}

// 옛 기록 창 시각 칸 (hmField · .tin.logtime) — 숫자 자판, 친 것을 다듬어 넣고 밑에 말로 되비친다(.hmsay). 비우면 지운다
@Composable
fun RecHm(value: String, onSet: (String) -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val th = OldColor.of(0xF1F7FC, look)
    var txt by remember(value) { mutableStateOf(Hm.norm(value)) }
    var had by remember { mutableStateOf(false) }
    fun commit() {
        val v = Hm.parse(txt)
        if (v == null) { Say.tell(t("시각은 0000~2359 사이로 입력해 주세요.")); txt = Hm.norm(value); return }
        txt = v
        if (v != Hm.norm(value)) onSet(v)
    }
    Column(Modifier.width(128.dp).padding(start = 12.dp)) {
        androidx.compose.foundation.text.BasicTextField(txt, { txt = Hm.type(it) },
            Modifier.fillMaxWidth().onFocusChanged { if (it.isFocused) had = true else if (had) commit() },
            singleLine = true,
            textStyle = androidx.compose.ui.text.TextStyle(fontSize = 16.sp, fontWeight = FontWeight(450), color = th, letterSpacing = (0.08 * 16).sp,
                fontFeatureSettings = "tnum"),
            cursorBrush = androidx.compose.ui.graphics.SolidColor(th),
            keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Number,
                imeAction = androidx.compose.ui.text.input.ImeAction.Done),
            keyboardActions = androidx.compose.foundation.text.KeyboardActions(onDone = { commit() }),
            decorationBox = { inner -> Box(Modifier.heightIn(min = 44.dp), contentAlignment = Alignment.CenterStart) {
                if (txt.isEmpty()) Text("--:--", fontSize = 16.sp, color = OldColor.of(0x7C93A8, look))
                inner()
            } })
        val say = Hm.say(txt)
        if (say.isNotEmpty()) Text(say, Modifier.padding(top = 3.dp), fontSize = 11.sp, lineHeight = 13.2.sp, maxLines = 1, color = OldColor.of(0x7B8794, look))
    }
}

// 옛 기록 창 날짜 칸 (input[type=date]) — 글자는 칸 그대로, 누르면 휴대폰 날짜 고르기 창
@Composable
fun RecDate(value: String, onSet: (String) -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val ctx = androidx.compose.ui.platform.LocalContext.current
    val v = value.take(10)
    val m = Regex("^(\\d{4})-(\\d{2})-(\\d{2})$").find(v)
    Box(Modifier.widthIn(min = 142.dp).heightIn(min = 44.dp).clickable {
        val c = java.util.Calendar.getInstance()
        val y = m?.groupValues?.get(1)?.toInt() ?: c.get(java.util.Calendar.YEAR)
        val mo = (m?.groupValues?.get(2)?.toInt() ?: (c.get(java.util.Calendar.MONTH) + 1)) - 1
        val d = m?.groupValues?.get(3)?.toInt() ?: c.get(java.util.Calendar.DAY_OF_MONTH)
        android.app.DatePickerDialog(ctx, { _, yy, mm, dd -> onSet(String.format(java.util.Locale.US, "%04d-%02d-%02d", yy, mm + 1, dd)) }, y, mo, d).show()
    }, contentAlignment = Alignment.CenterStart) {
        Text(v, fontSize = 16.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, look), style = androidx.compose.ui.text.TextStyle(fontFeatureSettings = "tnum"))
    }
}
