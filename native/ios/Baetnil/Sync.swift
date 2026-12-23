import Foundation
import GRDB
import FirebaseFirestore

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

    func boat(_ boatId: String) async throws { try await pull(boatId); await gonePrune(boatId); _ = try await push(boatId) }

    // ★ 옛 gonePrune — 반 년(180일) 넘은 표(완전삭제 자국 gone)는 걷어낸다 (안드로이드 Sync.gonePrune 과 같다).
    //   표 한 줄이 클라우드 문서 하나라 폰에서 그냥 지우면 다음 받아오기에 되돌아온다 → 「지움」(deleted) 으로 찍어 올린다.
    //   올리기(push)가 클라우드 문서를 지우고, 다 지워지면 폰 줄도 없앤다.
    func gonePrune(_ boatId: String) async {
        let now = Int64(Date().timeIntervalSince1970 * 1000), lim: Int64 = 180 * 86_400_000
        try? await db.q.write { d in
            for var r in try Rec.filter(Column("boatId") == boatId && (Column("coll") == "trash" || Column("coll") == "mrtrash") && Column("deleted") == false).fetchAll(d) {
                let e = JSONText.obj(r.json)
                guard (e["gone"] as? Bool) == true, let s = (e["goneAt"] as? String) ?? (e["delAt"] as? String), s.count >= 19,
                      let at = Sync.isoMs(s), now - at > lim else { continue }
                r.deleted = true; r.dirty = true; r.updatedAt = now; try r.save(d)
            }
        }
    }
    // 「2026-12-22T14:00:00.123Z」 꼴 — 초 아래 자릿수가 기기마다 달라 초까지만 읽는다 (UTC)
    static func isoMs(_ s: String) -> Int64? {
        let f = ISO8601DateFormatter()
        return f.date(from: String(s.prefix(19)) + "Z").map { Int64($0.timeIntervalSince1970 * 1000) }
    }

    // 옛 COLL_NAME — 못 올린 자료 이름을 말해 줄 때 쓴다
    static let COLL_NAME: [String: String] = ["items": "물품", "trash": "휴지통", "lockers": "수납칸", "shapes": "도형", "dgimgs": "도면 사진",
        "maint": "정기점검", "repair": "수리목록", "mrtrash": "정비 휴지통", "voyage": "항해일지",
        "fuel": "연료 기록", "runs": "엔진 가동", "contacts": "연락처", "vdocs": "문서",
        "checkt": "출항 전 점검", "posts": "게시판", "reviews": "제품 리뷰", "scheds": "일정", "meta": "배 정보"]
    // 옛 pushNow 의 throw new Error('차단된 자료: {what} — {why}') — 글은 화면 쪽(Store.errLine)에서 만든다
    struct Blocked: Error { let colls: [String]; let why: String }

    // ★ 옛 cloudSeedCheck 가 세는 기록 — 물품 · 휴지통(보이는 것) · 정비 · 수리 · 항해 · 연료 · 가동 · 연락처 · 문서 · 체크리스트 ·
    //   수납칸 · 도형 · 게시판 · 리뷰 · 일정 (안드로이드 Sync.seedCount 와 같다)
    private static let SEED_COLLS = ["items","maint","repair","voyage","fuel","runs","contacts","vdocs","checkt",
                                     "lockers","shapes","posts","reviews","scheds"]
    private func live(_ boatId: String, _ coll: String) async -> [Rec] {
        (try? await db.q.read { d in try Rec.filter(Column("boatId") == boatId && Column("coll") == coll && Column("deleted") == false).fetchAll(d) }) ?? []
    }
    private func trashShown(_ boatId: String) async -> Int { await live(boatId, "trash").filter { (JSONText.obj($0.json)["gone"] as? Bool) != true }.count }
    func seedCount(_ boatId: String) async -> Int {
        var n = await trashShown(boatId)
        for c in Sync.SEED_COLLS { n += await live(boatId, c).count }
        return n
    }
    // 옛 앱 — 클라우드가 비었으면 기준값이 {} 라서 올리기가 이 기기의 것을 **모두** 올린다. 새 앱은 줄마다 표를 다시 찍는다
    func markAll(_ boatId: String) async {
        try? await db.q.write { d in
            for var r in try Rec.filter(Column("boatId") == boatId && Column("deleted") == false && Column("dirty") == false).fetchAll(d)
            where Cloud.colls.contains(r.coll) { r.dirty = true; try r.save(d) }
        }
    }
    // 옛 cloud.push 의 meta/info — 개수는 그때의 물품 · 보이는 휴지통 · 정기점검 · 수리
    func pushMeta(_ boatId: String) async throws {
        let ic = await live(boatId, "items").count, tc = await trashShown(boatId)
        let mc = await live(boatId, "maint").count, rc = await live(boatId, "repair").count
        try await cloud.pushMeta(boatId, ic, tc, mc, rc)
    }
    // 돌려주는 값: 옛 r.seeded — 클라우드에 이 배의 자료가 있는가 (meta/info)
    @discardableResult func pull(_ boatId: String) async throws -> Bool {
        let seeded = try await cloud.seeded(boatId)
        let base = try await db.q.read { d in try SyncState.filter(Column("boatId") == boatId).fetchAll(d) }
        let got = try await cloud.pull(boatId, base: Dictionary(uniqueKeysWithValues: base.map { ($0.coll, $0) }))
        for (coll, p) in got {
            guard p.mode != "skip", p.rows != nil else { continue }
            try await merge(boatId, coll, p)
            let n = try await db.q.read { d in try Rec.filter(Column("boatId") == boatId && Column("coll") == coll && Column("deleted") == false).fetchCount(d) }
            if Int64(n) != p.n { try await merge(boatId, coll, try await cloud.pullColl(boatId, coll)) }
        }
        return seeded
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

    // 옛 pushNow — 작성 권한이 없어 못 올린 칸은 돌려준다(「동기화됨 (권한 없는 것 제외)」). 다른 까닭으로 막힌 칸은 Blocked 로 알린다
    // meta: 옛 canPush('meta') — '배 정보' 쓰기 권한이 있으면 올릴 때마다 meta/info 도 함께 쓴다 (이것이 있어야 「클라우드에 자료가 있다」)
    func push(_ boatId: String, meta: Bool = false) async throws -> Set<String> {
        guard let pend = try? await db.q.read({ d in
            try Rec.filter(Column("boatId") == boatId && (Column("dirty") == true || Column("deleted") == true)).fetchAll(d)
        }), !pend.isEmpty else { return [] }
        var sets: [String: [String: [String: Any]]] = [:]; var dels: [String: [String]] = [:]
        for r in pend { if r.deleted { dels[r.coll, default: []].append(r.id) } else { sets[r.coll, default: [:]][r.id] = JSONText.obj(r.json) } }
        let (ok, failed0) = await cloud.push(boatId, sets: sets, dels: dels)
        var failed = failed0
        if meta {
            do { try await pushMeta(boatId) } catch {
                let e = error as NSError
                failed["meta"] = (e.domain == FirestoreErrorDomain && e.code == FirestoreErrorCode.permissionDenied.rawValue ? "permission-denied — " : "") + error.localizedDescription
            }
        }
        // 올리는 사이에 또 고쳤으면(updatedAt 이 바뀜) 그대로 둔다 — 다음에 또 올린다
        try? await db.q.write { d in
            for r in pend where ok.contains(r.coll) {
                guard var n = try Rec.filter(Column("boatId") == boatId && Column("coll") == r.coll && Column("id") == r.id).fetchOne(d),
                      n.updatedAt == r.updatedAt else { continue }
                if r.deleted { try n.delete(d) } else { n.dirty = false; try n.save(d) }
            }
        }
        let denied = Set(failed.filter { $0.value.hasPrefix("permission-denied") }.keys)
        let bad = failed.filter { !denied.contains($0.key) }.sorted { $0.key < $1.key }
        if let first = bad.first { throw Blocked(colls: bad.map { $0.key }, why: first.value) }
        return denied
    }
}
