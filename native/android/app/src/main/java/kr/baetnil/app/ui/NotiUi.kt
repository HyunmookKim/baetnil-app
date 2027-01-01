@file:OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package kr.baetnil.app.ui

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.compose.foundation.clickable
import androidx.compose.foundation.border
import androidx.compose.foundation.background
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

/*
 * 알림 — 옛 앱 openNoti · notiToggleAll · notiToggle · notiTime · notiPick · notiAsk · notiWakeAll ·
 *   notiSubToggle · notiCatToggle · notiSubBtn · notiSubBar · newsCats · openNotiCats · openNotiSubs · notiSoonHtml ·
 *   maintNotiRow · maintNotiToggle · maintSnooze 그대로. 아이폰 NotiView.swift 와 같다.
 */

private val notiScope = MainScope()

// 알림 허락 — 사람이 켜겠다고 한 그 순간에만 청한다 (옛 앱 notiAsk)
suspend fun notiAsk(): String {
    if (Build.VERSION.SDK_INT < 33) return "granted"
    if (ContextCompat.checkSelfPermission(I18n.app(), Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return "granted"
    val g = runCatching { Say.perms(arrayOf(Manifest.permission.POST_NOTIFICATIONS)) }.getOrNull() ?: return "unknown"
    return when (g[Manifest.permission.POST_NOTIFICATIONS]) {
        true -> "granted"
        false -> "denied"
        null -> "unknown"
    }
}

private fun deniedTell() = Say.tell(t("휴대폰에서 이 앱의 알림이 차단되어 있습니다.\n\n휴대폰 설정 → 앱 → 뱃일 → 알림에서 켜 주세요."), big = true)

// ★ 전체 알림이 꺼져 있으면 구독해 봐야 아무것도 안 온다. 처음 구독할 때 같이 켜 주되, 말없이 켜지는 않는다.
private suspend fun notiWakeAll(): Boolean {
    if (Noti.get().on) return true
    if (notiAsk() == "denied") {
        deniedTell()
        return false
    }
    Noti.set(Noti.get().copy(on = true))
    Say.tell(t("알림을 함께 켰습니다.\n\n메뉴 › 설정 › 알림 에서 언제든 끄실 수 있습니다."), kind = "good")
    return true
}

fun notiSubToggle(name: String) {
    val n = name.trim()
    if (n.isEmpty()) return
    notiScope.launch {
        val list = Noti.get().series.toMutableList()
        if (n in list) list.remove(n)
        else {
            if (!notiWakeAll()) return@launch
            list.add(n)
        }
        Noti.set(Noti.get().copy(series = list))
    }
}

fun notiCatToggle(kind: String, cat: String) {
    val c = cat.trim()
    if (c.isEmpty()) return
    notiScope.launch {
        val list = Noti.cats(Noti.get(), kind).toMutableList()
        if (c in list) list.remove(c)
        else {
            if (!notiWakeAll()) return@launch
            list.add(c)
        }
        Noti.set(Noti.withCats(Noti.get(), kind, list))
    }
}

// 연재 구독 단추 — 세 자리가 같은 것을 쓴다 (옛 앱 notiSubBtn)
@Composable
fun SubBtn(name: String) {
    val n = name.trim()
    if (n.isEmpty()) return
    val cfg by Noti.cfg.collectAsState()
    val on = n in cfg.series
    if (on) OkButton({ notiSubToggle(n) }, contentPadding = PaddingValues(horizontal = 12.dp)) { Text(t("구독 중")) }
    else PlainButton({ notiSubToggle(n) }, contentPadding = PaddingValues(horizontal = 12.dp)) { Text(t("구독")) }
}

// 연재 글 위쪽 — 어느 연재인지와 구독 단추 (옛 앱 notiSubBar)
@Composable
fun SubBar(name: String) {
    val n = name.trim()
    if (n.isEmpty()) return
    Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(n, Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x8098AD, lookOf(Store.theme.collectAsState().value)))   // 옛 .subbar .mrm
        SubBtn(n)
    }
}

