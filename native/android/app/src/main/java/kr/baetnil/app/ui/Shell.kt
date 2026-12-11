package kr.baetnil.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.data.Store
import kr.baetnil.app.data.s
import kr.baetnil.app.t

// ★ 앱 틀 — 옛 앱 머리줄(배 이름 ▾ · 동기화 글자 · 편집 중 · ☰) + 위 갈래 줄 + 아래 탭 넷 그대로.
enum class Main(val label: String, val icon: ImageVector, val subs: List<Pair<String, String>>) {
    Home("오늘", Icons.Outlined.Home, listOf("today" to "오늘", "cal" to "달력", "wx" to "날씨 · 물때", "news" to "뉴스", "check" to "체크리스트")),
    Boat("내 배", Icons.Outlined.Sailing, listOf("stow" to "적재표", "maint" to "정비", "gear" to "장비", "voyage" to "항해일지", "docs" to "문서")),
    Others("남의 배", Icons.Outlined.DirectionsBoat, emptyList()),
    Community("커뮤니티", Icons.Outlined.Groups, emptyList()),
}

@Composable
fun Shell(onSignOut: () -> Unit) {
    var main by rememberSaveable { mutableStateOf(Main.Home) }
    val subSel = remember { mutableStateMapOf<Main, String>() }
    var setup by remember { mutableStateOf(false) }
    val boats by Store.boats.collectAsState(initial = emptyList())
    val boat by Store.boat.collectAsState(initial = null)

    if (setup) { BoatSetup(onDone = { setup = false }); return }

    Scaffold(
        topBar = {
            Column(Modifier.statusBarsPadding()) {
                Header(boat?.s("name"), boats.map { (it.s("id") ?: "") to (it.s("name") ?: "") }, onNewBoat = { setup = true }, onSignOut = onSignOut)
                if (main.subs.isNotEmpty()) {
                    val sel = subSel[main] ?: main.subs.first().first
                    Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 8.dp)) {
                        main.subs.forEach { (k, label) ->
                            val on = k == sel
                            TextButton({ subSel[main] = k }) {
                                Text(t(label), fontSize = 17.sp, color = if (on) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }
            }
        },
        bottomBar = {
            NavigationBar {
                Main.entries.forEach { m ->
                    NavigationBarItem(selected = main == m, onClick = { main = m },
                        icon = { Icon(m.icon, contentDescription = t(m.label)) }, label = { Text(t(m.label)) })
                }
            }
        }
    ) { pad ->
        Box(Modifier.padding(pad).fillMaxSize()) {
            val sub = subSel[main] ?: main.subs.firstOrNull()?.first
            when {
                main == Main.Boat && boat == null -> NoBoat { setup = true }
                main == Main.Boat && sub == "stow" -> Stow()
                else -> Column(Modifier.padding(20.dp)) { Text(t(main.subs.firstOrNull { it.first == sub }?.second ?: main.label), style = MaterialTheme.typography.titleLarge) }
            }
        }
    }
}

@Composable
private fun Header(name: String?, boats: List<Pair<String, String>>, onNewBoat: () -> Unit, onSignOut: () -> Unit) {
    var pick by remember { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    val status by Store.status.collectAsState()
    val locked by Store.locked.collectAsState()
    Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Box {
            Text((name ?: t("배 등록하기")) + if (name != null) " ▾" else " ▸", fontSize = 16.sp,
                modifier = Modifier.clickable { if (name == null) onNewBoat() else pick = true })
            DropdownMenu(pick, { pick = false }) {
                boats.forEach { (id, n) -> DropdownMenuItem({ Text(n) }, { pick = false; Store.pick(id) }) }
                HorizontalDivider()
                DropdownMenuItem({ Text("+ " + t("배 등록")) }, { pick = false; onNewBoat() })
            }
        }
        Spacer(Modifier.width(8.dp))
        Text(if (status.isEmpty()) "" else t(status), fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis,
            color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
        OutlinedButton({ Store.setLocked(!locked) }, contentPadding = PaddingValues(horizontal = 10.dp)) { Text(t(if (locked) "보기 전용" else "편집 중")) }
        Box {
            IconButton({ menu = true }) { Icon(Icons.Outlined.Menu, contentDescription = t("메뉴")) }
            DropdownMenu(menu, { menu = false }) {
                I18n.LANGS.forEach { l ->
                    DropdownMenuItem({ Text(mapOf("ko" to "한국어", "en" to "English", "ru" to "Русский", "ja" to "日本語")[l]!!) }, { menu = false; I18n.setLang(l) })
                }
                HorizontalDivider()
                if (Auth.user() != null) DropdownMenuItem({ Text(t("로그아웃")) }, { menu = false; Auth.out(); onSignOut() })
                else DropdownMenuItem({ Text(t("로그인")) }, { menu = false; onSignOut() })
            }
        }
    }
}

@Composable
private fun NoBoat(onNew: () -> Unit) {
    Column(Modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(t("이 앱은 배 한 척을 기준으로 기록을 관리합니다."))
        Button(onNew) { Text(t("배 등록")) }
    }
}

@Composable
fun BoatSetup(onDone: () -> Unit) {
    var name by remember { mutableStateOf("") }
    var type by remember { mutableStateOf("sail") }
    var port by remember { mutableStateOf("") }
    var err by remember { mutableStateOf(false) }
    var typeOpen by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().statusBarsPadding().padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onDone) { Icon(Icons.Outlined.ArrowBack, contentDescription = t("뒤로")) }
            Text(t("배 등록"), style = MaterialTheme.typography.titleLarge)
        }
        Text(t("이 앱은 배 한 척을 기준으로 기록을 관리합니다.") + "\n" + t("먼저 배를 등록해 주세요. 입력한 내용은 언제든 수정할 수 있습니다."))
        OutlinedTextField(name, { name = it; err = false }, label = { Text(t("이름")) }, placeholder = { Text(t("예: 여수 Sunshine")) },
            isError = err, supportingText = if (err) ({ Text(t("배 이름을 입력해 주세요.")) }) else null, singleLine = true, modifier = Modifier.fillMaxWidth())
        Box {
            OutlinedButton({ typeOpen = true }, Modifier.fillMaxWidth()) { Text(t("종류") + " · " + t(Store.BOAT_TYPES[type]!!)) }
            DropdownMenu(typeOpen, { typeOpen = false }) {
                Store.BOAT_TYPES.forEach { (k, v) -> DropdownMenuItem({ Text(t(v)) }, { type = k; typeOpen = false }) }
            }
        }
        OutlinedTextField(port, { port = it }, label = { Text(t("홈포트")) }, placeholder = { Text(t("예: 여수 원형마리나")) }, singleLine = true, modifier = Modifier.fillMaxWidth())
        Button({
            if (name.isBlank()) { err = true; return@Button }
            Store.createBoat(name.trim(), type, port.trim(), null, null); onDone()
        }, Modifier.fillMaxWidth()) { Text(t("등록")) }
    }
}
