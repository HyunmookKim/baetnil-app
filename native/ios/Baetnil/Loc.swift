import Foundation
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore

// ★ 위치정보 — 옛 앱 index.html 의 locOK · locSet · locAsk · locSignedIn · locMay 와
//   위치정보 이용·제공사실 확인자료(lgAdd · lgTrack · lgPrune · lgPush · pushAgree) 를 그대로 옮긴 것. 안드로이드 Loc.kt 와 같다.
//   (위치정보법 제15조·제16조 제2항·제18조 — 동의 없이는 안 받고, 받은 사실은 6개월 남긴다. 좌표는 넣지 않는다)
@MainActor
enum Loc {
    private static let LEGAL_VER = "2.2"
    private static let LG_KEEP_D = 180.0     // 6개월 — 위치정보법 제16조 제2항
    private static let LG_MAX = 3000
    /// 로그인 화면으로 가는 길 (옛 openAccount) — 앱 뿌리가 걸어 둔다
    static var toLogin: (() -> Void)?

    private static func now() -> String { Track.iso(Int64((Date().timeIntervalSince1970 * 1000).rounded(.down))) }
    private static func agree() -> [String: Any]? {
        guard let s = UserDefaults.standard.string(forKey: "bt_agree") else { return nil }
        return (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any]
    }
    /// 옛 needAgree — 동의한 판을 기억한다. 판이 올라가면 다시 받는다
    static func need() -> Bool { (agree()?["ver"] as? String) != LEGAL_VER }
    /// 옛 doAgree — { ver, at, loc } 를 그대로 남긴다
    static func agreeSave(_ loc: Bool) {
        let a: [String: Any] = ["ver": LEGAL_VER, "at": now(), "loc": loc]
        UserDefaults.standard.set(JSONText.str(a), forKey: "bt_agree")
    }
    /// 옛 locOK
    static func ok() -> Bool { (agree()?["loc"] as? Bool) == true }
    /// 옛 locSet — 켜고 끄기. 끄는 것이 곧 철회다 (법 제24조 제1항)
    @discardableResult static func set(_ on: Bool) -> Bool {
        let t = now()
        var a = agree() ?? ["ver": LEGAL_VER, "at": t]
        a["loc"] = on; a["locAt"] = t
        UserDefaults.standard.set(JSONText.str(a), forKey: "bt_agree")
        lgAdd("동의·철회", on ? "위치정보 수집에 동의" : "위치정보 수집 동의 철회")
        Task { await pushAgree() }
        return on
    }
    /// 옛 locAsk — 동의를 안 했을 때 그 자리에서 묻는다
    static func ask(_ quiet: Bool) async -> Bool {
        if ok() { return true }
        if quiet { return false }
        let yes = await Say.ask(I18n.t("위치정보 이용에 동의하셔야 현재 위치를 확인할 수 있습니다.\n\n동의하시겠습니까?\n(메뉴 › 설정 › 약관 · 개인정보 › 위치정보 이용약관에서 언제든 동의하거나 철회할 수 있습니다.)"), ok: I18n.t("동의하기"))
        if !yes { return false }
        set(true)
        return true
    }
    /// 옛 locMay — 로그인과 동의, 둘 다 있어야 한다
    static func may(_ quiet: Bool) async -> Bool {
        if Login.user == nil {
            if !quiet, await Say.ask(I18n.t("현재 위치는 로그인하신 분만 사용할 수 있습니다.\n\n로그인하시겠습니까?\n(로그인하지 않아도 지도에서 위치를 직접 지정할 수 있습니다.)"), ok: I18n.t("로그인")) { toLogin?() }
            return false
        }
        return await ask(quiet)
    }

