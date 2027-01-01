package kr.baetnil.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 검수 7 — 물품 옮기기 · 합치기 · 고르기 (옛 앱 itemTap · itemCardHTML · itemMenu · mvFromMap · mvHit · mvAskBox · mvDo ·
//   listMove · renderMoveSub · doMove · showItemOnMap · toggleMerge · doMerge · pickStart · pickMove · pickMerge · itemDropAsk 그대로)
//   적재표의 상태는 옛 앱처럼 한 곳에 둔다 — 도면 · 목록 · 칸 차림이 같은 것을 본다.
object StowMv {
    val view = MutableStateFlow("map")               // 옛 view — 도면(map) · 목록(list)
    val open = MutableStateFlow<String?>(null)       // 옛 selected + panel open — 열어 둔 칸
    val inBox = MutableStateFlow<String?>(null)      // 옛 inBox — 칸 차림에서 들어가 본 상자
    val pick = MutableStateFlow<String?>(null)       // 옛 mvPick — 도면에서 넣을 칸을 고르는 중인 물품
    val moveId = MutableStateFlow<String?>(null)     // 옛 moveId — 칸 차림에서 이름으로 옮기는 중
    val mergeId = MutableStateFlow<String?>(null)    // 옛 mergeId
    val pickOn = MutableStateFlow(false)             // 옛 pickOn — 선택 모드
    val sort = MutableStateFlow("name")              // 옛 sortMode — 목록과 칸 차림이 같은 줄 세우기를 쓴다 (sortMenu → renderPanelItems · renderList)
    val pickSet = MutableStateFlow<List<String>>(emptyList())   // 고른 차례대로 (합치기는 맨 처음 것이 남는다)
    val focus = MutableStateFlow<Pair<String, Long>?>(null)    // 옛 mapFocusLocker — 확대할 칸
    val hl = MutableStateFlow<String?>(null)          // 옛 hlId — 검색에서 고른 물품을 칸 차림에서 2.5초 노랗게
    val editReq = MutableStateFlow<String?>(null)     // 옛 startEdit — 칸 창을 열면서 이 물품을 카드 안에서 고친다
    private var seq = 0L
    // 옛 mvBack온자리 — 도면에서 고르기 전에 있던 자리 (뒤로 가면 그 자리로)
    private var backView: String? = null; private var backOpen: String? = null; private var backBox: String? = null

    private fun find(items: List<JsonObject>, id: String?) = id?.let { i -> items.firstOrNull { it.s("id") == i } }
    fun focusOn(lid: String) { focus.value = lid to ++seq }
    fun nameOf(it: JsonObject?) = it?.s("name")?.ifBlank { null } ?: t("물품@@하나")

    // 옛 showItemOnMap — 목록을 닫고 도면으로 나가서 그 칸을 확대한다
    fun showOnMap(it: JsonObject, items: List<JsonObject>) {
        val lk = it.s("lockerId") ?: it.s("parentId")?.let { p -> find(items, p)?.s("lockerId") }
        if (lk == null) { Say.tell(t("이 물품은 아직 수납칸에 넣지 않았습니다")); return }
        open.value = null; inBox.value = null
        view.value = "map"; focusOn(lk)
    }

    // 옛 goToItem — 검색 결과를 누르면: 결과를 닫고 도면으로, 그 칸(상자면 상자 속)을 열고 그 물품을 2.5초 표시
    fun goToItem(it: JsonObject, items: List<JsonObject>) {
        view.value = "map"
        val p = it.s("parentId")?.let { pid -> find(items, pid) }
        if (p != null) { inBox.value = p.s("id"); open.value = p.s("lockerId") } else { inBox.value = null; open.value = it.s("lockerId") }
        val id = it.s("id"); hl.value = id
        Photos.scope.launch { kotlinx.coroutines.delay(2500); if (hl.value == id) hl.value = null }
    }
    // 옛 startEdit — 칸 창(#panel)을 열고 그 물품 카드 안에 물품 칸을 연다. 화면(도면 · 목록)은 그대로 둔다
    fun startEdit(it: JsonObject) {
        inBox.value = it.s("parentId"); editReq.value = it.s("id"); open.value = it.s("lockerId")
    }
    // 옛 toggleView — 목록으로 가면 도면이 없으니 고르기도 그만두고 칸 차림도 닫는다
    fun toggleView() {
        if (view.value == "map") { cancel(); open.value = null; inBox.value = null; view.value = "list" } else view.value = "map"
    }
    // 옛 mvFromMap — 도면에서 고르기 시작
    fun fromMap(id: String, items: List<JsonObject>, lockers: List<JsonObject>) {
        if (find(items, id) == null) return
        if (lockers.isEmpty()) { Say.tell(t("도면에 수납칸이 아직 없습니다.\n\n[도면 그리기]로 칸을 먼저 만들어 주세요."), big = true); return }
        moveId.value = id; mergeId.value = null; pick.value = id
        backView = view.value; backOpen = open.value; backBox = inBox.value
        view.value = "map"; open.value = null
    }
    // 옛 mvCancel — 목록 쪽 이동도 같이 끈다 (한쪽만 꺼지면 다시 갇힌다)
    fun cancel() { pick.value = null; moveId.value = null }
    // 옛 MODES mvpick off — 뒤로 가기는 고르기를 끄고 왔던 자리로
    fun back() {
        cancel()
        val v = backView ?: return
        view.value = v; open.value = backOpen; inBox.value = backBox
        backView = null; backOpen = null; backBox = null
    }
    // 옛 mvHit — 칸을 눌렀다. 상자가 있는 칸이면 어디에 넣을지 물어야 하니 상자 목록을 돌려준다
    fun hit(lid: String, items: List<JsonObject>, lockers: List<JsonObject>): List<JsonObject>? {
        val it = find(items, pick.value) ?: run { cancel(); return null }
        if (lockers.none { it.s("id") == lid }) { cancel(); return null }
        if (it.s("parentId") == null && it.s("lockerId") == lid) {
            Say.tell(I18n.tsub("이미 이 칸에 있습니다 — {name}", mapOf("name" to nameOf(it)))); return null
        }
        val boxes = if (it.b("box")) emptyList() else items.filter { b -> b.b("box") && b.s("lockerId") == lid && b.s("id") != it.s("id") }
        if (boxes.isNotEmpty()) return boxes
        mvDo("L:$lid", lid, items, lockers); return null
    }
    // 옛 mvDo — 실제로 옮기고 그 칸을 보여 준다
    fun mvDo(v: String, lid: String, items: List<JsonObject>, lockers: List<JsonObject>) {
        val id = pick.value ?: return
        moveId.value = id
        val l = doMove(v, items, lockers)
        cancel(); backView = null
        focusOn(lid)
        find(items, id)?.let { Say.snack(I18n.tsub("{name} → {locker}", mapOf("name" to nameOf(it), "locker" to (l?.s("label") ?: "")))) }
    }
    // 옛 doMove — 옮기기는 이 한 곳에서만 한다. 상자를 옮기면 안의 것도 같이
    fun doMove(v: String, items: List<JsonObject>, lockers: List<JsonObject>): JsonObject? {
        val it = find(items, moveId.value) ?: run { moveId.value = null; return null }
        val lockerId: String; var parent: JsonElement = JsonNull
        if (v.startsWith("B:")) {
            val b = find(items, v.drop(2)) ?: run { moveId.value = null; return null }
            lockerId = b.s("lockerId") ?: run { moveId.value = null; return null }; parent = b["id"] ?: JsonNull
        } else lockerId = v.drop(2)
        val l = lockers.firstOrNull { x -> x.s("id") == lockerId } ?: run { moveId.value = null; return null }
        val at = mapOf("lockerId" to (l["id"] ?: JsonNull), "zone" to (l["zone"] ?: JsonNull), "locker" to (l["label"] ?: JsonNull))
        val movedBox = it.b("box")
        items.forEach { i ->
            if (i.s("id") == it.s("id")) Store.put("items", JsonObject(i + at + ("parentId" to parent)))
            else if (movedBox && i.s("parentId") == it.s("id")) Store.put("items", JsonObject(i + at))
        }
        moveId.value = null
        return l
    }
    // 옛 listMove — 목록에서 [이동] : 도면으로 가서 그 칸 차림을 열고 이름으로 고르게 한다
    fun listMove(it: JsonObject) {
        view.value = "map"
        inBox.value = it.s("parentId")
        open.value = it.s("lockerId")
        mergeId.value = null; moveId.value = it.s("id")
    }

    // ── 합치기 (옛 toggleMerge) — 합칠 것이 없으면 칸을 안 연다. 한마디 하고 끝낸다
    fun toggleMerge(it: JsonObject, items: List<JsonObject>) {
        moveId.value = null
        if (mergeId.value == it.s("id")) { mergeId.value = null; return }
        if (same(it, items).isEmpty()) {
            mergeId.value = null
            Say.tell(I18n.tsub("다른 위치에 같은 이름(\"{name}\")의 물품이 없습니다.", mapOf("name" to (it.s("name")?.ifBlank { null } ?: t("(이름 없음)")))))
            return
        }
        mergeId.value = it.s("id")
    }
    // 옛 norm — 앞뒤 빈칸 · 대소문자 무시
    private fun norm(s: String?) = (s ?: "").trim().lowercase().replace(Regex("\\s+"), " ")
    fun same(it: JsonObject, items: List<JsonObject>) = items.filter { o -> o.s("id") != it.s("id") && !o.b("box") && norm(o.s("name")) == norm(it.s("name")) }
    // 옛 doMerge · pickMerge 의 셈 — 수량은 숫자 · 단위가 같으면 더하고, 아니면 「+」 로 잇는다. 사진은 모두, 비고는 겹치지 않게
    fun merge(tgt: JsonObject, srcs: List<JsonObject>, all: List<JsonObject>) {
        if (srcs.isEmpty()) return
        fun num(x: JsonObject) = x.s("qty")?.trim()?.toDoubleOrNull()
        var total = num(tgt) ?: 0.0; var numeric = num(tgt) != null
        srcs.forEach { s -> val n = num(s); if (n == null) numeric = false else total += n }
        val units = (listOf(tgt) + srcs).map { it.s("unit") ?: "" }.toSet()
        val fmt = { d: Double -> if (d % 1.0 == 0.0) d.toLong().toString() else d.toString() }
        val qty = if (numeric && units.size == 1) fmt(total) else (listOf(tgt) + srcs).joinToString("+") { (it.s("qty") ?: "") + (it.s("unit") ?: "") }
        val unit = if (numeric && units.size == 1) tgt.s("unit") ?: "" else ""
        val photos = (listOf(tgt) + srcs).flatMap { Photos.strs(it["photos"]) }
        val note = (listOf(tgt) + srcs).mapNotNull { it.s("note")?.takeIf { n -> n.isNotBlank() } }.distinct().joinToString(" / ")
        Store.put("items", JsonObject(tgt + mapOf("qty" to JsonPrimitive(qty), "unit" to JsonPrimitive(unit),
            "photos" to JsonArray(photos.map { JsonPrimitive(it) }), "note" to JsonPrimitive(note))))
        // 합쳐진 것은 사라진다 (휴지통으로 가지 않는다 — 옛 앱 그대로)
        Store.dropItems(srcs.mapNotNull { it.s("id") })
        Say.tell(I18n.tsub("합치기 완료: {n}곳 → {name} (수량 {qty}, 사진 {p}장)",
            mapOf("n" to srcs.size, "name" to (tgt.s("name") ?: ""), "qty" to qty + unit, "p" to photos.size)), kind = "good")
    }

    // ── 고르기 (옛 pickStart · pickToggle · pickEnd)
    fun pickStart(id: String?) { pickOn.value = true; pickSet.value = listOfNotNull(id); moveId.value = null; mergeId.value = null }
    fun pickToggle(id: String) { pickSet.value = if (id in pickSet.value) pickSet.value - id else pickSet.value + id }
    fun pickEnd() { pickOn.value = false; pickSet.value = emptyList() }

    // 옛 itemDropAsk — 휴지통으로. 지운 그 자리에 되돌릴 길을 둔다
    suspend fun dropAsk(ids: List<String>, items: List<JsonObject>) {
        val list = ids.mapNotNull { find(items, it) }
        if (list.isEmpty()) return
        val nm = if (list.size == 1) list[0].s("name")?.ifBlank { null } ?: t("(이름 없음)") else I18n.tsub("{n}개", mapOf("n" to list.size))
        if (!Say.ask(I18n.tsub("{name} 을(를) 휴지통으로 이동합니다.", mapOf("name" to nm)) + "\n\n" + t("휴지통에서 복원할 수 있습니다."), ok = t("삭제"), warn = true)) return
        val ids2 = list.mapNotNull { it.s("id") }
        val kids = items.filter { it.s("parentId") in ids2 }
        Store.deleteItems(ids2, items)
        if (pickOn.value) pickEnd()
        val now = System.currentTimeMillis()
        val gone = (list + kids).map { JsonObject(it + ("_delAt" to JsonPrimitive(now))) }
        Say.snack(t("휴지통으로 옮겼습니다"), "good", t("되돌리기")) {
            gone.filter { g -> g.s("id") in ids2 }.forEach { g -> Store.restoreItem(g, gone, items) }
        }
    }

    // 옛 pickMove — 여러 개를 한 칸으로. 옮기기 전 자리를 적어 두고 되돌리기를 단다
    suspend fun pickMove(items: List<JsonObject>, lockers: List<JsonObject>) {
        val ids = pickSet.value
        if (ids.isEmpty()) { Say.tell(t("옮길 물품을 먼저 선택해 주세요.")); return }
        val zones = lockers.mapNotNull { it.s("zone") }.distinct()
        val z = Say.choose(t("구역 선택"), zones.map { Say.Btn(t(it), it) } + Say.Btn(t("취소"), null)) ?: return
        val cells = lockers.filter { it.s("zone") == z }
        if (cells.isEmpty()) return
        val lid = Say.choose(t(z), cells.map { Say.Btn(t(it.s("label") ?: ""), it.s("id")) } + Say.Btn(t("취소"), null)) ?: return
        val l = lockers.firstOrNull { it.s("id") == lid } ?: return
        val boxes = ids.filter { i -> find(items, i)?.b("box") == true }.toSet()
        val at = mapOf("lockerId" to (l["id"] ?: JsonNull), "zone" to (l["zone"] ?: JsonNull), "locker" to (l["label"] ?: JsonNull))
        val before = items.filter { it.s("id") in ids || it.s("parentId") in boxes }
        before.forEach { i ->
            if (i.s("id") in ids) Store.put("items", JsonObject(i + at + ("parentId" to JsonNull)))
            else Store.put("items", JsonObject(i + at))
        }
        pickEnd()
        Say.snack(I18n.tsub("{n}개를 {name}으로 옮겼습니다.", mapOf("n" to ids.size, "name" to (l.s("label") ?: ""))), "good", t("되돌리기")) {
            // 되돌린 것은 목록이 눈앞에서 도로 바뀌는 것으로 보인다 — 또 알림을 띄우지 않는다
            // 지금 기록을 읽는 것은 기다림이 든다 — 알림 단추 안에서는 따로 돌린다
            Photos.scope.launch {
                before.forEach { o ->
                    val now = Store.itemNow(o.s("id")) ?: return@forEach
                    Store.put("items", JsonObject(now + listOf("lockerId", "zone", "locker", "parentId").associateWith { k -> o[k] ?: JsonNull }))
                }
            }
        }
    }
    // 옛 pickMerge — 남는 것은 맨 처음 고른 것이다. 어느 것이 남는지 먼저 말한다
    suspend fun pickMerge(items: List<JsonObject>) {
        val list = pickSet.value.mapNotNull { find(items, it) }.filter { !it.b("box") }
        if (list.size < 2) { Say.tell(t("합치려면 두 개 이상 선택해 주세요.")); return }
        val tgt = list[0]
        if (!Say.ask(I18n.tsub("{n}개를 「{name}」 하나로 합칩니다.", mapOf("n" to list.size, "name" to (tgt.s("name")?.ifBlank { null } ?: t("(이름 없음)")))) +
                "\n\n" + t("수량은 더해지고 사진은 모두 남습니다."), ok = t("합치기"))) return
        merge(tgt, list.drop(1), items)
        pickEnd()
    }

    // 옛 itemMenu — 누르기 전에 차림표에 몇 개인지 적는다. 없어도 단추는 안 감춘다 (누르면 왜 안 되는지 말해 준다)
    suspend fun menu(it: JsonObject, items: List<JsonObject>, lockers: List<JsonObject>, locked: Boolean) {
        if (locked) return
        val n = same(it, items).size
        val mergeName = t("합치기") + " · " + (if (n > 0) I18n.tsub("같은 이름 {n}개", mapOf("n" to n)) else t("같은 이름 없음"))
        val moveName = t("이동") + (if (lockers.isNotEmpty()) "" else " · " + t("수납칸 없음"))
        val id = it.s("id") ?: return
        when (Say.choose(it.s("name")?.ifBlank { null } ?: t("(이름 없음)"), listOf(
            Say.Btn(moveName, "move"), Say.Btn(mergeName, "merge"), Say.Btn(t("선택"), "pick"),
            Say.Btn(t("삭제"), "del", warn = true), Say.Btn(t("닫기"), null)))) {
            "move" -> fromMap(id, items, lockers)
            "merge" -> toggleMerge(it, items)
            "pick" -> pickStart(id)
            "del" -> dropAsk(listOf(id), items)
        }
    }
}

// 옛 locPath — 구역 · 칸 › 📦 상자
fun locPath(it: JsonObject, items: List<JsonObject>, lockers: List<JsonObject>): String {
    val l = lockers.firstOrNull { x -> x.s("id") == it.s("lockerId") }
    var p = if (l != null) t(l.s("zone") ?: "") + " · " + t(l.s("label") ?: "") else "?"
    it.s("parentId")?.let { pid -> items.firstOrNull { x -> x.s("id") == pid }?.let { b -> p += " › 📦 " + (b.s("name") ?: "") } }
    return p
}

// ── 물품 줄 (옛 renderPanelItems 의 .it) — 누르면 열린다 · − + 수량 · 사진 · ⋮
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
// editing · edForm — 옛 .it.editing · itemCardHTML 의 .itcard.edcard: 고치는 물품은 카드 자리에 물품 칸(.pform.incard)이 들어온다
internal fun ItemRow(it: JsonObject, child: Boolean, opened: Boolean, locked: Boolean, items: List<JsonObject>, lockers: List<JsonObject>,
                     onTap: () -> Unit, onEdit: () -> Unit, editing: Boolean = false, edForm: (@Composable () -> Unit)? = null) {
    val look = lookOf(Store.theme.collectAsState().value)
    val scope = rememberCoroutineScope()
    val pickOn by StowMv.pickOn.collectAsState()
    val pickSet by StowMv.pickSet.collectAsState()
    val moveId by StowMv.moveId.collectAsState()
    val mergeId by StowMv.mergeId.collectAsState()
    val maint by Store.recs("maint").collectAsState(initial = emptyList())
    val hl by StowMv.hl.collectAsState()
    val id = it.s("id") ?: return
    val picked = id in pickSet
    val photos = Photos.strs(it["photos"])
    var view by remember { mutableStateOf<Int?>(null) }
    view?.let { i -> PhotoViewer(photos, i) { view = null } }
    val gear = it.s("gearId")?.takeIf { g -> g.isNotEmpty() }?.let { g -> maint.firstOrNull { m -> m.s("id") == g && m.s("typ") == "gear" } }
    val box = it.b("box")
    Column(Modifier.fillMaxWidth().padding(start = if (child) 24.dp else 0.dp)
        // 옛 마지막 .it — 바탕 rgba(9,24,39,.55)(2246줄 묶음 규칙) · 모서리 13 · 아래 6 / .it.isbox — rgba(60,45,20,.55) · 안쪽 선 rgba(217,174,99,.34)
        .padding(bottom = 6.dp)
        .then(if (box) Modifier.background(OldColor.of(0x3C2D14, 0.55, look), RoundedCornerShape(13.dp)).border(1.dp, OldColor.of(0xD9AE63, 0.34, look), RoundedCornerShape(13.dp))
              // .it.editing — rgba(156,198,232,.14) (상자는 뒤의 .it.isbox 묶음 규칙이 이긴다)
              else Modifier.background(if (editing) OldColor.of(0x9CC6E8, 0.14, look) else OldColor.of(0x091827, 0.55, look), RoundedCornerShape(13.dp)))
        // 옛 .it.hl — 검색에서 찾아온 물품 (노란 안쪽 테두리 1.5px)
        .then(if (hl == id) Modifier.border(1.5.dp, OldColor.of(0xD9AE63, look), RoundedCornerShape(13.dp)) else Modifier)) {
        // 옛 bindHold · holdTick — 줄을 길게 누르면 그 물품 차림표 (짧은 진동 한 번). ⋮ 도 그대로 있다 (4.93)
        val hap = androidx.compose.ui.platform.LocalHapticFeedback.current
        Row(Modifier.fillMaxWidth().combinedClickable(onClick = { if (pickOn) StowMv.pickToggle(id) else onTap() },
            onLongClick = { if (!locked) { hap.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress)
                scope.launch { StowMv.menu(it, items, lockers, locked) } } })
            .heightIn(min = 60.dp).padding(start = 14.dp, end = 14.dp),   // 옛 .itrow 높이 60 · #pitems .it 안 0 14
            verticalAlignment = Alignment.CenterVertically) {
            if (pickOn) Box(Modifier.size(24.dp).clip(CircleShape)
                .background(if (picked) OldColor.of(0x7FD1AC, look) else androidx.compose.ui.graphics.Color.Transparent)
                .border(1.5.dp, if (picked) OldColor.of(0x7FD1AC, look) else OldColor.of(0xFFFFFF, 0.3, look), CircleShape),
                contentAlignment = Alignment.Center) { if (picked) Text("✓", fontSize = 13.sp, color = OldColor.of(0x0E1B24, look)) }
            if (pickOn) Spacer(Modifier.width(8.dp))
            Column(Modifier.weight(1f)) {
                Text(buildAnnotatedString {
                    append((if (box) "📦 " else "") + (it.s("name")?.ifBlank { null } ?: t("(이름 없음)")))
                    if (box) withStyle(SpanStyle(fontSize = 11.sp, color = OldColor.of(0xB58A3A, look))) {
                        append(" " + I18n.tsub("({n}개)", mapOf("n" to items.count { c -> c.s("parentId") == id })))
                    }
                }, maxLines = 2, overflow = TextOverflow.Ellipsis, fontSize = 14.5.sp,
                    color = OldColor.of(if (box) 0xE4C58E else 0xF1F7FC, look))   // 옛 .it .nm 14.5 · var(--th) / 상자 #E4C58E
                val note = it.s("note")?.takeIf { n -> n.isNotBlank() }
                if (gear != null || note != null) Text(buildAnnotatedString {
                    // 옛 .it .meta — 11.5px · 위 4 · <i> 는 기울이지 않음(옛 font-style:normal) · 장비 #9CC6E8 · 메모 #93AABD · i 사이 8
                    if (gear != null) withStyle(SpanStyle(color = OldColor.of(0x9CC6E8, look))) { append(Gear.label(gear)) }
                    if (gear != null && note != null) append("  ")
                    if (note != null) withStyle(SpanStyle(color = OldColor.of(0x93AABD, look))) { append(note) }
                }, Modifier.padding(top = 2.dp), fontSize = 11.5.sp)
            }
            // 수량 고치는 자리 — 선택 중에는 안 보인다. 잠그면 − + 를 감춘다 (수는 그대로)
            if (!pickOn) QAdj((it.s("qty") ?: "") + (it.s("unit") ?: ""), locked, look, { step(it, -1) }, { step(it, 1) })
            if (photos.isNotEmpty()) Box(Modifier.padding(start = 4.dp)) {
                Thumb(photos[0], 36, { view = 0 }, null)
                if (photos.size > 1) Text("+" + (photos.size - 1), Modifier.align(Alignment.BottomEnd), fontSize = 10.sp, color = OldColor.of(0xFFFFFF, look))
            }
            // ★ 4.93 — 줄마다 ⋮ (길게 누르기가 유일한 길이면 안 된다)
            // 옛 .itdots — 너비 34 · 높이 38↑ · 바탕 없음 · var(--tm) 17px · 모서리 9
            if (!pickOn && !locked) Box(Modifier.width(34.dp).heightIn(min = 38.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(9.dp))
                .clickable { scope.launch { StowMv.menu(it, items, lockers, locked) } }, contentAlignment = Alignment.Center) {
                Text("⋮", fontSize = 17.sp, lineHeight = 17.sp, color = OldColor.of(0x6E8497, look))
            }
        }
        // 열린 물품 카드 (옛 itemCardHTML) — 이 안에서 도면으로 건너간다
        val itLine = OldColor.of(0xFFFFFF, 0.08, lookOf(Store.theme.collectAsState().value))
        // 옛 .itcard{안 10 2 2 · 윗줄 rgba(255,255,255,.08) · 위 10} · .cardline{12.5 · var(--tm) · 위 4}
        // 옛 .itcard.edcard{위 2} — 고치는 중이면 카드 안이 물품 칸 하나뿐이다
        if (editing && edForm != null) Column(Modifier.fillMaxWidth().padding(start = 12.dp, end = 8.dp, bottom = 12.dp, top = 10.dp)
            .drawBehind { drawLine(itLine, androidx.compose.ui.geometry.Offset(0f, 0.5f), androidx.compose.ui.geometry.Offset(size.width, 0.5f), 1.dp.toPx()) }
            .padding(top = 2.dp)) { edForm() }
        else if (opened && !pickOn) Column(Modifier.fillMaxWidth().padding(start = 12.dp, end = 8.dp, bottom = 12.dp, top = 10.dp)
            .drawBehind { drawLine(itLine, androidx.compose.ui.geometry.Offset(0f, 0.5f), androidx.compose.ui.geometry.Offset(size.width, 0.5f), 1.dp.toPx()) }
            .padding(top = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            val line = MaterialTheme.colorScheme.onSurfaceVariant
            it.s("note")?.takeIf { n -> n.isNotBlank() }?.let { n -> Text(n, fontSize = 12.5.sp, color = line) }
            if (gear != null) Text(t("장비") + " · " + Gear.label(gear), fontSize = 12.5.sp, color = line)
            val min = it["min"]?.let { m -> (m as? JsonPrimitive)?.contentOrNull }?.takeIf { m -> m.isNotEmpty() }
            if (min != null) Text(I18n.tsub("최소 수량 {n}", mapOf("n" to min + (it.s("unit") ?: ""))) +
                (if (Logic.stockLow(listOf(it)).isNotEmpty()) " · " + t("재고 부족") else ""), fontSize = 12.5.sp, color = line)
            Text(locPath(it, items, lockers), fontSize = 12.5.sp, color = line)
            if (photos.isNotEmpty()) Thumb(photos[0], 120, { view = 0 }, null)
            // 옛 .itcard .cardrow — 사이 8 · 위 10 · 단추 .pbtn(flex 1 · 높이 44↑ · 폭 92↑)
            Row(Modifier.fillMaxWidth().padding(top = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                PBtn(t("도면 보기"), Modifier.weight(1f)) { StowMv.showOnMap(it, items) }
                if (!locked) PBtn(t("수정"), Modifier.weight(1f), onEdit)
                if (!locked) PBtn(t("더 보기"), Modifier.weight(1f)) { scope.launch { StowMv.menu(it, items, lockers, locked) } }
            }
        }
        if (moveId == id) MoveRow(it, items, lockers)
        if (mergeId == id) MergePanel(it, items)
    }
}

// 옛 qtyStep — 숫자가 아닌 수량은 「수정」 에서, 0 아래로 안 간다, 글자로 저장
private fun step(it: JsonObject, d: Int) {
    val n = it.s("qty")?.toDoubleOrNull() ?: run { Say.tell(t("숫자가 아닌 수량은 「수정」에서 바꿔 주세요.")); return }
    val v = maxOf(0.0, n + d)
    val s = if (v % 1.0 == 0.0) v.toLong().toString() else v.toString()
    Store.put("items", JsonObject(it + ("qty" to JsonPrimitive(s))))
}

// 옛 moveId 줄 — [도면에서 선택] [취소] + 이름으로 고르기 (구역 → 칸 · 상자, renderMoveSub)
@Composable
private fun MoveRow(it: JsonObject, items: List<JsonObject>, lockers: List<JsonObject>) {
    var zone by remember { mutableStateOf<String?>(null) }
    var zOpen by remember { mutableStateOf(false) }
    var lOpen by remember { mutableStateOf(false) }
    val id = it.s("id") ?: return
    Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 7.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
        // 옛 .mrrow(padding 0 · gap 6) — .minib.grn(flex 1) 「도면에서 선택」 · .minib 「취소」
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            MiniBtn(t("도면에서 선택"), Modifier.weight(1f), grn = true) { StowMv.fromMap(id, items, lockers) }
            MiniBtn(t("취소")) { StowMv.cancel() }
        }
        Box {
            MvSel(zone?.let { t(it) } ?: t("이름으로 선택 — 구역 선택…")) { zOpen = true }
            DropdownMenu(zOpen, { zOpen = false }) {
                lockers.mapNotNull { l -> l.s("zone") }.distinct().forEach { z ->
                    DropdownMenuItem({ Text(t(z)) }, { zone = z; zOpen = false })
                }
            }
        }
        zone?.let { z ->
            Box {
                MvSel(t("칸 선택…")) { lOpen = true }
                DropdownMenu(lOpen, { lOpen = false }) {
                    lockers.filter { l -> l.s("zone") == z }.forEach { l ->
                        val cur = it.s("parentId") == null && it.s("lockerId") == l.s("id")
                        DropdownMenuItem({ Text(t(l.s("label") ?: "") + if (cur) t(" (현재 위치)") else "") },
                            { lOpen = false; StowMv.doMove("L:" + l.s("id"), items, lockers) }, enabled = !cur)
                        if (!it.b("box")) items.filter { b -> b.b("box") && b.s("lockerId") == l.s("id") }.forEach { b ->
                            val curB = it.s("parentId") == b.s("id")
                            DropdownMenuItem({ Text(t(l.s("label") ?: "") + " › 📦 " + (b.s("name") ?: "") + if (curB) t(" (현재 위치)") else "") },
                                { lOpen = false; StowMv.doMove("B:" + b.s("id"), items, lockers) }, enabled = !curB)
                        }
                    }
                }
            }
        }
    }
}

