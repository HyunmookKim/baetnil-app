package kr.baetnil.app.data

import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.Query
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.t

/*
 * ★ 8c — 커뮤니티 게시판 (옛 앱 www/index.html 그대로 옮김)
 *   kwNorm · kwOf · kwQuery · kwHit · richText · tblPack · fsSafe · tblText · blocksText
 *   FEATURES · featOn (config/app 의 off) · loadMyBan · banNotice · meName · needLogin
 *   PAGE_N · pageList · e2eMark · e2eHide · window.__talk · window.__cmt · window.__like
 *   LIST_TTL · listCache · likedAll · likedOn · likedMark · TALK_KINDS · RIDE_* · rideOver · REGIONS · TALK_HIDE_AT · talkBody · canDelTalk
 */

// ── 찾기 조각 (옛 앱 KW_MAX · kwNorm · kwOf · kwQuery · kwHit) — 제목과 올린 사람 이름만 담는다
object Kw {
    private const val MAX = 120
    private val NON = Regex("[^0-9a-z가-힣ㄱ-ㅎㅏ-ㅣ\\u3040-\\u30ff\\u4e00-\\u9fff\\u0400-\\u04ff]+")
    private val WS = Regex("\\s+")
    fun norm(s: String?): String = (s ?: "").lowercase().replace(NON, " ").trim()
    fun of(vararg raws: String?): List<String> {
        val out = LinkedHashSet<String>()
        for (raw in raws) {
            val t0 = norm(raw)
            if (t0.isEmpty()) continue
            for (w in t0.split(WS)) {
                if (w.isEmpty()) continue
                out.add(w)
                var i = 0
                while (i + 2 <= w.length) { out.add(w.substring(i, i + 2)); i++ }
            }
        }
        return out.toList().take(MAX)
    }
    fun query(q: String?): List<String> {
        val t0 = norm(q)
        if (t0.isEmpty()) return emptyList()
        val g = LinkedHashSet<String>()
        for (w in t0.split(WS)) {
            if (w.length < 2) { if (w.isNotEmpty()) g.add(w); continue }
            var i = 0
            while (i + 2 <= w.length) { g.add(w.substring(i, i + 2)); i++ }
        }
        return g.toList().take(10)
    }
    fun hit(o: JsonObject, q: String?): Boolean {
        val t0 = norm(q)
        if (t0.isEmpty()) return true
        val hay = norm(o.s("title")) + " " + norm(o.s("name")) + " " + norm(o.s("byName"))
        return t0.split(WS).all { hay.contains(it) }
    }
}

// ── 글 덩이 → 글자 (옛 앱 richText · tblText · blocksText) · 올릴 때 표 눕히기 (tblPack · fsSafe)
object Txt {
    private const val TBL_SEP = " | "
    fun richText(html: String?): String = (html ?: "")
        .replace(Regex("<br\\s*/?>", RegexOption.IGNORE_CASE), "\n")
        .replace(Regex("<[^>]*>"), "")
        .replace("&lt;", "<").replace("&gt;", ">")
        .replace("&quot;", "\"").replace("&#39;", "'")
        .replace("&amp;", "&")
    fun tblText(x: JsonObject): String =
        kr.baetnil.app.ui.Rich.tblNorm(x).rows.joinToString("\n") { r -> r.joinToString(TBL_SEP) { c -> richText(c).replace(Regex("\\s+"), " ").trim() } }
    private fun hOn(x: JsonObject): Boolean = (x["h"] as? JsonPrimitive)?.let { it.booleanOrNull == true || (it.doubleOrNull ?: 0.0) != 0.0 || (it.isString && it.content.isNotEmpty() && it.content != "0" && it.content != "false") } == true
    fun blocksText(blocks: List<JsonObject>): String = blocks.filter { it.s("t") != "photo" && it.s("t") != "video" }.joinToString("\n\n") { x ->
        when (x.s("t")) {
            "table" -> tblText(x)
            "list" -> ((x["items"] as? JsonArray) ?: JsonArray(emptyList())).joinToString("\n") { i -> "· " + richText((i as? JsonPrimitive)?.contentOrNull) }
            else -> if (hOn(x)) richText(x.s("v")) else ((x["v"] as? JsonPrimitive)?.contentOrNull ?: "")
        }.replace(Regex("\\n{2,}"), "\n")
    }.trim()
    fun tblPack(x: JsonObject): JsonObject {
        val tb = kr.baetnil.app.ui.Rich.tblNorm(x)
        val w = tb.rows.firstOrNull()?.size?.takeIf { it > 0 } ?: 1
        val cells = ArrayList<String>()
        tb.rows.forEach { r -> for (i in 0 until w) cells.add(r.getOrNull(i) ?: "") }
        return buildJsonObject { put("t", "table"); put("head", tb.head); put("w", w); put("cells", JsonArray(cells.map { JsonPrimitive(it) })) }
    }
    // 파이어스토어로 나가는 것은 전부 이것을 지난다 — 배열 안의 배열이 안 나가게
    fun fsSafe(v: JsonElement): JsonElement = when (v) {
        is JsonArray -> JsonArray(v.map { fsSafe(it) })
        is JsonObject -> if (v.s("t") == "table" && (v["rows"] is JsonArray || v["cells"] is JsonArray)) tblPack(v)
                         else JsonObject(v.mapValues { fsSafe(it.value) })
        else -> v
    }
}

