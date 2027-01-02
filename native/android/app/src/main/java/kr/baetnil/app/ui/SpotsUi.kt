package kr.baetnil.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.border
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t
import java.util.Calendar

/*
 * ★ 커뮤니티 › 정박지 — 옛 앱 renderSpots · spotCcBar · borderLine · spotViewBtns · spotMapRows · spotMapFoot · spotMapDraw · spotRowsHtml ·
 *   spotFilter · spotFind · spotsForList · setSpotKind · setSpotCc · setSpotView · openSpot · openSpotRevs · spotRevPeek · spotRevBack ·
 *   spotCmtHtml · writeSpotComment · delSpotComment · writeSpot · spotPickPlace · spotUseGPS · spotPlaceNext · spotForm · spotDepthCalc ·
 *   spotDepthAdj · spotDepthTime · spotDepthNow · spotDepthApply · spotSet · spotDir · spotFac · spotKeep · spotPhoto · spotSave · delSpot · reportSpot
 *   그대로 (index.html 40758~41850). 자료는 data/Berth.kt.
 *   ★ 로그인 없이도 읽는다. 보기 전용(잠금)이면 쓰는 단추는 안 보인다 (옛 앱 .edt).
 */

private fun sLikeN(s: JsonObject): Int = (s["likeN"] as? JsonPrimitive)?.doubleOrNull?.toInt() ?: 0
private fun sCmtN(s: JsonObject): Int = (s["cmtN"] as? JsonPrimitive)?.doubleOrNull?.toInt() ?: 0
private fun sDay10(s: JsonObject?): String = (s?.s("ts") ?: "").take(10)
private fun JsonObject.sWith(k: String, v: JsonElement): JsonObject = JsonObject(this + (k to v))
private fun strList(e: JsonElement?): List<String> = (e as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull } ?: emptyList()
private fun numText(e: JsonElement?): String {
    val p = e as? JsonPrimitive ?: return ""
    if (p is JsonNull) return ""
    if (p.isString) return p.content
    return p.doubleOrNull?.let { Oth.jsNum(it) } ?: p.content
}
private fun nmText(nm: Double): String = (if (nm < 10) String.format(java.util.Locale.US, "%.1f", nm) else Math.round(nm).toString()) + " NM"

// ★ 뱃일은 항해용 앱이 아니다 — 정박지 화면에 늘 붙인다 (옛 앱 spotDisclaimer)
@Composable
private fun SpotDisclaimer() {
    // 옛 .hwarn(마지막 규칙) — 12.5px · #E9A79E · 줄 1.65 · 위 7 · 첫 줄 굵게
    val c = OldColor.of(0xE9A79E, lookOf(Store.theme.collectAsState().value))
    Column(Modifier.fillMaxWidth().padding(top = 7.dp, bottom = 10.dp)) {
        Text(t("뱃일은 항해용 앱이 아닙니다."), fontWeight = FontWeight.Bold, color = c, fontSize = 12.5.sp, lineHeight = 20.6.sp)
        Text(t("여기에 나온 위치 · 수심 · 요금 · 연락처는 공개 자료와 이용자가 올린 정보로, 정확하지 않을 수 있습니다."), color = c, fontSize = 12.5.sp, lineHeight = 20.6.sp)
        Text(t("실제 항해와 접안 전에는 반드시 공식 해도와 해당 시설에 확인하십시오."), color = c, fontSize = 12.5.sp, lineHeight = 20.6.sp)
    }
}
// ★ 출처 표기 (ODbL). 지우지 마십시오 (옛 앱 spotFromLine)
@Composable
private fun SpotFrom(cc: String) {
    val lines = Berth.fromLines(cc)
    if (lines.isEmpty()) return
    // 옛 spotFromLine — .mrnone 왼쪽 · 11.5px · 줄 1.6
    Text(lines.joinToString("\n"), fontSize = 11.5.sp, lineHeight = 18.4.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)),
        modifier = Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 26.dp))
}

