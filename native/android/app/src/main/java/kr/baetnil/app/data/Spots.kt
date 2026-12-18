package kr.baetnil.app.data

import android.content.Context
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n

// ★ 날씨 지점 — 옛 앱 wxSpots · wxCur 그대로 (wxInit · wxPick · wxUseGPS · wxSpotSave · wxDelSpot · syncPortSpot · wxPrefPush · wxPrefPull)
//   · 지점 하나 = { id, name, lat, lon, region }. 홈포트에서 저절로 생긴 것은 id 가 'port@배id', 사람이 만든 것은 's'+시각, 현재 위치는 'gps'.
//   · 담는 칸은 옛 앱 pKey 그대로 — 로그인했으면 'bt_spots_<uid>' · 'bt_wxcur_<uid>', 아니면 접미사 없는 칸.
//     로그인한 그때 접미사 없는 칸을 그 계정 칸으로 옮기고 지운다(옛 pMigrate). 나갈 때 접미사 없는 칸을 치운다(옛 pWipeDevice).
//   · 클라우드: userPrefs/{uid} 에 { uid, ts, spots, wxcur } 를 합쳐 쓴다(merge). 바뀌면 1.5초 모았다가 한 번 올린다.
//     받기는 로그인한 그때 한 번(+4초 뒤 한 번 더) — 기기 것과 **합친다**(같은 id 는 기기 것을 둔다).
object Spots {
    private val KEYS = listOf("bt_spots", "bt_wxcur")
    private const val HAT_NEAR_KM = 200.0
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    /** 지점이나 보는 곳이 바뀔 때마다 하나씩 오른다 — 화면이 다시 그리도록 */
    val ver = MutableStateFlow(0)

    private fun prefs() = I18n.app().getSharedPreferences("baetnil", Context.MODE_PRIVATE)
    private fun uid(): String? = runCatching { Auth.user()?.uid }.getOrNull()
    // 옛 앱 pKey
    private fun pKey(k: String): String = uid()?.let { k + "_" + it } ?: k
    // 옛 앱 pMigrate — 반드시 지운다(남기면 다음 사람이 물려받는다)
    private fun migrate() {
        val u = uid() ?: return
        val p = prefs()
        KEYS.forEach { k ->
            val old = p.getString(k, null) ?: return@forEach
            val e = p.edit()
            if (p.getString(k + "_" + u, null) == null) e.putString(k + "_" + u, old)
            e.remove(k).apply()
        }
    }
    // 옛 앱 pWipeDevice — 로그아웃할 때 계정에 안 붙은 채 남은 칸을 치운다
    fun wipeDevice() { val e = prefs().edit(); KEYS.forEach { e.remove(it) }; e.apply(); pulled = null; bump() }
    private fun bump() { ver.value = ver.value + 1 }

    private fun read(k: String): JsonElement? { migrate(); return prefs().getString(pKey(k), null)?.let { runCatching { Json.parse(it) }.getOrNull() } }
    private fun write(k: String, v: JsonElement?) {
        migrate()
        prefs().edit().putString(pKey(k), Json.str(v ?: JsonNull)).apply()
        bump()
    }

    // 옛 앱 wxInit
    fun list(): List<JsonObject> = (read("bt_spots") as? JsonArray)?.mapNotNull { it as? JsonObject }?.filter { it.n("lat") != null && it.n("lon") != null } ?: emptyList()
    private fun curStored(): JsonObject? = (read("bt_wxcur") as? JsonObject)?.takeIf { it.n("lat") != null && it.n("lon") != null }
    fun cur(): JsonObject? = curStored() ?: list().firstOrNull()
    private fun setList(l: List<JsonObject>) { write("bt_spots", JsonArray(l)); push() }
    private fun setCur(o: JsonObject?) = write("bt_wxcur", o)
    // 옛 앱 restoreData 의 지점 되살리기 — 백업의 보던 곳(wxcur), 없으면 지금 보던 곳이 목록에 있으면 그대로, 아니면 첫 지점
    fun restore(l: List<JsonObject>, cur: JsonObject?) {
        setList(l)
        val c = cur?.takeIf { it["id"] != null && it["id"] !is JsonNull }
            ?: curStored()?.takeIf { s -> l.any { it.s("id") == s.s("id") } } ?: l.firstOrNull()
        setCur(c)
    }

    fun spot(id: String, name: String, lat: Double, lon: Double): JsonObject = buildJsonObject {
        put("id", id); put("name", name); put("lat", lat); put("lon", lon); put("region", nearestRegion(lat, lon))
    }

    // 옛 앱 wxNearestRegion — 표(HAT_BUILTIN)에서 가장 가까운 기준지역. 200km 보다 멀면 아무 곳도 고르지 않는다.
    fun nearestRegion(lat: Double, lon: Double): String {
        var best = ""; var bd = Double.POSITIVE_INFINITY
        Seeds.hatBuiltin().forEach { v ->
            val la = v.n("lat") ?: return@forEach; val lo = v.n("lon") ?: return@forEach
            val dy = (la - lat) * 111.32
            val dx = (lo - lon) * 111.32 * Math.cos(lat * Math.PI / 180)
            val d = Math.hypot(dy, dx)
            if (d < bd) { bd = d; best = v.s("name") ?: "" }
        }
        return if (bd <= HAT_NEAR_KM) best else ""
    }