// ── 기능 잠금 (옛 앱 FEATURES · featOff · featOn · featClosedHtml · josa) — config/app 의 off
object Feat {
    data class F(val k: String, val name: String, val why: String)
    val FEATURES = listOf(F("talk", "게시판", "커뮤니티 글쓰기"), F("spots", "정박지", "정박지 올리기·보기"),
        F("market", "중고 장터", "돈이 오가는 기능입니다. 문제가 생기면 이 기능부터 잠그세요."), F("news", "뉴스", "해양 소식"))
    val off = MutableStateFlow<Set<String>>(emptySet())
    private var loaded = false
    fun on(k: String) = k !in off.value
    suspend fun load() {
        if (loaded) return
        loaded = true
        // ★ 기본은 켬이다. 자료를 못 받아왔다고 기능이 통째로 사라지면 안 된다
        off.value = runCatching {
            val d = FirebaseFirestore.getInstance().collection("config").document("app").get().await()
            val o = (Json.fromFs(d.data) as? JsonObject)?.get("off") as? JsonObject
            o?.filterValues { (it as? JsonPrimitive)?.booleanOrNull == true }?.keys ?: emptySet()
        }.getOrDefault(emptySet())
    }
    // 운영자가 잠그고 연다 (옛 앱 setFeat) — 앱을 새로 내지 않고 모든 사용자에게 바로 적용된다
    suspend fun set(k: String, on: Boolean) {
        val next = off.value.toMutableSet()
        if (on) next.remove(k) else next.add(k)
        FirebaseFirestore.getInstance().collection("config").document("app").set(mapOf("off" to next.associateWith { true })).await()
        off.value = next
    }
    fun josa(w: String, a: String, b: String): String {
        val c = w.trim().lastOrNull() ?: return a
        val n = c.code
        if (n !in 0xAC00..0xD7A3) return a
        return if ((n - 0xAC00) % 28 != 0) a else b
    }
    fun closedTitle(k: String): String {
        val nm = t(FEATURES.firstOrNull { it.k == k }?.name ?: "이 기능")
        return I18n.tsub("{name}{josa} 지금 닫혀 있습니다.", mapOf("name" to nm, "josa" to josa(nm, "은", "는")))
    }
    fun closedBody(): String = t("운영자가 일시적으로 닫아 두었습니다. 다시 열리면 여기에 표시됩니다.") + "\n" + t("궁금한 점은 메뉴 › 고객센터 · 건의하기 에서 문의해 주세요.")
}