// 뉴스 위 「관심 분야 선택」 단추 (옛 앱 catBar)
@Composable
fun CatBar(onOpen: () -> Unit) {
    val cfg by Noti.cfg.collectAsState()
    val n = cfg.krCats.size + cfg.wwCats.size
    Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 6.dp), horizontalArrangement = Arrangement.End) {
        PlainButton(onOpen) {
            Text(t("관심 분야 선택"))
            if (n > 0) OChip(n.toString())
        }
    }
}

// 목록에 실제로 있는 분야만 (옛 앱 newsCats) — 이미 골라 둔 것은 오늘 목록에 없어도 남긴다
fun newsCats(kind: String): List<String> {
    val lang = I18n.lang()
    val gov = (News.kr.value?.get("gov") as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()
    val items = (News.news.value?.get("items") as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()
    val home = if (lang == "ko") gov else items.filter { (it.s("lang") ?: "en") == lang }
    val world = if (lang == "ko") items else items.filter { (it.s("lang") ?: "en") != lang }
    val out = ArrayList<String>()
    (if (kind == "ww") world else home).forEach { n ->
        val c = (n.s("cat") ?: "").trim()
        if (c.isNotEmpty() && c !in out) out.add(c)
    }
    Noti.cats(Noti.get(), kind).forEach { c -> if (c !in out) out.add(c) }
    val col = java.text.Collator.getInstance(java.util.Locale.KOREAN)
    return out.sortedWith { a, b -> col.compare(a, b) }
}

@Composable
private fun SoonText() = Box(Modifier.padding(horizontal = 20.dp)) {   // 옛 notiSoonHtml — .mrnone 왼쪽
    NoneText(t("알림 발송 기능은 아직 준비 중입니다. 여기서 선택하신 설정은 저장해 두었다가 준비가 끝나면 적용합니다."), left = true)
}

// 관심 분야 고르기 (옛 앱 openNotiCats)
@Composable
fun NotiCatsScreen(onClose: () -> Unit) {
    val cfg by Noti.cfg.collectAsState()
    var ready by remember { mutableStateOf(News.kr.value != null && News.news.value != null) }
    LaunchedEffect(Unit) {
        if (News.kr.value == null) runCatching { News.loadKr() }
        if (News.news.value == null) runCatching { News.loadNews() }
        ready = true
    }
    FullPane(t("관심 분야"), onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            if (!ready) {
                NoneText(t("불러오는 중…"))
                return@Column
            }
            Box(Modifier.padding(horizontal = 20.dp)) { NoneText(t("선택한 분야의 소식만 매일 아침 한 번에 알려 드립니다."), left = true) }   // 옛 .mrnone 왼쪽
            var any = false
            listOf("kr" to News.homeName(), "ww" to t("세계 소식")).forEach { (kind, title) ->
                val cats = newsCats(kind)
                if (cats.isEmpty()) return@forEach
                any = true
                NotiLbl(title)
                // 옛 .catwrap{flex-wrap; gap 8px; padding 4px 20px 16px} · .catbtn
                FlowRow(Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    cats.forEach { c -> OptB(News.catName(c), c in Noti.cats(cfg, kind), cat = true) { notiCatToggle(kind, c) } }
                }
            }
            if (!any) NoneText(t("아직 수집된 소식이 없어 선택할 분야가 없습니다."))
            SoonText()
        }
    }
}

// 구독한 연재 (옛 앱 openNotiSubs) — 없어진 연재라도 구독해 두었으면 보여 준다
@Composable
fun NotiSubsScreen(onClose: () -> Unit) {
    val cfg by Noti.cfg.collectAsState()
    val series by News.series.collectAsState()
    var ready by remember { mutableStateOf(series != null) }
    LaunchedEffect(Unit) {
        runCatching { News.loadSeries() }
        ready = true
    }
    FullPane(t("구독한 연재"), onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            if (!ready) {
                NoneText(t("불러오는 중…"))
                return@Column
            }
            val names = ArrayList<String>()
            (series ?: emptyList()).forEach { x ->
                val n = News.seriesName(x)
                if (n.isNotEmpty() && n !in names) names.add(n)
            }
            cfg.series.forEach { n -> if (n !in names) names.add(n) }
            if (names.isEmpty()) NoneText(t("아직 올라온 연재가 없습니다."))
            names.forEach { n ->
                Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(n, Modifier.weight(1f), fontSize = 16.sp)
                    SubBtn(n)
                }
                HorizontalDivider()
            }
            SoonText()
        }
    }
}

