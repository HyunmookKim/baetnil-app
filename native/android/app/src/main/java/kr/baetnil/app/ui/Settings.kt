package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import kotlinx.coroutines.launch
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ ☰ 차림표 — 옛 앱 서랍(로그인 · 계류장 · 설정 · 고객센터)과 설정(화면 · 언어 · 국가 · 클라우드 · 휴지통)을 한 화면에.
//   「홈 화면에 추가」 · 「앱 업데이트」 는 웹 앱에만 있던 것이라 진짜 앱에는 없다(스토어가 업데이트한다).
private val THEMES = listOf("sunset" to "노을", "light" to "흰색", "black" to "검정")
private val THEME_SUB = mapOf("sunset" to "새벽 바다 배경", "light" to "흰 바탕에 진한 글씨", "black" to "검은 바탕에 밝은 글씨")
private val SIZES = listOf("normal" to 15, "big" to 19, "bigger" to 23)
private val LANG_NAMES = mapOf("ko" to "한국어", "en" to "English", "ru" to "Русский", "ja" to "日本語")
private val COUNTRIES = listOf("kr" to "대한민국", "jp" to "일본", "ru" to "러시아")

@Composable
fun Settings(onClose: () -> Unit, onSignOut: () -> Unit, onNewBoat: () -> Unit, start: String = "") {
    // ★ 옛 앱 ☰ 서랍 — 계정 · 계류장 · 운영자는 설정 안이 아니라 서랍에서 바로 연다 (start). 연 그 화면에서 뒤로 가면 닫힌다
    var page by remember { mutableStateOf(start) }
    var relog by remember { mutableStateOf(0) }      // 로그인한 뒤 계정 화면을 다시 그린다 (옛 emailSignIn → openAccount)
    val up: () -> Unit = { if (page == start) onClose() else page = start }
    // 2026-12-17 사장님 지적 — 하위 목록에서 뒤로 가면 설정이 통째로 닫혔다.
    // 하위 화면이 열려 있으면 설정 첫 화면으로만 돌아온다. (하위 화면 자신의 BackHandler 가 먼저 받는다)
    BackHandler { up() }
    if (page == "trash") { Trash { up() }; return }
    if (page == "trkint") { TrkInt { up() }; return }
    if (page == "cc") { CcScreen { up() }; return }
    if (page == "muted") { MutedPeople { up() }; return }
    if (page == "noti") {
        NotiScreen { up() }
        return
    }
    if (page == "admin") { AdminScreen { up() }; return }
    if (page == "wipe") { WipeScreen({ up() }, onSignOut); return }
    if (page == "legal") { LegalScreen("terms") { up() }; return }
    // ★ 옛 openAccount — 로그인하지 않은 사람에게는 로그인 화면(동의 → 로그인 · 회원가입)
    if (page == "acct" && relog >= 0 && Auth.user() == null) {
        AuthFlow("acct", onDone = { relog++; Store.kick(); kr.baetnil.app.Loc.pushAgree0() }, onExit = { up() })
        return
    }
    // 옛 앱 계류장 [정보] → openBoatInfo — 그 배로 바꾼 뒤 배 정보를 연다
    if (page == "join") {
        JoinByCode { up() }
        return
    }
    if (page.startsWith("info:")) {
        BoatInfo(page.removePrefix("info:"), onNew = onNewBoat, onJoin = {
            if (Auth.user() == null) Say.tell(t("참여하려면 먼저 로그인해 주세요"))
            else {
                if (Store.locked.value) Store.setLocked(false)
                page = "join"
            }
        }) { up() }
        return
    }
    val theme by Store.theme.collectAsState()
    val size by Store.size.collectAsState()
    val boats by Store.boats.collectAsState(initial = emptyList())
    val cur by Store.cur.collectAsState()
    var lang by remember { mutableStateOf(I18n.lang()) }
    // 옛 앱 설정 「국가」 줄 — boatCc() 그대로 (고른 나라, 안 골랐으면 배가 매인 자리로 짐작)
    val bNow = boats.firstOrNull { it.s("id") == cur } ?: boats.firstOrNull()
    var cc by remember(bNow) { mutableStateOf(Store.ccFor(bNow?.n("lat"), bNow?.n("lon"))) }
    val user = Auth.user()
    val scope = rememberCoroutineScope()
    val restore = rememberRestore()
    var delName by remember { mutableStateOf<JsonObject?>(null) }
    val lockedNow by Store.locked.collectAsState()
    // 옛 askDelBoat — 되돌릴 수 없으므로 무엇이 사라지는지 정확히 알린다. 그 뒤 배 이름을 그대로 적어야 지운다
    fun askDel(b: JsonObject) = scope.launch {
        val id = b.s("id") ?: return@launch
        if (!kr.baetnil.app.data.BoatDel.canDel(b)) { Say.tell(t("선주만 배를 삭제할 수 있습니다")); return@launch }
        if (!needEdit("배를 삭제합니다.")) return@launch
        val mine = id == Store.cur.value
        val n = if (mine) Store.db.recs().count(id, "items") else 0L
        val what = if (mine) I18n.tsub("물품 {n}개와 정비·수리·항해일지·도면", mapOf("n" to n)) else t("물품과 정비·수리·항해일지·도면")
        // ★ 검수 — 「먼저 파일로 저장해 두시길 권합니다」 라고만 하고 저장할 길이 없었다. 그 자리에서 이 배를 파일로 저장하게 한다.
        while (true) {
            val v = Say.choose(I18n.tsub("'{name}' 을(를) 지울까요?", mapOf("name" to (b.s("name") ?: ""))),
                listOf(Say.Btn(t("파일로 먼저 저장하기"), "save"), Say.Btn(t("삭제"), "del", warn = true), Say.Btn(t("닫기"), null)),
                msg = I18n.tsub("이 배의 {what} 기록이 모두 삭제됩니다.", mapOf("what" to what)) + "\n" +
                    t("되돌릴 수 없습니다.") + "\n\n" + t("먼저 파일로 저장해 두시길 권합니다."))
            if (v == "save") { backupData(id); continue }
            if (v != "del") return@launch
            break
        }
        delName = b
    }
    delName?.let { b ->
        val nm = b.s("name") ?: ""
        AskText(t("배 삭제 확인"), "", I18n.tsub("되돌릴 수 없습니다. 지우려면 '{name}' 을 그대로 적어 주세요.", mapOf("name" to nm)),
            "배 이름", nm, "삭제", form = true, check = { v -> if (v.trim() != nm.trim()) t("이름이 일치하지 않아 삭제하지 않았습니다") else null }) { v ->
            delName = null
            if (v != null) scope.launch {
                Store.delBoat(b.s("id")!!)
                if (Store.db.recs().boats().isEmpty()) onNewBoat()
            }
        }
    }
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton({ up() }) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
            Text(t(when (page) { "acct" -> "계정"; "berth" -> "계류장"; "look" -> "화면"; "lang" -> "언어"; else -> "설정" }), style = MaterialTheme.typography.titleLarge)
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            // 계정 (옛 openAccount — 서랍 「로그인」)
            if (page == "acct") Sec(t("계정")) {
                if (user != null) {
                    // 옛 openAccount .mrrow — .mrlbl 「로그인」 · b.mrv 이메일
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text(t("로그인"), Modifier.width(58.dp), fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.26.sp,
                            color = OldColor.of(0x8398AC, lookOf(Store.theme.collectAsState().value)))
                        Text(user.email ?: user.displayName ?: "—", fontSize = 15.sp, fontWeight = FontWeight.Bold)
                    }
                    // ★ 8d — 내 프로필 · 회원번호 (옛 앱 openAccount · profCard · copyMyUid)
                    ProfCard()
                    // 옛 openAccount — 오른쪽 [로그아웃] .mrbtn.warn
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) { WarnButton({
                        val was = Auth.user()?.uid
                        Auth.out()
                        // ★★★ 옛 4.132 — 로그아웃하면 남의 배는 이 기기에서 내린다 (내 배는 그대로)
                        kr.baetnil.app.data.Store.signedOut(was)
                        kr.baetnil.app.data.Prof.drop()
                        kr.baetnil.app.data.Spots.wipeDevice()
                        kr.baetnil.app.Trk.boatChanged()
                        onSignOut()
                    }) { Text(t("로그아웃")) } }
                    // 옛 wipeLink — 계정 지우기는 한 겹 안으로. 단추가 아니라 글씨 하나로 두어 손이 미끄러져 눌리는 자리에서 뺀다
                    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                        // 옛 .wipelink — 바탕 없음 · 12.5px · #8b98a5 · 밑줄(3) · 안 6 10 / .mrnone 가운데 · padding-top 0
                        Text(t("계정 삭제"), Modifier.padding(top = 14.dp, bottom = 4.dp).clickable { page = "wipe" }.padding(horizontal = 10.dp, vertical = 6.dp),
                            fontSize = 12.5.sp, textDecoration = androidx.compose.ui.text.style.TextDecoration.Underline, color = OldColor.of(0x8B98A5, lookOf(Store.theme.collectAsState().value)))
                        Text(t("계정을 삭제하면 클라우드 기록과 내가 올린 정박지·중고 장터가 함께 삭제됩니다. 커뮤니티 글·댓글은 남고, 글쓴이는 「탈퇴한 회원」으로 보입니다."),
                            Modifier.padding(top = 26.dp), fontSize = 12.5.sp, lineHeight = 21.25.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 가운데
                    }
                }
            }
            // 계류장 — 내 배 목록
            if (page == "berth") Sec(t("계류장")) {
                boats.forEach { b ->
                    Row(Modifier.fillMaxWidth().clickable { Store.pick(b.s("id")!!); onClose() }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                        // 옛 openFleet .fmain — 이름 · 종류 딱지, 밑줄에 홈포트(없으면 「홈포트 미입력」) · 모델 · 연식
                        Column(Modifier.weight(1f)) {
                            //   .fname{#dfe8f2 14.5px 700; 사이 6} · 지금 배는 .fdot{#2faa6a 11px} ● · .fsub{#8a97a8 12px; 위 3}
                            val lk = lookOf(Store.theme.collectAsState().value)
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                if (b.s("id") == cur) Text("●", fontSize = 11.sp, color = OldColor.of(0x2FAA6A, lk))
                                Text(b.s("name") ?: "", fontSize = 14.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xDFE8F2, lk))
                                Store.BOAT_TYPES[b.s("type")]?.let { OChip(t(it)) }
                            }
                            val yr = b.n("year")?.toInt()
                            Text((b.s("port")?.ifBlank { null } ?: t("홈포트 미입력")) + (b.s("model")?.ifBlank { null }?.let { " · $it" } ?: "") +
                                (if (yr != null) " · " + yr + t("년") else ""), Modifier.padding(top = 3.dp), fontSize = 12.sp, color = OldColor.of(0x8A97A8, lk))
                        }
                        // 옛 .fbtns — [정보](.minib.blu) · [삭제](.minib.red)
                        MiniBtn(t("정보"), blu = true) { Store.pick(b.s("id")!!); page = "info:" + b.s("id") }
                        // 옛 openFleet — 선주에게만 [삭제]. class edt 라 보기 전용이면 감춰진다 (옛 body.locked .edt)
                        if (kr.baetnil.app.data.BoatDel.canDel(b) && !lockedNow) { Spacer(Modifier.width(6.dp)); MiniBtn(t("삭제"), red = true) { askDel(b) } }
                    }
                }
                // 옛 openFleet 아래 — 가운데 [+ 배 등록하기][참여 코드로 신청] .mrbtn.big · .mrnone 설명
                Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally)) {
                    MiniBtn(t("+ 배 등록하기"), big = true) { onNewBoat() }
                    // 옛 앱 editGo(joinByCode) — 보기 전용이면 풀고 연다
                    MiniBtn(t("참여 코드로 신청"), big = true) {
                        if (Auth.user() == null) Say.tell(t("참여하려면 먼저 로그인해 주세요"))
                        else {
                            if (Store.locked.value) Store.setLocked(false)
                            page = "join"
                        }
                    }
                }
                Text(t("배는 여러 척 등록할 수 있습니다. 위에서 배를 누르면 그 배로 바뀌고, 기록·날씨·물때가 모두 그 배 기준이 됩니다."),
                    fontSize = 12.5.sp, lineHeight = 1.7.em, color = OldColor.of(0x7C93A8, lookOf(Store.theme.value)))
            }
            // 옛 openLook — 테마(이름 · 설명 · 「선택됨」/「선택」) · 글자 크기 · 보기 줄 · 아래 글
            //   옛 판은 상자 없이 .secl 묶음 이름 · .mrrow.setrow 줄 (b.mrv 15px · .mrm 12px #8098AD)
            if (page == "look") Column {
                Secl(t("테마"))
                THEMES.forEach { (k, n) ->
                    val on = theme == k
                    Row(Modifier.fillMaxWidth().clickable { Store.setLook("theme", k) }.padding(vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) { Text(t(n), fontSize = 15.sp, fontWeight = FontWeight.Bold); Text(t(THEME_SUB[k]!!), Modifier.padding(top = 3.dp), fontSize = 12.sp, color = OldColor.of(0x8098AD, lookOf(Store.theme.collectAsState().value))) }
                        MiniBtn(t(if (on) "선택됨" else "선택"), blu = !on, grn = on, onClick = { Store.setLook("theme", k) })   // 옛 .minib.grn / .minib.blu
                    }
                }
            }
            if (page == "look") Column {
                Secl(t("글자 크기"))
                // 옛 .mrrow.lookfs{gap 10} · .tab / .tab.on(min-height 56) — 「가」 는 글자 크기 단계와 상관없이 제 크기
                val lk = lookOf(Store.theme.collectAsState().value)
                Row(Modifier.padding(vertical = 9.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    SIZES.forEach { (k, px) ->
                        val on = size == k
                        Box(Modifier.weight(1f).heightIn(min = 56.dp).oldTab(on, lk) { Store.setLook("size", k) }, contentAlignment = Alignment.Center) {
                            Text(t("가"), fontSize = (px * 1.0).sp, lineHeight = (px * 1.0).sp, color = if (on) OldColor.of(0xCFE6F7, lk) else OldColor.of(0xD6E2EC, lk))
                        }
                    }
                }
                // 옛 openLook — 고른 크기를 바로 보는 줄 (바람 12kt · 파고 0.8m · 간조 16:21)
                Text(androidx.compose.ui.text.buildAnnotatedString {
                    append(t("바람") + " "); pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append(Oth.nU("12", "kt")); pop()
                    append(" · " + t("파고") + " "); pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append(Oth.nU("0.8", "m")); pop()
                    append(" · " + t("간조") + " "); pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append("16:21"); pop()
                })
                Text(t("앱 전체에 바로 적용됩니다."), Modifier.padding(top = 8.dp), fontSize = 12.5.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))     // 옛 openLook 아래 글 .mrnone 왼쪽
            }
            // 옛 openLang — 말 이름 · 「사용 중」(초록) / 「바꾸기」(파랑) 단추 · 아래 글
            if (page == "lang") Column {      // 옛 openLang — 상자 없이 .mrrow 줄 · .mrnone 글
                I18n.LANGS.forEach { l ->
                    val on = lang == l
                    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(LANG_NAMES[l]!!, Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x8098AD, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrm
                        MiniBtn(t(if (on) "사용 중" else "바꾸기"), blu = !on, grn = on, onClick = { I18n.setLang(l); lang = l })   // 옛 .minib.grn / .minib.blu
                    }
                }
                Text(t("앱 화면에 표시되는 언어가 바뀝니다.") + " " + t("다른 사람이 올린 글은 작성한 언어 그대로 표시됩니다. 글을 열면 번역 버튼이 나옵니다."),
                    Modifier.padding(top = 8.dp), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 왼쪽
            }
            // 운영자는 옛 앱처럼 서랍에만 있다 (dAdmin)
            if (page == "") {
            // ★ 옛 openSettings 차례 — 알림 · 화면 · 언어 · 국가 … 한 줄씩, 누르면 그 화면 (openNoti · openLook · openLang · openCc)
            //   옛 row(제목, 곁말, …) — 한 줄 판(.mrrow.setrow) · 제목 .mrv · 곁말 .mrm #7b8794 · 다음 화면이면 › · 묶음 이름은 .notilbl
            SetRow(t("알림"), t("댓글 · 정비 기한 · 관심 있는 글")) { page = "noti" }
            SetRow(t("화면"), t(THEMES.firstOrNull { it.first == theme }?.second ?: "")) { page = "look" }
            // 옛 앱 — 고를 말이 둘 이상일 때만 (many)
            if (I18n.LANGS.size > 1) SetRow(t("언어 · Language"), LANG_NAMES[lang] ?: "") { page = "lang" }
            // 국가 — 옛 앱 COUNTRIES (긴급 연락처·법 안내·통화가 이것을 따른다)
            //   ★ 4.102 — 나라는 말과 따로 고른다. 긴급 연락처·출항 전 점검표가 이것을 본다 (옛 앱 row(t('국가'), …, 'openCc()'))
            SetRow(t("국가"), COUNTRIES.firstOrNull { it.first == cc }?.let { t(it.second) } ?: Cc.name(cc).ifEmpty { t("선택 안 함") }) { page = "cc" }
            // ★ 5.40 — 항적 기록 간격 (옛 앱 「설정 › 항적 › 기록 간격」 — OsmAnd 「여행 레코딩 › 기록 간격」)
            SetLbl(t("항적"))
            SetRow(t("기록 간격"), kr.baetnil.app.Trk.intLabel(kr.baetnil.app.Trk.intSec())) { page = "trkint" }
            // ★ 옛 앱 — 클라우드와 파일은 하는 일이 다르다. 묶음을 갈라 놓는다 (「동기화」와 「백업」을 같은 층에 안 둔다)
            //   옛 act(…) — 그 자리에서 일이 일어나는 줄이라 › 를 안 붙인다. 로그인 안 했으면 누를 때 까닭을 말한다
            SetLbl(t("클라우드"))
            SetRow(t("클라우드에 올리기"), t("이 기기의 기록을 클라우드로 보냅니다"), arrow = false) { Store.syncUp() }
            SetRow(t("클라우드에서 가져오기"), t("클라우드 기록을 이 기기로 가져옵니다"), arrow = false) { scope.launch { Store.syncDown() } }
            SetLbl(t("파일"))
            SetRow(t("파일로 저장"), t("휴대폰의 Baetnil 폴더에 기록을 파일 하나로 저장합니다"), arrow = false) { scope.launch { backupData() } }
            SetRow(t("파일에서 불러오기"), t("저장해 둔 파일로 이 기기의 기록을 대체합니다"), arrow = false) { restore() }
            // ★ 옛 앱 4.132 — 「삭제한 기록」 › 휴지통 (곁말 trashSay — 몇 개인지, 없으면 비어 있다고)
            SetLbl(t("삭제한 기록"))
            run {
                val tr by Store.recs("trash").collectAsState(initial = emptyList())
                val mt by Store.recs("mrtrash").collectAsState(initial = emptyList())
                val n = tr.count { !it.b("gone") } + mt.count { !it.b("gone") }
                SetRow(t("휴지통"), if (n > 0) I18n.tsub("{n}개", mapOf("n" to n)) else t("휴지통이 비어 있습니다")) { page = "trash" }
            }
            // ★ 이 기기 — 옛 앱 「이 기기에 저장한 사진」 (장수 · 쓰는 자리). 누르면 내 배 사진을 지금 챙긴다 (keepBoatPhotos)
            SetLbl(t("이 기기"))
            run {
                var stat by remember { mutableStateOf(kr.baetnil.app.data.Photos.keptStat()) }
                val free = remember { runCatching { android.os.StatFs(kr.baetnil.app.data.Photos.app.filesDir.path).availableBytes }.getOrDefault(0L) }
                val mb = { b: Long -> Math.round(b / (1024.0 * 1024.0)) }
                SetRow(t("이 기기에 저장한 사진"), I18n.tsub("{n}장", mapOf("n" to stat.first)) + " · " + I18n.tsub("{a}MB / {b}MB", mapOf("a" to mb(stat.second), "b" to mb(stat.second + free))),
                    arrow = false) { scope.launch { Store.cur.value?.let { kr.baetnil.app.data.Photos.keepBoat(it) }; stat = kr.baetnil.app.data.Photos.keptStat() } }
            }
            // ★ 커뮤니티 — 옛 앱 「차단한 사람」 (openMuted). 되돌릴 길이 없으면 막는 기능을 아무도 안 쓴다
            SetLbl(t("커뮤니티"))
            SetRow(t("차단한 사람"), t("차단을 해제하면 그 사람의 글이 다시 보입니다")) { page = "muted" }
            // ★ 앱 — 옛 앱 「약관 · 개인정보」 (openLegal). 법이 「언제든 볼 수 있게」 하라는 것이라 감추지 않는다
            SetLbl(t("앱"))
            SetRow(t("약관 · 개인정보"), t("이용약관 · 개인정보 처리방침")) { page = "legal" }
            }
            Spacer(Modifier.height(40.dp))
        }
    }
}

