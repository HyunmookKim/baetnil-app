package kr.baetnil.app.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t
import kotlinx.coroutines.MainScope

/*
 * ★ 9 — 회원 명부 · 등급 설정 · 참여 신청 · 함께 관리 · 참여 코드로 신청
 *   옛 앱 BOAT_TABS2 · boatTabsFor · openRoster · pickRank · removeMemberUI · editRoster · askPay · openRanks · addRankUI ·
 *   editRankUI · renameRankUI · setPermUI · delRankUI · memberBlock · copyJoinCode · editMember · toggleOpenJoin ·
 *   joinByCode · openJoinReqs · approveJoin · rejectJoin 그대로. 아이폰 CrewView.swift 와 같다.
 *   「게시판」 단추는 그 화면이 들어올 때 붙인다.
 */

private val crewScope = MainScope()

// 옛 앱 BOAT_TABS2 — [키, 이름, 있어야 하는 권한(없으면 누구나)]. 등급이 낮은 사람에게는 아예 안 보인다.
val CREW_TABS = listOf(Triple("roster", "회원명부", "roster"), Triple("ranks", "등급 설정", "ranks"),
    Triple("board", "게시판", "board"), Triple("tasks", "할일", ""), Triple("joins", "참여신청", "members"), Triple("publish", "공개설정", "publish"))

@Composable
@OptIn(ExperimentalLayoutApi::class)
fun CrewTabs(b: JsonObject, head: List<Pair<String, String>> = emptyList(), cur: String = "", onOpen: (String) -> Unit) {
    val list = CREW_TABS.filter { it.third.isEmpty() || Perm.can(b, it.third, "view") }
    fun tap(k: String) {
        // 옛 앱 openMyTasks — 볼 권한이 없으면 열지 않고 말해 준다
        if (k == "tasks" && !Perm.can(b, "task", "view")) Say.tell(t("할 일을 볼 권한이 없습니다"))
        // 옛 앱 openRoster · openRanks — 볼(쓸) 권한이 없으면 열지 않고 말해 준다
        else if (k == "roster" && !Perm.can(b, "roster", "view")) Say.tell(t("명부를 볼 권한이 없습니다"))
        else if (k == "ranks" && !Perm.can(b, "ranks", "write")) Say.tell(t("등급을 설정할 권한이 없습니다"))
        else if (k == "board" && !Perm.can(b, "board", "view")) Say.tell(t("게시판을 볼 권한이 없습니다"))
        else onOpen(k)
    }
    if (head.isNotEmpty()) {
        // 옛 boatHead .bsubs — [배 목록 ▾](.fleetc) · 기본정보 · 제원 · 배 소개 · 회원명부 … 한 묶음 (줄바꿈 · 사이 5 · 안쪽 8 10 2)
        FlowRow(Modifier.fillMaxWidth().padding(start = 10.dp, end = 10.dp, top = 8.dp, bottom = 2.dp),
            horizontalArrangement = Arrangement.spacedBy(5.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            head.forEach { (k, n) -> BsubTab(t(n) + if (k == "fleet") " ▾" else "", on = k == cur, fleet = k == "fleet") { onOpen(k) } }
            list.forEach { (k, n, _) -> BsubTab(t(n), on = k == cur) { tap(k) } }
        }
        return
    }
    if (list.isEmpty()) return
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        list.forEach { (k, n, _) ->
            // 옛 boatHead .bsubs .tab
            OldFilter(false, onClick = { tap(k) }, label = { Text(t(n)) })
        }
    }
}

// 옛 boatHead .bsubs .tab — 11.5px · 안 7 9 · 높이 40↑ · 유리 바탕 / .on(마지막) 바탕 rgba(0,0,0,.5) · #CFE6F7 · 600 · 안쪽 선 rgba(156,198,232,.6)
//   .fleetc(「배 목록 ▾」) 바탕 #123047 · 테두리 #2f6c96 · 글 #9ed3f5
@Composable
fun BsubTab(s: String, on: Boolean = false, fleet: Boolean = false, onClick: () -> Unit) {
    val lk = lookOf(Store.theme.collectAsState().value)
    val bg = if (fleet) OldColor.of(0x123047, lk) else if (on) OldColor.of(0x000000, 0.5, lk) else OldColor.of(0x091827, 0.62, lk)
    val bd = if (fleet) OldColor.of(0x2F6C96, lk) else if (on) OldColor.of(0x9CC6E8, 0.6, lk) else OldColor.of(0xFFFFFF, 0.10, lk)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(11.dp)
    Box(Modifier.heightIn(min = 40.dp).background(bg, sh).border(1.dp, bd, sh).clickable(onClick = onClick).padding(horizontal = 9.dp, vertical = 7.dp),
        contentAlignment = Alignment.Center) {
        Text(s, fontSize = 11.5.sp, fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal, maxLines = 1,
            color = OldColor.of(if (fleet) 0x9ED3F5 else if (on) 0xCFE6F7 else 0xD6E2EC, lk))
    }
}

