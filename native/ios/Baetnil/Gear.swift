import Foundation
import Combine

// ★ 장비 · 정비수첩 · 정기점검 · 수리 · 리뷰 · 부품을 잇는 셈 — 옛 앱 그대로 옮겼다. 안드로이드 Gear.kt 와 같다.
//   gearRows · gearAll · gearPast · gearSpan · gearHist · mlogRows · mlogFor* · mlogNew · mlogTitle · gearOf · gearMaint ·
//   gearRepair · gearParts · gearNew · gearName · gearLabel · gearSysOf · gearSub · gearCounts · gearState · gearSysFor ·
//   gearNorm · gearWords · gearTieTitle · gearTieSub · gearGuess · gearFindRows · howSteps · howHardText · curNow · curOf ·
//   gearMakeFor · gearReplace · gearSetSys.
//   옛 앱은 한 배열(maint)에 정기점검 · 장비(typ 'gear') · 정비수첩(typ 'log')을 같이 담았다. 여기도 같은 칸(maint)이다.
enum Gear {
    // 지금 배의 기록 한 벌 — 화면 어디서나 서로를 찾는다 (GearHub 가 채운다)
    struct Db: @unchecked Sendable {
        var maint: [J] = []; var repair: [J] = []; var reviews: [J] = []; var items: [J] = []; var lockers: [J] = []
    }
    // 목록 줄 글자처럼 화면 밖(격리되지 않은 셈)에서 읽는 사본 — GearHub 가 바꾼다
    nonisolated(unsafe) static var snap = Db()

    // 옛 앱 GEAR_SYS · GEAR_KINDS · GEAR_MAKERS · GRP_GEAR_SYS
    static let SYS = ["선체·의장","추진","조타","연료","전기","항해장비","돛·삭구","갑판장비","계류·묘박","배관·위생","주거설비","안전장비"]
    static let KINDS: [String: [String]] = [
        "선체·의장": ["방오도료","아연","젤코트","창·해치","선체 관통구","스루헐"],
        "추진": ["엔진","변속기","프로펠러","추진축","스턴튜브 씰","해수펌프","임펠러","열교환기","알터네이터","스타터","엔진 마운트"],
        "조타": ["타","타축","조타기","오토파일럿 구동부","비상 틸러"],
        "연료": ["연료탱크","연료필터","리프트펌프","인젝터","연료호스"],
        "전기": ["시동배터리","하우스배터리","충전기","인버터","태양광","풍력발전기","배터리 모니터","분전반","항해등"],
        "항해장비": ["플로터","레이더","AIS","VHF","오토파일럿","풍향풍속계","측심기","속도계","나침의"],
        "돛·삭구": ["메인세일","제노아","스핀네이커","퍼링","붐","붐뱅","스탠딩 리깅","러닝 리깅","마스트"],
        "갑판장비": ["윈치","클러치","트래블러","블록","데크 하드웨어","비미니·닷지"],
        "계류·묘박": ["앵커","앵커체인","윈들러스","계류줄","펜더","클리트"],
        "배관·위생": ["빌지펌프","청수펌프","온수기","마린토일렛","홀딩탱크","씨콕","호스","청수탱크"],
        "주거설비": ["냉장고","가스레인지","히터","에어컨","조명"],
        "안전장비": ["라이프래프트","구명조끼","소화기","조명탄","EPIRB","자동팽창식 구명환","빌지 알람"]]
    static let MAKERS = ["Yanmar","Volvo Penta","Nanni","Beta Marine","Vetus","Quick",
        "Raymarine","Garmin","B&G","Simrad","Furuno","Lowrance","ICOM","Standard Horizon",
        "Lewmar","Harken","Andersen","Antal","Selden","Facnor","Profurl",
        "Jabsco","Johnson Pump","Rule","Whale","Racor","Separ","Mann+Hummel",
        "Victron","Mastervolt","Balmar","Sterling","Webasto","Eberspächer","Isotherm","Waeco",
        "Volvo","Bukh","Sole Diesel","Ultraflex","Vetus Maxwell","Muir","기타"]
    private static let GRP_GEAR_SYS: [String: [String]] = ["엔진": ["추진","연료"], "전기": ["전기"], "선체·수중": ["선체·의장","조타","배관·위생"],
        "리깅·세일": ["돛·삭구","갑판장비"], "안전장비": ["안전장비"]]
    static let HOW_MAX = 25            // 민카라와 같은 25단계
    static let TIE_LBL = ["repair": "수리", "maint": "정기점검", "mlog": "정비수첩", "review": "리뷰", "part": "부품"]

