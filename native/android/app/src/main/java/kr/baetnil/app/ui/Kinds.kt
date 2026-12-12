package kr.baetnil.app.ui

import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.t

// ★ 기록 갈래마다의 칸 — 옛 앱 기록 창(openMR · mlogBody · gearBody …)의 칸 이름·차례·고를 것·빈 화면 글을 그대로 옮겼다.
//   새 기록의 처음 모양도 옛 앱 mlogNew · gearNew · rvNew · mrAdd · addFuel · addRun · addVoyage · addContact · addVdoc · addSched 그대로.
object Kinds {
    private fun obj(vararg p: Pair<String, Any?>) = buildJsonObject {
        p.forEach { (k, v) -> when (v) {
            null -> put(k, JsonNull); is String -> put(k, v); is Number -> put(k, v); is Boolean -> put(k, v)
            is JsonElement -> put(k, v); else -> put(k, v.toString())
        } }
    }
    private val empty = JsonArray(emptyList())

    // 옛 앱 계통 (gear·review·repair 의 sys)
    val SYS = listOf("" to "선택 안 함") + listOf("선체·의장","추진","조타","연료","전기","항해장비","돛·삭구","갑판장비","계류·묘박","배관·위생","주거설비","안전장비").map { it to it }
    // 옛 앱 PUB_LEVELS
    val PUB = listOf("com" to "공개", "boat" to "일부 공개", "none" to "비공개")
    private val pubSet: (JsonObject, String, JsonElement) -> JsonObject = { o, k, v ->
        // 옛 앱 pubLvSet — pubLv 를 바꾸면 pub 도 같이 (none 이 아니면 공개)
        if (k == "pubLv") JsonObject(o + mapOf("pubLv" to v, "pub" to JsonPrimitive((v as JsonPrimitive).content != "none")))
        else JsonObject(o + (k to v))
    }

