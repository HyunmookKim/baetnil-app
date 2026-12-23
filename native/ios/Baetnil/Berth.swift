import Foundation
import SwiftUI
import FirebaseFirestore

/*
 * ★ 커뮤니티 › 정박지 (사람들이 올린 곳 + 앱에 든 관 자료 + 나라별 꾸러미) — 옛 앱 그대로 (index.html 40085~41850 · 49370~49530 · 51644 · 53587 · 53783)
 *   SPOT_KINDS · SPOT_DIRS · SPOT_DIR_KO · SPOT_BOTTOM · SPOT_FAC · SPOT_SEED_FROM · spotNoteLine · spotNoteRest · spotNmRow ·
 *   COUNTRIES · inBoxes · countryOf · countriesIn · SPOT_PACKS · spotPackLoadLocal · spotPackGet · spotPackSync · spotPackAll · seedSpotRow ·
 *   SPOT_SAME_M · spotNameKey · spotSameAs · spotsAll · herePos · spotNm · SPOT_HIDE_AT · BORDER · spotFromLine · spotKindNow ·
 *   spotKindName · spotUnsure · spotOverSeed · canDelSpot · canEditSpot · canPhotoSpot · canMoveSpot · spotShelterText · spotDepthText ·
 *   SPOT_MAP_MAX · spotThin · spotShowName · spotShowNote · spotMatch · REV_FIELDS · REV_LABEL · revPick · revDiff · revKeep ·
 *   kanaHan · jpRead · spotRegionName · tideAtPlace · lowTideDepth · window.__spots · window.__rev
 *   안드로이드 data/Berth.kt 와 같다.
 *   ★ 날씨 지점(Spots — bt_spots · bt_wxcur)과는 다른 것이다. 이름이 겹치지 않게 Berth 라고 부른다.
 */
@MainActor
final class Berth: ObservableObject {
    static let shared = Berth()
    /// 꾸러미가 새로 들어오면 화면이 다시 그린다
    @Published private(set) var ver = 0

    struct K: Sendable { let v: String; let name: String; let sub: String }
    // ★ 무엇을 담을지 실제 서비스들을 보고 정했다 — 수심과 바닥, 어느 바람에 막히는가, 그리고 다녀온 사람의 한마디 (옛 앱 머리말)
    static let KINDS = [
        K(v: "marina", name: "마리나", sub: "계류장·요트 전용"),
        K(v: "port", name: "항·부두", sub: "어항·물양장·물때 접안"),
        K(v: "break", name: "방파제", sub: "방파제 안쪽 접안"),
        K(v: "anchor", name: "묘박지", sub: "앵커 내리는 위치")]
    // 8방위. '이 방향에서 바람이 불면 막힌 것이 없다' 를 고른다
    static let DIRS = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    static let DIR_KO = ["N": "북", "NE": "북동", "E": "동", "SE": "남동", "S": "남", "SW": "남서", "W": "서", "NW": "북서"]
    static let BOTTOM = ["뻘", "모래", "자갈", "바위", "해초", "섞임", "모름"]
    struct F: Sendable { let k: String; let name: String }
    static let FAC = [F(k: "power", name: "전기"), F(k: "water", name: "물"), F(k: "fuel", name: "연료"), F(k: "toilet", name: "화장실"),
                      F(k: "shower", name: "샤워"), F(k: "crane", name: "크레인·상하가"), F(k: "park", name: "주차"), F(k: "shop", name: "가게")]
    static let SEED_FROM = "해양수산부 자료"
    static let HIDE_AT = 3          // 신고가 이만큼 쌓이면 목록에서 내린다
    static let SAME_M = 150.0       // 꾸러미의 한 자리가 앞의 것과 이만큼 가까우면 같은 곳으로 본다
    static let MAP_MAX = 300        // 지도에 한 번에 찍는 핀
    static let CMT_PH_MAX = 3       // 다녀온 이야기 하나에 붙이는 사진