// 한 사람 줄 (옛 앱 .fleet)
@Composable
private fun MemRow(m: Crew.Mem, sub: String?, right: @Composable RowScope.() -> Unit) {
    // 옛 openRoster .fleet{한 줄: 왼쪽 .fmain · 오른쪽 .fbtns; padding 11px 12px; 아래 선 #12283e}
    //   .fname{14.5px; 700; #dfe8f2; 칩 사이 6px} · .fsub{12px; #8a97a8; 위 3px}
    val look = lookOf(Store.theme.collectAsState().value)
    Column(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(m.name, fontSize = 14.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xDFE8F2, look))
                    if (m.me) OChip(t("나"))
                    OChip(m.rankName)
                }
                // 옛 .fleet .due{#FF9A8A} — 「회비 미납」 만 빨갛게
                if (sub != null) {
                    val due = t("회비 미납"); val k = sub.indexOf(due)
                    Text(androidx.compose.ui.text.buildAnnotatedString {
                        if (k < 0) append(sub) else {
                            append(sub.substring(0, k))
                            pushStyle(androidx.compose.ui.text.SpanStyle(color = OldColor.of(0xFF9A8A, look))); append(due); pop()
                            append(sub.substring(k + due.length))
                        }
                    }, Modifier.padding(top = 3.dp), fontSize = 12.sp, color = OldColor.of(0x8A97A8, look))
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically, content = right)
        }
        HorizontalDivider(color = OldColor.of(0x12283E, look))
    }
}

private fun rankOpts(b: JsonObject): List<Opt> = Crew.lower(b).map { Opt(it.s("id") ?: "", it.s("name") ?: "", Crew.summary(it), tr = false) }

