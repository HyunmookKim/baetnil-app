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

    private fun iso(ms: Long): String = DateTimeFormatter.ISO_INSTANT.format(Instant.ofEpochMilli(ms)).let {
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
}
