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
        let rows = (p.rows ?? []).map { ($0.0, JSONText.str($0.1)) }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let isFull = p.mode == "full", u = p.u, n = p.n      // 닫힌 블록 안으로는 보낼 수 있는 값만 넘긴다 (Swift 6)
        try await db.q.write { d in
            let mine = try Rec.filter(Column("boatId") == boatId && Column("coll") == coll).fetchAll(d)
            let byId = Dictionary(uniqueKeysWithValues: mine.map { ($0.id, $0) })
            var seen = Set<String>()
            for (id, json) in rows {
                seen.insert(id)
                if let m = byId[id], m.dirty || m.deleted { continue }
                try Rec(boatId: boatId, coll: coll, id: id, json: json, updatedAt: now, dirty: false, deleted: false).save(d)
            }
            if isFull {
                for m in mine where !seen.contains(m.id) && !m.dirty && !m.deleted { try m.delete(d) }
            }
            try SyncState(boatId: boatId, coll: coll, u: u, n: n).save(d)
        }
    }

    func push(_ boatId: String) async {
        guard let pend = try? await db.q.read({ d in
            try Rec.filter(Column("boatId") == boatId && (Column("dirty") == true || Column("deleted") == true)).fetchAll(d)
        }), !pend.isEmpty else { return }
        var sets: [String: [String: [String: Any]]] = [:]; var dels: [String: [String]] = [:]
        for r in pend { if r.deleted { dels[r.coll, default: []].append(r.id) } else { sets[r.coll, default: [:]][r.id] = JSONText.obj(r.json) } }
        let (ok, _) = await cloud.push(boatId, sets: sets, dels: dels)
        try? await db.q.write { d in
            for var r in pend where ok.contains(r.coll) {
                if r.deleted { try r.delete(d) } else { r.dirty = false; try r.save(d) }
            }
        }
    }
}
