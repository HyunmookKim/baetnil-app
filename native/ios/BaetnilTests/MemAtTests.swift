import XCTest
@testable import Baetnil

// 웹 5.74 memStamp · memMerge — 내보낸 사람이 클라우드 명단에서 되살아나지 않는다 (안드로이드 MemAtTest 와 같다)
final class MemAtTests: XCTestCase {
    func testRemovedStaysRemoved() {
        let cloud: [String: Any] = ["members": ["a": "r1", "b": "r2"], "memberNames": ["a": "A", "b": "B"]]
        let mine = MemAt.stamp(["members": ["a": "r1"], "memberNames": ["a": "A"]], "b", true, now: 100)
        let m = MemAt.merge(mine, cloud)
        XCTAssertNil((m["members"] as? [String: Any])?["b"])
        XCTAssertNil((m["memberNames"] as? [String: Any])?["b"])
        XCTAssertEqual(MemAt.num((m["memAt"] as? [String: Any])?["b"]), 100)
    }
    func testReadmitAfterRemove() {
        let cloud: [String: Any] = ["members": ["a": "r1"], "memAt": ["b": 100]]
        let mine = MemAt.stamp(["members": ["a": "r1", "b": "r2"], "memAt": ["b": 100]], "b", false, now: 50)
        let m = MemAt.merge(mine, cloud)
        XCTAssertEqual((m["members"] as? [String: Any])?["b"] as? String, "r2")
        XCTAssertEqual(MemAt.num((m["memAt"] as? [String: Any])?["b"]), -101)
    }
    func testOtherDeviceAddKept() {
        let m = MemAt.merge(["members": ["a": "r1"]], ["members": ["a": "r1", "c": "r2"]])
        XCTAssertEqual((m["members"] as? [String: Any])?["c"] as? String, "r2")
    }
    func testDeletedRankDropped() {
        let m = MemAt.merge(["ranks": ["r1": [String: Any](), "r9": [String: Any]()]], ["memAt": ["r9": 10]])
        XCTAssertNil((m["ranks"] as? [String: Any])?["r9"])
    }
}
