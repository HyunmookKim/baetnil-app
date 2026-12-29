package kr.baetnil.app.ui

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.background
import androidx.activity.compose.BackHandler
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

/*
 * ★ 8d — 글쓴이 이름 누르기 · 회원 프로필 · 내 프로필 · 프로필 수정 · 남의 배 게시물 댓글·추천
 *   옛 앱 whoLink · openProfile · profCard · copyMyUid · openProfEdit · profEditBack · profLvPick · profBoatToggle · profSave ·
 *   bpSocial · bpWriteComment · bpDelComment 그대로. 아이폰 ProfView.swift 와 같다.
 *   ★ 「같은 배 사람이면 등급」 줄과 운영자 「관리」 단추는 9번(선원 · 관리자)에서 붙인다.
 */

// ── 글쓴이 이름 (옛 앱 whoLink) — 누르면 그 사람의 프로필이 열린다. 탈퇴한 회원은 눌리지 않는다
@Composable
fun WhoLink(uid: String?, name: String?, gone: Boolean = false, fontSize: TextUnit = 14.sp, weight: FontWeight = FontWeight.SemiBold) {
    var open by remember { mutableStateOf(false) }
    if (gone) {
        Text(t("탈퇴한 회원"), fontSize = fontSize, color = LocalSem.current.muted)
        return
    }
    val nm = name?.ifEmpty { null } ?: t("(이름 없음)")
    if (uid.isNullOrEmpty()) {
        Text(nm, fontSize = fontSize, fontWeight = weight)
        return
    }
    Text(nm, fontSize = fontSize, fontWeight = weight, color = OldColor.of(0x8AB4D8, lookOf(Store.theme.collectAsState().value)),
        textDecoration = TextDecoration.Underline, modifier = Modifier.clickable { open = true })
    if (open) ProfileView(uid, name ?: "") { open = false }
}
// 글의 by · byName · gone 으로 (옛 앱 po.by ? whoLink(...) : whoName(po))
@Composable
fun WhoOf(x: JsonObject?, fontSize: TextUnit = 14.sp, weight: FontWeight = FontWeight.SemiBold) {
    WhoLink(x?.s("by"), x?.s("byName"), Pub.truthy(x?.get("gone")), fontSize, weight)
}

// 이름표 + 값 (옛 앱 .mrrow · .mrlbl · .mrv)
@Composable
private fun PRow(lbl: String, v: String, dash: Boolean = false) {
    if (v.isEmpty() && !dash) return
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(t(lbl), fontSize = 13.sp, color = LocalSem.current.muted, modifier = Modifier.width(96.dp))
        Text(v.ifEmpty { "—" }, fontWeight = if (v.isEmpty()) FontWeight.Normal else FontWeight.SemiBold,
            color = if (v.isEmpty()) LocalSem.current.muted else MaterialTheme.colorScheme.onSurface, modifier = Modifier.weight(1f))
    }
}

// ── 회원 프로필 (옛 앱 openProfile)
@Composable
fun ProfileView(uid: String, name: String, onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val me = Me.uid()
    val mine = uid == me
    val myNameV by MyName.ver.collectAsState()
    val title = remember(myNameV) { name.trim().ifEmpty { null } ?: (if (mine) MyName.get() else null) ?: t("이름 미등록") }
    var p by remember { mutableStateOf<JsonObject?>(null) }
    var loaded by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var edit by remember { mutableStateOf(false) }
    var person by remember { mutableStateOf(false) }
    val mineP by Prof.mine.collectAsState()
    // 같은 배 사람이면 이 배에서 무엇을 하는 사람인지 명부가 이미 안다 (옛 앱 openProfile 등급 줄)
    val boat by Store.boat.collectAsState(initial = null)
    val rk = remember(boat, uid) { boat?.let { b -> Crew.rows(b).firstOrNull { it.uid == uid } } }
    LaunchedEffect(uid, mineP) {
        try {
            p = Prof.of(uid)
        } catch (e: Exception) {
            failed = true
        }
        loaded = true
    }
    FullPane(title, onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp)) {
            if (rk != null) PRow("등급", rk.rankName)
            when {
                !loaded -> NoneText(t("불러오는 중…"))
                failed -> Text(t("소개를 불러오지 못했습니다. 인터넷을 확인해 주세요."), color = LocalSem.current.muted, modifier = Modifier.padding(vertical = 12.dp))
                !Prof.has(p) -> Text(if (mine) t("아직 소개를 작성하지 않으셨습니다.") else t("이 회원은 소개를 작성하지 않았거나 나에게 공개하지 않았습니다."),
                    color = LocalSem.current.muted, modifier = Modifier.padding(vertical = 12.dp))
                else -> {
                    PRow("소개", p?.s("intro") ?: "")
                    PRow("자주 타는 바다", p?.s("seas") ?: "")
                    PRow("가고 싶은 곳", p?.s("want") ?: "")
                }
            }
            // 내 프로필이면 고치는 길 — 프로필 **안의 단추**로
            // 운영자면 관리하는 길 — 둘 다 프로필 **안의 단추**로 (보통 프로필을 대신하지 않는다)
            val adm = !mine && News.isAdmin(null)
            if (mine || adm) Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), horizontalArrangement = Arrangement.End) {
                if (mine) OkButton({ edit = true }) { Text(t("프로필 수정")) }
                if (adm) PlainButton({ person = true }) { Text(t("관리")) }
            }
        }
    }
    if (edit) ProfEdit { edit = false }
    if (person) PersonScreen(uid) { person = false }
}