// ── 회원 명부 (옛 앱 openRoster)
@Composable
fun RosterScreen(boatId: String, onClose: () -> Unit) {
    val boats by Store.boats.collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    val b = boats.firstOrNull { it.s("id") == boatId }
    val scope = rememberCoroutineScope()
    var prof by remember { mutableStateOf<Crew.Mem?>(null) }
    var rank by remember { mutableStateOf<Crew.Mem?>(null) }
    var edit by remember { mutableStateOf<Crew.Mem?>(null) }
    FullPane(t("회원 명부"), onClose) {
        if (b == null) return@FullPane
        val seeDues = Perm.can(b, "dues", "view")
        val editD = Perm.can(b, "dues", "write")
        val canMem = Perm.can(b, "members", "write")
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
            val al = if (seeDues) Crew.alerts(b) else emptyList()
            // 옛 .rosteral{바탕 #3a2a14 · 밑줄 #7a5a2a · #f0c98a · 12.5px · padding 10 14 · 줄 1.6}
            val rlk = lookOf(Store.theme.collectAsState().value)
            if (al.isNotEmpty()) Text(al.joinToString("\n"), color = OldColor.of(0xF0C98A, rlk), fontSize = 12.5.sp, lineHeight = 20.sp,
                modifier = Modifier.fillMaxWidth().background(OldColor.of(0x3A2A14, rlk))
                    .drawBehind { drawRect(OldColor.of(0x7A5A2A, rlk), topLeft = androidx.compose.ui.geometry.Offset(0f, size.height - 1.dp.toPx()), size = androidx.compose.ui.geometry.Size(size.width, 1.dp.toPx())) }
                    .padding(horizontal = 14.dp, vertical = 10.dp))
            Crew.rows(b).forEach { m ->
                val r = Crew.rosterOf(b, m.uid)
                val bits = mutableListOf<String>()
                val cyc = r.s("duesCycle") ?: ""
                if (seeDues && cyc.isNotEmpty()) bits.add(t("회비") + " " + t(Crew.DUES.firstOrNull { it.v == cyc }?.name ?: ""))
                r.s("visitNote")?.ifEmpty { null }?.let { bits.add(it) }
                if (Crew.isAway(b, m.uid)) {
                    val note = r.s("awayNote") ?: ""
                    bits.add(I18n.tsub("~{to} 부재", mapOf("to" to (r.s("awayTo") ?: ""))) + (if (note.isNotEmpty()) " ($note)" else ""))
                }
                if (seeDues && Crew.duesDue(b, m.uid)) bits.add(t("회비 미납"))
                MemRow(m, bits.joinToString(" · ").ifEmpty { t("기록 없음") }) {
                    // ★ 4.137 — 명부에서 그 사람 소개를 연다. 여기가 사람을 만나는 자리다.
                    MiniBtn(t("소개@@남")) { prof = m }
                    if (editD && !locked) MiniBtn(t("기록@@회비"), blu = true) {
                        scope.launch {
                            // 옛 editRoster — 권한부터 본다 (누른 사이에 바뀌었을 수 있다)
                            if (!Perm.can(boats.firstOrNull { it.s("id") == boatId }, "dues", "write")) { Say.tell(t("기록할 권한이 없습니다")); return@launch }
                            if (needEdit("회비 설정을 바꿉니다.")) edit = m
                        }
                    }
                    if (canMem && Crew.canTouchMember(b, m.uid) && !locked) {
                        MiniBtn(t("등급")) {
                            scope.launch {
                                // 옛 pickRank — 구성원 권한 → 이 사람을 건드릴 수 있나 → 보기 전용 → 줄 등급 (누른 사이에 바뀌었을 수 있다)
                                if (!Perm.can(b, "members", "write")) { Say.tell(t("구성원을 관리할 권한이 없습니다")); return@launch }
                                if (!Crew.canTouchMember(b, m.uid)) { Say.tell(t("이 사람의 등급은 바꿀 수 없습니다")); return@launch }
                                if (!needEdit("이 사람의 등급을 변경합니다.")) return@launch
                                if (Crew.lower(b).isEmpty()) Say.tell(t("부여할 수 있는 등급이 없습니다")) else rank = m
                            }
                        }
                        MiniBtn(t("내보내기"), red = true) { scope.launch { removeUI(b, m) } }
                    }
                }
            }
            Spacer(Modifier.height(30.dp))
        }
    }
    prof?.let { m -> ProfileView(m.uid, m.name) { prof = null } }
    if (b != null) rank?.let { m ->
        // 옛 pickRank openForm — sub 「내 등급보다 낮은 등급만 지정할 수 있습니다」 · 「등급」(.fopt) · 맨 아래 [취소] [바꾸기]
        PickPane(I18n.tsub("{name}의 등급", mapOf("name" to m.name)), "등급", rankOpts(b), m.rankId.ifEmpty { rankOpts(b).firstOrNull()?.v ?: "" },
            okText = "바꾸기", sub = "내 등급보다 낮은 등급만 지정할 수 있습니다") { v ->
            rank = null
            if (v != null) Crew.assignRank(b, m.uid, v)?.let { Store.saveBoat(it) }
        }
    }
    if (b != null) edit?.let { m -> RosterEdit(b, m) { edit = null } }
}

private suspend fun removeUI(b: JsonObject, m: Crew.Mem) {
    if (!Perm.can(b, "members", "write")) {
        Say.tell(t("구성원을 관리할 권한이 없습니다"))
        return
    }
    if (!needEdit("이 사람을 배에서 내보냅니다.")) return
    if (!Say.ask(I18n.tsub("{name} 님을 이 배에서 내보낼까요?", mapOf("name" to m.name)) + "\n\n" +
            t("이 배의 기록을 더 이상 볼 수 없습니다.\n다시 참여시키려면 새로 참여 신청을 받아야 합니다."), t("내보내기"), warn = true)) return
    val nb = Crew.removeMember(b, m.uid) ?: return
    // ★ 웹 5.74 removeMemberUI — saveBoatCloud(b) (quiet 아님): 클라우드에서 못 지웠으면 알린다
    if (!Store.saveBoatNow(nb) && kr.baetnil.app.Auth.user() != null) Say.tell(t("배 정보를 클라우드에 올리지 못했습니다.\n\n") + t("이 기기에는 저장되어 있으며, 인터넷에 연결되면 다시 올립니다.\n") +
        t("다른 기기에서는 아직 안 보일 수 있습니다."), big = true)
}

