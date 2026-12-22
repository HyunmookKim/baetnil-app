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
        val order = rows.map { it.s("grp") ?: "" }.distinct()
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
    val sem = LocalSem.current
    Row(Modifier.fillMaxWidth().clickable(onClick = onTap).padding(top = 14.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(if (closed) "▸" else "▾", color = sem.muted)
        Text(name, fontWeight = FontWeight.Bold)
        if (red > 0) { Box(Modifier.size(8.dp).background(sem.red, CircleShape)); Text(red.toString(), fontSize = 12.sp) }
        if (yel > 0) { Box(Modifier.size(8.dp).background(sem.amber, CircleShape)); Text(yel.toString(), fontSize = 12.sp) }
        Spacer(Modifier.weight(1f))
        Text(n.toString(), fontSize = 12.sp, color = sem.muted)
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
    val sem = LocalSem.current
    Column(Modifier.fillMaxWidth().padding(top = 8.dp)) {
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            FilterChip(m == "all", { MrList.mode.value = "all" }, { Text(t("전체") + " " + all.size) })
            if (late > 0) FilterChip(m == "late", { MrList.mode.value = "late" }, { Text(t("기한 초과") + " " + late, color = sem.red) })
            if (soon > 0) FilterChip(m == "soon", { MrList.mode.value = "soon" }, { Text(t("임박") + " " + soon, color = sem.amber) })
        }
        MrFindBox("maint")
    }
}

// 옛 mrFindBox — 「찾기」 한 칸
@Composable
fun MrFindBox(kind: String) {
    val q by MrList.q.collectAsState()
    OutlinedTextField(q[kind] ?: "", { MrList.setQ(kind, it) }, Modifier.fillMaxWidth().padding(top = 8.dp), singleLine = true,
        placeholder = { Text(t("찾기"), fontSize = 16.sp) }, textStyle = LocalTextStyle.current.copy(fontSize = 16.sp))
}