// ★★★ 4.102 — 나라를 바꾼다 (옛 앱 openCc · pickCc · reseedCc). **이미 있는 기록은 안 건드린다** (사장님이 정하신 것)
//   사장님 말씀: 「나중에 언어를 바꿨다고 해서 기본 정보들이 따라서 다 바뀌게 만들면 안 된다.」
//   ★ 그래서 나라를 바꿔도 연락처·점검표는 그대로다. 「되돌리기」 를 **눌렀을 때만** 바뀐다.
@Composable
private fun CcScreen(onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val boats by Store.boats.collectAsState(initial = emptyList())
    val curId by Store.cur.collectAsState()
    val bNow = boats.firstOrNull { it.s("id") == curId } ?: boats.firstOrNull()
    var tick by remember { mutableStateOf(0) }
    val cur = remember(bNow, tick) { Store.ccFor(bNow?.n("lat"), bNow?.n("lon")) }
    val look = lookOf(Store.theme.collectAsState().value)
    val scope = rememberCoroutineScope()
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    fun pick(v: String) { Store.setCc(v); tick++ }
    // 옛 reseedCc — 지금 배의 연락처 · 출항 전 점검표를 이 나라 기본값으로 통째로 바꾼다
    fun reseed(what: String) = scope.launch {
        val name = if (what == "contacts") t("연락처") else t("출항 전 점검표")
        if (!Say.ask(I18n.tsub("{what}를 이 국가의 기본값으로 되돌릴까요?\n\n수정하신 내용은 사라집니다.", mapOf("what" to name)),
                ok = t("되돌리기"), warn = true)) return@launch
        val b = Store.cur.value ?: return@launch
        val c = Store.cc()
        if (what == "contacts") kr.baetnil.app.data.Backup.replace(b, "contacts", Seeds.contacts(c))
        else kr.baetnil.app.data.Backup.replace(b, "checkt", Seeds.checks(c))
        Store.kick()
        Say.tell(I18n.tsub("{what}를 기본값으로 되돌렸습니다.", mapOf("what" to name)), kind = "good")
    }
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClose) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
            Text(t("국가"), style = MaterialTheme.typography.titleLarge)
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
            (COUNTRIES + ("" to "선택 안 함")).forEach { (k, n) ->
                val on = k == cur
                Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(t(n), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x8098AD, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrm
                    MiniBtn(t(if (on) "사용 중" else "바꾸기"), blu = !on, grn = on, onClick = { pick(k) })   // 옛 .minib.grn / .minib.blu
                }
                HorizontalDivider()
            }
            // 옛 openCc — 「다른 국가 또는 지역」 (옛 ccOtherOpts — 한국 · 일본 · 러시아 말고 나머지 나라)
            var other by remember { mutableStateOf(false) }
            Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(t("다른 국가 또는 지역"), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x8098AD, lookOf(Store.theme.collectAsState().value)))
                PlainButton({ other = true }) { Text(if (cur.isNotEmpty() && COUNTRIES.none { it.first == cur }) Cc.name(cur) else t("선택")) }
            }
            HorizontalDivider()
            if (other) PickList(t("다른 국가 또는 지역"), Cc.options(cur).filter { o -> COUNTRIES.none { it.first == o.first } }.map { Opt(it.first, it.second, tr = false) }, cur) { v ->
                other = false; if (v != null) pick(v)
            }
            Text(t("이 국가의 긴급 연락처와 출항 전 점검표가 기본으로 입력됩니다.") + "\n" + t("국가를 바꿔도 이미 입력하신 내용은 그대로 유지됩니다."),
                Modifier.padding(vertical = 12.dp), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 왼쪽
            Secl(t("기본값으로 되돌리기"))   // 옛 .secl
            Text(t("현재 내용을 이 국가의 기본값으로 되돌립니다. 수정하신 내용은 사라집니다."), Modifier.padding(top = 8.dp), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))
            Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                WarnButton({ reseed("contacts") }, Modifier.weight(1f)) { Text(t("연락처를 기본값으로 되돌리기"), textAlign = TextAlign.Center) }   // 옛 .mrbtn.warn
                WarnButton({ reseed("check") }, Modifier.weight(1f)) { Text(t("점검표를 기본값으로 되돌리기"), textAlign = TextAlign.Center) }
            }
            Spacer(Modifier.height(40.dp))
        }
    }
}

