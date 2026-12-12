package kr.baetnil.app

import android.Manifest
import android.content.Context
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.serialization.json.*
import kr.baetnil.app.data.Json
import kr.baetnil.app.data.Store
import kr.baetnil.app.data.Track
import kr.baetnil.app.data.s
import kr.baetnil.app.ui.Say
import java.math.BigDecimal
import java.math.RoundingMode
import java.time.Instant

/**
 * ★★★ 항해 항적 기록 — 옛 앱 index.html 의 trk* (5.3 ~ 5.57) 를 한 줄씩 옮긴 것. 새 방법은 하나도 없다.
 *
 *   · 점은 기록 장치(BaetnilTrackService — 옛 자바 파일 그대로)가 화면과 상관없이 파일에 쌓는다.
 *   · 앱은 깨어 있을 때 가져와서(drain) 옛 앱과 같은 거르개(지어낸 자리 · 지난 기록 찌꺼기 · 위성 아닌 점 · 50m 보다 흐린 점)를 걸고,
 *     이미 담은 점과 합쳐 시각으로 세운 뒤 기록 간격(OsmAnd)을 건다 — trkBufDrain.
 *   · 기록 중인 것은 기기에 200점씩 묶어 담는다(bt_trk · bt_trkp0 …) — 앱이 죽어도 이어 붙인다(trkResume).
 *   · 쌓이는 동안 항해에 넣어 두고(기기에만), 멈출 때 한 번 올린다(trkStop).
 *   · 화면을 끈 동안 점이 안 들어왔으면 재서 알린다(trkBgHide · trkBgShow).
 *
 *   옛 trkNow 의 칸 이름을 그대로 쓴다: vid · boat · from · pts · bufGot · bufAdd · often · mock · old · net · sat · blur ·
 *   saved · nat · pad · padSaid · bufRun · bufBytes · relaunch · stills · stillMs · bgAt · bgN · bgBad · bgSec · wait · got · drop
 */
object Trk {
    private const val KEY = "bt_trk"
    private const val CHUNK = 200
    private fun pkey(i: Int) = KEY + "p" + i
    const val INT_KEY = "bt_trkint"
    val INT_OPTS = listOf(1, 2, 3, 5, 10, 15, 20, 30, 60, 90, 120, 180, 300)   // 초 — OsmAnd 「기록 간격」 값
    private const val OSM_MS = 5000L          // 기본 기록 간격 (OsmAnd 기본 5초)
    private const val OSM_ACC = 50.0          // OsmAnd: 정확도를 안 주거나 50m 보다 흐리면 안 남긴다
    private const val GPS_ACC = 30.0
    private const val FIRST_ACC = 20.0
    private const val FIRST_WAIT = 90000L
    private const val BEFORE_MS = 60000L      // 항해 시작보다 이만큼 넘게 앞선 점은 지난 기록의 찌꺼기 (5.34)
    const val QUIET_S = 300                   // 이만큼 안 들어오면 화면에 밝힌다
    private const val PAD_S = 180
    private const val BG_MIN_S = 180          // 3분 — 이보다 짧게 껐다 켠 것은 판정하지 않는다
    private const val BG_SAID = "bt_trkbgsaid"
    private const val GUIDE_KEY = "bt_trkguide"
    private const val BAT_ASKED = "bt_batasked"

    private lateinit var app: Context
    private lateinit var prefs: SharedPreferences
    private val main = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    /** 옛 trkNow — 점(pts) 말고 나머지 칸은 옛 이름 그대로 m 에 둔다 */
    class Now(val m: LinkedHashMap<String, JsonElement>, var pts: ArrayList<Track.Pt>) {
        val vid get() = (m["vid"] as? JsonPrimitive)?.contentOrNull ?: ""
        val boat get() = (m["boat"] as? JsonPrimitive)?.contentOrNull ?: ""
        val from get() = (m["from"] as? JsonPrimitive)?.contentOrNull ?: ""
        fun num(k: String): Double = (m[k] as? JsonPrimitive)?.let { if (it is JsonNull) null else it.doubleOrNull ?: it.booleanOrNull?.let { b -> if (b) 1.0 else 0.0 } }?.takeIf { it.isFinite() } ?: 0.0
        fun flag(k: String): Boolean = (m[k] as? JsonPrimitive)?.booleanOrNull == true
        fun has(k: String) = m.containsKey(k)
        fun set(k: String, v: Any?) { m[k] = when (v) { null -> JsonNull; is Boolean -> JsonPrimitive(v); is Number -> JsonPrimitive(v); else -> JsonPrimitive(v.toString()) } }
        fun cnt(k: String) = set(k, num(k).toLong() + 1)
    }
    @Volatile var now: Now? = null; private set
    /** 화면을 고치라는 신호 (옛 trkLive — 숫자와 선만 제자리에서 고친다) */
    val tick = MutableStateFlow(0L)
    private fun live() { tick.value = tick.value + 1 }

    fun init(c: Context) { app = c.applicationContext; prefs = app.getSharedPreferences("baetnil", Context.MODE_PRIVATE) }