// ── 글쓰기 차단 (옛 앱 loadMyBan · banNotice) — 막히면 글과 댓글을 못 쓴다 (읽기는 된다)
object Bans {
    var me: JsonObject? = null
    suspend fun loadMine(): JsonObject? {
        me = null
        val u = Auth.user() ?: return null
        me = runCatching { FirebaseFirestore.getInstance().collection("bans").document(u.uid).get().await() }.getOrNull()
            ?.takeIf { it.exists() }?.let { Json.fromFs(it.data) as? JsonObject }
        return me
    }
    // 사유는 사람이 적은 글이라 옮기지 않는다. 나머지만 옮긴다.
    fun notice(): String {
        val why = me?.s("why")?.takeIf { it.isNotEmpty() }?.let { "\n\n" + t("사유:") + " " + it } ?: ""
        return t("글쓰기가 차단되었습니다.") + why + "\n\n" + t("글은 계속 읽으실 수 있습니다.")
    }
}

// ── 나 (옛 앱 meUid · meName · needLogin)
object Me {
    fun uid(): String = Auth.user()?.uid ?: ""
    fun name(): String { val u = Auth.user(); return u?.displayName?.takeIf { it.isNotEmpty() } ?: u?.email?.takeIf { it.isNotEmpty() } ?: t("이름 미등록") }
    /** 로그인해야 되는 일을 눌렀을 때 지나는 문. true 면 「막았다」 */
    suspend fun needLogin(msg: String?): Boolean {
        if (Auth.user() != null) return false
        kr.baetnil.app.ui.Say.tell(t(msg ?: "로그인이 필요합니다"))
        runCatching { kr.baetnil.app.Loc.toLogin?.invoke() }
        return true
    }
}

// ── 쪽 단위 목록 (옛 앱 PAGE_N · pageList · e2eMark · e2eHide) — 쪽을 나누는 셈은 여기 한 곳에만
object Pages {
    private val PAGE_N = mapOf("community" to 30, "market" to 30, "spots" to 100)
    private val cursors = HashMap<String, DocumentSnapshot?>()
    private val E2E_RE = Regex("^e2e-[a-z0-9]+-[ab]@baetnil\\.com$", RegexOption.IGNORE_CASE)
    // ★ 옛 5.73 — 애플 심사용 계정(test@test.com)도 검사 계정과 똑같이 다른 사람에게 안 보이게 한다
    private const val REVIEW_EMAIL = "test@test.com"
    fun amReview(): Boolean = runCatching { (Auth.user()?.email ?: "").lowercase() == REVIEW_EMAIL }.getOrDefault(false)
    fun amE2E(): Boolean = runCatching { E2E_RE.matches(Auth.user()?.email ?: "") || amReview() }.getOrDefault(false)
    fun e2eMark(body: JsonObject): JsonObject = if (amE2E()) JsonObject(body + ("e2e" to JsonPrimitive(true))) else body
    fun e2eHide(rows: List<JsonObject>): List<JsonObject> = if (amE2E()) rows else rows.filter { (it["e2e"] as? JsonPrimitive)?.booleanOrNull != true }
    fun docOf(d: DocumentSnapshot): JsonObject {
        val o = Json.fromFs(d.data) as? JsonObject ?: JsonObject(emptyMap())
        return if (o["id"] == null) JsonObject(o + ("id" to JsonPrimitive(d.id))) else o
    }
    data class Page(val rows: List<JsonObject>, val done: Boolean)
    suspend fun list(name: String, ord: String, more: Boolean): Page {
        val n = PAGE_N[name] ?: 30
        var q: Query = FirebaseFirestore.getInstance().collection(name).orderBy(ord, Query.Direction.DESCENDING)
        // ★ 처음부터 받을 때 옛 자리를 안 지우면 첫 쪽을 건너뛴다
        if (!more) cursors[name] = null
        else cursors[name]?.let { q = q.startAfter(it) }
        val snap = q.limit(n.toLong()).get().await()
        if (snap.documents.isNotEmpty()) cursors[name] = snap.documents.last()
        return Page(e2eHide(snap.documents.map { docOf(it) }), snap.documents.size < n)
    }
}

