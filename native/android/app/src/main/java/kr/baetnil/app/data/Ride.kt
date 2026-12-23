package kr.baetnil.app.data

import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.t

// ===== 같이 타기 · 예정 항해 (옛 앱 rideBox · rideInfo · rideTitle · rideLines · rideEdit · ridePush · rideStop · rideDeadline
//       · planPast · planWhen · planStart · planLate — www/index.html 21387~21430 · 35674~35905)
// ★ 돈을 받고 사람을 태우려면 신고·등록이 있어야 한다. 그래서 금액 칸을 아예 만들지 않는다 (옛 앱 그대로).
object Ride {
    fun isPlan(o: JsonObject?) = (o?.get("plan") as? JsonPrimitive)?.booleanOrNull == true
    fun want(o: JsonObject): List<String> = o.arr("rideWant").mapNotNull { (it as? JsonPrimitive)?.contentOrNull }
    private fun nOf(o: JsonObject): Int = (o.n("rideN") ?: 0.0).toInt().let { if (it <= 0) 1 else it }

    // 마감 날짜 — 출항일에서 며칠 앞인가. 여기 한 곳에서만 센다 (옛 rideDeadline)
    fun deadline(date: String?, close: Int): String {
        val d = runCatching { java.time.LocalDate.parse(date ?: "") }.getOrNull() ?: return ""
        return d.minusDays(close.toLong()).toString()
    }
    // ★ 모집 내용을 담는 자리를 한 곳에서만 만든다 (옛 rideInfo) — 항해일지에도 글판 글에도 같은 것이 들어간다
    fun info(o: JsonObject, b: JsonObject?): JsonObject = buildJsonObject {
        put("vid", o.s("id") ?: ""); put("date", o.s("date") ?: ""); put("from", o.s("from") ?: ""); put("to", o.s("to") ?: "")
        put("n", nOf(o)); put("trip", o.s("rideTrip")?.ifEmpty { null } ?: "air")
        put("want", JsonArray(want(o).map { JsonPrimitive(it) }))
        put("cost", o.s("rideCost")?.ifEmpty { null } ?: "none"); put("until", o.s("rideUntil") ?: "")
        put("open", o.b("rideOn"))
        put("boatType", Store.BOAT_TYPES[b?.s("type") ?: ""] ?: ""); put("port", b?.s("homeport") ?: "")
    }
    // 옛 rideTitle
    fun title(o: JsonObject, b: JsonObject?): String {
        val md = (o.s("date") ?: "").let { if (it.length >= 5) it.substring(5) else "" }.replaceFirst("-", "/")
        val where = o.s("from")?.ifEmpty { null } ?: b?.s("homeport") ?: ""
        return (md + " " + where + " " + Talk.rideName(Talk.RIDE_TRIP, o.s("rideTrip")) + " · " + I18n.tsub("{n}자리", mapOf("n" to nOf(o))))
            .replace(Regex("\\s+"), " ").trim()
    }
    // 옛 rideLines
    fun lines(o: JsonObject): List<String> {
        val w = want(o).map { Talk.rideName(Talk.RIDE_WANT, it) }.joinToString(" · ")
        val from = o.s("from") ?: ""; val to = o.s("to") ?: ""
        return listOf(
            t("{d} 출항 예정입니다.").split("{d}").joinToString(o.s("date") ?: ""),
            t("자리") + " — " + nOf(o),
            t("항해 종류") + " — " + Talk.rideName(Talk.RIDE_TRIP, o.s("rideTrip")),
            if (from.isNotEmpty() || to.isNotEmpty()) t("항로") + " — " + from.ifEmpty { "—" } + " → " + to.ifEmpty { "—" } else "",
            t("모집 대상") + " — " + w.ifEmpty { t("누구나") },
            t("비용") + " — " + Talk.rideName(Talk.RIDE_COST, o.s("rideCost")),
            o.s("rideUntil")?.ifEmpty { null }?.let { u -> t("{d}까지 모집합니다").split("{d}").joinToString(u) } ?: "",
            o.s("rideNote") ?: "").filter { it.isNotEmpty() }
    }
    // ★ 금액이 적히면 안 된다 — 무등록 유상 운송이 된다 (옛 rideEdit 의 검사)
    val MONEY = Regex("[0-9][0-9,.]*\\s*(원|만원|천원|만 원|천 원)")

