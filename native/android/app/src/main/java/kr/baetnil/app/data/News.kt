package kr.baetnil.app.data

import android.content.Context
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import com.google.firebase.firestore.Query
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import kr.baetnil.app.BuildConfig
import kr.baetnil.app.I18n
import kr.baetnil.app.t
import kr.baetnil.app.I18n.tsub
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

// ★ 뉴스 · 특보 자료 — 옛 앱 loadKr · news.json · loadSeaJP · loadJW · loadMW · loadSeries 와 같은 곳에서 같은 칸을 받는다.
//   · kr.json: 관 자료(gov) · 기상청 특보(wx.zones · wx.land) · updated
//   · news.json: 기사(items, lang · cat · t_ko · s_ko) · updated
//   · warn-jp.json / sea-jp.json: 気象庁 해상경보 · 地方海上予報区 경계
//   · warn-metarea11.json: WMO METAREA XI 먼바다 경보 (못 받으면 담아 둔 것 + stale)
//   · 연재: 파이어스토어 series (no 차례)
//   ★ 기사 제목 · 요약은 옛 앱 newsTrAuto 처럼 저절로 옮겨 보여 준다 (Tr.newsAuto · Tr.newsShow)
object News {
    const val DATA_BASE = "https://baetnil.com/app/"
    private lateinit var app: Context
    val kr = MutableStateFlow<JsonObject?>(null)
    val news = MutableStateFlow<JsonObject?>(null)
    val newsTried = MutableStateFlow(false)
    val seaJP = MutableStateFlow<JsonObject?>(null)
    val jw = MutableStateFlow<JsonObject?>(null)
    val mw = MutableStateFlow<JsonObject?>(null)
    val series = MutableStateFlow<List<JsonObject>?>(null)
    val admin = MutableStateFlow<JsonObject?>(null)
    // 새 소식 · 특보 표시 (옛 앱 badgeState)
    val fresh = MutableStateFlow(false)
    val wxOn = MutableStateFlow(false)
    // ★★★ 옛 4.99 supNewN — 아직 확인 안 한 고객센터 글 수 (운영자만). ☰ 점 · 서랍 「운영자 (n)」 (옛 paintSupDot)
    val supNew = MutableStateFlow(0)
    // 옛 supBadgeCheck — 운영자가 아니면 셀 까닭이 없다. 못 세면 그냥 둔다(없는 수를 지어내지 않는다)
    fun supBadgeCheck() {
        if (admin.value == null || !isAdmin("support")) { supNew.value = 0; return }
        Photos.scope.launch { runCatching { Adm.support().count { !it.b("done") } }.onSuccess { supNew.value = it } }
    }

    fun init(c: Context) { app = c.applicationContext }
    private fun prefs() = app.getSharedPreferences("baetnil", Context.MODE_PRIVATE)

    // ★ 옛 5.69 dataFetch — baetnil.com 이 늦으면 깃허브 원본에서도 받는다 (DataFetch)
    private fun get(u: String): Pair<Int, JsonElement?> = runCatching {
        val (code, txt) = DataFetch.text(u)
        if (txt == null) code to null else code to Json.parse(txt)
    }.getOrElse { -1 to null }

    private var krTried = false
    suspend fun loadKr(force: Boolean = false): JsonObject? = withContext(Dispatchers.IO) {
        if (krTried && !force) return@withContext kr.value
        krTried = true
        (get(DATA_BASE + "kr.json?v=" + System.currentTimeMillis()).second as? JsonObject)?.let { kr.value = it }
        kr.value
    }
    suspend fun loadNews(): JsonObject? = withContext(Dispatchers.IO) {
        news.value = get(DATA_BASE + "news.json?v=" + System.currentTimeMillis()).second as? JsonObject
        newsTried.value = true
        news.value
    }
    private var seaTried = false
    suspend fun loadSeaJP(): JsonObject? = withContext(Dispatchers.IO) {
        if (seaTried) return@withContext seaJP.value
        seaTried = true
        val f = File(app.filesDir, "sea-jp.json")
        val got = get(DATA_BASE + "sea-jp.json").second as? JsonObject
        if (got != null) { seaJP.value = got; runCatching { f.writeText(Json.str(got)) } }
        else runCatching { seaJP.value = Json.parse(f.readText()).jsonObject }
        seaJP.value
    }
    private var jwTried = false
    suspend fun loadJW(force: Boolean = false): JsonObject? = withContext(Dispatchers.IO) {
        if (jwTried && !force) return@withContext jw.value
        jwTried = true
        val (code, e) = get(DATA_BASE + "warn-jp.json?v=" + System.currentTimeMillis())
        jw.value = (e as? JsonObject) ?: buildJsonObject { put("ok", false); put("why", if (code > 0) "HTTP $code" else "network") }
        jw.value
    }
    private var mwTried = false
    suspend fun loadMW(): JsonObject? = withContext(Dispatchers.IO) {
        if (mwTried) return@withContext mw.value
        mwTried = true
        val f = File(app.filesDir, "mwcache.json")
        val (code, e) = get(DATA_BASE + "warn-metarea11.json?v=" + System.currentTimeMillis())
        var v: JsonObject? = if (code > 0) ((e as? JsonObject) ?: buildJsonObject { put("ok", false) }) else null
        if (v != null && v.b("ok")) runCatching { f.writeText(Json.str(v)) }
        if (v == null || !v.b("ok")) runCatching { val c = Json.parse(f.readText()).jsonObject; v = JsonObject(c + ("stale" to JsonPrimitive(true))) }
        mw.value = v
        v
    }

