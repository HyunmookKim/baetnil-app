import Foundation
import GRDB

/// ★★★ 옛 4.132 dropGuestBoats · 4.137 dropOtherBoats · stashBoat · unstashBoats · boatOwnedBy — 뜻만 담은 문 (안드로이드 BoatDrop.kt 와 같다).
///   기기 DB 는 `BoatDropDb` 로 받는다 (Store 가 GRDB 를, 시험이 가짜 DB 를 끼운다).
///   ★ 지우는 것이 아니라 **내리는 것**이다 — 다시 로그인하면 클라우드에서 그대로 돌아온다. 내 배(선주) · 주인 없는 배는 안 건드린다.
protocol BoatDropDb: AnyObject {
    func boats() -> [BoatRow]
    func hasPending(_ boatId: String) -> Bool     // 아직 클라우드에 못 올린 기록(고침 · 지움)이 하나라도 있나
    func dropAll(_ boatId: String)                // 그 배의 기록 · 받기 기준 · 배 줄 (옛 delBoatData)
    func dropBoatRow(_ boatId: String)            // 배 줄만 — 기록은 기기에 그대로 둔다
    func putBoat(_ b: BoatRow)
    func stashGet() -> String?
    func stashSet(_ v: String)
}

enum BoatDrop {
    // 옛 boatOwnedBy — members 는 uid → 등급id 지도다. 등급의 owner 표시로 선주를 가린다. 옛 배는 등급이 없고 역할 문자열이 들어 있다
    static func ownedBy(_ b: [String: Any], _ uid: String?) -> Bool {
        guard let uid else { return true }                                  // 로컬 전용
        let mem = b["members"] as? [String: Any] ?? [:]
        if mem.isEmpty { return true }                                      // 아직 클라우드에 안 올라간 배
        let rid = mem[uid] as? String
        if let rid, let rk = (b["ranks"] as? [String: Any])?[rid] as? [String: Any] { return (rk["owner"] as? Bool) == true }
        return rid == "owner"
    }
    // 옛 dropGuestBoats(lastUid) — 로그아웃하면 남의 배는 이 기기에서 내린다. 내 배는 안 지운다. 내린 배 id 들
    static func dropGuest(_ db: BoatDropDb, _ uid: String?) -> [String] {
        let gone = db.boats().filter { !ownedBy(JSONText.obj($0.json), uid) }.map { $0.id }
        for id in gone { db.dropAll(id) }
        return gone
    }
    // 옛 dropOtherBoats — 들어올 때 앞사람 배를 내린다. 주인 없는 배는 이 사람 것이 되므로 안 건드리고, 내가 구성원이 아닌 배만.
    //   ★★★ 아직 클라우드에 못 올린 배는 **지우지 않는다** — 목록에서만 내리고 자료는 넣어 둔다 (배 정보든 기록이든 하나라도 못 올렸으면)
    static func dropOther(_ db: BoatDropDb, _ uid: String) -> [String] {
        var gone: [String] = []
        for b in db.boats() {
            let o = JSONText.obj(b.json)
            let mem = o["members"] as? [String: Any] ?? [:]
            if mem.isEmpty || mem[uid] != nil { continue }
            gone.append(b.id)
            if b.dirty || db.hasPending(b.id) { stash(db, o, b.json); db.dropBoatRow(b.id); continue }
            db.dropAll(b.id)
        }
        return gone
    }
    // ★ 웹 5.74 dropLeftBoats — 나를 내보낸 배는 이 기기에서도 내린다. 내보내기 창이 「상대방은 더 이상 이 배의 기록을 볼 수 없습니다」 라고 말한다.
    //   ★ 내가 선주인 배는 절대 건드리지 않는다. 서버가 「너는 이 배의 회원이 아니다」 라고 분명히 답한 배만 내린다 —
    //     인터넷이 끊겼거나 느린 것은 그 답이 아니다 (left 가 true 일 때만). 받은 목록(list)에 있는 배 · 내가 구성원이 아닌 배도 안 건드린다
    static func dropLeft(_ db: BoatDropDb, _ uid: String, _ list: Set<String>, _ left: (String) async -> Bool) async -> [String] {
        var gone: [String] = []
        for b in db.boats() {
            let o = JSONText.obj(b.json)
            if list.contains(b.id) || (o["members"] as? [String: Any] ?? [:])[uid] == nil || ownedBy(o, uid) { continue }
            if await left(b.id) { gone.append(b.id) }
        }
        for id in gone { db.dropAll(id) }
        return gone
    }
    // 넣어 둔 배 — 클라우드에 못 올린 채 내려간 배를 주인 uid 밑에 적어 둔다 (옛 STASH_KEY 'bt_stash')
    private static func stashAll(_ db: BoatDropDb) -> [String: Any] { JSONText.obj(db.stashGet() ?? "{}") }
    private static func stash(_ db: BoatDropDb, _ o: [String: Any], _ json: String) {
        let owners = Array((o["members"] as? [String: Any] ?? [:]).keys)
        if owners.isEmpty { return }
        var all = stashAll(db)
        let id = Val.str(o["id"])
        for u in owners {
            var arr = ((all[u] as? [Any]) ?? []).filter { Val.str(($0 as? [String: Any])?["id"]) != id }
            arr.append(JSONText.obj(json))
            all[u] = arr
        }
        db.stashSet(JSONText.str(all))
    }
    // 옛 unstashBoats — 주인이 돌아왔다. 넣어 둔 배를 도로 꺼낸다 (배 줄을 못 올린 것으로 되돌린다 — 기록은 그대로 있었다)
    @discardableResult static func unstash(_ db: BoatDropDb, _ uid: String, now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> Int {
        var all = stashAll(db)
        let list = ((all[uid] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }
        if list.isEmpty { return 0 }
        let have = Set(db.boats().map { $0.id })
        var n = 0
        for b in list {
            let id = Val.str(b["id"])
            if id.isEmpty || have.contains(id) { continue }
            db.putBoat(BoatRow(id: id, json: JSONText.str(b), updatedAt: now, dirty: true))
            n += 1
        }
        all.removeValue(forKey: uid)
        db.stashSet(JSONText.str(all))
        return n
    }
}

/// 기기의 GRDB 를 BoatDropDb 로 (Store 가 쓴다)
final class BoatDropLocal: BoatDropDb {
    let db: LocalDb
    init(_ db: LocalDb) { self.db = db }
    func boats() -> [BoatRow] { (try? db.q.read { d in try BoatRow.fetchAll(d) }) ?? [] }
    func hasPending(_ boatId: String) -> Bool {
        let n = (try? db.q.read { d in try Rec.filter(Column("boatId") == boatId && (Column("dirty") == true || Column("deleted") == true)).fetchCount(d) }) ?? 0
        return n > 0
    }
    func dropAll(_ boatId: String) {
        try? db.q.write { d in
            try Rec.filter(Column("boatId") == boatId).deleteAll(d)
            try d.execute(sql: "DELETE FROM syncstate WHERE boatId = ?", arguments: [boatId])
            _ = try BoatRow.deleteOne(d, key: boatId)
        }
    }
    func dropBoatRow(_ boatId: String) { try? db.q.write { d in _ = try BoatRow.deleteOne(d, key: boatId) } }
    func putBoat(_ b: BoatRow) { try? db.q.write { d in try b.save(d) } }
    func stashGet() -> String? { UserDefaults.standard.string(forKey: "bt_stash") }
    func stashSet(_ v: String) { UserDefaults.standard.set(v, forKey: "bt_stash") }
}