    private static func str(_ o: J?, _ k: String) -> String { o?.s(k) ?? "" }
    private static func nz(_ s: String?) -> String? { let x = s ?? ""; return x.isEmpty ? nil : x }
    private static func trim(_ s: String?) -> String { (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    // 옛 앱 !!x — 빈 글자 · 0 · false · null 이면 아니다
    private static func truthy(_ o: J?, _ k: String) -> Bool {
        guard let v = o?.o[k], !(v is NSNull) else { return false }
        if let s = v as? String { return !s.isEmpty }
        if let n = v as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue }
            return n.doubleValue != 0
        }
        return true
    }
    static func gid(_ x: J) -> String { str(x, "gearId") }

    static func isGear(_ x: J) -> Bool { x.s("typ") == "gear" }
    static func isMlog(_ x: J) -> Bool { x.s("typ") == "log" }
    static func isRetired(_ g: J?) -> Bool { truthy(g, "retired") }
    static func gearAll(_ d: Db) -> [J] { d.maint.filter(isGear) }
    static func gearRows(_ d: Db) -> [J] { gearAll(d).filter { !isRetired($0) } }        // 지금 달려 있는 것만
    static func maintRows(_ d: Db) -> [J] { d.maint.filter { !isGear($0) && !isMlog($0) } }
    static func mlogRows(_ d: Db) -> [J] { d.maint.filter(isMlog) }
    static func gearOf(_ d: Db, _ id: String?) -> J? { guard let id, !id.isEmpty else { return nil }; return gearAll(d).first { $0.s("id") == id } }
    static func maintOf(_ d: Db, _ id: String?) -> J? { guard let id, !id.isEmpty else { return nil }; return maintRows(d).first { $0.s("id") == id } }
    static func repairOf(_ d: Db, _ id: String?) -> J? { guard let id, !id.isEmpty else { return nil }; return d.repair.first { $0.s("id") == id } }
    static func gearMaint(_ d: Db, _ id: String) -> [J] { maintRows(d).filter { gid($0) == id } }
    static func gearRepair(_ d: Db, _ id: String) -> [J] { d.repair.filter { gid($0) == id } }
    static func gearParts(_ d: Db, _ id: String) -> [J] { d.items.filter { gid($0) == id } }
    static func mlogForGear(_ d: Db, _ id: String) -> [J] { mlogRows(d).filter { gid($0) == id } }
    static func mlogForItem(_ d: Db, _ id: String) -> [J] { mlogRows(d).filter { str($0, "maintId") == id } }
    static func mlogForRepair(_ d: Db, _ id: String) -> [J] { mlogRows(d).filter { str($0, "repairId") == id } }
    static func rvForGear(_ d: Db, _ id: String) -> [J] { d.reviews.filter { gid($0) == id } }

    // 옛 앱 gearName · gearLabel · gearSysOf · gearSub
    static func name(_ g: J?) -> String { ["name", "kind", "model", "maker"].compactMap { nz(trim(g?.s($0))) }.first ?? "" }
    static func label(_ g: J?) -> String { let n = name(g); return n.isEmpty ? I18n.t("(이름 없음)") : n }
    static func sysOf(_ g: J?) -> String { if let s = g?.s("sys"), SYS.contains(s) { return s }; return "기타" }
    static func sub(_ g: J) -> String {
        [nz(g.s("maker")), nz(g.s("model")), nz(g.s("sn")).map { "S/N " + $0 }, nz(g.s("since")).map { I18n.tsub("{d} 설치", ["d": $0]) }]
            .compactMap { $0 }.joined(separator: " · ")
    }
    static func sysFor(_ grp: String) -> [String] { SYS.contains(grp) ? [grp] : (GRP_GEAR_SYS[grp] ?? []) }