// ── 계정 화면의 「내 프로필」 (옛 앱 profCard) + 회원번호 (옛 앱 openAccount · copyMyUid)
@Composable
fun ProfCard() {
    val p0 by Prof.mine.collectAsState()
    val myNameV by MyName.ver.collectAsState()
    var edit by remember { mutableStateOf(false) }
    val ctx = LocalContext.current
    LaunchedEffect(Unit) { if (Prof.mine.value == null) Prof.load() }
    val p = p0 ?: Prof.blank()
    Column(Modifier.fillMaxWidth()) {
        Text(t("이 계정으로 로그인한 다른 기기에서도 같은 기록을 볼 수 있습니다."), fontSize = 12.5.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 왼쪽
        HorizontalDivider(Modifier.padding(vertical = 8.dp))
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(t("내 프로필"), fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            OkButton({ edit = true }) { Text(t("프로필 수정")) }
        }
        PRow("이름@@사람", remember(myNameV) { MyName.get() }, true)
        PRow("소개", p.s("intro") ?: "", true)
        PRow("자주 타는 바다", p.s("seas") ?: "", true)
        PRow("가고 싶은 곳", p.s("want") ?: "", true)
        PRow("공개 범위", t(Prof.lvOne(p.s("lv")).name))
        Text(Prof.lvWho(p), fontSize = 13.sp, color = LocalSem.current.muted, modifier = Modifier.padding(start = 4.dp, bottom = 8.dp))
        HorizontalDivider(Modifier.padding(vertical = 8.dp))
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(t("회원번호"), fontSize = 13.sp, color = LocalSem.current.muted, modifier = Modifier.width(96.dp))
            Text(Me.uid().ifEmpty { "—" }, fontSize = 13.sp, color = LocalSem.current.muted, modifier = Modifier.weight(1f))
            MiniBtn(t("복사"), blu = true) {
                val u = Me.uid()
                if (u.isEmpty()) {
                    Say.tell(t("로그인한 뒤에 이용할 수 있습니다"))
                } else {
                    val ok = runCatching {
                        (ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("uid", u))
                    }.isSuccess
                    if (ok) Say.tell(t("내 계정 번호를 복사했습니다.\n\n") + u, kind = "good") else Say.tell(t("내 회원번호\n\n") + u)
                }
            }   /* 옛 .minib.blu */
        }
        Text(t("운영자 지정을 요청할 때 이 번호를 알려 주세요."), fontSize = 12.5.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 왼쪽
    }
    if (edit) ProfEdit { edit = false }
}

// ── 프로필 수정 (옛 앱 openProfEdit · profEditBack · profLvPick · profBoatToggle · profSave)
//   저장은 위 오른쪽 「저장」. 바꾼 것이 있으면 나가기 전에 묻는다.
@Composable
fun ProfEdit(onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val scope = rememberCoroutineScope()
    val boats by Store.boats.collectAsState(initial = emptyList())
    val p0 = remember { Prof.mine.value ?: Prof.blank() }
    val name0 = remember { MyName.set() }
    var name by remember { mutableStateOf(name0) }
    var intro by remember { mutableStateOf(p0.s("intro") ?: "") }
    var seas by remember { mutableStateOf(p0.s("seas") ?: "") }
    var want by remember { mutableStateOf(p0.s("want") ?: "") }
    var lv by remember { mutableStateOf(Prof.lvOne(p0.s("lv")).k) }
    var picked by remember { mutableStateOf<List<String>>((p0["boats"] as? JsonArray)?.map { strOf(it) } ?: emptyList()) }
    var msg by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    val snap = remember { listOf(name0, p0.s("intro") ?: "", p0.s("seas") ?: "", p0.s("want") ?: "", Prof.lvOne(p0.s("lv")).k, (p0["boats"] as? JsonArray)?.map { strOf(it) } ?: emptyList<String>()).toString() }
    fun dirty() = listOf(name.trim(), intro.trim(), seas.trim(), want.trim(), lv, picked).toString() != snap
    fun back() {
        if (!dirty()) {
            onClose()
            return
        }
        scope.launch {
            if (Say.ask(t("수정한 내용을 저장하지 않고 나갈까요?"), t("나가기"), t("계속 수정"), warn = true)) onClose()
        }
    }
    fun save() {
        if (busy) return
        if (Me.uid().isEmpty()) {
            msg = t("로그인이 필요합니다")
            return
        }
        // ★ 공개로 돌릴 때만 글을 훑는다. 비공개로 되돌리는 것은 언제나 되어야 한다.
        if (lv != "none" && !Pub.badOk(listOf(intro.trim(), seas.trim(), want.trim()))) return
        val body = buildJsonObject {
            put("intro", intro.trim())
            put("seas", seas.trim())
            put("want", want.trim())
            put("lv", lv)
            put("boats", JsonArray(picked.map { JsonPrimitive(it) }))
        }
        busy = true
        msg = t("저장 중…")
        scope.launch {
            try {
                if (name.trim() != MyName.set()) MyName.save(name)
                Prof.save(body)
                busy = false
                onClose()
                Say.tell(t("프로필을 저장했습니다."), kind = "good")
            } catch (e: Exception) {
                busy = false
                msg = t("저장하지 못했습니다. 인터넷을 확인해 주세요.")
            }
        }
    }
    FullPane(t("프로필 수정"), { back() }, right = {
        OldFilter(true, { save() }, { Text(t("저장"), fontWeight = FontWeight.ExtraBold) }, enabled = !busy)     // 옛 .tab.on.nvsave
    }) {
        // 옛 openProfEdit — #mrPanel.full .mrrow 카드 줄(.mrlbl + 칸) · 줄 밑 .mrm(padding 0 0 8 12) · 공개 범위 select · 배 고르기 줄
        val lk = lookOf(Store.theme.collectAsState().value)
        val mrm = OldColor.of(0x8098AD, lk)
        @Composable fun pmrm(x: String, bottom: Int = 8) = Text(x, Modifier.padding(start = 12.dp, bottom = bottom.dp), fontSize = 12.sp, color = mrm)
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp)) {
            MrRow(t("이름@@사람")) { MrInput(name, { name = it.take(20) }, Modifier.weight(1f), edit = true, ph = MyName.get()) }
            pmrm(t("배 명부와 게시판에 이 이름으로 표시됩니다. 비워 두면 계정 이름을 사용합니다."))
            MrRow(t("소개")) { MrInput(intro, { intro = it.take(200) }, Modifier.weight(1f), edit = true, ph = t("어떤 배를 얼마나 탔는지, 무엇을 잘하는지"), multi = true) }
            MrRow(t("자주 타는 바다")) { MrInput(seas, { seas = it.take(60) }, Modifier.weight(1f), edit = true, ph = t("여수 · 남해")) }
            MrRow(t("가고 싶은 곳")) { MrInput(want, { want = it.take(60) }, Modifier.weight(1f), edit = true, ph = t("제주 · 대마도")) }
            // 옛 select#pfLv — 칸 안에서 고른다
            var lvOpen by remember { mutableStateOf(false) }
            MrRow(t("공개 범위")) {
                Box(Modifier.weight(1f)) {
                    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable { lvOpen = true }, verticalAlignment = Alignment.CenterVertically) {
                        Text(t(Prof.LEVELS.firstOrNull { it.k == lv }?.name ?: ""), Modifier.weight(1f), fontSize = 16.sp, color = OldColor.of(0xF1F7FC, lk))
                        Text("▾", color = OldColor.of(0x7C93A8, lk))
                    }
                    DropdownMenu(lvOpen, { lvOpen = false }) {
                        Prof.LEVELS.forEach { x -> DropdownMenuItem({ Text(t(x.name)) }, { lv = x.k; lvOpen = false }) }
                    }
                }
            }
            pmrm(Prof.lvWho(buildJsonObject { put("lv", lv) }))
            if (lv == "boat") {
                pmrm(t("어느 배의 구성원에게 보일지 선택하세요."), 4)
                if (boats.isEmpty()) pmrm(t("아직 배가 없습니다."))
                boats.forEach { b ->
                    val id = b.s("id") ?: ""
                    val on = id in picked
                    // 옛 .mrrow 안 label · checkbox · 배 이름
                    Row(Modifier.padding(vertical = 4.5.dp).fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(OldColor.of(0x091827, 0.5, lk)).clickable {
                        if (on) picked = picked - id
                        else if (picked.size >= Prof.BOAT_MAX) msg = I18n.tsub("배는 {n}척까지 선택할 수 있습니다.", mapOf("n" to Prof.BOAT_MAX))
                        else picked = picked + id
                    }.padding(horizontal = 15.dp, vertical = 6.dp).heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Checkbox(on, null, colors = CheckboxDefaults.colors(checkedColor = OldColor.of(0x5FB894, lk)))
                        Text(b.s("name")?.ifEmpty { null } ?: t("이름 없음"), fontSize = 15.sp, color = OldColor.of(0xF1F7FC, lk))
                    }
                }
            }
            // 옛 #pfMsg .mrnone 왼쪽
            if (msg.isNotEmpty()) Text(msg, Modifier.padding(top = 26.dp), fontSize = 12.5.sp, color = OldColor.of(0x7C93A8, lk))
        }
    }
}

