package kr.baetnil.app.data

import kotlinx.coroutines.flow.first
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.t
import java.text.NumberFormat
import java.util.Locale

// ══════════════════════════════════════════════════════════════════════
// ★★★ 배 이력서 (옛 앱 4.121 cvData · cvHtml) · 내 승선 이력 (4.126 crewVoys · crewSum · crewCvHtml)
//
//   ★ 이력서는 **남에게 주는 종이**다. 개인 메모 · 연락처 · 물품 위치 · 좌표 · 크루 이름 · 회비는 안 담는다.
//     맨 아래에 「안 담은 것」 을 글로 밝힌다. 밝히지 않으면 받는 사람이 다 있는 줄 안다.
//   ★ HTML 한 장 — 어느 폰·컴퓨터에서나 열리고, 열어서 인쇄를 누르면 PDF 가 된다.
//   ★ 승선 이력의 줄들은 크루가 적은 것이 아니다. **배가 적은 것**이다 (항해일지의 「함께 탄 사람」).
//   글은 옛 앱 HTML 을 한 글자도 바꾸지 않고 옮겼다 (꼴 · 칸 · 차례 · 안내 글 그대로).
object Paper {
    private fun e(s: String?): String = (s ?: "").replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
        .replace("\"", "&quot;").replace("'", "&#39;")
    private fun lang() = I18n.lang()
    // 옛 fmtNum — 소수 한 자리, 러시아어는 1 234,5
    fun fmtNum(n: Double): String {
        val f = NumberFormat.getInstance(if (lang() == "ru") Locale("ru", "RU") else Locale.KOREA)
        f.maximumFractionDigits = 1
        return f.format(Math.round(n * 10) / 10.0)
    }
    // 옛 nU(v, u, sp) — 종이는 붙임 공백(\u00a0)
    private fun nU(v: String, u: String, sp: Boolean = false): String {
        val w = if (sp || u == "L" || u == "L/h" || lang() == "ru" || lang() == "en") "\u00a0" else ""
        return Oth.decL(v) + w + Oth.uSym(u)
    }
    private fun numStr(d: Double) = Oth.jsNum(d)
    private fun numU(n: String, u: String) = n + (if (lang() == "ru" || lang() == "en") " " else "") + u
    private val UNIT_LABEL = mapOf("d" to "일", "w" to "주", "m" to "개월")
    private fun keyShow(v: String?) = (v ?: "").trim().let { if (it.isEmpty()) "" else t(it) }
    private fun s(o: JsonObject?, k: String) = o?.s(k) ?: ""
    private fun pf(o: JsonObject?, k: String): Double? = Logic.pf(o, k)

    // 옛 boatSpec — 글자 칸(엔진)은 그대로, 숫자 칸은 0 보다 크면 그 값, 아니면 def(교량 안전여유 1.0) 또는 0
    private val SPEC_DEF = mapOf("margin" to 1.0)
    private fun boatSpec(b: JsonObject?, k: String): String {
        val v = (b?.get("spec") as? JsonObject)?.get(k)
        if (k == "engine") return ((v as? JsonPrimitive)?.contentOrNull ?: "")
        val n = (v as? JsonPrimitive)?.contentOrNull?.trim()?.let { x -> x.takeWhile { it in "0123456789.-+eE" }.toDoubleOrNull() }
        if (n != null && n.isFinite() && n > 0) return numStr(n)
        return SPEC_DEF[k]?.let { numStr(it) } ?: "0"
    }
    private fun specOn(v: String) = v.isNotEmpty() && v != "0"

