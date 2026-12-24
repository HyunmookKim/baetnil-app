package kr.baetnil.app.data

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.ConnectivityManager
import android.os.StatFs
import android.util.Base64
import android.util.LruCache
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.storage.FirebaseStorage
import com.google.firebase.storage.StorageMetadata
import kotlinx.coroutines.*
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.t
import java.io.ByteArrayOutputStream
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * ★ 사진 — 옛 앱 사진 길 그대로 (resizePhoto · makeThumb · smallInline · __photos.put/del · toStored · storePhotos ·
 *   photoBudget · storeShortMsg · photoUrlsOf · dropPhotos · keepBoatPhotos · trimBoatPhotos · fixOldPhotos)
 *
 *   · 찍거나 고른 사진은 긴 변 1600 · 600KB 를 목표로 줄인다. 그래도 1100KB 를 넘으면 폭을 20%씩, 900 까지 줄인다.
 *   · 창고(파이어베이스 Storage) photos/{내 계정}/{시각36진+난수}.jpg 에 올리고 주소만 기록에 남긴다.
 *     안 바뀌는 주소라 1년 캐시(public, max-age=31536000, immutable). 한 장 40초가 끝이다.
 *   · 로그인 전·인터넷 없음 → 기록 안에 작은 사진(1280 · 180KB · 품질 0.35 까지 · 640 까지)으로 넣는다.
 *   · 목록용 작은 사진(240 · 26KB)도 같이 올린다(thumbs).
 *   · 한 기록의 사진 글자 합이 700KB 를 넘으면 뒤엣것부터 뺀다 — 조용히 자르지 않고 몇 장인지 말한다.
 *   · 내 배 사진은 폰에 챙겨 둔다(배에 나가면 인터넷이 없다). 중요한 것부터 — 장비 · 정기점검 · 수리 · 적재표 · 서류 · 게시판 · 항해일지.
 *     몇 장까지는 폰 여유의 4분의 1 / 620KB (400~4000장). 한 번에 40장. 못 받은 것은 하루 동안 다시 안 받는다.
 *   · 기록 안에 글자로 든 옛 사진은 켤 때마다 6장씩 창고로 옮긴다.
 *   크기 기준은 옛 앱처럼 「data:image/jpeg;base64,…」 글자 길이로 잰다.
 */
object Photos {
    const val MAX_PX = 1600; const val MAX_KB = 600; const val Q_MIN = 0.6
    const val SMALL_PX = 1280; const val SMALL_KB = 180; const val SMALL_Q = 0.35; const val SMALL_MIN = 640
    const val HARD_KB = 1100; const val STORE_MIN = 900; const val BUDGET_KB = 700
    const val THUMB_PX = 240; const val THUMB_KB = 26
    const val NET_PHOTO = 40
    const val VPH_MAX = 12                      // 항해일지 한 자리에 넣을 수 있는 사진 수
    const val KEEP_MIN = 400; const val KEEP_TOP = 4000; const val ONE_KB = 620; const val KEEP_PER_RUN = 40
    const val KEEP_FAIL_MS = 24 * 3600_000L; const val KEEP_FAIL_KEY = "bt_keepfail"
    const val OLDFIX_PER_RUN = 6
    private const val PFX = "data:image/jpeg;base64,"

    lateinit var app: Context; private set
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    fun init(c: Context) { app = c.applicationContext }

    // ── 글자 사진(data:) ↔ 바이트
    fun dataUrl(b: ByteArray) = PFX + Base64.encodeToString(b, Base64.NO_WRAP)
    private fun dataLen(n: Int) = PFX.length + (n + 2) / 3 * 4
    fun isInline(v: String?) = v != null && v.startsWith("data:")
    fun isUrl(v: String?) = v != null && (v.startsWith("http:", true) || v.startsWith("https:", true))
    fun bytesOf(src: String): ByteArray? = runCatching { Base64.decode(src.substringAfter(','), Base64.DEFAULT) }.getOrNull()

