package kr.baetnil.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ArrowBack
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.layout
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.material.icons.outlined.Search
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 남의 배 탭 · 커뮤니티 › 배 둘러보기 · 숨긴 배 · 차단한 사람 · 신고 · 참여 신청 화면.
//   옛 앱 openExplore · exploreRowsHtml · expRowsHtml · reportBoat · openHidden · openMuted · askJoin 그대로.
//   배 페이지는 BoatPage.kt. 아이폰 OthersUi.swift 와 같다.

/** 옛 앱 .chip · .chip.notice · .chip.good — 남의 배 화면 곳곳에 쓴다 */
@Composable
fun OChip(s: String, kind: String = "") {
    val look = lookOf(Store.theme.collectAsState().value)
    // 옛 renderContacts 문서 줄 — 「{n}일 지남」(빨강 바탕 흰 글) · 「{n}일 남음」(노랑 바탕 검은 글), 글자에 박은 색이라 테마와 상관없다
    if (kind == "dlate" || kind == "dsoon") {
        val bg = androidx.compose.ui.graphics.Color(if (kind == "dlate") 0xFFF05B52 else 0xFFE8B33C)
        val fg = androidx.compose.ui.graphics.Color(if (kind == "dlate") 0xFFFFFFFF else 0xFF1B1B1B)
        Text(s, fontSize = 11.sp, fontWeight = FontWeight.ExtraBold, color = fg, maxLines = 1,
            modifier = Modifier.background(bg, RoundedCornerShape(999.dp)).padding(horizontal = 9.dp, vertical = 3.dp))
        return
    }
    // 옛 마지막 규칙 — .chip{border:none; 11px; weight 500; padding 3px 9px; 바탕 rgba(9,24,39,.62); 글 var(--tm) #8AA0B4;
    //   box-shadow inset 1px rgba(255,255,255,.09)} · .nchip 도 같음 · .chip.late/.notice/.good/… 는 바탕·글색만 제 것
    val fg = when (kind) {
        "notice" -> 0xFFE0B0; "late", "engoff" -> 0xFF9A8A; "good", "engon" -> 0x7AEFAA; "mute" -> 0x7B8794; "who" -> 0x9ED0F5; "yel" -> 0xE8B33C; "warn" -> 0xD9AE63   /* yel — 옛 style="color:#E8B33C" (재고 부족) */
        else -> 0x8AA0B4
    }
    val bg = when (kind) {
        "notice" -> OldColor.of(0x7A5A2A, look); "late" -> OldColor.of(0x7A3A30, look); "good" -> OldColor.of(0x17453A, look)
        "engon", "who" -> OldColor.of(0x14304A, look); "engoff" -> OldColor.of(0x2A1A1A, look); "mute" -> OldColor.of(0x1A2430, look); "warn" -> OldColor.of(0x3A2A18, look)   // warn — 옛 .chip.warn
        else -> OldColor.of(0x091827, 0.62, look)
    }
    Text(s, fontSize = 11.sp, fontWeight = FontWeight.Medium, color = OldColor.of(fg, look), maxLines = 1,
        modifier = Modifier.background(bg, RoundedCornerShape(999.dp)).border(1.dp, OldColor.of(0xFFFFFF, 0.09, look), RoundedCornerShape(999.dp))
            .padding(horizontal = 9.dp, vertical = 3.dp))
}
@Composable
fun NoneText(s: String, left: Boolean = false) {
    // 옛 .mrnone (마지막 규칙) — 12.5px #7C93A8 · 가운데 · 위 26 · 줄 1.7. left 는 style="text-align:left"
    Text(s, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, lineHeight = 21.25.sp,
        textAlign = if (left) TextAlign.Start else TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(top = 26.dp, bottom = 4.dp))
}
@Composable
fun SearchBox(ph: String, q: String, onQ: (String) -> Unit) {
    // ★ 2026-12-17 #98 사진 대조 — 옛 앱 .qbox input 그대로: 앞에 돋보기, 바탕 rgba(0,0,0,.30), 테두리 1px rgba(255,255,255,.10),
    //   모서리 13, 누르면 테두리 rgba(156,198,232,.55). 흰색 테마는 btLook light() 값. 글씨는 16(입력칸은 16 이상).
    val sem = LocalSem.current
    val light = sem.look == Look.Light
    var focus by remember { mutableStateOf(false) }
    val bd = if (focus) (if (light) Color(0x8C002347) else Color(0x8C9CC6E8)) else (if (light) Color(0x1A010101) else Color(0x1AFFFFFF))
    val shape = RoundedCornerShape(13.dp)
    androidx.compose.foundation.text.BasicTextField(q, onQ, singleLine = true,
        textStyle = LocalTextStyle.current.copy(fontSize = 16.sp, color = MaterialTheme.colorScheme.onBackground),
        cursorBrush = androidx.compose.ui.graphics.SolidColor(MaterialTheme.colorScheme.primary),
        modifier = Modifier.fillMaxWidth().onFocusChanged { focus = it.isFocused },
        decorationBox = { inner ->
            Row(Modifier.fillMaxWidth().clip(shape).background(if (light) Color(0x4DFAFAFA) else Color(if (focus) 0x6B000000 else 0x4D000000))
                .border(1.dp, bd, shape).padding(horizontal = 14.dp, vertical = 13.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(androidx.compose.material.icons.Icons.Outlined.Search, null, Modifier.size(17.dp), tint = OldColor.of(0x93AABD, lookOf(Store.theme.value)))   // 옛 .qbox 돋보기 #93AABD
                Spacer(Modifier.width(9.dp))
                Box(Modifier.weight(1f)) { if (q.isEmpty()) Text(ph, color = OldColor.of(0x8AA0B4, lookOf(Store.theme.value)), fontSize = 16.sp, maxLines = 1)   /* 옛 ::placeholder */; inner() }
            }
        })
}

/** 배 페이지를 어디서 어느 자리로 여나 (옛 앱 expJump) */
data class BoatOpen(val boatId: String, val sec: String = "", val rid: String = "")

// ── 남의 배 탭 (옛 앱 expKind = expSub)
private val PH = mapOf("voyage" to "항구 · 배 이름으로 찾기", "maint" to "정비 항목 · 계통으로 찾기", "review" to "제품 · 제조사 · 종류로 찾기", "boatrv" to "제조사 · 모델로 찾기")
@Composable
fun OthersScreen(kind: String) {
    val biz by Explore.biz.collectAsState()
    val rowsAll by Explore.rows.collectAsState()
    val errs by Explore.err.collectAsState()
    val hv by Hide.ver.collectAsState()
    val locked by Store.locked.collectAsState()
    val boat by Store.boat.collectAsState(initial = null)
    var q by remember(kind) { mutableStateOf("") }
    var open by remember { mutableStateOf<BoatOpen?>(null) }
    var write by remember { mutableStateOf<JsonObject?>(null) }
    LaunchedEffect(biz) { Explore.load(biz) }
    Column(Modifier.fillMaxSize().padding(horizontal = 14.dp)) {
        Spacer(Modifier.height(8.dp))
        SearchBox(t(PH[kind] ?: ""), q) { q = it }
        // ★ 4.66 — 리뷰는 「쓰는 것」이다. 인터넷과 상관없이 늘 먼저 그린다.
        if (kind == "review" || kind == "boatrv") {
            OkButton({
                val b = boat
                if (locked || b == null) return@OkButton        // 옛 앱 addReview — 잠금 시 조용히 무시
                var o = Kinds.review.fresh()
                if (kind == "boatrv") o = JsonObject(o + mapOf("typ" to JsonPrimitive("boat"), "maker" to JsonPrimitive(b.s("maker") ?: ""),
                    "model" to JsonPrimitive(b.s("model") ?: ""), "year" to (b["year"] ?: JsonPrimitive("")), "kind" to JsonPrimitive(""), "sys" to JsonPrimitive("")))
                write = o
            }, Modifier.fillMaxWidth().padding(top = 10.dp).heightIn(min = 40.dp)) { Text(t(if (kind == "boatrv") "+ 내 배 리뷰" else "+ 제품 리뷰")) }
        }
        val e = errs[biz]; val got = rowsAll[biz]
        when {
            e != null && got == null -> NoneText(e)
            got == null -> NoneText(t("불러오는 중…"))
            else -> {
                val rows = remember(got, kind, q, hv) { Oth.rows(Explore.seen(biz), kind, q) }
                if (rows.isEmpty()) {
                    val why = mapOf("voyage" to "아직 공개된 항해일지가 없습니다", "maint" to "아직 공개된 정비수첩이 없습니다",
                        "review" to "아직 공개된 제품 리뷰가 없습니다", "boatrv" to "아직 공개된 배 리뷰가 없습니다")
                    NoneText(t(if (q.isEmpty()) why[kind] ?: "" else "검색 결과가 없습니다"))
                    if (q.isEmpty()) Text(t(when (kind) {
                        "maint" -> "내 정비 기록에 「정비 절차」를 입력하고 공개를 켜면 여기에 표시됩니다."
                        "review", "boatrv" -> "위에 있는 쓰기 버튼으로 첫 리뷰를 남겨 보세요. 배 공개 설정에서 「제품 리뷰 · 배 리뷰」를 켜면 여기에 표시됩니다."
                        else -> "배 공개 설정에서 「항해일지」를 켜면 여기에 표시됩니다."
                    }), Modifier.fillMaxWidth().padding(top = 26.dp), color = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value)), fontSize = 12.5.sp, lineHeight = 21.25.sp)   // 옛 .mrnone 왼쪽 · #7b8794
                } else {
                    // ★ 4.70 — 목록 제목부터 옮긴다. 배마다 한 번만 부른다 (서버가 배 하나를 통째로 옮겨 담아 둔다)
                    LaunchedEffect(rows) {
                        val seen = HashSet<String>()
                        rows.take(30).forEach { o ->
                            val bid = o.b.s("id") ?: return@forEach
                            if (!seen.add(bid)) return@forEach
                            Tr.auto("boatPublic", bid, Tr.pubBoatText(o.b), doc = o.b)
                        }
                        // ★ 2026-12-17 — 옛 정비 기록(maint 배열)과 장비 이름은 서버 tr 이 옮기는 칸에 없다.
                        //   옛 앱 4.81 「보이는 모든 글자는 보는 사람 말로」 — 문서 길로 못 가는 글자는 trText(옛 앱 trWordsAuto) 로 옮긴다.
                        if (kind == "maint") Tr.wordsAuto(rows.take(30).flatMap { o -> listOfNotNull(if (o.old) o.r.s("title") else null, o.r.s("gear")) }.filter { it.isNotBlank() })
                    }
                    // 옛 .fleet 줄은 화면 끝까지 — 바깥 여백 14 를 되돌린다
                    LazyColumn(Modifier.fillMaxSize().layout { m, c ->
                        val w = 14.dp.roundToPx()
                        val p = m.measure(c.copy(minWidth = c.maxWidth + 2 * w, maxWidth = c.maxWidth + 2 * w))
                        layout(c.maxWidth, p.height) { p.place(-w, 0) }
                    }) {
                    items(rows.take(200)) { o ->
                        Box(Modifier.fillMaxWidth().clickable {
                            open = BoatOpen(o.b.s("id") ?: "", if (kind == "boatrv") "review" else kind, o.r.s("id") ?: "")
                        }) { ExpRow(kind, o) }
                    }
                    }
                }
            }
        }
    }
    open?.let { BoatPage(it) { open = null } }
    write?.let { RecEdit(Kinds.review, it, true, locked) { write = null } }
}

