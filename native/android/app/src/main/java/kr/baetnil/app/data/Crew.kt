package kr.baetnil.app.data

import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.t
import kr.baetnil.app.ui.Say

/*
 * ★ 9 — 선원 · 등급 · 참여 신청 (옛 앱 www/index.html 그대로 옮김)
 *   PERM_LEVELS · PERMS · rankList · ownerRank · myPos · canTouchRank · canTouchMember · addRank · editRank · delRank ·
 *   setPerm · assignRank (20114~20300) · DUES_CYCLES · rosterOf · setRoster · nextDueDate · duesDue · addDay · payDues ·
 *   isAway · rosterAlerts · ownerCount · memberRows · removeMember (24600~24770) · rankSummary (24991) ·
 *   window.__invites.pending · close (53418)
 *   배 문서는 고친 새 문서를 돌려준다. 못 고치면 까닭을 알리고 null. 아이폰 Crew.swift 와 같다.
 */
object Crew {
    data class Lv(val v: String, val name: String, val sub: String)
    val LEVELS = listOf(
        Lv("none", "없음", "화면이 보이지 않음"),
        Lv("view", "보기@@권한", "보기만 가능"),
        Lv("write", "쓰기", "추가·수정 가능"),
        Lv("full", "전체 권한", "삭제까지 가능")
    )
    private val ORDER = mapOf("none" to 0, "view" to 1, "write" to 2, "full" to 3)
    val PERMS = listOf(
        "stow" to "적재표 (물품)", "diagram" to "도면·수납칸 편집", "maint" to "정비·수리", "voyage" to "항해일지",
        "fuel" to "연료·엔진 기록", "contact" to "연락처·문서", "check" to "체크리스트", "sched" to "일정",
        "task" to "담당자 지정", "board" to "게시판", "roster" to "회원 명부 보기", "dues" to "회비·개인 메모",
        "boat" to "배 정보·제원", "members" to "구성원 관리", "ranks" to "등급 관리", "backup" to "파일 저장·불러오기",
        "publish" to "배 공개 설정", "report" to "신고·차단"
    )

    private fun me(): String = Me.uid()
    private fun ranks(b: JsonObject?): JsonObject = (b?.get("ranks") as? JsonObject) ?: JsonObject(emptyMap())
    private fun members(b: JsonObject?): JsonObject = (b?.get("members") as? JsonObject) ?: JsonObject(emptyMap())
    private fun pos(r: JsonObject?): Int = r?.n("pos")?.toInt() ?: 999
    private fun JsonObject.put(k: String, v: JsonElement): JsonObject = JsonObject(this + (k to v))
    private fun JsonObject.drop(k: String): JsonObject = JsonObject(this - k)

    // 순위대로 늘어놓은 등급 목록 (옛 앱 rankList)
    fun rankList(b: JsonObject?): List<JsonObject> = ranks(b).values.mapNotNull { it as? JsonObject }.sortedBy { pos(it) }
    fun rankOf(b: JsonObject?, id: String?): JsonObject? = if (id.isNullOrEmpty()) null else ranks(b)[id] as? JsonObject
    // 내 순위. 낮을수록 높은 자리다 (0 = 선주)
    fun myPos(b: JsonObject?): Int = Perm.myRank(b)?.let { pos(it) } ?: Int.MAX_VALUE
    // 이 등급을 건드릴 수 있는가 — 나보다 낮은 순위만 된다
    fun canTouchRank(b: JsonObject?, id: String?): Boolean {
        val r = rankOf(b, id) ?: return false
        if (r.b("owner")) return false
        if (!Perm.can(b, "ranks", "write")) return false
        return pos(r) > myPos(b)
    }
    // 이 사람을 건드릴 수 있는가 — 나보다 낮은 등급인 사람만, 나 자신은 안 된다
    fun canTouchMember(b: JsonObject?, uid: String): Boolean {
        val m = me()
        if (m.isEmpty() || uid == m) return false
        if (!Perm.can(b, "members", "write")) return false
        val r = rankOf(b, strOf(members(b)[uid])) ?: return false
        return pos(r) > myPos(b)
    }
    fun ownerCount(b: JsonObject?): Int = members(b).values.count { rankOf(b, strOf(it))?.b("owner") == true }