    struct St { let k: String; let label: String }
    // 옛 앱 gearState — 고장이 먼저, 그다음 기한 지남, 임박
    static func state(_ d: Db, _ id: String, _ vr: Logic.VR) -> St {
        var late = 0, soon = 0
        for m in gearMaint(d, id) {
            if let x = Logic.mStatus(m, vr).days {
                if x < 0 { late += 1 } else if x <= Logic.soonDays(m) { soon += 1 }
            }
        }
        let open = gearRepair(d, id).filter { $0.s("status") != "done" }.count
        if open > 0 { return St(k: "late", label: I18n.tsub("고장 {n}", ["n": open])) }
        if late > 0 { return St(k: "late", label: I18n.tsub("기한 지남 {n}", ["n": late])) }
        if soon > 0 { return St(k: "soon", label: I18n.tsub("임박 {n}", ["n": soon])) }
        return St(k: "none", label: "")
    }
    // 옛 앱 renderGear 의 둘째 줄 — 제조사 · 모델 … · 정기점검 {n} · 정비수첩 {n} · 수리 {n} · 부품 {n} · 핀 · 사진 {n}
    static func listSub(_ d: Db, _ g: J) -> String {
        let id = g.s("id") ?? ""
        var tags: [String] = []
        let nm = gearMaint(d, id).count, nl = mlogForGear(d, id).count, nr = gearRepair(d, id).count, np = gearParts(d, id).count
        if nm > 0 { tags.append(I18n.tsub("정기점검 {n}", ["n": nm])) }
        if nl > 0 { tags.append(I18n.tsub("정비수첩 {n}", ["n": nl])) }
        if nr > 0 { tags.append(I18n.tsub("수리 {n}", ["n": nr])) }
        if np > 0 { tags.append(I18n.tsub("부품 {n}", ["n": np])) }
        if g.o["pin"] is [String: Any] { tags.append(I18n.t("핀")) }
        let ph = g.arr("photos").count
        if ph > 0 { tags.append(I18n.tsub("사진 {n}", ["n": ph])) }
        let s0 = sub(g)
        let s = s0.isEmpty ? I18n.t("제조사·모델을 입력하세요") : s0
        // 옛 renderGear — 종류는 이름 옆 .chip 으로 (둘째 줄에는 안 넣는다)
        return s + (tags.isEmpty ? "" : " · " + tags.joined(separator: " · "))
    }

    // ── 교체 이력 (옛 앱 gearPast · gearSpan · gearHist)
    static func past(_ d: Db, _ g: J) -> [J] {
        var out: [J] = []; var seen = Set<String>()
        var cur: J? = g
        while let c = cur, !str(c, "oldId").isEmpty, seen.insert(str(c, "oldId")).inserted {
            guard let prev = gearOf(d, str(c, "oldId")) else { break }
            out.append(prev); cur = prev
            if out.count > 30 { break }            // 자료가 꼬여도 영영 돌지 않는다
        }
        return out
    }
    static func span(_ d: Db, _ g: J) -> (String, String) {
        let prev = gearOf(d, str(g, "oldId"))
        let since = str(g, "since")
        let a = !since.isEmpty ? since : (prev != nil && isRetired(prev) ? str(prev, "retired") : "")
        return (a, isRetired(g) ? str(g, "retired") : "")
    }
    static func hist(_ d: Db, _ g: J, _ item: J) -> [String] {
        let (a, b) = span(d, g)
        var all: [String] = []
        if let x = nz(item.s("lastDate")) { all.append(x) }
        for h in item.arr("history") { if let x = nz((h as? [String: Any]).map { J(o: $0) }?.s("date")) { all.append(x) } }
        return Array(all.filter { x in (a.isEmpty || x >= a) && (b.isEmpty || x < b) }.sorted().reversed())
    }

