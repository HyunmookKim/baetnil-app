package kr.baetnil.app.ui

import androidx.compose.ui.draw.drawBehind
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n.tsub
import kr.baetnil.app.data.*
import kr.baetnil.app.t
import java.util.Locale

// ★ 날씨 지점 관리 — 옛 앱 wxSpotList · wxSpotRows · wxEditSpot · wxDelSpot · wxSpotPick · wxSpotGPS · wxSpotSave 그대로.
//   위도·경도를 손으로 치지 않는다 — 지도를 눌러 고른다(홈포트 고르는 화면과 같은 방식).

// 옛 앱 needEdit — 보기 전용이면 묻고, 「편집 모드로」 를 누르면 편집 중으로 바꾼 뒤 계속한다.
//   부르는 쪽은 한국어 그대로 넘기고 옮기는 일은 여기서만 한다(옛 앱 그대로).
suspend fun needEdit(what: String): Boolean {
    if (!Store.locked.value) return true
    if (!Say.ask(t(what) + "\n\n" + t("지금은 보기 전용입니다.") + "\n" + t("실수로 수정되지 않도록 잠가 두었습니다.") +
            "\n\n" + t("편집 모드로 바꾸고 계속할까요?"), ok = t("편집 모드로"))) return false
    Store.setLocked(false)
    return true
}

// 옛 앱 .chip — 이름 옆의 작은 표 (보는 중 · 홈포트)
@Composable
private fun SmallChip(s: String) =
    Text(s, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface,
        modifier = Modifier.background(MaterialTheme.colorScheme.surfaceVariant, RoundedCornerShape(10.dp)).padding(horizontal = 8.dp, vertical = 2.dp))

// 옛 앱 wxSpotList — 「날씨 지점」 머리 · 안내 · 지점 줄(수정·삭제는 편집 중일 때만) · 「+ 지도에서 선택해 추가」
@Composable
fun SpotList(locked: Boolean, curId: String?, spots: List<JsonObject>, onBack: () -> Unit, onAdd: () -> Unit, onEdit: (JsonObject) -> Unit) {
    BackHandler { onBack() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    val scope = rememberCoroutineScope()
    val sem = LocalSem.current
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onBack) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
            Text(t("날씨 지점"), fontWeight = FontWeight.Bold, fontSize = 18.sp)
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            NoneText(t("자주 보는 위치를 지도에서 지정해 두면 눌러서 바로 볼 수 있습니다."), left = true)   // 옛 .mrnone 왼쪽
            if (spots.isEmpty()) NoneText(t("아직 지점이 없습니다"))
            val flk = lookOf(Store.theme.collectAsState().value)
            spots.forEach { s2 ->
                val id = s2.s("id") ?: ""
                val auto = id.startsWith("port@")
                // 옛 .fleet{padding 11 12 · 사이 8 · 밑줄 #12283e}
                Row(Modifier.fillMaxWidth().drawBehind { drawLine(OldColor.of(0x12283E, flk), androidx.compose.ui.geometry.Offset(0f, size.height - 0.5f), androidx.compose.ui.geometry.Offset(size.width, size.height - 0.5f), 1.dp.toPx()) }
                    .padding(horizontal = 12.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Column(Modifier.weight(1f).clickable { Spots.pick(id) }) {
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                            // 옛 .fname{14.5 · 700 · #dfe8f2} · .chip.whochip 「보는 중」 · .chip 「홈포트」
                            Text(s2.s("name") ?: "", fontWeight = FontWeight.Bold, fontSize = 14.5.sp, color = OldColor.of(0xDFE8F2, flk))
                            if (curId == id) OChip(t("보는 중"), "who")
                            if (auto) OChip(t("홈포트"))
                        }
                        val la = s2.n("lat"); val lo = s2.n("lon")
                        Text(if (la != null && lo != null) String.format(Locale.US, "%.4f, %.4f", la, lo) else "—",
                            Modifier.padding(top = 3.dp), fontSize = 12.sp, color = OldColor.of(0x8A97A8, flk))   // 옛 .fsub
                    }
                    if (!locked) {
                        // 옛 .fbtns — [수정](.minib.blu) · [삭제](.minib.red)
                        MiniBtn(t("수정"), blu = true) {
                            // 옛 앱 wxEditSpot — 홈포트에서 저절로 생긴 지점은 배 정보를 고쳐야 바뀐다
                            if (auto) Say.tell(t("홈포트에서 자동으로 만들어진 지점입니다.\n\n메뉴 › 계류장 › 기본정보에서 홈포트를 수정하면 함께 바뀝니다."), big = true)
                            else onEdit(s2)
                        }
                        Spacer(Modifier.width(6.dp))
                        MiniBtn(t("삭제"), red = true) {
                            if (auto) Say.tell(t("홈포트에서 자동으로 만들어진 지점입니다.\n\n삭제해도 배를 열면 다시 생깁니다.\n") +
                                t("삭제하시려면 메뉴 › 계류장 › 기본정보에서 홈포트 위치를 비워 주세요."), big = true)
                            else scope.launch {
                                if (Say.ask(tsub("'{name}' 지점을 지울까요?", mapOf("name" to (s2.s("name") ?: ""))) + "\n\n" +
                                        t("날씨 기록은 삭제되지 않습니다."), ok = t("삭제"), warn = true)) Spots.delete(id)
                            }
                        }
                    }
                }
            }
            Box(Modifier.fillMaxWidth().padding(14.dp), contentAlignment = Alignment.Center) {   // 옛 .mrrow(가운데 · padding 14) · .mrbtn.ok
                OkButton(onAdd) { Text(t("+ 지도에서 선택해 추가")) }
            }
            Spacer(Modifier.height(40.dp))
        }
    }
}

