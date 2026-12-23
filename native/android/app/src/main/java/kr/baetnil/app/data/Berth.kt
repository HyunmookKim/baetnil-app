package kr.baetnil.app.data

import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.Query
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.t
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

/*
 * ★ 커뮤니티 › 정박지 (사람들이 올린 곳 + 앱에 든 관 자료 + 나라별 꾸러미) — 옛 앱 그대로 (index.html 40085~41850 · 49370~49530 · 51644 · 53587 · 53783)
 *   SPOT_KINDS · SPOT_DIRS · SPOT_DIR_KO · SPOT_BOTTOM · SPOT_FAC · SPOT_SEED_FROM · spotNoteLine · spotNoteRest · spotNmRow ·
 *   COUNTRIES · inBoxes · countryOf · countriesIn · SPOT_PACKS · spotPackLoadLocal · spotPackGet · spotPackSync · spotPackAll · seedSpotRow ·
 *   SPOT_SAME_M · spotNameKey · spotSameAs · spotsAll · herePos · spotNm · SPOT_HIDE_AT · BORDER · spotFromLine · spotKindNow ·
 *   spotKindName · spotUnsure · spotOverSeed · canDelSpot · canEditSpot · canPhotoSpot · canMoveSpot · spotShelterText · spotDepthText ·
 *   SPOT_MAP_MAX · spotThin · spotShowName · spotShowNote · spotMatch · REV_FIELDS · REV_LABEL · revPick · revDiff · revKeep ·
 *   kanaHan · jpRead · spotRegionName · tideAtPlace · lowTideDepth · window.__spots · window.__rev
 *   ★ 날씨 지점(Spots — bt_spots · bt_wxcur)과는 다른 것이다. 이름이 겹치지 않게 Berth 라고 부른다.
 */
object Berth {
    data class K(val v: String, val name: String, val sub: String)
    // ★ 무엇을 담을지 실제 서비스들을 보고 정했다 — 수심과 바닥, 어느 바람에 막히는가, 그리고 다녀온 사람의 한마디 (옛 앱 머리말)
    val KINDS = listOf(
        K("marina", "마리나", "계류장·요트 전용"),
        K("port", "항·부두", "어항·물양장·물때 접안"),
        K("break", "방파제", "방파제 안쪽 접안"),
        K("anchor", "묘박지", "앵커 내리는 위치"))
    // 8방위. '이 방향에서 바람이 불면 막힌 것이 없다' 를 고른다
    val DIRS = listOf("N", "NE", "E", "SE", "S", "SW", "W", "NW")
    val DIR_KO = mapOf("N" to "북", "NE" to "북동", "E" to "동", "SE" to "남동", "S" to "남", "SW" to "남서", "W" to "서", "NW" to "북서")
    val BOTTOM = listOf("뻘", "모래", "자갈", "바위", "해초", "섞임", "모름")
    data class F(val k: String, val name: String)
    val FAC = listOf(F("power", "전기"), F("water", "물"), F("fuel", "연료"), F("toilet", "화장실"),
        F("shower", "샤워"), F("crane", "크레인·상하가"), F("park", "주차"), F("shop", "가게"))
    const val SEED_FROM = "해양수산부 자료"
    const val HIDE_AT = 3          // 신고가 이만큼 쌓이면 목록에서 내린다
    const val SAME_M = 150         // 꾸러미의 한 자리가 앞의 것과 이만큼 가까우면 같은 곳으로 본다
    const val MAP_MAX = 300        // 지도에 한 번에 찍는 핀
    const val CMT_PH_MAX = 3       // 다녀온 이야기 하나에 붙이는 사진

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    /** 꾸러미가 새로 들어오면 화면이 다시 그린다 */
    val ver = MutableStateFlow(0)

    private fun JsonObject.with(m: Map<String, JsonElement>): JsonObject = JsonObject(this + m)
    private fun bool(e: JsonElement?): Boolean = (e as? JsonPrimitive)?.booleanOrNull == true

