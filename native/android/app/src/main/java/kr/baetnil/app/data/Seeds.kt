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

    // 옛 앱 seedRanks — 등급은 지도(id → 등급)로 둔다(서버 규칙이 내 등급을 찾을 수 있게)
    fun ranks(): JsonObject = buildJsonObject {
        SEED.forEach { r ->
            val id = Store.newId()
            put(id, buildJsonObject {
                put("id", id); put("pos", r.pos); put("name", t(r.name)); put("owner", r.owner)
                put("perms", buildJsonObject { PERMS.forEach { k -> put(k, r.over[k] ?: r.all) } })
            })
        }
    }
}