// 기록 한 줄 — 어느 배 것인지 늘 붙인다 (옛 앱 expRowsHtml)
@Composable
private fun ExpRow(kind: String, o: Oth.Row) {
    val r = o.r
    Tr.ver.collectAsState().value
    val bid = o.b.s("id") ?: ""
    val rid = r.s("id") ?: ""
    val title = when (kind) {
        "voyage" -> Tr.inArr("voyage", rid, "title", Oth.pubVoyName(r).ifEmpty { r.s("date") ?: "" }, bid)
        "maint" -> Tr.inArr(if (o.old) "maint" else "mlog", rid, "title", r.s("title") ?: "", bid).let { if (o.old) Tr.word(it) else it }
        else -> Tr.inArr("review", rid, "title", (r.s("title") ?: "").ifEmpty { r.s("kind") ?: "" }, bid)
    }
    val subs: List<String> = when (kind) {
        "voyage" -> {
            val d = Oth.voyNmNum(r)
            listOf(listOf(r.s("date"), if (d > 0) Oth.jsNum(Math.round(d * 10) / 10.0) + " NM" else null, r.s("kind")?.takeIf { it.isNotEmpty() }?.let { t(it) })
                .filter { !it.isNullOrEmpty() }.joinToString(" · "))
        }
        "maint" -> {
            val g = Tr.word(r.s("gear") ?: "").ifEmpty { listOfNotNull(r.s("maker"), r.s("model")).filter { it.isNotEmpty() }.joinToString(" ") }
            val w = if (Pub.truthy(r["work"])) I18n.tsub("소요 시간 {v}", mapOf("v" to Oth.durOf(r["work"]))) else null
            // 웹 5.74 — 장비 이름과 종류가 같으면 한 번만 (.filter((x, i, a) => x && a.indexOf(x) === i))
            listOf(listOf(g, r.s("kind")?.takeIf { it.isNotEmpty() }?.let { t(it) }, r.s("date"), w).filter { !it.isNullOrEmpty() }.distinct().joinToString(" · "))
        }
        else -> {
            val tags = mutableListOf<String>()
            if (Pub.truthy(r["year"])) tags.add(I18n.tsub("{n}년식", mapOf("n" to strOf(r["year"]))))
            r.s("used")?.takeIf { it.isNotEmpty() }?.let { tags.add(Oth.rvUsedName(it)) }
            if (boolOf(r["again"]) == true) tags.add(t("재구매 의사 있음"))
            if (boolOf(r["again"]) == false) tags.add(t("재구매 의사 없음"))
            val p = r["price"]; if (p != null && p !is JsonNull) tags.add(Oth.money(p) + t((r.s("cur") ?: "").ifEmpty { "원" }))
            listOf(Tr.inArr("review", rid, "text", r.s("text") ?: "", bid).take(70), tags.joinToString(" · ")).filter { it.isNotEmpty() }
        }
    }
    // 옛 .fleet{padding 11 12 · 밑줄 #12283e} · .fname{14.5 · 700 · #dfe8f2 · 사이 6} · .fsub{12 · #8a97a8 · 위 3}
    val look = lookOf(Store.theme.value)
    val fs = OldColor.of(0x8A97A8, look)
    val line = OldColor.of(0x12283E, look)
    Column(Modifier.fillMaxWidth().drawBehind { drawLine(line, Offset(0f, size.height - 0.5f), Offset(size.width, size.height - 0.5f), 1.dp.toPx()) }
        .padding(horizontal = 12.dp, vertical = 11.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(title, fontSize = 14.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xDFE8F2, look), modifier = Modifier.weight(1f, fill = false))
            if (kind == "voyage" && r.arr("photos").isNotEmpty()) OChip(I18n.tsub("사진 {n}", mapOf("n" to r.arr("photos").size)))
            if (kind == "maint") OChip(I18n.tsub("{n}단계", mapOf("n" to r.arr("how").size)))
            if (kind == "maint") numOf(r["hard"])?.takeIf { it > 0 }?.let { Text(Gear.hardText(it.toInt()), fontSize = 12.5.sp, letterSpacing = 1.sp, color = OldColor.of(0xE8B33C, lookOf(Store.theme.value)))   /* 옛 .rvst */ }
            if ((kind == "review" || kind == "boatrv") && (numOf(r["stars"]) ?: 0.0) > 0) Text(Oth.rvStarText(r["stars"]), fontSize = 12.5.sp, letterSpacing = 1.sp, color = OldColor.of(0xE8B33C, lookOf(Store.theme.value)))   /* 옛 .rvst */
        }
        subs.forEach { Text(it, fontSize = 12.sp, color = fs) }
        Text(listOf(o.b.s("name"), o.b.s("port")).filter { !it.isNullOrEmpty() }.joinToString(" · "), fontSize = 12.sp, color = fs)
    }
}

