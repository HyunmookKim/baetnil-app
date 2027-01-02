package kr.baetnil.app.ui

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.background
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.border
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.t

/*
 * ===== 배 연락처 (옛 CI_KINDS · CI_MAX · ciList · ciClean · ciRowsHtml · openCiEdit · paintCiEdit · ciSet · ciAdd · ciDel · ciMove · ciSave 그대로)
 *   ★ 자료: b.cinfo = [{ t:종류, v:값, lab:용도, cl:직접 입력한 용도 }] — 맨 위가 대표.
 *     예전 한 칸(b.phone)은 그대로 둔다 — 대표 전화를 늘 b.phone 에도 넣어, 옛 버전 앱 · 옛 공개 사본이 그대로 읽는다.
 *   ★ 공개는 예전처럼 공개 설정 「연락처」 하나가 정한다(기본 꺼짐 — 5.32).
 *   ★★★ 5.36 — 용도(영업용 · 사무용 · 직접 입력한 이름)는 그 연락처 바로 위 이름 자리에. 「직접 입력」 을 고르면 용도 칸 그 자리가 글 칸으로 바뀐다.
 */
object Ci {
    const val MAX = 10
    // 옛 CI_KINDS 의 ph · type
    private val PH = mapOf("tel" to "예: 010-1234-5678", "email" to "예: name@example.com", "insta" to "예: @baetnil", "kakao" to "예: open.kakao.com/o/…",
        "fb" to "예: facebook.com/…", "yt" to "예: youtube.com/@…", "web" to "예: baetnil.com", "etc" to "https://")
    fun ph(k: String) = PH[k] ?: PH["tel"]!!
    fun kb(k: String) = when (k) { "tel" -> KeyboardType.Phone; "email" -> KeyboardType.Email; "insta" -> KeyboardType.Text; else -> KeyboardType.Uri }
    // 옛 ciList — 배의 연락처 목록 (없으면 옛 한 칸을 첫 줄로)
    fun list(b: JsonObject?): List<JsonObject> {
        (b?.get("cinfo") as? JsonArray)?.let { a -> return a.mapNotNull { it as? JsonObject }.filter { (it.s("v") ?: "").trim().isNotEmpty() } }
        val p = (b?.s("phone") ?: "").trim()
        return if (p.isNotEmpty()) listOf(buildJsonObject { put("t", "tel"); put("v", p); put("lab", "") }) else emptyList()
    }
    // 옛 ciClean — 값을 다듬고 맞는지 본다 → (v, err)
    fun clean(kind: String, raw: String): Pair<String, String?> {
        var v = raw.trim()
        if (v.isEmpty()) return "" to null
        if (kind == "tel") return v to (if (Regex("^\\+?[0-9][0-9 ()\\-.]{4,24}$").matches(v)) null else t("전화번호를 확인해 주세요"))
        if (kind == "email") return v to (if (Regex("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$").matches(v)) null else t("이메일 주소를 확인해 주세요"))
        if (kind == "insta") {
            // @아이디만 넣어도 되고 주소를 넣어도 된다 → 아이디만 남긴다 (영문 · 숫자 · 마침표 · 밑줄 30자까지)
            v = v.replace(Regex("^https?://(www\\.)?instagram\\.com/", RegexOption.IGNORE_CASE), "").removePrefix("@").replace(Regex("[/?#].*$"), "")
            return if (Regex("^[A-Za-z0-9._]{1,30}$").matches(v)) v to null else raw.trim() to t("인스타그램 아이디를 확인해 주세요")
        }
        if (!Regex("^https?://", RegexOption.IGNORE_CASE).containsMatchIn(v)) v = "https://$v"
        val host = runCatching { java.net.URI(v).host }.getOrNull()
        if (host == null || !host.contains(".")) return raw.trim() to t("주소를 확인해 주세요")
        if (kind == "kakao" && !Regex("(^|\\.)kakao\\.com$", RegexOption.IGNORE_CASE).containsMatchIn(host))
            return raw.trim() to t("카카오톡 오픈채팅(open.kakao.com) 또는 채널(pf.kakao.com) 주소를 넣어 주세요")
        return v to null
    }
    data class D(val t: String = "tel", val v: String = "", val lab: String = "", val cl: String = "")
}

