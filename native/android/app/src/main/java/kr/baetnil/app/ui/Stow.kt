package kr.baetnil.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.t
import java.text.Collator
import java.util.Locale

// ★ 적재표 「목록」 — 옛 앱 renderList: 구역 › 수납칸 › 물품(상자면 속 물품을 들여서) · 칸 잃은 물품은 맨 아래 「미배치」.
//   정렬은 옛 앱 SORT_MODES 다섯 가지. 찾기는 이름·비고.
private val SORT_MODES = listOf("name" to "가나다순", "added" to "추가순", "photo" to "사진순", "box" to "상자순", "qty" to "수량순")

internal fun sortItems(l: List<JsonObject>, mode: String): List<JsonObject> {
    val col = Collator.getInstance(Locale.KOREAN)
    val byName = Comparator<JsonObject> { a, b -> col.compare(a.s("name") ?: "", b.s("name") ?: "") }
    val box = compareByDescending<JsonObject> { it.b("box") }
    return when (mode) {
        "added" -> l.sortedByDescending { it.n("id") ?: 0.0 }
        "photo" -> l.sortedWith(compareByDescending<JsonObject> { it.arr("photos").isNotEmpty() }.then(byName))
        "qty" -> l.sortedWith(compareByDescending<JsonObject> { it.s("qty")?.toDoubleOrNull() ?: -1.0 }.then(byName))
        else -> l.sortedWith(box.then(byName))
    }
}

