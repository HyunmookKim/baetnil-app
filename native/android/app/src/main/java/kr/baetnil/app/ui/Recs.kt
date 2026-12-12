package kr.baetnil.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 기록 목록·기록 창 — 옛 앱 openMR(정비수첩·수리·연료·엔진 가동·장비·정기점검·리뷰·항해·연락처·문서·일정)을 한 틀로.
//   칸 이름·차례·고를 것은 옛 앱 창에서 그대로 옮겼다(Kinds.kt). 저장하면 고친 때(_m)가 찍히고 뒤에서 올라간다.
//   지우면 옛 앱처럼 휴지통(mrtrash: '<kind>_<id>')으로 간다.
enum class FT { Text, Multi, Date, Time, Num, Check, Select, Stars, YesNo, Dur }

data class F(val key: String, val label: String, val type: FT = FT.Text, val opts: List<Pair<String, String>> = emptyList(),
             val ph: String = "", val unit: String = "", val hint: String = "", val int: Boolean = false)

data class Kind(
    val kind: String, val coll: String, val title: String,
    val match: (JsonObject) -> Boolean = { true },
    val name: (JsonObject) -> String,
    val sub: (JsonObject) -> String = { "" },
    val fields: List<F>,
    val fresh: () -> JsonObject,
    val order: (List<JsonObject>) -> List<JsonObject> = { it },
    val emptyTitle: String = "", val emptyLines: List<String> = emptyList(), val addLabel: String = "",
    // 칸을 고칠 때 같이 바뀌어야 하는 것 (옛 앱 mrStatus: 완료면 doneDate 를 오늘로)
    val onSet: (JsonObject, String, JsonElement) -> JsonObject = { o, k, v -> JsonObject(o + (k to v)) },
    // 창 아래 단추 (옛 앱 완료 처리·지금 꺼습니다 같은 것)
    val acts: (JsonObject) -> List<Pair<String, (JsonObject) -> JsonObject>> = { emptyList() },
)

fun today(): String = java.time.LocalDate.now().toString()
fun nowHM(): String = java.time.LocalTime.now().let { "%02d:%02d".format(it.hour, it.minute) }

@Composable
fun RecScreen(k: Kind, header: (@Composable () -> Unit)? = null) {
    val all by Store.recs(k.coll).collectAsState(initial = emptyList())
    val locked by Store.locked.collectAsState()
    var open by remember { mutableStateOf<JsonObject?>(null) }
    var isNew by remember { mutableStateOf(false) }
    val rows = k.order(all.filter(k.match))
    Box(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.fillMaxSize().padding(horizontal = 12.dp), contentPadding = PaddingValues(bottom = 96.dp)) {
            header?.let { h -> item { h() } }
            if (rows.isEmpty()) item {
                Card(Modifier.fillMaxWidth().padding(top = 8.dp)) {
                    Column(Modifier.padding(18.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        if (k.emptyTitle.isNotEmpty()) Text(t(k.emptyTitle), fontWeight = FontWeight.Bold, fontSize = 17.sp)
                        k.emptyLines.forEach { Text(t(it), textAlign = TextAlign.Center) }
                        if (!locked && k.addLabel.isNotEmpty()) OutlinedButton({ isNew = true; open = k.fresh() }) { Text(t(k.addLabel)) }
                    }
                }
            }
            items(rows, key = { it.s("id") ?: "" }) { o ->
                Column(Modifier.fillMaxWidth().clickable { isNew = false; open = o }.padding(vertical = 10.dp)) {
                    Text(k.name(o).ifBlank { t("(이름 없음)") }, fontWeight = FontWeight.SemiBold)
                    k.sub(o).takeIf { it.isNotBlank() }?.let { Text(it, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant) }
                }
                HorizontalDivider()
            }
        }
        if (!locked && k.addLabel.isNotEmpty()) FloatingActionButton({ isNew = true; open = k.fresh() },
            Modifier.align(Alignment.BottomEnd).padding(18.dp)) { Text("+", fontSize = 24.sp) }
    }
    open?.let { o -> RecEdit(k, o, isNew, locked) { open = null } }
}

@Composable
fun RecEdit(k: Kind, start: JsonObject, isNew: Boolean, locked: Boolean, onClose: () -> Unit) {
    var o by remember(start) { mutableStateOf(start) }
    fun set(key: String, v: JsonElement) { o = k.onSet(o, key, v) }
    Dialog(onClose, DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    TextButton(onClose) { Text(t("취소")) }
                    Text(t(k.title), fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f), textAlign = TextAlign.Center)
                    if (!isNew && !locked) TextButton({ Store.deleteRec(k.coll, k.kind, start); onClose() }) { Text(t("삭제"), color = MaterialTheme.colorScheme.error) }
                    if (!locked) TextButton({ Store.put(k.coll, o); onClose() }) { Text(t("저장")) }
                }
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    k.fields.forEach { f -> Field(f, o, !locked) { v -> set(f.key, v) } }
                    if (!locked) k.acts(o).forEach { (label, fn) -> OutlinedButton({ o = fn(o) }, Modifier.fillMaxWidth()) { Text(t(label)) } }
                    Spacer(Modifier.height(40.dp))
                }
            }
        }
    }
}

