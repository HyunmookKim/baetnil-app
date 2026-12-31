package kr.baetnil.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.data.Gear
import kr.baetnil.app.data.Photos
import kr.baetnil.app.data.Store
import kr.baetnil.app.data.b
import kr.baetnil.app.data.s
import kr.baetnil.app.t

// ★★★ 옛 #panel .pform — 칸 물품 창의 물품 칸. 한 벌뿐이고 쓰는 자리로 옮겨 다닌다 (옛 pformPlace).
//   · 아무것도 안 고치는 중 → 목록 맨 위 제자리 (새 물품 추가, 머리글 「물품 추가」 · [+ 추가])
//   · 무엇을 고치는 중     → 그 물품 카드 안 (.incard — 머리글 없음 · 위 2 아래 6 · 아래 선 없음, [수정 완료] [취소])
//   body.locked .pform{display:none} — 잠금 때는 부르지 않는다.
//   생김새 (옛 마지막 CSS):
//     #panel .pform{padding:14px 0 12px;border-bottom:1px solid rgba(255,255,255,.06)}
//     #panel .pform .t{10.5px 600 .12em #93AABD; margin-bottom 10}
//     #panel input[type=text]{bg rgba(255,255,255,.05);border 1px rgba(255,255,255,.08);radius 11;color var(--tx);padding 11×12}
//     .row{flex;gap 6;margin 6 0;wrap}  .row .q{3.6em+26} .u{2.6em+44} .m{6em+26} .n{flex 1 1 8em}
//     .pbtn{bg rgba(255,255,255,.06);radius 10;color var(--tx);padding 8×12;12.5px 450}
//     .chk{flex;gap 6;margin 6 0} #panel .chk{color var(--tm);12.5px}
//     #panel .bp{bg var(--acs);radius 12;color var(--ac);padding 12 0;14px 550;flex 1}
//     #panel .bs{bg rgba(255,255,255,.06);radius 12;color var(--tm);padding 8×10;13px}
//   글자 칸은 16px (iOS 확대 막기 — 사장님 규칙).
private val UNITS = listOf("개", "통", "벌", "짝", "켤레", "장", "묶음", "세트", "L", "mL", "m", "롤", "병", "권")

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun PForm(e: JsonObject, all: List<JsonObject>, isNew: Boolean, incard: Boolean, onDone: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val gd by Gear.db.collectAsState()
    val key = e.s("id") ?: ""
    var name by remember(key) { mutableStateOf(e.s("name") ?: "") }
    var qty by remember(key) { mutableStateOf(e.s("qty") ?: "1") }
    var unit by remember(key) { mutableStateOf(e.s("unit") ?: "") }
    var min by remember(key) { mutableStateOf(e["min"]?.let { if (it is JsonNull) "" else e.s("min") } ?: "") }
    var note by remember(key) { mutableStateOf(e.s("note") ?: "") }
    var box by remember(key) { mutableStateOf(e.b("box")) }
    var gearId by remember(key) { mutableStateOf(e.s("gearId") ?: "") }
    var photos by remember(key) { mutableStateOf(Photos.strs(e["photos"])) }
    var view by remember { mutableStateOf<Int?>(null) }
    val pk = rememberPicker(true) { files -> resizeEach(files) { u -> photos = photos + u } }
    view?.let { PhotoViewer(photos, it) { view = null } }
    val inBox = e.s("parentId") != null
    val hasKids = all.any { it.s("parentId") == e.s("id") }
    // 옛 gearSelSync — 장비가 하나도 없으면 줄을 감춘다. 계통 순서 · 이름 순
    val gears = Gear.gearRows(gd).sortedWith(compareBy<JsonObject>({ Gear.SYS.indexOf(Gear.sysOf(it)).let { i -> if (i < 0) 99 else i } }, { Gear.label(it) }))
    fun reset() { name = ""; qty = "1"; unit = ""; min = ""; note = ""; box = false; gearId = ""; photos = emptyList() }
    fun ok() {
        if (name.isBlank()) return
        if (!isNew && e.b("box") && !box && hasKids) {
            Say.tell(t("안에 물품이 들어 있는 상자는 일반 물품으로 바꿀 수 없습니다. 내부 물품을 먼저 옮겨 주세요."), big = true); return
        }
        val m = min.trim().let { if (it.isEmpty()) JsonNull else JsonPrimitive(maxOf(0.0, it.toDoubleOrNull() ?: 0.0).let { d -> if (d % 1.0 == 0.0) d.toLong() else d }) }
        val g = if (gears.any { it.s("id") == gearId }) gearId else ""
        val body = JsonObject(e + mapOf("name" to JsonPrimitive(name.trim()), "qty" to JsonPrimitive(qty.trim().ifEmpty { "1" }),
            "unit" to JsonPrimitive(unit.trim()), "min" to m, "note" to JsonPrimitive(note.trim()), "gearId" to JsonPrimitive(g),
            "box" to JsonPrimitive(!inBox && box)))
        // ★ 화면은 먼저 비워 준다 — 사진 올라가는 동안 손이 묶이면 다음 물품을 못 넣는다 (옛 addItem)
        val my = photos
        Photos.scope.launch {
            val st = Photos.store(my)
            if (!st.ok) Say.tell(Photos.shortMsg(st.dropped, "한 물품"), big = true)
            Store.put("items", JsonObject(body + ("photos" to JsonArray(st.photos.map { JsonPrimitive(it) }))))
        }
        reset(); onDone()
    }
    val tx = OldColor.of(0xD6E2EC, look); val tm = OldColor.of(0x8AA0B4, look)
    val line = OldColor.of(0xFFFFFF, 0.06, look)
    Column(Modifier.fillMaxWidth().then(if (incard) Modifier.padding(top = 2.dp, bottom = 6.dp)
        else Modifier.drawBottomLine(line).padding(top = 14.dp, bottom = 12.dp))) {
        if (!incard) Text(t("물품 추가"), Modifier.padding(bottom = 10.dp), fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold,
            letterSpacing = 0.12.em, color = OldColor.of(0x9DB3C6, look))   // 옛 마지막 #panel .pform .t #9DB3C6
        PInput(name, { name = it }, t("물품명"), Modifier.fillMaxWidth())
        FlowRow(Modifier.padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            PInput(qty, { qty = it }, t("수량"), Modifier.width(emDp(3.6f, 26)))
            UnitInput(unit, { unit = it }, Modifier.width(emDp(2.6f, 44)))
            PInput(min, { min = it.filter { c -> c.isDigit() } }, t("최소 수량"), Modifier.width(emDp(6f, 26)), KeyboardType.Number, num = true)
            PInput(note, { note = it }, t("비고"), Modifier.weight(1f).widthIn(min = emDp(8f, 0)))
        }
        FlowRow(Modifier.padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            PBtn(t("촬영"), tx, look) { pk.cam() }
            PBtn(t("앨범"), tx, look) { pk.album() }
            photos.forEachIndexed { i, p -> Thumb(p, 42, { view = i }, { photos = photos.filterIndexed { j, _ -> j != i } }) }
        }
        if (gears.isNotEmpty()) Row(Modifier.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(t("장비"), fontSize = 12.sp, color = tm)   // 옛 .fglbl 12px
            Box(Modifier.weight(1f)) {
                PickField("", listOf(Opt("", "선택 안 함")) + gears.map { g -> Opt(g.s("id") ?: "", t(Gear.sysOf(g)) + " · " + Gear.label(g), tr = false) }, gearId) { gearId = it }
            }
        }
        if (!inBox) Row(Modifier.padding(vertical = 6.dp).clickable(enabled = !(e.b("box") && hasKids)) { box = !box },
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {     // 옛 #boxChkWrap
            Checkbox(box, { box = it }, Modifier.size(15.dp), enabled = !(e.b("box") && hasKids),
                colors = CheckboxDefaults.colors(checkedColor = OldColor.of(0xB58A3A, look)))
            Text(t("📦 상자/공구함 (안에 물품 추가 가능)"), fontSize = 12.5.sp, color = tm)
        }
        Row(Modifier.padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f).clip(RoundedCornerShape(12.dp)).background(OldColor.of(0x16344C, look)).clickable { ok() }
                .padding(vertical = 12.dp), contentAlignment = Alignment.Center) {
                Text(t(if (isNew) "+ 추가" else "수정 완료"), fontSize = 14.sp, fontWeight = FontWeight.Medium, color = OldColor.of(0x9CC6E8, look))
            }
            if (!isNew) Box(Modifier.clip(RoundedCornerShape(12.dp)).background(OldColor.of(0xFFFFFF, 0.06, look)).clickable { reset(); onDone() }
                .padding(horizontal = 10.dp, vertical = 8.dp), contentAlignment = Alignment.Center) {
                Text(t("취소"), fontSize = 13.sp, color = tm)
            }
        }
    }
}

