package kr.baetnil.app.data

import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseAuthRecentLoginRequiredException
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

// ★ 검수 8 — 운영자가 보는 배 목록 한 줄 (옛 앱 boatIndexBody · __boatIndex.put/del · ensureBoatIndex, 5.18)
//   공개하지 않은 배도 운영자가 있다는 것은 알아야 한다. 기록은 담지 않는다 — 이름 · 선종 · 선주 · 인원 · 만든 날만.
object BoatIdx {
    private fun iso() = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date())
    // 옛 ownerRank — 등급 중 owner 표시가 있는 것
    private fun ownerRank(b: JsonObject): JsonObject? =
        (b["ranks"] as? JsonObject)?.entries?.mapNotNull { (k, v) -> (v as? JsonObject)?.let { if (it.containsKey("id")) it else JsonObject(it + ("id" to JsonPrimitive(k))) } }
            ?.sortedBy { it.n("pos") ?: 0.0 }?.firstOrNull { it.b("owner") }
    fun body(b: JsonObject): Map<String, Any?>? {
        b.s("id") ?: return null
        val mem = (b["members"] as? JsonObject) ?: JsonObject(emptyMap())
        val own = ownerRank(b)
        val ownUid = own?.let { o -> mem.entries.firstOrNull { (it.value as? JsonPrimitive)?.contentOrNull == o.s("id") }?.key } ?: ""
        return mapOf("name" to (b.s("name") ?: ""), "type" to (b.s("type") ?: ""),
            "owner" to ownUid, "ownerName" to (((b["memberNames"] as? JsonObject)?.get(ownUid) as? JsonPrimitive)?.contentOrNull ?: ""),
            "memberN" to mem.size.toLong(),
            "createdAt" to b["createdAt"]?.let { Json.toFs(it) }, "updatedAt" to iso())
    }
    private fun fs(): FirebaseFirestore? = runCatching { FirebaseApp.getInstance(); FirebaseFirestore.getInstance() }.getOrNull()
    private fun me(): String? = runCatching { FirebaseApp.getInstance(); FirebaseAuth.getInstance().currentUser?.uid }.getOrNull()
    // 옛 __boatIndex.put — 배를 클라우드에 저장할 때마다 (안 돼도 배 저장은 된 것이다)
    suspend fun put(b: JsonObject): Boolean {
        val db = fs() ?: return false; me() ?: return false
        val body = body(b) ?: return false
        return runCatching { db.collection("boatIndex").document(b.s("id")!!).set(body).await(); true }.getOrDefault(false)
    }
    suspend fun del(id: String) { runCatching { fs()?.collection("boatIndex")?.document(id)?.delete()?.await() } }
    // 옛 ensureBoatIndex — 켤 때 한 번, 내가 선주인 배의 줄을 맞춘다 (5.18 전에 만든 배도 목록에 오르게)
    @Volatile private var done = false
    suspend fun ensure(boats: List<JsonObject>) {
        if (done || me() == null) return
        done = true
        boats.forEach { b -> if (Perm.myRank(b)?.b("owner") == true) put(b) }
    }
}

// ── 배 지우기 (옛 앱 canDelBoat · delBoatData · cloudDelBoat · retryBoatDels · __delBoat)
object BoatDel {
    private const val PEND = "bt_boatdel"
    private val SUBS = listOf("all","items","trash","maint","repair","voyage","fuel","runs",
        "contacts","vdocs","checkt","mrtrash","lockers","shapes","posts","dgimgs","reviews","scheds","meta")
    private fun me(): String? = runCatching { FirebaseApp.getInstance(); FirebaseAuth.getInstance().currentUser?.uid }.getOrNull()

    // 옛 boatOwnedBy — 로그인 안 했거나 아직 클라우드에 안 올라간 배는 내 것이다. 아니면 선주 등급이어야 한다
    fun canDel(b: JsonObject?): Boolean {
        if (b == null) return false
        val uid = me() ?: return true
        val mem = (b["members"] as? JsonObject) ?: return true
        if (mem.isEmpty()) return true
        val rid = (mem[uid] as? JsonPrimitive)?.contentOrNull ?: return false
        val rk = ((b["ranks"] as? JsonObject)?.get(rid) as? JsonObject)
        if (rk != null) return rk.b("owner")
        return rid == "owner"
    }