// 옛 mergePanelHTML · doMerge — 같은 이름 중 고른 것을 이곳으로 (수량 합산 · 사진 통합)
@Composable
private fun MergePanel(it: JsonObject, items: List<JsonObject>) {
    val same = StowMv.same(it, items)
    if (same.isEmpty()) return
    val lockers by Store.recs("lockers").collectAsState(initial = emptyList())
    var on by remember(it.s("id")) { mutableStateOf(same.mapNotNull { s -> s.s("id") }.toSet()) }
    Column(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 4.dp)) {
        Text(buildAnnotatedString {
            append(I18n.tsub("같은 이름 {n}개 중 선택한 항목을", mapOf("n" to same.size)) + " ")
            withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(t("이곳으로")) }
            append(" " + t("합치기 (수량 합산·사진 통합)"))
        }, fontSize = 12.sp)
        same.forEach { o ->
            val oid = o.s("id") ?: return@forEach
            Row(Modifier.fillMaxWidth().clickable { on = if (oid in on) on - oid else on + oid }, verticalAlignment = Alignment.CenterVertically) {
                Checkbox(oid in on, { v -> on = if (v) on + oid else on - oid })
                val np = Photos.strs(o["photos"]).size
                Text(locPath(o, items, lockers) + " · ×" + (o.s("qty") ?: "") + (o.s("unit") ?: "") + (if (np > 0) " · 📷$np" else ""), fontSize = 13.sp)
            }
        }
        Row(Modifier.padding(top = 7.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            OkButton({ StowMv.merge(it, same.filter { s -> s.s("id") in on }, items); StowMv.mergeId.value = null }, Modifier.weight(1f)) { Text(t("선택 항목 합치기")) }
            PlainButton({ StowMv.mergeId.value = null }) { Text(t("닫기")) }
        }
    }
}