@Composable
// 옛 .notilbl{12px; #7b8794; 600; padding:14px 12px 2px}
private fun NotiLbl(s: String) = Text(s, Modifier.padding(start = 20.dp, end = 20.dp, top = 18.dp, bottom = 6.dp),
    fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0x7B8794, lookOf(Store.theme.value)))

// 켜고 끄는 줄 (옛 앱 openNoti row)
// 옛 #mrPanel.full .mrrow.notirow — 유리 칸(rgba(9,24,39,.5) · 모서리 14 · 13px 15px) · b.mrv{450; var(--th)} · .mrm{12px; #7b8794}
@Composable
private fun NotiCell(onClick: () -> Unit, content: @Composable RowScope.() -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(14.dp)
    Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 4.5.dp).clip(sh).background(OldColor.of(0x091827, 0.5, look), sh).clickable(onClick = onClick)
        .heightIn(min = 56.dp).padding(horizontal = 15.dp, vertical = 13.dp), verticalAlignment = Alignment.CenterVertically, content = content)
}
@Composable
private fun NotiText(title: String, sub: String, mod: Modifier) {
    val look = lookOf(Store.theme.collectAsState().value)
    Column(mod) {
        Text(title, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, look))
        if (sub.isNotEmpty()) Text(sub, fontSize = 12.sp, color = OldColor.of(0x7B8794, look))
    }
}
@Composable
private fun NotiRow(title: String, sub: String, on: Boolean, onFlip: () -> Unit) {
    NotiCell(onFlip) {
        NotiText(title, sub, Modifier.weight(1f))
        NotiSw(on) { onFlip() }
    }
}

// 옛 .notisw — 52×31 · 모서리 999 · 바탕 #2A3F55 (켜면 #5FB894) · 흰 동그라미 25 (왼쪽 3 → 24) · .16초
@Composable
internal fun NotiSw(on: Boolean, tap: () -> Unit) {
    val lk = lookOf(Store.theme.collectAsState().value)
    val x by androidx.compose.animation.core.animateDpAsState(if (on) 24.dp else 3.dp, androidx.compose.animation.core.tween(160), label = "notisw")
    Box(Modifier.size(width = 52.dp, height = 31.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(50))
        .background(OldColor.of(if (on) 0x5FB894 else 0x2A3F55, lk)).clickable { tap() }) {
        Box(Modifier.offset(x = x, y = 3.dp).size(25.dp).clip(androidx.compose.foundation.shape.CircleShape).background(androidx.compose.ui.graphics.Color.White))
    }
}

// 골라 둔 것이 몇 개인가를 보여 주고 고르러 가는 줄 (옛 앱 openNoti go)
@Composable
private fun NotiGo(title: String, sub: String, n: Int, onOpen: () -> Unit) {
    NotiCell(onOpen) {
        NotiText(title, sub, Modifier.weight(1f))
        if (n > 0) OChip(I18n.tsub("{n}개", mapOf("n" to n)))
        Text("›", Modifier.padding(start = 8.dp), fontSize = 18.sp, color = OldColor.of(0x7B8794, lookOf(Store.theme.value)))
    }
}

// 눌러서 고르는 줄 (옛 앱 maintWhenRows pick) — 숫자를 손으로 찍게 하지 않는다
// 옛 maintWhenRows — .mrrow.optrow{gap 6px; 넘치면 다음 줄; padding-bottom 10px} · .lbl{12px; #7b8794; 74px}
//   .optb{높이 38 · 모서리 19 · 13px · #1B2733 · 선 #2A3B4C · #C6D3DF} · .optb.on{#173A2C · 선 #2E6B4F · #8FD9B4 · 700}
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun NotiPick(lbl: String, opts: List<Int>, cur: Int, name: (Int) -> String, onPick: (Int) -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 2.dp, bottom = 10.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(lbl, Modifier.width(74.dp).padding(top = 10.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, look))
        FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            opts.forEach { v -> OptB(name(v), cur == v) { onPick(v) } }
        }
    }
}

