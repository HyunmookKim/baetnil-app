package kr.baetnil.app.data

import android.content.Context
import androidx.room.*
import kotlinx.coroutines.flow.Flow

// ★ 폰 안 데이터베이스 — 화면은 언제나 여기서 읽는다(인터넷을 기다리지 않는다).
//   서버(파이어베이스)의 배 기록 칸(boats/{배}/{칸}/{기록})을 그대로 비춘다.
//   칸 이름은 옛 앱과 같다: items·trash·maint·repair·voyage·fuel·runs·contacts·vdocs·checkt·mrtrash·lockers·shapes·posts·dgimgs·reviews·scheds
//   기록 한 줄 = 서버 문서 한 장(JSON 그대로) — 옛 앱과 자료 모양이 한 글자도 안 달라진다.
@Entity(tableName = "rec", primaryKeys = ["boatId", "coll", "id"],
        indices = [Index(value = ["boatId", "coll"])])
data class Rec(
    val boatId: String,
    val coll: String,
    val id: String,
    val json: String,            // 서버 문서 그대로
    val updatedAt: Long,         // 마지막으로 바뀐 때(ms)
    val dirty: Boolean = false,  // 폰에서 고쳤고 아직 서버에 못 올린 것
)

@Entity(tableName = "boat")
data class Boat(
    @PrimaryKey val id: String,
    val json: String,
    val updatedAt: Long,
    val dirty: Boolean = false,
)

@Dao
interface RecDao {
    @Query("SELECT * FROM rec WHERE boatId = :boatId AND coll = :coll ORDER BY updatedAt DESC")
    fun watch(boatId: String, coll: String): Flow<List<Rec>>

    @Query("SELECT * FROM rec WHERE dirty = 1")
    suspend fun dirty(): List<Rec>

    @Upsert suspend fun put(r: Rec)
    @Upsert suspend fun putAll(rs: List<Rec>)

    @Query("SELECT * FROM boat ORDER BY updatedAt DESC")
    fun watchBoats(): Flow<List<Boat>>

    @Upsert suspend fun putBoat(b: Boat)
}

@Database(entities = [Rec::class, Boat::class], version = 1, exportSchema = false)
abstract class LocalDb : RoomDatabase() {
    abstract fun recs(): RecDao
    companion object {
        @Volatile private var one: LocalDb? = null
        fun get(c: Context): LocalDb = one ?: synchronized(this) {
            one ?: Room.databaseBuilder(c.applicationContext, LocalDb::class.java, "baetnil.db").build().also { one = it }
        }
    }
}