@Composable
fun Stow() {
    val items by Store.recs("items").collectAsState(initial = emptyList())
    val lockers by Store.recs("lockers").collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    var q by remember { mutableStateOf("") }
    var sort by remember { mutableStateOf("name") }
    var sortOpen by remember { mutableStateOf(false) }
    var open by remember { mutableStateOf<String?>(null) }
    var edit by remember { mutableStateOf<JsonObject?>(null) }
    var addTo by remember { mutableStateOf<JsonObject?>(null) }
    // 옛 앱 view — 처음은 「도면」. 단추 글은 갈 곳(도면이면 「목록」, 목록이면 「도면」)
    var view by rememberSaveable { mutableStateOf("map") }

    val lockerOf = lockers.associateBy { it.s("id") }
    val alive = items.map { it.s("id") }.toSet()
    fun kids(id: String?) = items.filter { it.s("parentId") == id && id != null }
    fun path(it: JsonObject): String {
        val l = lockerOf[it.s("lockerId")]
        var p = if (l != null) t(l.s("zone") ?: "") + " · " + t(l.s("label") ?: "") else "?"
        it.s("parentId")?.let { pid -> items.firstOrNull { x -> x.s("id") == pid }?.let { b -> p += " › 📦 " + (b.s("name") ?: "") } }
        return p
    }

    Column(Modifier.fillMaxSize().padding(horizontal = 12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedButton({ view = if (view == "map") "list" else "map" }) { Text(t(if (view == "map") "목록" else "도면")) }
            Box {
                OutlinedButton({ sortOpen = true }) { Text(t(SORT_MODES.first { it.first == sort }.second) + " ▾") }
                DropdownMenu(sortOpen, { sortOpen = false }) {
                    SORT_MODES.forEach { (k, v) -> DropdownMenuItem({ Text(t(v)) }, { sort = k; sortOpen = false }) }
                }
            }
        }
        OutlinedTextField(q, { q = it }, leadingIcon = { Icon(Icons.Outlined.Search, null) },
            placeholder = { Text(t("물품 검색 (이름 또는 비고로 위치 찾기)")) }, singleLine = true,
            modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp))

        if (q.isNotBlank()) {
            val hit = items.filter { (it.s("name") ?: "").contains(q, true) || (it.s("note") ?: "").contains(q, true) }
            LazyColumn {
                items(sortItems(hit, sort), key = { it.s("id")!! }) { it ->
                    ItemRow(it, false, open == it.s("id"), locked, path(it), { open = if (open == it.s("id")) null else it.s("id") }, { edit = it })
                }
            }
            return@Column
        }
        if (view == "map") {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) { StowPlan(lockers, items, locked) }
            return@Column
        }
        if (lockers.isEmpty() && items.isEmpty()) {
            Column(Modifier.padding(top = 24.dp)) {
                Text(t("아직 수납칸이 없습니다"), fontWeight = FontWeight.Bold)
                Text(t("이 배의 도면과 수납칸을 만들면 여기에 표시됩니다."))
            }
            return@Column
        }
        val zones = lockers.mapNotNull { it.s("zone") }.distinct()
        val stray = items.filter { val l = it.s("lockerId"); l == null || lockerOf[l] == null || (it.s("parentId") != null && it.s("parentId") !in alive) }
        LazyColumn(Modifier.fillMaxSize()) {
            zones.forEach { z ->
                val locs = lockers.filter { it.s("zone") == z }
                item(key = "z_$z") {
                    Row(Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 4.dp)) {
                        Text(t(z), fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                        Text(t(if (locs.firstOrNull()?.b("deck2") == true) "2층" else "1층"), fontSize = 12.sp)
                    }
                }
                locs.forEach { l ->
                    val lid = l.s("id")
                    val top = sortItems(items.filter { it.s("lockerId") == lid && it.s("parentId") == null }, sort)
                    item(key = "l_$lid") {
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text("▸ " + t(l.s("label") ?: ""), modifier = Modifier.weight(1f))
                            if (!locked) TextButton({ addTo = l }) { Text("+ " + t("추가")) }
                        }
                        if (top.isEmpty()) Text("—", Modifier.padding(start = 12.dp))
                    }
                    top.forEach { it ->
                        item(key = it.s("id")!!) { ItemRow(it, false, open == it.s("id"), locked, path(it), { open = if (open == it.s("id")) null else it.s("id") }, { edit = it }) }
                        if (it.b("box")) sortItems(kids(it.s("id")), sort).forEach { c ->
                            item(key = c.s("id")!!) { ItemRow(c, true, open == c.s("id"), locked, path(c), { open = if (open == c.s("id")) null else c.s("id") }, { edit = c }) }
                        }
                    }
                }
            }
            if (stray.isNotEmpty()) {
                item(key = "stray") {
                    Text(t("미배치"), fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 14.dp))
                    Text("▸ " + t("수납칸을 찾지 못한 물품"))
                    Text(t("기록은 그대로 있습니다. 도면에서 칸을 만든 뒤 [이동]으로 옮겨 주세요."), fontSize = 12.sp)
                }
                items(sortItems(stray, sort), key = { "s_" + it.s("id") }) { it ->
                    ItemRow(it, false, open == it.s("id"), locked, path(it), { open = if (open == it.s("id")) null else it.s("id") }, { edit = it })
                }
            }
            item { Spacer(Modifier.height(24.dp)); Text(t("전체 {a}개 물품 · {b}개 수납칸").replace("{a}", items.size.toString()).replace("{b}", lockers.size.toString()), fontSize = 12.sp) }
        }
    }

    edit?.let { e -> ItemEdit(e, items, onClose = { edit = null }) }
    addTo?.let { l ->
        val fresh = buildJsonObject {
            put("id", Store.newNumId()); put("lockerId", l["id"]!!); put("locker", l["label"] ?: JsonNull); put("zone", l["zone"] ?: JsonNull)
            put("name", ""); put("qty", "1"); put("unit", ""); put("note", ""); put("min", JsonNull); put("gearId", "")
            put("photos", JsonArray(emptyList())); put("box", false); put("parentId", JsonNull)
        }
        ItemEdit(fresh, items, isNew = true, onClose = { addTo = null })
    }
}

@Composable
internal fun ItemRow(it: JsonObject, child: Boolean, opened: Boolean, locked: Boolean, path: String, onTap: () -> Unit, onEdit: () -> Unit) {
    Column(Modifier.fillMaxWidth().clickable(onClick = onTap).padding(start = if (child) 24.dp else 8.dp, top = 6.dp, bottom = 6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text((if (it.b("box")) "📦 " else "") + (it.s("name")?.ifBlank { null } ?: t("(이름 없음)")), maxLines = 2, overflow = TextOverflow.Ellipsis)
                it.s("note")?.takeIf { n -> n.isNotBlank() }?.let { n -> Text(n, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant) }
            }
            if (!locked) TextButton({ step(it, -1) }) { Text("−") }
            Text((it.s("qty") ?: "") + (it.s("unit") ?: ""))
            if (!locked) TextButton({ step(it, 1) }) { Text("+") }
        }
        if (opened) {
            Text(path, fontSize = 12.sp)
            if (!locked) Row { TextButton(onEdit) { Text(t("수정")) } }
        }
    }
}

