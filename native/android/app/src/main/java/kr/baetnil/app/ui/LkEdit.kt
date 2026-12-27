package kr.baetnil.app.ui

import android.content.Context
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import androidx.compose.foundation.verticalScroll
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

/**
 * ★ 적재표 「칸 그리기」 — 옛 앱 toggleLkEdit · setLkTool · lkCanEdit · lkSnap · lkAdd · lkMove · lkResize · lkOverlap(Ok) ·
 *   lkRename · lkRezone · lkSetShape · lkSetDeck · lkSetWall · lkScale · lkDelete · lkMenu · shMenu · undoPush/undoRun/redoRun ·
 *   toggleLkLock · toggleDgLock 그대로.
 *   빈 곳을 끌면 새 수납칸(또는 선 · 네모 · 세모), 칸을 끌면 이동, 오른쪽 아래 모서리는 크기, 누르면 이름 · 구역 · 모양 · 층 · 종류 · 크기 · 삭제.
 *   도형은 그림일 뿐이고, 물품은 수납칸에만 들어간다. 적재표의 도형은 평면도 것이다.
 */
object LkEdit {
    val on = MutableStateFlow(false)          // 옛 lkEdit
    // 옛 toggleLkEdit — 그리기를 한 번 끄고 나면 단추 글이 data-t 「칸 그리기」가 아니라 「도면 그리기」가 된다 (앱을 다시 열 때까지)
    val wasOn = MutableStateFlow(false)
    val tool = MutableStateFlow("locker")     // 옛 lkTool — locker · line · rect · tri
    // 옛 #hint — 그리기를 켠 직후에는 두 줄 안내(toggleLkEdit), 도구 · 잠금을 바꾼 뒤에는 setLkTool 의 한 줄 안내
    val toolHint = MutableStateFlow(false)
    val lkLocked = MutableStateFlow<Boolean?>(null)   // 옛 lkLocked — 기기에 기억한다 (bt_lklock)
    fun lockOf(c: Context): Boolean =
        lkLocked.value ?: (c.getSharedPreferences("baetnil", 0).getString("bt_lklock", "0") == "1").also { lkLocked.value = it }
    fun setLock(c: Context, v: Boolean) {
        lkLocked.value = v; runCatching { c.getSharedPreferences("baetnil", 0).edit().putString("bt_lklock", if (v) "1" else "0").apply() }
    }
    // 옛 undoStack — 칸과 도형을 통째로 찍어 둔다 (40장까지)
    private const val UNDO_MAX = 40
    // ★ 옛 앱은 되돌리기가 하나다 — 적재표 칸 그리기와 정비 화면 도면 그리기가 같은 undoStack 을 쓴다.
    //   정비 화면에서 찍은 장은 칸을 건드리지 않았으니 칸 자리가 비어 있다(null) — 그 장을 되돌릴 때 칸은 그대로 둔다.
    private val undoS = ArrayList<Pair<List<JsonObject>?, List<JsonObject>>>()
    private val redoS = ArrayList<Pair<List<JsonObject>?, List<JsonObject>>>()
    val depth = MutableStateFlow(0 to 0)
    private fun paint() { depth.value = undoS.size to redoS.size }
    fun push(lk: List<JsonObject>?, sh: List<JsonObject>) { undoS.add(lk to sh); if (undoS.size > UNDO_MAX) undoS.removeAt(0); redoS.clear(); paint() }
    fun clear() { undoS.clear(); redoS.clear(); paint() }
    private fun apply(coll: String, now: List<JsonObject>, to: List<JsonObject>) {
        val keep = to.mapNotNull { it.s("id") }.toSet()
        val gone = now.filter { it.s("id") !in keep }
        if (gone.isNotEmpty()) Store.purge(coll, gone)
        to.forEach { Store.put(coll, it) }
    }
    // lk 가 null 이면 부르는 화면이 칸을 모른다 — 칸을 건드린 장이면 칸은 그대로 두고 도형만 물린다
    private fun swap(from: ArrayList<Pair<List<JsonObject>?, List<JsonObject>>>, to: ArrayList<Pair<List<JsonObject>?, List<JsonObject>>>,
                     lk: List<JsonObject>?, sh: List<JsonObject>): Boolean {
        if (from.isEmpty()) return false
        val x = from.removeAt(from.size - 1)
        val lkNow = if (x.first != null && !lk.isNullOrEmpty()) lk else null
        to.add(lkNow to sh)
        if (x.first != null && lkNow != null) apply("lockers", lkNow, x.first!!)
        apply("shapes", sh, x.second); paint()
        return true
    }
    fun undo(lk: List<JsonObject>?, sh: List<JsonObject>): Boolean = swap(undoS, redoS, lk, sh)
    fun redo(lk: List<JsonObject>?, sh: List<JsonObject>): Boolean = swap(redoS, undoS, lk, sh)