// ── 목록 · 지도 (옛 앱 renderSpots)
@Composable
fun SpotScreen() {
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    val off by Feat.off.collectAsState()
    val adm by News.admin.collectAsState()
    val lv by Lists.ver.collectAsState()
    val hv by Hide.ver.collectAsState()
    val pv by Berth.ver.collectAsState()
    val tv by Tr.ver.collectAsState()
    val locked by Store.locked.collectAsState()
    val boat by Store.boat.collectAsState(initial = null)
    var cc by remember { mutableStateOf(Store.prefGet("bt_spotcc") ?: "") }
    var srg by remember { mutableStateOf("") }      // ★ 옛 5.69 spotRg — 그 나라 안 지역 (기억 안 함)
    // 아직 안 골랐으면 배 종류를 보고 정한다 — 낚싯배는 항·부두부터 (옛 앱 spotKindNow)
    var kind by remember { mutableStateOf(Store.prefGet("bt_spotkind")) }
    var view by remember { mutableStateOf(if (Store.prefGet("bt_spotview") == "map") "map" else "list") }
    var q by remember { mutableStateOf("") }
    var found by remember { mutableStateOf<List<JsonObject>?>(null) }
    var finding by remember { mutableStateOf(false) }
    var offline by remember { mutableStateOf(false) }
    var open by remember { mutableStateOf<JsonObject?>(null) }
    var writeNew by remember { mutableStateOf(false) }
    var hidN by remember { mutableIntStateOf(0) }
    val mapSt = remember { SeaMapState() }
    val h = LocalConfiguration.current.screenHeightDp
    val kindNow = kind ?: if (typeBase(boat?.s("type")) == "fishing") "port" else ""

    LaunchedEffect(Unit) {
        Feat.load()
        Berth.sync()
        News.loadAdmin()
        Bans.loadMine()
    }
    LaunchedEffect(lv, off) {
        if (!Feat.on("spots") || Lists.fresh("spots")) return@LaunchedEffect
        // ★ 인터넷이 없으면 공공 자료 정박지만 보인다 (옛 앱 spotsOffline)
        offline = try {
            val r = Berth.list(false)
            Lists.set("spots", r.rows, r.done)
            false
        } catch (_: Exception) {
            true
        }
    }
    // ── 정박지 찾기 (옛 앱 spotFilter · spotFind) — 앱이 든 것부터 곧바로, 서버는 350ms 뒤
    LaunchedEffect(q) {
        found = null
        val qq = q.trim()
        if (qq.isEmpty()) {
            finding = false
            return@LaunchedEffect
        }
        delay(350)
        finding = true
        found = try {
            Berth.find(Kw.query(qq), 60).filter { Kw.hit(it, qq) }
        } catch (_: Exception) {
            emptyList()
        }
        finding = false
    }

    if (!Feat.on("spots")) {
        FeatClosed("spots")   // 옛 featClosedHtml
        return
    }
    val canMod = adm != null && News.isAdmin("postDel")
    val here = Berth.here(boat)
    // 받아 둔 것 + 서버에서 찾은 것 (옛 앱 spotsForList)
    val forList = remember(lv, hv, pv, found) {
        // ★★ 옛 muteListOn (4.106) — 정박지 자리 자체는 차단으로 안 뺀다. 여럿이 함께 채우는 자리라서, 처음 올린 사람 하나
        //   때문에 지우면 남들이 쓸 수심·요금·연락처가 통째로 사라진다. 그 사람이 남긴 다녀온 이야기만 뺀다 (MUTE_LISTS = talk · market · explore)
        val all = Berth.all(Lists.rows("spots"))
        val f = found ?: emptyList()
        if (f.isEmpty()) all else {
            val have = all.map { it.s("id") }.toSet()
            all + f.filter { it.s("id") !in have }
        }
    }
    val ccs = Berth.countriesIn(forList)
    val ccNow = if (ccs.size < 2) "" else cc
    val rgs = remember(forList, ccNow) { Berth.regionsSeen(forList, ccNow) }
    val rgNow = if (srg in rgs) srg else ""        // 옛 spotRgBar — 띠가 없으면 지역 거르기도 없다
    val rows = remember(forList, ccNow, rgNow, kindNow, q, adm, tv, here) {
        forList.filter { !Berth.isHidden(it) || canMod }
            .filter { ccNow.isEmpty() || Berth.countryOf(it) == ccNow }      // ★ 4.74 — 나라
            .filter { rgNow.isEmpty() || it.s("region") == rgNow }           // ★ 5.69 — 그 나라 안 지역
            .filter { kindNow.isEmpty() || it.s("kind") == kindNow }
            .filter { Berth.match(it, q) }
            .sortedWith { a, b ->
                if (here != null) {
                    val x = Berth.nm(a, here)
                    val y = Berth.nm(b, here)
                    if (x != null && y != null) return@sortedWith x.compareTo(y)
                    if (x != null) return@sortedWith -1
                    if (y != null) return@sortedWith 1
                }
                (a.s("name") ?: "").compareTo(b.s("name") ?: "")
            }
    }
    LaunchedEffect(rows) {
        Tr.listAuto("spots", rows.filter { !Berth.isSeed(it) }) { s -> (s.s("name") ?: "") + " " + (s.s("note") ?: "") }
        Tr.wordsAuto(rows.filter { Berth.isSeed(it) }.flatMap { Berth.noteRest(it) })
    }
    val mapAll = remember(rows) { rows.filter { it.n("lat") != null && it.n("lon") != null } }
    val mapRows = remember(mapAll) { Berth.thin(mapAll, Berth.MAP_MAX) }
    val pts = remember(mapRows, tv) { mapRows.map { MPt(it.n("lat") ?: 0.0, it.n("lon") ?: 0.0, Berth.showName(it), key = "spot:" + (it.s("id") ?: "")) } }
    LaunchedEffect(view, pts.size) { if (view == "map" && pts.isNotEmpty()) mapSt.fit() }

    fun setCc(v: String) {
        cc = v; srg = ""
        Store.prefSet("bt_spotcc", v)
    }
    fun setKind(v: String) {
        kind = v
        Store.prefSet("bt_spotkind", v)
    }
    fun setView(v: String) {
        view = if (v == "map") "map" else "list"
        Store.prefSet("bt_spotview", view)
    }

    // 옛 앱 writeSpot — 정박지에는 머리줄 단추가 없고 떠 있는 「+ 정박지 올리기」 하나다
    fun startWrite() {
        scope.launch {
            if (!needEdit("정박지를 올리거나 수정합니다.")) return@launch
            if (Auth.user() == null) {
                Say.tell(t("로그인해야 올릴 수 있습니다"))
                return@launch
            }
            if (Bans.me != null) {
                Say.tell(Bans.notice())
                return@launch
            }
            writeNew = true
        }
    }
    // 옛 앱 fabActs: comSub === 'spots' → 오프라인이면 안 띄운다 (눌러 놓고 안 된다고 하느니)
    FabActs(if (!locked && !offline) listOf("+ 정박지 올리기" to { startWrite() }) else emptyList())

    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 88.dp)) {   // 옛 body.hasfab
        item("head") {
            Column {
                // 옛 .spotoff{margin 10 14 2 · padding 10 12 · 모서리 12 · 바탕 rgba(217,174,99,.10) · 테두리 .35 · #D9AE63 · 12.5 · 1.55}
                val slk = lookOf(Store.theme.collectAsState().value)
                if (offline) Text(t("인터넷이 없습니다 — 공공 자료 정박지는 그대로 보입니다. 사람들이 올린 곳과 다녀온 이야기는 연결되면 보입니다."),
                    color = OldColor.of(0xD9AE63, slk), fontSize = 12.5.sp, lineHeight = 1.55.em,
                    modifier = Modifier.padding(start = 14.dp, end = 14.dp, top = 10.dp, bottom = 2.dp).fillMaxWidth()
                        .background(OldColor.of(0xD9AE63, 0.10, slk), RoundedCornerShape(12.dp)).border(1.dp, OldColor.of(0xD9AE63, 0.35, slk), RoundedCornerShape(12.dp))
                        .padding(horizontal = 12.dp, vertical = 10.dp))
                // 지금 자료에 실제로 있는 나라만 띠에 올린다 — 한 나라뿐이면 띠를 안 보인다 (옛 앱 spotCcBar)
                if (ccs.size >= 2) Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 2.dp),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    OldFilter(ccNow.isEmpty(), { setCc("") }, { Text(t("전체")) })
                    ccs.forEach { c -> OldFilter(ccNow == c.k, { setCc(c.k) }, { Text(t(c.name)) }) }
                }
                if (rgs.isNotEmpty()) Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 2.dp),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    OldFilter(rgNow.isEmpty(), { srg = "" }, { Text(t("전 지역")) })
                    rgs.forEach { r -> OldFilter(rgNow == r, { srg = r }, { Text(Berth.regionName(r)) }) }
                }
                // 다른 나라에서 배로 들어올 때 (옛 앱 borderLine · borderHelp)
                Berth.border(ccNow)?.let { _ ->
                    // 옛 borderLine — .wxwarn(margin 12 16 0 · 11px var(--tm)) 안에 글 + helpBtn('border_'+cc) → openHelp 상자
                    Row(Modifier.padding(horizontal = 16.dp).wxWarn(slk), verticalAlignment = Alignment.CenterVertically) {
                        Text(t("다른 국가에서 배로 입국할 때는 지정된 항구로만 입항할 수 있습니다."), color = OldColor.of(0x8AA0B4, slk), fontSize = 11.sp, lineHeight = (11 * 1.65).sp, modifier = Modifier.weight(1f, fill = false))
                        HelpBtn("border_$ccNow")
                    }
                }
                Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                    Row(Modifier.weight(1f).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        OldFilter(kindNow.isEmpty(), { setKind("") }, { Text(t("전체")) })
                        Berth.KINDS.forEach { k -> OldFilter(kindNow == k.v, { setKind(k.v) }, { Text(t(k.name)) }) }
                    }
                    Spacer(Modifier.width(6.dp))
                    OldSeg(listOf("list" to "목록", "map" to "지도"), view, Modifier.width(140.dp)) { setView(it) }      // 옛 .seg
                }
                Box(Modifier.padding(horizontal = 14.dp, vertical = 8.dp)) { SearchBox(t("정박지 이름 · 지역으로 찾기"), q) { q = it } }
            }
        }
        if (view == "map") {
            item("map") {
                Column(Modifier.padding(horizontal = 12.dp)) {
                    SeaMap(mapSt, Modifier.fillMaxWidth().height((h * 0.58f).dp), pts = pts,
                        onFlag = { k -> rows.firstOrNull { "spot:" + (it.s("id") ?: "") == k }?.let { open = it } },
                        onHidden = { hidN = it })
                    val all = mapAll.size
                    val n = minOf(all, Berth.MAP_MAX)
                    if (all == 0) NoneText(t("지도에 표시할 장소가 없습니다."))
                    else {
                        NoneText(if (all > n) I18n.tsub("가까운 {n}곳만 표시했습니다 (전체 {a}곳). 검색이나 위쪽 필터로 범위를 좁히면 해당 장소가 표시됩니다.",
                            mapOf("n" to n.toString(), "a" to all.toString()))
                            else I18n.tsub("{n}곳. 핀을 누르면 해당 장소가 열립니다.", mapOf("n" to n.toString())))
                        // ★ 몇 개를 가렸는지 밖에서도 알 수 있게 — 사람이 「왜 이름이 없지」 하지 않게
                        if (hidN > 0) NoneText(I18n.tsub("이름표 {n}개는 겹쳐서 숨겼습니다. 확대하면 보입니다.", mapOf("n" to hidN)))
                        SpotFrom(ccNow)
                    }
                }
            }
        } else {
            if (q.trim().isNotEmpty() && finding) item("busy") { Box(Modifier.padding(horizontal = 14.dp)) { NoneText(t("서버에서도 검색하는 중…")) } }
            if (rows.isEmpty()) item("empty") {
                // 옛 .mrnone 왼쪽(12.5 · #7C93A8 · 줄 1.7 · 위 26) — <b>제목</b><br><br>줄<br>줄<br><br>줄
                val nc = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value))
                Column(Modifier.padding(start = 20.dp, end = 20.dp, top = 26.dp, bottom = 8.dp)) {
                    if (q.isNotEmpty()) {
                        if (!finding) Text(t("검색된 정박지가 없습니다. 이름과 올린 사람으로 검색합니다."), fontSize = 12.5.sp, lineHeight = 21.sp, color = nc)
                    } else {
                        Text(t("아직 올라온 정박지가 없습니다."), fontSize = 12.5.sp, lineHeight = 21.sp, fontWeight = FontWeight.Bold, color = nc)
                        Spacer(Modifier.height(21.dp))
                        Text(t("다녀오신 마리나·항구·묘박지를 한 곳이라도 올려 주세요.") + "\n" +
                            t("이름과 위치만 입력해도 됩니다. 수심·요금·연락처는 아는 만큼만 입력해 주세요."), fontSize = 12.5.sp, lineHeight = 21.sp, color = nc)
                        Spacer(Modifier.height(21.dp))
                        Text(t("나중에 오는 사람이 이 내용을 보고 배를 댑니다."), fontSize = 12.5.sp, lineHeight = 21.sp, color = nc)
                    }
                }
            } else items(rows, key = { "s_" + (it.s("id") ?: "") }) { s ->
                SpotRow(s, here) { open = s }
                HorizontalDivider()
            }
            if (!offline) item("foot") { ListFoot("spots", { scope.launch { Berth.more() } }) }
            item("from") { SpotFrom(ccNow) }
        }
    }
    open?.let { s ->
        SpotOpen(s, onClose = { open = null }, onOpen = { open = it })
    }
    if (writeNew) SpotWrite(null, onClose = { writeNew = false }) { saved ->
        writeNew = false
        open = saved
    }
}

