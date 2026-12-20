package kr.baetnil.app.data

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

// ★★★ 옛 5.10 — 조류 (해양수산부 국립해양조사원 조류예보 · 시계열) 그대로.
//   공공데이터포털 「해양수산부 국립해양조사원_조류예보(시계열)」 지점을 깃허브 작업(current.yml)이 매일 받아 current.json 으로 둔다.
//   한 시간 간격 · 유속 cm/s · 유향 16방위. 공공누리 제1유형 — 출처를 화면에 적는다.
//   ★ 거리는 10km 까지만 쓴다. 조류는 물길 모양에 따라 몇 km 만 달라져도 세기·방향이 크게 바뀐다(좁은 수로 안과 밖).
//     멀리 떨어진 관측소 값을 우리 자리 값처럼 보여 주지 않는다.
object Cur {
    const val NEAR_KM = 10.0
    val data = MutableStateFlow<JsonObject?>(null)
    private var dir: File? = null
    private var loaded = false

    fun init(c: Context) {
        dir = c.filesDir
        runCatching { data.value = Json.parse(File(c.filesDir, "current.json").readText()).jsonObject }
    }

    // 옛 loadCur — 한국 바다(옛 wxNeedKR)일 때만 받는다. 못 받으면 담아 둔 것을 쓴다
    suspend fun load(lat: Double, lon: Double) = withContext(Dispatchers.IO) {
        if (loaded || Berth.countryAt(lat, lon) != "kr") return@withContext
        loaded = true
        runCatching {
            val c = URL(News.DATA_BASE + "current.json").openConnection() as HttpURLConnection
            c.connectTimeout = 15000; c.readTimeout = 30000
            val txt = c.inputStream.bufferedReader().use { it.readText() }
            val j = Json.parse(txt) as? JsonObject
            if (j != null && j["spots"] is JsonArray) {
                data.value = j
                dir?.let { File(it, "current.json").writeText(txt) }
            }
        }
    }

    // 옛 curNearAt — 가장 가까운 조류예보 지점 (10km 안)
    data class Near(val s: JsonObject, val dist: Double)
    fun nearAt(lat: Double?, lon: Double?): Near? {
        val spots = (data.value?.get("spots") as? JsonArray) ?: return null
        if (lat == null || lon == null) return null
        var best: JsonObject? = null; var bd = 1e9
        spots.forEach { e ->
            val s = e as? JsonObject ?: return@forEach
            val la = s.n("la") ?: return@forEach; val lo = s.n("lo") ?: return@forEach
            if (!la.isFinite() || !lo.isFinite()) return@forEach
            val d = Wx.hav(lat, lon, la, lo)
            if (d < bd) { bd = d; best = s }
        }
        val b = best ?: return null
        return if (bd <= NEAR_KM) Near(b, bd) else null
    }

    // 16방위 → 흘러가는 쪽 각도(°)
    private val DIR16 = listOf("북","북북동","북동","동북동","동","동남동","남동","남남동","남","남남서","남서","서남서","서","서북서","북서","북북서")
    fun dirDeg(txt: String?): Double? { val i = DIR16.indexOf((txt ?: "").trim()); return if (i < 0) null else i * 22.5 }

    // 옛 curAt — 그 시각의 조류 { kt, dir(°), txt }. 자료의 시각은 한국 시간(KST)이다 — 폰 시간대와 상관없이
    data class At(val kt: Double, val dir: Double?, val txt: String)
    fun at(ts: Long, near: Near?): At? {
        if (near == null || ts <= 0) return null
        val k = java.time.LocalDateTime.ofEpochSecond(ts / 1000, 0, java.time.ZoneOffset.ofHours(9))
        val day = "%04d-%02d-%02d".format(k.year, k.monthValue, k.dayOfMonth)
        val h = k.hour
        val row = ((near.s["v"] as? JsonObject)?.get(day) as? JsonArray) ?: return null
        val v = (row.getOrNull(h) as? JsonPrimitive)?.let { it.doubleOrNull ?: it.contentOrNull?.toDoubleOrNull() } ?: return null
        if (!v.isFinite()) return null
        val dtx = (((near.s["dir"] as? JsonObject)?.get(day) as? JsonArray)?.getOrNull(h) as? JsonPrimitive)?.contentOrNull
        return At(v * 0.0194384, dirDeg(dtx), dtx ?: "")
    }
}
