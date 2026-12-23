import Foundation
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore

// ★ 배 공개 — 옛 앱 PUB_KEYS · SPEC_LEVELS · PUB_LEVELS · POS_LEVELS · 항적 가리개 · PUB_OUT · buildPublic ·
//   pushPublic · pubFit · pubRefresh · window.__pub 그대로 (index.html 20308~21100 · 23990~24060 · 53387). 안드로이드 Pub.kt 와 같다.
//   ★ 밖에 내보내는 사본(boatPublic)은 「저장하는 문 하나」 가 같이 다시 만든다 (옛 5.5 saveMR → pubRefresh).
//     1.5초 모았다가 한 번. 항적을 기록하는 동안에는 미루고, 기록을 끌 때 한 번 한다.
@MainActor
enum Pub {
    struct PK { let k: String; let name: String; let sub: String }
    // 옛 앱 PUB_KEYS
    static let KEYS: [PK] = [
        PK(k: "port", name: "홈포트", sub: "어느 항에 있는지"),
        PK(k: "spec", name: "제원", sub: "제조사·모델·연식·길이·폭"),
        PK(k: "intro", name: "소개 페이지", sub: "글과 사진, 유튜브 링크"),
        PK(k: "phone", name: "연락처", sub: "전화·이메일·SNS"),
        PK(k: "board", name: "게시판 공개 글", sub: "공개로 표시한 글만"),
        PK(k: "voyage", name: "항해일지", sub: "기록 내용과 사진 · 동승자는 공개되지 않음 · 항적은 항해마다 따로 켤 수 있음"),
        PK(k: "maint", name: "정비 기록 · 정비수첩", sub: "항목과 날짜 · 정비수첩은 한 건씩 따로 공개할 수 있음 · 입력하신 메모도 함께 공개됨"),
        PK(k: "gear", name: "보유 장비", sub: "물품 이름만 · 보관 위치는 공개되지 않음"),
        PK(k: "review", name: "제품 리뷰 · 배 리뷰", sub: "제품·별점·사용 후기 · 구매 가격은 리뷰마다 따로 공개할 수 있음 · 입력하신 메모도 함께 공개됨"),
        PK(k: "roster", name: "회원 명부", sub: "이름과 등급만 · 회비·부재는 공개되지 않음"),
        PK(k: "biz", name: "영업용", sub: "영업 탭에 실립니다")]
    struct Lv { let k: String; let name: String; let sub: String }
    // 옛 앱 SPEC_LEVELS
    static let SPEC_LEVELS: [Lv] = [
        Lv(k: "none", name: "비공개", sub: "제원이 공개되지 않습니다."),
        Lv(k: "base", name: "기본 정보만", sub: "제조사·모델·연식·길이·폭만 공개됩니다."),
        Lv(k: "full", name: "상세 정보까지", sub: "입력하신 제원을 모두 공개합니다. 출항 한계 풍속·리프 풍속도 포함됩니다.")]
    // 옛 앱 PUB_LEVELS (항해일지 · 정비수첩 · 리뷰가 같은 표)
    static let PUB_LEVELS: [Lv] = [
        Lv(k: "com", name: "공개", sub: "누구나 볼 수 있습니다. 「남의 배」 목록에도 표시됩니다."),
        Lv(k: "boat", name: "일부 공개", sub: "내 배 페이지에 들어온 사람은 누구나 볼 수 있습니다. 「남의 배」 목록에는 표시되지 않습니다."),
        Lv(k: "none", name: "비공개", sub: "나와 이 배의 구성원만 볼 수 있습니다.")]
    // 옛 앱 POS_LEVELS · POS_DEF
    static let POS_LEVELS: [Lv] = [
        Lv(k: "exact", name: "정확한 위치", sub: "좌표가 그대로 공개됩니다"),
        Lv(k: "area", name: "해역만", sub: "좌표는 공개되지 않고 해역 이름만 공개됩니다"),
        Lv(k: "none", name: "위치 비공개", sub: "사진과 본문만 공개됩니다")]
    static let POS_DEF = "area"
    // 옛 앱 TRK_HIDE · TRK_HIDE_DEF (해리)
    static let TRK_HIDE: [Double] = [0, 0.5, 1, 2]
    static let TRK_HIDE_DEF = 1.0
    // 옛 앱 BOAT_SPEC 의 칸 (순서 그대로)
    static let SPEC_KEYS = ["loa", "draft", "airDraft", "margin", "fuelTank", "maxWind", "maxGust", "maxWave", "maxPeriod", "minVis",
        "maxCurrent", "reef1", "reef2", "reef3", "jibDown", "sailArea", "mastH", "cruiseKt", "burnLph", "planeKt", "maxPax", "fishDepth",
        "anchorRope", "liveTank", "waterTank", "engine"]

