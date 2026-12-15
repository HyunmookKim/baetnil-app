package kr.baetnil.app.data

import com.google.firebase.firestore.FieldPath
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.t

/*
 * ★ 8d — 내 이름 · 회원 소개(프로필) · 남의 배 게시물의 댓글·추천 (옛 앱 www/index.html 그대로 옮김)
 *   MYNAME_KEY · myNameKey · myNameSet · myName · myNameSave (17191~17255)
 *   PROF_LEVELS · profMine · profCache · PROF_BOAT_MAX · profBlank · profLvOne · profHas · profLvWho · profSave · profLoad (17274~17457)
 *   window.__profile (53744) · BP_COLL · bpKey · bpCmts · bpMeta · bpN · loadBpMeta · loadBpCmts · window.__bp (40661~40695 · 53372)
 *   아이폰 Prof.swift 와 같다.
 */

// ── 내 이름 (옛 앱 myNameKey · myNameSet · myName · myNameSave)
// ★ 4.137 — 이름은 기기가 아니라 계정에 붙는다. 로그인 안 했을 때만 옛 칸(bt_myname)을 쓴다.
object MyName {
    private const val KEY = "bt_myname"
    val ver = MutableStateFlow(0)
    fun key(): String {
        val u = Me.uid()
        return if (u.isNotEmpty()) KEY + "_" + u else KEY
    }
    fun set(): String = (Store.prefGet(key()) ?: "").trim()
    fun get(): String {
        val mine = set()
        if (mine.isNotEmpty()) return mine
        val u = runCatching { Auth.user() }.getOrNull()
        val n = (u?.displayName ?: "").trim()
        if (n.isNotEmpty()) return n
        val em = u?.email ?: ""
        // ★ 애플 가림 메일(@privaterelay.appleid.com)은 이름으로 쓰지 않는다 — 뜻이 없는 글자다
        if (em.isNotEmpty() && !em.contains("@privaterelay.appleid.com")) return em.substringBefore("@")
        return t("이름 미등록")
    }
    // 이름을 바꾸면 내가 든 배의 명부에도 그대로 반영한다 — 두 곳에 따로 적으면 갈라진다
    suspend fun save(v: String?) {
        val nn = (v ?: "").trim().take(20)
        Store.prefSet(key(), nn.ifEmpty { null })
        ver.value++
        val uid = Me.uid()
        if (uid.isEmpty()) return
        val use = get()
        runCatching {
            Store.boats.first().forEach { b ->
                val mem = b["members"] as? JsonObject ?: return@forEach
                if (mem[uid] == null) return@forEach
                val names = (b["memberNames"] as? JsonObject) ?: JsonObject(emptyMap())
                if (names.s(uid) == use) return@forEach
                Store.saveBoat(JsonObject(b + ("memberNames" to JsonObject(names + (uid to JsonPrimitive(use))))))
            }
        }
        // 옛 앱 window.__people.mark({ name }) — 명부(users)에도 이름을 남긴다. 이메일은 담지 않는다
        runCatching {
            FirebaseFirestore.getInstance().collection("users").document(uid)
                .set(mapOf("uid" to uid, "name" to use, "ts" to News.isoNow()), com.google.firebase.firestore.SetOptions.merge()).await()
        }
    }
}

