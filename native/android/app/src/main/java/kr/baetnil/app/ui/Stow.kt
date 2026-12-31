package kr.baetnil.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.ui.draw.drawBehind
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.horizontalScroll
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
    val sort by StowMv.sort.collectAsState()
    var sortOpen by remember { mutableStateOf(false) }
    var edit by remember { mutableStateOf<JsonObject?>(null) }
    // 옛 startEdit — 칸이 있는 물품은 그 칸 창을 열어 카드 안에서 고친다. 칸을 못 찾은(미배치) 물품만 작은 창으로 고친다
    fun goEdit(it: JsonObject) { if (lockers.any { l -> l.s("id") == it.s("lockerId") }) StowMv.startEdit(it) else edit = it }
    var addTo by remember { mutableStateOf<JsonObject?>(null) }
    // 옛 앱 view — 처음은 「도면」. 단추 글은 갈 곳(도면이면 「목록」, 목록이면 「도면」). 옮기기 · 도면 보기가 같은 것을 바꾼다
    val view by StowMv.view.collectAsState()
    val mvPick by StowMv.pick.collectAsState()
    val pickOn by StowMv.pickOn.collectAsState()
    val mergeId by StowMv.mergeId.collectAsState()
    val moveId by StowMv.moveId.collectAsState()
    // 옛 MODES — 뒤로 가기는 맨 안쪽 모드부터 끈다 (모드를 모르면 적재표가 통째로 닫힌다)
    androidx.activity.compose.BackHandler(mvPick != null || mergeId != null || moveId != null || pickOn) {
        when {
            mvPick != null -> StowMv.back()
            mergeId != null -> StowMv.mergeId.value = null
            moveId != null -> StowMv.cancel()
            else -> StowMv.pickEnd()
        }
    }

    val lockerOf = lockers.associateBy { it.s("id") }
    val alive = items.map { it.s("id") }.toSet()
    fun kids(id: String?) = items.filter { it.s("parentId") == id && id != null }

    Column(Modifier.fillMaxSize().padding(horizontal = 12.dp)) {
        val lkOn by LkEdit.on.collectAsState()
        val lkWas by LkEdit.wasOn.collectAsState()
        // 옛 #stowTools — 한 줄(사이 8 · 옆으로 밀림) [목록/도면](.tab) [가나다순 ▾](.tab) [선택](.tab.edt) [칸 그리기](.tab.edt)
        Row(Modifier.horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OldFilter(false, { StowMv.toggleView() }, { Text(t(if (view == "map") "목록" else "도면")) })
            Box {
                OldFilter(false, { sortOpen = true }, { Text(t(SORT_MODES.first { it.first == sort }.second) + " ▾") })
                DropdownMenu(sortOpen, { sortOpen = false }) {
                    SORT_MODES.forEach { (k, v) -> DropdownMenuItem({ Text(t(v)) }, { StowMv.sort.value = k; sortOpen = false }) }
                }
            }
            // 옛 #pickTab · #lkEditTab — 편집 중일 때만 (.edt)
            if (!locked) OldFilter(false, { StowMv.pickStart(null) }, { Text(t("선택")) })
            // 옛 #lkEditTab.on — 바탕 #2a5a8a · 글 #dff2ff (.tab.on 보다 앞선다)
            if (!locked && view == "map") OldFilter(lkOn, onBg = 0x2A5A8A, onA = 1.0, onFg = 0xDFF2FF, onClick = {
                // ★ 그리기를 켜면 고르기는 그만둔다. 같은 손가락 끌기를 둘이 나눠 가질 수 없다 (옛 toggleLkEdit)
                if (StowMv.pick.value != null) StowMv.cancel()
                if (lkOn) { LkEdit.clear(); LkEdit.wasOn.value = true }     // 편집을 끝내면 되돌리기 기록도 비운다
                LkEdit.on.value = !lkOn; LkEdit.toolHint.value = false
            }, label = { Text(t(if (lkOn) "그리기 완료" else if (lkWas) "도면 그리기" else "칸 그리기")) })
        }
        if (lkOn && !locked && view == "map") LkTools(lockers, Store.recs("shapes").collectAsState(initial = emptyList()).value)
        var srShow by remember { mutableStateOf(false) }   // 옛 sRes.style.display — 결과를 누르면 닫히고, 글을 고치면 다시 뜬다
        val focusMgr = androidx.compose.ui.platform.LocalFocusManager.current
        OutlinedTextField(q, { q = it; srShow = true }, leadingIcon = { Icon(Icons.Outlined.Search, null) },
            placeholder = { Text(t("물품 검색 (이름 또는 비고로 위치 찾기)")) }, singleLine = true,
            modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp), shape = OldFieldShape, colors = oldFieldColors())
        // 옛 #searchResults 는 도면 · 목록 위에 겹쳐 뜬다 (아래 화면은 그대로)
        Box(Modifier.weight(1f).fillMaxWidth()) {
        Column(Modifier.fillMaxSize()) {
        if (view == "map") {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) { StowPlan(lockers, items, locked) }
            return@Column
        }
        if (lockers.isEmpty()) {
            // 옛 renderList — .emptybox (바탕 .05 · 점선 .14 · 모서리 12 · 안쪽 22×16 · b 15px var(--th) · div 12.5px var(--tx))
            val lk = lookOf(Store.theme.collectAsState().value)
            val dash = OldColor.of(0xFFFFFF, 0.14, lk)
            Column(Modifier.fillMaxWidth().padding(vertical = 6.dp).background(OldColor.of(0xFFFFFF, 0.05, lk), androidx.compose.foundation.shape.RoundedCornerShape(12.dp))
                .drawBehind { drawRoundRect(dash, cornerRadius = androidx.compose.ui.geometry.CornerRadius(12.dp.toPx()),
                    style = androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx(), pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx())))) }
                .padding(horizontal = 16.dp, vertical = 22.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(t("아직 수납칸이 없습니다"), Modifier.padding(bottom = 10.dp), fontSize = 15.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xF1F7FC, lk))
                Text(t("이 배의 도면과 수납칸을 만들면 여기에 표시됩니다."), fontSize = 12.5.sp, lineHeight = 23.sp, color = OldColor.of(0xD6E2EC, lk),
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center)
            }
            return@Column
        }
        val zones = lockers.mapNotNull { it.s("zone") }.distinct()
        // ★ 4.135 — 부모 상자가 없어진 아이도 여기서는 윗줄로 본다. 안 그러면 또 사라진다
        val stray = items.filter { val l = it.s("lockerId"); l == null || lockerOf[l] == null }
        val strayTop = stray.filter { it.s("parentId") == null || it.s("parentId") !in alive }
        LazyColumn(Modifier.fillMaxSize()) {
            zones.forEach { z ->
                val locs = lockers.filter { it.s("zone") == z }
                item(key = "z_$z") { ZoneHead(t(z), t(if (locs.firstOrNull()?.b("deck2") == true) "2층" else "1층")) }
                locs.forEach { l ->
                    val lid = l.s("id")
                    val top = sortItems(items.filter { it.s("lockerId") == lid && it.s("parentId") == null }, sort)
                    item(key = "l_$lid") {
                        // 옛 renderList [+ 추가] — 도면으로 가서 그 칸을 연다
                        LkHead("▸ " + t(l.s("label") ?: ""), l.b("wall")) { StowMv.inBox.value = null; StowMv.open.value = lid; StowMv.view.value = "map" }
                        if (top.isEmpty()) Text("—", Modifier.fillMaxWidth().padding(vertical = 4.dp), color = OldColor.of(0x93AABD, lookOf(Store.theme.collectAsState().value)),
                            fontSize = 12.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                    }
                    top.forEach { it ->
                        item(key = it.s("id")!!) { ListRow(it, false, locked, items) { goEdit(it) } }
                        if (it.b("box")) sortItems(kids(it.s("id")), sort).forEach { c ->
                            item(key = c.s("id")!!) { ListRow(c, true, locked, items) { goEdit(c) } }
                        }
                    }
                }
            }
            if (strayTop.isNotEmpty()) {
                item(key = "stray") {
                    ZoneHead(t("미배치"), kr.baetnil.app.I18n.tsub("{n}개", mapOf("n" to strayTop.size)))
                    LkHead("▸ " + t("수납칸을 찾지 못한 물품"), false, null)
                    Text(t("기록은 그대로 있습니다. 도면에서 칸을 만든 뒤 [이동]으로 옮겨 주세요."), Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                        fontSize = 12.sp, color = OldColor.of(0x93AABD, lookOf(Store.theme.collectAsState().value)))
                }
                sortItems(strayTop, sort).forEach { it ->
                    item(key = "s_" + it.s("id")) { ListRow(it, false, locked, items) { goEdit(it) } }
                    if (it.b("box")) sortItems(kids(it.s("id")), sort).forEach { c ->
                        item(key = "s_" + c.s("id")) { ListRow(c, true, locked, items) { goEdit(c) } }
                    }
                }
            }
            item { Spacer(Modifier.height(24.dp)); Text(t("전체 {a}개 물품 · {b}개 수납칸").replace("{a}", items.size.toString()).replace("{b}", lockers.size.toString()), fontSize = 11.sp, color = OldColor.of(0x93AABD, lookOf(Store.theme.value))) }   // 옛 .pf 11px #93AABD
        }
    }
        if (srShow && q.isNotBlank()) {
            SearchResults(q, items, lockers) { it -> srShow = false; focusMgr.clearFocus(); StowMv.goToItem(it, items) }
        }
        }
    }

    // ★ 칸을 못 찾은 물품 고치기 — 옛 startEdit 은 그 물품 카드 안에 .pform(옛 #panel 칸)을 연다. 같은 칸(PForm incard)을 띄운다 (아이폰과 같다)
    edit?.let { e ->
        FullPane(t("물품 수정 (아래에서 사진 추가 가능)"), { edit = null }) {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp)) { PForm(e, items, isNew = false, incard = true) { edit = null } }
        }
    }
    // 옛 #panel 은 도면 · 목록 어디서나 뜬다 — 목록 화면에서 연 칸 창 (도면 화면은 StowPlan 이 띄운다)
    val listOpen by StowMv.open.collectAsState()
    if (view != "map") listOpen?.let { id -> lockers.firstOrNull { it.s("id") == id }?.let { l ->
        LockerPanel(l, items, lockers, locked) { StowMv.open.value = null; StowMv.inBox.value = null } } }
    addTo?.let { l ->
        val fresh = buildJsonObject {
            put("id", Store.newNumId()); put("lockerId", l["id"]!!); put("locker", l["label"] ?: JsonNull); put("zone", l["zone"] ?: JsonNull)
            put("name", ""); put("qty", "1"); put("unit", ""); put("note", ""); put("min", JsonNull); put("gearId", "")
            put("photos", JsonArray(emptyList())); put("box", false); put("parentId", JsonNull)
        }
        ItemEdit(fresh, items, isNew = true, onClose = { addTo = null })
    }
}

