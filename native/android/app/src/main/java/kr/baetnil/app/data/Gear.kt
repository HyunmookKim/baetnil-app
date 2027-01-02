package kr.baetnil.app.data

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.t
import kr.baetnil.app.ui.today

// ★ 장비 · 정비수첩 · 정기점검 · 수리 · 리뷰 · 부품을 잇는 셈 — 옛 앱 그대로 옮겼다.
//   gearRows · gearAll · gearPast · gearSpan · gearHist · mlogRows · mlogFor* · mlogNew · mlogTitle · gearOf · gearMaint ·
//   gearRepair · gearParts · gearNew · gearName · gearLabel · gearSysOf · gearSub · gearCounts · gearState · gearSysFor ·
//   gearNorm · gearWords · gearTieTitle · gearTieSub · gearGuess · gearFindRows · howSteps · howHardText · curNow · curOf ·
//   gearMakeFor · gearReplace · gearSetSys.
//   옛 앱은 한 배열(maint)에 정기점검 · 장비(typ 'gear') · 정비수첩(typ 'log')을 같이 담았다. 여기도 같은 칸(maint)이다.
object Gear {
    // 지금 배의 기록 한 벌 — 화면 어디서나 서로를 찾는다 (Shell 이 채운다)
    data class Db(val maint: List<JsonObject> = emptyList(), val repair: List<JsonObject> = emptyList(),
                  val reviews: List<JsonObject> = emptyList(), val items: List<JsonObject> = emptyList(),
                  val lockers: List<JsonObject> = emptyList())
    val db = MutableStateFlow(Db())

    // 옛 앱 GEAR_SYS · GEAR_KINDS · GEAR_MAKERS · GRP_GEAR_SYS
    val SYS = listOf("선체·의장","추진","조타","연료","전기","항해장비","돛·삭구","갑판장비","계류·묘박","배관·위생","주거설비","안전장비")
    val KINDS = mapOf(
        "선체·의장" to listOf("방오도료","아연","젤코트","창·해치","선체 관통구","스루헐"),
        "추진" to listOf("엔진","변속기","프로펠러","추진축","스턴튜브 씰","해수펌프","임펠러","열교환기","알터네이터","스타터","엔진 마운트"),
        "조타" to listOf("타","타축","조타기","오토파일럿 구동부","비상 틸러"),
        "연료" to listOf("연료탱크","연료필터","리프트펌프","인젝터","연료호스"),
        "전기" to listOf("시동배터리","하우스배터리","충전기","인버터","태양광","풍력발전기","배터리 모니터","분전반","항해등"),
        "항해장비" to listOf("플로터","레이더","AIS","VHF","오토파일럿","풍향풍속계","측심기","속도계","나침의"),
        "돛·삭구" to listOf("메인세일","제노아","스핀네이커","퍼링","붐","붐뱅","스탠딩 리깅","러닝 리깅","마스트"),
        "갑판장비" to listOf("윈치","클러치","트래블러","블록","데크 하드웨어","비미니·닷지"),
        "계류·묘박" to listOf("앵커","앵커체인","윈들러스","계류줄","펜더","클리트"),
        "배관·위생" to listOf("빌지펌프","청수펌프","온수기","마린토일렛","홀딩탱크","씨콕","호스","청수탱크"),
        "주거설비" to listOf("냉장고","가스레인지","히터","에어컨","조명"),
        "안전장비" to listOf("라이프래프트","구명조끼","소화기","조명탄","EPIRB","자동팽창식 구명환","빌지 알람"))
    val MAKERS = listOf("Yanmar","Volvo Penta","Nanni","Beta Marine","Vetus","Quick",
        "Raymarine","Garmin","B&G","Simrad","Furuno","Lowrance","ICOM","Standard Horizon",
        "Lewmar","Harken","Andersen","Antal","Selden","Facnor","Profurl",
        "Jabsco","Johnson Pump","Rule","Whale","Racor","Separ","Mann+Hummel",
        "Victron","Mastervolt","Balmar","Sterling","Webasto","Eberspächer","Isotherm","Waeco",
        "Volvo","Bukh","Sole Diesel","Ultraflex","Vetus Maxwell","Muir","기타")
    private val GRP_GEAR_SYS = mapOf("엔진" to listOf("추진","연료"), "전기" to listOf("전기"), "선체·수중" to listOf("선체·의장","조타","배관·위생"),
        "리깅·세일" to listOf("돛·삭구","갑판장비"), "안전장비" to listOf("안전장비"))
    const val HOW_MAX = 25            // 민카라와 같은 25단계
    val TIE_LBL = mapOf("repair" to "수리", "maint" to "정기점검", "mlog" to "정비수첩", "review" to "리뷰", "part" to "부품")

