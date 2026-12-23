import Foundation
import SwiftUI
import FirebaseFirestore

/*
 * ★ 중고 장터 — 옛 앱 MARKET_CATS · MARKET_STATES · MARKET_HIDE_AT · catName · stateName · canDelItem · canEditItem ·
 *   marketFirstNotice · priceText · itemMatch · window.__market 그대로 (index.html 39686~40000 · 53810). 안드로이드 data/Market.kt 와 같다.
 *   ★ 여기는 돈이 오간다. 사기가 가장 많이 생기는 자리다.
 *     고지 · 안전거래 안내 · 신고와 자동 숨김을 기능보다 먼저 챙긴다 (옛 앱 머리말).
 */
@MainActor
enum Market {
    struct C { let v: String; let name: String; var sub = "" }
    static let CATS = [
        C(v: "boat", name: "배", sub: "요트·보트·낚싯배"),
        C(v: "engine", name: "엔진·추진", sub: "선외기·선내기·프로펠러"),
        C(v: "sail", name: "세일·로프", sub: "돛·시트·러닝리깅"),
        C(v: "elec", name: "전자장비", sub: "플로터·레이더·오토파일럿·무전기"),
        C(v: "safety", name: "안전장비", sub: "구명조끼·구명뗏목·소화기"),
        C(v: "fish", name: "낚시장비", sub: "릴·로드·전동릴"),
        C(v: "etc", name: "그 밖", sub: "계류·정비 용품 등")]
    static let STATES = [C(v: "sale", name: "판매중"), C(v: "hold", name: "예약중"), C(v: "done", name: "판매완료")]
    static let HIDE_AT = 3      // 신고가 이만큼 쌓이면 목록에서 내린다

    static func catName(_ v: String?) -> String { I18n.t(CATS.first { $0.v == v }?.name ?? "그 밖") }
    static func stateName(_ v: String?) -> String { I18n.t(STATES.first { $0.v == v }?.name ?? "판매중") }
    static func canDel(_ m: J?) -> Bool {
        guard let m else { return false }
        let me = Me.uid()
        if !me.isEmpty && m.s("by") == me { return true }
        return News.shared.isAdmin("postDel")
    }
    static func canEdit(_ m: J?) -> Bool { canDel(m) }
    static func isHidden(_ m: J) -> Bool { (m.o["hidden"] as? Bool) == true }

    // 처음 들어올 때 한 번은 눈으로 읽게 한다 (옛 앱 marketFirstNotice)
    static func firstNotice() {
        if PStore.get("bt_market_ok") == "y" { return }
        Say.tell(I18n.t("중고 장터를 여시기 전에 알려 드립니다.\n\n")
            + I18n.t("뱃일은 거래의 당사자가 아닙니다. 자리를 빌려줄 뿐이고,\n")
            + I18n.t("물건과 거래에 대한 책임은 판매자와 구매자에게 있습니다.\n\n")
            + I18n.t("물건을 보기 전에 돈부터 보내지 마세요.\n")
            + I18n.t("배·엔진은 직접 가서 시운전까지 보고 판단하세요.\n\n")
            + I18n.t("이상한 글은 신고해 주세요. 신고가 쌓이면 자동으로 내려갑니다."), big: true)
        PStore.set("bt_market_ok", "y")
    }
    // 가격을 사람이 읽게 (옛 앱 priceText) — ★ 4.102 「원」 을 못 박지 않는다. 올린 사람 나라의 단위를 쓴다
    static func priceText(_ m: J?) -> String {
        guard let m else { return "" }
        if Pub.truthy(m.o["free"]) { return I18n.t("무료 나눔") }
        if Pub.truthy(m.o["offer"]) { return I18n.t("가격 제안") }
        guard let n = Pub.num(m.o["price"]), n.isFinite, n > 0 else { return "" }
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.maximumFractionDigits = 3
        return (nf.string(from: NSNumber(value: n)) ?? Oth.jsNum(n)) + Gear.curOf(m)
    }
    // 목록에서 바로 거르는 말 (옛 앱 itemMatch)
    static func match(_ m: J, _ q: String?) -> Bool {
        let t0 = (q ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        if t0.isEmpty { return true }
        return [m.s("title"), m.s("note"), catName(m.s("cat")), m.s("region"), Place.text(m)].contains { ($0 ?? "").lowercased().contains(t0) }
    }

    // ── 문 (옛 앱 window.__market)
    static func list(_ more: Bool) async throws -> Pages.Page { try await Pages.list("market", "ts", more) }
    // 받아 둔 것 + 이어 받기 (옛 앱 marketMore · listMore)
    static func more() async {
        do {
            let r = try await list(true)
            Lists.set("market", Lists.rows("market") + r.rows, r.done)
        } catch {
            Say.tell(I18n.t("더 불러오지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    nonisolated private static func fsFind(_ grams: [String], _ n: Int) async throws -> String {
        let snap = try await Firestore.firestore().collection("market").whereField("kw", arrayContainsAny: Array(grams.prefix(10))).limit(to: n).getDocuments()
        let rows: [[String: Any]] = snap.documents.map { d in
            var o = Talk.plain(d.data()) as? [String: Any] ?? [:]
            o["id"] = d.documentID
            return o
        }
        return JSONText.str(["rows": rows])
    }
    // ★ 물건 이름·올린 사람으로 찾기 (글판·정박지와 같은 길)
    static func find(_ grams: [String], _ n: Int = 60) async throws -> [J] {
        if grams.isEmpty { return [] }
        let s = try await fsFind(grams, n)
        return Pages.e2eHide(((JSONText.obj(s)["rows"] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) })
    }
    nonisolated private static func fsPut(_ id: String, _ txt: String, _ merge: Bool) async throws {
        try await Firestore.firestore().collection("market").document(id).setData(JSONText.obj(txt), merge: merge)
    }
    nonisolated private static func fsDel(_ id: String) async throws {
        try await Firestore.firestore().collection("market").document(id).delete()
    }
    @discardableResult static func put(_ body0: [String: Any]) async throws -> String {
        let body = Pages.e2eMark(body0)
        let id = Val.str(body["id"])
        try await fsPut(id, JSONText.str(body), false)
        Lists.drop("market")
        return id
    }
    static func edit(_ id: String, _ patch: [String: Any]) async throws {
        try await fsPut(id, JSONText.str(patch), true)
        Lists.drop("market")
    }
    static func del(_ id: String) async throws {
        try await fsDel(id)
        Lists.drop("market")
    }
    // 새 물건의 번호 (옛 앱 'mk' + 시간 36진 + 덤 4자)
    static func newId() -> String {
        let abc = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        return "mk" + String(Int64(Date().timeIntervalSince1970 * 1000), radix: 36) + String((0..<4).map { _ in abc.randomElement()! })
    }
}
