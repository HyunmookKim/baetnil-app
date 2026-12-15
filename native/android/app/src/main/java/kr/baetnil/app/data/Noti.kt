package kr.baetnil.app.data

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.t

/*
 * 알림 설정 — 옛 앱 NOTI_KEY · NOTI_DEF · notiGet · notiSet · notiSubOn · notiCatOn · notiQuietNow ·
 *   maintNotiOn · maintSnoozed · SNOOZE · BEFORE_OPT · AGAIN_OPT · AGAIN_TIMES · maintBeforeName · maintAgainName · maintWhenText 그대로.
 *   기기 칸 "bt_noti" (계정마다 갈리지 않는다 — 옛 앱 localStorage 와 같다).
 *   ★ 없는 칸은 기본값으로 메운다. 모르는 칸은 지우지 않고 그대로 둔다.
 */
object Noti {
    const val KEY = "bt_noti"
    val BEFORE_OPT = listOf(0, 1, 3, 7, 14, 30)
    val AGAIN_OPT = listOf(0, 1, 3, 7)
    const val AGAIN_TIMES = 3
    // 옛 앱 SNOOZE — 미루기 단추
    val SNOOZE = listOf(3 to "3일 뒤", 7 to "1주 뒤", 14 to "2주 뒤", 30 to "한 달 뒤")

    data class Cfg(
        val on: Boolean = false,
        val myComment: Boolean = true,
        val maint: Boolean = true,
        val quiet: Boolean = true,
        val from: String = "22:00",
        val to: String = "06:00",
        val maintBefore: Int = 7,
        val maintAgain: Int = 3,
        val maintAt: String = "09:00",
        val boatPlan: Boolean = true,
        val series: List<String> = emptyList(),
        val krCats: List<String> = emptyList(),
        val wwCats: List<String> = emptyList()
    )

    private fun prefs() = I18n.app().getSharedPreferences("baetnil", Context.MODE_PRIVATE)
    private fun raw(): JsonObject = runCatching { Json.parse(prefs().getString(KEY, null) ?: "{}").jsonObject }.getOrDefault(JsonObject(emptyMap()))

    private fun load(): Cfg {
        val o = raw()
        val d = Cfg()
        fun b(k: String, v: Boolean) = (o[k] as? JsonPrimitive)?.booleanOrNull ?: v
        fun s(k: String, v: String) = (o[k] as? JsonPrimitive)?.contentOrNull ?: v
        fun n(k: String, v: Int) = (o[k] as? JsonPrimitive)?.doubleOrNull?.toInt() ?: v
        fun l(k: String) = (o[k] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull } ?: emptyList()
        return Cfg(b("on", d.on), b("myComment", d.myComment), b("maint", d.maint), b("quiet", d.quiet),
            s("from", d.from), s("to", d.to), n("maintBefore", d.maintBefore), n("maintAgain", d.maintAgain), s("maintAt", d.maintAt),
            b("boatPlan", d.boatPlan), l("series"), l("krCats"), l("wwCats"))
    }

    val cfg = MutableStateFlow(load())
    fun get(): Cfg = cfg.value

    // 설정이 바뀌면 걸어 둔 알람 · 서버 것도 같이 바뀌어야 한다 (옛 앱 notiSet → maintAlarmSoon · fcmSoon)
    val after = ArrayList<() -> Unit>()

    fun set(c: Cfg): Cfg {
        val arr = { v: List<String> -> JsonArray(v.map { JsonPrimitive(it) }) }
        val o = buildJsonObject {
            for ((k, v) in raw()) put(k, v)
            put("on", c.on)
            put("myComment", c.myComment)
            put("maint", c.maint)
            put("quiet", c.quiet)
            put("from", c.from)
            put("to", c.to)
            put("maintBefore", c.maintBefore)
            put("maintAgain", c.maintAgain)
            put("maintAt", c.maintAt)
            put("boatPlan", c.boatPlan)
            put("series", arr(c.series))
            put("krCats", arr(c.krCats))
            put("wwCats", arr(c.wwCats))
        }
        prefs().edit().putString(KEY, Json.str(o)).apply()
        cfg.value = c
        after.forEach { f -> runCatching { f() } }
        return c
    }

    // ── 구독 · 관심 (옛 앱 notiCatKey · notiSubOn · notiCatOn)
    fun cats(c: Cfg, kind: String) = if (kind == "ww") c.wwCats else c.krCats
    fun withCats(c: Cfg, kind: String, v: List<String>) = if (kind == "ww") c.copy(wwCats = v) else c.copy(krCats = v)
    fun subOn(name: String?): Boolean {
        val n = (name ?: "").trim()
        return n.isNotEmpty() && n in get().series
    }
    fun catOn(kind: String, cat: String?): Boolean {
        val c = (cat ?: "").trim()
        return c.isNotEmpty() && c in cats(get(), kind)
    }