    // ── 정비수첩 (옛 앱 howSteps · howHardText · mlogTitle · mlogNew)
    static func howSteps(_ x: J?) -> [J] { (x?.arr("how") ?? []).compactMap { ($0 as? [String: Any]).map { J(o: $0) } } }
    static func hardText(_ n: Int) -> String {
        let v = min(5, max(0, n))
        return v == 0 ? "" : String("★★★★★".prefix(v)) + String("☆☆☆☆☆".prefix(5 - v))
    }
    static func mlogTitle(_ d: Db, _ x: J) -> String {
        if let t = nz(trim(x.s("title"))) { return t }
        if let n = nz(maintOf(d, str(x, "maintId"))?.s("name")) { return n }
        if let n = nz(repairOf(d, str(x, "repairId"))?.s("title")) { return n }
        if let g = gearOf(d, str(x, "gearId")) { return label(g) }
        return I18n.t("(제목 없음)")
    }
    @MainActor static func mlogNew(_ seed: [String: String]) -> J {
        var o: [String: Any] = ["id": Store.newId(), "typ": "log", "date": today(), "title": "", "gearId": "", "maintId": "", "repairId": "",
                                "how": [Any](), "hard": 0, "work": "", "cost": "", "used": "", "note": "", "photos": [Any](), "pub": false]
        for (k, v) in seed { o[k] = v }
        return J(o: o)
    }
    // 옛 앱 renderMLog 의 둘째 줄 — 날짜 · {n}단계 · 걸린 시간 · 비용 · 사진 {n} (장비 · 공개 딱지는 앞에)
    static func mlogSub(_ d: Db, _ x: J) -> String {
        let n = howSteps(x).count
        let cost = str(x, "cost")
        var tags: [String] = []
        if n > 0 { tags.append(I18n.tsub("{n}단계", ["n": n])) }
        if let w = Logic.pf(x, "work"), w > 0 { tags.append(Logic.durText(w)) }
        if !cost.isEmpty {
            let v = Double(cost.filter { $0.isNumber || $0 == "." }) ?? 0
            let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale.current; f.maximumFractionDigits = 3
            tags.append((f.string(from: NSNumber(value: v)) ?? String(v)) + curOf(x))
        }
        let ph = x.arr("photos").count
        if ph > 0 { tags.append(I18n.tsub("사진 {n}", ["n": ph])) }
        // 옛 renderMLog — 장비 · 공개는 이름 옆 .chip (둘째 줄은 날짜 · 단계 · 시간 · 비용 · 사진)
        return str(x, "date") + (tags.isEmpty ? "" : " · " + tags.joined(separator: " · "))
    }
    static func mlogChips(_ d: Db, _ x: J) -> [(String, String)] {
        var out: [(String, String)] = []
        if let g = gearOf(d, str(x, "gearId")) { out.append((label(g), "")) }
        if x.o["pub"] as? Bool == true { out.append((I18n.t("공개"), "")) }
        return out
    }

