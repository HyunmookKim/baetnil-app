package kr.baetnil.app.data

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.time.*

// ★ 날씨·물때 자료 — 옛 앱 wxFetch · loadTide 와 같은 곳에서 같은 칸을 받는다.
//   · 날씨: Open-Meteo 예보(바람 kn·돌풍·풍향·기온·체감·강수·날씨 코드·시정, 해 뜨고 짐) + 해상(파고·파주기·파향·조위), 5일, 그 자리 시간대
//   · 물때: baetnil.com/app/tide.json (관측소 만조·간조, 시각은 +09:00 — 옛 앱 5.64 규칙, 지점에 tz 가 있으면 그것)
//   · 받은 것은 폰에 둔다. 켜면 둔 것으로 바로 그리고, 뒤에서 새로 받는다(옛 앱 5.20 「담아 둔 물때를 먼저」).
object Wx {
    private lateinit var dir: File
    val wx = MutableStateFlow<JsonObject?>(null)      // {w: 예보, m: 해상, lat, lon, at}
    val tide = MutableStateFlow<JsonObject?>(null)
    val err = MutableStateFlow(false)

    fun init(c: Context) {
        dir = c.filesDir
        runCatching { wx.value = Json.parse(File(dir, "wx.json").readText()).jsonObject }
        runCatching { tide.value = Json.parse(File(dir, "tide.json").readText()).jsonObject }
    }

    private fun get(u: String): JsonElement? = runCatching {
        val c = URL(u).openConnection() as HttpURLConnection
        c.connectTimeout = 15000; c.readTimeout = 30000
        c.inputStream.bufferedReader().use { Json.parse(it.readText()) }
    }.getOrNull()

    suspend fun load(lat: Double, lon: Double) = withContext(Dispatchers.IO) {
        val ll = "latitude=" + "%.4f".format(java.util.Locale.US, lat) + "&longitude=" + "%.4f".format(java.util.Locale.US, lon)
        val base = "https://api.open-meteo.com/v1/forecast?$ll" +
            "&hourly=temperature_2m,apparent_temperature,precipitation,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,visibility" +
            "&daily=sunrise,sunset&timezone=auto&forecast_days=5&wind_speed_unit=kn"
        val mar = "https://marine-api.open-meteo.com/v1/marine?$ll&hourly=wave_height,wave_period,wave_direction,sea_level_height_msl&timezone=auto&forecast_days=5"
        val a = get(base); val b = get(mar)
        if (a == null && b == null) { err.value = true; return@withContext }
        err.value = false
        val o = buildJsonObject { put("w", a ?: JsonNull); put("m", b ?: JsonNull); put("lat", lat); put("lon", lon); put("at", System.currentTimeMillis()) }
        wx.value = o
        runCatching { File(dir, "wx.json").writeText(Json.str(o)) }
    }

    // 옛 wxAtPoint — 한 자리 예보를 따로 받는다(날씨 화면의 지점은 건드리지 않는다). 항해일지 출발 · 도착 날씨가 쓴다.
    //   받는 칸은 옛 wxFetch 와 같다(날씨 화면과 같은 주소). 보고 있는 날씨 지점과 같은 자리면 받아 둔 것을 쓴다. 한 번 받은 자리는 기억한다(옛 WX_PT)
    private val pt = java.util.concurrent.ConcurrentHashMap<String, JsonObject>()
    suspend fun atPoint(lat: Double, lon: Double): JsonObject? = withContext(Dispatchers.IO) {
        val k = "%.2f,%.2f".format(java.util.Locale.US, lat, lon)
        pt[k]?.let { return@withContext it }
        wx.value?.let { o -> if ("%.2f,%.2f".format(java.util.Locale.US, o.n("lat") ?: 999.0, o.n("lon") ?: 999.0) == k && o["w"] is JsonObject) return@withContext o }
        val ll = "latitude=" + "%.4f".format(java.util.Locale.US, lat) + "&longitude=" + "%.4f".format(java.util.Locale.US, lon)
        val a = get("https://api.open-meteo.com/v1/forecast?$ll" +
            "&hourly=temperature_2m,apparent_temperature,precipitation,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,visibility" +
            "&daily=sunrise,sunset&timezone=auto&forecast_days=5&wind_speed_unit=kn")
        val b = get("https://marine-api.open-meteo.com/v1/marine?$ll&hourly=wave_height,wave_period,wave_direction,sea_level_height_msl&timezone=auto&forecast_days=5")
        if (a == null && b == null) return@withContext null
        val o = buildJsonObject { put("w", a ?: JsonNull); put("m", b ?: JsonNull) }
        if (pt.size >= 20) pt.keys.firstOrNull()?.let { pt.remove(it) }
        pt[k] = o
        o
    }
    // 옛 wxHourIndex — 지정 시각에 가장 가까운 예보 시간 (90분 넘게 벌어지면 쓰지 않는다)
    fun hourIndex(part: JsonObject?, ts: Long): Int {
        val h = part?.get("hourly") as? JsonObject ?: return -1
        val times = (h["time"] as? JsonArray)?.map { it.jsonPrimitive.content } ?: return -1
        val off = (part["utc_offset_seconds"] as? JsonPrimitive)?.intOrNull ?: 0
        var best = -1; var bd = Long.MAX_VALUE
        times.forEachIndexed { i, s ->
            val tv = runCatching { LocalDateTime.parse(s).toEpochSecond(ZoneOffset.ofTotalSeconds(off)) * 1000 }.getOrNull() ?: return@forEachIndexed
            val d = Math.abs(tv - ts); if (d < bd) { bd = d; best = i }
        }
        return if (bd <= 90 * 60_000L) best else -1
    }
    fun hourVal(part: JsonObject?, k: String, i: Int): Double? =
        (((part?.get("hourly") as? JsonObject)?.get(k) as? JsonArray)?.getOrNull(i) as? JsonPrimitive)?.doubleOrNull?.takeIf { it.isFinite() }

