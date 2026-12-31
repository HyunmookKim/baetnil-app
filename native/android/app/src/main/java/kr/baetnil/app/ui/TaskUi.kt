package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

/*
 * ★ 9 — 내 할 일 · 담당자 지정 (옛 앱 openMyTasks · pickAssignee · 정기점검 「담당」 줄 · whochip 그대로)
 *   아이폰 TaskView.swift 와 같다.
 */

// 다른 화면에서 맨 위 틀에 「여기로 가 주세요」 를 부탁한다 (옛 앱 switchTab('check') · openMyTasks())
object Go {
    val tab = MutableStateFlow<String?>(null)
}

// 담당자 고르기에 내놓을 사람들 (옛 앱 pickAssignee 의 opts)
internal fun whoOpts(b: JsonObject?): List<Opt> =
    listOf(Opt("", "없음", "담당자 없음")) + Crew.rows(b).map { Opt(it.uid, it.name, it.rankName, tr = false) }

// ── 정기점검 창의 「담당」 줄 (옛 앱 openMR('maint') · pickAssignee('maint'))
@Composable
fun TaskRow(o: JsonObject, set: (JsonObject) -> Unit) {
    val boat by Store.boat.collectAsState(initial = null)
    var pick by remember { mutableStateOf(false) }
    val who = o.s("who") ?: ""
    // 옛 .mrrow — .mrlbl 「담당」 · b.mrv(flex 1) · .minib.blu 「담당자 지정」
    MrRow(t("담당")) {
        Text(if (who.isNotEmpty()) Tasks.ownerName(boat, who) else t("없음"), Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lookOf(Store.theme.collectAsState().value)))
        // 옛 pickAssignee — 누를 때 권한을 다시 본다
        if (Perm.can(boat, "task", "write")) MiniBtn(t("담당자 지정"), blu = true) { if (Perm.can(boat, "task", "write")) pick = true else Say.tell(t("할 일을 배정할 권한이 없습니다")) }
    }
    if (pick) {
        // 옛 pickAssignee openForm — sub 「담당자」 · 칸 하나(「담당」 .fopt) · 맨 아래 [취소] [담당자 지정]
        PickPane(o.s("name")?.ifEmpty { null } ?: t("정기점검"), "담당", whoOpts(boat), who, okText = "담당자 지정", sub = "담당자") { v ->
            pick = false
            if (v != null) {
                // 옛 앱 assignTask — 고르면 바로 저장한다 (saveMR)
                Tasks.assign(boat, o, v)?.let { nb ->
                    set(nb)
                    Store.put("maint", nb)
                }
            }
        }
    }
}

// ── 내 할 일 (옛 앱 openMyTasks)
@Composable
fun MyTasksScreen(onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val boat by Store.boat.collectAsState(initial = null)
    val locked by Store.locked.collectAsState()
    val vr by Logic.vrFlow.collectAsState()
    val maint by Store.recs("maint").collectAsState(initial = emptyList())
    val checkt by Store.recs("checkt").collectAsState(initial = emptyList())
    val sem = LocalSem.current
    var open by remember { mutableStateOf<JsonObject?>(null) }
    val b = boat
    val seeAll = Perm.can(b, "task", "write")
    val mine = remember(maint, checkt, vr) { Tasks.mine(maint, checkt, vr) }
    val free = remember(maint, checkt, vr, seeAll) { if (seeAll) Tasks.openOf("", maint, checkt, vr) else emptyList() }
    fun tap(tk: Tasks.Tk) {
        if (tk.kind == "maint") open = maint.firstOrNull { it.s("id") == tk.id }
        else {
            // 옛 앱 switchTab('check')
            onClose()
            Go.tab.value = "check"
        }
    }
    FullPane(t("내 할 일"), onClose) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
            if (mine.isEmpty()) NoneText(t("담당한 작업이 없습니다")) else mine.forEach { TaskLine(it) { tap(it) } }
            if (seeAll && free.isNotEmpty()) {
                OldGHead(t("담당자 없는 업무"), free.size)   // 옛 .ghead · .gcnt
                free.forEach { TaskLine(it) { tap(it) } }
            }
            Spacer(Modifier.height(30.dp))
        }
    }
    open?.let { o -> RecEdit(Kinds.maint, o, false, locked) { open = null } }
}

// 할 일 한 줄 (옛 앱 openMyTasks 의 row)
@Composable
private fun TaskLine(tk: Tasks.Tk, onTap: () -> Unit) {
    // 옛 .fleet{padding 11 12 · 밑줄 #12283e} · .fname{14.5 · 700 · #dfe8f2} · .fsub{12 · #8a97a8 · 위 3}
    val look = lookOf(Store.theme.collectAsState().value)
    val line = OldColor.of(0x12283E, look)
    Column(Modifier.fillMaxWidth().clickable { onTap() }.drawBehind { drawLine(line, Offset(0f, size.height - 0.5f), Offset(size.width, size.height - 0.5f), 1.dp.toPx()) }
        .padding(horizontal = 12.dp, vertical = 11.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(tk.name.ifEmpty { t("(이름 없음)") }, fontSize = 14.5.sp, fontWeight = FontWeight.Bold, color = OldColor.of(0xDFE8F2, look))
            if (tk.late) OChip(t("기한 지남"), "late")
            OChip(t(if (tk.kind == "maint") "정기점검" else "체크리스트"))
        }
        val sub = if (tk.kind == "maint") {
            if (tk.next != null) I18n.tsub("다음 {d}", mapOf("d" to tk.next.toString())) +
                (tk.days?.let { d -> " · " + (if (d < 0) I18n.tsub("{n}일 지남", mapOf("n" to -d)) else I18n.tsub("{n}일 남음", mapOf("n" to d))) } ?: "")
            else t("기록 없음")
        } else tk.grp.trim().let { if (it.isEmpty()) "" else t(it) }
        if (sub.isNotEmpty()) Text(sub, fontSize = 12.sp, color = OldColor.of(0x8A97A8, look))
    }
}