// ── 커뮤니티 › 배 둘러보기 (옛 앱 openExplore · exploreRowsHtml)
@Composable
fun ExploreScreen() {
    val biz by Explore.biz.collectAsState()
    val rowsAll by Explore.rows.collectAsState()
    val errs by Explore.err.collectAsState()
    val hv by Hide.ver.collectAsState()
    var q by remember { mutableStateOf("") }
    var open by remember { mutableStateOf<BoatOpen?>(null) }
    var hidden by remember { mutableStateOf(false) }
    LaunchedEffect(biz) { Explore.load(biz) }
    // 옛 .fleet 줄은 화면 끝까지 — 바깥 여백 14 는 위 거르기 줄 · 찾기 칸 · 안내 글에만
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.padding(start = 14.dp, end = 14.dp, top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OldFilter(!biz, { Explore.biz.value = false }, { Text(t("전체")) })
            OldFilter(biz, { Explore.biz.value = true }, { Text(t("영업")) })
        }
        Box(Modifier.padding(horizontal = 14.dp)) { SearchBox(t("배 이름 · 항구 · 제조사 · 모델로 찾기"), q) { q = it } }
        val e = errs[biz]; val got = rowsAll[biz]
        when {
            e != null && got == null -> Box(Modifier.padding(horizontal = 14.dp)) { NoneText(e) }
            got == null -> Box(Modifier.padding(horizontal = 14.dp)) { NoneText(t("불러오는 중…")) }
            else -> {
                val list = remember(got, q, hv) { Oth.boatFilter(Explore.visible(Hide.filterHidden(Explore.seen(biz))), q) }
                val hid = remember(hv) { Hide.hiddenBoats().size }
                // ★ 4.81 — 배도 문서 길로 미리 옮겨 둔다. 이름 · 매어 둔 곳은 기계로 옮기지 않는다(nameFor)
                LaunchedEffect(list) { Tr.listAuto("boatPublic", list) { x -> (x.s("name") ?: "") + " " + (x.s("port") ?: "") } }
                LazyColumn(Modifier.fillMaxSize()) {
                    if (list.isEmpty()) item { Box(Modifier.padding(horizontal = 14.dp)) { NoneText(t(if (q.isNotEmpty()) "찾는 배가 없습니다" else if (biz) "영업 배가 아직 없습니다" else "공개된 배가 아직 없습니다")) } }
                    items(list) { x ->
                        Box(Modifier.fillMaxWidth().clickable { open = BoatOpen(x.s("id") ?: "") }) { ExpBoatRow(x) }
                        HorizontalDivider(color = OldColor.of(0x12283E, lookOf(Store.theme.value)))   // 옛 .fleet 밑줄 #12283e
                    }
                    if (hid > 0) item {
                        // 옛 .mrrow(가운데 · padding 12) [숨긴 배 {n}척 보기](.minib)
                        Box(Modifier.fillMaxWidth().padding(12.dp), contentAlignment = Alignment.Center) {
                            MiniBtn(I18n.tsub("숨긴 배 {n}척 보기", mapOf("n" to hid))) { hidden = true }
                        }
                    }
                }
            }
        }
    }
    open?.let { BoatPage(it) { open = null } }
    if (hidden) HiddenBoats { hidden = false }
}
@Composable
private fun ExpBoatRow(x: JsonObject) {
    // 옛 .fleet{padding:11px 12px} .fname{14.5px; 700; #dfe8f2} · .fsub{12px; #8a97a8; 위 3}
    val look = lookOf(Store.theme.collectAsState().value)
    Column(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 11.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text((x.s("name") ?: "").ifEmpty { t("이름 없음") }, fontWeight = FontWeight.Bold, fontSize = 14.5.sp, color = OldColor.of(0xDFE8F2, look))
            OChip(t(x.s("typeName") ?: ""))
            if (Pub.truthy(x["adminHidden"])) OChip(t("숨김"), "notice")   // 옛 x.adminHidden — 운영자에게만 보이는 줄
            if (Pub.truthy(x["biz"])) OChip(t("영업"), "notice")
        }
        Text(listOf(x.s("port"), x.s("maker"), x.s("model")).filter { !it.isNullOrEmpty() }.joinToString(" · "),
            fontSize = 12.sp, color = OldColor.of(0x8A97A8, look))
    }
}

