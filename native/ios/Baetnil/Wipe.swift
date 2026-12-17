import Foundation
import WebKit
import GRDB
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore

// ★ 검수 8 — 운영자가 보는 배 목록 한 줄 (옛 앱 boatIndexBody · __boatIndex.put/del · ensureBoatIndex, 5.18). 안드로이드 Wipe.kt 와 같다.
//   공개하지 않은 배도 운영자가 있다는 것은 알아야 한다. 기록은 담지 않는다 — 이름 · 선종 · 선주 · 인원 · 만든 날만.
enum BoatIdx {
    private static func me() -> String? { FirebaseApp.app() != nil ? Auth.auth().currentUser?.uid : nil }
    // 옛 ownerRank — 등급 중 owner 표시가 있는 것 (pos 순)
    private static func ownerRank(_ b: [String: Any]) -> [String: Any]? {
        let rk = b["ranks"] as? [String: Any] ?? [:]
        let list: [[String: Any]] = rk.compactMap { k, v in
            guard var o = v as? [String: Any] else { return nil }
            if o["id"] == nil { o["id"] = k }
            return o
        }
        func pos(_ o: [String: Any]) -> Double { (o["pos"] as? NSNumber)?.doubleValue ?? 0 }
        return list.sorted { pos($0) < pos($1) }.first { ($0["owner"] as? Bool) == true }
    }
    static func body(_ b: [String: Any]) -> [String: Any]? {
        if Val.str(b["id"]).isEmpty { return nil }
        let mem = b["members"] as? [String: Any] ?? [:]
        let own = ownerRank(b).map { Val.str($0["id"]) }
        let ownUid = own.flatMap { o in mem.first { Val.str($0.value) == o }?.key } ?? ""
        let names = b["memberNames"] as? [String: Any] ?? [:]
        return ["name": Val.str(b["name"]), "type": Val.str(b["type"]),
                "owner": ownUid, "ownerName": Val.str(names[ownUid]),
                "memberN": mem.count,
                "createdAt": b["createdAt"] ?? NSNull(), "updatedAt": ISO8601DateFormatter.ms.string(from: Date())]
    }
    // 옛 __boatIndex.put — 배를 클라우드에 저장할 때마다 (안 돼도 배 저장은 된 것이다)
    @discardableResult static func put(_ b: [String: Any]) async -> Bool {
        guard me() != nil, let body = body(b) else { return false }
        do { try await Firestore.firestore().collection("boatIndex").document(Val.str(b["id"])).setData(body); return true } catch { return false }
    }
    static func del(_ id: String) async {
        guard FirebaseApp.app() != nil else { return }
        try? await Firestore.firestore().collection("boatIndex").document(id).delete()
    }
    // 옛 ensureBoatIndex — 켤 때 한 번, 내가 선주인 배의 줄을 맞춘다 (5.18 전에 만든 배도 목록에 오르게)
    nonisolated(unsafe) private static var done = false
    static func ensure(_ boats: [[String: Any]]) async {
        if done || me() == nil { return }
        done = true
        for b in boats where Perm.myRank(J(o: b))?.b("owner") == true { await put(b) }
    }
}

// 파이어스토어 값 → 글(JSON)로 옮길 수 있는 값 (사진 주소를 찾으려고)
private func wPlain(_ v: Any) -> Any {
    if let t = v as? Timestamp { return Track.iso(Int64(t.dateValue().timeIntervalSince1970 * 1000)) }
    if let m = v as? [String: Any] { return m.mapValues { wPlain($0) } }
    if let a = v as? [Any] { return a.map { wPlain($0) } }
    if v is String || v is NSNumber || v is NSNull { return v }
    return "\(v)"
}
private func wUrls(_ data: [String: Any]?) -> [String] {
    guard let data, let o = wPlain(data) as? [String: Any] else { return [] }
    var out = Photos.urlsOf(J(o: o))
    if let intro = o["intro"] as? [Any] { out += Photos.urlsOf(J(o: ["blocks": intro])) }
    return out
}

// ── 배 지우기 (옛 앱 canDelBoat · delBoatData · cloudDelBoat · retryBoatDels · __delBoat)
enum BoatDel {
    private static let PEND = "bt_boatdel"
    private static let SUBS = ["all","items","trash","maint","repair","voyage","fuel","runs",
        "contacts","vdocs","checkt","mrtrash","lockers","shapes","posts","dgimgs","reviews","scheds","meta"]
    private static func me() -> String? { FirebaseApp.app() != nil ? Auth.auth().currentUser?.uid : nil }