    // ══ 나라 (옛 앱 COUNTRIES · inBoxes · countryOf · countriesIn) — 재는 곳은 countryOf 하나다
    data class Cn(val k: String, val name: String, val boxes: List<DoubleArray>)
    val COUNTRIES = listOf(
        Cn("kr", "대한민국", listOf(doubleArrayOf(33.0, 124.5, 38.7, 129.6))),
        Cn("jp", "일본", listOf(doubleArrayOf(30.0, 129.2, 46.0, 146.5), doubleArrayOf(24.0, 122.0, 30.0, 131.5))),
        Cn("ru", "러시아", listOf(doubleArrayOf(42.20, 130.60, 45.20, 136.20), doubleArrayOf(45.20, 136.20, 51.50, 141.50),
            doubleArrayOf(45.80, 141.50, 54.50, 144.90))))
    fun inBoxes(boxes: List<DoubleArray>, la: Double?, lo: Double?): Boolean {
        if (la == null || lo == null || !la.isFinite() || !lo.isFinite()) return false
        return boxes.any { b -> la >= b[0] && la <= b[2] && lo >= b[1] && lo <= b[3] }
    }
    // 이 자리가 어느 나라인가. 모르면 빈 값 — 「전체」 에만 보인다
    fun countryOf(x: JsonObject?): String {
        if (x == null) return ""
        val cc = x.s("cc")
        if (cc != null && COUNTRIES.any { it.k == cc }) return cc            // ① 적혀 있으면 그대로
        return countryAt(x.n("lat"), x.n("lon"))                          // ② 좌표로
    }
    fun countryAt(la: Double?, lo: Double?): String = COUNTRIES.firstOrNull { inBoxes(it.boxes, la, lo) }?.k ?: ""
    // 지금 자료에 실제로 있는 나라만 띠에 올린다
    fun countriesIn(rows: List<JsonObject>): List<Cn> {
        val seen = rows.map { countryOf(it) }.filter { it.isNotEmpty() }.toSet()
        return COUNTRIES.filter { it.k in seen }
    }