// ── 받아 둔 목록을 잠시 기억한다 (옛 앱 LIST_TTL · listCache · listFresh · listSet · listDrop · listRows · listDone)
object Lists {
    private const val TTL = 300_000L   // 5분. 더 길게 잡으면 남이 쓴 글이 안 보인다.
    private class C(val at: Long, val rows: List<JsonObject>, val done: Boolean)
    private val cache = HashMap<String, C>()
    val ver = MutableStateFlow(0)
    fun fresh(k: String): Boolean = cache[k]?.let { System.currentTimeMillis() - it.at < TTL } == true
    fun set(k: String, rows: List<JsonObject>, done: Boolean) { cache[k] = C(System.currentTimeMillis(), rows, done); ver.value++ }
    fun drop(k: String? = null) { if (k != null) cache.remove(k) else cache.clear(); ver.value++ }
    fun rows(k: String): List<JsonObject> = cache[k]?.rows ?: emptyList()
    fun done(k: String): Boolean = cache[k]?.done == true
    /** 받아 둔 줄 하나를 바꿔 끼운다 (옛 앱은 같은 객체를 고쳤다 — Object.assign(po, patch)) */
    fun patch(k: String, id: String, f: (JsonObject) -> JsonObject?) {
        val c = cache[k] ?: return
        val rows = c.rows.mapNotNull { if (it.s("id") == id) f(it) else it }
        cache[k] = C(c.at, rows, c.done); ver.value++
    }
    fun unshift(k: String, row: JsonObject) {
        val c = cache[k] ?: C(System.currentTimeMillis(), emptyList(), false)
        cache[k] = C(c.at, listOf(row) + c.rows, c.done); ver.value++
    }
}

// ── 댓글 (옛 앱 window.__cmt) — 글 밖의 방 {coll}/{id}/comments
object Cmt {
    private fun col(coll: String, id: String) = FirebaseFirestore.getInstance().collection(coll).document(id).collection("comments")
    suspend fun list(coll: String, id: String): List<JsonObject> =
        col(coll, id).orderBy("ts").get().await().documents.map { d -> JsonObject(mapOf("id" to JsonPrimitive(d.id)) + (Json.fromFs(d.data) as? JsonObject ?: JsonObject(emptyMap()))) }
    @Suppress("UNCHECKED_CAST")
    suspend fun add(coll: String, id: String, c: JsonObject) {
        col(coll, id).document(c.s("id") ?: "").set(Json.toFs(c) as Map<String, Any?>).await()
        // 목록에서 댓글 수를 보여 주려면 글에도 숫자를 둬야 한다. 서버가 더하게 한다.
        runCatching { FirebaseFirestore.getInstance().collection(coll).document(id).update("cmtN", FieldValue.increment(1)).await() }
        Lists.drop("talk")
    }
    suspend fun del(coll: String, id: String, cid: String) {
        col(coll, id).document(cid).delete().await()
        runCatching { FirebaseFirestore.getInstance().collection(coll).document(id).update("cmtN", FieldValue.increment(-1)).await() }
        Lists.drop("talk")
    }
}

// ── 좋아요 (옛 앱 window.__like · LIKE_LABEL · likedAll · likedOn · likedMark · likeCount)
//   누가 눌렀는지는 문서에 적지 않는다 — 숫자만 문서에 두고, 내가 눌렀는지는 내 폰(bt_likes)에 둔다
object Like {
    val LABEL = mapOf("talk" to "도움됐어요", "post" to "도움됐어요", "spots" to "가봤어요", "market" to "찜", "bp" to "도움됐어요")
    val ver = MutableStateFlow(0)
    private fun all(): JsonObject = PStore.get("bt_likes")?.let { runCatching { Json.parse(it) as? JsonObject }.getOrNull() } ?: JsonObject(emptyMap())
    fun on(kind: String, id: String): Boolean = all()["$kind:$id"] != null
    fun mark(kind: String, id: String, on: Boolean) {
        val o = all().toMutableMap(); val k = "$kind:$id"
        if (on) o[k] = JsonPrimitive(1) else o.remove(k)
        PStore.set("bt_likes", Json.str(JsonObject(o))); ver.value++
    }
    // ★ 0이면 숫자를 아예 안 보인다
    fun count(n: Double?): String { val c = (n ?: 0.0).toLong(); return if (c > 0) " $c" else "" }
    fun text(kind: String, id: String, n: Double?): String = (if (on(kind, id)) "✓ " else "") + t(LABEL[kind] ?: "도움됐어요") + count(n)
    suspend fun set(coll: String, id: String, on: Boolean) {
        val u = Auth.user() ?: throw Exception(t("로그인해야 누를 수 있습니다"))
        val fs = FirebaseFirestore.getInstance()
        val ref = fs.collection(coll).document(id).collection("likes").document(u.uid)
        val had = ref.get().await().exists()
        if (on == had) return                       // 이미 그 상태면 숫자를 건드리지 않는다
        if (on) ref.set(mapOf("ts" to News.isoNow())).await() else ref.delete().await()
        fs.collection(coll).document(id).update("likeN", FieldValue.increment(if (on) 1 else -1)).await()
        Lists.drop("talk")
    }
}

