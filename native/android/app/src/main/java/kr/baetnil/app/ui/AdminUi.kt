package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.data.Json
import kr.baetnil.app.t

/*
 * 운영자 화면 — 옛 앱 ADMIN_TABS · openAdmin · setAdminTab · adminReports · adminReportBox · adminReportDone · adminUnhide · adminDel ·
 *   adminBoats · adminBoatHide · adminBoatDel · adminPeople · peopleMerge · personFilter · openPerson · personPerm · personAppoint ·
 *   personRemove · personBan · personUnban · adminAdmins · adminAdd · adminGuard · banGuard · boatModGuard · roleChip · adminFeat · setFeat 그대로.
 * ★ 운영자가 아니면 화면 자체를 열지 않는다. 갈래는 권한이 있는 것만 보인다.
 * ★ 이 화면에서 바꾸는 것은 서버 규칙이 다시 막는다. 여기서 통과시켜도 권한이 없으면 서버가 거절한다.
 * ★ 이메일은 보여 주지 않는다 — 사람은 이름과 회원번호 끝자리(uidTail)로 가른다.
 */
private val adminScope = MainScope()

// 옛 앱 ADMIN_TABS — (k, 이름, 필요한 권한)
private val ADMIN_TABS = listOf(
    Triple("support", "고객센터", ""), Triple("reports", "신고된 글", "postDel"), Triple("boats", "배", "boatMod"),
    // ★ 「사람」 은 무엇의 목록인지가 안 드러난다. 앱이 이미 「회원」 을 쓴다
    Triple("people", "회원", ""), Triple("admins", "운영자", "admin"), Triple("feat", "기능 잠금", "admin"))

// 화면 안에서 다른 화면을 여는 문
private class AGo(val person: (String) -> Unit, val talk: (JsonObject) -> Unit, val boat: (String) -> Unit, val reload: () -> Unit)

@Composable
fun AdminScreen(onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val adm by News.admin.collectAsState()
    if (adm == null || !News.isAdmin(null) || News.amSeriesOnly()) {
        LaunchedEffect(Unit) { Say.tell(t("운영자만 볼 수 있습니다")); onClose() }
        return
    }
    var person by remember { mutableStateOf<String?>(null) }
    var talk by remember { mutableStateOf<JsonObject?>(null) }
    var boat by remember { mutableStateOf<String?>(null) }
    var ver by remember { mutableIntStateOf(0) }
    person?.let { PersonScreen(it) { person = null; ver++ }; return }
    talk?.let { TalkOpen(it, onClose = { talk = null; ver++ }, onEdit = {}); return }
    boat?.let { BoatPage(BoatOpen(it)) { boat = null }; return }
    val go = AGo({ person = it }, { talk = it }, { boat = it }, { ver++ })
    val tabs = ADMIN_TABS.filter { it.third.isEmpty() || News.isAdmin(it.third) }
    var tab by rememberSaveable { mutableStateOf("") }
    if (tabs.none { it.first == tab }) tab = tabs.firstOrNull()?.first ?: "people"
    FullPane(t("운영자"), onClose) {
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            tabs.forEach { (k, n, _) -> OldFilter(tab == k, { tab = k }, { Text(t(n)) }) }
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 40.dp)) {
            key(tab, ver) {
                when (tab) {
                    "support" -> AdminSupport(go)
                    "reports" -> AdminReports(go)
                    "boats" -> AdminBoats(go)
                    "people" -> AdminPeople(go)
                    "admins" -> AdminAdmins(go)
                    "feat" -> AdminFeat()
                }
            }
        }
    }
}

// 받아 오는 동안 · 못 받았을 때 (옛 앱 「불러오는 중…」 · 「불러오지 못했습니다.」)
@Composable
private fun <T> Load(load: suspend () -> T, body: @Composable (T) -> Unit) {
    var st by remember { mutableStateOf<Result<T>?>(null) }
    LaunchedEffect(Unit) { st = runCatching { load() } }
    val r = st
    when {
        r == null -> NoneText(t("불러오는 중…"))
        r.isFailure -> NoneText(t("불러오지 못했습니다.") + "\n\n" + (r.exceptionOrNull()?.message ?: ""))
        else -> body(r.getOrThrow())
    }
}
@Composable
private fun ALbl(s: String) = Text(s, Modifier.padding(start = 16.dp, end = 16.dp, top = 18.dp, bottom = 6.dp),
    fontSize = 12.5.sp, fontWeight = FontWeight.Bold, color = LocalSem.current.muted)
@Composable
private fun ANote(s: String) = Text(s, Modifier.padding(horizontal = 16.dp, vertical = 8.dp), fontSize = 13.sp, color = LocalSem.current.muted)
// 한 줄 (옛 앱 .fleet)
@Composable
private fun ARow(onClick: (() -> Unit)? = null, body: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxWidth().then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
        .padding(horizontal = 16.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp), content = body)
    HorizontalDivider(color = LocalSem.current.line)
}
@Composable
private fun AName(s: String, chips: @Composable RowScope.() -> Unit = {}) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        chips()
        Text(s, fontWeight = FontWeight.SemiBold)
    }
}
@Composable
private fun ASub(s: String) { if (s.isNotEmpty()) Text(s, fontSize = 12.5.sp, color = LocalSem.current.muted) }
@Composable
private fun AChips(body: @Composable RowScope.() -> Unit) =
    Row(Modifier.horizontalScroll(rememberScrollState()).padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), content = body)
