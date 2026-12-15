package kr.baetnil.app.data

import kotlinx.serialization.json.*
import kr.baetnil.app.t

/*
 * ★ 9 — 할 일 배정 (옛 앱 taskItem · assignTask · taskOwnerName · openTasksOf · myTasks · taskCount 그대로)
 *   정기점검과 체크리스트 항목에 담당자(who)를 붙인다. 기한과 주기는 정기점검의 것을 그대로 쓴다.
 *   아이폰 Tasks.swift 와 같다.
 */
object Tasks {
    data class Tk(val kind: String, val id: String, val who: String, val name: String, val grp: String,
                  val late: Boolean, val days: Long?, val next: java.time.LocalDate?)

    private fun members(b: JsonObject?): JsonObject = (b?.get("members") as? JsonObject) ?: JsonObject(emptyMap())

    // 이 배의 구성원에게만 맡길 수 있다 (옛 앱 assignTask) — 고친 기록을 돌려준다
    fun assign(b: JsonObject?, it: JsonObject, uid: String): JsonObject? {
        if (uid.isNotEmpty() && members(b)[uid] == null) {
            kr.baetnil.app.ui.Say.tell(t("이 배의 구성원에게만 맡길 수 있습니다"))
            return null
        }
        return JsonObject(it + ("who" to JsonPrimitive(uid)))
    }
    fun ownerName(b: JsonObject?, uid: String?): String {
        if (uid.isNullOrEmpty()) return ""
        val names = (b?.get("memberNames") as? JsonObject) ?: JsonObject(emptyMap())
        names.s(uid)?.ifEmpty { null }?.let { return it }
        return if (members(b)[uid] != null) t("이름 미등록") else t("나간 사람")
    }
    // 한 사람이 맡은 것들. 정기점검은 기한이 지났는지도 함께 준다. 아무도 안 맡은 것을 세려면 uid 를 빈 문자열로.
    fun openOf(uid: String, maint: List<JsonObject>, checkt: List<JsonObject>, vr: Logic.VR): List<Tk> {
        val out = mutableListOf<Tk>()
        maint.filter { it.s("typ").isNullOrEmpty() }.forEach { m ->
            if ((m.s("who") ?: "") != uid) return@forEach
            val st = Logic.mStatus(m, vr)
            out.add(Tk("maint", m.s("id") ?: "", m.s("who") ?: "", m.s("name") ?: "", m.s("grp") ?: "",
                st.days != null && st.days < 0, st.days, st.next))
        }
        checkt.forEach { c ->
            if (c.s("typ") == "list") return@forEach
            if ((c.s("who") ?: "") != uid) return@forEach
            out.add(Tk("check", c.s("id") ?: "", c.s("who") ?: "", c.s("label") ?: "", "", false, null, null))
        }
        // 기한 지난 것을 앞으로
        return out.sortedWith(compareBy<Tk> { if (it.late) 0 else 1 }.thenBy { it.days ?: 9999L })
    }
    fun mine(maint: List<JsonObject>, checkt: List<JsonObject>, vr: Logic.VR): List<Tk> {
        val me = Me.uid()
        if (me.isEmpty()) return emptyList()
        return openOf(me, maint, checkt, vr)
    }
}