// 화면 하나를 통째로 덮는 창 — 머리줄(뒤로 · 제목 · 오른쪽 단추)
@Composable
fun FullPane(title: String, onBack: () -> Unit, right: @Composable RowScope.() -> Unit = {}, foot: (@Composable () -> Unit)? = null,
             content: @Composable ColumnScope.() -> Unit) {
    Dialog(onBack, DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = panelBg()) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onBack) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
                    // 옛 판이 열리면 화면 이름은 머리줄 #hNav .htit{19px; 500; -.03em; var(--th)}
                    Text(title, Modifier.weight(1f), fontWeight = FontWeight.Medium, fontSize = 19.sp, letterSpacing = (-0.03).em, maxLines = 1,
                        overflow = TextOverflow.Ellipsis, color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))
                    right()
                }
                // 옛 openForm .formFoot — 쓰는 창은 맨 아래에 [삭제] [취소] [확인] (FormFoot)
                if (foot == null) content() else { Column(Modifier.weight(1f).fillMaxWidth()) { content() }; foot() }
            }
        }
    }
}

// ── 숨긴 배 (옛 앱 openHidden)
@Composable
fun HiddenBoats(onClose: () -> Unit) {
    val hv by Hide.ver.collectAsState()
    val ids = remember(hv) { Hide.hiddenBoats() }
    val names = remember { mutableStateMapOf<String, JsonObject>() }
    LaunchedEffect(ids) {
        for (id in ids) if (names[id] == null) {
            val x = runCatching { Pub.one(id) }.getOrNull()
            names[id] = x ?: buildJsonObject { put("id", id); put("name", t("(삭제된 배)")) }
        }
    }
    FullPane(t("숨긴 배"), onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
            if (ids.isEmpty()) NoneText(t("숨긴 배가 없습니다"))
            ids.forEach { id ->
                val x = names[id]
                // 옛 openHidden — .fleet(.fname · .fsub) · [다시 보기](.minib.blu)
                val lk = lookOf(Store.theme.collectAsState().value)
                Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Column(Modifier.weight(1f)) {
                        Text(x?.s("name") ?: t("불러오는 중…"), fontSize = 14.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xDFE8F2, lk))
                        Text(t(x?.s("typeName") ?: ""), Modifier.padding(top = 3.dp), fontSize = 12.sp, color = OldColor.of(0x8A97A8, lk))
                    }
                    MiniBtn(t("다시 보기"), blu = true) { Hide.unhideBoat(id) }
                }
                Box(Modifier.fillMaxWidth().height(1.dp).background(OldColor.of(0x12283E, lk)))
            }
        }
    }
}

