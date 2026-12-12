package kr.baetnil.app.ui

import android.content.Intent
import android.net.Uri
import android.provider.CalendarContract
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.*
import kr.baetnil.app.t
import java.time.LocalDate
import java.time.ZoneId

// ★★ 달력 — 옛 앱 renderCal · calItems · calIcs · calPhone · calExport · calSwipeBind 를 그대로 옮긴 것.
//   달력은 아무것도 저장하지 않는다. 거울이다 — 날짜가 붙은 기록(예정·항해일지·정기점검·정비수첩·수리·주유·일정·문서)을 읽어서 보여 주기만 한다.
//   줄을 누르면 그 기록 창으로 보낸다(calGo). 고른 날에서 새로 만드는 일은 원래 만드는 길이 한다(calAdd).
//   날짜 밑에는 물때 — 삼성 달력이 음력을 다는 자리다. 배에는 물때가 그 자리다.
object Cal {
    // 갈래마다 색과 이름 — 옛 앱 CAL_KINDS (한 곳에서만 정한다)
    val KINDS = linkedMapOf(
        "plan" to (0x4C8FD0 to "예정"), "voyage" to (0x3A6A96 to "항해일지"), "maint" to (0xD9AE63 to "정기점검"),
        "maintDone" to (0x6E8F76 to "지난 정비"), "mlog" to (0x5FB894 to "정비수첩"), "repair" to (0xE4756A to "고장"),
        "repairDone" to (0x5FB894 to "수리일"), "vdoc" to (0xC4574B to "문서"), "fuel" to (0xA98BD6 to "주유"), "sched" to (0x8E9AAB to "일정"))
    data class Row(val date: String, val kind: String, val id: String, val title: String, val time: String)

    // 옛 앱 schedDates — 그 기간(양 끝 포함)에 걸리는 날짜들. 날짜는 글자로만 셈한다(시간대 때문에 하루가 밀리지 않게).
    //   매월 31일·매년 2월 29일처럼 그날이 없는 달(해)은 건너뛴다(구글 캘린더와 같다).
    fun schedDates(s: JsonObject, from: String?, to: String?): List<String> {
        val out = ArrayList<String>()
        val d0 = (s.s("date") ?: "").take(10)
        val m0 = Regex("^(\\d{4})-(\\d{2})-(\\d{2})$").find(d0) ?: return out
        val rep = s.s("rep") ?: ""
        val lo = if (from != null && from > d0) from else d0
        val hi = to ?: d0
        if (hi < lo) return out
        if (rep.isEmpty()) { if (d0 >= lo && d0 <= hi) out.add(d0); return out }
        val Y = m0.groupValues[1].toInt(); val M = m0.groupValues[2].toInt(); val D = m0.groupValues[3].toInt()
        fun ymd(y: Int, m: Int, d: Int) = "%04d-%02d-%02d".format(y, m, d)
        fun days(y: Int, m: Int) = java.time.YearMonth.of(y, m).lengthOfMonth()
        when (rep) {
            "d", "w" -> {
                val step = if (rep == "d") 1L else 7L
                val t0 = LocalDate.of(Y, M, D); val tl = LocalDate.parse(lo)
                var k = maxOf(0L, Math.ceil(java.time.temporal.ChronoUnit.DAYS.between(t0, tl).toDouble() / step).toLong())
                for (n in 0 until 400) {
                    val ds = t0.plusDays(k * step).toString(); k++
                    if (ds > hi) break; if (ds >= lo) out.add(ds)
                }
            }
            "m" -> {
                var y = lo.take(4).toInt(); var m = lo.substring(5, 7).toInt()
                for (n in 0 until 400) {
                    if (D <= days(y, m)) { val ds = ymd(y, m, D); if (ds > hi) break; if (ds >= lo) out.add(ds) }
                    else if (ymd(y, m, 1) > hi) break
                    m++; if (m > 12) { m = 1; y++ }
                }
            }
            "y" -> for (y in lo.take(4).toInt()..hi.take(4).toInt()) {
                if (D > days(y, M)) continue
                val ds = ymd(y, M, D); if (ds >= lo && ds <= hi) out.add(ds)
            }
        }
        return out
    }