    val mlog = Kind("mlog", "maint", "정비수첩", match = { it.s("typ") == "log" },
        name = { it.s("title") ?: "" }, sub = { it.s("date") ?: "" },
        fields = listOf(
            F("date", "날짜", FT.Date),
            F("title", "정비 내용", ph = "해수펌프 임펠러 교체"),
            F("hard", "난이도", FT.Select, listOf("0" to "선택 안 함", "1" to "★☆☆☆☆", "2" to "★★☆☆☆", "3" to "★★★☆☆", "4" to "★★★★☆", "5" to "★★★★★"), int = true),
            F("work", "소요 시간", FT.Dur),
            F("cost", "비용"),
            F("used", "부품·공구", ph = "임펠러 A-3 · 육각렌치 6mm"),
            F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "typ" to "log", "date" to today(), "title" to "", "gearId" to "", "maintId" to "", "repairId" to "",
            "how" to empty, "hard" to 0, "work" to "", "cost" to "", "used" to "", "note" to "", "photos" to empty, "pub" to false) },
        order = { l -> l.sortedByDescending { it.s("date") ?: "" } },
        emptyTitle = "정비수첩", emptyLines = listOf("작업 한 번에 한 건입니다. 오늘 무엇을 어떻게 했는지 사진과 함께 기록합니다.",
            "다음에 같은 일을 할 때 그대로 보고 따라 하면 됩니다.", "정기점검·수리 화면의 「+ 정비수첩」을 누르면 그 항목과 연결된 채로 시작합니다."),
        addLabel = "+ 정비수첩")

    private val STATUS = listOf("open" to "고장", "progress" to "진행중", "done" to "완료")
    val repair = Kind("repair", "repair", "수리목록",
        name = { it.s("title") ?: "" },
        sub = { o -> t(STATUS.firstOrNull { it.first == o.s("status") }?.second ?: "고장") + (o.s("created")?.let { " · $it" } ?: "") },
        fields = listOf(
            F("title", "내용", ph = "고장·수리 내용"),
            F("status", "상태", FT.Select, STATUS),
            F("created", "발견", FT.Date),
            F("doneDate", "완료", FT.Date),
            F("grp", "계통"),
            F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "grp" to "", "title" to "", "status" to "open", "note" to "", "photos" to empty, "pin" to null, "created" to today(), "doneDate" to "") },
        order = { l -> l.sortedWith(compareBy<JsonObject> { if (it.s("status") == "done") 1 else 0 }.thenByDescending { it.s("created") ?: "" }) },
        emptyTitle = "수리목록", emptyLines = listOf("고장 → 진행 중 → 완료", "사진과 도면 위치를 함께 남겨 두면 나중에 같은 문제가 생겼을 때 참고가 됩니다."),
        addLabel = "+ 고장",
        // 옛 앱 mrStatus — 완료로 바꾸면 완료일을 오늘로, 아니면 비운다
        onSet = { o, k, v -> if (k == "status") JsonObject(o + mapOf("status" to v, "doneDate" to JsonPrimitive(if ((v as JsonPrimitive).content == "done") today() else ""))) else JsonObject(o + (k to v)) })

    val fuel = Kind("fuel", "fuel", "연료 기록",
        name = { o -> if (o.s("kind") == "level") t("{d} 잔량 확인").replace("{d}", o.s("date") ?: "") else t("{d} 주유").replace("{d}", o.s("date") ?: "") },
        sub = { o -> listOfNotNull(o.s("time"), o.s("liters")?.takeIf { it.isNotBlank() }?.let { "$it L" }, o.s("cost")?.takeIf { it.isNotBlank() }, if (o.b("full")) t("만탱크") else null).joinToString(" · ") },
        fields = listOf(
            F("date", "날짜", FT.Date),
            F("time", "시각", FT.Time, hint = "주유한 시각입니다. 다르면 수정해 주세요"),
            F("liters", "주유량", FT.Num, unit = "L"),
            F("full", "만탱크", FT.Check),
            F("cost", "금액", FT.Num),
            F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "date" to today(), "time" to nowHM(), "liters" to "", "cost" to "", "full" to false, "note" to "") },
        order = { l -> l.sortedByDescending { (it.s("date") ?: "") + (it.s("time") ?: "") } },
        emptyLines = listOf("기록이 없습니다. 주유와 엔진 가동을 기록하면 소비량과 잔량이 계산됩니다."),
        addLabel = "+ 주유")

    // 옛 앱 runStop — 끈 시각을 찍고 가동 시간을 셈해 넣는다
    private fun runHours(o: JsonObject): JsonObject {
        val d0 = o.s("date") ?: return o; val t0 = o.s("time") ?: return o
        val d1 = o.s("endDate")?.ifBlank { null } ?: d0; val t1 = o.s("endTime")?.ifBlank { null } ?: return o
        return runCatching {
            val a = java.time.LocalDateTime.parse("${d0}T$t0"); val b = java.time.LocalDateTime.parse("${d1}T$t1")
            val h = java.time.Duration.between(a, b).toMinutes() / 60.0
            if (h < 0) o else JsonObject(o + mapOf("hours" to JsonPrimitive(Math.round(h * 100) / 100.0), "on" to JsonPrimitive(false)))
        }.getOrDefault(o)
    }
    val run = Kind("run", "runs", "엔진 가동",
        name = { o -> t("{d} 엔진가동").replace("{d}", o.s("date") ?: "") },
        sub = { o -> listOfNotNull("${o.s("time") ?: ""}–${o.s("endTime") ?: ""}", o.s("hours")?.takeIf { it.isNotBlank() }?.let { "${it}h" }, o.s("purpose")?.let { t(it) }).joinToString(" · ") },
        fields = listOf(
            F("date", "날짜", FT.Date),
            F("time", "시동 시각", FT.Time),
            F("endTime", "정지 시각", FT.Time, hint = "입력하면 가동 시간이 자동으로 계산됩니다"),
            F("purpose", "목적", FT.Select, listOf("항해","충전","시운전","배 이동","기타").map { it to it }),
            F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "date" to today(), "time" to nowHM(), "endDate" to "", "endTime" to "", "on" to true, "hours" to "", "purpose" to "충전", "note" to "") },
        order = { l -> l.sortedByDescending { (it.s("date") ?: "") + (it.s("time") ?: "") } },
        addLabel = "+ 엔진 가동",
        onSet = { o, k, v -> runHours(JsonObject(o + (k to v))) },
        acts = { o -> if (o.b("on")) listOf("지금 꺼습니다" to { x -> runHours(JsonObject(x + mapOf("endDate" to JsonPrimitive(today()), "endTime" to JsonPrimitive(nowHM()))) ) }) else emptyList() })

    // 옛 앱 gearName — 이름이 비면 종류 → 모델 → 제조사
    fun gearName(o: JsonObject) = listOf("name", "kind", "model", "maker").firstNotNullOfOrNull { k -> o.s(k)?.trim()?.ifBlank { null } } ?: ""
    val gear = Kind("gear", "maint", "장비", match = { it.s("typ") == "gear" },
        name = ::gearName, sub = { o -> listOfNotNull(o.s("sys")?.ifBlank { null }?.let { t(it) }, listOfNotNull(o.s("maker"), o.s("model")).joinToString(" ").ifBlank { null }).joinToString(" · ") },
        fields = listOf(
            F("name", "이름", ph = "입력하지 않으면 종류나 모델명이 대신 표시됩니다"),
            F("sys", "계통", FT.Select, SYS),
            F("kind", "종류", ph = "계통을 먼저 선택하면 목록이 표시됩니다"),
            F("maker", "제조사", ph = "선택하거나 직접 입력하세요"),
            F("model", "모델", ph = "4JH4E, ST60, 40ST …"),
            F("sn", "일련번호", ph = "부품 주문 시 필요합니다"),
            F("since", "설치일", FT.Date),
            F("manual", "설명서", ph = "설명서 PDF 링크 (있으면)"),
            F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "typ" to "gear", "name" to "", "sys" to "", "kind" to "", "maker" to "", "model" to "",
            "sn" to "", "since" to "", "note" to "", "photos" to empty, "pin" to null, "manual" to "") },
        order = { l -> l.sortedBy { gearName(it) } },
        emptyTitle = "장비", emptyLines = listOf("배에 설치된 장비(엔진, 윈치, 플로터, 빌지펌프 등)를 기록하는 곳입니다.",
            "제조사와 모델, 일련번호를 한 번 입력해 두면 부품을 살 때나 수리를 맡길 때 다시 찾지 않아도 됩니다.",
            "장비마다 정비·수리 기록이 연결되고, 도면에 위치를 표시할 수 있습니다."),
        addLabel = "+ 장비")

    private val UNIT = mapOf("d" to "일", "w" to "주", "m" to "개월")
    val maint = Kind("maint", "maint", "정기점검", match = { it.s("typ").isNullOrEmpty() },
        name = { it.s("name") ?: "" },
        sub = { o -> listOfNotNull(o.s("grp")?.let { t(it) },
            t("주기") + " " + (o.s("months") ?: "") + t(UNIT[o.s("unit") ?: "m"] ?: "개월") + (o.s("hrs")?.takeIf { it.isNotBlank() }?.let { " / ${it}h" } ?: ""),
            t("마지막") + " " + (o.s("lastDate")?.ifBlank { null } ?: "—")).joinToString(" · ") },
        fields = listOf(
            F("name", "이름", ph = "점검 항목 이름"),
            F("grp", "계통"),
            F("months", "주기", FT.Num, int = true),
            F("unit", "단위", FT.Select, listOf("d" to "일", "w" to "주", "m" to "개월")),
            F("hrs", "엔진", FT.Num, unit = "시간", hint = "엔진 시간 기준으로 하는 작업이면 「엔진」 칸에 시간을 입력하세요. 비워 두면 달력으로만 계산합니다."),
            F("lastDate", "마지막", FT.Date),
            F("soonDays", "임박", FT.Num, unit = "일 전부터", int = true),
            F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "grp" to "기타", "name" to "", "months" to 12, "unit" to "m", "lastDate" to "",
            "note" to "", "photos" to empty, "pin" to null, "history" to empty, "seed" to false) },
        order = { l -> l.sortedWith(compareBy<JsonObject> { it.s("grp") ?: "" }.thenBy { it.s("name") ?: "" }) },
        addLabel = "+ 정기점검",
        // 옛 앱 mrComplete — 지난 날짜를 이력에 남기고 오늘로
        acts = { listOf("완료 처리" to { o ->
            val hist = buildList { o.s("lastDate")?.ifBlank { null }?.let { add(buildJsonObject { put("date", it); o.n("lastH")?.let { h -> put("h", h) } }) }; addAll(o.arr("history")) }.take(20)
            JsonObject(o + mapOf("history" to JsonArray(hist), "lastDate" to JsonPrimitive(today()), "seed" to JsonPrimitive(false), "lastAt" to JsonPrimitive(System.currentTimeMillis())))
        }) })

    val review = Kind("review", "reviews", "제품 리뷰",
        name = { o -> listOfNotNull(o.s("maker"), o.s("model")).joinToString(" ").ifBlank { o.s("kind")?.let { t(it) } ?: t("(제품 없음)") } },
        sub = { o -> "★".repeat(o.n("stars")?.toInt() ?: 0) + (o.s("date")?.let { "  $it" } ?: "") },
        fields = listOf(
            F("pubLv", "공개", FT.Select, PUB),
            F("sys", "계통", FT.Select, SYS),
            F("kind", "종류", ph = "계통을 먼저 선택하면 목록이 표시됩니다"),
            F("maker", "제조사"),
            F("model", "모델", ph = "Jabsco 22405, Racor 500FG …", hint = "모델은 입력하지 않아도 됩니다. 종류와 계통으로 검색할 수 있습니다."),
            F("stars", "별점", FT.Stars),
            F("again", "재구매 의사", FT.YesNo, listOf("true" to "재구매 의사 있음", "false" to "재구매 의사 없음")),
            F("used", "사용 기간", FT.Select, listOf("" to "선택 안 함", "new" to "설치한 지 얼마 안 됨", "y1" to "1년 미만", "y3" to "1~3년", "y3up" to "3년 이상")),
            F("text", "사용 후기", FT.Multi, ph = "설치는 쉬웠는지, 소리는 어떤지, 얼마나 가는지"),
            F("bad", "아쉬운 점", FT.Multi, ph = "여기가 비어 있으면 광고 글처럼 보입니다"),
            F("price", "구입 가격", FT.Num),
            F("cur", "단위", FT.Select, listOf("원","엔","₽","달러","유로").map { it to it }),
            F("pubPrice", "가격 공개", FT.Check),
            F("bought", "구입일", FT.Date),
            F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "typ" to "", "sys" to "", "kind" to "", "maker" to "", "model" to "", "stars" to 0, "again" to null,
            "used" to "", "price" to "", "cur" to "원", "bought" to "", "text" to "", "bad" to "", "note" to "", "photos" to empty,
            "gearId" to "", "itemId" to "", "pubPrice" to false, "date" to today()) },
        order = { l -> l.sortedByDescending { it.s("date") ?: "" } },
        emptyTitle = "리뷰", emptyLines = listOf("사용해 본 제품", "장비를 열고 「+ 제품 리뷰」를 누르면 제조사·모델이 자동으로 입력됩니다."),
        addLabel = "+ 제품 리뷰", onSet = pubSet)

    // 옛 앱 voyName — 제목이 없으면 「출발 → 도착」
    fun voyName(o: JsonObject) = o.s("title")?.ifBlank { null } ?: listOfNotNull(o.s("from")?.ifBlank { null }, o.s("to")?.ifBlank { null }).joinToString(" → ")
    val voyage = Kind("voyage", "voyage", "항해일지",
        name = ::voyName,
        sub = { o -> listOfNotNull(o.s("date"), o.s("nm")?.ifBlank { null }?.let { "$it NM" }, o.s("hours")?.ifBlank { null }?.let { "${it}h" }).joinToString(" · ") },
        fields = listOf(
            F("title", "제목", ph = "입력하지 않으면 「출발 → 도착」이 대신 들어갑니다"),
            F("pubLv", "공개", FT.Select, PUB),
            F("date", "날짜", FT.Date),
            F("kind", "종류", ph = "선택하거나 직접 입력하세요"),
            F("posLv", "위치 공개", FT.Select, listOf("exact" to "정확한 위치", "area" to "해역만", "none" to "위치 비공개")),
            F("crew", "동승자"),
            F("from", "출발", ph = "지명"),
            F("timeOut", "출발", FT.Time),
            F("to", "도착", ph = "지명"),
            F("timeIn", "도착", FT.Time),
            F("nm", "거리", FT.Num, unit = "NM"),
            F("hours", "항해 시간", FT.Dur),
            F("engineH", "엔진 시간", FT.Dur),
            F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "date" to today(), "title" to "", "pub" to true, "from" to "", "to" to "", "nm" to "", "hours" to "",
            "engineH" to "", "crew" to "", "timeOut" to nowHM(), "timeIn" to "", "logs" to empty, "weather" to "", "note" to "", "photos" to empty,
            "wxOut" to null, "wxIn" to null, "posOut" to null, "posIn" to null) },
        order = { l -> l.sortedByDescending { (it.s("date") ?: "") + (it.s("timeOut") ?: "") } },
        emptyLines = listOf("기록된 항해가 없습니다. 오른쪽 아래 [+]를 눌러 시작해 보세요."),
        addLabel = "+", onSet = pubSet)

    val contact = Kind("contact", "contacts", "연락처",
        name = { it.s("name") ?: "" }, sub = { o -> listOfNotNull(o.s("phone")?.ifBlank { null }, o.s("email")?.ifBlank { null }).joinToString(" · ") },
        fields = listOf(F("name", "이름"), F("phone", "전화"), F("email", "메일"), F("site", "사이트"), F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "name" to "", "phone" to "", "email" to "", "site" to "", "note" to "") },
        addLabel = "+ 연락처")

    val vdoc = Kind("vdoc", "vdocs", "문서",
        name = { it.s("title") ?: "" },
        sub = { o -> listOfNotNull(o.s("dkind")?.ifBlank { null }?.let { t(it) }, o.s("expiry")?.ifBlank { null }?.let { t("만료일") + " " + it }).joinToString(" · ") },
        fields = listOf(F("title", "제목"),
            F("dkind", "종류", FT.Select, listOf("" to "선택 안 함") + listOf("선박검사증서","보험증권","조종면허","무선국 허가증","등록필증","안전장비 유효기간","기타").map { it to it }),
            F("expiry", "만료일", FT.Date), F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "title" to "", "note" to "", "photos" to empty) },
        emptyLines = listOf("보험증서 · 선박검사증 · 면허 사진을 보관할 수 있습니다. 인터넷이 없어도 볼 수 있습니다."),
        addLabel = "+ 문서")

    val sched = Kind("sched", "scheds", "일정",
        name = { it.s("title") ?: "" }, sub = { o -> listOfNotNull(o.s("date"), o.s("time")?.ifBlank { null }).joinToString(" ") },
        fields = listOf(F("title", "제목"), F("date", "날짜", FT.Date), F("time", "시각", FT.Time),
            F("rep", "반복", FT.Select, listOf("" to "반복 안 함", "d" to "매일", "w" to "매주", "m" to "매월", "y" to "매년")),
            F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "title" to "", "date" to today(), "time" to "", "rep" to "", "note" to "") },
        order = { l -> l.sortedBy { (it.s("date") ?: "") + (it.s("time") ?: "") } },
        addLabel = "+ 일정")
}