// 옛 앱 qtyStep — 숫자가 아닌 수량은 그대로 둔다, 0 아래로 안 간다, 글자로 저장
private fun step(it: JsonObject, d: Int) {
    val n = it.s("qty")?.toDoubleOrNull() ?: return
    val v = maxOf(0.0, n + d)
    val s = if (v % 1.0 == 0.0) v.toLong().toString() else v.toString()
    Store.put("items", JsonObject(it + ("qty" to JsonPrimitive(s))))
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ItemEdit(e: JsonObject, all: List<JsonObject>, isNew: Boolean = false, onClose: () -> Unit) {
    var name by remember { mutableStateOf(e.s("name") ?: "") }
    var qty by remember { mutableStateOf(e.s("qty") ?: "1") }
    var unit by remember { mutableStateOf(e.s("unit") ?: "") }
    var min by remember { mutableStateOf(e.s("min") ?: "") }
    var note by remember { mutableStateOf(e.s("note") ?: "") }
    var box by remember { mutableStateOf(e.b("box")) }
    val inBox = e.s("parentId") != null
    val hasKids = all.any { it.s("parentId") == e.s("id") }
    var err by remember { mutableStateOf<String?>(null) }
    // ★ 사진 — 옛 앱 formPhotos: 고르면 줄여서(resizePhoto) 칸에 둔다. 창고에는 [저장] 때 보낸다 (옛 addItem → storePhotos)
    var photos by remember { mutableStateOf(Photos.strs(e["photos"])) }
    var view by remember { mutableStateOf<Int?>(null) }
    val pk = rememberPicker(true) { files -> resizeEach(files) { u -> photos = photos + u } }
    view?.let { PhotoViewer(photos, it) { view = null } }
    AlertDialog(onDismissRequest = onClose,
        title = { Text(t(if (isNew) "물품 추가" else "수정")) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                OutlinedTextField(name, { name = it }, label = { Text(t("물품명")) }, singleLine = true)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    OutlinedTextField(qty, { qty = it }, label = { Text(t("수량")) }, singleLine = true, modifier = Modifier.weight(1f))
                    OutlinedTextField(unit, { unit = it }, label = { Text(t("단위")) }, singleLine = true, modifier = Modifier.weight(1f))
                }
                OutlinedTextField(min, { min = it }, label = { Text(t("최소 수량")) }, singleLine = true)
                OutlinedTextField(note, { note = it }, label = { Text(t("비고")) })
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    PickBtns(pk)
                }
                if (photos.isEmpty()) Text(t("사진 없음"), fontSize = 12.sp, color = OldColor.of(0x2A4A6A, lookOf(Store.theme.collectAsState().value)))
                else FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    photos.forEachIndexed { i, p -> Thumb(p, 42, { view = i }, { photos = photos.filterIndexed { j, _ -> j != i } }) }
                }
                if (!inBox) Row(verticalAlignment = Alignment.CenterVertically) { Checkbox(box, { box = it }); Text(t("상자")) }
                err?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            }
        },
        confirmButton = {
            TextButton({
                if (name.isBlank()) return@TextButton
                if (!isNew && e.b("box") && !box && hasKids) { err = t("안에 물품이 들어 있는 상자는 일반 물품으로 바꿀 수 없습니다. 내부 물품을 먼저 옮겨 주세요."); return@TextButton }
                val m = min.trim().let { if (it.isEmpty()) JsonNull else JsonPrimitive(maxOf(0.0, it.toDoubleOrNull() ?: 0.0).let { d -> if (d % 1.0 == 0.0) d.toLong() else d }) }
                val body = JsonObject(e + mapOf("name" to JsonPrimitive(name.trim()), "qty" to JsonPrimitive(qty.trim().ifEmpty { "1" }),
                    "unit" to JsonPrimitive(unit.trim()), "min" to m, "note" to JsonPrimitive(note.trim()), "box" to JsonPrimitive(!inBox && box)))
                // ★ 화면은 먼저 닫는다 — 사진 올라가는 동안 손이 묶이면 다음 물품을 못 넣는다 (옛 addItem)
                val my = photos
                Photos.scope.launch {
                    val st = Photos.store(my)
                    if (!st.ok) Say.tell(Photos.shortMsg(st.dropped, "한 물품"), big = true)
                    Store.put("items", JsonObject(body + ("photos" to JsonArray(st.photos.map { JsonPrimitive(it) }))))
                }
                onClose()
            }) { Text(t("저장")) }
        },
        dismissButton = {
            Row {
                if (!isNew) TextButton({ Store.deleteItems(listOf(e.s("id")!!), all); onClose() }) { Text(t("삭제"), color = MaterialTheme.colorScheme.error) }
                TextButton(onClose) { Text(t("취소")) }
            }
        })
}