@Composable
private fun AChip(s: String, on: Boolean = false, f: () -> Unit) = OldFilter(on, f, { Text(s) })

private fun fail(head: String, e: Throwable) = Say.tell(t(head) + (e.message ?: e.toString()), kind = "bad")
private fun JsonObject.b(k: String) = (this[k] as? JsonPrimitive)?.booleanOrNull == true

// 최고 관리자 — 이 앱의 주인. 앱으로는 누구도 권한을 바꾸거나 해임할 수 없다 (옛 앱 isOwnerAdmin · roleChip)
private fun isOwner(a: JsonObject?) = a?.b("owner") == true
@Composable
private fun RoleChip(a: JsonObject?) {
    if (a == null) return
    OChip(if (isOwner(a)) t("최고 관리자") else if (News.permOnlySeries(a["perms"] as? JsonObject)) t("연재자") else t("운영자"))
}
private fun myUid(): String = News.admin.value?.s("uid") ?: (runCatching { Auth.user()?.uid }.getOrNull() ?: "")
private fun isMe(uid: String) = myUid().isNotEmpty() && uid == myUid()

// ★ 운영자 문서를 손대기 전 검사 — 반드시 여기 한 곳만 고친다 (옛 앱 adminGuard)
//   막을 것: 최고 관리자 · 잠김(마지막 임명 권한자가 자기 권한을 끄거나 자기를 해임) · 누구인지 모르는 상태
private fun adminGuard(uid: String, a: JsonObject?, what: String, key: String = "", on: Boolean = true): String {
    if (!News.isAdmin("admin")) return "운영자를 지정하거나 해제할 권한이 없습니다"
    if (myUid().isEmpty()) return "로그인 정보를 확인하지 못했습니다.\n\n앱을 다시 켜고 시도해 주세요."
    if (isOwner(a)) return "최고 관리자는 앱에서 변경할 수 없습니다.\n\n이 앱의 소유자이므로 권한을 변경하거나 지정을 해제할 수 없습니다."
    if (what == "remove" && isMe(uid))
        return "본인의 운영자 지정은 직접 해제할 수 없습니다.\n\n운영자를 지정할 수 있는 사람이 아무도 없게 되는 것을 막기 위해서입니다.\n다른 분에게 지정 권한을 준 뒤 그분이 해제해 주셔야 합니다."
    if (what == "perm" && key == "admin" && !on && isMe(uid))
        return "본인의 지정 권한은 직접 끌 수 없습니다.\n\n끄면 운영자를 지정할 수 있는 사람이 없어 되돌릴 수 없습니다.\n다른 분에게 지정 권한을 준 뒤 그분이 꺼 주셔야 합니다."
    return ""
}
// 사람을 막기 전 검사 (옛 앱 banGuard)
private fun banGuard(uid: String, a: JsonObject?): String {
    if (!News.isAdmin("userBan")) return "사용자를 차단할 권한이 없습니다"
    if (myUid().isEmpty()) return "로그인 정보를 확인하지 못했습니다.\n\n앱을 다시 켜고 시도해 주세요."
    if (isOwner(a)) return "최고 관리자는 차단할 수 없습니다.\n\n이 앱의 소유자입니다."
    if (isMe(uid)) return "본인은 차단할 수 없습니다."
    return ""
}