// 옛 ciRowsHtml — 한 줄 (보기)
@Composable
fun CiRows(list: List<JsonObject>) {
    val uri = LocalUriHandler.current
    // 옛 .cilist{세로 · 사이 6 · 위아래 4 8} · .cirow{rgba(255,255,255,.045) · 모서리 12 · 10 13 · 사이 3}
    //   .cikind{12px var(--tm)} · a.mrv.cival{15px · 450 · var(--th)}
    val lk = lookOf(Store.theme.collectAsState().value)
    Column(Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        list.forEachIndexed { i, c ->
            val lab = Oth.ciLabName(c)
            val h = Oth.ciHref(c)
            Column(Modifier.fillMaxWidth().background(OldColor.of(0xFFFFFF, 0.045, lk), RoundedCornerShape(12.dp))
                .clickable(enabled = h != null) { runCatching { uri.openUri(h!!) } }
                .padding(horizontal = 13.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(t(Oth.ciKindName(c.s("t") ?: "tel")) + (if (lab.isEmpty()) "" else " · $lab"), fontSize = 12.sp, color = OldColor.of(0x6E8497, lk))
                    if (i == 0 && list.size > 1) OChip(t("대표"), "good")
                }
                Text(Oth.ciShow(c), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, lk))
            }
        }
    }
}

// 옛 openBoat('info') — 연락처 줄 · 목록 · 공개 안내
@Composable
fun BoatCiRow(b: JsonObject, locked: Boolean, onEdit: () -> Unit) {
    val list = Ci.list(b)
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        // 옛 .mrrow — .mrlbl 「연락처」 · 빈 칸 · [연락처 수정](.minib.edt.blu)
        MrRow(t("연락처")) {
            Spacer(Modifier.weight(1f))
            if (!locked) MiniBtn(t(if (list.isNotEmpty()) "연락처 수정" else "+ 연락처 추가"), blu = true, onClick = onEdit)
        }
        if (list.isNotEmpty()) CiRows(list)
        Text(t(if (Pub.pubOn(b, "phone")) "배 공개 설정에서 연락처가 켜져 있습니다. 「남의 배」에서 이 번호가 표시됩니다."
               else "배 공개 설정에서 연락처를 켜야 다른 사람에게 표시됩니다. 켜지 않으면 공개되지 않습니다."), fontSize = 12.5.sp, lineHeight = 21.sp,
            color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 왼쪽
    }
}

// 옛 paintCiEdit — 구글 주소록처럼 줄마다 종류 · 용도 · 내용, 아래 「+ 연락처 추가」
@Composable
fun CiEditScreen(b: JsonObject, onClose: () -> Unit) {
    BackHandler { onClose() }
    val draft = remember { mutableStateListOf<Ci.D>().apply {
        Ci.list(b).forEach { c -> add(Ci.D(c.s("t") ?: "tel", c.s("v") ?: "", c.s("lab") ?: "", c.s("cl") ?: "")) }
        if (isEmpty()) add(Ci.D())
    } }
    val errs = remember { mutableStateMapOf<Int, String>() }
    fun save() {
        errs.clear()
        val out = ArrayList<JsonObject>()
        draft.forEachIndexed { i, c ->
            val (v, e) = Ci.clean(c.t, c.v)
            if (e != null) { errs[i] = e; return@forEachIndexed }
            if (v.isEmpty()) return@forEachIndexed           // 빈 줄은 버린다
            val cl = c.cl.trim().take(20)
            out.add(buildJsonObject {
                put("t", c.t); put("v", v)
                if (c.lab.isNotEmpty() && !(c.lab == "custom" && cl.isEmpty())) put("lab", c.lab)
                if (c.lab == "custom" && cl.isNotEmpty()) put("cl", cl)
            })
        }
        if (errs.isNotEmpty()) return
        val tel = out.firstOrNull { it.s("t") == "tel" }
        Store.saveBoat(JsonObject(b + mapOf("cinfo" to JsonArray(out), "phone" to JsonPrimitive(tel?.s("v") ?: ""))))   // 옛 버전 · 옛 공개 사본이 읽는 한 칸
        Say.snack(t("저장했습니다"), "good")
        onClose()
    }
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            // 옛 ciEdit .nvbar — [취소](.tab.nvL) · 제목 · [저장](.tab.on.nvsave 800)
            OldFilter(false, onClose, { Text(t("취소")) })
            Text(t("연락처 수정"), Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 17.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
            OldFilter(true, { save() }, { Text(t("저장"), fontWeight = FontWeight.ExtraBold) })
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(t("맨 위 연락처가 대표 연락처입니다.") + " " + t("공개 설정에서 연락처를 켜야 다른 사람에게 표시됩니다."),
                fontSize = 12.5.sp, lineHeight = 1.7.em, color = OldColor.of(0x7C93A8, lookOf(Store.theme.value)))   /* 옛 .mrnone 왼쪽 */
            draft.forEachIndexed { i, c -> CiLine(draft, i, c, errs[i]) }
            // 옛 .mrrow(padding 10 0) [+ 연락처 추가](.tab)
            if (draft.size < Ci.MAX) Box(Modifier.padding(vertical = 10.dp)) {
                val lk = lookOf(Store.theme.collectAsState().value)
                Text(t("+ 연락처 추가"), Modifier.oldTab(false, lk) { draft.add(Ci.D()) }, fontSize = 13.sp, color = OldColor.of(0xD6E2EC, lk))
            }
            Spacer(Modifier.height(40.dp))
        }
    }
}