    // ── 기록 간격 (설정 › 항적 › 기록 간격)
    fun intSec(): Int = prefs.getString(INT_KEY, null)?.toDoubleOrNull()?.toInt()?.takeIf { it in INT_OPTS } ?: (OSM_MS / 1000).toInt()
    fun intMs(): Long = intSec() * 1000L
    private fun numU(n: Int, u: String) = n.toString() + (if (I18n.lang() == "ru" || I18n.lang() == "en") " " else "") + u
    fun intLabel(sec: Int) = if (sec <= 90) numU(sec, t("초")) else numU(sec / 60, t("분"))
    fun intPick(sec: Int) {
        if (sec !in INT_OPTS) return
        prefs.edit().putString(INT_KEY, sec.toString()).apply()
        // 기록 중이면 바로 적용한다 — 안드로이드 기록 장치는 다시 켜면 새 간격으로 받는다(이미 남긴 점은 그대로)
        main.launch {
            runCatching { val n = now; if (n != null && n.flag("nat")) bufStart() }
            if (liveJob != null) { liveDrainOff(); liveDrainOn() }
        }
    }

    fun on() = now != null
    fun isOn(vid: String?) = now?.vid == vid && vid != null

    // ══ 기록 장치 문 (옛 trkBufStart · trkBufStop)
    private suspend fun bufStart(): TrkDev.Start? = runCatching {
        withContext(Dispatchers.IO) { TrkDev.start(app, t("뱃일 — 항해 기록 중"), t("항적을 기록하고 있습니다. 입항을 기록하면 중지됩니다."), intMs()) }
    }.getOrNull()
    private suspend fun bufStop() { runCatching { withContext(Dispatchers.IO) { TrkDev.stop(app) } } }

    // ══ 옛 trkSatPt — 위성 점인지는 공급원으로 가른다
    private fun satPt(q: JsonObject, ac: Double): Boolean {
        val pv = (q["pv"] as? JsonPrimitive)?.contentOrNull ?: ""
        if (pv == "gps") return true
        if (pv == "network" || pv == "fused" || pv == "passive") return false
        if (pv == "ios") return true
        val hasMove = (q["sp"] != null && q["sp"] !is JsonNull) || (q["br"] != null && q["br"] !is JsonNull)
        return hasMove || (ac.isFinite() && ac <= GPS_ACC)
    }
    private fun numOf(q: JsonObject, k: String): Double = (q[k] as? JsonPrimitive)?.let { if (it is JsonNull) null else it.doubleOrNull } ?: Double.NaN
    private fun parse(t: String): Long = runCatching { Instant.parse(t).toEpochMilli() }.getOrDefault(0L)
    private fun fixed5(v: Double) = BigDecimal(v).setScale(5, RoundingMode.HALF_UP).toDouble()
    private fun jsRound(v: Double) = Math.floor(v + 0.5)

    // ══ ★★★ 5.4 — 쌓인 점을 시간순으로 끼워 넣는다 (옛 trkBufDrain 그대로)
    private var draining = false
    suspend fun drain(): Int {
        val n0 = now ?: return 0
        if (draining) return 0
        draining = true
        var n = 0
        try {
            val r = withContext(Dispatchers.IO) { TrkDev.drain(app) }
            val cur = now ?: n0
            val arr = r.pts
            cur.set("bufGot", cur.num("bufGot").toLong() + arr.size)
            if (arr.isNotEmpty()) {
                // ① 앱이 쓰는 모양으로 바꾸면서 같은 거르개를 건다
                val cand = ArrayList<Track.Pt>()
                val f0 = parse(cur.from).takeIf { cur.from.isNotEmpty() }
                for (q in arr) {
                    val la = numOf(q, "la"); val lo = numOf(q, "lo"); val tq = numOf(q, "t")
                    if (!la.isFinite() || !lo.isFinite() || !tq.isFinite()) continue
                    if (numOf(q, "mk") == 1.0) { cur.cnt("mock"); continue }
                    // ★ 5.34 — 이 항해를 시작하기 전에 찍힌 점은 받지 않는다 (시계 차이 1분은 봐준다)
                    if (f0 != null && tq < f0 - BEFORE_MS) { cur.cnt("old"); continue }
                    val ac = numOf(q, "ac")
                    if (!satPt(q, ac)) { cur.cnt("net"); continue }
                    cur.cnt("sat")
                    if (!(ac.isFinite() && ac >= 0 && ac <= OSM_ACC)) { cur.cnt("blur"); continue }
                    val sp = numOf(q, "sp").takeIf { it.isFinite() && it >= 0 }
                    cand.add(Track.Pt(fixed5(la), fixed5(lo), Track.iso(tq.toLong()), jsRound(ac).toInt(), sp?.let { jsRound(it * 10) / 10 }))
                }
                if (cand.isNotEmpty()) {
                    val before = cur.pts.size
                    // ② 이미 담은 점과 합쳐 시각으로 세운다
                    val all = (cur.pts + cand).filter { it.la.isFinite() && it.lo.isFinite() && it.t.isNotEmpty() }.sortedBy { parse(it.t) }
                    // ③ 같은 시각은 하나만, 기록 간격(OsmAnd)을 건다 — 이미 남긴 점은 다시 거르지 않는다 · 「간격 이상」 이면 남긴다(>=)
                    val kept = cur.pts.map { it.t }.toHashSet()
                    val gap = intMs()
                    val out = ArrayList<Track.Pt>()
                    var prevT = -1L
                    for (p in all) {
                        val tt = parse(p.t)
                        if (tt == prevT) continue
                        if (p.t !in kept) {
                            val L = out.lastOrNull()
                            if (L != null && !(tt - parse(L.t) >= gap)) continue
                        }
                        out.add(p); prevT = tt
                    }
                    cur.pts = out   // ★ 5.40 — 줄이지 않는다
                    n = maxOf(0, out.size - before)
                    cur.set("bufAdd", cur.num("bufAdd").toLong() + n)
                    cur.set("often", cur.num("often").toLong() + maxOf(0, cand.size - n))
                    bufMark(cur)
                    keep()
                    runCatching { flush() }
                    live()
                }
            }
        } catch (_: Exception) {}
        draining = false
        return n
    }