// ── 회원 소개 (옛 앱 PROF_LEVELS · profBlank · profLvOne · profHas · profLvWho · window.__profile)
object Prof {
    data class Lv(val k: String, val name: String, val sub: String)
    val LEVELS = listOf(
        Lv("com", "공개", "로그인한 회원은 누구나 볼 수 있습니다."),
        Lv("boat", "같이 타는 사람만", "선택한 배의 구성원만 볼 수 있습니다."),
        Lv("none", "비공개", "아무도 볼 수 없습니다. 외부로 전송되지 않습니다.")
    )
    const val BOAT_MAX = 3          // 규칙이 배 문서를 읽어 확인한다. get() 은 한 번에 열 번까지.
    val mine = MutableStateFlow<JsonObject?>(null)      // 내 소개 (받아 둔 것)
    private val cache = HashMap<String, JsonObject?>()  // uid → 받아 둔 남의 소개 (한 번 받으면 다시 안 받는다)
    fun blank(): JsonObject = buildJsonObject {
        put("intro", "")
        put("seas", "")
        put("want", "")
        put("lv", "none")
        put("boats", JsonArray(emptyList()))
    }
    fun lvOne(k: String?): Lv = LEVELS.firstOrNull { it.k == k } ?: LEVELS[2]
    // 소개에 적은 것이 하나라도 있나 — 빈 소개를 공개해도 보여 줄 것이 없다
    fun has(p: JsonObject?): Boolean = p != null && listOf("intro", "seas", "want").any { (p.s(it) ?: "").trim().isNotEmpty() }
    fun lvWho(p: JsonObject?): String = when ((p ?: blank()).s("lv")) {
        "com" -> t("소개·자주 타는 바다·가고 싶은 곳은 로그인한 회원 누구나 볼 수 있습니다.")
        "boat" -> t("소개·자주 타는 바다·가고 싶은 곳은 선택한 배의 구성원만 볼 수 있습니다.")
        else -> t("소개·자주 타는 바다·가고 싶은 곳은 아무도 볼 수 없습니다.")
    }
    private fun doc(uid: String) = FirebaseFirestore.getInstance().collection("profiles").document(uid)
    suspend fun one(uid: String): JsonObject? {
        val d = doc(uid).get().await()
        if (!d.exists()) return null
        val o = Json.fromFs(d.data) as? JsonObject ?: JsonObject(emptyMap())
        return JsonObject(mapOf("uid" to JsonPrimitive(uid)) + o)
    }
    @Suppress("UNCHECKED_CAST")
    suspend fun save(o: JsonObject) {
        val uid = Me.uid()
        if (uid.isEmpty()) throw Exception(t("로그인이 필요합니다"))
        val body = JsonObject(o + mapOf("uid" to JsonPrimitive(uid), "ts" to JsonPrimitive(News.isoNow())))
        doc(uid).set(Json.toFs(body) as Map<String, Any?>).await()
        mine.value = o
        cache.remove(uid)
    }
    // 내 소개를 받아 둔다 (로그인할 때 한 번 — 옛 앱 profLoad)
    suspend fun load() {
        val uid = Me.uid()
        if (uid.isEmpty()) {
            mine.value = null
            return
        }
        mine.value = try { one(uid) ?: blank() } catch (e: Exception) { null }
    }
    // 남의 소개 — 못 받으면 예외를 그대로 낸다 (옛 앱 「소개를 불러오지 못했습니다」)
    suspend fun of(uid: String): JsonObject? {
        if (uid == Me.uid()) mine.value?.let { return it }
        if (cache.containsKey(uid)) return cache[uid]
        val p = one(uid)
        cache[uid] = p
        return p
    }
    fun drop() {
        mine.value = null
        cache.clear()
    }
}

// ── 남의 배 게시물의 댓글·추천 (옛 앱 BP_COLL · bpKey · bpMeta · bpN · loadBpMeta · loadBpCmts · window.__bp)
//   항해일지 · 정비수첩 · 리뷰는 배 문서 안의 배열이라, 기록 하나마다 작은 문서(bpMeta/{배}_{기록})를 둔다.
object Bp {
    const val COLL = "bpMeta"
    // 열쇠를 만드는 곳은 여기 하나다. 두 곳에서 만들면 댓글이 딴 자리에 붙는다.
    fun key(boatId: String?, recId: String?): String = (boatId ?: "") + "_" + (recId ?: "")
    val meta = MutableStateFlow<Map<String, JsonObject>>(emptyMap())
    val cmts = MutableStateFlow<Map<String, List<JsonObject>>>(emptyMap())
    fun n(key: String, k: String): Int = ((meta.value[key]?.get(k) as? JsonPrimitive)?.doubleOrNull ?: 0.0).toInt()
    fun setN(key: String, k: String, v: Int) {
        val o = meta.value[key] ?: JsonObject(mapOf("id" to JsonPrimitive(key)))
        meta.value = meta.value + (key to JsonObject(o + (k to JsonPrimitive(maxOf(0, v)))))
    }
    // 이 배 기록들의 숫자를 한 번에 받는다 — 기록마다 부르면 부르는 횟수가 기록 수만큼 는다
    suspend fun loadMeta(x: JsonObject) {
        val boatId = x.s("id") ?: return
        val ids = listOf("voyage", "mlog", "review").flatMap { objsOf(x[it]) }.mapNotNull { it.s("id")?.ifEmpty { null } }.map { key(boatId, it) }
        if (ids.isEmpty()) return
        val out = HashMap<String, JsonObject>()
        ids.chunked(30).forEach { part ->
            runCatching {
                FirebaseFirestore.getInstance().collection(COLL).whereIn(FieldPath.documentId(), part).get().await().documents.forEach { d ->
                    out[d.id] = JsonObject(mapOf("id" to JsonPrimitive(d.id)) + (Json.fromFs(d.data) as? JsonObject ?: JsonObject(emptyMap())))
                }
            }
        }
        meta.value = meta.value + out
    }
    suspend fun loadCmts(boatId: String, recId: String) {
        val k = key(boatId, recId)
        val l = try { Cmt.list(COLL, k) } catch (e: Exception) { cmts.value[k] ?: emptyList() }
        cmts.value = cmts.value + (k to l)
    }
    fun addLocal(k: String, c: JsonObject) {
        cmts.value = cmts.value + (k to ((cmts.value[k] ?: emptyList()) + c))
        setN(k, "cmtN", n(k, "cmtN") + 1)
    }
    fun delLocal(k: String, cid: String) {
        cmts.value = cmts.value + (k to (cmts.value[k] ?: emptyList()).filter { it.s("id") != cid })
        setN(k, "cmtN", n(k, "cmtN") - 1)
    }
}