// ── 고객센터 받은 글 (옛 앱 adminSupport · supportDone · SUPPORT_KINDS)
private val SUPPORT_KINDS = listOf("bug" to "오류 신고", "idea" to "건의", "ask" to "질문하기", "etc" to "그 밖", "series" to "연재자 신청", "mail" to "메일")
@Composable
private fun AdminSupport(go: AGo) {
    var supTab by rememberSaveable { mutableStateOf("new") }
    Load({ runCatching { Adm.support() }.getOrDefault(emptyList()) }) { all ->
        if (all.isEmpty()) { NoneText(t("받은 메시지가 없습니다")); return@Load }
        val nNew = all.count { !it.b("done") }
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            AChip(t("새 항목") + " " + nNew, supTab == "new") { supTab = "new" }
            AChip(t("확인함") + " " + (all.size - nNew), supTab == "done") { supTab = "done" }
            AChip(t("전체") + " " + all.size, supTab == "all") { supTab = "all" }
        }
        // 안 읽은 것이 먼저, 그 다음 최근 순
        val rows = all.filter { if (supTab == "all") true else if (supTab == "new") !it.b("done") else it.b("done") }
            .sortedWith(compareBy<JsonObject> { if (it.b("done")) 1 else 0 }.thenByDescending { it.s("ts") ?: "" })
        if (rows.isEmpty()) NoneText(if (supTab == "new") t("새로 들어온 것이 없습니다") else t("확인한 항목이 없습니다"))
        rows.forEach { x -> SupRow(go, x) }
    }
}
@Composable
private fun SupRow(go: AGo, s: JsonObject) {
    val ctx = androidx.compose.ui.platform.LocalContext.current
    var open by remember { mutableStateOf(false) }
    val kind = s.s("kind") ?: ""
    val sr = kind == "series"     // 연재자 신청은 답장이 아니라 '권한을 켜 주는 일' 이라 눈에 띄게 둔다
    val done = s.b("done")
    val text = s.s("text") ?: ""
    // ★ 본문은 접어 둔다. 메일은 길다 — 빈 줄이 수십 개면 보여 줄 때만 줄인다 (저장된 글은 그대로)
    val full = text.split("\n").joinToString("\n") { l -> if (Regex("^[\\s|\u00a0\u200b\u200c\u200d\ufeff]*$").matches(l)) "" else l.trimEnd() }
        .replace(Regex("\n{3,}"), "\n\n").trim()
    val short = full.length <= 160 && full.split("\n").size <= 3
    val shown = if (short || open) full else full.take(160).replace(Regex("\\s+\\S*$"), "") + "…"
    ARow {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (done) OChip(t("확인함")) else OChip(t("새 글@@문의"), "notice")
            OChip(t(SUPPORT_KINDS.firstOrNull { it.first == kind }?.second ?: "문의"), if (sr) "notice" else "")
            Text(text.take(40), fontWeight = FontWeight.SemiBold, maxLines = 1)
        }
        ASub(listOf(s.s("byName") ?: "", s.s("email") ?: "", (s.s("ts") ?: "").take(16).replace("T", " ")).filter { it.isNotEmpty() }.joinToString(" · "))
        s.s("info")?.takeIf { it.isNotEmpty() }?.let { ASub(it) }
        Text(shown, fontSize = 14.sp, modifier = Modifier.padding(vertical = 6.dp))
        if (!short) AChip(if (open) t("접기") else t("자세히")) { open = !open }
        if (sr && !s.s("by").isNullOrEmpty())
            ANote(I18n.t("허용하려면 <b>[보낸 사람]</b> → <b>연재 글 올리기</b>를 켜 주세요. 연재자는 운영자가 아니므로 운영자 화면은 열리지 않습니다.").replace(Regex("</?b>"), ""))
        AChips {
            val by = s.s("by") ?: ""
            if (by.isNotEmpty() && kind != "mail") AChip(t("보낸 사람"), sr) { go.person(by) }
            AChip(if (done) t("읽지 않음으로 표시") else t("확인함"), done) { supportDone(s.s("id") ?: "", !done, go) }
            s.s("email")?.takeIf { it.isNotEmpty() }?.let { em ->
                AChip(t("답장")) {
                    val sub = android.net.Uri.encode("Re: " + text.split("\n").first().take(60))
                    runCatching { ctx.startActivity(android.content.Intent(android.content.Intent.ACTION_SENDTO, android.net.Uri.parse("mailto:$em?subject=$sub"))) }
                }
            }
        }
    }
}
private fun supportDone(id: String, on: Boolean, go: AGo) {
    if (!News.isAdmin(null)) { Say.tell(t("운영자만 할 수 있습니다")); return }
    adminScope.launch { runCatching { Adm.supportEdit(id, mapOf("done" to on)) }.onSuccess { kr.baetnil.app.data.News.supBadgeCheck(); go.reload() }.onFailure { fail("변경하지 못했습니다.\n\n", it) } }
}

