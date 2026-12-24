package kr.baetnil.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.data.Json
import kr.baetnil.app.t

// ── 정기점검 · 수리목록 목록 (옛 앱 renderMaintList · maintCounts · maintFilter · setMaintMode · grpFold · toggleGrp ·
//    renderRepairList · RP_ORDER · toggleDone · mrFindQ · mrFindBox · mrFindHit)
object MrList {
    val mode = MutableStateFlow("all")                       // 옛 maintMode — all · late · soon
    val q = MutableStateFlow(mapOf<String, String>())        // 옛 mrFindQ — 칸마다 찾는 말
    val fold = MutableStateFlow(load())                      // 옛 grpFold (bt_gfold)
    private fun load(): Set<String> = runCatching {
        (Json.parse(Store.prefGet("bt_gfold") ?: "{}") as JsonObject).filter { (it.value as? JsonPrimitive)?.booleanOrNull == true }.keys
    }.getOrDefault(emptySet())
    fun toggle(g: String) {
        val n = if (g in fold.value) fold.value - g else fold.value + g
        fold.value = n
        Store.prefSet("bt_gfold", Json.str(JsonObject(n.associateWith { JsonPrimitive(true) })))
    }
    // 옛 gearFold · toggleGearGrp — 장비 목록의 접기는 정비 목록과 따로 기억한다 (bt_gfold_gear)
    //   「전기」 를 정비에서 접었다고 장비까지 접히면 안 된다
    val gfold = MutableStateFlow(loadG())
    private fun loadG(): Set<String> = runCatching {
        (Json.parse(Store.prefGet("bt_gfold_gear") ?: "{}") as JsonObject).filter { (it.value as? JsonPrimitive)?.booleanOrNull == true }.keys
    }.getOrDefault(emptySet())
    fun toggleGear(g: String) {
        val n = if (g in gfold.value) gfold.value - g else gfold.value + g
        gfold.value = n
        Store.prefSet("bt_gfold_gear", Json.str(JsonObject(n.associateWith { JsonPrimitive(true) })))
    }
    // 옛 renderGear — 계통마다 묶음(GEAR_SYS 차례, 맨 끝 「기타」), 안은 이름 차례. 머리줄은 접기 · 빨강(고장·기한 지남) · 노랑(임박) · 개수.
    //   찾는 중에는 접어 둔 계통도 편다 — 걸렸는데 안 보이면 못 찾은 줄 안다
    fun gearBody(scope: LazyListScope, rows: List<JsonObject>, q: String, folded: Set<String>, row: @Composable (JsonObject) -> Unit) {
        val ko = java.text.Collator.getInstance(java.util.Locale.KOREAN)
        val d = Gear.db.value; val vr = Logic.vrFlow.value
        (Gear.SYS + "기타").filter { sy -> rows.any { Gear.sysOf(it) == sy } }.forEach { sy ->
            val arr = rows.filter { Gear.sysOf(it) == sy }.sortedWith { a, b -> ko.compare(Gear.label(a), Gear.label(b)) }
            val st = arr.map { Gear.state(d, it.s("id") ?: "", vr).k }
            val closed = q.isBlank() && sy in folded
            scope.item(key = "gs:$sy") { GrpHead(t(sy), closed, st.count { it == "late" }, st.count { it == "soon" }, arr.size) { toggleGear(sy) } }
            if (!closed) scope.items(arr, key = { it.s("id") ?: "" }) { row(it) }
        }
    }
    fun setQ(kind: String, v: String) { q.value = q.value + (kind to v) }
    private fun norm(s: String) = s.lowercase().trim()
    // 옛 mrFindHit — 이름 · 제목 · 메모 · 제조사 · 모델 · 계통 … 과 이어진 장비 이름. 띄어 쓴 말이 다 걸려야 한다
    fun hitQ(o: JsonObject, q: String): Boolean {
        if (q.isBlank()) return true
        val see = listOf("name", "title", "note", "memo", "maker", "model", "sn", "grp", "sys", "kind", "label", "manual").mapNotNull { o.s(it)?.ifEmpty { null } }.toMutableList()
        Gear.gearOf(Gear.db.value, o.s("gearId"))?.let { see.add(Gear.label(it)) }
        val hay = norm(see.joinToString(" "))
        return norm(q).split(Regex("\\s+")).filter { it.isNotEmpty() }.all { hay.contains(it) }
    }
    private fun days(o: JsonObject) = Logic.mStatus(o, Logic.vrFlow.value).days
    fun late(o: JsonObject) = days(o)?.let { it < 0 } == true
    fun soon(o: JsonObject) = days(o)?.let { it >= 0 && it <= Logic.soonDays(o) } == true
    fun hitMaint(o: JsonObject, m: String, q: String) = when (m) { "late" -> late(o); "soon" -> soon(o); else -> true } && hitQ(o, q)