    // 옛 boatOwnedBy — 로그인 안 했거나 아직 클라우드에 안 올라간 배는 내 것이다. 아니면 선주 등급이어야 한다
    static func canDel(_ b: J?) -> Bool {
        guard let b else { return false }
        guard let uid = me() else { return true }
        let mem = b.o["members"] as? [String: Any] ?? [:]
        if mem.isEmpty { return true }
        guard let rid = mem[uid].map({ Val.str($0) }), !rid.isEmpty else { return false }
        if let rk = (b.o["ranks"] as? [String: Any])?[rid] as? [String: Any] { return (rk["owner"] as? Bool) == true }
        return rid == "owner"
    }

    private static func pend() -> [String] {
        (UserDefaults.standard.stringArray(forKey: PEND) ?? []).filter { !$0.isEmpty }
    }
    private static func savePend(_ s: [String]) {
        var seen = Set<String>(); let u = s.filter { seen.insert($0).inserted }
        UserDefaults.standard.set(u, forKey: PEND)
    }

    // 옛 delBoatData — 이 기기에서 그 배의 기록을 모두 지운다
    static func local(_ id: String) async {
        try? await LocalDb.shared.q.write { d in
            try Rec.filter(Column("boatId") == id).deleteAll(d)
            try d.execute(sql: "DELETE FROM syncstate WHERE boatId = ?", arguments: [id])
            _ = try BoatRow.deleteOne(d, key: id)
        }
        UserDefaults.standard.removeObject(forKey: "bt_check2_" + id)
    }

    // 옛 __delBoat — 딸린 기록 · 사진까지 지운다. "denied" 는 내 배가 아니거나 이미 없는 배
    private static func cloudOnce(_ id: String) async -> String {
        guard me() != nil else { return "fail" }
        let db = Firestore.firestore()
        let ref = db.collection("boats").document(id)
        var photos: [String] = []
        if let bd = try? await ref.getDocument(), bd.exists { photos += wUrls(bd.data()) }
        // ★ 5.18 — 열여덟 갈래를 한꺼번에 지운다 (하나씩 하면 느리고, 그 사이 앱을 닫으면 배 문서가 남는다)
        let found = await withTaskGroup(of: [String].self) { g -> [String] in
            for name in SUBS {
                g.addTask {
                    let fs = Firestore.firestore()
                    guard let snap = try? await fs.collection("boats").document(id).collection(name).getDocuments() else { return [] }
                    var urls: [String] = []
                    for d in snap.documents { urls += wUrls(d.data()) }
                    var i = 0
                    while i < snap.documents.count {
                        let b = fs.batch()
                        for d in snap.documents[i..<min(i + 200, snap.documents.count)] { b.deleteDocument(d.reference) }
                        try? await b.commit()
                        i += 200
                    }
                    return urls
                }
            }
            var all: [String] = []
            for await u in g { all += u }
            return all
        }
        photos += found
        await BoatIdx.del(id)       // 배를 지우기 전에 — 지운 뒤에는 선주인지 가릴 수 없다
        do { try await ref.delete() } catch {
            let e = error as NSError
            return e.domain == FirestoreErrorDomain && e.code == FirestoreErrorCode.permissionDenied.rawValue ? "denied" : "fail"
        }
        await Wipe.dropMinePhotos(photos)     // 배가 지워진 뒤에 — 못 지운 배의 사진을 먼저 치우면 기록이 깨진다
        return "ok"
    }
    // 옛 cloudDelBoat — 지울 배를 적어 두고, 다 지워질 때까지 켤 때마다 다시 지운다
    @discardableResult static func cloud(_ id: String) async -> Bool {
        savePend(pend() + [id])
        let r = await cloudOnce(id)
        if r == "ok" || r == "denied" { savePend(pend().filter { $0 != id }); return true }
        return false
    }
    static func retry() async {
        if me() == nil { return }
        for id in pend() { await cloud(id) }
    }
}

// ── 계정 지우기 (옛 앱 openWipe · doWipe · wipeLocal · window.__account)
//   스토어 두 곳 다 「앱 안에서 계정을 지울 수 있을 것」 을 요구한다.
enum Wipe {
    static let WORD = "계정을 삭제합니다"
    private static func me() -> String? { FirebaseApp.app() != nil ? Auth.auth().currentUser?.uid : nil }