    // ── 옛 cvData — 이력서에 담을 것을 모은다 (그리는 일과 모으는 일을 가른다)
    suspend fun cvHtml(boatId: String): Pair<String, String> {
        val b = Store.boatDoc(boatId)
        val maint = Store.allRecs(boatId, "maint"); val repair = Store.allRecs(boatId, "repair")
        val voy = Store.allRecs(boatId, "voyage"); val runs = Store.allRecs(boatId, "runs"); val vdocs = Store.allRecs(boatId, "vdocs")
        val d = Gear.Db(maint, repair)
        val eh = Logic.engineHours(Logic.VR(voy, runs))
        val col = java.text.Collator.getInstance(Locale.KOREAN)
        val sysIdx = { g: JsonObject -> Gear.SYS.indexOf(Gear.sysOf(g)).let { if (it < 0) 99 else it } }
        val gear = Gear.gearRows(d).sortedWith(Comparator { a, c -> val x = sysIdx(a) - sysIdx(c); if (x != 0) x else col.compare(Gear.label(a), Gear.label(c)) })
        val sat = java.time.LocalDate.now().toString()
        // ── 장비
        val gearBody = StringBuilder(); val sysCnt = LinkedHashMap<String, IntArray>(); val sysLast = HashMap<String, String>()
        fun put(k0: String?, f: (IntArray) -> Unit) { val k = (k0 ?: "").ifEmpty { t("기타") }; f(sysCnt.getOrPut(k) { IntArray(4) }) }
        gear.forEach { g ->
            val past = Gear.past(d, g)
            gearBody.append("<tr>\n      <td>").append(e(t(Gear.sysOf(g)))).append("</td><td><b>").append(e(Gear.label(g))).append("</b>")
            if (past.isNotEmpty()) gearBody.append("<div class=\"sub\">").append(e(t("교체 전"))).append(": ")
                .append(past.joinToString(" ← ") { p -> e(Gear.label(p) + (s(p, "model").let { if (it.isNotEmpty()) " $it" else "" }) + (s(p, "since").let { if (it.isNotEmpty()) " ($it)" else "" })) }).append("</div>")
            gearBody.append("</td>\n      <td>").append(e(s(g, "maker").ifEmpty { "—" })).append("</td><td>").append(e(s(g, "model").ifEmpty { "—" }))
                .append("</td>\n      <td>").append(e(s(g, "sn").ifEmpty { "—" })).append("</td><td>").append(day(s(g, "since"))).append("</td></tr>")
            put(Gear.sysOf(g)) { it[0]++ }
        }
        // ── 정기점검
        val mt = Gear.maintRows(d).sortedWith(Comparator { a, c -> val x = col.compare(s(a, "grp"), s(c, "grp")); if (x != 0) x else col.compare(s(a, "name"), s(c, "name")) })
        val maintBody = StringBuilder()
        mt.forEach { m ->
            val cyc = if (Logic.mHasMonths(m)) numU(numStr(pf(m, "months") ?: 0.0), t(UNIT_LABEL[s(m, "unit").ifEmpty { "m" }] ?: ""))
                else "" + ((pf(m, "hrs") ?: 0.0).let { if (it > 0) " · " + I18n.tsub("엔진 {n}시간", mapOf("n" to numStr(it))) else "" })
            val lastH = pf(m, "lastH")
            val hist = m.arr("history").mapNotNull { it as? JsonObject }
            maintBody.append("<tr>\n      <td>").append(e(keyShow(s(m, "grp").ifEmpty { "기타" }))).append("</td><td><b>").append(e(s(m, "name"))).append("</b></td><td>")
                .append(e(cyc.ifEmpty { "—" })).append("</td>\n      <td>").append(day(s(m, "lastDate"))).append("</td><td>").append(hrs(lastH)).append("</td>\n      <td>")
                .append(if (hist.isEmpty()) "—" else hist.joinToString("<br>") { h -> day(s(h, "date")) + (pf(h, "h")?.let { " (" + hrs(it) + ")" } ?: "") })
                .append("</td></tr>")
        }
        // ── 정비수첩
        val ml = Gear.mlogRows(d).sortedByDescending { s(it, "date") }
        val mlogBody = StringBuilder()
        ml.forEach { x ->
            val g = Gear.gearOf(d, s(x, "gearId"))
            val sys = if (g != null) Gear.sysOf(g) else keyShow(s(x, "grp"))
            val steps = Gear.howSteps(x).size
            val cost = pf(x, "cost")?.takeIf { it > 0 }
            mlogBody.append("<tr>\n      <td>").append(day(s(x, "date"))).append("</td><td><b>").append(e(Gear.mlogTitle(d, x))).append("</b>")
            if (steps > 0) mlogBody.append("<div class=\"sub\">").append(e(I18n.tsub("절차 {n}단계", mapOf("n" to steps)))).append("</div>")
            mlogBody.append("</td>\n      <td>").append(e(if (g != null) Gear.label(g) else "—")).append("</td><td>").append(hrs(pf(x, "work")))
                .append("</td>\n      <td>").append(if (cost != null) e(fmtNum(cost) + s(x, "cur")) else "—").append("</td>\n      <td>")
                .append(e(s(x, "used").ifEmpty { "—" })).append("</td></tr>")
            put(sys) { it[1]++ }
            val k = sys.ifEmpty { t("기타") }; val dt = s(x, "date")
            if (dt.isNotEmpty() && dt > (sysLast[k] ?: "")) sysLast[k] = dt
        }
        // ── 수리
        val rp = repair.sortedByDescending { s(it, "created") }
        val repBody = StringBuilder()
        rp.forEach { r ->
            val g = Gear.gearOf(d, s(r, "gearId"))
            val grp = keyShow(s(r, "grp").ifEmpty { "기타" })
            val st = s(r, "status").ifEmpty { "open" }
            repBody.append("<tr>\n      <td>").append(day(s(r, "created"))).append("</td><td><b>").append(e(s(r, "title"))).append("</b></td><td>")
                .append(e(if (g != null) Gear.label(g) else grp)).append("</td>\n      <td>").append(if (st == "done") day(s(r, "doneDate")) else e(t("미해결"))).append("</td></tr>")
            put(if (g != null) Gear.sysOf(g) else grp) { it[2]++; if (st != "done") it[3]++ }
        }
        // ── 항해
        val vs = voy.filter { !Ride.isPlan(it) && s(it, "date").isNotEmpty() }
        val dates = vs.map { s(it, "date") }.sorted()
        val vn = vs.size; val vFrom = dates.firstOrNull() ?: ""; val vTo = dates.lastOrNull() ?: ""
        val vNm = vs.sumOf { Oth.voyNmNum(it) }
        // ── 문서
        val docBody = StringBuilder()
        vdocs.forEach { x ->
            val kind = s(x, "dkind").let { if (it.isNotEmpty()) t(it) else "" }
            docBody.append("<tr>\n      <td>").append(e(kind.ifEmpty { "—" })).append("</td><td><b>").append(e(s(x, "title"))).append("</b></td><td>").append(day(s(x, "expiry"))).append("</td></tr>")
        }
        // ── 제원 (적어 두신 것만 · 위 표에 이미 있는 넷은 빼고)
        val specBody = StringBuilder()
        Oth.SPEC.forEach { sp ->
            if (sp.k in listOf("loa", "draft", "engine", "fuelTank")) return@forEach
            // ★ 옛 앱 그대로 — 숫자 칸은 boatSpec 이 0 이라도 글자 "0" 이라 빈칸이 아니다 (글자 칸만 비면 뺀다)
            val v = boatSpec(b, sp.k)
            if (v.trim().isEmpty()) return@forEach
            specBody.append(row(sp.label, v + (if (sp.unit.isNotEmpty()) " " + sp.unit else "")))
        }
        // ── 계통별 요약
        val sysBody = StringBuilder()
        sysCnt.forEach { (k, o) ->
            sysBody.append("<tr><td><b>").append(e(t(k))).append("</b></td><td>").append(if (o[0] > 0) o[0] else "—").append("</td><td>").append(if (o[1] > 0) o[1] else "—")
                .append("</td>\n      <td>").append(if (o[2] > 0) (o[2].toString() + (if (o[3] > 0) " (" + t("미해결") + " " + o[3] + ")" else "")) else "—")
                .append("</td>\n      <td>").append(day(sysLast[k] ?: "")).append("</td></tr>")
        }
        val name = s(b, "name").ifEmpty { t("(이름 없음)") }
        val type = Store.BOAT_TYPES[s(b, "type")]?.let { t(it) } ?: ""
        val loa = boatSpec(b, "loa"); val draft = boatSpec(b, "draft"); val fuelTank = boatSpec(b, "fuelTank")
        val year = (b?.get("year") as? JsonPrimitive)?.contentOrNull ?: ""
        val html = """<!doctype html><html lang="${e(lang())}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${e(name)} — ${e(t("배 이력서"))}</title>
<style>
  :root{color-scheme:light}
  *{box-sizing:border-box}
  body{margin:0;padding:28px 22px 48px;background:#fff;color:#16202b;
    font:14px/1.6 -apple-system,BlinkMacSystemFont,'Noto Sans KR','Segoe UI',Roboto,sans-serif;
    max-width:900px;margin-inline:auto}
  h1{font-size:23px;margin:0 0 2px}
  .meta{color:#5b6b7c;font-size:12.5px;margin-bottom:22px}
  h2{font-size:15px;margin:30px 0 8px;padding-bottom:6px;border-bottom:2px solid #16202b;
    letter-spacing:.02em}
  table{border-collapse:collapse;width:100%;font-size:13px}
  table.k th{width:120px;text-align:left;color:#5b6b7c;font-weight:600;
    padding:5px 10px 5px 0;vertical-align:top}
  table.k td{padding:5px 0}
  table.g{table-layout:auto}
  table.g th{background:#f1f4f7;text-align:left;font-weight:700;font-size:12px;
    padding:7px 9px;border:1px solid #d6dde5;white-space:nowrap}
  table.g td{padding:7px 9px;border:1px solid #d6dde5;vertical-align:top}
  table.g tbody tr:nth-child(even){background:#fafbfc}
  .sub{color:#5b6b7c;font-size:11.5px;margin-top:2px}
  .none{color:#7b8794;font-size:13px;margin:4px 0 0}
  .sum{display:flex;flex-wrap:wrap;gap:10px;margin:14px 0 0}
  .sum div{flex:1 1 130px;border:1px solid #d6dde5;border-radius:9px;padding:10px 12px}
  .sum b{display:block;font-size:19px;letter-spacing:-.01em}
  .sum span{color:#5b6b7c;font-size:11.5px}
  .foot{margin-top:34px;padding-top:12px;border-top:1px solid #d6dde5;
    color:#5b6b7c;font-size:11.5px;line-height:1.7}
  @media print{
    body{padding:0;max-width:none}
    h2{break-after:avoid}
    table{break-inside:auto}
    tr{break-inside:avoid}
    .noprint{display:none}
  }
  .noprint{margin:0 0 20px}
  .noprint button{font:inherit;font-weight:700;padding:10px 16px;border-radius:9px;
    border:1px solid #16202b;background:#16202b;color:#fff;cursor:pointer}
</style></head><body>
<div class="noprint"><button onclick="window.print()">${e(t("인쇄 · PDF로 저장"))}</button></div>
<h1>${e(name)}</h1>
<div class="meta">${e(t("배 이력서"))} · ${e(t("작성일"))} ${day(sat)}</div>

<h2>${e(t("배"))}</h2>
<table class="k">
  ${row("선종", type)}${row("제조사", s(b, "maker"))}${row("모델", s(b, "model"))}
  ${row("건조 연도", year)}${row("전장(LOA)", if (specOn(loa)) nU(loa, "m", true) else "")}
  ${row("흘수", if (specOn(draft)) nU(draft, "m", true) else "")}${row("엔진", boatSpec(b, "engine"))}
  ${row("연료 탱크", if (specOn(fuelTank)) nU(fuelTank, "L") else "")}${row("계류장", s(b, "port"))}
</table>
<div class="sum">
  <div><b>${e(Logic.durText(eh.total).ifEmpty { "0" })}</b><span>${e(t("총 엔진 가동시간"))}</span></div>
  <div><b>$vn</b><span>${e(t("항해 횟수"))}</span></div>
  <div><b>${if (vNm > 0) e(fmtNum(Math.round(vNm).toDouble())) else "—"}</b><span>${e(t("총 항해거리 NM"))}</span></div>
  <div><b>${gear.size}</b><span>${e(t("장비"))}</span></div>
  <div><b>${ml.size}</b><span>${e(t("정비수첩"))}</span></div>
</div>
${if (vFrom.isNotEmpty()) "<p class=\"none\">" + e(I18n.tsub("{a} ~ {b} 사이의 기록입니다.", mapOf("a" to vFrom.take(10), "b" to vTo.take(10)))) + "</p>" else ""}

${if (specBody.isNotEmpty()) "<h2>" + e(t("제원")) + "</h2><table class=\"k\">" + specBody + "</table>" else ""}
${if (sysBody.isNotEmpty()) "<h2>" + e(t("계통별 요약")) + "</h2><table class=\"g\"><thead><tr>" + listOf("계통", "장비", "정비수첩", "수리", "마지막 정비").joinToString("") { "<th>" + e(t(it)) + "</th>" } + "</tr></thead><tbody>" + sysBody + "</tbody></table>" else ""}

${sec("장비", listOf("계통", "이름", "제조사", "모델", "일련번호", "설치일"), gearBody)}
${sec("정기점검", listOf("계통", "항목", "주기", "마지막 실시일", "당시 엔진 시간", "이전 이력"), maintBody)}
${sec("정비수첩", listOf("날짜", "작업 내용", "장비", "소요 시간", "비용", "사용 부품"), mlogBody)}
${sec("수리", listOf("발생일", "고장", "장비 · 계통", "수리일"), repBody)}
${sec("문서", listOf("종류", "이름", "만료일"), docBody)}

<div class="foot">
  ${e(t("이 문서에 포함되지 않은 항목: 개인 메모 · 연락처 · 물품 위치 · 좌표 · 크루 이름 · 회비."))}<br>
  ${e(t("사진은 포함되지 않습니다. 사진은 앱에서 보실 수 있습니다."))}<br>
  ${e(t("뱃일에서 작성했습니다."))} baetnil.com
</div>
</body></html>"""
        val file = s(b, "name").ifEmpty { "boat" }.replace(Regex("[\\\\/:*?\"<>|]"), "").trim().ifEmpty { "boat" }
        return (file + "-" + sat) to html
    }
    private fun day(v: String?): String = if (v.isNullOrEmpty()) "—" else e(v.take(10))
    private fun hrs(v: Double?): String = if (v == null || !v.isFinite()) "—" else nU(Oth.jsNum(Math.round(v * 10) / 10.0), "h")
    private fun row(k: String, v: String?): String = if (v.isNullOrEmpty()) "" else "<tr><th>" + e(t(k)) + "</th><td>" + e(v) + "</td></tr>"
    private fun sec(title: String, head: List<String>, body: CharSequence): String = if (body.isNotEmpty())
        "<h2>" + e(t(title)) + "</h2><table class=\"g\"><thead><tr>" + head.joinToString("") { "<th>" + e(t(it)) + "</th>" } + "</tr></thead><tbody>" + body + "</tbody></table>"
        else "<h2>" + e(t(title)) + "</h2><p class=\"none\">" + e(t("기록이 없습니다.")) + "</p>"

