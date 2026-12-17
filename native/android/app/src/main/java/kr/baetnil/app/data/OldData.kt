package kr.baetnil.app.data

import kotlinx.serialization.json.*

// ★ HANDOFF 11 — 로그인 없이 쓰던 옛 사용자 자료 옮기기.
//   새 앱은 옛 앱과 같은 번호(kr.baetnil.app)로 그 자리에 깔린다. 옛 앱 기록은 이 기기의 웹 저장소에 남아 있다.
//   숨은 화면(OldWeb)이 그것을 읽어 오면 여기서 폰 DB 와 설정에 옮긴다. 한 번만 한다.
//   ★ 새 앱에 이미 있는 설정은 덮지 않는다. 빈 자리만 채운다. 이미 있는 배는 기록을 한 줄씩 합친다 (옛 keepMine).
//   ★ 옛 앱이 기록을 읽던 순서 그대로다 (initStorage · loadBoatData):
//     IndexedDB 'baetnil' kv 의 boats · curboat · <칸>@<배> (없으면 배가 하나뿐이던 시절의 <칸>),
//     IndexedDB 를 못 열던 기기는 localStorage 의 bt_boats · bt_items · bt_<칸>.
object OldData {
    // ★ 2 — 처음 판(bt_oldmoved)은 로그인한 배의 못 올린 기록을 「올린 것」 으로 넣었고 이미 있는 배는 건너뛰었다.
    //   고친 판은 한 번 더 돈다 (합치기라 두 번 돌아도 새 앱 기록을 덮지 않는다).
    private const val DONE = "bt_oldmoved2"
    fun needed(): Boolean = Store.prefGet(DONE) == null

    // 기록은 아래에서 따로 옮긴다. 정박지 꾸러미는 새 앱이 파일로 받고, 항적 기록 중 표는 새 앱 꼴이 다르다.
    private val REC_KEYS = setOf("bt_items", "bt_trash", "bt_maint", "bt_repair", "bt_voyage", "bt_fuel", "bt_runs", "bt_boats",
        "bt_curboat", "bt_contacts", "bt_vdocs", "bt_checkt", "bt_mrtrash", "bt_lockers", "bt_shapes", "bt_posts", "bt_reviews",
        "bt_scheds", "bt_dgimgs", "bt_unlocked", "bt_welcome", "bt_locked")
    private val SKIP_PRE = listOf("bt_spotpack_", "bt_trk")

    // 옛 앱 migrate — 물품 한 줄을 지금 꼴로 (사진 한 장 photo → photos, 빈 칸 채우기)
    private fun migrateItem(i: JsonObject): JsonObject {
        if ((i["gone"] as? JsonPrimitive)?.booleanOrNull == true) return i
        val o = LinkedHashMap<String, JsonElement>()
        o["box"] = JsonPrimitive(false); o["parentId"] = JsonNull; o["unit"] = JsonPrimitive("")
        o.putAll(i)
        o["photos"] = (i["photos"] as? JsonArray) ?: i["photo"]?.takeIf { it !is JsonNull && !(it is JsonPrimitive && it.content.isEmpty()) }
            ?.let { JsonArray(listOf(it)) } ?: JsonArray(emptyList())
        val u = (i["unit"] as? JsonPrimitive)?.contentOrNull
        o["unit"] = JsonPrimitive(if (u.isNullOrEmpty()) "" else u)
        o.remove("photo")
        return JsonObject(o)
    }