// 옛 앱 wxSpotPick — 취소 · 「지점 수정」/「날씨 지점 추가」 · 저장 / 이름 / 지도 48vh / 안내 / 「현재 위치로」
@Composable
fun SpotPick(cur: JsonObject?, onCancel: () -> Unit, onSaved: () -> Unit) {
    val st = remember { SeaMapState() }
    val start = cur?.let { c -> c.n("lat")?.let { la -> c.n("lon")?.let { lo -> LL(la, lo) } } }
    var name by remember { mutableStateOf(cur?.s("name") ?: "") }
    var nameErr by remember { mutableStateOf<String?>(null) }
    var picked by remember { mutableStateOf(start) }
    val fix = rememberFix("날씨 지점 지정")
    val h = LocalConfiguration.current.screenHeightDp
    // 옛 앱 wxSpotGPS — 받으면 그 자리를 고르고 13 이상으로 당겨 본다
    fun gps(quiet: Boolean) = fix(quiet, 0L) { ll ->
        if (ll == null) { if (!quiet) Say.tell(t("위치를 가져오지 못했습니다.\n설정에서 위치 권한을 허용해 주세요."), kind = "bad") }
        else { val p = LL(fix5(ll.lat), fix5(ll.lon)); st.pickAt(p, 13); picked = p }
    }
    LaunchedEffect(Unit) {
        st.pick = start
        if (start != null) st.go(start.lat, start.lon, fitView(listOf(start), 360.0, 300.0).z)
        else gps(true)
    }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
            // 옛 wxSpot .nvbar — [취소](.tab.nvL) · 제목 · [저장](.tab.on.nvsave 800)
            OldFilter(false, onCancel, { Text(t("취소")) })
            Text(t(if (cur != null) "지점 수정" else "날씨 지점 추가"), Modifier.weight(1f), fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
            OldFilter(true, onClick = {
                // 옛 앱 wxSpotSave — 이름이 먼저, 그다음 자리
                val n = name.trim()
                if (n.isEmpty()) { nameErr = t("지점 이름을 입력해 주세요"); return@OldFilter }
                val p = picked ?: st.pick
                if (p == null) { Say.tell(t("지도를 눌러 위치를 지정해 주세요")); return@OldFilter }
                Spots.save(cur?.s("id"), n, p.lat, p.lon)
                onSaved()
            }, label = { Text(t("저장"), fontWeight = FontWeight.ExtraBold) })
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(t("이름"), fontSize = 16.sp)
                OutlinedTextField(name, { name = it; nameErr = null }, Modifier.weight(1f), singleLine = true,
                    textStyle = LocalTextStyle.current.copy(fontSize = 17.sp),
                    placeholder = { Text(t("예: 안도항"), fontSize = 17.sp) }, isError = nameErr != null, shape = OldFieldShape, colors = oldFieldColors())
            }
            nameErr?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            SeaMap(st, Modifier.fillMaxWidth().height((h * 0.48f).dp), pickMode = true, onPick = { picked = it })
            Text(t("지도를 누르면 그 위치가 지정됩니다 · 끌어서 이동 · 두 손가락으로 확대"), fontSize = 12.5.sp, lineHeight = 21.25.sp, color = OldColor.of(0x7C93A8, lookOf(Store.theme.collectAsState().value)), modifier = Modifier.fillMaxWidth().padding(top = 18.dp))   // 옛 .mrnone 왼쪽
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                PlainButton({ gps(false) }, Modifier.heightIn(min = 52.dp)) { Text(t("현재 위치로"), fontSize = 16.sp) }
            }
            Spacer(Modifier.height(40.dp))
        }
    }
}
