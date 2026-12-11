import Foundation
import GRDB

// ★ 폰 안 데이터베이스 — 안드로이드(Room)와 같은 모양.
//   서버(파이어베이스)의 배 기록 칸(boats/{배}/{칸}/{기록})을 그대로 비춘다. 기록 한 줄 = 서버 문서 한 장(JSON 그대로).
struct Rec: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "rec"
    var boatId: String
    var coll: String
    var id: String
    var json: String
    var updatedAt: Int64
    var dirty: Bool
    var deleted: Bool
}

struct BoatRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "boat"
    var id: String
    var json: String
    var updatedAt: Int64
    var dirty: Bool
}

// ★ Swift 6 — 여러 곳에서 같이 쓰는 객체는 Sendable 이라고 밝혀야 한다(DatabaseQueue 는 GRDB 7 에서 Sendable).
final class LocalDb: Sendable {
    static let shared = try! LocalDb()
    let q: DatabaseQueue
    init() throws {
        let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        q = try DatabaseQueue(path: dir.appendingPathComponent("baetnil.sqlite").path)
        var m = DatabaseMigrator()
        m.registerMigration("v1") { db in
            try db.create(table: "rec") { t in
                t.column("boatId", .text).notNull()
                t.column("coll", .text).notNull()
                t.column("id", .text).notNull()
                t.column("json", .text).notNull()
                t.column("updatedAt", .integer).notNull()
                t.column("dirty", .boolean).notNull().defaults(to: false)
                t.column("deleted", .boolean).notNull().defaults(to: false)
                t.primaryKey(["boatId", "coll", "id"])
            }
            try db.create(index: "rec_boat_coll", on: "rec", columns: ["boatId", "coll"])
            try db.create(table: "boat") { t in
                t.column("id", .text).primaryKey()
                t.column("json", .text).notNull()
                t.column("updatedAt", .integer).notNull()
                t.column("dirty", .boolean).notNull().defaults(to: false)
            }
            try db.create(table: "syncstate") { t in
                t.column("boatId", .text).notNull()
                t.column("coll", .text).notNull()
                t.column("u", .text).notNull()
                t.column("n", .integer).notNull()
                t.primaryKey(["boatId", "coll"])
            }
        }
        try m.migrate(q)
    }
}