    // 자바 쪽이 몇 점을 주었고 그중 몇 점을 담았는지 항해에 남긴다 (옛 trkBufMark)
    private suspend fun bufMark(cur: Now) {
        val it = Store.getRec(cur.boat, "voyage", cur.vid) ?: return
        Store.putRec(cur.boat, "voyage", JsonObject(it + ("trkSvc" to buildJsonObject {
            put("got", cur.num("bufGot").toLong()); put("add", cur.num("bufAdd").toLong()) })), push = true)
    }

    // 자바 쪽이 지금 돌고 있나 · 몇 바이트 쌓였나 (옛 trkBufStat)
    suspend fun bufStat(): TrkDev.Status? {
        val cur = now ?: return null
        return runCatching {
            val r = withContext(Dispatchers.IO) { TrkDev.status(app) }
            cur.set("bufRun", r.running); cur.set("bufBytes", r.bytes)
            if (r.pauses > 0) cur.set("stills", r.pauses)
            if (r.pausedMs > 0) cur.set("stillMs", r.pausedMs)
            r
        }.getOrNull()
    }

    // ══ 기기에 담기 — 200점씩 묶음 (옛 trkKeep · trkLoad · trkChunkRead, 5.14)
    private data class Kept(val n: Int, val head: String, val last: String, val chunks: Int)
    private var kept = Kept(0, "", "", 0)
    private fun keepMeta(cur: Now, pn: Int) {
        val m = LinkedHashMap(cur.m); m["v"] = JsonPrimitive(2); m["pn"] = JsonPrimitive(pn); m["np"] = JsonPrimitive(cur.pts.size)
        prefs.edit().putString(KEY, Json.str(JsonObject(m))).apply()
    }
    fun keep() {
        try {
            val cur = now
            if (cur == null) {
                val e = prefs.edit().remove(KEY)
                for (i in 0 until maxOf(kept.chunks, 1) + 2) e.remove(pkey(i))
                e.apply(); kept = Kept(0, "", "", 0); return
            }
            val pts = cur.pts
            val pn = (pts.size + CHUNK - 1) / CHUNK
            // 뒤에 붙기만 했나 — 앞은 그대로이고, 전에 적은 마지막 점도 제자리에 있다
            val onlyAdded = kept.n > 0 && pts.size >= kept.n && (pts.firstOrNull()?.t ?: "") == kept.head && (pts.getOrNull(kept.n - 1)?.t ?: "") == kept.last
            val from = if (onlyAdded) (kept.n - 1) / CHUNK else 0
            val e = prefs.edit()
            for (i in from until pn) {
                val part = pts.subList(i * CHUNK, minOf((i + 1) * CHUNK, pts.size))
                e.putString(pkey(i), Track.encode(part) ?: Json.str(Track.toJson(part)))
            }
            e.apply()
            keepMeta(cur, pn)
            val e2 = prefs.edit(); for (i in pn until kept.chunks) e2.remove(pkey(i)); e2.apply()
            kept = Kept(pts.size, pts.firstOrNull()?.t ?: "", pts.lastOrNull()?.t ?: "", pn)
        } catch (_: Exception) {}
    }
    private fun chunkRead(v: String?): List<Track.Pt> {
        val x = v ?: ""
        if (x.startsWith("z1,")) return Track.decode(x) ?: emptyList()
        return Track.fromJson(Json.parse(x.ifEmpty { "[]" }).jsonArray)
    }
    private fun load(): Now? {
        now = try {
            val raw = prefs.getString(KEY, null)
            val m = raw?.let { Json.parse(it) as? JsonObject }
            if (m == null) null
            else if ((m["v"] as? JsonPrimitive)?.intOrNull == 2) {
                val pts = ArrayList<Track.Pt>()
                val pn = (m["pn"] as? JsonPrimitive)?.intOrNull ?: 0
                for (i in 0 until pn) runCatching { pts.addAll(chunkRead(prefs.getString(pkey(i), null))) }
                val mm = LinkedHashMap(m); mm.remove("v"); mm.remove("pn"); mm.remove("np")
                kept = Kept(pts.size, pts.firstOrNull()?.t ?: "", pts.lastOrNull()?.t ?: "", (pts.size + CHUNK - 1) / CHUNK)
                Now(mm, pts)
            } else {
                kept = Kept(0, "", "", 0)
                val mm = LinkedHashMap(m); val pts = ArrayList(Track.fromJson((mm.remove("pts") as? JsonArray) ?: JsonArray(emptyList())))
                Now(mm, pts)
            }
        } catch (_: Exception) { null }
        // ★ 4.117 — 앱을 다시 열었는데 아직 기록 중이면 지켜보기도 다시 켠다
        if (now != null) watchStart()
        return now
    }

    // ★ 멈추기 전까지 폰 하나에만 있으면 폰을 잃을 때 항해가 없어진다 — 쌓이는 동안 기기에 넣어 둔다 (옛 trkFlush · saveLocal)
    //   클라우드로는 여기서 안 올린다. 점마다 올리면 배터리를 더 먹는다.
    private suspend fun flush(): Boolean {
        val cur = now ?: return false
        val it = Store.getRec(cur.boat, "voyage", cur.vid) ?: return false
        val pts = cur.pts.toList()   // ★ 5.37 — OsmAnd 처럼 줄이지 않는다
        if (pts.size < 2) return false
        cur.set("saved", cur.pts.size)
        keep()
        Store.putRec(cur.boat, "voyage", JsonObject(it + ("trk" to Track.toJson(pts))), push = false)
        return true
    }

