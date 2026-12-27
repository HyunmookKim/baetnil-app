package kr.baetnil.app.data

import kotlinx.serialization.json.*
import kotlin.math.abs
import kotlin.math.max

/*
 * ★★★ 웹 5.74 memStamp · memMerge · memGone — 내보낸 사람 · 삭제한 등급이 되살아나던 것
 *   (사장님: 「내보내기 했는데 왜 다시 회원으로 들어와 있지?」)
 *   클라우드에는 「합쳐서 저장」(merge) 으로 올라간다. 지도(map)에서 빠진 칸은 그 방식으로는 지워지지 않는다 —
 *   그래서 내보낸 사람이 서버 명단에 남고, 받아올 때마다 다시 회원이 됐다.
 *   ★ 그래서 누가 언제 바뀌었는지를 memAt 에 적는다. 양수 = 내보냈다(등급은 삭제했다), 음수 = 넣었다 · 등급을 바꿨다.
 *     숫자는 그 일이 있었던 때라, 두 기기의 명단이 다르면 나중 것이 맞다.
 *   아이폰 MemAt.swift 와 같다.
 */
object MemAt {
    private fun obj(e: JsonElement?): JsonObject = (e as? JsonObject) ?: JsonObject(emptyMap())
    // 옛 Number(x) || 0
    private fun num(e: JsonElement?): Long {
        val p = e as? JsonPrimitive ?: return 0
        return p.longOrNull ?: p.doubleOrNull?.toLong() ?: p.contentOrNull?.toDoubleOrNull()?.toLong() ?: 0
    }
    // 옛 JS 참 · 거짓 — 빈 글자 · null 은 없는 것
    private fun truthy(e: JsonElement?): JsonElement? = when {
        e == null || e is JsonNull -> null
        e is JsonPrimitive && e.isString && e.content.isEmpty() -> null
        else -> e
    }

    // 옛 memStamp(b, id, gone)
    fun stamp(b: JsonObject, id: String, gone: Boolean, now: Long = System.currentTimeMillis()): JsonObject {
        val at = obj(b["memAt"])
        val n = max(now, abs(num(at[id])) + 1)
        return JsonObject(b + ("memAt" to JsonObject(at + (id to JsonPrimitive(if (gone) n else -n)))))
    }

    // 옛 memMerge(b, cb) — 이 기기의 명단(b)을 클라우드 명단(cb)과 맞춘 새 문서
    fun merge(b: JsonObject, cb: JsonObject?): JsonObject {
        if (cb == null) return b
        val la = obj(b["memAt"]); val ca = obj(cb["memAt"])
        val at = LinkedHashMap<String, Long>()
        (la.keys + ca.keys).forEach { k -> val l = num(la[k]); val c = num(ca[k]); at[k] = if (abs(l) > abs(c)) l else c }
        val lm = obj(b["members"]); val cm = obj(cb["members"])
        val mem = LinkedHashMap<String, JsonElement>()
        (cm.keys + lm.keys).forEach { u ->
            if ((at[u] ?: 0) > 0) return@forEach                       // 내보낸 사람
            val mine = abs(num(la[u])) > abs(num(ca[u]))
            val v = if (mine) (truthy(lm[u]) ?: truthy(cm[u])) else (truthy(cm[u]) ?: truthy(lm[u]))
            if (v != null) mem[u] = v
        }
        val nm = LinkedHashMap<String, JsonElement>(obj(cb["memberNames"])); nm.putAll(obj(b["memberNames"]))
        nm.keys.removeAll { (at[it] ?: 0) > 0 }
        val out = LinkedHashMap<String, JsonElement>(b)
        out["members"] = JsonObject(mem); out["memberNames"] = JsonObject(nm)
        if (at.isNotEmpty()) out["memAt"] = JsonObject(at.mapValues { JsonPrimitive(it.value) })
        (b["ranks"] as? JsonObject)?.let { r -> out["ranks"] = JsonObject(r.filterKeys { (at[it] ?: 0) <= 0 }) }
        return JsonObject(out)
    }

    // 옛 memGone(b, cb) — 클라우드에서 정말 지울 칸들. 내게 그 권한이 있을 때만 — 없으면 서버가 저장을 통째로 거절한다
    fun gone(b: JsonObject?, cb: JsonObject?): Map<String, List<String>> {
        val at = obj(b?.get("memAt"))
        if (b == null || cb == null) return mapOf("members" to emptyList(), "memberNames" to emptyList(), "ranks" to emptyList())
        fun g(m: JsonElement?, ok: Boolean) = if (ok) obj(m).keys.filter { num(at[it]) > 0 } else emptyList()
        val mOk = Perm.can(b, "members", "write"); val rOk = Perm.can(b, "ranks", "write")
        return mapOf("members" to g(cb["members"], mOk), "memberNames" to g(cb["memberNames"], mOk), "ranks" to g(cb["ranks"], rOk))
    }
}