// ── 한 사람의 명부 기록 (옛 앱 editRoster · askPay)
@Composable
private fun RosterEdit(b: JsonObject, m: Crew.Mem, onClose: () -> Unit) {
    val r = remember { Crew.rosterOf(b, m.uid) }
    var cyc by remember { mutableStateOf(r.s("duesCycle") ?: "") }
    var from by remember { mutableStateOf(r.s("duesFrom") ?: "") }
    var visit by remember { mutableStateOf(r.s("visitNote") ?: "") }
    var awayTo by remember { mutableStateOf(r.s("awayTo") ?: "") }
    var awayNote by remember { mutableStateOf(r.s("awayNote") ?: "") }
    var memo by remember { mutableStateOf(r.s("memo") ?: "") }
    var errFrom by remember { mutableStateOf("") }
    var errAway by remember { mutableStateOf("") }
    val nd = Crew.nextDueDate(r.s("duesFrom"), r.s("duesCycle"))
    val paid = objsOf(r["pays"]).size
    val bad = { s: String -> s.isNotEmpty() && !Regex("^\\d{4}-\\d{2}-\\d{2}$").matches(s) }
    // 옛 editRoster openForm — 맨 아래 [취소] [저장]
    val okGo: () -> Unit = okGo@{
            errFrom = if (bad(from.trim())) t("날짜는 2026-08-20 형식으로 입력해 주세요") else ""
            errAway = if (bad(awayTo.trim())) t("날짜는 2026-08-20 형식으로 입력해 주세요") else ""
            if (errFrom.isNotEmpty() || errAway.isNotEmpty()) return@okGo
            val patch = buildJsonObject {
                put("duesAmount", 0)          // ★ 금액은 안 담는다 (옛 값도 여기서 지워진다)
                put("duesCycle", cyc)
                put("duesFrom", from.trim())
                put("visitNote", visit.trim())
                put("awayTo", awayTo.trim())
                put("awayNote", awayNote.trim())
                put("memo", memo.trim())
            }
            val nb = Crew.setRoster(b, m.uid, patch) ?: return@okGo
            Store.saveBoat(nb)
            onClose()
            // 회비를 냈는지 바로 물어본다 — 따로 들어가게 하면 아무도 안 적는다
            if (Crew.duesDue(nb, m.uid)) crewScope.launch {
                if (!Say.ask(I18n.tsub("{name} 님의 회비 납부일이 지났습니다.", mapOf("name" to m.name)) + "\n\n" + t("지금 납부한 것으로 기록할까요?"), t("기록하기"))) return@launch
                Crew.payDues(nb, m.uid)?.let { Store.saveBoat(it) }
            }
    }
    FullPane(m.name, onClose, foot = { FormFoot("저장", okGo, onClose) }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 12.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            FormSub((if (nd != null) I18n.tsub("다음 납부일 {d}", mapOf("d" to nd)) else t("회비 없음")) +
                (if (paid > 0) " · " + I18n.tsub("납부 {n}회", mapOf("n" to paid)) else ""))
            // 옛 openForm pick — 넷이라 펼친다
            FormPick("회비 주기", Crew.DUES.map { Opt(it.v, it.name, it.sub) }, cyc) { cyc = it }
            Spacer(Modifier.height(13.dp))
            FField("회비 시작일", from, { from = it; errFrom = "" }, ph = "2026-01-15", err = errFrom, phRaw = true)
            FField("방문 주기", visit, { visit = it }, ph = "예: 한 달에 한 번, 격주 토요일")
            FField("복귀 예정일", awayTo, { awayTo = it; errAway = "" }, ph = "2026-08-20", err = errAway, phRaw = true)
            FField("부재 사유", awayNote, { awayNote = it }, ph = "예: 출장")
            FField("메모", memo, { memo = it }, ph = "메모", multi = true, rows = 3)
        }
    }
}

