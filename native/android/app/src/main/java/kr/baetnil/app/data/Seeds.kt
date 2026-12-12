package kr.baetnil.app.data

import kotlinx.serialization.json.*
import kr.baetnil.app.t

// ★ 옛 앱이 새 배에 까는 기본값 — 옛 앱과 한 글자도 다르면 안 된다(서버 규칙이 이 모양을 본다).
object Seeds {
    // 옛 앱 PERMS 차례 그대로
    val PERMS = listOf("stow","diagram","maint","voyage","fuel","contact","check","sched","task","board",
        "roster","dues","boat","members","ranks","backup","publish","report")

    private data class R(val pos: Int, val name: String, val all: String, val over: Map<String, String> = emptyMap(), val owner: Boolean = false)
    // 옛 앱 RANK_SEED
    private val SEED = listOf(
        R(0, "선주", "full", owner = true),
        R(1, "공동 관리자", "write", mapOf("ranks" to "none", "backup" to "full", "members" to "write", "dues" to "write")),
        R(2, "정비 담당", "view", mapOf("maint" to "full", "check" to "full", "task" to "write", "diagram" to "write",
            "members" to "none", "ranks" to "none", "backup" to "none", "publish" to "none", "dues" to "none")),
        R(3, "크루", "view", mapOf("check" to "write", "task" to "view", "board" to "write",
            "members" to "none", "ranks" to "none", "backup" to "none", "publish" to "none", "dues" to "none", "roster" to "view")),
        R(4, "손님", "none", mapOf("stow" to "view", "board" to "view")),
    )

    // ── 옛 앱 기본 목록 (ci/seeds-extract.js 가 빌드 때 옛 앱에서 그대로 뽑은 assets/i18n/seeds.json)
    //    옛 앱이 t('…') 로 감싼 글자는 앞에 \u0001 이 붙어 있다 → 깔 때 지금 말로 바꾼다(옛 앱도 깔 때 바꿨다).
    private var raw: JsonObject? = null
    private fun data(): JsonObject = raw ?: runCatching {
        Json.parse(kr.baetnil.app.I18n.app().assets.open("i18n/seeds.json").bufferedReader().use { it.readText() }).jsonObject
    }.getOrDefault(JsonObject(emptyMap())).also { raw = it }
    private fun tr(e: JsonElement): JsonElement = when (e) {
        is JsonObject -> JsonObject(e.mapValues { tr(it.value) })
        is JsonArray -> JsonArray(e.map { tr(it) })
        is JsonPrimitive -> if (e.isString && e.content.startsWith("\u0001")) JsonPrimitive(t(e.content.substring(1))) else e
        else -> e
    }
    private fun list(k: String): List<JsonObject> = (data()[k] as? JsonArray)?.map { tr(it).jsonObject } ?: emptyList()
    private fun typeBase(t: String) = if (t == "fishery") "fishing" else t
    // 옛 앱 maintDefaults — 공통 + 선종별
    fun maint(type: String): List<JsonObject> {
        val by = data()["MAINT_BY_TYPE"] as? JsonObject
        val tb = typeBase(type).let { if (by?.containsKey(it) == true) it else "other" }
        return list("MAINT_COMMON") + ((by?.get(tb) as? JsonArray)?.map { tr(it).jsonObject } ?: emptyList())
    }
    // 옛 앱 checkDefaults — 그 나라 것만(cc 없는 줄은 모두)
    fun checks(cc: String): List<JsonObject> = list("CHECK_DEFAULTS").filter { it.s("cc").let { c -> c == null || c == cc } }
    // 옛 앱 contactDefaults — 공통 + 나라별
    fun contacts(cc: String): List<JsonObject> =
        list("CONTACT_COMMON") + (((data()["CONTACT_BY_CC"] as? JsonObject)?.get(cc) as? JsonArray)?.map { tr(it).jsonObject } ?: emptyList())

    // 옛 앱 SPOT_SEED (정박지 152곳 — i 아이디 · n 이름 · la 위도 · lo 경도 …) · HAT_BUILTIN (약최고고조위 기준지역 — name · lat · lon)
    fun spotSeed(): List<JsonObject> = list("SPOT_SEED")
    fun hatBuiltin(): List<JsonObject> = list("HAT_BUILTIN")
    // 옛 앱 표 그대로 (정박지 — SPOT_NM · SPOT_NOTE · JP_PREF · BORDER · KANA_어두 · KANA_어중). 말을 바꾸지 않고 날것으로 준다
    fun table(k: String): JsonObject = (data()[k] as? JsonObject) ?: JsonObject(emptyMap())

    // 옛 앱 seedRanks — 등급은 지도(id → 등급)로 둔다(서버 규칙이 내 등급을 찾을 수 있게)
    fun ranks(): JsonObject = buildJsonObject {
        SEED.forEach { r ->
            val id = Store.newId()
            put(id, buildJsonObject {
                put("id", id)
                put("pos", r.pos)
                put("name", t(r.name))
                put("owner", r.owner)
                put("perms", buildJsonObject { PERMS.forEach { k -> put(k, r.over[k] ?: r.all) } })
            })
        }
    }
}
