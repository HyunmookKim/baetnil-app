@file:OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 배 공개 화면 — 옛 앱 pubLvRow · lvGuide · pubGateBox · pubGateOn · posLvRow · howPubRow · openPublish ·
//   setPubUI · setListedUI · setBizUI · specLvSet · setTrkHide · trkHideRows 그대로.
//   ★ 공개 스위치가 둘이다 (기록 하나하나의 것과 배 전체의 것). 배 쪽이 꺼져 있으면 왜 안 나가는지 그 자리에서 말하고,
//     켜는 단추를 같이 둔다 (옛 4.68).

private val ui = MainScope()

// 옛 앱 setPubUI — 권한을 보고, 배를 저장하면 공개 사본도 같이 다시 만든다 (Store.saveBoat → Pub.refresh)
private fun setPubUI(b: JsonObject, key: String, on: JsonElement, noPerm: String = "권한이 없습니다"): Boolean {
    if (!Perm.can(b, "publish", "write")) { Say.tell(t(noPerm)); return false }
    val nb = Pub.setPub(b, key, on) ?: return false
    Store.saveBoat(nb)
    return true
}

@Composable
private fun hwarnColor() = OldColor.of(0xE9A79E, lookOf(Store.theme.collectAsState().value))
@Composable
private fun greyColor() = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value))

// 옛 앱 pubGateBox — 배 공개설정에서 그 항목이 꺼져 있으면 왜 안 나가는지 말하고 켜는 단추를 둔다
@Composable
fun PubGateBox(key: String, edit: Boolean) {
    val b by Store.boat.collectAsState(initial = null)
    val bb = b ?: return
    if (Pub.pubOn(bb, key)) return
    val nm = t(Pub.KEYS.firstOrNull { it.k == key }?.name ?: key)
    Column(Modifier.fillMaxWidth().padding(bottom = 4.dp)) {
        Text(I18n.tsub("배 공개설정에서 「{name}」이(가) 꺼져 있어 아직 공개되지 않습니다.", mapOf("name" to nm)),
            fontSize = 13.sp, lineHeight = 21.sp, color = hwarnColor())
        if (edit) PlainButton({
            // 옛 앱 pubGateOn
            if (setPubUI(bb, key, JsonPrimitive(true)))
                Say.tell(I18n.tsub("{name} 공개를 켰습니다. 잠시 뒤 남의 배에 실립니다.", mapOf("name" to nm)), kind = "good")
        }, Modifier.padding(top = 8.dp)) { Text(I18n.tsub("{name} 공개 켜기", mapOf("name" to nm))) }
    }
}

// 옛 앱 lvGuide — 단계마다 한 줄, 지금 단계만 진하게
@Composable
fun LvGuide(levels: List<Pub.Lv>, cur: String, note: String) {
    Column(Modifier.fillMaxWidth()) {
        levels.forEach { x ->
            Row(Modifier.alpha(if (x.k == cur) 1f else .6f)) {
                Text(buildString { append(t(x.name)); append(" ") }, fontWeight = FontWeight.Bold, fontSize = 13.sp, lineHeight = 20.sp)
                Text(t(x.sub), fontSize = 13.sp, lineHeight = 20.sp)
            }
        }
        if (note.isNotEmpty()) Text(t(note), Modifier.alpha(.6f), fontSize = 13.sp, lineHeight = 20.sp)
    }
}

