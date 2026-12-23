package kr.baetnil.app.data

import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.t
import java.text.Normalizer
import java.time.Instant
import java.time.format.DateTimeFormatter

// ★ 배 공개 — 옛 앱 PUB_KEYS · SPEC_LEVELS · PUB_LEVELS · POS_LEVELS · 항적 가리개 · PUB_OUT · buildPublic ·
//   pushPublic · pubFit · pubRefresh · window.__pub 그대로 (index.html 20308~21100 · 23990~24060 · 53387).
//   ★ 밖에 내보내는 사본(boatPublic)은 「저장하는 문 하나」 가 같이 다시 만든다 (옛 5.5 saveMR → pubRefresh).
//     1.5초 모았다가 한 번. 항적을 기록하는 동안에는 미루고, 기록을 끌 때 한 번 한다.
object Pub {
    data class PK(val k: String, val name: String, val sub: String)
    // 옛 앱 PUB_KEYS
    val KEYS = listOf(
        PK("port", "홈포트", "어느 항에 있는지"),
        PK("spec", "제원", "제조사·모델·연식·길이·폭"),
        PK("intro", "소개 페이지", "글과 사진, 유튜브 링크"),
        PK("phone", "연락처", "전화·이메일·SNS"),
        PK("board", "게시판 공개 글", "공개로 표시한 글만"),
        PK("voyage", "항해일지", "기록 내용과 사진 · 동승자는 공개되지 않음 · 항적은 항해마다 따로 켤 수 있음"),
        PK("maint", "정비 기록 · 정비수첩", "항목과 날짜 · 정비수첩은 한 건씩 따로 공개할 수 있음 · 입력하신 메모도 함께 공개됨"),
        PK("gear", "보유 장비", "물품 이름만 · 보관 위치는 공개되지 않음"),
        PK("review", "제품 리뷰 · 배 리뷰", "제품·별점·사용 후기 · 구매 가격은 리뷰마다 따로 공개할 수 있음 · 입력하신 메모도 함께 공개됨"),
        PK("roster", "회원 명부", "이름과 등급만 · 회비·부재는 공개되지 않음"),
        PK("biz", "영업용", "영업 탭에 실립니다"))
    data class Lv(val k: String, val name: String, val sub: String)
    // 옛 앱 SPEC_LEVELS
    val SPEC_LEVELS = listOf(
        Lv("none", "비공개", "제원이 공개되지 않습니다."),
        Lv("base", "기본 정보만", "제조사·모델·연식·길이·폭만 공개됩니다."),
        Lv("full", "상세 정보까지", "입력하신 제원을 모두 공개합니다. 출항 한계 풍속·리프 풍속도 포함됩니다."))
    // 옛 앱 PUB_LEVELS (항해일지 · 정비수첩 · 리뷰가 같은 표)
    val PUB_LEVELS = listOf(
        Lv("com", "공개", "누구나 볼 수 있습니다. 「남의 배」 목록에도 표시됩니다."),
        Lv("boat", "일부 공개", "내 배 페이지에 들어온 사람은 누구나 볼 수 있습니다. 「남의 배」 목록에는 표시되지 않습니다."),
        Lv("none", "비공개", "나와 이 배의 구성원만 볼 수 있습니다."))
    // 옛 앱 POS_LEVELS · POS_DEF
    val POS_LEVELS = listOf(
        Lv("exact", "정확한 위치", "좌표가 그대로 공개됩니다"),
        Lv("area", "해역만", "좌표는 공개되지 않고 해역 이름만 공개됩니다"),
        Lv("none", "위치 비공개", "사진과 본문만 공개됩니다"))
    const val POS_DEF = "area"
    // 옛 앱 TRK_HIDE · TRK_HIDE_DEF (해리)
    val TRK_HIDE = listOf(0.0, 0.5, 1.0, 2.0)
    const val TRK_HIDE_DEF = 1.0
    // 옛 앱 BOAT_SPEC 의 칸 (순서 그대로)
    val SPEC_KEYS = listOf("loa", "draft", "airDraft", "margin", "fuelTank", "maxWind", "maxGust", "maxWave", "maxPeriod", "minVis",
        "maxCurrent", "reef1", "reef2", "reef3", "jibDown", "sailArea", "mastH", "cruiseKt", "burnLph", "planeKt", "maxPax", "fishDepth",
        "anchorRope", "liveTank", "waterTank", "engine")