    // 옛 wipeWordOk — 외국어 사용자는 자기 말로 적어도 받는다
    static func wordOk(_ v: String, _ tWord: String) -> Bool {
        func n(_ x: String) -> String {
            var s = x.trimmingCharacters(in: .whitespacesAndNewlines)
            s = s.replacingOccurrences(of: "[.。!！]+$", with: "", options: .regularExpression)
            s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            return s.lowercased()
        }
        let got = n(v)
        return !got.isEmpty && (got == n(WORD) || got == n(tWord))
    }

    // 옛 keepPhotoSet · dropMinePhotos — 내 커뮤니티 글에 들어간 사진은 남긴다 (정비 기록을 글에 넣으면 같은 주소를 쓴다)
    static func dropMinePhotos(_ urls: [String]) async {
        if urls.isEmpty { return }
        var keep = Set<String>()
        if let uid = me(), let snap = try? await Firestore.firestore().collection("community").whereField("by", isEqualTo: uid).getDocuments() {
            for d in snap.documents { keep.formUnion(wUrls(d.data())) }
        }
        await Photos.dropWait(urls.filter { !keep.contains($0) })
    }

    struct Cnt: Sendable { let del: Int; let keep: Int; let cmt: Int }
    // 옛 __account.minePosts — 세거나(del=false) 탈퇴 처리한다(del=true)
    //   커뮤니티 글 · 댓글은 남기고 글쓴이를 「탈퇴한 회원」 으로 (이름을 비우고 gone). 못 비우면 지운다.
    //   정박지 · 중고 장터는 지운다.
    static func minePosts(_ del: Bool) async throws -> Cnt {
        guard let uid = me() else { return Cnt(del: 0, keep: 0, cmt: 0) }
        let fs = Firestore.firestore()
        var d = 0, k = 0, c = 0
        var photos: [String] = []
        for name in ["spots", "market"] {
            let snap = try await fs.collection(name).whereField("by", isEqualTo: uid).getDocuments()
            for doc in snap.documents {
                if del, (try? await doc.reference.delete()) != nil { photos += wUrls(doc.data()) }
                d += 1
            }
        }
        if del { await dropMinePhotos(photos) }
        let cs = try await fs.collection("community").whereField("by", isEqualTo: uid).getDocuments()
        for doc in cs.documents {
            k += 1
            if !del { continue }
            let kw = Kw.of(Val.str(doc.data()["title"]))
            do { try await doc.reference.updateData(["byName": "", "boatName": "", "gone": true, "kw": kw]) }
            catch { try? await doc.reference.delete() }
        }
        let cm = try await fs.collectionGroup("comments").whereField("by", isEqualTo: uid).getDocuments()
        for doc in cm.documents {
            c += 1
            if !del { continue }
            do { try await doc.reference.updateData(["byName": "", "gone": true]) }
            catch { try? await doc.reference.delete() }
        }
        return Cnt(del: d, keep: k, cmt: c)
    }
    // 옛 __account.wipeUserDoc — 명부 · 지점 · 소개
    static func userDoc() async {
        guard let uid = me() else { return }
        for c in ["users", "userPrefs", "profiles"] { try? await Firestore.firestore().collection(c).document(uid).delete() }
    }
    // 옛 __account.removeAuth — 오래된 로그인으로는 못 지운다 → "relogin"
    static func removeAuth() async -> String {
        guard FirebaseApp.app() != nil, let u = Auth.auth().currentUser else { return "none" }
        do { try await u.delete(); return "ok" } catch {
            let e = error as NSError
            return e.code == AuthErrorCode.requiresRecentLogin.rawValue ? "relogin" : "fail"
        }
    }
    // 옛 wipeLocal — 이 기기에 남은 것 (bt_ 칸 · IndexedDB 'baetnil' · 사진 저장분).
    //   ★ 옛 앱 웹 저장소도 지운다 — 남겨 두면 다시 켤 때 옛 자료 옮기기가 지운 계정의 기록을 되살린다.
    @MainActor static func local() async {
        try? await LocalDb.shared.q.write { d in
            try Rec.deleteAll(d); try BoatRow.deleteAll(d); try d.execute(sql: "DELETE FROM syncstate")
        }
        let ud = UserDefaults.standard
        for k in ud.dictionaryRepresentation().keys where k.hasPrefix("bt_") { ud.removeObject(forKey: k) }
        ud.set("1", forKey: "bt_oldmoved2")
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        Photos.wipeKept()
        let fs = Firestore.firestore()
        try? await fs.terminate()
        try? await fs.clearPersistence()
    }
}