    private fun str(o: JsonObject?, k: String) = o?.s(k) ?: ""
    private fun truthy(o: JsonObject?, k: String): Boolean = when (val v = o?.get(k)) {
        null, is JsonNull -> false
        is JsonPrimitive -> if (v.isString) v.content.isNotEmpty() else v.booleanOrNull ?: (v.doubleOrNull?.let { it != 0.0 } ?: true)
        else -> true
    }
    fun gid(x: JsonObject) = str(x, "gearId")

    fun isGear(x: JsonObject) = x.s("typ") == "gear"
    fun isMlog(x: JsonObject) = x.s("typ") == "log"
    fun isRetired(g: JsonObject?) = truthy(g, "retired")
    fun gearAll(d: Db) = d.maint.filter(::isGear)
    fun gearRows(d: Db) = gearAll(d).filterNot(::isRetired)          // 지금 달려 있는 것만
    fun maintRows(d: Db) = d.maint.filter { !isGear(it) && !isMlog(it) }
    fun mlogRows(d: Db) = d.maint.filter(::isMlog)
    fun gearOf(d: Db, id: String?) = if (id.isNullOrEmpty()) null else gearAll(d).firstOrNull { it.s("id") == id }
    fun maintOf(d: Db, id: String?) = if (id.isNullOrEmpty()) null else maintRows(d).firstOrNull { it.s("id") == id }
    fun repairOf(d: Db, id: String?) = if (id.isNullOrEmpty()) null else d.repair.firstOrNull { it.s("id") == id }
    fun gearMaint(d: Db, id: String) = maintRows(d).filter { gid(it) == id }
    fun gearRepair(d: Db, id: String) = d.repair.filter { gid(it) == id }
    fun gearParts(d: Db, id: String) = d.items.filter { gid(it) == id }
    fun mlogForGear(d: Db, id: String) = mlogRows(d).filter { gid(it) == id }
    fun mlogForItem(d: Db, id: String) = mlogRows(d).filter { str(it, "maintId") == id }
    fun mlogForRepair(d: Db, id: String) = mlogRows(d).filter { str(it, "repairId") == id }
    fun rvForGear(d: Db, id: String) = d.reviews.filter { gid(it) == id }

    // 옛 앱 gearName · gearLabel · gearSysOf · gearSub
    fun name(g: JsonObject?) = listOf("name", "kind", "model", "maker").firstNotNullOfOrNull { k -> g?.s(k)?.trim()?.ifEmpty { null } } ?: ""
    fun label(g: JsonObject?) = name(g).ifEmpty { t("(이름 없음)") }
    fun sysOf(g: JsonObject?) = g?.s("sys")?.takeIf { it in SYS } ?: "기타"
    fun sub(g: JsonObject): String = listOfNotNull(g.s("maker")?.ifEmpty { null }, g.s("model")?.ifEmpty { null },
        g.s("sn")?.ifEmpty { null }?.let { "S/N $it" }, g.s("since")?.ifEmpty { null }?.let { I18n.tsub("{d} 설치", mapOf("d" to it)) }).joinToString(" · ")
    fun sysFor(grp: String): List<String> = if (grp in SYS) listOf(grp) else GRP_GEAR_SYS[grp] ?: emptyList()

