import Foundation
import FirebaseFirestore

// ★ 날씨 지점 — 안드로이드 data/Spots.kt 와 같다 (옛 앱 wxSpots · wxCur · wxPick · wxUseGPS · wxSpotSave · wxDelSpot · syncPortSpot · wxPrefPush · wxPrefPull).
//   · 지점 하나 = { id, name, lat, lon, region }. 홈포트에서 저절로 생긴 것은 'port@배id', 사람이 만든 것은 's'+시각, 현재 위치는 'gps'.
//   · 담는 칸은 옛 앱 pKey 그대로 — 로그인했으면 'bt_spots_<uid>' · 'bt_wxcur_<uid>', 아니면 접미사 없는 칸.
//     로그인한 그때 접미사 없는 칸을 그 계정 칸으로 옮기고 지운다(옛 pMigrate). 나갈 때 접미사 없는 칸을 치운다(옛 pWipeDevice).
//   · 클라우드: userPrefs/{uid} 에 { uid, ts, spots, wxcur } 를 합쳐 쓴다(merge). 바뀌면 1.5초 모았다가 한 번 올린다.
//     받기는 로그인한 그때 한 번(+4초 뒤 한 번 더) — 기기 것과 **합친다**(같은 id 는 기기 것을 둔다).
private struct PrefsGot: Sendable { let spots: String; let wxcur: String? }

@MainActor
final class Spots: ObservableObject {
    static let shared = Spots()
    /** 지점이나 보는 곳이 바뀔 때마다 하나씩 오른다 — 화면이 다시 그리도록 */
    @Published private(set) var ver = 0
    private static let KEYS = ["bt_spots", "bt_wxcur"]
    private static let HAT_NEAR_KM = 200.0
    private let ud = UserDefaults.standard

    private var uid: String? { Login.user?.uid }
    // 옛 앱 pKey
    private func pKey(_ k: String) -> String { uid.map { k + "_" + $0 } ?? k }
    // 옛 앱 pMigrate — 반드시 지운다(남기면 다음 사람이 물려받는다)
    private func migrate() {
        guard let u = uid else { return }
        for k in Spots.KEYS {
            guard let old = ud.string(forKey: k) else { continue }
            if ud.string(forKey: k + "_" + u) == nil { ud.set(old, forKey: k + "_" + u) }
            ud.removeObject(forKey: k)
        }
    }
    // 옛 앱 pWipeDevice — 로그아웃할 때 계정에 안 붙은 채 남은 칸을 치운다
    func wipeDevice() { for k in Spots.KEYS { ud.removeObject(forKey: k) }; pulled = nil; ver += 1 }