// ★★★ 5.40 — 기록 간격 고르기 (옛 앱 openTrkInt). 고르는 값은 OsmAnd 그대로. 글은 이름과 값뿐이다.
@Composable
private fun TrkInt(onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    var cur by remember { mutableStateOf(kr.baetnil.app.Trk.intSec()) }
    val look = lookOf(Store.theme.collectAsState().value)
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClose) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
            Text(t("기록 간격"), style = MaterialTheme.typography.titleLarge)
        }
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
            items(kr.baetnil.app.Trk.INT_OPTS) { sec ->
                val on = sec == cur
                Row(Modifier.fillMaxWidth().clickable { kr.baetnil.app.Trk.intPick(sec); cur = sec }.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(kr.baetnil.app.Trk.intLabel(sec), Modifier.weight(1f), fontWeight = FontWeight.Bold)
                    MiniBtn(t(if (on) "선택됨" else "선택"), blu = !on, grn = on, onClick = { kr.baetnil.app.Trk.intPick(sec); cur = sec })   // 옛 .minib.grn / .minib.blu
                }
                HorizontalDivider()
            }
        }
    }
}

// 옛 openSettings 의 row · act — 한 줄 판(마지막 #mrPanel.full .mrrow{rgba(9,24,39,.5); 모서리 14; 13×15; 사이 9}) ·
//   제목 .mrv{15px; 450; var(--th)} · 곁말 .mrm{12px; #7b8794} · 다음 화면이면 오른쪽 › (18px #7b8794)
@Composable
private fun SetRow(title: String, sub: String, arrow: Boolean = true, onClick: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(14.dp)
    Row(Modifier.fillMaxWidth().padding(vertical = 4.5.dp).clip(sh).background(OldColor.of(0x091827, 0.5, look), sh).clickable(onClick = onClick)
        .padding(horizontal = 15.dp, vertical = 13.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, look))
            if (sub.isNotEmpty()) Text(sub, Modifier.padding(top = 6.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, look))
        }
        if (arrow) Text("›", Modifier.padding(start = 8.dp), fontSize = 18.sp, color = OldColor.of(0x7B8794, look))
    }
}
// 옛 .notilbl{12px; #7b8794; 600; padding 14px 12px 2px} — 묶음 이름
@Composable
private fun SetLbl(s: String) = Text(s, Modifier.padding(start = 12.dp, top = 14.dp, bottom = 2.dp), fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
    color = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value)))