// 정박지 한 줄 (옛 앱 spotRowsHtml 의 .fleet)
@Composable
private fun SpotRow(s: JsonObject, here: Pair<Double, Double>?, onOpen: () -> Unit) {
    val sem = LocalSem.current
    val sh = Berth.shelterText(s)
    val nm = Berth.nm(s, here)
    // 옛 .fleet{padding:11px 12px} · .fname{14.5px; 700; #dfe8f2} · .fsub{12px; #8a97a8} · 다녀온 이야기 수 .tnum
    val look = lookOf(Store.theme.collectAsState().value)
    Column(Modifier.fillMaxWidth().clickable(onClick = onOpen).padding(horizontal = 12.dp, vertical = 11.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (Berth.isHidden(s)) OChip(t("숨김"), "notice")
            Text(Berth.showName(s).ifEmpty { t("이름 없음") }, fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false), fontSize = 14.5.sp, color = OldColor.of(0xDFE8F2, look))
            OChip(Berth.kindName(s.s("kind")))
            if (Pub.truthy(s["plan"])) OChip(t("계획"), "notice")
            if (Berth.unsure(s)) OChip(t("확인 안 됨"), "notice")
            if (sCmtN(s) > 0) TNum("${sCmtN(s)}")
        }
        val sub = listOf(nm?.let { nmText(it) } ?: "", Berth.regionName(s.s("region")), Berth.depthText(s), sh).filter { it.isNotEmpty() }.joinToString(" · ")
        if (sub.isNotEmpty()) Text(sub, fontSize = 12.sp, color = OldColor.of(0x8A97A8, look))
    }
}

// 이름표 + 값 한 줄 (옛 앱 .mrrow · .mrlbl)
@Composable
private fun SRow(label: String, v: String) {
    if (v.isEmpty()) return
    // 옛 #mrPanel .mrrow 카드 — .mrlbl · b.mrv(15 · 450 · var(--th))
    MrRow(label) { Text(v, Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value))) }
}

private class SpotAct(val name: String, val warn: Boolean, val run: () -> Unit)