// ── 신고된 글 (옛 앱 adminReports · adminReportBox)
//   ★ 5.18 — 신고함(reports). 배 신고와 배 게시판 글 신고가 여기로 온다.
@Composable
private fun AdminReports(go: AGo) {
    Load({ Pair(runCatching { Adm.reports() }, runCatching { Talk.list(false, "ts").rows }.getOrDefault(emptyList())) }) { (rr, list) ->
        val kindName = mapOf("boat" to t("배"), "boatPost" to t("배 게시판 글"))
        val reps = rr.getOrNull()
        if (reps == null) {
            ALbl(t("신고 관리"))
            NoneText(t("불러오지 못했습니다."))
        } else {
            val rows = reps.sortedWith(compareBy<JsonObject> { if (it.s("status") == "done") 1 else 0 }.thenByDescending { it.s("ts") ?: "" })
            ALbl(I18n.tsub("신고 관리 · 미처리 {n}건", mapOf("n" to rows.count { it.s("status") != "done" })))
            if (rows.isEmpty()) NoneText(t("신고가 없습니다"))
            rows.forEach { x ->
                val done = x.s("status") == "done"
                val r = Report.REASONS.firstOrNull { it.v == x.s("reason") }
                val sn = x["snap"] as? JsonObject
                ARow {
                    AName(listOfNotNull(kindName[x.s("kind")] ?: x.s("kind"), x.s("boatName")?.takeIf { it.isNotEmpty() }).joinToString(" · ")) {
                        if (done) OChip(t("처리 완료")) else OChip(t("미처리"), "notice")
                    }
                    ASub(listOf(r?.let { t(it.name) } ?: (x.s("reason") ?: ""), ((x.s("byName") ?: "") + " " + Adm.uidTail(x.s("by"))).trim(),
                        (x.s("ts") ?: "").take(10)).filter { it.isNotEmpty() }.joinToString(" · "))
                    x.s("note")?.takeIf { it.isNotEmpty() }?.let { Text(it, fontSize = 14.sp) }
                    if (sn != null) Column(Modifier.fillMaxWidth().background(LocalSem.current.line, RoundedCornerShape(8.dp)).padding(10.dp)) {
                        Text(sn.s("title") ?: "", fontWeight = FontWeight.Bold)
                        ASub(((sn.s("byName") ?: "") + " " + Adm.uidTail(sn.s("by"))).trim())
                        Text(sn.s("body") ?: "", fontSize = 13.sp)
                    }
                    AChips {
                        if (x.s("kind") == "boat") AChip(t("배 보기")) { go.boat(x.s("target") ?: "") }
                        sn?.s("by")?.takeIf { it.isNotEmpty() }?.let { u -> AChip(t("작성자")) { go.person(u) } }
                        AChip(if (done) t("처리 취소") else t("처리 완료@@단추"), done) {
                            adminScope.launch { runCatching { Adm.reportDone(x.s("id") ?: "", !done) }.onSuccess { go.reload() }.onFailure { fail("변경하지 못했습니다.\n\n", it) } }
                        }
                    }
                }
            }
        }
        ALbl(t("커뮤니티 글"))
        val flagged = list.filter { Talk.isHidden(it) || (it.n("reportN") ?: 0.0) > 0 }.sortedByDescending { it.n("reportN") ?: 0.0 }
        if (flagged.isEmpty()) NoneText(t("신고된 글이 없습니다"))
        flagged.forEach { p ->
            // 같은 사유가 여러 번이면 「광고·도배 3건」 처럼 묶는다
            val cnt = LinkedHashMap<String, Int>()
            (p["reports"] as? JsonObject)?.values?.forEach { v ->
                val raw = (v as? JsonPrimitive)?.contentOrNull ?: ""
                val nm = Report.REASONS.firstOrNull { it.v == raw }?.name ?: raw
                cnt[nm] = (cnt[nm] ?: 0) + 1
            }
            val why = cnt.map { (k, n) -> if (n > 1) t(k) + " " + I18n.tsub("{n}건", mapOf("n" to n)) else t(k) }
            ARow {
                AName(p.s("title")?.takeIf { it.isNotEmpty() } ?: t("(제목 없음)")) { if (Talk.isHidden(p)) OChip(t("숨김"), "notice") }
                ASub(listOfNotNull(Talk.whoName(p), p.s("boatName")?.takeIf { it.isNotEmpty() },
                    I18n.tsub("신고 {n}건", mapOf("n" to (p.n("reportN") ?: 0.0).toInt())), why.joinToString(", ").takeIf { it.isNotEmpty() }).joinToString(" · "))
                AChips {
                    AChip(t("글 보기")) { go.talk(p) }
                    p.s("by")?.takeIf { it.isNotEmpty() }?.let { u -> AChip(t("작성자")) { go.person(u) } }
                    if (Talk.isHidden(p)) AChip(t("숨김 해제")) { unhide(p.s("id") ?: "", go) }
                    AChip(t("삭제")) { delTalk(p.s("id") ?: "", go) }
                }
            }
        }
    }
}
// 신고가 잘못된 것이면 숨김을 푼다 (옛 앱 adminUnhide)
private fun unhide(id: String, go: AGo) {
    if (!News.isAdmin("postDel")) { Say.tell(t("글을 관리할 권한이 없습니다")); return }
    adminScope.launch {
        if (!Say.ask(t("이 글의 숨김을 해제할까요?\n\n목록에 다시 표시됩니다."), ok = t("숨김 해제"))) return@launch
        runCatching { Talk.edit(id, buildJsonObject { put("hidden", false); put("reports", JsonObject(emptyMap())); put("reportN", 0) }) }
            .onSuccess { go.reload() }.onFailure { fail("변경하지 못했습니다.\n\n", it) }
    }
}
private fun delTalk(id: String, go: AGo) {
    if (!News.isAdmin("postDel")) { Say.tell(t("글을 지울 권한이 없습니다")); return }
    adminScope.launch {
        if (!Say.ask(t("이 글을 삭제할까요?\n\n되돌릴 수 없습니다."), ok = t("삭제"), warn = true)) return@launch
        runCatching { Talk.del(id) }.onSuccess { go.reload() }.onFailure { fail("삭제하지 못했습니다.\n\n", it) }
    }
}