    private fun pend(): MutableSet<String> = runCatching {
        Json.parse(Store.prefGet(PEND) ?: "[]").jsonArray.mapNotNull { (it as? JsonPrimitive)?.contentOrNull }.toMutableSet()
    }.getOrDefault(mutableSetOf())
    private fun savePend(s: Set<String>) = Store.prefSet(PEND, Json.str(JsonArray(s.map { JsonPrimitive(it) })))

    // 옛 delBoatData — 이 기기에서 그 배의 기록을 모두 지운다
    suspend fun local(id: String) {
        val d = Store.db.recs()
        d.dropBoatRecs(id); d.dropBoatState(id); d.dropBoat(id)
        Store.prefSet("bt_check2_$id", null)
    }

    // 옛 __delBoat — 딸린 기록 · 사진까지 지운다. 'denied' 는 내 배가 아니거나 이미 없는 배
    private suspend fun cloudOnce(id: String): Any = coroutineScope {
        me() ?: return@coroutineScope false
        val db = FirebaseFirestore.getInstance()
        val photos = HashSet<String>()
        fun take(x: Map<String, Any?>?) {
            if (x == null) return
            val o = runCatching { Json.fromFs(x) as? JsonObject }.getOrNull() ?: return
            photos += Photos.urlsOf(o)
            (o["intro"] as? JsonArray)?.let { photos += Photos.urlsOf(JsonObject(mapOf("blocks" to it))) }
        }
        runCatching { val bd = db.collection("boats").document(id).get().await(); if (bd.exists()) take(bd.data) }
        // ★ 5.18 — 열여덟 갈래를 한꺼번에 지운다 (하나씩 하면 느리고, 그 사이 앱을 닫으면 배 문서가 남는다)
        SUBS.map { name -> async {
            runCatching {
                val snap = db.collection("boats").document(id).collection(name).get().await()
                snap.documents.forEach { take(it.data) }
                snap.documents.chunked(200).forEach { part ->
                    val b = db.batch(); part.forEach { b.delete(it.reference) }; b.commit().await()
                }
            }
        } }.awaitAll()
        BoatIdx.del(id)       // 배를 지우기 전에 — 지운 뒤에는 선주인지 가릴 수 없다
        try { db.collection("boats").document(id).delete().await() }
        catch (e: com.google.firebase.firestore.FirebaseFirestoreException) {
            return@coroutineScope if (e.code == com.google.firebase.firestore.FirebaseFirestoreException.Code.PERMISSION_DENIED) "denied" else false
        } catch (e: Exception) { return@coroutineScope false }
        Wipe.dropMinePhotos(photos)     // 배가 지워진 뒤에 — 못 지운 배의 사진을 먼저 치우면 기록이 깨진다
        true
    }
    // 옛 cloudDelBoat — 지울 배를 적어 두고, 다 지워질 때까지 켤 때마다 다시 지운다
    suspend fun cloud(id: String): Boolean {
        savePend(pend() + id)
        val r = runCatching { cloudOnce(id) }.getOrDefault(false)
        if (r == true || r == "denied") { savePend(pend() - id); return true }
        return false
    }
    suspend fun retry() {
        if (me() == null) return
        pend().forEach { cloud(it) }
    }
}

// ── 계정 지우기 (옛 앱 openWipe · doWipe · wipeLocal · window.__account)
//   스토어 두 곳 다 「앱 안에서 계정을 지울 수 있을 것」 을 요구한다.
object Wipe {
    const val WORD = "계정을 삭제합니다"
    private fun me(): String? = runCatching { FirebaseApp.getInstance(); FirebaseAuth.getInstance().currentUser?.uid }.getOrNull()
    private fun fs() = FirebaseFirestore.getInstance()

    // 옛 wipeWordOk — 외국어 사용자는 자기 말로 적어도 받는다
    fun wordOk(v: String, tWord: String): Boolean {
        fun n(x: String) = x.trim().replace(Regex("[.。!！]+$"), "").replace(Regex("\\s+"), " ").lowercase()
        val got = n(v)
        return got.isNotEmpty() && (got == n(WORD) || got == n(tWord))
    }