    data class St(val k: String, val label: String)
    // 옛 앱 gearState — 고장이 먼저, 그다음 기한 지남, 임박
    fun state(d: Db, id: String, vr: Logic.VR): St {
        var late = 0; var soon = 0
        gearMaint(d, id).forEach { m -> val x = Logic.mStatus(m, vr).days
            if (x != null && x < 0) late++ else if (x != null && x <= Logic.soonDays(m)) soon++ }
        val open = gearRepair(d, id).count { it.s("status") != "done" }
        return when {
            open > 0 -> St("late", I18n.tsub("고장 {n}", mapOf("n" to open)))
            late > 0 -> St("late", I18n.tsub("기한 지남 {n}", mapOf("n" to late)))
            soon > 0 -> St("soon", I18n.tsub("임박 {n}", mapOf("n" to soon)))
            else -> St("none", "")
        }
    }
    // 옛 앱 renderGear 의 둘째 줄 — 제조사 · 모델 … · 정기점검 {n} · 정비수첩 {n} · 수리 {n} · 부품 {n} · 핀 · 사진 {n}
    fun listSub(d: Db, g: JsonObject): String {
        val id = g.s("id") ?: ""
        val tags = listOfNotNull(
            gearMaint(d, id).size.takeIf { it > 0 }?.let { I18n.tsub("정기점검 {n}", mapOf("n" to it)) },
            mlogForGear(d, id).size.takeIf { it > 0 }?.let { I18n.tsub("정비수첩 {n}", mapOf("n" to it)) },
            gearRepair(d, id).size.takeIf { it > 0 }?.let { I18n.tsub("수리 {n}", mapOf("n" to it)) },
            gearParts(d, id).size.takeIf { it > 0 }?.let { I18n.tsub("부품 {n}", mapOf("n" to it)) },
            if (g["pin"] is JsonObject) t("핀") else null,
            g.arr("photos").size.takeIf { it > 0 }?.let { I18n.tsub("사진 {n}", mapOf("n" to it)) })
        val s = sub(g).ifEmpty { t("제조사·모델을 입력하세요") }
        // 옛 renderGear — 종류는 이름 옆 .chip 으로 (둘째 줄에는 안 넣는다)
        return s + if (tags.isNotEmpty()) " · " + tags.joinToString(" · ") else ""
    }

    // ── 교체 이력 (옛 앱 gearPast · gearSpan · gearHist)
    fun past(d: Db, g: JsonObject): List<JsonObject> {
        val out = mutableListOf<JsonObject>(); val seen = HashSet<String>()
        var cur: JsonObject? = g
        while (cur != null && str(cur, "oldId").isNotEmpty() && seen.add(str(cur, "oldId"))) {
            val prev = gearOf(d, str(cur, "oldId")) ?: break
            out.add(prev); cur = prev
            if (out.size > 30) break            // 자료가 꼬여도 영영 돌지 않는다
        }
        return out
    }
    fun span(d: Db, g: JsonObject): Pair<String, String> {
        val prev = gearOf(d, str(g, "oldId"))
        return (str(g, "since").ifEmpty { if (prev != null && isRetired(prev)) str(prev, "retired") else "" }) to (if (isRetired(g)) str(g, "retired") else "")
    }
    fun hist(d: Db, g: JsonObject, item: JsonObject): List<String> {
        val (a, b) = span(d, g)
        val all = mutableListOf<String>()
        str(item, "lastDate").takeIf { it.isNotEmpty() }?.let { all.add(it) }
        item.arr("history").forEach { h -> (h as? JsonObject)?.s("date")?.takeIf { it.isNotEmpty() }?.let { all.add(it) } }
        return all.filter { x -> (a.isEmpty() || x >= a) && (b.isEmpty() || x < b) }.sorted().reversed()
    }