    suspend fun loadTide() = withContext(Dispatchers.IO) {
        val f = File(dir, "tide.json")
        if (f.exists() && System.currentTimeMillis() - f.lastModified() < 6 * 3600_000L && tide.value != null) return@withContext
        (get("https://baetnil.com/app/tide.json") as? JsonObject)?.let { j -> tide.value = j; runCatching { f.writeText(Json.str(j)) } }
    }

    // ── 지금 시각의 예보 한 줄 (옛 앱 wxAt) — 시각은 그 자리 시간대(utc_offset_seconds)
    data class Now(val wind: Double?, val gust: Double?, val dir: Double?, val wave: Double?, val period: Double?, val vis: Double?, val temp: Double?, val rain: Double?, val code: Int?)
    fun hours(): List<Pair<Long, Now>> {
        val o = wx.value ?: return emptyList()
        val w = o["w"] as? JsonObject; val m = o["m"] as? JsonObject
        val wh = w?.get("hourly") as? JsonObject; val mh = m?.get("hourly") as? JsonObject
        val times = ((wh ?: mh)?.get("time") as? JsonArray)?.map { it.jsonPrimitive.content } ?: return emptyList()
        val off = ((w ?: m)?.get("utc_offset_seconds") as? JsonPrimitive)?.intOrNull ?: 0
        fun col(h: JsonObject?, k: String) = (h?.get(k) as? JsonArray)?.map { (it as? JsonPrimitive)?.doubleOrNull }
        val ws = col(wh, "wind_speed_10m"); val gs = col(wh, "wind_gusts_10m"); val ds = col(wh, "wind_direction_10m")
        val vs = col(wh, "visibility"); val ts = col(wh, "temperature_2m"); val ps = col(wh, "precipitation"); val cs = col(wh, "weather_code")
        val wv = col(mh, "wave_height"); val wp = col(mh, "wave_period")
        val mt = (mh?.get("time") as? JsonArray)?.map { it.jsonPrimitive.content }
        return times.mapIndexed { i, s ->
            val epoch = LocalDateTime.parse(s).toEpochSecond(ZoneOffset.ofTotalSeconds(off)) * 1000
            val mi = if (mt == null || mt === times) i else mt.indexOf(s)
            epoch to Now(ws?.getOrNull(i), gs?.getOrNull(i), ds?.getOrNull(i), wv?.getOrNull(mi), wp?.getOrNull(mi),
                vs?.getOrNull(i)?.let { it / 1000.0 }, ts?.getOrNull(i), ps?.getOrNull(i), cs?.getOrNull(i)?.toInt())
        }
    }
    fun now(): Now? { val t = System.currentTimeMillis(); return hours().lastOrNull { it.first <= t }?.second ?: hours().firstOrNull()?.second }

