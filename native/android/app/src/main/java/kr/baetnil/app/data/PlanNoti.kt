package kr.baetnil.app.data

import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*

import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.t
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone

// ===== 출항 예정 알림 (옛 앱 4.39 — www/index.html 35330~35470) =====
//
// ★ 이것은 남의 폰을 울린다. 잘못 보내면 되돌릴 수 없다. 그래서 세 겹으로 막는다 (옛 앱 그대로).
//   ① 예정을 잡은 사람이 「누구에게」를 직접 고른다. 기본은 아무도 아니다.
//   ② 언제 알릴지도 사람이 고른다.
//   ③ 받는 쪽도 설정에서 끌 수 있다 (알림 설정 「우리 배 출항 예정」).
// ★ 서버로 내보내는 문은 sync 하나다 (옛 planNotiSync).
object PlanNoti {
    val BEFORE = listOf(0, 1, 3, 6, 12, 24, 48)      // 옛 PLAN_BEFORE — 시간. 0 = 안 함
    const val WHO_MAX = 100                          // 옛 PLAN_WHO_MAX

    data class D(val who: List<String>, val before: Int, val now: String)

    private fun isoOf(ms: Long): String =
        SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(ms))

    // 옛 planBeforeName
    fun beforeName(h: Int): String {
        if (h <= 0) return t("안 함")
        if (h >= 24 && h % 24 == 0) return I18n.tsub("{n}일 전", mapOf("n" to (h / 24).toString()))
        return I18n.tsub("{n}시간 전", mapOf("n" to h.toString()))
    }
    // 옛 planDepartAt — 날짜나 시각이 없으면 null. 시각이 비면 09:00
    fun departAt(o: JsonObject): Long? {
        val ds = (o.s("date") ?: "").trim()
        if (!Regex("^\\d{4}-\\d{2}-\\d{2}$").matches(ds)) return null
        val m = Regex("^(\\d{1,2}):(\\d{2})$").find((o.s("timeOut") ?: "").ifEmpty { "09:00" }) ?: return null
        val c = Calendar.getInstance()
        c.clear()
        c.set(ds.substring(0, 4).toInt(), ds.substring(5, 7).toInt() - 1, ds.substring(8, 10).toInt(),
            m.groupValues[1].toInt(), m.groupValues[2].toInt(), 0)
        return c.timeInMillis
    }
    // 옛 planNotiGet
    fun get(o: JsonObject?): D {
        val d = o?.get("pnoti") as? JsonObject
        val who = (d?.get("who") as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull } ?: emptyList()
        return D(who, (d?.n("before") ?: 0.0).toInt(), d?.s("now") ?: "")
    }
    // 옛 planNotiSet — 창이 들고 있는 사본에 넣는다 (저장은 부른 쪽이 한다)
    fun with(o: JsonObject, who: List<String>? = null, before: Int? = null, now: String? = null): JsonObject {
        val d = get(o)
        val nd = buildJsonObject {
            put("who", JsonArray((who ?: d.who).map { JsonPrimitive(it) }))
            put("before", before ?: d.before)
            put("now", now ?: d.now)
        }
        return JsonObject(o + ("pnoti" to nd))
    }
    fun nowIso(): String = isoOf(System.currentTimeMillis())
    // 옛 planFireAt — 못 보낼 때는 '' (조용히 거짓말하지 않는다)
    fun fireAt(o: JsonObject): String {
        val d = get(o)
        if (d.before <= 0) return ""
        val at0 = departAt(o) ?: return ""
        val at = at0 - d.before * 3_600_000L
        if (at <= System.currentTimeMillis()) return ""   // 이미 지난 때는 안 건다
        return isoOf(at)
    }
    fun id(boatId: String, vid: String) = boatId + "_" + vid

    private fun col() = FirebaseFirestore.getInstance().collection("planNoti")
    // 옛 window.__plannoti.drop
    suspend fun drop(id: String) {
        if (Auth.user() == null || id.isEmpty()) return
        runCatching { col().document(id).delete().await() }
    }
    // ★ 서버로 내보내는 단 하나의 문 (옛 planNotiSync). '' 이면 됐다, 아니면 까닭
    @Suppress("UNCHECKED_CAST")
    suspend fun sync(b: JsonObject?, o: JsonObject): String {
        val uid = Me.uid()
        if (b == null || uid.isEmpty()) return "login"
        val bid = b.s("id") ?: return "login"
        val vid = o.s("id") ?: return "login"
        val id = id(bid, vid)
        val d = get(o)
        // 나 자신은 뺀다 — 내가 잡은 예정이 내 폰을 울릴 까닭이 없다
        val who = d.who.filter { it.isNotEmpty() && it != uid }.take(WHO_MAX)
        val fire = fireAt(o)
        if (who.isEmpty() || (d.now.isEmpty() && fire.isEmpty())) { drop(id); return "" }
        val body = buildJsonObject {
            put("id", id); put("boatId", bid); put("vid", vid); put("by", uid)
            put("who", JsonArray(who.map { JsonPrimitive(it) }))
            put("boatName", b.s("name") ?: "")
            put("what", (o.s("title") ?: "").trim())
            put("date", o.s("date") ?: "")
            put("timeOut", o.s("timeOut") ?: "")
            put("now", d.now); put("fireAt", fire)
            put("ts", nowIso())
        }
        return runCatching {
            if (Auth.user() == null) return "login"
            col().document(id).set(Json.toFs(body) as Map<String, Any?>, SetOptions.merge()).await(); ""
        }.getOrElse { e -> e.message ?: e.toString() }
    }
    // 옛 planWhyText
    fun whyText(w: String): String = when (w) {
        "login" -> t("로그인하셔야 알림을 보낼 수 있습니다.")
        "net" -> t("인터넷에 연결되어 있지 않습니다")
        else -> w
    }

    // ── 같이 타기 신청자 (옛 planNotiRide) — 모집 글(ridePost)에 댓글 단 사람
    suspend fun ride(o: JsonObject): List<String> {
        val pid = o.s("ridePost")?.ifEmpty { null } ?: return emptyList()
        val arr = runCatching { Cmt.list("community", pid) }.getOrElse { return emptyList() }
        val me = Me.uid()
        val out = mutableListOf<String>()
        arr.forEach { c -> val u = c.s("by") ?: ""; if (u.isNotEmpty() && u != me && u !in out) out.add(u) }
        return out
    }

    // ── 자주 쓰는 묶음 (옛 crewSetList · crewSetSave · crewSetDel) — 배 문서에 둔다
    //    ★ 여기에는 uid 가 들어 있다. 공개 자료로 절대 내보내지 않는다 (BOAT_FIELDS 에 없다 — 옛 앱과 같다)
    data class CSet(val id: String, val name: String, val who: List<String>)
    fun sets(b: JsonObject?): List<CSet> = ((b?.get("crewSets") as? JsonArray) ?: JsonArray(emptyList()))
        .mapNotNull { it as? JsonObject }.filter { !it.s("id").isNullOrEmpty() }
        .map { x -> CSet(x.s("id") ?: "", x.s("name") ?: "", (x["who"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull } ?: emptyList()) }
    private fun setsJson(l: List<CSet>) = JsonArray(l.map { s -> buildJsonObject {
        put("id", s.id); put("name", s.name); put("who", JsonArray(s.who.map { JsonPrimitive(it) })) } })
    fun setSave(b: JsonObject, name: String, who: List<String>): JsonObject? {
        val n = name.trim(); if (n.isEmpty()) return null
        val w = who.filter { it.isNotEmpty() }.take(WHO_MAX)
        val l = sets(b).toMutableList()
        val i = l.indexOfFirst { it.name.trim() == n }
        if (i >= 0) l[i] = l[i].copy(who = w) else l.add(CSet(Store.newId(), n, w))
        return JsonObject(b + ("crewSets" to setsJson(l)))
    }
    fun setDel(b: JsonObject, id: String): JsonObject? {
        val l = sets(b); if (l.none { it.id == id }) return null
        return JsonObject(b + ("crewSets" to setsJson(l.filter { it.id != id })))
    }

    // ── 탄 사람 (옛 voyCrewIds · voySkipper · boatCrewList)
    fun crewIds(o: JsonObject?): List<String> = (o?.get("crewIds") as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull } ?: emptyList()
    data class Who(val uid: String, val name: String)
    fun crewList(b: JsonObject?): List<Who> {
        val nm = (b?.get("memberNames") as? JsonObject) ?: JsonObject(emptyMap())
        val mem = (b?.get("members") as? JsonObject) ?: JsonObject(emptyMap())
        return mem.keys.map { u -> Who(u, nm.s(u)?.ifEmpty { null } ?: t("이름 미등록")) }.sortedWith(compareBy(java.text.Collator.getInstance(Locale.KOREAN)) { it.name })
    }
    fun skipper(o: JsonObject?, b: JsonObject?): String {
        o?.s("skipper")?.ifEmpty { null }?.let { return it }
        val mem = (b?.get("members") as? JsonObject) ?: return ""
        return mem.entries.firstOrNull { (_, v) -> Crew.rankOf(b, (v as? JsonPrimitive)?.contentOrNull)?.b("owner") == true }?.key ?: ""
    }
    // 옛 planWhoName
    fun whoName(b: JsonObject?, uid: String): String =
        ((b?.get("memberNames") as? JsonObject)?.s(uid))?.ifEmpty { null } ?: t("이름 미등록")
}