@Composable
fun OptB(label: String, on: Boolean, cat: Boolean = false, onClick: () -> Unit) {
    // cat — 옛 .catbtn{9px 15px; #14304a · 선 #2a5a8a · #9ed0f5} (고른 것은 .optb.on 과 같다)
    val look = lookOf(Store.theme.collectAsState().value)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(19.dp)
    Box(Modifier.heightIn(min = 38.dp).clip(sh).background(OldColor.of(if (on) 0x173A2C else if (cat) 0x14304A else 0x1B2733, look))
        .border(1.dp, OldColor.of(if (on) 0x2E6B4F else if (cat) 0x2A5A8A else 0x2A3B4C, look), sh).clickable(onClick = onClick)
        .padding(horizontal = if (cat) 15.dp else 13.dp, vertical = if (cat) 9.dp else 8.dp),
        contentAlignment = Alignment.Center) {
        Text(label, fontSize = 13.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Normal, color = OldColor.of(if (on) 0x8FD9B4 else if (cat) 0x9ED0F5 else 0xC6D3DF, look))
    }
}

// 시각 칸 (옛 앱 hmField) — 숫자 자판으로 치고, 친 것을 말로 되비친다
@Composable
fun HmField(value: String, modifier: Modifier = Modifier, onSet: (String) -> Unit) {
    var txt by remember(value) { mutableStateOf(Hm.norm(value)) }
    fun commit() {
        val v = Hm.parse(txt)
        if (v == null) {
            Say.tell(t("시각은 0000~2359 사이로 입력해 주세요."))
            txt = Hm.norm(value)
            return
        }
        txt = v
        if (v.isNotEmpty() && v != Hm.norm(value)) onSet(v)
    }
    Column(modifier) {
        OutlinedTextField(txt, { txt = Hm.type(it) }, Modifier.width(110.dp).onFocusChanged { if (!it.isFocused && txt != Hm.norm(value)) commit() },
            singleLine = true, placeholder = { Text("--:--") }, textStyle = LocalTextStyle.current.copy(fontSize = 16.sp),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number, imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { commit() }), shape = OldFieldShape, colors = oldFieldColors())
        val say = Hm.say(txt)
        if (say.isNotEmpty()) Text(say, Modifier.width(110.dp).padding(top = 3.dp), fontSize = 11.sp, lineHeight = 13.2.sp, color = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value)), textAlign = TextAlign.Center, maxLines = 1, softWrap = false)   // 옛 .hmsay
    }
}

// 몇 개 걸어 뒀는지, 못 걸었으면 왜 못 걸었는지 (옛 앱 maintAlarmHtml · maintAlarmNow)
@Composable
private fun AlarmLine() {
    val al by kr.baetnil.app.Alarm.last.collectAsState()
    val msg = if (al.why.isNotEmpty()) t("알람을 설정하지 못했습니다") + " — " + al.why
        else if (al.n > 0) I18n.tsub("설정된 알람 {n}개", mapOf("n" to al.n))
        else t("설정할 기한이 없습니다. 정비 항목에 마지막 정비일을 입력하면 알람이 설정됩니다.")
    Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(msg, Modifier.weight(1f).padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrm · color:#7b8794
        PlainButton({ notiScope.launch { kr.baetnil.app.Alarm.sync(I18n.app()) } }) { Text(t("다시 설정")) }
    }
}

