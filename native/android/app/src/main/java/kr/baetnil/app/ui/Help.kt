package kr.baetnil.app.ui

import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.foundation.background
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kr.baetnil.app.data.Store
import kr.baetnil.app.data.Berth
import kr.baetnil.app.I18n
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import kr.baetnil.app.t

// ★ 옛 앱 도움말 (HELP · helpBtn · openHelp · closeHelp) 그대로.
//   개념 설명은 화면에 늘 띄우면 방해가 되고, 아예 없으면 처음 쓰는 사람이 막힌다. 필요한 자리에 작은 물음표를 두고 누를 때만 펼친다.
//   ★★★ 4.102 — 화면이 스스로 말하게 고쳤으니 도움말은 **화면에 안 적히는 것**만 담는다.
//   본문은 옛 사전의 조각을 하나씩 번역해 잇는다 (옛 앱 t(…) + t(…) 그대로 — 조각이 곧 사전 낱말이다).
object Help {
    private val HELP: Map<String, Pair<String, List<String>>> = mapOf(
        "maintVsRepair" to ("정기점검과 수리목록" to listOf(
            "<b>정기점검</b>은 주기가 정해진 일입니다. 엔진오일 6개월, 아연 아노드 12개월처럼 때가 되면 해야 하는 작업을 등록해 두면 남은 기간을 알려 드립니다.<br><br>",
            "<b>수리목록</b>은 고장이 생겼을 때 기록합니다. 발견한 날부터 고칠 때까지의 상태(고장 → 진행 중 → 완료)를 관리합니다.<br><br>",
            "주기적으로 하는 일이면 정기점검, 갑자기 생긴 문제면 수리목록이라고 생각하시면 됩니다.")),
        "cycle" to ("점검 주기" to listOf(
            "반복 주기를 정합니다. 단위는 <b>일 · 주 · 개월</b> 중에서 선택할 수 있습니다.<br><br>",
            "마지막 점검일을 입력하면 다음 예정일이 자동으로 계산되고, 목록에 남은 기간이 표시됩니다. ",
            "기한이 지나면 빨간색, 30일 이내면 노란색으로 나타납니다.<br><br>",
            "노란색이 되는 날은 항목마다 「임박」 칸에서 바꿀 수 있습니다.<br><br>",
            "<b>엔진 시간</b>: 엔진 가동 시간 기준으로 하는 작업이면 오른쪽 칸에 입력합니다. ",
            // ★ 여기에 숫자 보기를 적지 않는다 (사장님이 정하신 것 14)
            "<b>주기는 엔진마다 다릅니다.</b> 얀마·볼보펜타·베타·나니·선외기가 다 다르고, 같은 회사라도 기종마다 다릅니다. ",
            "<b>내 엔진 설명서의 정비 주기표</b>를 보고 그 숫자를 입력하세요. 앱이 임의로 숫자를 정하지 않습니다.<br><br>",
            "시간은 앱의 <b>엔진 가동 기록</b>과 항해일지의 가동시간을 합해서 계산합니다. 계기판 수치를 따로 입력할 필요가 없습니다.")),
        "pin" to ("도면 핀" to listOf(
            "항목이 배의 어느 위치인지 도면에 표시해 둘 수 있습니다.<br><br>",
            "항목을 연 뒤 <b>핀 지정</b>을 누르고 도면에서 그 위치를 누르면 됩니다.",
            "등록한 뒤에는 <b>도면에서 보기</b>로 그 위치를 확대해서 볼 수 있습니다.<br><br>",
            "처음 정비하는 곳이나, 다른 사람에게 위치를 알려 줄 때 유용합니다.")),
        "seed" to ("초안 표시" to listOf(
            "앱에 기본으로 들어 있는 항목입니다. 일반적인 정비 주기를 참고용으로 넣은 것이며, 실제 주기는 배마다 다릅니다.<br><br>",
            "설명서를 확인하고 주기와 내용을 배에 맞게 수정해 주세요. 한 번이라도 수정하면 초안 표시가 사라집니다.")),
        "model" to ("제조사 · 모델 · 연식" to listOf(
            "배의 제조사와 모델, 건조 연도입니다. 예를 들어 <b>Beneteau · First 45f5 · 1991</b> 처럼 입력합니다.<br><br>",
            "나중에 정비 문제로 도움을 구할 때, 상대방이 배를 알아야 정확한 답을 받을 수 있습니다. ",
            "같은 모델을 사용하는 사람의 경험도 그만큼 잘 맞습니다.<br><br>",
            "모르면 비워 두어도 됩니다. 선체나 엔진룸의 명판, 선박검사증에서 확인할 수 있습니다.")),
        "status" to ("수리 상태" to listOf(
            "<b>고장</b>은 발견했지만 아직 손대지 않은 상태입니다.<br>",
            "<b>진행 중</b>은 부품을 주문했거나 작업을 시작한 상태입니다.<br>",
            "<b>완료</b>로 바꾸면 완료일이 기록되고 목록 아래로 접힙니다.<br><br>",
            "고장난 곳을 사진과 함께 남겨 두면 나중에 같은 문제가 생겼을 때 참고가 됩니다.")),
    )
    // 옛 BOAT_SPEC 의 help — 제원 도움말은 BOAT_SPEC 에서 가져온다 (spec_<칸>)
    val SPEC_HELP: Map<String, String> = mapOf(
        "loa" to "배의 전체 길이입니다. 계류 자리를 알아보거나 입출항 신고를 할 때 사용됩니다.",
        "draft" to "수면 아래로 잠기는 깊이입니다. 수심이 얕은 곳을 지날 때 기준이 됩니다.",
        "airDraft" to "수면부터 배의 가장 높은 곳까지의 높이입니다. 안테나를 포함한 실측값을 입력해 주세요. 교량 통과 판단에 사용됩니다.",
        "margin" to "교량 아래를 지날 때 확보할 최소 여유 높이입니다. 여유가 이 값보다 작으면 통과 불가로 표시됩니다.",
        "fuelTank" to "연료 탱크의 총 용량입니다. 잔량 추정의 기준이 됩니다.",
        "maxWind" to "풍속이 이 값을 넘으면 출항하지 않기로 정한 기준값입니다. 날씨 화면에서 경고합니다.",
        "maxGust" to "평균 바람은 괜찮아도 돌풍이 이 값을 넘으면 위험합니다. 보통 한계 풍속보다 조금 높게 잡습니다.",
        "maxWave" to "파고가 이 값을 넘으면 출항하지 않기로 정한 기준값입니다.",
        "maxPeriod" to "파고가 낮아도 주기가 짧으면 배가 심하게 흔들립니다. 이 값보다 짧으면 알려 드립니다.",
        "minVis" to "시정이 이 거리보다 나쁘면 출항하지 않기로 정한 기준값입니다.",
        "maxCurrent" to "좁은 수로를 지날 때 감당할 수 있는 조류 세기입니다.",
        "reef1" to "이 풍속부터 메인세일을 1단 줄입니다. 핸드북이나 세일메이커 기준을 입력해 주세요.",
        "reef2" to "이 풍속부터 메인세일을 2단으로 줄입니다.",
        "reef3" to "이 풍속부터 메인세일을 3단으로 줄입니다. 없으면 비워 두세요.",
        "jibDown" to "제노아를 접거나 작은 집으로 바꾸는 기준 풍속입니다.",
        "sailArea" to "세일 주문이나 수리를 맡길 때 사용됩니다.",
        "mastH" to "수면부터 마스트 끝까지입니다. 교량 통과 계산에 사용되는 공기흘수와 함께 입력해 두면 좋습니다.",
        "cruiseKt" to "평소 다니는 속력입니다. 배 이력서에 실립니다.",
        "burnLph" to "순항 속력에서 한 시간에 소모하는 연료입니다.",
        "planeKt" to "선체가 물 위로 뜨기 시작하는 속력입니다. 이 아래에서는 연비가 나쁩니다.",
        "maxPax" to "검사증서에 기재된 최대 승선 인원입니다. 출항 신고하실 때 사용하는 숫자입니다.",
        "fishDepth" to "평소 조업하는 수심대입니다. 어군탐지와 채비 준비에 참고합니다.",
        "anchorRope" to "묘박 가능한 수심을 추정합니다. 앵커줄은 보통 수심의 5~7배가 필요합니다.",
        "liveTank" to "살림통 총 용량입니다.",
        "waterTank" to "식수·생활용수 탱크의 총 용량입니다. 며칠간의 항해를 준비할 때 참고가 됩니다.",
        "engine" to "제조사와 모델을 입력해 두면 부품을 찾을 때 편합니다.",
    )