// 고르는 줄 — 기록 창의 다른 「고르기」 칸과 같은 모양 (이름 위 · 단추 · 펼침)
@Composable
private fun PickRow(label: String, opts: List<Pair<String, String>>, cur: String, edit: Boolean, onPick: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Column {
        Text(t(label), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (!edit) { Text(t(opts.firstOrNull { it.first == cur }?.second ?: ""), fontWeight = FontWeight.Bold); return@Column }
        Box {
            PlainButton({ open = true }, Modifier.fillMaxWidth()) { Text(t(opts.firstOrNull { it.first == cur }?.second ?: "")) }
            DropdownMenu(open, { open = false }) {
                opts.forEach { (v, l) -> DropdownMenuItem({ Text(t(l)) }, { open = false; onPick(v) }) }
            }
        }
    }
}

// 옛 앱 pubLvRow — 항해일지 · 정비수첩 · 리뷰가 같은 문을 쓴다
@Composable
fun PubLvRow(ty: String, o: JsonObject, gateKey: String, note: String, edit: Boolean, set: (JsonObject) -> Unit) {
    val k = Pub.mrLv(ty, o)
    val one = Pub.pubLvOne(k)
    PickRow("공개", Pub.PUB_LEVELS.map { it.k to it.name }, k, edit) { v ->
        // 옛 앱 pubLvSet — 공개로 돌릴 때만 거른다. 비공개로 되돌리는 것은 언제나 된다.
        if (v != "none" && !Pub.badOk(Pub.pubTexts(o))) return@PickRow
        set(Pub.withLv(o, v))
    }
    if (k != "none") PubGateBox(gateKey, edit)
    if (edit) LvGuide(Pub.PUB_LEVELS, k, note)
    else Text(t(one.sub) + if (note.isNotEmpty()) " " + t(note) else "", fontSize = 13.sp, color = greyColor())
}

// 옛 앱 howPubRow — 정비수첩은 단계를 적어야 공개 줄이 나온다
const val HOW_PUB_NOTE = "절차·사진·난이도·걸린 시간·비용·메모가 함께 공개됩니다. 전화번호처럼 다른 사람에게 보이면 안 되는 내용은 메모에 쓰지 마세요."
@Composable
fun HowPubRow(o: JsonObject, edit: Boolean, set: (JsonObject) -> Unit) {
    if (Gear.howSteps(o).isEmpty()) return
    PubLvRow("mlog", o, "maint", HOW_PUB_NOTE, edit, set)
}

// 옛 앱 posLvRow — 배의 항해일지 공개가 꺼져 있으면 안 나온다
@Composable
fun PosLvRow(o: JsonObject, edit: Boolean, set: (JsonObject) -> Unit) {
    val b by Store.boat.collectAsState(initial = null)
    if (!Pub.pubOn(b, "voyage")) return
    val cur = Pub.posLv(o)
    val one = Pub.posLvOne(o)
    PickRow("위치 공개", Pub.POS_LEVELS.map { it.k to it.name }, cur, edit) { v -> set(JsonObject(o + ("posLv" to JsonPrimitive(v)))) }
    Text(t(one.sub) + if (cur != "exact") "\n" + t("항적과 중간 기록의 위치도 함께 비공개됩니다. 하나라도 공개되면 나머지 위치를 알 수 있기 때문입니다.") else "",
        fontSize = 13.sp, lineHeight = 20.sp, color = greyColor())
}

// ── 이 항해의 항적 공개 (옛 앱 trkPubBox · trkPubToggle — www/index.html 35299~35328)
//   ★ 공개 항해일지에 지나온 길을 보일지 항해마다 고른다. 출발·도착 근처는 가린다 (trkPublicLine).
//   보기 전용이면 스위치는 흐리게 남고 눌리지 않는다 (옛 body.locked .notisw[data-lkro] — pointer-events:none · opacity .45).
@Composable
fun TrkPubBox(o: JsonObject, set: (JsonObject) -> Unit) {
    val b by Store.boat.collectAsState(initial = null)
    val locked by Store.locked.collectAsState()
    if (Ride.isPlan(o)) return
    if (b == null || !Pub.pubOn(b, "voyage")) return
    val pts = (o["trk"] as? JsonArray)?.size ?: 0
    if (pts < 2) return                        // 그릴 항적이 없다
    val on = (o["pubTrk"] as? JsonPrimitive)?.booleanOrNull == true
    val nm = Pub.trkHideNm(b)
    val nmS = if (nm % 1.0 == 0.0) nm.toLong().toString() else nm.toString()
    val kept = if (on) Pub.trkPublicLine(o, nm)?.size ?: 0 else 0
    Row(verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(t("항적 표시"), fontWeight = FontWeight.Bold)
            Text(if (on) I18n.tsub("출발·도착 지점 반경 {n}해리를 가리고 {k}개 지점을 표시합니다", mapOf("n" to nmS, "k" to kept.toString()))
                 else t("공개 항해일지에 지나온 경로를 표시합니다"), fontSize = 14.sp, color = greyColor())
        }
        Box(Modifier.alpha(if (locked) 0.45f else 1f)) { NotiSw(on) {   // 옛 .notisw (trkPubToggle) · 보기 전용 .45
            if (locked) return@NotiSw
            ui.launch {
                if (!needEdit("항적 공개 여부를 변경합니다.")) return@launch
                val x = JsonObject(o + ("pubTrk" to JsonPrimitive(!on)))
                set(x); kr.baetnil.app.Trk.saveVoyage(x)      // 저장하면 공개 자료도 다시 올라간다 (옛 pushPublic)
            }
        } }
    }
    if (on) Text(t("배의 계류 위치는 공개되지 않습니다. 가림 반경은 메뉴 › 계류장 › 공개설정에서 변경할 수 있습니다."),
        Modifier.fillMaxWidth().padding(top = 14.dp), fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 왼쪽
}

// ── 배 정보의 공개 두 줄 (옛 앱 openBoat('info') — 배 둘러보기 · 영업용)
@Composable
fun BoatPubRows(b: JsonObject, onPublish: () -> Unit) {
    val canPub = Perm.can(b, "publish", "write")
    val biz = Pub.pubOn(b, "biz")
    val locked by Store.locked.collectAsState()
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(t("배 둘러보기"), Modifier.width(80.dp), fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.26.sp, color = OldColor.of(0x8398AC, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrlbl
        Text(t(if (Pub.isPublic(b)) "켜짐" else "꺼짐"), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x8098AD, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrm
        if (canPub) MiniBtn(t("배 공개 설정"), blu = true, onClick = onPublish)   // 옛 .minib.blu
    }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(t("영업용"), Modifier.width(80.dp), fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 1.26.sp, color = OldColor.of(0x8398AC, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrlbl
        Text(t(if (biz) "영업용 배입니다" else "개인 배입니다"), Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x8098AD, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrm
        // 옛 .edt — 보기 전용이면 감춘다
        if (canPub && !locked) MiniBtn(t(if (biz) "개인용으로 전환" else "영업용으로 전환"), blu = !biz, grn = biz) { setBiz(b, !biz) }   // 옛 .minib.edt grn/blu
    }
    Text(Rich.safe(t(if (biz) "커뮤니티 <b>배 둘러보기 › 영업</b> 에 게시되어 있습니다. 손님이 검색해 볼 수 있습니다."
        else "낚싯배·유어선·체험처럼 손님을 받는 배라면 켜 주세요. <b>배 둘러보기 › 영업</b> 에 게시됩니다.") + "\n" +
        t("나중에 사정이 바뀌면 여기서 언제든 되돌릴 수 있습니다.")), fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrnone 왼쪽
}

// 옛 앱 setBizUI — 켤 때는 한 번 묻고, 배 둘러보기를 꺼 두었으면 같이 켠다
private fun setBiz(b: JsonObject, on: Boolean) {
    if (!Perm.can(b, "publish", "write")) { Say.tell(t("공개 설정을 바꿀 권한이 없습니다")); return }
    ui.launch {
        if (on && !Say.ask(t("영업 배로 켜면 배 이름과 선종이 공개됩니다.\n\n")
                + t("커뮤니티 › 배 둘러보기 › 영업에 표시되어 손님이 찾아볼 수 있습니다.\n")
                + t("(물품 위치·좌표·회비·개인 메모는 켜도 공개되지 않습니다)\n\n계속할까요?"), ok = t("켜기"))) return@launch
        var nb = b
        if (on && ((b["pub"] as? JsonObject)?.get("listed") as? JsonPrimitive)?.booleanOrNull == false) nb = Pub.setListed(nb, true)
        Pub.setPub(nb, "biz", JsonPrimitive(on))?.let { Store.saveBoat(it) }
    }
}

// ── 배 공개 설정 (옛 앱 openPublish)
@Composable
fun PublishScreen(boatId: String, onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val boats by Store.boats.collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    val b = boats.firstOrNull { it.s("id") == boatId }
    val edit = !locked
    var intro by remember { mutableStateOf(false) }
    if (intro) { IntroPage(boatId) { intro = false }; return }
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClose) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
            Text(t("배 공개 설정"), style = MaterialTheme.typography.titleLarge)
        }
        if (b == null) return@Column
        val grey = greyColor()
        fun need(): Boolean { if (!Perm.can(b, "publish", "write")) { Say.tell(t("공개 설정을 바꿀 권한이 없습니다")); return false }; return true }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, top = 14.dp, bottom = 16.dp)) {   // 옛 #mrPanel 14px 20px · 줄 사이 없음
            val shown = Pub.isPublic(b)
            // 맨 위 — 배 둘러보기에 표시 (옛 4.x listed)
            OnOffRow(t("배 둘러보기에 표시"), t(if (shown) "지금 커뮤니티 › 배 둘러보기에 이 배가 보입니다."
                else "지금 배 둘러보기에 이 배가 보이지 않습니다. 아래 항목 설정은 그대로 남아 있어, 다시 켜면 그대로 공개됩니다."), shown, edit, master = true) { on ->
                if (need()) Store.saveBoat(Pub.setListed(b, on))
            }
            val listedOff = ((b["pub"] as? JsonObject)?.get("listed") as? JsonPrimitive)?.booleanOrNull == false
            val head = if (shown) "<b>" + t("지금 공개 중입니다.") + "</b> " + t("배 이름과 선종은 항상 함께 보입니다.")
                else "<b>" + t("지금은 비공개입니다.") + "</b> " + (if (listedOff) "" else t("하나라도 켜면 배 둘러보기에 표시됩니다."))
            Text(Rich.safe(head + "<br>" + t("물품 위치, 좌표, 회비, 개인 메모는 <b>켜도 공개되지 않습니다.</b>")),
                Modifier.padding(top = 26.dp), fontSize = 12.5.sp, lineHeight = 1.7.em, color = OldColor.of(0x7C93A8, lookOf(Store.theme.value)))   /* 옛 .mrnone 왼쪽 */
            Pub.KEYS.forEach { k ->
                if (k.k == "spec") {
                    // 옛 — 제원도 .permrow, 오른쪽 .permbtns 에 세 단계 .permb
                    PermRow(t(k.name), t(Pub.specLvOne(b).sub)) {
                            Pub.SPEC_LEVELS.forEach { x ->
                                val on = Pub.specLv(b) == x.k
                                // 옛 .lkro — 보기 전용이면 고른 것 하나만 글자로 남긴다
                                if (!edit) { if (on) Text(t(x.name), fontSize = 12.sp, modifier = Modifier.padding(horizontal = 6.dp), color = OldColor.of(0x8098AD, lookOf(Store.theme.value))); return@forEach }
                                val go = { if (edit && need()) Store.saveBoat(Pub.setPub(b, "spec", when (x.k) { "none" -> JsonPrimitive(false); "full" -> JsonPrimitive("full"); else -> JsonPrimitive(true) })!!) }
                                PermB(t(x.name), on) { go() }
                            }
                    }
                } else OnOffRow(t(k.name), t(k.sub), Pub.pubOn(b, k.k), edit) { on ->
                    // 옛 앱 — 이 화면의 영업용 줄은 묻지 않고 바로 (묻는 것은 배 정보의 「영업용으로 전환」)
                    if (need()) Store.saveBoat(Pub.setPub(b, k.k, JsonPrimitive(on))!!)
                }
            }
            // 옛 앱 trkHideRows — 항해일지를 켰을 때만
            if (Pub.pubOn(b, "voyage")) {
                // 옛 trkHideRows — .notilbl 「항적 숨기기」 · .optrow.lkro 「가림 반경」 + .optb · .mrnone 설명
                val tlk = lookOf(Store.theme.value)
                Text(t("항적 숨기기"), Modifier.padding(start = 12.dp, end = 12.dp, top = 14.dp, bottom = 2.dp), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = OldColor.of(0x7B8794, tlk))   // 옛 .notilbl
                val cur = Pub.trkHideNm(b)
                Row(Modifier.padding(top = 9.dp, bottom = 17.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {   // 옛 .mrrow.optrow margin 7 0 · padding 2 0 10
                    Text(t("가림 반경"), Modifier.width(74.dp).padding(top = 10.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, tlk))
                    FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Pub.TRK_HIDE.forEach { v ->
                        val label = if (v > 0) I18n.tsub("{n}해리", mapOf("n" to (if (v % 1.0 == 0.0) v.toLong().toString() else v.toString()))) else t("없음")
                        if (!edit) { if (cur == v) Text(label, fontSize = 13.sp, modifier = Modifier.padding(top = 10.dp)); return@forEach }   // 옛 .lkro
                        OptB(label, cur == v) { if (edit && need()) Store.saveBoat(JsonObject(b + ("trkHide" to (if (v % 1.0 == 0.0) JsonPrimitive(v.toLong()) else JsonPrimitive(v))))) }
                    }
                    }
                }
                Text(t("항적을 켠 항해는 출발·도착 지점에서 이 반경 안의 항적을 잘라내고 표시합니다. 배의 계류 위치를 가리기 위한 것입니다."),
                    Modifier.padding(top = 26.dp), fontSize = 12.5.sp, lineHeight = 1.7.em, color = OldColor.of(0x7C93A8, tlk))   // 옛 .mrnone 왼쪽
            }
            // 옛 openPublish 맨 아래 — 「소개 페이지 작성」 (옛 openIntro — 쓸 권한이 없으면 열지 않고 말해 준다)
            Row(Modifier.fillMaxWidth().padding(vertical = 14.dp), horizontalArrangement = Arrangement.Center) {
                MiniBtn(t("소개 페이지 작성"), big = true) { if (Perm.can(b, "publish", "write")) intro = true else Say.tell(t("권한이 없습니다")) }   /* 옛 .mrbtn.big */
            }
            Spacer(Modifier.height(40.dp))
        }
    }
}

// 옛 앱 permrow — 이름 · 밑에 설명 · 오른쪽 [끄기][켜기] (잠겨 있으면 「켜짐」/「꺼짐」 글자만)
//   .permrow{padding:9px 12px; border-bottom #12283e} · .permname{#dfe8f2; 13.5px} · .permsub{#93AABD; 11.5px; margin-top 2px}
//   맨 위 「배 둘러보기에 표시」 는 .pubmaster .permname{16px; 800}
@Composable
private fun OnOffRow(name: String, sub: String, on: Boolean, edit: Boolean, master: Boolean = false, set: (Boolean) -> Unit) {
    PermRow(name, sub, master) {
        if (!edit) Text(t(if (on) "켜짐" else "꺼짐"), Modifier.padding(horizontal = 6.dp), fontSize = 12.sp, color = OldColor.of(0x8098AD, lookOf(Store.theme.value)))
        else {
            PermB(t("끄기"), !on) { if (on) set(false) }
            PermB(t("켜기"), on) { if (!on) set(true) }
        }
    }
}

@Composable
fun PermRow(name: String, sub: String, master: Boolean = false, btns: @Composable RowScope.() -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    // 옛 .pubmaster{바탕 rgba(156,198,232,.08) · 모서리 14 · 14px 15px · 위 6 아래 4}
    val mm = if (master) Modifier.padding(top = 6.dp, bottom = 4.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(14.dp)).background(OldColor.of(0x9CC6E8, 0.08, look)) else Modifier
    Column(Modifier.fillMaxWidth().then(mm)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = if (master) 15.dp else 12.dp, vertical = if (master) 14.dp else 9.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Column(Modifier.weight(1f)) {
                Text(name, fontSize = if (master) 16.sp else 13.5.sp, fontWeight = if (master) FontWeight.ExtraBold else FontWeight.Normal, color = OldColor.of(0xDFE8F2, look))
                if (sub.isNotEmpty()) Text(sub, Modifier.padding(top = 2.dp), fontSize = 11.5.sp, color = OldColor.of(0x93AABD, look))
            }
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically, content = btns)
        }
        HorizontalDivider(color = OldColor.of(0x12283E, look))
    }
}

// 옛 .permb{#0c1e30; 선 #24486c; 모서리 7; #8ab4d8; 11.5px; 6px 9px} · .permb.on{#2a5a8a; 선 #4ad9ff; #dff2ff}
@Composable
fun PermB(label: String, on: Boolean, enabled: Boolean = true, onClick: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(7.dp)
    Box(Modifier.alpha(if (enabled) 1f else 0.4f).heightIn(min = 32.dp).clip(sh).background(OldColor.of(if (on) 0x2A5A8A else 0x0C1E30, look))
        .border(1.dp, OldColor.of(if (on) 0x4AD9FF else 0x24486C, look), sh).clickable(enabled = enabled, onClick = onClick).padding(horizontal = 9.dp, vertical = 6.dp),
        contentAlignment = Alignment.Center) {
        Text(label, fontSize = 11.5.sp, color = OldColor.of(if (on) 0xDFF2FF else 0x8AB4D8, look), maxLines = 1)
    }
}
