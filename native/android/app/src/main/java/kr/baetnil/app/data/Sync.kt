package kr.baetnil.app.data

import kotlinx.serialization.json.*

// ★ 폰 DB ↔ 서버 맞추기. 화면은 이것을 기다리지 않는다 — 폰 DB 를 보고 있다가 바뀌면 저절로 다시 그려진다(Flow).
//   순서는 옛 앱과 같다: ① 받아서 합친다(폰에서 고치고 아직 못 올린 것은 덮지 않는다 — 옛 앱 keepMine)
//                       ② 그다음 올린다(받기 전에 올리면 다른 기기에서 넣은 것을 지울 수 있다 — 옛 앱 4.x 사고)
//   ★ 지운 문서는 서버에 자국이 안 남는다 — 합친 뒤 개수가 서버와 다르면 그 칸만 통째로 다시 받는다(옛 앱과 같다).
class Sync(private val dao: RecDao, private val cloud: Cloud) {

    suspend fun boat(boatId: String) {
        pull(boatId)
        gonePrune(boatId)
        push(boatId)
    }

    // ★ 옛 cloudSeedCheck 가 세는 기록 — 물품 · 휴지통(보이는 것) · 정비 · 수리 · 항해 · 연료 · 가동 · 연락처 · 문서 · 체크리스트 ·
    //   수납칸 · 도형 · 게시판 · 리뷰 · 일정. 물품만 보면 안 된다 (정비·항해일지·체크리스트만 있는 배도 올려야 한다)
    private val SEED_COLLS = listOf("items","maint","repair","voyage","fuel","runs","contacts","vdocs","checkt",
        "lockers","shapes","posts","reviews","scheds")
    private suspend fun live(boatId: String, coll: String) = dao.all(boatId, coll).filter { !it.deleted }
    private suspend fun trashShown(boatId: String) = live(boatId, "trash").count { r ->
        runCatching { Json.parse(r.json).jsonObject }.getOrNull()?.b("gone") != true }
    suspend fun seedCount(boatId: String): Int = SEED_COLLS.sumOf { live(boatId, it).size } + trashShown(boatId)
    // 옛 앱 — 클라우드가 비었으면 기준값이 {} 라서 올리기가 이 기기의 것을 **모두** 올린다. 새 앱은 줄마다 표를 다시 찍는다
    suspend fun markAll(boatId: String) {
        for (coll in Cloud.COLLS) { val rs = dao.all(boatId, coll).filter { !it.deleted && !it.dirty }; if (rs.isNotEmpty()) dao.putAll(rs.map { it.copy(dirty = true) }) }
    }
    // 옛 cloud.push 의 meta/info — 개수는 그때의 물품 · 보이는 휴지통 · 정기점검 · 수리
    suspend fun pushMeta(boatId: String) {
        cloud.pushMeta(boatId, live(boatId, "items").size, trashShown(boatId), live(boatId, "maint").size, live(boatId, "repair").size)
    }

    // ★ 옛 gonePrune — 반 년(180일) 넘은 표(완전삭제 자국 gone)는 걷어낸다. 묘비를 영원히 들고 있지 않는다.
    //   옛 앱은 휴지통 배열에서 빼고 배열째 올렸다. 새 앱은 표 한 줄이 클라우드 문서 하나라서,
    //   그냥 폰에서 지우면 다음 받아오기에 클라우드 것이 되돌아온다 → 「지움」(deleted) 으로 찍어 올린다.
    //   올리기(push)가 클라우드 문서를 지우고, 다 지워지면 폰 줄도 없앤다. 다른 기기는 다음 전체 받기에서 같이 사라진다.
    //   (반 년 지나면 휴지통에 묶어 둔 기록이 되살아날 길은 옛 앱과 같다 — 그때는 그 기록도 다른 기기에서 이미 사라졌다)
    suspend fun gonePrune(boatId: String) {
        val now = System.currentTimeMillis()
        for (coll in listOf("trash", "mrtrash")) dao.all(boatId, coll).forEach { r ->
            if (r.deleted) return@forEach
            val e = runCatching { Json.parse(r.json).jsonObject }.getOrNull() ?: return@forEach
            if (!e.b("gone")) return@forEach
            val at = (e.s("goneAt") ?: e.s("delAt"))?.let { runCatching { java.time.Instant.parse(it).toEpochMilli() }.getOrNull() } ?: return@forEach
            if (now - at > GONE_MS) dao.put(r.copy(deleted = true, dirty = true, updatedAt = now))
        }
    }
    private val GONE_MS = 180L * 86_400_000L

    // 돌려주는 값: 옛 r.seeded — 클라우드에 이 배의 자료가 있는가 (meta/info)
    suspend fun pull(boatId: String): Boolean {
        val seeded = cloud.seeded(boatId)
        val base = dao.states(boatId).associateBy { it.coll }
        val got = cloud.pull(boatId, base)
        for ((coll, p) in got) {
            if (p.mode == "skip" || p.rows == null) continue   // 권한 없는 칸 — 폰 것을 그대로 둔다
            merge(boatId, coll, p)
            if (dao.count(boatId, coll) != p.n) merge(boatId, coll, cloud.pullColl(boatId, coll))
        }
        return seeded
    }

