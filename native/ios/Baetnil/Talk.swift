import Foundation
import SwiftUI
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore

/*
 * ★ 8c — 커뮤니티 게시판 자료층 (옛 앱 www/index.html 그대로 옮김). 안드로이드 data/Talk.kt 와 같다.
 *   kwNorm · kwOf · kwQuery · kwHit · tblPack · fsSafe
 *   FEATURES · featOn (config/app 의 off) · loadMyBan · banNotice · meName · needLogin
 *   PAGE_N · pageList · e2eMark · e2eHide · window.__talk · window.__cmt · window.__like
 *   LIST_TTL · listCache · likedAll · likedOn · likedMark · TALK_KINDS · RIDE_* · rideOver · REGIONS · TALK_HIDE_AT · talkBody · canDelTalk
 *   ★ 글 덩이 → 글자(Txt)는 Tr.swift 에 있다.
 */

// ── 찾기 조각 (옛 앱 KW_MAX · kwNorm · kwOf · kwQuery · kwHit) — 제목과 올린 사람 이름만 담는다
enum Kw {
    private static let MAX = 120
    static func norm(_ s: String?) -> String {
        (s ?? "").lowercased()
            .replacingOccurrences(of: "[^0-9a-z가-힣ㄱ-ㅎㅏ-ㅣ\\u{3040}-\\u{30ff}\\u{4e00}-\\u{9fff}\\u{0400}-\\u{04ff}]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
    private static func words(_ s: String) -> [String] { s.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).map(String.init) }
    private static func grams(_ w: String) -> [String] {
        let c = Array(w)
        if c.count < 2 { return [] }
        return (0...(c.count - 2)).map { String(c[$0...($0 + 1)]) }
    }
    static func of(_ raws: String?...) -> [String] {
        var out: [String] = []
        func add(_ x: String) { if !out.contains(x) { out.append(x) } }
        for raw in raws {
            let t0 = norm(raw)
            if t0.isEmpty { continue }
            for w in words(t0) {
                add(w)
                grams(w).forEach { add($0) }
            }
        }
        return Array(out.prefix(MAX))
    }
    static func query(_ q: String?) -> [String] {
        let t0 = norm(q)
        if t0.isEmpty { return [] }
        var g: [String] = []
        for w in words(t0) {
            if w.count < 2 {
                if !w.isEmpty && !g.contains(w) { g.append(w) }
                continue
            }
            for x in grams(w) where !g.contains(x) { g.append(x) }
        }
        return Array(g.prefix(10))
    }
    static func hit(_ o: J, _ q: String?) -> Bool {
        let t0 = norm(q)
        if t0.isEmpty { return true }
        let hay = norm(o.s("title")) + " " + norm(o.s("name")) + " " + norm(o.s("byName"))
        return words(t0).allSatisfy { hay.contains($0) }
    }
}

// ── 올릴 때 표 눕히기 (옛 앱 tblPack · fsSafe) — 파이어스토어는 배열 안의 배열을 못 받는다
enum FsSafe {
    static func tblPack(_ x: J) -> [String: Any] {
        let tb = Rich.tblNorm(x)
        let w = max(1, tb.rows.first?.count ?? 1)
        var cells: [String] = []
        for r in tb.rows { for i in 0..<w { cells.append(i < r.count ? r[i] : "") } }
        return ["t": "table", "head": tb.head, "w": w, "cells": cells]
    }
    static func of(_ v: Any) -> Any {
        if let a = v as? [Any] { return a.map { of($0) } }
        if let m = v as? [String: Any] {
            if Val.str(m["t"]) == "table" && (m["rows"] is [Any] || m["cells"] is [Any]) { return tblPack(J(o: m)) }
            return m.mapValues { of($0) }
        }
        return v
    }
}

// ── 기능 잠금 (옛 앱 FEATURES · featOff · featOn · featClosedHtml · josa) — config/app 의 off
@MainActor
final class Feat: ObservableObject {
    static let shared = Feat()
    struct F { let k: String; let name: String; let why: String }
    static let FEATURES = [F(k: "talk", name: "게시판", why: "커뮤니티 글쓰기"), F(k: "spots", name: "정박지", why: "정박지 올리기·보기"),
                           F(k: "market", name: "중고 장터", why: "돈이 오가는 기능입니다. 문제가 생기면 이 기능부터 잠그세요."), F(k: "news", name: "뉴스", why: "해양 소식")]
    @Published private(set) var off: Set<String> = []
    private var loaded = false
    static func on(_ k: String) -> Bool { !shared.off.contains(k) }
    nonisolated private static func fsOff() async -> [String] {
        guard FirebaseApp.app() != nil,
              let d = try? await Firestore.firestore().collection("config").document("app").getDocument(),
              let o = d.data()?["off"] as? [String: Any] else { return [] }
        return o.filter { ($0.value as? Bool) == true }.map { $0.key }
    }
    func load() async {
        if loaded { return }
        loaded = true
        // ★ 기본은 켬이다. 자료를 못 받아왔다고 기능이 통째로 사라지면 안 된다
        off = Set(await Feat.fsOff())
    }
    // 운영자가 잠그고 연다 (옛 앱 setFeat) — 앱을 새로 내지 않고 모든 사용자에게 바로 적용된다
    func set(_ k: String, _ on: Bool) async throws {
        var next = off
        if on { next.remove(k) } else { next.insert(k) }
        try await Feat.fsSet(Array(next))
        off = next
    }
    nonisolated private static func fsSet(_ keys: [String]) async throws {
        var m: [String: Any] = [:]
        for k in keys { m[k] = true }
        try await Firestore.firestore().collection("config").document("app").setData(["off": m])
    }
    static func josa(_ w: String, _ a: String, _ b: String) -> String {
        guard let c = w.trimmingCharacters(in: .whitespaces).unicodeScalars.last else { return a }
        let n = Int(c.value)
        if !(n >= 0xAC00 && n <= 0xD7A3) { return a }
        return (n - 0xAC00) % 28 != 0 ? a : b
    }
    static func closedTitle(_ k: String) -> String {
        let nm = I18n.t(FEATURES.first { $0.k == k }?.name ?? "이 기능")
        return I18n.tsub("{name}{josa} 지금 닫혀 있습니다.", ["name": nm, "josa": josa(nm, "은", "는")])
    }
    static func closedBody() -> String {
        I18n.t("운영자가 일시적으로 닫아 두었습니다. 다시 열리면 여기에 표시됩니다.") + "\n" + I18n.t("궁금한 점은 메뉴 › 고객센터 · 건의하기 에서 문의해 주세요.")
    }
}

// ── 글쓰기 차단 (옛 앱 loadMyBan · banNotice) — 막히면 글과 댓글을 못 쓴다 (읽기는 된다)
@MainActor
enum Bans {
    static var me: J? = nil
    nonisolated private static func fsBan(_ uid: String) async -> String? {
        guard let d = try? await Firestore.firestore().collection("bans").document(uid).getDocument(), d.exists, let m = d.data() else { return nil }
        return JSONText.str(Talk.plain(m) as? [String: Any] ?? [:])
    }
    @discardableResult static func loadMine() async -> J? {
        me = nil
        guard let u = Login.user else { return nil }
        if let s = await fsBan(u.uid) { me = J(o: JSONText.obj(s)) }
        return me
    }
    // 사유는 사람이 적은 글이라 옮기지 않는다. 나머지만 옮긴다.
    static func notice() -> String {
        let w = me?.s("why") ?? ""
        let why = w.isEmpty ? "" : "\n\n" + I18n.t("사유:") + " " + w
        return I18n.t("글쓰기가 차단되었습니다.") + why + "\n\n" + I18n.t("글은 계속 읽으실 수 있습니다.")
    }
}

// ── 나 (옛 앱 meUid · meName · needLogin)
@MainActor
enum Me {
    static func uid() -> String { Login.user?.uid ?? "" }
    static func name() -> String {
        let u = Login.user
        if let n = u?.displayName, !n.isEmpty { return n }
        if let e = u?.email, !e.isEmpty { return e }
        return I18n.t("이름 미등록")
    }
    /// 로그인해야 되는 일을 눌렀을 때 지나는 문. true 면 「막았다」
    static func needLogin(_ msg: String?) -> Bool {
        if Login.user != nil { return false }
        Say.tell(I18n.t(msg ?? "로그인이 필요합니다"))
        Loc.toLogin?()
        return true
    }
}

// ── 쪽 단위 목록 (옛 앱 PAGE_N · pageList · e2eMark · e2eHide) — 쪽을 나누는 셈은 여기 한 곳에만
enum Pages {
    private static let PAGE_N = ["community": 30, "market": 30, "spots": 100]
    nonisolated(unsafe) private static var cursors: [String: DocumentSnapshot] = [:]
    // ★ 옛 5.73 — 애플 심사용 계정(test@test.com)도 검사 계정과 똑같이 다른 사람에게 안 보이게 한다
    @MainActor static func amReview() -> Bool { (Login.user?.email ?? "").lowercased() == "test@test.com" }
    @MainActor static func amE2E() -> Bool {
        let e = Login.user?.email ?? ""
        return e.range(of: "^e2e-[a-z0-9]+-[ab]@baetnil\\.com$", options: [.regularExpression, .caseInsensitive]) != nil || amReview()
    }
    @MainActor static func e2eMark(_ body: [String: Any]) -> [String: Any] {
        guard amE2E() else { return body }
        var b = body
        b["e2e"] = true
        return b
    }
    @MainActor static func e2eHide(_ rows: [J]) -> [J] { amE2E() ? rows : rows.filter { !Pub.truthy($0.o["e2e"]) } }
    struct Page { let rows: [J]; let done: Bool }
    // 글(JSON) 묶음으로 넘긴다 — 쪽 자리(마지막 문서)는 이 안에서만 쓴다
    nonisolated private static func fsList(_ name: String, _ ord: String, _ more: Bool, _ n: Int) async throws -> (String, Bool) {
        var q: Query = Firestore.firestore().collection(name).order(by: ord, descending: true)
        // ★ 처음부터 받을 때 옛 자리를 안 지우면 첫 쪽을 건너뛴다
        if !more { cursors[name] = nil }
        else if let c = cursors[name] { q = q.start(afterDocument: c) }
        let snap = try await q.limit(to: n).getDocuments()
        if let last = snap.documents.last { cursors[name] = last }
        let rows: [[String: Any]] = snap.documents.map { d in
            var o = Talk.plain(d.data()) as? [String: Any] ?? [:]
            if o["id"] == nil { o["id"] = d.documentID }
            return o
        }
        return (JSONText.str(["rows": rows]), snap.documents.count < n)
    }
    @MainActor static func list(_ name: String, _ ord: String, _ more: Bool) async throws -> Page {
        let n = PAGE_N[name] ?? 30
        let (s, done) = try await fsList(name, ord, more, n)
        let rows = ((JSONText.obj(s)["rows"] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) }
        return Page(rows: e2eHide(rows), done: done)
    }
}

// ── 받아 둔 목록을 잠시 기억한다 (옛 앱 LIST_TTL · listCache · listFresh · listSet · listDrop · listRows · listDone)
@MainActor
final class Lists: ObservableObject {
    static let shared = Lists()
    private static let TTL: TimeInterval = 300   // 5분. 더 길게 잡으면 남이 쓴 글이 안 보인다.
    private struct C { let at: Date; let rows: [J]; let done: Bool }
    private var cache: [String: C] = [:]
    @Published private(set) var ver = 0
    static func fresh(_ k: String) -> Bool { shared.cache[k].map { Date().timeIntervalSince($0.at) < TTL } ?? false }
    static func set(_ k: String, _ rows: [J], _ done: Bool) {
        shared.cache[k] = C(at: Date(), rows: rows, done: done)
        shared.ver += 1
    }
    static func drop(_ k: String? = nil) {
        if let k { shared.cache[k] = nil } else { shared.cache = [:] }
        shared.ver += 1
    }
    static func rows(_ k: String) -> [J] { shared.cache[k]?.rows ?? [] }
    static func done(_ k: String) -> Bool { shared.cache[k]?.done ?? false }
}

// ── 댓글 (옛 앱 window.__cmt) — 글 밖의 방 {coll}/{id}/comments
@MainActor
enum Cmt {
    nonisolated private static func fsList(_ coll: String, _ id: String) async throws -> String {
        let snap = try await Firestore.firestore().collection(coll).document(id).collection("comments").order(by: "ts").getDocuments()
        let rows: [[String: Any]] = snap.documents.map { d in
            var o = Talk.plain(d.data()) as? [String: Any] ?? [:]
            o["id"] = d.documentID
            return o
        }
        return JSONText.str(["rows": rows])
    }
    nonisolated private static func fsAdd(_ coll: String, _ id: String, _ cid: String, _ txt: String) async throws {
        let fs = Firestore.firestore()
        try await fs.collection(coll).document(id).collection("comments").document(cid).setData(JSONText.obj(txt))
        // 목록에서 댓글 수를 보여 주려면 글에도 숫자를 둬야 한다. 서버가 더하게 한다.
        try? await fs.collection(coll).document(id).updateData(["cmtN": FieldValue.increment(Int64(1))])
    }
    nonisolated private static func fsDel(_ coll: String, _ id: String, _ cid: String) async throws {
        let fs = Firestore.firestore()
        try await fs.collection(coll).document(id).collection("comments").document(cid).delete()
        try? await fs.collection(coll).document(id).updateData(["cmtN": FieldValue.increment(Int64(-1))])
    }
    static func list(_ coll: String, _ id: String) async throws -> [J] {
        let s = try await fsList(coll, id)
        return ((JSONText.obj(s)["rows"] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) }
    }
    static func add(_ coll: String, _ id: String, _ c: [String: Any]) async throws {
        try await fsAdd(coll, id, Val.str(c["id"]), JSONText.str(c))
        Lists.drop("talk")
    }
    static func del(_ coll: String, _ id: String, _ cid: String) async throws {
        try await fsDel(coll, id, cid)
        Lists.drop("talk")
    }
}

// ── 좋아요 (옛 앱 window.__like · LIKE_LABEL · likedAll · likedOn · likedMark · likeCount)
//   누가 눌렀는지는 문서에 적지 않는다 — 숫자만 문서에 두고, 내가 눌렀는지는 내 폰(bt_likes)에 둔다
@MainActor
final class Like: ObservableObject {
    static let shared = Like()
    static let LABEL = ["talk": "도움됐어요", "post": "도움됐어요", "spots": "가봤어요", "market": "찜", "bp": "도움됐어요"]
    @Published private(set) var ver = 0
    private static func all() -> [String: Any] { PStore.get("bt_likes").map { JSONText.obj($0) } ?? [:] }
    static func on(_ kind: String, _ id: String) -> Bool { all()["\(kind):\(id)"] != nil }
    static func mark(_ kind: String, _ id: String, _ on: Bool) {
        var o = all()
        let k = "\(kind):\(id)"
        if on { o[k] = 1 } else { o[k] = nil }
        PStore.set("bt_likes", JSONText.str(o))
        shared.ver += 1
    }
    // ★ 0이면 숫자를 아예 안 보인다
    static func count(_ n: Double?) -> String { let c = Int64(n ?? 0); return c > 0 ? " \(c)" : "" }
    static func text(_ kind: String, _ id: String, _ n: Double?) -> String {
        (on(kind, id) ? "✓ " : "") + I18n.t(LABEL[kind] ?? "도움됐어요") + count(n)
    }
    nonisolated private static func fsSet(_ coll: String, _ id: String, _ uid: String, _ on: Bool, _ ts: String) async throws {
        let fs = Firestore.firestore()
        let ref = fs.collection(coll).document(id).collection("likes").document(uid)
        let had = try await ref.getDocument().exists
        if on == had { return }                       // 이미 그 상태면 숫자를 건드리지 않는다
        if on { try await ref.setData(["ts": ts]) } else { try await ref.delete() }
        try await fs.collection(coll).document(id).updateData(["likeN": FieldValue.increment(Int64(on ? 1 : -1))])
    }
    static func set(_ coll: String, _ id: String, _ on: Bool) async throws {
        guard let u = Login.user else { throw NSError(domain: "like", code: 1, userInfo: [NSLocalizedDescriptionKey: I18n.t("로그인해야 누를 수 있습니다")]) }
        try await fsSet(coll, id, u.uid, on, ISO8601DateFormatter.ms.string(from: Date()))
        Lists.drop("talk")
    }
}

// ── 게시판 (옛 앱 TALK_KINDS · RIDE_* · REGIONS · TALK_HIDE_AT · window.__talk · talkBody · canDelTalk)
@MainActor
final class Talk: ObservableObject {
    static let shared = Talk()
    struct K { let v: String; let name: String; let sub: String }
    static let KINDS = [
        K(v: "ask", name: "질문", sub: "질문"),
        K(v: "maint", name: "정비", sub: "내 배를 고친 이야기 · 고장·수리"),
        K(v: "trip", name: "항해기", sub: "다녀온 곳"),
        K(v: "gear", name: "장비", sub: "사서 사용해 본 물건 · 제품 후기"),
        K(v: "free", name: "잡담", sub: "자유게시판"),
        K(v: "ride", name: "같이 타기", sub: "같이 탈 사람 구하기 · 탈 자리 구하기")]
    static func kindName(_ v: String?) -> String { I18n.t(KINDS.first { $0.v == v }?.name ?? "잡담") }
    // 같이 타기 — 금액 칸은 아예 만들지 않는다
    static let RIDE_TRIP = [K(v: "air", name: "근거리 항해", sub: "가볍게 한 바퀴"), K(v: "fish", name: "낚시 · 출조", sub: ""), K(v: "long", name: "장거리 항해", sub: "1박 이상"),
                            K(v: "race", name: "시합 · 레이스", sub: ""), K(v: "move", name: "배 이동", sub: "회항 · 이동")]
    static let RIDE_WANT = [K(v: "new", name: "처음이어도 괜찮습니다", sub: ""), K(v: "exp", name: "승선 경험 있는 분", sub: ""), K(v: "lic", name: "면허 소지자", sub: ""),
                            K(v: "watch", name: "야간 당직 가능한 분", sub: ""), K(v: "gear", name: "낚시 장비 있으신 분", sub: "")]
    static let RIDE_COST = [K(v: "none", name: "없습니다", sub: "제가 냅니다"), K(v: "share", name: "유류비 분담", sub: "유류비 · 입출항비를 분담합니다")]
    static let RIDE_CLOSE = [K(v: "3", name: "출항 3일 전까지", sub: ""), K(v: "1", name: "출항 전날까지", sub: ""), K(v: "0", name: "출항 당일까지", sub: "")]
    // ★ 5.45 — 두 문장을 이어 붙인 글이라 통째로는 사전에 없다. 문장마다 옮긴다
    static func rideLaw() -> String {
        I18n.t("돈을 받고 사람을 태우려면 낚시어선업 신고나 마리나선박 대여업 등록이 있어야 합니다. ") +
        I18n.t("유류비 분담 정도까지만 입력해 주세요. 금액은 입력할 수 없습니다.")
    }
    static func rideName(_ arr: [K], _ v: Any?) -> String {
        guard let v else { return "" }
        let n = arr.first { $0.v == Val.str(v) }?.name ?? ""
        return n.isEmpty ? "" : I18n.t(n)
    }
    // 이 폰의 오늘 날짜 (옛 앱 todayStr — 날짜 칸은 그 나라 날짜로 적는다)
    static func today() -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    static func rideOver(_ r: J?) -> Bool { guard let u = r?.s("until"), !u.isEmpty else { return false }; return u < today() }
    static func rideDim(_ r: J?) -> Bool {
        guard let r else { return false }
        return (r.o["open"] as? Bool) == false || rideOver(r)
    }
    static let REGIONS = ["경기·인천", "충남", "전북", "전남", "경남", "부산", "울산", "경북", "강원", "제주", "그 밖"]
    static let HIDE_AT = 3