    /** 옛 trkRaw — 기록 중이면 아직 저장 안 된 점까지 그린다 */
    fun withLive(o: JsonObject): JsonObject {
        val cur = now ?: return o
        if (cur.vid != o.s("id") || cur.pts.isEmpty()) return o
        return JsonObject(o + ("trk" to Track.toJson(cur.pts)))
    }

    // ══ 1분마다 스스로 들여다본다 (옛 trkWatchStart — 점이 안 들어오면 「안 들어옴」 을 알릴 길이 없다)
    private var watchJob: Job? = null
    private fun watchStart() {
        if (watchJob != null) return
        watchJob = main.launch {
            while (isActive) {
                delay(60000)
                if (now == null) { watchStop(); break }
                runCatching { drain(); padCheck() }
                runCatching { bufStat() }
                live()
            }
        }
    }
    private fun watchStop() { watchJob?.cancel(); watchJob = null }

    // 위성 점이 하나도 없으면 한 번 알린다 (옛 trkPadCheck — 아이패드 몫. 안드로이드는 pad 가 늘 거짓)
    private fun padCheck(): Boolean {
        val cur = now ?: return false
        if (!cur.flag("pad") || cur.flag("padSaid")) return false
        if (cur.num("sat") > 0) return false
        if (!(cur.num("bufGot") > 0)) return false
        val from = parse(cur.from)
        if ((System.currentTimeMillis() - from) / 1000 < PAD_S) return false
        cur.set("padSaid", true); keep()
        Say.tell(t("이 기기에서 위성 위치(GPS)가 잡히지 않습니다. 와이파이 전용 아이패드처럼 GPS 장치가 없는 기기는 항적을 기록할 수 없습니다."), big = true)
        return true
    }

    // ★ 5.38 — 화면이 보이는 동안만 기록 간격(짧으면 5초)마다 가져와 그린다 (옛 trkLiveDrainOn)
    @Volatile var visible = false
    private var liveJob: Job? = null
    private fun liveDrainOn() {
        if (liveJob != null) return
        liveJob = main.launch {
            while (isActive) {
                delay(maxOf(OSM_MS, intMs()))
                if (now == null) { liveDrainOff(); break }
                if (visible) runCatching { drain() }
            }
        }
    }
    private fun liveDrainOff() { liveJob?.cancel(); liveJob = null }

    // ══ 글 (옛 trkQuietFor · trkCountText)
    fun quietFor(): Int {
        val cur = now ?: return 0
        val last = cur.pts.lastOrNull()?.let { parse(it.t) } ?: (if (cur.from.isNotEmpty()) parse(cur.from) else return 0)
        return maxOf(0, Math.round((System.currentTimeMillis() - last) / 1000.0).toInt())
    }
    private fun firstWait(fromMs: Long): Boolean = System.currentTimeMillis() - fromMs < FIRST_WAIT   // ac 는 NaN — 옛 trkFirstWait(NaN, …)
    fun countText(): String {
        val cur = now ?: return ""
        if (cur.pts.isEmpty() && cur.num("wait") > 0 && firstWait(parse(cur.from)))
            return t("GPS 신호를 찾고 있습니다. 위치가 정확해지면 첫 점을 기록합니다.")
        var s = I18n.tsub("{n}개 지점", mapOf("n" to cur.pts.size.toString()))
        val back = cur.num("bufAdd").toLong()
        if (back > 0) s += " · " + I18n.tsub("화면이 꺼진 동안 {n}개 기록", mapOf("n" to back.toString()))
        if (cur.has("bufRun") && !cur.flag("bufRun")) s += " · " + t("백그라운드 기록이 꺼져 있습니다")
        val q = quietFor()
        if (q < QUIET_S) return s
        return s + " · " + I18n.tsub("{n}분째 위치를 받지 못하고 있습니다", mapOf("n" to q / 60))
    }

    // 기록 장치가 「위성 위치를 받을 수 없다」 고 하면 그 까닭을 사람 말로 바꾼다 (옛 trkNoSatWhy). '' 는 문제없음.
    private fun noSatWhy(r: TrkDev.Start?): String = when (r?.why ?: "") {
        "no-gps" -> "이 기기에는 위성 위치(GPS) 장치가 없어 항적을 기록할 수 없습니다."
        "gps-off" -> "휴대폰 위치 설정에서 GPS가 꺼져 있어 항적을 기록할 수 없습니다. 위치 설정에서 GPS를 켜 주세요."
        "coarse" -> "「정확한 위치 사용」이 꺼져 있어 항적을 기록할 수 없습니다. 설정 › 애플리케이션 › 뱃일 › 권한 › 위치에서 「정확한 위치 사용」을 켜 주세요."
        else -> ""
    }