// ── 차단한 사람 (옛 앱 openMuted) — 되돌릴 길이 없으면 막는 기능을 아무도 안 쓴다
@Composable
fun MutedPeople(onClose: () -> Unit) {
    val hv by Hide.ver.collectAsState()
    val ids = remember(hv) { Hide.hiddenPeople() }
    FullPane(t("차단한 사람"), onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
            if (ids.isEmpty()) NoneText(t("차단한 사람이 없습니다"))
            ids.forEach { id ->
                // 옛 openMuted — .fleet(.fname · .fsub 끝 6자리) · [다시 보기](.minib.blu)
                val lk = lookOf(Store.theme.collectAsState().value)
                Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Column(Modifier.weight(1f)) {
                        Text(Hide.mutedName(id).ifEmpty { t("(이름 없음)") }, fontSize = 14.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xDFE8F2, lk))
                        Text(id.takeLast(6), Modifier.padding(top = 3.dp), fontSize = 12.sp, color = OldColor.of(0x8A97A8, lk))
                    }
                    MiniBtn(t("다시 보기"), blu = true) { Hide.unmutePerson(id) }
                }
                Box(Modifier.fillMaxWidth().height(1.dp).background(OldColor.of(0x12283E, lk)))
            }
        }
    }
}

// ── 신고하기 (옛 앱 reportBoat · openForm 'pick')
@Composable
fun ReportForm(kind: String, target: String, extra: JsonObject = JsonObject(emptyMap()), good: String = "신고했습니다.\n확인 후 조치하겠습니다.", more: String? = null, onClose: () -> Unit) {
    var reason by remember { mutableStateOf("spam") }
    var note by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    // 옛 openForm — 맨 아래 [취소] [보내기]
    val okGo: () -> Unit = okGo@{
            val b0 = Report.body(kind, target, reason, note)
            if (b0 == null) { Say.tell(t("신고를 접수하지 못했습니다"), kind = "bad"); return@okGo }
            val b = JsonObject(b0 + extra)
            onClose()
            scope.launch {
                try { Report.send(b); Say.tell(t(good) + (more?.let { "\n\n" + t(it) } ?: ""), kind = "good") }
                catch (e: Exception) { Say.tell(t("보내지 못했습니다: ") + (e.message ?: e.toString()), kind = "bad") }
            }
    }
    FullPane(t("신고하기"), onClose, foot = { FormFoot("보내기", okGo, onClose) }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            FormSub("무엇이 문제인지 알려 주세요")
            // 옛 openForm pick — 칸이 둘이고 사유가 여섯이라 접어 둔다(누르면 목록)
            FormPick("사유", Report.REASONS.map { Opt(it.v, it.name, it.sub) }, reason) { reason = it }
            FField("설명 (선택)", note, { note = it }, ph = "상황 설명", multi = true, rows = 3)
        }
    }
}