// 옛 .pickbar — 고른 것을 한꺼번에 옮기고 합치고 지운다
@Composable
fun PickBar(items: List<JsonObject>, lockers: List<JsonObject>, locked: Boolean) {
    val on by StowMv.pickOn.collectAsState()
    if (!on) return
    val scope = rememberCoroutineScope()
    val look = lookOf(Store.theme.collectAsState().value)
    Row(Modifier.fillMaxWidth().background(OldColor.of(0x0E1B24, 0.96, look)).padding(horizontal = 10.dp, vertical = 9.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        PlainButton({ scope.launch { StowMv.pickMove(items, lockers) } }, Modifier.weight(1f)) { Text(t("이동")) }
        PlainButton({ scope.launch { StowMv.pickMerge(items) } }, Modifier.weight(1f)) { Text(t("합치기")) }
        if (!locked) PlainButton({ scope.launch { StowMv.dropAsk(StowMv.pickSet.value, items) } }, Modifier.weight(1f)) {
            Text(t("삭제"), color = OldColor.of(0xE4756A, look))
        }
        PlainButton({ StowMv.pickEnd() }, Modifier.weight(1f)) { Text(t("취소")) }
    }
}

// 옛 mvAskBox — 칸에 그냥 둘까, 안의 상자에 넣을까
@Composable
fun MvAskBox(lid: String, boxes: List<JsonObject>, items: List<JsonObject>, lockers: List<JsonObject>, onClose: () -> Unit) {
    val l = lockers.firstOrNull { it.s("id") == lid }
    var v by remember { mutableStateOf("L:$lid") }
    val opts = listOf(Triple("L:$lid", t(l?.s("label") ?: ""), t("칸에 그대로 둡니다"))) +
        boxes.map { b -> Triple("B:" + b.s("id"), "📦 " + (b.s("name") ?: ""), t("이 상자 안에 넣습니다")) }
    // 옛 mvAskBox openForm — 화면 전체, 고르기는 .fopt, 맨 아래 [취소] [추가]
    FullPane(t("어디에 넣을까요"), onClose, foot = { FormFoot("추가", { onClose(); StowMv.mvDo(v, lid, items, lockers) }, onClose) }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            FormSub(I18n.tsub("{locker} 안에 상자가 있습니다.", mapOf("locker" to t(l?.s("label") ?: ""))))   // 옛 #formSub
            FoptPick("", opts.map { (k, name, sub) -> Opt(k, name, sub, tr = false) }, v) { v = it }
        }
    }
}

