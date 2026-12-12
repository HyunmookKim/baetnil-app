package kr.baetnil.app.data

import kotlinx.serialization.json.*
import java.time.Instant
import java.time.format.DateTimeFormatter

// ★ 항적을 짧은 글자로 적기 — 옛 앱(index.html trkEnc · trkDec, 5.40)과 한 글자도 같게.
//   구글 「Encoded Polyline Algorithm Format」 꼴: 1e5 반올림 → 앞 점과의 차 → 부호 → 5비트씩 → +63.
//   시각(ms)·정확도(ac)·속도(sp ×10)도 같은 방식. 서버에는 trkz = "z1,<개수>,<위경도>,<시각>,<정확도>,<속도>".
//   ★ 옛 앱과 서로 읽고 써야 한다 — 같은 서버 문서를 두 앱이 같이 본다.
object Track {
    data class Pt(val la: Double, val lo: Double, val t: String, val ac: Int? = null, val sp: Double? = null)

    private fun enc(v: Long): String {
        var s2 = if (v < 0) (-v * 2 - 1) else v * 2
        val o = StringBuilder()
        while (s2 >= 32) { o.append(((32 + (s2 % 32)) + 63).toInt().toChar()); s2 /= 32 }
        o.append((s2 + 63).toInt().toChar())
        return o.toString()
    }

    private fun dec(str: String): List<Long>? {
        val out = ArrayList<Long>(); var i = 0
        while (i < str.length) {
            var r = 0L; var m = 1L; var b: Long
            do {
                if (i >= str.length) return null
                b = (str[i++].code - 63).toLong(); if (b < 0) return null
                r += (b % 32) * m; m *= 32
            } while (b >= 32)
            out.add(if (r % 2 == 1L) -(r + 1) / 2 else r / 2)
        }
        return out
    }

    fun iso(ms: Long): String = DateTimeFormatter.ISO_INSTANT.format(Instant.ofEpochMilli(ms)).let {
        // 자바스크립트 toISOString 과 같게: 밀리초 세 자리를 늘 적는다
        val i = Instant.ofEpochMilli(ms)
        String.format("%sT%s.%03dZ", it.substring(0, 10), it.substring(11, 19), i.toEpochMilli().mod(1000L))
    }

    fun decode(z: String?): List<Pt>? = runCatching {
        val f = (z ?: "").split(",")
        if (f.size != 6 || f[0] != "z1") return null
        val n = f[1].toInt()
        val a = dec(f[2]) ?: return null; val t = dec(f[3]) ?: return null
        val ac = dec(f[4]) ?: return null; val sp = dec(f[5]) ?: return null
        if (a.size != n * 2 || t.size != n || ac.size != n || sp.size != n) return null
        var la = 0L; var lo = 0L; var tm = 0L
        (0 until n).map { i ->
            la += a[i * 2]; lo += a[i * 2 + 1]; tm += t[i]
            Pt(la / 1e5, lo / 1e5, iso(tm),
               if (ac[i] > 0) (ac[i] - 1).toInt() else null,
               if (sp[i] > 0) (sp[i] - 1) / 10.0 else null)
        }
    }.getOrNull()

    fun encode(pts: List<Pt>): String? = runCatching {
        if (pts.isEmpty()) return null
        var la0 = 0L; var lo0 = 0L; var t0 = 0L
        val a = StringBuilder(); val t = StringBuilder(); val ac = StringBuilder(); val sp = StringBuilder()
        for (p in pts) {
            val la = Math.round(p.la * 1e5); val lo = Math.round(p.lo * 1e5); val tm = Instant.parse(p.t).toEpochMilli()
            if (la / 1e5 != p.la || lo / 1e5 != p.lo || iso(tm) != p.t) return null
            val a1 = p.ac?.let { if (it < 0) return null; it + 1L } ?: 0L
            val s1 = p.sp?.let { val v = Math.round(it * 10); if (v / 10.0 != it || v < 0) return null; v + 1 } ?: 0L
            a.append(enc(la - la0)).append(enc(lo - lo0)); t.append(enc(tm - t0))
            ac.append(enc(a1)); sp.append(enc(s1))
            la0 = la; lo0 = lo; t0 = tm
        }
        val z = "z1,${pts.size},$a,$t,$ac,$sp"
        if (decode(z) == pts) z else null
    }.getOrNull()

    fun toJson(pts: List<Pt>): JsonArray = JsonArray(pts.map { p ->
        buildJsonObject {
            put("la", p.la); put("lo", p.lo); put("t", p.t)
            p.ac?.let { put("ac", it) }; p.sp?.let { put("sp", it) }
        }
    })

