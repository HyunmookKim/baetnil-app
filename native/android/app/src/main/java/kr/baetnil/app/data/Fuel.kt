package kr.baetnil.app.data

import kotlinx.serialization.json.*
import kr.baetnil.app.data.Logic.hm
import kr.baetnil.app.data.Logic.pf

// ★ 연료 셈 — 옛 앱 fuelAt · fuelUses · fuelHoursIn · fuelLegacyAt · fuelEvents · fuelSplit · fuelModel ·
//   fuelRate · fuelLeft · fuelSet · fuelLphSet · fuelMarkRaw · fuelMark · fuelHow · fuelSinceFull · ehSince · ehTotal 을 그대로.
//   (옛 앱 5.24 「기록이 빠져도 잔량이 맞게」 — 진짜 양을 아는 때마다 잔량을 다시 맞추고 소비율을 다시 잰다)
object Fuel {
    data class Use(val s: Long, val e: Long, val h: Double, val idle: Boolean)
    data class Hrs(val all: Double, val idle: Double)
    data class Ev(val ms: Long, val k: String, val kind: String, val level: Double? = null, val liters: Double = 0.0,
                  val rec: JsonObject? = null, val date: String = "", val time: String = "", val gauge: String = "", val legacy: Boolean = false)
    class Seg(val from: Ev, val to: Ev, val used: Double?, val h: Double, val hIdle: Double, val added: Double, val before: Double?) {
        var lph: Double? = null; var pred: Double? = null; var diff: Double? = null
    }
    data class Split(val voy: Double, val idle: Double)
    data class Left(val left: Double, val used: Double, val since: Double, val added: Double, val from: String, val time: String,
                    val fromKind: String, val rate: Double?, val mine: Boolean, val gauge: String)
    class Model(val segs: List<Seg>, val good: List<Seg>, val recent: List<Seg>, val rate: Double?, val split: Split?,
                val safe: Double?, val use: Double?, val left: Left?, val last: Ev?, val tank: Double, val uses: List<Use>, val now: Long,
                val events: List<Ev>) {
        fun H(a: Long, b: Long) = hoursIn(uses, a, b)
    }

    // 옛 앱 boatSpec('fuelTank') — 모르면 0
    fun tank(boat: JsonObject?): Double = pf(boat?.get("spec") as? JsonObject, "fuelTank")?.takeIf { it > 0 } ?: 0.0
    // 옛 앱 fuelSet · fuelLphSet · fuelHow
    fun set(boat: JsonObject?): JsonObject = boat?.get("fuelSet") as? JsonObject ?: JsonObject(emptyMap())
    fun lphSet(boat: JsonObject?): Double? = pf(set(boat), "lph")?.takeIf { it > 0 }
    fun how(boat: JsonObject?): String = if (set(boat).s("how") == "gauge") "gauge" else "est"
    // 옛 앱 fuelSetHas — 사람이 적은 것이 있나 (_at 만 있는 빈 껍데기는 아니다)
    fun setHas(fs: JsonObject?): Boolean = fs != null && fs.any { (k, v) -> k != "_at" && v !is JsonNull }
    // 옛 앱 fuelSetPut — 고친 때(_at)를 함께 적고 배를 저장한다(뒤에서 올라간다)
    fun setPut(boat: JsonObject, o: Map<String, JsonElement>) {
        val fs = set(boat).toMutableMap(); fs.putAll(o); fs["_at"] = JsonPrimitive(System.currentTimeMillis())
        Store.saveBoat(JsonObject(boat + ("fuelSet" to JsonObject(fs))))
    }
    val GAUGE = listOf("E" to 0.0, "1/4" to 0.25, "1/2" to 0.5, "3/4" to 0.75, "F" to 1.0)
    fun gaugeShow(g: String?) = mapOf("E" to "E", "1/4" to "¼", "1/2" to "½", "3/4" to "¾", "F" to "F")[g ?: ""] ?: ""
    val IDLE = listOf("충전")
    // 지금 배의 탱크 용량 — 연료 화면이 채워 둔다 (잔량 확인 창이 눈금을 리터로 바꿀 때 쓴다)
    @Volatile var tankNow = 0.0
    const val RECENT = 3

