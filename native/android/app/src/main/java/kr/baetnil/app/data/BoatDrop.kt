package kr.baetnil.app.data

import kotlinx.serialization.json.*

/**
 * ★★★ 옛 4.132 dropGuestBoats · 4.137 dropOtherBoats · stashBoat · unstashBoats · boatOwnedBy — 뜻만 담은 문.
 *   기기 DB 는 [Db] 로 받는다 (Store 가 Room 을, 시험이 가짜 DB 를 끼운다).
 *   ★ 지우는 것이 아니라 **내리는 것**이다 — 다시 로그인하면 클라우드에서 그대로 돌아온다. 내 배(선주) · 주인 없는 배는 안 건드린다.
 */
object BoatDrop {
    interface Db {
        suspend fun boats(): List<Boat>
        suspend fun hasPending(boatId: String): Boolean   // 아직 클라우드에 못 올린 기록(고침 · 지움)이 하나라도 있나
        suspend fun dropAll(boatId: String)               // 그 배의 기록 · 받기 기준 · 배 줄 (옛 delBoatData)
        suspend fun dropBoatRow(boatId: String)           // 배 줄만 — 기록은 기기에 그대로 둔다
        suspend fun putBoat(b: Boat)
        fun stashGet(): String?
        fun stashSet(v: String)
    }

    // 옛 boatOwnedBy — members 는 uid → 등급id 지도다. 등급의 owner 표시로 선주를 가린다. 옛 배는 등급이 없고 역할 문자열이 들어 있다
    fun ownedBy(b: JsonObject, uid: String?): Boolean {
        if (uid == null) return true                                  // 로컬 전용
        val mem = b["members"] as? JsonObject
        if (mem.isNullOrEmpty()) return true                          // 아직 클라우드에 안 올라간 배
        val rid = (mem[uid] as? JsonPrimitive)?.contentOrNull
        val rk = rid?.let { (b["ranks"] as? JsonObject)?.get(it) as? JsonObject }
        if (rk != null) return (rk["owner"] as? JsonPrimitive)?.booleanOrNull == true
        return rid == "owner"
    }

    // 옛 dropGuestBoats(lastUid) — 로그아웃하면 남의 배는 이 기기에서 내린다. 내 배는 안 지운다 (이 앱은 로그인 없이도 쓴다). 내린 배 id 들
    suspend fun dropGuest(db: Db, uid: String?): List<String> {
        val gone = db.boats().filter { !ownedBy(Json.parse(it.json).jsonObject, uid) }.map { it.id }
        gone.forEach { runCatching { db.dropAll(it) } }
        return gone
    }

    // 옛 dropOtherBoats — 들어올 때 앞사람 배를 내린다. 주인 없는 배는 이 사람 것이 되므로 안 건드리고, 내가 구성원이 아닌 배만.
    //   ★★★ 아직 클라우드에 못 올린 배는 **지우지 않는다** — 목록에서만 내리고 자료는 넣어 둔다. 주인이 다시 로그인하면 그대로 돌아온다.
    //   (새 앱은 기록마다 못 올린 표가 있다 — 배 정보든 기록이든 못 올린 것이 하나라도 있으면 넣어 둔다)
    suspend fun dropOther(db: Db, uid: String): List<String> {
        val gone = ArrayList<String>()
        for (b in db.boats()) {
            val o = Json.parse(b.json).jsonObject
            val mem = o["members"] as? JsonObject
            if (mem.isNullOrEmpty() || mem.containsKey(uid)) continue
            gone.add(b.id)
            if (b.dirty || db.hasPending(b.id)) { stash(db, o, b.json); db.dropBoatRow(b.id); continue }
            runCatching { db.dropAll(b.id) }
        }
        return gone
    }

    // ★ 웹 5.74 dropLeftBoats — 나를 내보낸 배는 이 기기에서도 내린다. 내보내기 창이 「상대방은 더 이상 이 배의 기록을 볼 수 없습니다」 라고 말한다.
    //   ★ 내가 선주인 배는 절대 건드리지 않는다. 서버가 「너는 이 배의 회원이 아니다」 라고 분명히 답한 배만 내린다 —
    //     인터넷이 끊겼거나 느린 것은 그 답이 아니다 (left 가 true 일 때만). 받은 목록(list)에 있는 배 · 내가 구성원이 아닌 배도 안 건드린다
    suspend fun dropLeft(db: Db, uid: String, list: Set<String>, left: suspend (String) -> Boolean): List<String> {
        val gone = ArrayList<String>()
        for (b in db.boats()) {
            val o = Json.parse(b.json).jsonObject
            if (b.id in list || (o["members"] as? JsonObject)?.containsKey(uid) != true || ownedBy(o, uid)) continue
            val no = try { left(b.id) } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) { false }
            if (no) gone.add(b.id)
        }
        gone.forEach { runCatching { db.dropAll(it) } }
        return gone
    }

    // 넣어 둔 배 — 클라우드에 못 올린 채 내려간 배를 주인 uid 밑에 적어 둔다 (옛 STASH_KEY 'bt_stash')
    private fun stashAll(db: Db): JsonObject = runCatching { Json.parse(db.stashGet() ?: "{}").jsonObject }.getOrDefault(JsonObject(emptyMap()))
    private fun stash(db: Db, o: JsonObject, json: String) {
        val owners = (o["members"] as? JsonObject)?.keys ?: return
        if (owners.isEmpty()) return
        val all = stashAll(db).toMutableMap()
        val id = o.s("id")
        owners.forEach { u ->
            val arr = ((all[u] as? JsonArray) ?: JsonArray(emptyList())).filter { (it as? JsonObject)?.s("id") != id } + Json.parse(json)
            all[u] = JsonArray(arr)
        }
        db.stashSet(Json.str(JsonObject(all)))
    }

    // 옛 unstashBoats — 주인이 돌아왔다. 넣어 둔 배를 도로 꺼낸다 (배 줄을 못 올린 것으로 되돌린다 — 기록은 그대로 있었다)
    suspend fun unstash(db: Db, uid: String, now: Long = System.currentTimeMillis()): Int {
        val all = stashAll(db).toMutableMap()
        val list = (all[uid] as? JsonArray)?.mapNotNull { it as? JsonObject } ?: return 0
        val have = db.boats().map { it.id }.toSet()
        var n = 0
        list.forEach { b ->
            val id = b.s("id") ?: return@forEach
            if (id !in have) { db.putBoat(Boat(id, Json.str(b), now, dirty = true)); n++ }
        }
        all.remove(uid)
        db.stashSet(Json.str(JsonObject(all)))
        return n
    }
}