    private func read(_ k: String) -> Any? {
        migrate()
        guard let s = ud.string(forKey: pKey(k)) else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(s.utf8), options: [.fragmentsAllowed])
    }
    private func write(_ k: String, _ v: Any?) {
        migrate()
        let val: Any = v ?? NSNull()
        let s = JSONSerialization.isValidJSONObject([val]) ? (try? JSONSerialization.data(withJSONObject: val, options: [.fragmentsAllowed])).flatMap { String(data: $0, encoding: .utf8) } : nil
        ud.set(s ?? "null", forKey: pKey(k))
        ver += 1
    }
    private static func ok(_ o: [String: Any]) -> Bool { (o["lat"] as? NSNumber) != nil && (o["lon"] as? NSNumber) != nil }

    // 옛 앱 wxInit
    func list() -> [[String: Any]] { ((read("bt_spots") as? [Any]) ?? []).compactMap { $0 as? [String: Any] }.filter(Spots.ok) }
    private func curStored() -> [String: Any]? { (read("bt_wxcur") as? [String: Any]).flatMap { Spots.ok($0) ? $0 : nil } }
    func cur() -> [String: Any]? { curStored() ?? list().first }
    private func setList(_ l: [[String: Any]]) { write("bt_spots", l); push() }
    private func setCur(_ o: [String: Any]?) { write("bt_wxcur", o) }
    // 옛 앱 restoreData 의 지점 되살리기 — 백업의 보던 곳(wxcur), 없으면 지금 보던 곳이 목록에 있으면 그대로, 아니면 첫 지점
    func restore(_ l: [[String: Any]], _ cur: [String: Any]?) {
        setList(l)
        if let c = cur, let i = c["id"], !(i is NSNull) { setCur(c); return }
        if let s = curStored(), l.contains(where: { Val.str($0["id"]) == Val.str(s["id"]) }) { setCur(s); return }
        setCur(l.first)
    }

    func spot(_ id: String, _ name: String, _ lat: Double, _ lon: Double) -> [String: Any] {
        ["id": id, "name": name, "lat": lat, "lon": lon, "region": Spots.nearestRegion(lat, lon)]
    }

    // 옛 앱 wxNearestRegion — 표(HAT_BUILTIN)에서 가장 가까운 기준지역. 200km 보다 멀면 아무 곳도 고르지 않는다.
    static func nearestRegion(_ lat: Double, _ lon: Double) -> String {
        var best = "", bd = Double.infinity
        for v in Seeds.hatBuiltin() {
            guard let la = (v["lat"] as? NSNumber)?.doubleValue, let lo = (v["lon"] as? NSNumber)?.doubleValue else { continue }
            let dy = (la - lat) * 111.32
            let dx = (lo - lon) * 111.32 * cos(lat * Double.pi / 180)
            let d = hypot(dy, dx)
            if d < bd { bd = d; best = Val.str(v["name"]) }
        }
        return bd <= HAT_NEAR_KM ? best : ""
    }

    // 옛 앱 wxPick
    func pick(_ id: String) { if let s = list().first(where: { Val.str($0["id"]) == id }) { setCur(s) } }
    // 옛 앱 wxUseGPS — 「현재 위치」 는 보는 곳으로만 두고 목록에는 넣지 않는다
    func useGps(_ lat: Double, _ lon: Double, _ name: String) { setCur(spot("gps", name, lat, lon)) }

    // 옛 앱 wxSpotSave — 고치면 이름·자리·기준지역을 바꾸고, 새로 만들면 끝에 붙여 보는 곳으로 둔다
    func save(_ editId: String?, _ name: String, _ lat: Double, _ lon: Double) {
        var l = list()
        if let eid = editId {
            if let i = l.firstIndex(where: { Val.str($0["id"]) == eid }) {
                var s2 = l[i]
                s2["name"] = name; s2["lat"] = lat; s2["lon"] = lon; s2["region"] = Spots.nearestRegion(lat, lon)
                l[i] = s2
                if let c = curStored(), Val.str(c["id"]) == eid { setCur(s2) }
            }
        } else {
            let s2 = spot("s" + String(Int64(Date().timeIntervalSince1970 * 1000)), name, lat, lon)
            l.append(s2)
            setCur(s2)
        }
        setList(l)
    }

    // 옛 앱 wxDelSpot — 보던 지점을 지웠으면 다른 곳으로 옮긴다(빈 화면이 되면 안 된다)
    func delete(_ id: String) {
        let l = list().filter { Val.str($0["id"]) != id }
        setList(l)
        if let c = curStored(), Val.str(c["id"]) == id { setCur(l.first) }
    }

    private static func same(_ a: [String: Any]?, _ b: [String: Any]) -> Bool {
        guard let a else { return false }
        return Val.str(a["id"]) == Val.str(b["id"]) && Val.str(a["name"]) == Val.str(b["name"]) && Val.str(a["region"]) == Val.str(b["region"])
            && (a["lat"] as? NSNumber)?.doubleValue == (b["lat"] as? Double) && (a["lon"] as? NSNumber)?.doubleValue == (b["lon"] as? Double)
    }

    // 옛 앱 syncPortSpot — 배의 홈포트로 날씨 지점(port@배id)을 만들거나 고친다.
    //   ★ 홈포트 '이름' 만 적고 지도를 안 찍었으면 앱 안의 정박지 152곳에서 이름이 맞는 것의 좌표를 쓴다.
    func syncPortSpot(_ b: J?) {
        guard let b, !b.id.isEmpty else { return }
        var la = b.n("lat"), lo = b.n("lon")
        let port = b.s("port") ?? ""
        if (la == nil || lo == nil) && !port.isEmpty {
            let key = port.components(separatedBy: .whitespacesAndNewlines).joined()
            let seed = Seeds.spotSeed()
            func nm(_ x: [String: Any]) -> String { Val.str(x["n"]).components(separatedBy: .whitespacesAndNewlines).joined() }
            let hit = seed.first(where: { nm($0) == key }) ?? (key.count >= 2 ? seed.first(where: { nm($0).hasPrefix(key) }) : nil)
            if let h = hit { la = (h["la"] as? NSNumber)?.doubleValue; lo = (h["lo"] as? NSNumber)?.doubleValue }
        }
        guard let la, let lo else { return }
        let sid = "port@" + b.id
        let bn = b.s("name") ?? ""
        let name = !port.isEmpty ? port : !bn.isEmpty ? bn + " 홈포트" : "홈포트"
        let sp = spot(sid, name, la, lo)
        var l = list()
        let idx = l.firstIndex(where: { Val.str($0["id"]) == sid })
        let c = curStored()
        let curNeeds = c == nil || Val.str(c?["id"]) == sid
        // 이미 같으면 아무것도 하지 않는다 (화면이 그릴 때마다 부르므로 — 올리기를 쌓지 않게)
        if let i = idx, Spots.same(l[i], sp), !curNeeds || Spots.same(c, sp) { return }
        if let i = idx { l[i] = sp } else { l.insert(sp, at: 0) }
        setList(l)
        if curNeeds { setCur(sp) }
    }

    // ── 클라우드 (옛 앱 window.__prefs · wxPrefPush · wxPrefPull)
    private static func text(_ v: Any?) -> String? {
        guard let v, JSONSerialization.isValidJSONObject([v]) else { return nil }
        return (try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed])).flatMap { String(data: $0, encoding: .utf8) }
    }
    nonisolated private static func putPrefs(_ u: String, _ spots: String, _ wxcur: String?) async {
        let sp = (try? JSONSerialization.jsonObject(with: Data(spots.utf8))) ?? []
        let wc: Any = wxcur.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } ?? NSNull()
        let doc: [String: Any] = ["uid": u, "ts": Track.iso(Int64(Date().timeIntervalSince1970 * 1000)), "spots": sp, "wxcur": wc]
        _ = try? await Firestore.firestore().collection("userPrefs").document(u).setData(doc, merge: true)
    }
    nonisolated private static func getPrefs(_ u: String) async -> PrefsGot? {
        guard let d = try? await Firestore.firestore().collection("userPrefs").document(u).getDocument() else { return nil }
        let o = d.data() ?? [:]
        let sp = (o["spots"] as? [Any])?.compactMap { $0 as? [String: Any] }.filter { JSONSerialization.isValidJSONObject($0) } ?? []
        let s = (try? JSONSerialization.data(withJSONObject: sp)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        var w: String? = nil
        if let x = o["wxcur"] as? [String: Any], JSONSerialization.isValidJSONObject(x) { w = JSONText.str(x) }
        return PrefsGot(spots: s, wxcur: w)
    }
    private var pushTask: Task<Void, Never>?
    private func push() {
        pushTask?.cancel()
        pushTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if Task.isCancelled { return }
            guard let u = self.uid else { return }
            let s = Spots.text(self.list()) ?? "[]"
            let c = Spots.text(self.cur())
            await Spots.putPrefs(u, s, c)
        }
    }
    private var pulled: String?
    /** 로그인한 계정이 정해진 그때 한 번 (+4초 뒤 한 번 더) — 옛 앱 wxReload */
    func pullOnce() {
        guard let u = uid, pulled != u else { return }
        pulled = u
        Task { @MainActor in
            await self.pull()
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            await self.pull()
        }
    }
    private func pull() async {
        guard let u = uid, let r = await Spots.getPrefs(u) else { return }
        let far = ((try? JSONSerialization.jsonObject(with: Data(r.spots.utf8))) as? [Any] ?? []).compactMap { $0 as? [String: Any] }
        let mine = list()
        let ids = Set(mine.map { Val.str($0["id"]) })
        let merged = mine + far.filter { !ids.contains(Val.str($0["id"])) && Spots.ok($0) }
        if merged.count != mine.count {
            let noCur = cur() == nil
            write("bt_spots", merged); push()
            if noCur, let w = r.wxcur { setCur(JSONText.obj(w)) }
        }
        // 기기에만 있던 것이 있으면 올려 둔다 (다른 기기가 받을 수 있게)
        if merged.count != far.count { push() }
    }
}