    // ══ 붙이기 (옛 trkAttach — 기록 장치를 켜고, 먼저 한 번 비워 온다)
    private var attachWhy = ""
    private var attachQuiet = false   // 이미 물어본 것(위치 권한 없음) — 더 말하지 않는다
    private suspend fun attach(): Boolean {
        val cur = now ?: return false
        return try {
            if (!osPerm()) { attachQuiet = true; noAuth(); return false }
            // ★★★ 5.38 — 배가 멈춰 있으면 위성을 끄는 데 쓰는 「신체 활동」 권한 (거절해도 기록은 된다)
            runCatching {
                if (Build.VERSION.SDK_INT >= 29 && ContextCompat.checkSelfPermission(app, Manifest.permission.ACTIVITY_RECOGNITION) != PackageManager.PERMISSION_GRANTED)
                    Say.perms(arrayOf(Manifest.permission.ACTIVITY_RECOGNITION))
            }
            val r = runCatching { bufStart() }.getOrNull()
            val why = noSatWhy(r)
            if (why.isNotEmpty()) { attachWhy = why; runCatching { bufStop() }; return false }
            cur.set("nat", r?.started == true)   // 우리 기록 장치가 돌고 있다 → 항적은 그쪽 점으로만
            cur.set("pad", false)
            if (cur.flag("nat")) liveDrainOn()
            runCatching { drain() }
            keep()
            // 옛 앱: 기록 장치가 없거나 못 켜지면 부품(background-geolocation)의 점을 받았다 — 새 앱에는 그 부품이 없다.
            //   기록 장치가 켜지지 않았으면(권한 없음 등) 붙지 않은 것으로 본다.
            cur.flag("nat")
        } catch (_: Exception) { false }
    }