    private suspend fun merge(boatId: String, coll: String, p: Cloud.Pulled) {
        val mine = dao.all(boatId, coll).associateBy { it.id }
        val now = System.currentTimeMillis()
        val seen = HashSet<String>()
        val put = ArrayList<Rec>()
        val dead = deadIds(boatId, coll)
        for ((id, o) in p.rows ?: emptyList()) {
            seen.add(id)
            if (id in dead) continue                                // 휴지통에 있는 것은 되살리지 않는다 (옛 deadIds)
            val m = mine[id]
            if (m != null && (m.dirty || m.deleted)) {
                // 폰에서 고친 것 — 나중에 고친 쪽(_m)이 이긴다 (옛 keepMine 4.87)
                val lm = Json.parse(m.json).jsonObject.n("_m") ?: 0.0
                val cm = o.n("_m") ?: 0.0
                if (cm <= lm) continue
            }
            // 옛 앱 voyKeepLocalTrk — 클라우드 사본이 줄인 항적(trkCut)이면 이 기기에 더 긴 원래 기록이 있을 때 그것을 지킨다
            val row = if (coll == "voyage" && ((o["trkCut"] as? JsonPrimitive)?.doubleOrNull ?: 0.0) > 0) {
                val mt = m?.let { Json.parse(it.json).jsonObject["trk"] as? JsonArray }
                val ot = o["trk"] as? JsonArray
                val x = (o - "trkCut").toMutableMap()
                if (mt != null && mt.size > (ot?.size ?: 0)) x["trk"] = mt
                JsonObject(x)
            } else o
            put.add(Rec(boatId, coll, id, Json.str(row), now))
        }
        dao.putAll(put)
        if (p.mode == "full") {
            // 서버에 없는데 폰에만 있고, 폰에서 새로 만든 것도 아니면 — 다른 기기에서 지운 것이다
            mine.values.filter { it.id !in seen && !it.dirty && !it.deleted }.forEach { dao.drop(boatId, coll, it.id) }
        }
        dao.putState(SyncState(boatId, coll, p.u, p.n))
    }

    // 옛 앱 deadIds — 휴지통(trash·mrtrash)에 든 번호
    private suspend fun deadIds(boatId: String, coll: String): Set<String> {
        val kinds = mapOf("maint" to listOf("maint","gear","mlog"), "repair" to listOf("repair"), "reviews" to listOf("review"),
            "scheds" to listOf("sched"), "voyage" to listOf("voyage"), "fuel" to listOf("fuel"), "runs" to listOf("run"),
            "contacts" to listOf("contact"), "vdocs" to listOf("vdoc"), "checkt" to listOf("check"))
        val s = HashSet<String>()
        kinds[coll]?.let { ks ->
            dao.all(boatId, "mrtrash").forEach { r ->
                val e = Json.parse(r.json).jsonObject
                if (e.s("kind") in ks) (e["data"] as? JsonObject)?.s("id")?.let { s.add(it) }
            }
        }
        if (coll == "items") dao.all(boatId, "trash").forEach { s.add(it.id) }
        return s
    }

    // 옛 COLL_NAME — 못 올린 자료 이름을 말해 줄 때 쓴다
    val COLL_NAME = mapOf("items" to "물품", "trash" to "휴지통", "lockers" to "수납칸", "shapes" to "도형", "dgimgs" to "도면 사진",
        "maint" to "정기점검", "repair" to "수리목록", "mrtrash" to "정비 휴지통", "voyage" to "항해일지",
        "fuel" to "연료 기록", "runs" to "엔진 가동", "contacts" to "연락처", "vdocs" to "문서",
        "checkt" to "출항 전 점검", "posts" to "게시판", "reviews" to "제품 리뷰", "scheds" to "일정", "meta" to "배 정보")

    // 옛 pushNow — 작성 권한이 없어 못 올린 칸은 돌려준다(「동기화됨 (권한 없는 것 제외)」).
    //   다른 까닭으로 막힌 칸은 이름을 말해 준다: 「차단된 자료: {what} — {why}」 ('알 수 없는 오류' 는 아무 도움이 안 된다)
    // meta: 옛 canPush('meta') — '배 정보' 쓰기 권한이 있으면 올릴 때마다 meta/info 도 함께 쓴다 (이것이 있어야 「클라우드에 자료가 있다」)
    suspend fun push(boatId: String, meta: Boolean = false): Set<String> {
        val pend = dao.pending(boatId)
        if (pend.isEmpty()) return emptySet()
        val sets = pend.filter { !it.deleted }.groupBy { it.coll }
            .mapValues { (_, v) -> v.associate { it.id to Json.parse(it.json).jsonObject } }
        val dels = pend.filter { it.deleted }.groupBy { it.coll }.mapValues { (_, v) -> v.map { it.id } }
        val (ok, failed0) = cloud.push(boatId, sets, dels)
        // 올리는 사이에 또 고쳤으면(updatedAt 이 바뀜) 그대로 둔다 — 다음에 또 올린다
        val nowRows = pend.map { it.coll }.toSet().flatMap { dao.all(boatId, it) }.associateBy { it.coll + "/" + it.id }
        pend.filter { it.coll in ok }.forEach { r ->
            val n = nowRows[r.coll + "/" + r.id] ?: return@forEach
            if (n.updatedAt != r.updatedAt) return@forEach
            if (r.deleted) dao.drop(boatId, r.coll, r.id) else dao.put(n.copy(dirty = false))
        }
        val failed = failed0.toMutableMap()
        if (meta) try { pushMeta(boatId) } catch (e: Exception) { if (e is kotlinx.coroutines.CancellationException) throw e; failed["meta"] = e.message ?: e.toString() }
        val denied = failed.filterValues { it.contains("PERMISSION_DENIED", true) || it.contains("permission-denied", true) }.keys
        val bad = failed - denied
        if (bad.isNotEmpty()) throw Exception(kr.baetnil.app.I18n.tsub("차단된 자료: {what} — {why}", mapOf(
            "what" to bad.keys.joinToString(", ") { kr.baetnil.app.I18n.t(COLL_NAME[it] ?: it) }, "why" to bad.values.first())))
        return denied
    }
}