    // ══ 확인자료 (옛 lgLoad · lgSave · lgPrune · lgAdd · lgTrack · lgPush)
    private static func load() -> [[String: Any]] {
        guard let s = UserDefaults.standard.string(forKey: "bt_loclog"),
              let a = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [Any] else { return [] }
        return a.compactMap { $0 as? [String: Any] }
    }
    // 오래된 것을 버리고 최근 것부터 — 날짜가 없는 줄은 버린다
    private static func prune(_ rows: [[String: Any]]) -> [[String: Any]] {
        let cut = Date().timeIntervalSince1970 * 1000 - LG_KEEP_D * 864e5
        return rows.filter { r in (Track.ms((r["ts"] as? String) ?? "")).map { Double($0) >= cut } ?? false }
            .sorted { ((($0["ts"] as? String) ?? "") > (($1["ts"] as? String) ?? "")) }
    }
    private static func save(_ rows: [[String: Any]]) {
        let d = (try? JSONSerialization.data(withJSONObject: rows)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        UserDefaults.standard.set(d, forKey: "bt_loclog")
    }
    // ★ 수집요청인 — 언제나 본인이다 (옛 lgWho)
    private static func who() -> String {
        guard let u = Login.user else { return "본인" }
        let n = (u.displayName ?? u.email ?? "").trimmingCharacters(in: .whitespaces)
        let nn = n.isEmpty ? I18n.t("이름 미등록") : n
        return nn.isEmpty ? (u.uid.isEmpty ? "본인" : u.uid) : "\(nn)(\(u.uid))"
    }
    private static var seq = 0
    /// 한 줄 남긴다. k = 수집 · 이용 · 제공 · 접근 · 동의·철회, w = 무엇에 썼는지. 좌표를 받을 자리가 없다.
    static func lgAdd(_ k: String, _ w: String, n: Int = 0, from: String? = nil, to: String? = nil, how: String? = nil, every: String? = nil) {
        seq += 1
        var row: [String: Any] = ["id": String(Int64(Date().timeIntervalSince1970 * 1000)) + "-" + String(seq, radix: 36),
                                  "ts": now(), "k": k.isEmpty ? "수집" : k, "w": w, "who": who()]
        if let how { row["how"] = how } else if k == "수집" { row["how"] = "단말기 GPS" }
        if n > 0 { row["n"] = n }
        if let from, !from.isEmpty { row["from"] = from }
        if let to, !to.isEmpty { row["to"] = to }
        if let every, !every.isEmpty { row["every"] = every }
        save(Array(prune([row] + load()).prefix(LG_MAX)))
        schedUp()
    }
    /// ★ 항적 한 묶음 — 「켠 시각 ~ 끈 시각 ~ 점 몇 개」 한 줄 (옛 lgTrack)
    static func lgTrack(_ from: String, _ to: String, _ n: Int) {
        lgAdd("수집", "항해 항적 기록", n: n, from: from, to: to, how: "단말기 GPS · 이어서 기록", every: Trk.intLabel(Trk.intSec()) + "마다")
    }
    // 클라우드에는 몰아서 올린다 (옛 lgSchedUp — 10초 뒤)
    private static var upTask: Task<Void, Never>?
    private static func schedUp() {
        if upTask != nil { return }
        upTask = Task { try? await Task.sleep(nanoseconds: 10_000_000_000); upTask = nil; await push() }
    }
    private static var fbUser: User? { FirebaseApp.app() != nil ? FirebaseAuth.Auth.auth().currentUser : nil }
    // 옛 lgPush · __loclog.put — loclog/{uid}/rows
    static func push() async {
        guard let uid = fbUser?.uid else { return }
        let wait = Array(load().filter { ($0["up"] as? Bool) != true }.prefix(200))
        if wait.isEmpty { return }
        let fdb = Firestore.firestore()
        let b = fdb.batch()
        var ids = Set<String>()
        for o in wait {
            guard let id = o["id"] as? String else { continue }
            ids.insert(id)
            b.setData(["id": id, "ts": (o["ts"] as? String) ?? "", "k": (o["k"] as? String) ?? "", "w": (o["w"] as? String) ?? "",
                       "n": (o["n"] as? NSNumber)?.intValue ?? 0, "from": (o["from"] as? String) ?? "", "to": (o["to"] as? String) ?? ""],
                      forDocument: fdb.collection("loclog").document(uid).collection("rows").document(id))
        }
        do { try await b.commit() } catch { return }
        save(load().map { o in var x = o; if let id = o["id"] as? String, ids.contains(id) { x["up"] = true }; return x })
    }
    // 옛 pushAgree — 확인자료도 올리고, 동의 기록을 명부(users)에 남긴다. 이메일은 담지 않는다.
    static func pushAgree() async {
        await push()
        guard let a = agree(), let u = fbUser else { return }
        try? await Firestore.firestore().collection("users").document(u.uid).setData([
            "uid": u.uid, "name": u.displayName ?? "", "email": FieldValue.delete(), "ts": now(),
            "agreeVer": (a["ver"] as? String) ?? "", "agreeAt": (a["at"] as? String) ?? "", "agreeLoc": (a["loc"] as? Bool) == true], merge: true)
    }
}