    private fun num(v: Double) = if (v == Math.floor(v)) v.toLong().toString() else v.toString()
    private val HM = Regex("^\\d{1,2}:\\d{2}$")

    // 옛 앱 mlogTitle — 안 적었으면 어느 항목/수리/장비 것인지로 세운다
    fun mlogTitle(x: JsonObject, maint: List<JsonObject>, repair: List<JsonObject>): String {
        x.s("title")?.trim()?.ifEmpty { null }?.let { return it }
        x.s("maintId")?.ifBlank { null }?.let { id -> maint.firstOrNull { it.s("typ").isNullOrEmpty() && it.s("id") == id }?.s("name")?.ifBlank { null }?.let { return it } }
        x.s("repairId")?.ifBlank { null }?.let { id -> repair.firstOrNull { it.s("id") == id }?.s("title")?.ifBlank { null }?.let { return it } }
        x.s("gearId")?.ifBlank { null }?.let { id -> maint.firstOrNull { it.s("typ") == "gear" && it.s("id") == id }?.let { g -> Kinds.gear.name(g).ifBlank { null }?.let { return it } } }
        return t("(제목 없음)")
    }

    // 옛 앱 calItems — 그 기간에 걸린 것을 다 모은다 (읽기만 한다)
    fun items(from: String, to: String, boat: JsonObject?, voyage: List<JsonObject>, maint: List<JsonObject>, repair: List<JsonObject>,
              fuel: List<JsonObject>, scheds: List<JsonObject>, vdocs: List<JsonObject>): List<Row> {
        val out = ArrayList<Row>()
        fun add(date: String?, kind: String, id: String?, title: String, time: String? = null) {
            val d = (date ?: "").take(10)
            if (!Regex("^\\d{4}-\\d{2}-\\d{2}$").matches(d)) return
            if (d < from || d > to) return
            out.add(Row(d, kind, id ?: "", title, if (time != null && HM.matches(time)) time else ""))
        }
        // 예정 · 항해일지
        voyage.forEach { v ->
            val k = if (v.b("plan")) "plan" else "voyage"
            add(v.s("date"), k, v.s("id"), v.s("title")?.trim()?.ifEmpty { null } ?: t(KINDS[k]!!.second), v.s("timeOut"))
        }
        // 정기점검 — 다음 할 날과 지난에 한 날들을 다 올린다
        maint.filter { it.s("typ").isNullOrEmpty() }.forEach { m ->
            val nm = m.s("name")?.trim()?.ifEmpty { null } ?: t("정기점검")
            runCatching { Logic.mStatus(m).next }.getOrNull()?.let { add(it.toString(), "maint", m.s("id"), nm) }
            val done = LinkedHashSet<String>()
            m.s("lastDate")?.ifEmpty { null }?.let { done.add(it) }
            m.arr("history").forEach { h -> (h as? JsonObject)?.s("date")?.ifEmpty { null }?.let { done.add(it) } }
            done.forEach { add(it, "maintDone", m.s("id"), nm) }
        }
        // 정비수첩 — 한 날
        maint.filter { it.s("typ") == "log" }.forEach { g -> add(g.s("date"), "mlog", g.s("id"), mlogTitle(g, maint, repair)) }
        // 수리 — 올린 날과 고친 날 둘 다
        repair.forEach { r ->
            val nm = r.s("title")?.trim()?.ifEmpty { null } ?: t("수리")
            r.s("created")?.ifEmpty { null }?.let { add(it, "repair", r.s("id"), nm) }
            r.s("doneDate")?.ifEmpty { null }?.let { add(it, "repairDone", r.s("id"), nm) }
        }
        // 주유 (잔량 확인 기록은 빼고 넣은 것만)
        fuel.forEach { f ->
            if (f.s("kind") == "level") return@forEach
            val L = f.n("liters") ?: f.s("liters")?.toDoubleOrNull()
            val nm = (if (L != null && L > 0) num(L) + "\u00a0L" else t("주유")) + (if (f.b("full")) " · " + t("만탱크") else "")
            add(f.s("date"), "fuel", f.s("id"), nm, f.s("time"))
        }
        // 일정 — 반복이면 그 기간에 걸리는 날마다. 등급의 「일정」 이 「없음」 이면 보이지 않는다
        if (Perm.schedSee(boat)) scheds.forEach { e ->
            val nm = e.s("title")?.trim()?.ifEmpty { null } ?: t("일정")
            schedDates(e, from, to).forEach { d -> add(d, "sched", e.s("id"), nm, e.s("time")) }
        }
        // 문서 만료일
        vdocs.forEach { d -> add(d.s("expiry"), "vdoc", d.s("id"), d.s("title")?.trim()?.ifEmpty { null } ?: t("문서")) }
        return out.sortedWith(compareBy<Row> { it.date }.thenBy { it.kind })
    }

