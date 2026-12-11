package kr.baetnil.app.data

import org.junit.Assert.assertEquals
import org.junit.Test

// 옛 앱(index.html trkEnc)이 실제로 만든 글자와 맞대 본다 — node 로 옛 코드를 돌려 얻은 값.
class TrackTest {
    private val pts = listOf(
        Track.Pt(34.74012, 127.73991, "2026-12-01T01:02:03.000Z", 5, 3.2),
        Track.Pt(34.7405, 127.74102, "2026-12-01T01:02:08.000Z", 4, null),
        Track.Pt(34.74123, 127.74201, "2026-12-01T01:02:13.500Z", null, 0.0),
        Track.Pt(-33.85, 151.21, "2026-12-01T01:03:13.000Z"),
    )
    private val fromOldApp = "z1,4,wd`sEmetjWkA}EqCeEdvsaL}qfnC,on~|bnpgBowHwvIwesB,KI??,aA?A?"

    @Test fun encodeMatchesOldApp() = assertEquals(fromOldApp, Track.encode(pts))
    @Test fun decodeMatchesOldApp() = assertEquals(pts, Track.decode(fromOldApp))
    @Test fun badInputIsNull() { assertEquals(null, Track.decode("z1,2,??")); assertEquals(null, Track.decode("x")) }
}