    // ══ 나라별 정박지 꾸러미 (옛 앱 SPOT_PACKS · spotPackLoadLocal · spotPackGet · spotPackSync · spotPackAll)
    //   ★ 기기에 남겨 둔 것은 화면을 바로 띄우기 위한 것이다. 받아오기는 늘 한다(앱을 켤 때 한 번).
    //     받으면 갈아 끼운다. 못 받으면 남겨 둔 것을 그대로 쓴다 (바다에서 인터넷이 없다).
    data class Pk(val k: String, val cc: String, val name: String, val file: String, val lang: String, val boxes: List<DoubleArray>)
    val PACKS = listOf(
        Pk("jp", "jp", "일본", "spots-jp.json", "ja", listOf(doubleArrayOf(30.0, 129.2, 46.0, 146.5), doubleArrayOf(24.0, 122.0, 30.0, 131.5))),
        Pk("kr", "kr", "대한민국", "spots-kr.json", "ko", listOf(doubleArrayOf(33.0, 124.5, 38.7, 131.2))),
        Pk("ru", "ru", "러시아", "spots-ru.json", "ru", listOf(doubleArrayOf(42.2, 130.6, 51.5, 141.5), doubleArrayOf(45.8, 141.5, 54.5, 144.9))))
    private val packRows = HashMap<String, List<JsonObject>>()
    private val packFrom = HashMap<String, String>()
    private val packTried = HashSet<String>()
    // ★ 꾸러미는 수천 줄이라 설정(prefs)에 안 넣는다. 옛 앱 localStorage bt_spotpack_<k> 자리를 파일로 둔다
    private fun packFile(k: String) = File(I18n.app().filesDir, "bt_spotpack_$k.json")
    private fun loadLocal() {
        PACKS.forEach { pk ->
            if (packRows[pk.k] != null) return@forEach
            runCatching {
                val f = packFile(pk.k)
                if (!f.exists()) return@runCatching
                val j = Json.parse(f.readText()) as? JsonObject ?: return@runCatching
                val rows = (j["rows"] as? JsonArray)?.mapNotNull { it as? JsonObject } ?: return@runCatching
                packRows[pk.k] = rows
                j.s("from")?.takeIf { it.isNotEmpty() }?.let { packFrom[pk.k] = it }
            }
        }
    }
    private suspend fun packGet(pk: Pk) {
        if (!packTried.add(pk.k)) return               // 앱을 켤 때 한 번만 받는다
        val j = withContext(Dispatchers.IO) {
            runCatching {
                // 아직 자료가 없는 나라 — 조용히 넘어간다 · 옛 5.69 dataFetch (늦으면 깃허브 원본에서도)
                DataFetch.text(News.DATA_BASE + pk.file + "?v=" + System.currentTimeMillis()).second?.let { Json.parse(it) as? JsonObject }
            }.getOrNull()
        } ?: return
        val rows = (j["rows"] as? JsonArray)?.mapNotNull { it as? JsonObject } ?: return
        packRows[pk.k] = rows
        val from = j.s("from") ?: ""
        if (from.isNotEmpty()) packFrom[pk.k] = from
        withContext(Dispatchers.IO) {
            runCatching {
                packFile(pk.k).writeText(Json.str(buildJsonObject {
                    put("rows", JsonArray(rows))
                    put("from", from)
                }))
            }
        }
        ver.value++
    }
    // 화면을 열 때 부른다. 기다리지 않는다 — 한국 자료는 이미 있으니 화면은 바로 뜬다
    fun sync() {
        loadLocal()
        PACKS.forEach { pk -> scope.launch { packGet(pk) } }
    }
    private fun packAll(): List<JsonObject> = PACKS.flatMap { pk ->
        (packRows[pk.k] ?: emptyList()).map { x ->
            seedRow(x).with(mapOf("byName" to JsonPrimitive(packFrom[pk.k]?.ifEmpty { null } ?: pk.name), "cc" to JsonPrimitive(pk.cc)))
        }
    }
    // 앱에 든 관 자료 한 줄을 사람이 올린 것과 같은 모양으로 (옛 앱 seedSpotRow)
    fun seedRow(x: JsonObject): JsonObject {
        val fac = (x.s("f") ?: "").split(",").filter { it.isNotEmpty() }
        val v = x["v"]
        val ok = v == null || v is JsonNull || (v as? JsonPrimitive)?.doubleOrNull == 1.0
        return buildJsonObject {
            put("id", x["i"] ?: JsonNull)
            put("name", x["n"] ?: JsonNull)
            put("nm", x["nm"] ?: JsonNull)
            put("kind", x["k"] ?: JsonNull)
            put("lat", x["la"] ?: JsonNull)
            put("lon", x["lo"] ?: JsonNull)
            put("region", x["r"] ?: JsonNull)
            put("cc", x.s("cc")?.ifEmpty { null } ?: x.s("c")?.ifEmpty { null } ?: "kr")     // ★ 앱에 든 152곳은 우리나라 관 자료다
            put("ok", ok)
            put("fac", buildJsonObject { fac.forEach { put(it, true) } })
            put("note", x.s("t") ?: "")
            put("plan", Pub.truthy(x["p"]))
            put("seed", true)
            put("by", "")
            put("byName", SEED_FROM)
            put("ts", "")
            put("open", JsonArray(emptyList()))
            put("depth", "")
            put("lowTide", false)
            put("depthFrom", JsonNull)
            put("bottom", "")
            put("tideNote", "")
            put("fee", "")
            put("tel", "")
            put("photos", JsonArray(emptyList()))
            put("thumbs", JsonArray(emptyList()))
            put("likeN", 0)
            put("reports", JsonObject(emptyMap()))
            put("reportN", 0)
            put("hidden", false)
        }
    }
    private val SAME_TAIL = Regex("(마리나|요트하버|요트항|ヨットハーバー|マリーナ)$")
    fun nameKey(n: String?): String = (n ?: "").replace(Regex("[\\s·()（）]"), "").replace(SAME_TAIL, "")
    fun sameAs(a: JsonObject, list: List<JsonObject>): Boolean {
        val key = nameKey(a.s("name"))
        return list.any { b ->
            if (key.isNotEmpty() && key == nameKey(b.s("name"))) return@any true
            val la = a.n("lat")
            val lo = a.n("lon")
            val lb = b.n("lat")
            val ob = b.n("lon")
            if (la == null || lo == null || lb == null || ob == null) return@any false
            Wx.hav(la, lo, lb, ob) * 1000 <= SAME_M
        }
    }
    private var seedCache: List<JsonObject>? = null
    private fun seeds(): List<JsonObject> = seedCache ?: Seeds.spotSeed().also { seedCache = it }
    // 사람이 채운 것 → 관 자료(사람이 덮지 않은 것) → 꾸러미(앞과 겹치지 않는 것) (옛 앱 spotsAll)
    fun all(user: List<JsonObject>): List<JsonObject> {
        val have = user.map { it.s("id") ?: "" }.toMutableSet()
        val seed = seeds().filter { (it.s("i") ?: "") !in have }.map { seedRow(it) }
        seed.forEach { have.add(it.s("id") ?: "") }
        val front = user + seed
        val packs = packAll().filter { (it.s("id") ?: "") !in have }.filter { !sameAs(it, front) }
        return front + packs
    }
    // 배가 매인 자리, 없으면 날씨 보는 곳 (옛 앱 herePos)
    fun here(boat: JsonObject?): Pair<Double, Double>? {
        val la = boat?.n("lat")
        val lo = boat?.n("lon")
        if (la != null && lo != null) return la to lo
        val w = Spots.cur() ?: return null
        val wl = w.n("lat") ?: return null
        val wo = w.n("lon") ?: return null
        return wl to wo
    }
    // 해리 (옛 앱 spotNm)
    fun nm(s: JsonObject, here: Pair<Double, Double>?): Double? {
        val la = s.n("lat")
        val lo = s.n("lon")
        if (here == null || la == null || lo == null) return null
        return Wx.hav(here.first, here.second, la, lo) / 1.852
    }
    fun kindName(v: String?): String = KINDS.firstOrNull { it.v == v }?.let { t(it.name) } ?: t("정박지")
    fun isSeed(s: JsonObject?): Boolean = s != null && bool(s["seed"])
    fun isHidden(s: JsonObject?): Boolean = s != null && bool(s["hidden"])
    fun unsure(s: JsonObject?): Boolean = s != null && isSeed(s) && (s["ok"] as? JsonPrimitive)?.booleanOrNull == false
    // 사람이 관 자료 위에 덮어 쓴 것인가 — 지우면 관 자료로 돌아간다 (옛 앱 spotOverSeed)
    fun overSeed(s: JsonObject?): Boolean {
        if (s == null || isSeed(s)) return false
        val id = s.s("id") ?: ""
        if (seeds().any { it.s("i") == id }) return true
        return PACKS.any { pk -> (packRows[pk.k] ?: emptyList()).any { it.s("i") == id } }
    }
    // 이 자리가 든 꾸러미의 출처 (옛 앱 openSpot fromPk)
    fun fromOf(s: JsonObject): String {
        val id = s.s("id") ?: return ""
        val pk = PACKS.firstOrNull { p -> (packRows[p.k] ?: emptyList()).any { it.s("i") == id } } ?: return ""
        return packFrom[pk.k] ?: ""
    }
    // ★ 출처 표기 (ODbL). 지우지 마십시오 (옛 앱 spotFromLine)
    fun fromLines(cc: String): List<String> = PACKS.mapNotNull { pk ->
        if ((packRows[pk.k] ?: emptyList()).isEmpty()) return@mapNotNull null
        if (cc.isNotEmpty() && pk.cc != cc) return@mapNotNull null
        packFrom[pk.k]?.trim()?.ifEmpty { null }
    }

