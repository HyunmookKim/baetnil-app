package kr.baetnil.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 오늘 — 옛 앱 renderHome 카드 차례 그대로: 출항 가능 여부 → 체크리스트 → 곧 만료되는 서류 → 재고 부족 → 곧 해야 할 정비 → 수리 필요.
//   글자 색도 옛 앱 그대로(지남·없음 #F05B52, 임박·진행중 #E8B33C). 카드를 누르면 그 화면으로 간다.

@Composable
fun Today(go: (main: Main, sub: String, inner: String?) -> Unit) {
    val boat by Store.boat.collectAsState(initial = null)
    val vr by Logic.vrFlow.collectAsState()
    val items by Store.recs("items").collectAsState(initial = emptyList())
    val checkt by Store.recs("checkt").collectAsState(initial = emptyList())
    val vdocs by Store.recs("vdocs").collectAsState(initial = emptyList())
    val maint by Store.recs("maint").collectAsState(initial = emptyList())
    val repair by Store.recs("repair").collectAsState(initial = emptyList())
    val tick by Store.ckTick.collectAsState()
    val sem = LocalSem.current
    val RED = sem.red; val AMBER = sem.amber
    val wxNow by Wx.wx.collectAsState()
    val wxErr by Wx.err.collectAsState()
    val ctx = androidx.compose.ui.platform.LocalContext.current
    val spotVer by kr.baetnil.app.data.Spots.ver.collectAsState()
    val place = remember(boat, spotVer) { wxPlace(ctx, boat) }
    LaunchedEffect(place) { place?.let { Wx.load(it.lat, it.lon) } }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp), contentPadding = PaddingValues(vertical = 8.dp)) {
        item(key = "wx") {
            HomeCard(t("출항 가능 여부"), t("날씨 · 물때"), { go(Main.Home, "wx", null) }) {
                val n = if (place != null) Wx.now() else null
                when {
                    place == null -> Text(t("날씨를 볼 위치를 아직 선택하지 않았습니다.") + "\n" + t("배를 등록하지 않아도 날씨와 물때는 볼 수 있습니다."), color = MaterialTheme.colorScheme.onSurfaceVariant)
                    n == null -> Text(t(if (wxErr) "날씨 정보를 불러오지 못했습니다" else "날씨 정보를 불러오는 중입니다…"), color = MaterialTheme.colorScheme.onSurfaceVariant)
                    else -> {
                        // 옛 앱 — 한계를 넘은 것이 있으면 「출항하지 마세요」, 주의만 있으면 「조심하세요」, 없으면 「출항해도 좋습니다」
                        val warns = Wx.warnings(boat?.get("spec") as? JsonObject, n)
                        val bad = warns.any { it.high }
                        Text(t(if (bad) "출항하지 마세요" else if (warns.isNotEmpty()) "조심하세요" else "출항해도 좋습니다"), fontWeight = FontWeight.Bold,
                            color = if (bad) RED else if (warns.isNotEmpty()) AMBER else sem.green)
                        Text(t("바람") + " " + (n.wind?.let { Math.round(it).toString() + "kt" } ?: "—") + " · " + t("돌풍") + " " + (n.gust?.let { Math.round(it).toString() + "kt" } ?: "—") +
                            " · " + t("파고") + " " + (n.wave?.let { "%.1f".format(it) + "m" } ?: "—"))
                    }
                }
            }
        }
        if (boat == null) return@LazyColumn
        val lists = Logic.ckLists(checkt)
        lists.firstOrNull()?.let { cur ->
            item(key = "ck$tick") {
                val its = Logic.ckItems(checkt, cur.s("id")!!)
                val done = Store.ckDone(cur.s("id")!!, cur.s("cycle")).let { d -> its.count { it.s("id") in d } }
                HomeCard(cur.s("name") ?: t("체크리스트"), t("점검하기"), { go(Main.Home, "check", null) }) {
                    Text("$done / ${its.size}", fontSize = 40.sp, fontWeight = FontWeight.Light)
                    Text(t("{n}개 목록 중").replace("{n}", lists.size.toString()), color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
        val dsoon = vdocs.mapNotNull { d -> Logic.vdocDue(d)?.takeIf { it.first != "ok" }?.let { d to it } }.sortedBy { it.second.second }
        if (dsoon.isNotEmpty()) item {
            HomeCard(t("곧 만료되는 서류"), t("문서"), { go(Main.Boat, "docs", "docs") }) {
                dsoon.take(4).forEach { (d, due) -> Line(if (due.first == "late") t("{n}일 지남").replace("{n}", (-due.second).toString()) else t("{n}일 남음").replace("{n}", due.second.toString()),
                    if (due.first == "late") RED else AMBER, d.s("title")?.ifBlank { null } ?: t("서류")) }
            }
        }
        val low = Logic.stockLow(items)
        if (low.isNotEmpty()) item {
            HomeCard(t("재고 부족"), t("적재표"), { go(Main.Boat, "stow", null) }) {
                low.take(4).forEach { o ->
                    val u = o.it.s("unit") ?: ""
                    Line(if (o.have == 0.0) t("없음") else num(o.have) + u, if (o.have == 0.0) RED else AMBER,
                        (o.it.s("name") ?: "") + "  " + t("(최소 {n})").replace("{n}", num(o.need) + u))
                }
            }
        }
        val soon = maint.filter { it.s("typ").isNullOrEmpty() }.map { it to Logic.mStatus(it, vr) }.filter { it.second.k == "late" || it.second.k == "soon" }
        if (soon.isNotEmpty()) item {
            HomeCard(t("곧 해야 할 정비"), t("정기점검"), { go(Main.Boat, "gear", "maint") }) {
                soon.take(4).forEach { (x, s) -> Line(t(if (s.k == "late") "기한 지남" else "임박"), if (s.k == "late") RED else AMBER, x.s("name") ?: "") }
            }
        }
        // 옛 앱 — 오늘 할 일 (myTasks · openMyTasks)
        val mine = Tasks.mine(maint, checkt, vr)
        if (mine.isNotEmpty()) item {
            HomeCard(t("내 할 일"), t("할 일"), { Go.tab.value = "tasks" }) {
                mine.take(4).forEach { Text(it.name) }
            }
        }
        val rp = repair.filter { it.s("status") != "done" }
        if (rp.isNotEmpty()) item {
            HomeCard(t("수리 필요"), t("수리"), { go(Main.Boat, "maint", "repair") }) {
                rp.take(4).forEach { x -> Line(t(if (x.s("status") == "progress") "진행중" else "고장"), if (x.s("status") == "progress") AMBER else RED,
                    x.s("name") ?: x.s("title")?.ifBlank { null } ?: t("(이름 없음)")) }
            }
        }
    }
}

private fun num(d: Double) = if (d % 1.0 == 0.0) d.toLong().toString() else d.toString()

@Composable
private fun Line(tag: String, c: Color, text: String) = Row(verticalAlignment = Alignment.CenterVertically) {
    Text(tag, color = c, fontWeight = FontWeight.Bold); Spacer(Modifier.width(8.dp)); Text(text)
}

@Composable
private fun HomeCard(title: String, btn: String, onClick: () -> Unit, body: @Composable ColumnScope.() -> Unit) {
    Card(Modifier.fillMaxWidth().clickable(onClick = onClick), colors = CardDefaults.cardColors(containerColor = LocalSem.current.card)) {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, fontWeight = FontWeight.SemiBold, fontSize = 18.sp, modifier = Modifier.weight(1f))
                OutlinedButton(onClick) { Text(btn) }
            }
            body()
        }
    }
}
