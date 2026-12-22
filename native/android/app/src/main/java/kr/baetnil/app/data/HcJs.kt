package kr.baetnil.app.data

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.webkit.WebView
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.*
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

/*
 * ★ 조화상수 물때 (옛 앱 5.2 · 5.10 — hcTidePts · hcVal · loadHcModel)
 *   관 물때표(한국 · 일본)가 없는 바다에서, 가까운 조위관측소(150km 안)의 분조별 진폭 · 위상으로 만조 · 간조를 셈한다.
 *   높이는 그 관측소의 기본수준면 위 높이다. 관측소가 없는 바다는 위성 조석 모형(EOT20) 해안 점으로 채운다.
 *   ★ 셈은 손으로 다시 쓰지 않는다 — ci/hc-extract.js 가 옛 index.html 의 계산기를 글자 그대로 떼어 낸 i18n/hc.js 를
 *     화면에 붙이지 않은 WebView 에서 돌린다. 틀려도 티가 안 나는 셈이라 검증된 옛 코드를 그대로 쓴다.
 *   ★ 자료 출처를 화면에서 지우면 안 된다 (CC BY 4.0) — SRC 글.
 */
object HcJs {
    const val SRC = "Tide harmonic constituents from the Neaps tide database (https://github.com/openwatersio/tide-database) — NOAA · TICON-4 (CC BY 4.0) · EOT20"
    data class Hc(val pts: List<Wx.TP>, val name: String, val dist: Double, val hat: Double?, val model: Boolean, val safe: Boolean, val pad: Double)
    private val main = Handler(Looper.getMainLooper())
    private var wv: WebView? = null
    private var ready: CompletableDeferred<Boolean>? = null
    private val lock = Mutex()
    private var modelTried = false
    private val got = HashMap<String, Hc?>()
    // ★ 옛 omCalib — Open-Meteo 참고용 물때를 가까운 조화상수 점에 맞춘 보정 (시각 · 조차 · 기준면)
    data class Cal(val lagMs: Double, val lagMin: Int, val k: Double, val hcMean: Double, val ref: String, val refKm: Double, val model: Boolean)
    private val cals = HashMap<String, Cal?>()
    fun calOf(lat: Double, lon: Double): Cal? = cals[key(lat, lon)]
    val ver = MutableStateFlow(0)         // 셈이 끝나면 화면이 다시 그린다

    private fun key(lat: Double, lon: Double) = "%.3f,%.3f,%d".format(java.util.Locale.ROOT, lat, lon, System.currentTimeMillis() / 86_400_000L)
    /** 이미 셈해 둔 것 (없으면 null — want 로 부탁한다) */
    fun cached(lat: Double, lon: Double): Hc? = got[key(lat, lon)]
    fun tried(lat: Double, lon: Double) = got.containsKey(key(lat, lon))

