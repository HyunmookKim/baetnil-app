import Foundation
import UIKit
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore

// ★ 뉴스 · 특보 자료 — 옛 앱 loadKr · news.json · loadSeaJP · loadJW · loadMW · loadSeries 와 같은 곳에서 같은 칸을 받는다. 안드로이드 News.kt 와 같다.
//   · kr.json: 관 자료(gov) · 기상청 특보(wx.zones · wx.land) · updated
//   · news.json: 기사(items, lang · cat · t_ko · s_ko) · updated
//   · warn-jp.json / sea-jp.json: 気象庁 해상경보 · 地方海上予報区 경계
//   · warn-metarea11.json: WMO METAREA XI 먼바다 경보 (못 받으면 담아 둔 것 + stale)
//   · 연재: 파이어스토어 series (no 차례)
//   ★ 기사 제목 · 요약은 옛 앱 newsTrAuto 처럼 저절로 옮겨 보여 준다 (Tr.newsAuto · Tr.newsShow)

// 글자 맞추기 — 옛 앱 정규식 그대로 쓰려고 NSRegularExpression 으로 잇는다
enum Rx {
    static func has(_ s: String, _ p: String) -> Bool { s.range(of: p, options: .regularExpression) != nil }
    static func groups(_ s: String, _ p: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: p),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
    }
    static func rep(_ s: String, _ p: String, _ w: String) -> String { s.replacingOccurrences(of: p, with: w, options: .regularExpression) }
}

private struct Got: Sendable { let code: Int; let data: Data? }

@MainActor
final class News: ObservableObject {
    static let shared = News()
    static let DATA_BASE = "https://baetnil.com/app/"
    @Published var kr: [String: Any]? = nil
    @Published var news: [String: Any]? = nil
    @Published var newsTried = false
    @Published var seaJP: [String: Any]? = nil
    @Published var jw: [String: Any]? = nil
    @Published var mw: [String: Any]? = nil
    @Published var series: [J]? = nil
    @Published var admin: [String: Any]? = nil
    // 새 소식 · 특보 표시 (옛 앱 badgeState)
    @Published var fresh = false
    @Published var wxOn = false
    // ★★★ 옛 4.99 supNewN — 아직 확인 안 한 고객센터 글 수 (운영자만). ☰ 점 · 서랍 「운영자 (n)」 (옛 paintSupDot)
    @Published var supNew = 0
    // 옛 supBadgeCheck — 운영자가 아니면 셀 까닭이 없다. 못 세면 그냥 둔다(없는 수를 지어내지 않는다)
    func supBadgeCheck() {
        if admin == nil || !isAdmin("support") { supNew = 0; return }
        Task { @MainActor in
            if let rows = try? await Adm.support() { self.supNew = rows.filter { !$0.b("done") }.count }
        }
    }
    private let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    private init() { try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }

