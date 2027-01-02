package kr.baetnil.app.ui

import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.background
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.I18n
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
        // 옛 앱 renderMLog — 제목이 없으면 정기점검 · 수리 · 장비 이름 · 둘째 줄은 날짜 · {n}단계 · 걸린 시간 · 비용 · 사진
        name = { Gear.mlogTitle(Gear.db.value, it) }, sub = { Gear.mlogSub(Gear.db.value, it) },
        badge = { o -> Gear.hardText(o.n("hard")?.toInt() ?: 0).ifEmpty { null }?.let { it to "none" } },
        chip = { o, _ -> Gear.mlogChips(Gear.db.value, o) },   // 옛 renderMLog — .rvst 난이도 뒤 .chip 장비 · .chip 공개
        fields = listOf(
            F("date", "날짜", FT.Date),
            F("title", "정비 내용", ph = "해수펌프 임펠러 교체"),
            F("hard", "난이도", FT.Select, listOf("0" to "선택 안 함", "1" to "★☆☆☆☆", "2" to "★★☆☆☆", "3" to "★★★☆☆", "4" to "★★★★☆", "5" to "★★★★★"), int = true),
            F("work", "소요 시간", FT.Dur),
            F("cost", "비용"),
            F("used", "부품·공구", ph = "임펠러 A-3 · 육각렌치 6mm"),
            F("note", "메모", FT.Multi)),
        // ★ 옛 앱 howBlock — 비용 옆에 그 사람 나라의 화폐 단위 (적은 기록은 적을 때의 단위)
        fieldsOf = { o -> listOf(
            F("date", "날짜", FT.Date),
            F("title", "정비 내용", ph = "해수펌프 임펠러 교체"),
            F("hard", "난이도", FT.Select, listOf("0" to "선택 안 함") + (1..5).map { it.toString() to Gear.hardText(it) }, int = true),
            F("work", "소요 시간", FT.Dur),
            F("cost", "비용", unit = if (o["cur"] is JsonPrimitive && (o["cur"] as JsonPrimitive).isString) Gear.curOf(o) else Gear.curNow()),
            F("used", "부품·공구", ph = "임펠러 A-3 · 육각렌치 6mm"),
            F("note", "메모", FT.Multi)) },
        // 옛 앱 mlogBody — 정비 내용 밑에 정기점검 · 수리 · 장비 줄과 「정비 절차」 머리, 부품·공구 밑에 단계들
        // ★ 옛 앱 howPubRow — 정비 내용 바로 밑, 단계를 적었을 때만 공개 줄
        after = { f, o, edit, set -> when (f.key) { "title" -> { HowPubRow(o, edit, set); MlogLinks(o, edit, set) }; "used" -> HowBlock(o, edit, set) } },
        // 옛 앱 mrField — 돈을 처음 적을 때 그 사람 나라의 화폐 단위를 함께 담는다
        onSet = { o, k, v -> if (k == "cost" && o["cur"].let { it !is JsonPrimitive || !it.isString } && (v as? JsonPrimitive)?.content?.isNotBlank() == true)
            JsonObject(o + mapOf(k to v, "cur" to JsonPrimitive(Gear.curNow()))) else JsonObject(o + (k to v)) },
        fresh = { obj("id" to Store.newId(), "typ" to "log", "date" to today(), "title" to "", "gearId" to "", "maintId" to "", "repairId" to "",
            "how" to empty, "hard" to 0, "work" to "", "cost" to "", "used" to "", "note" to "", "photos" to empty, "pub" to false) },
        order = { l -> l.sortedByDescending { it.s("date") ?: "" } },
        emptyTitle = "정비수첩", emptyLines = listOf("<b>작업 한 번에 한 건</b>입니다. 오늘 무엇을 어떻게 했는지 사진과 함께 기록합니다.",
            "다음에 같은 일을 할 때 그대로 보고 따라 하면 됩니다.", "정기점검·수리 화면의 「+ 정비수첩」을 누르면 그 항목과 연결된 채로 시작합니다."),
        addLabel = "+ 정비수첩")

    private val STATUS = listOf("open" to "고장", "progress" to "진행중", "done" to "완료")
    val repair = Kind("repair", "repair", "수리목록",
        // 옛 renderRepairList 한 줄 — 제목(없으면 「(제목 없음)」) · 계통 칩 · 오른쪽 상태(고장 빨강 · 진행중 노랑 · 완료 초록)
        //   둘째 줄 — 발견 {date} · 완료 {date} · 핀 · 사진 n · 메모 앞 30자
        name = { it.s("title")?.ifEmpty { null } ?: t("(제목 없음)") },
        sub = { o -> listOfNotNull(kr.baetnil.app.I18n.tsub("발견 {date}", mapOf("date" to (o.s("created")?.ifEmpty { null } ?: "—"))),
            o.s("doneDate")?.ifEmpty { null }?.let { kr.baetnil.app.I18n.tsub("완료 {date}", mapOf("date" to it)) },
            if (o["pin"] is JsonObject) t("핀") else null,
            o.arr("photos").size.takeIf { it > 0 }?.let { kr.baetnil.app.I18n.tsub("사진 {n}", mapOf("n" to it)) },
            o.s("note")?.ifEmpty { null }?.take(30)).joinToString(" · ") },
        badge = { o -> when (o.s("status")) { "progress" -> t("진행중") to "soon"; "done" -> t("완료") to "ok"; else -> t("고장") to "late" } },
        chip = { o, _ -> listOfNotNull(o.s("grp")?.ifEmpty { null }?.let { t(it) to "nchip" }) },
        fields = listOf(
            F("title", "내용", ph = "고장·수리 내용"),
            F("status", "상태", FT.Select, STATUS, help = "status"),
            F("created", "발견", FT.Date),
            F("doneDate", "완료", FT.Date),
            F("grp", "계통", FT.Grp, listOf("" to "선택 안 함")),
            F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "grp" to "", "title" to "", "status" to "open", "note" to "", "photos" to empty, "pin" to null, "created" to today(), "doneDate" to "") },
        order = { l -> l.sortedWith(compareBy<JsonObject> { if (it.s("status") == "done") 1 else 0 }.thenByDescending { it.s("created") ?: "" }) },
        // 옛 renderRepairList 빈 화면 — 「고장이나 손상을 …」 줄 밑에 굵은 「고장 → 진행 중 → 완료」 + 「순으로 …」
        emptyTitle = "수리목록", emptyLines = listOf("고장이나 손상을 발견했을 때 기록하는 곳입니다.", boldJoin("고장 → 진행 중 → 완료", "순으로 상태를 바꿔 가며 관리합니다."),
            "사진과 도면 위치를 함께 남겨 두면 나중에 같은 문제가 생겼을 때 참고가 됩니다."),
        addLabel = "+ 고장",
        // 옛 앱 openMR('repair') — 완료 날짜는 완료일 때만
        fieldsOf = { o -> listOf(F("title", "내용", ph = "고장·수리 내용"), F("status", "상태", FT.Select, STATUS, help = "status"), F("created", "발견", FT.Date)) +
            (if (o.s("status") == "done") listOf(F("doneDate", "완료", FT.Date)) else emptyList()) +
            listOf(F("grp", "계통", FT.Grp, listOf("" to "선택 안 함")), F("note", "메모", FT.Multi)) },
        // 옛 앱 — 계통 밑에 장비 줄 · 「이 수리의 정비수첩」 · 「+ 정비수첩에 수리 방법 기록」
        after = { f, o, edit, set -> if (f.key == "grp") { GearPickRow(o, edit, set); MlogList(o, edit, repair = true) } },
        // 옛 앱 mrStatus — 완료로 바꾸면 완료일을 오늘로, 아니면 비운다
        onSet = { o, k, v -> if (k == "status") JsonObject(o + mapOf("status" to v, "doneDate" to JsonPrimitive(if ((v as JsonPrimitive).content == "done") today() else ""))) else JsonObject(o + (k to v)) })

    val fuel = Kind("fuel", "fuel", "연료 기록",
        name = { o -> if (o.s("kind") == "level") t("{d} 잔량 확인").replace("{d}", o.s("date") ?: "") else t("{d} 주유").replace("{d}", o.s("date") ?: "") },
        sub = { o -> listOfNotNull(o.s("time"), o.s("liters")?.takeIf { it.isNotBlank() }?.let { "$it L" }, o.s("cost")?.takeIf { it.isNotBlank() }, if (o.b("full")) t("만탱크") else null).joinToString(" · ") },
        fields = listOf(
            F("date", "날짜", FT.Date),
            F("time", "시각", FT.Time, hint = "주유한 시각입니다. 다르면 수정해 주세요"),
            F("liters", "주유량", FT.Num, unit = "L"),
            F("full", "만탱크", FT.Check, hint = "가득 주유했다면 켜 주세요. 연료 잔량 추정의 기준이 됩니다"),
            F("cost", "금액", FT.Num),
            F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "date" to today(), "time" to nowHM(), "liters" to "", "cost" to "", "full" to false, "note" to "") },
        order = { l -> l.sortedByDescending { (it.s("date") ?: "") + (it.s("time") ?: "") } },
        emptyLines = listOf("기록이 없습니다. 주유와 엔진 가동을 기록하면 소비량과 잔량이 계산됩니다."),
        addLabel = "+ 주유",
        // ★ 옛 앱 5.24 — 잔량 확인 창: 날짜 · 시각 · 남은 양 · 연료 게이지(탱크 용량을 알 때)
        fieldsOf = { o -> if (o.s("kind") != "level") listOf(
            // 옛 주유 창 — 금액 칸 뒤에 화폐 단위(curNow · 적은 기록은 적을 때의 단위)
            F("date", "날짜", FT.Date),
            F("time", "시각", FT.Time, hint = "주유한 시각입니다. 다르면 수정해 주세요"),
            F("liters", "주유량", FT.Num, unit = "L"),
            F("full", "만탱크", FT.Check, hint = "가득 주유했다면 켜 주세요. 연료 잔량 추정의 기준이 됩니다"),
            F("cost", "금액", FT.Num, unit = if (o["cur"] is JsonPrimitive && (o["cur"] as JsonPrimitive).isString) Gear.curOf(o) else Gear.curNow()),
            F("note", "메모", FT.Multi)) else buildList {
            add(F("date", "날짜", FT.Date))
            add(F("time", "시각", FT.Time, hint = "확인한 시각입니다. 다르면 수정해 주세요"))
            add(F("level", "남은 양", FT.Num, unit = "L"))
            if (Fuel.tankNow > 0 || !o.s("gauge").isNullOrEmpty())
                add(F("gauge", "연료 게이지", FT.Select, listOf("" to "—") + Fuel.GAUGE.map { it.first to Fuel.gaugeShow(it.first) }))
            add(F("note", "메모", FT.Multi))
        } },
        // 옛 앱 fuelLevelField · fuelLevelGauge — 리터를 적으면 눈금을 지우고, 눈금을 누르면 리터를 채운다
        onSet = { o, k, v ->
            val tank = Fuel.tankNow
            if (o.s("kind") == "level" && k == "level") {
                val raw = (v as? JsonPrimitive)?.content?.trim() ?: ""
                val n = raw.toDoubleOrNull()
                if (raw.isEmpty()) JsonObject(o + mapOf("level" to JsonPrimitive(""), "gauge" to JsonPrimitive("")))
                else if (n == null || n < 0) { Say.tell(t("0 이상의 값을 입력해 주세요."), kind = "bad"); o }
                else JsonObject(o + mapOf("level" to JsonPrimitive(if (tank > 0 && n > tank) tank else n), "gauge" to JsonPrimitive("")))
            } else if (o.s("kind") == "level" && k == "gauge") {
                val g = (v as? JsonPrimitive)?.content ?: ""
                val fr = Fuel.GAUGE.firstOrNull { it.first == g }?.second
                if (fr == null || !(tank > 0)) o else JsonObject(o + mapOf("gauge" to JsonPrimitive(g), "level" to JsonPrimitive(Math.round(tank * fr))))
            } else if (k == "cost" && o["cur"].let { it !is JsonPrimitive || !it.isString } && (v as? JsonPrimitive)?.content?.isNotBlank() == true)
                JsonObject(o + mapOf(k to v, "cur" to JsonPrimitive(Gear.curNow())))   // 옛 mrField — 돈을 처음 적을 때 화폐 단위를 함께 담는다
            else JsonObject(o + (k to v))
        })

    // 옛 앱 runSync — 끈 시각이 있으면 가동시간을 셈해 넣는다 (돌고 있으면 그대로)
    fun runSync(o: JsonObject): JsonObject {
        if (Logic.runOn(o)) return o
        val m = Logic.runMins(o) ?: return o
        return JsonObject(o + ("hours" to JsonPrimitive(Math.round(m / 60.0 * 100) / 100.0)))
    }
    private fun nextDay(d: String?) = runCatching { java.time.LocalDate.parse((d ?: "").take(10)).plusDays(1).toString() }.getOrNull()
    // 옛 앱 runTimeSet · runEndAt — 시각 칸을 고치면 다시 셈한다. 돌고 있을 때 정지 시각을 넣으면 그 시각으로 끝낸다
    private fun runSet(o: JsonObject, k: String, v: JsonElement): JsonObject {
        val sv = (v as? JsonPrimitive)?.content ?: ""
        if (k == "endTime" && Logic.runOn(o)) {
            // 칸에 한 자씩 들어온다 — 「HH:MM」 이 다 들어왔을 때만 끝낸다
            if (!Regex("^\\d{2}:\\d{2}$").matches(sv.trim())) return JsonObject(o + (k to v))
            val end = Logic.hm(sv)
            val a = Logic.runAt(o.s("date"), o.s("time")); val b = Logic.runAt(o.s("date"), end)
            val ed = if (a != null && b != null && b < a) nextDay(o.s("date")) ?: (o.s("date") ?: today()) else (o.s("date")?.ifEmpty { null } ?: today())
            val x = runSync(JsonObject(o + mapOf("on" to JsonPrimitive(false), "endTime" to JsonPrimitive(end), "endDate" to JsonPrimitive(ed))))
            Logic.runMins(x)?.let { Say.tell(kr.baetnil.app.I18n.tsub("엔진을 껐습니다. 가동 시간 {v}", mapOf("v" to Logic.durText(it / 60.0))), kind = "good") }
            return x
        }
        if (k == "endDate") { val d = o.s("date") ?: ""; if (sv.isEmpty() || (d.isNotEmpty() && sv < d)) return o }
        if (k != "date" && k != "time" && k != "endTime" && k != "endDate") return JsonObject(o + (k to v))
        var x = JsonObject(o + (k to v))
        val ed = x.s("endDate") ?: ""
        if (k == "date" && ed.isNotEmpty() && sv.isNotEmpty() && ed < sv) x = JsonObject(x + ("endDate" to JsonPrimitive(sv)))
        return runSync(x)
    }
    private val RUN_P = listOf("항해","충전","시운전","배 이동","기타").map { it to it }
    const val RUN_MAXH = 72
    val run = Kind("run", "runs", "엔진 가동",
        name = { o -> t("{d} 엔진가동").replace("{d}", o.s("date") ?: "") },
        sub = { o -> listOfNotNull("${o.s("time") ?: ""}–${o.s("endTime") ?: ""}", Logic.pf(o, "hours")?.let { Logic.durText(it) }, o.s("purpose")?.let { t(it) }).joinToString(" · ") },
        fields = listOf(
            F("date", "날짜", FT.Date),
            F("time", "시동 시각", FT.Time),
            F("endTime", "정지 시각", FT.Time, hint = "입력하면 가동 시간이 자동으로 계산됩니다"),
            F("purpose", "목적", FT.Select, RUN_P),
            F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "date" to today(), "time" to nowHM(), "endDate" to "", "endTime" to "", "on" to true, "hours" to "", "purpose" to "충전", "note" to "") },
        order = { l -> l.sortedByDescending { (it.s("date") ?: "") + (it.s("time") ?: "") } },
        addLabel = "+ 엔진가동",
        // ★ 옛 앱 openMR('run') — 돌고 있으면 날짜 · 시동 · 정지 · 목적, 껐으면 날짜 · 가동시간 · 시동 · 정지 · 종료일 · 목적
        fieldsOf = { o -> if (Logic.runOn(o)) null else buildList {
            add(F("date", "날짜", FT.Date))
            add(F("hours", "가동시간", FT.Dur))
            add(F("time", "시동 시각", FT.Time))
            add(F("endTime", "정지 시각", FT.Time, hint = "입력하면 가동 시간이 자동으로 계산됩니다"))
            if (!o.s("endTime").isNullOrEmpty()) add(F("endDate", "종료일", FT.Date))
            add(F("purpose", "목적", FT.Select, RUN_P))
            add(F("note", "메모", FT.Multi))
        } },
        onSet = { o, k, v -> runSet(o, k, v) },
        top = { o, set -> RunOnBox(o, set) },
        acts = { o -> if (!Logic.runOn(o) && o.s("endTime").isNullOrEmpty() && o.s("hours").isNullOrEmpty())
            // 옛 앱 runResume — 잘못 껐을 때 다시 켜기
            listOf("아직 가동 중입니다" to { x -> JsonObject(x + mapOf("on" to JsonPrimitive(true), "endDate" to JsonPrimitive(""), "endTime" to JsonPrimitive(""), "hours" to JsonPrimitive(""))) })
            else emptyList() })

    // 옛 앱 gearName — 이름이 비면 종류 → 모델 → 제조사
    fun gearName(o: JsonObject) = Gear.name(o)
    // ★ 옛 앱 gearRows · renderGear — 교체된 장비는 목록에 안 나온다(교체 이력에서 연다). 줄에는 gearSub · 딸린 수 · 상태
    val gear = Kind("gear", "maint", "장비", match = { it.s("typ") == "gear" && !Gear.isRetired(it) },
        name = ::gearName, sub = { o -> Gear.listSub(Gear.db.value, o) },
        // 옛 renderGear — 이름 옆 .chip 종류 (이름과 같으면 안 단다)
        chip = { o, _ -> listOfNotNull(o.s("kind")?.ifEmpty { null }?.takeIf { it != Gear.label(o) }?.let { t(it) to "" }) },
        badge = { o -> Gear.state(Gear.db.value, o.s("id") ?: "", Logic.vrFlow.value).takeIf { it.label.isNotEmpty() }?.let { it.label to it.k } },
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
        order = { l -> val ko = java.text.Collator.getInstance(java.util.Locale.KOREAN)
            l.sortedWith { a, b -> (Gear.SYS.indexOf(Gear.sysOf(a)).let { if (it < 0) 99 else it } - Gear.SYS.indexOf(Gear.sysOf(b)).let { if (it < 0) 99 else it })
                .takeIf { it != 0 } ?: ko.compare(Gear.label(a), Gear.label(b)) } },
        // 옛 앱 gearSetSys — 계통을 바꾸면 안 맞는 종류(우리 목록에 있던 것)는 비운다
        onSet = { o, k, v -> if (k == "sys") Gear.setSys(o, (v as? JsonPrimitive)?.content ?: "") else JsonObject(o + (k to v)) },
        // 옛 앱 gearBody — 이름 밑 「상태」, 종류·제조사는 고르거나 직접 입력, 설명서 밑에 이어진 기록들
        after = { f, o, edit, set -> when (f.key) {
            "name" -> GearStateRow(o, edit)
            "kind" -> if (edit) SuggestMenu(Gear.KINDS[Gear.sysOf(o)] ?: emptyList(), true) { set(JsonObject(o + ("kind" to JsonPrimitive(it)))) }
            "maker" -> if (edit) SuggestMenu(Gear.MAKERS, false) { set(JsonObject(o + ("maker" to JsonPrimitive(it)))) }
            "manual" -> GearLinks(o, edit)
        } },
        foot = { o, edit, set -> GearActs(o, edit, set) },
        emptyTitle = "장비", emptyLines = listOf("배에 <b>설치된 장비</b>(엔진, 윈치, 플로터, 빌지펌프 등)를 기록하는 곳입니다.",
            "제조사와 모델, 일련번호를 한 번 입력해 두면 부품을 살 때나 수리를 맡길 때 다시 찾지 않아도 됩니다.",
            "장비마다 정비·수리 기록이 연결되고, 도면에 위치를 표시할 수 있습니다."),
        addLabel = "+ 장비")

    private val UNIT = mapOf("d" to "일", "w" to "주", "m" to "개월")
    private fun hrsOn(o: JsonObject) = (Logic.pf(o, "hrs") ?: 0.0) > 0
    // 옛 앱 renderMaintList 의 둘째 줄 — 주기 · 마지막 · 다음
    private fun maintSub(o: JsonObject): String {
        val s = Logic.mStatus(o, Logic.vrFlow.value)
        val cyc = if (Logic.mHasMonths(o)) kr.baetnil.app.I18n.tsub("주기 {n}{u}", mapOf("n" to (Logic.pi(o, "months") ?: 0), "u" to t(UNIT[o.s("unit")?.ifEmpty { null } ?: "m"] ?: "개월")))
            else if (hrsOn(o)) t("주기") + " " + kr.baetnil.app.I18n.tsub("엔진 {n}시간", mapOf("n" to num(Logic.pf(o, "hrs")!!)))
            else t("주기") + " —"
        // 옛 renderMaintList 둘째 줄 — [이어진 장비 ·] 주기 · 마지막 · 다음 · 핀 · 사진 (계통은 묶음 머리에 있어 안 적는다)
        return listOfNotNull(Gear.gearOf(Gear.db.value, o.s("gearId"))?.let { Gear.label(it) }, cyc,
            kr.baetnil.app.I18n.tsub("마지막 {d}", mapOf("d" to (o.s("lastDate")?.ifEmpty { null } ?: "—"))),
            s.next?.let { kr.baetnil.app.I18n.tsub("다음 {d}", mapOf("d" to it.toString())) },
            if (o["pin"] is JsonObject) t("핀") else null,
            Photos.slotGet(o, "all").size.takeIf { it > 0 }?.let { kr.baetnil.app.I18n.tsub("사진 {n}", mapOf("n" to it)) }).joinToString(" · ")
    }
    private fun num(d: Double) = if (d % 1.0 == 0.0) d.toLong().toString() else d.toString()
    val maint = Kind("maint", "maint", "정기점검", match = { it.s("typ").isNullOrEmpty() },
        name = { it.s("name") ?: "" },
        sub = ::maintSub,
        badge = { o -> Logic.mStatus(o, Logic.vrFlow.value).let { it.text to it.k } },
        // 옛 앱 renderMaintList — 담당자가 있으면 이름 칩 (whochip), 알림을 껐거나 미뤘으면 그 칩
        chip = { o, b ->
            val out = ArrayList<Pair<String, String>>()
            o.s("who")?.ifEmpty { null }?.let { out.add(Tasks.ownerName(b, it) to "") }
            if (!Noti.itemOn(o)) out.add(t("알림 꺼짐") to "mute")
            else if (Noti.snoozed(o)) out.add(t("미룸") to "mute")
            out
        },
        fields = listOf(
            F("name", "이름", ph = "점검 항목 이름"),
            F("grp", "계통", FT.Grp),
            F("months", "주기", FT.Num, int = true, help = "cycle"),
            F("unit", "단위", FT.Select, listOf("d" to "일", "w" to "주", "m" to "개월")),
            F("hrs", "엔진", FT.Num, unit = "시간"),
            F("lastDate", "마지막", FT.Date),
            F("soonDays", "임박", FT.Num, unit = "일 전부터", int = true),
            F("note", "메모", FT.Multi)),
        // ★ 옛 앱 mCycleRow · mSoonRow — 안내 줄은 달력·엔진 칸 상태에 따라, 「임박」 은 달력 주기가 있을 때만
        fieldsOf = { o -> listOf(
            F("name", "이름", ph = "점검 항목 이름"),
            F("grp", "계통", FT.Grp),
            F("months", "주기", FT.Num, int = true, help = "cycle"),
            F("unit", "단위", FT.Select, listOf("d" to "일", "w" to "주", "m" to "개월")),
            F("hrs", "엔진", FT.Num, unit = "시간", hint = if (hrsOn(o) && !Logic.mHasMonths(o)) "" else if (hrsOn(o)) "달력과 엔진 시간 중 먼저 돌아오는 기한을 알려 드립니다."
                else "엔진 시간 기준으로 하는 작업이면 「엔진」 칸에 시간을 입력하세요. 비워 두면 달력으로만 계산합니다."),
            F("lastDate", "마지막", FT.Date)) +
            (if (Logic.mHasMonths(o)) listOf(F("soonDays", "임박", FT.Num, unit = "일 전부터", int = true)) else emptyList()) +
            listOf(F("note", "메모", FT.Multi)) },
        // ★ 옛 앱 mLastRow — 마지막 날짜 밑에 「그 뒤 가동시간」 · 상태, 그리고 「다음」 줄 (계산해서 보여만 준다)
        // 옛 앱 — 임박 줄 밑에 장비 줄 (gearPickRow)
        after = { f, o, edit, set ->
            if (f.key == "lastDate") MaintLast(o, edit, set)   // 옛 mLastRow — 「마지막」 칸째로 (날짜 · 가동시간 · 상태) + 「다음」
            if (f.key == (if (Logic.mHasMonths(o)) "soonDays" else "lastDate")) {
                GearPickRow(o, edit, set)
                // 옛 앱 — 장비 줄 밑에 「담당」 줄 (pickAssignee), 그 밑에 이 항목 알림 (maintNotiRow)
                TaskRow(o, set)
                MaintNotiRow(o, !edit, set)
            }
        },
        fresh = { obj("id" to Store.newId(), "grp" to "기타", "name" to "", "months" to 12, "unit" to "m", "lastDate" to "",
            "note" to "", "photos" to empty, "pin" to null, "history" to empty, "seed" to false) },
        order = { l -> l.sortedWith(compareBy<JsonObject> { it.s("grp") ?: "" }.thenBy { it.s("name") ?: "" }) },
        // 옛 renderMaintList 빈 화면 (emptybox)
        emptyTitle = "정기점검", emptyLines = listOf("엔진오일, 아연 아노드처럼 <b>주기가 정해진 정비</b>를 등록해 두는 곳입니다.",
            "마지막 점검일을 입력하면 다음 예정일과 남은 기간을 알려 드립니다.", "기한이 지나면 빨간색, 30일 이내면 노란색으로 표시됩니다."),
        addLabel = "+ 정기점검",
        // 옛 앱 mrComplete — 지난 날짜를 이력에 남기고 오늘로
        acts = { listOf("완료 처리" to { o ->
            val hist = buildList { o.s("lastDate")?.ifBlank { null }?.let { add(buildJsonObject { put("date", it); Logic.pf(o, "lastH")?.let { h -> put("h", h) } }) }; addAll(o.arr("history")) }.take(20)
            // ★ 그때의 엔진 시간을 찍어 둔다 (4.93·4.121) · 다음 주기는 누른 때부터 센다 (5.29 lastAt)
            JsonObject(o + mapOf("history" to JsonArray(hist), "lastDate" to JsonPrimitive(today()), "seed" to JsonPrimitive(false),
                "lastH" to JsonPrimitive(Logic.engineHours(Logic.vrFlow.value).total), "lastAt" to JsonPrimitive(System.currentTimeMillis())))
                .also { kr.baetnil.app.Rate.soon() }   // ★ 옛 5.46 — 정비를 끝낸 때
        }) },
        actAsk = { o, label -> if (label == "완료 처리") kr.baetnil.app.I18n.tsub("\"{name}\"을(를) 오늘({d}) 완료 처리할까요?", mapOf("name" to (o.s("name") ?: ""), "d" to today())) else null },
        // 옛 앱 — 이력 밑에 「이 항목의 정비수첩」 · 「+ 정비수첩에 작업 방법 기록」
        foot = { o, edit, _ -> MaintFoot(o); MlogList(o, edit, repair = false) })

    val review = Kind("review", "reviews", "제품 리뷰",
        name = { o -> listOfNotNull(o.s("maker"), o.s("model")).joinToString(" ").ifBlank { o.s("kind")?.let { t(it) } ?: t("(제품 없음)") } },
        // 옛 renderReviews — 줄 밑에 후기 앞 60자(없으면 「아직 작성하지 않았습니다」), 그 밑에 사용 기간 · 재구매 · 가격 · 사진 수
        sub = { o -> ((o.s("text")?.ifEmpty { null }?.take(60)) ?: t("아직 작성하지 않았습니다")) + RvDoor.tags(o).let { if (it.isNotEmpty()) "\n" + it else "" } },
        // 이름 옆 — 별점 · 배 리뷰 표시 · 장비 이름
        chip = { o, _ -> buildList {
            val st = o.n("stars") ?: 0.0
            if (st > 0) add(Gear.rvStarText(st) to "")
            if (Pub.isBoatRv(o)) add(t("배") to "")
            Gear.gearOf(Gear.db.value, o.s("gearId"))?.let { add(Gear.label(it) to "") }
        } },
        // ★ 옛 앱 rvBody — 맨 위가 공개 줄 (pubLvRow — 항해일지·정비수첩과 같은 문)
        top = { o, set -> PubLvRow("review", o, "review", "입력하신 메모도 함께 공개됩니다. 구입 가격은 따로 켜야 공개됩니다.",
            !Store.locked.collectAsState().value, set) },
        fields = listOf(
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
            F("pubPrice", "가격 공개", FT.Check, hint = "리뷰는 공개됩니다. 구입 가격만 따로 설정할 수 있으며, 기본값은 나만 보기입니다."),
            F("bought", "구입일", FT.Date),
            F("note", "메모", FT.Multi)),
        // ★ 옛 rvBody 의 isB — 배 리뷰는 계통 · 종류 대신 「이 배 자체에 대한 리뷰」, 연식 · 승선 기간 · 승선 후기 · 구입 가격(배)
        fieldsOf = { o -> if (o.s("typ") != "boat") null else listOf(
            F("maker", "제조사", hint = "이 배 자체에 대한 리뷰입니다. 배를 사려는 사람이 제일 먼저 찾는 글입니다."),
            F("model", "모델", ph = "First 45f5, Sun Odyssey 449 …"),
            F("year", "연식", FT.Num, int = true),
            F("stars", "별점", FT.Stars),
            F("again", "재구매 의사", FT.YesNo, listOf("true" to "재구매 의사 있음", "false" to "재구매 의사 없음")),
            F("used", "승선 기간", FT.Select, listOf("" to "선택 안 함", "new" to "구입한 지 얼마 안 됨", "y1" to "1년 미만", "y3" to "1~3년", "y3up" to "3년 이상")),
            F("text", "승선 후기", FT.Multi, ph = "바다에서 어떤지, 살림은 어떤지, 관리는 어떤지"),
            F("bad", "아쉬운 점", FT.Multi, ph = "여기가 비어 있으면 광고 글처럼 보입니다"),
            F("price", "구입 가격(배)", FT.Num),
            F("cur", "단위", FT.Select, listOf("원","엔","₽","달러","유로").map { it to it }),
            F("pubPrice", "가격 공개", FT.Check, hint = "배 리뷰는 공개됩니다. 구입 가격만 따로 설정할 수 있으며, 기본값은 나만 보기입니다."),
            F("bought", "구입일", FT.Date),
            F("note", "메모", FT.Multi)) },
        fresh = { obj("id" to Store.newId(), "typ" to "", "sys" to "", "kind" to "", "maker" to "", "model" to "", "stars" to 0, "again" to null,
            "used" to "", "price" to "", "cur" to "원", "bought" to "", "text" to "", "bad" to "", "note" to "", "photos" to empty,
            "gearId" to "", "itemId" to "", "pubPrice" to false, "date" to today()) },
        order = { l -> RvDoor.order(l) },
        emptyTitle = "리뷰", emptyLines = listOf("배에서 <b>사용해 본 제품</b>(임펠러, 필터, 로프, 도료 등)의 성능과 내구성을 기록하는 곳입니다.",
            "제조사와 모델을 입력하면 그 제품으로 검색할 수 있습니다.", "장비를 열고 「+ 제품 리뷰」를 누르면 제조사·모델이 자동으로 입력됩니다."),
        addLabel = "+ 제품 리뷰", onSet = pubSet,
        // 옛 rvFullBar — 「얼마나 채웠나」 띠. 야단치지 않는다 — 무엇을 더 쓰면 좋은지만 말한다
        foot = { o, _, _ ->
            // 옛 rvBody — 같은 제품(제조사 · 모델) 리뷰가 몇 건 더 있나 (옛 rvForProd — 제품 리뷰끼리)
            val key = Pub.prodKey(o.s("maker"), o.s("model"))
            if (key.isNotEmpty()) {
                val rf = androidx.compose.runtime.remember { Store.recs("reviews") }
                val all by rf.collectAsState(initial = emptyList())
                val isB = o.s("typ") == "boat"
                val mates = all.count { it.s("typ") != "boat" && it.s("id") != o.s("id") && Pub.prodKey(it.s("maker"), it.s("model")) == key }
                Text(if (mates > 0) I18n.tsub(if (isB) "이 배 리뷰가 {n}건 더 있습니다." else "이 제품 리뷰가 {n}건 더 있습니다.", mapOf("n" to mates))
                     else t(if (isB) "이 배의 첫 리뷰입니다." else "이 제품의 첫 리뷰입니다."),
                     androidx.compose.ui.Modifier.padding(start = 74.dp, bottom = 8.dp), fontSize = 12.sp,
                     color = OldColor.of(0x7B8794, lookOf(Store.theme.collectAsState().value)))   // 옛 .mrm · padding 0 0 8 74 · #7b8794
            }
            // 옛 .rvbar — 위 2 · 아래 10 · 안 9 12 · 모서리 11 · 바탕 rgba(255,255,255,.045) · 12px var(--tm) · 줄 1.6 · b 는 var(--th) 600
            val lk = lookOf(Store.theme.collectAsState().value)
            val full = rvFullLine(o)
            val cut = full.indexOf(" · ")
            Text(androidx.compose.ui.text.buildAnnotatedString {
                    pushStyle(androidx.compose.ui.text.SpanStyle(color = OldColor.of(0xF1F7FC, lk), fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold))
                    append(if (cut >= 0) full.substring(0, cut) else full)
                    pop()
                    if (cut >= 0) append(full.substring(cut))
                },
                androidx.compose.ui.Modifier.padding(top = 2.dp, bottom = 10.dp).fillMaxWidth()
                    .background(OldColor.of(0xFFFFFF, 0.045, lk), androidx.compose.foundation.shape.RoundedCornerShape(11.dp)).padding(horizontal = 12.dp, vertical = 9.dp),
                fontSize = 12.sp, lineHeight = 19.2.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        })

    // 옛 rvFull — 별점 · 얼마나 써 봤나 · 써 보니(20자 이상) · 아쉬운 점 · 사진, 0~5
    fun rvFullLine(o: JsonObject): String {
        val isB = o.s("typ") == "boat"
        val miss = ArrayList<String>()
        if ((o.n("stars") ?: 0.0) < 1) miss.add(t("별점"))
        if (o.s("used").isNullOrEmpty()) miss.add(t(if (isB) "승선 기간" else "사용 기간"))
        if ((o.s("text") ?: "").trim().length < 20) miss.add(t(if (isB) "승선 후기" else "사용 후기"))
        if ((o.s("bad") ?: "").isBlank()) miss.add(t("아쉬운 점"))
        if ((o["photos"] as? JsonArray).isNullOrEmpty()) miss.add(t("사진"))
        val head = kr.baetnil.app.I18n.tsub("완성도 {n}/5", mapOf("n" to 5 - miss.size))
        return head + " · " + (if (miss.isNotEmpty()) kr.baetnil.app.I18n.tsub("추가하면 좋은 항목: {what}", mapOf("what" to miss.joinToString(" · "))) else t("모두 입력하셨습니다."))
    }

    // ★★★ 옛 앱 voyName — 항해 한 건을 뭐라고 부를 것인가, 문 하나 (4.115)
    //   한쪽만 적으셨으면 화살표를 안 그린다. 「부산 →」 은 어디로 갔는지 안 알려 준다.
    fun voyName(o: JsonObject): String {
        o.s("title")?.trim()?.ifEmpty { null }?.let { return it }
        val a = (o.s("from") ?: "").trim(); val b = (o.s("to") ?: "").trim()
        if (a.isNotEmpty() && b.isNotEmpty()) return "$a → $b"
        if (a.isNotEmpty()) return I18n.tsub("{p} 출발", mapOf("p" to a))
        if (b.isNotEmpty()) return I18n.tsub("{p} 도착", mapOf("p" to b))
        val out = (o.s("timeOut") ?: "").trim(); val inn = (o.s("timeIn") ?: "").trim()
        if (out.isNotEmpty() && inn.isNotEmpty() && out != inn) return "$out → $inn"
        if (out.isNotEmpty()) return out + " " + t("출항")
        return t("제목 없는 항해")
    }
    // 옛 renderVoyage row — 목록에는 제목과 날짜만 (낚시배는 잡은 수). 딱지: 예정 · 같이 타기 n자리 · 공개 단계
    private fun voyChips(o: JsonObject, b: JsonObject?): List<Pair<String, String>> {
        val l = ArrayList<Pair<String, String>>()
        if (Ride.isPlan(o)) l.add(t("예정") to "pre")     // 옛 renderVoyage — 「예정」 은 제목 앞
        if (o.b("rideOn")) l.add(t("같이 타기") + " " + I18n.tsub("{n}자리", mapOf("n" to ((o.n("rideN") ?: 1.0).toInt().let { if (it <= 0) 1 else it }))) to "good")
        // ★ 4.70 — 딱지가 없는 줄이 「공개」인지 「아직 안 정함」인지 알 수 없다. 둘 다 적는다
        if (Pub.pubOn(b, "voyage")) { val k = Pub.voyLv(o); l.add(t(Pub.pubLvOne(k).name) to (if (k == "com") "good" else "")) }
        return l
    }
    private fun voySub(o: JsonObject, b: JsonObject?): String {
        val n = if (Fish.isFishing(b)) Fish.total(o).sumOf { it.n } else 0
        return (o.s("date")?.ifEmpty { null } ?: "—") + (if (n > 0) " · " + t("{n}마리").replace("{n}", n.toString()) else "")
    }
    val voyage = Kind("voyage", "voyage", "항해일지",
        name = ::voyName,
        sub = { o -> voySub(o, Store.boatNowOrNull()) },
        chip = { o, b -> voyChips(o, b) },
        fields = listOf(
            F("title", "제목", ph = "입력하지 않으면 「출발 → 도착」이 대신 들어갑니다", cells = 60),
            F("date", "날짜", FT.Date),
            F("kind", "종류", ph = "선택하거나 직접 입력하세요"),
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
        order = { l -> l.sortedByDescending { VoyPer.key(it) } },     // 옛 voyNewFirst
        emptyLines = listOf("기록된 항해가 없습니다. 오른쪽 아래 [+]를 눌러 시작해 보세요."),
        // ★ 옛 앱 — 제목 밑 공개 줄 (pubLvRow), 종류 밑 위치 공개 줄 (posLvRow — 배의 항해일지 공개가 켜져 있을 때만)
        after = { f, o, edit, set -> when (f.key) { "title" -> PubLvRow("voyage", o, "voyage", "", edit, set); "kind" -> {
            // 옛 앱 tripKindRow — 골라 쓰거나 직접 쓰기 (TRIP_KINDS)
            if (edit) SuggestMenu(Pub.TRIP_KINDS, true) { set(JsonObject(o + ("kind" to JsonPrimitive(it)))) }
            // ★ 한국 수상레저안전법 이야기다 — 일본·러시아에서 타는 사람에게는 없는 제도라 안 띄운다 (옛 앱 boatCc() === 'kr')
            if ((Pub.tripFar(o) || o.s("kind") == "원거리 항해") && Store.cc() == "kr")
                Text(I18n.tsub("출발항에서 {n}해리를 넘습니다. 원거리 수상레저활동 신고 대상입니다 (해양경찰서).", mapOf("n" to Pub.TRIP_FAR_NM.toString())),
                    fontSize = 13.sp, lineHeight = 20.sp, color = LocalSem.current.amber, modifier = Modifier.padding(bottom = 8.dp))
            PosLvRow(o, edit, set) } } },
        // ★ 옛 앱 — 예정 항해에는 「나간 뒤」 칸(도착·거리·시간·항적)을 안 보여 준다. 시각은 날짜 바로 밑 (4.132)
        // 옛 voyBody 끝 — 옛 기록에 날씨 글이 있으면 「날씨(이전 기록)」 칸 (메모 앞)
        fieldsOf = { o -> if (!Ride.isPlan(o)) (if (o.s("weather").isNullOrEmpty()) null else listOf(
            F("title", "제목", ph = "입력하지 않으면 「출발 → 도착」이 대신 들어갑니다", cells = 60),
            F("date", "날짜", FT.Date),
            F("kind", "종류", ph = "선택하거나 직접 입력하세요"),
            F("crew", "동승자"),
            F("from", "출발", ph = "지명"),
            F("timeOut", "출발", FT.Time),
            F("to", "도착", ph = "지명"),
            F("timeIn", "도착", FT.Time),
            F("nm", "거리", FT.Num, unit = "NM"),
            F("hours", "항해 시간", FT.Dur),
            F("engineH", "엔진 시간", FT.Dur),
            F("weather", "날씨(이전 기록)"),
            F("note", "메모", FT.Multi))) else listOf(
            F("title", "제목", ph = "입력하지 않으면 「출발 → 도착」이 대신 들어갑니다", cells = 60),
            F("date", "날짜", FT.Date),
            F("timeOut", "출항 시각", FT.Time),
            F("kind", "종류", ph = "선택하거나 직접 입력하세요"),
            F("crew", "동승자"),
            F("from", "출발지"),
            F("to", "도착지(예정)")) },
        addLabel = "+", onSet = pubSet)

    val contact = Kind("contact", "contacts", "연락처",
        // 옛 renderContacts — 둘째 줄은 전화 · 없으면 메일 · 없으면 사이트, 메모가 있으면 앞 30자
        name = { it.s("name") ?: "" }, sub = { o -> (listOf("phone", "email", "site").firstNotNullOfOrNull { o.s(it)?.ifEmpty { null } } ?: "") +
            (o.s("note")?.ifEmpty { null }?.let { " · " + it.take(30) } ?: "") },
        fields = listOf(F("name", "이름"), F("phone", "전화"), F("email", "메일"), F("site", "사이트"), F("note", "메모", FT.Multi)),
        fresh = { obj("id" to Store.newId(), "name" to "", "phone" to "", "email" to "", "site" to "", "note" to "") },
        // 옛 renderContacts — 이름 가나다순
        order = { l -> val ko = java.text.Collator.getInstance(java.util.Locale.KOREAN); l.sortedWith { a, b -> ko.compare(a.s("name") ?: "", b.s("name") ?: "") } },
        emptyLines = listOf("마리나 · VTS · 해경 · 보험 · 부품상 번호를 저장해 두세요"),     // 옛 renderContacts 빈 줄
        after = { f, o, _, _ -> if (f.key == "site") ContactLinks(o) },
        rowEnd = { o -> ContactRowBtns(o) },
        addLabel = "+ 연락처")

    val vdoc = Kind("vdoc", "vdocs", "문서",
        name = { it.s("title") ?: "" },
        // 옛 renderContacts 문서 줄 — 종류가 있으면 「종류 · 만료일」, 없으면 메모 앞 50자
        sub = { o -> o.s("dkind")?.ifEmpty { null }?.let { t(it) + (o.s("expiry")?.ifEmpty { null }?.let { e -> " · $e" } ?: "") } ?: (o.s("note")?.take(50) ?: "") },
        //   이름 옆 — 기한 지남(빨강) · 임박(노랑) · 사진 수
        chip = { o, _ -> listOfNotNull(
            Logic.vdocDue(o)?.let { (k, d) -> when (k) { "late" -> I18n.tsub("{n}일 지남", mapOf("n" to -d)) to "dlate"; "soon" -> I18n.tsub("{n}일 남음", mapOf("n" to d)) to "dsoon"; else -> null } },
            o.arr("photos").size.takeIf { it > 0 }?.let { t("사진") + " " + it to "nchip" }) },
        fields = listOf(F("title", "제목"),
            F("dkind", "종류", FT.Select, listOf("" to "선택 안 함") + listOf("선박검사증서","보험증권","조종면허","무선국 허가증","등록필증","안전장비 유효기간","기타").map { it to it }),
            F("expiry", "만료일", FT.Date), F("note", "메모", FT.Multi)),
        // 옛 mrDetail vdoc — 만료일을 적었을 때만 「미리 알림」 (며칠 전부터 알릴지, 비우면 90일)
        fieldsOf = { o -> listOf(F("title", "제목"),
            F("dkind", "종류", FT.Select, listOf("" to "선택 안 함") + listOf("선박검사증서","보험증권","조종면허","무선국 허가증","등록필증","안전장비 유효기간","기타").map { it to it }),
            F("expiry", "만료일", FT.Date)) +
            (if (!o.s("expiry").isNullOrBlank()) listOf(F("before", "미리 알림", FT.Num, unit = "일 전부터", int = true, ph = Vdoc.BEFORE.toString(),
                hint = "선박검사·보험처럼 발급에 시간이 걸리는 서류는 알림을 넉넉히 설정해 두세요.")) else emptyList()) +
            listOf(F("note", "메모", FT.Multi)) },
        after = { f, o, _, _ -> when (f.key) { "dkind" -> VdocCycle(o) } },   // 만료일 「{n}일 지남 · 남음」은 그 줄 끝 (Recs 의 trail)
        fresh = { obj("id" to Store.newId(), "title" to "", "note" to "", "photos" to empty) },
        // 옛 renderContacts 문서 — 제목 가나다순
        order = { l -> val ko = java.text.Collator.getInstance(java.util.Locale.KOREAN); l.sortedWith { a, b -> ko.compare(a.s("title") ?: "", b.s("title") ?: "") } },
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