    // 화면에 뿌릴 구성원 목록. 등급 순위대로 (옛 앱 memberRows)
    data class Mem(val uid: String, val rankId: String, val rank: JsonObject?, val rankName: String, val pos: Int, val name: String, val me: Boolean)
    fun rows(b: JsonObject?): List<Mem> {
        val names = (b?.get("memberNames") as? JsonObject) ?: JsonObject(emptyMap())
        val m = me()
        return members(b).map { (uid, v) ->
            val rid = strOf(v)
            val r = rankOf(b, rid)
            Mem(uid, rid, r, r?.s("name") ?: t("등급 없음"), r?.let { pos(it) } ?: 999,
                names.s(uid)?.ifEmpty { null } ?: t("이름 미등록"), uid == m)
        }.sortedBy { it.pos }
    }
    fun memberCount(b: JsonObject?, rankId: String): Int = members(b).values.count { strOf(it) == rankId }

    // 등급을 한 줄로 요약한다 (옛 앱 rankSummary)
    fun summary(r: JsonObject?): String {
        if (r == null) return ""
        if (r.b("owner")) return t("모든 권한 · 고정")
        fun nm(n: String) = t(n).replace(Regex("\\s*\\(.*\\)"), "")
        val w = PERMS.filter { (ORDER[Perm.permOf(r, it.first)] ?: 0) >= 2 }
        val v = PERMS.filter { Perm.permOf(r, it.first) == "view" }
        fun few(l: List<Pair<String, String>>) = l.take(3).joinToString("·") { nm(it.second) } +
            (if (l.size > 3) " " + I18n.tsub("외 {n}", mapOf("n" to l.size - 3)) else "")
        val bits = mutableListOf<String>()
        if (w.isNotEmpty()) bits.add(few(w) + " " + t("쓰기"))
        if (v.isNotEmpty()) bits.add(if (v.size > 3) I18n.tsub("{n}가지 보기", mapOf("n" to v.size)) else few(v) + " " + t("보기@@권한"))
        return if (bits.isNotEmpty()) bits.joinToString(" · ") else t("권한 없음")
    }

    private fun withRank(b: JsonObject, r: JsonObject): JsonObject = b.put("ranks", ranks(b).put(r.s("id") ?: "", r))