    // 지금 밤 시간인가 (옛 앱 notiQuietNow) — 22:00~06:00 처럼 자정을 넘는 구간이 보통이다
    fun quietAt(h: Int, m: Int, c: Cfg = get()): Boolean {
        if (!c.quiet) return false
        val mm = { v: String -> val a = v.split(":"); (a.getOrNull(0)?.toIntOrNull() ?: 0) * 60 + (a.getOrNull(1)?.toIntOrNull() ?: 0) }
        val x = h * 60 + m
        val f = mm(c.from)
        val tt = mm(c.to)
        if (f == tt) return false
        return if (f < tt) (x >= f && x < tt) else (x >= f || x < tt)
    }

    // ── 항목마다 (옛 앱 maintNotiOn · maintSnoozed)
    fun itemOn(it: JsonObject?): Boolean = (it?.get("noti") as? JsonPrimitive)?.booleanOrNull != false
    fun snoozed(it: JsonObject?, today: java.time.LocalDate = java.time.LocalDate.now()): Boolean {
        val s = (it?.get("snooze") as? JsonPrimitive)?.contentOrNull ?: return false
        if (s.isEmpty()) return false
        val d = runCatching { java.time.LocalDate.parse(s.take(10)) }.getOrNull() ?: return false
        return !today.isAfter(d)
    }

    // ── 말 (옛 앱 maintBeforeName · maintAgainName · maintWhenText)
    fun beforeName(n: Int) = if (n > 0) I18n.tsub("{n}일 전", mapOf("n" to n)) else t("당일에만")
    fun againName(n: Int) = if (n > 0) I18n.tsub("{n}일마다", mapOf("n" to n)) else t("안 함")
    fun whenText(c: Cfg = get()) = listOf(beforeName(c.maintBefore), t("당일"), againName(c.maintAgain), c.maintAt).filter { it.isNotEmpty() }.joinToString(" · ")
}

/*
 * 시각 칸 — 옛 앱 hm · hmParse · hmType · hmSay 그대로.
 *   ★ 바늘시계를 쓰지 않는다. 숫자 자판으로 네 자리를 치고, 친 것을 말로 되비친다 (사장님 지적, 4.128).
 */
object Hm {
    fun norm(v: String?): String {
        val m = Regex("^(\\d{1,2})\\s*[:시]?\\s*(\\d{1,2})$").find((v ?: "").trim()) ?: return v ?: ""
        val h = minOf(23, m.groupValues[1].toInt())
        val mi = minOf(59, m.groupValues[2].toInt())
        return "%02d:%02d".format(java.util.Locale.ROOT, h, mi)
    }
    // null = 잘못 친 것, "" = 비운 것
    fun parse(v: String?): String? {
        val d = (v ?: "").replace(Regex("\\D"), "")
        if (d.isEmpty()) return ""
        val h = if (d.length <= 2) d.toInt() else d.substring(0, d.length - 2).toInt()
        val m = if (d.length <= 2) 0 else d.takeLast(2).toInt()
        if (h !in 0..23 || m !in 0..59) return null
        return "%02d:%02d".format(java.util.Locale.ROOT, h, m)
    }
    fun type(v: String): String {
        val d = v.replace(Regex("\\D"), "").take(4)
        return if (d.length > 2) d.take(2) + ":" + d.drop(2) else d
    }
    fun say(v: String?): String {
        val m = Regex("^(\\d{2}):(\\d{2})$").find(norm(v)) ?: return ""
        if (I18n.lang() == "ru") return ""
        val hh = m.groupValues[1].toInt()
        val mm = m.groupValues[2].toInt()
        var h = hh % 12
        if (h == 0) h = 12
        val arg = mapOf("h" to h, "m" to "%02d".format(java.util.Locale.ROOT, mm))
        if (hh == 0) return if (mm == 0) t("밤 12시") else I18n.tsub("밤 12시 {m}분", arg)
        if (hh == 12) return if (mm == 0) t("낮 12시") else I18n.tsub("낮 12시 {m}분", arg)
        val pm = hh >= 12
        return if (mm == 0) I18n.tsub(if (pm) "오후 {h}시" else "오전 {h}시", arg)
        else I18n.tsub(if (pm) "오후 {h}시 {m}분" else "오전 {h}시 {m}분", arg)
    }
}
