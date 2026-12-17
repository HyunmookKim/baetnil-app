package kr.baetnil.app.data

import android.content.Context
import androidx.room.*
import kotlinx.coroutines.flow.Flow

// ★ 폰 안 데이터베이스 — 화면은 언제나 여기서 읽는다(인터넷을 기다리지 않는다).
//   서버(파이어베이스)의 배 기록 칸(boats/{배}/{칸}/{기록})을 그대로 비춘다.
//   칸 이름은 옛 앱과 같다(Cloud.COLLS). 기록 한 줄 = 서버 문서 한 장(JSON 그대로, _u 는 뗀다).
@Entity(tableName = "rec", primaryKeys = ["boatId", "coll", "id"],
        indices = [Index(value = ["boatId", "coll"])])
data class Rec(
    val boatId: String,
    val coll: String,
    val id: String,
    val json: String,              // 서버 문서 그대로
    val updatedAt: Long,           // 마지막으로 바뀐 때(ms)
    val dirty: Boolean = false,    // 폰에서 고쳤고 아직 서버에 못 올린 것
    val deleted: Boolean = false,  // 폰에서 지웠고 아직 서버에서 못 지운 것
)

@Entity(tableName = "boat")
data class Boat(
    @PrimaryKey val id: String,
    val json: String,
    val updatedAt: Long,
    val dirty: Boolean = false,
)

// 칸마다 마지막으로 받은 자국 — 옛 앱 syncBase 와 같은 뜻: u = 받은 문서 중 가장 늦은 _u, n = 서버 개수
@Entity(tableName = "syncstate", primaryKeys = ["boatId", "coll"])
data class SyncState(val boatId: String, val coll: String, val u: String, val n: Long)

@Dao
interface RecDao {
    @Query("SELECT * FROM rec WHERE boatId = :boatId AND coll = :coll AND deleted = 0 ORDER BY updatedAt DESC")
    fun watch(boatId: String, coll: String): Flow<List<Rec>>

    @Query("SELECT * FROM rec WHERE boatId = :boatId AND coll = :coll")
    suspend fun all(boatId: String, coll: String): List<Rec>

    @Query("SELECT COUNT(*) FROM rec WHERE boatId = :boatId AND coll = :coll AND deleted = 0")
    suspend fun count(boatId: String, coll: String): Long

    @Query("SELECT * FROM rec WHERE boatId = :boatId AND (dirty = 1 OR deleted = 1)")
    suspend fun pending(boatId: String): List<Rec>

    @Upsert suspend fun put(r: Rec)
    @Upsert suspend fun putAll(rs: List<Rec>)

    @Query("DELETE FROM rec WHERE boatId = :boatId AND coll = :coll AND id = :id")
    suspend fun drop(boatId: String, coll: String, id: String)

    @Query("SELECT * FROM boat ORDER BY updatedAt DESC")
    fun watchBoats(): Flow<List<Boat>>

    @Query("SELECT * FROM boat")
    suspend fun boats(): List<Boat>

    @Upsert suspend fun putBoat(b: Boat)

    // 배 지우기 (옛 delBoatData — 그 배의 칸을 모두 지운다)
    @Query("DELETE FROM rec WHERE boatId = :boatId")
    suspend fun dropBoatRecs(boatId: String)
    @Query("DELETE FROM boat WHERE id = :id")
    suspend fun dropBoat(id: String)
    @Query("DELETE FROM syncstate WHERE boatId = :boatId")
    suspend fun dropBoatState(boatId: String)

    @Query("SELECT * FROM syncstate WHERE boatId = :boatId")
    suspend fun states(boatId: String): List<SyncState>

    @Upsert suspend fun putState(s: SyncState)
}

@Database(entities = [Rec::class, Boat::class, SyncState::class], version = 1, exportSchema = false)
abstract class LocalDb : RoomDatabase() {
    abstract fun recs(): RecDao
    companion object {
        @Volatile private var one: LocalDb? = null
        fun get(c: Context): LocalDb = one ?: synchronized(this) {
            one ?: Room.databaseBuilder(c.applicationContext, LocalDb::class.java, "baetnil.db").build().also { one = it }
        }
    }
}
