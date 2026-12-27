package kr.baetnil.app.data

import com.google.firebase.firestore.FieldPath
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.AggregateSource
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import java.time.Instant

// ★ 서버(파이어스토어)와 주고받기 — 옛 앱(index.html 의 cloud api, 5.44)과 같은 방식·같은 자료 모양.
//   · 받기: 칸마다 지난번 자국(_u) 뒤에 바뀐 것만 받는다. 처음이면 통째로. 서버 개수(n)도 같이 센다.
//   · 올리기: 원래 내용은 그대로 두고 _u(올린 시각)만 얹는다. 칸마다 따로 보낸다(한 칸이 막혀도 나머지는 올라간다).
//   · 권한이 없는 칸은 그 칸만 건너뛴다(사장님 2026-10-06 「권한이 없으면 없는것만 건너뛰어야지」).
class Cloud(private val db: FirebaseFirestore = FirebaseFirestore.getInstance()) {
    companion object {
        val COLLS = listOf("items","trash","maint","repair","voyage","fuel","runs","contacts",
            "vdocs","checkt","mrtrash","lockers","shapes","posts","dgimgs","reviews","scheds")
    }

    // rows = (문서 id, 문서) — id 는 서버 문서 이름을 쓴다(문서 안 id 칸에 기대지 않는다)
    data class Pulled(val mode: String, val rows: List<Pair<String, JsonObject>>?, val n: Long, val u: String)

    private fun rowOf(m: Map<String, Any?>): Pair<JsonObject, String> {
        val o = Json.fromFs(m).jsonObject.toMutableMap()
        val u = (o.remove("_u") as? JsonPrimitive)?.contentOrNull ?: ""
        // 짧은 글자로 올린 항적(trkz)은 받을 때 점으로 되돌린다 (옛 앱 rowsOf 와 같다)
        (o["trkz"] as? JsonPrimitive)?.contentOrNull?.let { z ->
            Track.decode(z)?.let { o["trk"] = Track.toJson(it); o.remove("trkz") }
        }
        return JsonObject(o) to u
    }

    suspend fun myBoats(uid: String): List<JsonObject> =
        db.collection("boats").whereGreaterThan(FieldPath.of("members", uid), "").get().await()
            .documents.map { d -> JsonObject(Json.fromFs(d.data).jsonObject + ("id" to JsonPrimitive(d.id))) }

    // ★ 웹 5.74 __boatLeft — 서버 명단에 정말 내가 없는가 (내보내진 배 가리기 — dropLeftBoats)
    //   배 문서를 바로 읽어 보고 거절당했는지로 가리면 안 된다 — 「손님」 등급은 회원이어도 그 읽기가 거절된다.
    //   「내가 회원인 배」 를 서버에 물어, 이 기기에 담아 둔 답(fromCache)이 아니라 서버의 답일 때만 믿는다.
    suspend fun boatLeft(uid: String, id: String): Boolean {
        val snap = db.collection("boats").whereGreaterThan(FieldPath.of("members", uid), "")
            .get(com.google.firebase.firestore.Source.SERVER).await()
        if (snap.metadata.isFromCache) return false
        return snap.documents.none { it.id == id }
    }

    private suspend fun full(boatId: String, coll: String): Pulled {
        val snap = db.collection("boats").document(boatId).collection(coll).get().await()
        var u = ""
        val rows = snap.documents.map { d -> val (o, du) = rowOf(d.data ?: emptyMap()); if (du > u) u = du; d.id to o }
        return Pulled("full", rows, snap.size().toLong(), u)
    }

    private suspend fun diff(boatId: String, coll: String, base: SyncState): Pulled = coroutineScope {
        val c = db.collection("boats").document(boatId).collection(coll)
        val cnt = async { runCatching { c.count().get(AggregateSource.SERVER).await().count }.getOrNull() }
        val snap = async { c.whereGreaterThan("_u", base.u).get().await() }
        val n = cnt.await() ?: return@coroutineScope full(boatId, coll)
        var u = base.u
        val rows = snap.await().documents.map { d -> val (o, du) = rowOf(d.data ?: emptyMap()); if (du > u) u = du; d.id to o }
        Pulled("diff", rows, n, u)
    }