@Composable
private fun Sec(title: String, body: @Composable ColumnScope.() -> Unit) {
    Card(shape = OldCardShape, colors = oldCardColors()) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(title, fontWeight = FontWeight.Bold); body()
        }
    }
}

// ★ 휴지통 — 옛 앱 TRASH_GRPS 갈래(적재표·정비·장비·항해일지·문서·체크리스트·달력) · 되살리기 · 완전삭제(표만 남김) · 모두 비우기
private val TRASH_GRP = mapOf("item" to "stow", "gear" to "gear", "maint" to "gear", "review" to "gear", "mlog" to "maint", "repair" to "maint",
    "fuel" to "maint", "run" to "maint", "voyage" to "voyage", "vdoc" to "docs", "contact" to "docs", "check" to "check", "sched" to "cal")
private val TRASH_GRPS = listOf("stow" to "적재표", "maint" to "정비", "gear" to "장비", "voyage" to "항해일지", "docs" to "문서", "check" to "체크리스트", "cal" to "달력")
private val KIND_LABEL = mapOf("sched" to "일정", "maint" to "정기점검", "gear" to "장비", "mlog" to "정비수첩", "review" to "제품 리뷰", "repair" to "수리",
    "voyage" to "항해일지", "fuel" to "연료", "contact" to "연락처", "vdoc" to "문서", "check" to "체크항목")