    // 옛 keepPhotoSet · dropMinePhotos — 내 커뮤니티 글에 들어간 사진은 남긴다 (정비 기록을 글에 넣으면 같은 주소를 쓴다)
    suspend fun dropMinePhotos(urls: Set<String>) {
        if (urls.isEmpty()) return
        val keep = HashSet<String>()
        runCatching {
            val uid = me() ?: return@runCatching
            fs().collection("community").whereEqualTo("by", uid).get().await().documents.forEach { d ->
                (runCatching { Json.fromFs(d.data ?: emptyMap<String, Any?>()) as? JsonObject }.getOrNull())?.let { keep += Photos.urlsOf(it) }
            }
        }
        Photos.dropWait(urls.filter { it !in keep })
    }

    data class Cnt(val del: Int, val keep: Int, val cmt: Int)
    // 옛 __account.minePosts — 세거나(del=false) 탈퇴 처리한다(del=true)
    //   커뮤니티 글 · 댓글은 남기고 글쓴이를 「탈퇴한 회원」 으로 (이름을 비우고 gone). 못 비우면 지운다.
    //   정박지 · 중고 장터는 지운다.
    suspend fun minePosts(del: Boolean): Cnt {
        val uid = me() ?: return Cnt(0, 0, 0)
        var d = 0; var k = 0; var c = 0
        val photos = HashSet<String>()
        for (name in listOf("spots", "market")) {
            val snap = runCatching { fs().collection(name).whereEqualTo("by", uid).get().await() }.getOrNull() ?: continue
            for (doc in snap.documents) {
                if (del) runCatching {
                    doc.reference.delete().await()
                    runCatching { (Json.fromFs(doc.data ?: emptyMap<String, Any?>()) as? JsonObject)?.let { photos += Photos.urlsOf(it) } }
                }
                d++
            }
        }
        if (del) dropMinePhotos(photos)
        runCatching {
            for (doc in fs().collection("community").whereEqualTo("by", uid).get().await().documents) {
                k++
                if (!del) continue
                val kw = Kw.of(doc.getString("title") ?: "")
                try { doc.reference.update(mapOf("byName" to "", "boatName" to "", "gone" to true, "kw" to kw)).await() }
                catch (_: Exception) { runCatching { doc.reference.delete().await() } }
            }
        }
        runCatching {
            for (doc in fs().collectionGroup("comments").whereEqualTo("by", uid).get().await().documents) {
                c++
                if (!del) continue
                try { doc.reference.update(mapOf("byName" to "", "gone" to true)).await() }
                catch (_: Exception) { runCatching { doc.reference.delete().await() } }
            }
        }
        return Cnt(d, k, c)
    }
    // 옛 __account.wipeUserDoc — 명부 · 지점 · 소개
    suspend fun userDoc() {
        val uid = me() ?: return
        for (c in listOf("users", "userPrefs", "profiles")) runCatching { fs().collection(c).document(uid).delete().await() }
    }
    // 옛 __account.removeAuth — 오래된 로그인으로는 못 지운다 → 'relogin'
    suspend fun removeAuth(): String {
        val u = runCatching { FirebaseApp.getInstance(); FirebaseAuth.getInstance().currentUser }.getOrNull() ?: return "none"
        return try { u.delete().await(); "ok" }
        catch (_: FirebaseAuthRecentLoginRequiredException) { "relogin" }
        catch (_: Exception) { "fail" }
    }
    // 옛 wipeLocal — 이 기기에 남은 것 (bt_ 칸 · IndexedDB 'baetnil' · 사진 저장분).
    //   ★ 옛 앱 웹 저장소도 지운다 — 남겨 두면 다시 켤 때 옛 자료 옮기기가 지운 계정의 기록을 되살린다.
    suspend fun local(c: Context) {
        runCatching { kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { Store.db.clearAllTables() } }
        runCatching { c.getSharedPreferences("baetnil", Context.MODE_PRIVATE).edit().clear().putString("bt_oldmoved2", "1").commit() }
        runCatching { kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Main) { android.webkit.WebStorage.getInstance().deleteAllData() } }
        Photos.wipeKept()
        runCatching { FirebaseFirestore.getInstance().terminate().await(); FirebaseFirestore.getInstance().clearPersistence().await() }
    }
}