    // 옛 앱 wxPick
    fun pick(id: String) { list().firstOrNull { it.s("id") == id }?.let { setCur(it) } }
    // 옛 앱 wxUseGPS — 「현재 위치」 는 보는 곳으로만 두고 목록에는 넣지 않는다
    fun useGps(lat: Double, lon: Double, name: String) = setCur(spot("gps", name, lat, lon))

    // 옛 앱 wxSpotSave — 고치면 이름·자리·기준지역을 바꾸고, 새로 만들면 끝에 붙여 보는 곳으로 둔다
    fun save(editId: String?, name: String, lat: Double, lon: Double) {
        val l = list().toMutableList()
        if (editId != null) {
            val i = l.indexOfFirst { it.s("id") == editId }
            if (i >= 0) {
                val s2 = JsonObject(l[i] + mapOf("name" to JsonPrimitive(name), "lat" to JsonPrimitive(lat), "lon" to JsonPrimitive(lon),
                    "region" to JsonPrimitive(nearestRegion(lat, lon))))
                l[i] = s2
                if (curStored()?.s("id") == s2.s("id")) setCur(s2)
            }
        } else {
            val s2 = spot("s" + System.currentTimeMillis(), name, lat, lon)
            l.add(s2)
            setCur(s2)
        }
        setList(l)
    }

    // 옛 앱 wxDelSpot — 보던 지점을 지웠으면 다른 곳으로 옮긴다(빈 화면이 되면 안 된다)
    fun delete(id: String) {
        val l = list().filter { it.s("id") != id }
        setList(l)
        if (curStored()?.s("id") == id) setCur(l.firstOrNull())
    }

    // 옛 앱 syncPortSpot — 배의 홈포트로 날씨 지점(port@배id)을 만들거나 고친다.
    //   ★ 홈포트 '이름' 만 적고 지도를 안 찍었으면 앱 안의 정박지 152곳에서 이름이 맞는 것의 좌표를 쓴다.
    fun syncPortSpot(b: JsonObject?) {
        if (b == null) return
        val bid = b.s("id") ?: return
        var la = b.n("lat"); var lo = b.n("lon")
        val port = b.s("port")
        if ((la == null || lo == null) && !port.isNullOrEmpty()) {
            val key = port.replace(Regex("\\s+"), "")
            val seed = Seeds.spotSeed()
            val hit = seed.firstOrNull { (it.s("n") ?: "").replace(Regex("\\s+"), "") == key }
                ?: (if (key.length >= 2) seed.firstOrNull { (it.s("n") ?: "").replace(Regex("\\s+"), "").startsWith(key) } else null)
            if (hit != null) { la = hit.n("la"); lo = hit.n("lo") }
        }
        if (la == null || lo == null) return
        val sid = "port@$bid"
        val name = port?.ifEmpty { null } ?: b.s("name")?.ifEmpty { null }?.let { "$it 홈포트" } ?: "홈포트"
        val sp = spot(sid, name, la, lo)
        val l = list().toMutableList()
        val idx = l.indexOfFirst { it.s("id") == sid }
        val c = curStored()
        val curNeeds = c == null || c.s("id") == sid
        // 이미 같으면 아무것도 하지 않는다 (화면이 그릴 때마다 부르므로 — 올리기를 쌓지 않게)
        if (idx >= 0 && l[idx] == sp && (!curNeeds || c == sp)) return
        if (idx >= 0) l[idx] = sp else l.add(0, sp)
        setList(l)
        if (curNeeds) setCur(sp)
    }

    // ── 클라우드 (옛 앱 window.__prefs · wxPrefPush · wxPrefPull)
    private var pushJob: Job? = null
    private fun push() {
        pushJob?.cancel()
        pushJob = scope.launch {
            delay(1500)
            val u = uid() ?: return@launch
            val data = hashMapOf<String, Any?>("uid" to u, "ts" to java.time.Instant.now().toString(),
                "spots" to Json.toFs(JsonArray(list())), "wxcur" to cur()?.let { Json.toFs(it) })
            runCatching { FirebaseFirestore.getInstance().collection("userPrefs").document(u).set(data, SetOptions.merge()).await() }
        }
    }
    private var pulled: String? = null
    /** 로그인한 계정이 정해진 그때 한 번 (+4초 뒤 한 번 더) — 옛 앱 wxReload */
    fun pullOnce() {
        val u = uid() ?: return
        if (pulled == u) return
        pulled = u
        scope.launch { pull(); delay(4000); pull() }
    }
    private suspend fun pull() {
        val u = uid() ?: return
        val r = runCatching { FirebaseFirestore.getInstance().collection("userPrefs").document(u).get().await() }.getOrNull() ?: return
        val o = if (r.exists()) Json.fromFs(r.data) as? JsonObject else null
        val far = (o?.get("spots") as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()
        val mine = list()
        val ids = mine.map { it.s("id") }.toSet()
        val merged = mine + far.filter { it.s("id") !in ids && it.n("lat") != null && it.n("lon") != null }
        if (merged.size != mine.size) {
            val noCur = cur() == null
            write("bt_spots", JsonArray(merged)); push()
            if (noCur) (o?.get("wxcur") as? JsonObject)?.let { setCur(it) }
        }
        // 기기에만 있던 것이 있으면 올려 둔다 (다른 기기가 받을 수 있게)
        if (merged.size != far.size) push()
    }
}
