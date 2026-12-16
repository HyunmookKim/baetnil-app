package kr.baetnil.app.data

import kotlinx.serialization.json.*

// ★ HANDOFF 11 — 로그인 없이 쓰던 옛 사용자 자료 옮기기.
//   새 앱은 옛 앱과 같은 번호(kr.baetnil.app)로 그 자리에 깔린다. 옛 앱 기록은 이 기기의 웹 저장소에 남아 있다.
//   숨은 화면(OldWeb)이 그것을 읽어 오면 여기서 폰 DB 와 설정에 옮긴다. 한 번만 한다.
//   ★ 새 앱에 이미 있는 배 · 설정은 덮지 않는다. 빈 자리만 채운다.
//   ★ 옛 앱이 기록을 읽던 순서 그대로다 (initStorage · loadBoatData):
//     IndexedDB 'baetnil' kv 의 boats · curboat · <칸>@<배> (없으면 배가 하나뿐이던 시절의 <칸>),
//     IndexedDB 를 못 열던 기기는 localStorage 의 bt_boats · bt_items · bt_<칸>.
object OldData {
    private const val DONE = "bt_oldmoved"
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
        val now = System.currentTimeMillis()
        var n = 0
        for (b in boats) {
            val id = b.s("id") ?: continue
            if (id in have) continue                       // 새 앱에 이미 있는 배는 건드리지 않는다
            // 주인이 없는 배 = 로그인 없이 혼자 쓰던 배. 기록이 이 기기에만 있으니 로그인하면 올라가도록 「고친 것」 으로 둔다.
            //   주인이 있는 배는 클라우드에 있다. 로그인하면 클라우드 것과 맞춘다 (덮지 않는다).
            val solo = (b["members"] as? JsonObject).isNullOrEmpty()
            Store.db.recs().putBoat(Boat(id, Json.str(b), now))
            val rows = ArrayList<Rec>()
            for (coll in Cloud.COLLS) {
                val nm = if (coll == "items") "all" else coll
                var v: JsonElement? = if (idb) kv["$nm@$id"] else null
                // 배별 칸에 없으면 배가 하나뿐이던 시절의 칸 (옛 앱 loadBoatData get) — 지금 배만
                if ((v == null || v is JsonNull) && id == cur) v = if (idb) kv[nm] else lsArr(if (coll == "items") "bt_items" else "bt_$coll")
                var list = arr(v)
                if (coll == "items" || coll == "trash") list = list.map { migrateItem(it) }
                for (o in list) {
                    val rid = (o["id"] as? JsonPrimitive)?.contentOrNull ?: continue
                    rows.add(Rec(id, coll, rid, Json.str(o), now, dirty = solo))
                }
            }
            Store.db.recs().putAll(rows)
            n++
        }
        if (Store.cur.value == null && cur != null && n > 0) Store.pick(cur)
        Store.prefSet(DONE, "1")
        return n
    }
}