    // ── 달력 파일 (.ics) — 규격을 한 줄이라도 어기면 구글·아이폰이 말없이 안 읽는다
    fun icsEsc(s: String) = s.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,").replace(Regex("\r\n|\r|\n"), "\\\\n")
    // 한 줄은 75 바이트를 넘으면 안 된다. 글자 가운데를 자르지 않는다(한글은 한 자 3바이트).
    fun icsFold(line: String): String {
        val out = StringBuilder(); val cur = StringBuilder(); var n = 0; var first = true
        var i = 0
        while (i < line.length) {
            val cp = line.codePointAt(i); val ch = String(Character.toChars(cp)); i += ch.length
            val w = ch.toByteArray(Charsets.UTF_8).size
            if (n + w > (if (first) 75 else 74)) {
                if (out.isNotEmpty()) out.append("\r\n ")
                out.append(cur); cur.clear(); n = 0; first = false
            }
            cur.append(ch); n += w
        }
        if (out.isNotEmpty()) out.append("\r\n ")
        return out.append(cur).toString()
    }
    fun ics(rows: List<Row>, boatName: String): String {
        val now = java.time.ZonedDateTime.now(java.time.ZoneOffset.UTC)
        val stamp = "%04d%02d%02dT%02d%02d%02dZ".format(now.year, now.monthValue, now.dayOfMonth, now.hour, now.minute, now.second)
        fun ymd(s: String) = s.replace("-", "")
        fun next(s: String) = LocalDate.parse(s).plusDays(1).toString().replace("-", "")
        val L = arrayListOf("BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//baetnil//" + kr.baetnil.app.BuildConfig.VERSION_NAME + "//KO",
            "CALSCALE:GREGORIAN", "METHOD:PUBLISH", "X-WR-CALNAME:" + icsEsc((if (boatName.isNotEmpty()) "$boatName · " else "") + "뱃일"))
        rows.forEach { r ->
            L += "BEGIN:VEVENT"
            L += "UID:" + r.kind + "-" + r.id + "-" + ymd(r.date) + "@baetnil.com"
            L += "DTSTAMP:$stamp"
            L += "DTSTART;VALUE=DATE:" + ymd(r.date)
            L += "DTEND;VALUE=DATE:" + next(r.date)
            L += "SUMMARY:" + icsEsc("[" + t(KINDS[r.kind]!!.second) + "] " + r.title)
            L += "END:VEVENT"
        }
        L += "END:VCALENDAR"
        return L.joinToString("\r\n") { icsFold(it) } + "\r\n"
    }
    fun rowName(r: Row) = "[" + t(KINDS[r.kind]!!.second) + "] " + r.title