    // ── 연재 (옛 앱 window.__series.list) — 못 받아 온 것을 「없다」 로 적어 두지 않는다
    suspend fun loadSeries(force: Boolean = false): List<JsonObject> {
        series.value?.let { if (!force) return it }
        return runCatching {
            FirebaseFirestore.getInstance().collection("series").orderBy("no", Query.Direction.ASCENDING).get().await()
                .documents.map { d -> JsonObject(mapOf("id" to JsonPrimitive(d.id)) + (Json.fromFs(d.data) as? JsonObject ?: JsonObject(emptyMap()))) }
        }.onSuccess { series.value = it }.getOrElse { series.value = null; emptyList() }
    }
    // ── 운영자 (옛 앱 window.__admin.me · isAdmin)
    suspend fun loadAdmin(): JsonObject? {
        val u = runCatching { FirebaseAuth.getInstance().currentUser }.getOrNull() ?: run { admin.value = null; return null }
        admin.value = runCatching { FirebaseFirestore.getInstance().collection("admins").document(u.uid).get().await() }.getOrNull()
            ?.takeIf { it.exists() }?.let { JsonObject(mapOf("uid" to JsonPrimitive(u.uid)) + (Json.fromFs(it.data) as? JsonObject ?: JsonObject(emptyMap()))) }
        if (admin.value == null && claimOwner(u.uid)) return loadAdmin()
        return admin.value
    }
    // ★ 첫 운영자 세우기 (옛 앱 claimOwner).
    //   운영자 문서를 만들려면 임명 권한이 있어야 하는데, 맨 처음에는 아무도 운영자가 아니다.
    //   그래서 규칙이 딱 한 사람 — 이 앱의 주인 — 만 자기 문서를 스스로 세우도록 열어 뒀다.
    //   앱은 누가 주인인지 모른다. 그냥 한 번 해 보고 안 되면 조용히 넘어간다. 막는 것은 규칙이다.
    private var claimTried = false
    private suspend fun claimOwner(uid: String): Boolean {
        if (claimTried) return false
        claimTried = true
        return runCatching {
            FirebaseFirestore.getInstance().collection("admins").document(uid).set(mapOf(
                "name" to MyName.get(), "owner" to true,
                "perms" to mapOf("postDel" to true, "boatMod" to true, "userBan" to true, "admin" to true)), SetOptions.merge()).await()
        }.isSuccess   // 주인이 아니면 규칙이 거절한다 — 정상이다
    }
    fun isAdmin(perm: String?): Boolean {
        val a = admin.value ?: return false
        if (perm == null) return true
        if ((a["owner"] as? JsonPrimitive)?.booleanOrNull == true) return true
        return ((a["perms"] as? JsonObject)?.get(perm) as? JsonPrimitive)?.booleanOrNull == true
    }
    // ★ 연재자 — 「연재 글 올리기」 하나만 켜진 사람. 운영자가 아니다. 남의 글도, 사람 명부도 못 본다 (옛 앱 ADMIN_PERMS · permOnlySeries · amSeriesOnly)
    data class AP(val k: String, val name: String, val sub: String)
    val ADMIN_PERMS = listOf(AP("postDel", "글 삭제", "신고된 글 삭제 · 숨김 해제"), AP("boatMod", "배 숨기기·삭제", "둘러보기에 올라온 배"),
        AP("userBan", "사용자 차단", "글·댓글 쓰기 차단"), AP("admin", "운영자 지정", "다른 사람을 운영자로 지정"),
        AP("series", "연재 글 올리기", "뉴스 ▸ 연재에 옮긴 글 올리기"))
    fun permOnlySeries(perms: JsonObject?): Boolean {
        fun on(k: String) = (perms?.get(k) as? JsonPrimitive)?.booleanOrNull == true
        return on("series") && ADMIN_PERMS.none { it.k != "series" && on(it.k) }
    }
    fun amSeriesOnly(): Boolean = admin.value?.let { permOnlySeries(it["perms"] as? JsonObject) } ?: false
    fun canSeries() = isAdmin("series")

    // ══ 배 지역 (옛 앱 REGION_POINTS · boatRegion · boatOutsideKR) ══
    private data class RP(val r: String, val lat: Double, val lon: Double)
    private val REGION_POINTS = listOf(
        RP("경기·인천", 37.45, 126.60), RP("경기·인천", 37.05, 126.55), RP("충남", 36.78, 126.14), RP("충남", 36.30, 126.49),
        RP("전북", 35.98, 126.71), RP("전북", 35.62, 126.50), RP("전남", 34.76, 127.66), RP("전남", 34.79, 126.38), RP("전남", 34.31, 126.76),
        RP("경남", 34.84, 128.42), RP("경남", 35.09, 128.85), RP("부산", 35.10, 129.04), RP("울산", 35.50, 129.39),
        RP("경북", 36.03, 129.38), RP("경북", 37.00, 129.41), RP("강원", 37.75, 128.90), RP("강원", 38.20, 128.59),
        RP("제주", 33.51, 126.52), RP("제주", 33.24, 126.56),
        RP("제주", 32.12, 125.18),      // 이어도 종합해양과학기지
        RP("경북", 37.48, 130.90))      // 울릉도 (독도도 이 점 안에 든다)
    private const val REGION_FAR = 1.3
    fun boatRegion(boat: JsonObject?): String {
        val la = boat?.n("lat") ?: return ""; val lo = boat.n("lon") ?: return ""
        return regionOfPoint(la, lo)
    }
    // 옛 앱 regionOfPoint — 점 하나가 어느 해역인지 (배 공개의 「해역만」이 쓴다)
    fun regionOfPoint(la: Double, lo: Double): String {
        if (!la.isFinite() || !lo.isFinite()) return ""
        var best = ""; var bd = Double.POSITIVE_INFINITY
        REGION_POINTS.forEach { p -> val d = (p.lat - la) * (p.lat - la) + (p.lon - lo) * (p.lon - lo); if (d < bd) { bd = d; best = p.r } }
        return if (bd <= REGION_FAR * REGION_FAR) best else ""
    }
    fun boatOutsideKR(boat: JsonObject?): Boolean {
        if (boat?.n("lat") == null || boat.n("lon") == null) return false
        return boatRegion(boat).isEmpty()
    }

