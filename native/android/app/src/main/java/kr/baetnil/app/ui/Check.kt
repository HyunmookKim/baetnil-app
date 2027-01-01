package kr.baetnil.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.alpha
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.border
import androidx.compose.foundation.background
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.platform.LocalContext
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.t
import kr.baetnil.app.I18n
import kotlinx.coroutines.launch

// ★ 체크리스트 — 옛 앱 renderCheck 그대로: 목록 칩(이름 + 항목 수) · + 목록 · 「n / 전체」와 초기화 주기 · 목록 수정 · 초기화 · 항목 체크 · 수정.
//   체크는 이 기기에만(옛 앱 bt_check2_<배>), 주기가 바뀌면 저절로 비워진다(옛 ckPeriod).
private val CYCLES = listOf("d" to "매일 초기화", "w" to "매주 초기화", "n" to "반복 안 함")

@Composable
fun Check() {
    val all by Store.recs("checkt").collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    val tick by Store.ckTick.collectAsState()
    val boat by Store.boat.collectAsState(initial = null)
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    LaunchedEffect(boat?.s("id")) { Store.ensureCheckLists() }     // 옛 renderCheck — if(ensureCheckLists()) sysSave()
    val lists = Logic.ckLists(all)
    // ★ 옛 ckOrphans — 갈 곳을 잃은 항목. 지우지 않고 「미분류」 로 보여 준다 (list 가 아예 없는 것도)
    val ids = lists.mapNotNull { it.s("id") }.toSet()
    val orph = all.filter { it.s("typ") != "list" && (it.s("list").isNullOrEmpty() || it.s("list") !in ids) }
    // 옛 ckCurId · selectCheckList — 고른 목록은 배마다 기기에 기억한다 (bt_cklist_<배>)
    val prefs = remember { ctx.getSharedPreferences("baetnil", android.content.Context.MODE_PRIVATE) }
    val selKey = "bt_cklist_" + (boat?.s("id") ?: "x")
    var sel by remember(selKey) { mutableStateOf(prefs.getString(selKey, null)) }
    fun pick(k: String) { sel = k; prefs.edit().putString(selKey, k).apply() }
    var editList by remember { mutableStateOf<JsonObject?>(null) }
    var editItem by remember { mutableStateOf<JsonObject?>(null) }
    val isOrph = sel == "__orphan" && orph.isNotEmpty()
    val cur = if (isOrph) buildJsonObject { put("id", "__orphan"); put("name", t("미분류")); put("cycle", "n") }
              else lists.firstOrNull { it.s("id") == sel } ?: lists.firstOrNull()
    Column(Modifier.fillMaxSize()) {
        val lk = lookOf(Store.theme.collectAsState().value)
        // 옛 .ckchips — 목록마다 .ckchip(이름 + 개수 i) · 미분류 · [+ 목록](.ckchip.add, 점선)
        val chips = lists.map { Triple(it.s("id") ?: "", it.s("name") ?: "", Logic.ckItems(all, it.s("id")!!).size.toString()) } +
            (if (orph.isNotEmpty()) listOf(Triple("__orphan", t("미분류"), orph.size.toString())) else emptyList()) +
            (if (locked) emptyList() else listOf(Triple("__add", t("+ 목록"), "")))
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 2.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            chips.forEach { (k, name, n) ->
                CkChip(name, n, on = k == (cur?.s("id") ?: ""), add = k == "__add", lk = lk) {
                    if (k == "__add") editList = buildJsonObject { put("id", Store.newId()); put("typ", "list"); put("name", ""); put("cycle", "d") } else pick(k)
                }
            }
        }
        if (cur == null) { Text(t("목록이 없습니다."), Modifier.fillMaxWidth().padding(top = 26.dp), fontSize = 12.5.sp, textAlign = TextAlign.Center, color = OldColor.of(0x7C93A8, lk)); return@Column }
        val id = cur.s("id")!!
        val its = (if (isOrph) orph else Logic.ckItems(all, id)).sortedBy { it.s("id") }
        val done = remember(tick, id) { Store.ckDone(id, cur.s("cycle")) }
        // 옛 .statrow — .stat(b 「n / 전체」 31px 250 · span 반복 9.5px .16em) + .ckman([목록 수정](.minib) [초기화](.mrbtn))
        val bd = OldColor.of(0xFFFFFF, 0.055, lk)
        Column(Modifier.padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 6.dp)) {
            Box(Modifier.fillMaxWidth().height(1.dp).background(bd))
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                Column(Modifier.weight(1f).padding(start = 4.dp, end = 4.dp, top = 16.dp, bottom = 15.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("${its.count { it.s("id") in done }} / ${its.size}", fontSize = 31.sp, fontWeight = FontWeight.Light, letterSpacing = (-0.03 * 31).sp,
                        lineHeight = (31 * 1.05).sp, maxLines = 1, color = OldColor.of(0xF1F7FC, lk))
                    Text(t(CYCLES.firstOrNull { it.first == cur.s("cycle") }?.second ?: "매일 초기화"), Modifier.padding(top = 7.dp), fontSize = 9.5.sp,
                        fontWeight = FontWeight.SemiBold, letterSpacing = (0.16 * 9.5).sp, color = OldColor.of(0x6B8298, lk))
                }
                if (!locked && !isOrph) MiniBtn(t("목록 수정")) { editList = cur }
                PlainButton({ Store.ckSetDone(id, cur.s("cycle"), emptyList()) }) { Text(t("초기화")) }
            }
            Box(Modifier.fillMaxWidth().height(1.dp).background(bd))
        }
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 80.dp)) {
            if (its.isEmpty()) item {
                Text(t(if (isOrph) "미분류 항목이 없습니다." else "항목이 없습니다. 아래에서 추가해 주세요."), Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 26.dp),
                    fontSize = 12.5.sp, lineHeight = 21.sp, textAlign = TextAlign.Center, color = OldColor.of(0x7C93A8, lk))   // 옛 .mrnone
            }
            // 옛 .ckrow — 바탕 rgba(9,24,39,.55) · 모서리 14 · margin 8 20 0 · padding 14 15 · 사이 12 · 고른 줄 흐리게 .5
            //   .ckbox 22 · 모서리 7 · 선 2px rgba(255,255,255,.22) — 고르면 var(--grn) 바탕에 var(--acd) ✓
            //   .cklbl 14px 450 var(--tx) — 고르면 가운데 줄 · var(--tm)
            items(its, key = { it.s("id")!! }) { c ->
                val on = c.s("id") in done
                val grn = OldColor.of(0x5FB894, lk)
                Row(Modifier.padding(start = 20.dp, end = 20.dp, top = 8.dp).fillMaxWidth().alpha(if (on) 0.5f else 1f)
                    .background(OldColor.of(0x091827, 0.55, lk), RoundedCornerShape(14.dp))
                    .clickable { Store.ckSetDone(id, cur.s("cycle"), if (on) done - c.s("id")!! else done + c.s("id")!!) }
                    .padding(horizontal = 15.dp, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Box(Modifier.size(22.dp).background(if (on) grn else Color.Transparent, RoundedCornerShape(7.dp))
                        .border(2.dp, if (on) grn else OldColor.of(0xFFFFFF, 0.22, lk), RoundedCornerShape(7.dp)), contentAlignment = Alignment.Center) {
                        if (on) Text("✓", fontSize = 13.sp, fontWeight = FontWeight.Black, color = OldColor.of(0x08131F, lk))
                    }
                    Text(c.s("label") ?: "", Modifier.weight(1f), fontSize = 14.sp,
                        textDecoration = if (on) TextDecoration.LineThrough else null,
                        color = if (on) OldColor.of(0x8AA0B4, lk) else OldColor.of(0xD6E2EC, lk))
                    // 옛 앱 renderCheck — 담당자가 있으면 이름 칩 (whochip)
                    c.s("who")?.ifEmpty { null }?.let { OChip(Tasks.ownerName(boat, it), "who") }   // 옛 .chip.whochip
                    // 옛 .ckacts — 링크를 넣어 둔 항목은 [바로가기](.mrbtn.cklink, 밖의 브라우저로 연다) · [수정](.minib)
                    c.s("url")?.ifEmpty { null }?.let { u -> PlainButton({ openLink(ctx, u) }, contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 10.dp, vertical = 5.dp)) { Text(t("바로가기"), fontSize = 11.sp) } }   // 옛 .mrbtn.cklink 11px · 안 5 10
                    if (!locked) MiniBtn(t("수정")) { editItem = c }
                }
            }
            // 옛 padding 12px 18px · [+ 항목 추가](.tab)
            if (!locked && !isOrph) item {
                Box(Modifier.padding(horizontal = 18.dp, vertical = 12.dp)) {
                    Text(t("+ 항목 추가"), Modifier.oldTab(false, lk) { editItem = buildJsonObject { put("id", Store.newId()); put("label", ""); put("url", ""); put("list", id) } },
                        fontSize = 13.sp, color = OldColor.of(0xD6E2EC, lk))
                }
            }
        }
    }
    editList?.let { l -> ListForm(l, all, lists, isNew = lists.none { it.s("id") == l.s("id") }, onDone = { saved -> editList = null; if (saved != null) pick(saved) }) }
    // ★★★ 옛 addCheckItem · editCheckItem (5.35) — 항목 하나를 한 화면에서 다 고친다: 이름 · 링크 · 담당자 · 목록 · 삭제
    editItem?.let { c ->
        var label by remember(c) { mutableStateOf(c.s("label") ?: "") }
        var url by remember(c) { mutableStateOf(c.s("url") ?: "") }
        var who by remember(c) { mutableStateOf(c.s("who") ?: "") }
        var lid by remember(c) { mutableStateOf(c.s("list") ?: "") }
        var err by remember(c) { mutableStateOf<String?>(null) }
        var pickWho by remember(c) { mutableStateOf(false) }
        var pickList by remember(c) { mutableStateOf(false) }
        val isNew = all.none { it.s("id") == c.s("id") }
        val canWho = !isNew && Perm.can(boat, "task", "write") && Crew.rows(boat).isNotEmpty()
        val canList = !isNew && lists.size > 1
        // 옛 addCheckItem · editCheckItem openForm — 화면 전체 쓰기 창, 맨 아래 [항목 삭제](고칠 때) [취소] [추가/저장]
        val okGo: () -> Unit = okGo@{
                val l = label.trim()
                if (l.isEmpty()) { err = "점검 항목을 입력해 주세요"; return@okGo }
                var o = JsonObject(c + mapOf("label" to JsonPrimitive(l), "url" to JsonPrimitive(url.trim())))
                // 옛 assignTask — 이 배의 구성원에게만 맡길 수 있다
                if (canWho && who != (c.s("who") ?: "")) o = Tasks.assign(boat, o, who) ?: return@okGo
                if (canList && lists.any { it.s("id") == lid }) o = JsonObject(o + ("list" to JsonPrimitive(lid)))
                Store.put("checkt", o); editItem = null
            }
        val delGo: () -> Unit = { scope.launch {
                        if (Say.ask(I18n.tsub("\"{name}\" 항목을 휴지통으로 옮길까요?", mapOf("name" to (c.s("label") ?: ""))), ok = t("휴지통으로"))) { Store.deleteRec("checkt", "check", c); editItem = null }
                    } }
        FullPane(t(if (isNew) "점검 항목 추가" else "점검 항목 수정"), { editItem = null },
            foot = { FormFoot(if (isNew) "추가" else "저장", okGo, { editItem = null }, delText = if (!isNew) "항목 삭제" else null, onDel = if (!isNew) delGo else null) }) {
            // 옛 #formBody — #formSub · .frow
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 12.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
                if (isNew) FormSub("링크를 넣어 두면 항목에서 바로 열 수 있습니다")
                FField("점검 항목", label, { label = it; err = null }, ph = "예: 연료 잔량 확인", err = err?.let { t(it) } ?: "")
                FField("링크 (없으면 비워 두세요)", url, { url = it }, ph = "https://", phRaw = true)
                // 옛 editCheckItem 의 「담당자」 · 「목록」 pick 칸 — 6개 밑이면 .fopt 를 펼치고, 그 이상이면 접어 둔다
                if (canWho) { FormPick("담당자", whoOpts(boat), who) { who = it }; Spacer(Modifier.height(13.dp)) }
                if (canList) FormPick("목록", lists.map { l ->
                    Opt(l.s("id") ?: "", l.s("name") ?: "", when (l.s("cycle")) { "w" -> "매주 초기화"; "n" -> "반복 안 함"; else -> "매일 초기화" }, tr = false) }, lid) { lid = it }
            }
        }
        if (pickWho) PickList(t("담당자"), whoOpts(boat), who) { v -> pickWho = false; if (v != null) who = v }
        if (pickList) PickList(t("목록"), lists.map { l ->
            Opt(l.s("id") ?: "", l.s("name") ?: "", t(when (l.s("cycle")) { "w" -> "매주 초기화"; "n" -> "반복 안 함"; else -> "매일 초기화" }), tr = false) }, lid) { v ->
            pickList = false; if (v != null) lid = v }
    }
}