    /** 옛 openHelp 가 찾는 순서 — HELP → spec_ (BOAT_SPEC) → border_ (나라별 입항 안내). 없으면 null */
    fun of(key: String): Pair<String, String>? {
        HELP[key]?.let { (ti, ps) -> return t(ti) to ps.joinToString("") { t(it) } }
        if (key.startsWith("spec_")) {
            val k = key.removePrefix("spec_")
            val h = SPEC_HELP[k] ?: return null
            val lab = kr.baetnil.app.data.Oth.SPEC.firstOrNull { it.k == k }?.label ?: return null
            return t(lab) to t(h)
        }
        return null
    }

    /** 옛 borderHelp — 본문에 굵은 「입항 가능한 항구 n곳」 과 회색(#7b8794) 근거 줄이 있어 따로 짠다 */
    fun border(cc: String, bold: Color, grey: Color): Pair<String, AnnotatedString>? {
        val b = Berth.border(cc) ?: return null
        val ports = (b["ports"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull } ?: emptyList()
        return t((b["name"] as? JsonPrimitive)?.contentOrNull ?: "") to buildAnnotatedString {
            append(t("다른 국가에서 배로 입국할 때는 지정된 항구로만 입항할 수 있습니다.")); append("\n\n")
            withStyle(SpanStyle(fontWeight = FontWeight.Bold, color = bold)) { append(I18n.tsub("입항 가능한 항구 {n}곳", mapOf("n" to ports.size))) }
            append("\n"); append(ports.joinToString(" · ")); append("\n\n")
            append(t("목록에 없는 항구로 입항하려면 미리 세관의 허가를 받아야 합니다.")); append("\n\n")
            withStyle(SpanStyle(color = grey)) {
                append(t("근거") + " — " + ((b["law"] as? JsonPrimitive)?.contentOrNull ?: "") + "\n")
                append(t("※ 법이 바뀔 수 있습니다. 출항 전에 반드시 다시 확인해 주세요."))
            }
        }
    }
    fun has(key: String) = HELP.containsKey(key) || (key.startsWith("spec_") && SPEC_HELP.containsKey(key.removePrefix("spec_")))
        || (key.startsWith("border_") && Berth.border(key.removePrefix("border_")) != null)
}

/** 옛 helpBtn — 이름 옆 작은 물음표 (18px 동그라미). 누르면 옛 #helpOv 상자: 머리(굵은 제목 · 닫기) + 본문 */
@Composable
fun HelpBtn(key: String) {
    var open by remember { mutableStateOf(false) }
    // 옛 .helpb(마지막) — 30×30 · 14px · 바탕 #1B2733 · 테두리 #3A4B5C · 글 #8FA3B5
    val lk = lookOf(Store.theme.collectAsState().value)
    Box(Modifier.padding(start = 5.dp).size(30.dp).clip(CircleShape).background(OldColor.of(0x1B2733, lk))
        .border(1.dp, OldColor.of(0x3A4B5C, lk), CircleShape)
        .clickable { open = true }.semantics { contentDescription = t("도움말") },
        contentAlignment = Alignment.Center) {
        Text("?", fontSize = 14.sp, color = OldColor.of(0x8FA3B5, lk))
    }
    val strong = OldColor.of(0xDFE6EE, lk)      // 옛 .helpbd b #DFE6EE
    val pair: Pair<String, AnnotatedString>? = if (!open) null
        else if (key.startsWith("border_")) Help.border(key.removePrefix("border_"), strong, Color(0xFF7B8794))
        else Help.of(key)?.let { (ti, body) -> ti to Rich.safe(body, strong) }
    // ★ 옛 #helpOv 는 마지막 판에서 창이 아니라 「화면」 이다 (SCREEN_IDS)
    //   .helpbox(화면 여백 14 20) — .helphd.pinbar(안 14 14 10 · 사이 8) b 15px · [닫기](.tab) · .helpbd(안 14 · 13px · 줄 1.85 · #C6D3DF)
    if (open) pair?.let { (ti, body) ->
        androidx.compose.ui.window.Dialog({ open = false }, androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)) {
            Surface(Modifier.fillMaxSize(), color = panelBg()) {
                Column(Modifier.fillMaxSize().statusBarsPadding().verticalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, top = 14.dp, bottom = 24.dp)) {
                    Row(Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 14.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(ti, Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 15.sp, color = OldColor.of(0xD6E2EC, lk))
                        OldFilter(false, { open = false }, { Text(t("닫기")) })
                    }
                    Text(body, Modifier.padding(14.dp), fontSize = 13.sp, lineHeight = (13 * 1.85).sp, color = OldColor.of(0xC6D3DF, lk))
                }
            }
        }
    }
}