// ── 등급 설정 (옛 앱 openRanks · addRankUI)
@Composable
fun RanksScreen(boatId: String, onClose: () -> Unit) {
    val boats by Store.boats.collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    val b = boats.firstOrNull { it.s("id") == boatId }
    val scope = rememberCoroutineScope()
    var open by remember { mutableStateOf<String?>(null) }
    var add by remember { mutableStateOf(false) }
    if (b != null && open != null) {
        RankEdit(boatId, open!!) { open = null }
        return
    }
    FullPane(t("등급 설정"), onClose) {
        if (b == null) return@FullPane
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
            // 옛 openRanks — .mrnone 왼쪽 글 · 등급마다 .fleet(.fname 이름 · 칩 · .fsub 요약 · .fbtns [수정](.minib.blu))
            val lk = lookOf(Store.theme.collectAsState().value)
            Text(t("위에 있을수록 높은 등급입니다. 자신보다 낮은 등급만 수정할 수 있습니다."), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lk),
                modifier = Modifier.padding(top = 26.dp, bottom = 4.dp))   // 옛 .mrnone{margin-top 26}
            Crew.rankList(b).forEach { r ->
                val id = r.s("id") ?: ""
                val n = Crew.memberCount(b, id)
                val own = r.b("owner")
                Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Column(Modifier.weight(1f)) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(r.s("name") ?: "", fontSize = 14.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xDFE8F2, lk), modifier = Modifier.weight(1f, fill = false))
                            if (own) OChip(t("고정"))
                            OChip(I18n.tsub("{n}명", mapOf("n" to n)))
                        }
                        Text(Crew.summary(r), Modifier.padding(top = 3.dp), fontSize = 12.sp, color = OldColor.of(0x8A97A8, lk))
                    }
                    if (((own && Crew.myPos(b) == 0) || (!own && Crew.canTouchRank(b, id))) && !locked)
                        MiniBtn(t("수정"), blu = true) { open = id }
                }
                Box(Modifier.fillMaxWidth().height(1.dp).background(OldColor.of(0x12283E, lk)))
            }
            // 옛 .mrrow.edt{가운데; padding 14px 12px} · .mrbtn.big
            if (!locked) Row(Modifier.fillMaxWidth().padding(vertical = 14.dp), horizontalArrangement = Arrangement.Center) {
                MiniBtn(t("+ 등급 추가"), big = true) { scope.launch { if (needEdit("새 등급을 만듭니다.")) add = true } }
            }
        }
    }
    if (b != null && add) AskText(t("새 등급"), "", t("이름은 배에 맞게 지으세요 (예: 기관장, 갑판원, 낚시꾼)"), t("등급 이름"), t("예: 기관장"), "만들기",
        form = true, check = { if (it.trim().isEmpty()) t("등급 이름을 입력해 주세요") else null }) { v ->
        add = false
        if (v != null) Crew.addRank(b, v)?.let { Store.saveBoat(it) }
    }
}

// ── 등급 이름과 권한 스위치 (옛 앱 editRankUI · renameRankUI · setPermUI · delRankUI)
@Composable
private fun RankEdit(boatId: String, id: String, onClose: () -> Unit) {
    val boats by Store.boats.collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    val b = boats.firstOrNull { it.s("id") == boatId }
    val r = Crew.rankOf(b, id)
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    var name by remember(id) { mutableStateOf(r?.s("name") ?: "") }
    FullPane(r?.s("name") ?: "", onClose) {
        if (b == null || r == null) return@FullPane
        val own = r.b("owner")
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            // 옛 .mrrow — .mrlbl 「등급 이름」 · 편집 중이면 칸, 보기 전용이면 b.mrv (#mrPanel.full 카드 줄)
            MrRow(t("등급 이름")) {
                MrInput(name, { name = it }, Modifier.weight(1f), edit = !locked)
                if (!locked && name.trim() != (r.s("name") ?: "") && name.isNotBlank()) PlainButton({
                    scope.launch {
                        if (!needEdit("등급 이름을 바꿉니다.")) return@launch
                        Crew.renameRank(b, id, name)?.let { Store.saveBoat(it) }
                    }
                }) { Text(t("저장")) }
            }
            // 옛 .mrnone 왼쪽(12.5 · #7C93A8 · 줄 1.7) — 단계 이름은 <b>
            val nc = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value))
            if (own) Text(t("선주 등급입니다. 이름만 바꿀 수 있고 권한은 낮출 수 없습니다."), fontSize = 12.5.sp, lineHeight = 21.sp, color = nc)
            else Text(androidx.compose.ui.text.buildAnnotatedString {
                append(t("이 등급의 구성원이 각 화면에서 할 수 있는 일입니다.") + "\n")
                Crew.LEVELS.forEachIndexed { i, l ->
                    if (i > 0) append(" · ")
                    pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append(t(l.name)); pop(); append(" " + t(l.sub))
                }
                append("\n" + t("오른쪽 권한은 왼쪽 권한을 모두 포함합니다. 「쓰기」 권한이 있으면 보기도 가능합니다."))
            }, fontSize = 12.5.sp, lineHeight = 21.sp, color = nc)
            Crew.PERMS.forEach { (k, n) ->
                val cur = Perm.permOf(r, k)
                // 옛 editRankUI — .permrow · .permname · 오른쪽 .permbtns.lkro 에 단계 .permb (선주 등급이면 disabled)
                PermRow(t(n), "") {
                        Crew.LEVELS.forEach { l ->
                            // 옛 .lkro — 보기 전용이면 고른 것 하나만 글자로 남긴다
                            if (locked) { if (l.v == cur) Text(t(l.name), fontSize = 12.sp, modifier = Modifier.padding(horizontal = 6.dp)); return@forEach }
                            PermB(t(l.name), l.v == cur, enabled = !own) {
                                if (!(own || locked || l.v == cur)) scope.launch {
                                    if (!needEdit("등급의 권한을 바꿉니다.")) return@launch
                                    Crew.setPerm(b, id, k, l.v)?.let { Store.saveBoat(it) }
                                }
                            }
                        }
                }
            }
            if (!own && !locked) PlainButton({
                scope.launch {
                    if (!needEdit("등급을 삭제합니다.")) return@launch
                    val cnt = Crew.memberCount(b, id)
                    if (!Say.ask(I18n.tsub("'{name}' 등급을 지울까요?", mapOf("name" to (r.s("name") ?: ""))) +
                            (if (cnt > 0) "\n\n" + I18n.tsub("이 등급의 {n}명은 가장 낮은 등급으로 변경됩니다.", mapOf("n" to cnt)) else ""), t("삭제"), warn = true)) return@launch
                    val nb = Crew.delRank(b, id) ?: return@launch
                    Store.saveBoat(nb)
                    onClose()
                }
            }, Modifier.padding(vertical = 14.dp).align(Alignment.CenterHorizontally)) { Text(t("이 등급 삭제")) }   // 옛 .mrrow.edt{가운데} · .mrbtn
        }
    }
}