// 옛 rowHTML — 목록 한 줄: 📷 · 이름(└ 상자 속 · 📦 상자) · ×수량(최소 밑이면 빨강·노랑) · 비고 · [이동][수정][✕]
//   잠그면 [이동][수정][✕] 는 감춘다 (body.locked .pm .pe .pd)
@Composable
private fun ListRow(it: JsonObject, child: Boolean, locked: Boolean, items: List<JsonObject>, onEdit: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val photos = Photos.strs(it["photos"])
    var view by remember { mutableStateOf<Int?>(null) }
    view?.let { i -> PhotoViewer(photos, i) { view = null } }
    val low = Logic.stockLow(listOf(it)).firstOrNull()
    Row(Modifier.fillMaxWidth().padding(start = if (child) 18.dp else 0.dp, top = 3.dp, bottom = 3.dp), verticalAlignment = Alignment.CenterVertically) {
        if (photos.isNotEmpty()) Text("📷" + (if (photos.size > 1) photos.size.toString() else ""), Modifier.clickable { view = 0 }.padding(end = 3.dp))
        Text((if (child) "└ " else "") + (if (it.b("box")) "📦 " else "") + (it.s("name")?.ifBlank { null } ?: t("(이름 없음)")),
            Modifier.weight(1f), maxLines = 2, overflow = TextOverflow.Ellipsis,
            color = when { it.b("box") -> OldColor.of(0xE8C890, look); child -> OldColor.of(0xA8C0D8, look); else -> OldColor.of(0xC0D8F0, look) })
        Text("×" + (it.s("qty") ?: "") + (it.s("unit") ?: ""), Modifier.padding(horizontal = 6.dp), color = OldColor.of(0x7AEFAA, look))
        if (low != null) Text(if (low.have == 0.0) t("없음") else kr.baetnil.app.I18n.tsub("최소 {n}", mapOf("n" to fmtN(low.need) + (it.s("unit") ?: ""))),
            Modifier.padding(end = 4.dp), fontWeight = FontWeight.Bold, color = OldColor.of(if (low.have == 0.0) 0xF05B52 else 0xE8B33C, look))
        it.s("note")?.takeIf { n -> n.isNotBlank() }?.let { n -> Text(n, Modifier.weight(0.8f), fontSize = 11.sp, color = OldColor.of(0x7A98B0, look), maxLines = 2, overflow = TextOverflow.Ellipsis) }
        if (!locked) {
            TextButton({ StowMv.listMove(it) }, contentPadding = PaddingValues(horizontal = 6.dp)) { Text(t("이동"), fontSize = 12.sp, color = OldColor.of(0x7FD1AC, look)) }
            TextButton(onEdit, contentPadding = PaddingValues(horizontal = 6.dp)) { Text(t("수정"), fontSize = 12.sp, color = OldColor.of(0x9CC6E8, look)) }
            // 옛 deleteItem — 묻지 않고 휴지통으로 (휴지통에서 되살린다)
            TextButton({ Store.deleteItems(listOf(it.s("id")!!), items) }, contentPadding = PaddingValues(horizontal = 6.dp)) { Text("✕", fontSize = 12.sp, color = OldColor.of(0xDD8078, look)) }
        }
    }
}
private fun fmtN(d: Double) = if (d % 1.0 == 0.0) d.toLong().toString() else d.toString()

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
        title = { Text(t(if (isNew) "물품 추가" else "물품 수정 (아래에서 사진 추가 가능)")) },   // 옛 startEdit · formTitle
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                OutlinedTextField(name, { name = it }, label = { Text(t("물품명")) }, singleLine = true, shape = OldFieldShape, colors = oldFieldColors())
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    OutlinedTextField(qty, { qty = it }, label = { Text(t("수량")) }, singleLine = true, modifier = Modifier.weight(1f), shape = OldFieldShape, colors = oldFieldColors())
                    OutlinedTextField(unit, { unit = it }, label = { Text(t("단위")) }, singleLine = true, modifier = Modifier.weight(1f), shape = OldFieldShape, colors = oldFieldColors())
                }
                OutlinedTextField(min, { min = it }, label = { Text(t("최소 수량")) }, singleLine = true, shape = OldFieldShape, colors = oldFieldColors())
                OutlinedTextField(note, { note = it }, label = { Text(t("비고")) }, shape = OldFieldShape, colors = oldFieldColors())
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    PickBtns(pk)
                }
                if (photos.isEmpty()) Text(t("사진 없음"), fontSize = 11.sp, color = OldColor.of(0x2A4A6A, lookOf(Store.theme.collectAsState().value)))
                else FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    photos.forEachIndexed { i, p -> Thumb(p, 42, { view = i }, { photos = photos.filterIndexed { j, _ -> j != i } }) }
                }
                if (!inBox) Row(verticalAlignment = Alignment.CenterVertically) { Checkbox(box, { box = it }); Text(t("📦 상자/공구함 (안에 물품 추가 가능)")) }     // 옛 #boxChkWrap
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
            }) { Text(t(if (isNew) "+ 추가" else "수정 완료")) }
        },
        dismissButton = {
            Row {
                if (!isNew) TextButton({ Store.deleteItems(listOf(e.s("id")!!), all); onClose() }) { Text(t("삭제"), color = MaterialTheme.colorScheme.error) }
                TextButton(onClose) { Text(t("취소")) }
            }
        })
}