// ── 배 — 둘러보기에 올라온 공개 자료만 다룬다 (옛 앱 adminBoats)
//    ★ 배 안의 물품·정비 기록에는 운영자도 손대지 못한다 (규칙에서 막혀 있다).
@Composable
private fun AdminBoats(go: AGo) {
    Load({
        val pub = runCatching { Pub.list(false) }.getOrDefault(emptyList()) + runCatching { Pub.list(true) }.getOrDefault(emptyList())
        Pair(pub, runCatching { Adm.boatIndex() }.getOrNull())
    }) { (pub, idx) ->
        ALbl(t("공개된 배"))
        if (pub.isEmpty()) NoneText(t("공개된 배가 없습니다"))
        else ANote(t("숨기면 둘러보기에 표시되지 않습니다. 배 주인의 물품·정비 기록은 그대로 유지됩니다."))
        pub.forEach { x ->
            val id = x.s("id") ?: ""
            val hid = x.b("adminHidden")
            ARow {
                AName(x.s("name")?.takeIf { it.isNotEmpty() } ?: t("이름 없음")) {
                    if (hid) OChip(t("숨김"), "notice")
                }
                AChips {
                    OChip(t(x.s("typeName") ?: ""))
                    if (x.b("biz")) OChip(t("영업"), "notice")
                }
                ASub(listOf(x.s("port"), x.s("maker"), x.s("model")).filter { !it.isNullOrEmpty() }.joinToString(" · "))
                AChips {
                    AChip(t("보기")) { go.boat(id) }
                    AChip(if (hid) t("다시 올리기") else t("숨기기"), hid) { boatHide(id, x.s("name"), !hid, go) }
                    x.s("owner")?.takeIf { it.isNotEmpty() }?.let { u -> AChip(t("선주")) { go.person(u) } }
                    AChip(t("공개 자료 삭제")) { boatDel(id, x.s("name"), go) }
                }
            }
        }
        // ★ 5.18 — 공개하지 않은 배도 있다는 것은 보인다 (사장님 2026-09-27). 기록은 규칙으로 막혀 있어 운영자도 못 연다.
        val pubIds = pub.map { it.s("id") ?: "" }.toSet()
        val priv = (idx ?: emptyList()).filter { (it.s("id") ?: "") !in pubIds }
            .sortedByDescending { it.s("createdAt") ?: it.s("updatedAt") ?: "" }
        ALbl(I18n.tsub("비공개 배 {n}척", mapOf("n" to priv.size)))
        ANote(t("이름·선종·선주·인원·만든 날만 보입니다. 배의 기록은 운영자도 볼 수 없습니다.") + "\n" + t("구성원이 게시판 글을 신고하면 그 글만 「신고된 글」에 표시됩니다."))
        if (idx == null) NoneText(t("불러오지 못했습니다."))
        priv.forEach { x ->
            ARow {
                AName(x.s("name")?.takeIf { it.isNotEmpty() } ?: t("이름 없음"))
                AChips { OChip(t(Store.BOAT_TYPES[x.s("type") ?: ""] ?: "")) }
                ASub(listOf(((x.s("ownerName")?.takeIf { it.isNotEmpty() } ?: t("이름 미등록")) + " " + Adm.uidTail(x.s("owner"))).trim(),
                    I18n.tsub("{n}명", mapOf("n" to (x.n("memberN") ?: 0.0).toInt().toString())),
                    (x.s("createdAt") ?: x.s("updatedAt") ?: "").take(10)).filter { it.isNotEmpty() }.joinToString(" · "))
                x.s("owner")?.takeIf { it.isNotEmpty() }?.let { u -> AChips { AChip(t("선주")) { go.person(u) } } }
            }
        }
    }
}
private fun boatHide(id: String, name: String?, on: Boolean, go: AGo) {
    if (!News.isAdmin("boatMod")) { Say.tell(t("배를 숨기거나 삭제할 권한이 없습니다")); return }
    adminScope.launch {
        if (on && !Say.ask(I18n.tsub("{name}을(를) 둘러보기에서 숨길까요?", mapOf("name" to (name?.takeIf { it.isNotEmpty() } ?: t("이 배")))) + "\n\n" +
                t("배 주인의 기록은 그대로입니다. 다시 올릴 수 있습니다."), ok = t("숨기기"))) return@launch
        runCatching { Pub.patch(id, buildJsonObject { put("adminHidden", on) }) }.onSuccess { go.reload() }.onFailure { fail("변경하지 못했습니다.\n\n", it) }
    }
}
private fun boatDel(id: String, name: String?, go: AGo) {
    if (!News.isAdmin("boatMod")) { Say.tell(t("배를 숨기거나 삭제할 권한이 없습니다")); return }
    adminScope.launch {
        if (!Say.ask(I18n.tsub("{name}의 공개 자료를 삭제할까요?", mapOf("name" to (name?.takeIf { it.isNotEmpty() } ?: t("이 배")))) + "\n\n" +
                t("되돌릴 수 없습니다. 배 주인의 물품·정비 기록은 그대로 남습니다.\n") + t("먼저 숨기기를 사용해 보시길 권합니다."), ok = t("삭제"), warn = true)) return@launch
        runCatching { Pub.remove(id) }.onSuccess { go.reload() }.onFailure { fail("삭제하지 못했습니다.\n\n", it) }
    }
}

