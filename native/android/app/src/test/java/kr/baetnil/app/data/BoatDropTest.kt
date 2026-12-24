package kr.baetnil.app.data

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.*
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// 옛 4.132 · 4.137 — 로그아웃 · 다른 사람 로그인 때 남의 배를 내려도 못 올린 기록은 안 없어지는지 (기기 없이, 가짜 DB 로)
class BoatDropTest {
    private class Fake : BoatDrop.Db {
        val boats = LinkedHashMap<String, Boat>()
        val recs = HashMap<String, MutableList<Pair<String, Boolean>>>()   // 배 → (기록 id, 못 올림)
        var stash: String? = null
        override suspend fun boats() = boats.values.toList()
        override suspend fun hasPending(boatId: String) = recs[boatId]?.any { it.second } == true
        override suspend fun dropAll(boatId: String) { recs.remove(boatId); boats.remove(boatId) }
        override suspend fun dropBoatRow(boatId: String) { boats.remove(boatId) }
        override suspend fun putBoat(b: Boat) { boats[b.id] = b }
        override fun stashGet() = stash
        override fun stashSet(v: String) { stash = v }
    }
    private val ranks = """{"r0":{"id":"r0","owner":true},"r1":{"id":"r1","owner":false}}"""
    private fun boat(id: String, members: String, dirty: Boolean = false) =
        Boat(id, """{"id":"$id","name":"$id","ranks":$ranks,"members":$members}""", 1L, dirty)
    private fun Fake.add(b: Boat, vararg rs: Pair<String, Boolean>) { boats[b.id] = b; recs[b.id] = rs.toMutableList() }

    // ① 로그아웃 — 내가 선주인 배 · 주인 없는 배는 남고, 내가 선원인 남의 배만 내린다
    @Test fun logoutDropsOnlyOthersBoats() = runBlocking {
        val db = Fake()
        db.add(boat("mine", """{"A":"r0"}"""), "m1" to false)
        db.add(boat("theirs", """{"B":"r0","A":"r1"}"""), "t1" to false)
        db.add(boat("solo", "{}"), "s1" to true)
        val gone = BoatDrop.dropGuest(db, "A")
        assertEquals(listOf("theirs"), gone)
        assertEquals(setOf("mine", "solo"), db.boats.keys)
        assertEquals(listOf("m1" to false), db.recs["mine"])
        assertEquals(listOf("s1" to true), db.recs["solo"])
        assertNull(db.recs["theirs"])
    }
    // 로그인 안 한 채(누구였는지 모름)면 아무것도 안 내린다 (옛 boatOwnedBy: uid 없으면 로컬 전용)
    @Test fun logoutWithoutUidKeepsAll() = runBlocking {
        val db = Fake()
        db.add(boat("theirs", """{"B":"r0"}"""), "t1" to false)
        assertEquals(emptyList<String>(), BoatDrop.dropGuest(db, null))
        assertEquals(setOf("theirs"), db.boats.keys)
    }
    // 옛 배 — 등급 없이 역할 문자열
    @Test fun oldRoleString() {
        assertTrue(BoatDrop.ownedBy(Json.parse("""{"members":{"A":"owner"}}""").jsonObject, "A"))
        assertTrue(!BoatDrop.ownedBy(Json.parse("""{"members":{"A":"crew"}}""").jsonObject, "A"))
    }

    // ② 다른 사람(C)이 로그인 — 앞사람(A) 배 가운데 못 올린 기록이 있는 배는 넣어 두고, 없는 배는 내린다. A 가 돌아오면 그대로
    @Test fun otherLoginStashesUnsentAndOwnerGetsThemBack() = runBlocking {
        val db = Fake()
        db.add(boat("unsent", """{"A":"r0"}"""), "u1" to true, "u2" to false)
        db.add(boat("boatDirty", """{"A":"r0"}""", dirty = true), "d1" to false)
        db.add(boat("synced", """{"A":"r0"}"""), "y1" to false)
        db.add(boat("solo", "{}"), "s1" to true)
        db.add(boat("cBoat", """{"C":"r0"}"""), "c1" to false)

        val gone = BoatDrop.dropOther(db, "C")
        assertEquals(setOf("unsent", "boatDirty", "synced"), gone.toSet())
        assertEquals(setOf("solo", "cBoat"), db.boats.keys)              // 주인 없는 배 · 내 배는 그대로
        // 못 올린 것이 있는 배: 목록에서만 빠지고 기록은 그대로
        assertEquals(listOf("u1" to true, "u2" to false), db.recs["unsent"])
        assertEquals(listOf("d1" to false), db.recs["boatDirty"])
        // 다 올린 배: 기기에서 내림 (A 가 로그인하면 클라우드에서 돌아온다)
        assertNull(db.recs["synced"])
        assertNotNull(db.stash)

        // C 는 꺼낼 것이 없다
        assertEquals(0, BoatDrop.unstash(db, "C"))
        // A 가 돌아옴: 먼저 꺼내고(옛 순서 unstash → dropOther)
        assertEquals(2, BoatDrop.unstash(db, "A", now = 9L))
        BoatDrop.dropOther(db, "A")
        assertEquals(setOf("unsent", "boatDirty", "solo"), db.boats.keys - "cBoat")
        assertTrue(db.boats["unsent"]!!.dirty)                           // 다시 올라가게
        assertEquals(listOf("u1" to true, "u2" to false), db.recs["unsent"])
        assertEquals(listOf("d1" to false), db.recs["boatDirty"])
        assertEquals(listOf("s1" to true), db.recs["solo"])
        // 꺼낸 뒤에는 다시 안 나온다
        assertEquals(0, BoatDrop.unstash(db, "A"))
    }
    // ③ 주인 없는 배는 로그아웃 · 로그인 어느 쪽에서도 남는다
    @Test fun soloBoatAlwaysStays() = runBlocking {
        val db = Fake()
        db.add(boat("solo", "{}"), "s1" to true)
        BoatDrop.dropGuest(db, "A"); BoatDrop.dropOther(db, "C")
        assertEquals(setOf("solo"), db.boats.keys)
        assertEquals(listOf("s1" to true), db.recs["solo"])
    }
}
