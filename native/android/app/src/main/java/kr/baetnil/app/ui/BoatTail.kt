package kr.baetnil.app.ui

import androidx.compose.foundation.layout.*
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// 옛 앱 openBoat('info') 맨 아래 — 기록 수 줄 · [+ 배 등록하기] [참여 코드로 신청] · 여러 척 안내
@Composable
fun BoatTail(onNew: () -> Unit, onJoin: () -> Unit) {
    val items by Store.recs("items").collectAsState(initial = emptyList())
    val maint by Store.recs("maint").collectAsState(initial = emptyList())
    val repair by Store.recs("repair").collectAsState(initial = emptyList())
    val voyage by Store.recs("voyage").collectAsState(initial = emptyList())
    val fuel by Store.recs("fuel").collectAsState(initial = emptyList())
    // 옛 maintRows — 장비 · 정비 기록(mlog)은 빼고 센다
    val mN = maint.count(Kinds.maint.match)
    // 옛 openBoat('info') 끝 — .mrrow 「기록」 .mrm · 가운데 [+ 배 등록하기][참여 코드로 신청](.mrbtn.big) · .mrnone
    val lk = lookOf(Store.theme.collectAsState().value)
    MrRow(t("기록")) {
        Text(t("물품") + " " + items.size + " · " + t("정기점검") + " " + mN + " · " + t("수리") + " " + repair.size +
            " · " + t("항해") + " " + voyage.size + " · " + t("주유") + " " + fuel.size, Modifier.weight(1f), fontSize = 12.sp, color = OldColor.of(0x8098AD, lk))
    }
    Row(Modifier.fillMaxWidth().padding(vertical = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally)) {
        MiniBtn("+ " + t("배 등록하기"), big = true, onClick = onNew)
        MiniBtn(t("참여 코드로 신청"), big = true, onClick = onJoin)
    }
    Text(Rich.safe(t("배는 여러 척 등록할 수 있습니다. 등록한 배를 전환하려면 위의 <b>배 목록 ▾</b> 을 누르세요.")),
        fontSize = 12.5.sp, lineHeight = 21.sp, color = OldColor.of(0x7C93A8, lk))   // 옛 .mrnone 왼쪽
}

// 옛 boatField('type') — 선종이 바뀌면 그 선종에 없는 계통의 정기점검이 남을 수 있다. 지우지는 않고 알리기만 한다
object BoatType {
    private val GRPS = mapOf(
        "sail" to listOf("엔진", "전기", "선체·수중", "리깅·세일", "안전장비"),
        "power" to listOf("엔진", "전기", "선체·수중", "안전장비"),
        "fishing" to listOf("엔진", "전기", "선체·수중", "어로장비", "안전장비"),
        "other" to listOf("엔진", "전기", "선체·수중", "안전장비"))
    // 옛 allGrps — 그 선종의 계통 차례, 그다음 기록에만 있는 계통(나온 차례), 맨 끝 「기타」
    fun allGrps(type: String?, rows: List<kotlinx.serialization.json.JsonObject>): List<String> {
        val s = (GRPS[typeBase(type)] ?: GRPS.getValue("other")).toMutableList()
        rows.forEach { val g = it.s("grp") ?: ""; if (g.isNotEmpty() && g !in s) s.add(g) }
        if ("기타" !in s) s.add("기타")
        return s
    }
    fun changed(before: String?, after: String, maint: List<kotlinx.serialization.json.JsonObject>) {
        if (before == after) return
        val grps = GRPS[typeBase(after)] ?: GRPS.getValue("other")
        val extra = maint.filter(Kinds.maint.match).mapNotNull { it.s("grp")?.ifEmpty { null } }.filter { it !in grps }.distinct()
        if (extra.isEmpty()) return
        Say.tell(t("선종을 바꾸셨습니다.") + "\n\n" + kr.baetnil.app.I18n.tsub("정기점검에 「{list}」 항목이 남아 있습니다.", mapOf("list" to extra.joinToString(", "))) +
            "\n" + t("이 배에 없는 설비라면 정비 탭에서 삭제하시면 됩니다."), big = true)
    }
}
