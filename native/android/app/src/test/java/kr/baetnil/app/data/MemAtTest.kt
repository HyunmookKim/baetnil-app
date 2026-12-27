package kr.baetnil.app.data

import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test

// 웹 5.74 memStamp · memMerge — 내보낸 사람이 클라우드 명단에서 되살아나지 않는다
class MemAtTest {
    private fun o(s: String) = Json.parse(s).jsonObject

    @Test fun removedStaysRemoved() {
        val cloud = o("""{"members":{"a":"r1","b":"r2"},"memberNames":{"a":"A","b":"B"}}""")
        val mine = MemAt.stamp(o("""{"members":{"a":"r1"},"memberNames":{"a":"A"}}"""), "b", true, now = 100)
        val m = MemAt.merge(mine, cloud)
        assertNull((m["members"] as JsonObject)["b"])
        assertNull((m["memberNames"] as JsonObject)["b"])
        assertEquals(100L, (m["memAt"] as JsonObject)["b"]!!.jsonPrimitive.long)
    }

    @Test fun readmitAfterRemove() {
        val cloud = o("""{"members":{"a":"r1"},"memAt":{"b":100}}""")
        val mine = MemAt.stamp(o("""{"members":{"a":"r1","b":"r2"},"memAt":{"b":100}}"""), "b", false, now = 50)
        val m = MemAt.merge(mine, cloud)
        assertEquals("r2", (m["members"] as JsonObject)["b"]!!.jsonPrimitive.content)
        assertEquals(-101L, (m["memAt"] as JsonObject)["b"]!!.jsonPrimitive.long)
    }

    @Test fun otherDeviceAddKept() {
        val cloud = o("""{"members":{"a":"r1","c":"r2"}}""")
        val m = MemAt.merge(o("""{"members":{"a":"r1"}}"""), cloud)
        assertEquals("r2", (m["members"] as JsonObject)["c"]!!.jsonPrimitive.content)
    }

    @Test fun deletedRankDropped() {
        val cloud = o("""{"ranks":{"r1":{},"r9":{}},"memAt":{"r9":10}}""")
        val m = MemAt.merge(o("""{"ranks":{"r1":{},"r9":{}}}"""), cloud)
        assertNull((m["ranks"] as JsonObject)["r9"])
    }
}