    // 옛 앱 saveFile — 잠깐 두는 자리에 쓴 다음 「어디에 넣을까」(공유 창)를 묻는다. 못 넣었으면 까닭을 돌려준다.
    fun saveFile(c: android.content.Context, name: String, text: String): String = runCatching {
        val dir = java.io.File(c.cacheDir, "share").apply { mkdirs() }
        val f = java.io.File(dir, name); f.writeText(text)
        val u = androidx.core.content.FileProvider.getUriForFile(c, c.packageName + ".fileprovider", f)
        val i = Intent(Intent.ACTION_SEND).setType("text/calendar").putExtra(Intent.EXTRA_STREAM, u).putExtra(Intent.EXTRA_TITLE, name)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        c.startActivity(Intent.createChooser(i, name).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        ""
    }.getOrElse { (it.message ?: it.toString()).take(140) }

    // ★★ 폰 달력에 바로 넣기 (옛 앱 4.108) — 문 하나에 세 길:
    //   ① 폰 달력 창(권한을 안 묻는다 — 구글 공식 권장 인텐트)  ② 구글 달력 「일정 만들기」  ③ 그 날짜짜리 달력 파일
    fun phone(c: android.content.Context, r: Row, boatName: String) {
        val a = runCatching { LocalDate.parse(r.date).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli() }.getOrNull()
        if (a != null) {
            val i = Intent(Intent.ACTION_INSERT).setData(CalendarContract.Events.CONTENT_URI)
                .putExtra(CalendarContract.Events.TITLE, rowName(r)).putExtra(CalendarContract.EXTRA_EVENT_ALL_DAY, true)
                .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, a).putExtra(CalendarContract.EXTRA_EVENT_END_TIME, a + 86400000L)
                .putExtra(CalendarContract.Events.DESCRIPTION, "뱃일")
            if (runCatching { c.startActivity(i); true }.getOrDefault(false)) return
        }
        // ② 구글 달력 「일정 만들기」 — 하루 종일 일정은 끝나는 날을 다음 날로 적는다
        runCatching {
            val d2 = LocalDate.parse(r.date).plusDays(1).toString().replace("-", "")
            val u = Uri.parse("https://calendar.google.com/calendar/render").buildUpon()
                .appendQueryParameter("action", "TEMPLATE").appendQueryParameter("text", rowName(r))
                .appendQueryParameter("dates", r.date.replace("-", "") + "/" + d2)
                .appendQueryParameter("details", "뱃일" + (if (boatName.isNotEmpty()) " · $boatName" else ""))
                .appendQueryParameter("ctz", ZoneId.systemDefault().id).build()
            c.startActivity(Intent(Intent.ACTION_VIEW, u)); return
        }
        // ③ 그 날짜짜리 달력 파일
        val why = saveFile(c, "baetnil-" + r.date + ".ics", ics(listOf(r), boatName))
        if (why.isNotEmpty()) Say.tell(t("파일로 저장하지 못했습니다.") + "\n\n" + why, kind = "bad")
    }