    // ── 정비수첩 (옛 앱 howSteps · howHardText · mlogTitle · mlogNew)
    fun howSteps(x: JsonObject?): List<JsonObject> = x?.arr("how")?.filterIsInstance<JsonObject>() ?: emptyList()
    fun hardText(n: Int): String { val v = n.coerceIn(0, 5); return if (v == 0) "" else "★★★★★".take(v) + "☆☆☆☆☆".take(5 - v) }
    fun mlogTitle(d: Db, x: JsonObject): String {
        str(x, "title").trim().takeIf { it.isNotEmpty() }?.let { return it }
        maintOf(d, str(x, "maintId"))?.s("name")?.ifEmpty { null }?.let { return it }
        repairOf(d, str(x, "repairId"))?.s("title")?.ifEmpty { null }?.let { return it }
        gearOf(d, str(x, "gearId"))?.let { return label(it) }
        return t("(제목 없음)")
    }
    fun mlogNew(seed: Map<String, String>): JsonObject = buildJsonObject {
        put("id", Store.newId()); put("typ", "log"); put("date", today()); put("title", ""); put("gearId", ""); put("maintId", ""); put("repairId", "")
        put("how", JsonArray(emptyList())); put("hard", 0); put("work", ""); put("cost", ""); put("used", ""); put("note", "")
        put("photos", JsonArray(emptyList())); put("pub", false)
    }.let { o -> JsonObject(o + seed.mapValues { JsonPrimitive(it.value) }) }
    // 옛 앱 renderMLog 의 둘째 줄 — 날짜 · {n}단계 · 걸린 시간 · 비용 · 사진 {n} (장비 · 공개 딱지는 앞에)
    fun mlogSub(d: Db, x: JsonObject): String {
        val n = howSteps(x).size
        val cost = str(x, "cost")
        val tags = listOfNotNull(n.takeIf { it > 0 }?.let { I18n.tsub("{n}단계", mapOf("n" to it)) },
            Logic.pf(x, "work")?.takeIf { it > 0 }?.let { Logic.durText(it) },
            cost.takeIf { it.isNotEmpty() }?.let { c -> (c.replace(Regex("[^0-9.]"), "").toDoubleOrNull() ?: 0.0).let { v ->
                java.text.NumberFormat.getInstance(java.util.Locale.getDefault()).format(v) } + curOf(x) },
            x.arr("photos").size.takeIf { it > 0 }?.let { I18n.tsub("사진 {n}", mapOf("n" to it)) })
        // 옛 renderMLog — 장비 · 공개는 이름 옆 .chip (둘째 줄은 날짜 · 단계 · 시간 · 비용 · 사진)
        return str(x, "date") + if (tags.isNotEmpty()) " · " + tags.joinToString(" · ") else ""
    }
    fun mlogChips(d: Db, x: JsonObject): List<Pair<String, String>> =
        listOfNotNull(gearOf(d, str(x, "gearId"))?.let { label(it) to "" }, if ((x["pub"] as? JsonPrimitive)?.booleanOrNull == true) t("공개") to "" else null)

    // ── 화폐 단위 (옛 앱 CUR_BY_CC · curNow · curOf)
    private val CUR_BY_CC = mapOf("kr" to "원", "jp" to "円", "ru" to "₽")
    // ★ 옛 5.69 — 한국·일본·러시아 밖의 나라도 그 나라 돈 단위를 쓴다 (CLDR currencyData → 기호, cc.json 의 cur)
    private val CC_CUR: Map<String, String> by lazy {
        runCatching {
            val o = Json.parse(I18n.app().assets.open("i18n/cc.json").bufferedReader().use { it.readText() }).jsonObject
            (o["cur"] as JsonObject).mapValues { (it.value as JsonPrimitive).content }
        }.getOrDefault(emptyMap())
    }
    fun curForCc(cc: String?): String {
        val k = (cc ?: "").lowercase()
        CUR_BY_CC[k]?.let { return it }
        val code = CC_CUR[k] ?: return ""
        // 옛 Intl.NumberFormat('en', { currencyDisplay:'narrowSymbol' }) — 좁은 기호($ · € …)
        return runCatching {
            if (android.os.Build.VERSION.SDK_INT >= 28)
                android.icu.util.Currency.getInstance(code).getName(android.icu.util.ULocale.ENGLISH, android.icu.util.Currency.NARROW_SYMBOL_NAME, null)
            else java.util.Currency.getInstance(code).getSymbol(java.util.Locale.ENGLISH)
        }.getOrDefault(code)
    }
    fun curNow(): String = curForCc(Store.cc())
    fun curOf(x: JsonObject): String {
        val c = x["cur"]
        if (c is JsonPrimitive && c.isString) return if (c.content.isNotEmpty()) t(c.content) else ""
        return t("원")      // 옛 기록 (cur 칸이 아예 없다 — 여태 다 한국 기록이었다)
    }

