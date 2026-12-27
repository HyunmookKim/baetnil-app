package kr.baetnil.app.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.BuildConfig
import kr.baetnil.app.I18n
import kr.baetnil.app.I18n.tsub
import kr.baetnil.app.data.*
import kr.baetnil.app.t
import java.time.*

// ★ 뉴스 — 옛 앱 renderNews: 「{내 나라} 소식」(한국어면 관 자료 · 그 밖은 그 말로 된 기사) · 「세계 소식」 · 「연재」
//   · 날짜별로 묶고(오늘 · 어제), 마지막으로 본 뒤에 올라온 것에 「신규」
//   · 「원문」 은 폰의 브라우저로 연다 (앱 안 브라우저는 쓰지 않는다)
//   · 옛 newsTrAuto · newsTrBar — 기사 제목 · 요약은 저절로 옮기고, 「자동 번역된 글입니다 · 원문 보기」 / 「번역 보기」 줄을 둔다.
//   · 「관심 분야 선택」 · 연재 구독 단추 — 옛 앱 catBar · notiSubBtn · notiSubBar (NotiUi.kt)

fun openLink(c: android.content.Context, url: String?) {
    val u = url?.takeIf { it.startsWith("http://") || it.startsWith("https://") } ?: return
    runCatching { c.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
}

@Composable
private fun Chip(s: String, look: Look) =
    Text(s, Modifier.background(OldColor.of(0x132633, look), RoundedCornerShape(999.dp)).border(1.dp, OldColor.of(0x22323F, look), RoundedCornerShape(999.dp)).padding(horizontal = 9.dp, vertical = 3.dp),
        fontSize = 11.sp, color = OldColor.of(0x8AA0B4, look), maxLines = 1)

@Composable
private fun LinkBtn(s: String, look: Look, on: () -> Unit) =
    Text(s, Modifier.border(1.dp, OldColor.of(0x1B2E3E, look), RoundedCornerShape(999.dp)).clickable(onClick = on).padding(horizontal = 14.dp, vertical = 8.dp),
        fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0xD6E2EC, look))

// 옛 앱 toLocaleDateString(ko-KR / en / ru / ja)
private fun localDate(iso: String?): String {
    val d = runCatching { OffsetDateTime.parse(iso).atZoneSameInstant(ZoneId.systemDefault()).toLocalDate() }
        .recoverCatching { Instant.parse(iso).atZone(ZoneId.systemDefault()).toLocalDate() }.getOrNull() ?: return "—"
    return when (I18n.lang()) {
        "ko" -> "${d.year}. ${d.monthValue}. ${d.dayOfMonth}."
        "ja" -> "${d.year}/${d.monthValue}/${d.dayOfMonth}"
        "ru" -> "%02d.%02d.%d".format(d.dayOfMonth, d.monthValue, d.year)
        else -> "${d.monthValue}/${d.dayOfMonth}/${d.year}"
    }
}