    // ── JS 와 같은 셈
    static func isBool(_ v: Any?) -> Bool? {
        if let n = v as? NSNumber { return CFGetTypeID(n) == CFBooleanGetTypeID() ? n.boolValue : nil }
        return nil
    }
    // JS 의 「!!값」
    static func truthy(_ v: Any?) -> Bool {
        guard let v, !(v is NSNull) else { return false }
        if let s = v as? String { return !s.isEmpty }
        if let n = v as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue }
            let d = n.doubleValue; return d != 0 && !d.isNaN
        }
        return true
    }
    // JS 의 Number(x) — 숫자로 못 읽으면 nil
    static func num(_ v: Any?) -> Double? {
        if let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.doubleValue }
        if let s = v as? String { return Double(s) }
        return nil
    }
    static func numOut(_ x: Double) -> Any { (x == x.rounded() && abs(x) < 1e15) ? Int64(x) as Any : x as Any }
    private static func str(_ v: Any?) -> String { Val.str(v) }
    private static func s(_ o: [String: Any]?, _ k: String) -> String { str(o?[k]) }
    private static func arr(_ o: [String: Any]?, _ k: String) -> [Any] { o?[k] as? [Any] ?? [] }
    private static func isEmptyVal(_ v: Any?) -> Bool { v == nil || v is NSNull || (v as? String) == "" }

    private static func pubOf(_ b: [String: Any]?) -> [String: Any] { b?["pub"] as? [String: Any] ?? [:] }
    static func pubOn(_ b: J?, _ key: String) -> Bool { truthy(pubOf(b?.o)[key]) }
    // 옛 앱 isPublic — 「배 둘러보기에 표시」(listed)가 먼저. 없으면(5.34 까지 만든 배) 하나라도 켜져 있으면 표시.
    static func isPublic(_ b: J?) -> Bool {
        let p = pubOf(b?.o)
        if let l = isBool(p["listed"]) { return l }
        return KEYS.contains { truthy(p[$0.k]) }
    }
    static func listedOff(_ b: J?) -> Bool { isBool(pubOf(b?.o)["listed"]) == false }
    static func specLv(_ b: J?) -> String {
        let v = pubOf(b?.o)["spec"]
        if (v as? String) == "full" { return "full" }
        return truthy(v) ? "base" : "none"
    }
    static func specLvOne(_ b: J?) -> Lv { SPEC_LEVELS.first { $0.k == specLv(b) } ?? SPEC_LEVELS[0] }
    // 옛 앱 setPub — 제원만 'full' 을 더 받는다
    static func setPub(_ b: J, _ key: String, _ on: Any) -> J? {
        if !KEYS.contains(where: { $0.k == key }) { return nil }
        var p = pubOf(b.o)
        p[key] = (on as? String) == "full" ? "full" as Any : truthy(on) as Any
        return b.with(["pub": p])
    }
    static func setListed(_ b: J, _ on: Bool) -> J {
        var p = pubOf(b.o); p["listed"] = on
        return b.with(["pub": p])
    }

    // ── 기록 하나의 공개 단계 (옛 앱 pubLvOf · voyLv · mlogLv · rvLv · mrLv)
    static func pubLvOf(_ it: [String: Any]?, _ dflt: String) -> String {
        if let k = it?["pubLv"] as? String, PUB_LEVELS.contains(where: { $0.k == k }) { return k }
        if let p = isBool(it?["pub"]) { return p ? "com" : "none" }
        return dflt
    }
    static func pubLvOne(_ k: String) -> Lv { PUB_LEVELS.first { $0.k == k } ?? PUB_LEVELS[0] }
    static func voyLv(_ v: [String: Any]?) -> String { pubLvOf(v, "com") }
    static func mlogLv(_ m: [String: Any]?) -> String { pubLvOf(m, "none") }
    static func rvLv(_ r: [String: Any]?) -> String { pubLvOf(r, "com") }
    static func mrLv(_ ty: String, _ it: [String: Any]?) -> String { ty == "voyage" ? voyLv(it) : ty == "review" ? rvLv(it) : mlogLv(it) }
    // 옛 앱 pubLvSet — pub 도 같이 맞춘다
    static func withLv(_ it: J, _ k: String) -> J { it.with(["pubLv": k, "pub": k != "none"]) }

    // ── 위치 공개 (옛 앱 posLv · seaName · posPublic)
    static func posLv(_ v: [String: Any]?) -> String {
        if let k = v?["posLv"] as? String, POS_LEVELS.contains(where: { $0.k == k }) { return k }
        if isBool(v?["pubTrk"]) == true { return "exact" }
        return POS_DEF
    }
    static func posLvOne(_ v: [String: Any]?) -> Lv { POS_LEVELS.first { $0.k == posLv(v) } ?? POS_LEVELS[1] }
    static func seaName(_ la: Double, _ lo: Double) -> String {
        let r = News.regionOfPoint(la, lo)
        return r.isEmpty ? "" : I18n.tsub("{r} 해역", ["r": r])
    }
    private static func ll(_ p: Any?) -> (Double, Double)? {
        guard let o = p as? [String: Any], let la = num(o["lat"]), let lo = num(o["lon"]), la.isFinite, lo.isFinite else { return nil }
        return (la, lo)
    }
    private static func r4(_ x: Double) -> Double { (x * 1e4).rounded() / 1e4 }
    static func posPublic(_ v: [String: Any]?, _ p: Any?) -> [String: Any]? {
        guard let (la, lo) = ll(p) else { return nil }
        let k = posLv(v)
        if k == "none" { return nil }
        if k == "exact" { return ["lat": r4(la), "lon": r4(lo)] }
        let nm = seaName(la, lo)
        return nm.isEmpty ? nil : ["area": nm]
    }

    // ── 항적 공개 · 가리개 (옛 앱 trkHideNm · nmBetween · trkAnchors · trkInHide · trkPublicLine · trkPublicLogPos · legPublic · trkPublicLogArea)
    static func trkHideNm(_ b: J?) -> Double {
        guard let v = num(b?.o["trkHide"]) else { return TRK_HIDE_DEF }
        return TRK_HIDE.contains(v) ? v : TRK_HIDE_DEF
    }
    static func nmBetween(_ a: (Double, Double), _ b: (Double, Double)) -> Double {
        let R = 3440.065, r = Double.pi / 180
        let dLa = (b.0 - a.0) * r, dLo = (b.1 - a.1) * r
        let s1 = sin(dLa / 2), s2 = sin(dLo / 2)
        let h = s1 * s1 + cos(a.0 * r) * cos(b.0 * r) * s2 * s2
        return 2 * R * asin(min(1, sqrt(h)))
    }
    private static func trkPts(_ v: [String: Any]?) -> [(Double, Double)?] {
        arr(v, "trk").map { e -> (Double, Double)? in
            guard let o = e as? [String: Any], let la = num(o["la"]), let lo = num(o["lo"]), la.isFinite, lo.isFinite else { return nil }
            return (la, lo)
        }
    }
    // 옛 앱 TRIP_KINDS · TRIP_FAR_NM · tripFar — 출발항에서 가장 멀리 간 거리(도착 · 중간 기록 · 항적)가 10해리를 넘는가
    //   ★ 글자('원거리 항해')만 보는 게 아니라 거리도 함께 본다. 직접 쓴 말이어도 안 놓친다.
    static let TRIP_KINDS = ["출조", "연안 항해", "원거리 항해", "회항", "시운전"]
    static let TRIP_FAR_NM = 10      // 해리 — 이 밖은 원거리 수상레저활동 신고 대상
    static func tripFar(_ v: [String: Any]?) -> Bool {
        guard let a = ll(v?["posOut"]) else { return false }
        var mx = ll(v?["posIn"]).map { nmBetween(a, $0) } ?? 0
        for g in arr(v, "logs") { if let p = ll((g as? [String: Any])?["pos"]) { mx = max(mx, nmBetween(a, p)) } }
        for p in trkPts(v) { if let p { mx = max(mx, nmBetween(a, p)) } }
        return mx > Double(TRIP_FAR_NM)
    }
    static func trkAnchors(_ v: [String: Any]?) -> [(Double, Double)] {
        var out: [(Double, Double)] = []
        if let p = ll(v?["posOut"]) { out.append(p) }
        if let p = ll(v?["posIn"]) { out.append(p) }
        let a = trkPts(v)
        if let f = a.first(where: { $0 != nil }) ?? nil { out.append(f) }
        if let l = a.last(where: { $0 != nil }) ?? nil { out.append(l) }
        return out
    }
    static func trkInHide(_ p: (Double, Double), _ anchors: [(Double, Double)], _ nm: Double) -> Bool {
        if !(nm > 0) { return false }
        return anchors.contains { nmBetween($0, p) <= nm }
    }
    static func trkPublicLine(_ v: [String: Any]?, _ nm: Double) -> [[String: Any]]? {
        if posLv(v) != "exact" { return nil }
        guard let v, isBool(v["pubTrk"]) == true else { return nil }
        if arr(v, "trk").count < 2 { return nil }
        let anchors = trkAnchors(v)
        var out: [[String: Any]] = []
        for p in trkPts(v) {
            guard let p else { continue }
            let q = (r4(p.0), r4(p.1))
            if trkInHide(q, anchors, nm) { continue }
            out.append(["lat": q.0, "lon": q.1])
        }
        return out.count > 1 ? out : nil
    }
    static func trkPublicLogPos(_ g: [String: Any]?, _ v: [String: Any]?, _ nm: Double) -> [String: Any]? {
        guard let out = posPublic(v, g?["pos"]), let la = out["lat"] as? Double, let lo = out["lon"] as? Double else { return nil }
        guard let v, isBool(v["pubTrk"]) == true else { return nil }
        return trkInHide((la, lo), trkAnchors(v), nm) ? nil : out
    }
    static func legPublic(_ v: [String: Any]?, _ p: Any?, _ nm: Double) -> [String: Any]? {
        guard let out = posPublic(v, p) else { return nil }
        guard let la = out["lat"] as? Double, let lo = out["lon"] as? Double else { return out }
        if trkInHide((la, lo), trkAnchors(v), nm) {
            guard let (a0, a1) = ll(p) else { return nil }
            let a = seaName(a0, a1)
            return a.isEmpty ? nil : ["area": a]
        }
        return out
    }
    static func trkPublicLogArea(_ g: [String: Any]?, _ v: [String: Any]?) -> String { (posPublic(v, g?["pos"])?["area"] as? String) ?? "" }

    // ── 밖으로 나가는 칸 (옛 앱 PUB_OUT · pubPlain)
    private static let PLAIN: [String: [String]] = [
        "voyage": ["id", "date", "title", "from", "to", "note", "timeOut", "timeIn", "nm", "hours", "engineH", "kind", "dateIn"],
        "mlog": ["id", "date", "title", "hard", "work", "cost", "used", "note"],
        "review": ["id", "title", "maker", "model", "kind", "sys", "stars", "again", "used", "text", "bad", "note", "date", "year"]]
    static func pubPlain(_ r: [String: Any]?, _ type: String) -> [String: Any] {
        var o: [String: Any] = [:]
        for k in PLAIN[type] ?? [] { if let v = r?[k], !isEmptyVal(v) { o[k] = v } }
        return o
    }

    // 옛 앱 photoBudget — 한계를 넘으면 뒤엣것부터 뺀다
    static func photoBudget(_ list: [Any], _ kb: Int) -> [Any] {
        let cap = kb * 1024
        var kept: [Any] = []; var used = 0
        for p in list {
            let n = (p is NSNull ? "" : str(p)).utf16.count
            if used + n <= cap { kept.append(p); used += n }
        }
        return kept
    }

    // 옛 앱 wxPublic — 숫자를 함께 담는다
    static func wxPublic(_ w: Any?) -> Any {
        guard truthy(w), let w else { return "" }
        if let s = w as? String { return s }
        guard let o = w as? [String: Any] else { return "" }
        if let inner = o["text"] as? [String: Any] { return wxPublic(inner) }
        let has = ["kt", "wave", "tide", "temp"].contains { o[$0] != nil && !(o[$0] is NSNull) }
        if !has { return str(o["text"]) }
        var r: [String: Any] = ["at": str(o["at"])]
        for k in ["dir", "kt", "gust", "wave", "tide", "temp"] { if let x = o[k], !(x is NSNull) { r[k] = x } }
        return r
    }
    // 옛 앱 catchTotal — 출조 전체의 어종별 합계
    struct Catch { let sp: String; var n: Double; var cm: Double }
    static func catchTotal(_ it: [String: Any]?) -> [Catch] {
        var sum: [String: Catch] = [:]; var order: [String] = []
        for g in arr(it, "logs") {
            let f = (g as? [String: Any])?["fish"] as? [String: Any]
            for c in arr(f, "catches") {
                guard let co = c as? [String: Any] else { continue }
                let sp = str(co["sp"]).trimmingCharacters(in: .whitespaces); if sp.isEmpty { continue }
                if sum[sp] == nil { sum[sp] = Catch(sp: sp, n: 0, cm: 0); order.append(sp) }
                sum[sp]!.n += num(co["n"]) ?? 0
                let cm = num(co["cm"]) ?? 0
                if cm > sum[sp]!.cm { sum[sp]!.cm = cm }
            }
        }
        return order.compactMap { sum[$0] }.filter { $0.n > 0 }.enumerated().sorted { a, b in a.element.n != b.element.n ? a.element.n > b.element.n : a.offset < b.offset }.map { $0.element }
    }

    // ── 정비 · 정비수첩 · 사용기가 밖으로 나가는 문 (옛 앱 howPublic · mlogPublic · rvPublic)
    private static func howOut(_ x: J) -> [[String: Any]] {
        let steps = Gear.howSteps(x)
        let pics: [Any] = steps.compactMap { x -> Any? in truthy(x.o["p"]) ? x.o["p"] : nil }
        let ok = Set(photoBudget(pics, 600).map { str($0) })
        return steps.prefix(Gear.HOW_MAX).map { v -> [String: Any] in
            var r: [String: Any] = ["v": str(v.o["v"])]
            if truthy(v.o["p"]), ok.contains(str(v.o["p"])) { r["p"] = v.o["p"]! }
            return r
        }
    }
    static func howPublic(_ m: J) -> [String: Any] {
        var o: [String: Any] = ["id": m.o["id"] ?? NSNull(), "grp": s(m.o, "grp"), "name": s(m.o, "name"), "lastDate": s(m.o, "lastDate")]
        if isBool(m.o["pub"]) != true { return o }
        o["how"] = howOut(m)
        for k in ["hard", "work", "cost", "used", "note"] { if truthy(m.o[k]) { o[k] = m.o[k]! } }
        return o
    }
    static func mlogPublic(_ d: Gear.Db, _ x: J) -> [String: Any]? {
        if mlogLv(x.o) == "none" { return nil }
        let g = Gear.gearOf(d, x.s("gearId"))
        var o = pubPlain(x.o, "mlog")
        o["lv"] = mlogLv(x.o)
        o["title"] = Gear.mlogTitle(d, x)
        o["how"] = howOut(x)
        if let g {
            o["maker"] = s(g.o, "maker"); o["model"] = s(g.o, "model")
            o["kind"] = s(g.o, "kind"); o["sys"] = Gear.sysOf(g)
            o["gear"] = Gear.label(g)
            let k = prodKey(g.s("maker"), g.s("model"))
            if !k.isEmpty { o["key"] = k }
        }
        return o
    }
    // 옛 앱 isBoatRv · prodTitle · rvTitle · rvFull · rvPrice · rvCurDef
    static func isBoatRv(_ x: [String: Any]?) -> Bool { (x?["typ"] as? String) == "boat" }
    static func prodTitle(_ maker: String?, _ model: String?) -> String {
        func clean(_ v: String?) -> String { (v ?? "").replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
        let a = clean(maker), b = clean(model)
        return (!a.isEmpty && !b.isEmpty) ? a + " " + b : (a.isEmpty ? b : a)
    }
    static func rvTitle(_ r: [String: Any]?) -> String {
        let t2 = prodTitle(r.map { s($0, "maker") }, r.map { s($0, "model") })
        if isBoatRv(r) { return t2.isEmpty ? I18n.t("(배 없음)") : t2 }
        if !t2.isEmpty { return t2 }
        let k = s(r, "kind")
        let kt = k.isEmpty ? "" : I18n.t(k)
        return kt.isEmpty ? I18n.t("(제품 없음)") : kt
    }
    static func rvFull(_ r: [String: Any]) -> Int {
        var n = 0
        if (num(r["stars"]) ?? 0) >= 1 { n += 1 }
        if truthy(r["used"]) { n += 1 }
        if str(r["text"]).trimmingCharacters(in: .whitespacesAndNewlines).count >= 20 { n += 1 }
        if !str(r["bad"]).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { n += 1 }
        if !arr(r, "photos").isEmpty { n += 1 }
        return n
    }
    static func rvPrice(_ v: Any?) -> Double? {
        let x = str(v).replacingOccurrences(of: "[,\\s]", with: "", options: .regularExpression)
        if x.isEmpty { return nil }
        if x.range(of: "^[0-9]+(\\.[0-9]+)?$", options: .regularExpression) == nil { return nil }
        guard let n = Double(x), n.isFinite, n >= 0 else { return nil }
        return n
    }
    static func rvCurDef() -> String { ["kr": "원", "jp": "엔", "ru": "₽"][Store.shared.cc] ?? "원" }
    static func rvPublic(_ r: [String: Any]) -> [String: Any] {
        var o = pubPlain(r, "review")
        o["lv"] = rvLv(r)
        o["typ"] = isBoatRv(r) ? "boat" : ""
        o["key"] = prodKey(s(r, "maker"), s(r, "model"))
        o["title"] = rvTitle(r)
        o["stars"] = numOut({ let x = num(r["stars"]) ?? 0; return x.isFinite ? x : 0 }())
        o["again"] = isBool(r["again"]).map { $0 as Any } ?? NSNull()
        o["full"] = rvFull(r)
        o["photos"] = photoBudget(arr(r, "photos"), 300)
        if isBool(r["pubPrice"]) == true, let n = rvPrice(r["price"]) {
            o["price"] = numOut(n); o["cur"] = s(r, "cur").isEmpty ? rvCurDef() : s(r, "cur")
            if truthy(r["bought"]) { o["bought"] = r["bought"]! }
        }
        return o
    }

    // ── 제품 열쇠 (옛 앱 PROD_ALIAS · prodNorm · prodMaker · prodKey)
    private static let PROD_ALIAS = ["volvo": "volvopenta", "volvopentamarine": "volvopenta", "yanmarmarine": "yanmar",
        "bandg": "bg", "raymarineuk": "raymarine", "parkerracor": "racor", "mannhummel": "mannhummel"]
    static func prodNorm(_ v: String?) -> String {
        var x = (v ?? "").decomposedStringWithCompatibilityMapping
        x = x.replacingOccurrences(of: "\\p{M}+", with: "", options: .regularExpression).precomposedStringWithCompatibilityMapping
        x = x.lowercased()
        return x.replacingOccurrences(of: "[^\\p{L}\\p{N}+]+", with: "", options: .regularExpression)
    }
    static func prodMaker(_ m: String?) -> String { let k = prodNorm(m); return PROD_ALIAS[k] ?? k }
    static func prodKey(_ maker: String?, _ model: String?) -> String {
        let mk = prodMaker(maker), md = prodNorm(model)
        if md.isEmpty { return "" }
        return mk.isEmpty ? "?|" + md : mk + "|" + md
    }

    // 옛 앱 ciList — 연락처 여러 개 (없으면 옛 한 칸을 첫 줄로)
    static func ciList(_ b: [String: Any]?) -> [[String: Any]] {
        if let a = b?["cinfo"] as? [Any] {
            return a.compactMap { $0 as? [String: Any] }.filter { !str($0["v"]).trimmingCharacters(in: .whitespaces).isEmpty }
        }
        let ph = s(b, "phone").trimmingCharacters(in: .whitespaces)
        return ph.isEmpty ? [] : [["t": "tel", "v": ph, "lab": ""]]
    }
    // 옛 앱 rankOf
    static func rankOf(_ b: [String: Any]?, _ id: Any?) -> [String: Any]? {
        guard let id, !(id is NSNull) else { return nil }
        return (b?["ranks"] as? [String: Any])?[str(id)] as? [String: Any]
    }

    // ── 밖으로 내보낼 자료 (옛 앱 buildPublic). 여기서 걸러진 것은 어떤 경우에도 나가지 않는다.
    struct Recs { var voyage: [J] = []; var maint: [J] = []; var repair: [J] = []; var reviews: [J] = []; var items: [J] = []; var posts: [J] = [] }
    static func buildPublic(_ bj: J?, _ r: Recs) -> [String: Any]? {
        guard let bj, isPublic(bj) else { return nil }
        let b = bj.o
        var o: [String: Any] = ["id": b["id"] ?? NSNull(), "name": s(b, "name"), "type": s(b, "type"),
            "typeName": Store.BOAT_TYPES.first { $0.0 == s(b, "type") }?.1 ?? "",
            "biz": pubOn(bj, "biz"), "ts": ISO8601DateFormatter.ms.string(from: Date())]
        if pubOn(bj, "port") { o["port"] = s(b, "port") }
        if pubOn(bj, "spec") {
            o["maker"] = s(b, "maker"); o["model"] = s(b, "model")
            o["year"] = truthy(b["year"]) ? b["year"]! : "" as Any
            let sp = b["spec"] as? [String: Any]
            o["loa"] = truthy(sp?["loa"]) ? sp!["loa"]! : "" as Any
            o["beam"] = truthy(sp?["beam"]) ? sp!["beam"]! : "" as Any
            if specLv(bj) == "full" {
                var x: [String: Any] = [:]
                for k in SPEC_KEYS { if let v = sp?[k], !isEmptyVal(v) { x[k] = v } }
                o["spec"] = x
            }
        }
        if pubOn(bj, "phone") {
            o["phone"] = s(b, "phone")
            let cl = ciList(b)
            if !cl.isEmpty {
                o["cinfo"] = cl.map { c -> [String: Any] in
                    var x: [String: Any] = ["t": c["t"] ?? NSNull(), "v": c["v"] ?? NSNull()]
                    if truthy(c["lab"]) { x["lab"] = c["lab"]! }
                    if truthy(c["cl"]) { x["cl"] = c["cl"]! }
                    return x
                }
            }
        }
        if pubOn(bj, "intro") { o["intro"] = b["intro"] as? [Any] ?? [Any]() }
        if pubOn(bj, "board") {
            o["posts"] = r.posts.filter { isBool($0.o["pub"]) == true }.map { p -> [String: Any] in
                let kept = photoBudget(arr(p.o, "photos"), 500)
                let ok = Set(kept.map { str($0) })
                var x: [String: Any] = [:]
                for k in ["id", "kind", "title", "body"] { if let v = p.o[k] { x[k] = v } }
                x["photos"] = kept
                x["blocks"] = arr(p.o, "blocks").filter { e in
                    guard let bo = e as? [String: Any] else { return true }
                    return s(bo, "t") != "photo" || ok.contains(str(bo["v"]))
                }
                x["byName"] = s(p.o, "byName"); x["ts"] = s(p.o, "ts")
                return x
            }
        }
        if pubOn(bj, "voyage") {
            let hideNm = trkHideNm(bj)
            o["voyage"] = r.voyage.filter { voyLv($0.o) != "none" && !truthy($0.o["plan"]) }
                .enumerated().sorted { a, c in
                    let x = s(a.element.o, "date"), y = s(c.element.o, "date")
                    return x != y ? x > y : a.offset < c.offset
                }.map { $0.element }
                .map { vj -> [String: Any] in
                    let v = vj.o
                    var m = pubPlain(v, "voyage")
                    m["lv"] = voyLv(v)
                    m["trk"] = trkPublicLine(v, hideNm).map { $0 as Any } ?? NSNull()
                    m["logs"] = arr(v, "logs").compactMap { $0 as? [String: Any] }.map { g -> [String: Any] in
                        let q = trkPublicLogPos(g, v, hideNm)
                        var x: [String: Any] = ["time": s(g, "time"), "kind": s(g, "kind"), "text": s(g, "text"), "eng": s(g, "eng")]
                        let gw = wxPublic(g["wx"]); if truthy(gw) { x["wx"] = gw }
                        let gp = photoBudget(Array(arr(g, "photos").prefix(2)), 120); if !gp.isEmpty { x["photos"] = gp }
                        if let q { x["pos"] = q } else { let ar = trkPublicLogArea(g, v); if !ar.isEmpty { x["area"] = ar } }
                        return x
                    }
                    m["posOut"] = legPublic(v, v["posOut"], hideNm).map { $0 as Any } ?? NSNull()
                    m["posIn"] = legPublic(v, v["posIn"], hideNm).map { $0 as Any } ?? NSNull()
                    m["wxOut"] = wxPublic(v["wxOut"]); m["wxIn"] = wxPublic(v["wxIn"])
                    // ★ 옛 앱은 catchTotal 의 sp 를 name 으로 옮겨 담는다 (남의 배 화면이 f.name 을 읽는다)
                    m["fish"] = catchTotal(v).map { ["name": $0.sp, "n": numOut($0.n)] as [String: Any] }
                    m["photos"] = photoBudget(arr(v, "photos"), 300)
                    m["phOut"] = photoBudget(Array(arr(v, "phOut").prefix(3)), 150)
                    m["phIn"] = photoBudget(Array(arr(v, "phIn").prefix(3)), 150)
                    return m
                }
        }
        if pubOn(bj, "maint") {
            let d = Gear.Db(maint: r.maint, repair: r.repair, reviews: r.reviews, items: r.items, lockers: [])
            o["maint"] = Gear.maintRows(d).map { howPublic($0) }
            o["mlog"] = Gear.mlogRows(d).compactMap { mlogPublic(d, $0) }
        }
        if pubOn(bj, "review") {
            // 옛 앱 rvRows — 제품 리뷰만 (typ 'boat' 은 rvRows 에 안 든다)
            o["review"] = r.reviews.filter { !isBoatRv($0.o) && rvLv($0.o) != "none" }.map { rvPublic($0.o) }
        }
        if pubOn(bj, "gear") {
            o["gear"] = r.items.filter { !truthy($0.o["parentId"]) }.map { i -> [String: Any] in
                ["id": i.o["id"] ?? NSNull(), "name": s(i.o, "name"), "qty": truthy(i.o["qty"]) ? i.o["qty"]! : 1 as Any]
            }
        }
        if pubOn(bj, "roster") {
            let names = b["memberNames"] as? [String: Any] ?? [:]
            let mem = b["members"] as? [String: Any] ?? [:]
            o["roster"] = mem.keys.map { uid -> [String: Any] in
                let nm = str(names[uid])
                return ["name": nm.isEmpty ? I18n.t("이름 미등록") : nm, "rank": str(rankOf(b, mem[uid])?["name"])]
            }
        }
        return o
    }

    // 옛 앱 pubFit — 1MiB 를 넘을 때만 공개 사본의 항적을 들어갈 만큼만 줄인다 (1m 부터 두 배씩)
    static func pubFit(_ data: [String: Any], _ b: J) -> [String: Any] {
        guard let voy = data["voyage"] as? [[String: Any]] else { return data }
        let parts = ["boatPublic", b.id]
        func fits(_ d: [String: Any]) -> Bool { Track.fsDocSize(parts, d.merging(["owner": String(repeating: "x", count: 28)]) { x, _ in x }) <= Track.FS_DOC_MAX }
        if fits(data) { return data }
        let orig = voy.map { $0["trk"] as? [[String: Any]] }
        func cut(_ tol: Double) -> [String: Any] {
            var d = data
            d["voyage"] = voy.enumerated().map { (i, v) -> [String: Any] in
                guard let a = orig[i], a.count >= 3 else { return v }
                let pts = a.compactMap { q -> Track.Pt? in
                    guard let la = num(q["lat"]), let lo = num(q["lon"]) else { return nil }
                    return Track.Pt(la: la, lo: lo, t: "")
                }
                var x = v; x["trk"] = Track.simplify(pts, tol).map { ["lat": $0.la, "lon": $0.lo] as [String: Any] }
                return x
            }
            return d
        }
        var tol = 1.0
        var last = data
        while tol <= 65536 {
            last = cut(tol)
            if fits(last) { return last }
            tol *= 2
        }
        return last
    }

    // ── 서버 (옛 앱 window.__pub)
    //   ★ 파이어스토어에는 글(JSON)로 넘겨서 저쪽에서 다시 푼다 (News.putSupport · Spots.putPrefs 와 같은 길 — Swift 6 의 동시성 검사)
    private static var uid: String? { FirebaseApp.app() != nil ? Auth.auth().currentUser?.uid : nil }
    /// 목록을 다시 받아야 할 때 하나씩 오른다 (옛 앱 bust('explore:0') · bust('explore:1'))
    static var bust = 0
    nonisolated private static func fsPut(_ id: String, _ txt: String, _ owner: String) async throws {
        var m = JSONText.obj(txt); m["owner"] = owner
        try await Firestore.firestore().collection("boatPublic").document(id).setData(m)
    }
    nonisolated private static func fsDel(_ id: String) async {
        _ = try? await Firestore.firestore().collection("boatPublic").document(id).delete()
    }
    nonisolated private static func fsPatch(_ id: String, _ txt: String) async throws {
        let m = JSONText.obj(txt)
        try await Firestore.firestore().collection("boatPublic").document(id).setData(m, merge: true)
    }
    nonisolated private static func fsList(_ biz: Bool) async throws -> [String] {
        let snap = try await Firestore.firestore().collection("boatPublic").whereField("biz", isEqualTo: biz).getDocuments()
        return snap.documents.map { JSONText.str($0.data()) }
    }
    nonisolated private static func fsOne(_ id: String) async throws -> String? {
        let d = try await Firestore.firestore().collection("boatPublic").document(id).getDocument()
        guard d.exists, let m = d.data() else { return nil }
        return JSONText.str(m)
    }
    static func put(_ boatId: String, _ data: [String: Any]) async throws {
        // ★ 옛 5.73 — 심사용 계정의 배는 밖에 내보내지 않는다. 이미 나가 있는 사본은 이 자리에서 거둔다
        if Pages.amReview() { await fsDel(boatId); bust += 1; return }
        let txt = JSONText.str(data)
        if txt == "{}" { return }      // 글로 못 바꾸는 값이 섞였으면 빈 문서로 덮지 않는다
        try await fsPut(boatId, txt, uid ?? "")
        bust += 1
    }
    static func remove(_ boatId: String) async {
        await fsDel(boatId)
        bust += 1
    }
    static func patch(_ boatId: String, _ body: [String: Any]) async throws {
        try await fsPatch(boatId, JSONText.str(body))
        bust += 1
    }
    static func list(_ biz: Bool) async throws -> [[String: Any]] {
        try await fsList(biz).map { JSONText.obj($0) }
            .filter { x in !(isBool(x["e2e"]) == true || str(x["name"]).contains("자동검사") || str(x["name"]).contains("심사용")) }   // ★ 옛 5.73
            .sorted { str($0["ts"]) > str($1["ts"]) }
    }
    static func one(_ boatId: String) async throws -> [String: Any]? {
        try await fsOne(boatId).map { JSONText.obj($0) }
    }

    // 옛 앱 pushPublic — 공개 자료를 밖에 내보낸다 (비공개면 지운다)
    static func pushPublic(_ b: J, _ r: Recs) async {
        guard uid != nil, !b.id.isEmpty else { return }
        if let data = buildPublic(b, r).map({ pubFit($0, b) }) { _ = try? await put(b.id, data) }
        else { await remove(b.id) }
    }
    private static var timer: Task<Void, Never>?
    // 옛 앱 pubRefresh — 1.5초 모았다가 한 번. 항적을 기록하는 동안에는 미룬다(입항을 적을 때 한 번 한다).
    static func refresh() {
        if Trk.on() { return }
        timer?.cancel()
        timer = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if Task.isCancelled { return }
            let st = Store.shared
            guard let bid = st.cur ?? st.boats.first?.id, let b = st.boatDoc(bid) else { return }
            let r = Recs(voyage: st.allRecs(bid, "voyage"), maint: st.allRecs(bid, "maint"), repair: st.allRecs(bid, "repair"),
                         reviews: st.allRecs(bid, "reviews"), items: st.allRecs(bid, "items"), posts: st.allRecs(bid, "posts"))
            await pushPublic(b, r)
        }
    }

    // ── 올리기 전에 거르기 (옛 앱 BAD_OK · BAD_WORDS · badReadable · badWord · badOk · pubTexts)
    private static let BAD_OK = ["시발점", "시발역", "시발지", "시발자", "시발항"]
    private static let BAD_WORDS = ["씨발", "시발", "씨빨", "씨발놈", "개새끼", "개색기", "병신", "지랄", "좆", "썅",
        "니미", "미친놈", "창녀", "걸레년", "개년", "개놈", "호로새끼",
        "fuck", "cunt", "nigger", "faggot", "whore", "motherfucker", "asshole",
        "блядь", "бляд", "хуй", "пизда", "ебать", "ебан", "сука"]
    private static func badReadable(_ x: String) -> String {
        if x.range(of: "^\\s*(data:|https?:|blob:)", options: [.regularExpression, .caseInsensitive]) != nil { return "" }
        if x.utf16.count > 200 && x.range(of: "\\s", options: .regularExpression) == nil { return "" }
        return x
    }
    static func badWord(_ xs: [String]) -> String {
        let raw = xs.map(badReadable).filter { !$0.isEmpty }.joined(separator: " ")
        var one = raw.lowercased().replacingOccurrences(of: "[.,·~^*_\\-/\\\\|!?\"'()\\[\\]{}<>@#$%&+=:;0-9]", with: "", options: .regularExpression)
        for ok in BAD_OK { one = one.components(separatedBy: ok).joined(separator: " ") }
        return BAD_WORDS.first { one.contains($0) } ?? ""
    }
    static func badOk(_ xs: [String]) -> Bool {
        let w = badWord(xs)
        if w.isEmpty { return true }
        Say.tell(I18n.tsub("「{w}」 같은 말은 올릴 수 없습니다.", ["w": w]) + "\n\n" + I18n.t("해당 부분을 수정해 주세요."))
        return false
    }
    // 옛 앱 pubTexts — 기록 하나에서 사람이 읽는 글만 모은다
    private static let TEXT_KEYS = ["title", "name", "text", "note", "work", "used", "v", "from", "to", "nm", "weather", "memo"]
    static func pubTexts(_ it: Any?) -> [String] {
        var out: [String] = []
        func take(_ v: Any?) {
            if let s = v as? String { out.append(s); return }
            if let a = v as? [Any] { a.forEach(take); return }
            if let o = v as? [String: Any] {
                for k in TEXT_KEYS { if let s = o[k] as? String { out.append(s) } }
                if let l = o["logs"] as? [Any] { l.forEach(take) }
                if let h = o["how"] as? [Any] { h.forEach(take) }
            }
        }
        take(it)
        return Array(out.prefix(400))
    }
}
