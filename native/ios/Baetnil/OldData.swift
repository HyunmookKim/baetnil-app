import Foundation
import GRDB

// ★ HANDOFF 11 — 로그인 없이 쓰던 옛 사용자 자료 옮기기.
//   새 앱은 옛 앱과 같은 번호(kr.baetnil.app)로 그 자리에 깔린다. 옛 앱 기록은 이 기기의 웹 저장소에 남아 있다.
//   숨은 화면(OldWeb)이 그것을 읽어 오면 여기서 폰 DB 와 설정에 옮긴다. 한 번만 한다.
//   ★ 새 앱에 이미 있는 설정은 덮지 않는다. 빈 자리만 채운다. 이미 있는 배는 기록을 한 줄씩 합친다 (옛 keepMine).
//   ★ 옛 앱이 기록을 읽던 순서 그대로다 (initStorage · loadBoatData):
//     IndexedDB 'baetnil' kv 의 boats · curboat · <칸>@<배> (없으면 배가 하나뿐이던 시절의 <칸>),
//     IndexedDB 를 못 열던 기기는 localStorage 의 bt_boats · bt_items · bt_<칸>.
@MainActor
enum OldData {
    // ★ 2 — 처음 판(bt_oldmoved)은 로그인한 배의 못 올린 기록을 「올린 것」 으로 넣었고 이미 있는 배는 건너뛰었다.
    //   고친 판은 한 번 더 돈다 (합치기라 두 번 돌아도 새 앱 기록을 덮지 않는다).
    private static let DONE = "bt_oldmoved2"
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
        let fp = d["fp"] as? [String: Any] ?? [:]
        func fpOf(_ tag: String) -> [String: String] { (fp[tag] as? [String: Any])?.compactMapValues { $0 as? String } ?? [:] }
        func markOf(_ e: Any?) -> [String: Any]? {
            if let o = e as? [String: Any] { return o }
            if let s = e as? String { return (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any] }
            return nil
        }
        func mNum(_ o: [String: Any]?) -> Double { (o?["_m"] as? NSNumber)?.doubleValue ?? 0 }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        var boatRows: [BoatRow] = []
        var recs: [Rec] = []
        for b in boats {
            guard let id = idOf(b["id"]) else { continue }
            let had = have.contains(id)
            // ★ 새 앱에 이미 있는 배도 건너뛰지 않는다 — 배 정보는 새 앱 것을 두고, 기록은 한 줄씩 합친다 (아래).
            if !had { boatRows.append(BoatRow(id: id, json: JSONText.str(b), updatedAt: now, dirty: false)) }
            // 옛 앱이 마지막으로 올린 자국(mark@<배>). 배가 하나뿐이던 시절 칸을 쓸 때는 그 시절 자국(mark)
            let markNew = markOf(idb ? kv["mark@\(id)"] : ls["bt_mark@\(id)"])
            let markOld = markOf(idb ? kv["mark"] : ls["bt_mark"])
            var lists: [String: [[String: Any]]] = [:]
            var tags: [String: String] = [:]
            var marks: [String: [String: Any]] = [:]
            for coll in Cloud.colls {
                let nm = coll == "items" ? "all" : coll
                let lsn = coll == "items" ? "bt_items" : "bt_\(coll)"
                var tag: String? = nil
                var mark = markNew
                var v: Any? = nil
                if idb {
                    v = kv["\(nm)@\(id)"]; tag = "kv:\(nm)@\(id)"
                    // 배별 칸에 없으면 배가 하나뿐이던 시절의 칸 (옛 앱 loadBoatData get) — 지금 배만
                    if (v == nil || v is NSNull), id == cur { v = kv[nm]; tag = "kv:\(nm)"; if markNew == nil { mark = markOld } }
                    // 옛 앱 loadBoatData — 물품이 비었으면 IndexedDB 이전 시절 localStorage bt_items
                    if coll == "items", arr(v).isEmpty, id == cur, let l = lsArr("bt_items") { v = l; tag = "ls:bt_items"; if markNew == nil { mark = markOld } }
                } else if id == cur {
                    // IndexedDB 를 못 열던 기기 — 옛 saveLocal 은 bt_<칸>@<배> 에 적었다. 그것이 가장 나중 것이다. 없으면 bt_<칸>
                    v = lsArr("\(lsn)@\(id)"); tag = "ls:\(lsn)@\(id)"
                    if v == nil { v = lsArr(lsn); tag = "ls:\(lsn)"; if markNew == nil { mark = markOld } }
                }
                var list = arr(v)
                if coll == "items" || coll == "trash" { list = list.map(migrateItem) }
                lists[coll] = list
                if let tag { tags[coll] = tag }
                if let mc = mark?[coll] as? [String: Any] { marks[coll] = mc }
            }
            // 옛 앱 deadIds — 이 배의 휴지통(mrtrash · trash)에 든 번호
            let kinds: [String: [String]] = ["maint": ["maint","gear","mlog"], "repair": ["repair"], "reviews": ["review"],
                "scheds": ["sched"], "voyage": ["voyage"], "fuel": ["fuel"], "runs": ["run"],
                "contacts": ["contact"], "vdocs": ["vdoc"], "checkt": ["check"]]
            func deadIds(_ coll: String) -> Set<String> {
                var s = Set<String>()
                if let ks = kinds[coll] {
                    for e in lists["mrtrash"] ?? [] {
                        if let k = e["kind"] as? String, ks.contains(k), let dd = e["data"] as? [String: Any], let i = idOf(dd["id"]) { s.insert(i) }
                    }
                }
                if coll == "items" { for x in lists["trash"] ?? [] { if let i = idOf(x["id"]) { s.insert(i) } } }
                return s
            }
            for coll in Cloud.colls {
                let list = lists[coll] ?? []
                let f = tags[coll].map(fpOf) ?? [:]
                let mk = marks[coll]
                var mine: [String: Rec] = [:]
                if had, let all = try? st.db.q.read({ d in try Rec.filter(Column("boatId") == id && Column("coll") == coll).fetchAll(d) }) {
                    for r in all { mine[r.id] = r }
                }
                var seen = Set<String>()
                for o in list {
                    guard let rid = idOf(o["id"]) else { continue }
                    seen.insert(rid)
                    // 옛 unsentCount — 자국이 없거나 지문이 다르면 아직 못 올린 것이다 → 올라가도록 「고친 것」 으로 둔다
                    let unsent = mk == nil || (mk?[rid] as? String) != f[rid]
                    guard let m = mine[rid] else {
                        recs.append(Rec(boatId: id, coll: coll, id: rid, json: JSONText.str(o), updatedAt: now, dirty: unsent, deleted: false)); continue
                    }
                    // 새 앱에 같은 줄이 있다 — 옛 keepMine 그대로: 나중에 고친 쪽(_m)이 이긴다.
                    //   시각이 같거나 없으면, 옛 앱에서 못 올린 것이면 옛 것을 남긴다. 새 앱에서 고친 것(dirty)은 시각으로만 가른다.
                    let lm = mNum(o), xm = mNum(JSONText.obj(m.json))
                    let oldWins = lm > xm || (!m.dirty && !m.deleted && xm <= lm && unsent)
                    if oldWins { recs.append(Rec(boatId: id, coll: coll, id: rid, json: JSONText.str(o), updatedAt: now, dirty: unsent || m.dirty, deleted: false)) }
                }
                // 옛 앱에서 휴지통으로 보냈는데 클라우드에서 아직 못 지운 것 — 옛 pushNow 는 올린 자국에 있고 기기에 없는 번호를 지웠다.
                //   옛 앱은 휴지통에 든 번호만 되살리지 않았으니(deadIds), 그 번호만 「지운 것」 으로 둔다.
                if let mk {
                    let dead = deadIds(coll)
                    for rid in mk.keys where !seen.contains(rid) && dead.contains(rid) {
                        if let m = mine[rid], m.dirty { continue }
                        recs.append(Rec(boatId: id, coll: coll, id: rid, json: mine[rid]?.json ?? "{}", updatedAt: now, dirty: false, deleted: true))
                    }
                }
            }
        }
        if !boatRows.isEmpty || !recs.isEmpty {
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