// ── 참여 신청 (옛 앱 openJoinReqs · approveJoin · rejectJoin)
@Composable
fun JoinReqsScreen(boatId: String, onClose: () -> Unit) {
    val boats by Store.boats.collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    val b = boats.firstOrNull { it.s("id") == boatId }
    val scope = rememberCoroutineScope()
    var list by remember { mutableStateOf<List<JsonObject>?>(null) }
    var err by remember { mutableStateOf("") }
    var ver by remember { mutableStateOf(0) }
    var take by remember { mutableStateOf<JsonObject?>(null) }
    LaunchedEffect(boatId, ver) {
        try {
            list = Crew.pending(boatId)
            err = ""
        } catch (e: Exception) {
            err = t("신청을 불러오지 못했습니다: ") + (e.message ?: e.toString())
            list = emptyList()
        }
    }
    FullPane(t("참여 신청"), onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp)) {   // 옛 #mrPanel 안 여백 14px 20px
            val l = list
            val lk = lookOf(Store.theme.collectAsState().value)
            when {
                l == null -> NoneText(t("불러오는 중…"))
                err.isNotEmpty() -> NoneText(err)
                l.isEmpty() -> NoneText(t("받은 참여 신청이 없습니다"))
                // 옛 .fleet — 가로 줄(사이 8 · 안 11 12 · 아래 선 #12283e): .fmain(.fname 14.5 700 #dfe8f2 + .chip 「·uid 끝 6자」 ·
                //   .postbody(안 6 0 · 14.5 · 줄 1.7) · .fsub 12 #8a97a8 위 3) | .fbtns.edt(사이 6 · 잠금이면 감춤) [수락](.minib.blu) [거절](.minib.red)
                else -> l.forEach { v ->
                    Row(Modifier.fillMaxWidth().drawBehind { drawRect(OldColor.of(0x12283E, lk), topLeft = androidx.compose.ui.geometry.Offset(0f, size.height - 1.dp.toPx()), size = androidx.compose.ui.geometry.Size(size.width, 1.dp.toPx())) }
                        .padding(horizontal = 12.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Column(Modifier.weight(1f)) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Text(v.s("name")?.ifEmpty { null } ?: t("이름 미등록"), fontSize = 14.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xDFE8F2, lk))
                                (v.s("uid") ?: "").ifEmpty { null }?.let { OChip("·" + it.takeLast(6)) }      // 옛 uidTail
                            }
                            v.s("msg")?.ifEmpty { null }?.let { Text(it, Modifier.padding(vertical = 6.dp), fontSize = 14.5.sp, lineHeight = 24.65.sp, color = OldColor.of(0xDFE8F2, lk)) }
                            Text((v.s("ts") ?: "").take(10), Modifier.padding(top = 3.dp), fontSize = 12.sp, color = OldColor.of(0x8A97A8, lk))
                        }
                        if (!locked) Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            MiniBtn(t("수락"), blu = true) {
                                scope.launch {
                                    if (b == null || !Perm.can(b, "members", "write")) return@launch
                                    if (needEdit("참여 신청을 받습니다.")) take = v
                                }
                            }
                            MiniBtn(t("거절"), red = true) {
                                scope.launch {
                                    if (!Say.ask(t("이 신청을 거절할까요?"), t("거절하기"), warn = true)) return@launch
                                    runCatching { Crew.close(v.s("id") ?: "", "rejected") }
                                    ver++
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    val v = take
    if (b != null && v != null) {
        val opts = rankOpts(b)
        // 옛 approveJoin openForm — sub 「어떤 권한으로 받을까요?」 · 「등급」(.fopt) · 맨 아래 [취소] [수락]
        PickPane(v.s("name")?.ifEmpty { null } ?: t("참여 신청"), "등급", opts, opts.lastOrNull()?.v ?: "", okText = "수락", sub = "어떤 권한으로 받을까요?") { role ->
            take = null
            if (role != null) {
                val nm = v.s("name") ?: ""
                scope.launch {
                    // ★ 옛 approveJoin — 클라우드에 올라간 것을 확인하고 알린다
                    val ok = Store.saveBoatNow(Crew.admit(b, v.s("uid") ?: "", role, nm))
                    runCatching { Crew.close(v.s("id") ?: "") }
                    ver++
                    val who = nm.ifEmpty { t("이분") }
                    if (ok) Say.tell(I18n.tsub("{name} 님이 구성원으로 등록되었습니다", mapOf("name" to who)), kind = "good")
                    else Say.tell(I18n.tsub("{name} 님의 가입을 이 기기에서만 승인했습니다.", mapOf("name" to who)) + "\n\n" +
                        t("다만 클라우드에 올리지 못했습니다. 인터넷에 연결되면 다시 올립니다.\n") + t("그때까지 다른 기기에서는 안 보일 수 있습니다."), big = true)
                }
            }
        }
    }
}

// ── 배 정보 화면의 참여 코드 · 신청 받기 · 함께 관리 (옛 앱 openBoat('info') · copyJoinCode · toggleOpenJoin · memberBlock · editMember)
@Composable
fun CrewInfoRows(b: JsonObject) {
    val ctx = LocalContext.current
    val locked by Store.locked.collectAsState()
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    var who by remember { mutableStateOf<Crew.Mem?>(null) }
    val id = b.s("id") ?: ""
    // 옛 .mrrow 카드 — 참여 코드 b.mrv(15 · 450 · th · 글자 사이 1) · [복사](.minib.blu)
    MrRow(t("참여 코드")) {
        Text(id, Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), letterSpacing = 1.sp, color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))
        MiniBtn(t("복사"), blu = true) {
            val ok = runCatching {
                (ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("code", id))
            }.isSuccess
            if (ok) Say.tell(t("참여 코드를 복사했습니다.\n\n") + id, kind = "good") else Say.tell(t("참여 코드\n\n") + id)
        }   /* 옛 .minib.blu */
    }
    val open = b["openJoin"]?.let { (it as? JsonPrimitive)?.booleanOrNull } != false
    MrRow(t("신청 받기")) {
        Text(t(if (open) "받는 중" else "받지 않음"), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x8098AD, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrm
        if (Perm.can(b, "members", "write") && !locked) MiniBtn(t(if (open) "닫기" else "열기"), blu = !open, grn = open, onClick = {
            scope.launch {
                if (!needEdit("참여 신청 받기를 켜거나 끕니다.")) return@launch
                Store.saveBoat(JsonObject(b + ("openJoin" to JsonPrimitive(!open))))
            }
        })   // 옛 .minib.edt grn(받는 중) / blu
    }
    Text(Rich.safe(t("함께 관리할 사람에게 참여 코드를 알려 주세요.") + "\n" + t("그 사람이 <b>메뉴 › 계류장 › 참여 코드로 신청</b>에서 코드를 입력하면 신청이 들어옵니다.") +
        "\n" + t("신청을 받지 않으려면 위에서 닫아 두세요.")), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 왼쪽
    // 함께 관리 (옛 앱 memberBlock) — .mrrow 「함께 관리」 n명 · 사람마다 .fleet(.fname 이름 · 칩) · [등급](.minib.blu)
    if (Me.uid().isEmpty()) {
        Text(t("로그인하면 다른 사람과 함께 관리할 수 있습니다."), fontSize = 12.5.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))
        return
    }
    val rows = Crew.rows(b)
    MrRow(t("함께 관리")) {
        Text(I18n.tsub("{n}명", mapOf("n" to rows.size)), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x8098AD, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrm
    }
    rows.forEach { m ->
        Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(m.name, fontSize = 14.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xDFE8F2, lookOf(Store.theme.collectAsState().value)))
            if (m.me) OChip(t("나"))
            OChip(m.rankName)
            Spacer(Modifier.weight(1f))
            if (Crew.canTouchMember(b, m.uid) && !locked) MiniBtn(t("등급"), blu = true, onClick = {   // 옛 .fbtns .minib.blu
                scope.launch {
                    // 옛 editMember — 이 사람을 건드릴 수 있나 → 보기 전용 → 줄 등급
                    if (!Crew.canTouchMember(b, m.uid)) { Say.tell(t("이 사람의 등급은 바꿀 수 없습니다")); return@launch }
                    if (!needEdit("이 사람의 등급을 변경합니다.")) return@launch
                    if (Crew.lower(b).isEmpty()) Say.tell(t("부여할 수 있는 등급이 없습니다")) else who = m
                }
            })
        }
    }
    who?.let { m -> MemberEdit(b, m) { who = null } }
}

// 권한 바꾸기 · 내보내기 (옛 앱 editMember)
@Composable
private fun MemberEdit(b: JsonObject, m: Crew.Mem, onClose: () -> Unit) {
    var role by remember { mutableStateOf(m.rankId) }
    val delGo: () -> Unit = {
        crewScope.launch {
            if (!Say.ask(I18n.tsub("'{name}' 을(를) 이 배에서 내보낼까요?", mapOf("name" to m.name)) + "\n\n" +
                    t("상대방은 더 이상 이 배의 기록을 볼 수 없습니다."), t("내보내기"), warn = true)) return@launch
            Crew.removeMember(b, m.uid)?.let { Store.saveBoat(it) }
            onClose()
        }
    }
    // 옛 editMember openForm — sub 「이 사람의 등급」 · 「등급」(.fopt, 칸 하나라 펼친다) · 맨 아래 [내보내기] [취소] [저장]
    FullPane(m.name, onClose, foot = { FormFoot("저장", { Crew.assignRank(b, m.uid, role)?.let { Store.saveBoat(it) }; onClose() }, onClose,
        delText = "내보내기", onDel = delGo) }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            FormSub("이 사람의 등급")
            FoptPick("등급", rankOpts(b), role) { role = it }
        }
    }
}

