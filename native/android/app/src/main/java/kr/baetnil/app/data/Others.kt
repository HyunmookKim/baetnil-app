package kr.baetnil.app.data

import android.content.Context
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.t
import java.time.Instant
import java.time.format.DateTimeFormatter
import kotlin.math.*

// ★ 남의 배 · 배 둘러보기 · 배 페이지 · 신고 · 숨기기 · 차단 · 참여 신청 — 옛 앱 index.html
//   21100~21420(신고·차단) · 21625(목록 5분) · 23200~23910(둘러보기·배 페이지) · 25158(joinBoat) 그대로.
//   아이폰 Others.swift 와 같다.
//   ★ 남이 쓴 글을 기계로 옮기는 단추(trBar · trIn)는 아직 없다 — 쓴 말 그대로 보인다.
//   ★ 기록마다의 댓글 · 추천(bpSocial)은 커뮤니티 댓글과 같이 붙인다.

// JS 의 숫자 읽기 — 글자로 온 숫자도 숫자로 (빈 글자는 없음)
fun numOf(e: JsonElement?): Double? {
    val p = e as? JsonPrimitive ?: return null
    if (p is JsonNull) return null
    return if (p.isString) p.content.trim().takeIf { it.isNotEmpty() }?.toDoubleOrNull() else p.doubleOrNull
}
// 참 · 거짓으로 적힌 값만 (글자 "true" 는 아니다)
fun boolOf(e: JsonElement?): Boolean? { val p = e as? JsonPrimitive ?: return null; if (p is JsonNull || p.isString) return null; return p.booleanOrNull }
// 값을 글자로 (옛 앱 String(v))
fun strOf(e: JsonElement?): String = when (e) { null, JsonNull -> ""; is JsonPrimitive -> e.content; else -> Json.str(e) }
fun objsOf(e: JsonElement?): List<JsonObject> = (e as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()

// ── 개인 칸 (옛 앱 pKey · pGet · pSet · pMigrate) — 로그인했으면 '<칸>_<uid>', 아니면 접미사 없는 칸
object PStore {
    private fun prefs() = I18n.app().getSharedPreferences("baetnil", Context.MODE_PRIVATE)
    private fun uid(): String? = runCatching { Auth.user()?.uid }.getOrNull()
    fun pKey(k: String): String = uid()?.let { k + "_" + it } ?: k
    // 옛 앱 pMigrate — 기기 칸을 이 계정으로 옮기고 기기 칸은 반드시 지운다
    private fun migrate(k: String) {
        val u = uid() ?: return
        val p = prefs()
        val old = p.getString(k, null) ?: return
        val e = p.edit()
        if (p.getString(k + "_" + u, null) == null) e.putString(k + "_" + u, old)
        e.remove(k).apply()
    }
    fun get(k: String): String? { migrate(k); return prefs().getString(pKey(k), null) }
    fun set(k: String, v: String) { migrate(k); prefs().edit().putString(pKey(k), v).apply() }
}

// ── 숨긴 배 · 차단한 사람 (이 기기에만)
object Hide {
    val ver = MutableStateFlow(0)
    private fun strs(k: String): List<String> =
        PStore.get(k)?.let { runCatching { (Json.parse(it) as? JsonArray)?.map { e -> strOf(e) } }.getOrNull() } ?: emptyList()
    private fun put(k: String, l: List<String>) { PStore.set(k, Json.str(JsonArray(l.map { JsonPrimitive(it) }))); ver.value = ver.value + 1 }
    // 배 (옛 앱 hiddenBoats · hideBoat · unhideBoat · filterHidden)
    fun hiddenBoats(): List<String> = strs("bt_hidden")
    fun isHidden(id: String) = id in hiddenBoats()
    fun hideBoat(id: String) { val l = hiddenBoats().toMutableList(); if (id !in l) l.add(id); put("bt_hidden", l) }
    fun unhideBoat(id: String) = put("bt_hidden", hiddenBoats().filter { it != id })
    fun filterHidden(list: List<JsonObject>): List<JsonObject> { val h = hiddenBoats(); return list.filter { (it.s("id") ?: "") !in h } }
    // 사람 (옛 앱 hiddenPeople · mutePerson · unmutePerson · isMuted · filterMuted)
    fun hiddenPeople(): List<String> = strs("bt_hideby")
    fun isMuted(uid: String?) = !uid.isNullOrEmpty() && uid in hiddenPeople()
    fun mutePerson(uid: String) { val l = hiddenPeople().toMutableList(); if (uid.isNotEmpty() && uid !in l) l.add(uid); put("bt_hideby", l) }
    fun unmutePerson(uid: String) = put("bt_hideby", hiddenPeople().filter { it != uid })
    fun filterMuted(list: List<JsonObject>): List<JsonObject> {
        val h = hiddenPeople(); if (h.isEmpty()) return list
        return list.filter { strOf(it["by"]) !in h }
    }
    // 이름은 마지막에 본 것을 기억해 둔다 (옛 앱 mutedName · mutedNameKeep)
    private fun names(): JsonObject = PStore.get("bt_hidenm")?.let { runCatching { Json.parse(it) as? JsonObject }.getOrNull() } ?: JsonObject(emptyMap())
    fun mutedName(uid: String): String = strOf(names()[uid])
    fun mutedNameKeep(uid: String, name: String) {
        if (uid.isEmpty() || name.isEmpty()) return
        PStore.set("bt_hidenm", Json.str(JsonObject(names() + (uid to JsonPrimitive(name.take(40))))))
    }
    // 옛 앱 mutePersonUI
    suspend fun mutePersonUI(uid: String?, name: String?, after: () -> Unit = {}) {
        if (uid.isNullOrEmpty()) { kr.baetnil.app.ui.Say.tell(t("누가 올렸는지 알 수 없습니다")); return }
        if (uid == (Auth.user()?.uid ?: "")) { kr.baetnil.app.ui.Say.tell(t("내 글은 숨길 수 없습니다")); return }
        val nm = if (name.isNullOrEmpty()) t("이 사람") else name
        val ok = kr.baetnil.app.ui.Say.ask(I18n.tsub("{name} 님의 글과 댓글을 이 기기에서 숨길까요?", mapOf("name" to nm))
            + "\n\n" + t("언제든 해제할 수 있습니다. 메뉴 › 설정 › 차단한 사람"), t("차단하기"))
        if (!ok) return
        mutedNameKeep(uid, name ?: "")
        mutePerson(uid)
        kr.baetnil.app.ui.Say.tell(t("이제 이 사람의 글이 표시되지 않습니다."), kind = "good")
        after()
    }
}

private fun isoMs(): String = DateTimeFormatter.ISO_INSTANT.format(Instant.ofEpochMilli(System.currentTimeMillis())).let {
    if (it.length == 20) it.dropLast(1) + ".000Z" else it.substring(0, 23) + "Z"
}

// ── 신고 (옛 앱 REPORT_REASONS · reportBody · window.__report.send)
object Report {
    data class Reason(val v: String, val name: String, val sub: String)
    val REASONS = listOf(
        Reason("spam", "광고·도배", "같은 내용을 반복해서 올림"),
        Reason("abuse", "욕설·비방", "타인 비방·괴롭힘"),
        Reason("adult", "선정적인 내용", "보기 불편한 사진이나 글"),
        Reason("fake", "거짓 정보", "사실과 다른 영업 정보"),
        // ★ 5.18 — 배가 범죄에 쓰일 수 있다. 그 신고를 따로 받는다.
        Reason("illegal", "불법·범죄", "밀수·불법 조업처럼 법에 어긋나는 일"),
        Reason("etc", "기타 사유", "아래에 입력해 주세요"))
    fun body(kind: String, target: String, reason: String, note: String): JsonObject? {
        val me = Auth.user() ?: return null
        if (target.isEmpty() || REASONS.none { it.v == reason }) return null
        return buildJsonObject {
            put("id", Store.newId()); put("kind", kind.ifEmpty { "boat" }); put("target", target); put("reason", reason); put("note", note)
            put("by", me.uid); put("byName", me.displayName ?: ""); put("ts", isoMs()); put("status", "new")
        }
    }
    suspend fun send(b: JsonObject) {
        @Suppress("UNCHECKED_CAST")
        val m = Json.toFs(b) as Map<String, Any?>
        FirebaseFirestore.getInstance().collection("reports").document(b.s("id") ?: "").set(m).await()
    }
}

// ── 참여 신청 (옛 앱 window.__invites.request)
object Invite {
    suspend fun request(boatId: String, msg: String) {
        val me = Auth.user() ?: return
        val rnd = java.util.UUID.randomUUID().toString().filter { it.isLetterOrDigit() }.take(4)
        val id = "iv" + System.currentTimeMillis().toString(36) + rnd
        // ★ 이메일은 안 보낸다. 선주는 계정 번호와 한마디를 보고 판단한다.
        val doc = buildJsonObject {
            put("id", id); put("boatId", boatId); put("uid", me.uid); put("name", me.displayName ?: ""); put("msg", msg.take(500))
            put("status", "pending"); put("ts", isoMs())
        }
        @Suppress("UNCHECKED_CAST")
        val m = Json.toFs(doc) as Map<String, Any?>
        FirebaseFirestore.getInstance().collection("invites").document(id).set(m).await()
    }
}

// ── 둘러보기 목록 — 전체와 영업을 따로 5분 기억한다 (옛 앱 listFresh · listSet · LIST_TTL · 'explore:0' · 'explore:1')
object Explore {
    const val TTL = 300_000L
    // 옛 앱 exploreBiz — 남의 배 네 갈래와 배 둘러보기가 같은 「전체 / 영업」 을 쓴다
    val biz = MutableStateFlow(false)
    val rows = MutableStateFlow<Map<Boolean, List<JsonObject>>>(emptyMap())
    val err = MutableStateFlow<Map<Boolean, String>>(emptyMap())
    private val loading = mutableSetOf<Boolean>()
    private val at = mutableMapOf<Boolean, Long>()
    private var bustSeen = 0
    fun fresh(b: Boolean): Boolean {
        // 내 배 공개 사본을 고쳤으면 버린다 (옛 앱 bust('explore:0') · bust('explore:1'))
        if (bustSeen != Pub.bust.value) { at.clear(); bustSeen = Pub.bust.value }
        val a = at[b] ?: return false
        return System.currentTimeMillis() - a < TTL
    }
    suspend fun load(b: Boolean) {
        if (fresh(b) || b in loading) return
        loading.add(b); err.value = err.value - b
        try { val l = Pub.list(b); rows.value = rows.value + (b to l); at[b] = System.currentTimeMillis() }
        catch (e: Exception) { err.value = err.value + (b to I18n.tsub("불러오지 못했습니다: {why}", mapOf("why" to (e.message ?: e.toString())))) }
        loading.remove(b)
    }
    // 옛 앱 listRowsSeen — 'explore' 는 차단한 사람을 거르는 목록이다
    fun seen(b: Boolean): List<JsonObject> = Hide.filterMuted(rows.value[b] ?: emptyList())
    // 운영자가 감춘 배는 뺀다 (운영자 화면은 9번에서)
    fun visible(l: List<JsonObject>) = l.filter { !Pub.truthy(it["adminHidden"]) }
}

// ── 남의 배 셈 (옛 앱 pubVoyName · voyNm · rvUsedName · rvStarText · wxText · BOAT_SPEC · CI_KINDS …)
object Oth {
    val SUBS = listOf("voyage" to "항해일지", "maint" to "정비수첩", "review" to "제품리뷰", "boatrv" to "배 리뷰")
    val RV_USED = listOf("new" to "설치한 지 얼마 안 됨", "y1" to "1년 미만", "y3" to "1~3년", "y3up" to "3년 이상")
    fun rvUsedName(k: String) = RV_USED.firstOrNull { it.first == k }?.let { t(it.second) } ?: ""
    fun rvStarText(n: JsonElement?): String {
        val v = Math.round(numOf(n) ?: 0.0).toInt().coerceIn(0, 5)
        return "★".repeat(v) + "☆".repeat(5 - v)
    }
    fun pubVoyName(v: JsonObject): String {
        val tt = (v.s("title") ?: "").trim()
        if (tt.isNotEmpty()) return tt
        val f = v.s("from") ?: ""; val to = v.s("to") ?: ""
        if (f.isNotEmpty() || to.isNotEmpty()) return (f.ifEmpty { "—" }) + " → " + (to.ifEmpty { "—" })
        return ""
    }
    private fun hav(a: Double, b: Double, c: Double, d: Double): Double {
        val R = 6371.0; val r = PI / 180
        val dLat = (c - a) * r; val dLon = (d - b) * r
        val q = sin(dLat / 2).pow(2) + cos(a * r) * cos(c * r) * sin(dLon / 2).pow(2)
        return 2 * R * asin(sqrt(q))
    }
    private fun ll(p: JsonElement?): Pair<Double, Double>? {
        val o = p as? JsonObject ?: return null
        fun nn(k: String) = (o[k] as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull
        val la = nn("la"); val lo = nn("lo")
        if (la != null && lo != null) return la to lo
        val la2 = nn("lat"); val lo2 = nn("lon")
        if (la2 != null && lo2 != null) return la2 to lo2
        return null
    }
    private fun km(a: List<Pair<Double, Double>?>): Double {
        if (a.size < 2) return 0.0
        var k = 0.0
        for (i in 1 until a.size) { val p = a[i - 1]; val q = a[i]; if (p != null && q != null) k += hav(p.first, p.second, q.first, q.second) }
        return k
    }
    // 옛 앱 voyNm — 적은 거리 → 항적 → 찍은 자리 차례. from: typed · track · marks, pts: 쓴 점 수
    data class Nm(val nm: Double, val from: String, val pts: Int)
    fun voyNm(v: JsonObject): Nm? {
        val typed = (v.s("nm") ?: "").trim()
        if (typed.isNotEmpty()) { val n = typed.takeWhile { it in "0123456789.-" }.toDoubleOrNull(); if (n != null && n.isFinite() && n > 0) return Nm(n, "typed", 0) }
        val trk = v.arr("trk")
        if (trk.size >= 2) { val k = km(trk.map { ll(it) }); if (k > 0) return Nm(k / 1.852, "track", trk.size) }
        val marks = mutableListOf<Pair<Double, Double>?>()
        ll(v["posOut"])?.let { marks.add(it) }
        objsOf(v["logs"]).sortedBy { strOf(it["time"]) }.forEach { g -> ll(g["pos"])?.let { marks.add(it) } }
        ll(v["posIn"])?.let { marks.add(it) }
        if (marks.size >= 2) { val k = km(marks); if (k > 0) return Nm(k / 1.852, "marks", marks.size) }
        return null
    }
    fun voyNmNum(v: JsonObject): Double = voyNm(v)?.nm ?: 0.0
    // ★ 5.46 — 러시아어 화면은 키릴 기호와 소수 쉼표 (옛 앱 uSym · decL · nU)
    val UNIT_RU = mapOf("kt" to "уз", "m" to "м", "cm" to "см", "mm" to "мм", "km" to "км", "h" to "ч", "ft" to "фт", "L" to "л", "L/h" to "л/ч")
    fun uSym(u: String) = if (I18n.lang() == "ru") UNIT_RU[u] ?: u else u
    fun decL(v: String) = if (I18n.lang() == "ru") v.replace(".", ",") else v
    fun nU(v: String, u: String): String {
        val w = if (u == "L" || u == "L/h" || I18n.lang() == "ru" || I18n.lang() == "en") " " else ""
        return decL(v) + w + uSym(u)
    }
    // 옛 앱 JS 가 숫자를 글자로 낼 때 (12 → "12", 12.5 → "12.5")
    fun jsNum(d: Double): String = if (d == Math.floor(d) && abs(d) < 1e15) d.toLong().toString() else d.toString()
    private fun numS(v: JsonElement?): String {
        val p = v as? JsonPrimitive
        if (p != null && !p.isString && p.booleanOrNull == null) p.doubleOrNull?.let { return jsNum(it) }
        return strOf(v)
    }
    // 옛 앱 wxText — 남의 배는 옛 기록이 글자로 오거나 한 겹 더 싸여 온다
    fun wxText(w: JsonElement?): String {
        if (!Pub.truthy(w) || w == null) return ""
        if (w is JsonPrimitive && w.isString) return t(w.content)
        val o = w as? JsonObject ?: return ""
        (o["text"] as? JsonObject)?.let { return wxText(it) }
        fun has(k: String) = o[k] != null && o[k] !is JsonNull
        if (!(has("kt") || has("wave") || has("tide") || has("temp"))) return t(strOf(o["text"]))
        val parts = mutableListOf<String>()
        if (has("kt")) parts.add((if (has("dir")) kr.baetnil.app.ui.dirName(numOf(o["dir"]) ?: 0.0) else "") + " " + nU(numS(o["kt"]), "kt")
            + (if (has("gust")) I18n.tsub("(돌풍 {n})", mapOf("n" to numS(o["gust"]))) else ""))
        if (has("wave")) parts.add(I18n.tsub("파고 {n}m", mapOf("n" to decL(String.format(java.util.Locale.US, "%.1f", numOf(o["wave"]) ?: 0.0)))))
        if (has("tide")) parts.add(I18n.tsub("조위 {n}cm", mapOf("n" to numS(o["tide"]))))
        if (has("temp")) parts.add(numS(o["temp"]) + "℃")
        return if (parts.isEmpty()) t("자료 없음") else parts.joinToString(" · ")
    }
    // 옛 앱 BOAT_SPEC — 이름과 단위 (순서 그대로)
    data class Spec(val k: String, val label: String, val unit: String)
    val SPEC = listOf(
        Spec("loa", "전장(LOA)", "m"), Spec("draft", "흘수", "m"), Spec("airDraft", "공기흘수", "m"), Spec("margin", "교량 안전여유", "m"),
        Spec("fuelTank", "연료 탱크", "L"), Spec("maxWind", "출항 한계 풍속", "kt"), Spec("maxGust", "한계 돌풍", "kt"), Spec("maxWave", "출항 한계 파고", "m"),
        Spec("maxPeriod", "주의 파주기", "초"), Spec("minVis", "최소 시정", "km"), Spec("maxCurrent", "한계 조류", "kt"),
        Spec("reef1", "1단 리프 풍속", "kt"), Spec("reef2", "2단 리프 풍속", "kt"), Spec("reef3", "3단 리프 풍속", "kt"), Spec("jibDown", "헤드세일 교체 풍속", "kt"),
        Spec("sailArea", "메인세일 면적", "m²"), Spec("mastH", "마스트 높이", "m"), Spec("cruiseKt", "순항 속력", "kt"), Spec("burnLph", "순항 시 연료 소모량", "L/h"),
        Spec("planeKt", "활주 시작 속력", "kt"), Spec("maxPax", "승선 정원", "명"), Spec("fishDepth", "주 조업 수심", "m"), Spec("anchorRope", "앵커 로프 길이", "m"),
        Spec("liveTank", "활어창 용량", "L"), Spec("waterTank", "청수 탱크", "L"), Spec("engine", "엔진", ""))
    fun specVal(v: JsonElement?) = decL(numS(v))
    // 옛 앱 CI_KINDS · CI_LABS · ciHref · ciShow · ciLabName
    val CI_KINDS = listOf("tel" to "전화", "email" to "이메일", "insta" to "인스타그램", "kakao" to "카카오톡",
        "fb" to "페이스북", "yt" to "유튜브", "web" to "홈페이지", "etc" to "기타")
    val CI_LABS = listOf("" to "선택 안 함", "biz" to "영업용", "office" to "사무용", "etc" to "기타", "custom" to "직접 입력")
    fun ciKindName(k: String) = (CI_KINDS.firstOrNull { it.first == k } ?: CI_KINDS[0]).second
    fun ciLabName(c: JsonObject): String {
        val lab = strOf(c["lab"]); if (lab.isEmpty()) return ""
        if (lab == "custom") return strOf(c["cl"]).trim()
        return CI_LABS.firstOrNull { it.first == lab }?.let { t(it.second) } ?: ""
    }
    fun ciHref(c: JsonObject): String? {
        val v = strOf(c["v"]).trim(); if (v.isEmpty()) return null
        val ty = strOf(c["t"])
        if (ty == "tel") return "tel:" + v.filter { it in "0123456789+" }
        if (ty == "email") return "mailto:$v"
        if (ty == "insta") return "https://www.instagram.com/" + android.net.Uri.encode(v, "/") + "/"
        return if (Regex("^https?://", RegexOption.IGNORE_CASE).containsMatchIn(v)) v else "https://$v"
    }
    fun ciShow(c: JsonObject): String {
        val v = strOf(c["v"]); val ty = strOf(c["t"])
        if (ty == "insta") return "@$v"
        if (ty == "tel" || ty == "email") return v
        return v.replace(Regex("^https?://", RegexOption.IGNORE_CASE), "").removeSuffix("/")
    }
    // 옛 앱 POST_KINDS
    val POST_KINDS = listOf("notice" to "공지", "hand" to "인수인계", "free" to "일반")
    fun durOf(v: JsonElement?): String { val d = Logic.durText(numOf(v)); return d.ifEmpty { strOf(v) } }

    // 옛 앱 boatPageSecs — 공개로 켜 둔 것만 메뉴에 뜬다
    fun secs(x: JsonObject): List<Pair<String, String>> {
        val spec = !x.s("maker").isNullOrEmpty() || !x.s("model").isNullOrEmpty() || Pub.truthy(x["year"]) || ((x["spec"] as? JsonObject)?.isNotEmpty() == true)
        val phone = !x.s("phone").isNullOrEmpty() || x.arr("cinfo").isNotEmpty()
        val has = mapOf("intro" to x.arr("intro").isNotEmpty(), "spec" to spec, "voyage" to x.arr("voyage").isNotEmpty(),
            "mlog" to x.arr("mlog").isNotEmpty(), "review" to x.arr("review").isNotEmpty(), "gear" to x.arr("gear").isNotEmpty(),
            "roster" to x.arr("roster").isNotEmpty(), "board" to x.arr("posts").isNotEmpty(), "phone" to phone)
        return listOf("intro" to "배 소개", "spec" to "제원", "voyage" to "항해일지", "mlog" to "정비수첩", "review" to "제품 리뷰",
            "gear" to "보유 장비", "roster" to "구성원", "board" to "게시판", "phone" to "연락처").filter { has[it.first] == true }
    }

    // ── 여러 배의 기록을 한 줄로 편다 (옛 앱 expFlat · expRows)
    data class Row(val b: JsonObject, val r: JsonObject, val old: Boolean)
    fun flat(all: List<JsonObject>, kind: String): List<Row> =
        Explore.visible(all).flatMap { x -> objsOf(x[kind]).map { Row(x, it, false) } }
    fun lvCom(r: JsonObject): Boolean { val l = r.s("lv") ?: "com"; return l.isEmpty() || l == "com" }
    fun rows(all: List<JsonObject>, kind: String, q0: String): List<Row> {
        val q = q0.trim().lowercase()
        fun hit(parts: List<String?>) = q.isEmpty() || parts.filterNotNull().joinToString(" ").lowercase().contains(q)
        if (kind == "voyage") {
            // ★ 4.70 — 「내 배에 들어온 사람만」 은 목록에 안 싣는다. 배를 열어야 보인다.
            return flat(all, "voyage").filter { lvCom(it.r) }
                .filter { o -> hit(listOf(o.r.s("title"), o.r.s("from"), o.r.s("to"), o.r.s("note"), o.b.s("name"), o.b.s("port"))) }
                .sortedByDescending { it.r.s("date") ?: "" }
        }
        if (kind == "maint") {
            // ★ 정비수첩만 보여 준다. 옛 판(4.54~4.62)이 정기점검에 붙여 올린 절차도 같이 읽는다.
            val now = flat(all, "mlog").filter { lvCom(it.r) }
            val old = flat(all, "maint").filter { it.r.arr("how").isNotEmpty() }.map { o ->
                Row(o.b, buildJsonObject {
                    put("id", o.r["id"] ?: JsonNull); put("date", o.r.s("lastDate") ?: ""); put("title", o.r.s("name") ?: "")
                    put("how", o.r.arr("how")); put("hard", o.r["hard"] ?: JsonNull); put("work", o.r["work"] ?: JsonNull)
                    put("cost", o.r["cost"] ?: JsonNull); put("used", o.r["used"] ?: JsonNull); put("sys", o.r.s("grp") ?: "")
                }, true)
            }
            return (now + old)
                .filter { o -> hit(listOf(o.r.s("title"), o.r.s("gear"), o.r.s("maker"), o.r.s("model"), o.r.s("kind"), o.r.s("sys"), o.b.s("name"))) }
                .sortedWith(compareByDescending<Row> { it.r.arr("how").size }.thenByDescending { it.r.s("date") ?: "" })
        }
        // 리뷰 — 잘 채운 것이 위로. 제품 리뷰와 배 리뷰를 갈라 준다.
        val wantBoat = kind == "boatrv"
        return flat(all, "review").filter { lvCom(it.r) }
            .filter { (it.r.s("typ") == "boat") == wantBoat }
            .filter { o -> hit(listOf(o.r.s("title"), o.r.s("maker"), o.r.s("model"), o.r.s("kind"), o.r.s("sys"), o.r.s("text"))) }
            .sortedWith(compareByDescending<Row> { numOf(it.r["full"]) ?: 0.0 }.thenByDescending { it.r.s("date") ?: "" })
    }
    // 옛 앱 exploreFilter
    fun boatFilter(list: List<JsonObject>, q0: String): List<JsonObject> {
        val q = q0.trim().lowercase()
        if (q.isEmpty()) return list
        return list.filter { x -> listOf("name", "port", "maker", "model", "typeName").any { (x.s(it) ?: "").lowercase().contains(q) } }
    }
    fun money(v: JsonElement?): String = money(numOf(v) ?: 0.0)
    fun money(n: Double): String {
        val f = java.text.NumberFormat.getNumberInstance(); f.maximumFractionDigits = 3
        return f.format(n)
    }
}