    private static func bool(_ v: Any?) -> Bool { (v as? Bool) == true }
    private static func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue ?? (v as? String).flatMap(Double.init) }

    // ══ 나라 (옛 앱 COUNTRIES · inBoxes · countryOf · countriesIn) — 재는 곳은 countryOf 하나다
    struct Cn: Sendable { let k: String; let name: String; let boxes: [[Double]] }
    nonisolated static let COUNTRIES = [
        Cn(k: "kr", name: "대한민국", boxes: [[33.0, 124.5, 38.7, 129.6]]),
        Cn(k: "jp", name: "일본", boxes: [[30.0, 129.2, 46.0, 146.5], [24.0, 122.0, 30.0, 131.5]]),
        Cn(k: "ru", name: "러시아", boxes: [[42.20, 130.60, 45.20, 136.20], [45.20, 136.20, 51.50, 141.50], [45.80, 141.50, 54.50, 144.90]])]
    nonisolated static func inBoxes(_ boxes: [[Double]], _ la: Double?, _ lo: Double?) -> Bool {
        guard let la, let lo, la.isFinite, lo.isFinite else { return false }
        return boxes.contains { b in la >= b[0] && la <= b[2] && lo >= b[1] && lo <= b[3] }
    }
    // 이 자리가 어느 나라인가. 모르면 빈 값 — 「전체」 에만 보인다
    static func countryOf(_ x: J?) -> String {
        guard let x else { return "" }
        if let cc = x.s("cc"), COUNTRIES.contains(where: { $0.k == cc }) { return cc }     // ① 적혀 있으면 그대로
        return countryAt(x.n("lat"), x.n("lon"))                                           // ② 좌표로
    }
    nonisolated static func countryAt(_ la: Double?, _ lo: Double?) -> String { COUNTRIES.first { inBoxes($0.boxes, la, lo) }?.k ?? "" }
    // 지금 자료에 실제로 있는 나라만 띠에 올린다
    static func countriesIn(_ rows: [J]) -> [Cn] {
        let seen = Set(rows.map { countryOf($0) }.filter { !$0.isEmpty })
        return COUNTRIES.filter { seen.contains($0.k) }
    }

    // ══ 나라별 정박지 꾸러미 (옛 앱 SPOT_PACKS · spotPackLoadLocal · spotPackGet · spotPackSync · spotPackAll)
    //   ★ 기기에 남겨 둔 것은 화면을 바로 띄우기 위한 것이다. 받아오기는 늘 한다(앱을 켤 때 한 번).
    //     받으면 갈아 끼운다. 못 받으면 남겨 둔 것을 그대로 쓴다 (바다에서 인터넷이 없다).
    struct Pk: Sendable { let k: String; let cc: String; let name: String; let file: String; let lang: String; let boxes: [[Double]] }
    static let PACKS = [
        Pk(k: "jp", cc: "jp", name: "일본", file: "spots-jp.json", lang: "ja", boxes: [[30.0, 129.2, 46.0, 146.5], [24.0, 122.0, 30.0, 131.5]]),
        Pk(k: "kr", cc: "kr", name: "대한민국", file: "spots-kr.json", lang: "ko", boxes: [[33.0, 124.5, 38.7, 131.2]]),
        Pk(k: "ru", cc: "ru", name: "러시아", file: "spots-ru.json", lang: "ru", boxes: [[42.2, 130.6, 51.5, 141.5], [45.8, 141.5, 54.5, 144.9]])]
    private static var packRows: [String: [J]] = [:]
    private static var packFrom: [String: String] = [:]
    private static var packTried: Set<String> = []
    // ★ 꾸러미는 수천 줄이라 설정(UserDefaults)에 안 넣는다. 옛 앱 localStorage bt_spotpack_<k> 자리를 파일로 둔다
    private static func packFile(_ k: String) -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("bt_spotpack_\(k).json")
    }
    private static func rowsOf(_ o: [String: Any]) -> [J]? { (o["rows"] as? [Any])?.compactMap { $0 as? [String: Any] }.map { J(o: $0) } }
    private static func loadLocal() {
        for pk in PACKS where packRows[pk.k] == nil {
            guard let d = try? Data(contentsOf: packFile(pk.k)), let s = String(data: d, encoding: .utf8) else { continue }
            let j = JSONText.obj(s)
            guard let rows = rowsOf(j) else { continue }
            packRows[pk.k] = rows
            let from = Val.str(j["from"])
            if !from.isEmpty { packFrom[pk.k] = from }
        }
    }
    nonisolated private static func fetch(_ url: String) async -> String? {
        // 아직 자료가 없는 나라 — 조용히 넘어간다 · 옛 5.69 dataFetch (늦으면 깃허브 원본에서도)
        guard let d = await DataFetch.data(url).1 else { return nil }
        return String(data: d, encoding: .utf8)
    }
    nonisolated private static func writeFile(_ url: URL, _ s: String) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(s.utf8).write(to: url, options: .atomic)
    }
    private static func packGet(_ pk: Pk) async {
        if packTried.contains(pk.k) { return }            // 앱을 켤 때 한 번만 받는다
        packTried.insert(pk.k)
        guard let s = await fetch(News.DATA_BASE + pk.file + "?v=" + String(Int64(Date().timeIntervalSince1970 * 1000))) else { return }
        let j = JSONText.obj(s)
        guard let rows = rowsOf(j) else { return }
        packRows[pk.k] = rows
        let from = Val.str(j["from"])
        if !from.isEmpty { packFrom[pk.k] = from }
        let txt = JSONText.str(["rows": rows.map { $0.o }, "from": from])
        let f = packFile(pk.k)
        await Task.detached { Berth.writeFile(f, txt) }.value
        shared.ver += 1
    }
    // 화면을 열 때 부른다. 기다리지 않는다 — 한국 자료는 이미 있으니 화면은 바로 뜬다
    static func sync() {
        loadLocal()
        for pk in PACKS { Task { await packGet(pk) } }
    }
    private static func packAll() -> [J] {
        PACKS.flatMap { pk in
            (packRows[pk.k] ?? []).map { x in
                let from = packFrom[pk.k] ?? ""
                return seedRow(x).with(["byName": from.isEmpty ? pk.name : from, "cc": pk.cc])
            }
        }
    }
    // 앱에 든 관 자료 한 줄을 사람이 올린 것과 같은 모양으로 (옛 앱 seedSpotRow)
    static func seedRow(_ x: J) -> J {
        let fac = (x.s("f") ?? "").split(separator: ",").map(String.init).filter { !$0.isEmpty }
        let v = x.o["v"]
        let ok = v == nil || v is NSNull || num(v) == 1
        var facO: [String: Any] = [:]
        fac.forEach { facO[$0] = true }
        let cc = [x.s("cc"), x.s("c")].compactMap { $0 }.first { !$0.isEmpty } ?? "kr"     // ★ 앱에 든 152곳은 우리나라 관 자료다
        return J(o: [
            "id": x.o["i"] ?? NSNull(), "name": x.o["n"] ?? NSNull(), "nm": x.o["nm"] ?? NSNull(), "kind": x.o["k"] ?? NSNull(),
            "lat": x.o["la"] ?? NSNull(), "lon": x.o["lo"] ?? NSNull(), "region": x.o["r"] ?? NSNull(), "cc": cc,
            "ok": ok, "fac": facO, "note": x.s("t") ?? "", "plan": Pub.truthy(x.o["p"]), "seed": true,
            "by": "", "byName": SEED_FROM, "ts": "", "open": [String](), "depth": "", "lowTide": false, "depthFrom": NSNull(),
            "bottom": "", "tideNote": "", "fee": "", "tel": "", "photos": [String](), "thumbs": [String](), "likeN": 0,
            "reports": [String: Any](), "reportN": 0, "hidden": false])
    }
    static func nameKey(_ n: String?) -> String {
        (n ?? "").replacingOccurrences(of: "[\\s·()（）]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "(마리나|요트하버|요트항|ヨットハーバー|マリーナ)$", with: "", options: .regularExpression)
    }
    static func sameAs(_ a: J, _ list: [J]) -> Bool {
        let key = nameKey(a.s("name"))
        return list.contains { b in
            if !key.isEmpty && key == nameKey(b.s("name")) { return true }
            guard let la = a.n("lat"), let lo = a.n("lon"), let lb = b.n("lat"), let ob = b.n("lon") else { return false }
            return Wx.hav(la, lo, lb, ob) * 1000 <= SAME_M
        }
    }
    private static var seedCache: [J]? = nil
    private static func seeds() -> [J] {
        if let c = seedCache { return c }
        let l = Seeds.spotSeed().map { J(o: $0) }
        seedCache = l
        return l
    }
    // 사람이 채운 것 → 관 자료(사람이 덮지 않은 것) → 꾸러미(앞과 겹치지 않는 것) (옛 앱 spotsAll)
    static func all(_ user: [J]) -> [J] {
        var have = Set(user.map { $0.id })
        let seed = seeds().filter { !have.contains($0.s("i") ?? "") }.map { seedRow($0) }
        seed.forEach { have.insert($0.id) }
        let front = user + seed
        let packs = packAll().filter { !have.contains($0.id) }.filter { !sameAs($0, front) }
        return front + packs
    }
    // 배가 매인 자리, 없으면 날씨 보는 곳 (옛 앱 herePos)
    static func here(_ boat: J?) -> (Double, Double)? {
        if let la = boat?.n("lat"), let lo = boat?.n("lon") { return (la, lo) }
        guard let w = Spots.shared.cur(), let wl = num(w["lat"]), let wo = num(w["lon"]) else { return nil }
        return (wl, wo)
    }
    // 해리 (옛 앱 spotNm)
    static func nm(_ s: J, _ here: (Double, Double)?) -> Double? {
        guard let here, let la = s.n("lat"), let lo = s.n("lon") else { return nil }
        return Wx.hav(here.0, here.1, la, lo) / 1.852
    }
    static func kindName(_ v: String?) -> String { KINDS.first { $0.v == v }.map { I18n.t($0.name) } ?? I18n.t("정박지") }
    static func isSeed(_ s: J?) -> Bool { s.map { bool($0.o["seed"]) } ?? false }
    static func isHidden(_ s: J?) -> Bool { s.map { bool($0.o["hidden"]) } ?? false }
    static func unsure(_ s: J?) -> Bool { guard let s else { return false }; return isSeed(s) && (s.o["ok"] as? Bool) == false }
    // 사람이 관 자료 위에 덮어 쓴 것인가 — 지우면 관 자료로 돌아간다 (옛 앱 spotOverSeed)
    static func overSeed(_ s: J?) -> Bool {
        guard let s, !isSeed(s) else { return false }
        let id = s.id
        if seeds().contains(where: { $0.s("i") == id }) { return true }
        return PACKS.contains { pk in (packRows[pk.k] ?? []).contains { $0.s("i") == id } }
    }
    // 이 자리가 든 꾸러미의 출처 (옛 앱 openSpot fromPk)
    static func fromOf(_ s: J) -> String {
        let id = s.id
        if id.isEmpty { return "" }
        guard let pk = PACKS.first(where: { p in (packRows[p.k] ?? []).contains { $0.s("i") == id } }) else { return "" }
        return packFrom[pk.k] ?? ""
    }
    // ★ 출처 표기 (ODbL). 지우지 마십시오 (옛 앱 spotFromLine)
    static func fromLines(_ cc: String) -> [String] {
        PACKS.compactMap { pk in
            if (packRows[pk.k] ?? []).isEmpty { return nil }
            if !cc.isEmpty && pk.cc != cc { return nil }
            let f = (packFrom[pk.k] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return f.isEmpty ? nil : f
        }
    }

    // ── 누가 무엇을 (옛 앱 canDelSpot · canEditSpot · canPhotoSpot · canMoveSpot)
    static func canDel(_ s: J?) -> Bool {
        guard let s else { return false }
        let me = Me.uid()
        if !me.isEmpty && s.s("by") == me { return true }
        return News.shared.isAdmin("postDel")
    }
    static func canEdit(_ s: J?) -> Bool { !Me.uid().isEmpty }
    static func canPhoto(_ s: J?) -> Bool { s == nil || canDel(s) }
    static func canMove(_ s: J?) -> Bool {
        if News.shared.isAdmin("postDel") { return true }
        guard let s else { return true }            // 새로 올리는 것은 올리는 사람이 찍는다
        if isSeed(s) { return false }               // 관 자료 — 운영자만
        let me = Me.uid()
        return !me.isEmpty && (s.s("by") ?? "") == me
    }

    static func opens(_ s: J?) -> [String] { (s?.o["open"] as? [Any])?.compactMap { $0 as? String } ?? [] }
    static func facs(_ s: J?) -> [String: Any] { s?.o["fac"] as? [String: Any] ?? [:] }
    static func shelterText(_ s: J?) -> String {
        let open = opens(s)
        if open.isEmpty { return "" }
        if open.count >= 8 { return I18n.t("사방이 트여 있습니다. 바람이 불면 위험합니다") }
        return I18n.tsub("{dirs} 바람에 노출되어 있습니다", ["dirs": open.map { d in DIR_KO[d].map { I18n.t($0) } ?? d }.joined(separator: "·")])
    }
    static func numStr(_ v: Any?) -> String? {
        guard let v, !(v is NSNull) else { return nil }
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return Oth.jsNum(n.doubleValue) }
        return Val.str(v)
    }
    static func depthText(_ s: J?) -> String {
        guard let s else { return "" }
        let depth = numStr(s.o["depth"]) ?? ""
        if depth.isEmpty { return "" }
        let f = s.o["depthFrom"] as? [String: Any]
        if let f, let raw = numStr(f["raw"]), let tide = numStr(f["tide"]) {
            return I18n.tsub("{d}m (저조위 기준 · 측정값 {r}m − 측정 시 조위 {t}m)", ["d": depth, "r": raw, "t": tide])
        }
        return Oth.nU(depth, "m") + (bool(s.o["lowTide"]) ? " " + I18n.t("(저조위 기준)") : " " + I18n.t("(기준 미상, 물때를 확인하세요)"))
    }

    // ══ 네 말로 사람이 적어 둔 이름 · 설명 표 (옛 앱 SPOT_NM · SPOT_NOTE · spotNoteLine · spotNoteRest · spotNmRow)
    private static func li() -> Int {
        switch I18n.lang() {
        case "en": return 1
        case "ru": return 2
        case "ja": return 3
        default: return 0
        }
    }
    static func noteLine(_ l: String?) -> String? {
        guard let r = Seeds.table("SPOT_NOTE")[(l ?? "").trimmingCharacters(in: .whitespaces)] as? [Any] else { return nil }
        // ★ 5.46 — 표의 값이 빈 글자('')면 그 줄은 감춘다
        let i = li()
        guard i < r.count else { return nil }
        return r[i] as? String
    }
    // 표에 없는 줄만 — 자동 번역으로 보낼 것은 이것뿐이다
    static func noteRest(_ s: J?) -> [String] {
        let tbl = Seeds.table("SPOT_NOTE")
        return (s?.s("note") ?? "").components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && tbl[$0] == nil }
    }
    static func nmRow(_ s: J?) -> [String]? {
        guard let s, isSeed(s) else { return nil }
        let c0 = s.s("cc") ?? ""
        let cc = c0.isEmpty ? countryOf(s) : c0
        guard let r = Seeds.table("SPOT_NM")[cc + "|" + (s.s("name") ?? "")] as? [Any] else { return nil }
        return r.map { ($0 as? String) ?? "" }
    }

    // ══ 가나 → 한글 (옛 앱 kataHira · KANA_모음 · 받침붙이기 · kanaHan · jpRead) — 국립국어원 표기를 따른다
    private static let HAN_END = ["", "ㄱ", "ㄲ", "ㄳ", "ㄴ", "ㄵ", "ㄶ", "ㄷ", "ㄹ", "ㄺ", "ㄻ", "ㄼ", "ㄽ", "ㄾ", "ㄿ", "ㅀ", "ㅁ", "ㅂ", "ㅄ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"]
    private static let VOWEL: [Character: Character] = {
        var m: [Character: Character] = [:]
        "あかさたなはまやらわがざだばぱ".forEach { m[$0] = "a" }
        "いきしちにひみりゐぎじぢびぴ".forEach { m[$0] = "i" }
        "うくすつぬふむゆるぐずづぶぷゔ".forEach { m[$0] = "u" }
        "えけせてねへめれゑげぜでべぺ".forEach { m[$0] = "e" }
        "おこそとのほもよろをごぞどぼぽ".forEach { m[$0] = "o" }
        let small: [Character: Character] = ["ゃ": "a", "ゅ": "u", "ょ": "o", "ぁ": "a", "ぃ": "i", "ぅ": "u", "ぇ": "e", "ぉ": "o"]
        small.forEach { m[$0.key] = $0.value }
        return m
    }()
    private static let VOWEL_CH: [Character: Character] = ["あ": "a", "い": "i", "う": "u", "え": "e", "お": "o"]
    private static func kataHira(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.map { u in
            (u.value >= 0x30A1 && u.value <= 0x30F6) ? (Unicode.Scalar(u.value - 0x60) ?? u) : u
        }))
    }
    private static func addEnd(_ g: String, _ end: String) -> String {
        guard let u = g.unicodeScalars.first else { return g }
        let c = Int(u.value)
        if c < 0xac00 || c > 0xd7a3 { return g }          // 한글이 아니면 그냥 둔다
        if (c - 0xac00) % 28 != 0 { return g }             // 이미 받침이 있으면 안 건드린다
        guard let n = HAN_END.firstIndex(of: end), n > 0, let nu = Unicode.Scalar(c + n) else { return g }
        return String(Character(nu)) + String(g.dropFirst())
    }
    static func kanaHan(_ src: String?) -> String {
        let head = Seeds.table("KANA_어두")
        let mid = Seeds.table("KANA_어중")
        func hv(_ k: String) -> String? { head[k] as? String }
        func mv(_ k: String) -> String? { mid[k] as? String }
        let s = Array(kataHira((src ?? "").trimmingCharacters(in: .whitespaces)))
        if s.isEmpty { return "" }
        var out: [String] = []
        var i = 0
        var first = true
        var good = false
        var prevV: Character? = nil
        while i < s.count {
            let ch = s[i]
            // 장모음은 안 적는다
            if ch == "ー" || ch == "ｰ" {
                i += 1
                continue
            }
            if ch == "ん" {
                if !out.isEmpty { out[out.count - 1] = addEnd(out[out.count - 1], "ㄴ") }
                i += 1
                good = true
                continue
            }
            if ch == "っ" {
                if !out.isEmpty { out[out.count - 1] = addEnd(out[out.count - 1], "ㅅ") }
                i += 1
                good = true
                continue
            }
            if ch == " " || ch == "・" || ch == "･" {
                out.append(" ")
                i += 1
                first = true
                continue
            }
            if let vc = VOWEL_CH[ch], !out.isEmpty, good {
                if vc == prevV || (vc == "u" && prevV == "o") {
                    i += 1
                    continue
                }
            }
            let two = i + 2 <= s.count ? String(s[i..<(i + 2)]) : ""
            var g: String? = nil
            var eat = 0
            if two.count == 2 && (hv(two) != nil || mv(two) != nil) {
                g = (!first && mv(two) != nil) ? mv(two) : hv(two)
                eat = 2
            } else if hv(String(ch)) != nil {
                g = (!first && mv(String(ch)) != nil) ? mv(String(ch)) : hv(String(ch))
                eat = 1
            }
            guard let gg = g else { return "" }                       // 가나가 아닌 글자 — 못 읽는다
            prevV = VOWEL[s[i + eat - 1]]
            out.append(gg)
            i += eat
            first = false
            good = true
        }
        return good ? out.joined().trimmingCharacters(in: .whitespaces) : ""
    }
    static func jpRead(_ name: String?, _ nm: [String: Any]?) -> String {
        if let ko = nm?["ko"] as? String, !ko.isEmpty { return ko }
        for k in ["ja-Hira", "ja_kana"] {
            let r = kanaHan(nm?[k] as? String)
            if !r.isEmpty { return r }
        }
        return kanaHan(name)
    }
    // 보이는 이름 (옛 앱 spotShowName) — 표 → 한자 · 가나가 없으면 nameFor → 일본어 화면은 원문 → 읽기 (원문)
    static func showName(_ s: J?) -> String {
        guard let s else { return "" }
        let orig = s.s("name") ?? ""
        if let r = nmRow(s), li() < r.count, !r[li()].isEmpty { return r[li()] }
        if orig.range(of: "[\\u{3040}-\\u{30ff}\\u{4e00}-\\u{9fff}]", options: .regularExpression) == nil { return Names.nameFor(orig) }
        let lang = I18n.lang()
        if lang == "ja" { return orig }                     // 일본어 화면에서는 원문이 곧 제 이름이다
        let nm = s.o["nm"] as? [String: Any]
        let en = (nm?["en"] as? String) ?? ""
        let read = lang == "ko" ? jpRead(orig, nm) : (en.isEmpty ? ((nm?["ko"] as? String) ?? "") : en)
        if read.isEmpty || read == orig { return orig }
        return "\(read) (\(orig))"
    }
    // 보이는 한마디 (옛 앱 spotShowNote) — 사람이 쓴 것은 문서째로, 관 자료는 줄마다 표 → 글자 옮기기
    static func showNote(_ s: J?) -> String {
        guard let s else { return "" }
        if !isSeed(s) { return Tr.shared.row("spots", s.id, "note", s.s("note")) }
        return (s.s("note") ?? "").components(separatedBy: "\n")
            .map { l in noteLine(l) ?? Tr.shared.word(l.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }
    // 지역 딱지에 쓸 이름 — 고르는 곳은 여기 하나다 (옛 앱 spotRegionName)
    static func regionName(_ r: String?) -> String {
        let k = r ?? ""
        if k.isEmpty { return "" }
        if let jp = Seeds.table("JP_PREF")[k] as? String { return I18n.t(jp) }
        return I18n.t(k)
    }
    // ★ 옛 5.69 spotRgBar — 고른 나라 안에서 정박지 자료에 지역이 적힌 곳만, 그 나라 지역 차례대로
    static func regionsSeen(_ rows: [J], _ cc: String) -> [String] {
        if cc.isEmpty { return [] }
        var seen: [String] = []
        for s in rows { let r = s.s("region") ?? ""; if countryOf(s) == cc && !r.isEmpty && !seen.contains(r) { seen.append(r) } }
        let order = Place.regions(cc).map { $0.0 }
        let jp = Seeds.table("JP_PREF")
        func key(_ r: String) -> Int { order.firstIndex(of: (jp[r] as? String) ?? r) ?? 999 }
        return seen.sorted { a, b in
            let ka = key(a), kb = key(b)
            if ka != kb { return ka < kb }
            return regionName(a).localizedCompare(regionName(b)) == .orderedAscending
        }
    }
    // 목록에서 바로 거르는 말 (옛 앱 spotMatch)
    static func match(_ s: J, _ q: String?) -> Bool {
        let tq = (q ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        if tq.isEmpty { return true }
        let hay: [String?] = [s.s("name"), showName(s)] + (nmRow(s) ?? []).map { Optional($0) } +
            [s.s("region"), regionName(s.s("region")), s.s("note"), showNote(s), kindName(s.s("kind"))]
        return hay.contains { ($0 ?? "").lowercased().contains(tq) }
    }
    // ★ 지도에 핀을 너무 많이 찍으면 느려진다. 격자로 나눠 칸마다 고르게 뽑는다 (옛 앱 spotThin)
    static func thin(_ rows: [J], _ max: Int) -> [J] {
        if rows.count <= max { return rows }
        var la0 = 1e9
        var la1 = -1e9
        var lo0 = 1e9
        var lo1 = -1e9
        for s in rows {
            let la = s.n("lat") ?? 0
            let lo = s.n("lon") ?? 0
            la0 = Swift.min(la0, la)
            la1 = Swift.max(la1, la)
            lo0 = Swift.min(lo0, lo)
            lo1 = Swift.max(lo1, lo)
        }
        let g = Swift.max(2, Int(Double(max).squareRoot().rounded(.up)))
        let dla = la1 - la0 == 0 ? 1 : la1 - la0
        let dlo = lo1 - lo0 == 0 ? 1 : lo1 - lo0
        var keys: [String] = []
        var cells: [String: [J]] = [:]
        for s in rows {
            let i = Swift.min(g - 1, Int((((s.n("lat") ?? 0) - la0) / dla * Double(g)).rounded(.down)))
            let j = Swift.min(g - 1, Int((((s.n("lon") ?? 0) - lo0) / dlo * Double(g)).rounded(.down)))
            let k = "\(i):\(j)"
            if cells[k] == nil {
                cells[k] = []
                keys.append(k)
            }
            cells[k]?.append(s)
        }
        let bins = keys.map { cells[$0] ?? [] }
        var out: [J] = []
        var n = 0
        while out.count < max {
            var put = false
            for c in bins {
                if n >= c.count { continue }
                out.append(c[n])
                put = true
                if out.count >= max { break }
            }
            if !put { break }                 // 더 뽑을 것이 없다
            n += 1
        }
        return out
    }

    // ══ 입항 (옛 앱 BORDER · borderHelp) — 다른 나라에서 배로 들어올 때 지정된 항구로만
    static func border(_ cc: String) -> [String: Any]? { Seeds.table("BORDER")[cc] as? [String: Any] }
    static func borderHelp(_ cc: String) -> (String, String)? {
        guard let b = border(cc) else { return nil }
        let ports = (b["ports"] as? [Any])?.compactMap { $0 as? String } ?? []
        return (Val.str(b["name"]), I18n.t("다른 국가에서 배로 입국할 때는 지정된 항구로만 입항할 수 있습니다.") + "\n\n"
            + I18n.tsub("입항 가능한 항구 {n}곳", ["n": ports.count]) + "\n" + ports.joined(separator: " · ") + "\n\n"
            + I18n.t("목록에 없는 항구로 입항하려면 미리 세관의 허가를 받아야 합니다.") + "\n\n"
            + I18n.t("근거") + " — " + Val.str(b["law"]) + "\n" + I18n.t("※ 법이 바뀔 수 있습니다. 출항 전에 반드시 다시 확인해 주세요."))
    }

    // ══ 수심 환산 (옛 앱 tideAtPlace · lowTideDepth) — 저조위 기준 = 잰 수심 − 그 시각 조위
    //   ★ 관 물때표(가까운 조위관측소, 150km 안)만 쓴다. 옛 앱 5.2 조화상수(HC) 셈은 새 앱에 아직 없다 — 그때는 「환산할 수 없습니다」.
    struct TA: Sendable { let v: Double; let spot: String; let dist: Double; var hc = false; var pad: Double = 0 }
    static let HC_NEAR_KM = 150.0
    static func tideAtPlace(_ lat: Double, _ lon: Double, _ ts: Double) -> TA? {
        if let ns = Wx.shared.nearestSpot(lat, lon), ns.1 <= HC_NEAR_KM {
            let pts = Wx.tidePts(ns.0)
            // 관 물때표가 언제나 이긴다
            if pts.count >= 2, let v = Wx.tideAt(ts, pts) { return TA(v: v, spot: Val.str(ns.0["name"]), dist: ns.1) }
        }
        // ★ 옛 5.2 — 관 물때표가 없는 바다에서는 조화상수로 셈한다 (기본수준면 위 값이라 「잰 값 − 조위」 가 그대로 맞는다).
        //   ★ 얹히면 배가 부서지는 셈이다. 관측소가 가까울 때(safe)만 쓴다. 멀면 빈손 — 화면이 「환산할 수 없습니다」 라고 적는다.
        //   ★ 5.10 — 모형 값이면 조위를 여유(pad)만큼 높게 잡는다 → 환산 수심이 그만큼 얕게 나온다 (안전한 쪽)
        guard let h = HcJs.shared.cached(lat, lon), h.safe else { return nil }
        guard let v = Wx.tideAt(ts, h.pts) else { return nil }
        return TA(v: v + h.pad, spot: h.name, dist: h.dist, hc: true, pad: h.pad)
    }
    static func lowTideDepth(_ raw: Double?, _ tide: Double?) -> Double? {
        guard let raw, let tide, raw.isFinite, tide.isFinite else { return nil }
        return ((raw - tide) * 10).rounded() / 10
    }

    // ══ 문 (옛 앱 window.__spots)
    static func list(_ more: Bool) async throws -> Pages.Page { try await Pages.list("spots", "ts", more) }
    static func more() async {
        do {
            let r = try await list(true)
            Lists.set("spots", Lists.rows("spots") + r.rows, r.done)
        } catch {
            Say.tell(I18n.t("더 불러오지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    nonisolated private static func fsFind(_ grams: [String], _ n: Int) async throws -> String {
        let snap = try await Firestore.firestore().collection("spots").whereField("kw", arrayContainsAny: Array(grams.prefix(10))).limit(to: n).getDocuments()
        let rows: [[String: Any]] = snap.documents.map { d in
            var o = Talk.plain(d.data()) as? [String: Any] ?? [:]
            if o["id"] == nil { o["id"] = d.documentID }
            return o
        }
        return JSONText.str(["rows": rows])
    }
    // ★ 이름·올린 사람으로 찾기 — 올릴 때 담아 둔 조각(kw)으로 서버에 물어본다
    static func find(_ grams: [String], _ n: Int = 60) async throws -> [J] {
        if grams.isEmpty { return [] }
        let s = try await fsFind(grams, n)
        return Pages.e2eHide(((JSONText.obj(s)["rows"] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) })
    }
    nonisolated private static func fsPut(_ id: String, _ txt: String, _ merge: Bool) async throws {
        try await Firestore.firestore().collection("spots").document(id).setData(JSONText.obj(txt), merge: merge)
    }
    nonisolated private static func fsDel(_ id: String) async throws {
        try await Firestore.firestore().collection("spots").document(id).delete()
    }
    @discardableResult static func put(_ body0: [String: Any]) async throws -> String {
        let body = Pages.e2eMark(body0)
        let id = Val.str(body["id"])
        try await fsPut(id, JSONText.str(body), false)
        Lists.drop("spots")
        return id
    }
    static func edit(_ id: String, _ patch: [String: Any]) async throws {
        try await fsPut(id, JSONText.str(patch), true)
        Lists.drop("spots")
    }
    static func del(_ id: String) async throws {
        try await fsDel(id)
        Lists.drop("spots")
    }
    private static func rnd4() -> String {
        let abc = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        return String((0..<4).map { _ in abc.randomElement()! })
    }
    // 새 정박지의 번호 (옛 앱 'sp' + 시간 36진 + 덤 4자)
    static func newId() -> String { "sp" + String(Int64(Date().timeIntervalSince1970 * 1000), radix: 36) + rnd4() }

    // ══ 수정 기록 (옛 앱 REV_FIELDS · REV_LABEL · revPick · revDiff · revKeep · window.__rev)
    //   ★ 판은 쌓기만 한다. 되돌리기도 새 판을 하나 더 남긴다. 판에는 글자만 담는다 — 사진과 자리는 애초에 아무나 못 바꾼다.
    static let REV_FIELDS = ["name", "kind", "open", "depth", "lowTide", "depthFrom", "bottom", "tideNote", "fac", "fee", "tel", "note"]
    static let REV_LABEL = ["name": "이름", "kind": "종류", "open": "트인 방향", "depth": "수심", "lowTide": "수심", "depthFrom": "수심",
                            "bottom": "바닥", "tideNote": "물때", "fac": "시설", "fee": "요금", "tel": "연락처", "note": "한마디"]
    static func revPick(_ o: J?) -> [String: Any] {
        var m: [String: Any] = [:]
        for k in REV_FIELDS { m[k] = o?.o[k] ?? NSNull() }
        return m
    }
    static func revDiff(_ a: J?, _ b: J?) -> [String] {
        var out: [String] = []
        for k in REV_FIELDS {
            let x = JSONText.str(["v": a?.o[k] ?? NSNull()])
            let y = JSONText.str(["v": b?.o[k] ?? NSNull()])
            if x == y { continue }
            let nm = I18n.t(REV_LABEL[k] ?? k)
            if !out.contains(nm) { out.append(nm) }
        }
        return out
    }
    nonisolated private static func fsRevList(_ id: String) async throws -> String {
        let snap = try await Firestore.firestore().collection("spots").document(id).collection("rev").order(by: "ts").getDocuments()
        let rows: [[String: Any]] = snap.documents.map { d in
            var o = Talk.plain(d.data()) as? [String: Any] ?? [:]
            o["id"] = d.documentID
            return o
        }
        return JSONText.str(["rows": rows])
    }
    nonisolated private static func fsRevPut(_ id: String, _ rid: String, _ txt: String) async throws {
        try await Firestore.firestore().collection("spots").document(id).collection("rev").document(rid).setData(JSONText.obj(txt))
    }
    static func revList(_ id: String) async throws -> [J] {
        let s = try await fsRevList(id)
        return ((JSONText.obj(s)["rows"] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) }
    }
    @discardableResult static func revKeep(_ id: String, _ body: J, _ memo: String) async -> J? {
        var r: [String: Any] = ["id": "r" + String(Int64(Date().timeIntervalSince1970 * 1000), radix: 36) + rnd4(),
                                "by": Me.uid(), "byName": Me.name(), "ts": News.isoNow(), "memo": memo]
        revPick(body).forEach { r[$0.key] = $0.value }
        do {
            try await fsRevPut(id, Val.str(r["id"]), JSONText.str(r))
            return J(o: r)
        } catch {
            return nil
        }
    }
}
