package kr.baetnil.app.ui

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.data.Json
import kr.baetnil.app.t
import java.time.LocalDate

/*
 * ===== 항해일지 목록 머리 (옛 renderVoyage · voyPerRow · voyStats · voyPer · voyPerRange · voyPerSet · voyPerMove · voyPerNext ·
 *       voyPerPick · voyPerTitle · voyHit · voyFilterUI · voyKey · voyNewFirst · voySoonFirst · kwNorm 그대로)
 *
 * ★★ 5.42 · 5.43 — 항해 · 거리 · 엔진 시간을 보는 기간을 사람이 고른다: 「1일 · 1개월 · 1년 · 전체 · 직접 입력」.
 *   처음은 올해(1년). 고른 칩은 기기에 기억하고(bt_voyper), 넘긴 자리는 다시 켜면 오늘로 돌아온다(Apple 건강과 같음).
 * ★ 예정 항해는 아직 안 나간 것이다. 항해 수에 넣으면 거짓말이 된다.
 * ★ 예정은 날짜가 가까운 것이 위로 온다 (지난 항해는 최근 것이 위). 같은 줄에 섞으면 다음에 나갈 날이 목록 한가운데 파묻힌다.
 */
object VoyPer {
    private const val KEY = "bt_voyper"
    data class P(val k: String, val a: String = "", val b: String = "")
    data class R(val a: String, val b: String)
    val per = MutableStateFlow<P?>(null)
    val at = MutableStateFlow("")      // 옛 voyAt — 1일 · 1개월 · 1년에서 넘겨 본 자리. 비면 오늘
    val q = MutableStateFlow("")       // 옛 voyQ