    // ══ 내 승선 이력 ══
    data class CrewRow(val date: String, val boat: String, val type: String, val loa: String, val from: String, val to: String,
                    val nm: Double, val hours: Double, val skipper: Boolean, val night: Boolean, val title: String)
    // 옛 voyNight — 출항이나 입항이 20시 뒤이거나 05시 앞이면 야간으로 본다 (어림 — 종이 아래에 그렇게 적는다)
    private fun night(v: JsonObject): Boolean {
        fun n(x: String?): Boolean { val m = Regex("^(\\d{1,2}):(\\d{2})").find(x ?: "") ?: return false; val h = m.groupValues[1].toInt(); return h >= 20 || h < 5 }
        return n(v.s("timeOut")) || n(v.s("timeIn"))
    }
    // 옛 crewVoys — 내가 든 배를 다 훑는다 (배마다 이 기기에 있는 항해일지)
    suspend fun crewVoys(uid: String): List<CrewRow> {
        val out = ArrayList<CrewRow>()
        for (b in Store.boats.first()) {
            val mem = b["members"] as? JsonObject ?: continue
            if (!mem.containsKey(uid)) continue
            val bid = b.s("id") ?: continue
            for (v in runCatching { Store.allRecs(bid, "voyage") }.getOrDefault(emptyList())) {
                if (Ride.isPlan(v) || v.s("date").isNullOrEmpty()) continue
                val crew = PlanNoti.crewIds(v)
                val sk = PlanNoti.skipper(v, b)
                // ★ 골라 준 적이 없는 옛 항해는 **선장만** 센다 — 안 그러면 명부의 모두가 안 탄 항해까지 탄다
                val rode = if (crew.isNotEmpty()) uid in crew else sk == uid
                if (!rode) continue
                val h = Logic.pf(v, "hours")
                out.add(CrewRow(v.s("date")!!.take(10), b.s("name") ?: "", Store.BOAT_TYPES[b.s("type")] ?: "",
                    ((b["spec"] as? JsonObject)?.get("loa") as? JsonPrimitive)?.contentOrNull ?: "",
                    v.s("from") ?: "", v.s("to") ?: "", Oth.voyNmNum(v), if (h != null && h.isFinite()) h else 0.0,
                    sk == uid, night(v), v.s("title") ?: ""))
            }
        }
        return out.sortedByDescending { it.date }
    }
    fun meName(): String = Auth.user()?.let { u -> u.displayName?.ifEmpty { null } ?: u.email?.ifEmpty { null } } ?: t("이름 미등록")