    fun r1(v: Double) = Math.round(v * 10) / 10.0
    fun box(l: JsonObject) = doubleArrayOf(l.n("x") ?: 0.0, l.n("y") ?: 0.0, l.n("w") ?: 0.0, l.n("h") ?: 0.0)
    // ═══ 붙기(스냅) — 가까우면(1.6%) 도면 가장자리 · 다른 칸의 네 변 · 다른 칸과 같은 크기에 딱 붙여 준다 (옛 lkSnap)
    private const val LK_SNAP = 1.6
    private fun near(v: Double, list: List<Double>): Double? { var best: Double? = null; var bd = LK_SNAP; list.forEach { x -> val d = Math.abs(x - v); if (d < bd) { bd = d; best = x } }; return best }
    fun snap(r0: DoubleArray, skip: String?, mode: String, lockers: List<JsonObject>): DoubleArray {
        val xs = arrayListOf(0.0, 100.0); val ys = arrayListOf(0.0, 100.0); val ws = ArrayList<Double>(); val hs = ArrayList<Double>()
        lockers.forEach { l -> if (skip != null && l.s("id") == skip) return@forEach; val b = box(l)
            xs.add(b[0]); xs.add(b[0] + b[2]); ys.add(b[1]); ys.add(b[1] + b[3]); ws.add(b[2]); hs.add(b[3]) }
        var x = r0[0]; var y = r0[1]; var w = r0[2]; var h = r0[3]
        if (mode == "move") {
            val l = near(x, xs); val rr = near(x + w, xs)
            if (l != null && (rr == null || Math.abs(l - x) <= Math.abs(rr - (x + w)))) x = l else if (rr != null) x = rr - w
            val tp = near(y, ys); val bt = near(y + h, ys)
            if (tp != null && (bt == null || Math.abs(tp - y) <= Math.abs(bt - (y + h)))) y = tp else if (bt != null) y = bt - h
        } else {
            if (mode == "new") {
                near(x, xs)?.let { l -> w += x - l; x = l }
                near(y, ys)?.let { tp -> h += y - tp; y = tp }
            }
            near(x + w, xs)?.let { rr -> w = rr - x }
            near(y + h, ys)?.let { bt -> h = bt - y }
            near(w, ws)?.let { w = it }
            near(h, hs)?.let { h = it }
        }
        when (mode) {
            "size" -> { w = maxOf(1.5, minOf(100 - x, w)); h = maxOf(1.5, minOf(100 - y, h)) }
            "move" -> { x = maxOf(0.0, minOf(100 - w, x)); y = maxOf(0.0, minOf(100 - h, y)) }
            else -> { w = maxOf(1.5, minOf(100.0, w)); h = maxOf(1.5, minOf(100.0, h)); x = maxOf(0.0, minOf(100 - w, x)); y = maxOf(0.0, minOf(100 - h, y)) }
        }
        return doubleArrayOf(r1(x), r1(y), r1(w), r1(h))
    }
    // 옛 lkOverlap — 모서리만 맞닿는 것은 겹침으로 보지 않는다
    fun overlap(r: DoubleArray, skip: String?, lockers: List<JsonObject>): List<JsonObject> {
        val ax = minOf(r[0], r[0] + r[2]); val aw = Math.abs(r[2]); val ay = minOf(r[1], r[1] + r[3]); val ah = Math.abs(r[3])
        return lockers.filter { l -> if (skip != null && l.s("id") == skip) return@filter false
            val b = box(l); ax < b[0] + b[2] && b[0] < ax + aw && ay < b[1] + b[3] && b[1] < ay + ah }
    }
    // 옛 lkOverlapOk — 겹치면 물어본다. 일부러 겹쳐 두는 경우(2층 등)도 있어서 막지는 않는다
    suspend fun overlapOk(r: DoubleArray, skip: String?, lockers: List<JsonObject>): Boolean {
        val hit = overlap(r, skip, lockers)
        if (hit.isEmpty()) return true
        val names = hit.take(3).joinToString(", ") { t(it.s("label") ?: "") } + (if (hit.size > 3) " " + I18n.tsub("외 {n}개", mapOf("n" to hit.size - 3)) else "")
        return Say.ask(I18n.tsub("이 자리에 이미 '{names}' 칸이 있습니다.", mapOf("names" to names)) + "\n\n" +
            t("칸이 겹치면 도면에서 누를 때 어느 칸인지 헷갈립니다.\n그래도 이대로 둘까요?"))
    }
    fun newId(lockers: List<JsonObject>): String { val used = lockers.mapNotNull { it.s("id") }.toSet(); var n = 1; while ("lk$n" in used) n++; return "lk$n" }
    fun zoneOrder(lockers: List<JsonObject>): List<String> { val out = ArrayList<String>(); lockers.forEach { l -> l.s("zone")?.takeIf { it.isNotEmpty() && it !in out }?.let { out.add(it) } }; return out }
    // 옛 lkScale — 가운데를 그대로 두고 제자리에서 키우거나 줄인다
    fun scaled(l: JsonObject, k: Double): DoubleArray? {
        val b = box(l); val cx = b[0] + b[2] / 2; val cy = b[1] + b[3] / 2
        val w = r1(maxOf(1.5, minOf(100.0, b[2] * k))); val h = r1(maxOf(1.5, minOf(100.0, b[3] * k)))
        val x = r1(maxOf(0.0, minOf(100 - w, cx - w / 2))); val y = r1(maxOf(0.0, minOf(100 - h, cy - h / 2)))
        if (w == b[2] && h == b[3]) return null
        return doubleArrayOf(x, y, w, h)
    }
    fun withBox(l: JsonObject, r: DoubleArray) = JsonObject(l + mapOf("x" to JsonPrimitive(r[0]), "y" to JsonPrimitive(r[1]), "w" to JsonPrimitive(r[2]), "h" to JsonPrimitive(r[3])))
}