    // JS 의 「!!값」
    fun truthy(v: JsonElement?): Boolean = when (v) {
        null, JsonNull -> false
        is JsonPrimitive -> if (v.isString) v.content.isNotEmpty() else v.booleanOrNull ?: (v.doubleOrNull?.let { it != 0.0 && !it.isNaN() } ?: false)
        else -> true
    }
    private fun pubOf(b: JsonObject?) = b?.get("pub") as? JsonObject
    fun pubOn(b: JsonObject?, key: String) = truthy(pubOf(b)?.get(key))
    // 옛 앱 isPublic — 「배 둘러보기에 표시」(listed)가 먼저. 없으면(5.34 까지 만든 배) 하나라도 켜져 있으면 표시.
    fun isPublic(b: JsonObject?): Boolean {
        val p = pubOf(b)
        val l = (p?.get("listed") as? JsonPrimitive)?.booleanOrNull
        if (l == false) return false
        if (l == true) return true
        return KEYS.any { truthy(p?.get(it.k)) }
    }
    fun specLv(b: JsonObject?): String {
        val v = pubOf(b)?.get("spec")
        if ((v as? JsonPrimitive)?.let { it.isString && it.content == "full" } == true) return "full"
        return if (truthy(v)) "base" else "none"
    }
    fun specLvOne(b: JsonObject?) = SPEC_LEVELS.firstOrNull { it.k == specLv(b) } ?: SPEC_LEVELS[0]
    // 옛 앱 setPub — 제원만 'full' 을 더 받는다
    fun setPub(b: JsonObject, key: String, on: JsonElement): JsonObject? {
        if (KEYS.none { it.k == key }) return null
        val p = (pubOf(b) ?: JsonObject(emptyMap())).toMutableMap()
        p[key] = if ((on as? JsonPrimitive)?.let { it.isString && it.content == "full" } == true) JsonPrimitive("full") else JsonPrimitive(truthy(on))
        return JsonObject(b + ("pub" to JsonObject(p)))
    }
    fun setListed(b: JsonObject, on: Boolean): JsonObject {
        val p = (pubOf(b) ?: JsonObject(emptyMap())).toMutableMap()
        p["listed"] = JsonPrimitive(on)
        return JsonObject(b + ("pub" to JsonObject(p)))
    }

    // ── 기록 하나의 공개 단계 (옛 앱 pubLvOf · voyLv · mlogLv · rvLv · mrLv)
    fun pubLvOf(it: JsonObject?, dflt: String): String {
        val k = it?.s("pubLv")
        if (PUB_LEVELS.any { l -> l.k == k }) return k!!
        val p = (it?.get("pub") as? JsonPrimitive)?.booleanOrNull
        if (p == true) return "com"
        if (p == false) return "none"
        return dflt
    }
    fun pubLvOne(k: String) = PUB_LEVELS.firstOrNull { it.k == k } ?: PUB_LEVELS[0]
    fun voyLv(v: JsonObject?) = pubLvOf(v, "com")
    fun mlogLv(m: JsonObject?) = pubLvOf(m, "none")
    fun rvLv(r: JsonObject?) = pubLvOf(r, "com")
    fun mrLv(ty: String, it: JsonObject?) = when (ty) { "voyage" -> voyLv(it); "review" -> rvLv(it); else -> mlogLv(it) }
    // 옛 앱 pubLvSet — pub 도 같이 맞춘다
    fun withLv(it: JsonObject, k: String) = JsonObject(it + mapOf("pubLv" to JsonPrimitive(k), "pub" to JsonPrimitive(k != "none")))

    // ── 위치 공개 (옛 앱 posLv · seaName · posPublic)
    fun posLv(v: JsonObject?): String {
        val k = v?.s("posLv")
        if (POS_LEVELS.any { it.k == k }) return k!!
        if ((v?.get("pubTrk") as? JsonPrimitive)?.booleanOrNull == true) return "exact"
        return POS_DEF
    }
    fun posLvOne(v: JsonObject?) = POS_LEVELS.firstOrNull { it.k == posLv(v) } ?: POS_LEVELS[1]
    fun seaName(lat: Double, lon: Double): String {
        val r = News.regionOfPoint(lat, lon)
        return if (r.isNotEmpty()) I18n.tsub("{r} 해역", mapOf("r" to r)) else ""
    }
    private fun ll(p: JsonElement?): Pair<Double, Double>? {
        val o = p as? JsonObject ?: return null
        val la = o.n("lat") ?: return null; val lo = o.n("lon") ?: return null
        return if (la.isFinite() && lo.isFinite()) la to lo else null
    }
    private fun r4(x: Double) = Math.round(x * 1e4) / 1e4
    fun posPublic(v: JsonObject?, p: JsonElement?): JsonObject? {
        val (la, lo) = ll(p) ?: return null
        val k = posLv(v)
        if (k == "none") return null
        if (k == "exact") return buildJsonObject { put("lat", r4(la)); put("lon", r4(lo)) }
        val nm = seaName(la, lo)
        return if (nm.isNotEmpty()) buildJsonObject { put("area", nm) } else null
    }