// ── 참여 신청 (옛 앱 askJoin) — 선주에게 한마디를 남긴다
@Composable
fun JoinForm(boatId: String, boatName: String, onClose: () -> Unit) {
    var msg by remember { mutableStateOf("") }
    var err by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    // 옛 openForm — 맨 아래 [취소] [신청]
    val okGo: () -> Unit = okGo@{
            val m = msg.trim()
            if (m.isEmpty()) { err = true; return@okGo }
            onClose()
            scope.launch {
                try { Invite.request(boatId, m); Say.tell(t("신청했습니다.") + "\n\n" + t("선주가 승인하면 배 목록에 나타납니다."), kind = "good") }
                catch (e: Exception) { Say.tell(t("신청하지 못했습니다") + ": " + (e.message ?: e.toString()), kind = "bad") }
            }
    }
    FullPane(t("참여 신청@@보내기"), onClose, foot = { FormFoot("신청", okGo, onClose) }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            FormSub((if (boatName.isEmpty()) "" else "$boatName — ") + t("선주가 승인하면 배 목록에 나타납니다."))
            FField("선장님께 한마디", msg, { msg = it; err = false }, ph = "누구인지, 어떻게 알게 되었는지 입력해 주세요", multi = true, rows = 4,
                err = if (err) t("메시지를 입력해 주세요. 선주가 보고 승인 여부를 결정합니다.") else "")
        }
    }
}