    // ── 누가 무엇을 (옛 앱 canDelSpot · canEditSpot · canPhotoSpot · canMoveSpot)
    fun canDel(s: JsonObject?): Boolean {
        if (s == null) return false
        val me = Me.uid()
        if (me.isNotEmpty() && s.s("by") == me) return true
        return News.isAdmin("postDel")
    }
    fun canEdit(@Suppress("UNUSED_PARAMETER") s: JsonObject?): Boolean = Me.uid().isNotEmpty()
    fun canPhoto(s: JsonObject?): Boolean = s == null || canDel(s)
    fun canMove(s: JsonObject?): Boolean {
        if (News.isAdmin("postDel")) return true
        if (s == null) return true                // 새로 올리는 것은 올리는 사람이 찍는다
        if (isSeed(s)) return false                // 관 자료 — 운영자만
        return (s.s("by") ?: "") == Me.uid().ifEmpty { "\u0000" }
    }

    fun opens(s: JsonObject?): List<String> = (s?.get("open") as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull } ?: emptyList()
    fun facs(s: JsonObject?): JsonObject = s?.get("fac") as? JsonObject ?: JsonObject(emptyMap())
    fun shelterText(s: JsonObject?): String {
        val open = opens(s)
        if (open.isEmpty()) return ""
        if (open.size >= 8) return t("사방이 트여 있습니다. 바람이 불면 위험합니다")
        return I18n.tsub("{dirs} 바람에 노출되어 있습니다", mapOf("dirs" to open.joinToString("·") { d -> DIR_KO[d]?.let { t(it) } ?: d }))
    }
    private fun numStr(e: JsonElement?): String? {
        val p = e as? JsonPrimitive ?: return null
        if (p is JsonNull) return null
        if (p.isString) return p.content
        return p.doubleOrNull?.let { Oth.jsNum(it) } ?: p.content
    }
    fun depthText(s: JsonObject?): String {
        val depth = numStr(s?.get("depth")) ?: ""
        if (s == null || depth.isEmpty()) return ""
        val f = s["depthFrom"] as? JsonObject
        val raw = numStr(f?.get("raw"))
        val tide = numStr(f?.get("tide"))
        if (f != null && raw != null && tide != null)
            return I18n.tsub("{d}m (저조위 기준 · 측정값 {r}m − 측정 시 조위 {t}m)", mapOf("d" to depth, "r" to raw, "t" to tide))
        return Oth.nU(depth, "m") + (if (bool(s["lowTide"])) " " + t("(저조위 기준)") else " " + t("(기준 미상, 물때를 확인하세요)"))
    }

