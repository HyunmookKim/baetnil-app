package kr.baetnil.app.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.data.Json
import kr.baetnil.app.t
import kotlin.math.roundToInt

/*
 * ★ 정비 · 장비 · 수리 도면 핀 (옛 앱 #mrMapWrap · setMapKind · pinLayer · pinGroups · pinTap · pinCluster ·
 *   pinStart · pinGoMap · pinAddStart · pinNewRec · mrMapClick · pinShow · pinRemove · dgTabsHtml · dgAdd · dgRename · dgDrop · uploadDg 그대로).
 *   · 도면은 평면도 · 측면도 둘이 기본이고, 사람이 이름을 지어 더 넣을 수 있다 (dgimgs 의 {id, name}).
 *   · 「장비」 통(장비 · 정기점검)의 도면에는 장비만, 수리 도면에는 수리만 찍힌다 (옛 mrPinRows — 사장님이 정하신 것).
 *   · 장비에 연결된 수리는 제 핀이 없으면 장비 핀 자리에 선다 (옛 pinAt).
 *   · 가까운 핀은 수로 묶고, 누르면 펼친다. 핀은 한 번 누르면 이름, 다시 누르면 그 기록이 열린다.
 *   · 핀 지정은 목록에서 온 것이면 목록으로, 도면에서 시작한 것이면 도면으로 돌아간다 (옛 pinViewBack).
 *   · 아직 없는 것: 정비 화면의 「도면 그리기」(도형). 그려 둔 도형은 보인다. 도면 공개(🌐/🔒)는 DgLib.
 */

// 옛 앱 dgNames — 더 넣은 도면 이름 (고르기 창이 이름을 잃지 않게 저장할 때 같이 넣는다)
object DgSt { @Volatile var names: Map<String, String> = emptyMap() }

object PinMv {
    // 옛 pinTarget {type, id, 새로, 온자리}
    data class Target(val type: String, val id: String?, val fresh: Boolean, val back: String)
    val target = MutableStateFlow<Target?>(null)
    // 옛 maintView · repairView · gearView2 — 갈래마다 목록/도면
    val view = MutableStateFlow(mapOf<String, String>())
    val kind = MutableStateFlow("side")                       // 옛 mrMapKind (처음은 측면도)
    val sel = MutableStateFlow<String?>(null)                 // 옛 pinSel
    val clu = MutableStateFlow<Int?>(null)                    // 옛 pinOpenClu
    val showDone = MutableStateFlow(false)                    // 옛 showDone — 「완료된 수리」
    val focus = MutableStateFlow<Pair<Double, Double>?>(null) // 옛 dgFocus(px, py)
    // 핀을 찍은 뒤 그 기록 창을 다시 연다 (옛 openMR · mrOpenNew) — 새 것이면 아직 저장 안 한 기록째
    data class Open(val type: String, val id: String, val fresh: JsonObject? = null)
    val open = MutableStateFlow<Open?>(null)

    fun viewOf(sub: String) = view.value[sub] ?: "list"
    fun setView(sub: String, v: String) { view.value = view.value + (sub to v) }
    fun toggleView(sub: String) {
        setView(sub, if (viewOf(sub) == "map") "list" else "map")
        // 옛 setMapKind(…) — 도면을 다시 열면 고른 것 · 펼친 묶음을 잊는다
        sel.value = null; clu.value = null
    }
    fun subOf(type: String) = when (type) { "repair" -> "repair"; "maint" -> "maint"; else -> "gear" }

    // 옛 pinAt — 제 핀이 있으면 그것, 없으면 연결된 장비의 핀
    fun pinAt(d: Gear.Db, it: JsonObject?): JsonObject? {
        if (it == null) return null
        (it["pin"] as? JsonObject)?.let { return it }
        val g = Gear.gearOf(d, it.s("gearId"))
        return g?.get("pin") as? JsonObject
    }

    // 옛 pinGoMap — 그 갈래의 도면 화면으로 데려간다
    fun goMap(type: String) {
        setView(subOf(type), "map")
        Go.tab.value = "pin:" + subOf(type)
    }
    // 옛 pinStart — 연 기록의 핀을 찍으러 간다 (창은 닫는다. 그 전 고친 것은 창이 저장했다)
    fun start(type: String, id: String) {
        target.value = Target(type, id, false, viewOf(subOf(type)))
        goMap(type)
    }
    // 옛 pinAddStart — 도면에서 바로 새로 넣기: 자리부터
    fun addStart(type: String) { target.value = Target(type, null, true, viewOf(subOf(type))) }
    // 옛 pinCancel · pinViewBack — 그만두어도 원래 자리로
    fun cancel() {
        target.value?.let { setView(subOf(it.type), it.back) }
        target.value = null
    }
    // 옛 pinShow — 그 핀을 이름표와 함께 도면에서 확대해서 보여 준다
    fun show(type: String, id: String, pin: JsonObject) {
        kind.value = pin.s("map") ?: "plan"
        sel.value = id; clu.value = null
        goMap(type)
        focus.value = (pin.n("x") ?: 0.0) to (pin.n("y") ?: 0.0)
    }
}

