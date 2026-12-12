package kr.baetnil.app.data

import kotlinx.serialization.json.*
import java.time.Instant
import java.time.ZoneId

// ★ 항해 한 건을 지도에 올릴 때 쓰는 셈 — 옛 앱 trkRaw · trkPoints · trkGap · trkLine · trkGapList · trkGapText 를 그대로.
//   · 항적이 있으면 출발·도착 표시는 항적의 첫 점·끝 점에 둔다 (5.37, OsmAnd 방식). 없으면 사람이 찍은 위치(posOut · posIn).
//   · 선은 받은 점을 **그대로** 긋는다 — 그릴 때 거르지 않는다 (5.37).
//   · 앞 점과 6분 이상 벌어졌고 그 간격이 바로 앞 간격의 10배 이상이면 거기서 선을 끊는다 (OsmAnd SavingTrackHelper).
//   ★ 점에 적힌 시각(t)은 세계시(UTC)라 사람에게 보일 때는 폰 시각으로 바꾼다.
object TrkView {
    const val SEG_MS = 360_000L   // TRK_OSM_SEG_MS
    const val SEG_X = 10          // TRK_OSM_SEG_X

    data class Raw(val la: Double, val lo: Double, val t: String)
    data class Pt(val lat: Double, val lon: Double, val label: String, val time: String, val key: String)
    data class LinePt(val lat: Double, val lon: Double, val brk: Boolean)
    data class Gap(val from: String, val to: String, val sec: Long)

    private fun ms(iso: String?): Long? = iso?.let { runCatching { Instant.parse(it).toEpochMilli() }.getOrNull() }

    fun raw(it: JsonObject): List<Raw> = it.arr("trk").mapNotNull { e ->
        val o = e as? JsonObject ?: return@mapNotNull null
        val la = o.n("la"); val lo = o.n("lo")
        if (la == null || lo == null || !la.isFinite() || !lo.isFinite()) null else Raw(la, lo, o.s("t") ?: "")
    }

    private fun pos(e: JsonElement?): Pair<Double, Double>? {
        val o = e as? JsonObject ?: return null
        val la = (o["lat"] as? JsonPrimitive)?.doubleOrNull; val lo = (o["lon"] as? JsonPrimitive)?.doubleOrNull
        return if (la != null && lo != null) la to lo else null
    }

    // tr = 사전 (출발·도착·기록 종류)
    fun points(it: JsonObject, tr: (String) -> String): List<Pt> {
        val out = ArrayList<Pt>()
        fun push(p: Pair<Double, Double>?, label: String, time: String?, key: String) { if (p != null) out.add(Pt(p.first, p.second, label, time ?: "", key)) }
        val line = raw(it)
        push(if (line.size > 1) line[0].la to line[0].lo else pos(it["posOut"]), tr("출발"), it.s("timeOut"), "wxOut")
        it.arr("logs").mapNotNull { it as? JsonObject }.sortedBy { it.s("time") ?: "" }.forEach { g ->
            val k = g.s("kind")
            push(pos(g["pos"]), if (!k.isNullOrEmpty()) tr(k) else tr("기록@@점"), g.s("time"), "log:" + (g.s("id") ?: ""))
        }
        // 기록 중인 항해는 끝 점이 아직 도착이 아니다 — 새 앱은 아직 자동 기록을 안 하므로 늘 끝난 항적이다
        push(if (line.size > 1) line.last().la to line.last().lo else pos(it["posIn"]), tr("도착"), it.s("timeIn"), "wxIn")
        return out
    }

    fun gap(a: Raw?, b: Raw?, pre: Raw?): Boolean {
        if (a == null || b == null) return false
        val ta = ms(a.t) ?: return false; val tb = ms(b.t) ?: return false
        val dt = tb - ta
        if (dt < SEG_MS) return false
        if (pre == null) return false
        val tp = ms(pre.t) ?: return false
        return dt >= SEG_X * (ta - tp)
    }

    fun line(it: JsonObject): List<LinePt>? {
        val out = ArrayList<LinePt>()
        var prev: Raw? = null; var prev2: Raw? = null
        raw(it).forEach { p -> out.add(LinePt(p.la, p.lo, if (prev != null) gap(prev, p, prev2) else false)); prev2 = prev; prev = p }
        return if (out.size > 1) out else null
    }

    fun gaps(it: JsonObject): List<Gap> {
        // 옛 앱은 거르지 않은 원래 배열(a[i-2])을 본다
        val a = it.arr("trk").map { e -> (e as? JsonObject)?.let { o -> Raw(o.n("la") ?: Double.NaN, o.n("lo") ?: Double.NaN, o.s("t") ?: "") } }
        val out = ArrayList<Gap>()
        if (a.size < 2) return out
        for (i in 1 until a.size) {
            if (!gap(a[i - 1], a[i], if (i >= 2) a[i - 2] else null)) continue
            val t1 = ms(a[i - 1]!!.t); val t2 = ms(a[i]!!.t)
            out.add(Gap(a[i - 1]!!.t, a[i]!!.t, if (t1 != null && t2 != null) Math.round((t2 - t1) / 1000.0) else 0))
        }
        return out
    }

    fun hm(iso: String): String {
        val m = ms(iso) ?: return ""
        val d = Instant.ofEpochMilli(m).atZone(ZoneId.systemDefault())
        return "%02d:%02d".format(d.hour, d.minute)
    }

    // 「14:10 ~ 14:30 · 20분」 — tsub('{m}분')
    fun gapText(g: Gap, tr: (String) -> String): String {
        val m = maxOf(1L, Math.round(g.sec / 60.0))
        return hm(g.from) + " ~ " + hm(g.to) + " · " + kr.baetnil.app.I18n.tsub("{m}분", mapOf("m" to m))
    }

    fun has(it: JsonObject, tr: (String) -> String) = points(it, tr).isNotEmpty() || it.arr("trk").size > 1
}