/** 옛 .zh — 12px 700 #6aa8cc · 글자 사이 1px · 아래 선 #1e3a5a · 아래 5 · 밖 6, .fl 10px #93AABD */
@Composable
private fun ZoneHead(name: String, fl: String) {
    val look = lookOf(Store.theme.collectAsState().value)
    val c = OldColor.of(0x1E3A5A, look)
    Row(Modifier.fillMaxWidth().padding(top = 14.dp).drawBehind { drawLine(c, androidx.compose.ui.geometry.Offset(0f, size.height), androidx.compose.ui.geometry.Offset(size.width, size.height), 1.dp.toPx()) }
        .padding(bottom = 5.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(name, Modifier.weight(1f), fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp, color = OldColor.of(0x6AA8CC, look))
        Text(fl, fontSize = 10.sp, color = OldColor.of(0x93AABD, look))
    }
    Spacer(Modifier.height(6.dp))
}
/** 옛 .lkh — 12px, .lbl #8ac0e8 (벽 칸 .w #d8b878), 단추 바탕 없음 #93AABD 12px */
@Composable
private fun LkHead(label: String, wall: Boolean, onAdd: (() -> Unit)?) {
    val look = lookOf(Store.theme.collectAsState().value)
    Row(Modifier.fillMaxWidth().padding(bottom = 2.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(if (wall) 0xD8B878 else 0x8AC0E8, look))
        if (onAdd != null) Text("+ " + t("추가"), Modifier.clickable(onClick = onAdd).padding(horizontal = 6.dp, vertical = 8.dp), fontSize = 12.sp, color = OldColor.of(0x93AABD, look))
    }
}