    @Published var sort = "ts"    // 'ts' 새 글 순 · 'likeN' 도움된 순

    // 파이어스토어 값 → 글(JSON)로 옮길 수 있는 값
    nonisolated static func plain(_ v: Any) -> Any {
        if let t = v as? Timestamp { return Track.iso(Int64(t.dateValue().timeIntervalSince1970 * 1000)) }
        if let m = v as? [String: Any] { return m.mapValues { plain($0) } }
        if let a = v as? [Any] { return a.map { plain($0) } }
        if v is String || v is NSNumber || v is NSNull { return v }
        return "\(v)"
    }

    static func list(_ more: Bool, _ ord: String) async throws -> Pages.Page {
        try await Pages.list("community", ord == "likeN" ? "likeN" : "ts", more)
    }
    // 받아 둔 것 + 이어 받기 (옛 앱 listMore)
    static func more() async {
        do {
            let r = try await list(true, shared.sort)
            Lists.set("talk", Lists.rows("talk") + r.rows, r.done)
        } catch {
            Say.tell(I18n.t("더 불러오지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    nonisolated private static func fsFind(_ grams: [String], _ n: Int) async throws -> String {
        let snap = try await Firestore.firestore().collection("community").whereField("kw", arrayContainsAny: Array(grams.prefix(10))).limit(to: n).getDocuments()
        let rows: [[String: Any]] = snap.documents.map { d in
            var o = plain(d.data()) as? [String: Any] ?? [:]
            o["id"] = d.documentID
            return o
        }
        return JSONText.str(["rows": rows])
    }
    static func find(_ grams: [String], _ n: Int = 60) async throws -> [J] {
        if grams.isEmpty { return [] }
        let s = try await fsFind(grams, n)
        return Pages.e2eHide(((JSONText.obj(s)["rows"] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) })
    }
    nonisolated private static func fsPut(_ id: String, _ txt: String, _ merge: Bool) async throws {
        try await Firestore.firestore().collection("community").document(id).setData(JSONText.obj(txt), merge: merge)
    }
    nonisolated private static func fsDel(_ id: String) async throws {
        try await Firestore.firestore().collection("community").document(id).delete()
    }
    @discardableResult static func add(_ body0: [String: Any]) async throws -> String {
        let body = Pages.e2eMark(body0)
        let id = Val.str(body["id"])
        try await fsPut(id, JSONText.str(FsSafe.of(body) as? [String: Any] ?? [:]), false)
        Lists.drop("talk")
        return id
    }
    static func edit(_ id: String, _ patch: [String: Any]) async throws {
        try await fsPut(id, JSONText.str(FsSafe.of(patch) as? [String: Any] ?? [:]), true)
        Lists.drop("talk")
    }
    static func del(_ id: String) async throws {
        try await fsDel(id)
        Lists.drop("talk")
    }
    // 지우기는 글쓴이 본인 말고 「글 삭제」 운영자도 된다
    static func canDel(_ po: J?) -> Bool {
        guard let po else { return false }
        let me = Me.uid()
        if !me.isEmpty && po.s("by") == me { return true }
        return News.shared.isAdmin("postDel")
    }
    // 새 글에는 반응 숫자 자리를 0으로 둔다 — 없으면 「도움이 된 순」 으로 못 줄 세운다
    static func body(_ kind: String, _ cc: String, _ region: String, _ title: String, _ blocks: [J], _ boat: J?) -> [String: Any] {
        let pl = Place.clean(cc, region)      // ★ 옛 5.69 — 나라(cc) + 그 나라 안 지역 (talkBody 의 ...placeClean)
        let nm = Me.name()
        return ["id": Store.newId(),
                "kind": KINDS.contains { $0.v == kind } ? kind : "free",
                "title": title.trimmingCharacters(in: .whitespaces),
                "blocks": blocks.map { $0.o },
                "body": Txt.blocksText(blocks),
                "cc": pl.0, "region": pl.1,
                "by": Me.uid(), "byName": nm,
                "boatName": boat?.s("name") ?? "",
                "likeN": 0,
                "boatType": Store.BOAT_TYPES.first { $0.0 == (boat?.s("type") ?? "") }?.1 ?? "",
                "ts": ISO8601DateFormatter.ms.string(from: Date()),
                "reports": [String: Any](), "reportN": 0, "hidden": false,
                "cmtN": 0,
                "kw": Kw.of(title, nm),
                "comments": [Any]()]
    }
    static func objs(_ e: Any?) -> [J] { ((e as? [Any]) ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) } }
    static func isHidden(_ po: J) -> Bool { (po.o["hidden"] as? Bool) == true }
    static func isGone(_ x: J) -> Bool { (x.o["gone"] as? Bool) == true }
    static func whoName(_ x: J?) -> String {
        if let x, isGone(x) { return I18n.t("탈퇴한 회원") }
        return x?.s("byName") ?? ""
    }
    static func lastRegion() -> String { PStore.get("bt_talkreg") ?? "" }
    static func setLastRegion(_ r: String) { PStore.set("bt_talkreg", r) }
}