@Composable
fun NewsScreen() {
    val c = LocalContext.current
    val scope = rememberCoroutineScope()
    val look = lookOf(Store.theme.collectAsState().value)
    val boat by Store.boat.collectAsState(initial = null)
    val kr by News.kr.collectAsState()
    val news by News.news.collectAsState()
    val tried by News.newsTried.collectAsState()
    val series by News.series.collectAsState()
    val adm by News.admin.collectAsState()
    var sub by remember { mutableStateOf(News.newsSub) }
    Tr.ver.collectAsState().value     // 옮긴 글이 들어오면 다시 그린다 (옛 renderNews)
    var busy by remember { mutableStateOf(false) }
    // 「신규」 는 이 화면을 열기 전에 마지막으로 본 시각과 견준다 (옛 앱: 그린 뒤에 newsMarkAt)
    val seenAt = remember { News.newsSeenAt() }
    var open by remember { mutableStateOf<JsonObject?>(null) }
    var apply by remember { mutableStateOf(false) }
    var write by remember { mutableStateOf<SW?>(null) }
    var asked by remember { mutableStateOf(News.seriesAsked()) }
    var cats by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        busy = news == null || kr == null
        if (busy) { News.loadKr(); News.loadNews() }
        busy = false
        News.markSeen(boat); News.newsMarkAt(); News.fresh.value = false; News.wxOn.value = false
    }
    LaunchedEffect(sub) { if (sub == "sr") { News.loadAdmin(); News.loadSeries() } }

    val lang = I18n.lang()
    val gov = (kr?.get("gov") as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()
    val items = (news?.get("items") as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()
    val mine = if (lang == "ko") gov else items.filter { (it.s("lang") ?: "en") == lang }
    val world = if (lang == "ko") items else items.filter { (it.s("lang") ?: "en") != lang }
    fun nNew(rows: List<JsonObject>) = rows.count { News.isNew(it, seenAt) }
    val td = OldColor.of(0x6B8298, look); val tm = OldColor.of(0x8AA0B4, look); val th = OldColor.of(0xF1F7FC, look); val bd2 = OldColor.of(0x132433, look)

    // 연재자면 떠 있는 「+ 연재 글 올리기」 — 옛 앱 fabActs: newsSub === 'sr' && canSeries() (보기 전용이면 없다)
    val lockedNow by Store.locked.collectAsState()
    FabActs(if (!lockedNow && sub == "sr" && adm != null && News.canSeries()) listOf("+ 연재 글 올리기" to { scope.launch { if (seriesGate(null)) write = SW(null) } }) else emptyList())

    Box(Modifier.fillMaxSize()) {
    Column(Modifier.fillMaxSize()) {
        // 갈래 줄 — 옛 앱 .pinbar .subrow
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 8.dp)) {
            listOf(Triple("kr", News.homeName(), nNew(mine)), Triple("ww", t("세계 소식"), nNew(world)), Triple("sr", t("연재"), 0)).forEach { (k, n, cnt) ->
                TextButton({ sub = k; News.newsSub = k; Tr.newsReset() }) {
                    // 옛 .subrow button — 15px 450 -.015em var(--tm), .on var(--th) 550
                    Text(n, fontSize = 15.sp, color = if (sub == k) th else tm, fontWeight = if (sub == k) FontWeight(550) else FontWeight(450), letterSpacing = (-0.015).em)
                    if (cnt > 0) Text(cnt.toString(), Modifier.padding(start = 5.dp).background(OldColor.of(0x1A4A7A, look), RoundedCornerShape(7.dp))
                        .border(1.dp, OldColor.of(0x2A6AA0, look), RoundedCornerShape(7.dp)).padding(horizontal = 5.dp), fontSize = 10.sp, color = OldColor.of(0xBFE6FF, look))
                }
            }
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 40.dp)) {
            if (busy && sub != "sr") { None(t("뉴스 불러오는 중…"), look); return@Column }
            when (sub) {
                "kr" -> {
                    CatBar { cats = true }
                    if (mine.isNotEmpty()) { LaunchedEffect(mine, lang) { Tr.newsAuto(mine) }; NewsTrBar(mine) }
                    if (mine.isNotEmpty()) ByDay(mine, seenAt, look) { n -> if (lang == "ko") KrRow(n, seenAt, look) else WwRow(n, seenAt, look) }
                    else None(t("아직 수집된 소식이 없습니다.") + "\n\n" + t("이 언어로 소식을 제공하는 곳이 아직 많지 않습니다. 「세계 소식」은 자동으로 번역해 드립니다."), look, left = true)
                }
                "ww" -> {
                    CatBar { cats = true }
                    if (world.isNotEmpty()) {
                            Text(tsub("마지막 수집 {d} · {n}건", mapOf("d" to localDate(news?.s("updated")), "n" to world.size)),
                                Modifier.padding(start = 18.dp, end = 18.dp, top = 12.dp), fontSize = 11.sp, color = td)
                            LaunchedEffect(world, lang) { Tr.newsAuto(world) }
                            NewsTrBar(world)
                            ByDay(world, seenAt, look) { n -> WwRow(n, seenAt, look) }
                        } else None(t("아직 수집된 뉴스가 없습니다.") + "\n" + t("잠시 후 다시 확인해 주세요."), look)
                }
                else -> {
                    val can = adm != null && News.canSeries()
                    // 연재자면 올리는 단추(플로팅), 아니면 신청하는 길
                    if (!can) ApplyBox(asked, look) { apply = true }
                    val rows = series ?: emptyList()
                    // 옛 seriesHtml — 연재 목록도 보는 사람 말로 (trListAuto('series') · trRow · seriesShowName)
                    if (rows.isNotEmpty()) LaunchedEffect(rows, lang) { Tr.listAuto("series", rows) { x -> (x.s("title") ?: "") + " " + (x.s("sname") ?: "") } }
                    if (rows.isEmpty()) None(t("아직 올라온 연재가 없습니다."), look, left = true)
                    else News.seriesGroups(rows).forEach { g ->
                        Column(Modifier.padding(top = 18.dp, bottom = 6.dp)) {
                            Row(Modifier.padding(horizontal = 22.dp).padding(bottom = 6.dp), verticalAlignment = Alignment.Bottom) {
                                val gName = g.items.firstOrNull()?.let { Tr.row("series", it.s("id") ?: "", "sname", g.name) } ?: g.name
                                Text(gName.ifEmpty { t("연재에 포함되지 않은 글") }, Modifier.weight(1f), fontSize = 13.5.sp, fontWeight = FontWeight.ExtraBold, color = OldColor.of(0xD6E2EC, look))
                                Text(tsub("{n}편@@개수", mapOf("n" to g.items.size)), fontSize = 11.sp, color = td)
                                SubBtn(g.name)
                            }
                            g.items.forEach { x ->
                                Column(Modifier.fillMaxWidth().clickable { open = x }.padding(horizontal = 18.dp, vertical = 15.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                        x.s("no")?.takeIf { it.isNotEmpty() && it != "0" }?.let { Chip(tsub("{n}편", mapOf("n" to noStr(it))), look) }
                                        Text(Tr.row("series", x.s("id") ?: "", "title", x.s("title")), fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = th)
                                    }
                                    val meta = listOf(x.s("author") ?: "", x.s("source") ?: "", (x.s("date") ?: "").take(10)).filter { it.isNotEmpty() }.joinToString(" · ")
                                    if (meta.isNotEmpty()) Text(meta, Modifier.padding(top = 4.dp), fontSize = 12.5.sp, color = OldColor.of(0x8098AD, look))
                                }
                                HorizontalDivider(Modifier.padding(horizontal = 16.dp), color = bd2)
                            }
                        }
                    }
                }
            }
        }
    }
    }
    open?.let { x ->
        SeriesView(x, series ?: emptyList(), look, onOpen = { open = it },
            onEdit = if (News.canEditSeries(x) && !lockedNow) ({ scope.launch { if (seriesGate(x)) write = SW(x) } }) else null,
            onDel = if (News.canDelSeries(x) && !lockedNow) ({ scope.launch { if (seriesDelUI(x)) open = null } }) else null) { open = null }
    }
    write?.let { w ->
        SeriesWrite(w.x, series ?: emptyList(), onClose = { write = null }) { body -> write = null; open = body }
    }
    if (apply) SeriesApply(look, onClose = { apply = false }) { asked = News.seriesAsked() }
    if (cats) NotiCatsScreen { cats = false }
}

