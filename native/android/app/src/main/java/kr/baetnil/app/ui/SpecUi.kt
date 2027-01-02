package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.ui.draw.alpha
import androidx.compose.foundation.border
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 옛 앱 계류장 › 제원 (openBoat('spec') 25954~25985) 그대로.
//   BOAT_SPEC 의 칸 — 선종에 맞는 것만(only), 이름 옆 도움말(helpBtn('spec_'+k)), 숫자 칸 / 엔진은 글 칸.
//   맨 위 공개 줄(specPubRow), 편집 중이면 [저장] · [날씨 한계값 다시 계산], 덮어써지는 칸(WX_AUTO_KEYS) 표시.
//   값 검사는 옛 specNumOk · SPEC_MAX, 길이를 처음 넣으면 비어 있는 날씨 한계값을 채운다(setBoatSpecUI → applyWxLimits).
object SpecDef {
    // 옛 BOAT_SPEC 의 only
    val ONLY = mapOf("reef1" to "sail", "reef2" to "sail", "reef3" to "sail", "jibDown" to "sail", "sailArea" to "sail", "mastH" to "sail",
        "cruiseKt" to "power", "burnLph" to "power", "planeKt" to "power",
        "maxPax" to "fishing", "fishDepth" to "fishing", "anchorRope" to "fishing", "liveTank" to "fishing")
    val DEF = mapOf("margin" to "1.0")                  // 옛 def
    val TEXT = setOf("engine")                           // 옛 text:true
    val WX_AUTO = listOf("maxWind", "maxGust", "maxWave", "maxPeriod", "minVis", "maxCurrent", "reef1", "reef2", "reef3", "jibDown")
    val MAX = mapOf("loa" to 200.0, "draft" to 20.0, "airDraft" to 100.0, "margin" to 20.0, "fuelTank" to 100000.0,
        "maxWind" to 100.0, "maxGust" to 150.0, "maxWave" to 30.0, "maxPeriod" to 60.0, "minVis" to 100.0,
        "maxCurrent" to 20.0, "reef1" to 100.0, "reef2" to 100.0, "reef3" to 100.0, "jibDown" to 100.0,
        "sailArea" to 2000.0, "mastH" to 120.0, "waterTank" to 100000.0, "cruiseKt" to 100.0, "burnLph" to 2000.0, "planeKt" to 100.0)
    // 옛 specNumOk — 문제가 없으면 null
    fun numOk(k: String, n: Double?): String? {
        if (n == null || !n.isFinite()) return t("숫자를 입력해 주세요.")
        if (n < 0) return t("0보다 작은 값은 입력할 수 없습니다.")
        val mx = MAX[k]
        if (mx != null && n > mx) return I18n.tsub("{n}까지 입력할 수 있습니다.", mapOf("n" to (if (mx % 1.0 == 0.0) mx.toLong().toString() else mx.toString())))
        return null
    }
    fun rows(b: JsonObject): List<Oth.Spec> { val bt = typeBase(b.s("type")).ifEmpty { "other" }; return Oth.SPEC.filter { ONLY[it.k] == null || ONLY[it.k] == bt } }
    fun raw(sp: JsonObject?, k: String): String = (sp?.get(k) as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content ?: ""
}

@Composable
fun SpecScreen(boatId: String, onClose: () -> Unit) {
    BackHandler { onClose() }
    val boats by Store.boats.collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    val b = boats.firstOrNull { it.s("id") == boatId } ?: return
    val look = lookOf(Store.theme.collectAsState().value)
    val grey = OldColor.of(0x7B8794, look)
    val scope = rememberCoroutineScope()
    val sp = b["spec"] as? JsonObject
    // 칸마다 지금 적힌 글 (배를 다시 그려도 사람이 치던 것은 그대로)
    val vals = remember(boatId) { mutableStateMapOf<String, String>().apply { SpecDef.rows(b).forEach { put(it.k, SpecDef.raw(sp, it.k)) } } }
    val errs = remember(boatId) { mutableStateMapOf<String, String>() }
    val bt = typeBase(b.s("type")).ifEmpty { "other" }
    val edit = !locked
    // 옛 setBoatSpec — 비우면 빈 값으로 덮고, 글 칸은 그대로, 숫자는 검사해서 맞을 때만. 저장했으면 true
    fun put(cur: JsonObject, k: String, v: String): JsonObject? {
        val m = ((cur["spec"] as? JsonObject) ?: JsonObject(emptyMap())).toMutableMap()
        val raw = v.trim()
        // ★ 웹 5.74 — 칸을 없애면 클라우드(합쳐서 저장)에는 옛 값이 남아 되살아난다. 빈 값으로 덮어쓴다
        if (raw.isEmpty()) m[k] = JsonPrimitive("")
        else if (k in SpecDef.TEXT) m[k] = JsonPrimitive(raw)
        else {
            val n = raw.replace(',', '.').toDoubleOrNull()
            val bad = SpecDef.numOk(k, n)
            if (bad != null) { errs[k] = t(Oth.SPEC.firstOrNull { it.k == k }?.label ?: k) + " — " + bad; return null }
            m[k] = JsonPrimitive(n!!)
        }
        errs.remove(k)
        return JsonObject(cur + ("spec" to JsonObject(m)))
    }
    // 옛 setBoatSpecUI — 길이를 처음 넣으면 아직 비어 있는 날씨 한계값을 채워 준다(applyWxLimits, 덮어쓰지 않음)
    fun fillWx(o: JsonObject, overwrite: Boolean): Pair<JsonObject, Int> {
        val m = ((o["spec"] as? JsonObject) ?: JsonObject(emptyMap())).toMutableMap()
        val loa = SpecDef.raw(o["spec"] as? JsonObject, "loa").toDoubleOrNull()
        var n = 0
        Wx.suggest(o.s("type") ?: "other", loa).forEach { (k, v) ->
            val have = (m[k] as? JsonPrimitive)?.doubleOrNull ?: 0.0
            if (overwrite || have <= 0) { m[k] = JsonPrimitive(v); n++ }
        }
        return JsonObject(o + ("spec" to JsonObject(m))) to n
    }
    fun one(k: String) {
        if (!edit) return
        val o = put(b, k, vals[k] ?: "") ?: return
        if (k == "loa") {
            val (o2, n) = fillWx(o, false)
            if (n > 0) { Store.saveBoat(o2); SpecDef.WX_AUTO.forEach { kk -> vals[kk] = SpecDef.raw(o2["spec"] as? JsonObject, kk) }; return }
        }
        Store.saveBoat(o)
    }
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClose) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
            Text(t("제원"), style = MaterialTheme.typography.titleLarge)
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            // 옛 specPubRow — 공개 줄은 맨 위 (4.73 사장님: 「공개하고 안하고 버튼 없네」)
            val may = Perm.can(b, "publish", "write")
            // 옛 specPubRow — .mrrow 「공개」 select · 고칠 수 있으면 lvGuide(단계마다 <b>이름</b> 설명, 지금 것 말고는 흐리게), 아니면 b.mrv + .mrm 설명
            val curLv = Pub.specLv(b)
            var lvOpen by remember { mutableStateOf(false) }
            MrRow(t("공개")) {
                if (may && edit) Box(Modifier.weight(1f)) {
                    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable { lvOpen = true }, verticalAlignment = Alignment.CenterVertically) {
                        Text(t(Pub.specLvOne(b).name), Modifier.weight(1f), fontSize = 16.sp, color = OldColor.of(0xF1F7FC, look))
                        Text("▾", fontSize = 11.sp, color = OldColor.of(0x6E8497, look))
                    }
                    DropdownMenu(lvOpen, { lvOpen = false }) {
                        Pub.SPEC_LEVELS.forEach { x -> DropdownMenuItem({ Text(t(x.name), fontSize = 16.sp) }, {
                            lvOpen = false
                            Store.saveBoat(Pub.setPub(b, "spec", when (x.k) { "none" -> JsonPrimitive(false); "full" -> JsonPrimitive("full"); else -> JsonPrimitive(true) })!!)
                        }) }
                    }
                } else Text(t(Pub.specLvOne(b).name), Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = OldColor.of(0xF1F7FC, look))   // 옛 b.mrv th
            }
            if (may && edit) Column(Modifier.padding(start = 14.dp, end = 14.dp, bottom = 8.dp)) {
                Pub.SPEC_LEVELS.forEach { x ->
                    Text(androidx.compose.ui.text.buildAnnotatedString {
                        pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)); append(t(x.name)); pop(); append(" " + t(x.sub))
                    }, Modifier.alpha(if (x.k == curLv) 1f else 0.6f), fontSize = 12.sp, lineHeight = 18.sp, color = OldColor.of(0x8098AD, look))
                }
            } else Text(t(Pub.specLvOne(b).sub), Modifier.padding(start = 14.dp, end = 14.dp, bottom = 8.dp), fontSize = 12.sp, color = OldColor.of(0x7B8794, look))
            SpecDef.rows(b).forEach { d ->
                val auto = d.k in SpecDef.WX_AUTO
                // 옛 BOAT_SPEC 줄 — .mrrow(.mrlbl + 도움말 · 칸) · 다시 계산하면 덮어써지는 칸은 .mrrow.wxauto
                //   (.mrlbl #d8b878 · 칸 바탕 #2a1f0a · 테두리 #b8862f · 글 #f0d79a) · 보기 전용은 b.mrv
                val unit = if (d.unit.isEmpty()) "" else Oth.uSym(t(d.unit))
                val th = OldColor.of(0xF1F7FC, look)
                MrRow(t(d.label), "spec_" + d.k, under = if (errs[d.k] != null) ({ Text(errs[d.k] ?: "", fontSize = 12.5.sp, color = OldColor.of(0xE4756A, look)) }) else null,
                    lc = if (auto) 0xD8B878 else 0x8398AC) {
                    if (!edit) {
                        val v = SpecDef.raw(sp, d.k)
                        Text(if (v.isNotEmpty()) Oth.decL(v) + (if (unit.isEmpty()) "" else " $unit") else "—", Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight(450), color = th)   // 옛 b.mrv 15 · 450 · th
                    } else if (d.k in SpecDef.TEXT) {
                        MrInput(vals[d.k] ?: "", { vals[d.k] = it }, Modifier.weight(1f), true, ph = t("예: Yanmar 4JH4E"))
                        LaunchedEffect(vals[d.k]) { if ((vals[d.k] ?: "") != SpecDef.raw(sp, d.k)) { kotlinx.coroutines.delay(700); one(d.k) } }
                    } else {
                        val shp = RoundedCornerShape(6.dp)
                        Box(Modifier.width(110.dp).then(if (auto) Modifier.background(OldColor.of(0x2A1F0A, look), shp).border(1.dp, OldColor.of(0xB8862F, look), shp).padding(horizontal = 8.dp) else Modifier)) {
                            androidx.compose.foundation.text.BasicTextField(vals[d.k] ?: "", { vals[d.k] = it; errs.remove(d.k) }, Modifier.fillMaxWidth(), singleLine = true,
                                textStyle = androidx.compose.ui.text.TextStyle(fontSize = 16.sp, color = if (auto) OldColor.of(0xF0D79A, look) else th),
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                                cursorBrush = androidx.compose.ui.graphics.SolidColor(th),
                                decorationBox = { inner -> Box(Modifier.heightIn(min = 44.dp), contentAlignment = Alignment.CenterStart) {
                                    if ((vals[d.k] ?: "").isEmpty()) Text(SpecDef.DEF[d.k] ?: "", fontSize = 16.sp, color = OldColor.of(0x7C93A8, look))
                                    inner()
                                } })
                        }
                        if (unit.isNotEmpty()) Text(unit, color = th)
                        Spacer(Modifier.weight(1f))
                        LaunchedEffect(vals[d.k]) { if ((vals[d.k] ?: "") != SpecDef.raw(sp, d.k)) { kotlinx.coroutines.delay(900); one(d.k) } }
                    }
                }
            }
            if (edit) {
                Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally)) {
                    // 옛 saveSpecNow — 칸을 모두 한 번에 저장
                    MiniBtn(t("저장"), blu = true, big = true) {
                        var o = b; var n = 0
                        SpecDef.rows(b).forEach { d -> put(o, d.k, vals[d.k] ?: "")?.let { o = it }; n++ }
                        Store.saveBoat(o)
                        Say.tell(I18n.tsub("제원 {n}개 항목을 저장했습니다.", mapOf("n" to n)), kind = "good")
                    }
                    // 옛 refillWxLimits — 배 길이 · 선종으로 다시 계산 (직접 고친 값도 덮어쓴다)
                    MiniBtn(t("날씨 한계값 다시 계산"), big = true) {
                        scope.launch {
                            val loa = SpecDef.raw(sp, "loa").toDoubleOrNull()
                            val d = Wx.suggest(b.s("type") ?: "other", loa)
                            val list = d.entries.joinToString("\n") { (k, v) ->
                                val s = Oth.SPEC.firstOrNull { it.k == k } ?: return@joinToString ""
                                t(s.label) + " " + Oth.decL(if (v % 1.0 == 0.0) v.toLong().toString() else v.toString()) + Oth.uSym(t(s.unit))
                            }
                            if (!Say.ask(t("배 길이와 선종으로 다시 계산합니다.\n\n") + list + t("\n\n직접 수정하신 값도 이 값으로 덮어씁니다. 계속할까요?"), t("다시 계산"))) return@launch
                            val (o2, _) = fillWx(b, true)
                            Store.saveBoat(o2)
                            SpecDef.WX_AUTO.forEach { kk -> vals[kk] = SpecDef.raw(o2["spec"] as? JsonObject, kk) }
                        }
                    }
                }
                // 옛 .wxdot — 10px 네모(모서리 3 · 테두리 #b8862f · 바탕 #2a1f0a) 뒤에 글 · .mrnone 왼쪽
                Row(verticalAlignment = Alignment.Top) {
                    val sq = RoundedCornerShape(3.dp)
                    Box(Modifier.padding(top = 5.dp, end = 4.dp).size(10.dp).background(OldColor.of(0x2A1F0A, look), sq).border(1.dp, OldColor.of(0xB8862F, look), sq))
                    Text(Rich.safe(t("표시된 칸은 <b>[날씨 한계값 다시 계산]</b> 을 누르면 배 길이·선종으로 <b>덮어써지는</b> 값입니다. 직접 입력하신 값도 바뀝니다.")),
                        fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, look))
                }
            }
            Text(Rich.safe(t(if (bt == "sail") "풍속·파고 한계와 리프 풍속은 배 길이와 선종으로 <b>자동 입력된 값</b>입니다." else "풍속·파고 한계는 배 길이와 선종으로 <b>자동 입력된 값</b>입니다.")
                + " " + t("실제 배와 다를 수 있으니 직접 타 보시고 수정해 주세요.") + "<br>"
                + t("앱이 계산에 사용하는 것은 <b>연료 탱크</b>(잔량 추정) · <b>공기흘수</b>와 <b>교량 안전여유</b>(교량 통과) · <b>날씨 한계값</b>(출항 경고)입니다. 비워 두면 그 계산만 하지 않습니다. 나머지 제원은 <b>배 이력서</b>와 배 소개에 그대로 표시됩니다.")),
                fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, look))   // 옛 .mrnone 왼쪽
            Spacer(Modifier.height(40.dp))
        }
    }
}