    private fun okD(d: String?) = d != null && Regex("^\\d{4}-\\d{2}-\\d{2}$").matches(d)
    private fun prefs(c: Context) = c.getSharedPreferences("baetnil", Context.MODE_PRIVATE)
    // 옛 voyPer
    fun load(c: Context): P {
        per.value?.let { return it }
        val p = runCatching {
            val o = Json.parse(prefs(c).getString(KEY, null) ?: "null") as? JsonObject
            val k = o?.s("k")
            when {
                k != null && k in setOf("d", "m", "y", "all") -> P(k)
                k == "c" && okD(o.s("a")) && okD(o.s("b")) -> P("c", o.s("a")!!, o.s("b")!!)
                k == "y1" || k == "y3" || k == "y5" -> P("y")     // 5.42 에 기억된 것 — 1년(올해)으로
                else -> null
            }
        }.getOrNull() ?: P("y")
        per.value = p
        return p
    }
    private fun save(c: Context, p: P) {
        val o = buildJsonObject { put("k", p.k); if (p.k == "c") { put("a", p.a); put("b", p.b) } }
        prefs(c).edit().putString(KEY, Json.str(o)).apply()
        per.value = p
    }
    private fun anchor(): String = if (okD(at.value)) at.value else today()
    // 고른 기간의 처음 · 끝 ('YYYY-MM-DD', 양 끝 포함). 전체면 null
    fun range(p: P): R? {
        val d = LocalDate.parse(anchor())
        return when (p.k) {
            "d" -> R(d.toString(), d.toString())
            "m" -> R(d.withDayOfMonth(1).toString(), d.withDayOfMonth(d.lengthOfMonth()).toString())
            "y" -> R(d.withDayOfYear(1).toString(), d.withMonth(12).withDayOfMonth(31).toString())
            "c" -> if (p.a <= p.b) R(p.a, p.b) else R(p.b, p.a)
            else -> null
        }
    }
    // 칩을 누르면 오늘이 든 기간부터 (Apple 건강과 같음)
    fun set(c: Context, k: String) { at.value = ""; save(c, P(k)) }
    fun setC(c: Context, a: String, b: String) = save(c, P("c", a, b))
    // 오늘이 든 기간보다 뒤로는 안 간다(앞날의 항해는 아직 없다)
    fun next(p: P): Boolean { val r = range(p) ?: return false; return r.b < today() }
    fun move(p: P, n: Int) {
        if (p.k !in setOf("d", "m", "y")) return
        if (n > 0 && !next(p)) return
        val d = LocalDate.parse(anchor())
        val x = when (p.k) { "d" -> d.plusDays(n.toLong()); "m" -> d.withDayOfMonth(1).plusMonths(n.toLong()); else -> LocalDate.of(d.year + n, 1, 1) }.toString()
        at.value = if (x > today()) today() else x
    }
    // 옛 voyPerTitle — 달은 달력 머리 줄과 같은 글, 날은 각 언어의 날짜 글
    fun title(p: P, r: R): String {
        val d = LocalDate.parse(r.a)
        return when (p.k) {
            "m" -> Cal.title(d.year, d.monthValue)
            "y" -> I18n.tsub("{y}년", mapOf("y" to d.year))
            "d" -> {
                val loc = when (I18n.lang()) { "ja" -> java.util.Locale.JAPAN; "en" -> java.util.Locale.US; "ru" -> java.util.Locale("ru", "RU"); else -> java.util.Locale.KOREA }
                runCatching { d.format(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.LONG).withLocale(loc)) }.getOrDefault(r.a)
            }
            else -> { val dot = { s: String -> s.replace("-", ".") }; if (r.a == r.b) dot(r.a) else dot(r.a) + " – " + dot(r.b) }
        }
    }
    data class St(val cnt: Int, val nm: Double, val eh: Double)
    // 옛 voyStats — 예정은 빼고, 고른 기간 안의 것만
    fun stats(vs: List<JsonObject>, p: P): St {
        val r = range(p)
        val arr = vs.filter { v -> !Ride.isPlan(v) && (r == null || (v.s("date") ?: "").take(10).let { it >= r.a && it <= r.b }) }
        val nm = arr.sumOf { Oth.voyNmNum(it) }
        val eh = arr.sumOf { v -> (v.s("engineH") ?: "").trim().let { s -> Regex("^-?\\d*\\.?\\d+").find(s)?.value?.toDoubleOrNull() ?: 0.0 } }
        return St(arr.size, nm, eh)
    }
    // 옛 kwNorm · voyHit — 제목 · 출발 · 도착 · 메모에서, 날짜는 그대로
    private fun kwNorm(s: String?) = (s ?: "").lowercase().replace(Regex("[^0-9a-z가-힣ㄱ-ㅎㅏ-ㅣ\\u3040-\\u30ff\\u4e00-\\u9fff\\u0400-\\u04ff]+"), " ").trim()
    fun hit(v: JsonObject, q: String): Boolean {
        if (kwNorm(q).isEmpty()) return true
        val raw = q.trim().lowercase()
        val date = v.s("date") ?: ""
        val hay = kwNorm(listOf(v.s("title"), v.s("from"), v.s("to"), v.s("note")).joinToString(" ") { it ?: "" })
        return raw.split(Regex("\\s+")).all { w -> hay.contains(kwNorm(w)) || date.contains(w) }
    }
    // 옛 voyKey — 날짜 + 출항 시각 + 만든 차례 (시각이 없으면 00:00)
    fun key(v: JsonObject): String {
        val hm = v.s("timeOut") ?: ""
        val tm = if (Regex("^\\d{1,2}:\\d{2}$").matches(hm)) ("0$hm").takeLast(5) else "00:00"
        return (v.s("date") ?: "") + " " + tm + " " + (v.s("id") ?: "")
    }
}

// 옛 fmtNum — 소수 한 자리, 러시아어는 1 234,5
private fun fmtNum(n: Double): String {
    val f = java.text.NumberFormat.getInstance(if (I18n.lang() == "ru") java.util.Locale("ru", "RU") else java.util.Locale.KOREA)
    f.maximumFractionDigits = 1
    return f.format(Math.round(n * 10) / 10.0)
}

// 옛 voyPerRow + .statrow + .qbox
@Composable
fun VoyHead(all: List<JsonObject>) {
    val c = LocalContext.current
    val p0 by VoyPer.per.collectAsState()
    val p = p0 ?: VoyPer.load(c)
    val at by VoyPer.at.collectAsState()
    val q by VoyPer.q.collectAsState()
    var pick by remember { mutableStateOf(false) }
    val r = remember(p, at) { VoyPer.range(p) }
    Column(Modifier.fillMaxWidth().padding(top = 8.dp)) {
        PerSeg(p.k) { k -> if (k == "c") pick = true else VoyPer.set(c, k) }
        if (r != null) PerNav(p, r) { pick = true }
        val st = remember(all, p, at) { VoyPer.stats(all, p) }
        Row(Modifier.fillMaxWidth().padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Stat(st.cnt.toString(), t("항해"), Modifier.weight(1f))
            Stat(fmtNum(st.nm), t("거리 NM"), Modifier.weight(1f))
            Stat(fmtNum(st.eh), t("엔진 h"), Modifier.weight(1f))
        }
        OutlinedTextField(q, { VoyPer.q.value = it }, Modifier.fillMaxWidth().padding(top = 10.dp), singleLine = true,
            placeholder = { Text(t("제목 · 날짜 · 항로로 찾기"), fontSize = 16.sp) }, textStyle = LocalTextStyle.current.copy(fontSize = 16.sp))
    }
    if (pick) PerPick(r) { a, b -> pick = false; if (a != null && b != null) VoyPer.setC(c, a, b) }
}