private fun noStr(v: String) = v.toDoubleOrNull()?.let { if (it == Math.floor(it)) it.toLong().toString() else v } ?: v

@Composable
private fun None(s: String, look: Look, left: Boolean = false) =
    Text(s, Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(top = 26.dp), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, look),
        textAlign = if (left) androidx.compose.ui.text.style.TextAlign.Start else androidx.compose.ui.text.style.TextAlign.Center)

// 날짜별로 묶어 보여 준다 (옛 앱 newsByDay) — 오늘 · 어제는 UTC 날짜로 (옛 앱 toISOString)
@Composable
private fun ByDay(rows: List<JsonObject>, seenAt: String, look: Look, draw: @Composable (JsonObject) -> Unit) {
    val days = LinkedHashMap<String, MutableList<JsonObject>>()
    rows.forEach { n -> days.getOrPut((n.s("date") ?: "").take(10).ifEmpty { t("날짜 모름") }) { ArrayList() }.add(n) }
    val today = LocalDate.now(ZoneOffset.UTC).toString(); val yest = LocalDate.now(ZoneOffset.UTC).minusDays(1).toString()
    days.keys.sortedDescending().forEach { d ->
        val list = days[d]!!
        val n = list.count { News.isNew(it, seenAt) }
        Row(Modifier.padding(start = 18.dp, end = 18.dp, top = 16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(if (d == today) t("오늘") else if (d == yest) t("어제") else d, fontSize = 11.5.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 1.1.sp, color = OldColor.of(0xA8BCCC, look))
            if (n > 0) Chip(tsub("신규 {n}", mapOf("n" to n)), look)
        }
        list.forEach { draw(it) }
    }
}

// 옛 newsTrBar — 「자동 번역된 글입니다 · 원문 보기」 / 「번역 보기」 / 「번역하는 중…」
@Composable
private fun NewsTrBar(rows: List<JsonObject>) {
    Tr.ver.collectAsState().value
    val sem = LocalSem.current
    when (Tr.newsBar(rows)) {
        "on" -> Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(t("자동 번역된 글입니다"), fontSize = 13.sp, color = sem.muted, modifier = Modifier.weight(1f))
            PlainButton({ Tr.newsOff() }, contentPadding = PaddingValues(horizontal = 10.dp)) { Text(t("원문 보기"), fontSize = 13.sp) }
        }
        "busy" -> Text(t("번역하는 중…"), fontSize = 13.sp, color = sem.muted, modifier = Modifier.padding(horizontal = 18.dp, vertical = 4.dp))
        "back" -> Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 4.dp), horizontalArrangement = Arrangement.End) {
            PlainButton({ Tr.newsBack(rows) }, contentPadding = PaddingValues(horizontal = 10.dp)) { Text(t("번역 보기"), fontSize = 13.sp, color = MaterialTheme.colorScheme.primary) }
        }
        else -> {}
    }
}
// 관 자료 한 줄 (옛 앱 krRow)
@Composable
private fun KrRow(n: JsonObject, seenAt: String, look: Look) {
    val c = LocalContext.current
    Column(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 15.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (News.isNew(n, seenAt)) Chip(t("신규"), look)
            Text(Tr.newsShow(News.title(n)), fontSize = 14.sp, lineHeight = 20.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0xF1F7FC, look))
        }
        Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Text((n.s("source") ?: "") + (n.s("press")?.takeIf { it.isNotEmpty() }?.let { " · $it" } ?: ""), Modifier.weight(1f), fontSize = 11.sp, color = OldColor.of(0x6B8298, look))
            LinkBtn(t("원문"), look) { openLink(c, n.s("link")) }
        }
    }
    HorizontalDivider(Modifier.padding(horizontal = 16.dp), color = OldColor.of(0x132433, look))
}
// 기사 한 줄 (옛 앱 wwRow)
@Composable
private fun WwRow(n: JsonObject, seenAt: String, look: Look) {
    val c = LocalContext.current
    Column(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 15.dp)) {
        Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                if (News.isNew(n, seenAt)) Chip(t("신규"), look)
                Text(Tr.newsShow(News.title(n)), fontSize = 15.sp, lineHeight = 22.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0xF1F7FC, look))
            }
            n.s("cat")?.takeIf { it.isNotEmpty() }?.let { Chip(News.catName(it), look) }
        }
        News.sum(n).takeIf { it.isNotEmpty() }?.let { Text(Tr.newsShow(it), Modifier.padding(top = 7.dp, bottom = 10.dp), fontSize = 12.5.sp, lineHeight = 20.sp, color = OldColor.of(0x9BA1A9, look)) }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(n.s("source") ?: "", Modifier.weight(1f), fontSize = 11.sp, color = OldColor.of(0x6B8298, look))
            LinkBtn(t("원문 보기"), look) { openLink(c, n.s("link")) }
        }
    }
    HorizontalDivider(Modifier.padding(horizontal = 16.dp), color = OldColor.of(0x132433, look))
}