// ── 참여 코드로 신청 (옛 앱 joinByCode) — 둘러보기에 안 올라온 배에 들어갈 때 쓴다
@Composable
fun JoinByCode(onClose: () -> Unit) {
    val boats by Store.boats.collectAsState(initial = emptyList())
    var code by remember { mutableStateOf("") }
    var msg by remember { mutableStateOf("") }
    var errCode by remember { mutableStateOf("") }
    var errMsg by remember { mutableStateOf("") }
    // 옛 openForm — 맨 아래 [취소] [신청]
    val okGo: () -> Unit = okGo@{
            val c = code.trim()
            val m = msg.trim()
            if (c.isEmpty()) {
                errCode = t("참여 코드를 입력해 주세요")
                return@okGo
            }
            if (boats.any { it.s("id") == c }) {
                Say.tell(t("이미 이 배의 구성원입니다"))
                return@okGo
            }
            if (m.isEmpty()) {
                errMsg = t("메시지를 입력해 주세요. 선주가 보고 승인 여부를 결정합니다.")
                return@okGo
            }
            onClose()
            crewScope.launch {
                try {
                    Invite.request(c, m)
                    Say.tell(t("신청했습니다.") + "\n\n" + t("선주가 승인하면 배 목록에 나타납니다."), kind = "good")
                } catch (e: Exception) {
                    Say.tell(t("신청하지 못했습니다") + ": " + (e.message ?: e.toString()), kind = "bad")
                }
            }
    }
    FullPane(t("참여 코드로 신청"), onClose, foot = { FormFoot("신청", okGo, onClose) }) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 36.dp, vertical = 12.dp)) {   // 옛 .formBox 안 20 + #formBody 안 16
            FormSub("「배 둘러보기」에 없는 배는 선주에게 받은 참여 코드로 신청합니다")
            FField("참여 코드", code, { code = it; errCode = "" }, ph = "b1723…", err = errCode, phRaw = true)
            FField("선장님께 한마디", msg, { msg = it; errMsg = "" }, ph = "누구인지, 어떻게 알게 되었는지 입력해 주세요", multi = true, rows = 4, err = errMsg)
        }
    }
}