// 옛 GEAR_ICON — 계통마다 그림 하나. 모르는 계통이면 ⚙
private val GEAR_ICON = mapOf("선체·의장" to "⛵", "추진" to "⚙", "조타" to "🧭", "연료" to "⛽", "전기" to "⚡", "항해장비" to "📡",
    "돛·삭구" to "🪢", "갑판장비" to "🔩", "계류·묘박" to "⚓", "배관·위생" to "🚿", "주거설비" to "🛏", "안전장비" to "🦺", "기타" to "⚙")
private val PIN_ICON = mapOf("open" to "!", "progress" to "⋯", "done" to "✓")
private val RP_COLOR = mapOf("open" to 0xE4756A, "progress" to 0xD9AE63, "done" to 0x5FB894)
private val RP_LABEL = mapOf("open" to "고장", "progress" to "진행중", "done" to "완료")

// 옛 gearBroken — 매달린 수리 중 안 끝난 것이 있으면 고장 (상태를 따로 적지 않는다)
private fun gearBroken(d: Gear.Db, g: JsonObject) = g.s("id")?.let { id -> Gear.gearRepair(d, id).any { it.s("status") != "done" } } == true
private fun gearIcon(d: Gear.Db, g: JsonObject) = if (gearBroken(d, g)) "❗" else GEAR_ICON[Gear.sysOf(g)] ?: "⚙"
private fun pinColor(d: Gear.Db, i: JsonObject, cur: String): Int = when {
    Gear.isGear(i) -> if (gearBroken(d, i)) 0xE4756A else 0x8AB4D8
    cur == "repair" -> RP_COLOR[i.s("status")] ?: 0x8A97A8
    else -> when (Logic.mStatus(i, Logic.vrFlow.value).k) { "late" -> 0xE4756A; "soon" -> 0xD9AE63; "ok" -> 0x5FB894; else -> 0x5A5F66 }
}
private fun pinKindOf(i: JsonObject, cur: String) = if (cur == "repair") "repair" else if (Gear.isGear(i)) "gear" else "maint"

private class PinGroup(var x: Double, var y: Double, val items: MutableList<JsonObject>)
// 옛 pinGroups — 도면 폭의 5% 보다 가까우면 묶는다
private fun pinGroups(d: Gear.Db, pins: List<JsonObject>): List<PinGroup> {
    val gs = ArrayList<PinGroup>()
    pins.forEach { p ->
        val pp = PinMv.pinAt(d, p) ?: return@forEach
        val px = pp.n("x") ?: 0.0; val py = pp.n("y") ?: 0.0
        val g = gs.firstOrNull { Math.hypot(it.x - px, it.y - py) < 5 }
        if (g != null) { g.items.add(p); val n = g.items.size; g.x = (g.x * (n - 1) + px) / n; g.y = (g.y * (n - 1) + py) / n }
        else gs.add(PinGroup(px, py, mutableListOf(p)))
    }
    return gs
}

// ===== 공개 도면 라이브러리 (옛 window.__dglib · dgCanPublish · dgLibId · dgLibRec · dgStore) =====
// 사용자가 올린 도면을 다른 사람도 쓸 수 있게 공개한다.
// 공개되는 것은 도면 그림과 배 종류뿐이다 — 물품·정비·항해 기록은 절대 올리지 않는다.
object DgLib {
    fun can() = kr.baetnil.app.Auth.user() != null
    private fun newId() = "dg" + System.currentTimeMillis().toString(36) + (Math.random() * 1679616).toLong().toString(36).padStart(4, '0').take(4)
    // 도면을 앱 창고에 올린다. ★ 목록(dglib)을 먼저 만든다 — 그림이 먼저면 규칙이 '누구 것인지' 알 수가 없다.
    //   공개 목록에 올라가는 정보. 배 이름은 넣지 않는다 (남에게 알릴 이유가 없다).
    suspend fun store(c: android.content.Context, k: String, url: String, title: String, pub: Boolean, b: JsonObject?): String {
        val u = kr.baetnil.app.Auth.user() ?: throw IllegalStateException("login")
        val id = newId()
        val rec = hashMapOf<String, Any>(
            "id" to id, "kind" to k, "title" to title.trim(),
            "maker" to (b?.s("maker") ?: ""), "model" to (b?.s("model") ?: ""),
            "owner" to u.uid, "ownerName" to (u.displayName ?: ""),
            "ts" to java.time.Instant.now().toString(), "pub" to pub)
        val db = com.google.firebase.firestore.FirebaseFirestore.getInstance()
        db.collection("dglib").document(id).set(rec).await()
        db.collection("dglibimg").document(id).set(hashMapOf("img" to url)).await()
        PicLoad.libSet(c, id, url)        // 오프라인에서도 보이게 기기에 복사해 둔다
        return id
    }
    suspend fun setPublic(id: String, on: Boolean) {
        com.google.firebase.firestore.FirebaseFirestore.getInstance().collection("dglib").document(id)
            .set(hashMapOf("pub" to on), com.google.firebase.firestore.SetOptions.merge()).await()
    }
}