    // 계통마다 묶음 — 머리줄(접기 · 빨강 · 노랑 · 개수), 안은 남은 날이 적은 것부터
    fun maintBody(scope: LazyListScope, rows: List<JsonObject>, m: String, folded: Set<String>, row: @Composable (JsonObject) -> Unit) {
        // 옛 renderMaintList — 계통 차례는 allGrps (선종 차례 → 기록에만 있는 것 → 기타), 계통이 빈 것은 맨 끝
        val order = BoatType.allGrps(Store.boatNowOrNull()?.s("type"), rows).filter { g -> rows.any { (it.s("grp") ?: "") == g } } +
            (if (rows.any { (it.s("grp") ?: "").isEmpty() }) listOf("") else emptyList())
        order.forEach { g ->
            val arr = rows.filter { (it.s("grp") ?: "") == g }.sortedWith(Comparator { a, b ->
                val da = days(a); val db = days(b)
                when { da == null && db == null -> (a.s("name") ?: "").compareTo(b.s("name") ?: ""); da == null -> 1; db == null -> -1; else -> da.compareTo(db) }
            })
            val red = arr.count(::late); val yel = arr.count(::soon)
            val closed = m == "all" && g in folded
            scope.item(key = "g:$g") { GrpHead(if (g.isEmpty()) "" else t(g), closed, red, yel, arr.size) { toggle(g) } }
            if (!closed) scope.items(arr, key = { it.s("id") ?: "" }) { row(it) }
        }
    }
    // 고장 · 진행 중이 위, 완료된 수리는 접어 둔다(찾는 중에는 편다)
    fun repairBody(scope: LazyListScope, rows: List<JsonObject>, q: String, showDone: Boolean, row: @Composable (JsonObject) -> Unit) {
        val rk = mapOf("open" to 0, "progress" to 1)
        val open = rows.filter { it.s("status") != "done" }.sortedWith(compareBy<JsonObject> { rk[it.s("status")] ?: 0 }.thenByDescending { it.s("created") ?: "" })
        val done = rows.filter { it.s("status") == "done" }.sortedByDescending { it.s("doneDate") ?: "" }
        if (open.isEmpty()) scope.item(key = "none") {
            Text(t(if (q.isNotBlank()) "검색 결과 없음" else "진행 중인 항목이 없습니다"), Modifier.fillMaxWidth().padding(vertical = 18.dp),
                textAlign = androidx.compose.ui.text.style.TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        scope.items(open, key = { it.s("id") ?: "" }) { row(it) }
        if (done.isNotEmpty()) {
            val on = showDone || q.isNotBlank()
            scope.item(key = "done") { GrpHead(t("완료된 수리"), !on, 0, 0, done.size) { PinMv.showDone.value = !PinMv.showDone.value } }
            if (on) scope.items(done, key = { it.s("id") ?: "" }) { row(it) }
        }
    }
}

@Composable
private fun GrpHead(name: String, closed: Boolean, red: Int, yel: Int, n: Int, onTap: () -> Unit) {
    // 옛 마지막 규칙 — .ghead{margin:32px 20px 2px; padding:0 2px 9px; gap 8px; border-bottom rgba(255,255,255,.055)}
    //   b{10.5px; 600; #8FA6BA; .15em} · .garr{#7089A0; 10px} · .gsum{11px; 700; var(--tm); .8} · .gdot{5px} · .gcnt{10.5px; #8AA0B4}
    val look = lookOf(Store.theme.collectAsState().value)
    val tm = OldColor.of(0x8AA0B4, look)
    Column(Modifier.fillMaxWidth().clickable(onClick = onTap).padding(top = 32.dp, bottom = 2.dp)) {
        Row(Modifier.fillMaxWidth().padding(start = 2.dp, end = 2.dp, bottom = 9.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(if (closed) "▸" else "▾", Modifier.width(10.dp), color = OldColor.of(0x7089A0, look), fontSize = 10.sp)
            Text(name, fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0x8FA6BA, look), letterSpacing = 0.15.em)
            if (red > 0 || yel > 0) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                val gs = tm.copy(alpha = tm.alpha * 0.8f)
                if (red > 0) { Box(Modifier.size(5.dp).background(OldColor.of(0xF05B52, look), CircleShape)); Text(red.toString(), fontSize = 11.sp, fontWeight = FontWeight.Bold, color = gs) }
                if (yel > 0) { Box(Modifier.size(5.dp).background(OldColor.of(0xE8B33C, look), CircleShape)); Text(yel.toString(), fontSize = 11.sp, fontWeight = FontWeight.Bold, color = gs) }
            }
            Spacer(Modifier.weight(1f))
            Text(n.toString(), fontSize = 10.5.sp, color = tm)
        }
        HorizontalDivider(color = OldColor.of(0xFFFFFF, 0.055, look))
    }
}

// 정기점검 머리 — 전체 · 기한 초과 · 임박 (있을 때만) · 찾기
@Composable
fun MaintHead(all: List<JsonObject>) {
    if (all.isEmpty()) return
    val m by MrList.mode.collectAsState()
    val vr by Logic.vrFlow.collectAsState()
    val late = remember(all, vr) { all.count(MrList::late) }
    val soon = remember(all, vr) { all.count(MrList::soon) }
    // 옛 renderMaintList — .subrow 안 .tab.mflt (.red 글 #FF9A8A · .yel 글 #F0C98A, 고르면 .tab.on), .subrow button 15px 450 (on 550)
    val look = lookOf(Store.theme.collectAsState().value)
    Column(Modifier.fillMaxWidth().padding(top = 8.dp)) {
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            @Composable fun mf(key: String, label: String, fg: Int) { val on = m == key
                Text(label, Modifier.oldTab(on, look) { MrList.mode.value = key }, fontSize = 15.sp, maxLines = 1, letterSpacing = (-0.015).em,
                    fontWeight = if (on) FontWeight(550) else FontWeight(450), color = OldColor.of(if (on) 0xCFE6F7 else fg, look)) }
            mf("all", t("전체") + " " + all.size, 0xD6E2EC)
            if (late > 0) mf("late", t("기한 초과") + " " + late, 0xFF9A8A)
            if (soon > 0) mf("soon", t("임박") + " " + soon, 0xF0C98A)
        }
        MrFindBox("maint")
    }
}

// 옛 mrFindBox — 「찾기」 한 칸
@Composable
fun MrFindBox(kind: String) {
    val q by MrList.q.collectAsState()
    // 옛 .qbox — 돋보기 · 바탕 rgba(0,0,0,.30) · 테두리 rgba(255,255,255,.10) · 모서리 13 · 위 12 아래 10 (글자는 16 — 사장님 규칙)
    Box(Modifier.fillMaxWidth().padding(top = 12.dp, bottom = 10.dp)) { SearchBox(t("찾기"), q[kind] ?: "") { MrList.setQ(kind, it) } }
}