    // ── 장비와 관련된 기록 찾기 (옛 앱 gearNorm · gearWords · gearTieTitle · gearTieSub · gearGuess · gearFindRows)
    data class Tie(val kind: String, val id: String, val why: String, val word: String, val title: String, val side: String) {
        val key get() = "$kind:$id"
    }
    private val NORM = Regex("[\\s()\\[\\]{}·・,./\\-_]")
    fun norm(s: String?) = (s ?: "").lowercase().replace(NORM, "")
    private fun words(g: JsonObject): List<String> = listOf("name", "kind", "model").map { norm(g.s(it)) }.filter { it.length >= 2 }.distinct()
    fun lockerName(d: Db, x: JsonObject): String = str(x, "locker").ifEmpty { d.lockers.firstOrNull { it.s("id") == str(x, "lockerId") }?.s("name") ?: "" }
    fun tieTitle(d: Db, kind: String, x: JsonObject): String = when (kind) {
        "repair" -> str(x, "title"); "maint" -> str(x, "name"); "mlog" -> mlogTitle(d, x)
        "review" -> rvTitle(x); "part" -> str(x, "name"); else -> ""
    }
    fun tieSub(d: Db, kind: String, x: JsonObject): String = when (kind) {
        "repair" -> str(x, "created"); "maint" -> str(x, "lastDate"); "mlog" -> str(x, "date"); "review" -> str(x, "date")
        "part" -> str(x, "qty") + str(x, "unit") + lockerName(d, x).let { if (it.isNotEmpty()) " · $it" else "" }
        else -> ""
    }
    // 옛 앱 rvTitle (배 리뷰가 아닌 것) — 제조사 모델, 없으면 종류
    fun rvTitle(r: JsonObject): String = listOfNotNull(r.s("maker")?.trim()?.ifEmpty { null }, r.s("model")?.trim()?.ifEmpty { null }).joinToString(" ")
        .ifEmpty { r.s("kind")?.ifEmpty { null }?.let { t(it) } ?: t("(제품 없음)") }
    fun rvStarText(n: Double?): String { val v = Math.round(n ?: 0.0).toInt().coerceIn(0, 5); return "★".repeat(v) + "☆".repeat(5 - v) }
    private fun tieSets(d: Db) = listOf("repair" to d.repair, "maint" to maintRows(d), "mlog" to mlogRows(d), "review" to d.reviews, "part" to d.items)
    fun guess(d: Db, g: JsonObject): List<Tie> {
        if (isRetired(g)) return emptyList()
        val w = words(g); val id = str(g, "id")
        val out = mutableListOf<Tie>(); val seen = HashSet<String>()
        fun take(kind: String, x: JsonObject, why: String, word: String) {
            if (seen.add(kind + ":" + str(x, "id"))) out.add(Tie(kind, str(x, "id"), why, word, tieTitle(d, kind, x), tieSub(d, kind, x)))
        }
        // ① 이름이 겹치는 것 (이미 어딘가 매달린 것은 안 건드린다)
        tieSets(d).forEach { (kind, arr) -> arr.forEach { x ->
            if (gid(x).isNotEmpty() || w.isEmpty()) return@forEach
            val s = norm(tieTitle(d, kind, x)); if (s.isEmpty()) return@forEach
            w.firstOrNull { s.contains(it) }?.let { take(kind, x, "name", it) }
        } }
        // ② 이미 이어진 이웃을 따라 딸려 오는 것 — 수리·정기점검에 매달린 정비수첩
        val rp = HashSet<String>(); val mt = HashSet<String>()
        out.forEach { if (it.kind == "repair") rp.add(it.id); if (it.kind == "maint") mt.add(it.id) }
        gearRepair(d, id).forEach { rp.add(str(it, "id")) }
        gearMaint(d, id).forEach { mt.add(str(it, "id")) }
        mlogRows(d).forEach { x ->
            if (gid(x).isNotEmpty()) return@forEach
            val r = str(x, "repairId"); val m = str(x, "maintId")
            if ((r.isNotEmpty() && r in rp) || (m.isNotEmpty() && m in mt)) take("mlog", x, "near", "")
        }
        // 차례 — 딱 맞는 이름 → 이름 겹침 → 딸림. 같으면 새것부터
        fun rank(c: Tie) = if (c.why == "name" && norm(c.title) == c.word) 0 else if (c.why == "name") 1 else 2
        return out.sortedWith(Comparator { a, b ->
            (rank(a) - rank(b)).takeIf { it != 0 } ?: b.side.compareTo(a.side).takeIf { it != 0 }
                ?: java.text.Collator.getInstance(java.util.Locale.KOREAN).compare(a.title, b.title)
        })
    }
    fun findRows(d: Db, skip: Set<String>): List<Tie> = tieSets(d).flatMap { (kind, arr) ->
        arr.filter { gid(it).isEmpty() && (kind + ":" + str(it, "id")) !in skip }
            .map { x -> Tie(kind, str(x, "id"), "", "", tieTitle(d, kind, x), tieSub(d, kind, x)) }
    }
    fun collOf(kind: String) = when (kind) { "repair" -> "repair"; "review" -> "reviews"; "part" -> "items"; else -> "maint" }
    fun recOf(d: Db, kind: String, id: String): JsonObject? = when (kind) {
        "repair" -> d.repair; "part" -> d.items; "review" -> d.reviews; "mlog" -> mlogRows(d); "maint" -> maintRows(d); else -> emptyList()
    }.firstOrNull { it.s("id") == id }