// 이 폰이 서버 알림을 받을 수 있는 상태인가 (옛 앱 fcmLineHtml · fcmNow)
@Composable
private fun FcmLine() {
    val st by kr.baetnil.app.Push.st.collectAsState()
    val (ok, msg) = kr.baetnil.app.Push.line(st)
    Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(msg, Modifier.weight(1f).padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(if (ok) 0x5FB894 else 0x7B8794, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrm · fcmline
        PlainButton({
            notiScope.launch {
                if (Noti.get().on && notiAsk() == "denied") deniedTell()
                kr.baetnil.app.Push.register()
            }
        }) { Text(t("다시 등록")) }
    }
}

// 알림 화면 (옛 앱 openNoti)
@Composable
fun NotiScreen(onClose: () -> Unit) {
    val d by Noti.cfg.collectAsState()
    var page by remember { mutableStateOf("") }
    if (page == "subs") {
        NotiSubsScreen { page = "" }
        return
    }
    if (page == "cats") {
        NotiCatsScreen { page = "" }
        return
    }
    fun flip(f: (Noti.Cfg) -> Noti.Cfg) {
        Noti.set(f(Noti.get()))
    }
    FullPane(t("알림"), onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 40.dp)) {
            NotiRow(t("알림 받기"), t("이 설정을 끄면 아래 알림이 모두 꺼집니다"), d.on) {
                if (d.on) flip { it.copy(on = false) }
                else notiScope.launch {
                    if (notiAsk() == "denied") deniedTell()
                    else flip { it.copy(on = true) }
                }
            }
            Column(Modifier.alpha(if (d.on) 1f else 0.42f)) {   // 옛 .notioff{opacity:.42}
                NotiLbl(t("나에게 오는 알림"))
                NotiRow(t("내 글에 댓글"), t("게시판 · 정박지"), d.myComment) { flip { it.copy(myComment = !it.myComment) } }
                FcmLine()
                NotiLbl(t("내 배"))
                NotiRow(t("정비 · 점검 기한"), Noti.whenText(d), d.maint) { flip { it.copy(maint = !it.maint) } }
                if (d.maint) {
                    NotiPick(t("사전 알림"), Noti.BEFORE_OPT, d.maintBefore, { Noti.beforeName(it) }) { v -> flip { it.copy(maintBefore = v) } }
                    NotiPick(t("기한 경과 후 다시 알림"), Noti.AGAIN_OPT, d.maintAgain, { Noti.againName(it) }) { v -> flip { it.copy(maintAgain = v) } }
                    // 옛 .mrrow.optrow — .lbl(12px #7b8794 · 74px) + 시각 칸
                    val nlk = lookOf(Store.theme.collectAsState().value)
                    Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 2.dp, bottom = 10.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(t("알림 시각"), Modifier.width(74.dp).padding(top = 10.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, nlk))
                        HmField(d.maintAt) { v -> flip { it.copy(maintAt = v.ifEmpty { "09:00" }) } }
                    }
                    // 옛 빈 .lbl 뒤 .mrm(12px #7b8794)
                    if (d.maintAgain > 0) Text(I18n.tsub("기한이 지난 후 최대 {n}번 다시 알립니다", mapOf("n" to Noti.AGAIN_TIMES)),
                        Modifier.padding(start = 100.dp, end = 20.dp, top = 2.dp, bottom = 10.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, nlk))
                    if (d.on) AlarmLine()
                }
                NotiRow(t("우리 배 출항 예정"), t("일정을 등록한 분이 선택한 사람에게만 전송됩니다"), d.boatPlan) { flip { it.copy(boatPlan = !it.boatPlan) } }
                NotiLbl(t("구독 · 관심"))
                NotiGo(t("구독한 연재"), t("연재에서 [구독]을 누르면 새 글이 올라올 때 알려 드립니다"), d.series.size) { page = "subs" }
                NotiGo(t("관심 분야 소식"), t("뉴스에서 [관심 분야 선택]을 누르면 선택할 수 있습니다"), d.krCats.size + d.wwCats.size) { page = "cats" }
                NotiLbl(t("야간"))
                NotiRow(t("야간 알림 끄기"), t("그 사이에 온 알림은 아침에 한 번에 보내 드립니다"), d.quiet) { flip { it.copy(quiet = !it.quiet) } }
                // 옛 .mrrow.notirow — b.mrv 시각 · 칸 ~ 칸
                NotiCell({}) {
                    Text(t("시각"), Modifier.weight(1f), fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))
                    HmField(d.from) { v -> if (v.isNotEmpty()) flip { it.copy(from = v) } }
                    Text("~", Modifier.padding(horizontal = 8.dp), color = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value)))
                    HmField(d.to) { v -> if (v.isNotEmpty()) flip { it.copy(to = v) } }
                }
            }
            // 옛 notiSoonHtml2 · 휴대폰 차단 안내 — .mrnone 왼쪽
            Box(Modifier.padding(horizontal = 20.dp)) { NoneText(t("정비 · 점검 기한 알림은 휴대폰에서 직접 울립니다. 댓글 · 구독한 연재 · 관심 분야 알림은 로그인 후 앱에서만 받을 수 있습니다."), left = true) }
            Box(Modifier.padding(horizontal = 20.dp)) { NoneText(t("휴대폰에서 알림이 차단되어 있으면 여기서 켜도 알림이 오지 않습니다. 휴대폰 설정에서도 허용해 주세요."), left = true) }
        }
    }
}