// 연재자 신청 (옛 앱 seriesApplyHtml)
@Composable
private fun ApplyBox(asked: String, look: Look, onApply: () -> Unit) {
    val tx = OldColor.of(0x7C93A8, look)
    Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(top = 22.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (asked.isNotEmpty()) {
            Text(t("연재자 신청을 보냈습니다.") + " (" + asked.take(10) + ")", fontSize = 12.5.sp, fontWeight = FontWeight.Bold, color = tx)
            Text(t("운영자가 확인 후 권한을 켜 드리면 여기에 글쓰기 버튼이 표시됩니다."), fontSize = 12.5.sp, lineHeight = 21.sp, color = tx)
            PlainButton(onApply) { Text(t("다시 보내기")) }
        } else {
            Text(Rich.safe(t("연재는 <b>허락받은 분만</b> 올릴 수 있습니다. 다른 사람의 글을 옮겨 싣는 공간이기 때문입니다.")), fontSize = 12.5.sp, lineHeight = 21.sp, color = tx)
            Text(t("직접 쓰신 항해기나 허락을 받아 전재할 글이 있으면 신청해 주세요."), fontSize = 12.5.sp, lineHeight = 21.sp, color = tx)
            PlainButton(onApply) { Text(t("연재자 신청")) }
        }
    }
}

