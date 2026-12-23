package kr.baetnil.app.data

import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.Query
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*

/*
 * 운영자 화면이 서버와 주고받는 것 — 옛 앱 window.__report · __boatIndex · __people · __admin · __bans · __support ·
 *   e2eUids · e2eHideAdmin 그대로. 읽기·쓰기를 막는 것은 서버 규칙이다 (운영자만 읽힌다).
 * ★★★ 5.30 — 자동검사 계정 것은 운영자 화면(회원·신고·배·고객센터)에도 안 보인다 (사장님 2026-10-01).
 *   검사 계정은 명부(users)에 e2e 표를 남기고, 표가 생기기 전 것은 이름(「자동검사」)으로 알아본다. 검사 계정끼리는 서로 보인다.
 */
object Adm {
    private fun db() = FirebaseFirestore.getInstance()
    private fun row(id: String, idKey: String, data: Map<String, Any?>?): JsonObject =
        JsonObject((Json.fromFs(data) as? JsonObject ?: JsonObject(emptyMap())) + (idKey to JsonPrimitive(id)))

    private val E2E_NAME = Regex("자동검사|심사용")   // ★ 옛 5.73 — 「심사용 배」 처럼 표가 생기기 전에 남은 심사용 것도 이름으로
    private fun e2eNamed(x: JsonObject): Boolean =
        listOf(x.s("name"), x.s("title"), x.s("boatName"), x.s("byName"), x.s("ownerName"), (x["snap"] as? JsonObject)?.s("title"))
            .any { E2E_NAME.containsMatchIn(it ?: "") }
    private var uidCache: Set<String>? = null
    private var uidAt = 0L
    private suspend fun e2eUids(): Set<String> {
        uidCache?.let { if (System.currentTimeMillis() - uidAt < 60000) return it }
        val set = HashSet<String>()
        runCatching { db().collection("users").get().await().documents.forEach { d -> if (d.getBoolean("e2e") == true) set.add(d.id) } }
        runCatching {
            db().collection("boatIndex").get().await().documents.forEach { d ->
                val o = d.getString("owner") ?: ""
                if (E2E_NAME.containsMatchIn(d.getString("name") ?: "") && o.isNotEmpty()) set.add(o)
            }
        }
        uidCache = set; uidAt = System.currentTimeMillis()
        return set
    }
    // 운영자 화면용 — 검사 계정 것을 뺀다 (검사 계정이 보면 그대로 둔다) (옛 앱 e2eHideAdmin)
    private suspend fun hide(rows: List<JsonObject>, keys: List<String>): List<JsonObject> {
        if (Pages.amE2E()) return rows
        val set = e2eUids()
        return rows.filter { x ->
            if ((x["e2e"] as? JsonPrimitive)?.booleanOrNull == true || e2eNamed(x)) false
            else keys.none { k -> x.s(k)?.let { it.isNotEmpty() && it in set } == true }
        }
    }
    private suspend fun all(coll: String, idKey: String): List<JsonObject> =
        db().collection(coll).get().await().documents.map { d -> row(d.id, idKey, d.data) }

    // ── 신고함 (옛 앱 __report.list · done)
    suspend fun reports() = hide(all("reports", "id"), listOf("by"))
    suspend fun reportDone(id: String, on: Boolean) {
        db().collection("reports").document(id).update("status", if (on) "done" else "new").await()
    }
    // ── 공개하지 않은 배도 있다는 것은 보인다 — 이름·선종·선주·인원·만든 날만 (옛 앱 __boatIndex.list)
    suspend fun boatIndex() = hide(all("boatIndex", "id"), listOf("owner"))
    // ── 사람 명부 (옛 앱 __people)
    suspend fun people() = hide(all("users", "uid"), listOf("uid"))
    suspend fun person(uid: String): JsonObject? =
        db().collection("users").document(uid).get().await().takeIf { it.exists() }?.let { row(it.id, "uid", it.data) }
    // ── 운영자 (옛 앱 __admin)
    suspend fun admins() = all("admins", "uid")
    suspend fun adminOne(uid: String): JsonObject? =
        db().collection("admins").document(uid).get().await().takeIf { it.exists() }?.let { row(it.id, "uid", it.data) }
    suspend fun adminSet(uid: String, body: Map<String, Any>) { db().collection("admins").document(uid).set(body, SetOptions.merge()).await() }
    suspend fun adminRemove(uid: String) { db().collection("admins").document(uid).delete().await() }
    // ── 글쓰기 차단 (옛 앱 __bans)
    suspend fun bans() = all("bans", "uid")
    suspend fun banOne(uid: String): JsonObject? =
        db().collection("bans").document(uid).get().await().takeIf { it.exists() }?.let { row(it.id, "uid", it.data) }
    suspend fun banSet(uid: String, body: Map<String, Any>) { db().collection("bans").document(uid).set(body, SetOptions.merge()).await() }
    suspend fun banRemove(uid: String) { db().collection("bans").document(uid).delete().await() }
    // ── 고객센터 (옛 앱 __support.list · edit)
    suspend fun support(): List<JsonObject> = hide(
        db().collection("support").orderBy("ts", Query.Direction.DESCENDING).limit(300).get().await().documents
            .map { d -> Json.fromFs(d.data) as? JsonObject ?: JsonObject(emptyMap()) }, listOf("by"))
    suspend fun supportEdit(id: String, patch: Map<String, Any>) { db().collection("support").document(id).set(patch, SetOptions.merge()).await() }

    // 사람을 가리키는 짧은 표 — 이메일 대신 이것을 쓴다 (옛 앱 uidTail)
    fun uidTail(u: String?): String = if (u.isNullOrEmpty()) "" else "·" + u.takeLast(6)
}