    // ── 화폐 단위 (옛 앱 CUR_BY_CC · curNow · curOf)
    private static let CUR_BY_CC = ["kr": "원", "jp": "円", "ru": "₽"]
    static func curNow() -> String { curForCc(Store.ccNow()) }
    // ★ 옛 5.69 — 한국·일본·러시아 밖의 나라도 그 나라 돈 단위를 쓴다 (CLDR currencyData → 기호, cc.json 의 cur)
    private static let CC_CUR: [String: String] = {
        guard let u = Bundle.main.url(forResource: "cc", withExtension: "json", subdirectory: "i18n") ?? Bundle.main.url(forResource: "cc", withExtension: "json"),
              let d = try? Data(contentsOf: u), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return [:] }
        return (o["cur"] as? [String: String]) ?? [:]
    }()
    static func curForCc(_ cc: String?) -> String {
        let k = (cc ?? "").lowercased()
        if let v = CUR_BY_CC[k] { return v }
        guard let code = CC_CUR[k] else { return "" }
        // 옛 Intl.NumberFormat('en', { currencyDisplay:'narrowSymbol' }) — 좁은 기호($ · € …). 숫자를 빼고 기호만 남긴다
        let s = Decimal(1).formatted(.currency(code: code).presentation(.narrow).locale(Locale(identifier: "en")))
        let sym = s.filter { !"0123456789.,\u{00A0} ".contains($0) }
        return sym.isEmpty ? code : sym
    }
    static func hasCur(_ x: J) -> Bool { x.o["cur"] is String }
    static func curOf(_ x: J) -> String {
        if let c = x.o["cur"] as? String { return c.isEmpty ? "" : I18n.t(c) }
        return I18n.t("원")      // 옛 기록 (cur 칸이 아예 없다 — 여태 다 한국 기록이었다)
    }

    // ── 장비와 관련된 기록 찾기 (옛 앱 gearNorm · gearWords · gearTieTitle · gearTieSub · gearGuess · gearFindRows)
    struct Tie: Hashable {
        let kind: String; let id: String; let why: String; let word: String; let title: String; let side: String
        var key: String { kind + ":" + id }
    }
    static func norm(_ s: String?) -> String {
        let drop: Set<Character> = ["(", ")", "[", "]", "{", "}", "·", "・", ",", ".", "/", "-", "_"]
        return (s ?? "").lowercased().filter { !$0.isWhitespace && !drop.contains($0) }
    }
    private static func words(_ g: J) -> [String] {
        var out: [String] = []
        for k in ["name", "kind", "model"] { let w = norm(g.s(k)); if w.count >= 2 && !out.contains(w) { out.append(w) } }
        return out
    }
    static func lockerName(_ d: Db, _ x: J) -> String {
        let l = str(x, "locker"); if !l.isEmpty { return l }
        return d.lockers.first { $0.s("id") == str(x, "lockerId") }?.s("name") ?? ""
    }
    static func tieTitle(_ d: Db, _ kind: String, _ x: J) -> String {
        switch kind {
        case "repair": return str(x, "title")
        case "maint": return str(x, "name")
        case "mlog": return mlogTitle(d, x)
        case "review": return rvTitle(x)
        case "part": return str(x, "name")
        default: return ""
        }
    }
    static func tieSub(_ d: Db, _ kind: String, _ x: J) -> String {
        switch kind {
        case "repair": return str(x, "created")
        case "maint": return str(x, "lastDate")
        case "mlog", "review": return str(x, "date")
        case "part": let l = lockerName(d, x); return str(x, "qty") + str(x, "unit") + (l.isEmpty ? "" : " · " + l)
        default: return ""
        }
    }
    // 옛 앱 rvTitle (배 리뷰가 아닌 것) — 제조사 모델, 없으면 종류
    static func rvTitle(_ r: J) -> String {
        let s = [nz(trim(r.s("maker"))), nz(trim(r.s("model")))].compactMap { $0 }.joined(separator: " ")
        if !s.isEmpty { return s }
        if let k = nz(r.s("kind")) { return I18n.t(k) }
        return I18n.t("(제품 없음)")
    }
    static func rvStarText(_ n: Double?) -> String {
        let v = min(5, max(0, Int((n ?? 0).rounded())))
        return String(repeating: "★", count: v) + String(repeating: "☆", count: 5 - v)
    }
    private static func tieSets(_ d: Db) -> [(String, [J])] {
        [("repair", d.repair), ("maint", maintRows(d)), ("mlog", mlogRows(d)), ("review", d.reviews), ("part", d.items)]
    }
    static func ko(_ a: String, _ b: String) -> ComparisonResult { a.compare(b, locale: Locale(identifier: "ko")) }
    static func guess(_ d: Db, _ g: J) -> [Tie] {
        if isRetired(g) { return [] }
        let w = words(g), id = str(g, "id")
        var out: [Tie] = []; var seen = Set<String>()
        func take(_ kind: String, _ x: J, _ why: String, _ word: String) {
            if seen.insert(kind + ":" + str(x, "id")).inserted {
                out.append(Tie(kind: kind, id: str(x, "id"), why: why, word: word, title: tieTitle(d, kind, x), side: tieSub(d, kind, x)))
            }
        }
        // ① 이름이 겹치는 것 (이미 어딘가 매달린 것은 안 건드린다)
        for (kind, arr) in tieSets(d) {
            for x in arr {
                if !gid(x).isEmpty || w.isEmpty { continue }
                let s = norm(tieTitle(d, kind, x)); if s.isEmpty { continue }
                if let hit = w.first(where: { s.contains($0) }) { take(kind, x, "name", hit) }
            }
        }
        // ② 이미 이어진 이웃을 따라 딸려 오는 것 — 수리·정기점검에 매달린 정비수첩
        var rp = Set<String>(), mt = Set<String>()
        for c in out { if c.kind == "repair" { rp.insert(c.id) }; if c.kind == "maint" { mt.insert(c.id) } }
        for r in gearRepair(d, id) { rp.insert(str(r, "id")) }
        for m in gearMaint(d, id) { mt.insert(str(m, "id")) }
        for x in mlogRows(d) {
            if !gid(x).isEmpty { continue }
            let r = str(x, "repairId"), m = str(x, "maintId")
            if (!r.isEmpty && rp.contains(r)) || (!m.isEmpty && mt.contains(m)) { take("mlog", x, "near", "") }
        }
        // 차례 — 딱 맞는 이름 → 이름 겹침 → 딸림. 같으면 새것부터
        func rank(_ c: Tie) -> Int { c.why == "name" && norm(c.title) == c.word ? 0 : c.why == "name" ? 1 : 2 }
        return out.sorted { a, b in
            let ra = rank(a), rb = rank(b)
            if ra != rb { return ra < rb }
            if a.side != b.side { return a.side > b.side }
            return ko(a.title, b.title) == .orderedAscending
        }
    }
    static func findRows(_ d: Db, _ skip: Set<String>) -> [Tie] {
        tieSets(d).flatMap { kind, arr in
            arr.filter { gid($0).isEmpty && !skip.contains(kind + ":" + str($0, "id")) }
                .map { x in Tie(kind: kind, id: str(x, "id"), why: "", word: "", title: tieTitle(d, kind, x), side: tieSub(d, kind, x)) }
        }
    }
    static func collOf(_ kind: String) -> String {
        switch kind { case "repair": return "repair"; case "review": return "reviews"; case "part": return "items"; default: return "maint" }
    }
    static func recOf(_ d: Db, _ kind: String, _ id: String) -> J? {
        let l: [J]
        switch kind {
        case "repair": l = d.repair
        case "part": l = d.items
        case "review": l = d.reviews
        case "mlog": l = mlogRows(d)
        case "maint": l = maintRows(d)
        default: l = []
        }
        return l.first { $0.s("id") == id }
    }

    // ── 새 장비 (옛 앱 gearNew)
    @MainActor static func gearNew() -> J {
        J(o: ["id": Store.newId(), "typ": "gear", "name": "", "sys": "", "kind": "", "maker": "", "model": "",
              "sn": "", "since": "", "note": "", "photos": [Any](), "pin": NSNull(), "manual": ""])
    }
    // 옛 앱 gearMakeFor — 지금 보고 있는 기록에 새 장비를 만들어 매단다. 이름은 그 기록의 제목에서 (「빌지펌프 작동 점검」 이면 「빌지펌프」)
    nonisolated(unsafe) private static let TAIL = try! NSRegularExpression(pattern: "\\s*(점검|교체|교환|수리|고장|확인|청소|정비)\\s*$")
    @MainActor static func makeFor(_ rec: J) -> (J, J) {
        let title = trim(nz(rec.s("name")) ?? rec.s("title"))
        let typed = trim(rec.s("gearName"))
        let cut = TAIL.stringByReplacingMatches(in: title, range: NSRange(title.startIndex..., in: title), withTemplate: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let nm = !typed.isEmpty ? typed : (cut.isEmpty ? title : cut)
        let grp = str(rec, "grp")
        var g = gearNew().with(["name": nm])
        if !grp.isEmpty { g = g.with(["sys": sysFor(grp).first ?? ""]) }
        return (g, rec.with(["gearName": "", "gearId": str(g, "id")]))
    }
    // 옛 앱 gearSetSys — 계통을 바꾸면 우리 목록에 있던 종류 가운데 안 맞는 것만 비운다 (직접 쓴 것은 그대로)
    static func setSys(_ o: J, _ v: String) -> J {
        let kind = str(o, "kind")
        let keep = !kind.isEmpty && (KINDS[v] ?? []).contains(kind)
        var x = o.with(["sys": v])
        if !keep && !kind.isEmpty && SYS.contains(v) && KINDS.values.contains(where: { $0.contains(kind) }) { x = x.with(["kind": ""]) }
        return x
    }
}

