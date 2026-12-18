package kr.baetnil.app.data

import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.t
import java.io.File

// ★ 옛 앱 파일로 저장 · 파일에서 불러오기 그대로 (BT_DIR · BT_SPOTS · saveHere · backupData · restoreData)
//   · 파일 모양은 옛 앱과 똑같다 — 옛 앱에서 저장한 파일을 새 앱이 읽고, 새 앱에서 저장한 파일을 옛 앱이 읽는다.
//   · 백업은 「어디에 둘까」를 묻지 않는다 (옛 4.128 사장님 말씀). 늘 같은 자리에 말없이 넣는다.
//   · 폴더 이름은 영어 — 파일 탐색기나 PC 로 옮길 때 한글 폴더는 깨진다. 이름은 여기 한 곳에서만 정한다.
object Backup {
    const val DIR = "Baetnil"
    class Res(val where: String, val why: String)

    private fun sid(e: JsonElement?): String? = (e as? JsonPrimitive)?.let { if (it is JsonNull) null else it.content }
    private fun arr(e: JsonElement?): List<JsonObject>? = (e as? JsonArray)?.mapNotNull { it as? JsonObject }

    // ── 옛 saveHere — 안드로이드는 판이 올라갈수록 앱이 쓸 수 있는 자리를 좁혀 왔다. 위에서부터 내려가 본다.
    //    맨 끝(앱 내)은 앱 제 집이라 어디서든 써진다 — 최소한 백업이 사라지지는 않는다.
    suspend fun saveHere(c: Context, sub: String, name: String, mime: String, text: String): Res = withContext(Dispatchers.IO) {
        val path = "$DIR/$sub"
        var last = ""
        // ① 문서
        try { docs(c, path, name, mime, text); return@withContext Res(t("문서") + "/" + path, "") }
        catch (e: Throwable) { last = e.message ?: e.toString() }
        // ② 휴대폰 저장공간 · ③ 앱 파일 · ④ 앱 내
        val spots = listOf<Pair<String, () -> File?>>(
            "휴대폰 저장공간" to { @Suppress("DEPRECATION") Environment.getExternalStorageDirectory() },
            "앱 파일" to { c.getExternalFilesDir(null) },
            "앱 내" to { c.filesDir })
        for ((n, dir) in spots) {
            try {
                val base = dir() ?: throw IllegalStateException("no dir")
                val d = File(base, path); d.mkdirs()
                File(d, name).writeText(text)
                return@withContext Res(t(n) + "/" + path, "")
            } catch (e: Throwable) { last = e.message ?: e.toString() }
        }
        Res("", last.ifEmpty { "no place" }.take(140))
    }