// 정비 상세 — 이 항목 알림 · 미루기 (옛 앱 maintNotiRow · maintNotiToggle · maintSnooze)
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun MaintNotiRow(o: JsonObject, locked: Boolean, set: (JsonObject) -> Unit) {
    val on = Noti.itemOn(o)
    val sn = Noti.snoozed(o)
    fun put(f: MutableMap<String, JsonElement>.() -> Unit) {
        val m = o.toMutableMap()
        m.f()
        m["seed"] = JsonPrimitive(false)
        set(JsonObject(m))
    }
    // 옛 maintNotiRow — .mrrow.notirow(b.mrv · .mrm #7b8794 · 스위치) · 켜져 있으면 .mrrow(.mrm 미루기 · .minib · .minib.grn)
    val lk = lookOf(Store.theme.collectAsState().value)
    MrRow("") {
        Column(Modifier.weight(1f)) {
            Text(t("이 항목 알림"), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lk))
            Text(if (!on) t("알림 받지 않음") else if (sn) I18n.tsub("{d}까지 미뤄 둠", mapOf("d" to (o.s("snooze") ?: ""))) else t("기한이 다가오면 알려 드립니다"),
                fontSize = 12.sp, color = OldColor.of(0x7B8794, lk))
        }
        // ★ 5.42 — 보기 전용이면 감춘다. 배 기록 it.noti 를 바꾼다
        if (!locked) NotiSw(on) {
            val v = !on
            put {
                this["noti"] = JsonPrimitive(v)
                if (v) this["snooze"] = JsonPrimitive("")
            }
        }
    }
    if (locked || !on) return
    MrRow("") {
        FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(t("미루기"), Modifier.align(Alignment.CenterVertically), fontSize = 12.sp, color = OldColor.of(0x7B8794, lk))
            Noti.SNOOZE.forEach { (days, name) ->
                MiniBtn(t(name)) {   // 옛 .minib
                    put {
                        this["snooze"] = JsonPrimitive(java.time.LocalDate.now().plusDays(days.toLong()).toString())
                        this["noti"] = JsonPrimitive(true)
                    }
                }
            }
            if ((o.s("snooze") ?: "").isNotEmpty()) MiniBtn(t("알림 다시 받기"), grn = true) { put { this["snooze"] = JsonPrimitive("") } }   // 옛 .minib.grn
        }
    }
}

// 옛 input[type=checkbox] — 22×22 · accent-color #5FB894 · 어두운 화면은 color-scheme:dark
@Composable
internal fun OldCheck(on: Boolean, tap: () -> Unit) {
    val th = Store.theme.collectAsState().value
    val lk = lookOf(th)
    val light = th == "light"
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(4.dp)
    Box(Modifier.size(44.dp).clickable { tap() }, contentAlignment = Alignment.Center) {
        Box(Modifier.size(22.dp).clip(sh)
            .background(if (on) OldColor.of(0x5FB894, lk) else if (light) androidx.compose.ui.graphics.Color.White else androidx.compose.ui.graphics.Color(0xFF3B3B3B))
            .then(if (on) Modifier else Modifier.border(1.dp, if (light) androidx.compose.ui.graphics.Color(0xFF767676) else androidx.compose.ui.graphics.Color(0xFF858585), sh)),
            contentAlignment = Alignment.Center) {
            if (on) Text("✓", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = androidx.compose.ui.graphics.Color.White)
        }
    }
}