// 이 배의 도면들 (옛 dgKeys · dgName · dgShowSrc · seedDgIfNeeded)
class DgList(val keys: List<String>, val names: Map<String, String>, private val recs: Map<String, JsonObject>, private val seeded: Boolean) {
    fun name(k: String) = when (k) { "plan" -> t("평면도"); "side" -> t("측면도"); else -> names[k] ?: t("도면") }
    fun fixed(k: String) = k == "plan" || k == "side"
    // 그림이 있는 기록. 칸이 전부 기본 칸이고 평면도 · 측면도가 둘 다 없으면 퍼스트45 그림 (옛 seedDgIfNeeded)
    fun rec(k: String): JsonObject? {
        recs[k]?.takeIf { r -> listOf("url", "img", "ref", "small").any { !r.s(it).isNullOrEmpty() } }?.let { return it }
        if (seeded && fixed(k)) return buildJsonObject { put("id", k); put("ref", "seed") }
        return null
    }
    fun has(k: String) = rec(k) != null
    fun raw(k: String) = recs[k]
}

@Composable
fun rememberDgList(): DgList {
    val c = LocalContext.current
    val dg by Store.recs("dgimgs").collectAsState(initial = emptyList())
    val lockers by Store.recs("lockers").collectAsState(initial = emptyList())
    return remember(dg, lockers) {
        val live = dg.filter { !it.b("gone") && !it.s("id").isNullOrEmpty() }
        val recs = live.associateBy { it.s("id")!! }
        // ★ 이름부터 — 이름 없는 낯선 것은 「도면」 (옛 dgNamesFromArr)
        val names = live.filter { it.s("id") != "plan" && it.s("id") != "side" }
            .associate { it.s("id")!! to (it.s("name")?.trim()?.ifEmpty { null } ?: "도면") }
        DgSt.names = names
        val seeded = recs["plan"] == null && recs["side"] == null && lockers.isNotEmpty() &&
            Dg.seedIds(c).let { ids -> lockers.all { (it.s("id") ?: "") in ids } }
        // 차례 — 기본 둘이 먼저, 더 넣은 것은 넣은 차례대로 (옛 dgKeys)
        val extra = live.filter { it.s("id") != "plan" && it.s("id") != "side" }.sortedBy { it.s("id") }.map { it.s("id")!! }
        DgList(listOf("plan", "side") + extra, names, recs, seeded)
    }
}

// 핀 하나를 도면 위 그 자리(가운데 맞춤)에 놓는다
private fun Modifier.at(x: Float, y: Float, below: Float? = null) = layout { m, _ ->
    val p = m.measure(Constraints())
    layout(0, 0) { p.place((x - p.width / 2f).roundToInt(), (if (below != null) y + below else y - p.height / 2f).roundToInt()) }
}