// ── 정박지 하나 (옛 앱 openSpot · spotCmtHtml)
@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
private fun SpotOpen(s0: JsonObject, onClose: () -> Unit, onOpen: (JsonObject) -> Unit) {
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    val locked by Store.locked.collectAsState()
    val hv by Hide.ver.collectAsState()
    News.admin.collectAsState().value
    Like.ver.collectAsState().value
    Tr.ver.collectAsState().value
    val id = s0.s("id") ?: ""
    var s by remember(id) { mutableStateOf(s0) }
    var cmts by remember(id) { mutableStateOf<List<JsonObject>?>(null) }
    var menu by remember { mutableStateOf(false) }
    var report by remember { mutableStateOf(false) }
    var revs by remember { mutableStateOf(false) }
    var edit by remember { mutableStateOf(false) }
    var comment by remember { mutableStateOf(false) }
    var view by remember { mutableStateOf<Pair<List<String>, Int>?>(null) }
    val lv by Lists.ver.collectAsState()
    val mapSt = remember { SeaMapState() }
    val h = LocalConfiguration.current.screenHeightDp
    LaunchedEffect(lv) { Lists.rows("spots").firstOrNull { it.s("id") == id }?.let { s = it } }
    LaunchedEffect(id) { cmts = runCatching { Cmt.list("spots", id) }.getOrDefault(emptyList()) }
    val seed = Berth.isSeed(s)
    LaunchedEffect(id, seed) { if (seed) Tr.wordsAuto(Berth.noteRest(s)) }
    val all = remember(cmts, hv) { Hide.filterMuted(cmts ?: emptyList()).sortedBy { it.s("ts") ?: "" } }
    val tv = if (seed) null else Tr.view("spots", id)
    val photos = Photos.strs(s["photos"])
    val la = s.n("lat")
    val lo = s.n("lon")
    val name = Berth.showName(s)
    LaunchedEffect(id, la, lo) { if (la != null && lo != null) mapSt.go(la, lo, fitView(listOf(LL(la, lo)), 360.0, 300.0).z) }

    fun delSpot() = scope.launch {
        if (!needEdit("정박지를 삭제합니다.")) return@launch
        if (!Berth.canDel(s)) {
            Say.tell(t("작성자와 운영자만 삭제할 수 있습니다"))
            return@launch
        }
        val over = Berth.overSeed(s)
        val nm0 = s.s("name") ?: ""
        val msg = if (over) I18n.tsub("'{name}'을 공공 자료로 되돌릴까요?", mapOf("name" to nm0)) + "\n\n" + t("입력하신 내용은 삭제되고, 공공 자료의 이름과 위치만 남습니다.")
            else I18n.tsub("'{name}' 을 지울까요?", mapOf("name" to nm0)) + "\n\n" + t("되돌릴 수 없습니다.")
        if (!Say.ask(msg, ok = if (over) t("되돌리기") else t("삭제"), warn = true)) return@launch
        try {
            Berth.del(id)
            Photos.drop(Photos.urlsOf(s))
            onClose()
        } catch (e: Exception) {
            Say.tell(t("삭제하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        }
    }
    fun reportUI() {
        val me = Me.uid()
        if (me.isEmpty()) {
            Say.tell(t("신고하려면 로그인이 필요합니다"))
            return
        }
        if ((s["reports"] as? JsonObject)?.get(me) != null) {
            Say.tell(t("이미 신고하신 장소입니다"))
            return
        }
        report = true
    }
    fun likeUI() = scope.launch {
        if (Me.needLogin("로그인해야 누를 수 있습니다")) return@launch
        val was = Like.on("spots", id)
        val before = sLikeN(s)
        s = s.sWith("likeN", JsonPrimitive(maxOf(0, before + if (was) -1 else 1)))
        Like.mark("spots", id, !was)
        try {
            Like.set("spots", id, !was)
        } catch (e: Exception) {
            s = s.sWith("likeN", JsonPrimitive(before))
            Like.mark("spots", id, was)
            Say.tell(t("반영하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        }
    }
    fun writeCmt() = scope.launch {
        if (!needEdit("다녀온 이야기를 남깁니다.")) return@launch
        if (Auth.user() == null) {
            Say.tell(t("로그인해야 글을 남길 수 있습니다"))
            return@launch
        }
        if (Bans.me != null) {
            Say.tell(Bans.notice())
            return@launch
        }
        comment = true
    }
    fun delCmt(c: JsonObject) = scope.launch {
        if (!needEdit("다녀온 이야기를 삭제합니다.")) return@launch
        if (!Say.ask(t("이 글을 삭제할까요?"), ok = t("삭제"), warn = true)) return@launch
        val cid = c.s("id") ?: ""
        try {
            Cmt.del("spots", id, cid)
            Photos.drop(Photos.strs(c["photos"]) + Photos.strs(c["thumbs"]))
            cmts = (cmts ?: emptyList()).filter { it.s("id") != cid }
            s = s.sWith("cmtN", JsonPrimitive(maxOf(0, sCmtN(s) - 1)))
            Tr.drop("spots", id)
        } catch (e: Exception) {
            Say.tell(t("삭제하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        }
    }
    fun writeSpot() = scope.launch {
        if (!needEdit("정박지를 올리거나 수정합니다.")) return@launch
        if (Auth.user() == null) {
            Say.tell(t("로그인해야 올릴 수 있습니다"))
            return@launch
        }
        if (Bans.me != null) {
            Say.tell(Bans.notice())
            return@launch
        }
        if (!Berth.canEdit(s)) {
            Say.tell(t("로그인해야 올릴 수 있습니다"))
            return@launch
        }
        edit = true
    }

    // ★ 관 자료에는 [⋯] 이 없다. 사람이 올린 곳만 신고 · 지우기(관 자료 위에 덮은 것은 「공공 자료로 되돌리기」)
    val acts = if (seed) emptyList() else listOfNotNull(
        SpotAct("신고", false) { reportUI() },
        if (Berth.canDel(s) && !locked) SpotAct(if (Berth.overSeed(s)) "공공 자료로 되돌리기" else "삭제", true) { delSpot() } else null
    )
    FullPane(name, onClose, right = {
        // 옛 actHead — 하나면 .tab 단추, 여럿이면 [⋯] → 아래에서 올라오는 칸(.actbox, 삭제는 .warn)
        ActHead(acts.map { HeadAct(it.name, it.warn, it.run) })
    }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 14.dp)) {
            // 표에 적힌 이름으로 보일 때는 원래 이름을 밑에 둔다 — 현지 표지판 · 해도와 맞춰야 한다
            if (Berth.nmRow(s) != null && name != (s.s("name") ?: "")) Text(s.s("name") ?: "", color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, lineHeight = 21.25.sp)   // 옛 .mrnone 왼쪽 · padding-top 0
            // 옛 .postmeta{padding:10px 14px; #8a97a8; 12.5px; border-bottom #12283e}
            val slook = lookOf(Store.theme.collectAsState().value)
            Row(Modifier.fillMaxWidth().padding(vertical = 10.dp).horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OChip(Berth.kindName(s.s("kind")))
                s.s("region")?.takeIf { it.isNotEmpty() }?.let { OChip(Berth.regionName(it)) }
                Text((s.s("byName") ?: "") + " · " + sDay10(s), fontSize = 12.5.sp, color = OldColor.of(0x8A97A8, slook))
                if (Berth.canEdit(s) && !locked) PlainButton({ writeSpot() }) { Text(t("수정")) }
            }
            HorizontalDivider(color = OldColor.of(0x12283E, slook))
            if (!seed) TrBar("spots", id, (s.s("name") ?: "") + " " + (s.s("note") ?: ""), all.joinToString(" ") { it.s("text") ?: "" })
            if (Berth.isHidden(s)) Text(t("신고가 누적되어 목록에서 숨겨진 자리입니다."), color = OldColor.of(0xE9A79E, lookOf(Store.theme.value)), fontSize = 12.5.sp, lineHeight = 1.65.em,   /* 옛 .hwarn */ modifier = Modifier.padding(vertical = 6.dp))
            if (Berth.unsure(s)) Column(Modifier.padding(vertical = 6.dp)) {
                Text(t("아직 확인되지 않은 곳입니다."), fontWeight = FontWeight.Bold, color = sem.amber, fontSize = 14.sp)
                Text(t("지도 데이터에 「마리나」로 표시되어 있어 추가한 곳입니다. 배를 댈 수 있는지, 위치가 맞는지 아직 아무도 확인하지 않았습니다."), color = sem.amber, fontSize = 14.sp)
                Text(t("다녀오신 분이 내용을 입력해 주시면 이 표시가 사라집니다."), color = sem.amber, fontSize = 14.sp)
            }
            // 옛 .mrnone 왼쪽 — <b>{src}입니다.</b> 이름과 위치만 … <br> 계획 단계 <br> 다녀오셨다면 … · [상세 정보 입력](.mrbtn.ok.edt, 위 10)
            if (seed) Column(Modifier.padding(top = 26.dp, bottom = 8.dp)) {
                val nc = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value))
                val byName = s.s("byName") ?: ""
                val own = byName.isNotEmpty() && byName != Berth.SEED_FROM
                Text(androidx.compose.ui.text.buildAnnotatedString {
                    pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append(I18n.tsub("{src}입니다.", mapOf("src" to (if (own) byName else t(Berth.SEED_FROM))))); pop()
                    if (!own) append(" " + t("이름과 위치만 들어 있습니다."))
                }, fontSize = 12.5.sp, lineHeight = 21.sp, color = nc)
                if (Pub.truthy(s["plan"])) Text(Rich.safe(t("국가 마리나 <b>계획 단계</b>에 있는 곳입니다. 가시기 전에 확인해 주세요.")), fontSize = 12.5.sp, lineHeight = 21.sp, color = nc)
                Text(t("다녀오셨다면 수심 · 바닥 · 트인 방향을 입력해 주세요."), fontSize = 12.5.sp, lineHeight = 21.sp, color = nc)
                if (Me.uid().isNotEmpty() && !locked) OkButton({ writeSpot() }, Modifier.padding(top = 10.dp)) { Text(t("상세 정보 입력")) }
            }
            val sh = Berth.shelterText(s)
            // 옛 .hwarn 마지막 규칙{margin-top 7 · 12.5px · 400 · #E9A79E · 1.65}
            if (sh.isNotEmpty()) Text(sh, color = OldColor.of(0xE9A79E, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, lineHeight = 1.65.em, modifier = Modifier.padding(top = 7.dp, bottom = 6.dp))
            SRow(t("수심"), Berth.depthText(s))
            SRow(t("바닥"), s.s("bottom") ?: "")
            SRow(t("물때"), s.s("tideNote") ?: "")
            val fac = Berth.FAC.filter { Pub.truthy(Berth.facs(s)[it.k]) }
            // 옛 .mrrow — .mrlbl 시설 · .fchips
            if (fac.isNotEmpty()) MrRow(t("시설")) {
                FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) { fac.forEach { OChip(t(it.name)) } }
            }
            SRow(t("요금"), s.s("fee") ?: "")
            SRow(t("연락처"), s.s("tel") ?: "")
            s.s("note")?.takeIf { it.isNotEmpty() }?.let { note ->
                // 옛 .ghead 마지막 규칙(위 32 · 밑 9 · b{10.5 600 #8FA6BA .15em} · 밑줄 흰 .055) — 다른 화면과 같은 OldGHead
                OldGHead(t("한마디"))
                Text(if (seed) Berth.showNote(s) else Tr.pick(tv, "note", note), fontSize = 15.sp)
            }
            if (photos.isNotEmpty()) {
                Secl(t("이곳 사진"))   // 옛 .secl
                Text(t("수심 · 바닥 · 접안 위치 등 이곳을 알 수 있는 사진"), Modifier.padding(start = 14.dp, end = 14.dp, top = 2.dp, bottom = 6.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrm(padding 2 14 6 · #7b8794)
            }
            photos.forEachIndexed { i, u ->
                PhotoImg(u, Modifier.fillMaxWidth().padding(vertical = 6.dp).clip(RoundedCornerShape(8.dp)).clickable { view = photos to i }, want = 1600, crop = false)
            }
            if (la != null && lo != null) SeaMap(mapSt, Modifier.fillMaxWidth().padding(vertical = 8.dp).height((h * 0.4f).dp), pts = listOf(MPt(la, lo, name)))
            if (!seed) Row(Modifier.fillMaxWidth().padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                val on = Like.on("spots", id)
                PlainButton({ likeUI() }) { Text(Like.text("spots", id, sLikeN(s).toDouble()), color = if (on) sem.green else MaterialTheme.colorScheme.onSurface) }
                Spacer(Modifier.weight(1f))
                PlainButton({ revs = true }) { Text(t("수정 기록")) }
            }
            SpotDisclaimer()
            Berth.fromOf(s).takeIf { it.isNotEmpty() }?.let { Text(it, Modifier.fillMaxWidth().padding(top = 26.dp), fontSize = 11.5.sp, lineHeight = 19.5.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value))) }   // 옛 .mrnone 왼쪽 · 11.5px
            // ── 다녀온 이야기 (옛 앱 spotCmtHtml)
            OldGHead(t("다녀온 이야기"), all.size)
            if (all.isEmpty()) Text(t("아직 없습니다. 다녀오셨다면 어땠는지 남겨 주세요.") + "\n" + t("사진도 함께 올리실 수 있습니다."), fontSize = 12.5.sp, lineHeight = 1.7.em, color = OldColor.of(0x7C93A8, lookOf(Store.theme.value)), modifier = Modifier.padding(top = 26.dp))   /* 옛 .mrnone 왼쪽 */
            val me = Me.uid()
            all.forEach { c ->
                val cm = me.isNotEmpty() && c.s("by") == me
                val cph = Photos.strs(c["photos"]).take(Berth.CMT_PH_MAX)
                // 옛 .cmt{padding:10px 14px; border-bottom #12283e} · .cmthead{12.5px 600; span #93AABD} · .cmtbody{#dfe8f2; 14px; 1.6} · .ckdel{var(--td); 15px}
                val clook = lookOf(Store.theme.value)
                Column(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        WhoOf(c, 12.5.sp, FontWeight.SemiBold)
                        Text(sDay10(c), fontSize = 12.5.sp, color = OldColor.of(0x93AABD, clook))
                        Spacer(Modifier.weight(1f))
                        if ((cm || News.isAdmin("postDel")) && !locked) TextButton({ delCmt(c) }) { Text("✕", color = OldColor.of(0x6B8298, clook), fontSize = 15.sp) }
                    }
                    c.s("text")?.takeIf { it.isNotEmpty() }?.let { Text(Tr.cmt(Tr.view("spots", id), c.s("id") ?: "", it), fontSize = 14.sp,
                        lineHeight = 1.6.em, color = OldColor.of(0xDFE8F2, clook)) }
                    cph.forEachIndexed { i, u ->
                        PhotoImg(u, Modifier.fillMaxWidth().padding(vertical = 6.dp).clip(RoundedCornerShape(8.dp)).clickable { view = cph to i }, want = 1600, crop = false)
                    }
                }
                HorizontalDivider(color = OldColor.of(0x12283E, clook))
            }
            if (!locked) MiniBtn(t("글 남기기"), Modifier.fillMaxWidth().padding(vertical = 12.dp), big = true) { writeCmt() }   /* 옛 .mrbtn.big */
            Spacer(Modifier.height(30.dp))
        }
    }
    view?.let { (l, i) -> PhotoViewer(l, i) { view = null } }
    if (revs) SpotRevs(s, onClose = { revs = false }) { body ->
        s = body
        Tr.drop("spots", id)
    }
    if (edit) SpotWrite(s, onClose = { edit = false }) { saved ->
        edit = false
        s = saved
        onOpen(saved)
    }
    if (comment) SpotComment(onClose = { comment = false }) { c ->
        comment = false
        scope.launch {
            try {
                Cmt.add("spots", id, c)
                cmts = (cmts ?: emptyList()) + c
                s = s.sWith("cmtN", JsonPrimitive(sCmtN(s) + 1))
                Tr.drop("spots", id)
            } catch (e: Exception) {
                Say.tell(t("등록하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
            }
        }
    }
    if (report) SpotReport(onClose = { report = false }) { why ->
        report = false
        val me = Me.uid()
        val next = (s["reports"] as? JsonObject ?: JsonObject(emptyMap())).toMutableMap()
        next[me] = JsonPrimitive(why)
        val n = next.size
        val patch = buildJsonObject {
            put("reports", JsonObject(next))
            put("reportN", n)
            put("hidden", n >= Berth.HIDE_AT)
        }
        scope.launch {
            try {
                Berth.edit(id, patch)
                s = JsonObject(s + patch)
                Say.tell(t("신고했습니다"), kind = "good")
            } catch (e: Exception) {
                Say.tell(t("신고하지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
            }
        }
    }
}

// ── 정박지 신고 (옛 앱 reportSpot — 사유 하나만 고른다)
@Composable
private fun SpotReport(onClose: () -> Unit, onOk: (String) -> Unit) {
    var why by remember { mutableStateOf(Report.REASONS.first().v) }
    // 옛 openForm — 맨 아래 [취소] [신고]
    FullPane(t("정박지 신고"), onClose, foot = { FormFoot("신고", { onOk(why) }, onClose) }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            FormSub("무엇이 잘못됐나요?")
            FoptPick("사유", Report.REASONS.map { Opt(it.v, it.name, it.sub) }, why) { why = it }
        }
    }
}

// ── 다녀온 이야기 쓰기 (옛 앱 writeSpotComment) — 사진은 셋까지
@Composable
private fun SpotComment(onClose: () -> Unit, onOk: (JsonObject) -> Unit) {
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    var text by remember { mutableStateOf("") }
    var err by remember { mutableStateOf("") }
    var shots by remember { mutableStateOf(emptyList<String>()) }
    var busy by remember { mutableStateOf(false) }
    var photoMenu by remember { mutableStateOf(false) }
    val pk = rememberPicker(true) { files -> resizeEach(files) { url -> shots = (shots + url).take(Berth.CMT_PH_MAX) } }
    // 옛 spotCmtWrite openForm — 맨 아래 [취소] [등록]
    val okGo: () -> Unit = okGo@{
            if (busy) return@okGo
            val v = text.trim()
            if (v.isEmpty() && shots.isEmpty()) {
                err = t("내용을 입력해 주세요")
                return@okGo
            }
            // ★ 밖으로 나가는 글 — 여기서 거른다 (옛 앱 openForm filter)
            if (!Pub.badOk(listOf(v))) return@okGo
            busy = true
            scope.launch {
                var ph = emptyList<String>()
                var th = emptyList<String>()
                if (shots.isNotEmpty()) {
                    val st = Photos.store(shots)
                    if (!st.ok) {
                        Say.tell(Photos.shortMsg(st.dropped, "다녀온 이야기"))
                        busy = false
                        return@launch
                    }
                    ph = st.photos
                    th = st.thumbs
                }
                busy = false
                onOk(buildJsonObject {
                    put("id", Store.newId())
                    put("by", Me.uid())
                    put("byName", Me.name())
                    put("text", v)
                    put("ts", News.isoNow())
                    put("photos", JsonArray(ph.map { JsonPrimitive(it) }))
                    put("thumbs", JsonArray(th.map { JsonPrimitive(it) }))
                })
            }
    }
    FullPane(t("다녀온 이야기"), onClose, foot = { FormFoot("등록", okGo, onClose, enabled = !busy) }) {
        // 옛 #formBody — #formSub · .frow
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 12.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            FormSub("수심 · 바닥 · 접안 상태처럼 다음 사람에게 도움이 될 내용을 남겨 주세요")
            FField("내용", text, { text = it; err = "" }, ph = "언제 다녀오셨는지도 함께 입력해 주시면 좋습니다", multi = true, rows = 4, err = err,
                onImages = { pk.paste(it) })   // 옛 onFormPaste
            // 옛 openForm 의 photos 칸 (label 「사진」 · 64 썸네일 · 번호 · ✕ · 「아직 사진이 없습니다」 · [+ 사진 추가])
            FLabel("사진")
            FormPhotos(shots, pk, canAdd = shots.size < Berth.CMT_PH_MAX) { i -> shots = shots.filterIndexed { j, _ -> j != i } }
            FHint()   // 옛 photos 칸 밑 .fhint
            if (busy) Text(t("사진 업로드 중…"), Modifier.padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)))   /* 옛 .fhint */
        }
    }
}

// ── 수정 기록 (옛 앱 openSpotRevs · spotRevPeek · spotRevBack)
@Composable
private fun SpotRevs(s: JsonObject, onClose: () -> Unit, onBack: (JsonObject) -> Unit) {
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    val locked by Store.locked.collectAsState()
    val id = s.s("id") ?: ""
    var list by remember(id) { mutableStateOf<List<JsonObject>?>(null) }
    var peek by remember { mutableStateOf("") }
    var cur by remember(id) { mutableStateOf(s) }
    LaunchedEffect(id) { list = runCatching { Berth.revList(id) }.getOrDefault(emptyList()).sortedBy { it.s("ts") ?: "" } }

    fun back(r: JsonObject, n: Int) = scope.launch {
        if (!needEdit("정박지를 이전 버전으로 되돌립니다.")) return@launch
        if (Me.uid().isEmpty()) {
            Say.tell(t("로그인해야 올릴 수 있습니다"))
            return@launch
        }
        if (Bans.me != null) {
            Say.tell(Bans.notice())
            return@launch
        }
        if (!Say.ask(I18n.tsub("{n}번째 버전으로 되돌릴까요?", mapOf("n" to n)) + "\n\n" + t("글만 되돌립니다. 사진과 위치는 그대로 유지됩니다.")
                + "\n" + t("되돌린 내용도 새 버전으로 저장됩니다."), ok = t("되돌리기"))) return@launch
        val m = (cur + Berth.revPick(r)).toMutableMap()
        m.remove("seed")
        m.remove("plan")
        m["kw"] = JsonArray(Kw.of(m["name"]?.let { (it as? JsonPrimitive)?.contentOrNull }, m["byName"]?.let { (it as? JsonPrimitive)?.contentOrNull },
            m["region"]?.let { (it as? JsonPrimitive)?.contentOrNull }).map { JsonPrimitive(it) })
        val body = JsonObject(m)
        try {
            Berth.put(body)
            val memo = I18n.tsub("{n}번째 버전으로 되돌렸습니다.", mapOf("n" to n))
            Berth.revKeep(id, body, memo)?.let { list = (list ?: emptyList()) + it }
            cur = body
            onBack(body)
            Say.tell(memo, kind = "good")
        } catch (e: Exception) {
            Say.tell(t("되돌리지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        }
    }

    FullPane(t("수정 기록"), onClose, right = { TextButton(onClose) { Text(t("돌아가기")) } }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp)) {   // 옛 #mrPanel 안 여백 14px 20px
            val l = list
            if (l == null) {
                NoneText(t("불러오는 중…"), left = true)
                return@Column
            }
            // 옛 .mrnone(text-align:left) — 12.5px #7C93A8 · 위 26 · 줄 1.7
            NoneText(t("수정할 때마다 버전이 하나씩 저장됩니다. 어느 버전으로든 되돌릴 수 있습니다.") + "\n" + t("글만 되돌립니다. 사진과 위치는 그대로 유지됩니다."), left = true)
            if (l.isEmpty()) NoneText(t("아직 수정된 적이 없습니다."), left = true)
            val lk = lookOf(Store.theme.collectAsState().value)
            val now = Berth.revPick(cur)
            l.forEachIndexed { i, r ->
                val prev = if (i > 0) l[i - 1] else null
                val changed = if (prev != null) Berth.revDiff(prev, r) else emptyList()
                val open = peek == r.s("id")
                val same = Berth.revDiff(r, now).isEmpty()
                // 옛 openSpotRevs — .cmt{padding 10 14} · .cmthead{#8ab4d8 12.5px 600; span #93AABD} · .cmtbody{#dfe8f2 14px 1.6 · 위 4}
                //   · .mrrow(padding 6 12 10) [자세히](.minib.blu) · [이 버전 복원하기](.minib.edt)
                Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp)) {   // 옛 .cmt padding 10px 14px
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(I18n.tsub("{n}번째 버전", mapOf("n" to i + 1)), fontSize = 12.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0x8AB4D8, lk))
                        Text(r.s("byName") ?: "", fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0x8AB4D8, lk))
                        Text((r.s("ts") ?: "").take(10), fontSize = 12.5.sp, color = OldColor.of(0x93AABD, lk))
                        if (same) OChip(t("최신 버전"))
                    }
                    val memo = r.s("memo")?.takeIf { it.isNotEmpty() }?.let { "\n" + t(it) } ?: ""
                    Text((if (i == 0) t("처음 올린 버전입니다.") else if (changed.isNotEmpty()) I18n.tsub("변경된 부분: {what}", mapOf("what" to changed.joinToString(" · ")))
                        else t("글은 변경되지 않았습니다.")) + memo, Modifier.padding(top = 4.dp), fontSize = 14.sp, lineHeight = 22.4.sp, color = OldColor.of(0xDFE8F2, lk))
                    Row(Modifier.padding(start = 12.dp, end = 12.dp, top = 6.dp, bottom = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {   // 옛 .mrrow style="padding:6px 12px 10px"
                        MiniBtn(if (open) t("접기") else t("자세히"), blu = true) { peek = if (open) "" else (r.s("id") ?: "") }
                        if (!same) MiniBtn(t("이 버전 복원하기")) { back(r, i + 1) }   // 옛: 잠금이어도 보이고 누르면 guardEdit
                    }
                    if (open) Column(Modifier.padding(14.dp)) {   // 옛 .postbody — 안 14 · 14.5px · 줄 1.7 · #dfe8f2, b 700 var(--th)
                        Berth.REV_FIELDS.filter { it != "lowTide" && it != "depthFrom" }.forEach { k ->
                            val v = r[k]
                            val txt = when (v) {
                                null, is JsonNull -> ""
                                is JsonArray -> strList(v).joinToString(" · ")
                                is JsonObject -> v.filter { Pub.truthy(it.value) }.keys.joinToString(" · ")
                                is JsonPrimitive -> numText(v)
                            }
                            if (txt.isNotEmpty()) Text(androidx.compose.ui.text.buildAnnotatedString {
                                pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold, color = OldColor.of(0xF1F7FC, lk))); append(t(Berth.REV_LABEL[k] ?: k)); pop(); append(" — " + txt)
                            }, fontSize = 14.5.sp, lineHeight = 24.65.sp, color = OldColor.of(0xDFE8F2, lk))
                        }
                    }
                }
                Box(Modifier.fillMaxWidth().height(1.dp).background(OldColor.of(0x12283E, lk)))     // 옛 .cmt 아래 선
            }
            Spacer(Modifier.height(30.dp))
        }
    }
}

// ── 올리기 · 고치기 (옛 앱 writeSpot · spotPickPlace · spotUseGPS · spotPlaceNext · spotForm · spotSet · spotDir · spotFac · spotKeep · spotPhoto · spotSave)
// 옛 .ghead b — 13px 800 · 자간 .04em · #C4C8CD · 위 16
@Composable
private fun GHead(x: String) = Text(x, Modifier.padding(top = 16.dp, bottom = 4.dp), fontSize = 13.sp, fontWeight = FontWeight.ExtraBold,
    letterSpacing = 0.52.sp, color = OldColor.of(0xC4C8CD, lookOf(Store.theme.collectAsState().value)))

@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
private fun SpotWrite(s: JsonObject?, onClose: () -> Unit, onSaved: (JsonObject) -> Unit) {
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    val move = Berth.canMove(s)
    var lat by remember { mutableStateOf(s?.n("lat")) }
    var lon by remember { mutableStateOf(s?.n("lon")) }
    // ★ 자리를 옮길 수 없거나 이미 자리가 있으면 바로 칸으로 간다 (옛 앱 writeSpot)
    var step by remember { mutableStateOf(if (!move || (lat != null && lon != null)) "form" else "pick") }
    var name by remember { mutableStateOf(s?.s("name") ?: "") }
    var kind by remember { mutableStateOf(s?.s("kind") ?: "") }
    var open by remember { mutableStateOf(Berth.opens(s)) }
    var depth by remember { mutableStateOf(numText(s?.get("depth"))) }
    var lowTide by remember { mutableStateOf((s?.get("lowTide") as? JsonPrimitive)?.booleanOrNull == true) }
    var depthFrom by remember { mutableStateOf(s?.get("depthFrom") as? JsonObject) }
    var bottom by remember { mutableStateOf(s?.s("bottom") ?: "") }
    var tideNote by remember { mutableStateOf(s?.s("tideNote") ?: "") }
    var fac by remember { mutableStateOf(Berth.FAC.map { it.k }.filter { Pub.truthy(Berth.facs(s)[it]) }.toSet()) }
    var fee by remember { mutableStateOf(s?.s("fee") ?: "") }
    var tel by remember { mutableStateOf(s?.s("tel") ?: "") }
    var note by remember { mutableStateOf(s?.s("note") ?: "") }
    var photos by remember { mutableStateOf(Photos.strs(s?.get("photos"))) }
    var errName by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var photoMenu by remember { mutableStateOf(false) }
    val pk = rememberPicker(true) { files -> resizeEach(files) { url -> photos = (photos + url).take(4) } }   // 용량 때문에 넉 장까지
    val big = LocalTextStyle.current.copy(fontSize = 16.sp)

    fun save() {
        if (busy) return
        val nm0 = name.trim()
        if (nm0.isEmpty()) {
            errName = t("이름을 입력해 주세요")
            return
        }
        val la = lat
        val lo = lon
        if (la == null || lo == null) {
            Say.tell(t("위치를 먼저 지정해 주세요"))
            return
        }
        if (!Pub.badOk(listOf(nm0, note))) return
        busy = true
        scope.launch {
            val old = s
            // 자리를 옮길 수 없으면 옛 자리를 그대로 둔다
            val pla = if (old != null && !Berth.canMove(old) && old.n("lat") != null) old.n("lat")!! else la
            val plo = if (old != null && !Berth.canMove(old) && old.n("lat") != null) (old.n("lon") ?: lo) else lo
            val oldRegion = old?.s("region") ?: ""
            val region = News.regionOfPoint(pla, plo).ifEmpty { if (oldRegion.isNotEmpty() && oldRegion !in Talk.REGIONS) oldRegion else "" }
            val byName = old?.s("byName")?.ifEmpty { null } ?: Me.name()
            var ph: List<String>
            var th: List<String>
            if (old != null && !Berth.canPhoto(old)) {
                ph = Photos.strs(old["photos"])
                th = Photos.strs(old["thumbs"])
            } else {
                val st = Photos.store(photos.take(4))
                ph = st.photos
                th = st.thumbs
                if (!st.ok) {
                    Say.tell(Photos.shortMsg(st.dropped, "한 자리"))
                    busy = false
                    return@launch
                }
            }
            val body = buildJsonObject {
                put("id", old?.s("id") ?: Berth.newId())
                put("name", nm0)
                put("kind", kind.ifEmpty { "port" })
                put("lat", pla)
                put("lon", plo)
                put("region", region)
                put("open", JsonArray(open.map { JsonPrimitive(it) }))
                put("depth", depth.trim())
                put("lowTide", lowTide)
                put("depthFrom", depthFrom ?: JsonNull)
                put("bottom", bottom)
                put("tideNote", tideNote.trim())
                put("fac", buildJsonObject { Berth.FAC.forEach { f -> if (f.k in fac) put(f.k, true) } })
                put("fee", fee.trim())
                put("tel", tel.trim())
                put("note", note.trim())
                put("photos", JsonArray(ph.map { JsonPrimitive(it) }))
                put("thumbs", JsonArray(th.map { JsonPrimitive(it) }))
                put("likeN", if (old != null) sLikeN(old) else 0)
                put("by", old?.s("by")?.ifEmpty { null } ?: Me.uid())
                put("byName", byName)
                put("ts", old?.s("ts")?.ifEmpty { null } ?: News.isoNow())
                put("reports", old?.get("reports") as? JsonObject ?: JsonObject(emptyMap()))
                put("reportN", (old?.get("reportN") as? JsonPrimitive)?.doubleOrNull?.toInt() ?: 0)
                put("hidden", Berth.isHidden(old))
                // ★ 찾기용 조각. 이것이 없으면 서버에서 영영 안 찾힌다
                put("kw", JsonArray(Kw.of(nm0, byName, region).map { JsonPrimitive(it) }))
            }
            try {
                Berth.put(body)
                runCatching { kr.baetnil.app.Loc.lgAdd("제공", "정박지 위치를 커뮤니티에 올림") }
                Berth.revKeep(body.s("id") ?: "", body, if (old != null) "" else "처음 올린 버전입니다.")
                onSaved(body)
            } catch (e: Exception) {
                Say.tell(t("올리지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
            }
            busy = false
        }
    }

    when (step) {
        "pick" -> SpotPickPlace(lat?.let { la -> lon?.let { lo -> LL(la, lo) } }, onCancel = onClose) { p ->
            lat = p.lat
            lon = p.lon
            step = "form"
        }
        "depth" -> {
            val la = lat
            val lo = lon
            if (la == null || lo == null) step = "form"
            else SpotDepthCalc(la, lo, depth.trim().toDoubleOrNull(), onCancel = { step = "form" }) { out, from ->
                depth = out
                lowTide = true
                depthFrom = from
                step = "form"
            }
        }
        else -> FullPane(t(if (s != null) "정박지 수정" else "정박지 올리기"), onBack = { if (move) step = "pick" else onClose() }, right = {
            OldFilter(true, { save() }, { Text(t("올리기"), fontWeight = FontWeight.ExtraBold) }, enabled = !busy)     // 옛 .tab.on.nvsave
        }) {
            // 옛 spotForm — .fhint · .mrrow(MrRow · MrInput) · .ghead 묶음 이름 · .fchips 의 .tchip(줄바꿈) · .mrnone · 한마디 .frow · .fchip
            val lk = lookOf(Store.theme.collectAsState().value)
            val nc = OldColor.of(0x7C93A8, lk)
            val th = OldColor.of(0xF1F7FC, lk)
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
                if (move) TextButton({ step = "pick" }) { Text(t("← 위치")) }
                Text(t("올린 글은 누구나 볼 수 있습니다. 이름·연락처를 입력하시면 함께 공개됩니다. 올린 뒤에도 직접 삭제할 수 있습니다."),
                    Modifier.padding(top = 8.dp), fontSize = 12.sp, color = OldColor.of(0x8AA0B4, lk))   // 옛 .fhint
                if (!move) Text(t("위치(핀)는 운영자만 옮길 수 있습니다. 위치가 틀렸다면 다녀온 이야기로 알려 주세요."), fontSize = 12.5.sp, lineHeight = 21.sp, color = nc)
                MrRow(t("이름"), under = if (errName.isNotEmpty()) ({ Text(errName, fontSize = 12.5.sp, color = OldColor.of(0xE4756A, lk)) }) else null) {
                    MrInput(name, { name = it; errName = "" }, Modifier.weight(1f), true, ph = t("예: 안도항 물양장"))
                }
                MrRow(t("종류")) { }
                FlowRow(Modifier.padding(bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Berth.KINDS.forEach { k -> OldFilter(kind.ifEmpty { "port" } == k.v, { kind = if (kind == k.v) "" else k.v }, { Text(t(k.name)) }) }   // 옛 .tchip
                }
                GHead(t("바람막이"))
                Text(Rich.safe(t("여기서 <b>트여 있는</b> 방향을 눌러 주세요. 그 방향에서 바람이 불면 배가 흔들리거나 위험합니다.")), fontSize = 12.5.sp, lineHeight = 21.sp, color = nc)
                FlowRow(Modifier.padding(top = 8.dp, bottom = 10.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Berth.DIRS.forEach { x -> OldFilter(x in open, { open = if (x in open) open.filter { it != x } else open + x }, { Text(t(Berth.DIR_KO[x] ?: x)) }) }
                }
                GHead(t("수심과 바닥"))
                // 옛 .mrrow — 수심 [90] m · .tchip 저조위 기준
                MrRow(t("수심")) {
                    MrInput(depth, { v ->
                        depth = v.filter { ch -> ch.isDigit() || ch == '.' }
                        // ★ 손으로 고치면 환산한 근거는 버린다 (옛 앱 spotKeep)
                        val f = depthFrom
                        if (f != null && depth.trim() != numText(f["out"])) depthFrom = null
                    }, Modifier.width(90.dp), true, num = true)
                    Text("m", color = th)
                    Spacer(Modifier.width(8.dp))
                    OldFilter(lowTide, { lowTide = !lowTide }, { Text(t("저조위 기준")) })
                }
                PlainButton({ step = "depth" }, Modifier.fillMaxWidth()) { Text(t("수심계로 측정한 값을 입력하면 저조위 기준으로 환산합니다"), textAlign = TextAlign.Center) }
                val f = depthFrom
                if (f != null) Text(I18n.tsub("측정값 {raw}m에서 당시 조위 {tide}m를 뺐습니다 · {spot} 조위 기준",
                    mapOf("raw" to numText(f["raw"]), "tide" to numText(f["tide"]), "spot" to (f.s("spot") ?: ""))), color = OldColor.of(0x46B87C, lk), fontSize = 12.5.sp)
                else Text(Rich.safe(t("우리나라 바다는 조차가 큽니다. 수심계 값은 <b>측정한 시점</b> 기준이라 그대로 입력하면 저조 때 좌초할 수 있습니다.")).let { a ->
                    androidx.compose.ui.text.buildAnnotatedString {
                        append(a)
                        append("\n" + t("해도에서 저조위 기준 수심을 이미 알고 계시면 그 값을 입력하고 칩을 켜 주세요."))
                    }
                }, color = nc, fontSize = 12.5.sp, lineHeight = 21.sp)
                MrRow(t("바닥")) { }
                FlowRow(Modifier.padding(bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Berth.BOTTOM.forEach { x -> OldFilter(bottom == x, { bottom = if (bottom == x) "" else x }, { Text(t(x)) }) }
                }
                MrRow(t("물때")) { MrInput(tideNote, { tideNote = it }, Modifier.weight(1f), true, ph = t("예: 중조 이상에만 접안")) }
                GHead(t("시설"))
                FlowRow(Modifier.padding(bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Berth.FAC.forEach { x -> OldFilter(x.k in fac, { fac = if (x.k in fac) fac - x.k else fac + x.k }, { Text(t(x.name)) }) }
                }
                MrRow(t("요금")) { MrInput(fee, { fee = it }, Modifier.weight(1f), true, ph = t("예: 하루 3만원 / 무료")) }
                MrRow(t("연락처")) { MrInput(tel, { tel = it }, Modifier.weight(1f), true, ph = t("예: 061-000-0000")) }
                FField("한마디", note, { note = it }, ph = "다녀와서 알게 된 것을 입력해 주세요", multi = true, rows = 4, mod = Modifier.padding(top = 9.dp))   // 옛 .frow
                if (Berth.canPhoto(s)) {
                    photos.forEachIndexed { i, u ->
                        Box {
                            PhotoImg(u, Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp)), want = 800, crop = false)
                            TextButton({ photos = photos.filterIndexed { j, _ -> j != i } }, Modifier.align(Alignment.TopEnd)) { Text("✕") }
                        }
                    }
                    Box {
                        Box(Modifier.padding(top = 8.dp)) { FChip(I18n.tsub("+ 사진 추가 ({n}장)", mapOf("n" to photos.size))) { photoMenu = true } }   // 옛 .fchip
                        DropdownMenu(photoMenu, { photoMenu = false }) {
                            DropdownMenuItem({ Text(t("촬영")) }, {
                                photoMenu = false
                                pk.cam()
                            })
                            DropdownMenuItem({ Text(t("앨범")) }, {
                                photoMenu = false
                                pk.album()
                            })
                        }
                    }
                } else Text(t("사진은 올린 분과 운영자만 변경할 수 있습니다."), Modifier.padding(top = 8.dp), fontSize = 11.sp, color = OldColor.of(0x7B8794, lk))   // 옛 .mrm #7b8794
                if (busy) Text(t("사진 업로드 중…"), Modifier.padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(0x6E8497, lookOf(Store.theme.collectAsState().value)))   /* 옛 .fhint */
                Spacer(Modifier.height(30.dp))
            }
        }
    }
}

// ── 위치 지정 (옛 앱 spotPickPlace · spotUseGPS · spotPlaceNext) — 홈포트 고르기와 같은 지도
@Composable
private fun SpotPickPlace(cur: LL?, onCancel: () -> Unit, onNext: (LL) -> Unit) {
    val st = remember { SeaMapState() }
    var picked by remember { mutableStateOf(cur) }
    var err by remember { mutableStateOf<String?>(null) }
    val fix = rememberFix("정박지 위치 지정")
    val h = LocalConfiguration.current.screenHeightDp
    fun gps(quiet: Boolean) = fix(quiet, 0L) { ll ->
        if (ll == null) {
            if (!quiet) err = t("위치를 가져오지 못했습니다.")
        } else {
            val p = LL(fix5(ll.lat), fix5(ll.lon))
            st.pickAt(p, 14)
            picked = p
        }
    }
    LaunchedEffect(Unit) {
        st.pick = cur
        if (cur != null) st.go(cur.lat, cur.lon, fitView(listOf(cur), 360.0, 300.0).z) else gps(true)
    }
    FullPane(t("위치 지정"), onCancel, right = {
        TextButton({
            val p = picked
            if (p == null) Say.tell(t("지도를 눌러 위치를 지정해 주세요")) else onNext(p)
        }) { Text(t("다음으로")) }
    }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SeaMap(st, Modifier.fillMaxWidth().height((h * 0.48f).dp), pickMode = true, onPick = { picked = it })
            Text(t("지도를 누르면 그 위치가 지정됩니다 · 끌어서 이동 · 두 손가락으로 확대") + "\n" + t("배를 대는 위치에 최대한 가깝게 표시해 주세요."),
                fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), modifier = Modifier.fillMaxWidth().padding(top = 26.dp))   // 옛 .mrnone 왼쪽
            err?.let { Text(it, color = LocalSem.current.red) }
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                PlainButton({
                    err = null
                    gps(false)
                }, Modifier.heightIn(min = 52.dp)) { Text(t("현재 위치로"), fontSize = 16.sp) }
            }
            Spacer(Modifier.height(40.dp))
        }
    }
}

// ── 수심 환산 (옛 앱 spotDepthCalc · spotDepthAdj · spotDepthTime · spotDepthNow · spotDepthApply)
//   저조위 기준 = 잰 수심 − 그 시각 조위. 사람이 넣을 것은 '잰 값' 하나뿐이다.
@Composable
private fun SpotDepthCalc(lat: Double, lon: Double, cur: Double?, onCancel: () -> Unit, onApply: (String, JsonObject) -> Unit) {
    val sem = LocalSem.current
    val tide by Wx.tide.collectAsState()
    var raw by remember { mutableStateOf(if (cur != null && cur.isFinite() && cur > 0) cur else 3.0) }
    var ts by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var loading by remember { mutableStateOf(tide == null) }
    val ctx = androidx.compose.ui.platform.LocalContext.current
    val hcv by HcJs.ver.collectAsState()
    LaunchedEffect(Unit) {
        if (Wx.tide.value == null) runCatching { Wx.loadTide() }
        loading = false
        // 관 물때표가 없으면 조화상수 셈을 부탁한다 (옛 tideAtPlace 의 둘째 갈래)
        if (!HcJs.tried(lat, lon)) runCatching { HcJs.want(ctx, lat, lon) }
    }
    val ta = remember(tide, ts, raw, hcv) { Berth.tideAtPlace(lat, lon, ts) }
    val low = ta?.let { Berth.lowTideDepth(raw, it.v) }
    val col = when {
        low == null -> OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value))
        low < 1 -> OldColor.of(0xF05B52, lookOf(Store.theme.collectAsState().value))
        low < 2 -> OldColor.of(0xE8B33C, lookOf(Store.theme.collectAsState().value))
        else -> OldColor.of(0x46B87C, lookOf(Store.theme.collectAsState().value))
    }
    val cal = Calendar.getInstance().apply { timeInMillis = ts }
    val wtxt = "${cal.get(Calendar.MONTH) + 1}/${cal.get(Calendar.DAY_OF_MONTH)} " +
        cal.get(Calendar.HOUR_OF_DAY).toString().padStart(2, '0') + ":" + cal.get(Calendar.MINUTE).toString().padStart(2, '0')
    fun r1(v: Double) = String.format(java.util.Locale.US, "%.1f", v)
    fun apply() {
        val t0 = Berth.tideAtPlace(lat, lon, ts)
        val l = t0?.let { Berth.lowTideDepth(raw, it.v) }
        if (t0 == null || l == null) {
            Say.tell(t("조위 자료가 없어 환산할 수 없습니다.\n\n수심을 직접 입력해 주세요."))
            return
        }
        if (l < 0) {
            Say.tell(t("환산값이 0보다 작습니다.\n\n측정값이나 측정 시각을 다시 확인해 주세요."))
            return
        }
        val out = Oth.jsNum(l)
        onApply(out, buildJsonObject {
            put("raw", raw)
            put("tide", Math.round(t0.v * 100) / 100.0)
            put("spot", t0.spot)
            put("out", out)
            put("ts", Track.iso(ts))
        })
    }
    @Composable
    fun B(label: String, f: () -> Unit) = PlainButton(f, Modifier.widthIn(min = 52.dp), contentPadding = PaddingValues(horizontal = 8.dp, vertical = 8.dp)) { Text(label) }
    FullPane(t("수심 환산"), onCancel, right = {
        // 옛 .tab.nvsave — 환산할 값이 있을 때만 .on
        OldFilter(low != null, { if (low != null) apply() }, { Text(t("적용"), fontWeight = FontWeight.ExtraBold) })
    }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 14.dp)) {
            if (loading) {
                NoneText(t("물때 정보를 불러오는 중…"))
                return@Column
            }
            Text(Rich.safe(t("수심계 값은 <b>측정한 시점의 수위 기준</b>입니다. 만조 때 측정한 값을 그대로 입력하면 저조 때 좌초할 수 있습니다.")).let { a ->
                androidx.compose.ui.text.buildAnnotatedString {
                    append(a)
                    append("\n" + t("측정값과 측정 시각을 입력하면 그 시각"))
                    pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold))
                    append(t("조위를 빼서"))
                    pop()
                    append(" " + t("저조위 기준으로 환산합니다."))
                }
            }, fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), modifier = Modifier.fillMaxWidth().padding(top = 26.dp))   // 옛 .mrnone 왼쪽
            OldGHead(t("수심계 표시값"))
            Row(Modifier.fillMaxWidth().padding(vertical = 7.dp), horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically) {   // 옛 .mrrow margin 7
                B("−1") { raw = Math.round(maxOf(0.0, raw - 1) * 10) / 10.0 }
                B("−0.1") { raw = Math.round(maxOf(0.0, raw - 0.1) * 10) / 10.0 }
                Text(Oth.nU(r1(raw), "m"), fontSize = 26.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center, modifier = Modifier.widthIn(min = 88.dp))
                B("+0.1") { raw = Math.round((raw + 0.1) * 10) / 10.0 }
                B("+1") { raw = Math.round((raw + 1) * 10) / 10.0 }
            }
            OldGHead(t("측정 시각"))
            Row(Modifier.fillMaxWidth().padding(vertical = 7.dp), horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically) {   // 옛 .mrrow margin 7
                // 앞날은 못 잰다 — 지금보다 뒤로는 안 간다
                B(t("−1시간")) { ts = minOf(System.currentTimeMillis(), ts - 60 * 60000L) }
                B(t("−10분")) { ts = minOf(System.currentTimeMillis(), ts - 10 * 60000L) }
                Text(wtxt, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center, maxLines = 1, modifier = Modifier.widthIn(min = 88.dp))
                B(t("+10분")) { ts = minOf(System.currentTimeMillis(), ts + 10 * 60000L) }
                B(t("+1시간")) { ts = minOf(System.currentTimeMillis(), ts + 60 * 60000L) }
            }
            Box(Modifier.fillMaxWidth().padding(vertical = 7.dp), contentAlignment = Alignment.Center) { PlainButton({ ts = System.currentTimeMillis() }) { Text(t("현재 시각")) } }
            OldGHead(t("환산"))
            if (ta != null) {
                Text(androidx.compose.ui.text.buildAnnotatedString {
                    append(t("가까운 조위관측소"))
                    pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold))
                    append(Names.nameFor(ta.spot))
                    pop()
                    append(" · " + Math.round(ta.dist) + "km\n")
                    append(I18n.tsub("측정값 {raw}m에서 그 시각의 조위 {v}m를 뺍니다.", mapOf("v" to String.format(java.util.Locale.US, "%.2f", ta.v), "raw" to r1(raw))))
                }, fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), modifier = Modifier.fillMaxWidth().padding(top = 26.dp))   // 옛 .mrnone 왼쪽
                if (ta.dist > 50) Text(I18n.tsub("가장 가까운 조위관측소가 {km}km 떨어져 있습니다. 해도 수심과 함께 확인해 주세요.", mapOf("km" to Math.round(ta.dist).toString())),
                    fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0xE8B33C, lookOf(Store.theme.collectAsState().value)), modifier = Modifier.fillMaxWidth().padding(top = 26.dp))   // 옛 .mrnone 왼쪽 #E8B33C
                Text(I18n.tsub("저조위 기준 {v}", mapOf("v" to (if (low == null) "—" else Oth.nU(r1(low), "m")))), fontSize = 30.sp, fontWeight = FontWeight.Bold,
                    color = col, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(vertical = 7.dp))
                if (low != null && low < 0) Text(t("계산 결과가 0보다 작습니다. 측정값이나 측정 시각을 다시 확인해 주세요."), textAlign = TextAlign.Center, fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0xF05B52, lookOf(Store.theme.collectAsState().value)), modifier = Modifier.fillMaxWidth().padding(top = 26.dp))   // 옛 .mrnone #F05B52
            } else {
                Text(Rich.safe(t("이 위치·이 시각은 조위 자료가 없어 <b>환산할 수 없습니다</b>.")).let { a ->
                    androidx.compose.ui.text.buildAnnotatedString {
                        append(a)
                        append("\n" + t("관측소 자료가 없는 해역이거나, 측정 시각이 자료 기간을 벗어났습니다. 임의의 값을 넣으면 좌초 위험이 있어 비워 둡니다."))
                        append("\n" + t("수심을 직접 입력하고, 기준을 아시면 '저조위 기준'을 눌러 주세요."))
                    }
                }, fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0xF05B52, lookOf(Store.theme.collectAsState().value)), modifier = Modifier.fillMaxWidth().padding(top = 26.dp))   // 옛 .mrnone 왼쪽 #F05B52
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}