    fun key(f: JsonObject?) = (f?.s("date") ?: "") + "\u0000" + (f?.s("time")?.let { if (it.isEmpty()) "" else hm(it) } ?: "") + "\u0000" + (f?.s("id") ?: "")

    // 옛 앱 fuelAt — 시각이 없으면 dflt
    fun at(dateStr: String?, hhmm: String?, dflt: String = "00:00"): Long? {
        val d = (dateStr ?: "").take(10)
        if (!Logic.isDay(d)) return null
        var tm = hm(hhmm ?: "")
        if (!Regex("^\\d{2}:\\d{2}$").matches(tm)) tm = dflt
        return Logic.ms(d, tm)
    }

    // 옛 앱 fuelUses — 엔진이 돈 것들 (언제부터 언제까지 몇 시간)
    fun uses(voy: List<JsonObject>, runs: List<JsonObject>, now: Long): List<Use> {
        val out = mutableListOf<Use>()
        voy.forEach { v ->
            val h = pf(v, "engineH") ?: 0.0
            if (!(h > 0)) return@forEach
            val ch = (v.s("timeOut") ?: "").trim(); val dc = (v.s("timeIn") ?: "").trim()
            val s = at(v.s("date"), ch.ifEmpty { dc }, "23:59")
            if (s == null) { out += Use(now, now, h, false); return@forEach }
            var e = s
            if (ch.isNotEmpty() && dc.isNotEmpty()) {
                val dIn = (v.s("dateIn") ?: "").trim()
                val multi = Logic.isDay(dIn)
                e = (if (multi) at(dIn, dc) else at(v.s("date"), dc)) ?: s
                if (e < s) e = if (multi) s else e + 86_400_000L
            }
            out += Use(s, e, h, false)
        }
        runs.forEach { r ->
            val s = at(r.s("date"), r.s("time"), "23:59") ?: return@forEach
            val idle = (r.s("purpose") ?: "") in IDLE
            if (Logic.runOn(r)) {
                val h = maxOf(0.0, (now - s) / 3_600_000.0)
                if (h > 0) out += Use(s, now, h, idle)
                return@forEach
            }
            val h = pf(r, "hours") ?: 0.0
            if (!(h > 0)) return@forEach
            var e = if ((r.s("endTime") ?: "").trim().isNotEmpty()) at(r.s("endDate")?.ifEmpty { null } ?: r.s("date"), r.s("endTime")) else null
            if (e != null && e < s && r.s("endDate").isNullOrEmpty()) e += 86_400_000L
            if (e == null || e < s) e = s + (h * 3_600_000).toLong()
            out += Use(s, e, h, idle)
        }
        return out
    }

    // 옛 앱 fuelHoursIn — (a, b] 사이에 돈 엔진 시간
    fun hoursIn(uses: List<Use>, a: Long, b: Long): Hrs {
        var all = 0.0; var idle = 0.0
        uses.forEach { u ->
            val x = if (u.e > u.s) {
                val ov = minOf(u.e, b) - maxOf(u.s, a)
                if (ov > 0) u.h * ov / (u.e - u.s) else 0.0
            } else if (u.s > a && u.s <= b) u.h else 0.0
            all += x; if (u.idle) idle += x
        }
        return Hrs(all, idle)
    }

    data class Mark(val left: Double, val hours: Double, val date: String, val at: Long?)
    // 옛 앱 fuelMarkRaw — 옛(4.98~5.23) 「지금 잔량」 하나
    fun markRaw(boat: JsonObject?): Mark? {
        val m = set(boat)["mark"] as? JsonObject ?: return null
        val l = pf(m, "left") ?: return null; val h = pf(m, "hours") ?: return null
        if (l < 0) return null
        return Mark(l, h, m.s("date") ?: "", pf(m, "at")?.toLong())
    }