    // ══ 위치 (옛 locMay — 로그인 · 위치정보 이용 동의) + 기기 위치 권한 (옛 앱은 기록 장치를 켜면서 물었다)
    private suspend fun locMay(): Boolean = Loc.may(false)
    // 기기 위치 권한 — 옛 앱은 안내(trkGuide) 뒤, 기록을 붙일 때(addWatcher requestPermissions:true) 물었다
    private suspend fun osPerm(): Boolean {
        if (ContextCompat.checkSelfPermission(app, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) return true
        val g = runCatching { Say.perms(arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION)) }.getOrNull() ?: return false
        return g.values.any { it }
    }
    // 위치를 아예 안 주셨을 때 (옛 trkErr NOT_AUTHORIZED) — 묻고 설정을 연다. 기록은 켜지 않는다.
    private suspend fun noAuth() {
        if (Say.ask(t("위치 정보를 가져오지 못해 항적을 기록할 수 없습니다.\n\n휴대폰의 위치 기능이 켜져 있는지, 뱃일에 위치를 허용하셨는지 확인해 주세요.\n\n설정을 여시겠습니까?"), ok = t("설정 열기")))
            TrkDev.openSettings(app)
    }
    // 알림 허락 (옛 trkAskNoti) — 안드로이드 13+ 에서 없으면 「항해 기록 중」 알림을 못 띄운다
    private suspend fun askNoti(): String {
        if (Build.VERSION.SDK_INT < 33) return "granted"
        if (ContextCompat.checkSelfPermission(app, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return "granted"
        val g = runCatching { Say.perms(arrayOf(Manifest.permission.POST_NOTIFICATIONS)) }.getOrNull() ?: return "unknown"
        return when (g[Manifest.permission.POST_NOTIFICATIONS]) { true -> "granted"; false -> "denied"; null -> "unknown" }
    }
    // 켜기 전에 하는 말 — 이 기기에서 한 번 (옛 trkGuide · trkGuideText 안드로이드)
    private fun guideText() = t("항적을 기록하려면 두 가지가 필요합니다.") + "\n\n" +
        t("1. 곧 위치 권한을 묻는 창이 뜹니다. 「앱 사용 중에만 허용」을 누르십시오.") + "\n" +
        t("(이 창에는 「항상 허용」이 표시되지 않습니다. 안드로이드에서 보여 주지 않기 때문이며, 그대로 진행하셔도 됩니다.)") + "\n\n" +
        t("2. 「뱃일 — 항해 기록 중」 알림이 뜹니다. 그 알림이 떠 있는 동안 기록됩니다.") + "\n" +
        t("★ 이 알림을 지우면 기록이 중지됩니다. 입항을 기록할 때까지 그대로 두십시오.") + "\n\n" +
        t("3. 설정 › 애플리케이션 › 뱃일 › 배터리 → 「제한 없음」으로 바꿔 주세요.") + "\n" +
        t("변경하지 않으면 화면이 꺼져 있는 동안 휴대폰이 뱃일을 절전 상태로 전환해 항적이 끊깁니다.")
    private suspend fun guide(): Boolean {
        if (prefs.getString(GUIDE_KEY, null) == "done") return true
        if (!Say.ask(guideText() + "\n\n" + t("시작할까요?"), ok = t("기록 시작"))) return false
        prefs.edit().putString(GUIDE_KEY, "done").apply()
        return true
    }

    /**
     * ★ 켠다 — 왜 안 켜졌는지를 돌려준다. '' 면 잘 켜진 것 (옛 trkStart 그대로).
     *   옛 앱의 「웹에서는…」 · 「이 버전에는 항적 기능이 없습니다…」 는 새 앱에 해당하지 않아 뺐다.
     */
    suspend fun start(vid: String): String {
        if (!locMay()) return "항적을 기록하려면 로그인하고 위치 정보 이용에 동의해 주세요."
        if (!guide()) return ""                 // 사람이 그만두겠다고 한 것 — 말 안 한다
        val noti = askNoti()                    // 알림이 막혀 있으면 기록이 시작도 안 된다
        if (now?.vid == vid) return ""
        if (now != null) stop()
        val boat = Store.cur.value ?: ""
        // ★★★ 5.57 — 이 항해에 이미 찍힌 점이 있으면(도착을 되돌려 「다시 시작」 한 때) 그 뒤에 이어 붙인다
        val before = runCatching { Store.getRec(boat, "voyage", vid)?.let { Track.fromJson((it["trk"] as? JsonArray) ?: JsonArray(emptyList())) } }.getOrNull() ?: emptyList()
        val m = LinkedHashMap<String, JsonElement>()
        m["vid"] = JsonPrimitive(vid); m["boat"] = JsonPrimitive(boat); m["from"] = JsonPrimitive(Track.iso(System.currentTimeMillis())); m["id"] = JsonNull
        now = Now(m, ArrayList(before))
        keep()
        attachWhy = ""; attachQuiet = false
        val ok = attach()
        if (!ok) {
            now = null; keep(); live()
            if (attachQuiet) return ""
            return attachWhy.ifEmpty { "위치를 받지 못했습니다. 휴대폰의 위치 서비스가 켜져 있는지 확인해 주세요." }
        }
        // ★ 5.38 — 우리 기록 장치가 돌면 웨이크락은 장치가 스스로 잡는다(쉬는 동안은 놓는다)
        if (now?.flag("nat") != true) runCatching { TrkDev.keepAwake(app) }
        watchStart()                            // ★ 4.117 — 위치가 끊기면 화면에 밝힌다
        Store.status.value = t("항적 기록을 시작했습니다")
        // ★★★ 4.139 — 알림을 거절했으면 **나가기 전에** 말한다
        if (noti == "denied")
            Say.tell(t("알림이 꺼져 있습니다.\n\n「뱃일 — 항해 기록 중」 알림을 표시할 수 없으면 화면이 꺼져 있는 동안 위치 정보가 수신되지 않습니다.\n\n설정 › 애플리케이션 › 뱃일 › 알림에서 켜 주세요."), big = true)
        // ★ 배터리 절전은 **나가기 전에** 짚어 준다
        main.launch { runCatching { batteryAsk() } }
        live()
        return ""
    }

    // ★ 절전에 걸려 있으면 딱 한 번, 나가기 전에 묻는다 (옛 trkBatteryAsk)
    private suspend fun batteryAsk() {
        if (prefs.getString(BAT_ASKED, null) == "done") return
        if (TrkDev.batteryFree(app)) return
        prefs.edit().putString(BAT_ASKED, "done").apply()
        val yes = Say.ask(t("이 휴대폰의 배터리 절전 목록에 뱃일이 들어 있습니다.") + "\n\n" +
            t("절전 목록에서 제외하면 화면을 꺼도 항적이 더 안정적으로 기록됩니다. 한 번만 설정하시면 됩니다."), ok = t("설정 열기"))
        if (yes) TrkDev.openBattery(app)
    }

    /** 켜고, 안 되면 왜 안 되는지 말한다 — 부르는 자리는 전부 이것을 쓴다 (옛 trkStartSay) */
    fun startSay(vid: String, quiet: Boolean = false) = main.launch {
        val why = try { start(vid) } catch (e: Exception) { e.message ?: e.toString() }
        if (why.isNotEmpty() && !quiet) Say.tell(t(why))
        live()
    }
    /** 사람이 손으로 멈춘다 (옛 trkStopSay) */
    fun stopSay() = main.launch { runCatching { stop() }; live() }

    /**
     * 멈춘다 (옛 trkStop) — ★★★ 5.3 비우는 것이 먼저다. 남긴 점을 그대로 항해에 저장하고(OsmAnd), 받은·버린 점 수를 남긴다.
     */
    suspend fun stop(): List<Track.Pt>? {
        runCatching { drain() }
        runCatching { bufStop() }
        val cur = now
        TrkDev.letSleep()
        watchStop()
        liveDrainOff()
        now = null; keep(); live()
        if (cur == null) return null
        val pts = cur.pts.filter { it.la.isFinite() && it.lo.isFinite() }
        if (pts.size >= 2) {
            val it = Store.getRec(cur.boat, "voyage", cur.vid)
            if (it != null) {
                val st = buildJsonObject {
                    put("got", cur.num("got").toLong()); put("kept", cur.pts.size); put("drop", cur.num("drop").toLong())
                    put("mock", cur.num("mock").toLong()); put("saved", pts.size)
                    listOf("blur", "often", "net").forEach { k -> if (cur.num(k) > 0) put(k, cur.num(k).toLong()) }
                    if (cur.num("old") > 0) put("old", cur.num("old").toLong())
                    if (cur.flag("relaunch")) put("relaunch", true)
                    if (cur.num("stills") > 0) put("stills", cur.num("stills").toLong())
                    if (cur.num("stillMs") > 0) put("stillMin", Math.round(cur.num("stillMs") / 60000))
                }
                // ★ 클라우드로는 여기서 한 번만 올린다
                Store.putRec(cur.boat, "voyage", JsonObject(it + mapOf("trk" to Track.toJson(pts), "trkStat" to st, "trkRule" to JsonPrimitive("osmand"))), push = true)
            }
        }
        // ★ 확인자료에는 「켠 시각 ~ 끈 시각 ~ 점 몇 개」 한 줄만 남긴다 (옛 lgTrack)
        runCatching { Loc.lgTrack(cur.from, Track.iso(System.currentTimeMillis()), cur.pts.size) }
        // ★ 기록하는 동안 미뤄 둔 공개 사본을 여기서 한 번 (옛 앱 trkStop → pubRefresh)
        kr.baetnil.app.data.Pub.refresh()
        return pts
    }

    // ★★★ 4.139 — 지우기 전에 부른다. 먼저 멈춰야 여태 모은 점이 그 항해에 저장되고 휴지통 사본에도 들어간다 (옛 trkStopFor)
    suspend fun stopFor(vid: String): Boolean {
        if (now?.vid != vid) return false
        runCatching { stop() }
        Say.snack(t("항적 기록을 중지했습니다"))
        return true
    }
    // 이미 없어진 뒤에 거는 그물 (옛 trkDropIfGone) — 다른 배로 바꿨거나 기록 중이던 항해가 없다
    suspend fun dropIfGone(): Boolean {
        val cur = now ?: return false
        val otherBoat = cur.boat.isNotEmpty() && cur.boat != (Store.cur.value ?: "")
        val gone = Store.getRec(cur.boat, "voyage", cur.vid) == null
        if (!otherBoat && !gone) return false
        runCatching { stop() }
        Say.snack(t("기록 중이던 항해를 찾을 수 없어 항적 기록을 중지했습니다"), "bad")
        return true
    }
    /** 배를 바꾸기 전 (옛 switchBoat — 항적은 지금 배의 항해에만 적힌다. 바꾸기 전에 멈춰야 점이 남는다) */
    suspend fun beforeSwitch() {
        if (now == null) return
        runCatching { stop() }
        Say.snack(t("배를 변경하여 항적 기록을 중지했습니다"), "bad")
    }

    /** Store.pick — 다른 배로 바꾸기 직전 */
    fun boatPicking(id: String) { val n = now ?: return; if (n.boat != id) main.launch { beforeSwitch() } }
    /** 로그아웃 · 다른 사람 로그인 — 옛 앱 setCurBoat 끝의 그물 (trkDropIfGone) */
    fun boatChanged() = main.launch { runCatching { dropIfGone() } }

    /** 앱을 켰을 때 — 기록 중이던 것이 있으면 이어 붙인다 (옛 trkResume) */
    fun resume() = main.launch {
        load(); live()
        if (now == null) {
            // ★★★ 5.34 — 앱 쪽에 기록 중인 항해가 없는데 장치만 돌고 있으면 끈다
            runCatching {
                val st = withContext(Dispatchers.IO) { TrkDev.status(app) }
                if (st.running) { bufStop(); withContext(Dispatchers.IO) { TrkDev.drain(app) } }
            }
            return@launch
        }
        // 앱이 꺼져 있는 사이에 그 항해가 없어졌을 수 있다 — 그러면 되살리지 않는다
        if (dropIfGone()) return@launch
        now?.set("id", null)
        attach()
        if (now?.flag("nat") != true) runCatching { TrkDev.keepAwake(app) }
        live()
    }

    // ══ ★★★ 4.124 — 화면을 끈 동안 정말로 위치가 들어왔는가를 앱이 스스로 잰다 (옛 trkBgHide · trkBgShow)
    fun appHidden() {
        visible = false
        val cur = now ?: return
        cur.set("bgAt", System.currentTimeMillis()); cur.set("bgN", cur.pts.size); keep()
    }
    fun appVisible() {
        visible = true
        main.launch {
            // ★★★ 5.3 — 얼었다 깬 그 순간에 쌓인 점을 곧바로 가져온다
            runCatching { drain() }
            runCatching { bufStat() }
            bgShow()
            live()
        }
    }
    private suspend fun bgShow() {
        val cur = now ?: return
        if (!(cur.num("bgAt") > 0)) return
        val sec = Math.round((System.currentTimeMillis() - cur.num("bgAt")) / 1000.0).toInt()
        val got = cur.pts.size - cur.num("bgN").toInt()
        cur.set("bgAt", 0); cur.set("bgN", 0)
        if (sec >= BG_MIN_S && got <= 0) {
            cur.set("bgBad", cur.num("bgBad").toLong() + 1)
            cur.set("bgSec", cur.num("bgSec").toLong() + sec)
            bgMark(cur, cur.num("bgBad").toLong(), cur.num("bgSec").toLong())
            main.launch { bgSay(sec) }
        }
        keep()
    }
    // 항해 기록에 남긴다 — 나중에 「이 항해는 왜 끊겼나」 를 되짚을 수 있어야 한다
    private suspend fun bgMark(cur: Now, n: Long, sec: Long) {
        val it = Store.getRec(cur.boat, "voyage", cur.vid) ?: return
        Store.putRec(cur.boat, "voyage", JsonObject(it + ("trkBg" to buildJsonObject { put("n", n); put("sec", sec) })), push = true)
        live()
    }
    // 한 번만 말한다 — 자리(항해일지 화면)에는 늘 남는다
    private suspend fun bgSay(sec: Int) {
        if (prefs.getString(BG_SAID, null) == "done") return
        prefs.edit().putString(BG_SAID, "done").apply()
        val min = maxOf(1, Math.round(sec / 60.0).toInt())
        val yes = Say.ask(I18n.tsub("화면이 꺼져 있던 {m}분 동안 위치 정보가 한 번도 수신되지 않았습니다.", mapOf("m" to min)) + "\n\n" +
            t("이 휴대폰이 뱃일을 절전 상태로 전환하고 있습니다. 이대로 두면 화면을 끌 때마다 항적이 끊깁니다."), ok = t("해결 방법 보기"))
        if (yes) wakeHelp()
    }
    // 폰이 앱을 재우지 않게 하는 법 (옛 trkWakeHelpText 안드로이드 · trkWakeHelp)
    private fun wakeHelpText() = t("1. 항해 중에 「뱃일 — 항해 기록 중」 알림이 떠 있어야 합니다. 안 보이면 알림이 꺼진 것입니다.") + "\n" +
        t("2. 설정 › 애플리케이션 › 뱃일 › 배터리 → 「제한 없음」으로 바꿔 주세요. 가장 흔한 원인입니다.") + "\n" +
        t("3. 삼성 휴대폰이라면 추가로 설정 › 배터리 › 백그라운드 사용 제한 › 「사용하지 않는 앱 절전」 목록에서 뱃일을 제외해 주세요.")
    suspend fun wakeHelp() {
        if (!Say.ask(t("항적이 끊기지 않게 하려면") + "\n\n" + wakeHelpText(), ok = t("설정 열기"), no = t("닫기"))) return
        TrkDev.openSettings(app)
    }
    fun wakeHelpSay() = main.launch { wakeHelp() }

    // ══ 도착 (옛 voyInAt · trkAfterIn · trkCutAfterIn · voyArrived) — 도착을 어떤 길로 찍든 여기로 모인다
    private fun inAt(o: JsonObject): Long? {
        val d = o.s("date") ?: return null
        val tin = o.s("timeIn")?.trim().orEmpty()
        if (d.isBlank() || tin.isEmpty()) return null
        return voyInMs(o)
    }
    // 옛 voyInMs — 도착 날짜(dateIn)가 있으면 그 날짜, 없으면 출발 날짜. 도착이 출발보다 이르면 자정을 넘긴 것이다.
    private fun voyInMs(o: JsonObject): Long? = runCatching {
        val z = java.time.ZoneId.systemDefault()
        fun hm(s: String): java.time.LocalTime? = Regex("^(\\d{1,2}):(\\d{2})").find(s.trim())?.let { java.time.LocalTime.of(it.groupValues[1].toInt(), it.groupValues[2].toInt()) }
        val tin = hm(o.s("timeIn") ?: "") ?: return null
        val dIn = o.s("dateIn")?.takeIf { it.isNotBlank() }
        if (dIn != null) return java.time.LocalDate.parse(dIn.take(10)).atTime(tin).atZone(z).toInstant().toEpochMilli()
        val d = java.time.LocalDate.parse((o.s("date") ?: return null).take(10))
        val tout = hm(o.s("timeOut") ?: "")
        val day = if (tout != null && tin.isBefore(tout)) d.plusDays(1) else d
        day.atTime(tin).atZone(z).toInstant().toEpochMilli()
    }.getOrNull()
    private fun afterIn(o: JsonObject): Int {
        val at = inAt(o) ?: return 0
        val ok = at + 5 * 60000   // ★ 도착을 찍는 데 몇 분 걸릴 수 있다 — 5분은 봐 준다
        return (o["trk"] as? JsonArray)?.count { e -> (e as? JsonObject)?.s("t")?.let { runCatching { Instant.parse(it).toEpochMilli() }.getOrNull() }?.let { it > ok } == true } ?: 0
    }
    private fun cutAfterIn(o: JsonObject): Pair<JsonObject, Int> {
        val n = afterIn(o)
        if (n == 0) return o to 0
        val ok = inAt(o)!! + 5 * 60000
        val kept = (o["trk"] as JsonArray).filter { e -> val t2 = (e as? JsonObject)?.s("t")?.let { runCatching { Instant.parse(it).toEpochMilli() }.getOrNull() }; !(t2 != null && t2 > ok) }
        return JsonObject(o + ("trk" to JsonArray(kept))) to n
    }

    /**
     * 항해일지 [저장] — 기록 창이 들고 있던 것으로 덮을 때 항적 칸은 기기에 있는 최신 것을 지킨다.
     * (옛 앱은 창이 항해 그 자체를 고쳐서 이런 일이 없었다. 새 앱은 창이 사본을 들고 있다가 저장한다.)
     * 도착 시각을 적었으면 그것이 도착이다 — 항적을 멈추고 도착 뒤 점을 잘라낸다 (옛 voyTime → voyArrived).
     */
    fun saveVoyage(o0: JsonObject) = main.launch {
        val boat = Store.cur.value ?: return@launch
        val id = o0.s("id") ?: return@launch
        var o = o0
        val arrived = o.s("timeIn")?.trim().orEmpty().isNotEmpty()
        if (arrived && now?.vid == id) runCatching { stop() }
        val db = Store.getRec(boat, "voyage", id)
        if (db != null) {
            val m = o.toMutableMap()
            listOf("trk", "trkSvc", "trkBg", "trkStat", "trkRule").forEach { k -> db[k]?.let { m[k] = it } }
            o = JsonObject(m)
        }
        var cut = 0
        if (arrived) { val (x, n) = cutAfterIn(o); o = x; cut = n }
        Store.putRec(boat, "voyage", o, push = true)
        if (cut > 0) Say.tell(I18n.tsub("도착 후에 기록된 점 {n}개를 제외했습니다.", mapOf("n" to cut)), kind = "good")
        live()
    }

    /** 항해일지 [+] — 「지금 나간다」 는 뜻이다. 만들어 바로 저장하고 항적을 켠다 (옛 addVoyage) */
    fun addVoyage(v: JsonObject) = main.launch {
        val boat = Store.cur.value ?: return@launch
        Store.putRec(boat, "voyage", v, push = true)
        startSay(v.s("id") ?: return@launch)
    }

    /** 항해를 지우기 전 (옛 mrDel → trkStopFor) */
    fun beforeDelete(vid: String, then: () -> Unit) = main.launch { runCatching { stopFor(vid) }; then() }
}
