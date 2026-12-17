package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kr.baetnil.app.t

// ── 옛 앱 .fab · paintFab · fabTap · fabRun — 오른쪽 아래 떠 있는 「+」 단추 하나
//   · 할 일이 하나면 누르는 대로 바로 한다. 둘 이상이면 펼쳐서(뒤 바탕 #000a) 고르게 한다.
//   · 펼친 줄은 위로 쌓이므로 거꾸로 그린다 — 첫째 할 일이 단추에 제일 가깝게 (엄지가 먼저 닿는 자리)
//   · 「이 화면에서 새로 쓰는 것」은 화면이 FabActs(...) 로 알린다. Shell 이 탭줄 바로 위에 그린다 (옛 fabActs — 문 하나)
//   · 보기 전용(잠금)이면 화면이 빈 목록을 알린다 — 옛 fabActs 의 if(!unlocked) return []
object FabBus {
    val acts = mutableStateOf<List<Pair<String, () -> Unit>>>(emptyList())
    internal var owner: Any? = null
}

// 화면이 자기 할 일을 알린다. 화면이 닫히면 저절로 지운다.
@Composable
fun FabActs(acts: List<Pair<String, () -> Unit>>) {
    val me = remember { Any() }
    SideEffect {
        FabBus.owner = me
        FabBus.acts.value = acts
    }
    DisposableEffect(me) {
        onDispose { if (FabBus.owner === me) { FabBus.owner = null; FabBus.acts.value = emptyList() } }
    }
}

@Composable
fun BoxScope.OldFab() {
    val acts = FabBus.acts.value
    var open by remember { mutableStateOf(false) }
    val keys = acts.joinToString("|") { it.first }
    LaunchedEffect(keys) { open = false }      // 화면이 바뀌면 접는다
    if (acts.isEmpty()) return
    val wide = open && acts.size > 1
    BackHandler(wide) { open = false }
    if (wide) {
        // .fabscrim{background:#000a}
        Box(Modifier.matchParentSize().background(Color(0xAA000000))
            .clickable(remember { MutableInteractionSource() }, null) { open = false })
        // .fabwrap{bottom: 16 + 56 + 12; gap:10px} · .fabitem{height:44px;padding:0 18px;border-radius:22px;font-size:14px;font-weight:700}
        Column(Modifier.align(Alignment.BottomEnd).padding(end = 16.dp, bottom = 84.dp),
            horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            acts.reversed().forEach { (label, run) ->
                Surface(onClick = { open = false; run() }, shape = RoundedCornerShape(22.dp),
                    color = MaterialTheme.colorScheme.surfaceContainerHigh, contentColor = MaterialTheme.colorScheme.onBackground,
                    border = BorderStroke(1.dp, MaterialTheme.colorScheme.outline), shadowElevation = 4.dp) {
                    Box(Modifier.height(44.dp).padding(horizontal = 18.dp), contentAlignment = Alignment.Center) {
                        Text(t(label), fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                    }
                }
            }
        }
    }
    // .fab{width:56px;height:56px;border-radius:28px;background:var(--ac);color:var(--acd);font-size:30px;font-weight:300;box-shadow:0 6px 18px #0009}
    // .fab.open i{transform:rotate(45deg)} — 펼치면 + 가 × 로 돈다
    val rot by animateFloatAsState(if (wide) 45f else 0f, tween(160), label = "fab")
    val say = t(if (acts.size == 1) acts[0].first else "새로 쓰기")
    Surface(onClick = { if (acts.size == 1) acts[0].second() else open = !open },
        modifier = Modifier.align(Alignment.BottomEnd).padding(16.dp).size(56.dp).semantics { contentDescription = say },
        shape = CircleShape, color = MaterialTheme.colorScheme.primary, contentColor = MaterialTheme.colorScheme.onPrimary,
        shadowElevation = 6.dp) {
        Box(contentAlignment = Alignment.Center) {
            Text("+", fontSize = 30.sp, fontWeight = FontWeight.Light, modifier = Modifier.rotate(rot))
        }
    }
}
