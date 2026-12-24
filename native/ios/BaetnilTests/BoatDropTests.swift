import XCTest
@testable import Baetnil

// 옛 4.132 · 4.137 — 로그아웃 · 다른 사람 로그인 때 남의 배를 내려도 못 올린 기록은 안 없어지는지 (안드로이드 BoatDropTest 와 같은 시험)
private final class FakeDropDb: BoatDropDb {
    var rows: [String: BoatRow] = [:]
    var order: [String] = []
    var recs: [String: [(String, Bool)]] = [:]      // 배 → (기록 id, 못 올림)
    var stash: String?
    func boats() -> [BoatRow] { order.compactMap { rows[$0] } }
    func hasPending(_ boatId: String) -> Bool { recs[boatId]?.contains { $0.1 } ?? false }
    func dropAll(_ boatId: String) { recs.removeValue(forKey: boatId); rows.removeValue(forKey: boatId) }
    func dropBoatRow(_ boatId: String) { rows.removeValue(forKey: boatId) }
    func putBoat(_ b: BoatRow) { if !order.contains(b.id) { order.append(b.id) }; rows[b.id] = b }
    func stashGet() -> String? { stash }
    func stashSet(_ v: String) { stash = v }
    func add(_ id: String, _ members: String, dirty: Bool = false, _ rs: [(String, Bool)]) {
        let ranks = #"{"r0":{"id":"r0","owner":true},"r1":{"id":"r1","owner":false}}"#
        putBoat(BoatRow(id: id, json: #"{"id":"\#(id)","name":"\#(id)","ranks":\#(ranks),"members":\#(members)}"#, updatedAt: 1, dirty: dirty))
        recs[id] = rs
    }
    func keys() -> Set<String> { Set(rows.keys) }
    func ids(_ b: String) -> [String] { (recs[b] ?? []).map { $0.0 + ($0.1 ? "*" : "") } }
}

final class BoatDropTests: XCTestCase {
    // ① 로그아웃 — 내가 선주인 배 · 주인 없는 배는 남고, 내가 선원인 남의 배만 내린다
    func testLogoutDropsOnlyOthersBoats() {
        let db = FakeDropDb()
        db.add("mine", #"{"A":"r0"}"#, [("m1", false)])
        db.add("theirs", #"{"B":"r0","A":"r1"}"#, [("t1", false)])
        db.add("solo", "{}", [("s1", true)])
        XCTAssertEqual(BoatDrop.dropGuest(db, "A"), ["theirs"])
        XCTAssertEqual(db.keys(), ["mine", "solo"])
        XCTAssertEqual(db.ids("mine"), ["m1"])
        XCTAssertEqual(db.ids("solo"), ["s1*"])
        XCTAssertNil(db.recs["theirs"])
    }
    // 누구였는지 모르면 아무것도 안 내린다 (옛 boatOwnedBy: uid 없으면 로컬 전용)
    func testLogoutWithoutUidKeepsAll() {
        let db = FakeDropDb()
        db.add("theirs", #"{"B":"r0"}"#, [("t1", false)])
        XCTAssertEqual(BoatDrop.dropGuest(db, nil), [])
        XCTAssertEqual(db.keys(), ["theirs"])
    }
    // 옛 배 — 등급 없이 역할 문자열
    func testOldRoleString() {
        XCTAssertTrue(BoatDrop.ownedBy(["members": ["A": "owner"]], "A"))
        XCTAssertFalse(BoatDrop.ownedBy(["members": ["A": "crew"]], "A"))
    }
    // ② 다른 사람(C)이 로그인 — 앞사람(A) 배 가운데 못 올린 것이 있는 배는 넣어 두고, 없는 배는 내린다. A 가 돌아오면 그대로
    func testOtherLoginStashesUnsentAndOwnerGetsThemBack() {
        let db = FakeDropDb()
        db.add("unsent", #"{"A":"r0"}"#, [("u1", true), ("u2", false)])
        db.add("boatDirty", #"{"A":"r0"}"#, dirty: true, [("d1", false)])
        db.add("synced", #"{"A":"r0"}"#, [("y1", false)])
        db.add("solo", "{}", [("s1", true)])
        db.add("cBoat", #"{"C":"r0"}"#, [("c1", false)])

        XCTAssertEqual(Set(BoatDrop.dropOther(db, "C")), ["unsent", "boatDirty", "synced"])
        XCTAssertEqual(db.keys(), ["solo", "cBoat"])                         // 주인 없는 배 · 내 배는 그대로
        XCTAssertEqual(db.ids("unsent"), ["u1*", "u2"])                      // 목록에서만 빠지고 기록은 그대로
        XCTAssertEqual(db.ids("boatDirty"), ["d1"])
        XCTAssertNil(db.recs["synced"])                                      // 다 올린 배는 내림 (클라우드에서 돌아온다)
        XCTAssertNotNil(db.stash)

        XCTAssertEqual(BoatDrop.unstash(db, "C"), 0)
        XCTAssertEqual(BoatDrop.unstash(db, "A", now: 9), 2)                // 옛 순서: unstash → dropOther
        _ = BoatDrop.dropOther(db, "A")
        XCTAssertEqual(db.keys(), ["unsent", "boatDirty", "solo"])
        XCTAssertTrue(db.rows["unsent"]?.dirty == true)                      // 다시 올라가게
        XCTAssertEqual(db.ids("unsent"), ["u1*", "u2"])
        XCTAssertEqual(db.ids("boatDirty"), ["d1"])
        XCTAssertEqual(db.ids("solo"), ["s1*"])
        XCTAssertEqual(BoatDrop.unstash(db, "A"), 0)                         // 꺼낸 뒤에는 다시 안 나온다
    }
    // ③ 주인 없는 배는 로그아웃 · 로그인 어느 쪽에서도 남는다
    func testSoloBoatAlwaysStays() {
        let db = FakeDropDb()
        db.add("solo", "{}", [("s1", true)])
        _ = BoatDrop.dropGuest(db, "A"); _ = BoatDrop.dropOther(db, "C")
        XCTAssertEqual(db.keys(), ["solo"])
        XCTAssertEqual(db.ids("solo"), ["s1*"])
    }
}
