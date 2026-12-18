import Foundation

// ══════════════════════════════════════════════════════════════════════
// ★★★ 배 이력서 (옛 앱 4.121 cvData · cvHtml) · 내 승선 이력 (4.126 crewVoys · crewSum · crewCvHtml). 안드로이드 Paper.kt 와 같다.
//   ★ 이력서는 **남에게 주는 종이**다. 개인 메모 · 연락처 · 물품 위치 · 좌표 · 크루 이름 · 회비는 안 담고, 맨 아래에 글로 밝힌다.
//   ★ 승선 이력의 줄들은 크루가 적은 것이 아니다. **배가 적은 것**이다 (항해일지의 「함께 탄 사람」).
//   글은 옛 앱 HTML 을 한 글자도 바꾸지 않고 옮겼다 (꼴 · 칸 · 차례 · 안내 글 그대로).
@MainActor
enum Paper {
    private static func t(_ k: String) -> String { I18n.t(k) }
    private static func e(_ s: String?) -> String {
        var x = s ?? ""
        x = x.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        x = x.replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
        return x.replacingOccurrences(of: "'", with: "&#39;")
    }
    private static func lang() -> String { I18n.lang() }
    private static func r1(_ n: Double) -> Double { (n * 10).rounded() / 10 }
    // 옛 fmtNum — 소수 한 자리, 러시아어는 1 234,5
    static func fmtNum(_ n: Double) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.maximumFractionDigits = 1
        f.locale = Locale(identifier: lang() == "ru" ? "ru_RU" : "ko_KR")
        return f.string(from: NSNumber(value: r1(n))) ?? Oth.jsNum(r1(n))
    }
    // 옛 nU(v, u, sp) — 종이는 붙임 공백(\u{00a0})
    private static func nU(_ v: String, _ u: String, _ sp: Bool = false) -> String {
        let wide = sp || u == "L" || u == "L/h" || lang() == "ru" || lang() == "en"
        return Oth.decL(v) + (wide ? "\u{00a0}" : "") + Oth.uSym(u)
    }
    private static func numU(_ n: String, _ u: String) -> String { n + ((lang() == "ru" || lang() == "en") ? " " : "") + u }
    private static let UNIT_LABEL = ["d": "일", "w": "주", "m": "개월"]
    private static func keyShow(_ v: String?) -> String { let s = (v ?? "").trimmingCharacters(in: .whitespaces); return s.isEmpty ? "" : t(s) }
    private static func s(_ o: J?, _ k: String) -> String { o?.s(k) ?? "" }
    private static func pf(_ o: J?, _ k: String) -> Double? { Logic.pf(o, k) }
    private static func cmp(_ a: String, _ b: String) -> Bool { a.compare(b, locale: Locale(identifier: "ko")) == .orderedAscending }

    // 옛 boatSpec — 글자 칸(엔진)은 그대로, 숫자 칸은 0 보다 크면 그 값, 아니면 def(교량 안전여유 1.0) 또는 0
    private static func boatSpec(_ b: J?, _ k: String) -> String {
        let v = (b?.o["spec"] as? [String: Any])?[k]
        if k == "engine" { return v.map { Val.str($0) } ?? "" }
        let raw = v.map { Val.str($0) }?.trimmingCharacters(in: .whitespaces) ?? ""
        let num = Double(String(raw.prefix { "0123456789.-+eE".contains($0) }))
        if let n = num, n.isFinite, n > 0 { return Oth.jsNum(n) }
        return k == "margin" ? "1" : "0"
    }
    private static func specOn(_ v: String) -> Bool { !v.isEmpty && v != "0" }

    private static func day(_ v: String?) -> String { guard let v, !v.isEmpty else { return "—" }; return e(String(v.prefix(10))) }
    private static func hrs(_ v: Double?) -> String { guard let v, v.isFinite else { return "—" }; return nU(Oth.jsNum(r1(v)), "h") }
    private static func row(_ k: String, _ v: String?) -> String {
        guard let v, !v.isEmpty else { return "" }
        return "<tr><th>" + e(t(k)) + "</th><td>" + e(v) + "</td></tr>"
    }
    private static func head(_ h: [String]) -> String { h.map { "<th>" + e(t($0)) + "</th>" }.joined() }
    private static func sec(_ title: String, _ h: [String], _ body: String) -> String {
        if body.isEmpty { return "<h2>" + e(t(title)) + "</h2><p class=\"none\">" + e(t("기록이 없습니다.")) + "</p>" }
        return ["<h2>", e(t(title)), "</h2><table class=\"g\"><thead><tr>", head(h), "</tr></thead><tbody>", body, "</tbody></table>"].joined()
    }
    private static func fileName(_ s: String, _ def: String) -> String {
        let bad = CharacterSet(charactersIn: "\\/:*?\"<>|")
        let x = String(s.unicodeScalars.filter { !bad.contains($0) }).trimmingCharacters(in: .whitespaces)
        return x.isEmpty ? def : x
    }

    // ── 옛 cvData + cvHtml
    static func cvHtml(_ boatId: String) -> (String, String) {
        let st = Store.shared
        let b = st.boatDoc(boatId)
        let maint = st.allRecs(boatId, "maint"); let repair = st.allRecs(boatId, "repair")
        let voy = st.allRecs(boatId, "voyage"); let runs = st.allRecs(boatId, "runs"); let vdocs = st.allRecs(boatId, "vdocs")
        let d = Gear.Db(maint: maint, repair: repair)
        let eh = Logic.engineHours(Logic.VR(voy: voy, runs: runs))
        func sysIdx(_ g: J) -> Int { Gear.SYS.firstIndex(of: Gear.sysOf(g)) ?? 99 }
        let gear = Gear.gearRows(d).sorted { a, c in
            let x = sysIdx(a), y = sysIdx(c)
            if x != y { return x < y }
            return cmp(Gear.label(a), Gear.label(c))
        }
        let sat = Talk.today()
        var sysCnt: [String: [Int]] = [:]; var sysOrder: [String] = []; var sysLast: [String: String] = [:]
        func put(_ k0: String?, _ f: (inout [Int]) -> Void) {
            let k = (k0 ?? "").isEmpty ? t("기타") : (k0 ?? "")
            if sysCnt[k] == nil { sysCnt[k] = [0, 0, 0, 0]; sysOrder.append(k) }
            f(&sysCnt[k]!)
        }
        // ── 장비
        var gearBody = ""
        for g in gear {
            let past = Gear.past(d, g)
            gearBody += "<tr>\n      <td>" + e(t(Gear.sysOf(g))) + "</td><td><b>" + e(Gear.label(g)) + "</b>"
            if !past.isEmpty {
                let ps = past.map { p -> String in
                    let mo = s(p, "model").isEmpty ? "" : " " + s(p, "model")
                    let si = s(p, "since").isEmpty ? "" : " (" + s(p, "since") + ")"
                    return e(Gear.label(p) + mo + si)
                }
                gearBody += "<div class=\"sub\">" + e(t("교체 전")) + ": " + ps.joined(separator: " ← ") + "</div>"
            }
            let mk = s(g, "maker").isEmpty ? "—" : s(g, "maker")
            let md = s(g, "model").isEmpty ? "—" : s(g, "model")
            let sn = s(g, "sn").isEmpty ? "—" : s(g, "sn")
            gearBody += ["</td>\n      <td>", e(mk), "</td><td>", e(md), "</td>\n      <td>", e(sn), "</td><td>", day(s(g, "since")), "</td></tr>"].joined()
            put(Gear.sysOf(g)) { $0[0] += 1 }
        }
        // ── 정기점검
        let mt = Gear.maintRows(d).sorted { a, c in
            if s(a, "grp") != s(c, "grp") { return cmp(s(a, "grp"), s(c, "grp")) }
            return cmp(s(a, "name"), s(c, "name"))
        }
        var maintBody = ""
        for m in mt {
            var cyc = ""
            if Logic.mHasMonths(m) {
                let unit = s(m, "unit").isEmpty ? "m" : s(m, "unit")
                cyc = numU(Oth.jsNum(pf(m, "months") ?? 0), t(UNIT_LABEL[unit] ?? ""))
            } else if let h = pf(m, "hrs"), h > 0 {
                cyc = " · " + I18n.tsub("엔진 {n}시간", ["n": Oth.jsNum(h)])
            }
            let hist = m.arr("history").compactMap { $0 as? [String: Any] }.map { J(o: $0) }
            let histTxt = hist.isEmpty ? "—" : hist.map { h -> String in
                guard let hh = pf(h, "h") else { return day(s(h, "date")) }
                return day(s(h, "date")) + " (" + hrs(hh) + ")"
            }.joined(separator: "<br>")
            maintBody += "<tr>\n      <td>" + e(keyShow(s(m, "grp").isEmpty ? "기타" : s(m, "grp"))) + "</td><td><b>" + e(s(m, "name")) + "</b></td><td>"
            maintBody += e(cyc.isEmpty ? "—" : cyc) + "</td>\n      <td>" + day(s(m, "lastDate")) + "</td><td>" + hrs(pf(m, "lastH")) + "</td>\n      <td>"
            maintBody += histTxt + "</td></tr>"
        }
        // ── 정비수첩
        let ml = Gear.mlogRows(d).sorted { s($0, "date") > s($1, "date") }
        var mlogBody = ""
        for x in ml {
            let g = Gear.gearOf(d, s(x, "gearId"))
            let sys = g != nil ? Gear.sysOf(g) : keyShow(s(x, "grp"))
            let steps = Gear.howSteps(x).count
            mlogBody += "<tr>\n      <td>" + day(s(x, "date")) + "</td><td><b>" + e(Gear.mlogTitle(d, x)) + "</b>"
            if steps > 0 { mlogBody += "<div class=\"sub\">" + e(I18n.tsub("절차 {n}단계", ["n": steps])) + "</div>" }
            var cost = "—"
            if let c = pf(x, "cost"), c > 0 { cost = e(fmtNum(c) + s(x, "cur")) }
            let gl = g != nil ? Gear.label(g) : "—"
            let used = s(x, "used").isEmpty ? "—" : s(x, "used")
            mlogBody += ["</td>\n      <td>", e(gl), "</td><td>", hrs(pf(x, "work")), "</td>\n      <td>", cost, "</td>\n      <td>", e(used), "</td></tr>"].joined()
            put(sys) { $0[1] += 1 }
            let k = sys.isEmpty ? t("기타") : sys
            let dt = s(x, "date")
            if !dt.isEmpty && dt > (sysLast[k] ?? "") { sysLast[k] = dt }
        }
        // ── 수리
        let rp = repair.sorted { s($0, "created") > s($1, "created") }
        var repBody = ""
        for r in rp {
            let g = Gear.gearOf(d, s(r, "gearId"))
            let grp = keyShow(s(r, "grp").isEmpty ? "기타" : s(r, "grp"))
            let stat = s(r, "status").isEmpty ? "open" : s(r, "status")
            let gl = g != nil ? Gear.label(g) : grp
            let done = stat == "done" ? day(s(r, "doneDate")) : e(t("미해결"))
            repBody += ["<tr>\n      <td>", day(s(r, "created")), "</td><td><b>", e(s(r, "title")), "</b></td><td>", e(gl), "</td>\n      <td>", done, "</td></tr>"].joined()
            put(g != nil ? Gear.sysOf(g) : grp) { $0[2] += 1; if stat != "done" { $0[3] += 1 } }
        }
        // ── 항해
        let vs = voy.filter { !Ride.isPlan($0) && !s($0, "date").isEmpty }
        let dates = vs.map { s($0, "date") }.sorted()
        let vNm = vs.reduce(0.0) { $0 + Oth.voyNmNum($1) }
        // ── 문서
        var docBody = ""
        for x in vdocs {
            let kind = s(x, "dkind").isEmpty ? "—" : t(s(x, "dkind"))
            docBody += ["<tr>\n      <td>", e(kind), "</td><td><b>", e(s(x, "title")), "</b></td><td>", day(s(x, "expiry")), "</td></tr>"].joined()
        }
        // ── 제원 (위 표에 이미 있는 넷은 빼고) — ★ 옛 앱 그대로: 숫자 칸은 0 이라도 글자 "0" 이라 빈칸이 아니다
        var specBody = ""
        for (k, label, unit) in Oth.SPEC {
            if ["loa", "draft", "engine", "fuelTank"].contains(k) { continue }
            let v = boatSpec(b, k)
            if v.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            specBody += row(label, v + (unit.isEmpty ? "" : " " + unit))
        }
        // ── 계통별 요약
        var sysBody = ""
        for k in sysOrder {
            let o = sysCnt[k] ?? [0, 0, 0, 0]
            var rep = "—"
            if o[2] > 0 { rep = String(o[2]) + (o[3] > 0 ? " (" + t("미해결") + " " + String(o[3]) + ")" : "") }
            let c0 = o[0] > 0 ? String(o[0]) : "—"
            let c1 = o[1] > 0 ? String(o[1]) : "—"
            sysBody += ["<tr><td><b>", e(t(k)), "</b></td><td>", c0, "</td><td>", c1, "</td>\n      <td>", rep, "</td>\n      <td>", day(sysLast[k]), "</td></tr>"].joined()
        }
        let nm0 = s(b, "name")
        let name = nm0.isEmpty ? t("(이름 없음)") : nm0
        let tyK = s(b, "type")
        let type = Store.BOAT_TYPES.first { $0.0 == tyK }.map { t($0.1) } ?? ""
        let loa = boatSpec(b, "loa"); let draft = boatSpec(b, "draft"); let fuelTank = boatSpec(b, "fuelTank")
        var table = row("선종", type) + row("제조사", s(b, "maker")) + row("모델", s(b, "model"))
        table += "\n  " + row("건조 연도", s(b, "year")) + row("전장(LOA)", specOn(loa) ? nU(loa, "m", true) : "")
        table += "\n  " + row("흘수", specOn(draft) ? nU(draft, "m", true) : "") + row("엔진", boatSpec(b, "engine"))
        table += "\n  " + row("연료 탱크", specOn(fuelTank) ? nU(fuelTank, "L") : "") + row("계류장", s(b, "port"))
        let total = Logic.durText(eh.total)
        let nmTxt = vNm > 0 ? e(fmtNum(vNm.rounded())) : "—"
        var range = ""
        if let a = dates.first, let z = dates.last {
            range = "<p class=\"none\">" + e(I18n.tsub("{a} ~ {b} 사이의 기록입니다.", ["a": String(a.prefix(10)), "b": String(z.prefix(10))])) + "</p>"
        }
        let specSec = specBody.isEmpty ? "" : "<h2>" + e(t("제원")) + "</h2><table class=\"k\">" + specBody + "</table>"
        var sysSec = ""
        if !sysBody.isEmpty {
            sysSec = "<h2>" + e(t("계통별 요약")) + "</h2><table class=\"g\"><thead><tr>" + head(["계통", "장비", "정비수첩", "수리", "마지막 정비"])
            sysSec += "</tr></thead><tbody>" + sysBody + "</tbody></table>"
        }
        var secs = sec("장비", ["계통", "이름", "제조사", "모델", "일련번호", "설치일"], gearBody) + "\n"
        secs += sec("정기점검", ["계통", "항목", "주기", "마지막 실시일", "당시 엔진 시간", "이전 이력"], maintBody) + "\n"
        secs += sec("정비수첩", ["날짜", "작업 내용", "장비", "소요 시간", "비용", "사용 부품"], mlogBody) + "\n"
        secs += sec("수리", ["발생일", "고장", "장비 · 계통", "수리일"], repBody) + "\n"
        secs += sec("문서", ["종류", "이름", "만료일"], docBody)
        let html = """
<!doctype html><html lang="\(e(lang()))"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>\(e(name)) — \(e(t("배 이력서")))</title>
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
<div class="noprint"><button onclick="window.print()">\(e(t("인쇄 · PDF로 저장")))</button></div>
<h1>\(e(name))</h1>
<div class="meta">\(e(t("배 이력서"))) · \(e(t("작성일"))) \(day(sat))</div>

<h2>\(e(t("배")))</h2>
<table class="k">
  \(table)
</table>
<div class="sum">
  <div><b>\(e(total.isEmpty ? "0" : total))</b><span>\(e(t("총 엔진 가동시간")))</span></div>
  <div><b>\(vs.count)</b><span>\(e(t("항해 횟수")))</span></div>
  <div><b>\(nmTxt)</b><span>\(e(t("총 항해거리 NM")))</span></div>
  <div><b>\(gear.count)</b><span>\(e(t("장비")))</span></div>
  <div><b>\(ml.count)</b><span>\(e(t("정비수첩")))</span></div>
</div>
\(range)

\(specSec)
\(sysSec)

\(secs)

<div class="foot">
  \(e(t("이 문서에 포함되지 않은 항목: 개인 메모 · 연락처 · 물품 위치 · 좌표 · 크루 이름 · 회비.")))<br>
  \(e(t("사진은 포함되지 않습니다. 사진은 앱에서 보실 수 있습니다.")))<br>
  \(e(t("뱃일에서 작성했습니다."))) baetnil.com
</div>
</body></html>
"""
        return (fileName(nm0.isEmpty ? "boat" : nm0, "boat") + "-" + sat, html)
    }

    // ══ 내 승선 이력 ══
    struct CrewRow { let date, boat, type, loa, from, to: String; let nm, hours: Double; let skipper, night: Bool; let title: String }
    // 옛 voyNight — 출항이나 입항이 20시 뒤이거나 05시 앞이면 야간 (어림 — 종이 아래에 그렇게 적는다)
    private static func night(_ v: J) -> Bool {
        func n(_ x: String?) -> Bool {
            guard let x, let r = x.range(of: "^\\d{1,2}:\\d{2}", options: .regularExpression) else { return false }
            let h = Int(x[r].split(separator: ":")[0]) ?? 0
            return h >= 20 || h < 5
        }
        return n(v.s("timeOut")) || n(v.s("timeIn"))
    }
    // 옛 crewVoys — 내가 든 배를 다 훑는다
    static func crewVoys(_ uid: String) -> [CrewRow] {
        var out: [CrewRow] = []
        let st = Store.shared
        for b in st.boats {
            guard let mem = b.o["members"] as? [String: Any], mem[uid] != nil, let bid = b.s("id") else { continue }
            for v in st.allRecs(bid, "voyage") {
                if Ride.isPlan(v) || (v.s("date") ?? "").isEmpty { continue }
                let crew = PlanNoti.crewIds(v)
                let sk = PlanNoti.skipper(v, b)
                // ★ 골라 준 적이 없는 옛 항해는 **선장만** 센다 — 안 그러면 명부의 모두가 안 탄 항해까지 탄다
                let rode = crew.isEmpty ? sk == uid : crew.contains(uid)
                if !rode { continue }
                let h = Logic.pf(v, "hours")
                let ty = Store.BOAT_TYPES.first { $0.0 == (b.s("type") ?? "") }?.1 ?? ""
                let loa = ((b.o["spec"] as? [String: Any])?["loa"]).map { Val.str($0) } ?? ""
                out.append(CrewRow(date: String((v.s("date") ?? "").prefix(10)), boat: b.s("name") ?? "", type: ty, loa: loa,
                    from: v.s("from") ?? "", to: v.s("to") ?? "", nm: Oth.voyNmNum(v), hours: (h?.isFinite == true) ? h! : 0,
                    skipper: sk == uid, night: night(v), title: v.s("title") ?? ""))
            }
        }
        return out.sorted { $0.date > $1.date }
    }
    static func meName() -> String {
        if let u = Login.user {
            if let n = u.displayName, !n.isEmpty { return n }
            if let m = u.email, !m.isEmpty { return m }
        }
        return t("이름 미등록")
    }
    static func crewHtml(_ rows: [CrewRow]) -> (String, String) {
        let name = meName()
        let days = Set(rows.map { $0.date }.filter { !$0.isEmpty }).count
        let boats = Set(rows.map { $0.boat }.filter { !$0.isEmpty }).count
        let nm = rows.reduce(0.0) { $0 + $1.nm }; let hours = rows.reduce(0.0) { $0 + $1.hours }
        let skipper = rows.filter { $0.skipper }.count; let nightN = rows.filter { $0.night }.count
        let long = rows.filter { $0.nm >= 60 }.count
        var body = ""
        for r in rows {
            var sub = ""
            if !r.type.isEmpty {
                sub = "<div class=\"sub\">" + e(t(r.type))
                if !r.loa.isEmpty { sub += " · " + e(nU(r.loa, "m", true)) }
                sub += "</div>"
            }
            let leg = [r.from, r.to].filter { !$0.isEmpty }.joined(separator: " → ")
            let where0 = leg.isEmpty ? (r.title.isEmpty ? "—" : r.title) : leg
            let nmT = r.nm > 0 ? e(Oth.jsNum(r1(r.nm))) : "—"
            let dt = Logic.durText(r.hours)
            let hT = r.hours > 0 ? e(dt.isEmpty ? Oth.jsNum(r1(r.hours)) : dt) : "—"
            body += ["<tr>\n      <td>", e(r.date), "</td>\n      <td><b>", e(r.boat), "</b>", sub, "</td>\n      <td>", e(where0), "</td>\n"].joined()
            body += ["      <td>", nmT, "</td>\n      <td>", hT, "</td>\n      <td>", e(r.skipper ? t("선장") : t("크루")), "</td>\n"].joined()
            body += "      <td>" + (r.night ? "●" : "") + "</td></tr>"
        }
        let at = String(ISO8601DateFormatter().string(from: Date()).prefix(10))   // 옛 앱 new Date().toISOString().slice(0,10)
        let hTot = Logic.durText(hours)
        var list = "<p class=\"none\">" + e(t("기록이 없습니다.")) + "</p>"
        if !body.isEmpty { list = "<table class=\"g\"><thead><tr>" + head(["날짜", "배", "구간", "거리 NM", "시간", "역할", "야간"]) + "</tr></thead><tbody>" + body + "</tbody></table>" }
        let html = """
<!doctype html><html lang="\(e(lang()))"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>\(e(name)) — \(e(t("내 승선 이력")))</title>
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
<div class="noprint"><button onclick="window.print()">\(e(t("인쇄 · PDF로 저장")))</button></div>
<h1>\(e(name))</h1>
<div class="meta">\(e(t("내 승선 이력"))) · \(e(t("작성일"))) \(e(at))</div>
<div class="sum">
  <div><b>\(days)</b><span>\(e(t("항해 일수")))</span></div>
  <div><b>\(e(String(Int(nm.rounded()))))</b><span>\(e(t("총 항해거리 NM")))</span></div>
  <div><b>\(e(hTot.isEmpty ? "0" : hTot))</b><span>\(e(t("총 항해 시간")))</span></div>
  <div><b>\(boats)</b><span>\(e(t("승선한 배")))</span></div>
  <div><b>\(skipper)</b><span>\(e(t("선장으로 승선한 항해")))</span></div>
  <div><b>\(nightN)</b><span>\(e(t("야간 항해")))</span></div>
  <div><b>\(long)</b><span>\(e(t("60해리 넘는 항해")))</span></div>
</div>
<h2>\(e(t("항해")))</h2>
\(list)
<div class="foot">
  \(e(t("이 기록은 본인이 직접 입력한 것이 아닙니다. 배의 항해일지에서 그대로 가져온 것이며, 「함께 탄 사람」은 각 배에서 선택한 것입니다.")))<br>
  \(e(t("야간 항해는 출항 또는 입항 시각이 20시 이후이거나 05시 이전인 항해로 추정한 것입니다. 일출·일몰 시각으로 계산한 것이 아닙니다.")))<br>
  \(e(t("자격 심사에 제출하실 때는 그 기관이 정한 서식을 함께 확인해 주세요.")))<br>
  \(e(t("뱃일에서 작성했습니다."))) baetnil.com
</div>
</body></html>
"""
        return (fileName(name, "crew") + "-" + at, html)
    }
    // 옛 paperInApp — 창 안에서는 종이의 [인쇄] 단추를 감춘다. 저장하는 파일에는 그대로 둔다
    static func inApp(_ html: String) -> String {
        let hide = "<style>.noprint{display:none!important}</style>"
        guard let r = html.range(of: "</head>") else { return hide + html }
        return html.replacingCharacters(in: r, with: hide + "</head>")
    }
}