// ── 남의 배 게시물의 댓글·추천 한 덩어리 (옛 앱 bpSocial · bpWriteComment · bpDelComment)
//   항해일지 · 정비수첩 · 리뷰가 같은 것을 쓴다.
@Composable
fun BpSocial(boatId: String, recId: String) {
    if (boatId.isEmpty() || recId.isEmpty()) return
    val key = Bp.key(boatId, recId)
    val scope = rememberCoroutineScope()
    val meta by Bp.meta.collectAsState()
    val cm by Bp.cmts.collectAsState()
    val lv by Like.ver.collectAsState()
    val hv by Hide.ver.collectAsState()
    val locked by Store.locked.collectAsState()
    val adm by News.admin.collectAsState()
    var write by remember { mutableStateOf(false) }
    LaunchedEffect(key) { Bp.loadCmts(boatId, recId) }
    val all = remember(cm, hv) { Hide.filterMuted(cm[key] ?: emptyList()).sortedBy { it.s("ts") ?: "" } }
    val likeN = remember(meta) { Bp.n(key, "likeN") }
    val me = Me.uid()
    Column(Modifier.fillMaxWidth().padding(top = 10.dp)) {
        run {
            val on = remember(lv, key) { Like.on("bp", key) }
            PlainButton({
                scope.launch {
                    if (Me.needLogin("로그인해야 누를 수 있습니다")) return@launch
                    val before = Bp.n(key, "likeN")
                    // ★ 화면을 먼저 바꾼다. 인터넷을 기다리게 하면 안 눌린 줄 알고 또 누른다.
                    Bp.setN(key, "likeN", before + (if (on) -1 else 1))
                    Like.mark("bp", key, !on)
                    try {
                        Like.set(Bp.COLL, key, !on)
                    } catch (e: Exception) {
                        Bp.setN(key, "likeN", before)
                        Like.mark("bp", key, on)
                        Say.tell(t("반영하지 못했습니다.\n\n") + (e.message ?: ""), kind = "bad")
                    }
                }
            }) { Text(Like.text("bp", key, likeN.toDouble()), color = if (on) LocalSem.current.green else MaterialTheme.colorScheme.onSurface) }
        }
        OldGHead(t("댓글"), all.size)
        if (all.isEmpty()) Text(t("아직 댓글이 없습니다. 해 보셨다면 경험을 남겨 주세요."), fontSize = 12.5.sp, lineHeight = 1.7.em, color = OldColor.of(0x7C93A8, lookOf(Store.theme.value)), modifier = Modifier.padding(top = 26.dp))   /* 옛 .mrnone 왼쪽 */
        all.forEach { c ->
            val mine = me.isNotEmpty() && c.s("by") == me
            // 옛 .cmt{padding:10px 14px; border-bottom #12283e} · .cmthead{12.5px 600; span #93AABD} · .cmtbody{#dfe8f2; 14px; 1.6} · .ckdel{var(--td); 15px}
            val clook = lookOf(Store.theme.value)
            Column(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    WhoOf(c, 12.5.sp, FontWeight.SemiBold)
                    Text((c.s("ts") ?: "").take(10), fontSize = 12.5.sp, color = OldColor.of(0x93AABD, clook))
                    Spacer(Modifier.weight(1f))
                    if ((mine || (adm != null && News.isAdmin("postDel"))) && !locked) TextButton({
                        scope.launch {
                            if (!needEdit("댓글을 삭제합니다.")) return@launch
                            if (!Say.ask(t("이 댓글을 삭제합니다."), t("삭제"))) return@launch
                            try {
                                Cmt.del(Bp.COLL, key, c.s("id") ?: "")
                                Bp.delLocal(key, c.s("id") ?: "")
                            } catch (e: Exception) {
                                Say.tell(t("삭제하지 못했습니다.\n\n") + (e.message ?: ""), kind = "bad")
                            }
                        }
                    }) { Text("✕", color = OldColor.of(0x6B8298, clook), fontSize = 15.sp) }
                }
                Text(c.s("text") ?: "", fontSize = 14.sp, lineHeight = 1.6.em, color = OldColor.of(0xDFE8F2, clook))
            }
            HorizontalDivider(color = OldColor.of(0x12283E, clook))
        }
        if (!locked) MiniBtn(t("댓글 남기기"), Modifier.fillMaxWidth().padding(vertical = 12.dp), big = true) {
            scope.launch {
                if (!needEdit("댓글을 남깁니다.")) return@launch
                if (me.isEmpty()) {
                    Say.tell(t("로그인해야 글을 남길 수 있습니다"))
                    return@launch
                }
                if (Bans.me != null) {
                    Say.tell(Bans.notice())
                    return@launch
                }
                write = true
            }
        }   /* 옛 .mrbtn.big */
    }
    if (write) BpComment({ write = false }) { text ->
        write = false
        val c = buildJsonObject {
            put("id", Store.newId())
            put("by", Me.uid())
            put("byName", Me.name())
            put("boat", boatId)
            put("rec", recId)
            put("text", text)
            put("ts", News.isoNow())
        }
        scope.launch {
            try {
                Cmt.add(Bp.COLL, key, c)
                Bp.addLocal(key, c)
            } catch (e: Exception) {
                Say.tell(t("등록하지 못했습니다.\n\n") + (e.message ?: ""), kind = "bad")
            }
        }
    }
}

@Composable
private fun BpComment(onClose: () -> Unit, onOk: (String) -> Unit) {
    var text by remember { mutableStateOf("") }
    var err by remember { mutableStateOf("") }
    // 옛 openForm — 맨 아래 [취소] [등록]
    val okGo: () -> Unit = okGo@{
            val v = text.trim()
            if (v.isEmpty()) {
                err = t("내용을 입력해 주세요")
                return@okGo
            }
            // ★ 밖으로 나가는 글 — 여기서 거른다 (옛 앱 openForm filter)
            if (!Pub.badOk(listOf(v))) return@okGo
            onOk(v)
    }
    FullPane(t("댓글"), onClose, foot = { FormFoot("등록", okGo, onClose) }) {
        Column(Modifier.fillMaxSize().padding(16.dp)) {
            FormSub("해 보셨거나 가 보셨다면 경험을 남겨 주세요")
            FField("내용", text, { text = it; err = "" }, multi = true, rows = 4, err = err)
        }
    }
}
