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
    val lists = Logic.ckLists(all)
    var sel by remember { mutableStateOf<String?>(null) }
    var editList by remember { mutableStateOf<JsonObject?>(null) }
    var editItem by remember { mutableStateOf<JsonObject?>(null) }
    val cur = lists.firstOrNull { it.s("id") == sel } ?: lists.firstOrNull()
    Column(Modifier.fillMaxSize()) {
        Chips(lists.map { (it.s("id") ?: "") to ((it.s("name") ?: "") + "  " + Logic.ckItems(all, it.s("id")!!).size) } +
            (if (locked) emptyList() else listOf("__add" to "+ 목록")), cur?.s("id") ?: "") { k ->
            if (k == "__add") editList = buildJsonObject { put("id", Store.newId()); put("typ", "list"); put("name", ""); put("cycle", "d") } else sel = k
        }
        if (cur == null) return@Column
        val id = cur.s("id")!!
        val its = Logic.ckItems(all, id).sortedBy { it.s("id") }
        val done = remember(tick, id) { Store.ckDone(id, cur.s("cycle")) }
        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                Text("${its.count { it.s("id") in done }} / ${its.size}", fontSize = 36.sp, fontWeight = FontWeight.Light)
                Text(t(CYCLES.firstOrNull { it.first == cur.s("cycle") }?.second ?: "매일 초기화"), fontSize = 12.sp)
            }
            if (!locked) OutlinedButton({ editList = cur }) { Text(t("목록 수정")) }
            Spacer(Modifier.width(6.dp))
            OutlinedButton({ Store.ckSetDone(id, cur.s("cycle"), emptyList()) }) { Text(t("초기화")) }
        }
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 12.dp), contentPadding = PaddingValues(bottom = 80.dp)) {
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
                    c.s("url")?.ifEmpty { null }?.let { u -> OutlinedButton({ openLink(ctx, u) }) { Text(t("바로가기")) }; Spacer(Modifier.width(4.dp)) }
                    if (!locked) OutlinedButton({ editItem = c }) { Text(t("수정")) }
                }
            }
            if (!locked) item {
                OutlinedButton({ editItem = buildJsonObject { put("id", Store.newId()); put("label", ""); put("url", ""); put("list", id) } },
                    Modifier.fillMaxWidth().padding(top = 8.dp)) { Text("+ " + t("항목")) }
            }
        }
    }
    editList?.let { l ->
        var name by remember(l) { mutableStateOf(l.s("name") ?: "") }
        var cyc by remember(l) { mutableStateOf(l.s("cycle") ?: "d") }
        AlertDialog({ editList = null }, title = { Text(t("목록 수정")) },
            text = { Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(name, { name = it }, label = { Text(t("이름")) }, singleLine = true)
                CYCLES.forEach { (k, v) -> Row(Modifier.clickable { cyc = k }, verticalAlignment = Alignment.CenterVertically) { RadioButton(cyc == k, { cyc = k }); Text(t(v)) } }
            } },
            confirmButton = { TextButton({ if (name.isNotBlank()) { Store.put("checkt", JsonObject(l + mapOf("name" to JsonPrimitive(name.trim()), "cycle" to JsonPrimitive(cyc)))); sel = l.s("id") }; editList = null }) { Text(t("저장")) } },
            dismissButton = { TextButton({ editList = null }) { Text(t("취소")) } })
    }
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
                    singleLine = true, isError = err != null, supportingText = err?.let { e -> @Composable { Text(t(e)) } })
                OutlinedTextField(url, { url = it }, label = { Text(t("링크 (없으면 비워 두세요)")) }, placeholder = { Text("https://") }, singleLine = true)
                if (canWho) Row(Modifier.fillMaxWidth().clickable { pickWho = true }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(t("담당자"), Modifier.weight(1f), fontWeight = FontWeight.SemiBold)
                    Text(if (who.isNotEmpty()) Tasks.ownerName(boat, who) else t("없음"))
                }
                if (canList) Row(Modifier.fillMaxWidth().clickable { pickList = true }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(t("목록"), Modifier.weight(1f), fontWeight = FontWeight.SemiBold)
                    Text(lists.firstOrNull { it.s("id") == lid }?.s("name") ?: "")
                }
                if (!isNew) TextButton({ Store.deleteRec("checkt", "check", c); editItem = null }) { Text(t("항목 삭제"), color = MaterialTheme.colorScheme.error) }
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