    // 옛 앱 fuelLegacyAt — 옛 「지금 잔량」 이 적힌 때를 그날 안에서 되살린다
    fun legacyAt(mk: Mark, uses: List<Use>, fuel: List<JsonObject>): Long? {
        val d = mk.date.take(10)
        val d0 = at(d, "00:00") ?: return null
        val d1 = d0 + 86_400_000L - 60_000L
        val hc = { x: Long -> hoursIn(uses, Long.MIN_VALUE, x).all }
        val goal = mk.hours
        var atMs: Long
        if (hc(d0) >= goal - 1e-6) atMs = d0
        else if (hc(d1) < goal - 1e-6) atMs = d1
        else {
            var lo = d0; var hi = d1
            var i = 0
            while (i < 40 && hi - lo > 30_000) { val mid = (lo + hi) / 2; if (hc(mid) >= goal - 1e-6) hi = mid else lo = mid; i++ }
            atMs = hi
        }
        fuel.forEach { f ->
            if (f.s("kind") == "level" || !((pf(f, "liters") ?: 0.0) > 0)) return@forEach
            if ((f.s("date") ?: "").take(10) != d) return@forEach
            val x = at(f.s("date"), f.s("time"), "00:00")
            if (x != null && x - 60_000 < atMs) atMs = x - 60_000
        }
        return Math.round(atMs / 60_000.0) * 60_000L
    }

    // 옛 앱 fuelEvents — 진짜 양을 아는 때와 부분 주유를 때 순서로
    fun events(boat: JsonObject?, fuel: List<JsonObject>, uses: List<Use>): List<Ev> {
        val tank = tank(boat)
        val ev = mutableListOf<Ev>()
        fuel.forEach { f ->
            val date = f.s("date")?.ifEmpty { null } ?: return@forEach
            val ms = at(date, f.s("time"), "00:00") ?: return@forEach
            if (f.s("kind") == "level") {
                val l = pf(f, "level") ?: return@forEach
                if (l < 0) return@forEach
                ev += Ev(ms, key(f), "level", if (tank > 0) minOf(tank, l) else l, rec = f, date = date.take(10),
                    time = hm(f.s("time") ?: ""), gauge = f.s("gauge") ?: "")
                return@forEach
            }
            val l = pf(f, "liters") ?: 0.0
            if (!(l > 0)) return@forEach
            ev += if (f.b("full")) Ev(ms, key(f), "full", if (tank > 0) tank else null, l, f, date.take(10), hm(f.s("time") ?: ""))
                  else Ev(ms, key(f), "part", liters = l, rec = f)
        }
        markRaw(boat)?.let { mk ->
            val atMs = mk.at ?: legacyAt(mk, uses, fuel)
            if (atMs != null) ev += Ev(atMs, "", "level", if (tank > 0) minOf(tank, mk.left) else mk.left, date = mk.date, legacy = true)
        }
        return ev.sortedWith(compareBy<Ev> { it.ms }.thenBy { it.k })
    }

    // 옛 앱 fuelSplit — 충전(공회전)과 항해를 따로 (최소제곱)
    fun split(segs: List<Seg>): Split? {
        val s = segs.filter { it.lph != null }
        if (s.size < 3) return null
        var suu = 0.0; var sui = 0.0; var sii = 0.0; var syu = 0.0; var syi = 0.0; var hu = 0.0; var hi = 0.0
        s.forEach { x ->
            val u = x.h - x.hIdle; val i = x.hIdle; val y = x.used ?: 0.0
            suu += u * u; sui += u * i; sii += i * i; syu += y * u; syi += y * i; hu += u; hi += i
        }
        if (hu < 3 || hi < 3) return null
        val det = suu * sii - sui * sui
        if (!(det > 0.05 * suu * sii)) return null
        val a = (syu * sii - syi * sui) / det; val b = (syi * suu - syu * sui) / det
        if (!(a > 0) || !(b > 0) || !(b < a)) return null
        return Split(a, b)
    }