    @SuppressLint("SetJavaScriptEnabled")
    private suspend fun boot(c: Context): Boolean {
        ready?.let { return it.await() }
        val d = CompletableDeferred<Boolean>(); ready = d
        val js = withContext(Dispatchers.IO) { runCatching { c.assets.open("i18n/hc.js").bufferedReader().use { it.readText() } }.getOrNull() }
        if (js == null) { d.complete(false); return false }
        main.post {
            val w = runCatching { WebView(c.applicationContext) }.getOrNull()
            if (w == null) { d.complete(false); return@post }
            wv = w
            w.settings.javaScriptEnabled = true
            w.evaluateJavascript(js + "\n;'ok'") { r -> d.complete(r?.contains("ok") == true) }
        }
        return withTimeoutOrNull(30_000) { d.await() } ?: false
    }
    private suspend fun eval(s: String): String? {
        val w = wv ?: return null
        val d = CompletableDeferred<String?>()
        main.post { runCatching { w.evaluateJavascript(s) { r -> d.complete(r) } }.onFailure { d.complete(null) } }
        return withTimeoutOrNull(30_000) { d.await() }
    }
    // 옛 loadHcModel — 위성 조석 모형 점은 커서(수 MB) 앱에 안 넣고 받아서 기기에 둔다. 한 번 받으면 바다에서도 된다
    private suspend fun model(c: Context) {
        if (modelTried) return
        modelTried = true
        val f = File(c.filesDir, "hc-eot20.txt")
        val b64 = withContext(Dispatchers.IO) {
            runCatching {
                val k = URL("https://baetnil.com/app/hc-eot20.txt").openConnection() as HttpURLConnection
                k.connectTimeout = 15000; k.readTimeout = 60000
                if (k.responseCode == 200) k.inputStream.bufferedReader().use { it.readText().trim() }.takeIf { it.isNotEmpty() }?.also { f.writeText(it) } else null
            }.getOrNull() ?: runCatching { f.readText().trim() }.getOrNull()?.takeIf { it.isNotEmpty() }
        } ?: return
        eval("btHcModel(" + JsonPrimitive(b64).toString() + ")")
    }
    // 옛 omCalib — 가장 가까운 조화상수 점(500km 안)의 Open-Meteo 해수면을 받아, 옛 셈 그대로 맞춰 본다 (btCalFit)
    private suspend fun calib(lat: Double, lon: Double): Cal? {
        val near = (Json.parse(eval("btCalNear($lat,$lon)") ?: "null") as? JsonPrimitive)?.contentOrNull
            ?.let { Json.parse(it) as? JsonObject } ?: return null
        val nl = near.n("lat") ?: return null; val no = near.n("lon") ?: return null
        val u = "https://marine-api.open-meteo.com/v1/marine?latitude=" + "%.4f".format(java.util.Locale.US, nl) +
            "&longitude=" + "%.4f".format(java.util.Locale.US, no) + "&hourly=sea_level_height_msl&timezone=GMT&forecast_days=5"
        val h = withContext(Dispatchers.IO) {
            runCatching {
                val k = URL(u).openConnection() as HttpURLConnection
                k.connectTimeout = 15000; k.readTimeout = 30000
                if (k.responseCode == 200) (Json.parse(k.inputStream.bufferedReader().use { it.readText() }) as? JsonObject)?.get("hourly") as? JsonObject else null
            }.getOrNull()
        } ?: return null
        val ts = (h["time"] as? JsonArray)?.map { java.time.LocalDateTime.parse(it.jsonPrimitive.content).toEpochSecond(java.time.ZoneOffset.UTC) * 1000 } ?: return null
        val vs = h["sea_level_height_msl"] as? JsonArray ?: return null
        val r = eval("btCalFit($lat,$lon," + JsonPrimitive(Json.str(JsonArray(ts.map { JsonPrimitive(it) }))) + "," + JsonPrimitive(Json.str(vs)) + ")")
        val o = (Json.parse(r ?: "null") as? JsonPrimitive)?.contentOrNull?.let { Json.parse(it) as? JsonObject } ?: return null
        if (!o.b("ok")) return null
        return Cal(o.n("lagMs") ?: return null, (o.n("lagMin") ?: 0.0).toInt(), o.n("k") ?: return null, o.n("hcMean") ?: return null,
            o.s("ref") ?: "", o.n("refKm") ?: 0.0, o.b("model"))
    }
    /** 그 자리의 조화상수 물때를 셈해 둔다 (옛 hcTidePts). 끝나면 ver 가 바뀐다 */
    suspend fun want(c: Context, lat: Double, lon: Double) = lock.withLock {
        val k = key(lat, lon)
        if (got.containsKey(k)) return@withLock
        if (!boot(c)) { got[k] = null; return@withLock }
        model(c)
        val r = eval("btHc(" + lat + "," + lon + ")")
        got[k] = runCatching {
            // evaluateJavascript 는 돌려준 글자를 한 번 더 따옴표로 싼다
            val s = (Json.parse(r ?: "null") as? JsonPrimitive)?.contentOrNull ?: return@runCatching null
            val o = Json.parse(s) as? JsonObject ?: return@runCatching null
            val pts = o.arr("pts").mapNotNull { p -> (p as? JsonObject)?.let { x -> Wx.TP((x.n("t") ?: return@let null).toLong(), x.n("v") ?: return@let null, x.b("hi")) } }
            val sp = o["spot"] as? JsonObject
            Hc(pts, sp?.s("name") ?: "", sp?.n("dist") ?: 0.0, o.n("hat"), o.b("model"), o.b("safe"), o.n("pad") ?: 0.0)
        }.getOrNull()
        // 조화상수 물때가 없으면 참고용 물때로 내려간다 — 그 보정을 미리 재 둔다 (옛 renderWeather 의 omCalib)
        if (got[k] == null) cals[k] = runCatching { calib(lat, lon) }.getOrNull()
        ver.value = ver.value + 1
    }
}
