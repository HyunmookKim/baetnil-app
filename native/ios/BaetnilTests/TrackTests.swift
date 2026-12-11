import XCTest
@testable import Baetnil

// 옛 앱(index.html trkEnc)이 실제로 만든 글자와 맞대 본다 — 안드로이드 TrackTest 와 같은 값.
final class TrackTests: XCTestCase {
    let pts: [Track.Pt] = [
        .init(la: 34.74012, lo: 127.73991, t: "2026-12-01T01:02:03.000Z", ac: 5, sp: 3.2),
        .init(la: 34.7405, lo: 127.74102, t: "2026-12-01T01:02:08.000Z", ac: 4, sp: nil),
        .init(la: 34.74123, lo: 127.74201, t: "2026-12-01T01:02:13.500Z", ac: nil, sp: 0),
        .init(la: -33.85, lo: 151.21, t: "2026-12-01T01:03:13.000Z"),
    ]
    let fromOldApp = "z1,4,wd`sEmetjWkA}EqCeEdvsaL}qfnC,on~|bnpgBowHwvIwesB,KI??,aA?A?"

    func testEncodeMatchesOldApp() { XCTAssertEqual(Track.encode(pts), fromOldApp) }
    func testDecodeMatchesOldApp() { XCTAssertEqual(Track.decode(fromOldApp), pts) }
    func testBadInputIsNil() { XCTAssertNil(Track.decode("z1,2,??")); XCTAssertNil(Track.decode("x")) }
}