    nonisolated private static func get(_ u: String) async -> Got {
        // ★ 옛 5.69 dataFetch — baetnil.com 이 늦으면 깃허브 원본에서도 받는다 (DataFetch)
        let r = await DataFetch.data(u)
        return Got(code: r.0, data: r.1)
    }
    nonisolated static func obj(_ d: Data?) -> [String: Any]? { d.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } }
    private static func ms() -> String { String(Int64(Date().timeIntervalSince1970 * 1000)) }

    private var krTried = false
    @discardableResult func loadKr(force: Bool = false) async -> [String: Any]? {
        if krTried && !force { return kr }
        krTried = true
        if let o = News.obj(await News.get(News.DATA_BASE + "kr.json?v=" + News.ms()).data) { kr = o }
        return kr
    }
    @discardableResult func loadNews() async -> [String: Any]? {
        news = News.obj(await News.get(News.DATA_BASE + "news.json?v=" + News.ms()).data)
        newsTried = true
        return news
    }
    private var seaTried = false
    @discardableResult func loadSeaJP() async -> [String: Any]? {
        if seaTried { return seaJP }
        seaTried = true
        let f = dir.appendingPathComponent("sea-jp.json")
        let g = await News.get(News.DATA_BASE + "sea-jp.json")
        if let d = g.data, let o = News.obj(d) { seaJP = o; try? d.write(to: f) }
        else if let o = News.obj(try? Data(contentsOf: f)) { seaJP = o }
        return seaJP
    }
    private var jwTried = false
    @discardableResult func loadJW(force: Bool = false) async -> [String: Any]? {
        if jwTried && !force { return jw }
        jwTried = true
        let g = await News.get(News.DATA_BASE + "warn-jp.json?v=" + News.ms())
        jw = News.obj(g.data) ?? ["ok": false, "why": g.code > 0 ? "HTTP \(g.code)" : "network"]
        return jw
    }
    private var mwTried = false
    @discardableResult func loadMW() async -> [String: Any]? {
        if mwTried { return mw }
        mwTried = true
        let f = dir.appendingPathComponent("mwcache.json")
        let g = await News.get(News.DATA_BASE + "warn-metarea11.json?v=" + News.ms())
        var v: [String: Any]? = g.code > 0 ? (News.obj(g.data) ?? ["ok": false]) : nil
        if let x = v, (x["ok"] as? Bool) == true, let d = try? JSONSerialization.data(withJSONObject: x) { try? d.write(to: f) }
        if v == nil || (v?["ok"] as? Bool) != true, var c = News.obj(try? Data(contentsOf: f)) { c["stale"] = true; v = c }
        mw = v
        return v
    }

    // 파이어스토어 값 → 글자로 옮길 수 있는 값 (Timestamp 는 ISO 글자)
    nonisolated private static func plain(_ v: Any) -> Any {
        if let t = v as? Timestamp { return Track.iso(Int64(t.dateValue().timeIntervalSince1970 * 1000)) }
        if let m = v as? [String: Any] { return m.mapValues { plain($0) } }
        if let a = v as? [Any] { return a.map { plain($0) } }
        if v is String || v is NSNumber || v is NSNull { return v }
        return "\(v)"
    }
    nonisolated private static func seriesText() async -> String? {
        guard FirebaseApp.app() != nil,
              let q = try? await Firestore.firestore().collection("series").order(by: "no").getDocuments() else { return nil }
        let rows: [Any] = q.documents.map { d -> Any in var o = (plain(d.data()) as? [String: Any]) ?? [:]; o["id"] = d.documentID; return o }
        return (try? JSONSerialization.data(withJSONObject: rows)).flatMap { String(data: $0, encoding: .utf8) }
    }
    // ── 연재 (옛 앱 window.__series.list) — 못 받아 온 것을 「없다」 로 적어 두지 않는다
    @discardableResult func loadSeries(force: Bool = false) async -> [J] {
        if let s = series, !force { return s }
        guard let txt = await News.seriesText(),
              let a = (try? JSONSerialization.jsonObject(with: Data(txt.utf8))) as? [[String: Any]] else { series = nil; return [] }
        let l = a.map { J(o: $0) }
        series = l
        return l
    }
    nonisolated private static func adminText(_ uid: String) async -> String? {
        guard let d = try? await Firestore.firestore().collection("admins").document(uid).getDocument(), d.exists else { return nil }
        var o = (plain(d.data() ?? [:]) as? [String: Any]) ?? [:]
        o["uid"] = uid
        return (try? JSONSerialization.data(withJSONObject: o)).flatMap { String(data: $0, encoding: .utf8) }
    }
    // ── 운영자 (옛 앱 window.__admin.me · isAdmin)
    @discardableResult func loadAdmin() async -> [String: Any]? {
        guard let u = Login.user else { admin = nil; return nil }
        admin = await News.adminText(u.uid).map { JSONText.obj($0) }
        if admin == nil, await claimOwner(u.uid) { return await loadAdmin() }
        return admin
    }
    // ★ 첫 운영자 세우기 (옛 앱 claimOwner).
    //   운영자 문서를 만들려면 임명 권한이 있어야 하는데, 맨 처음에는 아무도 운영자가 아니다.
    //   그래서 규칙이 딱 한 사람 — 이 앱의 주인 — 만 자기 문서를 스스로 세우도록 열어 뒀다.
    //   앱은 누가 주인인지 모른다. 그냥 한 번 해 보고 안 되면 조용히 넘어간다. 막는 것은 규칙이다.
    private var claimTried = false
    private func claimOwner(_ uid: String) async -> Bool {
        if claimTried { return false }
        claimTried = true
        return await News.claimText(uid, MyName.get())
    }
    nonisolated private static func claimText(_ uid: String, _ name: String) async -> Bool {
        do {
            try await Firestore.firestore().collection("admins").document(uid).setData([
                "name": name, "owner": true,
                "perms": ["postDel": true, "boatMod": true, "userBan": true, "admin": true]], merge: true)
            return true
        } catch { return false }   // 주인이 아니면 규칙이 거절한다 — 정상이다
    }
    func isAdmin(_ perm: String?) -> Bool {
        guard let a = admin else { return false }
        guard let perm else { return true }
        if (a["owner"] as? Bool) == true { return true }
        return ((a["perms"] as? [String: Any])?[perm] as? Bool) == true
    }
    // ★ 연재자 — 「연재 글 올리기」 하나만 켜진 사람. 운영자가 아니다. 남의 글도, 사람 명부도 못 본다 (옛 앱 ADMIN_PERMS · permOnlySeries · amSeriesOnly)
    static let ADMIN_PERMS: [(k: String, name: String, sub: String)] = [
        ("postDel", "글 삭제", "신고된 글 삭제 · 숨김 해제"), ("boatMod", "배 숨기기·삭제", "둘러보기에 올라온 배"),
        ("userBan", "사용자 차단", "글·댓글 쓰기 차단"), ("admin", "운영자 지정", "다른 사람을 운영자로 지정"),
        ("series", "연재 글 올리기", "뉴스 ▸ 연재에 옮긴 글 올리기")]
    nonisolated static func permOnlySeries(_ perms: [String: Any]?) -> Bool {
        func on(_ k: String) -> Bool { (perms?[k] as? Bool) == true }
        return on("series") && !["postDel", "boatMod", "userBan", "admin"].contains { on($0) }
    }
    func amSeriesOnly() -> Bool { admin.map { News.permOnlySeries($0["perms"] as? [String: Any]) } ?? false }
    func canSeries() -> Bool { isAdmin("series") }

    // ══ 배 지역 (옛 앱 REGION_POINTS · boatRegion · boatOutsideKR) ══
    private static let REGION_POINTS: [(String, Double, Double)] = [
        ("경기·인천", 37.45, 126.60), ("경기·인천", 37.05, 126.55), ("충남", 36.78, 126.14), ("충남", 36.30, 126.49),
        ("전북", 35.98, 126.71), ("전북", 35.62, 126.50), ("전남", 34.76, 127.66), ("전남", 34.79, 126.38), ("전남", 34.31, 126.76),
        ("경남", 34.84, 128.42), ("경남", 35.09, 128.85), ("부산", 35.10, 129.04), ("울산", 35.50, 129.39),
        ("경북", 36.03, 129.38), ("경북", 37.00, 129.41), ("강원", 37.75, 128.90), ("강원", 38.20, 128.59),
        ("제주", 33.51, 126.52), ("제주", 33.24, 126.56),
        ("제주", 32.12, 125.18),      // 이어도 종합해양과학기지
        ("경북", 37.48, 130.90)]      // 울릉도 (독도도 이 점 안에 든다)
    private static let REGION_FAR = 1.3
    static func boatRegion(_ boat: J?) -> String {
        guard let la = boat?.n("lat"), let lo = boat?.n("lon") else { return "" }
        return regionOfPoint(la, lo)
    }
    // 옛 앱 regionOfPoint — 점 하나가 어느 해역인지 (배 공개의 「해역만」이 쓴다)
    static func regionOfPoint(_ la: Double, _ lo: Double) -> String {
        if !la.isFinite || !lo.isFinite { return "" }
        var best = ""
        var bd = Double.infinity
        for p in REGION_POINTS { let d = (p.1 - la) * (p.1 - la) + (p.2 - lo) * (p.2 - lo); if d < bd { bd = d; best = p.0 } }
        return bd <= REGION_FAR * REGION_FAR ? best : ""
    }
    static func boatOutsideKR(_ boat: J?) -> Bool {
        if boat?.n("lat") == nil || boat?.n("lon") == nil { return false }
        return boatRegion(boat).isEmpty
    }

    // ══ 기상청 해상 특보 (옛 앱 SEA_ZONE · KMA_* · kmaKindName · kmaZoneName · warnLines · myWarnings) ══
    static let SEA_ZONE: [String: String] = [
        "경기·인천": "(서해중부|인천|경기)", "충남": "(서해중부|서해남부|충남)", "전북": "(서해중부|서해남부|전북)",
        "전남": "(서해남부|남해서부|전남|여수|거문도|초도|추자)", "경남": "(남해동부|남해서부|경남|거제|통영)",
        "부산": "(남해동부|부산)", "울산": "(동해남부|울산)", "경북": "(동해중부|동해남부|경북|울릉|독도)",
        "강원": "(동해중부|동해북부|강원)", "제주": "(제주|남해서부)"]
    private static func m3(_ en: String, _ ru: String, _ ja: String) -> [String: String] { ["en": en, "ru": ru, "ja": ja] }
    private static let KMA_KIND: [String: [String: String]] = [
        "풍랑": m3("Wind wave", "Волнение", "波浪"), "강풍": m3("Strong wind", "Сильный ветер", "強風"),
        "태풍": m3("Typhoon", "Тайфун", "台風"), "폭풍해일": m3("Storm surge", "Штормовой нагон", "高潮"),
        "호우": m3("Heavy rain", "Ливень", "大雨"), "대설": m3("Heavy snow", "Снегопад", "大雪"),
        "건조": m3("Dry air", "Сухость", "乾燥"), "한파": m3("Cold wave", "Сильный мороз", "寒波"),
        "폭염": m3("Heat wave", "Сильная жара", "猛暑"), "황사": m3("Asian dust", "Пыльная буря", "黄砂")]
    private static let KMA_LEVEL: [String: [String: String]] = [
        "주의보": m3("advisory", "предупреждение", "注意報"), "경보": m3("warning", "штормовое предупреждение", "警報"),
        "예비": m3("advisory (expected)", "ожидается предупреждение", "注意報（予告）")]
    static func kmaKindName(_ k: String?) -> String {
        let L = I18n.lang()
        let s = k ?? ""
        if L == "ko" { return s }
        let m = Rx.groups(s, "^(.*?)(주의보|경보|예비)$")
        let b = KMA_KIND[m != nil ? m![1] : s]
        let lv = m != nil ? KMA_LEVEL[m![2]] : nil
        guard let b else { return I18n.t(s) }
        guard let lv else { return b[L] ?? s }
        if L == "ja" { return (b["ja"] ?? "") + (lv["ja"] ?? "") }
        if L == "ru" { return (b["ru"] ?? "") + " — " + (lv["ru"] ?? "") }
        return (b["en"] ?? "") + " " + (lv["en"] ?? "")
    }
    private static let KMA_SEA: [String: [String: String]] = ["서해": m3("Yellow Sea", "Жёлтое море", "黄海"), "남해": m3("South Sea", "Южное море", "南海"),
        "동해": m3("Sea of Japan", "Японское море", "日本海")]
    private static let KMA_PART: [String: [String: String]] = ["북부": m3("northern", "северная часть", "北部"), "중부": m3("central", "центральная часть", "中部"),
        "남부": m3("southern", "южная часть", "南部"), "서부": m3("western", "западная часть", "西部"), "동부": m3("eastern", "восточная часть", "東部")]
    private static let KMA_SIDE: [String: [String: String]] = ["북쪽": m3("north", "северная сторона", "北側"), "남쪽": m3("south", "южная сторона", "南側"),
        "서쪽": m3("west", "западная сторона", "西側"), "동쪽": m3("east", "восточная сторона", "東側"),
        "남서쪽": m3("southwest", "юго-западная сторона", "南西側"), "남동쪽": m3("southeast", "юго-восточная сторона", "南東側")]
    private static let KMA_IO: [String: [String: String]] = ["안쪽": m3("inner", "ближние", "内側"), "바깥": m3("outer", "дальние", "外側")]
    private static let KMA_WATER: [String: [String: String]] = ["먼바다": m3("offshore waters", "воды открытого моря", "沖合"), "앞바다": m3("coastal waters", "прибрежные воды", "沿岸")]
    private static let KMA_LAND = ["인천·경기": "경기·인천", "제주도": "제주"]
    static func kmaZoneName(_ reg: String?) -> String {
        let L = I18n.lang()
        let s = reg ?? ""
        if L == "ko" || s.isEmpty { return s }
        func land(_ w: String) -> String {
            var k = Rx.rep(w, "(특별자치도|특별자치시|광역시|특별시)$", "")
            k = KMA_LAND[k] ?? k
            let v = I18n.t(k)
            if v != k { return v }
            return Names.nameSound(Rx.rep(k, "(시|군)$", ""), L)
        }
        guard let m = Rx.groups(s, "^(.*?)(먼바다|앞바다)$") else {
            return Rx.rep(s, "[.·,]", "\u{1}").split(separator: "\u{1}").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                .map { land($0) }.joined(separator: L == "ja" ? "・" : " · ")
        }
        var rest = m[1]
        let water = KMA_WATER[m[2]]?[L] ?? ""
        var sea = ""
        var place = ""
        var part: [String] = []
        var side = ""
        var io = ""
        func eat(_ tbl: [String: [String: String]]) -> String {
            for k in tbl.keys.sorted(by: { $0.count > $1.count }) where rest.hasPrefix(k) { rest = String(rest.dropFirst(k.count)); return tbl[k]?[L] ?? "" }
            return ""
        }
        let sea0 = eat(KMA_SEA)
        if !sea0.isEmpty { sea = sea0 }
        else if let pm = Rx.groups(rest, "^(.+?)(?=북부|중부|남부|서부|동부|서해|남해|동해|북쪽|남쪽|서쪽|동쪽|남서쪽|남동쪽|안쪽|바깥|$)") {
            place = land(Rx.rep(pm[1], "·$", ""))
            rest = String(rest.dropFirst(pm[1].count))
        }
        for _ in 0..<4 {
            if rest.isEmpty { break }
            let p = eat(KMA_PART)
            if !p.isEmpty { part.append(p); continue }
            let se = eat(KMA_SEA)
            if !se.isEmpty { if sea.isEmpty { sea = se }; continue }
            let sd = eat(KMA_SIDE)
            if !sd.isEmpty { side = sd; continue }
            let o = eat(KMA_IO)
            if !o.isEmpty { io = o; continue }
            break
        }
        if !rest.isEmpty { return s }      // 모르는 조각이 남으면 짓지 않고 원래 이름 그대로
        if part.count == 2 {
            let en = ["northern": "north", "southern": "south", "western": "west", "eastern": "east", "central": "central"]
            let ru = ["северная часть": "северо", "южная часть": "юго", "западная часть": "западная", "восточная часть": "восточная", "центральная часть": "центральная"]
            let a = part[0]
            let b = part[1]
            part = []
            switch L {
            case "en": part.append((en[a] ?? "") + b)
            case "ru": part.append((ru[a] ?? "") + "-" + b.replacingOccurrences(of: " часть", with: "") + " часть")
            case "ja": part.append(a.replacingOccurrences(of: "部", with: "") + b)
            default: part.append(a); part.append(b)
            }
        }
        if L == "ja" { return ([place, sea] + part + [side, io]).filter { !$0.isEmpty }.joined() + water }
        if L == "ru" {
            let head = [place, sea].filter { !$0.isEmpty }.joined(separator: ", ")
            return ([head] + part + [side, (io.isEmpty ? "" : io + " ") + water]).filter { !$0.isEmpty }.joined(separator: ", ")
        }
        let head = [place, sea].filter { !$0.isEmpty }.joined(separator: " ")
        let mid = [part.isEmpty ? "" : part[0] + " part", side.isEmpty ? "" : side + " side"].filter { !$0.isEmpty }.joined(separator: ", ")
        return [head, mid, (io.isEmpty ? "" : io + " ") + water].filter { !$0.isEmpty }.joined(separator: ", ")
    }
    // 같은 종류는 한 줄로 묶는다
    static func warnLines(_ zones: [J]) -> [String] {
        var keys: [String] = []
        var m: [String: [String]] = [:]
        for z in zones {
            let k = z.s("kind") ?? ""
            if m[k] == nil { m[k] = []; keys.append(k) }
            let r = z.s("reg") ?? ""
            if !(m[k] ?? []).contains(r) { m[k]?.append(r) }
        }
        return keys.map { k in kmaKindName(k) + ": " + (m[k] ?? []).map { kmaZoneName($0) }.joined(separator: I18n.lang() == "ja" ? "、" : "; ") }
    }
    struct MyW { var active: [String]; var land: [String] = []; var summary = ""; var region = ""; var note = ""; var unread = false }
    func myWarnings(_ boat: J?) -> MyW? {
        guard let wx = kr?["wx"] as? [String: Any] else { return nil }
        guard let zArr = wx["zones"] as? [Any] else {
            return MyW(active: (wx["active"] as? [Any] ?? []).compactMap { $0 as? String }, summary: J(o: wx).s("summary") ?? "")
        }
        let zones = zArr.compactMap { $0 as? [String: Any] }.map { J(o: $0) }
        let region = News.boatRegion(boat)
        let re = News.SEA_ZONE[region]
        // 한국 해역 밖에 있는 배에 한국 특보를 보여 주지 않는다 (옛 앱 4.97)
        if re == nil && News.boatOutsideKR(boat) {
            return MyW(active: [], summary: I18n.t("이 지역에서는 해상 특보를 사용할 수 없습니다"), note: I18n.t("해당 국가의 기상 기관에서 확인해 주세요"))
        }
        // 배 자리를 모르면 전국을 보여 준다
        guard let re else {
            return MyW(active: Array(News.warnLines(zones).prefix(6)), summary: zones.isEmpty ? I18n.t("발효 중인 해상 특보 없음") : "",
                       note: I18n.t("배 위치를 알 수 없어 전국 특보를 표시합니다. 메뉴 › 계류장 › 기본정보에서 홈포트를 지정해 주세요"))
        }
        let mine = zones.filter { Rx.has($0.s("reg") ?? "", re) }
        // 육상 특보도 같이 본다 (2026-09-04) — 해상과 한 줄로 섞지 않는다
        let land = (wx["land"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) }.filter { Rx.has($0.s("reg") ?? "", re) }
        if !mine.isEmpty || !land.isEmpty { return MyW(active: News.warnLines(mine), land: News.warnLines(land), region: region) }
        // 못 읽은 것을 「없음」 이라고 하지 않는다 (2026-09-04)
        if zones.contains(where: { !Names.hasHangul($0.s("reg")) }) {
            return MyW(active: [], summary: I18n.t("특보 정보를 제대로 불러오지 못했습니다. 기상청에서 확인해 주세요"), region: region, note: I18n.t("기상청 실시간 확인"), unread: true)
        }
        return MyW(active: [], summary: zones.isEmpty ? I18n.t("발효 중인 해상 특보 없음")
                   : I18n.tsub("{r} 해역은 특보 없음 · 다른 해역 {n}구역 발효 중", ["r": I18n.t(region), "n": zones.count]), region: region)
    }

    // ══ 일본 해상경보 (옛 앱 inRing · seaAt · seaMine · JMA_SEA · JMA_KIND · jwMineZones · jwKeyOf · seaHere) ══
    private static func num(_ x: Any?) -> Double? { (x as? NSNumber)?.doubleValue }
    private static func inRing(_ lon: Double, _ lat: Double, _ ring: [Any]) -> Bool {
        var inside = false
        var j = ring.count - 1
        for i in ring.indices {
            if let pi = ring[i] as? [Any], let pj = ring[j] as? [Any], pi.count >= 2, pj.count >= 2,
               let xi = num(pi[0]), let yi = num(pi[1]), let xj = num(pj[0]), let yj = num(pj[1]) {
                let d0 = yj - yi
                let d = d0 == 0 ? 1e-12 : d0
                if ((yi > lat) != (yj > lat)) && (lon < (xj - xi) * (lat - yi) / d + xi) { inside.toggle() }
            }
            j = i
        }
        return inside
    }
    func seaAt(_ lat: Double?, _ lon: Double?) -> [String: Any]? {
        guard let areas = seaJP?["areas"] as? [Any], let lat, let lon, lat.isFinite, lon.isFinite else { return nil }
        var box: [String: Any]? = nil
        var boxSize = Double.infinity
        for e in areas {
            guard let a = e as? [String: Any], let b = (a["box"] as? [Any])?.compactMap({ News.num($0) }), b.count >= 4,
                  let rings = a["rings"] as? [Any] else { continue }
            if lat < b[0] || lat > b[2] || lon < b[1] || lon > b[3] { continue }
            if rings.contains(where: { r in (r as? [Any]).map { News.inRing(lon, lat, $0) } == true }) { return a }
            let size = (b[2] - b[0]) * (b[3] - b[1])
            if size < boxSize { boxSize = size; box = a }
        }
        return box
    }
    func seaMine(_ boat: J?) -> [String: Any]? {
        guard let la = boat?.n("lat"), let lo = boat?.n("lon") else { return nil }
        if !News.boatOutsideKR(boat) { return nil }
        return seaAt(la, lo)
    }
    static let JMA_SEA: [String: String] = [
        "日本海北部及びオホーツク海南部": "동해 북부 및 오호츠크해 남부", "サハリン東方海上": "사할린 동쪽 해상", "サハリン西方海上": "사할린 서쪽 해상",
        "網走沖": "아바시리 앞바다", "宗谷海峡": "소야 해협", "北海道西方海上": "홋카이도 서쪽 해상", "北海道南方及び東方海上": "홋카이도 남쪽 및 동쪽 해상",
        "北海道東方海上": "홋카이도 동쪽 해상", "釧路沖": "구시로 앞바다", "日高沖": "히다카 앞바다", "津軽海峡": "쓰가루 해협",
        "檜山津軽沖": "히야마·쓰가루 앞바다", "三陸沖": "산리쿠 앞바다", "三陸沖東部": "산리쿠 앞바다 동부", "三陸沖西部": "산리쿠 앞바다 서부",
        "関東海域": "간토 해역", "関東海域北部": "간토 해역 북부", "関東海域南部": "간토 해역 남부", "日本海中部": "동해 중부",
        "沿海州南部沖": "연해주 남부 앞바다", "秋田沖": "아키타 앞바다", "佐渡沖": "사도 앞바다", "能登沖": "노토 앞바다",
        "東海海域": "도카이 해역", "東海海域東部": "도카이 해역 동부", "東海海域西部": "도카이 해역 서부", "東海海域南部": "도카이 해역 남부",
        "四国沖及び瀬戸内海": "시코쿠 앞바다 및 세토 내해", "瀬戸内海": "세토 내해", "四国沖北部": "시코쿠 앞바다 북부", "四国沖南部": "시코쿠 앞바다 남부",
        "日本海西部": "동해 서부", "日本海北西部": "동해 북서부", "山陰沖東部及び若狭湾付近": "산인 앞바다 동부 및 와카사만 부근", "山陰沖西部": "산인 앞바다 서부",
        "対馬海峡": "쓰시마 해협", "九州西方海上": "규슈 서쪽 해상", "済州島西海上": "제주도 서쪽 해상", "長崎西海上": "나가사키 서쪽 해상",
        "女島南西海上": "메시마 남서쪽 해상", "九州南方海上及び日向灘": "규슈 남쪽 해상 및 휴가나다", "日向灘": "휴가나다", "鹿児島海域": "가고시마 해역",
        "奄美海域": "아마미 해역", "沖縄海域": "오키나와 해역", "東シナ海南部": "오키나와 서쪽 해상", "沖縄東方海上": "오키나와 동쪽 해상", "沖縄南方海上": "오키나와 남쪽 해상"]
    struct JK { let ko: String; let en: String; let sym: String; let how: String }
    static let JMA_KIND: [String: JK] = [
        "海上台風警報": JK(ko: "태풍", en: "TYPHOON WARNING", sym: "TW", how: "최대풍속 64노트 이상"),
        "海上暴風警報": JK(ko: "폭풍", en: "STORM WARNING", sym: "SW", how: "최대풍속 48노트 이상"),
        "海上強風警報": JK(ko: "강풍", en: "GALE WARNING", sym: "GW", how: "최대풍속 34~47노트"),
        "海上風警報": JK(ko: "바람", en: "WIND WARNING", sym: "W", how: "최대풍속 28~33노트"),
        "海上濃霧警報": JK(ko: "짙은 안개", en: "FOG WARNING", sym: "FOG", how: "시정 0.3해리(약 500m) 이하 · 세토 내해는 0.5해리(약 1km) 이하"),
        "海上着氷警報": JK(ko: "착빙", en: "ICING WARNING", sym: "ICING", how: ""),
        "海上うねり警報": JK(ko: "너울", en: "SWELL WARNING", sym: "SWELL", how: "")]
    // 옛 앱은 String(x) === String(y) 로 견준다 — 없는 값은 "undefined" 로 같아진다. 그대로 둔다.
    private static func js(_ e: Any?) -> String {
        guard let e else { return "undefined" }
        if e is NSNull { return "null" }
        return Val.str(e)
    }
    static func jwMineZones(_ w: [String: Any]?, _ area: [String: Any]?) -> [J] {
        guard let w, (w["ok"] as? Bool) == true, let area, let zones = w["zones"] as? [Any] else { return [] }
        let A = J(o: area)
        return zones.compactMap { $0 as? [String: Any] }.map { J(o: $0) }.filter { z in
            js(z.o["regCode"]) == js(area["c"]) || ((A.s("p") ?? "").isEmpty == false && js(z.o["regCode"]) == js(area["p"])) ||
                z.s("reg") == A.s("n") || ((A.s("pn") ?? "").isEmpty == false && z.s("reg") == A.s("pn"))
        }
    }
    func jwKeyOf(_ w: [String: Any]?, _ boat: J?) -> String {
        guard let area = seaMine(boat) else { return "" }
        return News.jwMineZones(w, area).map { ($0.s("kind") ?? "") + "@" + ($0.s("reg") ?? "") }.sorted().joined(separator: "|")
    }
    static func jwSeaName(_ jp: String?) -> String { JMA_SEA[jp ?? ""].map { I18n.t($0) } ?? (jp ?? "") }
    struct Here { let area: [String: Any]; let byWx: Bool }
    func seaHere(_ lat: Double?, _ lon: Double?, _ boat: J?) -> Here? {
        if lat != nil && lon != nil, let a = seaAt(lat, lon) { return Here(area: a, byWx: true) }
        return seaMine(boat).map { Here(area: $0, byWx: false) }
    }

    // ══ 먼바다 경보 METAREA XI (옛 앱 mwFor · mwKindName · wxSpotFarSea) ══
    private static let SPOT_PACKS: [(String, [[Double]])] = [
        ("jp", [[30.0, 129.2, 46.0, 146.5], [24.0, 122.0, 30.0, 131.5]]),
        ("kr", [[33.0, 124.5, 38.7, 131.2]]),
        ("ru", [[42.2, 130.6, 51.5, 141.5], [45.8, 141.5, 54.5, 144.9]])]
    static func spotPackIn(_ k: String, _ la: Double?, _ lo: Double?) -> Bool {
        guard let la, let lo, la.isFinite, lo.isFinite else { return false }
        return SPOT_PACKS.first { $0.0 == k }?.1.contains { b in la >= b[0] && la <= b[2] && lo >= b[1] && lo <= b[3] } == true
    }
    static func farSea(_ la: Double?, _ lo: Double?) -> Bool {
        guard la != nil, lo != nil else { return false }
        if spotPackIn("ru", la, lo) { return true }
        return !spotPackIn("kr", la, lo) && !spotPackIn("jp", la, lo)
    }
    private static func inPoly(_ lat: Double, _ lon: Double, _ pts: [Any]) -> Bool {
        var inside = false
        var j = pts.count - 1
        for i in pts.indices {
            if let a = pts[i] as? [Any], let b = pts[j] as? [Any], a.count >= 2, b.count >= 2,
               let yi = num(a[0]), let xi = num(a[1]), let yj = num(b[0]), let xj = num(b[1]) {
                let d0 = yj - yi
                let d = d0 == 0 ? 1e-12 : d0
                if ((yi > lat) != (yj > lat)) && (lon < (xj - xi) * (lat - yi) / d + xi) { inside.toggle() }
            }
            j = i
        }
        return inside
    }
    func mwFor(_ lat: Double, _ lon: Double) -> [J] {
        guard let W = mw, let ws = W["warnings"] as? [Any], lat.isFinite, lon.isFinite else { return [] }
        let box = W["areas"] as? [String: Any] ?? [:]
        return ws.compactMap { $0 as? [String: Any] }.filter { w in
            if (w["circles"] as? [Any])?.contains(where: { c in
                guard let a = (c as? [Any])?.compactMap({ News.num($0) }), a.count >= 3 else { return false }
                return Wx.hav(lat, lon, a[0], a[1]) / 1.852 <= a[2]
            }) == true { return true }
            if let poly = w["poly"] as? [Any], poly.count >= 3, News.inPoly(lat, lon, poly) { return true }
            if (w["areas"] as? [Any])?.contains(where: { n in
                guard let b = (box[Val.str(n)] as? [Any])?.compactMap({ News.num($0) }), b.count >= 4 else { return false }
                return lat >= b[0] && lat <= b[2] && lon >= b[1] && lon <= b[3]
            }) == true { return true }
            return false
        }.map { J(o: $0) }
    }
    static func mwKindName(_ w: J) -> String {
        let k = w.s("kind") ?? ""
        let x = w.s("text") ?? ""
        if k.contains("TYPHOON") { return I18n.t("태풍 경보") }
        if k.contains("STORM") { return I18n.t("폭풍 경보") }
        if k.contains("GALE") { return I18n.t("강풍 경보") }
        if k.contains("DENSE FOG") || x.contains("DENSE FOG") { return I18n.t("짙은 안개 경보") }
        return I18n.t("해상 경보")
    }

    // ══ 특보가 바뀌었는지 보는 셈 — 한 곳에만 둔다 (옛 앱 wxKeyOf) ══
    func wxKeyOf(_ k: [String: Any]?, _ boat: J?) -> String {
        if seaMine(boat) != nil { return "jp:" + jwKeyOf(jw, boat) }
        guard let wx = k?["wx"] as? [String: Any] else { return "" }
        if let zArr = wx["zones"] as? [Any] {
            let all = zArr.compactMap { $0 as? [String: Any] }.map { J(o: $0) }
            let z = News.SEA_ZONE[News.boatRegion(boat)].map { re in all.filter { Rx.has($0.s("reg") ?? "", re) } } ?? all
            return z.map { ($0.s("kind") ?? "") + "@" + ($0.s("reg") ?? "") }.sorted().joined(separator: "|")
        }
        return (wx["active"] as? [Any] ?? []).map { ($0 as? String) ?? "" }.joined(separator: "|")
    }

    // ══ 본 표시 (옛 앱 lastSeen · markSeen · markWxSeen · newsSeenAt · newsMarkAt · newsIsNew) ══
    private let ud = UserDefaults.standard
    func lastSeen() -> J { J(o: JSONText.obj(ud.string(forKey: "bt_seen") ?? "{}")) }
    func markSeen(_ boat: J?) {
        let s = lastSeen()
        let key = wxKeyOf(kr, boat)
        let o: [String: Any] = [
            "news": (news.map { J(o: $0) }?.s("updated")) ?? s.s("news") ?? "",
            "kr": (kr.map { J(o: $0) }?.s("updated")) ?? s.s("kr") ?? "",
            "wxKey": key.isEmpty ? (s.s("wxKey") ?? "") : key]
        ud.set(JSONText.str(o), forKey: "bt_seen")
    }
    func markWxSeen(_ boat: J?) {
        var o = lastSeen().o
        o["wxKey"] = wxKeyOf(kr, boat)
        ud.set(JSONText.str(o), forKey: "bt_seen")
        wxOn = false
    }
    func newsSeenAt() -> String { ud.string(forKey: "bt_newsat") ?? "" }
    func newsMarkAt() { ud.set(News.isoNow(), forKey: "bt_newsat") }
    // 옛 앱 new Date().toISOString() 과 같은 꼴 (밀리초 · Z)
    static func isoNow() -> String { Track.iso(Int64(Date().timeIntervalSince1970 * 1000)) }
    static func isNew(_ n: J, _ at: String) -> Bool { !at.isEmpty && (n.s("date") ?? "") > at }
    var newsSub: String {
        get { ud.string(forKey: "bt_newssub") ?? (I18n.lang() != "ko" ? "ww" : "kr") }
        set { ud.set(newValue, forKey: "bt_newssub") }
    }

    // 앱을 켤 때 새 소식 · 특보를 본다 (옛 앱 checkNewsBadge)
    func checkBadge(_ boat: J?) async {
        let seen = lastSeen()
        var f = false
        var w = false
        if News.boatOutsideKR(boat) { await loadSeaJP(); if seaMine(boat) != nil { await loadJW(force: true) } }
        if let k = News.obj(await News.get(News.DATA_BASE + "kr.json?v=" + News.ms()).data) {
            let ku = J(o: k).s("updated")
            if ku != nil && ku != seen.s("kr") { f = true }
            let key = wxKeyOf(k, boat)
            if !key.isEmpty && key != (seen.s("wxKey") ?? "") { w = true }
        }
        if let n = News.obj(await News.get(News.DATA_BASE + "news.json?v=" + News.ms()).data) {
            let nu = J(o: n).s("updated")
            if nu != nil && nu != seen.s("news") { f = true }
        }
        fresh = f
        wxOn = w
    }

    // 소식 분야 이름 (옛 앱 NEWS_CAT_KEY · newsCatName)
    private static let NEWS_CAT_KEY = ["안전": "안전@@뉴스", "규정": "규정@@뉴스", "산업": "산업@@뉴스", "항만": "항만@@뉴스", "기상": "기상@@뉴스",
        "레이스": "레이스@@뉴스", "항해술": "항해술@@뉴스", "장비": "장비@@뉴스", "사고": "사고@@뉴스", "기타": "기타@@뉴스"]
    static func catName(_ c: String?) -> String { let k = c ?? ""; return I18n.t(NEWS_CAT_KEY[k] ?? k) }
    private static func ne(_ s: String?) -> String? { (s ?? "").isEmpty ? nil : s }
    // 해외 소식은 모아 올 때 한국어 제목(t_ko)이 함께 붙는다 (옛 앱 newsTitle · newsSum)
    static func title(_ n: J) -> String { (I18n.lang() == "ko" ? (ne(n.s("t_ko")) ?? n.s("title")) : (ne(n.s("title")) ?? n.s("t_ko"))) ?? "" }
    static func sum(_ n: J) -> String {
        if I18n.lang() == "ko" { return (ne(n.s("s_ko")) ?? n.s("summary")) ?? "" }
        if let s = ne(n.s("summary")) { return s }
        // ★★★ 옛 5.69 — 해외 기사 요약은 한국어(s_ko)로만 만든다. 영·일·러 화면에서 옮길 길이 없으면(로그인 전이고
        //   옮겨 둔 것도 없으면) 한국어 요약을 내보이지 않는다 — 못 읽는 글 대신 제목만. 번역이 되면 요약도 나온다
        let k = n.s("s_ko") ?? ""
        if k.isEmpty { return "" }
        if let g = Tr.shared.newsGotNow()[k], !g.isEmpty, g != k { return k }
        return Me.uid().isEmpty ? "" : k
    }
    // 첫 칸 이름 — 보는 사람 말이 곧 그 나라다 (옛 앱 NEWS_HOME)
    private static let NEWS_HOME = ["ko": "대한민국 소식", "ja": "일본 소식", "ru": "러시아 소식", "en": "영어권 소식"]
    static func homeName() -> String { I18n.t(NEWS_HOME[I18n.lang()] ?? "대한민국 소식") }

    // ══ 연재 묶기 (옛 앱 seriesName · seriesGroups · seriesMine · seriesBody) ══
    static func seriesName(_ x: J?) -> String { (x?.s("sname") ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    struct SG { let name: String; let items: [J]; let last: String }
    static func seriesGroups(_ rows: [J]) -> [SG] {
        var keys: [String] = []
        var by: [String: [J]] = [:]
        for r in rows { let k = seriesName(r); if by[k] == nil { by[k] = []; keys.append(k) }; by[k]?.append(r) }
        func no(_ x: J) -> Double { x.n("no") ?? 0 }
        let out: [SG] = keys.map { name in
            let items = (by[name] ?? []).enumerated().sorted { a, b in
                let na = no(a.element)
                let nb = no(b.element)
                if na != nb { return na < nb }
                let da = a.element.s("date") ?? ""
                let db = b.element.s("date") ?? ""
                if da != db { return da < db }
                return a.offset < b.offset
            }.map { $0.element }
            var last = ""
            for it in items { let d = ne(it.s("ts")) ?? it.s("date") ?? ""; if d > last { last = d } }
            return SG(name: name, items: items, last: last)
        }
        return out.enumerated().sorted { x, y in
            let a = x.element
            let b = y.element
            if a.name.isEmpty != b.name.isEmpty { return !a.name.isEmpty }
            if a.last != b.last { return a.last > b.last }
            return x.offset < y.offset
        }.map { $0.element }
    }
    static func seriesMine(_ x: J) -> Bool {
        if let m = x.o["mine"] as? Bool { return m }
        return (x.s("link") ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    static func seriesBody(_ x: J) -> [J] {
        let bl = (x.o["blocks"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) }
        if !bl.isEmpty { return bl }
        let s = x.s("body") ?? ""
        return s.isEmpty ? [] : [J(o: ["t": "text", "v": s])]
    }
    // ── 연재 올리기 · 고치기 · 지우기 (옛 앱 window.__series.put · del · canEditSeries · canDelSeries · seriesNames)
    // 고치기는 쓴 사람 본인(연재 권한)만. 지우기는 본인 말고 '글 삭제' 운영자도 된다 —
    //   연재자와 연락이 끊긴 채 저작권 문제가 생기면 손댈 사람이 있어야 한다.
    func canEditSeries(_ x: J?) -> Bool {
        let u = Me.uid()
        guard let x, !u.isEmpty else { return false }
        return x.s("by") == u && isAdmin("series")
    }
    func canDelSeries(_ x: J?) -> Bool { canEditSeries(x) || isAdmin("postDel") }
    // 이미 있는 연재 이름 — 손으로 다시 적으면 한 글자만 달라도 딴 묶음이 되어 흩어진다
    static func seriesNames(_ rows: [J]) -> [String] {
        var out: [String] = []
        for r in rows { let n = seriesName(r); if !n.isEmpty && !out.contains(n) { out.append(n) } }
        return out
    }
    nonisolated private static func fsSeriesPut(_ id: String, _ txt: String) async throws {
        try await Firestore.firestore().collection("series").document(id).setData(JSONText.obj(txt))
    }
    nonisolated private static func fsSeriesDel(_ id: String) async throws {
        try await Firestore.firestore().collection("series").document(id).delete()
    }
    static func seriesPut(_ body: [String: Any]) async throws {
        try await fsSeriesPut(Val.str(body["id"]), JSONText.str(FsSafe.of(body) as? [String: Any] ?? [:]))
    }
    static func seriesDel(_ id: String) async throws { try await fsSeriesDel(id) }
    func seriesAsked() -> String { ud.string(forKey: "bt_seriesreq") ?? "" }
    func setSeriesAsked() { ud.set(News.isoNow(), forKey: "bt_seriesreq") }

    // ══ 고객센터로 보내기 (옛 앱 sendSupport · supportInfo) — 고객센터 화면(SupportView)과 연재자 신청이 이 길을 쓴다 ══
    // 옛 SUPPORT_KINDS — 고객센터 화면에서 고르는 것은 앞의 넷(SUPPORT_ASK). 연재 · 메일은 접수함에서 이름만 쓴다
    static let SUPPORT_KINDS: [Talk.K] = [Talk.K(v: "bug", name: "오류 신고", sub: "앱이 이상하게 동작합니다"),
        Talk.K(v: "idea", name: "건의", sub: "이런 것이 있으면 좋겠습니다"), Talk.K(v: "ask", name: "질문하기", sub: "사용법을 모르겠습니다"),
        Talk.K(v: "etc", name: "그 밖", sub: "기타"), Talk.K(v: "series", name: "연재자 신청", sub: "연재하고 싶습니다"),
        Talk.K(v: "mail", name: "메일", sub: "메일로 온 이야기")]
    static var SUPPORT_ASK: [Talk.K] { SUPPORT_KINDS.filter { $0.v != "series" && $0.v != "mail" } }
    static let SUPPORT_MAIL = "help@baetnil.com"

    nonisolated private static func putSupport(_ id: String, _ txt: String) async -> String? {
        let doc = JSONText.obj(txt)
        do { try await Firestore.firestore().collection("support").document(id).setData(doc); return nil } catch { return error.localizedDescription }
    }
    // 옛 supportInfo — 기기 정보는 사람이 적게 하지 않고 앱이 붙인다
    func supportInfo(_ wh: String) -> String {
        let sz = UIScreen.main.bounds.size
        let ver = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""
        let old: [String] = Photos.oldN > 0 ? ["옛사진 \(Photos.oldN)"] : []      // ★ 4.137 옛 oldPhotoCount — 없으면 안 적는다
        let head: [String] = ["앱 " + ver, "화면 \(Int(sz.width.rounded()))×\(Int(sz.height.rounded()))", "보던 곳 " + wh, Photos.isOnline ? "온라인" : "오프라인"]
        let tail: [String] = ["iOS " + UIDevice.current.systemVersion + " · " + UIDevice.current.model]
        return (head + old + tail).joined(separator: " · ")
    }
    // 옛 sendSupport — 보냈으면 nil, 앱으로 보낼 수 없으면(로그인 전) "", 실패하면 그 까닭
    func supportSend(kind: String, text: String, where wh: String) async -> String? {
        guard let u = Login.user else { return "" }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if body.isEmpty { return "" }
        let chars = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        let id = "sp" + String(Int64(Date().timeIntervalSince1970 * 1000), radix: 36) + String((0..<4).map { _ in chars.randomElement()! })
        let doc: [String: Any] = ["id": id, "kind": kind.isEmpty ? "etc" : kind, "text": body, "info": supportInfo(wh), "by": u.uid, "byName": MyName.get(),
                                  "email": u.email ?? "", "ts": News.isoNow(), "done": false]
        return await News.putSupport(id, JSONText.str(doc))
    }
    func sendSupport(kind: String, text: String, where wh: String) async -> Bool { await supportSend(kind: kind, text: text, where: wh) == nil }
    // 옛 supportMail — 제목에 [뱃일] 을 붙여 받는 쪽에서 자동으로 걸러 담을 수 있게 한다
    func supportMail(kind: String, text: String, where wh: String) {
        let k = News.SUPPORT_KINDS.first(where: { $0.v == kind }).map { I18n.t($0.name) } ?? I18n.t("문의")
        let who = Login.user?.email.map { "계정 " + $0 } ?? "로그인 안 함"
        let body = [text, "", "─────────────", supportInfo(wh), who].joined(separator: "\n")
        var q = URLComponents()
        q.scheme = "mailto"
        q.path = News.SUPPORT_MAIL
        q.queryItems = [URLQueryItem(name: "subject", value: "[뱃일] " + k), URLQueryItem(name: "body", value: body)]
        if let u = q.url, UIApplication.shared.canOpenURL(u) { UIApplication.shared.open(u, options: [:], completionHandler: nil) }
        else { Say.tell(I18n.t("메일 앱을 열지 못했습니다.") + "\n\n" + I18n.tsub("{addr}으로 보내 주세요.", ["addr": News.SUPPORT_MAIL]), kind: "bad") }
    }
}