// ── 게시판 (옛 앱 TALK_KINDS · RIDE_* · REGIONS · TALK_HIDE_AT · window.__talk · talkBody · canDelTalk)
object Talk {
    data class K(val v: String, val name: String, val sub: String)
    val KINDS = listOf(
        K("ask", "질문", "질문"),
        K("maint", "정비", "내 배를 고친 이야기 · 고장·수리"),
        K("trip", "항해기", "다녀온 곳"),
        K("gear", "장비", "사서 사용해 본 물건 · 제품 후기"),
        K("free", "잡담", "자유게시판"),
        K("ride", "같이 타기", "같이 탈 사람 구하기 · 탈 자리 구하기"))
    fun kindName(v: String?): String = t(KINDS.firstOrNull { it.v == v }?.name ?: "잡담")
    // 같이 타기 — 금액 칸은 아예 만들지 않는다
    val RIDE_TRIP = listOf(K("air", "근거리 항해", "가볍게 한 바퀴"), K("fish", "낚시 · 출조", ""), K("long", "장거리 항해", "1박 이상"),
        K("race", "시합 · 레이스", ""), K("move", "배 이동", "회항 · 이동"))
    val RIDE_WANT = listOf(K("new", "처음이어도 괜찮습니다", ""), K("exp", "승선 경험 있는 분", ""), K("lic", "면허 소지자", ""),
        K("watch", "야간 당직 가능한 분", ""), K("gear", "낚시 장비 있으신 분", ""))
    val RIDE_COST = listOf(K("none", "없습니다", "제가 냅니다"), K("share", "유류비 분담", "유류비 · 입출항비를 분담합니다"))
    val RIDE_CLOSE = listOf(K("3", "출항 3일 전까지", ""), K("1", "출항 전날까지", ""), K("0", "출항 당일까지", ""))
    // ★ 5.45 — 두 문장을 이어 붙인 글이라 통째로는 사전에 없다. 문장마다 옮긴다
    fun rideLaw(): String = t("돈을 받고 사람을 태우려면 낚시어선업 신고나 마리나선박 대여업 등록이 있어야 합니다. ") +
        t("유류비 분담 정도까지만 입력해 주세요. 금액은 입력할 수 없습니다.")
    fun rideName(arr: List<K>, v: Any?): String { val n = arr.firstOrNull { it.v == v?.toString() }?.name ?: ""; return if (n.isNotEmpty()) t(n) else "" }
    fun today(): String = java.time.LocalDate.now().toString()
    fun rideOver(r: JsonObject?): Boolean { val u = r?.s("until") ?: return false; return u.isNotEmpty() && u < today() }
    fun rideDim(r: JsonObject?): Boolean = r != null && ((r["open"] as? JsonPrimitive)?.booleanOrNull == false || rideOver(r))
    val REGIONS = listOf("경기·인천", "충남", "전북", "전남", "경남", "부산", "울산", "경북", "강원", "제주", "그 밖")
    const val HIDE_AT = 3

    val sort = MutableStateFlow("ts")    // 'ts' 새 글 순 · 'likeN' 도움된 순