// 지금 배의 장비 · 정기점검 · 수리 · 리뷰 · 부품 · 보관함 — 장비 연결 · 정비수첩 줄이 같이 읽는다 (안드로이드 Gear.db)
@MainActor
final class GearHub: ObservableObject {
    static let shared = GearHub()
    @Published var db = Gear.Db()
    private let maint = RecList(), repair = RecList(), reviews = RecList(), items = RecList(), lockers = RecList()
    private var bag: Set<AnyCancellable> = []
    private init() {
        maint.$rows.combineLatest(repair.$rows, reviews.$rows).combineLatest(items.$rows, lockers.$rows)
            .sink { [weak self] a, i, l in
                let d = Gear.Db(maint: a.0, repair: a.1, reviews: a.2, items: i, lockers: l)
                MainActor.assumeIsolated { Gear.snap = d; self?.db = d }
            }.store(in: &bag)
        Store.shared.$cur.combineLatest(Store.shared.$boats).sink { [weak self] _, _ in
            Task { @MainActor in self?.watch() }
        }.store(in: &bag)
        watch()
    }
    func watch() {
        let b = Store.shared.boat?.id
        maint.watch(b, "maint"); repair.watch(b, "repair"); reviews.watch(b, "reviews"); items.watch(b, "items"); lockers.watch(b, "lockers")
    }
}