    // ── 항적 공개 · 가리개 (옛 앱 trkHideNm · nmBetween · trkAnchors · trkInHide · trkPublicLine · trkPublicLogPos · legPublic · trkPublicLogArea)
    fun trkHideNm(b: JsonObject?): Double {
        val v = b?.n("trkHide") ?: return TRK_HIDE_DEF
        return if (v in TRK_HIDE) v else TRK_HIDE_DEF
    }
    fun nmBetween(a: Pair<Double, Double>, b: Pair<Double, Double>): Double {
        val R = 3440.065
        val r = Math.PI / 180
        val dLa = (b.first - a.first) * r; val dLo = (b.second - a.second) * r
        val s1 = Math.sin(dLa / 2); val s2 = Math.sin(dLo / 2)
        val h = s1 * s1 + Math.cos(a.first * r) * Math.cos(b.first * r) * s2 * s2
        return 2 * R * Math.asin(Math.min(1.0, Math.sqrt(h)))
    }
    private fun trkPts(v: JsonObject?): List<Pair<Double, Double>?> = (v?.get("trk") as? JsonArray)?.map { e ->
        val o = e as? JsonObject
        val la = o?.n("la"); val lo = o?.n("lo")
        if (la != null && lo != null && la.isFinite() && lo.isFinite()) la to lo else null
    } ?: emptyList()
    fun trkAnchors(v: JsonObject?): List<Pair<Double, Double>> {
        val out = ArrayList<Pair<Double, Double>>()
        ll(v?.get("posOut"))?.let { out.add(it) }
        ll(v?.get("posIn"))?.let { out.add(it) }
        val a = trkPts(v)
        a.firstOrNull { it != null }?.let { out.add(it) }
        a.lastOrNull { it != null }?.let { out.add(it) }
        return out
    }
    fun trkInHide(p: Pair<Double, Double>, anchors: List<Pair<Double, Double>>, nm: Double): Boolean {
        if (!(nm > 0)) return false
        return anchors.any { nmBetween(it, p) <= nm }
    }
    // 옛 앱 TRIP_KINDS · TRIP_FAR_NM · tripFar — 출발항에서 가장 멀리 간 거리(도착 · 중간 기록 · 항적)가 10해리를 넘는가
    //   ★ 글자('원거리 항해')만 보는 게 아니라 거리도 함께 본다. 직접 쓴 말이어도 안 놓친다.
    val TRIP_KINDS = listOf("출조", "연안 항해", "원거리 항해", "회항", "시운전")
    const val TRIP_FAR_NM = 10      // 해리 — 이 밖은 원거리 수상레저활동 신고 대상
    fun tripFar(v: JsonObject?): Boolean {
        val a = ll(v?.get("posOut")) ?: return false
        var mx = ll(v?.get("posIn"))?.let { nmBetween(a, it) } ?: 0.0
        (v?.get("logs") as? JsonArray)?.forEach { g -> ll((g as? JsonObject)?.get("pos"))?.let { val d = nmBetween(a, it); if (d > mx) mx = d } }
        trkPts(v).forEach { p -> if (p != null) { val d = nmBetween(a, p); if (d > mx) mx = d } }
        return mx > TRIP_FAR_NM
    }
    private fun pubTrkOn(v: JsonObject?) = (v?.get("pubTrk") as? JsonPrimitive)?.booleanOrNull == true
    fun trkPublicLine(v: JsonObject?, nm: Double): JsonArray? {
        if (posLv(v) != "exact") return null
        if (v == null || !pubTrkOn(v)) return null
        val a = trkPts(v)
        if ((v["trk"] as? JsonArray)?.size ?: 0 < 2) return null
        val anchors = trkAnchors(v)
        val out = ArrayList<JsonObject>()
        a.forEach { p ->
            if (p == null) return@forEach
            val q = r4(p.first) to r4(p.second)
            if (trkInHide(q, anchors, nm)) return@forEach
            out.add(buildJsonObject { put("lat", q.first); put("lon", q.second) })
        }
        return if (out.size > 1) JsonArray(out) else null
    }
    fun trkPublicLogPos(g: JsonObject?, v: JsonObject?, nm: Double): JsonObject? {
        val out = posPublic(v, g?.get("pos"))
        if (out == null || out["lat"] == null) return null
        if (v == null || !pubTrkOn(v)) return null
        return if (trkInHide(out.n("lat")!! to out.n("lon")!!, trkAnchors(v), nm)) null else out
    }
    fun legPublic(v: JsonObject?, p: JsonElement?, nm: Double): JsonObject? {
        val out = posPublic(v, p)
        if (out == null || out["lat"] == null) return out
        if (trkInHide(out.n("lat")!! to out.n("lon")!!, trkAnchors(v), nm)) {
            val (la, lo) = ll(p)!!
            val a = seaName(la, lo)
            return if (a.isNotEmpty()) buildJsonObject { put("area", a) } else null
        }
        return out
    }
    fun trkPublicLogArea(g: JsonObject?, v: JsonObject?): String = posPublic(v, g?.get("pos"))?.s("area") ?: ""

    // ── 밖으로 나가는 칸 (옛 앱 PUB_OUT · pubPlain)
    private val PLAIN = mapOf(
        "voyage" to listOf("id", "date", "title", "from", "to", "note", "timeOut", "timeIn", "nm", "hours", "engineH", "kind", "dateIn"),
        "mlog" to listOf("id", "date", "title", "hard", "work", "cost", "used", "note"),
        "review" to listOf("id", "title", "maker", "model", "kind", "sys", "stars", "again", "used", "text", "bad", "note", "date", "year"))
    fun pubPlain(r: JsonObject?, type: String): MutableMap<String, JsonElement> {
        val o = LinkedHashMap<String, JsonElement>()
        PLAIN[type]?.forEach { k ->
            val v = r?.get(k) ?: return@forEach
            if (v is JsonNull) return@forEach
            if (v is JsonPrimitive && v.isString && v.content.isEmpty()) return@forEach
            o[k] = v
        }
        return o
    }