    // ══ 네 말로 사람이 적어 둔 이름 · 설명 표 (옛 앱 SPOT_NM · SPOT_NOTE · spotNoteLine · spotNoteRest · spotNmRow)
    private fun li(): Int = when (I18n.lang()) {
        "en" -> 1
        "ru" -> 2
        "ja" -> 3
        else -> 0
    }
    fun noteLine(l: String?): String? {
        val r = Seeds.table("SPOT_NOTE")[(l ?: "").trim()] as? JsonArray ?: return null
        // ★ 5.46 — 표의 값이 빈 글자('')면 그 줄은 감춘다
        val v = r.getOrNull(li()) ?: return null
        return (v as? JsonPrimitive)?.contentOrNull
    }
    // 표에 없는 줄만 — 자동 번역으로 보낼 것은 이것뿐이다
    fun noteRest(s: JsonObject?): List<String> {
        val tbl = Seeds.table("SPOT_NOTE")
        return (s?.s("note") ?: "").split("\n").map { it.trim() }.filter { it.isNotEmpty() && !tbl.containsKey(it) }
    }
    fun nmRow(s: JsonObject?): List<String>? {
        if (s == null || !isSeed(s)) return null
        val cc = s.s("cc")?.ifEmpty { null } ?: countryOf(s)
        val r = Seeds.table("SPOT_NM")[cc + "|" + (s.s("name") ?: "")] as? JsonArray ?: return null
        return r.map { (it as? JsonPrimitive)?.contentOrNull ?: "" }
    }