@Composable
private fun Field(f: F, o: JsonObject, edit: Boolean, set: (JsonElement) -> Unit) {
    val cur = o.s(f.key) ?: ""
    val label = t(f.label)
    when (f.type) {
        FT.Check -> Row(verticalAlignment = Alignment.CenterVertically) {
            Text(label, Modifier.weight(1f)); Switch(o.b(f.key), { set(JsonPrimitive(it)) }, enabled = edit)
        }
        FT.Select -> {
            var open by remember { mutableStateOf(false) }
            Column {
                Text(label, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Box {
                    OutlinedButton({ if (edit) open = true }, Modifier.fillMaxWidth()) {
                        Text(t(f.opts.firstOrNull { it.first == cur }?.second ?: f.opts.firstOrNull()?.second ?: ""))
                    }
                    DropdownMenu(open, { open = false }) {
                        f.opts.forEach { (v, l) -> DropdownMenuItem({ Text(t(l)) }, {
                            open = false; set(if (f.int) JsonPrimitive(v.toIntOrNull() ?: 0) else JsonPrimitive(v))
                        }) }
                    }
                }
            }
        }
        FT.Stars -> Row(verticalAlignment = Alignment.CenterVertically) {
            Text(label, Modifier.weight(1f))
            val n = o.n(f.key)?.toInt() ?: 0
            (1..5).forEach { i -> TextButton({ if (edit) set(JsonPrimitive(i)) }, contentPadding = PaddingValues(2.dp)) { Text(if (i <= n) "★" else "☆", fontSize = 22.sp) } }
        }
        FT.YesNo -> Column {
            Text(label, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                f.opts.forEach { (v, l) ->
                    val on = (o[f.key] as? JsonPrimitive)?.let { if (it is JsonNull) null else it.content } == v
                    if (on) Button({ }) { Text(t(l)) } else OutlinedButton({ if (edit) set(JsonPrimitive(v.toBooleanStrict())) }) { Text(t(l)) }
                }
            }
        }
        FT.Dur -> {
            // 옛 앱 durJoin — 시간 + 분/60, 소수 둘째 자리, 둘 다 0 이면 ''
            val h = o.n(f.key) ?: 0.0
            var hh by remember { mutableStateOf(if (h > 0) h.toInt().toString() else "") }
            var mm by remember { mutableStateOf(if (h > 0) Math.round((h - h.toInt()) * 60).toString() else "") }
            fun push() {
                var a = hh.toIntOrNull()?.coerceAtLeast(0) ?: 0; var b = mm.toIntOrNull()?.coerceAtLeast(0) ?: 0
                if (b >= 60) { a += b / 60; b %= 60; hh = a.toString(); mm = b.toString() }
                set(if (a == 0 && b == 0) JsonPrimitive("") else JsonPrimitive(Math.round((a + b / 60.0) * 100) / 100.0))
            }
            Column {
                Text(label, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    OutlinedTextField(hh, { hh = it; push() }, Modifier.width(90.dp), enabled = edit, singleLine = true); Text(t("시간"))
                    OutlinedTextField(mm, { mm = it; push() }, Modifier.width(90.dp), enabled = edit, singleLine = true); Text(t("분"))
                }
            }
        }
        else -> {
            OutlinedTextField(cur, { v ->
                set(when (f.type) {
                    FT.Num -> if (v.isBlank()) JsonPrimitive("") else v.toDoubleOrNull()?.let { d -> if (f.int || d % 1.0 == 0.0) JsonPrimitive(d.toLong()) else JsonPrimitive(d) } ?: JsonPrimitive(v)
                    else -> JsonPrimitive(v)
                })
            }, Modifier.fillMaxWidth(), enabled = edit,
                label = { Text(label) }, placeholder = if (f.ph.isNotEmpty()) ({ Text(t(f.ph)) }) else null,
                supportingText = if (f.hint.isNotEmpty()) ({ Text(t(f.hint)) }) else null,
                suffix = if (f.unit.isNotEmpty()) ({ Text(t(f.unit)) }) else null,
                singleLine = f.type != FT.Multi, minLines = if (f.type == FT.Multi) 3 else 1)
        }
    }
}