    // ══ 기상청 해상 특보 (옛 앱 SEA_ZONE · KMA_* · kmaKindName · kmaZoneName · warnLines · myWarnings) ══
    val SEA_ZONE = mapOf(
        "경기·인천" to Regex("(서해중부|인천|경기)"), "충남" to Regex("(서해중부|서해남부|충남)"), "전북" to Regex("(서해중부|서해남부|전북)"),
        "전남" to Regex("(서해남부|남해서부|전남|여수|거문도|초도|추자)"), "경남" to Regex("(남해동부|남해서부|경남|거제|통영)"),
        "부산" to Regex("(남해동부|부산)"), "울산" to Regex("(동해남부|울산)"), "경북" to Regex("(동해중부|동해남부|경북|울릉|독도)"),
        "강원" to Regex("(동해중부|동해북부|강원)"), "제주" to Regex("(제주|남해서부)"))
    private fun m3(en: String, ru: String, ja: String) = mapOf("en" to en, "ru" to ru, "ja" to ja)
    private val KMA_KIND = mapOf(
        "풍랑" to m3("Wind wave", "Волнение", "波浪"), "강풍" to m3("Strong wind", "Сильный ветер", "強風"),
        "태풍" to m3("Typhoon", "Тайфун", "台風"), "폭풍해일" to m3("Storm surge", "Штормовой нагон", "高潮"),
        "호우" to m3("Heavy rain", "Ливень", "大雨"), "대설" to m3("Heavy snow", "Снегопад", "大雪"),
        "건조" to m3("Dry air", "Сухость", "乾燥"), "한파" to m3("Cold wave", "Сильный мороз", "寒波"),
        "폭염" to m3("Heat wave", "Сильная жара", "猛暑"), "황사" to m3("Asian dust", "Пыльная буря", "黄砂"))
    private val KMA_LEVEL = mapOf(
        "주의보" to m3("advisory", "предупреждение", "注意報"), "경보" to m3("warning", "штормовое предупреждение", "警報"),
        "예비" to m3("advisory (expected)", "ожидается предупреждение", "注意報（予告）"))
    fun kmaKindName(k: String?): String {
        val L = I18n.lang(); val s = k ?: ""
        if (L == "ko") return s
        val m = Regex("^(.*?)(주의보|경보|예비)$").find(s)
        val b = KMA_KIND[if (m != null) m.groupValues[1] else s]; val lv = if (m != null) KMA_LEVEL[m.groupValues[2]] else null
        if (b == null) return t(s)
        if (lv == null) return b[L] ?: s
        if (L == "ja") return b["ja"] + lv["ja"]
        if (L == "ru") return b["ru"] + " — " + lv["ru"]
        return b["en"] + " " + lv["en"]
    }
    private val KMA_SEA = mapOf("서해" to m3("Yellow Sea", "Жёлтое море", "黄海"), "남해" to m3("South Sea", "Южное море", "南海"),
        "동해" to m3("Sea of Japan", "Японское море", "日本海"))
    private val KMA_PART = mapOf("북부" to m3("northern", "северная часть", "北部"), "중부" to m3("central", "центральная часть", "中部"),
        "남부" to m3("southern", "южная часть", "南部"), "서부" to m3("western", "западная часть", "西部"), "동부" to m3("eastern", "восточная часть", "東部"))
    private val KMA_SIDE = mapOf("북쪽" to m3("north", "северная сторона", "北側"), "남쪽" to m3("south", "южная сторона", "南側"),
        "서쪽" to m3("west", "западная сторона", "西側"), "동쪽" to m3("east", "восточная сторона", "東側"),
        "남서쪽" to m3("southwest", "юго-западная сторона", "南西側"), "남동쪽" to m3("southeast", "юго-восточная сторона", "南東側"))
    private val KMA_IO = mapOf("안쪽" to m3("inner", "ближние", "内側"), "바깥" to m3("outer", "дальние", "外側"))
    private val KMA_WATER = mapOf("먼바다" to m3("offshore waters", "воды открытого моря", "沖合"), "앞바다" to m3("coastal waters", "прибрежные воды", "沿岸"))
    private val KMA_LAND = mapOf("인천·경기" to "경기·인천", "제주도" to "제주")
    fun kmaZoneName(reg: String?): String {
        val L = I18n.lang(); val s = reg ?: ""
        if (L == "ko" || s.isEmpty()) return s
        fun land(w: String): String {
            var k = w.replace(Regex("(특별자치도|특별자치시|광역시|특별시)$"), "")
            k = KMA_LAND[k] ?: k
            val v = t(k); if (v != k) return v
            return Names.nameSound(k.replace(Regex("(시|군)$"), ""), L)
        }
        val m = Regex("^(.*?)(먼바다|앞바다)$").find(s)
            ?: return s.split(Regex("[.·,]")).map { it.trim() }.filter { it.isNotEmpty() }.map { land(it) }.joinToString(if (L == "ja") "・" else " · ")
        var rest = m.groupValues[1]; val water = KMA_WATER[m.groupValues[2]]!![L]!!
        var sea = ""; var place = ""; val part = ArrayList<String>(); var side = ""; var io = ""
        fun eat(tbl: Map<String, Map<String, String>>): String {
            for (k in tbl.keys.sortedByDescending { it.length }) if (rest.startsWith(k)) { rest = rest.substring(k.length); return tbl[k]!![L]!! }
            return ""
        }
        val sea0 = eat(KMA_SEA)
        if (sea0.isNotEmpty()) sea = sea0
        else Regex("^(.+?)(?=북부|중부|남부|서부|동부|서해|남해|동해|북쪽|남쪽|서쪽|동쪽|남서쪽|남동쪽|안쪽|바깥|$)").find(rest)?.let { pm ->
            place = land(pm.groupValues[1].replace(Regex("·$"), "")); rest = rest.substring(pm.groupValues[1].length)
        }
        for (i in 0 until 4) {
            if (rest.isEmpty()) break
            val p = eat(KMA_PART); if (p.isNotEmpty()) { part.add(p); continue }
            val se = eat(KMA_SEA); if (se.isNotEmpty()) { if (sea.isEmpty()) sea = se; continue }
            val sd = eat(KMA_SIDE); if (sd.isNotEmpty()) { side = sd; continue }
            val o = eat(KMA_IO); if (o.isNotEmpty()) { io = o; continue }
            break
        }
        if (rest.isNotEmpty()) return s      // 모르는 조각이 남으면 짓지 않고 원래 이름 그대로
        if (part.size == 2) {
            val en = mapOf("northern" to "north", "southern" to "south", "western" to "west", "eastern" to "east", "central" to "central")
            val ru = mapOf("северная часть" to "северо", "южная часть" to "юго", "западная часть" to "западная", "восточная часть" to "восточная", "центральная часть" to "центральная")
            val a = part[0]; val b = part[1]; part.clear()
            when (L) {
                "en" -> part.add(en[a] + b)
                "ru" -> part.add(ru[a] + "-" + b.replace(" часть", "") + " часть")
                "ja" -> part.add(a.replace("部", "") + b)
                else -> { part.add(a); part.add(b) }
            }
        }
        if (L == "ja") return (listOf(place, sea) + part + listOf(side, io)).filter { it.isNotEmpty() }.joinToString("") + water
        if (L == "ru") {
            val head = listOf(place, sea).filter { it.isNotEmpty() }.joinToString(", ")
            return (listOf(head) + part + listOf(side, (if (io.isNotEmpty()) "$io " else "") + water)).filter { it.isNotEmpty() }.joinToString(", ")
        }
        val head = listOf(place, sea).filter { it.isNotEmpty() }.joinToString(" ")
        val mid = listOf(if (part.isNotEmpty()) part[0] + " part" else "", if (side.isNotEmpty()) "$side side" else "").filter { it.isNotEmpty() }.joinToString(", ")
        return listOf(head, mid, (if (io.isNotEmpty()) "$io " else "") + water).filter { it.isNotEmpty() }.joinToString(", ")
    }
    // 같은 종류는 한 줄로 묶는다
    fun warnLines(zones: List<JsonObject>): List<String> {
        val m = LinkedHashMap<String, MutableList<String>>()
        zones.forEach { z -> val a = m.getOrPut(z.s("kind") ?: "") { ArrayList() }; val r = z.s("reg") ?: ""; if (r !in a) a.add(r) }
        return m.map { (k, v) -> kmaKindName(k) + ": " + v.joinToString(if (I18n.lang() == "ja") "、" else "; ") { kmaZoneName(it) } }
    }
    data class MyW(val active: List<String>, val land: List<String> = emptyList(), val summary: String = "", val region: String = "", val note: String = "", val unread: Boolean = false)
    fun myWarnings(boat: JsonObject?): MyW? {
        val wx = kr.value?.get("wx") as? JsonObject ?: return null
        val zArr = wx["zones"] as? JsonArray
        if (zArr == null) return MyW((wx["active"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull } ?: emptyList(), summary = wx.s("summary") ?: "")
        val zones = zArr.mapNotNull { it as? JsonObject }
        val region = boatRegion(boat)
        val re = SEA_ZONE[region]
        // 한국 해역 밖에 있는 배에 한국 특보를 보여 주지 않는다 (옛 앱 4.97)
        if (re == null && boatOutsideKR(boat))
            return MyW(emptyList(), summary = t("이 지역에서는 해상 특보를 사용할 수 없습니다"), note = t("해당 국가의 기상 기관에서 확인해 주세요"))
        // 배 자리를 모르면 전국을 보여 준다
        if (re == null)
            return MyW(warnLines(zones).take(6), summary = if (zones.isNotEmpty()) "" else t("발효 중인 해상 특보 없음"),
                note = t("배 위치를 알 수 없어 전국 특보를 표시합니다. 메뉴 › 계류장 › 기본정보에서 홈포트를 지정해 주세요"))
        val mine = zones.filter { re.containsMatchIn(it.s("reg") ?: "") }
        // 육상 특보도 같이 본다 (2026-09-04) — 해상과 한 줄로 섞지 않는다
        val land = ((wx["land"] as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()).filter { re.containsMatchIn(it.s("reg") ?: "") }
        if (mine.isNotEmpty() || land.isNotEmpty()) return MyW(warnLines(mine), warnLines(land), region = region)
        // 못 읽은 것을 「없음」 이라고 하지 않는다 (2026-09-04)
        if (zones.any { !Regex("[가-힣]").containsMatchIn(it.s("reg") ?: "") })
            return MyW(emptyList(), region = region, note = t("기상청 실시간 확인"), summary = t("특보 정보를 제대로 불러오지 못했습니다. 기상청에서 확인해 주세요"), unread = true)
        return MyW(emptyList(), region = region,
            summary = if (zones.isNotEmpty()) tsub("{r} 해역은 특보 없음 · 다른 해역 {n}구역 발효 중", mapOf("r" to t(region), "n" to zones.size)) else t("발효 중인 해상 특보 없음"))
    }

    // ══ 일본 해상경보 (옛 앱 inRing · seaAt · seaMine · JMA_SEA · JMA_KIND · jwMineZones · jwKeyOf · seaHere) ══
    private fun inRing(lon: Double, lat: Double, ring: JsonArray): Boolean {
        var inside = false; var j = ring.size - 1
        for (i in ring.indices) {
            val pi = ring[i] as? JsonArray; val pj = ring[j] as? JsonArray
            if (pi != null && pj != null) {
                val xi = pi[0].jsonPrimitive.double; val yi = pi[1].jsonPrimitive.double; val xj = pj[0].jsonPrimitive.double; val yj = pj[1].jsonPrimitive.double
                val d = (yj - yi).let { if (it == 0.0) 1e-12 else it }
                if (((yi > lat) != (yj > lat)) && (lon < (xj - xi) * (lat - yi) / d + xi)) inside = !inside
            }
            j = i
        }
        return inside
    }
    fun seaAt(lat: Double?, lon: Double?): JsonObject? {
        val areas = seaJP.value?.get("areas") as? JsonArray ?: return null
        if (lat == null || lon == null || !lat.isFinite() || !lon.isFinite()) return null
        var box: JsonObject? = null; var boxSize = Double.POSITIVE_INFINITY
        for (e in areas) {
            val a = e as? JsonObject ?: continue
            val b = (a["box"] as? JsonArray)?.map { it.jsonPrimitive.double } ?: continue
            val rings = a["rings"] as? JsonArray ?: continue
            if (lat < b[0] || lat > b[2] || lon < b[1] || lon > b[3]) continue
            if (rings.any { r -> (r as? JsonArray)?.let { inRing(lon, lat, it) } == true }) return a
            val size = (b[2] - b[0]) * (b[3] - b[1])
            if (size < boxSize) { boxSize = size; box = a }
        }
        return box
    }
    fun seaMine(boat: JsonObject?): JsonObject? {
        val la = boat?.n("lat") ?: return null; val lo = boat.n("lon") ?: return null
        if (!boatOutsideKR(boat)) return null
        return seaAt(la, lo)
    }
    val JMA_SEA = mapOf(
        "日本海北部及びオホーツク海南部" to "동해 북부 및 오호츠크해 남부", "サハリン東方海上" to "사할린 동쪽 해상", "サハリン西方海上" to "사할린 서쪽 해상",
        "網走沖" to "아바시리 앞바다", "宗谷海峡" to "소야 해협", "北海道西方海上" to "홋카이도 서쪽 해상", "北海道南方及び東方海上" to "홋카이도 남쪽 및 동쪽 해상",
        "北海道東方海上" to "홋카이도 동쪽 해상", "釧路沖" to "구시로 앞바다", "日高沖" to "히다카 앞바다", "津軽海峡" to "쓰가루 해협",
        "檜山津軽沖" to "히야마·쓰가루 앞바다", "三陸沖" to "산리쿠 앞바다", "三陸沖東部" to "산리쿠 앞바다 동부", "三陸沖西部" to "산리쿠 앞바다 서부",
        "関東海域" to "간토 해역", "関東海域北部" to "간토 해역 북부", "関東海域南部" to "간토 해역 남부", "日本海中部" to "동해 중부",
        "沿海州南部沖" to "연해주 남부 앞바다", "秋田沖" to "아키타 앞바다", "佐渡沖" to "사도 앞바다", "能登沖" to "노토 앞바다",
        "東海海域" to "도카이 해역", "東海海域東部" to "도카이 해역 동부", "東海海域西部" to "도카이 해역 서부", "東海海域南部" to "도카이 해역 남부",
        "四国沖及び瀬戸内海" to "시코쿠 앞바다 및 세토 내해", "瀬戸内海" to "세토 내해", "四国沖北部" to "시코쿠 앞바다 북부", "四国沖南部" to "시코쿠 앞바다 남부",
        "日本海西部" to "동해 서부", "日本海北西部" to "동해 북서부", "山陰沖東部及び若狭湾付近" to "산인 앞바다 동부 및 와카사만 부근", "山陰沖西部" to "산인 앞바다 서부",
        "対馬海峡" to "쓰시마 해협", "九州西方海上" to "규슈 서쪽 해상", "済州島西海上" to "제주도 서쪽 해상", "長崎西海上" to "나가사키 서쪽 해상",
        "女島南西海上" to "메시마 남서쪽 해상", "九州南方海上及び日向灘" to "규슈 남쪽 해상 및 휴가나다", "日向灘" to "휴가나다", "鹿児島海域" to "가고시마 해역",
        "奄美海域" to "아마미 해역", "沖縄海域" to "오키나와 해역", "東シナ海南部" to "오키나와 서쪽 해상", "沖縄東方海上" to "오키나와 동쪽 해상", "沖縄南方海上" to "오키나와 남쪽 해상")
    data class JK(val ko: String, val en: String, val sym: String, val how: String)
    val JMA_KIND = mapOf(
        "海上台風警報" to JK("태풍", "TYPHOON WARNING", "TW", "최대풍속 64노트 이상"),
        "海上暴風警報" to JK("폭풍", "STORM WARNING", "SW", "최대풍속 48노트 이상"),
        "海上強風警報" to JK("강풍", "GALE WARNING", "GW", "최대풍속 34~47노트"),
        "海上風警報" to JK("바람", "WIND WARNING", "W", "최대풍속 28~33노트"),
        "海上濃霧警報" to JK("짙은 안개", "FOG WARNING", "FOG", "시정 0.3해리(약 500m) 이하 · 세토 내해는 0.5해리(약 1km) 이하"),
        "海上着氷警報" to JK("착빙", "ICING WARNING", "ICING", ""),
        "海上うねり警報" to JK("너울", "SWELL WARNING", "SWELL", ""))
    // 옛 앱은 String(x) === String(y) 로 견준다 — 없는 값은 "undefined" 로 같아진다. 그대로 둔다.
    private fun js(e: JsonElement?): String = when (e) { null -> "undefined"; is JsonNull -> "null"; is JsonPrimitive -> e.content; else -> e.toString() }
    fun jwMineZones(w: JsonObject?, area: JsonObject?): List<JsonObject> {
        if (w == null || !w.b("ok") || area == null) return emptyList()
        val zones = w["zones"] as? JsonArray ?: return emptyList()
        return zones.mapNotNull { it as? JsonObject }.filter { z ->
            js(z["regCode"]) == js(area["c"]) || (area.s("p")?.isNotEmpty() == true && js(z["regCode"]) == js(area["p"])) ||
                z.s("reg") == area.s("n") || (area.s("pn")?.isNotEmpty() == true && z.s("reg") == area.s("pn"))
        }
    }
    fun jwKeyOf(w: JsonObject?, boat: JsonObject?): String {
        val area = seaMine(boat) ?: return ""
        return jwMineZones(w, area).map { (it.s("kind") ?: "") + "@" + (it.s("reg") ?: "") }.sorted().joinToString("|")
    }
    fun jwSeaName(jp: String?): String = JMA_SEA[jp]?.let { t(it) } ?: (jp ?: "")
    data class Here(val area: JsonObject, val byWx: Boolean)
    fun seaHere(lat: Double?, lon: Double?, boat: JsonObject?): Here? {
        if (lat != null && lon != null) seaAt(lat, lon)?.let { return Here(it, true) }
        return seaMine(boat)?.let { Here(it, false) }
    }

    // ══ 먼바다 경보 METAREA XI (옛 앱 mwFor · mwKindName · wxSpotFarSea) ══
    private data class Pack(val k: String, val boxes: List<DoubleArray>)
    private val SPOT_PACKS = listOf(
        Pack("jp", listOf(doubleArrayOf(30.0, 129.2, 46.0, 146.5), doubleArrayOf(24.0, 122.0, 30.0, 131.5))),
        Pack("kr", listOf(doubleArrayOf(33.0, 124.5, 38.7, 131.2))),
        Pack("ru", listOf(doubleArrayOf(42.2, 130.6, 51.5, 141.5), doubleArrayOf(45.8, 141.5, 54.5, 144.9))))
    fun spotPackIn(k: String, la: Double?, lo: Double?): Boolean {
        if (la == null || lo == null || !la.isFinite() || !lo.isFinite()) return false
        return SPOT_PACKS.firstOrNull { it.k == k }?.boxes?.any { b -> la >= b[0] && la <= b[2] && lo >= b[1] && lo <= b[3] } == true
    }
    fun farSea(la: Double?, lo: Double?): Boolean {
        if (la == null || lo == null) return false
        if (spotPackIn("ru", la, lo)) return true
        return !spotPackIn("kr", la, lo) && !spotPackIn("jp", la, lo)
    }
    private fun inPoly(lat: Double, lon: Double, pts: JsonArray): Boolean {
        var inside = false; var j = pts.size - 1
        for (i in pts.indices) {
            val a = pts[i].jsonArray; val b = pts[j].jsonArray
            val yi = a[0].jsonPrimitive.double; val xi = a[1].jsonPrimitive.double; val yj = b[0].jsonPrimitive.double; val xj = b[1].jsonPrimitive.double
            val d = (yj - yi).let { if (it == 0.0) 1e-12 else it }
            if (((yi > lat) != (yj > lat)) && (lon < (xj - xi) * (lat - yi) / d + xi)) inside = !inside
            j = i
        }
        return inside
    }
    fun mwFor(lat: Double, lon: Double): List<JsonObject> {
        val W = mw.value ?: return emptyList()
        val ws = W["warnings"] as? JsonArray ?: return emptyList()
        if (!lat.isFinite() || !lon.isFinite()) return emptyList()
        val box = W["areas"] as? JsonObject ?: JsonObject(emptyMap())
        return ws.mapNotNull { it as? JsonObject }.filter { w -> runCatching {
            if ((w["circles"] as? JsonArray)?.any { c -> val a = c.jsonArray.map { it.jsonPrimitive.double }; Wx.hav(lat, lon, a[0], a[1]) / 1.852 <= a[2] } == true) return@runCatching true
            val poly = w["poly"] as? JsonArray
            if (poly != null && poly.size >= 3 && inPoly(lat, lon, poly)) return@runCatching true
            if ((w["areas"] as? JsonArray)?.any { n -> val b = (box[n.jsonPrimitive.content] as? JsonArray)?.map { it.jsonPrimitive.double }
                    b != null && lat >= b[0] && lat <= b[2] && lon >= b[1] && lon <= b[3] } == true) return@runCatching true
            false
        }.getOrDefault(false) }
    }
    fun mwKindName(w: JsonObject): String {
        val k = w.s("kind") ?: ""; val x = w.s("text") ?: ""
        if ("TYPHOON" in k) return t("태풍 경보")
        if ("STORM" in k) return t("폭풍 경보")
        if ("GALE" in k) return t("강풍 경보")
        if ("DENSE FOG" in k || "DENSE FOG" in x) return t("짙은 안개 경보")
        return t("해상 경보")
    }

    // ══ 특보가 바뀌었는지 보는 셈 — 한 곳에만 둔다 (옛 앱 wxKeyOf) ══
    fun wxKeyOf(k: JsonObject?, boat: JsonObject?): String {
        if (seaMine(boat) != null) return "jp:" + jwKeyOf(jw.value, boat)
        val wx = k?.get("wx") as? JsonObject ?: return ""
        val zArr = wx["zones"] as? JsonArray
        if (zArr != null) {
            val re = SEA_ZONE[boatRegion(boat)]
            val z = zArr.mapNotNull { it as? JsonObject }.let { l -> if (re != null) l.filter { re.containsMatchIn(it.s("reg") ?: "") } else l }
            return z.map { (it.s("kind") ?: "") + "@" + (it.s("reg") ?: "") }.sorted().joinToString("|")
        }
        return (wx["active"] as? JsonArray)?.joinToString("|") { (it as? JsonPrimitive)?.contentOrNull ?: "" } ?: ""
    }

    // ══ 본 표시 (옛 앱 lastSeen · markSeen · markWxSeen · newsSeenAt · newsMarkAt · newsIsNew) ══
    fun lastSeen(): JsonObject = runCatching { Json.parse(prefs().getString("bt_seen", "{}")!!).jsonObject }.getOrDefault(JsonObject(emptyMap()))
    fun markSeen(boat: JsonObject?) {
        val s = lastSeen()
        val o = buildJsonObject {
            put("news", news.value?.s("updated") ?: s.s("news") ?: "")
            put("kr", kr.value?.s("updated") ?: s.s("kr") ?: "")
            put("wxKey", wxKeyOf(kr.value, boat).ifEmpty { s.s("wxKey") ?: "" })
        }
        prefs().edit().putString("bt_seen", Json.str(o)).apply()
    }
    fun markWxSeen(boat: JsonObject?) {
        val s = lastSeen()
        prefs().edit().putString("bt_seen", Json.str(JsonObject(s + ("wxKey" to JsonPrimitive(wxKeyOf(kr.value, boat)))))).apply()
        wxOn.value = false
    }
    fun newsSeenAt(): String = prefs().getString("bt_newsat", "") ?: ""
    fun newsMarkAt() = prefs().edit().putString("bt_newsat", isoNow()).apply()
    // 옛 앱 new Date().toISOString() 과 같은 꼴 (밀리초 · Z)
    fun isoNow(): String = java.time.format.DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(java.time.ZoneOffset.UTC).format(java.time.Instant.now())
    fun isNew(n: JsonObject, at: String): Boolean = at.isNotEmpty() && (n.s("date") ?: "") > at
    var newsSub: String
        get() = prefs().getString("bt_newssub", null) ?: if (I18n.lang() != "ko") "ww" else "kr"
        set(v) { prefs().edit().putString("bt_newssub", v).apply() }

    // 앱을 켤 때 새 소식 · 특보를 본다 (옛 앱 checkNewsBadge)
    suspend fun checkBadge(boat: JsonObject?) = withContext(Dispatchers.IO) {
        runCatching {
            val seen = lastSeen(); var f = false; var w = false
            if (boatOutsideKR(boat)) runCatching { loadSeaJP(); if (seaMine(boat) != null) loadJW(true) }
            (get(DATA_BASE + "kr.json?v=" + System.currentTimeMillis()).second as? JsonObject)?.let { k ->
                if (k.s("updated") != null && k.s("updated") != seen.s("kr")) f = true
                val key = wxKeyOf(k, boat)
                if (key.isNotEmpty() && key != (seen.s("wxKey") ?: "")) w = true
            }
            (get(DATA_BASE + "news.json?v=" + System.currentTimeMillis()).second as? JsonObject)?.let { n ->
                if (n.s("updated") != null && n.s("updated") != seen.s("news")) f = true
            }
            fresh.value = f; wxOn.value = w
        }
    }

    // 소식 분야 이름 (옛 앱 NEWS_CAT_KEY · newsCatName)
    private val NEWS_CAT_KEY = mapOf("안전" to "안전@@뉴스", "규정" to "규정@@뉴스", "산업" to "산업@@뉴스", "항만" to "항만@@뉴스", "기상" to "기상@@뉴스",
        "레이스" to "레이스@@뉴스", "항해술" to "항해술@@뉴스", "장비" to "장비@@뉴스", "사고" to "사고@@뉴스", "기타" to "기타@@뉴스")
    fun catName(c: String?): String { val k = c ?: ""; return t(NEWS_CAT_KEY[k] ?: k) }
    // 해외 소식은 모아 올 때 한국어 제목(t_ko)이 함께 붙는다 (옛 앱 newsTitle · newsSum)
    fun title(n: JsonObject) = (if (I18n.lang() == "ko") (n.s("t_ko")?.ifEmpty { null } ?: n.s("title")) else (n.s("title")?.ifEmpty { null } ?: n.s("t_ko"))) ?: ""
    fun sum(n: JsonObject): String {
        if (I18n.lang() == "ko") return (n.s("s_ko")?.ifEmpty { null } ?: n.s("summary")) ?: ""
        n.s("summary")?.takeIf { it.isNotEmpty() }?.let { return it }
        // ★★★ 옛 5.69 — 해외 기사 요약은 한국어(s_ko)로만 만든다. 영·일·러 화면에서 옮길 길이 없으면(로그인 전이고
        //   옮겨 둔 것도 없으면) 한국어 요약을 내보이지 않는다 — 못 읽는 글 대신 제목만. 번역이 되면 요약도 나온다
        val k = n.s("s_ko") ?: ""
        if (k.isEmpty()) return ""
        val got = Tr.newsGotNow()[k]
        return if ((!got.isNullOrEmpty() && got != k) || Me.uid().isNotEmpty()) k else ""
    }
    // 첫 칸 이름 — 보는 사람 말이 곧 그 나라다 (옛 앱 NEWS_HOME)
    private val NEWS_HOME = mapOf("ko" to "대한민국 소식", "ja" to "일본 소식", "ru" to "러시아 소식", "en" to "영어권 소식")
    fun homeName() = t(NEWS_HOME[I18n.lang()] ?: "대한민국 소식")

    // ══ 연재 묶기 (옛 앱 seriesName · seriesGroups · seriesMine · seriesBody) ══
    fun seriesName(x: JsonObject?) = (x?.s("sname") ?: "").trim()
    data class SG(val name: String, val items: List<JsonObject>, val last: String)
    fun seriesGroups(rows: List<JsonObject>): List<SG> {
        val by = LinkedHashMap<String, MutableList<JsonObject>>()
        rows.forEach { by.getOrPut(seriesName(it)) { ArrayList() }.add(it) }
        val out = by.map { (name, items0) ->
            val items = items0.sortedWith(compareBy<JsonObject> { it.n("no") ?: it.s("no")?.toDoubleOrNull() ?: 0.0 }.thenBy { it.s("date") ?: "" })
            var last = ""; items.forEach { val d = it.s("ts")?.ifEmpty { null } ?: it.s("date") ?: ""; if (d > last) last = d }
            SG(name, items, last)
        }
        return out.sortedWith { a, b ->
            if (a.name.isEmpty() != b.name.isEmpty()) (if (a.name.isNotEmpty()) -1 else 1) else b.last.compareTo(a.last)
        }
    }
    fun seriesMine(x: JsonObject): Boolean {
        (x["mine"] as? JsonPrimitive)?.booleanOrNull?.let { return it }
        return (x.s("link") ?: "").trim().isEmpty()
    }
    fun seriesBody(x: JsonObject): List<JsonObject> {
        val bl = (x["blocks"] as? JsonArray)?.mapNotNull { it as? JsonObject }
        if (!bl.isNullOrEmpty()) return bl
        val s = x.s("body") ?: ""
        return if (s.isNotEmpty()) listOf(buildJsonObject { put("t", "text"); put("v", s) }) else emptyList()
    }
    // ── 연재 올리기 · 고치기 · 지우기 (옛 앱 window.__series.put · del · canEditSeries · canDelSeries · seriesNames)
    // 고치기는 쓴 사람 본인(연재 권한)만. 지우기는 본인 말고 '글 삭제' 운영자도 된다 —
    //   연재자와 연락이 끊긴 채 저작권 문제가 생기면 손댈 사람이 있어야 한다.
    fun canEditSeries(x: JsonObject?): Boolean {
        val u = Me.uid()
        return x != null && u.isNotEmpty() && x.s("by") == u && isAdmin("series")
    }
    fun canDelSeries(x: JsonObject?) = canEditSeries(x) || isAdmin("postDel")
    // 이미 있는 연재 이름 — 손으로 다시 적으면 한 글자만 달라도 딴 묶음이 되어 흩어진다
    fun seriesNames(rows: List<JsonObject>): List<String> = rows.map { seriesName(it) }.filter { it.isNotEmpty() }.distinct()
    @Suppress("UNCHECKED_CAST")
    suspend fun seriesPut(body: JsonObject) {
        FirebaseFirestore.getInstance().collection("series").document(body.s("id") ?: "").set(Json.toFs(Txt.fsSafe(body)) as Map<String, Any?>).await()
    }
    suspend fun seriesDel(id: String) { FirebaseFirestore.getInstance().collection("series").document(id).delete().await() }
    fun seriesAsked(): String = prefs().getString("bt_seriesreq", "") ?: ""
    fun setSeriesAsked() = prefs().edit().putString("bt_seriesreq", isoNow()).apply()

    // 옛 supportInfo 의 navigator.onLine ? '온라인' : '오프라인'
    private fun netOn(): Boolean = runCatching {
        @Suppress("DEPRECATION")
        (app.getSystemService(android.content.Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager).activeNetworkInfo?.isConnected == true
    }.getOrDefault(true)

    // ══ 고객센터로 보내기 (옛 앱 sendSupport · supportInfo) — 고객센터 화면(SupportUi)과 연재자 신청이 이 길을 쓴다 ══
    // 옛 SUPPORT_KINDS — 고객센터 화면에서 고르는 것은 앞의 넷(SUPPORT_ASK). 연재 · 메일은 접수함에서 이름만 쓴다
    val SUPPORT_KINDS = listOf(Talk.K("bug", "오류 신고", "앱이 이상하게 동작합니다"), Talk.K("idea", "건의", "이런 것이 있으면 좋겠습니다"),
        Talk.K("ask", "질문하기", "사용법을 모르겠습니다"), Talk.K("etc", "그 밖", "기타"),
        Talk.K("series", "연재자 신청", "연재하고 싶습니다"), Talk.K("mail", "메일", "메일로 온 이야기"))
    val SUPPORT_ASK = SUPPORT_KINDS.filter { it.v != "series" && it.v != "mail" }
    const val SUPPORT_MAIL = "help@baetnil.com"

    // 옛 supportInfo — 기기 정보는 사람이 적게 하지 않고 앱이 붙인다
    fun supportInfo(where: String): String {
        val dm = app.resources.displayMetrics
        return listOf("앱 " + BuildConfig.VERSION_NAME, "화면 " + Math.round(dm.widthPixels / dm.density) + "×" + Math.round(dm.heightPixels / dm.density),
            "보던 곳 $where", if (netOn()) "온라인" else "오프라인",
            Photos.oldN.takeIf { it > 0 }?.let { "옛사진 $it" },      // ★ 4.137 옛 oldPhotoCount — 없으면 안 적는다
            "Android " + android.os.Build.VERSION.RELEASE + " · " + android.os.Build.MODEL).filterNotNull().joinToString(" · ")
    }

    // 옛 sendSupport — 보냈으면 null, 앱으로 보낼 수 없으면(로그인 전) "", 실패하면 그 까닭
    suspend fun supportSend(kind: String, text: String, where: String): String? {
        val u = runCatching { FirebaseAuth.getInstance().currentUser }.getOrNull() ?: return ""
        val body = text.trim(); if (body.isEmpty()) return ""
        val id = "sp" + java.lang.Long.toString(System.currentTimeMillis(), 36) + (1..4).map { "0123456789abcdefghijklmnopqrstuvwxyz".random() }.joinToString("")
        val doc = mapOf("id" to id, "kind" to kind.ifEmpty { "etc" }, "text" to body, "info" to supportInfo(where), "by" to u.uid,
            "byName" to MyName.get(), "email" to (u.email ?: ""), "ts" to isoNow(), "done" to false)
        return try { FirebaseFirestore.getInstance().collection("support").document(id).set(doc).await(); null }
        catch (e: kotlinx.coroutines.CancellationException) { throw e }
        catch (e: Exception) { e.message ?: e.toString() }
    }
    suspend fun sendSupport(kind: String, text: String, where: String): Boolean = supportSend(kind, text, where) == null

    // 옛 supportMail — 제목에 [뱃일] 을 붙여 받는 쪽에서 자동으로 걸러 담을 수 있게 한다
    fun supportMailUri(kind: String, text: String, where: String): android.net.Uri {
        val k = SUPPORT_KINDS.firstOrNull { it.v == kind }?.name?.let { t(it) } ?: t("문의")
        val em = runCatching { FirebaseAuth.getInstance().currentUser?.email }.getOrNull()
        val body = listOf(text, "", "─────────────", supportInfo(where), if (!em.isNullOrEmpty()) "계정 $em" else "로그인 안 함").joinToString("\n")
        return android.net.Uri.parse("mailto:" + SUPPORT_MAIL + "?subject=" + android.net.Uri.encode("[뱃일] " + k) + "&body=" + android.net.Uri.encode(body))
    }
}
