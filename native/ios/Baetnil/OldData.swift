import Foundation
import GRDB

// ★ HANDOFF 11 — 로그인 없이 쓰던 옛 사용자 자료 옮기기.
//   새 앱은 옛 앱과 같은 번호(kr.baetnil.app)로 그 자리에 깔린다. 옛 앱 기록은 이 기기의 웹 저장소에 남아 있다.
//   숨은 화면(OldWeb)이 그것을 읽어 오면 여기서 폰 DB 와 설정에 옮긴다. 한 번만 한다.
//   ★ 새 앱에 이미 있는 배 · 설정은 덮지 않는다. 빈 자리만 채운다.
//   ★ 옛 앱이 기록을 읽던 순서 그대로다 (initStorage · loadBoatData):
//     IndexedDB 'baetnil' kv 의 boats · curboat · <칸>@<배> (없으면 배가 하나뿐이던 시절의 <칸>),
//     IndexedDB 를 못 열던 기기는 localStorage 의 bt_boats · bt_items · bt_<칸>.
@MainActor
enum OldData {
    private static let DONE = "bt_oldmoved"
    static func needed() -> Bool { UserDefaults.standard.string(forKey: DONE) == nil }

    // 기록은 아래에서 따로 옮긴다. 정박지 꾸러미는 새 앱이 파일로 받고, 항적 기록 중 표는 새 앱 꼴이 다르다.
    private static let REC_KEYS: Set<String> = ["bt_items", "bt_trash", "bt_maint", "bt_repair", "bt_voyage", "bt_fuel", "bt_runs", "bt_boats",
        "bt_curboat", "bt_contacts", "bt_vdocs", "bt_checkt", "bt_mrtrash", "bt_lockers", "bt_shapes", "bt_posts", "bt_reviews",
        "bt_scheds", "bt_dgimgs", "bt_unlocked", "bt_welcome", "bt_locked"]
    private static let SKIP_PRE = ["bt_spotpack_", "bt_trk"]

    // 옛 앱 migrate — 물품 한 줄을 지금 꼴로 (사진 한 장 photo → photos, 빈 칸 채우기)
    private static func migrateItem(_ i: [String: Any]) -> [String: Any] {
        if (i["gone"] as? Bool) == true { return i }
        var o: [String: Any] = ["box": false, "parentId": NSNull(), "unit": ""]
        for (k, v) in i { o[k] = v }
        if let p = i["photos"] as? [Any] { o["photos"] = p }
        else if let p = i["photo"], !(p is NSNull), !((p as? String)?.isEmpty ?? false) { o["photos"] = [p] }
        else { o["photos"] = [Any]() }
        o["unit"] = (i["unit"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? ""
        o.removeValue(forKey: "photo")
        return o
    }

    /// 옮긴 배 수. 글자를 못 읽으면 -1 (다음에 켤 때 다시 한다)
    @discardableResult
    static func apply(_ text: String) -> Int {
        guard let d = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else { return -1 }
        let ls = d["ls"] as? [String: Any] ?? [:]
        let kv = d["kv"] as? [String: Any] ?? [:]
        let idb = (d["idb"] as? Bool) == true
        let ud = UserDefaults.standard
        func lsStr(_ k: String) -> String? { ls[k] as? String }
        func lsArr(_ k: String) -> Any? { lsStr(k).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } }
        func arr(_ e: Any?) -> [[String: Any]] { (e as? [Any])?.compactMap { $0 as? [String: Any] } ?? [] }
        func idOf(_ v: Any?) -> String? {
            if let s = v as? String { return s }
            if let n = v as? NSNumber { return n.stringValue }
            return nil
        }

        // ① 기기 칸 — 이름이 같다 (새 앱도 옛 앱 localStorage 이름을 그대로 쓴다)
        for (k, v) in ls {
            guard let s = v as? String, k.hasPrefix("bt_"), !REC_KEYS.contains(k), !SKIP_PRE.contains(where: { k.hasPrefix($0) }), s.count <= 200_000 else { continue }
            if ud.object(forKey: k) == nil { ud.set(s, forKey: k) }
        }
        let st = Store.shared
        if let v = ud.string(forKey: "bt_theme") { st.theme = v }      // 화면 · 글자 크기는 켤 때 읽어 둔 값이라 다시 맞춘다
        if let v = ud.string(forKey: "bt_fs") { st.size = v }
        // 옛 앱은 글자로, 새 앱은 참·거짓으로 담는 두 칸
        if lsStr("bt_welcome") == "done", ud.object(forKey: "bt_welcome") == nil { ud.set(true, forKey: "bt_welcome") }
        if let u = lsStr("bt_unlocked"), ud.object(forKey: "bt_locked") == nil { st.setLocked(u == "0") }

        // ② 배와 기록
        let boats = arr(idb ? kv["boats"] : lsArr("bt_boats"))
        let ids = boats.compactMap { idOf($0["id"]) }
        let want = idb ? idOf(kv["curboat"]) : lsStr("bt_curboat")
        let cur = want.flatMap { ids.contains($0) ? $0 : nil } ?? ids.first
        let have = Set((try? st.db.q.read { d in try BoatRow.fetchAll(d).map { $0.id } }) ?? [])
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        var boatRows: [BoatRow] = []
        var recs: [Rec] = []
        for b in boats {
            guard let id = idOf(b["id"]), !have.contains(id) else { continue }   // 새 앱에 이미 있는 배는 건드리지 않는다
            // 주인이 없는 배 = 로그인 없이 혼자 쓰던 배. 기록이 이 기기에만 있으니 로그인하면 올라가도록 「고친 것」 으로 둔다.
            //   주인이 있는 배는 클라우드에 있다. 로그인하면 클라우드 것과 맞춘다 (덮지 않는다).
            let solo = (b["members"] as? [String: Any] ?? [:]).isEmpty
            boatRows.append(BoatRow(id: id, json: JSONText.str(b), updatedAt: now, dirty: false))
            for coll in Cloud.colls {
                let nm = coll == "items" ? "all" : coll
                var v: Any? = idb ? kv["\(nm)@\(id)"] : nil
                // 배별 칸에 없으면 배가 하나뿐이던 시절의 칸 (옛 앱 loadBoatData get) — 지금 배만
                if (v == nil || v is NSNull), id == cur { v = idb ? kv[nm] : lsArr(coll == "items" ? "bt_items" : "bt_\(coll)") }
                var list = arr(v)
                if coll == "items" || coll == "trash" { list = list.map(migrateItem) }
                for o in list {
                    guard let rid = idOf(o["id"]) else { continue }
                    recs.append(Rec(boatId: id, coll: coll, id: rid, json: JSONText.str(o), updatedAt: now, dirty: solo, deleted: false))
                }
            }
        }
        if !boatRows.isEmpty {
            let br = boatRows, rr = recs
            do {
                try st.db.q.write { d in
                    for r in br { try r.save(d) }
                    for r in rr { try r.save(d) }
                }
            } catch { return -1 }
            if let cur, boatRows.contains(where: { $0.id == cur }) { st.pick(cur) }
        }
        ud.set("1", forKey: DONE)
        return boatRows.count
    }
}