// ★ 옛 addCheckList · renameCheckList · delCheckList — 「새 체크리스트」 / 「체크리스트 수정」: 이름 · 반복 · 목록 삭제
private val CK_OPTS = listOf(Triple("d", "매일", "매일 0시에 체크가 초기화됩니다"), Triple("w", "매주", "매주 월요일 0시에 체크가 초기화됩니다"),
    Triple("n", "반복 안 함", "[초기화]를 누를 때까지 체크가 유지됩니다"))

@Composable
private fun ListForm(l: JsonObject, all: List<JsonObject>, lists: List<JsonObject>, isNew: Boolean, onDone: (String?) -> Unit) {
    val scope = rememberCoroutineScope()
    var name by remember(l) { mutableStateOf(l.s("name") ?: "") }
    var cyc by remember(l) { mutableStateOf(l.s("cycle") ?: "d") }
    var err by remember(l) { mutableStateOf<String?>(null) }
    fun del() = scope.launch {
        if (lists.size < 2) { Say.tell(t("마지막 남은 목록은 삭제할 수 없습니다.")); return@launch }
        val its = Logic.ckItems(all, l.s("id") ?: "")
        if (!Say.ask(I18n.tsub("\"{name}\" 목록을 항목 {n}개와 함께 휴지통으로 옮길까요?", mapOf("name" to (l.s("name") ?: ""), "n" to its.size)), ok = t("휴지통으로"))) return@launch
        Store.deleteRec("checkt", "check", l)
        its.forEach { Store.deleteRec("checkt", "check", it) }
        onDone(null)
    }
    // 옛 addCheckList · editCheckList openForm — 화면 전체 쓰기 창(반복은 .fopt 고르기), 맨 아래 [목록 삭제](고칠 때) [취소] [만들기/저장]
    val okGo: () -> Unit = okGo@{
        val v = name.trim()
        if (v.isEmpty()) { err = "목록 이름을 넣어 주세요"; return@okGo }
        Store.put("checkt", JsonObject(l + mapOf("name" to JsonPrimitive(v), "cycle" to JsonPrimitive(cyc))))
        onDone(l.s("id"))
    }
    FullPane(t(if (isNew) "새 체크리스트" else "체크리스트 수정"), { onDone(null) },
        foot = { FormFoot(if (isNew) "만들기" else "저장", okGo, { onDone(null) }, delText = if (!isNew) "목록 삭제" else null, onDel = if (!isNew) ({ del(); Unit }) else null) }) {
        // 옛 #formBody — #formSub · .frow
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 12.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            if (isNew) FormSub("출항 전, 입항 후처럼 상황별로 나눠 두면 찾기 쉽습니다")
            FField("목록 이름", name, { name = it; err = null }, ph = "예: 출항 전 점검", err = err?.let { t(it) } ?: "")
            FoptPick("반복", CK_OPTS.map { (k, n, sub) -> Opt(k, n, sub) }, cyc) { cyc = it }
        }
    }
}