    // ── 새 장비 (옛 앱 gearNew)
    fun gearNew(): JsonObject = buildJsonObject {
        put("id", Store.newId()); put("typ", "gear"); put("name", ""); put("sys", ""); put("kind", ""); put("maker", ""); put("model", "")
        put("sn", ""); put("since", ""); put("note", ""); put("photos", JsonArray(emptyList())); put("pin", JsonNull); put("manual", "")
    }
    // 옛 앱 gearMakeFor — 지금 보고 있는 기록에 새 장비를 만들어 매단다. 이름은 그 기록의 제목에서 (「빌지펌프 작동 점검」 이면 「빌지펌프」)
    private val TAIL = Regex("\\s*(점검|교체|교환|수리|고장|확인|청소|정비)\\s*$")
    fun makeFor(rec: JsonObject): Pair<JsonObject, JsonObject> {
        val title = (rec.s("name")?.ifEmpty { null } ?: rec.s("title") ?: "").trim()
        val typed = str(rec, "gearName").trim()
        val nm = typed.ifEmpty { title.replace(TAIL, "").trim().ifEmpty { title } }
        val grp = str(rec, "grp")
        var g = JsonObject(gearNew() + ("name" to JsonPrimitive(nm)))
        if (grp.isNotEmpty()) g = JsonObject(g + ("sys" to JsonPrimitive(sysFor(grp).firstOrNull() ?: "")))
        return g to JsonObject(rec + mapOf("gearName" to JsonPrimitive(""), "gearId" to JsonPrimitive(str(g, "id"))))
    }
    // 옛 앱 gearSetSys — 계통을 바꾸면 우리 목록에 있던 종류 가운데 안 맞는 것만 비운다 (직접 쓴 것은 그대로)
    fun setSys(o: JsonObject, v: String): JsonObject {
        val kind = str(o, "kind")
        val keep = kind.isNotEmpty() && (KINDS[v] ?: emptyList()).contains(kind)
        var x = JsonObject(o + ("sys" to JsonPrimitive(v)))
        if (!keep && kind.isNotEmpty() && v in SYS && KINDS.values.any { it.contains(kind) }) x = JsonObject(x + ("kind" to JsonPrimitive("")))
        return x
    }
}
