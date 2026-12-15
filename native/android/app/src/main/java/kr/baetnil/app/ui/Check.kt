package kr.baetnil.app.ui

import androidx.compose.foundation.clickable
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
    editItem?.let { c ->
        var label by remember(c) { mutableStateOf(c.s("label") ?: "") }
        val isNew = all.none { it.s("id") == c.s("id") }
        AlertDialog({ editItem = null }, title = { Text(t("수정")) },
            text = { OutlinedTextField(label, { label = it }, singleLine = true) },
            confirmButton = { TextButton({ if (label.isNotBlank()) Store.put("checkt", JsonObject(c + ("label" to JsonPrimitive(label.trim())))); editItem = null }) { Text(t("저장")) } },
            dismissButton = { Row {
                if (!isNew) TextButton({ Store.deleteRec("checkt", "check", c); editItem = null }) { Text(t("삭제"), color = MaterialTheme.colorScheme.error) }
                TextButton({ editItem = null }) { Text(t("취소")) }
            } })
    }
}