@Composable
private fun PerSeg(k: String, on: (String) -> Unit) {
    val opts = listOf("d" to "1일", "m" to "1개월", "y" to "1년", "all" to "전체", "c" to "직접 입력")
    SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
        opts.forEachIndexed { i, (kk, l) ->
            SegmentedButton(k == kk, { on(kk) }, SegmentedButtonDefaults.itemShape(i, opts.size), icon = {}) {
                Text(t(l), fontSize = 13.sp, maxLines = 1, softWrap = false)
            }
        }
    }
}

@Composable
private fun PerNav(p: VoyPer.P, r: VoyPer.R, onPick: () -> Unit) {
    val title = VoyPer.title(p, r)
    Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        // 직접 입력은 넘기지 않는다 — 고른 기간만 보여 주고, 누르면 다시 고친다
        if (p.k == "c") { TextButton(onPick) { Text(title, fontSize = 16.sp, fontWeight = FontWeight.Bold) }; return@Row }
        TextButton({ VoyPer.move(p, -1) }) { Text("‹", fontSize = 20.sp) }
        Text(title, fontSize = 16.sp, fontWeight = FontWeight.Bold)
        TextButton({ VoyPer.move(p, 1) }, enabled = VoyPer.next(p)) { Text("›", fontSize = 20.sp) }
        Spacer(Modifier.weight(1f))
    }
}

@Composable
private fun Stat(v: String, l: String, m: Modifier) {
    val sem = LocalSem.current
    Column(m.clip(RoundedCornerShape(12.dp)).background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f)).padding(vertical = 10.dp),
        horizontalAlignment = Alignment.CenterHorizontally) {
        Text(v, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
        Text(l, fontSize = 12.sp, color = sem.muted, textAlign = TextAlign.Center)
    }
}

// 옛 voyPerPick — 시작일 · 종료일 (눌러서 고른다)
@Composable
private fun PerPick(r: VoyPer.R?, onDone: (String?, String?) -> Unit) {
    val c = LocalContext.current
    var a by remember { mutableStateOf(r?.a ?: "") }
    var b by remember { mutableStateOf(r?.b ?: today()) }
    var err by remember { mutableStateOf("") }
    fun pickDay(v: String, set: (String) -> Unit) {
        val d = runCatching { LocalDate.parse(v) }.getOrDefault(LocalDate.now())
        android.app.DatePickerDialog(c, { _, y, m, dd -> set(LocalDate.of(y, m + 1, dd).toString()); err = "" }, d.year, d.monthValue - 1, d.dayOfMonth).show()
    }
    AlertDialog({ onDone(null, null) }, title = { Text(t("직접 입력")) },
        text = { Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(t("시작일"), fontSize = 13.sp)
            OutlinedButton({ pickDay(a) { a = it } }, Modifier.fillMaxWidth()) { Text(a.ifEmpty { "—" }, fontSize = 16.sp) }
            Text(t("종료일"), fontSize = 13.sp)
            OutlinedButton({ pickDay(b) { b = it } }, Modifier.fillMaxWidth()) { Text(b.ifEmpty { "—" }, fontSize = 16.sp) }
            if (err.isNotEmpty()) Text(err, color = MaterialTheme.colorScheme.error, fontSize = 13.sp)
        } },
        confirmButton = { TextButton({
            if (!Logic.isDay(a)) err = t("시작일을 입력해 주세요")
            else if (!Logic.isDay(b)) err = t("종료일을 입력해 주세요")
            else onDone(a, b)
        }) { Text(t("적용")) } },
        dismissButton = { TextButton({ onDone(null, null) }) { Text(t("취소")) } })
}

// 옛 .vsec — 「예정된 항해」 · 「지난 항해」
@Composable
fun VoySec(s: String) {
    Text(t(s), Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 4.dp), fontSize = 13.sp, fontWeight = FontWeight.Bold, color = LocalSem.current.muted)
}