    fun crewHtml(rows: List<CrewRow>): Pair<String, String> {
        val name = meName()
        val days = rows.map { it.date }.filter { it.isNotEmpty() }.toSet().size
        val boats = rows.map { it.boat }.filter { it.isNotEmpty() }.toSet().size
        val nm = rows.sumOf { it.nm }; val hours = rows.sumOf { it.hours }
        val skipper = rows.count { it.skipper }; val nightN = rows.count { it.night }; val long = rows.count { it.nm >= 60 }
        fun r1(n: Double) = Oth.jsNum(Math.round(n * 10) / 10.0)
        val body = rows.joinToString("") { r -> """<tr>
      <td>${e(r.date)}</td>
      <td><b>${e(r.boat)}</b>${if (r.type.isNotEmpty()) "<div class=\"sub\">" + e(t(r.type)) + (if (r.loa.isNotEmpty()) " · " + e(nU(r.loa, "m", true)) else "") + "</div>" else ""}</td>
      <td>${e(listOf(r.from, r.to).filter { it.isNotEmpty() }.joinToString(" → ").ifEmpty { r.title.ifEmpty { "—" } })}</td>
      <td>${if (r.nm > 0) e(r1(r.nm)) else "—"}</td>
      <td>${if (r.hours > 0) e(Logic.durText(r.hours).ifEmpty { r1(r.hours) }) else "—"}</td>
      <td>${e(if (r.skipper) t("선장") else t("크루"))}</td>
      <td>${if (r.night) "●" else ""}</td></tr>""" }
        val at = java.time.Instant.now().toString().take(10)    // 옛 앱 new Date().toISOString().slice(0,10)
        val html = """<!doctype html><html lang="${e(lang())}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${e(name)} — ${e(t("내 승선 이력"))}</title>
<style>
  *{box-sizing:border-box}
  body{margin:0;padding:26px 22px 60px;max-width:900px;margin:0 auto;background:#fff;color:#16202b;
    font:14px/1.65 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,"Noto Sans KR",sans-serif}
  h1{font-size:23px;margin:0 0 2px;letter-spacing:-.01em}
  .meta{color:#5b6b7c;font-size:12.5px;margin:0 0 18px}
  h2{font-size:15px;margin:30px 0 8px;padding-bottom:6px;border-bottom:2px solid #16202b}
  table{border-collapse:collapse;width:100%;font-size:13px}
  table.g th{background:#f1f4f7;text-align:left;font-weight:700;font-size:12px;
    padding:7px 9px;border:1px solid #d6dde5;white-space:nowrap}
  table.g td{padding:7px 9px;border:1px solid #d6dde5;vertical-align:top}
  table.g tbody tr:nth-child(even){background:#fafbfc}
  .sub{color:#5b6b7c;font-size:11.5px;margin-top:2px}
  .none{color:#7b8794;font-size:13px;margin:4px 0 0}
  .sum{display:flex;flex-wrap:wrap;gap:10px;margin:14px 0 0}
  .sum div{flex:1 1 120px;border:1px solid #d6dde5;border-radius:9px;padding:10px 12px}
  .sum b{display:block;font-size:19px;letter-spacing:-.01em}
  .sum span{color:#5b6b7c;font-size:11.5px}
  .foot{margin-top:34px;padding-top:12px;border-top:1px solid #d6dde5;
    color:#5b6b7c;font-size:11.5px;line-height:1.7}
  @media print{ body{padding:0;max-width:none} h2{break-after:avoid}
    tr{break-inside:avoid} .noprint{display:none} }
  .noprint{margin:0 0 20px}
  .noprint button{font:inherit;font-weight:700;padding:10px 16px;border-radius:9px;
    border:1px solid #16202b;background:#16202b;color:#fff;cursor:pointer}
</style></head><body>
<div class="noprint"><button onclick="window.print()">${e(t("인쇄 · PDF로 저장"))}</button></div>
<h1>${e(name)}</h1>
<div class="meta">${e(t("내 승선 이력"))} · ${e(t("작성일"))} ${e(at)}</div>
<div class="sum">
  <div><b>$days</b><span>${e(t("항해 일수"))}</span></div>
  <div><b>${e(Math.round(nm).toString())}</b><span>${e(t("총 항해거리 NM"))}</span></div>
  <div><b>${e(Logic.durText(hours).ifEmpty { "0" })}</b><span>${e(t("총 항해 시간"))}</span></div>
  <div><b>$boats</b><span>${e(t("승선한 배"))}</span></div>
  <div><b>$skipper</b><span>${e(t("선장으로 승선한 항해"))}</span></div>
  <div><b>$nightN</b><span>${e(t("야간 항해"))}</span></div>
  <div><b>$long</b><span>${e(t("60해리 넘는 항해"))}</span></div>
</div>
<h2>${e(t("항해"))}</h2>
${if (body.isNotEmpty()) "<table class=\"g\"><thead><tr>" + listOf("날짜", "배", "구간", "거리 NM", "시간", "역할", "야간").joinToString("") { "<th>" + e(t(it)) + "</th>" } + "</tr></thead><tbody>" + body + "</tbody></table>"
   else "<p class=\"none\">" + e(t("기록이 없습니다.")) + "</p>"}
<div class="foot">
  ${e(t("이 기록은 본인이 직접 입력한 것이 아닙니다. 배의 항해일지에서 그대로 가져온 것이며, 「함께 탄 사람」은 각 배에서 선택한 것입니다."))}<br>
  ${e(t("야간 항해는 출항 또는 입항 시각이 20시 이후이거나 05시 이전인 항해로 추정한 것입니다. 일출·일몰 시각으로 계산한 것이 아닙니다."))}<br>
  ${e(t("자격 심사에 제출하실 때는 그 기관이 정한 서식을 함께 확인해 주세요."))}<br>
  ${e(t("뱃일에서 작성했습니다."))} baetnil.com
</div>
</body></html>"""
        val file = name.replace(Regex("[\\\\/:*?\"<>|]"), "").trim().ifEmpty { "crew" }
        return (file + "-" + at) to html
    }
    // 옛 paperInApp — 창 안에서는 종이의 [인쇄] 단추를 감춘다 (앱 안 웹뷰는 인쇄가 안 먹는다). 저장하는 파일에는 그대로 둔다
    fun inApp(html: String): String {
        val hide = "<style>.noprint{display:none!important}</style>"
        return if (html.contains("</head>")) html.replaceFirst("</head>", "$hide</head>") else hide + html
    }
}