// 옛 #searchResults — 검색창 밑에 뜨는 결과 (최대 40개): 사진 · 이름 · 위치 · ×수량. 누르면 goToItem
@Composable
fun SearchResults(q: String, items: List<JsonObject>, lockers: List<JsonObject>, onPick: (JsonObject) -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    fun norm(x: String?) = (x ?: "").trim().lowercase().replace(Regex("\\s+"), " ")
    val nq = norm(q)
    val hits = items.filter { norm(it.s("name")).contains(nq) || norm(it.s("note")).contains(nq) }.take(40)
    Column(Modifier.fillMaxWidth().padding(horizontal = 8.dp).heightIn(max = (androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp * 0.55f).dp)
        .background(OldColor.of(0x0B1B2A, look), RoundedCornerShape(14.dp)).border(1.dp, OldColor.of(0xFFFFFF, 0.10, look), RoundedCornerShape(14.dp))
        .verticalScroll(rememberScrollState())) {
        if (hits.isEmpty()) Text(t("검색 결과 없음"), Modifier.fillMaxWidth().padding(11.dp), fontSize = 12.sp, color = OldColor.of(0x3A5A7A, look),
            textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        hits.forEach { it ->
            Row(Modifier.fillMaxWidth().clickable { onPick(it) }.padding(horizontal = 13.dp, vertical = 11.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
                Photos.strs(it["photos"]).firstOrNull()?.let { p0 ->
                    PhotoImg(p0, Modifier.size(34.dp).clip(RoundedCornerShape(4.dp)).border(1.dp, OldColor.of(0x2A5A8A, look), RoundedCornerShape(4.dp)), 120)
                }
                Column(Modifier.weight(1f)) {
                    Text((if (it.b("box")) "📦 " else "") + (it.s("name") ?: ""), fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0xC8DFF0, look))
                    Text(locPath(it, items, lockers), fontSize = 11.sp, color = OldColor.of(0x5A9AC0, look))
                }
                Text("×" + (it.s("qty") ?: "") + (it.s("unit") ?: ""), fontSize = 12.sp, color = OldColor.of(0x7AEFAA, look))
            }
            HorizontalDivider(color = OldColor.of(0xFFFFFF, 0.06, look))
        }
    }
}

/** 옛 .qadj — [−][수][+] 한 덩어리. 단추 38×42 · 테두리 rgba(255,255,255,.14) · 바탕 .05 · var(--th) 18px,
 *  수 칸 46↑ × 42 · 13.5px 600 · 바탕 rgba(0,0,0,.18) · 위아래 선. [+] 는 border-left:0 이라 수와 [+] 사이에는 선이 없다.
 *  잠그면(body.locked) − + 를 감추고 수 칸만 사방 테두리 · 모서리 9 */
@Composable
private fun QAdj(q: String, locked: Boolean, look: Look, minus: () -> Unit, plus: () -> Unit) {
    val line = OldColor.of(0xFFFFFF, 0.14, look)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(9.dp)
    @Composable fun Qn() = Box(Modifier.widthIn(min = 46.dp).height(42.dp).background(OldColor.of(0x000000, 0.18, look)).padding(horizontal = 4.dp),
        contentAlignment = Alignment.Center) { Text(q, fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0xF1F7FC, look), maxLines = 1) }
    if (locked) { Box(Modifier.clip(sh).border(1.dp, line, sh)) { Qn() }; return }
    @Composable fun Btn(s: String, f: () -> Unit) = Box(Modifier.width(38.dp).height(42.dp).background(OldColor.of(0xFFFFFF, 0.05, look)).clickable(onClick = f),
        contentAlignment = Alignment.Center) { Text(s, fontSize = 18.sp, lineHeight = 18.sp, color = OldColor.of(0xF1F7FC, look)) }
    Row(Modifier.height(42.dp).clip(sh).border(1.dp, line, sh), verticalAlignment = Alignment.CenterVertically) {
        Btn("−", minus)
        Box(Modifier.width(1.dp).fillMaxHeight().background(line))
        Qn()
        Btn("+", plus)
    }
}