    // ★ 요일·달 이름은 사전에 안 태운다 — 언어별로 곧장 적는다 (옛 앱 CAL_DOW · CAL_MON)
    private val DOW = mapOf("ko" to listOf("일", "월", "화", "수", "목", "금", "토"), "en" to listOf("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"),
        "ru" to listOf("Вс", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб"), "ja" to listOf("日", "月", "火", "水", "木", "金", "土"))
    private val MON = mapOf("en" to listOf("January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"),
        "ru" to listOf("Январь", "Февраль", "Март", "Апрель", "Май", "Июнь", "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"))
    fun lang() = I18n.lang().let { if (DOW.containsKey(it)) it else "ko" }
    // 한 주가 어느 요일에 시작하나 — 러시아어는 월요일부터 (옛 앱 4.117)
    fun weekStart() = if (lang() == "ru") 1 else 0
    fun dow(): List<String> { val a = DOW[lang()]!!; val w = weekStart(); return if (w > 0) a.drop(w) + a.take(w) else a }
    fun dowName(d: LocalDate) = DOW[lang()]!![d.dayOfWeek.value % 7]
    fun dowReal(col: Int) = (col + weekStart()) % 7
    fun title(y: Int, m: Int): String {
        val v = lang(); MON[v]?.let { return it[(m - 1 + 12) % 12] + " " + y }
        return if (v == "ja") "${y}年${m}月" else "${y}년 ${m}월"
    }
    // 옛 앱 hm — 「9:5」 「9시 5」 도 09:05 로
    fun hm(v: String): String {
        val m = Regex("^(\\d{1,2})\\s*[:시]?\\s*(\\d{1,2})$").find(v.trim()) ?: return v
        return "%02d:%02d".format(minOf(23, m.groupValues[1].toInt()), minOf(59, m.groupValues[2].toInt()))
    }
}

private val KIND_OF = mapOf("plan" to Kinds.voyage, "voyage" to Kinds.voyage, "maint" to Kinds.maint, "maintDone" to Kinds.maint,
    "mlog" to Kinds.mlog, "repair" to Kinds.repair, "repairDone" to Kinds.repair, "vdoc" to Kinds.vdoc, "fuel" to Kinds.fuel, "sched" to Kinds.sched)

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun CalScreen() {
    val ctx = LocalContext.current
    val boat by Store.boat.collectAsState(initial = null)
    val locked by Store.locked.collectAsState()
    val look = lookOf(Store.theme.collectAsState().value)
    val cs = MaterialTheme.colorScheme
    val voyage by Store.recs("voyage").collectAsState(initial = emptyList())
    val maint by Store.recs("maint").collectAsState(initial = emptyList())
    val repair by Store.recs("repair").collectAsState(initial = emptyList())
    val fuel by Store.recs("fuel").collectAsState(initial = emptyList())
    val scheds by Store.recs("scheds").collectAsState(initial = emptyList())
    val vdocs by Store.recs("vdocs").collectAsState(initial = emptyList())
    var ym by rememberSaveable { mutableStateOf(today().take(7)) }
    var sel by rememberSaveable { mutableStateOf("") }
    var open by remember { mutableStateOf<Triple<Kind, JsonObject, Boolean>?>(null) }

    val Y = ym.take(4).toInt(); val M = ym.substring(5, 7).toInt()
    val first = LocalDate.of(Y, M, 1)
    val last = first.lengthOfMonth()
    val lead = (first.dayOfWeek.value % 7 - Cal.weekStart() + 7) % 7   // 월요일부터인 말에서는 시작 칸이 그만큼 당겨진다
    val from = "$ym-01"; val to = "$ym-%02d".format(last)
    val boatName = boat?.s("name") ?: ""
    val rows = remember(ym, boat, voyage, maint, repair, fuel, scheds, vdocs) { Cal.items(from, to, boat, voyage, maint, repair, fuel, scheds, vdocs) }
    val byDay = rows.groupBy { it.date }
    val td = today()
    val st = Moon.tideStyle(boat)
    val sun = OldColor.of(0xE4756A, look); val sat = OldColor.of(0x7FB3E0, look)
    val th = cs.onPrimaryContainer

    fun move(n: Int) { ym = first.plusMonths(n.toLong()).toString().take(7); sel = "" }
    // 옛 앱 needPerm — 이 배에서 쓸 권한이 없으면 큰 창으로 알린다
    fun need(key: String): Boolean {
        if (Perm.ok(boat, key)) return false
        Say.tell(I18n.tsub("이 배에서 {what}을(를) 작성할 권한이 없습니다.", mapOf("what" to t(Perm.NAME[key] ?: key))) + "\n\n" +
            t("작성해도 이 기기에만 저장되고 다른 사람에게는 보이지 않습니다.") + "\n" + t("선주에게 등급을 올려 달라고 요청하세요. 「등급 설정」에서 변경할 수 있습니다."),
            big = true, kind = "bad")
        return true
    }
    // 옛 앱 calAdd — 그 날짜로 새 기록. 만드는 모양은 원래 것(Kinds.fresh · addPlan)을 쓴다
    fun add(kind: String) {
        if (locked) return
        val d = sel.ifEmpty { td }
        fun seed(o: JsonObject, vararg p: Pair<String, JsonElement>) = JsonObject(o + p.toMap())
        when (kind) {
            // 옛 앱 addPlan — 예정은 시각·위치·날씨를 비워 둔다
            "plan" -> { if (need("voyage")) return
                open = Triple(Kinds.voyage, seed(Kinds.voyage.fresh(), "plan" to JsonPrimitive(true), "date" to JsonPrimitive(d), "timeOut" to JsonPrimitive("")), true) }
            "mlog" -> { if (need("maint")) return; open = Triple(Kinds.mlog, seed(Kinds.mlog.fresh(), "date" to JsonPrimitive(d)), true) }
            "repair" -> { if (need("maint")) return; open = Triple(Kinds.repair, seed(Kinds.repair.fresh(), "created" to JsonPrimitive(d)), true) }
            "sched" -> { if (need("sched")) return; open = Triple(Kinds.sched, seed(Kinds.sched.fresh(), "date" to JsonPrimitive(d)), true) }
        }
    }
    // 옛 앱 calGo — 줄을 누르면 그 기록 창으로 (달력은 기록을 품지 않는다)
    fun go(r: Cal.Row) {
        val k = KIND_OF[r.kind] ?: return
        val all = when (k.coll) { "voyage" -> voyage; "maint" -> maint; "repair" -> repair; "fuel" -> fuel; "scheds" -> scheds; else -> vdocs }
        all.firstOrNull { it.s("id") == r.id }?.let { open = Triple(k, it, false) }
    }

    val swipe = with(LocalDensity.current) { 55.dp.toPx() }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        // 머리 — 달 넘기기 · 오늘
        Row(Modifier.fillMaxWidth().padding(start = 6.dp, end = 14.dp, top = 6.dp, bottom = 2.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(44.dp).clickable { move(-1) }, contentAlignment = Alignment.Center) { Text("‹", fontSize = 26.sp, color = cs.onSurface) }
            Text(Cal.title(Y, M), fontSize = 19.sp, fontWeight = FontWeight.ExtraBold, color = th, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Box(Modifier.size(44.dp).clickable { move(1) }, contentAlignment = Alignment.Center) { Text("›", fontSize = 26.sp, color = cs.onSurface) }
            Spacer(Modifier.weight(1f))
            OutlinedButton({ ym = td.take(7); sel = td }) { Text(t("오늘")) }
        }
        // ★ 옆으로 밀어 달 넘기기 (옛 앱 4.107) — 왼쪽으로 밀면 다음 달, 오른쪽으로 밀면 지난 달.
        //   세로로 더 많이 움직였거나 느리게 끈 것(0.7초 넘게)은 넘기지 않는다. 민 것이면 날짜를 안 연다.
        Column(Modifier.background(cs.outline).pointerInput(Unit) {
            awaitEachGesture {
                val d = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                val x0 = d.position.x; val y0 = d.position.y; val t0 = d.uptimeMillis
                var up: androidx.compose.ui.input.pointer.PointerInputChange? = null
                while (true) {
                    val e = awaitPointerEvent(PointerEventPass.Initial)
                    val c = e.changes.firstOrNull { it.id == d.id } ?: break
                    if (e.changes.size > 1) break
                    if (!c.pressed) { up = c; break }
                }
                val u = up ?: return@awaitEachGesture
                val dx = u.position.x - x0; val dy = u.position.y - y0; val ms = u.uptimeMillis - t0
                if (Math.abs(dx) < swipe || Math.abs(dx) < Math.abs(dy) * 1.6f || ms > 700) return@awaitEachGesture
                u.consume()
                move(if (dx < 0) 1 else -1)
            }
        }) {
            // 요일 줄
            Row(Modifier.fillMaxWidth().padding(bottom = 1.dp), horizontalArrangement = Arrangement.spacedBy(1.dp)) {
                Cal.dow().forEachIndexed { i, n ->
                    val w = Cal.dowReal(i)
                    Text(n, Modifier.weight(1f).background(cs.background).padding(vertical = 5.dp), textAlign = TextAlign.Center,
                        fontSize = 11.sp, fontWeight = FontWeight.Bold, color = if (w == 0) sun else if (w == 6) sat else cs.onSurfaceVariant)
                }
            }
            // 날짜 칸
            val cells = (0 until lead).map { 0 } + (1..last).toList()
            val padded = cells + List((7 - cells.size % 7) % 7) { 0 }
            padded.chunked(7).forEach { week ->
                Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).padding(bottom = 1.dp), horizontalArrangement = Arrangement.spacedBy(1.dp)) {
                    week.forEachIndexed { col, d ->
                        if (d == 0) { Box(Modifier.weight(1f).fillMaxHeight().heightIn(min = 82.dp).background(cs.outline.copy(alpha = 0.35f))); return@forEachIndexed }
                        val ds = "$ym-%02d".format(d)
                        val w = Cal.dowReal(col)
                        val its = byDay[ds] ?: emptyList()
                        val tide = remember(ds, st) { runCatching { Moon.tideName(ds, st) }.getOrDefault("") }
                        Column(Modifier.weight(1f).fillMaxHeight().heightIn(min = 82.dp).background(if (ds == sel) cs.primaryContainer else cs.background)
                            .clickable { sel = if (sel == ds) "" else ds }.padding(start = 2.dp, end = 2.dp, top = 3.dp, bottom = 4.dp)) {
                            val numColor = if (w == 0) sun else if (w == 6) sat else cs.onSurface
                            if (ds == td) Box(Modifier.align(Alignment.CenterHorizontally).size(21.dp).background(th, CircleShape), contentAlignment = Alignment.Center) {
                                Text("$d", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = cs.background)
                            } else Text("$d", Modifier.fillMaxWidth(), textAlign = TextAlign.Center, fontSize = 13.sp, fontWeight = FontWeight.Bold, color = numColor)
                            Text(tide, Modifier.fillMaxWidth().heightIn(min = 12.dp), textAlign = TextAlign.Center, fontSize = 9.sp, lineHeight = 12.sp,
                                color = OldColor.of(0x6E8497, look), maxLines = 1, overflow = TextOverflow.Ellipsis)
                            its.take(2).forEach { r ->
                                Row(Modifier.fillMaxWidth().padding(start = 1.dp, end = 1.dp, top = 1.5.dp).background(cs.surfaceVariant, RoundedCornerShape(2.dp))) {
                                    Box(Modifier.width(3.dp).height(14.dp).background(OldColor.of(Cal.KINDS[r.kind]!!.first, look)))
                                    Text(r.title, Modifier.padding(horizontal = 3.dp, vertical = 1.dp), fontSize = 9.5.sp, lineHeight = 13.sp,
                                        color = cs.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                }
                            }
                            if (its.size > 2) Text(I18n.tsub("{n}건 더", mapOf("n" to its.size - 2)), Modifier.padding(horizontal = 4.dp, vertical = 1.dp),
                                fontSize = 9.sp, color = cs.onSurfaceVariant)
                        }
                    }
                }
            }
        }
        // ★ 내보내기는 표 아래 제 줄에 둔다 (머리줄에 두면 좁은 화면에서 달 이름 위로 겹친다)
        Row(Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
            OutlinedButton({
                val err = Cal.saveFile(ctx, "baetnil-$ym.ics", Cal.ics(rows, boatName))
                if (err.isNotEmpty()) Say.tell(t("파일로 저장하지 못했습니다.") + "\n\n" + err, kind = "bad")
                else Say.tell(t("구글 · 아이폰 캘린더에 추가할 수 있습니다"), kind = "good")
            }) { Text(t("달력 파일 내보내기")) }
            Text(t("구글 · 아이폰 캘린더에 추가할 수 있습니다"), Modifier.weight(1f), fontSize = 11.sp, color = cs.onSurfaceVariant)
        }
        // 고른 날 — 그 날 것을 다 펼치고, 새로 만드는 길을 둔다
        if (sel.isNotEmpty()) {
            val its = byDay[sel] ?: emptyList()
            val nm = runCatching { Moon.tideName(sel, st) }.getOrDefault("")
            val mark = runCatching { Moon.tideMark(sel, st) }.getOrDefault("")
            val selDow = runCatching { Cal.dowName(LocalDate.parse(sel)) }.getOrDefault("")
            Column(Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 20.dp).background(cs.surface, RoundedCornerShape(15.dp))
                .padding(horizontal = 14.dp, vertical = 12.dp)) {
                Row(Modifier.padding(bottom = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                    Text(sel + (if (selDow.isNotEmpty()) " ($selDow)" else ""), fontSize = 16.sp, fontWeight = FontWeight.ExtraBold, color = th)
                    if (nm.isNotEmpty()) Text(nm, Modifier.border(1.dp, cs.outlineVariant, RoundedCornerShape(10.dp)).padding(horizontal = 8.dp, vertical = 2.dp), fontSize = 12.sp, color = cs.onSurface)
                    if (mark.isNotEmpty()) Text(mark, Modifier.background(cs.primaryContainer, RoundedCornerShape(10.dp)).padding(horizontal = 8.dp, vertical = 2.dp), fontSize = 12.sp, color = th)
                }
                if (its.isEmpty()) Text(t("이 날짜에 추가"), Modifier.padding(vertical = 8.dp, horizontal = 2.dp), fontSize = 13.sp, color = cs.onSurfaceVariant)
                its.forEach { r ->
                    HorizontalDivider(color = cs.outline)
                    Row(Modifier.fillMaxWidth().clickable { go(r) }.padding(vertical = 9.dp, horizontal = 2.dp), verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Box(Modifier.width(3.dp).height(17.dp).background(OldColor.of(Cal.KINDS[r.kind]!!.first, look), RoundedCornerShape(2.dp)))
                        Text(t(Cal.KINDS[r.kind]!!.second), Modifier.widthIn(min = 52.dp), fontSize = 11.sp, color = cs.onSurfaceVariant)
                        if (r.time.isNotEmpty()) Text(Cal.hm(r.time), fontSize = 12.sp, color = th)
                        Text(r.title, Modifier.weight(1f), fontSize = 14.sp, color = cs.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        OutlinedButton({ Cal.phone(ctx, r, boatName) }, Modifier.heightIn(min = 30.dp), contentPadding = PaddingValues(horizontal = 9.dp, vertical = 4.dp)) {
                            Text(t("달력에 추가"), fontSize = 11.sp, color = cs.onSurfaceVariant)
                        }
                    }
                }
                if (!locked) {
                    FlowRow(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(7.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                        listOf("plan" to "+ 예정", "mlog" to "+ 정비수첩", "repair" to "+ 고장", "sched" to "+ 일정").forEach { (k, l) ->
                            OutlinedButton({ add(k) }) { Text(t(l)) }
                        }
                    }
                }
            }
        } else if (rows.isEmpty()) {
            Text(t("이 달에는 아무것도 없습니다"), Modifier.padding(16.dp), fontSize = 13.sp, color = cs.onSurfaceVariant)
        }
        Spacer(Modifier.height(24.dp))
    }
    open?.let { (k, o, isNew) -> RecEdit(k, o, isNew, locked) { open = null } }
}