// ── 회원 명부 — 운영자만 본다 (옛 앱 adminPeople · peopleMerge · personFilter)
// ★ 명부(users)는 로그인할 때 만들어진다. 그 전에 가입한 사람은 문서가 없으므로 배 구성원과 글쓴이에서도 이름을 모은다.
private data class PRow0(val uid: String, var name: String)
@Composable
private fun AdminPeople(go: AGo) {
    val boats by Store.boats.collectAsState(initial = emptyList())
    var q by rememberSaveable { mutableStateOf("") }
    Load({
        val users = runCatching { Adm.people() }.getOrDefault(emptyList())
        val talk = runCatching { Talk.list(false, "ts").rows }.getOrDefault(emptyList())
        val admins = runCatching { Adm.admins() }.getOrDefault(emptyList())
        val bans = if (News.isAdmin("userBan")) runCatching { Adm.bans() }.getOrDefault(emptyList()) else emptyList()
        listOf(users, talk, admins, bans)
    }) { (users, talk, admins, bans) ->
        val map = LinkedHashMap<String, PRow0>()
        fun put(uid: String?, name: String?) {
            val u = uid?.trim() ?: ""
            if (u.isEmpty()) return
            val had = map[u]
            if (had != null) { if (had.name.isEmpty() && !name.isNullOrEmpty()) had.name = name; return }
            map[u] = PRow0(u, name ?: "")
        }
        users.forEach { put(it.s("uid"), it.s("name")) }
        // 내 배들의 구성원
        boats.forEach { b ->
            val nm = b["memberNames"] as? JsonObject
            (b["members"] as? JsonObject)?.keys?.forEach { u -> put(u, nm?.s(u)) }
        }
        // 글판에 글을 쓴 사람
        talk.forEach { put(it.s("by"), it.s("byName")) }
        val all = map.values.toList()
        val s = q.trim().lowercase()
        val rows = (if (s.isEmpty()) all else all.filter { it.name.lowercase().contains(s) || it.uid.lowercase().contains(s) }).sortedBy { it.name }
        Box(Modifier.padding(horizontal = 16.dp, vertical = 6.dp)) { SearchBox(t("이름 또는 계정 번호로 찾기"), q) { q = it } }
        ANote(I18n.tsub("모두 {n}명.", mapOf("n" to all.size)) + " " +
            t("명부는 앱을 열고 로그인할 때 만들어집니다. 오랫동안 접속하지 않은 분은 다음에 앱을 열면 자동으로 표시됩니다."))
        if (rows.isEmpty()) NoneText(t("찾는 사람이 없습니다"))
        rows.take(200).forEach { p ->
            val a = admins.firstOrNull { it.s("uid") == p.uid }
            ARow({ go.person(p.uid) }) {
                AName(p.name.ifEmpty { t("(이름 없음)") })
                AChips {
                    RoleChip(a)
                    if (bans.any { it.s("uid") == p.uid }) OChip(t("차단됨"), "late")
                }
                ASub(Adm.uidTail(p.uid))
            }
        }
        if (rows.size > 200) NoneText(t("최대 200명까지 표시됩니다. 이름으로 검색해 주세요."))
    }
}

// ── 운영자 목록 (옛 앱 adminAdmins · adminAdd)
@Composable
private fun AdminAdmins(go: AGo) {
    var add by remember { mutableStateOf(false) }
    Load({ Adm.admins() }) { list ->
        ANote(I18n.tsub("사람을 눌러 권한을 켜고 끕니다. {tab}에서 이름으로 찾아 지정할 수도 있습니다.", mapOf("tab" to t("회원"))))
        list.forEach { a ->
            val perms = a["perms"] as? JsonObject
            val on = News.ADMIN_PERMS.filter { perms?.b(it.k) == true }.joinToString(" · ") { t(it.name) }
            ARow({ go.person(a.s("uid") ?: "") }) {
                AName(a.s("name")?.takeIf { it.isNotEmpty() } ?: t("(이름 없음)"))
                AChips {
                    RoleChip(a)
                    if (isMe(a.s("uid") ?: "")) OChip(t("나"))
                }
                ASub(on.ifEmpty { t("할 수 있는 일이 없습니다") })
            }
        }
        Box(Modifier.fillMaxWidth().padding(14.dp), contentAlignment = Alignment.Center) {
            OkButton({
                val why = adminGuard("", null, "add")
                if (why.isNotEmpty()) Say.tell(t(why)) else add = true
            }) { Text(t("+ 회원번호로 지정")) }
        }
        // 명부에 아직 없는 사람은 계정 번호를 받아 세운다
        if (add) {
            var uid by remember { mutableStateOf("") }
            var nm by remember { mutableStateOf("") }
            var err by remember { mutableStateOf("") }
            AlertDialog({ add = false },
                title = { Text(t("운영자 지정")) },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(t("상대방의 계정 번호를 붙여넣으세요"), fontSize = 13.sp, color = LocalSem.current.muted)
                        OutlinedTextField(uid, { uid = it; err = "" }, label = { Text(t("회원번호")) }, placeholder = { Text(t("상대가 복사해 준 번호")) },
                            singleLine = true, isError = err.isNotEmpty(), supportingText = if (err.isNotEmpty()) ({ Text(err) }) else null, shape = OldFieldShape, colors = oldFieldColors())
                        OutlinedTextField(nm, { nm = it }, label = { Text(t("이름")) }, placeholder = { Text(t("다른 사람이 알아볼 수 있는 이름")) }, singleLine = true, shape = OldFieldShape, colors = oldFieldColors())
                    }
                },
                confirmButton = {
                    TextButton({
                        val u = uid.trim()
                        if (u.isEmpty()) { err = t("계정 번호를 입력해 주세요"); return@TextButton }
                        if (list.any { it.s("uid") == u }) { Say.tell(t("이미 운영자입니다")); return@TextButton }
                        add = false
                        adminScope.launch {
                            runCatching { Adm.adminSet(u, mapOf("name" to nm.trim(), "perms" to mapOf("postDel" to true))) }
                                .onSuccess { go.person(u) }.onFailure { fail("지정하지 못했습니다.\n\n", it) }
                        }
                    }) { Text(t("지정")) }
                },
                dismissButton = { TextButton({ add = false }) { Text(t("취소")) } })
        }
    }
}