    suspend fun list(more: Boolean, ord: String): Pages.Page = Pages.list("community", if (ord == "likeN") "likeN" else "ts", more)
    // 받아 둔 것 + 이어 받기 (옛 앱 listMore)
    suspend fun more() {
        try { val r = list(true, sort.value); Lists.set("talk", Lists.rows("talk") + r.rows, r.done) }
        catch (e: Exception) { kr.baetnil.app.ui.Say.tell(t("더 불러오지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad") }
    }
    suspend fun find(grams: List<String>, n: Int = 60): List<JsonObject> {
        if (grams.isEmpty()) return emptyList()
        val snap = FirebaseFirestore.getInstance().collection("community").whereArrayContainsAny("kw", grams.take(10)).limit(n.toLong()).get().await()
        return Pages.e2eHide(snap.documents.map { d -> JsonObject(mapOf("id" to JsonPrimitive(d.id)) + (Json.fromFs(d.data) as? JsonObject ?: JsonObject(emptyMap()))) })
    }
    @Suppress("UNCHECKED_CAST")
    suspend fun add(body0: JsonObject): String {
        val body = Pages.e2eMark(body0)
        FirebaseFirestore.getInstance().collection("community").document(body.s("id") ?: "").set(Json.toFs(Txt.fsSafe(body)) as Map<String, Any?>).await()
        Lists.drop("talk")
        return body.s("id") ?: ""
    }
    @Suppress("UNCHECKED_CAST")
    suspend fun edit(id: String, patch: JsonObject) {
        FirebaseFirestore.getInstance().collection("community").document(id).set(Json.toFs(Txt.fsSafe(patch)) as Map<String, Any?>, SetOptions.merge()).await()
        Lists.drop("talk")
    }
    suspend fun del(id: String) {
        FirebaseFirestore.getInstance().collection("community").document(id).delete().await()
        Lists.drop("talk")
    }

    // 지우기는 글쓴이 본인 말고 「글 삭제」 운영자도 된다
    fun canDel(po: JsonObject?): Boolean {
        if (po == null) return false
        val me = Me.uid()
        if (me.isNotEmpty() && po.s("by") == me) return true
        return News.isAdmin("postDel")
    }
    // 새 글에는 반응 숫자 자리를 0으로 둔다 — 없으면 「도움이 된 순」 으로 못 줄 세운다
    fun body(kind: String, cc: String, region: String, title: String, blocks: List<JsonObject>, boat: JsonObject?): JsonObject {
        val nm = Me.name()
        return buildJsonObject {
            put("id", Store.newId())
            put("kind", if (KINDS.any { it.v == kind }) kind else "free")
            put("title", title.trim())
            put("blocks", JsonArray(blocks))
            put("body", Txt.blocksText(blocks))
            // ★ 옛 5.69 — 나라(cc) + 그 나라 안 지역 (talkBody 의 ...placeClean)
            Place.clean(cc, region).let { (c, r) -> put("cc", c); put("region", r) }
            put("by", Me.uid())
            put("byName", nm)
            put("boatName", boat?.s("name") ?: "")
            put("likeN", 0)
            put("boatType", Store.BOAT_TYPES[boat?.s("type") ?: ""] ?: "")
            put("ts", News.isoNow())
            put("reports", JsonObject(emptyMap())); put("reportN", 0); put("hidden", false)
            put("cmtN", 0)
            put("kw", JsonArray(Kw.of(title, nm).map { JsonPrimitive(it) }))
            put("comments", JsonArray(emptyList()))
        }
    }
    fun objs(e: JsonElement?): List<JsonObject> = (e as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()
    fun photosOf(po: JsonObject): List<String> = objs(po["blocks"]).filter { it.s("t") == "photo" }.mapNotNull { it.s("v") }
    fun isHidden(po: JsonObject) = (po["hidden"] as? JsonPrimitive)?.booleanOrNull == true
    fun isGone(x: JsonObject) = (x["gone"] as? JsonPrimitive)?.booleanOrNull == true
    // 옛 앱 whoName
    fun whoName(x: JsonObject?): String = if (x != null && isGone(x)) t("탈퇴한 회원") else (x?.s("byName") ?: "")
    fun lastRegion(): String = PStore.get("bt_talkreg") ?: ""
    fun setLastRegion(r: String) = PStore.set("bt_talkreg", r)
}