    // ══ 가나 → 한글 (옛 앱 kataHira · KANA_모음 · 받침붙이기 · kanaHan · jpRead) — 국립국어원 표기를 따른다
    private val HAN_END = listOf("", "ㄱ", "ㄲ", "ㄳ", "ㄴ", "ㄵ", "ㄶ", "ㄷ", "ㄹ", "ㄺ", "ㄻ", "ㄼ", "ㄽ", "ㄾ", "ㄿ", "ㅀ", "ㅁ", "ㅂ", "ㅄ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ")
    private val VOWEL: Map<Char, Char> by lazy {
        val m = HashMap<Char, Char>()
        "あかさたなはまやらわがざだばぱ".forEach { m[it] = 'a' }
        "いきしちにひみりゐぎじぢびぴ".forEach { m[it] = 'i' }
        "うくすつぬふむゆるぐずづぶぷゔ".forEach { m[it] = 'u' }
        "えけせてねへめれゑげぜでべぺ".forEach { m[it] = 'e' }
        "おこそとのほもよろをごぞどぼぽ".forEach { m[it] = 'o' }
        mapOf('ゃ' to 'a', 'ゅ' to 'u', 'ょ' to 'o', 'ぁ' to 'a', 'ぃ' to 'i', 'ぅ' to 'u', 'ぇ' to 'e', 'ぉ' to 'o').forEach { (k, v) -> m[k] = v }
        m
    }
    private val VOWEL_CH = mapOf('あ' to 'a', 'い' to 'i', 'う' to 'u', 'え' to 'e', 'お' to 'o')
    private fun kataHira(s: String): String = s.map { c -> if (c in 'ァ'..'ヶ') (c.code - 0x60).toChar() else c }.joinToString("")
    private fun addEnd(g: String, end: String): String {
        val c = g.firstOrNull()?.code ?: return g
        if (c < 0xac00 || c > 0xd7a3) return g          // 한글이 아니면 그냥 둔다
        if ((c - 0xac00) % 28 != 0) return g             // 이미 받침이 있으면 안 건드린다
        val n = HAN_END.indexOf(end)
        return if (n > 0) (c + n).toChar().toString() + g.drop(1) else g
    }
    fun kanaHan(src: String?): String {
        val head = Seeds.table("KANA_어두")
        val mid = Seeds.table("KANA_어중")
        fun hv(k: String) = (head[k] as? JsonPrimitive)?.contentOrNull
        fun mv(k: String) = (mid[k] as? JsonPrimitive)?.contentOrNull
        val s = kataHira((src ?: "").trim())
        if (s.isEmpty()) return ""
        val out = ArrayList<String>()
        var i = 0
        var first = true
        var good = false
        var prevV: Char? = null
        while (i < s.length) {
            val ch = s[i]
            // 장모음은 안 적는다
            if (ch == 'ー' || ch == 'ｰ') {
                i++
                continue
            }
            if (ch == 'ん') {
                if (out.isNotEmpty()) out[out.size - 1] = addEnd(out.last(), "ㄴ")
                i++
                good = true
                continue
            }
            if (ch == 'っ') {
                if (out.isNotEmpty()) out[out.size - 1] = addEnd(out.last(), "ㅅ")
                i++
                good = true
                continue
            }
            if (ch == ' ' || ch == '・' || ch == '･') {
                out.add(" ")
                i++
                first = true
                continue
            }
            val vc = VOWEL_CH[ch]
            if (vc != null && out.isNotEmpty() && good) {
                if (vc == prevV || (vc == 'u' && prevV == 'o')) {
                    i++
                    continue
                }
            }
            val two = if (i + 2 <= s.length) s.substring(i, i + 2) else ""
            var g: String? = null
            var eat = 0
            if (two.length == 2 && (hv(two) != null || mv(two) != null)) {
                g = if (!first && mv(two) != null) mv(two) else hv(two)
                eat = 2
            } else if (hv(ch.toString()) != null) {
                g = if (!first && mv(ch.toString()) != null) mv(ch.toString()) else hv(ch.toString())
                eat = 1
            }
            if (g == null) return ""                                         // 가나가 아닌 글자 — 못 읽는다
            prevV = VOWEL[s[i + eat - 1]]
            out.add(g)
            i += eat
            first = false
            good = true
        }
        return if (good) out.joinToString("").trim() else ""
    }
    fun jpRead(name: String?, nm: JsonObject?): String {
        nm?.s("ko")?.takeIf { it.isNotEmpty() }?.let { return it }
        for (k in listOf("ja-Hira", "ja_kana")) {
            val r = kanaHan(nm?.s(k))
            if (r.isNotEmpty()) return r
        }
        return kanaHan(name)
    }
    private val CJK = Regex("[\\u3040-\\u30ff\\u4e00-\\u9fff]")
    // 보이는 이름 (옛 앱 spotShowName) — 표 → 한자 · 가나가 없으면 nameFor → 일본어 화면은 원문 → 읽기 (원문)
    fun showName(s: JsonObject?): String {
        if (s == null) return ""
        val orig = s.s("name") ?: ""
        nmRow(s)?.getOrNull(li())?.takeIf { it.isNotEmpty() }?.let { return it }
        if (!CJK.containsMatchIn(orig)) return Names.nameFor(orig)
        val lang = I18n.lang()
        if (lang == "ja") return orig                          // 일본어 화면에서는 원문이 곧 제 이름이다
        val nm = s["nm"] as? JsonObject
        val read = if (lang == "ko") jpRead(orig, nm) else (nm?.s("en")?.ifEmpty { null } ?: nm?.s("ko") ?: "")
        if (read.isEmpty() || read == orig) return orig
        return "$read ($orig)"
    }
    // 보이는 한마디 (옛 앱 spotShowNote) — 사람이 쓴 것은 문서째로, 관 자료는 줄마다 표 → 글자 옮기기
    fun showNote(s: JsonObject?): String {
        if (s == null) return ""
        val id = s.s("id") ?: ""
        if (!isSeed(s)) return Tr.row("spots", id, "note", s.s("note"))
        return (s.s("note") ?: "").split("\n").map { l -> noteLine(l) ?: Tr.word(l.trim()) }.filter { it != "" }.joinToString("\n")
    }
    // 지역 딱지에 쓸 이름 — 고르는 곳은 여기 하나다 (옛 앱 spotRegionName)
    fun regionName(r: String?): String {
        val k = r ?: ""
        if (k.isEmpty()) return ""
        val jp = (Seeds.table("JP_PREF")[k] as? JsonPrimitive)?.contentOrNull
        return if (jp != null) t(jp) else t(k)
    }
    // ★ 옛 5.69 spotRgBar — 고른 나라 안에서 정박지 자료에 지역이 적힌 곳만, 그 나라 지역 차례대로
    fun regionsSeen(rows: List<JsonObject>, cc: String): List<String> {
        if (cc.isEmpty()) return emptyList()
        val seen = mutableListOf<String>()
        rows.forEach { s -> val r = s.s("region") ?: ""; if (countryOf(s) == cc && r.isNotEmpty() && r !in seen) seen.add(r) }
        val order = Place.regions(cc).map { it.first }
        val jp = Seeds.table("JP_PREF")
        fun key(r: String): Int { val i = order.indexOf((jp[r] as? JsonPrimitive)?.contentOrNull ?: r); return if (i < 0) 999 else i }
        val col = java.text.Collator.getInstance()
        return seen.sortedWith { a, b -> (key(a) - key(b)).takeIf { it != 0 } ?: col.compare(regionName(a), regionName(b)) }
    }
    // 목록에서 바로 거르는 말 (옛 앱 spotMatch)
    fun match(s: JsonObject, q: String?): Boolean {
        val tq = (q ?: "").trim().lowercase()
        if (tq.isEmpty()) return true
        return (listOf(s.s("name"), showName(s)) + (nmRow(s) ?: emptyList()) +
            listOf(s.s("region"), regionName(s.s("region")), s.s("note"), showNote(s), kindName(s.s("kind"))))
            .any { (it ?: "").lowercase().contains(tq) }
    }
    // ★ 지도에 핀을 너무 많이 찍으면 느려진다. 격자로 나눠 칸마다 고르게 뽑는다 (옛 앱 spotThin)
    fun thin(rows: List<JsonObject>, max: Int): List<JsonObject> {
        if (rows.size <= max) return rows
        var la0 = 1e9
        var la1 = -1e9
        var lo0 = 1e9
        var lo1 = -1e9
        rows.forEach { s ->
            val la = s.n("lat") ?: 0.0
            val lo = s.n("lon") ?: 0.0
            if (la < la0) la0 = la
            if (la > la1) la1 = la
            if (lo < lo0) lo0 = lo
            if (lo > lo1) lo1 = lo
        }
        val g = maxOf(2, Math.ceil(Math.sqrt(max.toDouble())).toInt())
        val dla = (la1 - la0).let { if (it == 0.0) 1.0 else it }
        val dlo = (lo1 - lo0).let { if (it == 0.0) 1.0 else it }
        val cells = LinkedHashMap<String, ArrayList<JsonObject>>()
        rows.forEach { s ->
            val i = minOf(g - 1, Math.floor(((s.n("lat") ?: 0.0) - la0) / dla * g).toInt())
            val j = minOf(g - 1, Math.floor(((s.n("lon") ?: 0.0) - lo0) / dlo * g).toInt())
            cells.getOrPut("$i:$j") { ArrayList() }.add(s)
        }
        val bins = cells.values.toList()
        val out = ArrayList<JsonObject>()
        var n = 0
        while (out.size < max) {
            var put = false
            for (c in bins) {
                if (n >= c.size) continue
                out.add(c[n])
                put = true
                if (out.size >= max) break
            }
            if (!put) break                 // 더 뽑을 것이 없다
            n++
        }
        return out
    }

