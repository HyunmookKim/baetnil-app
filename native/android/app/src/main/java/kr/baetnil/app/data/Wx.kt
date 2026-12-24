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
    val loading = MutableStateFlow(false)               // 옛 WX_BG — 뒤에서 새 예보를 받는 중
    // 옛 wxPtKey — 받아 둔 날씨가 이 자리 것인가 (소수 둘째 자리까지 같으면 같은 자리)
    fun isFor(o: JsonObject?, lat: Double, lon: Double): Boolean {
        val wl = o?.n("lat") ?: return false; val wo = o.n("lon") ?: return false
        return Math.round(wl * 100) == Math.round(lat * 100) && Math.round(wo * 100) == Math.round(lon * 100)
    }
    // 옛 wxAgeText — 받은 지 몇 시간인지 (한 시간이 안 됐으면 null)
    fun ageH(o: JsonObject?): Long? {
        val at = o?.n("at") ?: return null
        val h = (System.currentTimeMillis() - at.toLong()) / 3600_000L
        return if (h < 1) null else h
    }

    fun init(c: Context) {
        dir = c.filesDir
        runCatching { wx.value = Json.parse(File(dir, "wx.json").readText()).jsonObject }
        runCatching { tide.value = Json.parse(File(dir, "tide.json").readText()).jsonObject }
    }

    // 옛 wxGetJson — 예보 서버가 한참 대답이 없다가 몇 분 뒤 오는 일이 있다. 실패하면 **한 번 더** 묻는다.
    //   400번대(429 너무 많이 물음 제외)는 다시 물어도 같으니 안 묻는다.
    private fun get(u: String): JsonElement? {
        for (i in 0 until 2) {
            try {
                val c = URL(u).openConnection() as HttpURLConnection
                c.connectTimeout = 15000; c.readTimeout = 30000
                val code = c.responseCode
                if (code in 200..299) return c.inputStream.bufferedReader().use { Json.parse(it.readText()) }
                if (code in 400..499 && code != 429) return null
            } catch (_: Exception) {}
        }
        return null
    }
    // 옛 wxCacheUsable — 담아 둔 예보는 그 예보가 다룬 시각이 남아 있는 동안 쓴다 (껍데기는 안 쓴다)
    private fun usable(o: JsonObject?): Boolean = runCatching {
        val w = o?.get("w") as? JsonObject ?: return false
        val times = ((w["hourly"] as? JsonObject)?.get("time") as? JsonArray)?.map { it.jsonPrimitive.content } ?: return false
        if (times.isEmpty()) return false
        val off = (w["utc_offset_seconds"] as? JsonPrimitive)?.intOrNull ?: 0
        val t0 = LocalDateTime.parse(times[0]).toEpochSecond(ZoneOffset.ofTotalSeconds(off)) * 1000
        System.currentTimeMillis() < t0 + (times.size - 1) * 3600_000L
    }.getOrDefault(false)

    // 옛 ensureWx — 들고 있는 것이 이 자리 것이고 한 시간 안이면 다시 안 부른다(WX_FRESH_MS).
    //   ★ 5.58 — 예보를 못 받아 물결만 들고 있으면 15초에 한 번까지 다시 묻는다. 「다시 시도」 는 언제나 묻는다(force).
    private var tryAt = 0L
    suspend fun load(lat: Double, lon: Double, force: Boolean = false) {
        val o = wx.value; val now = System.currentTimeMillis()
        if (!force && isFor(o, lat, lon)) {
            val real = o?.get("w") is JsonObject
            if (real && now - (o?.n("at") ?: 0.0).toLong() < 3600_000L) return
            if (!real && now - tryAt < 15_000L) return
        }
        tryAt = now
        load1(lat, lon)
    }
    private suspend fun load1(lat: Double, lon: Double) = withContext(Dispatchers.IO) {
        val ll = "latitude=" + "%.4f".format(java.util.Locale.US, lat) + "&longitude=" + "%.4f".format(java.util.Locale.US, lon)
        val base = "https://api.open-meteo.com/v1/forecast?$ll" +
            "&hourly=temperature_2m,apparent_temperature,precipitation,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,visibility" +
            "&daily=sunrise,sunset&timezone=auto&forecast_days=5&wind_speed_unit=kn"
        val mar = "https://marine-api.open-meteo.com/v1/marine?$ll&hourly=wave_height,wave_period,wave_direction,sea_level_height_msl&timezone=auto&forecast_days=5"
        loading.value = true
        try { load0(lat, lon, base, mar) } finally { loading.value = false }
    }
    private fun load0(lat: Double, lon: Double, base: String, mar: String) {
        val a = get(base); var b = get(mar)
        // 옛 wxStubFromMarine — 예보는 못 받았어도 물결을 받았으면 물결·물때는 보여 준다 (시간 축이 없으면 못 받은 것이다)
        val bTimes = (((b as? JsonObject)?.get("hourly") as? JsonObject)?.get("time") as? JsonArray)?.size ?: 0
        if (a == null && bTimes == 0) { err.value = true; return }
        // ★ 5.58 — 예보를 못 받았다. 보여 주던(담아 둔) 진짜 예보가 이 자리 것이고 아직 쓸 수 있으면 그대로 둔다(껍데기로 바꾸지 않는다)
        if (a == null && isFor(wx.value, lat, lon) && usable(wx.value)) { err.value = false; return }
        err.value = false
        // ★ 옛 wxFetch — 그 자리에 물결 칸이 비어 오면 둘레에서 가장 가까운 바다 칸을 쓴다 (옛 wxMarineNear)
        if (!hasWave(b)) runCatching { marineNear(lat, lon) }.getOrNull()?.let { b = it }
        // ★ 5.10 — 22km 안에 바다 칸이 없었다 = 뭍·강 안쪽. 화면에서 까닭을 밝힐 때 쓴다
        if (!hasWave(b)) {
            val m0 = (b as? JsonObject) ?: buildJsonObject { put("hourly", buildJsonObject { }) }
            b = JsonObject(m0 + ("_noSea" to JsonPrimitive(true)))
        }
        val o = buildJsonObject { put("w", a ?: JsonNull); put("m", b ?: JsonNull); put("lat", lat); put("lon", lon); put("at", System.currentTimeMillis()) }
        wx.value = o
        if (a != null) runCatching { File(dir, "wx.json").writeText(Json.str(o)) }      // ★ 5.58 — 껍데기는 안 담는다
    }

    // ★ 옛 WX_RING_R · wxRingPts · wxHasWave · wxMarineNear — 도(°) 대략 4·9·14·22km 둘레, 30° 마다
    private val RING_R = listOf(0.04, 0.08, 0.13, 0.20)
    private fun r4(v: Double) = Math.round(v * 1e4) / 1e4
    private fun ringPts(lat: Double, lon: Double): List<Pair<Double, Double>> {
        val out = ArrayList<Pair<Double, Double>>()
        val kx = maxOf(0.2, Math.cos(lat * Math.PI / 180))
        RING_R.forEach { r ->
            var a = 0
            while (a < 360) { val rad = a * Math.PI / 180; out.add(r4(lat + r * Math.cos(rad)) to r4(lon + r * Math.sin(rad) / kx)); a += 30 }
        }
        return out
    }
    fun hasWave(m: JsonElement?): Boolean {
        val h = (m as? JsonObject)?.get("hourly") as? JsonObject ?: return false
        fun any(k: String) = (h[k] as? JsonArray)?.any { it !is JsonNull } == true
        return any("wave_height") || any("wave_period")
    }
    // ★ 5.10 — 첫 번째가 아니라 가장 가까운 값을 쓴다. 거리는 Open-Meteo 가 실제로 쓴 칸으로 잰다
    private fun marineNear(lat: Double, lon: Double): JsonObject? {
        val pts = ringPts(lat, lon)
        val u = "https://marine-api.open-meteo.com/v1/marine?latitude=" + pts.joinToString(",") { Oth.jsNum(it.first) } +
            "&longitude=" + pts.joinToString(",") { Oth.jsNum(it.second) } +
            "&hourly=wave_height,wave_period,wave_direction,sea_level_height_msl&timezone=auto&forecast_days=5"
        val j = get(u)
        val arr: List<JsonElement> = (j as? JsonArray)?.toList() ?: listOfNotNull(j)
        var best: JsonObject? = null; var bd = 1e9
        arr.forEachIndexed { i, e ->
            val o = e as? JsonObject ?: return@forEachIndexed
            if (!hasWave(o)) return@forEachIndexed
            val la = o.n("latitude") ?: pts.getOrNull(i)?.first ?: return@forEachIndexed
            val lo = o.n("longitude") ?: pts.getOrNull(i)?.second ?: return@forEachIndexed
            val d = hav(lat, lon, la, lo)
            if (d < bd) { bd = d; best = JsonObject(o + ("_near" to buildJsonObject { put("lat", la); put("lon", lo); put("km", Math.round(d)) })) }
        }
        return best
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

    // ★★★ 옛 5.69 wxNeedKR — 한국 물때(tide.json 압축 421KB)는 **한국 바다일 때만** 받는다.
    //   보는 지점이 한국 상자 안이거나, 배가 한국 해역에 있을 때. 지점도 배 자리도 모르면 예전처럼 받는다.
    fun needKr(lat: Double?, lon: Double?, boat: JsonObject?): Boolean = runCatching {
        if (lat != null && lon != null && Berth.countryAt(lat, lon) == "kr") return@runCatching true
        if (News.boatRegion(boat).isNotEmpty()) return@runCatching true
        val known = boat?.n("lat") != null && boat.n("lon") != null
        lat == null && !known
    }.getOrDefault(true)
    suspend fun loadTide() = withContext(Dispatchers.IO) {
        val f = File(dir, "tide.json")
        if (f.exists() && System.currentTimeMillis() - f.lastModified() < 6 * 3600_000L && tide.value != null) return@withContext
        // 옛 5.69 dataFetch — 늦으면 깃허브 원본에서도
        (runCatching { DataFetch.text("https://baetnil.com/app/tide.json").second?.let { Json.parse(it) } }.getOrNull() as? JsonObject)?.let { j -> tide.value = j; runCatching { f.writeText(Json.str(j)) } }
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
    // ★ 옛 omTidePts(5.0 · 5.10) — 관측소도 손입력도 조화상수도 없는 바다의 참고용 물때 (Open-Meteo 해수면의 만조 · 간조)
    //   · 한 시간 간격이라 꼭짓점을 포물선으로 그 사이에서 잡는다
    //   · 보정(cal)이 있으면 시각을 옮기고 조차를 맞추고 그 점의 기준면으로, 없으면 이 며칠 중 가장 낮은 물을 0 으로
    //   · 5cm 도 안 움직이면 물때라고 말하지 않는다 (OM_TIDE_MIN_RANGE)
    const val OM_TIDE_MIN_RANGE = 0.05
    fun omTidePts(lat: Double, lon: Double, cal: HcJs.Cal?): List<TP>? = runCatching {
        val o = wx.value ?: return null
        // 지금 받아 둔 날씨가 이 자리 것일 때만
        val wl = o.n("lat"); val wo = o.n("lon")
        if (wl != null && wo != null && (Math.abs(wl - lat) > 0.05 || Math.abs(wo - lon) > 0.05)) return null
        val m = o["m"] as? JsonObject ?: return null
        val h = m["hourly"] as? JsonObject ?: return null
        val v = (h["sea_level_height_msl"] as? JsonArray)?.map { (it as? JsonPrimitive)?.doubleOrNull } ?: return null
        val tt = (h["time"] as? JsonArray)?.map { it.jsonPrimitive.content } ?: return null
        if (v.size < 12 || tt.size < v.size) return null
        val off = (m["utc_offset_seconds"] as? JsonPrimitive)?.intOrNull ?: 0
        val ex = ArrayList<Triple<Double, Double, Boolean>>()
        for (i in 1 until v.size - 1) {
            val a = v[i - 1] ?: continue; val b = v[i] ?: continue; val c = v[i + 1] ?: continue
            val hi = b > a && b >= c; val lo = b < a && b <= c
            if (!hi && !lo) continue
            val den = a - 2 * b + c
            val d = if (den == 0.0) 0.0 else 0.5 * (a - c) / den
            val vv = b - 0.25 * (a - c) * d
            val t0 = LocalDateTime.parse(tt[i]).toEpochSecond(ZoneOffset.ofTotalSeconds(off)) * 1000.0
            ex.add(Triple(t0 + d * 3600e3, vv, hi))
        }
        if (ex.size < 3) return null
        if (cal != null) {
            val vs = v.filterNotNull(); val mean = vs.sum() / maxOf(1, vs.size)
            val out = ex.map { (t0, vv, hi) -> TP((t0 + cal.lagMs).toLong(), cal.k * (vv - mean) + cal.hcMean, hi) }
            if (out.maxOf { it.v } - out.minOf { it.v } < OM_TIDE_MIN_RANGE) return null
            return out
        }
        val low = ex.minOf { it.second }; val high = ex.maxOf { it.second }
        if (high - low < OM_TIDE_MIN_RANGE) return null
        ex.map { (t0, vv, hi) -> TP(t0.toLong(), vv - low, hi) }
    }.getOrNull()
    // ★ 옛 tideAllSpots — 물때 지점을 찾는 곳은 여기 하나다. 두 곳에서 모으면 한 곳은 반드시 나라 것을 빠뜨린다.
    //   한 통에 담아 두면 한국에서는 한국 지점이, 일본에서는 일본 지점이 저절로 이긴다.
    fun nearestSpot(lat: Double, lon: Double): Pair<JsonObject, Double>? {
        val all = ((tide.value?.get("spots") as? JsonArray) ?: JsonArray(emptyList())) +
            tidePack.value.values.flatMap { (it["spots"] as? JsonArray) ?: JsonArray(emptyList()) }
        return all.mapNotNull { it as? JsonObject }
            .map { it to hav(lat, lon, it.n("lat") ?: 0.0, it.n("lon") ?: 0.0) }.minByOrNull { it.second }
    }
    // ══ 옛 tidePackLoadLocal · tidePackGet · tidePackSync — 나라 물때(일본 気象庁 tide-jp.json, 325KB).
    //   물때는 「거기 갔을 때」 보는 것이라, 물때만 「지금 그 나라에 있거나 그 말을 쓸 때」 받는다.
    private val TIDE_FILE = mapOf("jp" to "tide-jp.json")
    val tidePack = MutableStateFlow<Map<String, JsonObject>>(emptyMap())
    private val tidePackTried = HashSet<String>()
    private fun tidePackLoadLocal() {
        for (k in TIDE_FILE.keys) {
            if (tidePack.value[k] != null) continue
            runCatching {
                val f = File(dir, "bt_tidepack_$k.json"); if (!f.exists()) return@runCatching
                (Json.parse(f.readText()) as? JsonObject)?.takeIf { it["spots"] is JsonArray }?.let { tidePack.value = tidePack.value + (k to it) }
            }
        }
    }
    suspend fun tidePackSync(lat: Double?, lon: Double?) = withContext(Dispatchers.IO) {
        tidePackLoadLocal()
        val lang = kr.baetnil.app.I18n.lang()
        for (pk in Berth.PACKS) {
            val file = TIDE_FILE[pk.k] ?: continue
            val inIt = pk.lang == lang || (lat != null && lon != null && pk.boxes.any { b -> lat >= b[0] && lat <= b[2] && lon >= b[1] && lon <= b[3] })
            if (!inIt || !tidePackTried.add(pk.k)) continue
            val j = runCatching { DataFetch.text(News.DATA_BASE + file).second?.let { Json.parse(it) as? JsonObject } }.getOrNull() ?: continue
            val spots = j["spots"] as? JsonArray
            if (spots.isNullOrEmpty()) continue
            val o = buildJsonObject { put("spots", spots); put("source", j.s("source") ?: "") }
            tidePack.value = tidePack.value + (pk.k to o)
            runCatching { File(dir, "bt_tidepack_${pk.k}.json").writeText(Json.str(o)) }
        }
    }
    // 옛 tideSpotFrom — 그 지점이 어느 자료에서 왔나 (화면에 출처를 적어야 한다 — 政府標準利用規約)
    fun tideSpotFrom(sp: JsonObject?): String {
        if (sp == null) return ""
        val id = sp.s("id")
        tidePack.value.values.firstOrNull { p -> (p["spots"] as? JsonArray)?.any { (it as? JsonObject)?.s("id") == id } == true }?.let { return it.s("source") ?: "" }
        return tide.value?.s("source") ?: ""
    }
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
    data class Warn(val key: String, val text: String, val high: Boolean, val value: Double = 0.0, val limit: Double = 0.0)
    // 옛 boatSpec — 넣어 둔 기준 (없거나 0 이하면 0 — 판단하지 않는다)
    fun lim(spec: JsonObject?, key: String): Double = (spec?.n(key) ?: spec?.s(key)?.toDoubleOrNull())?.takeIf { it.isFinite() && it > 0 } ?: 0.0
    fun warnings(spec: JsonObject?, n: Now, cur: Double? = null): List<Warn> {
        val out = ArrayList<Warn>()
        fun chk(key: String, v: Double?, over: Boolean, text: String, high: Boolean) {
            val lim = lim(spec, key)
            if (lim <= 0 || v == null || !v.isFinite()) return
            if (if (over) v > lim else v < lim) out.add(Warn(key, text, high, v, lim))
        }
        chk("maxWind", n.wind, true, "풍속이 설정한 한계를 넘었습니다", true)
        chk("maxGust", n.gust, true, "돌풍이 설정한 한계를 넘었습니다", true)
        chk("maxWave", n.wave, true, "파고가 설정한 한계를 넘었습니다", true)
        chk("maxPeriod", n.period, false, "파주기가 짧아 배가 심하게 흔들립니다", false)
        chk("minVis", n.vis, false, "시정이 설정한 기준보다 나쁩니다", false)
        chk("maxCurrent", cur, true, "조류가 설정한 한계를 넘었습니다", false)     // 옛 krCurrentKt — 10km 안 조류예보 (Cur)
        return out
    }

    // ★★★ 옛 wxMissing — 기준은 넣어 두셨는데 값이 안 들어온 칸. 값이 없을 때 조용히 넘어가면
    //   카드에 「정해 둔 기준 안에 있습니다」 가 그대로 뜬다. 자료가 없으면 없다고 말한다.
    data class Miss(val key: String, val label: String, val why: String)
    val LIMIT_LABEL = linkedMapOf("maxWind" to "출항 한계 풍속", "maxGust" to "한계 돌풍", "maxWave" to "출항 한계 파고",
        "maxPeriod" to "주의 파주기", "minVis" to "최소 시정", "maxCurrent" to "한계 조류")
    fun missing(spec: JsonObject?, n: Now, cur: Double? = null, curNear: Boolean = false): List<Miss> {
        val v = mapOf("maxWind" to n.wind, "maxGust" to n.gust, "maxWave" to n.wave, "maxPeriod" to n.period, "minVis" to n.vis, "maxCurrent" to cur)
        return LIMIT_LABEL.mapNotNull { (k, lb) ->
            val x = v[k]
            if (lim(spec, k) <= 0 || (x != null && x.isFinite())) null else Miss(k, lb, missWhy(k, curNear))
        }
    }
    // ★★★ 옛 wxMissWhy (5.10) — 왜 없는지 하나씩 밝힌다. 자료를 지어내지는 않는다
    fun missWhy(key: String, curNear: Boolean = false): String {
        val m = wx.value?.get("m") as? JsonObject
        if (key == "maxCurrent") return if (!curNear) "10km 안에 조류예보 지점이 없어 조류를 알 수 없습니다" else "이 시각의 조류 예보가 아직 없습니다"
        if (key == "maxWave" || key == "maxPeriod") {
            if ((m?.get("_noSea") as? JsonPrimitive)?.booleanOrNull == true) return "바다에서 떨어진 위치(육지·강 안쪽)라 파도 예보가 없습니다"
            return "이 시각의 파도 예보가 없습니다"
        }
        if (key == "minVis") return "이 시각의 시정 예보가 없습니다"
        return "이 시각의 예보가 없습니다"
    }
    // 파도 값을 둘레의 바다 칸에서 가져왔으면 그 거리 (옛 wxData.m._near.km)
    fun nearKm(): Long? = (((wx.value?.get("m") as? JsonObject)?.get("_near") as? JsonObject)?.n("km"))?.let { Math.round(it) }?.takeIf { it > 0 }
    // 옛 reefStage — 세일 배만. 1단 리프 풍속이 없으면 말하지 않는다
    fun reef(type: String?, spec: JsonObject?, wind: Double?): Int? {
        if (type != "sail") return null
        val r1 = lim(spec, "reef1"); val r2 = lim(spec, "reef2"); val r3 = lim(spec, "reef3")
        if (r1 <= 0 || wind == null || !wind.isFinite()) return null
        if (r3 > 0 && wind >= r3) return 3
        if (r2 > 0 && wind >= r2) return 2
        if (wind >= r1) return 1
        return 0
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