    // 저장된 점(JSON) → Pt. 위경도가 숫자가 아니면 뺀다.
    fun fromJson(a: List<JsonElement>): List<Pt> = a.mapNotNull { e ->
        val o = e as? JsonObject ?: return@mapNotNull null
        val la = (o["la"] as? JsonPrimitive)?.doubleOrNull ?: return@mapNotNull null
        val lo = (o["lo"] as? JsonPrimitive)?.doubleOrNull ?: return@mapNotNull null
        if (!la.isFinite() || !lo.isFinite()) return@mapNotNull null
        Pt(la, lo, (o["t"] as? JsonPrimitive)?.contentOrNull ?: "",
           (o["ac"] as? JsonPrimitive)?.doubleOrNull?.toInt(), (o["sp"] as? JsonPrimitive)?.doubleOrNull)
    }

    // ★ 직선으로 간 구간은 가운데 점을 버려도 선 모양이 같다 — 옛 앱 trkSimplify 그대로 (미터로 바꿔서 잰다)
    fun simplify(pts: List<Pt>, tolM: Double): List<Pt> {
        val a = pts.filter { it.la.isFinite() && it.lo.isFinite() }
        if (a.size < 3) return a.toList()
        val k = Math.cos(a[0].la * Math.PI / 180)
        fun X(p: Pt) = p.lo * k * 111320
        fun Y(p: Pt) = p.la * 110540
        fun far(p: Pt, u: Pt, v: Pt): Double {
            val x = X(p); val y = Y(p); val x1 = X(u); val y1 = Y(u); val x2 = X(v); val y2 = Y(v)
            val dx = x2 - x1; val dy = y2 - y1; val L = dx * dx + dy * dy
            if (L == 0.0) return Math.hypot(x - x1, y - y1)
            var r = ((x - x1) * dx + (y - y1) * dy) / L
            r = if (r < 0) 0.0 else if (r > 1) 1.0 else r
            return Math.hypot(x - (x1 + r * dx), y - (y1 + r * dy))
        }
        val keep = BooleanArray(a.size); keep[0] = true; keep[a.size - 1] = true
        val st = ArrayList<IntArray>(); st.add(intArrayOf(0, a.size - 1))
        while (st.isNotEmpty()) {
            val (i, j) = st.removeAt(st.size - 1).let { it[0] to it[1] }
            var hit = -1; var hd = tolM
            for (m in i + 1 until j) { val d = far(a[m], a[i], a[j]); if (d > hd) { hd = d; hit = m } }
            if (hit > 0) { keep[hit] = true; st.add(intArrayOf(i, hit)); st.add(intArrayOf(hit, j)) }
        }
        return a.filterIndexed { i, _ -> keep[i] }
    }

    // ★ 파이어스토어 문서 크기 (공식 「Storage size calculations」 그대로 — 옛 앱 fsSize · fsDocSize)
    const val FS_DOC_MAX = 1048576
    private fun fsStr(x: String) = x.toByteArray(Charsets.UTF_8).size + 1
    private fun fsSize(v: JsonElement?): Int = when (v) {
        null, JsonNull -> 1
        is JsonPrimitive -> if (v.isString) fsStr(v.content) else if (v.booleanOrNull != null) 1 else 8
        is JsonArray -> v.sumOf { fsSize(it) }
        is JsonObject -> v.entries.sumOf { (k, x) -> fsStr(k) + fsSize(x) }
    }
    private fun fsDocSize(path: List<String>, body: JsonObject) = 16 + path.sumOf { fsStr(it) } + fsSize(body) + 32

    /**
     * ★★★ 5.40 — 클라우드로 올릴 항해 한 건 (기기 기록은 그대로 둔다) — 옛 앱 voyCloudBody 그대로.
     *   ① 그대로 1MiB 안이면 그대로  ② 넘으면 항적을 짧은 글자(trkz)로  ③ 그래도 넘으면 클라우드 사본만 직선 간소화
     *   (1m 부터 두 배씩, 들어갈 만큼만) · 줄였다는 표시 trkCut = 원래 점 수.
     */
    fun cloudBody(v: JsonObject, path: List<String>, stamp: String): JsonObject = runCatching {
        val trk = v["trk"] as? JsonArray ?: return v
        if (trk.size < 2) return v
        fun fits(b: JsonObject) = fsDocSize(path, JsonObject(mapOf("_u" to JsonPrimitive(stamp)) + b)) <= FS_DOC_MAX
        val base = JsonObject(v - "trkCut" - "trkz")
        if (fits(base)) return base
        val pts = fromJson(trk)
        fun pack(p: List<Pt>): MutableMap<String, JsonElement> {
            val b = (base - "trk").toMutableMap()
            val zz = encode(p)
            if (zz != null) b["trkz"] = JsonPrimitive(zz) else b["trk"] = toJson(p)
            return b
        }
        encode(pts)?.let { z -> val b = JsonObject(base - "trk" + ("trkz" to JsonPrimitive(z))); if (fits(b)) return b }
        var tol = 1.0
        while (tol <= 65536) {
            val b = pack(simplify(pts, tol)); b["trkCut"] = JsonPrimitive(trk.size)
            if (fits(JsonObject(b))) return JsonObject(b)
            tol *= 2
        }
        base
    }.getOrDefault(v)
}