    // 옛 앱 photoBudget — 한계를 넘으면 뒤엣것부터 뺀다
    fun photoBudget(list: List<JsonElement>, kb: Int): List<JsonElement> {
        val cap = kb * 1024
        val kept = ArrayList<JsonElement>(); var used = 0
        list.forEach { p ->
            val n = ((p as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content ?: p.toString()).length
            if (used + n <= cap) { kept.add(p); used += n }
        }
        return kept
    }
    private fun arrOf(o: JsonObject?, k: String): List<JsonElement> = (o?.get(k) as? JsonArray)?.toList() ?: emptyList()

    // 옛 앱 wxPublic — 숫자를 함께 담는다
    fun wxPublic(w: JsonElement?): JsonElement {
        if (w == null || !truthy(w)) return JsonPrimitive("")
        if (w is JsonPrimitive) return if (w.isString) w else JsonPrimitive("")
        val o = w as? JsonObject ?: return JsonPrimitive("")
        (o["text"] as? JsonObject)?.let { return wxPublic(it) }
        val has = listOf("kt", "wave", "tide", "temp").any { o[it] != null && o[it] !is JsonNull }
        if (!has) return JsonPrimitive((o["text"] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content ?: "")
        return buildJsonObject {
            put("at", o.s("at") ?: "")
            listOf("dir", "kt", "gust", "wave", "tide", "temp").forEach { k -> o[k]?.takeIf { it !is JsonNull }?.let { put(k, it) } }
        }
    }
    // 옛 앱 catchTotal — 출조 전체의 어종별 합계
    data class Catch(val sp: String, val n: Double, val cm: Double)
    fun catchTotal(it: JsonObject?): List<Catch> {
        val sum = LinkedHashMap<String, Catch>()
        arrOf(it, "logs").forEach { g ->
            val f = (g as? JsonObject)?.get("fish") as? JsonObject
            arrOf(f, "catches").forEach { c ->
                val co = c as? JsonObject ?: return@forEach
                val sp = (co.s("sp") ?: "").trim(); if (sp.isEmpty()) return@forEach
                val cur = sum[sp] ?: Catch(sp, 0.0, 0.0)
                val cm = co.n("cm") ?: (co.s("cm")?.toDoubleOrNull() ?: 0.0)
                val n = co.n("n") ?: (co.s("n")?.toDoubleOrNull() ?: 0.0)
                sum[sp] = Catch(sp, cur.n + n, if (cm > cur.cm) cm else cur.cm)
            }
        }
        return sum.values.filter { it.n > 0 }.sortedByDescending { it.n }
    }
    private fun num(x: Double): JsonPrimitive = if (x == Math.floor(x) && !x.isInfinite()) JsonPrimitive(x.toLong()) else JsonPrimitive(x)

    // ── 정비 · 정비수첩 · 사용기가 밖으로 나가는 문 (옛 앱 howPublic · mlogPublic · rvPublic)
    private fun howOut(x: JsonObject): JsonArray {
        val steps = Gear.howSteps(x)
        val pics = steps.mapNotNull { it["p"]?.takeIf { p -> truthy(p) } }
        val ok = photoBudget(pics, 600).toSet()
        return JsonArray(steps.take(Gear.HOW_MAX).map { v ->
            buildJsonObject {
                put("v", v.s("v") ?: "")
                v["p"]?.let { p -> if (truthy(p) && p in ok) put("p", p) }
            }
        })
    }
    fun howPublic(m: JsonObject): JsonObject {
        val o = LinkedHashMap<String, JsonElement>()
        o["id"] = m["id"] ?: JsonNull
        o["grp"] = JsonPrimitive(m.s("grp") ?: ""); o["name"] = JsonPrimitive(m.s("name") ?: ""); o["lastDate"] = JsonPrimitive(m.s("lastDate") ?: "")
        if ((m["pub"] as? JsonPrimitive)?.booleanOrNull != true) return JsonObject(o)
        o["how"] = howOut(m)
        listOf("hard", "work", "cost", "used", "note").forEach { k -> m[k]?.takeIf { truthy(it) }?.let { o[k] = it } }
        return JsonObject(o)
    }
    fun mlogPublic(d: Gear.Db, x: JsonObject): JsonObject? {
        if (mlogLv(x) == "none") return null
        val g = Gear.gearOf(d, x.s("gearId"))
        val o = pubPlain(x, "mlog")
        o["lv"] = JsonPrimitive(mlogLv(x))
        o["title"] = JsonPrimitive(Gear.mlogTitle(d, x))
        o["how"] = howOut(x)
        if (g != null) {
            o["maker"] = JsonPrimitive(g.s("maker") ?: ""); o["model"] = JsonPrimitive(g.s("model") ?: "")
            o["kind"] = JsonPrimitive(g.s("kind") ?: ""); o["sys"] = JsonPrimitive(Gear.sysOf(g))
            o["gear"] = JsonPrimitive(Gear.label(g))
            val k = prodKey(g.s("maker"), g.s("model"))
            if (k.isNotEmpty()) o["key"] = JsonPrimitive(k)
        }
        return JsonObject(o)
    }
    // 옛 앱 isBoatRv · rvTitle · rvFull · rvPrice · rvCurDef
    fun isBoatRv(x: JsonObject?) = x?.s("typ") == "boat"
    fun prodTitle(maker: String?, model: String?): String {
        val a = (maker ?: "").replace(Regex("\\s+"), " ").trim(); val b = (model ?: "").replace(Regex("\\s+"), " ").trim()
        return if (a.isNotEmpty() && b.isNotEmpty()) "$a $b" else a.ifEmpty { b }
    }
    fun rvTitle(r: JsonObject?): String {
        val t2 = prodTitle(r?.s("maker"), r?.s("model"))
        if (isBoatRv(r)) return t2.ifEmpty { t("(배 없음)") }
        return t2.ifEmpty { r?.s("kind")?.takeIf { it.isNotEmpty() }?.let { t(it) } ?: "" }.ifEmpty { t("(제품 없음)") }
    }
    fun rvFull(r: JsonObject): Int {
        var n = 0
        if ((r.n("stars") ?: r.s("stars")?.toDoubleOrNull() ?: 0.0) >= 1) n++
        if (truthy(r["used"])) n++
        if ((r.s("text") ?: "").trim().length >= 20) n++
        if ((r.s("bad") ?: "").trim().isNotEmpty()) n++
        if (arrOf(r, "photos").isNotEmpty()) n++
        return n
    }
    fun rvPrice(v: JsonElement?): Double? {
        val x = ((v as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content ?: "").replace(Regex("[,\\s]"), "")
        if (x.isEmpty()) return null
        if (!Regex("^[0-9]+(\\.[0-9]+)?$").matches(x)) return null
        val n = x.toDouble()
        return if (n.isFinite() && n >= 0) n else null
    }
    fun rvCurDef() = mapOf("kr" to "원", "jp" to "엔", "ru" to "₽")[Store.cc()] ?: "원"
    fun rvPublic(r: JsonObject): JsonObject {
        val o = pubPlain(r, "review")
        o["lv"] = JsonPrimitive(rvLv(r))
        o["typ"] = JsonPrimitive(if (isBoatRv(r)) "boat" else "")
        o["key"] = JsonPrimitive(prodKey(r.s("maker"), r.s("model")))
        o["title"] = JsonPrimitive(rvTitle(r))
        o["stars"] = num(r.n("stars") ?: r.s("stars")?.toDoubleOrNull()?.takeIf { it.isFinite() } ?: 0.0)
        o["again"] = (r["again"] as? JsonPrimitive)?.booleanOrNull?.let { JsonPrimitive(it) } ?: JsonNull
        o["full"] = JsonPrimitive(rvFull(r))
        o["photos"] = JsonArray(photoBudget(arrOf(r, "photos"), 300))
        if ((r["pubPrice"] as? JsonPrimitive)?.booleanOrNull == true) {
            rvPrice(r["price"])?.let { n ->
                o["price"] = num(n); o["cur"] = JsonPrimitive(r.s("cur")?.ifEmpty { null } ?: rvCurDef())
                r["bought"]?.takeIf { truthy(it) }?.let { o["bought"] = it }
            }
        }
        return JsonObject(o)
    }

    // ── 제품 열쇠 (옛 앱 PROD_ALIAS · prodNorm · prodMaker · prodKey)
    private val PROD_ALIAS = mapOf("volvo" to "volvopenta", "volvopentamarine" to "volvopenta", "yanmarmarine" to "yanmar",
        "bandg" to "bg", "raymarineuk" to "raymarine", "parkerracor" to "racor", "mannhummel" to "mannhummel")
    private val MARKS = Regex("\\p{M}+")
    private val NOT_KEEP = Regex("[^\\p{L}\\p{N}+]+")
    fun prodNorm(v: String?): String {
        var x = v ?: ""
        x = Normalizer.normalize(Normalizer.normalize(x, Normalizer.Form.NFKD).replace(MARKS, ""), Normalizer.Form.NFKC)
        x = x.lowercase()
        return x.replace(NOT_KEEP, "")
    }
    fun prodMaker(m: String?): String { val k = prodNorm(m); return PROD_ALIAS[k] ?: k }
    fun prodKey(maker: String?, model: String?): String {
        val mk = prodMaker(maker); val md = prodNorm(model)
        if (md.isEmpty()) return ""
        return if (mk.isNotEmpty()) "$mk|$md" else "?|$md"
    }

    // 옛 앱 ciList — 연락처 여러 개 (없으면 옛 한 칸을 첫 줄로)
    fun ciList(b: JsonObject?): List<JsonObject> {
        (b?.get("cinfo") as? JsonArray)?.let { a -> return a.mapNotNull { it as? JsonObject }.filter { (it.s("v") ?: "").trim().isNotEmpty() } }
        val ph = (b?.s("phone") ?: "").trim()
        return if (ph.isNotEmpty()) listOf(buildJsonObject { put("t", "tel"); put("v", ph); put("lab", "") }) else emptyList()
    }
    // 옛 앱 rankOf
    fun rankOf(b: JsonObject?, id: JsonElement?): JsonObject? {
        val k = (id as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content ?: return null
        return (b?.get("ranks") as? JsonObject)?.get(k) as? JsonObject
    }

    private fun isoNow(): String = DateTimeFormatter.ISO_INSTANT.format(Instant.ofEpochMilli(System.currentTimeMillis())).let {
        if (it.length == 20) it.dropLast(1) + ".000Z" else it.substring(0, 23) + "Z"
    }

    // ── 밖으로 내보낼 자료 (옛 앱 buildPublic). 여기서 걸러진 것은 어떤 경우에도 나가지 않는다.
    class Recs(val voyage: List<JsonObject>, val maint: List<JsonObject>, val repair: List<JsonObject>, val reviews: List<JsonObject>,
               val items: List<JsonObject>, val posts: List<JsonObject>)
    fun buildPublic(b: JsonObject?, r: Recs): JsonObject? {
        if (b == null || !isPublic(b)) return null
        val o = LinkedHashMap<String, JsonElement>()
        o["id"] = b["id"] ?: JsonNull
        o["name"] = JsonPrimitive(b.s("name") ?: ""); o["type"] = JsonPrimitive(b.s("type") ?: "")
        o["typeName"] = JsonPrimitive(Store.BOAT_TYPES[b.s("type")] ?: "")
        o["biz"] = JsonPrimitive(pubOn(b, "biz")); o["ts"] = JsonPrimitive(isoNow())
        if (pubOn(b, "port")) o["port"] = JsonPrimitive(b.s("port") ?: "")
        if (pubOn(b, "spec")) {
            o["maker"] = JsonPrimitive(b.s("maker") ?: ""); o["model"] = JsonPrimitive(b.s("model") ?: "")
            o["year"] = b["year"]?.takeIf { truthy(it) } ?: JsonPrimitive("")
            val sp = b["spec"] as? JsonObject
            o["loa"] = sp?.get("loa")?.takeIf { truthy(it) } ?: JsonPrimitive("")
            o["beam"] = sp?.get("beam")?.takeIf { truthy(it) } ?: JsonPrimitive("")
            if (specLv(b) == "full") o["spec"] = buildJsonObject {
                SPEC_KEYS.forEach { k ->
                    val v = sp?.get(k) ?: return@forEach
                    if (v is JsonNull || (v is JsonPrimitive && v.isString && v.content.isEmpty())) return@forEach
                    put(k, v)
                }
            }
        }
        if (pubOn(b, "phone")) {
            o["phone"] = JsonPrimitive(b.s("phone") ?: "")
            val cl = ciList(b)
            if (cl.isNotEmpty()) o["cinfo"] = JsonArray(cl.map { c -> buildJsonObject {
                put("t", c["t"] ?: JsonNull); put("v", c["v"] ?: JsonNull)
                c["lab"]?.takeIf { truthy(it) }?.let { put("lab", it) }; c["cl"]?.takeIf { truthy(it) }?.let { put("cl", it) }
            } })
        }
        if (pubOn(b, "intro")) o["intro"] = b["intro"] as? JsonArray ?: JsonArray(emptyList())
        if (pubOn(b, "board")) {
            o["posts"] = JsonArray(r.posts.filter { (it["pub"] as? JsonPrimitive)?.booleanOrNull == true }.map { p ->
                val kept = photoBudget(arrOf(p, "photos"), 500)
                val ok = kept.toSet()
                buildJsonObject {
                    listOf("id", "kind", "title", "body").forEach { k -> p[k]?.let { put(k, it) } }
                    put("photos", JsonArray(kept))
                    put("blocks", JsonArray(arrOf(p, "blocks").filter { x -> (x as? JsonObject)?.s("t") != "photo" || (x as JsonObject)["v"] in ok }))
                    put("byName", p.s("byName") ?: ""); put("ts", p.s("ts") ?: "")
                }
            })
        }
        if (pubOn(b, "voyage")) {
            val hideNm = trkHideNm(b)
            o["voyage"] = JsonArray(r.voyage.filter { voyLv(it) != "none" && !truthy(it["plan"]) }
                .sortedByDescending { it.s("date") ?: "" }
                .map { v ->
                    val m = pubPlain(v, "voyage")
                    m["lv"] = JsonPrimitive(voyLv(v))
                    m["trk"] = trkPublicLine(v, hideNm) ?: JsonNull
                    m["logs"] = JsonArray(arrOf(v, "logs").mapNotNull { it as? JsonObject }.map { g ->
                        val q = trkPublicLogPos(g, v, hideNm)
                        buildJsonObject {
                            put("time", g.s("time") ?: ""); put("kind", g.s("kind") ?: ""); put("text", g.s("text") ?: ""); put("eng", g.s("eng") ?: "")
                            val gw = wxPublic(g["wx"]); if (truthy(gw)) put("wx", gw)
                            val gp = photoBudget(arrOf(g, "photos").take(2), 120); if (gp.isNotEmpty()) put("photos", JsonArray(gp))
                            if (q != null) put("pos", q) else { val ar = trkPublicLogArea(g, v); if (ar.isNotEmpty()) put("area", ar) }
                        }
                    })
                    m["posOut"] = legPublic(v, v["posOut"], hideNm) ?: JsonNull
                    m["posIn"] = legPublic(v, v["posIn"], hideNm) ?: JsonNull
                    m["wxOut"] = wxPublic(v["wxOut"]); m["wxIn"] = wxPublic(v["wxIn"])
                    // ★ 옛 앱은 catchTotal 의 sp 를 name 으로 옮겨 담는다 (남의 배 화면이 f.name 을 읽는다)
                    m["fish"] = JsonArray(catchTotal(v).map { c -> buildJsonObject { put("name", c.sp); put("n", num(c.n)) } })
                    m["photos"] = JsonArray(photoBudget(arrOf(v, "photos"), 300))
                    m["phOut"] = JsonArray(photoBudget(arrOf(v, "phOut").take(3), 150))
                    m["phIn"] = JsonArray(photoBudget(arrOf(v, "phIn").take(3), 150))
                    JsonObject(m)
                })
        }
        if (pubOn(b, "maint")) {
            val d = Gear.Db(r.maint, r.repair, r.reviews, r.items, emptyList())
            o["maint"] = JsonArray(Gear.maintRows(d).map { howPublic(it) })
            o["mlog"] = JsonArray(Gear.mlogRows(d).mapNotNull { mlogPublic(d, it) })
        }
        if (pubOn(b, "review")) {
            // 옛 앱 rvRows — 제품 리뷰만 (typ 'boat' 은 rvRows 에 안 든다)
            o["review"] = JsonArray(r.reviews.filter { !isBoatRv(it) && rvLv(it) != "none" }.map { rvPublic(it) })
        }
        if (pubOn(b, "gear")) {
            o["gear"] = JsonArray(r.items.filter { !truthy(it["parentId"]) }.map { i -> buildJsonObject {
                put("id", i["id"] ?: JsonNull); put("name", i.s("name") ?: "")
                put("qty", i["qty"]?.takeIf { truthy(it) } ?: JsonPrimitive(1))
            } })
        }
        if (pubOn(b, "roster")) {
            val names = b["memberNames"] as? JsonObject
            val mem = b["members"] as? JsonObject ?: JsonObject(emptyMap())
            o["roster"] = JsonArray(mem.keys.map { uid -> buildJsonObject {
                put("name", names?.s(uid)?.takeIf { it.isNotEmpty() } ?: t("이름 미등록"))
                put("rank", rankOf(b, mem[uid])?.s("name") ?: "")
            } })
        }
        return JsonObject(o)
    }

    // 옛 앱 pubFit — 1MiB 를 넘을 때만 공개 사본의 항적을 들어갈 만큼만 줄인다 (1m 부터 두 배씩)
    fun pubFit(data: JsonObject, b: JsonObject): JsonObject {
        val voy = data["voyage"] as? JsonArray ?: return data
        val parts = listOf("boatPublic", b.s("id") ?: "")
        fun fits(d: JsonObject) = Track.fsDocSize(parts, JsonObject(mapOf("owner" to JsonPrimitive("x".repeat(28))) + d)) <= Track.FS_DOC_MAX
        if (fits(data)) return data
        val orig = voy.map { (it as? JsonObject)?.get("trk") as? JsonArray }
        var tol = 1.0
        while (tol <= 65536) {
            val nv = voy.mapIndexed { i, e ->
                val v = e as? JsonObject ?: return@mapIndexed e
                val a = orig[i]
                if (a == null || a.size < 3) return@mapIndexed v
                val pts = a.mapNotNull { q -> (q as? JsonObject)?.let { o -> val la = o.n("lat"); val lo = o.n("lon"); if (la != null && lo != null) Track.Pt(la, lo, "") else null } }
                JsonObject(v + ("trk" to JsonArray(Track.simplify(pts, tol).map { p -> buildJsonObject { put("lat", p.la); put("lon", p.lo) } })))
            }
            val d = JsonObject(data + ("voyage" to JsonArray(nv)))
            if (fits(d)) return d
            tol *= 2
        }
        return JsonObject(data + ("voyage" to JsonArray(voy.mapIndexed { i, e ->
            val v = e as? JsonObject ?: return@mapIndexed e
            val a = orig[i]
            if (a == null || a.size < 3) v else {
                val pts = a.mapNotNull { q -> (q as? JsonObject)?.let { o -> val la = o.n("lat"); val lo = o.n("lon"); if (la != null && lo != null) Track.Pt(la, lo, "") else null } }
                JsonObject(v + ("trk" to JsonArray(Track.simplify(pts, 65536.0).map { p -> buildJsonObject { put("lat", p.la); put("lon", p.lo) } })))
            }
        })))
    }

    // ── 서버 (옛 앱 window.__pub)
    private fun fs() = FirebaseFirestore.getInstance()
    private fun uid(): String? = runCatching { FirebaseAuth.getInstance().currentUser?.uid }.getOrNull()
    /** 목록을 다시 받아야 할 때 하나씩 오른다 (옛 앱 bust('explore:0') · bust('explore:1')) */
    val bust = MutableStateFlow(0)
    suspend fun put(boatId: String, data: JsonObject) {
        // ★ 옛 5.73 — 심사용 계정의 배는 밖에 내보내지 않는다. 이미 나가 있는 사본은 이 자리에서 거둔다
        if (Pages.amReview()) { runCatching { fs().collection("boatPublic").document(boatId).delete().await() }; bust.value = bust.value + 1; return }
        @Suppress("UNCHECKED_CAST")
        val m = (Json.toFs(data) as Map<String, Any?>) + ("owner" to (uid() ?: ""))
        fs().collection("boatPublic").document(boatId).set(m).await()
        bust.value = bust.value + 1
    }
    suspend fun remove(boatId: String) {
        runCatching { fs().collection("boatPublic").document(boatId).delete().await() }
        bust.value = bust.value + 1
    }
    suspend fun patch(boatId: String, body: JsonObject) {
        @Suppress("UNCHECKED_CAST")
        fs().collection("boatPublic").document(boatId).set(Json.toFs(body) as Map<String, Any?>, SetOptions.merge()).await()
        bust.value = bust.value + 1
    }
    private val E2E_NAME = Regex("자동검사|심사용")   // ★ 옛 5.73
    suspend fun list(biz: Boolean): List<JsonObject> {
        val snap = fs().collection("boatPublic").whereEqualTo("biz", biz).get().await()
        return snap.documents.map { d -> Json.fromFs(d.data) as? JsonObject ?: JsonObject(emptyMap()) }
            .filter { x -> !((x["e2e"] as? JsonPrimitive)?.booleanOrNull == true || E2E_NAME.containsMatchIn(x.s("name") ?: "")) }
            .sortedByDescending { it.s("ts") ?: "" }
    }
    suspend fun one(boatId: String): JsonObject? {
        val d = fs().collection("boatPublic").document(boatId).get().await()
        return if (d.exists()) Json.fromFs(d.data) as? JsonObject else null
    }

    // 옛 앱 pushPublic — 공개 자료를 밖에 내보낸다 (비공개면 지운다)
    suspend fun pushPublic(b: JsonObject, r: Recs) {
        if (uid() == null) return
        val id = b.s("id") ?: return
        val data = buildPublic(b, r)?.let { pubFit(it, b) }
        if (data != null) runCatching { put(id, data) } else runCatching { remove(id) }
    }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var timer: Job? = null
    // 옛 앱 pubRefresh — 1.5초 모았다가 한 번. 항적을 기록하는 동안에는 미룬다(입항을 적을 때 한 번 한다).
    fun refresh() {
        if (kr.baetnil.app.Trk.on()) return
        timer?.cancel()
        timer = scope.launch {
            delay(1500)
            val bid = Store.cur.value ?: return@launch
            val b = Store.boatDoc(bid) ?: return@launch
            pushPublic(b, Recs(Store.allRecs(bid, "voyage"), Store.allRecs(bid, "maint"), Store.allRecs(bid, "repair"),
                Store.allRecs(bid, "reviews"), Store.allRecs(bid, "items"), Store.allRecs(bid, "posts")))
        }
    }

    // ── 올리기 전에 거르기 (옛 앱 BAD_OK · BAD_WORDS · badReadable · badWord · badOk · pubTexts)
    private val BAD_OK = listOf("시발점", "시발역", "시발지", "시발자", "시발항")
    private val BAD_WORDS = listOf("씨발", "시발", "씨빨", "씨발놈", "개새끼", "개색기", "병신", "지랄", "좆", "썅",
        "니미", "미친놈", "창녀", "걸레년", "개년", "개놈", "호로새끼",
        "fuck", "cunt", "nigger", "faggot", "whore", "motherfucker", "asshole",
        "блядь", "бляд", "хуй", "пизда", "ебать", "ебан", "сука")
    private val URLISH = Regex("^\\s*(data:|https?:|blob:)", RegexOption.IGNORE_CASE)
    private val WS = Regex("\\s")
    private val SYM = Regex("[.,·~^*_\\-/\\\\|!?\"'()\\[\\]{}<>@#$%&+=:;0-9]")
    private fun badReadable(x: String): String {
        if (URLISH.containsMatchIn(x)) return ""
        if (x.length > 200 && !WS.containsMatchIn(x)) return ""
        return x
    }
    fun badWord(xs: List<String>): String {
        val raw = xs.map(::badReadable).filter { it.isNotEmpty() }.joinToString(" ")
        var one = raw.lowercase().replace(SYM, "")
        BAD_OK.forEach { ok -> one = one.split(ok).joinToString(" ") }
        return BAD_WORDS.firstOrNull { one.contains(it) } ?: ""
    }
    fun badOk(xs: List<String>): Boolean {
        val w = badWord(xs)
        if (w.isEmpty()) return true
        kr.baetnil.app.ui.Say.tell(I18n.tsub("「{w}」 같은 말은 올릴 수 없습니다.", mapOf("w" to w)) + "\n\n" + t("해당 부분을 수정해 주세요."))
        return false
    }
    // 옛 앱 pubTexts — 기록 하나에서 사람이 읽는 글만 모은다
    private val TEXT_KEYS = listOf("title", "name", "text", "note", "work", "used", "v", "from", "to", "nm", "weather", "memo")
    fun pubTexts(it: JsonElement?): List<String> {
        val out = ArrayList<String>()
        fun take(v: JsonElement?) {
            when (v) {
                is JsonPrimitive -> if (v.isString) out.add(v.content)
                is JsonArray -> v.forEach { take(it) }
                is JsonObject -> {
                    TEXT_KEYS.forEach { k -> (v[k] as? JsonPrimitive)?.takeIf { it.isString }?.let { out.add(it.content) } }
                    (v["logs"] as? JsonArray)?.forEach { take(it) }
                    (v["how"] as? JsonArray)?.forEach { take(it) }
                }
                else -> {}
            }
        }
        take(it)
        return out.take(400)
    }
}