    /** 옮긴 배 수. 글자를 못 읽으면 -1 (다음에 켤 때 다시 한다) */
    suspend fun apply(text: String): Int {
        val d = runCatching { Json.parse(text).jsonObject }.getOrNull() ?: return -1
        val ls = d["ls"] as? JsonObject ?: JsonObject(emptyMap())
        val kv = d["kv"] as? JsonObject ?: JsonObject(emptyMap())
        val idb = (d["idb"] as? JsonPrimitive)?.booleanOrNull == true
        fun lsStr(k: String): String? = (ls[k] as? JsonPrimitive)?.contentOrNull
        fun lsArr(k: String): JsonElement? = lsStr(k)?.let { s -> runCatching { Json.parse(s) }.getOrNull() }
        fun arr(e: JsonElement?): List<JsonObject> = (e as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()

        // ① 기기 칸 — 이름이 같다 (새 앱도 옛 앱 localStorage 이름을 그대로 쓴다)
        for ((k, v) in ls) {
            val s = (v as? JsonPrimitive)?.contentOrNull ?: continue
            if (!k.startsWith("bt_") || k in REC_KEYS || SKIP_PRE.any { k.startsWith(it) } || s.length > 200_000) continue
            if (!Store.prefHas(k)) Store.prefSet(k, s)
        }
        Store.prefGet("bt_theme")?.let { Store.theme.value = it }       // 화면 · 글자 크기는 켤 때 읽어 둔 값이라 다시 맞춘다
        Store.prefGet("bt_fs")?.let { Store.size.value = it }
        // 옛 앱은 글자로, 새 앱은 참·거짓으로 담는 두 칸
        if (lsStr("bt_welcome") == "done" && !Store.prefHas("bt_welcome")) Store.prefBool("bt_welcome", true)
        lsStr("bt_unlocked")?.let { if (!Store.prefHas("bt_locked")) { Store.prefBool("bt_locked", it == "0"); Store.locked.value = it == "0" } }

        // ② 배와 기록
        val boats = arr(if (idb) kv["boats"] else lsArr("bt_boats"))
        val cur = (if (idb) (kv["curboat"] as? JsonPrimitive)?.contentOrNull else lsStr("bt_curboat"))
            ?.takeIf { c -> boats.any { it.s("id") == c } } ?: boats.firstOrNull()?.s("id")
        val have = Store.db.recs().boats().map { it.id }.toSet()
        val fp = d["fp"] as? JsonObject ?: JsonObject(emptyMap())
        fun fpOf(tag: String): Map<String, String> =
            (fp[tag] as? JsonObject)?.mapValues { (it.value as? JsonPrimitive)?.contentOrNull ?: "" } ?: emptyMap()
        fun markOf(e: JsonElement?): JsonObject? = when (e) {
            is JsonObject -> e
            is JsonPrimitive -> e.contentOrNull?.let { runCatching { Json.parse(it).jsonObject }.getOrNull() }
            else -> null
        }
        fun mNum(o: JsonObject?): Double = (o?.get("_m") as? JsonPrimitive)?.doubleOrNull ?: 0.0
        val now = System.currentTimeMillis()
        var n = 0
        for (b in boats) {
            val id = b.s("id") ?: continue
            val had = id in have
            // ★ 새 앱에 이미 있는 배도 건너뛰지 않는다 — 배 정보는 새 앱 것을 두고, 기록은 한 줄씩 합친다 (아래).
            if (!had) Store.db.recs().putBoat(Boat(id, Json.str(b), now))
            // 옛 앱이 마지막으로 올린 자국(mark@<배>). 배가 하나뿐이던 시절 칸을 쓸 때는 그 시절 자국(mark)
            val markNew = markOf(if (idb) kv["mark@$id"] else ls["bt_mark@$id"])
            val markOld = markOf(if (idb) kv["mark"] else ls["bt_mark"])
            val lists = LinkedHashMap<String, List<JsonObject>>()
            val tags = HashMap<String, String>()
            val marks = HashMap<String, JsonObject?>()
            for (coll in Cloud.COLLS) {
                val nm = if (coll == "items") "all" else coll
                val lsn = if (coll == "items") "bt_items" else "bt_$coll"
                var tag: String? = null
                var mark = markNew
                var v: JsonElement? = null
                if (idb) {
                    v = kv["$nm@$id"]; tag = "kv:$nm@$id"
                    // 배별 칸에 없으면 배가 하나뿐이던 시절의 칸 (옛 앱 loadBoatData get) — 지금 배만
                    if ((v == null || v is JsonNull) && id == cur) { v = kv[nm]; tag = "kv:$nm"; if (markNew == null) mark = markOld }
                    // 옛 앱 loadBoatData — 물품이 비었으면 IndexedDB 이전 시절 localStorage bt_items
                    if (coll == "items" && arr(v).isEmpty() && id == cur && lsArr("bt_items") != null) { v = lsArr("bt_items"); tag = "ls:bt_items"; if (markNew == null) mark = markOld }
                } else if (id == cur) {
                    // IndexedDB 를 못 열던 기기 — 옛 saveLocal 은 bt_<칸>@<배> 에 적었다. 그것이 가장 나중 것이다. 없으면 bt_<칸>
                    v = lsArr("$lsn@$id"); tag = "ls:$lsn@$id"
                    if (v == null) { v = lsArr(lsn); tag = "ls:$lsn"; if (markNew == null) mark = markOld }
                }
                var list = arr(v)
                if (coll == "items" || coll == "trash") list = list.map { migrateItem(it) }
                lists[coll] = list
                tag?.let { tags[coll] = it }
                marks[coll] = mark?.get(coll) as? JsonObject
            }
            // 옛 앱 deadIds — 이 배의 휴지통(mrtrash · trash)에 든 번호
            val kinds = mapOf("maint" to listOf("maint","gear","mlog"), "repair" to listOf("repair"), "reviews" to listOf("review"),
                "scheds" to listOf("sched"), "voyage" to listOf("voyage"), "fuel" to listOf("fuel"), "runs" to listOf("run"),
                "contacts" to listOf("contact"), "vdocs" to listOf("vdoc"), "checkt" to listOf("check"))
            fun deadIds(coll: String): Set<String> {
                val s = HashSet<String>()
                kinds[coll]?.let { ks -> lists["mrtrash"].orEmpty().forEach { e ->
                    if (e.s("kind") in ks) (e["data"] as? JsonObject)?.let { dd -> (dd["id"] as? JsonPrimitive)?.contentOrNull?.let { s.add(it) } } } }
                if (coll == "items") lists["trash"].orEmpty().forEach { x -> (x["id"] as? JsonPrimitive)?.contentOrNull?.let { s.add(it) } }
                return s
            }
            val rows = ArrayList<Rec>()
            for (coll in Cloud.COLLS) {
                val list = lists[coll].orEmpty()
                val f = tags[coll]?.let { fpOf(it) } ?: emptyMap()
                val mk = marks[coll]
                val mine = if (had) Store.db.recs().all(id, coll).associateBy { it.id } else emptyMap()
                val ids = HashSet<String>()
                for (o in list) {
                    val rid = (o["id"] as? JsonPrimitive)?.contentOrNull ?: continue
                    ids.add(rid)
                    // 옛 unsentCount — 자국이 없거나 지문이 다르면 아직 못 올린 것이다 → 올라가도록 「고친 것」 으로 둔다
                    val unsent = mk == null || (mk[rid] as? JsonPrimitive)?.contentOrNull != f[rid]
                    val m = mine[rid]
                    if (m == null) { rows.add(Rec(id, coll, rid, Json.str(o), now, dirty = unsent)); continue }
                    // 새 앱에 같은 줄이 있다 — 옛 keepMine 그대로: 나중에 고친 쪽(_m)이 이긴다.
                    //   시각이 같거나 없으면, 옛 앱에서 못 올린 것이면 옛 것을 남긴다. 새 앱에서 고친 것(dirty)은 시각으로만 가른다.
                    val lm = mNum(o); val xm = mNum(runCatching { Json.parse(m.json).jsonObject }.getOrNull())
                    val oldWins = lm > xm || (!m.dirty && !m.deleted && xm <= lm && unsent)
                    if (oldWins) rows.add(Rec(id, coll, rid, Json.str(o), now, dirty = unsent || m.dirty))
                }
                // 옛 앱에서 휴지통으로 보냈는데 클라우드에서 아직 못 지운 것 — 옛 pushNow 는 올린 자국에 있고 기기에 없는 번호를 지웠다.
                //   옛 앱은 휴지통에 든 번호만 되살리지 않았으니(deadIds), 그 번호만 「지운 것」 으로 둔다.
                if (mk != null) {
                    val dead = deadIds(coll)
                    for (rid in mk.keys) {
                        if (rid in ids || rid !in dead) continue
                        val m = mine[rid]
                        if (m != null && m.dirty) continue
                        rows.add(Rec(id, coll, rid, m?.json ?: "{}", now, dirty = false, deleted = true))
                    }
                }
            }
            Store.db.recs().putAll(rows)
            if (!had) n++
        }
        if (Store.cur.value == null && cur != null && n > 0) Store.pick(cur)
        Store.prefSet(DONE, "1")
        return n
    }
}