/** 옛 openForm .formFoot — 위 선 #1e3a5a · 안쪽 12 16 · 사이 9. .fbtn(나눠 가짐 · 모서리 9 · 안쪽 13 · 15px 700 · 바탕 #14304a · 테두리 #2a5a8a · 글 #9ed0f5),
 *  .fbtn.go(테두리 #4ad9ff · 글 #cfefff), .fbtn.del(제 너비 · 바탕 없음 · 테두리 #7A3A30 · 글 #FF9A8A 600) — [삭제] [취소] [확인] 차례 */
@Composable
fun FormFoot(okText: String, onOk: () -> Unit, onCancel: () -> Unit, enabled: Boolean = true, delText: String? = null, onDel: (() -> Unit)? = null) {
    val look = lookOf(Store.theme.collectAsState().value)
    val line = OldColor.of(0x1E3A5A, look)
    val sh = RoundedCornerShape(9.dp)
    @Composable fun Fb(label: String, mod: Modifier, bg: Int?, bd: Int, fg: Int, w: FontWeight, on: Boolean, f: () -> Unit) =
        Box(mod.alpha(if (on) 1f else 0.45f).clip(sh).background(if (bg != null) OldColor.of(bg, look) else androidx.compose.ui.graphics.Color.Transparent)
            .border(1.dp, OldColor.of(bd, look), sh).clickable(enabled = on, onClick = f).padding(13.dp), contentAlignment = Alignment.Center) {
            Text(label, fontSize = 15.sp, fontWeight = w, color = OldColor.of(fg, look), maxLines = 1)
        }
    Row(Modifier.fillMaxWidth().drawBehind { drawLine(line, androidx.compose.ui.geometry.Offset(0f, 0f), androidx.compose.ui.geometry.Offset(size.width, 0f), 1.dp.toPx()) }
        .navigationBarsPadding().imePadding().padding(horizontal = 36.dp, vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(9.dp), verticalAlignment = Alignment.CenterVertically) {
        if (delText != null && onDel != null) Fb(t(delText), Modifier, null, 0x7A3A30, 0xFF9A8A, FontWeight.SemiBold, true, onDel)
        Fb(t("취소"), Modifier.weight(1f), 0x14304A, 0x2A5A8A, 0x9ED0F5, FontWeight.Bold, true, onCancel)
        Fb(t(okText), Modifier.weight(1f), 0x14304A, 0x4AD9FF, 0xCFEFFF, FontWeight.Bold, enabled, onOk)
    }
}