// ── 한 사람 화면 — 여기서 운영자로 세우고, 권한을 켜고 끄고, 막는다 (옛 앱 openPerson)
@Composable
fun PersonScreen(uid: String, onClose: () -> Unit) {
    var ver by remember { mutableIntStateOf(0) }
    FullPane(t("사람"), onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 40.dp)) {
            key(ver) {
                Load({
                    Triple(runCatching { Adm.person(uid) }.getOrNull(), runCatching { Adm.adminOne(uid) }.getOrNull(),
                        if (News.isAdmin("userBan")) runCatching { Adm.banOne(uid) }.getOrNull() else null)
                }) { (u, a, ban) -> PersonBody(uid, u, a, ban) { ver++ } }
            }
        }
    }
}
@Composable
private fun PersonBody(uid: String, u: JsonObject?, a: JsonObject?, ban: JsonObject?, again: () -> Unit) {
    val name = u?.s("name") ?: ""
    val owner = isOwner(a)
    val canAppoint = News.isAdmin("admin") && !owner
    val perms = a?.get("perms") as? JsonObject
    var banAsk by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
        Text(t("성함"), Modifier.width(90.dp), color = LocalSem.current.muted)
        Text(name.ifEmpty { t("(이름 없음)") }, fontWeight = FontWeight.Bold)
    }
    // ★ 이메일은 보여 주지 않는다. 앱 명부에 담지도 않는다 — 목적에 필요한 최소한만 다룬다
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
        Text(t("회원번호"), Modifier.width(90.dp), color = LocalSem.current.muted)
        SelectionContainer { Text(uid, fontSize = 13.sp) }
    }
    ALbl(t("운영자 권한"))
    when {
        owner -> ANote(t("최고 관리자입니다.") + " " + t("앱 소유자이므로 앱에서 권한을 변경하거나 지정을 해제할 수 없습니다."))
        canAppoint -> {
            ANote(if (a != null) t("할 수 있는 일을 켜거나 끕니다. 모두 끄면 운영자 지정이 해제됩니다.") else t("아직 맡은 업무가 없습니다. 아래에서 맡길 업무를 켜 주세요."))
            Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                News.ADMIN_PERMS.forEach { pm ->
                    val on = perms?.b(pm.k) == true
                    AChip(t(pm.name), on) { personPerm(uid, name, a, pm.k, !on, again) }
                }
            }
        }
        else -> ANote((if (a != null) t("운영자입니다.") else t("운영자가 아닙니다.")) + " " + t("권한을 바꾸려면 운영자 지정 권한이 필요합니다."))
    }
    if (a != null && canAppoint) Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), contentAlignment = Alignment.CenterEnd) {
        PlainButton({ personRemove(uid, name, a, again) }) { Text(t("운영자 지정 해제"), color = LocalSem.current.red) }
    }
    if (News.isAdmin("userBan") && !owner) {
        ALbl(t("글쓰기 차단"))
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(t("글쓰기"), Modifier.width(90.dp), color = LocalSem.current.muted)
            Text(if (ban != null) t("차단되어 있습니다") else t("쓸 수 있습니다"), Modifier.weight(1f), fontWeight = FontWeight.Bold)
            if (ban != null) PlainButton({ personUnban(uid, again) }) { Text(t("차단 해제"), color = LocalSem.current.green) }
            else PlainButton({
                val why = banGuard(uid, a)
                if (why.isNotEmpty()) Say.tell(t(why)) else banAsk = true
            }) { Text(t("차단"), color = LocalSem.current.red) }
        }
        ban?.s("why")?.takeIf { it.isNotEmpty() }?.let { ANote(t("사유") + ": " + it) }
    }
    if (banAsk) {
        var why by remember { mutableStateOf("") }
        AlertDialog({ banAsk = false },
            title = { Text(t("글쓰기 차단")) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(I18n.tsub("{name} 님은 글과 댓글을 쓸 수 없게 됩니다. 읽기는 가능합니다.", mapOf("name" to name.ifEmpty { uid })), fontSize = 13.sp)
                    OutlinedTextField(why, { why = it }, label = { Text(t("사유")) }, placeholder = { Text(t("나중에 차단 이유를 확인할 수 있도록")) }, shape = OldFieldShape, colors = oldFieldColors())
                }
            },
            confirmButton = {
                TextButton({
                    banAsk = false
                    adminScope.launch {
                        runCatching {
                            Adm.banSet(uid, mapOf("uid" to uid, "why" to why.trim(), "by" to myUid(), "byName" to MyName.get(), "ts" to News.isoNow()))
                        }.onSuccess { again() }.onFailure { fail("차단하지 못했습니다.\n\n", it) }
                    }
                }) { Text(t("차단"), color = LocalSem.current.red) }
            },
            dismissButton = { TextButton({ banAsk = false }) { Text(t("취소")) } })
    }
}
// 권한 칩 하나를 켜고 끈다. 아직 운영자가 아니면 이때 세운다 (옛 앱 personPerm · personAppoint)
private fun personPerm(uid: String, name: String, a: JsonObject?, key: String, on: Boolean, again: () -> Unit) {
    val why = adminGuard(uid, a, if (a == null) "add" else "perm", key, on)
    if (why.isNotEmpty()) { Say.tell(t(why)); return }
    adminScope.launch {
        if (a == null) {
            val pm = News.ADMIN_PERMS.firstOrNull { it.k == key }
            if (!Say.ask(I18n.tsub("{name} 님을 운영자로 지정합니다.", mapOf("name" to name.ifEmpty { uid })) + "\n\n" +
                    I18n.tsub("할 수 있는 일: {what}", mapOf("what" to (pm?.let { t(it.name) } ?: key))) + "\n" +
                    t("지정한 후에 다른 권한도 켜고 끌 수 있습니다.\n계속할까요?"), ok = t("지정"))) return@launch
            runCatching { Adm.adminSet(uid, mapOf("name" to name, "perms" to mapOf(key to true))) }
                .onSuccess { again() }.onFailure { fail("지정하지 못했습니다.\n\n", it) }
            return@launch
        }
        val perms = HashMap<String, Boolean>()
        (a["perms"] as? JsonObject)?.forEach { (k, v) -> perms[k] = (v as? JsonPrimitive)?.booleanOrNull == true }
        perms[key] = on
        // 다 꺼지면 아무것도 못 하는 운영자가 남는다. 그럴 바에는 내리는 편이 낫다
        if (News.ADMIN_PERMS.none { perms[it.k] == true }) {
            if (Say.ask(t("할 수 있는 일이 하나도 남지 않습니다.\n\n이 사람의 운영자 지정을 해제할까요?"), ok = t("해제"), warn = true)) personRemove(uid, name, a, again)
            return@launch
        }
        runCatching { Adm.adminSet(uid, mapOf("perms" to perms)) }
            .onSuccess { if (isMe(uid)) News.loadAdmin(); again() }.onFailure { fail("변경하지 못했습니다.\n\n", it) }
    }
}
private fun personRemove(uid: String, name: String, a: JsonObject?, again: () -> Unit) {
    val why = adminGuard(uid, a, "remove")
    if (why.isNotEmpty()) { Say.tell(t(why)); return }
    adminScope.launch {
        if (!Say.ask(I18n.tsub("{name} 님의 운영자 지정을 해제할까요?", mapOf("name" to name.ifEmpty { uid })), ok = t("해제"), warn = true)) return@launch
        runCatching { Adm.adminRemove(uid) }.onSuccess { again() }.onFailure { fail("내리지 못했습니다.\n\n", it) }
    }
}
private fun personUnban(uid: String, again: () -> Unit) {
    if (!News.isAdmin("userBan")) { Say.tell(t("사용자를 차단할 권한이 없습니다")); return }
    adminScope.launch {
        if (!Say.ask(t("차단을 해제할까요?\n\n다시 글과 댓글을 쓸 수 있게 됩니다."), ok = t("차단 해제"))) return@launch
        runCatching { Adm.banRemove(uid) }.onSuccess { again() }.onFailure { fail("차단을 해제하지 못했습니다.\n\n", it) }
    }
}

// ── 기능 잠금 (옛 앱 adminFeat · setFeat)
@Composable
private fun AdminFeat() {
    val off by Feat.off.collectAsState()
    ANote(t("문제가 생긴 기능을 즉시 잠글 수 있습니다. 앱을 업데이트하지 않아도 모든 사용자에게 바로 적용됩니다.") + "\n" +
        t("잠가도 이미 올린 자료는 삭제되지 않습니다. 잠금을 해제하면 그대로 다시 보입니다."))
    Feat.FEATURES.forEach { f ->
        val on = f.k !in off
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(t(f.name), fontWeight = FontWeight.SemiBold)
                Text(t(f.why), fontSize = 12.5.sp, color = LocalSem.current.muted)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                OldFilter(!on, { setFeat(f.k, false) }, { Text(t("잠금")) })
                OldFilter(on, { setFeat(f.k, true) }, { Text(t("열림")) })
            }
        }
    }
}
private fun setFeat(k: String, on: Boolean) {
    if (!News.isAdmin(null)) { Say.tell(t("운영자만 바꿀 수 있습니다")); return }
    adminScope.launch { runCatching { Feat.set(k, on) }.onFailure { fail("변경하지 못했습니다.\n\n", it) } }
}