    suspend fun pull(boatId: String, base: Map<String, SyncState>): Map<String, Pulled> = coroutineScope {
        COLLS.map { coll ->
            coll to async {
                try { base[coll]?.let { diff(boatId, coll, it) } ?: full(boatId, coll) }
                catch (e: com.google.firebase.firestore.FirebaseFirestoreException) {
                    if (e.code == com.google.firebase.firestore.FirebaseFirestoreException.Code.PERMISSION_DENIED)
                        Pulled("skip", null, 0, "") else throw e
                }
            }
        }.associate { (k, v) -> k to v.await() }
    }

    suspend fun pullColl(boatId: String, coll: String): Pulled = full(boatId, coll)

    // ★ 옛 cloud.pull 의 seeded — 이 배의 meta/info 문서가 있으면 「클라우드에 이 배의 자료가 있다」 (옛 meta.exists())
    suspend fun seeded(boatId: String): Boolean = try {
        db.collection("boats").document(boatId).collection("meta").document("info").get().await().exists()
    } catch (e: com.google.firebase.firestore.FirebaseFirestoreException) {
        // 읽을 권한이 없으면 모른다 — 「없다」 로 치지 않는다 (모르는 것을 비었다고 하면 사람이 덮어쓴다)
        if (e.code == com.google.firebase.firestore.FirebaseFirestoreException.Code.PERMISSION_DENIED) true else throw e
    }
    // ★ 옛 cloud.push 의 meta — '배 정보' 쓰기 권한이 있을 때만 (크루원에게는 없다). 개수 네 가지와 올린 시각
    suspend fun pushMeta(boatId: String, itemCount: Int, trashCount: Int, maintCount: Int, repairCount: Int) {
        db.collection("boats").document(boatId).collection("meta").document("info").set(mapOf(
            "updatedAt" to Instant.now().toString(), "itemCount" to itemCount, "trashCount" to trashCount,
            "maintCount" to maintCount, "repairCount" to repairCount)).await()
    }

    // 올리기 — sets: 칸 → (id → 문서), dels: 칸 → id 목록. 돌려주는 값: 올라간 칸 · 실패한 칸
    suspend fun push(boatId: String, sets: Map<String, Map<String, JsonObject>>, dels: Map<String, List<String>>): Pair<Set<String>, Map<String, String>> {
        val stamp = Instant.now().toString().let { if (it.length == 20) it.dropLast(1) + ".000Z" else it.substring(0, 23) + "Z" }
        val ok = HashSet<String>(); val failed = HashMap<String, String>()
        for (coll in (sets.keys + dels.keys)) {
            val ops = (sets[coll]?.map { Triple("set", it.key, it.value) } ?: emptyList()) +
                      (dels[coll]?.map { Triple("del", it, null) } ?: emptyList())
            try {
                ops.chunked(200).forEach { part ->
                    val b = db.batch()
                    part.forEach { (op, id, body) ->
                        val r = db.collection("boats").document(boatId).collection(coll).document(id)
                        if (op == "set") {
                            @Suppress("UNCHECKED_CAST")
                            // ★ 5.40 — 항해 문서는 1MiB 안에 맞춘다 (옛 앱 voyCloudBody). 넘으면 같이 실린 항해까지 통째로 못 올라간다.
                            val doc = if (coll == "voyage") Track.cloudBody(body!!, listOf("boats", boatId, "voyage", id), stamp) else body!!
                            val m = (Json.toFs(doc) as Map<String, Any?>) + ("_u" to stamp)
                            b.set(r, m)
                        } else b.delete(r)
                    }
                    b.commit().await()
                }
                ok.add(coll)
            } catch (e: Exception) { failed[coll] = e.message ?: e.toString() }
        }
        return ok to failed
    }
}