// 옛 .ckchip — 바탕 var(--sf2) · 선 var(--bd) · 알약 · #C4C8CD 12.5px 700 · 안쪽 8×13 · 높이 40↑ · 개수 i(11.5px · 흐리게)
//   .on — 바탕 · 선 var(--acd), 흰 글 · .add — 글 var(--tm), 점선
@Composable
private fun CkChip(name: String, n: String, on: Boolean, add: Boolean, lk: Look, onClick: () -> Unit) {
    val fill = if (on) OldColor.of(0x08131F, lk) else OldColor.of(0x132633, lk)
    val line = if (on) OldColor.of(0x08131F, lk) else OldColor.of(0x1B2E3E, lk)
    val fg = if (on) Color.White else if (add) OldColor.of(0x8AA0B4, lk) else OldColor.of(0xC4C8CD, lk)
    Row(Modifier.heightIn(min = 40.dp).clip(RoundedCornerShape(50)).background(fill)
        .drawBehind {
            val w = 1.dp.toPx()
            drawRoundRect(line, topLeft = androidx.compose.ui.geometry.Offset(w / 2, w / 2),
                size = androidx.compose.ui.geometry.Size(size.width - w, size.height - w),
                cornerRadius = androidx.compose.ui.geometry.CornerRadius(size.height / 2),
                style = androidx.compose.ui.graphics.drawscope.Stroke(w, pathEffect = if (add) androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx())) else null))
        }
        .clickable(onClick = onClick).padding(horizontal = 13.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(name, fontSize = 12.5.sp, fontWeight = FontWeight.Bold, maxLines = 1, color = fg)
        if (n.isNotEmpty()) Text(n, Modifier.alpha(if (on) 0.8f else 0.55f), fontSize = 11.5.sp, fontWeight = FontWeight.Bold, color = fg)
    }
}
