package kr.baetnil.app.ui

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.serialization.json.JsonObject
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ── 리뷰 목록의 찾아 들어오는 문 다섯 개 (옛 앱 partsDoors · partsFind · idxKeys · idxMine · myProdKeys · myKinds ·
//    rvDoor · rvOpen · setRvDoor · rvDoorOpen). 문 이름을 한 줄에 세우고, 누른 것만 아래에 펼친다.
object RvDoor {
    data class N(val k: String, val n: Int)
    data class D(val prod: List<N>, val kind: List<N>, val sys: List<N>, val mine: Int, val all: Int)
    val door = MutableStateFlow<Pair<String, String>?>(null)    // ("mine","1") · ("kind", 값) …
    val open = MutableStateFlow("")
    private fun keys(x: JsonObject) = Triple(Pub.prodKey(x.s("maker"), x.s("model")), (x.s("kind") ?: "").trim(), (x.s("sys") ?: "").trim())
    private fun mineSets(): Pair<Set<String>, Set<String>> {
        val g = Gear.gearAll(Gear.db.value)
        return g.mapNotNull { Pub.prodKey(it.s("maker"), it.s("model")).ifEmpty { null } }.toSet() to
            g.mapNotNull { (it.s("kind") ?: "").trim().ifEmpty { null } }.toSet()
    }
    private fun mine(x: JsonObject, s: Pair<Set<String>, Set<String>>): Boolean {
        val (p, k, _) = keys(x)
        return (p.isNotEmpty() && p in s.first) || (k.isNotEmpty() && k in s.second)
    }
    fun doors(rows: List<JsonObject>): D {
        val prod = HashMap<String, Int>(); val kind = HashMap<String, Int>(); val sys = HashMap<String, Int>()
        val ms = mineSets(); var m = 0
        rows.forEach { x ->
            val (p, k, s) = keys(x)
            if (p.isNotEmpty()) prod[p] = (prod[p] ?: 0) + 1
            if (k.isNotEmpty()) kind[k] = (kind[k] ?: 0) + 1
            if (s.isNotEmpty()) sys[s] = (sys[s] ?: 0) + 1
            if (mine(x, ms)) m++
        }
        fun list(o: Map<String, Int>) = o.map { N(it.key, it.value) }.sortedWith(compareByDescending<N> { it.n }.thenBy { it.k })
        return D(list(prod), list(kind), list(sys), m, rows.size)
    }
    fun hit(x: JsonObject, d: Pair<String, String>?): Boolean {
        val (k, v) = d ?: return true
        val (p, kk, s) = keys(x)
        return when (k) { "mine" -> mine(x, mineSets()); "prod" -> p == v; "kind" -> kk == v; "sys" -> s == v; else -> true }
    }
    fun set(k: String, v: String) { door.value = if (k.isNotEmpty() && v.isNotEmpty()) k to v else null; if (k.isEmpty()) open.value = "" }
    fun toggle(k: String) { open.value = if (open.value == k) "" else k }
    // 잘 채운 것이 위로. 같으면 최근 것이 위로 (옛 renderReviews — 광고 글은 아래로)
    fun order(l: List<JsonObject>) = l.sortedWith(compareByDescending<JsonObject> { Pub.rvFull(it) }.thenByDescending { it.s("date") ?: "" })
    // 줄 밑 — 사용 기간 · 재구매 · 가격 · 사진 수
    fun tags(r: JsonObject): String {
        val out = ArrayList<String>()
        r.s("used")?.takeIf { it.isNotEmpty() }?.let { out.add(Oth.rvUsedName(it)) }
        when (r["again"]?.toString()) { "true" -> out.add(t("재구매 의사 있음")); "false" -> out.add(t("재구매 의사 없음")) }
        Pub.rvPrice(r["price"])?.let { n -> out.add(java.text.NumberFormat.getInstance().format(n) + t(r.s("cur")?.ifEmpty { null } ?: "원")) }
        val np = r.arr("photos").size
        if (np > 0) out.add(I18n.tsub("사진 {n}", mapOf("n" to np)))
        return out.filter { it.isNotEmpty() }.joinToString(" · ")
    }
}

@Composable
fun ReviewHead(all: List<JsonObject>) {
    if (all.isEmpty()) return
    val cur by RvDoor.door.collectAsState()
    val open by RvDoor.open.collectAsState()
    val gdb by Gear.db.collectAsState()
    val d = remember(all, gdb) { RvDoor.doors(all) }
    val name = mapOf("prod" to "제품", "kind" to "부품 종류", "sys" to "계통")
    Column(Modifier.fillMaxWidth().padding(top = 8.dp)) {
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            FilterChip(cur == null, { RvDoor.set("", "") }, { Text(t("전체") + " " + d.all) })
            if (d.mine > 0) FilterChip(cur?.first == "mine", { RvDoor.set("mine", "1") }, { Text(t("내 배 관련") + " " + d.mine) })
            listOf("kind" to d.kind, "sys" to d.sys, "prod" to d.prod).filter { it.second.isNotEmpty() }.forEach { (k, l) ->
                FilterChip(open == k || cur?.first == k, { RvDoor.toggle(k) }, { Text(t(name[k] ?: k) + " " + l.size + " " + if (open == k) "▴" else "▾") })
            }
        }
        val l = when (open) { "prod" -> d.prod; "kind" -> d.kind; "sys" -> d.sys; else -> emptyList() }
        if (l.isNotEmpty()) Row(Modifier.horizontalScroll(rememberScrollState()).padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically) {
            l.take(8).forEach { x ->
                val lab = if (open == "prod") Pub.rvTitle(all.firstOrNull { Pub.prodKey(it.s("maker"), it.s("model")) == x.k }) else t(x.k)
                FilterChip(cur == (open to x.k), { RvDoor.set(open, x.k) }, { Text(lab + " " + x.n) })
            }
            if (l.size > 8) Text(I18n.tsub("외 {n}", mapOf("n" to l.size - 8)), fontSize = 13.sp, color = LocalSem.current.muted)
        }
    }
}