    fun addRank(b: JsonObject, name: String): JsonObject? {
        if (!Perm.can(b, "ranks", "write")) {
            Say.tell(t("등급을 만들 권한이 없습니다"))
            return null
        }
        val nm = name.trim()
        if (nm.isEmpty()) return null
        val p = (rankList(b).maxOfOrNull { pos(it) } ?: 0) + 1
        val id = Store.newId()
        val over = mapOf("members" to "none", "ranks" to "none", "backup" to "none", "publish" to "none", "dues" to "none")
        val perms = buildJsonObject { PERMS.forEach { put(it.first, over[it.first] ?: "view") } }
        return withRank(b, buildJsonObject {
            put("id", id)
            put("pos", p)
            put("name", nm)
            put("owner", false)
            put("perms", perms)
        })
    }
    fun renameRank(b: JsonObject, id: String, name: String): JsonObject? {
        val r = rankOf(b, id) ?: return null
        val nm = name.trim()
        if (r.b("owner")) {
            if (!Perm.can(b, "ranks", "write")) {
                Say.tell(t("등급을 바꿀 권한이 없습니다"))
                return null
            }
            if (myPos(b) != 0) {
                Say.tell(t("선주 등급은 선주만 바꿀 수 있습니다"))
                return null
            }
        } else if (!canTouchRank(b, id)) {
            Say.tell(t("이 등급은 바꿀 수 없습니다"))
            return null
        }
        if (nm.isEmpty()) return null
        return withRank(b, r.put("name", JsonPrimitive(nm)))
    }
    fun delRank(b: JsonObject, id: String): JsonObject? {
        val r = rankOf(b, id) ?: return null
        if (r.b("owner")) {
            Say.tell(t("선주 등급은 삭제할 수 없습니다"))
            return null
        }
        if (!canTouchRank(b, id)) {
            Say.tell(t("이 등급은 삭제할 수 없습니다"))
            return null
        }
        if (rankList(b).size <= 2) {
            Say.tell(t("등급은 최소 하나 이상 있어야 합니다."))
            return null
        }
        var nb = MemAt.stamp(b.put("ranks", ranks(b).drop(id)), id, true)     // 웹 5.74 memStamp — 삭제한 등급
        // 이 등급이던 사람은 맨 아래 등급으로 내린다 — 아무 등급도 없으면 앱이 막힌다
        val last = rankList(nb).last().s("id") ?: ""
        val moved = members(nb).filter { (_, v) -> strOf(v) == id }.keys
        val mem = JsonObject(members(nb).mapValues { (_, v) -> if (strOf(v) == id) JsonPrimitive(last) else v })
        nb = nb.put("members", mem)
        moved.forEach { uid -> nb = MemAt.stamp(nb, uid, false) }                // 웹 5.74 — 등급을 바꾼 사람
        return nb
    }
    fun setPerm(b: JsonObject, id: String, key: String, level: String): JsonObject? {
        val r = rankOf(b, id) ?: return null
        if (PERMS.none { it.first == key } || level !in ORDER) return null
        if (r.b("owner")) {
            Say.tell(t("선주 권한은 낮출 수 없습니다"))
            return null
        }
        if (!canTouchRank(b, id)) {
            Say.tell(t("이 등급은 바꿀 수 없습니다"))
            return null
        }
        val p = (r["perms"] as? JsonObject) ?: JsonObject(emptyMap())
        return withRank(b, r.put("perms", p.put(key, JsonPrimitive(level))))
    }
    // 사람에게 등급 매기기
    fun assignRank(b: JsonObject, uid: String, rankId: String): JsonObject? {
        val r = rankOf(b, rankId) ?: return null
        if (members(b)[uid] == null) return null
        if (!canTouchMember(b, uid)) {
            Say.tell(t("이 사람의 등급은 바꿀 수 없습니다"))
            return null
        }
        // 나보다 높거나 같은 자리를 남에게 줄 수 없다
        if (pos(r) <= myPos(b)) {
            Say.tell(t("내 등급보다 높은 등급은 지정할 수 없습니다"))
            return null
        }
        val cur = rankOf(b, strOf(members(b)[uid]))
        // 선주가 한 명뿐인데 그 사람을 내리면 아무도 관리할 수 없게 된다
        if (cur?.b("owner") == true && ownerCount(b) <= 1) {
            Say.tell(t("선주가 한 명뿐입니다.\n선주 넘기기를 먼저 해 주세요."))
            return null
        }
        return MemAt.stamp(b.put("members", members(b).put(uid, JsonPrimitive(rankId))), uid, false)   // 웹 5.74 memStamp
    }
    fun removeMember(b: JsonObject, uid: String): JsonObject? {
        if (members(b)[uid] == null) return null
        if (!canTouchMember(b, uid)) {
            Say.tell(t("이 사람은 내보낼 수 없습니다"))
            return null
        }
        val r = rankOf(b, strOf(members(b)[uid]))
        if (r?.b("owner") == true && ownerCount(b) <= 1) {
            Say.tell(t("마지막 선주는 내보낼 수 없습니다."))
            return null
        }
        val names = (b["memberNames"] as? JsonObject) ?: JsonObject(emptyMap())
        return MemAt.stamp(b.put("members", members(b).drop(uid)).put("memberNames", names.drop(uid)), uid, true)   // 웹 5.74 memStamp — 내보냈다
    }
    // 참여 신청 받기 (옛 앱 approveJoin 의 등록 부분)
    fun admit(b: JsonObject, uid: String, rankId: String, name: String): JsonObject {
        val names = (b["memberNames"] as? JsonObject) ?: JsonObject(emptyMap())
        // 웹 5.74 memStamp — 전에 내보낸 사람을 다시 받아도 이 순간부터는 회원이다
        return MemAt.stamp(b.put("members", members(b).put(uid, JsonPrimitive(rankId))), uid, false)
            .put("memberNames", names.put(uid, JsonPrimitive(name.ifEmpty { "이름 미등록" })))
    }
    // 내가 줄 수 있는 등급 — 나보다 낮은 자리만
    fun lower(b: JsonObject?): List<JsonObject> = rankList(b).filter { pos(it) > myPos(b) }

