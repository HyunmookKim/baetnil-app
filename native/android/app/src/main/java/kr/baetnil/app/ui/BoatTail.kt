package kr.baetnil.app.ui

import androidx.compose.foundation.layout.*
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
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
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(t("기록"), Modifier.width(80.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(t("물품") + " " + items.size + " · " + t("정기점검") + " " + mN + " · " + t("수리") + " " + repair.size +
            " · " + t("항해") + " " + voyage.size + " · " + t("주유") + " " + fuel.size, Modifier.weight(1f))
    }
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally)) {
        OutlinedButton(onNew) { Text("+ " + t("배 등록하기")) }
        OutlinedButton(onJoin) { Text(t("참여 코드로 신청")) }
    }
    Text(Rich.safe(t("배는 여러 척 등록할 수 있습니다. 등록한 배를 전환하려면 위의 <b>배 목록 ▾</b> 을 누르세요.")),
        fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
}