    // 문서/Baetnil/<sub> — 안드로이드 10 부터는 MediaStore 로, 그 앞은 문서 폴더에 바로 (권한이 없으면 실패하고 다음 자리로 간다)
    private fun docs(c: Context, path: String, name: String, mime: String, text: String) {
        if (Build.VERSION.SDK_INT >= 29) {
            val rel = Environment.DIRECTORY_DOCUMENTS + "/" + path + "/"
            val cr = c.contentResolver
            val coll = MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            // 옛 앱 writeFile 처럼 같은 이름이 있으면 덮어쓴다 (이 앱이 만든 것만 보인다)
            val have = cr.query(coll, arrayOf(MediaStore.MediaColumns._ID),
                MediaStore.MediaColumns.RELATIVE_PATH + "=? AND " + MediaStore.MediaColumns.DISPLAY_NAME + "=?", arrayOf(rel, name), null
            )?.use { cu -> if (cu.moveToFirst()) android.content.ContentUris.withAppendedId(coll, cu.getLong(0)) else null }
            val u = have ?: cr.insert(coll, ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, rel)
            }) ?: throw IllegalStateException("insert failed")
            (cr.openOutputStream(u, "wt") ?: throw IllegalStateException("open failed")).use { it.write(text.toByteArray()) }
        } else {
            @Suppress("DEPRECATION")
            val d = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS), path)
            d.mkdirs()
            File(d, name).writeText(text)
        }
    }

    // ── 옛 backupData — 지금 배의 기록을 파일 하나로. (배를 지우기 전에는 그 배를 넣어 부른다)
    suspend fun build(boatId: String?): Pair<String, String> {
        val b = boatId ?: Store.cur.value
        val boats = Store.db.recs().boats().map { Json.parse(it.json) }
        val boat = b?.let { Store.boatDoc(it) }
        suspend fun coll(k: String): JsonArray = JsonArray(if (b == null) emptyList() else Store.allRecs(b, k))
        val now = java.util.Date()
        val iso = java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", java.util.Locale.US)
            .apply { timeZone = java.util.TimeZone.getTimeZone("UTC") }.format(now)
        val data = buildJsonObject {
            put("app", "baetnil"); put("date", iso)
            put("boat", boat ?: JsonNull); put("boats", JsonArray(boats))
            for (k in listOf("items", "trash", "maint", "repair", "voyage", "fuel", "runs", "contacts", "vdocs", "checkt", "mrtrash",
                "lockers", "shapes", "posts", "reviews", "scheds", "dgimgs")) put(k, coll(k))
            // ★ 5.6 — 날씨·물때 지점도 함께 담는다
            put("spots", JsonArray(Spots.list()))
            put("wxcur", Spots.cur() ?: JsonNull)
        }
        // ★ 한글 파일 이름은 메일로 보내거나 다른 기기로 옮길 때 깨진다
        val name = "baetnil-backup-" + java.text.SimpleDateFormat("yyyyMMdd", java.util.Locale.US).format(now) + ".json"
        return name to Json.str(data)
    }

    // ── 옛 restoreData — 읽기 (묻기 전)
    class Plan(val data: JsonObject, val valid: List<JsonObject>, val useLockers: List<JsonObject>?, val msg: String)

    fun read(c: Context, text: String, curItems: Int, curLockers: List<JsonObject>): Plan {
        val root = Json.parse(text)
        val data = root as? JsonObject ?: JsonObject(emptyMap())
        val all = (if (root is JsonArray) root else data["items"]) as? JsonArray ?: throw IllegalArgumentException(t("지원되지 않는 파일 형식"))
        val list = all.mapNotNull { it as? JsonObject }
        // 칸을 먼저 되살린다. 칸 없이 물품만 넣으면 전부 갈 곳을 잃는다.
        val bk = arr(data["lockers"])
        val restored = if (!bk.isNullOrEmpty()) bk else if (curLockers.isNotEmpty()) curLockers else null
        val valid = list.filter { !sid(it["lockerId"]).isNullOrEmpty() && !sid(it["name"]).isNullOrEmpty() }
        // 예전 백업에는 칸 정보가 없다. 옛 기본 71칸과 맞아떨어지면 그것을 쓴다.
        var use = restored
        if (use == null) {
            val seed = kr.baetnil.app.ui.Dg.lockerSeed(c)
            val ids = seed.mapNotNull { sid(it["id"]) }.toSet()
            if (valid.any { sid(it["lockerId"]) in ids }) use = seed
        }
        val lids = use?.mapNotNull { sid(it["id"]) }?.toSet()
        val stray = if (lids != null) valid.count { sid(it["lockerId"]) !in lids } else valid.size
        var msg = I18n.tsub("파일에서 {n}개 물품을 불러옵니다. 현재 목록({cur}개)은 교체됩니다.", mapOf("n" to valid.size, "cur" to curItems))
        if (use != null) msg += "\n" + I18n.tsub("수납칸 {n}개도 함께 복원합니다.", mapOf("n" to use.size))
        arr(data["shapes"])?.takeIf { it.isNotEmpty() }?.let { msg += "\n" + I18n.tsub("도면에 그린 도형 {n}개도 함께 복원합니다.", mapOf("n" to it.size)) }
        if (stray > 0) msg += "\n\n" + I18n.tsub("이 중 {n}개는 해당하는 수납칸이 없습니다. 삭제하지 않고 그대로 두니, 도면을 만든 뒤 옮겨 주세요.", mapOf("n" to stray))
        msg += "\n" + t("계속할까요?")
        return Plan(data, valid, use, msg)
    }

    // 한 칸을 통째로 갈아 끼운다 — 없어진 줄은 지운 것으로(서버에서도 지운다), 들어온 줄은 고친 것으로(서버로 올린다)
    internal suspend fun replace(boat: String, coll: String, list: List<JsonObject>) {
        val now = System.currentTimeMillis()
        val ids = HashSet<String>()
        val rows = ArrayList<Rec>()
        for (o in list) {
            val id = sid(o["id"]) ?: continue
            ids.add(id)
            rows.add(Rec(boat, coll, id, Json.str(JsonObject(o + ("_m" to JsonPrimitive(now)))), now, dirty = true))
        }
        for (r in Store.db.recs().all(boat, coll)) if (r.id !in ids && !r.deleted) rows.add(r.copy(deleted = true, dirty = true, updatedAt = now))
        Store.db.recs().putAll(rows)
    }

    /** 옛 restoreData — 물어본 뒤 갈아 끼운다. 끝난 뒤 알릴 글을 돌려준다. */
    suspend fun apply(p: Plan): String {
        val b = Store.cur.value ?: return ""
        val d = p.data
        p.useLockers?.let { replace(b, "lockers", it) }
        // 사용자가 그린 도형 · 게시판. 비어 있으면 지금 것을 건드리지 않는다 — 빈 배열로 덮어쓰면 사라진다.
        arr(d["shapes"])?.takeIf { it.isNotEmpty() }?.let { replace(b, "shapes", it) }
        arr(d["posts"])?.takeIf { it.isNotEmpty() }?.let { replace(b, "posts", it) }
        // 도면 이미지: 백업에 있으면 그것을, 없으면 비운다 (칸이 기본 71칸이면 기본 도면이 저절로 나온다 — 옛 seedDgIfNeeded)
        replace(b, "dgimgs", arr(d["dgimgs"]) ?: emptyList())
        val ids = p.valid.mapNotNull { sid(it["id"]) }.toSet()
        val items = p.valid.map { OldData.migrateItem(it) }.map { i ->
            val pid = sid(i["parentId"])
            JsonObject(i + mapOf(
                "id" to (i["id"]?.takeIf { sid(it) != null } ?: JsonPrimitive(Store.newId())),
                "parentId" to (if (pid != null && pid in ids) i["parentId"]!! else JsonNull)))
        }
        replace(b, "items", items)
        arr(d["trash"])?.let { replace(b, "trash", it.map { x -> OldData.migrateItem(x) }) }
        arr(d["maint"])?.takeIf { it.isNotEmpty() }?.let { replace(b, "maint", it) }
        arr(d["repair"])?.let { replace(b, "repair", it) }
        arr(d["voyage"])?.let { replace(b, "voyage", it) }
        arr(d["fuel"])?.let { replace(b, "fuel", it) }
        // 빈 runs 가 기존 엔진 기록을 지우지 않도록 (First45 백업은 runs 를 빈 배열로 내보내는 경우가 있다)
        arr(d["runs"])?.takeIf { it.isNotEmpty() }?.let { replace(b, "runs", it) }
        arr(d["contacts"])?.let { replace(b, "contacts", it) }
        arr(d["vdocs"])?.let { replace(b, "vdocs", it) }
        arr(d["checkt"])?.takeIf { it.isNotEmpty() }?.let { replace(b, "checkt", it) }
        arr(d["mrtrash"])?.let { replace(b, "mrtrash", it) }
        arr(d["reviews"])?.let { replace(b, "reviews", it) }
        arr(d["scheds"])?.let { replace(b, "scheds", it) }
        // ★ 5.6 — 날씨·물때 지점. 빈 배열로 덮어쓰지 않는다 — 옛 백업에는 이 칸이 아예 없다.
        arr(d["spots"])?.takeIf { it.isNotEmpty() }?.let { Spots.restore(it, d["wxcur"] as? JsonObject) }
        Store.kick(); Pub.refresh()
        // 옛 strayItems — 칸을 잃었거나 부모 상자가 없어진 물품
        val lids = Store.allRecs(b, "lockers").mapNotNull { sid(it["id"]) }.toSet()
        val itemsNow = Store.allRecs(b, "items")
        val now = itemsNow.filter { (it["gone"] as? JsonPrimitive)?.booleanOrNull != true }
        val alive = now.mapNotNull { sid(it["id"]) }.toSet()
        val left = now.count { i ->
            val l = sid(i["lockerId"]); val pid = sid(i["parentId"])
            l.isNullOrEmpty() || l !in lids || (pid != null && pid !in alive)
        }
        val trashN = Store.allRecs(b, "trash").size
        return I18n.tsub("복원 완료: {n}개 물품", mapOf("n" to itemsNow.size)) +
            (if (trashN > 0) I18n.tsub(" (휴지통 {n}개)", mapOf("n" to trashN)) else "") +
            (if (left > 0) "\n\n" + I18n.tsub("수납칸이 지정되지 않은 물품이 {n}개 있습니다. 목록에는 표시되며, 도면을 만든 후 옮길 수 있습니다.", mapOf("n" to left)) else "")
    }
}