    // ── 회원 명부 (옛 앱 DUES_CYCLES · rosterOf · setRoster · nextDueDate · duesDue · payDues · isAway · rosterAlerts)
    // ★ 회비 '금액' 은 앱에 담지 않는다. '언제 받을 때가 됐는지' 만 알려 준다.
    val DUES = listOf(Lv("", "없음", "회비 면제"), Lv("m", "매월", "한 달에 한 번"), Lv("q", "분기", "3개월에 한 번"), Lv("y", "매년", "일 년에 한 번"))
    private val MONTHS = mapOf("m" to 1, "q" to 3, "y" to 12)
    fun rosterOf(b: JsonObject?, uid: String): JsonObject = ((b?.get("roster") as? JsonObject)?.get(uid) as? JsonObject) ?: JsonObject(emptyMap())
    fun setRoster(b: JsonObject, uid: String, patch: JsonObject): JsonObject? {
        if (members(b)[uid] == null) return null
        val all = (b["roster"] as? JsonObject) ?: JsonObject(emptyMap())
        return b.put("roster", all.put(uid, JsonObject(rosterOf(b, uid) + patch)))
    }
    private fun dParts(s: String?): Triple<Int, Int, Int>? {
        val m = Regex("^(\\d{4})-(\\d{2})-(\\d{2})$").find(s ?: "") ?: return null
        return Triple(m.groupValues[1].toInt(), m.groupValues[2].toInt(), m.groupValues[3].toInt())
    }
    private fun dStr(y: Int, m: Int, d: Int): String {
        val last = java.time.YearMonth.of(y, m).lengthOfMonth()
        return String.format(java.util.Locale.ROOT, "%04d-%02d-%02d", y, m, minOf(d, last))
    }
    // 시작일부터 주기를 더해 가며, 기준일 이후로 처음 오는 납부일을 찾는다
    fun nextDueDate(from: String?, cycle: String?, ref: String? = null): String? {
        val step = MONTHS[cycle] ?: return null
        val f = dParts(from) ?: return null
        val r = dParts(ref) ?: dParts(Talk.today()) ?: return null
        val rs = dStr(r.first, r.second, r.third)
        var y = f.first
        var m = f.second
        for (i in 0 until 600) {
            val cand = dStr(y, m, f.third)
            if (cand >= rs) return cand
            m += step
            while (m > 12) {
                m -= 12
                y++
            }
        }
        return null
    }
    fun addDay(s: String): String {
        val p = dParts(s) ?: return s
        return java.time.LocalDate.of(p.first, p.second, 1).plusDays((p.third - 1).toLong() + 1).toString()
    }
    // 마지막으로 낸 뒤 다음 납부일이 이미 지났는가
    fun duesDue(b: JsonObject?, uid: String, ref: String? = null): Boolean {
        val r = rosterOf(b, uid)
        val cyc = r.s("duesCycle") ?: ""
        val from = r.s("duesFrom") ?: ""
        if (MONTHS[cyc] == null || from.isEmpty()) return false
        val now = ref ?: Talk.today()
        val pays = objsOf(r["pays"])
        val last = pays.lastOrNull()?.s("date")
        val due = (if (last != null) nextDueDate(from, cyc, addDay(last)) else nextDueDate(from, cyc, from)) ?: return false
        return due <= now
    }
    fun payDues(b: JsonObject, uid: String, date: String = Talk.today()): JsonObject? {
        val pays = objsOf(rosterOf(b, uid)["pays"]) + buildJsonObject {
            put("id", Store.newId())
            put("date", date)
        }
        return setRoster(b, uid, buildJsonObject { put("pays", JsonArray(pays.sortedBy { it.s("date") ?: "" })) })
    }
    fun isAway(b: JsonObject?, uid: String, ref: String? = null): Boolean {
        val to = rosterOf(b, uid).s("awayTo") ?: ""
        if (to.isEmpty()) return false
        return (ref ?: Talk.today()) <= to
    }
    // 명부 위에 띄울 알림 — 밀린 회비와 부재 중인 사람
    fun alerts(b: JsonObject?): List<String> {
        val names = (b?.get("memberNames") as? JsonObject) ?: JsonObject(emptyMap())
        val out = mutableListOf<String>()
        members(b).keys.forEach { uid ->
            val nm = names.s(uid)?.ifEmpty { null } ?: t("이름 미등록")
            if (duesDue(b, uid)) out.add(nm + " · " + t("회비 납부일이 지났습니다"))
            if (isAway(b, uid)) {
                val r = rosterOf(b, uid)
                val note = r.s("awayNote") ?: ""
                out.add(nm + " · " + I18n.tsub("{until}까지 부재", mapOf("until" to (r.s("awayTo") ?: ""))) + (if (note.isNotEmpty()) " ($note)" else ""))
            }
        }
        return out
    }

    // ── 참여 신청 (옛 앱 window.__invites.pending · close)
    suspend fun pending(boatId: String): List<JsonObject> {
        val snap = FirebaseFirestore.getInstance().collection("invites")
            .whereEqualTo("boatId", boatId).whereEqualTo("status", "pending").get().await()
        return snap.documents.map { d -> JsonObject((Json.fromFs(d.data) as? JsonObject ?: JsonObject(emptyMap())) + ("id" to JsonPrimitive(d.id))) }
    }
    suspend fun close(id: String, status: String = "done") {
        FirebaseFirestore.getInstance().collection("invites").document(id).set(mapOf("status" to status), SetOptions.merge()).await()
    }
}