private fun Modifier.drawBottomLine(c: androidx.compose.ui.graphics.Color) = this.then(Modifier.drawBehind {
    drawLine(c, androidx.compose.ui.geometry.Offset(0f, size.height), androidx.compose.ui.geometry.Offset(size.width, size.height), 1.dp.toPx())
})

private fun emDp(em: Float, px: Int): Dp = (16f * em + px).dp

@Composable
// 옛 마지막 #panel input[type=text] 바탕 검정 .28 · 줄 흰 .08 — 최소 수량(type=number)은 #panel input 흰 .05 · 줄 .09
private fun PInput(v: String, on: (String) -> Unit, ph: String, mod: Modifier, kb: KeyboardType = KeyboardType.Text, num: Boolean = false) {
    val look = lookOf(Store.theme.collectAsState().value)
    val shape = RoundedCornerShape(11.dp)
    val tx = OldColor.of(0xD6E2EC, look)
    BasicTextField(v, on, mod, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = kb),
        textStyle = TextStyle(fontSize = 16.sp, color = tx), cursorBrush = SolidColor(tx),
        decorationBox = { inner ->
            Box(Modifier.clip(shape).background(if (num) OldColor.of(0xFFFFFF, 0.05, look) else OldColor.of(0x000000, 0.28, look)).border(1.dp, OldColor.of(0xFFFFFF, if (num) 0.09 else 0.08, look), shape)
                .padding(horizontal = 12.dp, vertical = 11.dp)) {
                if (v.isEmpty()) Text(ph, fontSize = 16.sp, color = OldColor.of(0x6E8497, look), maxLines = 1)
                inner()
            }
        })
}