// 연재자 신청 창 (옛 앱 applySeries — openForm: 글 종류 고르기 · 작성할 글 소개 · 그동안 쓰신 글)
@Composable
private fun SeriesApply(look: Look, onClose: () -> Unit, onSent: () -> Unit) {
    // ★ 창을 먼저 닫고 보낸다 — 창의 범위는 닫히면 같이 끊긴다(보내기가 중간에 멈췄다). 앱 범위로 돌린다
    val scope = remember { kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.SupervisorJob() + kotlinx.coroutines.Dispatchers.Main) }
    val ctx = LocalContext.current
    if (Auth.user() == null) { LaunchedEffect(Unit) { Say.tell(t("연재자 신청은 로그인 후 하실 수 있습니다.")); onClose() }; return }
    var mine by remember { mutableStateOf(true) }
    var about by remember { mutableStateOf("") }
    var link by remember { mutableStateOf("") }
    var err by remember { mutableStateOf(false) }
    Dialog(onClose, DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = panelBg()) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    TextButton(onClose) { Text(t("취소")) }
                    Text(t("연재자 신청"), Modifier.weight(1f), fontWeight = FontWeight.Bold, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                    TextButton({
                        if (about.trim().isEmpty()) { err = true; return@TextButton }
                        scope.launch {
                            // 옮긴 글은 허락이 조건이다 — 신청 단계에서 미리 알려 둔다
                            if (!mine && !Say.ask(t("옮긴 글은 저자·매체·원문 링크가 모두 있어야 등록됩니다.\n") + t("저작권자의 허락도 미리 받으셔야 합니다.\n\n확인하셨으면 신청하시겠습니까?"), t("신청하기"))) return@launch
                            val lines = listOf(if (mine) "직접 쓴 글" else "옮긴 글 (허락 필요)", about.trim(), link.trim().takeIf { it.isNotEmpty() }?.let { "그동안 쓴 글: $it" } ?: "").filter { it.isNotEmpty() }
                            onClose()
                            val text = lines.joinToString("\n")
                            val r = News.supportSend("series", text, "home/news")
                            if (r == null) {
                                News.setSeriesAsked(); onSent()
                                Say.tell(t("보내 주셔서 감사합니다.\n\n확인 후 수정하겠습니다."), kind = "good")
                            } else if (Say.ask(t("보내지 못했습니다.\n\n") + r + t("\n\n메일로 보내시겠습니까?"), t("보내기"))) {
                                // 옛 앱 supportMail — 제목에 [뱃일] 을 붙인다
                                val body = text + "\n\n─────────────\n" + "앱 " + BuildConfig.VERSION_NAME + "\n" + (Auth.user()?.email?.let { "계정 $it" } ?: "로그인 안 함")
                                val u = Uri.parse("mailto:help@baetnil.com?subject=" + Uri.encode("[뱃일] " + t("연재자 신청")) + "&body=" + Uri.encode(body))
                                runCatching { ctx.startActivity(Intent(Intent.ACTION_SENDTO, u).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
                                    .onFailure { Say.tell(t("메일 앱을 열지 못했습니다.") + "\n\n" + tsub("{addr}으로 보내 주세요.", mapOf("addr" to "help@baetnil.com")), kind = "bad") }
                            }
                        }
                    }) { Text(t("보내기")) }
                }
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(t("운영자가 확인한 후 켜 드립니다. 켜지면 뉴스 ▸ 연재에 글쓰기 버튼이 나타납니다."), fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text(t("글 종류"), fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    listOf(Triple(true, "직접 쓴 글", "항해기 · 정비기 · 기고"), Triple(false, "옮긴 글", "원작자 허락을 받아 옮긴 글")).forEach { (v, n, s) ->
                        val on = mine == v
                        Column(Modifier.fillMaxWidth().border(1.dp, if (on) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline, RoundedCornerShape(12.dp))
                            .background(if (on) MaterialTheme.colorScheme.primaryContainer else Color.Transparent, RoundedCornerShape(12.dp)).clickable { mine = v }.padding(14.dp)) {
                            Text(t(n), fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
                            Text(t(s), fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                    OutlinedTextField(about, { about = it; err = false }, Modifier.fillMaxWidth().heightIn(min = 140.dp), label = { Text(t("작성할 글 소개")) },
                        placeholder = { Text(t("무엇을 얼마나 쓰실 생각인지 입력해 주세요")) }, isError = err,
                        supportingText = if (err) ({ Text(t("어떤 글인지 입력해 주세요")) }) else null, textStyle = LocalTextStyle.current.copy(fontSize = 17.sp), minLines = 5, shape = OldFieldShape, colors = oldFieldColors())
                    OutlinedTextField(link, { link = it }, Modifier.fillMaxWidth(), label = { Text(t("그동안 쓰신 글 (선택)")) }, placeholder = { Text("https://…") },
                        singleLine = true, textStyle = LocalTextStyle.current.copy(fontSize = 17.sp), shape = OldFieldShape, colors = oldFieldColors())
                }
            }
        }
    }
}

// 연재 글 보기 (옛 앱 openSeries — 머리줄 · 편 · 저자 · 매체 · 날짜 · 원문 상자 · 본문 덩이 · 이 연재의 다른 글)
private class SW(val x: JsonObject?)

@Composable
private fun SeriesView(x: JsonObject, rows: List<JsonObject>, look: Look, onOpen: (JsonObject) -> Unit,
                       onEdit: (() -> Unit)? = null, onDel: (() -> Unit)? = null, onClose: () -> Unit) {
    val c = LocalContext.current
    val th = OldColor.of(0xF1F7FC, look); val tm = OldColor.of(0x8AA0B4, look); val td = OldColor.of(0x6B8298, look)
    // 옛 openSeries — trView('series') · trPick 제목 · trBar · trBlocks 본문
    Tr.ver.collectAsState().value
    val sid = x.s("id") ?: ""
    val tv = Tr.view("series", sid)
    Dialog(onClose, DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = panelBg()) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(Tr.row("series", sid, "title", x.s("title")), Modifier.weight(1f).padding(start = 8.dp), fontSize = 17.sp, fontWeight = FontWeight.Bold, color = th)
                    // ★ 4.120 — 할 일은 머리줄에 모은다. 긴 글 끝까지 내려가지 않아도 닿는다
                    // 옛 openSeries actSet([수정, 삭제(.warn)]) → actHead — 하나면 .tab 단추, 둘이면 [⋯] → 아래에서 올라오는 칸
                    ActHead(listOfNotNull(onEdit?.let { HeadAct("수정", false, it) }, onDel?.let { HeadAct("삭제", true, it) }))
                    TextButton(onClose) { Text("✕", fontSize = 20.sp) }
                }
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
                    Row(Modifier.padding(horizontal = 14.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        x.s("no")?.takeIf { it.isNotEmpty() && it != "0" }?.let { Chip(tsub("{n}편", mapOf("n" to noStr(it))), look) }
                        Text(listOf(x.s("author") ?: "", x.s("source") ?: "", (x.s("date") ?: "").take(10)).filter { it.isNotEmpty() }.joinToString(" · "), fontSize = 12.5.sp, color = OldColor.of(0x8A97A8, look))
                    }
                    HorizontalDivider(color = OldColor.of(0x12283E, look))      // 옛 .postmeta border-bottom
                    // 옛 앱 notiSubBar — 어느 연재인지와 구독 단추
                    SubBar(News.seriesName(x))
                    Column(Modifier.padding(horizontal = 14.dp)) { TrBar("series", sid, (x.s("title") ?: "") + " " + (x.s("body") ?: "")) }
                    if (!News.seriesMine(x)) AlertCard(false, t("원문"), look) {
                        x.s("origTitle")?.takeIf { it.isNotEmpty() }?.let { Text(it, fontSize = 13.sp, color = OldColor.of(0xD6E2EC, look)) }
                        x.s("link")?.takeIf { it.isNotEmpty() }?.let { l -> Text(l, Modifier.padding(top = 7.dp).clickable { openLink(c, l) }, fontSize = 11.sp, color = OldColor.of(0x9CC6E8, look), textDecoration = TextDecoration.Underline) }
                        Text(t("저작권자의 허락을 받아 게재했습니다. 무단 전재를 금합니다."), Modifier.padding(top = 7.dp), fontSize = 11.sp, color = tm)
                    }
                    Blocks(if (tv != null) Tr.blocks(News.seriesBody(x), tv.s("body")) else News.seriesBody(x))
                    // 이 연재의 다른 글 — 혼자면 붙일 것이 없다
                    val name = News.seriesName(x)
                    val g = News.seriesGroups(rows).firstOrNull { it.name == name }
                    if (g != null && g.items.size >= 2) Column(Modifier.padding(horizontal = 16.dp).padding(top = 26.dp, bottom = 30.dp)) {
                        HorizontalDivider(color = OldColor.of(0x1F2C38, look))
                        Text(name.ifEmpty { t("연재에 포함되지 않은 글") }, Modifier.padding(top = 14.dp, bottom = 8.dp), fontSize = 12.sp, fontWeight = FontWeight.Bold, color = td)
                        g.items.forEach { z ->
                            val now = z.s("id") == x.s("id")
                            Row(Modifier.fillMaxWidth().then(if (now) Modifier else Modifier.clickable { onOpen(z) }).padding(vertical = 10.dp, horizontal = 2.dp),
                                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                                z.s("no")?.takeIf { it.isNotEmpty() && it != "0" }?.let { Chip(tsub("{n}편", mapOf("n" to noStr(it))), look) }
                                Text(z.s("title") ?: "", fontSize = 13.5.sp, fontWeight = if (now) FontWeight.ExtraBold else null, color = if (now) OldColor.of(0xD6E2EC, look) else OldColor.of(0xC4C8CD, look))
                            }
                        }
                    }
                    Spacer(Modifier.height(40.dp))
                }
            }
        }
    }
}