// 옛 마지막 .pbtn — 바탕 rgba(255,255,255,.06) · 테두리 없음 · 모서리 10 · 글 var(--tx) · 안 8 12 · 12.5px 450 (.cardrow 안: flex 1 · 높이 44↑ · 폭 92↑)
@Composable
private fun PBtn(label: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val lk = lookOf(Store.theme.collectAsState().value)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(10.dp)
    Box(modifier.widthIn(min = 92.dp).heightIn(min = 44.dp).clip(sh).background(OldColor.of(0xFFFFFF, 0.06, lk), sh).clickable(onClick = onClick)
        .padding(horizontal = 12.dp, vertical = 8.dp), contentAlignment = Alignment.Center) {
        Text(label, fontSize = 12.5.sp, fontWeight = FontWeight(450), maxLines = 1, color = OldColor.of(0xD6E2EC, lk))
    }
}


// 옛 select.mv — #panel select 가 이긴다: 너비 100% · 위 7 · 바탕 rgba(255,255,255,.05) · 선 rgba(255,255,255,.09) · 모서리 11 · var(--tx) · 안 11 12 · 14px 450 · 높이 44↑
@Composable
private fun MvSel(label: String, onClick: () -> Unit) {
    val lk = lookOf(Store.theme.collectAsState().value)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(11.dp)
    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clip(sh).background(OldColor.of(0xFFFFFF, 0.05, lk), sh)
        .border(1.dp, OldColor.of(0xFFFFFF, 0.09, lk), sh).clickable(onClick = onClick).padding(horizontal = 12.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f), fontSize = 14.sp, fontWeight = FontWeight(450), maxLines = 1, color = OldColor.of(0xD6E2EC, lk))
        Text("▾", fontSize = 12.sp, color = OldColor.of(0x8AA0B4, lk))
    }
}