    // 옛 앱 fuelModel — 연료 셈은 여기 한 곳에서 한다
    fun model(boat: JsonObject?, voy: List<JsonObject>, runs: List<JsonObject>, fuel: List<JsonObject>, now: Long = System.currentTimeMillis()): Model {
        val tank = tank(boat)
        val uses = uses(voy, runs, now)
        val H = { a: Long, b: Long -> hoursIn(uses, a, b) }
        val mine = lphSet(boat)
        val segs = mutableListOf<Seg>(); val good = mutableListOf<Seg>()
        var cur: Ev? = null; var added = 0.0
        val evs = events(boat, fuel, uses)
        evs.forEach { ev ->
            if (ev.kind == "part") { if (cur != null) added += ev.liters; return@forEach }
            val c = cur
            if (c != null) {
                val before = if (ev.kind == "full") (if (tank > 0) maxOf(0.0, tank - ev.liters) else null) else ev.level
                var used: Double? = null
                if (c.kind == "full" && ev.kind == "full" && !(tank > 0)) used = added + ev.liters
                else if (c.level != null && before != null) used = c.level + added - before
                val hh = H(c.ms, ev.ms)
                val seg = Seg(c, ev, used, hh.all, hh.idle, added, before)
                val ap = good.takeLast(RECENT)
                val apRate = mine ?: if (ap.isNotEmpty()) ap.sumOf { it.used ?: 0.0 } / ap.sumOf { it.h } else null
                if (apRate != null && c.level != null && before != null) {
                    seg.pred = maxOf(0.0, c.level + added - apRate * hh.all)
                    seg.diff = before - seg.pred!!
                }
                if (used != null && used > 0 && hh.all > 0.1) { seg.lph = used / hh.all; good += seg }
                segs += seg
            }
            cur = ev; added = 0.0
        }
        val recent = good.takeLast(RECENT)
        val rate = if (recent.isNotEmpty()) recent.sumOf { it.used ?: 0.0 } / recent.sumOf { it.h } else null
        val sp = split(good.takeLast(6))
        val most = if (recent.isNotEmpty()) recent.maxOf { it.lph ?: 0.0 } else null
        val safe = mine ?: if (rate == null) null else maxOf(sp?.voy ?: rate, most ?: 0.0)
        val use = mine ?: rate
        var left: Left? = null
        val r = cur
        if (tank > 0 && r != null && r.level != null) {
            val since = H(r.ms, now)
            val after = added
            var used = 0.0; var rateUsed: Double? = null
            if (mine != null) { used = since.all * mine; rateUsed = mine }
            else if (sp != null) { used = (since.all - since.idle) * sp.voy + since.idle * sp.idle; rateUsed = rate }
            else if (rate != null) { used = since.all * rate; rateUsed = rate }
            if (rateUsed != null || r.kind == "level") {
                left = Left(maxOf(0.0, minOf(tank, r.level + after - used)), used, since.all, after, r.date, r.time,
                    r.kind, rateUsed, r.kind == "level", r.gauge)
            }
        }
        return Model(segs, good, recent, rate, sp, safe, use, left, r, tank, uses, now, evs)
    }

    // 옛 앱 fuelMark — 지금 잔량 셈이 사람이 확인한 양에서 시작하면 그 확인
    data class MarkNow(val left: Double, val date: String, val time: String, val gauge: String, val legacy: Boolean, val rec: JsonObject?)
    fun mark(m: Model): MarkNow? {
        val r = m.last ?: return null
        if (r.kind != "level") return null
        return MarkNow(r.level ?: 0.0, r.date, r.time, r.gauge, r.legacy, r.rec)
    }
    // 옛 앱 fuelHoursLeft — 최근 구간 가운데 가장 많이 쓴 값으로
    fun hoursLeft(m: Model): Double? { val l = m.left ?: return null; val s = m.safe ?: return null; return if (s > 0) l.left / s else null }

    data class Since(val h: Double, val date: String, val added: Double)
    // 옛 앱 fuelSinceFull — 마지막 만탱크 뒤로 몇 시간, 그 뒤 더 넣은 기름
    fun sinceFull(m: Model): Since? {
        val f = m.events.lastOrNull { it.kind == "full" } ?: return null
        val h = m.H(f.ms, m.now).all
        if (!(h >= 0)) return null
        val more = m.events.filter { it.kind == "part" && it.ms > f.ms }.sumOf { it.liters }
        return Since(h, f.date, more)
    }