@Composable
fun Trash(onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val trash by Store.recs("trash").collectAsState(initial = emptyList())
    val mr by Store.recs("mrtrash").collectAsState(initial = emptyList())
    val items by Store.recs("items").collectAsState(initial = emptyList())
    val lockers by Store.recs("lockers").collectAsState(initial = emptyList())
    val look = lookOf(Store.theme.collectAsState().value)
    var ask by remember { mutableStateOf<Pair<String, () -> Unit>?>(null) }
    var sub by remember { mutableStateOf("all") }       // 옛 trashSub
    val tShown = trash.filter { !it.b("gone") }
    val mShown = mr.filter { !it.b("gone") }
    // 옛 trashRows 한 줄 — 이름 · 수량(초록) · 자리 · 사진 · 되살리기 · 완전삭제
    data class Row2(val g: String, val tag: String, val name: String, val qty: String, val sub: String, val thumb: String,
                    val restore: () -> Unit, val purge: () -> Unit, val purgeMsg: String)
    val rows = tShown.map { it ->
        // 옛 path — 칸이 지워졌으면 「(삭제된 칸)」, 상자 안이면 › 📦 상자 이름 (상자는 휴지통 · 물품 어느 쪽이든)
        val loc = lockers.firstOrNull { l -> l.s("id") == it.s("lockerId") }
        var path = if (loc != null) t(loc.s("zone") ?: "") + " · " + t(loc.s("label") ?: "") else t("(삭제된 칸)")
        it.s("parentId")?.takeIf { p -> p.isNotEmpty() }?.let { pid ->
            (trash.firstOrNull { x -> x.s("id") == pid } ?: items.firstOrNull { x -> x.s("id") == pid })?.let { bx -> path += " › 📦 " + (bx.s("name") ?: "") }
        }
        val nm = (if (it.b("box")) "📦 " else "") + (it.s("name")?.ifBlank { null } ?: t("(이름 없음)"))
        val th = Photos.strs(it["thumbs"]).firstOrNull()?.takeIf { x -> x.isNotEmpty() } ?: Photos.strs(it["photos"]).firstOrNull() ?: ""
        Row2("stow", "", nm, "×" + (it.s("qty") ?: "") + (it.s("unit") ?: ""), path, th,
            { Store.restoreItem(it, trash, items) }, { Store.purge("trash", listOf(it) + trash.filter { c -> c.s("parentId") == it.s("id") }) },
            I18n.tsub("\"{name}\"을(를) 완전히 삭제합니다. 복구할 수 없습니다. 계속할까요?", mapOf("name" to (it.s("name") ?: ""))))
    } + mShown.reversed().map { e ->
        val d = e["data"] as? JsonObject ?: JsonObject(emptyMap())
        val nm = listOf("name", "title", "label").firstNotNullOfOrNull { d.s(it)?.ifBlank { null } }
            ?: if (e.s("kind") == "voyage") Kinds.voyName(d) else if (e.s("kind") == "gear") Kinds.gearName(d) else t("항목")
        Row2(TRASH_GRP[e.s("kind")] ?: "docs", t(KIND_LABEL[e.s("kind")] ?: (e.s("kind") ?: "")), nm, "",
            I18n.tsub("{date} 삭제", mapOf("date" to (e.s("delAt") ?: "").take(10))), "", { Store.mrRestore(e) }, { Store.purge("mrtrash", listOf(e)) },
            I18n.tsub("\"{name}\" 항목을 완전히 삭제합니다. 복구할 수 없습니다. 계속할까요?", mapOf("name" to nm)))
    }
    val ordered = rows.withIndex().sortedWith(compareBy({ TRASH_GRPS.indexOfFirst { g -> g.first == it.value.g } }, { it.index })).map { it.value }
    // ★ 든 것이 있는 갈래만 칩으로 — 빈 칸을 눌러 보게 하지 않는다 (옛 있는갈래)
    val has = TRASH_GRPS.filter { g -> ordered.any { it.g == g.first } }
    if (sub != "all" && has.none { it.first == sub }) sub = "all"
    val shown = if (sub == "all") ordered else ordered.filter { it.g == sub }
    val anyThumb = shown.any { it.thumb.isNotEmpty() }
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClose) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
            Text(t("휴지통"), style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
        }
        if (ordered.isEmpty()) {
            Text(t("휴지통이 비어 있습니다"), Modifier.fillMaxWidth().padding(30.dp), textAlign = TextAlign.Center,
                fontSize = 13.sp, color = OldColor.of(0x3A5A7A, look))
            return@Column
        }
        // 옛 #trashBody(안 10 14) .trchips(안 8 0 6 · 위 -10 · 아래 2) · .tfilt 사이 6 — 화면 여백 20 + 14
        if (has.size > 1) Row(Modifier.horizontalScroll(rememberScrollState()).padding(start = 34.dp, end = 34.dp, top = 8.dp, bottom = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            OldFilter(sub == "all", { sub = "all" }, { Text(t("전체") + " " + ordered.size) })
            has.forEach { g -> OldFilter(sub == g.first, { sub = g.first }, { Text(t(g.second) + " " + ordered.count { it.g == g.first }) }) }
        }
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 34.dp)) {   // 옛 화면 여백 20 + #trashBody 14
            var last = ""
            shown.forEach { r ->
                // 갈래를 골라 놓은 때는 머리줄을 또 적지 않는다 — 칩이 이미 그 이름이다
                if (sub == "all" && r.g != last) { last = r.g; item { Secl(t(TRASH_GRPS.first { it.first == r.g }.second), top = 10.dp, bottom = 4.dp) } }   // 옛 .secl(margin 10 0 4)
                item {
                    // 옛 마지막 .trow — 바탕 rgba(9,24,39,.55) · 모서리 13 · 안 11 13 · 아래 7
                    Row(Modifier.fillMaxWidth().padding(bottom = 7.dp).background(OldColor.of(0x091827, 0.55, look), androidx.compose.foundation.shape.RoundedCornerShape(13.dp))
                        .padding(horizontal = 13.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (r.thumb.isNotEmpty()) PhotoImg(r.thumb, Modifier.padding(end = 8.dp).size(34.dp).clip(RoundedCornerShape(4.dp))
                            .border(1.dp, OldColor.of(0x2A5A8A, look), RoundedCornerShape(4.dp)), want = 120)
                        else if (anyThumb) Spacer(Modifier.padding(end = 8.dp).size(34.dp))     // 옛 5.30 — 사진 자리만큼 비워 줄을 맞춘다
                        Column(Modifier.weight(1f)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                if (r.tag.isNotEmpty()) { OChip(r.tag); Spacer(Modifier.width(6.dp)) }
                                Text(r.name, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0xD7D9DC, look), modifier = Modifier.weight(1f, fill = false))   // 옛 13px · #D7D9DC · 600
                                if (r.qty.isNotEmpty()) Text(" " + r.qty, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0x7AEFAA, look))
                            }
                            if (r.sub.isNotEmpty()) Text(r.sub, fontSize = 11.sp, color = OldColor.of(0x5A5F66, look))
                        }
                        // 옛 .trestore (초록 바탕 #13351f · 테두리 #2faa6a · 글 #7aefaa) · .tdelp (바탕 없음 · 테두리 #5a2a2a · 글 #c87a7a) — 12px · 안쪽 6×10 · 모서리 5
                        TrashBtn(t("복원"), true, look, r.restore)
                        Spacer(Modifier.width(6.dp))
                        TrashBtn(t("완전삭제"), false, look) { ask = r.purgeMsg to r.purge }
                    }
                }
            }
            // 옛 앱 — 둘 이상일 때만 맨 아래 넓은 단추
            if (ordered.size > 1) item {
                OutlinedButton({
                    ask = I18n.tsub("휴지통의 {n}개 항목을 모두 삭제합니다. 복구할 수 없습니다. 계속할까요?", mapOf("n" to ordered.size)) to {
                        Store.purge("trash", tShown); Store.purge("mrtrash", mShown)
                    }
                }, Modifier.fillMaxWidth().padding(top = 10.dp, bottom = 16.dp),
                    border = androidx.compose.foundation.BorderStroke(1.dp, OldColor.of(0x7A3A3A, look))) {
                    Text(t("휴지통 비우기 (전체 완전삭제)"), color = OldColor.of(0xC87A7A, look))
                }
            }
        }
    }
    ask?.let { (m, fn) ->
        AlertDialog({ ask = null }, text = { Text(m) },
            confirmButton = { TextButton({ fn(); ask = null }) { Text(t("완전삭제"), color = MaterialTheme.colorScheme.error) } },
            dismissButton = { TextButton({ ask = null }) { Text(t("취소")) } })
    }
}

/** 옛 휴지통 줄 .trestore · .tdelp */
@Composable
private fun TrashBtn(label: String, restore: Boolean, look: Look, onClick: () -> Unit) {
    val sh = RoundedCornerShape(5.dp)
    Text(label, Modifier.clip(sh)
        .background(if (restore) OldColor.of(0x13351F, look) else androidx.compose.ui.graphics.Color.Transparent)
        .border(1.dp, OldColor.of(if (restore) 0x2FAA6A else 0x5A2A2A, look), sh)
        .clickable(onClick = onClick).padding(horizontal = 10.dp, vertical = 6.dp),
        fontSize = 12.sp, color = OldColor.of(if (restore) 0x7AEFAA else 0xC87A7A, look), maxLines = 1)
}