    // 사진을 연다 — 사진기 방향(EXIF)대로 세운다 (브라우저 img 가 하던 것). 긴 변이 want 이상으로 남게 덜 읽는다.
    private fun decode(bytes: ByteArray, want: Int): Bitmap? = runCatching {
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, o)
        if (o.outWidth <= 0 || o.outHeight <= 0) return null
        var smp = 1
        while (maxOf(o.outWidth, o.outHeight) / (smp * 2) >= want) smp *= 2
        val b = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = smp }) ?: return null
        val rot = runCatching {
            when (android.media.ExifInterface(bytes.inputStream()).getAttributeInt(android.media.ExifInterface.TAG_ORIENTATION, 1)) {
                6 -> 90f; 3 -> 180f; 8 -> 270f; else -> 0f }
        }.getOrDefault(0f)
        if (rot == 0f) b else Bitmap.createBitmap(b, 0, 0, b.width, b.height, Matrix().apply { postRotate(rot) }, true)
    }.getOrNull()

    private fun jpeg(b: Bitmap, q: Double): ByteArray =
        ByteArrayOutputStream().also { b.compress(Bitmap.CompressFormat.JPEG, Math.round(q * 100).toInt().coerceIn(1, 100), it) }.toByteArray()

    private fun scaled(src: Bitmap, px: Int): Bitmap {
        val sc = minOf(1.0, px.toDouble() / maxOf(src.width, src.height))
        val w = maxOf(1, Math.round(src.width * sc).toInt()); val h = maxOf(1, Math.round(src.height * sc).toInt())
        return if (w == src.width && h == src.height) src else Bitmap.createScaledBitmap(src, w, h, true)
    }

    // 옛 앱 resizePhoto — kb 를 주면 hardkb 도 그 값 (옛 o.kb != null ? MAXKB : PHOTO_HARD_KB)
    fun resize(bytes: ByteArray, px: Int = MAX_PX, kb: Int? = null, qmin: Double? = null, minpx: Int? = null, hardkb: Int? = null): String? {
        val maxKb = kb ?: MAX_KB
        val qMin = qmin ?: Q_MIN
        val minPx = minpx ?: STORE_MIN
        val hard = hardkb ?: (if (kb != null) maxKb else HARD_KB)
        val src = decode(bytes, px) ?: return null
        var p = px; var out: ByteArray
        while (true) {
            val c = scaled(src, p)
            var q = 0.85
            out = jpeg(c, q)
            while (dataLen(out.size) > maxKb * 1024 && q > qMin) { q -= 0.05; out = jpeg(c, q) }
            if (dataLen(out.size) <= hard * 1024) break
            if (minPx == 0 || p <= minPx) break
            p = maxOf(minPx, Math.round(p * 0.8).toInt())
        }
        return dataUrl(out)
    }
    fun resize(src: String, px: Int = MAX_PX, kb: Int? = null, qmin: Double? = null, minpx: Int? = null, hardkb: Int? = null): String? =
        bytesOf(src)?.let { resize(it, px, kb, qmin, minpx, hardkb) }

    // 옛 앱 smallInline — 창고에 못 올렸을 때 문서에 넣을 작은 사진. 이때만 화질을 포기한다.
    fun smallInline(src: String): String = runCatching { resize(src, SMALL_PX, SMALL_KB, SMALL_Q, SMALL_MIN) }.getOrNull() ?: src

    // 옛 앱 makeThumb — 목록에 쓸 작은 사진
    fun thumb(src: String): String? {
        val b = bytesOf(src)?.let { decode(it, THUMB_PX) } ?: return null
        val c = scaled(b, THUMB_PX)
        var q = 0.7; var out = jpeg(c, q)
        while (dataLen(out.size) > THUMB_KB * 1024 && q > 0.3) { q -= 0.1; out = jpeg(c, q) }
        return dataUrl(out)
    }

    // 옛 앱 photoBudget — 한계를 넘으면 뒤엣것부터 뺀다
    class Budget(val ok: Boolean, val kept: List<String>, val dropped: Int)
    fun budget(list: List<String>, kb: Int = BUDGET_KB): Budget {
        val cap = kb * 1024; val kept = ArrayList<String>(); var used = 0
        list.forEach { p -> val n = p.length; if (used + n <= cap) { kept += p; used += n } }
        return Budget(kept.size == list.size, kept, list.size - kept.size)
    }

    // ── 창고 (옛 window.__photos)
    private fun uid(): String? = runCatching { FirebaseAuth.getInstance().currentUser?.uid }.getOrNull()
    fun canStore(): Boolean = uid() != null
    private fun slow() = Exception(t("인터넷 연결이 느려 완료하지 못했습니다. 연결을 확인한 뒤 다시 시도해 주세요."))

    suspend fun put(dataUrl: String): String {
        val u = uid() ?: throw Exception(t("로그인해야 사진을 올릴 수 있습니다"))
        val bytes = bytesOf(dataUrl) ?: throw Exception(t("사진을 불러오지 못했습니다"))
        val rnd = (1..6).map { "0123456789abcdefghijklmnopqrstuvwxyz".random() }.joinToString("")
        val name = java.lang.Long.toString(System.currentTimeMillis(), 36) + rnd + ".jpg"
        val r = FirebaseStorage.getInstance().reference.child("photos/$u/$name")
        val meta = StorageMetadata.Builder().setCacheControl("public, max-age=31536000, immutable").setContentType("image/jpeg").build()
        return withTimeoutOrNull(NET_PHOTO * 1000L) {
            r.putBytes(bytes, meta).await()
            r.downloadUrl.await().toString()
        } ?: throw slow()
    }
    // 지우기는 되면 좋고 안 되면 그만이다
    suspend fun del(url: String) { runCatching { withTimeoutOrNull(NET_PHOTO * 1000L) { FirebaseStorage.getInstance().getReferenceFromUrl(url).delete().await() } } }

    // 옛 앱 toStored — 이미 주소인 것은 그대로, 못 올리면 문서 안에 작게
    class Stored(val photos: List<String>, val thumbs: List<String>, val ok: Boolean, val dropped: Int, val map: Map<String, String> = emptyMap()) {
        // 옛 앱 storePhotos().fix — 글 안에 섞인 사진 자리를 새 주소로 바꾼다 (사진 목록과 글 속 자리가 어긋나면 사진이 사라진다)
        fun fix(blocks: List<JsonObject>): List<JsonObject> = blocks.map { x ->
            if (x.s("t") == "photo") { val v = x.s("v") ?: ""; JsonObject(x + ("v" to JsonPrimitive(map[v] ?: v))) } else x
        }
    }
    private suspend fun toStored(list: List<String>): Pair<List<String>, List<String>> {
        val photos = ArrayList<String>(); val thumbs = ArrayList<String>()
        for (p in list) {
            if (p.isEmpty()) continue
            if (isUrl(p)) { photos += p; thumbs += ""; continue }
            var url: String? = null; var turl = ""
            try {
                val th = thumb(p)
                url = put(p); prime(url, p)
                if (th != null) { turl = put(th); prime(turl, th) }
            } catch (e: Exception) { url = null }
            photos += url ?: smallInline(p)
            thumbs += turl
        }
        return photos to thumbs
    }
    // 옛 앱 storePhotos — 같은 사진은 한 번만 올리고, 문서에 들어갈 크기를 잰다
    suspend fun store(list: List<String>): Stored = withContext(Dispatchers.IO) {
        val src = list.filter { it.isNotEmpty() }
        val uniq = src.distinct()
        val (ph, th) = toStored(uniq)
        val map = HashMap<String, String>(); val tmap = HashMap<String, String>()
        uniq.forEachIndexed { i, p -> map[p] = ph.getOrElse(i) { p }; tmap[p] = th.getOrElse(i) { "" } }
        val photos = src.map { map[it] ?: it }
        val bud = budget(photos)
        Stored(bud.kept, src.map { tmap[it] ?: "" }.take(bud.kept.size), bud.ok, bud.dropped, map)
    }
    // 옛 앱 storeShortMsg — 못 넣은 사진이 있을 때 하는 말
    fun shortMsg(n: Int, where: String): String =
        I18n.tsub("사진 {n}장은 추가하지 못했습니다.", mapOf("n" to n)) + "\n\n" +
        I18n.tsub("{where}에 넣을 수 있는 용량을 넘었습니다.", mapOf("where" to t(where))) + "\n" +
        t("인터넷이 연결되어 있으면 사진은 클라우드에 업로드되어 저장 공간을 거의 차지하지 않습니다.") + "\n" +
        t("지금은 클라우드에 업로드하지 못해 글 안에 저장했습니다.")

    // ── 항해일지 사진 자리 (옛 앱 vphAt · vphSet): 'out' 출발 · 'in' 도착 · 'all' 이 항해 사진 · 'log:<id>' 중간 기록
    fun strs(a: JsonElement?): List<String> = (a as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content } ?: emptyList()
    private fun arr(l: List<String>) = JsonArray(l.map { JsonPrimitive(it) })
    fun slotGet(o: JsonObject, slot: String): List<String> = when {
        slot == "out" -> strs(o["phOut"]); slot == "in" -> strs(o["phIn"]); slot == "all" -> strs(o["photos"])
        slot.startsWith("log:") -> (o["logs"] as? JsonArray)?.firstOrNull { (it as? JsonObject)?.s("id") == slot.substring(4) }
            ?.let { strs((it as JsonObject)["photos"]) } ?: emptyList()
        else -> emptyList()
    }
    fun slotSet(o: JsonObject, slot: String, l: List<String>): JsonObject = when {
        slot == "out" -> JsonObject(o + ("phOut" to arr(l))); slot == "in" -> JsonObject(o + ("phIn" to arr(l)))
        slot == "all" -> JsonObject(o + ("photos" to arr(l)))
        slot.startsWith("log:") -> JsonObject(o + ("logs" to JsonArray(((o["logs"] as? JsonArray) ?: JsonArray(emptyList())).map { g ->
            if ((g as? JsonObject)?.s("id") == slot.substring(4)) JsonObject(g + ("photos" to arr(l))) else g })))
        else -> o
    }
    // 옛 앱 voyPhotoUrls — 이 항해에 달린 사진 전부
    fun voyUrls(v: JsonObject): List<String> = strs(v["photos"]) + strs(v["phOut"]) + strs(v["phIn"]) +
        ((v["logs"] as? JsonArray)?.flatMap { strs((it as? JsonObject)?.get("photos")) } ?: emptyList())

    // 옛 앱 photoUrlsOf — 기록 하나에 달린 창고 사진 주소
    fun urlsOf(o: JsonObject?): List<String> {
        if (o == null) return emptyList()
        val out = ArrayList<String>()
        fun add(a: JsonElement?) = strs(a).filter { isUrl(it) }.forEach { out += it }
        add(o["photos"]); add(o["thumbs"]); add(o["phOut"]); add(o["phIn"])
        (o["logs"] as? JsonArray)?.forEach { add((it as? JsonObject)?.get("photos")) }
        (o["blocks"] as? JsonArray)?.forEach { x -> (x as? JsonObject)?.let { if (it.s("t") == "photo" && isUrl(it.s("v"))) out += it.s("v")!! } }
        return out.distinct()
    }
    // 옛 앱 dropPhotos — 창고에서 치우고 폰에 담아 둔 사본도 버린다
    fun drop(urls: Collection<String>) {
        val list = urls.filter { isUrl(it) }; if (list.isEmpty()) return
        scope.launch { list.forEach { u -> del(u); runCatching { keepFile(u).delete() }; mem.remove(u) } }
    }
    // 같은 일을 끝날 때까지 기다린다 — 배 · 계정을 지울 때 (옛 dropMinePhotos 는 await 했다)
    suspend fun dropWait(urls: Collection<String>) {
        urls.filter { isUrl(it) }.distinct().forEach { u -> del(u); runCatching { keepFile(u).delete() }; mem.remove(u) }
    }
    // 계정을 지울 때 폰에 챙겨 둔 사진을 통째로 버린다 (옛 wipeLocal — caches 'baetnil-photos')
    fun wipeKept() { runCatching { keepDir().deleteRecursively() }; mem.evictAll() }

    // ── 폰에 챙겨 둔 사진 (옛 앱 PHOTO_CACHE)
    private fun keepDir() = File(app.filesDir, "photos").apply { mkdirs() }
    private fun sha(s: String) = MessageDigest.getInstance("SHA-1").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }
    private fun keepFile(url: String) = File(keepDir(), sha(url))
    // 옛 앱 primePhoto — 내가 올린 사진은 올리는 그 순간 폰에 넣어 둔다
    private fun prime(url: String, dataUrl: String) { runCatching { bytesOf(dataUrl)?.let { keepFile(url).writeBytes(it) } } }
    private fun fetch(url: String): ByteArray? = runCatching {
        val k = URL(url).openConnection() as HttpURLConnection
        k.connectTimeout = NET_PHOTO * 1000; k.readTimeout = NET_PHOTO * 1000
        try { if (k.responseCode in 200..299) k.inputStream.use { it.readBytes() } else null } finally { k.disconnect() }
    }.getOrNull()

    // 화면에 그릴 사진 — 폰에 있으면 폰에서, 없으면 받아서 폰에 남긴다 (옛 서비스워커가 한 번 본 사진을 남기던 것)
    private val mem = object : LruCache<String, Bitmap>((Runtime.getRuntime().maxMemory() / 8).toInt()) {
        override fun sizeOf(key: String, value: Bitmap) = value.byteCount
    }
    suspend fun load(src: String, want: Int): Bitmap? = withContext(Dispatchers.IO) {
        val key = "$want|" + (if (isInline(src)) sha(src) else src)
        mem.get(key)?.let { return@withContext it }
        val bytes = when {
            isInline(src) -> bytesOf(src)
            isUrl(src) -> {
                val f = keepFile(src)
                if (f.exists()) runCatching { f.readBytes() }.getOrNull()
                else fetch(src)?.also { b -> runCatching { f.writeBytes(b) }; keepFailNote(src, false) }
            }
            else -> null
        } ?: return@withContext null
        decode(bytes, want)?.let { b -> scaled(b, want) }?.also { mem.put(key, it) }
    }

    // ── 내 배 사진 챙겨 두기 (옛 앱 keepBoatPhotos · photoKeepN · trimBoatPhotos · keepPhoto · keepFail*)
    private fun prefs() = app.getSharedPreferences("baetnil", Context.MODE_PRIVATE)
    private fun keepFailGet(): MutableMap<String, Long> = runCatching {
        Json.parse(prefs().getString(KEEP_FAIL_KEY, "{}")!!).jsonObject.mapValues { (it.value as JsonPrimitive).long }.toMutableMap()
    }.getOrDefault(HashMap())
    private fun keepFailed(url: String): Boolean { val at = keepFailGet()[url] ?: 0L; return at > 0 && System.currentTimeMillis() - at < KEEP_FAIL_MS }
    @Synchronized private fun keepFailNote(url: String, bad: Boolean) {
        val m = keepFailGet(); if (bad) m[url] = System.currentTimeMillis() else m.remove(url)
        val now = System.currentTimeMillis(); m.keys.toList().forEach { if (now - (m[it] ?: 0L) > KEEP_FAIL_MS) m.remove(it) }
        prefs().edit().putString(KEEP_FAIL_KEY, Json.str(JsonObject(m.mapValues { JsonPrimitive(it.value) }))).apply()
    }
    fun online(): Boolean = runCatching {
        (app.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager).activeNetworkInfo?.isConnected == true
    }.getOrDefault(true)
    // 폰 여유를 보고 몇 장까지 담을지 — 남은 자리의 4분의 1까지만
    private fun keepN(): Int = runCatching {
        val free = StatFs(app.filesDir.path).availableBytes
        val n = (free / 4 / (ONE_KB * 1024L)).toInt()
        maxOf(KEEP_MIN, minOf(KEEP_TOP, n))
    }.getOrDefault(KEEP_MIN)
    // 배에서 봐야 하는 사진 — 없으면 곤란한 순서 (장비 → 정기점검 → 수리 → 적재표 → 서류 → 배 게시판 → 항해일지)
    private suspend fun boatUrls(boat: String): List<String> {
        suspend fun rows(coll: String) = Store.db.recs().all(boat, coll).filter { !it.deleted }.mapNotNull { runCatching { Json.parse(it.json).jsonObject }.getOrNull() }
        val out = ArrayList<String>()
        fun add(l: List<String>) = l.filter { isUrl(it) }.forEach { out += it }
        val maint = rows("maint")
        maint.filter { it.s("typ") == "gear" }.forEach { add(strs(it["photos"])) }
        maint.filter { it.s("typ") != "gear" }.forEach { add(strs(it["photos"])) }
        rows("repair").forEach { add(strs(it["photos"])) }
        rows("items").forEach { add(strs(it["photos"])) }
        rows("vdocs").forEach { add(strs(it["photos"])) }
        rows("posts").forEach { add(strs(it["photos"])) }
        rows("voyage").forEach { add(voyUrls(it)) }
        return out.distinct()
    }
    private suspend fun keepPhoto(url: String): Boolean {
        val f = keepFile(url)
        if (f.exists()) return false
        if (keepFailed(url)) return false
        val b = fetch(url)
        if (b == null) { keepFailNote(url, true); return false }
        runCatching { f.writeBytes(b) }
        keepFailNote(url, false)
        return true
    }
    @Volatile private var keepBusy = false
    suspend fun keepBoat(boat: String): Int {
        if (keepBusy || !online()) return 0
        keepBusy = true
        var got = 0
        try {
            val order = boatUrls(boat)
            val n = keepN()
            for (u in order.take(n)) { if (keepPhoto(u)) got++; if (got >= KEEP_PER_RUN) break }
            // 덜 중요한 것부터 버린다 — 남길 것 밖은 지운다
            val keep = order.take(n).map { sha(it) }.toHashSet()
            keepDir().listFiles()?.forEach { if (it.name !in keep) it.delete() }
        } catch (_: Exception) {}
        keepBusy = false
        return got
    }
    // 이 기기에 저장한 사진 — 장수와 크기
    fun keptStat(): Pair<Int, Long> = runCatching { keepDir().listFiles()?.let { fs -> fs.size to fs.sumOf { it.length() } } }.getOrNull() ?: (0 to 0L)

    // ── 옛 사진을 조금씩 창고로 (옛 앱 fixOldPhotos) — 내 배 기록만, 한 번에 6장, 못 올리면 그만둔다
    @Volatile private var oldFixBusy = false
    suspend fun fixOld(boat: String): Int {
        if (oldFixBusy || !canStore() || !online()) return 0
        oldFixBusy = true
        var moved = 0
        try {
            outer@ for (coll in listOf("items", "maint", "repair", "voyage", "vdocs")) {
                for (r in Store.db.recs().all(boat, coll).filter { !it.deleted }) {
                    if (moved >= OLDFIX_PER_RUN) break@outer
                    var o = runCatching { Json.parse(r.json).jsonObject }.getOrNull() ?: continue
                    val ph = strs(o["photos"]).toMutableList(); if (ph.none { isInline(it) }) continue
                    var changed = false
                    for (i in ph.indices) {
                        if (moved >= OLDFIX_PER_RUN) break
                        if (!isInline(ph[i])) continue
                        val u = store(listOf(ph[i])).photos.firstOrNull()
                        if (u != null && !isInline(u)) { ph[i] = u; moved++; changed = true } else break   // 못 올렸다 — 이 기록은 이번엔 그만둔다
                    }
                    if (changed) { o = JsonObject(o + ("photos" to arr(ph))); Store.putRec(boat, coll, o, push = true) }
                }
            }
        } catch (_: Exception) {}
        oldFixBusy = false
        return moved
    }

    // 옛 oldPhotoCount — 옛 사진(글 안에 든 사진)이 몇 장 남아 있나. ★ 4.137 사람이 볼 것이 아니라 고객센터 문의에 붙는다(「옛사진 n」).
    //   「사진이 안 보인다」 는 문의가 왔을 때 옮기다 만 것인지 바로 안다. 동기화 뒤 옮기기를 마치고 센다.
    @Volatile var oldN = 0
    suspend fun countOld(boat: String): Int {
        var n = 0
        for (coll in listOf("items", "maint", "repair", "voyage", "vdocs", "posts")) {
            for (r in Store.db.recs().all(boat, coll).filter { !it.deleted }) {
                val o = runCatching { Json.parse(r.json).jsonObject }.getOrNull() ?: continue
                n += strs(o["photos"]).count { isInline(it) }
            }
        }
        runCatching {
            val b = Store.db.recs().boats().firstOrNull { it.id == boat }?.let { Json.parse(it.json).jsonObject }
            (b?.get("intro") as? JsonArray)?.forEach { x -> val xo = x as? JsonObject; if (xo?.s("t") == "photo" && isInline(xo.s("v"))) n++ }
        }
        oldN = n
        return n
    }
    // 동기화 뒤 — 사진 챙기기 1.5초 뒤, 옛 사진 옮기기 4초 뒤 (옛 앱 그대로, 기다리지 않는다)
    fun afterSync(boat: String) {
        scope.launch { delay(1500); keepBoat(boat) }
        scope.launch { delay(4000); fixOld(boat); runCatching { countOld(boat) } }
    }
}