// 옛 앱 .wxbox — 특보가 떠 있을 때만 붉게
@Composable
fun AlertCard(warn: Boolean, title: String, look: Look, body: @Composable ColumnScope.() -> Unit) {
    val bg = OldColor.of(if (warn) 0x2A181B else 0x13202B, look)
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp).background(bg, RoundedCornerShape(16.dp))
        .then(if (warn) Modifier.border(1.dp, OldColor.of(0x53363A, look), RoundedCornerShape(16.dp)) else Modifier).padding(horizontal = 15.dp, vertical = 13.dp)) {
        Text(title, Modifier.padding(bottom = 4.dp), fontSize = 13.sp, fontWeight = FontWeight.Medium, color = OldColor.of(if (warn) 0xF0958C else 0xF1F7FC, look))
        body()
    }
}

/** 해상 특보 상자 — 옛 앱 wxAlertBox: 일본 예보구면 気象庁 · 러시아 극동·먼 바다면 METAREA XI · 그 밖은 기상청 */
@Composable
fun WxAlertBox(la: Double?, lo: Double?, boat: JsonObject?) {
    val c = LocalContext.current
    val look = lookOf(Store.theme.collectAsState().value)
    val kr by News.kr.collectAsState(); val sea by News.seaJP.collectAsState(); val jw by News.jw.collectAsState(); val mw by News.mw.collectAsState()
    LaunchedEffect(la, lo, boat) {
        News.loadKr()
        if (News.farSea(la, lo)) News.loadMW()
        News.loadSeaJP()
        if (News.seaMine(boat) != null || (la != null && lo != null && News.seaAt(la, lo) != null)) News.loadJW(true)
        News.markWxSeen(boat)
    }
    val tx = OldColor.of(0xD6E2EC, look); val tm = OldColor.of(0x8AA0B4, look); val ac = OldColor.of(0x9CC6E8, look)
    @Composable fun body(s: String) = Text(s, fontSize = 13.sp, lineHeight = 21.sp, color = tx)
    @Composable fun foot(s: String, link: String? = null, url: String? = null, mono: Boolean = false) = Row(Modifier.padding(top = 7.dp)) {
        Text(s + (if (link != null && s.isNotEmpty()) " · " else ""), fontSize = 11.sp, color = tm, fontFamily = if (mono) FontFamily.Monospace else null)
        if (link != null) Text(link, Modifier.clickable { openLink(c, url) }, fontSize = 11.sp, color = ac, textDecoration = TextDecoration.Underline)
    }
    fun hm(iso: String?): String = runCatching {
        val d = OffsetDateTime.parse(iso).atZoneSameInstant(ZoneId.systemDefault())
        "%02d-%02d %02d:%02d".format(d.monthValue, d.dayOfMonth, d.hour, d.minute)
    }.getOrDefault("")

    // ① 일본 해상경보 (jwAlertBox)
    sea.let { _ ->
        val here = News.seaHere(la, lo, boat)
        if (here != null) {
            val area = here.area; val w = jw
            val haeyeok = News.jwSeaName(area.s("n"))
            val jlink = t("일본 기상청에서 실시간 확인"); val jurl = "https://www.jma.go.jp/bosai/seawarning/"
            val src = t("출처: 일본 기상청(気象庁) 해상경보 · 해역 경계는 기상청 예보구 자료")
            if (w == null || !w.b("ok")) {
                AlertCard(false, t("일본 해상경보") + " · " + haeyeok, look) { body(t("일본 기상청 해상경보를 가져오지 못했습니다. 아래에서 직접 확인해 주세요")); foot("", jlink, jurl); foot(src) }
                return
            }
            val mine = News.jwMineZones(w, area)
            val rest = ((w["zones"] as? JsonArray)?.size ?: 0) - mine.size
            val whenS = hm(w.s("read"))
            if (mine.isNotEmpty()) AlertCard(true, t("일본 해상경보 발효 중"), look) {
                mine.forEach { z ->
                    val k = News.JMA_KIND[z.s("kind")]; val name = News.jwSeaName(z.s("reg"))
                    val orig = listOf(if (name == z.s("reg")) "" else (z.s("reg") ?: ""), z.s("kind") ?: "", k?.let { it.en + " [" + it.sym + "]" } ?: "").filter { it.isNotEmpty() }.joinToString(" · ")
                    val under = listOf(k?.how?.takeIf { it.isNotEmpty() }?.let { t(it) } ?: "", orig).filter { it.isNotEmpty() }.joinToString(" · ")
                    Row(Modifier.padding(top = 6.dp)) { Text(name, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = tx); Text(" — " + (k?.let { t(it.ko) } ?: (z.s("kind") ?: "")), fontSize = 15.sp, color = tx) }
                    Text(under, Modifier.padding(bottom = 2.dp), fontSize = 12.sp, lineHeight = 18.sp, color = tm)
                }
                foot(tsub(if (here.byWx) "날씨 지점 {r}" else "내 배 위치 {r}", mapOf("r" to haeyeok)) + " · " + t("읽음") + " " + whenS, jlink, jurl); foot(src)
            } else AlertCard(false, t("일본 해상경보") + " · " + haeyeok, look) {
                body(t("이 해역에 발효 중인 일본 해상경보 없음") + (if (rest > 0) " · " + tsub("다른 해역 {n}구역 발효 중", mapOf("n" to rest)) else ""))
                foot(t("읽음") + " " + whenS, jlink, jurl); foot(src)
            }
            return
        }
    }
    // ② 러시아 극동 · 먼 바다 — METAREA XI (mwAlertBox)
    if (News.farSea(la, lo)) {
        val W = mw
        val noaa = W?.s("via") == "noaa"
        val (fl, fu) = if (noaa) (t("원문 보기") + " (NOAA)") to "https://tgftp.nws.noaa.gov/data/raw/ww/wwjp27.rjtd..txt"
            else t("원문 보기 (WMO)") to "https://wwmiws.wmo.int/index.php/metareas/bulletinset/11/html"
        val src = t(if (noaa) "출처 — 일본 기상청 먼바다 경보 (WWJP27 · 미국 NOAA 사본)" else "출처 — WMO METAREA XI 먼바다 경보 (일본 기상청 발표 WWJP90)")
        if (W == null || !W.b("ok")) { AlertCard(false, t("먼바다 해상경보"), look) { body(t("먼바다 해상경보를 불러오지 못했습니다. 아래에서 직접 확인해 주세요")); foot("", fl, fu); foot(src) }; return }
        val mine = News.mwFor(la!!, lo!!)
        val whenS = hm(W.s("read")) + (if (W.b("stale")) " · " + t("저장해 둔 자료") else "")
        if (mine.isNotEmpty()) AlertCard(true, t("먼바다 해상경보 발효 중"), look) {
            mine.forEach { w ->
                val kt = (w["kt"] as? JsonArray)?.map { (it as? JsonPrimitive)?.content ?: "" }
                body(News.mwKindName(w) + (if (kt != null && kt.size >= 2) " · " + tsub("바람 {a}~{b}kt", mapOf("a" to kt[0], "b" to kt[1])) else ""))
                foot((w.s("text") ?: "").take(240), mono = true)
            }
            foot(t("읽음") + " " + whenS, fl, fu); foot(src)
        } else AlertCard(false, t("먼바다 해상경보"), look) { body(t("이 지점에 발효 중인 먼바다 경보는 없습니다")); foot(t("읽음") + " " + whenS, fl, fu); foot(src) }
        return
    }
    // ③ 기상청 해상 특보
    kr.let { _ ->
        val w = News.myWarnings(boat)
        val kl = t("기상청 실시간 확인"); val ku = "https://www.weather.go.kr/w/special-report/overall.do"
        val whenS = (kr?.s("updated") ?: "").let { if (it.length >= 16) it.substring(5, 16).replace('T', ' ') else "" }
        val landL = w?.land ?: emptyList()
        val reg = w?.region?.takeIf { it.isNotEmpty() }?.let { " · " + tsub("{r} 해역", mapOf("r" to t(it))) } ?: ""
        if (w != null && (w.active.isNotEmpty() || landL.isNotEmpty())) AlertCard(true, t("해상 특보 발효 중") + reg, look) {
            // 해상과 육상을 줄을 나눠 보여 준다 — 해상은 「나갈 수 있나」, 육상은 「매어 둔 배가 괜찮나」
            if (w.active.isNotEmpty()) w.active.forEach { body(it) } else foot(t("해상 특보는 없습니다"))
            if (landL.isNotEmpty()) { Text(t("육상 특보"), Modifier.padding(top = 6.dp), fontSize = 11.sp, color = tm); landL.forEach { body(it) } }
            if (w.note.isNotEmpty()) foot(w.note)
            foot(tsub("수집 {when}", mapOf("when" to whenS)), kl, ku)
        } else AlertCard(false, t("해상 특보") + reg, look) {
            body(if (w != null) w.summary.ifEmpty { t("수집된 특보 없음") } else t("특보 수집 대기 중"))
            if (w != null && w.note.isNotEmpty()) foot(w.note)
            Row(Modifier.padding(top = 7.dp)) {
                Text(kl, Modifier.clickable { openLink(c, ku) }, fontSize = 11.sp, color = ac, textDecoration = TextDecoration.Underline)
                Text(" · " + t("출항 판단은 실시간 페이지 기준"), fontSize = 11.sp, color = tm)
            }
        }
    }
}

// 옛 writeSeries 의 문 — 보기 전용(guardEdit) → 연재 권한 → 남이 올린 연재는 못 고친다
private suspend fun seriesGate(x: JsonObject?): Boolean {
    if (!needEdit("연재 글을 올리거나 수정합니다.")) return false
    if (!News.canSeries()) { Say.tell(t("연재 글을 올릴 권한이 없습니다")); return false }
    if (x != null && !News.canEditSeries(x)) { Say.tell(t("다른 사람이 올린 연재는 수정할 수 없습니다.\n\n작성자만 수정할 수 있습니다.")); return false }
    return true
}