    // ══ 입항 (옛 앱 BORDER · borderHelp) — 다른 나라에서 배로 들어올 때 지정된 항구로만
    fun border(cc: String): JsonObject? = Seeds.table("BORDER")[cc] as? JsonObject
    fun borderHelp(cc: String): Pair<String, String>? {
        val b = border(cc) ?: return null
        val ports = (b["ports"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull } ?: emptyList()
        return (b.s("name") ?: "") to (t("다른 국가에서 배로 입국할 때는 지정된 항구로만 입항할 수 있습니다.") + "\n\n"
            + I18n.tsub("입항 가능한 항구 {n}곳", mapOf("n" to ports.size)) + "\n" + ports.joinToString(" · ") + "\n\n"
            + t("목록에 없는 항구로 입항하려면 미리 세관의 허가를 받아야 합니다.") + "\n\n"
            + t("근거") + " — " + (b.s("law") ?: "") + "\n" + t("※ 법이 바뀔 수 있습니다. 출항 전에 반드시 다시 확인해 주세요."))
    }

    // ══ 수심 환산 (옛 앱 tideAtPlace · lowTideDepth) — 저조위 기준 = 잰 수심 − 그 시각 조위
    //   ★ 관 물때표(가까운 조위관측소, 150km 안)만 쓴다. 옛 앱 5.2 조화상수(HC) 셈은 새 앱에 아직 없다 — 그때는 「환산할 수 없습니다」.
    data class TA(val v: Double, val spot: String, val dist: Double, val hc: Boolean = false, val pad: Double = 0.0)
    const val HC_NEAR_KM = 150.0
    fun tideAtPlace(lat: Double, lon: Double, ts: Long): TA? {
        Wx.nearestSpot(lat, lon)?.let { (sp, dist) ->
            if (dist <= HC_NEAR_KM) {
                val pts = Wx.tidePts(sp)
                if (pts.size >= 2) kr.baetnil.app.ui.tideAt(ts, pts)?.let { v -> return TA(v, sp.s("name") ?: "", dist) }   // 관 물때표가 언제나 이긴다
            }
        }
        // ★ 옛 5.2 — 관 물때표가 없는 바다에서는 조화상수로 셈한다 (기본수준면 위 값이라 「잰 값 − 조위」 가 그대로 맞는다).
        //   ★ 얹히면 배가 부서지는 셈이다. 관측소가 가까울 때(safe)만 쓴다. 멀면 빈손 — 화면이 「환산할 수 없습니다」 라고 적는다.
        //   ★ 5.10 — 모형 값이면 조위를 여유(pad)만큼 높게 잡는다 → 환산 수심이 그만큼 얕게 나온다 (안전한 쪽)
        val h = HcJs.cached(lat, lon) ?: return null
        if (!h.safe) return null
        val v = kr.baetnil.app.ui.tideAt(ts, h.pts) ?: return null
        return TA(v + h.pad, h.name, h.dist, hc = true, pad = h.pad)
    }
    fun lowTideDepth(raw: Double?, tide: Double?): Double? {
        if (raw == null || tide == null || !raw.isFinite() || !tide.isFinite()) return null
        return Math.round((raw - tide) * 10) / 10.0
    }

    // ══ 문 (옛 앱 window.__spots)
    suspend fun list(more: Boolean): Pages.Page = Pages.list("spots", "ts", more)
    suspend fun more() {
        try {
            val r = list(true)
            Lists.set("spots", Lists.rows("spots") + r.rows, r.done)
        } catch (e: Exception) {
            kr.baetnil.app.ui.Say.tell(t("더 불러오지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        }
    }
    // ★ 이름·올린 사람으로 찾기 — 올릴 때 담아 둔 조각(kw)으로 서버에 물어본다
    suspend fun find(grams: List<String>, n: Int = 60): List<JsonObject> {
        if (grams.isEmpty()) return emptyList()
        val snap = FirebaseFirestore.getInstance().collection("spots").whereArrayContainsAny("kw", grams.take(10)).limit(n.toLong()).get().await()
        return Pages.e2eHide(snap.documents.map { Pages.docOf(it) })
    }
    @Suppress("UNCHECKED_CAST")
    suspend fun put(body0: JsonObject): String {
        val body = Pages.e2eMark(body0)
        FirebaseFirestore.getInstance().collection("spots").document(body.s("id") ?: "").set(Json.toFs(body) as Map<String, Any?>).await()
        Lists.drop("spots")
        return body.s("id") ?: ""
    }
    @Suppress("UNCHECKED_CAST")
    suspend fun edit(id: String, patch: JsonObject) {
        FirebaseFirestore.getInstance().collection("spots").document(id).set(Json.toFs(patch) as Map<String, Any?>, SetOptions.merge()).await()
        Lists.drop("spots")
    }
    suspend fun del(id: String) {
        FirebaseFirestore.getInstance().collection("spots").document(id).delete().await()
        Lists.drop("spots")
    }
    // 새 정박지의 번호 (옛 앱 'sp' + 시간 36진 + 덤 4자)
    fun newId(): String = "sp" + System.currentTimeMillis().toString(36) + (1..4).map { "abcdefghijklmnopqrstuvwxyz0123456789".random() }.joinToString("")

    // ══ 수정 기록 (옛 앱 REV_FIELDS · REV_LABEL · revPick · revDiff · revKeep · window.__rev)
    //   ★ 판은 쌓기만 한다. 되돌리기도 새 판을 하나 더 남긴다. 판에는 글자만 담는다 — 사진과 자리는 애초에 아무나 못 바꾼다.
    val REV_FIELDS = listOf("name", "kind", "open", "depth", "lowTide", "depthFrom", "bottom", "tideNote", "fac", "fee", "tel", "note")
    val REV_LABEL = mapOf("name" to "이름", "kind" to "종류", "open" to "트인 방향", "depth" to "수심", "lowTide" to "수심", "depthFrom" to "수심",
        "bottom" to "바닥", "tideNote" to "물때", "fac" to "시설", "fee" to "요금", "tel" to "연락처", "note" to "한마디")
    fun revPick(o: JsonObject?): JsonObject = buildJsonObject { REV_FIELDS.forEach { k -> put(k, o?.get(k) ?: JsonNull) } }
    fun revDiff(a: JsonObject?, b: JsonObject?): List<String> {
        val out = ArrayList<String>()
        REV_FIELDS.forEach { k ->
            val x = a?.get(k) ?: JsonNull
            val y = b?.get(k) ?: JsonNull
            if (Json.str(x) == Json.str(y)) return@forEach
            val nm = t(REV_LABEL[k] ?: k)
            if (nm !in out) out.add(nm)
        }
        return out
    }
    private fun revCol(id: String) = FirebaseFirestore.getInstance().collection("spots").document(id).collection("rev")
    suspend fun revList(id: String): List<JsonObject> =
        revCol(id).orderBy("ts", Query.Direction.ASCENDING).get().await().documents.map { d ->
            JsonObject(mapOf("id" to JsonPrimitive(d.id)) + (Json.fromFs(d.data) as? JsonObject ?: JsonObject(emptyMap())))
        }
    @Suppress("UNCHECKED_CAST")
    suspend fun revKeep(id: String, body: JsonObject, memo: String): JsonObject? {
        val r = JsonObject(buildJsonObject {
            put("id", "r" + System.currentTimeMillis().toString(36) + (1..4).map { "abcdefghijklmnopqrstuvwxyz0123456789".random() }.joinToString(""))
            put("by", Me.uid())
            put("byName", Me.name())
            put("ts", News.isoNow())
            put("memo", memo)
        } + revPick(body))
        return runCatching {
            revCol(id).document(r.s("id") ?: "").set(Json.toFs(r) as Map<String, Any?>).await()
            r
        }.getOrNull()
    }
}
