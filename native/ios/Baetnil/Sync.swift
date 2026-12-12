import Foundation
import GRDB

// ★ 폰 DB ↔ 서버 맞추기 — 안드로이드 Sync.kt 와 같은 차례: ① 받아서 합친다(폰에서 고친 것은 안 덮음) ② 그다음 올린다.
//   지운 문서는 서버에 자국이 안 남으므로 합친 뒤 개수가 다르면 그 칸만 통째로 다시 받는다.
struct SyncState: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "syncstate"
    var boatId: String; var coll: String; var u: String; var n: Int64
}

enum JSONText {
    static func str(_ o: [String: Any]) -> String {
        (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }
    static func obj(_ s: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any] ?? [:]
    }
}

final class Sync: @unchecked Sendable {
    let db: LocalDb; let cloud: Cloud
    init(db: LocalDb = .shared, cloud: Cloud = Cloud()) { self.db = db; self.cloud = cloud }

    func boat(_ boatId: String) async throws { try await pull(boatId); await push(boatId) }

    func pull(_ boatId: String) async throws {
        let base = try await db.q.read { d in try SyncState.filter(Column("boatId") == boatId).fetchAll(d) }
        let got = try await cloud.pull(boatId, base: Dictionary(uniqueKeysWithValues: base.map { ($0.coll, $0) }))
        for (coll, p) in got {
            guard p.mode != "skip", p.rows != nil else { continue }
            try await merge(boatId, coll, p)
            let n = try await db.q.read { d in try Rec.filter(Column("boatId") == boatId && Column("coll") == coll && Column("deleted") == false).fetchCount(d) }
            if Int64(n) != p.n { try await merge(boatId, coll, try await cloud.pullColl(boatId, coll)) }
        }
    }

    private func merge(_ boatId: String, _ coll: String, _ p: Cloud.Pulled) async throws {
        let rows = (p.rows ?? []).map { ($0.0, JSONText.str($0.1), ($0.1["_m"] as? NSNumber)?.doubleValue ?? 0) }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let isFull = p.mode == "full", u = p.u, n = p.n      // 닫힌 블록 안으로는 보낼 수 있는 값만 넘긴다 (Swift 6)
        try await db.q.write { d in
            let mine = try Rec.filter(Column("boatId") == boatId && Column("coll") == coll).fetchAll(d)
            let byId = Dictionary(uniqueKeysWithValues: mine.map { ($0.id, $0) })
            var seen = Set<String>()
            let dead = try Sync.deadIds(d, boatId, coll)
            for (id, json, cm) in rows {
                seen.insert(id)
                if dead.contains(id) { continue }                  // 휴지통에 있는 것은 되살리지 않는다 (옛 deadIds)
                if let m = byId[id], m.dirty || m.deleted {
                    // 폰에서 고친 것 — 나중에 고친 쪽(_m)이 이긴다 (옛 keepMine 4.87)
                    let lm = (JSONText.obj(m.json)["_m"] as? NSNumber)?.doubleValue ?? 0
                    if cm <= lm { continue }
                }
                // 옛 앱 voyKeepLocalTrk — 클라우드 사본이 줄인 항적(trkCut)이면 이 기기에 더 긴 원래 기록이 있을 때 그것을 지킨다
                var row = json
                if coll == "voyage" {
                    var o = JSONText.obj(json)
                    if ((o["trkCut"] as? NSNumber)?.doubleValue ?? 0) > 0 {
                        o.removeValue(forKey: "trkCut")
                        let mt = byId[id].flatMap { JSONText.obj($0.json)["trk"] as? [Any] }
                        if let mt, mt.count > ((o["trk"] as? [Any])?.count ?? 0) { o["trk"] = mt }
                        row = JSONText.str(o)
                    }
                }
                try Rec(boatId: boatId, coll: coll, id: id, json: row, updatedAt: now, dirty: false, deleted: false).save(d)
            }
            if isFull {
                for m in mine where !seen.contains(m.id) && !m.dirty && !m.deleted { try m.delete(d) }
            }
            try SyncState(boatId: boatId, coll: coll, u: u, n: n).save(d)
        }
    }

    // 옛 앱 deadIds — 휴지통(trash·mrtrash)에 든 번호
    static func deadIds(_ d: Database, _ boatId: String, _ coll: String) throws -> Set<String> {
        let kinds: [String: [String]] = ["maint": ["maint","gear","mlog"], "repair": ["repair"], "reviews": ["review"],
            "scheds": ["sched"], "voyage": ["voyage"], "fuel": ["fuel"], "runs": ["run"], "contacts": ["contact"],
            "vdocs": ["vdoc"], "checkt": ["check"]]
        var s = Set<String>()
        if let ks = kinds[coll] {
            for r in try Rec.filter(Column("boatId") == boatId && Column("coll") == "mrtrash").fetchAll(d) {
                let e = JSONText.obj(r.json)
                if let k = e["kind"] as? String, ks.contains(k), let data = e["data"] as? [String: Any], let id = data["id"] { s.insert(Val.str(id)) }
            }
        }
        if coll == "items" { for r in try Rec.filter(Column("boatId") == boatId && Column("coll") == "trash").fetchAll(d) { s.insert(r.id) } }
        return s
    }

    func push(_ boatId: String) async {
        guard let pend = try? await db.q.read({ d in
            try Rec.filter(Column("boatId") == boatId && (Column("dirty") == true || Column("deleted") == true)).fetchAll(d)
        }), !pend.isEmpty else { return }
        var sets: [String: [String: [String: Any]]] = [:]; var dels: [String: [String]] = [:]
        for r in pend { if r.deleted { dels[r.coll, default: []].append(r.id) } else { sets[r.coll, default: [:]][r.id] = JSONText.obj(r.json) } }
        let (ok, _) = await cloud.push(boatId, sets: sets, dels: dels)
        // 올리는 사이에 또 고쳤으면(updatedAt 이 바뀜) 그대로 둔다 — 다음에 또 올린다
        try? await db.q.write { d in
            for r in pend where ok.contains(r.coll) {
                guard var n = try Rec.filter(Column("boatId") == boatId && Column("coll") == r.coll && Column("id") == r.id).fetchOne(d),
                      n.updatedAt == r.updatedAt else { continue }
                if r.deleted { try n.delete(d) } else { n.dirty = false; try n.save(d) }
            }
        }
    }
}
