package kr.baetnil.app.ui

import androidx.compose.foundation.clickable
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
        Chips(lists.map { (it.s("id") ?: "") to ((it.s("name") ?: "") + "  " + Logic.ckItems(all, it.s("id")!!).size) } +
            (if (orph.isNotEmpty()) listOf("__orphan" to (t("미분류") + "  " + orph.size)) else emptyList()) +
            (if (locked) emptyList() else listOf("__add" to "+ 목록")), cur?.s("id") ?: "") { k ->
            if (k == "__add") editList = buildJsonObject { put("id", Store.newId()); put("typ", "list"); put("name", ""); put("cycle", "d") } else pick(k)
        }
        if (cur == null) { Text(t("목록이 없습니다."), Modifier.fillMaxWidth().padding(24.dp), color = MaterialTheme.colorScheme.onSurfaceVariant); return@Column }
        val id = cur.s("id")!!
        val its = (if (isOrph) orph else Logic.ckItems(all, id)).sortedBy { it.s("id") }
        val done = remember(tick, id) { Store.ckDone(id, cur.s("cycle")) }
        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                Text("${its.count { it.s("id") in done }} / ${its.size}", fontSize = 36.sp, fontWeight = FontWeight.Light)
                Text(t(CYCLES.firstOrNull { it.first == cur.s("cycle") }?.second ?: "매일 초기화"), fontSize = 12.sp)
            }
            if (!locked && !isOrph) PlainButton({ editList = cur }) { Text(t("목록 수정")) }
            Spacer(Modifier.width(6.dp))
            PlainButton({ Store.ckSetDone(id, cur.s("cycle"), emptyList()) }) { Text(t("초기화")) }
        }
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 12.dp), contentPadding = PaddingValues(bottom = 80.dp)) {
            if (its.isEmpty()) item {
                Text(t(if (isOrph) "미분류 항목이 없습니다." else "항목이 없습니다. 아래에서 추가해 주세요."), Modifier.fillMaxWidth().padding(vertical = 18.dp),
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            items(its, key = { it.s("id")!! }) { c ->
                val on = c.s("id") in done
                Row(Modifier.fillMaxWidth().clickable {
                    Store.ckSetDone(id, cur.s("cycle"), if (on) done - c.s("id")!! else done + c.s("id")!!)
                }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(on, null)
                    Text(c.s("label") ?: "", Modifier.weight(1f))
                    // 옛 앱 renderCheck — 담당자가 있으면 이름 칩 (whochip)
                    c.s("who")?.ifEmpty { null }?.let { OChip(Tasks.ownerName(boat, it)) }
                    // 옛 .cklink — 링크를 넣어 둔 항목은 「바로가기」 (밖의 브라우저로 연다)
                    c.s("url")?.ifEmpty { null }?.let { u -> PlainButton({ openLink(ctx, u) }) { Text(t("바로가기")) }; Spacer(Modifier.width(4.dp)) }
                    if (!locked) PlainButton({ editItem = c }) { Text(t("수정")) }
                }
            }
            if (!locked && !isOrph) item {
                PlainButton({ editItem = buildJsonObject { put("id", Store.newId()); put("label", ""); put("url", ""); put("list", id) } },
                    Modifier.fillMaxWidth().padding(top = 8.dp)) { Text(t("+ 항목 추가")) }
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
        AlertDialog({ editItem = null }, title = { Text(t(if (isNew) "점검 항목 추가" else "점검 항목 수정")) },
            text = { Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (isNew) Text(t("링크를 넣어 두면 항목에서 바로 열 수 있습니다"), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                OutlinedTextField(label, { label = it; err = null }, label = { Text(t("점검 항목")) }, placeholder = { Text(t("예: 연료 잔량 확인")) },
                    singleLine = true, isError = err != null, supportingText = err?.let { e -> @Composable { Text(t(e)) } }, shape = OldFieldShape, colors = oldFieldColors())
                OutlinedTextField(url, { url = it }, label = { Text(t("링크 (없으면 비워 두세요)")) }, placeholder = { Text("https://") }, singleLine = true, shape = OldFieldShape, colors = oldFieldColors())
                if (canWho) Row(Modifier.fillMaxWidth().clickable { pickWho = true }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(t("담당자"), Modifier.weight(1f), fontWeight = FontWeight.SemiBold)
                    Text(if (who.isNotEmpty()) Tasks.ownerName(boat, who) else t("없음"))
                }
                if (canList) Row(Modifier.fillMaxWidth().clickable { pickList = true }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(t("목록"), Modifier.weight(1f), fontWeight = FontWeight.SemiBold)
                    Text(lists.firstOrNull { it.s("id") == lid }?.s("name") ?: "")
                }
                if (!isNew) TextButton({
                    // 옛 delCheckItem — 휴지통으로 옮길지 묻는다
                    scope.launch {
                        if (Say.ask(I18n.tsub("\"{name}\" 항목을 휴지통으로 옮길까요?", mapOf("name" to (c.s("label") ?: ""))), ok = t("휴지통으로"))) { Store.deleteRec("checkt", "check", c); editItem = null }
                    }
                }) { Text(t("항목 삭제"), color = MaterialTheme.colorScheme.error) }
            } },
            confirmButton = { TextButton({
                val l = label.trim()
                if (l.isEmpty()) { err = "점검 항목을 입력해 주세요"; return@TextButton }
                var o = JsonObject(c + mapOf("label" to JsonPrimitive(l), "url" to JsonPrimitive(url.trim())))
                // 옛 assignTask — 이 배의 구성원에게만 맡길 수 있다
                if (canWho && who != (c.s("who") ?: "")) o = Tasks.assign(boat, o, who) ?: return@TextButton
                if (canList && lists.any { it.s("id") == lid }) o = JsonObject(o + ("list" to JsonPrimitive(lid)))
                Store.put("checkt", o); editItem = null
            }) { Text(t(if (isNew) "추가" else "저장")) } },
            dismissButton = { TextButton({ editItem = null }) { Text(t("취소")) } })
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
    AlertDialog({ onDone(null) }, title = { Text(t(if (isNew) "새 체크리스트" else "체크리스트 수정")) },
        text = { Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (isNew) Text(t("출항 전, 입항 후처럼 상황별로 나눠 두면 찾기 쉽습니다"), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            OutlinedTextField(name, { name = it; err = null }, label = { Text(t("목록 이름")) }, placeholder = { Text(t("예: 출항 전 점검")) }, singleLine = true,
                isError = err != null, supportingText = err?.let { e -> @Composable { Text(t(e)) } }, textStyle = LocalTextStyle.current.copy(fontSize = 16.sp), shape = OldFieldShape, colors = oldFieldColors())
            Text(t("반복"), fontWeight = FontWeight.SemiBold)
            CK_OPTS.forEach { (k, n, sub) ->
                Row(Modifier.fillMaxWidth().clickable { cyc = k }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    RadioButton(cyc == k, { cyc = k })
                    Column { Text(t(n), fontSize = 16.sp); Text(t(sub), fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant) }
                }
            }
            if (!isNew) TextButton({ del() }) { Text(t("목록 삭제"), color = MaterialTheme.colorScheme.error) }
        } },
        confirmButton = { TextButton({
            val v = name.trim()
            if (v.isEmpty()) { err = "목록 이름을 넣어 주세요"; return@TextButton }
            Store.put("checkt", JsonObject(l + mapOf("name" to JsonPrimitive(v), "cycle" to JsonPrimitive(cyc))))
            onDone(l.s("id"))
        }) { Text(t(if (isNew) "만들기" else "저장")) } },
        dismissButton = { TextButton({ onDone(null) }) { Text(t("취소")) } })
}