@Composable
private fun CiLine(draft: SnapshotStateList<Ci.D>, i: Int, c: Ci.D, err: String?) {
    val lk = lookOf(Store.theme.collectAsState().value)
    // 옛 .ciedit{bg rgba(255,255,255,.045) · radius 14 · padding 12 · gap 8} — 바깥 줄 사이 12 = 옛 margin 9 0 (겹침) 과 비슷
    Column(Modifier.fillMaxWidth().background(OldColor.of(0xFFFFFF, 0.045, lk), RoundedCornerShape(14.dp)).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {   // 옛 .ciline{gap 6}
            CiMenu(t(Oth.ciKindName(c.t)), Oth.CI_KINDS, Modifier.weight(1f)) { draft[i] = c.copy(t = it) }
            if (c.lab == "custom") Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
                // 옛 .cicus — 칸 안 오른쪽 끝에 ▾(.cicx 30×34 · 15px #9ed0f5)
                CiField(c.cl, { v -> draft[i] = c.copy(cl = v.take(20)) }, t("직접 입력"), 15, KeyboardType.Text, lk,
                    Modifier.fillMaxWidth(), PaddingValues(start = 8.dp, end = 34.dp))
                Box(Modifier.padding(end = 4.dp).size(30.dp, 34.dp).clickable { draft[i] = c.copy(lab = "") }, contentAlignment = Alignment.Center) {
                    Text("▾", fontSize = 15.sp, color = OldColor.of(0x9ED0F5, lk))      // ▾ 를 누르면 다시 목록에서 고른다
                }
            }
            else CiMenu(t(Oth.CI_LABS.firstOrNull { it.first == c.lab }?.second ?: "선택 안 함"), Oth.CI_LABS, Modifier.weight(1f)) { draft[i] = c.copy(lab = it) }
        }
        // 옛 .ciinput{16px · padding 10 12 · min-height 44 · radius 10 · bg #0c1e30 · border #24486c}
        CiField(c.v, { v -> draft[i] = c.copy(v = v) }, t(Ci.ph(c.t)), 16, Ci.kb(c.t), lk, Modifier.fillMaxWidth(), PaddingValues(horizontal = 12.dp, vertical = 10.dp))
        if (err != null) Text(err, fontSize = 12.5.sp, color = OldColor.of(0xE4756A, lk))   // 옛 .ferr
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.End), verticalAlignment = Alignment.CenterVertically) {
            // 옛 .ciline — [위로 이동](.minib) 또는 「대표」 · [삭제](.minib.red)
            if (i > 0) MiniBtn(t("위로 이동")) { val x = draft.removeAt(i); draft.add(i - 1, x) } else OChip(t("대표"), "good")
            MiniBtn(t("삭제"), red = true) { draft.removeAt(i) }
        }
    }
}

// 옛 .cisel · .ciinput 의 칸 모양 — radius 10 · bg #0c1e30 · border #24486c · 글자 #dfe8f2 · min-height 44
private fun Modifier.ciBox(lk: Look): Modifier =
    this.heightIn(min = 44.dp).background(OldColor.of(0x0C1E30, lk), RoundedCornerShape(10.dp))
        .border(1.dp, OldColor.of(0x24486C, lk), RoundedCornerShape(10.dp))

@Composable
private fun CiField(v: String, on: (String) -> Unit, ph: String, size: Int, kb: KeyboardType, lk: Look, m: Modifier, pad: PaddingValues) {
    BasicTextField(v, on, m.ciBox(lk), singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = kb),
        textStyle = TextStyle(fontSize = size.sp, color = OldColor.of(0xDFE8F2, lk)), cursorBrush = SolidColor(OldColor.of(0xDFE8F2, lk)),
        decorationBox = { inner ->
            Box(Modifier.padding(pad), contentAlignment = Alignment.CenterStart) {
                if (v.isEmpty()) Text(ph, fontSize = size.sp, color = OldColor.of(0x7B8794, lk), maxLines = 1)
                inner()
            }
        })
}

@Composable
private fun CiMenu(cur: String, opts: List<Pair<String, String>>, m: Modifier, onPick: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val lk = lookOf(Store.theme.collectAsState().value)
    Box(m) {
        // 옛 .cisel{15px · padding 0 8}
        Box(Modifier.fillMaxWidth().ciBox(lk).clickable { open = true }.padding(horizontal = 8.dp), contentAlignment = Alignment.CenterStart) {
            Text("$cur ▾", fontSize = 15.sp, maxLines = 1, color = OldColor.of(0xDFE8F2, lk))
        }
        DropdownMenu(open, { open = false }) {
            opts.forEach { (k, n) -> DropdownMenuItem({ Text(t(n), fontSize = 16.sp) }, { onPick(k); open = false }) }
        }
    }
}