    // ── 물때 (옛 앱 nearestTideSpotAt · tidePtsOf) — 가장 가까운 지점, 시각은 +09:00(지점 tz 가 있으면 그것)
    data class TP(val t: Long, val v: Double, val hi: Boolean)
    fun nearestSpot(lat: Double, lon: Double): Pair<JsonObject, Double>? =
        ((tide.value?.get("spots") as? JsonArray) ?: return null).mapNotNull { it as? JsonObject }
            .map { it to hav(lat, lon, it.n("lat") ?: 0.0, it.n("lon") ?: 0.0) }.minByOrNull { it.second }
    fun tidePts(sp: JsonObject): List<TP> {
        val tz = sp.s("tz")?.takeIf { Regex("^[+-]\\d{2}:\\d{2}$").matches(it) } ?: "+09:00"
        val off = ZoneOffset.of(tz)
        return sp.arr("days").flatMap { d0 ->
            val d = d0 as JsonObject; val day = d.s("d") ?: return@flatMap emptyList()
            fun mk(r: JsonElement, hi: Boolean): TP? = (r as? JsonObject)?.let { x ->
                val p = (x.s("t") ?: return null).split(":")
                TP(LocalDateTime.parse(day + "T" + p[0].padStart(2, '0') + ":" + p.getOrElse(1) { "0" }.padStart(2, '0')).toEpochSecond(off) * 1000, (x.n("v") ?: 0.0) / 100, hi)
            }
            d.arr("h").mapNotNull { mk(it, true) } + d.arr("l").mapNotNull { mk(it, false) }
        }.sortedBy { it.t }
    }
    fun hav(a: Double, b: Double, c: Double, d: Double): Double {
        val r = 6371.0; val dLa = Math.toRadians(c - a); val dLo = Math.toRadians(d - b)
        val x = Math.sin(dLa / 2).let { it * it } + Math.cos(Math.toRadians(a)) * Math.cos(Math.toRadians(c)) * Math.sin(dLo / 2).let { it * it }
        return 2 * r * Math.asin(Math.sqrt(x))
    }

    // ── 출항 가능 여부 (옛 앱 wxWarnings) — 배에 정해 둔 한계만 본다. 자료가 없으면 아무 말도 안 한다.
    data class Warn(val key: String, val text: String, val high: Boolean)
    fun warnings(spec: JsonObject?, n: Now): List<Warn> {
        val out = ArrayList<Warn>()
        fun chk(key: String, v: Double?, over: Boolean, text: String, high: Boolean) {
            val lim = spec?.n(key) ?: spec?.s(key)?.toDoubleOrNull() ?: return
            if (lim <= 0 || v == null) return
            if (if (over) v > lim else v < lim) out.add(Warn(key, text, high))
        }
        chk("maxWind", n.wind, true, "풍속이 설정한 한계를 넘었습니다", true)
        chk("maxGust", n.gust, true, "돌풍이 설정한 한계를 넘었습니다", true)
        chk("maxWave", n.wave, true, "파고가 설정한 한계를 넘었습니다", true)
        chk("maxPeriod", n.period, false, "파주기가 짧아 배가 심하게 흔들립니다", false)
        chk("minVis", n.vis, false, "시정이 설정한 기준보다 나쁩니다", false)
        return out
    }

    // 옛 앱 suggestWxLimits — 새 배에 한계값을 채워 둔다(applyWxLimits)
    fun suggest(type: String, loa: Double?): Map<String, Double> {
        val t = if (type == "fishery") "fishing" else type
        val L = if (loa != null && loa > 0) loa else if (t == "sail") 11.0 else if (t == "fishing") 9.0 else 8.0
        val wind = maxOf(12.0, minOf(35.0, 15 + (L - 6) * 1.35)); val wave = maxOf(0.5, minOf(3.5, 0.6 + (L - 6) * 0.16))
        fun r1(v: Double) = Math.round(v).toDouble()
        fun r01(v: Double) = Math.round(v * 10) / 10.0
        val out = linkedMapOf("maxWind" to r1(wind), "maxGust" to r1(wind * 1.3), "maxWave" to r01(wave), "maxPeriod" to 5.0, "minVis" to 2.0,
            "maxCurrent" to r01(maxOf(1.5, minOf(4.0, L * 0.22))))
        if (t == "sail") { out["reef1"] = r1(wind * 0.55); out["reef2"] = r1(wind * 0.75); out["reef3"] = r1(wind * 0.95); out["jibDown"] = r1(wind * 0.8) }
        if (t == "power" || t == "fishing") out["maxWave"] = r01(wave * 0.85)
        return out
    }
}