    // 옛 앱 ehFrom · ehSince — 「만탱크 후 / 주유 후 / 직접 입력」 (기기에, 배마다)
    fun ehFromKey(boatId: String?) = "bt_ehfrom@" + (boatId ?: "")
    fun ehFrom(boatId: String?): Pair<String, String> {
        runCatching {
            val o = Json.parse(Store.prefGet(ehFromKey(boatId)) ?: "null") as? JsonObject
            if (o != null && (o.s("k") == "fuel" || (o.s("k") == "date" && Logic.isDay(o.s("d"))))) return (o.s("k") ?: "full") to (o.s("d") ?: "")
        }
        return "full" to ""
    }
    fun ehFromName(o: Pair<String, String>): String = when (o.first) {
        "fuel" -> kr.baetnil.app.t("주유 후 가동")
        "date" -> kr.baetnil.app.I18n.tsub("{d} 이후 가동", mapOf("d" to o.second))
        else -> kr.baetnil.app.t("만탱크 후 가동")
    }
    fun ehSince(m: Model, o: Pair<String, String>): Since? {
        if (o.first == "full") return sinceFull(m)
        var ms: Long? = null; var date = ""
        if (o.first == "fuel") {
            m.events.forEach { ev -> if (ev.kind == "full" || ev.kind == "part") { ms = ev.ms; date = ev.rec?.s("date") ?: ev.date } }
        } else Logic.ms(o.second, "00:00")?.let { ms = it; date = o.second }
        val from = ms ?: return null
        val h = m.H(from, m.now).all
        return if (h >= 0) Since(h, date, 0.0) else null
    }
    // 옛 앱 ehTot · ehFirstDay · ehTotal — 「전체 / 직접 입력」
    fun ehTotKey(boatId: String?) = "bt_ehtot@" + (boatId ?: "")
    fun ehTot(boatId: String?): String? = runCatching {
        val o = Json.parse(Store.prefGet(ehTotKey(boatId)) ?: "null") as? JsonObject
        if (o != null && o.s("k") == "date" && Logic.isDay(o.s("d"))) o.s("d") else null
    }.getOrNull()
    fun ehFirstDay(vr: Logic.VR): String {
        var f = ""
        val see = { d0: String? -> val d = (d0 ?: "").take(10); if (Logic.isDay(d) && (f.isEmpty() || d < f)) f = d }
        vr.voy.forEach { v -> if ((pf(v, "engineH") ?: 0.0) > 0) see(v.s("date")) }
        vr.runs.forEach { r -> if ((pf(r, "hours") ?: 0.0) > 0 || Logic.runOn(r)) see(r.s("date")) }
        return f
    }
    data class Tot(val h: Double, val name: String, val sub: String)
    fun ehTotal(vr: Logic.VR, d: String?): Tot {
        if (d != null) {
            val h = Logic.engHoursSince(vr, d, null) ?: 0.0
            return Tot(if (h > 0) h else 0.0, kr.baetnil.app.I18n.tsub("{d} 이후 가동", mapOf("d" to d)), "")
        }
        val f = ehFirstDay(vr)
        return Tot(Logic.engineHours(vr).total, kr.baetnil.app.t("총 가동시간"), if (f.isNotEmpty()) kr.baetnil.app.I18n.tsub("{d}부터", mapOf("d" to f)) else "")
    }

    // 옛 앱 fuelLevelAdd — 잔량 확인을 하나 쌓는다 (주유 기록 옆에)
    fun levelAdd(n: Double, gauge: String) {
        Store.put("fuel", buildJsonObject {
            put("id", Store.newId()); put("kind", "level"); put("date", kr.baetnil.app.ui.today()); put("time", kr.baetnil.app.ui.nowHM())
            put("level", n); put("gauge", gauge); put("liters", ""); put("full", false); put("cost", ""); put("note", "")
        })
    }
}