/**
 * 옛 #mrMapWrap — sub: gear · maint · repair
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun MrMap(sub: String) {
    val c = LocalContext.current
    val look = lookOf(Store.theme.collectAsState().value)
    val dn = LocalDensity.current.density
    val scope = rememberCoroutineScope()
    val d by Gear.db.collectAsState()
    val locked by Store.locked.collectAsState()
    val shapes by Store.recs("shapes").collectAsState(initial = emptyList())
    val dg = rememberDgList()
    val kindNow by PinMv.kind.collectAsState()
    // ★ 없는 도면을 고르면 첫 도면으로 (지운 도면을 기억하고 있을 수 있다)
    val kind = if (kindNow in dg.keys) kindNow else dg.keys.first()
    val target by PinMv.target.collectAsState()
    val sel by PinMv.sel.collectAsState()
    val clu by PinMv.clu.collectAsState()
    val showDone by PinMv.showDone.collectAsState()
    val cur = if (sub == "repair") "repair" else if (sub == "gear") "gear" else "maint"
    // ★ 장비 통은 장비만, 수리는 수리만 (옛 mrPinRows). 도면에는 아직 안 고친 수리만 (「완료된 수리」를 켜면 다)
    val rows = if (cur == "repair") d.repair else Gear.gearRows(d)
    val pins = rows.filter { i -> val pp = PinMv.pinAt(d, i)
        pp != null && pp.s("map") == kind && !(cur == "repair" && !showDone && i.s("status") == "done") }
    val groups = remember(pins, d) { pinGroups(d, pins) }
    var pick by remember { mutableStateOf<String?>(null) }       // builtin · lib
    var naming by remember { mutableStateOf<String?>(null) }     // "" = 새 도면 · 열쇠 = 이름 바꾸기
    fun setKind(k: String, keep: Boolean = false) { PinMv.kind.value = k; if (!keep) { PinMv.sel.value = null; PinMv.clu.value = null } }

    // 옛 uploadDg — 큰 도면은 창고로, 작은 사본(760)은 같이 남긴다 (인터넷이 없을 때 · 핀 그림)
    val ctx = LocalContext.current
    val boatNow by Store.boat.collectAsState(initial = null)
    val up = rememberPicker(false) { files ->
        val b = files.firstOrNull() ?: return@rememberPicker
        val key = kind
        Photos.scope.launch {
            val main = Photos.resize(b, 1600, 700)
            if (main == null) { Say.tell(t("사진을 읽지 못했습니다"), kind = "bad"); return@launch }
            val small = Photos.resize(b, 760)
            val st = Photos.store(listOf(main)).photos.firstOrNull() ?: main
            // 앱 도면 창고 번호는 아직 없다 · 공개 안 함 (옛 dgRef[key]=null · dgPub[key]=false)
            Store.put("dgimgs", buildJsonObject {
                put("id", key)
                if (st.startsWith("http")) put("url", st) else put("img", st)
                small?.let { put("small", it) }
                if (key != "plan" && key != "side") put("name", dg.name(key))
            })
            // 도면은 앱 창고에 올린다. 그래야 백업이 번호만 갖고도 되살아난다.
            // 공개(남에게 보이기)는 따로 묻는다 — 기본은 '공개 안 함'이다.
            if (DgLib.can()) {
                val pub = Say.ask(t("이 도면을 다른 사람도 사용할 수 있게 공개할까요?\n\n") +
                    t("공개되는 것: 도면 그림, 제조사·모델, 내가 정한 도면 이름\n") +
                    t("공개되지 않는 것: 배 이름, 물품 목록, 정비·항해·연락처 등 모든 기록\n\n") +
                    t("\"취소\"를 눌러도 도면은 내 배에 그대로 적용됩니다.\n") +
                    t("언제든 공개하거나 비공개로 전환할 수 있습니다."), ok = t("공개하기"))
                val bt = boatNow
                val def = listOfNotNull(bt?.s("maker")?.ifEmpty { null }, bt?.s("model")?.ifEmpty { null }).joinToString(" ")
                try {
                    val id = DgLib.store(ctx, key, main, def.ifEmpty { "도면" }, pub, bt)
                    // 옛 dgArr — 창고 번호가 생기면 그림 대신 번호(ref:'lib:…')와 작은 사본만 남는다
                    Store.put("dgimgs", buildJsonObject {
                        put("id", key); put("ref", "lib:$id")
                        small?.let { put("small", it) }
                        if (pub) put("pub", true)
                        if (key != "plan" && key != "side") put("name", dg.name(key))
                    })
                } catch (e: Exception) {
                    // 못 올려도 그림은 이미 기기에 있다 — 다음에 다시 시도한다
                    Say.tell(t("도면은 이 기기에 저장했습니다.\n클라우드에 올리지 못했습니다: ") + (e.message ?: e.toString()), kind = "bad")
                }
            }
        }
    }
    // 옛 dgSetPublic — 공개 목록에 띄울지 여부만 바꾼다 (창고에서 빼는 것이 아니다)
    fun setPublic(k: String, on: Boolean) = scope.launch {
        val r = dg.raw(k)
        val id = r?.s("ref")?.takeIf { it.startsWith("lib:") }?.removePrefix("lib:")?.trim()?.ifEmpty { null }
        if (id == null) { Say.tell(t("아직 클라우드에 올라가지 않은 도면입니다")); return@launch }
        if (!DgLib.can()) { Say.tell(t("로그인한 상태에서만 바꿀 수 있습니다")); return@launch }
        try {
            DgLib.setPublic(id, on)
            Store.put("dgimgs", JsonObject(r - "pub" + (if (on) mapOf("pub" to JsonPrimitive(true)) else emptyMap())))
            Say.tell(if (on) t("공개했습니다. 다른 사용자가 \"공개 도면에서 선택\"으로 사용할 수 있습니다.")
                else t("비공개로 전환했습니다.\n이미 가져간 사용자의 도면은 그대로 남습니다."), kind = "good")
        } catch (e: Exception) { Say.tell(t("변경하지 못했습니다: ") + (e.message ?: e.toString()), kind = "bad") }
    }
    fun canEdit(why: String = "보기 전용일 때는 도면을 수정할 수 없습니다."): Boolean { if (locked) { Say.tell(t(why)); return false }; return true }

    Column(Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 6.dp, bottom = 10.dp)) {
        // 옛 #dgTabs — 도면 고르는 줄 + 「+ 도면」
        FlowRow(Modifier.fillMaxWidth().padding(bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally)) {
            dg.keys.forEach { k -> FilterChip(k == kind, { setKind(k) }, { Text(dg.name(k)) }) }
            OutlinedButton({ if (canEdit()) naming = "" }) { Text("+ " + t("도면")) }
        }
        // 옛 #pinBanner
        if (target != null) Row(Modifier.fillMaxWidth().padding(bottom = 8.dp)
            .background(OldColor.of(0x3A2A08, look), RoundedCornerShape(8.dp)).border(1.dp, OldColor.of(0xB58A3A, look), RoundedCornerShape(8.dp))
            .padding(horizontal = 12.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
            Text(t("도면을 누르면 핀 위치가 지정됩니다"), color = OldColor.of(0xE8C87A, look), fontSize = px(12f))
            OutlinedButton({ PinMv.cancel() }, Modifier.padding(start = 8.dp)) { Text(t("취소")) }
        }
        val rec = dg.rec(kind)
        if (rec == null) {
            // 옛 setMapKind — 이 배의 {kind}가 아직 없습니다 + 고르는 길 셋
            Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 60.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(I18n.tsub("이 배의 {kind}가 아직 없습니다.", mapOf("kind" to dg.name(kind))), color = OldColor.of(0x8A97A8, look), textAlign = TextAlign.Center)
                Column(Modifier.widthIn(max = 280.dp).padding(top = 14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (!locked) OkButton({ pick = "builtin" }, Modifier.fillMaxWidth().heightIn(min = 46.dp)) { Text(t("기본 도면에서 선택")) }
                    OutlinedButton({ if (canEdit("잠금 상태에서는 도면을 바꿀 수 없습니다")) up.album() }, Modifier.fillMaxWidth().heightIn(min = 46.dp)) { Text(t("도면 사진 올리기")) }
                    OutlinedButton({ if (canEdit()) pick = "lib" }, Modifier.fillMaxWidth().heightIn(min = 46.dp)) { Text(t("공개 도면에서 선택")) }
                }
            }
        } else {
            var pic by remember { mutableStateOf<Pic?>(null) }
            val recKey = Json.str(rec)
            LaunchedEffect(recKey) { pic = PicLoad.plan(c, rec) }
            // 확대 상태 — 옛 dgV {s,x,y}, 1~6배
            var s by remember(kind) { mutableFloatStateOf(1f) }
            var tx by remember(kind) { mutableFloatStateOf(0f) }
            var ty by remember(kind) { mutableFloatStateOf(0f) }
            var mapPx by remember { mutableStateOf(IntSize.Zero) }
            fun clamp() {
                val W = mapPx.width.toFloat(); val H = mapPx.height.toFloat(); val pw = W * s; val ph = H * s
                tx = if (pw <= W) (W - pw) / 2 else tx.coerceIn(W - pw, 0f)
                ty = if (ph <= H) (H - ph) / 2 else ty.coerceIn(H - ph, 0f)
            }
            fun zoomAt(mul: Float, cx: Float, cy: Float) {
                val ns = (s * mul).coerceIn(1f, 6f); if (ns == s) return
                val k = ns / s; tx = cx - (cx - tx) * k; ty = cy - (cy - ty) * k; s = ns; clamp()
            }
            // 옛 dgFocus — 그 핀을 가운데 두고 2.6배
            val focus by PinMv.focus.collectAsState()
            LaunchedEffect(focus, mapPx, pic) {
                val (fx, fy) = focus ?: return@LaunchedEffect
                val W = mapPx.width.toFloat(); val H = mapPx.height.toFloat()
                if (W <= 0f || H <= 0f || pic == null) return@LaunchedEffect
                s = 2.6f; tx = W / 2 - (fx / 100).toFloat() * W * s; ty = H / 2 - (fy / 100).toFloat() * H * s; clamp()
                PinMv.focus.value = null
            }
            val plan = shapes.filter { if (kind == "side") it.s("map") == "side" else it.s("map") != "side" }
            BoxWithConstraints(Modifier.fillMaxWidth().then(if (s > 1f) Modifier.clipToBounds() else Modifier)) {
                val mw: Dp = minOf(500.dp, maxWidth)
                val mh: Dp = pic?.let { mw * (it.h / it.w) } ?: (mw * 1.56f)
                val ox = with(LocalDensity.current) { ((maxWidth - mw) / 2).toPx() }
                val r1 = 13 * dn; val r2 = 17 * dn; val rc = 14 * dn
                // 묶음을 펼치면 겹치지 않게 살짝 벌린다 (옛 pinLayer — 둘레 4.5%)
                fun spread(g: PinGroup, k: Int): Pair<Double, Double> {
                    val n = g.items.size; if (n <= 1) return 0.0 to 0.0
                    val a = k.toDouble() / n * Math.PI * 2; return Math.cos(a) * 4.5 to Math.sin(a) * 4.5
                }
                Box(Modifier.fillMaxWidth().height(mh)
                    .pointerInput(groups, clu, sel, target, kind, ox) {
                        awaitEachGesture {
                            val down = awaitFirstDown(requireUnconsumed = false)
                            var moved = 0f; var pinched = false; var prevD = 0f
                            while (true) {
                                val ev = awaitPointerEvent()
                                val on = ev.changes.filter { it.pressed }
                                if (on.isEmpty()) break
                                if (on.size >= 2) {
                                    val a = on[0].position; val b = on[1].position
                                    val dd = (a - b).getDistance(); val m = (a + b) / 2f
                                    if (prevD > 0f && dd > 0f) zoomAt(dd / prevD, m.x - ox, m.y)
                                    prevD = dd; pinched = true
                                    ev.changes.forEach { it.consume() }
                                } else {
                                    prevD = 0f
                                    val ch = on[0]; val dl = ch.positionChange()
                                    moved += kotlin.math.abs(dl.x) + kotlin.math.abs(dl.y)
                                    if (s > 1f) { tx += dl.x; ty += dl.y; clamp(); ch.consume() }
                                }
                            }
                            if (pinched || moved >= 6 * dn) return@awaitEachGesture
                            val W = mapPx.width.toFloat(); val H = mapPx.height.toFloat()
                            if (W <= 0 || H <= 0) return@awaitEachGesture
                            val lx = (down.position.x - ox - tx) / s; val ly = (down.position.y - ty) / s
                            // 핀 · 묶음을 먼저 본다 (옛 onclick … event.stopPropagation())
                            for ((gi, g) in groups.withIndex().reversed()) {
                                if (g.items.size > 1 && clu != gi) {
                                    if (Math.hypot((lx - g.x / 100 * W).toDouble(), (ly - g.y / 100 * H).toDouble()) <= rc) {
                                        PinMv.clu.value = if (clu == gi) null else gi; PinMv.sel.value = null; return@awaitEachGesture
                                    }
                                    continue
                                }
                                g.items.forEachIndexed { k, i ->
                                    val pp = PinMv.pinAt(d, i) ?: return@forEachIndexed
                                    val (dx, dy) = spread(g, k)
                                    val px = ((pp.n("x") ?: 0.0) + dx) / 100 * W; val py = ((pp.n("y") ?: 0.0) + dy) / 100 * H
                                    val id = i.s("id") ?: return@forEachIndexed
                                    if (Math.hypot(lx - px, ly - py) <= (if (sel == id) r2 else r1)) {
                                        // 옛 pinTap — 한 번 누르면 이름, 다시 누르면 열린다
                                        if (sel == id) { PinMv.sel.value = null; PinMv.open.value = PinMv.Open(pinKindOf(i, cur), id) }
                                        else PinMv.sel.value = id
                                        return@awaitEachGesture
                                    }
                                }
                            }
                            // 옛 mrMapClick — 핀 지정 중이면 그 자리
                            val tg = target ?: return@awaitEachGesture
                            val x = Math.round(lx / W * 1000) / 10.0; val y = Math.round(ly / H * 1000) / 10.0
                            if (x < 0 || x > 100 || y < 0 || y > 100) return@awaitEachGesture
                            val pin = buildJsonObject { put("map", kind); put("x", x); put("y", y) }
                            PinMv.target.value = null
                            PinMv.setView(PinMv.subOf(tg.type), tg.back)     // 도면에서 시작했으면 도면에, 목록에서 왔으면 목록으로
                            if (tg.fresh) {
                                // 옛 pinNewRec — 이 자리에서 그 갈래의 빈 기록을 만든다 (창에서 취소하면 남기지 않는다)
                                val k = when (tg.type) { "repair" -> Kinds.repair; "maint" -> Kinds.maint; else -> Kinds.gear }
                                val o = JsonObject(k.fresh() + ("pin" to pin))
                                PinMv.open.value = PinMv.Open(tg.type, o.s("id") ?: "", o)
                            } else scope.launch {
                                val b = Store.cur.value ?: return@launch
                                val coll = if (tg.type == "repair") "repair" else "maint"
                                val o = Store.getRec(b, coll, tg.id ?: return@launch) ?: return@launch
                                Store.putRec(b, coll, JsonObject(o + mapOf("pin" to pin, "_m" to JsonPrimitive(System.currentTimeMillis()))), push = true)
                                PinMv.open.value = PinMv.Open(tg.type, tg.id)
                            }
                        }
                    }) {
                    Box(Modifier.align(Alignment.TopCenter).size(mw, mh).onSizeChanged { mapPx = it; clamp() }
                        .graphicsLayer { transformOrigin = TransformOrigin(0f, 0f); scaleX = s; scaleY = s; translationX = tx; translationY = ty }) {
                        pic?.let { p ->
                            val photo = p is Pic.Bmp && p.photo
                            Box(Modifier.fillMaxSize().then(if (photo) Modifier.shadow(15.dp, RoundedCornerShape(12.dp), ambientColor = Color.Black, spotColor = Color.Black) else Modifier)
                                .clip(RoundedCornerShape(12.dp))) { PicView(p, Modifier.fillMaxSize()) }
                        }
                        Canvas(Modifier.fillMaxSize()) { drawShapeList(plan, look, dn) }
                        // 옛 pinLayer
                        val W = mapPx.width.toFloat(); val H = mapPx.height.toFloat()
                        if (W > 0 && H > 0) groups.forEachIndexed { gi, g ->
                            if (g.items.size > 1 && clu != gi) {
                                Box(Modifier.at((g.x / 100 * W).toFloat(), (g.y / 100 * H).toFloat()).size(28.dp)
                                    .shadow(4.dp, CircleShape).background(OldColor.of(0x2B3A4A, look), CircleShape)
                                    .border(2.dp, Color.White.copy(alpha = .92f), CircleShape), contentAlignment = Alignment.Center) {
                                    Text(g.items.size.toString(), color = Color.White, fontSize = px(12f), fontWeight = FontWeight.Bold)
                                }
                                return@forEachIndexed
                            }
                            g.items.forEachIndexed { k, i ->
                                val pp = PinMv.pinAt(d, i) ?: return@forEachIndexed
                                val (dx, dy) = spread(g, k)
                                val px = (((pp.n("x") ?: 0.0) + dx) / 100 * W).toFloat(); val py = (((pp.n("y") ?: 0.0) + dy) / 100 * H).toFloat()
                                val on = sel == i.s("id")
                                val ty2 = pinKindOf(i, cur)
                                val ico = when (ty2) { "gear" -> gearIcon(d, i); "maint" -> "🔧"; else -> PIN_ICON[i.s("status")] ?: "!" }
                                Box(Modifier.at(px, py).size(if (on) 34.dp else 26.dp).shadow(if (on) 8.dp else 4.dp, CircleShape)
                                    .background(OldColor.of(pinColor(d, i, cur), look), CircleShape)
                                    .border(2.dp, Color.White.copy(alpha = .92f), CircleShape), contentAlignment = Alignment.Center) {
                                    Text(ico, fontSize = px(if (on) 16f else 13f), color = Color.White)
                                }
                                if (on) {
                                    val st = if (ty2 == "repair") RP_LABEL[i.s("status")]?.let { t(it) } ?: "" else ""
                                    val nm = (i.s("name")?.ifEmpty { null } ?: i.s("title")?.ifEmpty { null }) ?: t("(이름 없음)")
                                    Row(Modifier.at(px, py, 6 * dn).background(Color(0xDB0B1017), RoundedCornerShape(20.dp))
                                        .border(1.dp, Color.White.copy(alpha = .18f), RoundedCornerShape(20.dp)).padding(horizontal = 9.dp, vertical = 3.dp)) {
                                        Text(nm, color = Color.White, fontSize = px(11f), maxLines = 1)
                                        if (st.isNotEmpty()) Text(st, Modifier.padding(start = 5.dp), color = Color(0xFF9AA8B6), fontSize = px(11f), maxLines = 1)
                                    }
                                }
                            }
                        }
                    }
                }
                // 옛 .mrzoom — + − ⤢ 🖼 ⛵ 📚 (더 넣은 도면은 ✎ 🗑)
                Column(Modifier.align(Alignment.TopEnd).padding(top = 8.dp, end = 8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    MrZoomBtn("+", t("확대")) { zoomAt(1.5f, mapPx.width / 2f, mapPx.height / 2f) }
                    MrZoomBtn("−", t("축소")) { zoomAt(1 / 1.5f, mapPx.width / 2f, mapPx.height / 2f) }
                    MrZoomBtn("⤢", t("전체 보기")) { s = 1f; tx = 0f; ty = 0f; clamp() }
                    MrZoomBtn("🖼", t("도면 사진 변경")) { if (canEdit("잠금 상태에서는 도면을 바꿀 수 없습니다")) up.album() }
                    if (!locked) MrZoomBtn("⛵", t("기본 도면에서 선택")) { pick = "builtin" }
                    MrZoomBtn("📚", t("공개 도면에서 선택")) { if (canEdit()) pick = "lib" }
                    // 옛 dgPub[k] ? 🌐(비공개로) : dgRef[k] ? 🔒(공개하기) : 없음
                    val rr = dg.raw(kind)
                    if (rr?.b("pub") == true) MrZoomBtn("🌐", t("비공개로 전환 (현재 공개 중)")) { setPublic(kind, false) }
                    else if (rr?.s("ref")?.startsWith("lib:") == true) MrZoomBtn("🔒", t("이 도면 공개하기")) { setPublic(kind, true) }
                    if (!dg.fixed(kind)) {
                        MrZoomBtn("✎", t("도면 이름 변경")) { if (canEdit()) naming = kind }
                        MrZoomBtn("🗑", t("이 도면 삭제")) { if (canEdit()) scope.launch { dgDrop(d, dg, kind) } }
                    }
                }
            }
        }
    }
    pick?.let { p -> DgPick(p, kind) { pick = null } }
    naming?.let { k ->
        // 옛 dgAdd · dgRename — 이름 칸 하나
        AskText(t("도면 이름"), if (k.isEmpty()) "" else dg.name(k), ph = if (k.isEmpty()) "예: 전기 배선도" else "",
            check = { v -> if (v.trim().isEmpty()) t("이름을 입력해 주세요.") else null }) { v ->
            naming = null
            val n = v?.trim() ?: return@AskText
            if (k.isEmpty()) {
                // 열쇠는 겹치면 안 된다 — 시각+난수 (옛 dgNewKey)
                val key = "d" + System.currentTimeMillis().toString(36) + (46656 + (Math.random() * 1632959).toInt()).toString(36).takeLast(3)
                Store.put("dgimgs", buildJsonObject { put("id", key); put("name", n) })
                setKind(key)                                 // 바로 그 도면으로 — 그림을 올리라고
            } else {
                val old = dg.raw(k)
                Store.put("dgimgs", JsonObject((old ?: buildJsonObject { put("id", k) }) + ("name" to JsonPrimitive(n))))
            }
        }
    }
}

// 옛 dgDrop — 지우기 전에 그 도면에 찍힌 핀이 몇인지 말한다 · 되돌리기
private suspend fun dgDrop(d: Gear.Db, dg: DgList, k: String) {
    if (dg.fixed(k)) { Say.tell(t("평면도와 측면도는 지울 수 없습니다.")); return }
    val name = dg.name(k)
    val n = (Gear.gearRows(d) + d.maint + d.repair).distinctBy { it.s("id") }.count { PinMv.pinAt(d, it)?.s("map") == k }
    val msg = I18n.tsub("「{name}」 도면을 삭제합니다.", mapOf("name" to name)) +
        (if (n > 0) "\n\n" + I18n.tsub("이 도면에 표시한 핀 {n}개도 함께 표시되지 않습니다.", mapOf("n" to n)) else "") +
        "\n\n" + t("「되돌리기」로 복원할 수 있습니다.")
    if (!Say.ask(msg, ok = t("삭제"), warn = true)) return
    val rec = dg.raw(k) ?: return
    Store.purge("dgimgs", listOf(rec))
    PinMv.kind.value = dg.keys.first()
    Say.snack(I18n.tsub("「{name}」 도면을 삭제했습니다.", mapOf("name" to name)), "good", t("되돌리기")) { Store.put("dgimgs", rec) }
}

@Composable
private fun MrZoomBtn(label: String, desc: String, onClick: () -> Unit) {
    // 옛 .mrzoom button — 32×32 · 둥근 8 · #2A3B4C 테두리 · rgba(11,16,23,.82) 바탕 · #DFE6EE 글씨 16
    Box(Modifier.size(32.dp).clip(RoundedCornerShape(8.dp)).background(Color(0xD10B1017))
        .border(1.dp, Color(0xFF2A3B4C), RoundedCornerShape(8.dp)).clickable(onClickLabel = desc) { onClick() },
        contentAlignment = Alignment.Center) { Text(label, color = Color(0xFFDFE6EE), fontSize = px(16f)) }
}

/**
 * 기록 창의 「도면」 줄 (옛 openMR pinBtns — 정기점검 · 장비 · 수리)
 *   핀 지정 / 핀 이동 · 핀 삭제 · 도면에서 보기
 *   onLeave — 지금 고친 것을 저장하고 창을 닫는다 (옛 앱 창은 고치는 그대로 저장됐다)
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun PinRow(type: String, o: JsonObject, edit: Boolean, set: (JsonObject) -> Unit, onLeave: () -> Unit) {
    val d by Gear.db.collectAsState()
    val dg = rememberDgList()
    val pin = o["pin"] as? JsonObject
    Column {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(t("도면"), fontSize = px(13f), color = MaterialTheme.colorScheme.onSurfaceVariant)
            HelpBtn("pin")
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (edit) OutlinedButton({
                // 옛 pinStart — 도면이 한 장도 없으면 찍을 자리가 없다. 빈 화면을 띄우지 말고 말해 준다
                if (!dg.has("plan") && !dg.has("side")) {
                    Say.tell(t("먼저 도면을 추가해 주세요.\n\n도면 화면에서 기본 도면을 선택하거나 사진을 올릴 수 있습니다."), big = true)
                    return@OutlinedButton
                }
                // ★ 기본값이 측면도인데 측면도까지 올린 사람은 드물다
                val k = PinMv.kind.value
                if (!dg.has(k)) PinMv.kind.value = if (k == "side") "plan" else "side"
                val id = o.s("id") ?: return@OutlinedButton
                onLeave()
                PinMv.start(type, id)
            }) { Text(t(if (pin != null) "핀 이동" else "핀 지정")) }
            if (pin != null) {
                if (edit) OutlinedButton({ set(JsonObject(o + ("pin" to JsonNull))) }) { Text(t("핀 삭제")) }
                OutlinedButton({
                    val pp = PinMv.pinAt(d, o) ?: return@OutlinedButton
                    val id = o.s("id") ?: return@OutlinedButton
                    onLeave()
                    PinMv.show(type, id, pp)
                }) { Text(t("도면에서 보기")) }
            }
        }
    }
}
