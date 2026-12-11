package kr.baetnil.app.data

import kotlinx.serialization.json.*

// ★ 폰 DB ↔ 서버 맞추기. 화면은 이것을 기다리지 않는다 — 폰 DB 를 보고 있다가 바뀌면 저절로 다시 그려진다(Flow).
//   순서는 옛 앱과 같다: ① 받아서 합친다(폰에서 고치고 아직 못 올린 것은 덮지 않는다 — 옛 앱 keepMine)
//                       ② 그다음 올린다(받기 전에 올리면 다른 기기에서 넣은 것을 지울 수 있다 — 옛 앱 4.x 사고)
//   ★ 지운 문서는 서버에 자국이 안 남는다 — 합친 뒤 개수가 서버와 다르면 그 칸만 통째로 다시 받는다(옛 앱과 같다).
class Sync(private val dao: RecDao, private val cloud: Cloud) {

    suspend fun boat(boatId: String) {
        pull(boatId)
        push(boatId)
    }

    suspend fun pull(boatId: String) {
        val base = dao.states(boatId).associateBy { it.coll }
        val got = cloud.pull(boatId, base)
        for ((coll, p) in got) {
            if (p.mode == "skip" || p.rows == null) continue   // 권한 없는 칸 — 폰 것을 그대로 둔다
            merge(boatId, coll, p)
            if (dao.count(boatId, coll) != p.n) merge(boatId, coll, cloud.pullColl(boatId, coll))
        }
    }

    private suspend fun merge(boatId: String, coll: String, p: Cloud.Pulled) {
        val mine = dao.all(boatId, coll).associateBy { it.id }
        val now = System.currentTimeMillis()
        val seen = HashSet<String>()
        val put = ArrayList<Rec>()
        for ((id, o) in p.rows ?: emptyList()) {
            seen.add(id)
            val m = mine[id]
            if (m != null && (m.dirty || m.deleted)) continue      // 폰에서 고친 것이 이긴다 — 곧 올라간다
            put.add(Rec(boatId, coll, id, Json.str(o), now))
        }
        dao.putAll(put)
        if (p.mode == "full") {
            // 서버에 없는데 폰에만 있고, 폰에서 새로 만든 것도 아니면 — 다른 기기에서 지운 것이다
            mine.values.filter { it.id !in seen && !it.dirty && !it.deleted }.forEach { dao.drop(boatId, coll, it.id) }
        }
        dao.putState(SyncState(boatId, coll, p.u, p.n))
    }

    suspend fun push(boatId: String) {
        val pend = dao.pending(boatId)
        if (pend.isEmpty()) return
        val sets = pend.filter { !it.deleted }.groupBy { it.coll }
            .mapValues { (_, v) -> v.associate { it.id to Json.parse(it.json).jsonObject } }
        val dels = pend.filter { it.deleted }.groupBy { it.coll }.mapValues { (_, v) -> v.map { it.id } }
        val (ok, _) = cloud.push(boatId, sets, dels)
        pend.filter { it.coll in ok }.forEach { r ->
            if (r.deleted) dao.drop(boatId, r.coll, r.id) else dao.put(r.copy(dirty = false))
        }
    }
}