    // 옛 ridePush — 글판에 올리거나 고친다. 돌려주는 것: 새 ridePost 가 붙은 기록(올렸으면) · 못 올렸으면 까닭
    suspend fun push(o: JsonObject, b: JsonObject?): Pair<JsonObject, String> {
        val lines = lines(o)
        val blocks = listOf(buildJsonObject { put("t", "text"); put("v", lines.joinToString("\n")) })
        return runCatching {
            val pid = o.s("ridePost")?.ifEmpty { null }
            if (pid != null) {
                Talk.edit(pid, buildJsonObject {
                    put("title", title(o, b)); put("blocks", JsonArray(blocks)); put("body", lines.joinToString("\n\n"))
                    put("ride", info(o, b)); put("kw", JsonArray(Kw.of(title(o, b), Me.name()).map { JsonPrimitive(it) }))
                })
                o to ""
            } else {
                val post = JsonObject(Talk.body("ride", Store.ccFor(b?.n("lat"), b?.n("lon")), News.boatRegion(b), title(o, b), blocks, b)   /* 옛 5.69 — cc: boatCc(), region: boatRegion() */ + ("ride" to info(o, b)))
                Talk.add(post)
                JsonObject(o + ("ridePost" to JsonPrimitive(post.s("id") ?: ""))) to ""
            }
        }.getOrElse { e -> o to (e.message ?: e.toString()) }
    }
    // 옛 rideStop 의 글판 쪽 — 글은 마감 상태로 바꾼다
    suspend fun closePost(o: JsonObject, b: JsonObject?) {
        val pid = o.s("ridePost")?.ifEmpty { null } ?: return
        val info = JsonObject(info(o, b) + ("open" to JsonPrimitive(false)))
        runCatching { Talk.edit(pid, buildJsonObject { put("ride", info) }) }
    }
    // 옛 rideGoPost — 글을 받아 온다
    suspend fun post(id: String): JsonObject? = runCatching {
        val d = FirebaseFirestore.getInstance().collection("community").document(id).get().await()
        if (!d.exists()) null else JsonObject(mapOf("id" to JsonPrimitive(d.id)) + (Json.fromFs(d.data) as? JsonObject ?: JsonObject(emptyMap())))
    }.getOrNull()

    // ── 예정 → 진짜 항해 (옛 planPast · planWhen)
    // 예정 시각이 이미 지났는가 (시각이 없으면 그 날 23:59)
    fun past(o: JsonObject): Boolean {
        val d = runCatching { java.time.LocalDate.parse(o.s("date") ?: "") }.getOrNull() ?: return false
        val m = Regex("^(\\d{1,2}):(\\d{2})$").find(o.s("timeOut") ?: "")
        val at = d.atTime(m?.groupValues?.get(1)?.toInt() ?: 23, m?.groupValues?.get(2)?.toInt() ?: 59)
        return at.isBefore(java.time.LocalDateTime.now())
    }
    fun whenText(o: JsonObject): String {
        val d = runCatching { java.time.LocalDate.parse(o.s("date") ?: "") }.getOrNull() ?: return o.s("date") ?: ""
        val loc = when (I18n.lang()) { "ja" -> java.util.Locale.JAPAN; "en" -> java.util.Locale.US; "ru" -> java.util.Locale("ru", "RU"); else -> java.util.Locale.KOREA }
        val s = d.format(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.LONG).withLocale(loc))
        val tm = o.s("timeOut") ?: ""
        return if (Regex("^\\d{2}:\\d{2}$").matches(tm)) "$s $tm" else s
    }
}