// 옛 <input list="unitList"> — 치면 맞는 단위가 밑에 뜬다 (datalist)
@Composable
private fun UnitInput(v: String, on: (String) -> Unit, mod: Modifier) {
    var focus by remember { mutableStateOf(false) }
    var shut by remember { mutableStateOf(false) }
    val hits = UNITS.filter { it != v && (v.isEmpty() || it.startsWith(v, ignoreCase = true)) }
    Box(mod) {
        PInput(v, { on(it); shut = false }, t("단위"), Modifier.fillMaxWidth().onFocusChanged { focus = it.isFocused; if (it.isFocused) shut = false })
        DropdownMenu(focus && !shut && hits.isNotEmpty(), { shut = true }, properties = androidx.compose.ui.window.PopupProperties(focusable = false)) {
            hits.forEach { u -> DropdownMenuItem({ Text(u, fontSize = 16.sp) }, { on(u); shut = true }) }
        }
    }
}

@Composable
private fun PBtn(label: String, tx: androidx.compose.ui.graphics.Color, look: Look, onClick: () -> Unit) {
    Box(Modifier.clip(RoundedCornerShape(10.dp)).background(OldColor.of(0xFFFFFF, 0.06, look)).clickable(onClick = onClick)
        .padding(horizontal = 12.dp, vertical = 8.dp)) {
        Text(label, fontSize = 12.5.sp, color = tx)
    }
}