data class LkDrag(val mode: String, val id: String?, val x0: Double, val y0: Double, val ox: Double, val oy: Double, val ow: Double, val oh: Double, val px: Double, val py: Double)

// 옛 #lkTools — ↶ ↷ · 수납칸 선 사각형 삼각형 · (도형일 때) 벽 칸막이 점선 주의 표시 · 수납칸 🔓 · 도형 🔓
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun LkTools(lockers: List<JsonObject>, shapes: List<JsonObject>) {
    val c = LocalContext.current
    val look = lookOf(Store.theme.collectAsState().value)
    val tool by LkEdit.tool.collectAsState()
    val style by MrDraw.style.collectAsState()
    val lkS by LkEdit.lkLocked.collectAsState(); val lkLock = lkS ?: LkEdit.lockOf(c)
    val dgS by MrDraw.locked.collectAsState(); val dgLock = dgS ?: MrDraw.lockOf(c)
    val depth by LkEdit.depth.collectAsState()
    val scope = rememberCoroutineScope()
    // 옛 setLkTool — 잠긴 쪽 도구는 고를 수 없다
    fun setTool(k0: String, lkL: Boolean = lkLock, dgL: Boolean = dgLock) {
        var k = k0
        if (k == "locker" && lkL) k = if (dgL) "locker" else "rect"
        else if (k != "locker" && dgL) k = if (lkL) k else "locker"
        LkEdit.tool.value = k
        LkEdit.toolHint.value = true
    }
    // 옛 undoRun · redoRun — 잠근 것을 되돌리기로 우회할 수 없게 한다
    fun runUndo(redo: Boolean) {
        if (lkLock && dgLock) {
            scope.launch {
                if (Say.ask(t("수납칸과 도형이 모두 잠겨 있습니다.\n\n지금 둘 다 잠금 해제할까요?"), ok = t("잠금 해제"))) { LkEdit.setLock(c, false); MrDraw.setLock(c, false) }
            }
            return
        }
        val plan = shapes.filter { !it.b("gone") }
        if (redo) LkEdit.redo(lockers, plan) else LkEdit.undo(lockers, plan)
    }
    // 옛 navBackKind 1) — 그리기 중에 되돌릴 것이 있으면 뒤로 가기는 한 걸음 되돌리기다 (undoRun)
    androidx.activity.compose.BackHandler(depth.first > 0) { runUndo(false) }
    FlowRow(Modifier.fillMaxWidth().padding(vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        // 옛 .tab.lkt.undo — 마지막 규칙 18px · 안쪽 0×15 · 높이 40↑, 못 누를 때(:disabled) .35
        OldFilter(false, { runUndo(false) }, { Text("↶", fontSize = 18.sp, lineHeight = 18.sp) }, enabled = depth.first > 0, offAlpha = 0.35f)
        OldFilter(false, { runUndo(true) }, { Text("↷", fontSize = 18.sp, lineHeight = 18.sp) }, enabled = depth.second > 0, offAlpha = 0.35f)
        OldFilter(tool == "locker", { setTool("locker") }, { Text(t("수납칸")) }, enabled = !lkLock, offAlpha = 0.35f)
        listOf("line" to "선", "rect" to "사각형", "tri" to "삼각형").forEach { (k, l) -> OldFilter(tool == k, { setTool(k) }, { Text(t(l)) }, enabled = !dgLock, offAlpha = 0.35f) }
        // 도형 도구를 쓰고 있을 때만 모양 칩을 보여준다 (옛 paintShStyles)
        // 옛 .tab.lkt.st — paintShStyles 가 고른 것에 테두리 색을 주지만 마지막 .tab 은 border:none 이라 보이는 것은 .tab / .tab.on 뿐이다
        if (tool != "locker") listOf("wall" to "벽", "part" to "칸막이", "dash" to "점선", "warn" to "주의", "note" to "표시").forEach { (id, l) ->
            OldFilter(style == id, { MrDraw.style.value = id }, { Text(t(l)) })
        }
        // 옛 toggleLkLock · toggleDgLock — 잠근 도구를 쓰고 있었으면 열려 있는 쪽으로 옮긴다
        // 옛 .lkt.lock.on — 잠갔을 때 바탕 #3a2a14 · 글 #f0c98a (.tab.on 보다 앞선다)
        OldFilter(lkLock, onBg = 0x3A2A14, onA = 1.0, onFg = 0xF0C98A, onClick = { val v = !lkLock; LkEdit.setLock(c, v); if (v && tool == "locker" && !dgLock) setTool("rect", v, dgLock) else setTool(tool, v, dgLock) },
            label = { Text(t("수납칸@@잠금") + " " + if (lkLock) "🔒" else "🔓") })
        OldFilter(dgLock, onBg = 0x3A2A14, onA = 1.0, onFg = 0xF0C98A, onClick = { val v = !dgLock; MrDraw.setLock(c, v); if (v && tool != "locker" && !lkLock) setTool("locker", lkLock, v) else setTool(tool, lkLock, v) },
            label = { Text(t("도형") + " " + if (dgLock) "🔒" else "🔓") })
    }
}

// 옛 openForm 「새 수납칸」 · 「수납칸 수정」 — 칸 이름 · 구역(있는 구역을 칩으로), 고칠 때는 모양 · 층 · 종류 · 크기 · 삭제
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun LkForm(edit: JsonObject?, n: Int, zones: List<String>, onDel: () -> Unit, onDone: (Map<String, String>?) -> Unit) {
    var label by remember { mutableStateOf(edit?.s("label") ?: "") }
    var zone by remember { mutableStateOf(edit?.s("zone") ?: (zones.lastOrNull() ?: "")) }
    var shape by remember { mutableStateOf(edit?.s("shape").let { if (it == "circ" || it == "tri") it else "rect" }) }
    var deck by remember { mutableStateOf(if (edit?.b("deck2") == true) "2" else "1") }
    var kind by remember { mutableStateOf(if (edit?.b("wall") == true) "wall" else "box") }
    var size by remember { mutableStateOf("1") }
    var err by remember { mutableStateOf("") }
    @Composable fun pick(title: String, cur: String, opts: List<Triple<String, String, String>>, set: (String) -> Unit) {
        Text(t(title), fontWeight = FontWeight.Bold, fontSize = 13.sp)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            opts.forEach { (v, nm, sub) -> OldFilter(cur == v, { set(v) }, { Column { Text(t(nm)); if (sub.isNotEmpty()) Text(t(sub), fontSize = 11.sp) } }) }
        }
    }
    // 옛 openForm — 화면 전체 쓰기 창, 맨 아래 [수납칸 삭제](고칠 때) [취소] [만들기/저장]
    val okGo: () -> Unit = okGo@{
        if (label.trim().isEmpty() || zone.trim().isEmpty()) { err = t("칸 이름과 구역을 모두 입력해 주세요"); return@okGo }
        onDone(mapOf("label" to label.trim(), "zone" to zone.trim(), "shape" to shape, "deck" to deck, "kind" to kind, "size" to size))
    }
    FullPane(t(if (edit == null) "새 수납칸" else "수납칸 수정"), { onDone(null) },
        foot = { FormFoot(if (edit == null) "만들기" else "저장", okGo, { onDone(null) }, delText = if (edit != null) "수납칸 삭제" else null, onDel = if (edit != null) onDel else null) }) {
        Column(Modifier.fillMaxSize().verticalScroll(androidx.compose.foundation.rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(if (edit == null) t("물품이 들어가는 칸입니다. 벽이나 구획선은 \"선·네모·세모\"로 그리세요.")
                else if (n > 0) I18n.tsub("이 칸에 물품 {n}개가 들어 있습니다", mapOf("n" to n)) else t("이 칸은 비어 있습니다"),
                color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 13.sp)
            OutlinedTextField(label, { label = it; err = "" }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(t("칸 이름")) },
                placeholder = { Text(t("예: 싱크대 아래")) }, textStyle = LocalTextStyle.current.copy(fontSize = 16.sp), shape = OldFieldShape, colors = oldFieldColors())
            OutlinedTextField(zone, { zone = it; err = "" }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(t("구역")) },
                placeholder = { Text(t("예: 갤리")) }, textStyle = LocalTextStyle.current.copy(fontSize = 16.sp), shape = OldFieldShape, colors = oldFieldColors())
            if (zones.isNotEmpty()) FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                zones.forEach { z -> OldFilter(zone == z, { zone = z; err = "" }, { Text(t(z)) }) }
            }
            if (edit != null) {
                pick("모양", shape, listOf(Triple("rect", "사각형", "기본"), Triple("circ", "원@@모양", "원형 수납칸"), Triple("tri", "삼각형", "선수·구석"))) { shape = it }
                pick("층", deck, listOf(Triple("1", "1층", "선실 안"), Triple("2", "2층 (갑판)", "연보라로 표시"))) { deck = it }
                pick("종류", kind, listOf(Triple("box", "수납칸", "물품을 보관합니다"), Triple("wall", "벽면·선반", "점선으로 표시"))) { kind = it }
                pick("크기", size, listOf(Triple("0.8", "작게", "20% 축소"), Triple("1", "그대로", "원본"), Triple("1.2", "크게", "20% 확대"))) { size = it }
            }
            if (err.isNotEmpty()) Text(err, color = MaterialTheme.colorScheme.error, fontSize = 13.sp)
        }
    }
}

// 옛 shMenu — 그려 둔 도형을 톡 눌렀을 때: 모양을 바꾸거나 지운다
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ShForm(sh: JsonObject, onDel: () -> Unit, onDone: (String?) -> Unit) {
    var st by remember { mutableStateOf(sh.s("s")?.takeIf { it in SH_STYLES } ?: "wall") }
    AlertDialog({ onDone(null) }, title = { Text(t("도형 수정")) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(t("도형은 그림일 뿐이라 물품이나 수납칸에는 영향이 없습니다."), color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 13.sp)
            Text(t("모양"), fontWeight = FontWeight.Bold, fontSize = 13.sp)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                listOf("wall" to "벽", "part" to "칸막이", "dash" to "점선", "warn" to "주의", "note" to "표시").forEach { (id, l) -> OldFilter(st == id, { st = id }, { Text(t(l)) }) }
            }
            TextButton({ onDel() }) { Text(t("도형 삭제"), color = MaterialTheme.colorScheme.error) }
        }
    }, confirmButton = { TextButton({ onDone(st) }) { Text(t("저장")) } }, dismissButton = { TextButton({ onDone(null) }) { Text(t("취소")) } })
}
