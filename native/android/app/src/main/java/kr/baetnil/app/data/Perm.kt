package kr.baetnil.app.data

import kotlinx.serialization.json.JsonObject

// ★ 등급 권한 — 옛 앱 rankOf · ownerRank · myRank · permOf · can · permOk 그대로.
object Perm {
    private val ORDER = mapOf("none" to 0, "view" to 1, "write" to 2, "full" to 3)
    // 새로 생긴 항목이 옛 등급에 없을 때 따를 항목 (클라우드 규칙 allowedSched 와 같다)
    private val FALLBACK = mapOf("sched" to "boat")
    // 옛 앱 PERM_NAME
    val NAME = mapOf("stow" to "적재표 (물품)", "diagram" to "도면·수납칸 편집", "maint" to "정비·수리", "voyage" to "항해일지",
        "fuel" to "연료·엔진 기록", "contact" to "연락처·문서", "check" to "체크리스트", "board" to "게시판", "sched" to "일정")
    // 옛 앱 MR_PERM
    val MR = mapOf("maint" to "maint", "repair" to "maint", "mlog" to "maint", "gear" to "maint", "review" to "maint",
        "voyage" to "voyage", "fuel" to "fuel", "run" to "fuel", "contact" to "contact", "vdoc" to "contact", "check" to "check", "sched" to "sched")

    private fun ranks(b: JsonObject?): Map<String, JsonObject> =
        (b?.get("ranks") as? JsonObject)?.mapNotNull { (k, v) -> (v as? JsonObject)?.let { k to it } }?.toMap() ?: emptyMap()
    private fun me(): String? = runCatching { com.google.firebase.FirebaseApp.getInstance(); com.google.firebase.auth.FirebaseAuth.getInstance().currentUser?.uid }.getOrNull()

    fun myRank(b: JsonObject?): JsonObject? {
        if (b == null) return null
        val mem = b["members"] as? JsonObject
        // 로그인 없이 혼자 쓰는 배에는 명부가 없다 — 명부가 없으면 내가 선주다
        if (mem == null || mem.isEmpty()) return ranks(b).values.sortedBy { it.n("pos") ?: 0.0 }.firstOrNull { it.b("owner") }
        val u = me() ?: return null
        return mem[u]?.let { (it as? kotlinx.serialization.json.JsonPrimitive)?.content }?.let { ranks(b)[it] }
    }
    fun permOf(r: JsonObject?, key: String): String {
        if (r == null) return "none"
        if (r.b("owner")) return "full"
        val p = (r["perms"] as? JsonObject) ?: JsonObject(emptyMap())
        val v = if (p.containsKey(key) || FALLBACK[key] == null) p.s(key) else p.s(FALLBACK[key]!!)
        return if (v != null && v in ORDER) v else "none"
    }
    fun can(b: JsonObject?, key: String, need: String = "view"): Boolean {
        val r = myRank(b) ?: return false
        return (ORDER[permOf(r, key)] ?: 0) >= (ORDER[need] ?: 1)
    }
    // 등급을 안 쓰는 배는 다 된다
    fun ok(b: JsonObject?, key: String): Boolean = b == null || ranks(b).isEmpty() || can(b, key, "write")
    // 옛 앱 schedSee — 「일정」 이 「없음」 이면 일정이 안 보인다
    fun schedSee(b: JsonObject?): Boolean = b == null || ranks(b).isEmpty() || can(b, "sched", "view")
}
