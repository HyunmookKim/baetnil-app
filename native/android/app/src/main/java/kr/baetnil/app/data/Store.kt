package kr.baetnil.app.data

import android.content.Context
import android.content.SharedPreferences
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.*
import kr.baetnil.app.t
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*

// ★ 앱 전체가 보는 한 곳 — 화면은 언제나 폰 DB 를 본다(Flow). 서버 맞추기는 뒤에서 한다.
//   옛 앱의 boats · currentBoatId · items … 전역 변수와 saveLocal · cloudPull · pushNow 를 이것 하나로 모았다.
object Store {
    lateinit var db: LocalDb; private set
    private lateinit var prefs: SharedPreferences
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    // 옛 앱 BOAT_FIELDS — 배 문서에 올리는 칸. 칸을 만들면 여기도 넣는다(옛 앱과 같아야 한다).
    val BOAT_FIELDS = listOf("name","type","port","maker","model","year","lat","lon","code","phone","trkHide",
        "cinfo","spec","members","memberNames","ranks","roster","openJoin","pub","intro","createdAt","tideStyle","fuelSet")
    // 옛 앱 BOAT_TYPES
    val BOAT_TYPES = linkedMapOf("sail" to "세일링 요트", "power" to "모터보트·요트", "fishing" to "낚시·유어선",
        "fishery" to "어선", "other" to "기타")

    val cur = MutableStateFlow<String?>(null)
    val status = MutableStateFlow("")       // 머리줄 동기화 글자 — 비어 있으면 아무것도 안 쓴다 (옛 setSync · #syncState)
    // 옛 lastPushErr — 머리줄 글자를 누르면 보여 줄 까닭 (옛 syncTap). 없으면 누르면 그냥 다시 맞춘다
    @Volatile var lastErr: String? = null
    val locked = MutableStateFlow(false)    // 옛 앱 「편집 중」/「보기 전용」 (unlocked 반대)
    val theme = MutableStateFlow("sunset")  // 옛 앱 bt_theme — sunset · light · black
    val size = MutableStateFlow("normal")   // 옛 앱 bt_fs — normal · big · bigger

    fun init(c: Context) {
        db = LocalDb.get(c)
        prefs = c.getSharedPreferences("baetnil", Context.MODE_PRIVATE)
        cur.value = prefs.getString("bt_curboat", null)
        locked.value = prefs.getBoolean("bt_locked", false)
        theme.value = prefs.getString("bt_theme", "sunset")!!
        size.value = prefs.getString("bt_fs", "normal")!!
        scope.launch { boat.collect { boatNow = it } }
        scope.launch {
            // 고른 배가 없으면 폰에 있는 첫 배
            if (cur.value == null) db.recs().boats().firstOrNull()?.let { pick(it.id) }
            kick()
        }
    }

    private fun uidSafe(): String? = runCatching { FirebaseApp.getInstance(); FirebaseAuth.getInstance().currentUser?.uid }.getOrNull()
    private fun cloud(): Cloud? = if (uidSafe() != null) Cloud() else null

    fun pick(id: String) {
        // ★ 항적은 지금 배의 항해에만 적힌다 — 배를 바꾸기 전에 멈춰야 점이 남는다 (옛 앱 switchBoat)
        if (cur.value != null && cur.value != id) kr.baetnil.app.Trk.boatPicking(id)
        cur.value = id; prefs.edit().putString("bt_curboat", id).apply(); kick() }
    fun setLocked(v: Boolean) { locked.value = v; prefs.edit().putBoolean("bt_locked", v).apply() }
    fun setLook(k: String, v: String) {
        if (k == "theme") { theme.value = v; prefs.edit().putString("bt_theme", v).apply() }
        if (k == "size") { size.value = v; prefs.edit().putString("bt_fs", v).apply() }
    }
    // 옛 setCc — 「선택 안 함」('') 이면 지운다 (그때는 배가 매인 자리로 짐작한다)
    // ★ 옛 ccValid — 한국 · 일본 · 러시아 말고 다른 나라도 고를 수 있다 (옛 CC_ALL, Cc.kt)
    fun setCc(v: String) { if (v.isNotEmpty() && Berth.COUNTRIES.none { it.k == v } && !Cc.valid(v)) return
        prefs.edit().apply { if (v.isEmpty()) remove("bt_cc") else putString("bt_cc", v) }.apply() }

    // ── 배 지우기 (옛 doDelBoat) — 확인은 화면이 받는다
    suspend fun delBoat(id: String) {
        // ★ 지금 배를 지우는데 그 배 항해를 기록 중이면 먼저 멈춘다 (4.139)
        if (kr.baetnil.app.Trk.now?.boat == id) runCatching { kr.baetnil.app.Trk.stop() }
        BoatDel.local(id)
        BoatDel.cloud(id)
        if (cur.value == id) {
            val next = db.recs().boats().firstOrNull()?.id
            cur.value = next; prefs.edit().apply { if (next == null) remove("bt_curboat") else putString("bt_curboat", next) }.apply()
            kick()
        }
    }

    // ── 배 목록
    val boats: Flow<List<JsonObject>> = flow { emitAll(db.recs().watchBoats()) }
        .map { l -> l.map { Json.parse(it.json).jsonObject } }
    val boat: Flow<JsonObject?> = combine(boats, cur) { l, c -> l.firstOrNull { it.s("id") == c } ?: l.firstOrNull() }

    // ── 기록: 지금 배의 한 칸
    @OptIn(ExperimentalCoroutinesApi::class)
    fun recs(coll: String): Flow<List<JsonObject>> = cur.flatMapLatest { b ->
        if (b == null) flowOf(emptyList()) else db.recs().watch(b, coll).map { l -> l.map { Json.parse(it.json).jsonObject } }
    }

    // 고치기·넣기 — 옛 앱 stampEdits 처럼 사람이 고친 때(_m)를 찍는다. 서버에는 뒤에서 올린다.
    fun put(coll: String, o: JsonObject) = scope.launch {
        val b = cur.value ?: return@launch
        val id = o.s("id") ?: return@launch
        val body = JsonObject(o + ("_m" to JsonPrimitive(System.currentTimeMillis())))
        try { db.recs().put(Rec(b, coll, id, Json.str(body), System.currentTimeMillis(), dirty = true)) }
        catch (e: CancellationException) { throw e }
        catch (e: Exception) {
            // ★ 옛 saveLocal — 물품을 기기에 못 넣었으면(저장 공간 부족 등) 말한다. 조용히 넘어가면 넣은 줄 안다
            if (coll == "items") withContext(Dispatchers.Main) { kr.baetnil.app.ui.Say.tell(t("저장하지 못했습니다. 기기 저장 공간이 부족할 수 있습니다. 파일로 저장한 뒤 다시 시도해 주세요."), big = true) }
            return@launch
        }
        kick(); Pub.refresh()
    }

    // ── 항적(Trk)이 쓰는 문 — 기록 중인 배는 지금 고른 배와 다를 수 있어 배를 밝혀서 읽고 쓴다.
    //   push=false 는 옛 앱 saveLocal (기기에만 넣어 두고 서버로는 바로 안 올린다 — 점마다 올리면 배터리를 먹는다)
    suspend fun getRec(boat: String, coll: String, id: String): JsonObject? =
        db.recs().all(boat, coll).firstOrNull { it.id == id && !it.deleted }?.let { Json.parse(it.json).jsonObject }
    suspend fun putRec(boat: String, coll: String, o: JsonObject, push: Boolean) {
        val id = o.s("id") ?: return
        val body = JsonObject(o + ("_m" to JsonPrimitive(System.currentTimeMillis())))
        db.recs().put(Rec(boat, coll, id, Json.str(body), System.currentTimeMillis(), dirty = true))
        if (push) { kick(); Pub.refresh() }
    }

    // 합쳐진 물품 — 옛 doMerge 의 filter(!dead) : 휴지통으로 가지 않고 사라진다 (서버에서도)
    fun dropItems(ids: Collection<String>) = scope.launch {
        val b = cur.value ?: return@launch
        val now = System.currentTimeMillis()
        db.recs().all(b, "items").filter { it.id in ids }.forEach { r -> db.recs().put(r.copy(deleted = true, dirty = true, updatedAt = now)) }
        kick(); Pub.refresh()
    }
    // 되돌리기가 쓰는 — 지금 이 물품 (그새 바뀐 수량 · 사진은 그대로 두고 자리만 되돌린다)
    suspend fun itemNow(id: String?): JsonObject? {
        val b = cur.value ?: return null
        return db.recs().all(b, "items").firstOrNull { it.id == id && !it.deleted }?.let { Json.parse(it.json).jsonObject }
    }

    // 물품 지우기 — 옛 앱 deleteItem: 상자면 속까지, 휴지통(trash)에 _delAt 을 붙여 옮긴다
    fun deleteItems(ids: Collection<String>, all: List<JsonObject>) = scope.launch {
        val b = cur.value ?: return@launch
        val dead = HashSet(ids)
        all.filter { it.s("parentId") in ids }.forEach { dead.add(it.s("id")!!) }
        val now = System.currentTimeMillis()
        all.filter { it.s("id") in dead }.forEach { it2 ->
            val id = it2.s("id")!!
            db.recs().put(Rec(b, "trash", id, Json.str(JsonObject(it2 + ("_delAt" to JsonPrimitive(now)))), now, dirty = true))
            db.recs().all(b, "items").firstOrNull { it.id == id }?.let { r -> db.recs().put(r.copy(deleted = true, updatedAt = now)) }
        }
        kick(); Pub.refresh()
    }

    // 다른 기록 지우기 — 옛 앱 mrTrash: {id: '<kind>_<id>', kind, data, delAt}
    fun deleteRec(coll: String, kind: String, o: JsonObject) = scope.launch {
        val b = cur.value ?: return@launch
        val id = o.s("id") ?: return@launch
        val now = System.currentTimeMillis()
        val t = buildJsonObject {
            put("id", "${kind}_$id"); put("kind", kind); put("data", o)
            put("delAt", java.time.Instant.now().toString())
        }
        db.recs().put(Rec(b, "mrtrash", "${kind}_$id", Json.str(t), now, dirty = true))
        db.recs().all(b, coll).firstOrNull { it.id == id }?.let { r -> db.recs().put(r.copy(deleted = true, updatedAt = now)) }
        kick(); Pub.refresh()
    }

    // ── 휴지통 (옛 앱 restoreItem · mrRestore · purgeItem · mrPurge · purgeAll)
    val KIND_COLL = mapOf("maint" to "maint", "gear" to "maint", "mlog" to "maint", "review" to "reviews", "sched" to "scheds",
        "repair" to "repair", "voyage" to "voyage", "fuel" to "fuel", "run" to "runs", "contact" to "contacts", "vdoc" to "vdocs", "check" to "checkt")
    // 완전삭제는 줄을 없애지 않고 표만 남긴다 (옛 goneStub — 꺼져 있던 기기가 되살리지 못하게)
    fun goneStub(x: JsonObject): JsonObject = buildJsonObject {
        put("id", x["id"] ?: JsonNull); put("gone", true); put("goneAt", java.time.Instant.now().toString())
        x["kind"]?.let { put("kind", it) }
        (x["data"] as? JsonObject)?.get("id")?.let { put("data", buildJsonObject { put("id", it) }) }
    }
    fun restoreItem(t: JsonObject, trash: List<JsonObject>, items: List<JsonObject>) = scope.launch {
        val b = cur.value ?: return@launch
        if (t.b("gone")) return@launch
        val id = t.s("id")!!
        val set = listOf(t) + (if (t.b("box")) trash.filter { it.s("parentId") == id } else emptyList())
        val now = System.currentTimeMillis()
        set.forEach { x ->
            var o = JsonObject(x - "_delAt")
            if (x === t && x.s("parentId") != null && items.none { it.s("id") == x.s("parentId") } && trash.none { it.s("id") == x.s("parentId") })
                o = JsonObject(o + ("parentId" to JsonNull))
            db.recs().put(Rec(b, "items", o.s("id")!!, Json.str(o), now, dirty = true))
            db.recs().all(b, "trash").firstOrNull { it.id == o.s("id") }?.let { r -> db.recs().put(r.copy(deleted = true, updatedAt = now)) }
        }
        kick(); Pub.refresh()
    }
    fun mrRestore(e: JsonObject) = scope.launch {
        val b = cur.value ?: return@launch
        val d = e["data"] as? JsonObject ?: return@launch
        if (e.b("gone")) return@launch
        val coll = KIND_COLL[e.s("kind")] ?: return@launch
        val now = System.currentTimeMillis()
        db.recs().put(Rec(b, coll, d.s("id")!!, Json.str(d), now, dirty = true))
        db.recs().all(b, "mrtrash").firstOrNull { it.id == e.s("id") }?.let { r -> db.recs().put(r.copy(deleted = true, updatedAt = now)) }
        kick(); Pub.refresh()
    }
    fun purge(coll: String, xs: List<JsonObject>) = scope.launch {
        val b = cur.value ?: return@launch
        val now = System.currentTimeMillis()
        db.recs().putAll(xs.map { Rec(b, coll, it.s("id")!!, Json.str(goneStub(it)), now, dirty = true) })
        kick()
    }

    // ── 새 배 (옛 앱 createBoat — 기본 등급·연료 설정·공개 기본값 그대로)
    // 옛 앱 createBoat — 제조사·모델·연식(1800 넘을 때만)·지도에서 고른 홈포트 위치까지 담는다
    fun createBoat(name: String, type: String, port: String, lat: Double?, lon: Double?,
                   maker: String = "", model: String = "", year: Int? = null) = scope.launch {
        val id = newId()
        val me = runCatching { FirebaseAuth.getInstance().currentUser }.getOrNull()
        val ranks = Seeds.ranks()
        val owner = ranks.values.first { it.jsonObject["owner"]?.jsonPrimitive?.boolean == true }.jsonObject.s("id")!!
        val nb = buildJsonObject {
            put("id", id); put("name", name); put("type", type); put("port", port)
            put("maker", maker); put("model", model); put("year", if (year != null && year > 1800) JsonPrimitive(year) else JsonNull)
            put("lat", lat?.let { JsonPrimitive(it) } ?: JsonNull); put("lon", lon?.let { JsonPrimitive(it) } ?: JsonNull)
            put("code", boatCode(name)); put("createdAt", java.time.Instant.now().toString())
            put("members", buildJsonObject { if (me != null) put(me.uid, owner) })
            if (me != null) put("memberNames", buildJsonObject { put(me.uid, me.displayName ?: me.email ?: "이름 미등록") })
            put("fuelSet", buildJsonObject { put("how", "gauge") })
            put("pub", buildJsonObject { listOf("spec","intro","board","voyage","maint","gear","review").forEach { put(it, true) } })
            put("ranks", ranks)
            // 옛 앱 applyWxLimits — 선종으로 날씨 한계값을 채워 둔다
            put("spec", buildJsonObject { Wx.suggest(type, null).forEach { (k, v) -> put(k, v) } })
        }
        db.recs().putBoat(Boat(id, Json.str(nb), System.currentTimeMillis(), dirty = true))
        // 옛 앱 createBoat — 새 배는 선종 정기점검 · 연락처 · 출항 전 점검표를 깔고 시작한다 (손 안 댄 기본 항목이라 _m 없음)
        val now = System.currentTimeMillis(); val c = ccFor(lat, lon)   // 옛 앱 createBoat — 새 배가 지금 배가 된 뒤 boatCc() 를 본다
        val rows = Seeds.maint(type).map { "maint" to it } + Seeds.contacts(c).map { "contacts" to it } + Seeds.checks(c).map { "checkt" to it }
        db.recs().putAll(rows.map { (coll, o) -> Rec(id, coll, o.s("id")!!, Json.str(o), now, dirty = true) })
        pick(id)
    }

    // 체크리스트 체크 상태 — 옛 앱처럼 이 기기에만, 배마다 따로 (bt_check2_<배>) : {목록id: {p: 주기표, ids: [...]}}
    val ckTick = MutableStateFlow(0)
    private fun ckKey() = "bt_check2_" + (cur.value ?: "x")
    private fun ckState(): JsonObject = runCatching { Json.parse(prefs.getString(ckKey(), "{}")!!).jsonObject }.getOrDefault(JsonObject(emptyMap()))
    fun ckDone(listId: String, cycle: String?): List<String> {
        val e = ckState()[listId] as? JsonObject ?: return emptyList()
        if (e.s("p") != Logic.ckPeriod(cycle)) return emptyList()
        return e.arr("ids").mapNotNull { (it as? JsonPrimitive)?.content }
    }
    fun ckSetDone(listId: String, cycle: String?, ids: List<String>) {
        val st = ckState() + (listId to buildJsonObject { put("p", Logic.ckPeriod(cycle)); put("ids", JsonArray(ids.map { JsonPrimitive(it) })) })
        prefs.edit().putString(ckKey(), Json.str(JsonObject(st))).apply(); ckTick.value++
    }

    // 옛 앱 boatCc — ① 사람이 처음 설정에서 고른 나라(bt_cc)가 제일 앞이다
    //   (자리로만 정하면 일본에 놀러 갔을 때 긴급 연락처·법 안내가 저절로 바뀐다 — 사장님: 「사용자가 혼란이 올 수도 있으니까」)
    //   ② 안 골랐으면 배가 매인 자리(홈포트 lat · lon)로 짐작한다 (옛 앱 countryOf({lat, lon}))
    //   ③ 그래도 모르면 '' — 짐작하지 않는다
    fun cc(): String = ccFor(boatNow?.n("lat"), boatNow?.n("lon"))
    fun ccFor(la: Double?, lo: Double?): String {
        prefs.getString("bt_cc", null)?.takeIf { v -> Berth.COUNTRIES.any { it.k == v } || Cc.valid(v) }?.let { return it }
        if (la != null && lo != null) Berth.countryAt(la, lo).takeIf { it.isNotEmpty() }?.let { return it }
        return ""
    }
    // 지금 배 — 화면 밖(값 단위 · 리뷰 단위 · 새 배 기본값)에서 바로 읽으려고 붙들어 둔다
    @Volatile private var boatNow: JsonObject? = null
    fun boatNowOrNull(): JsonObject? = boatNow      // 목록 줄이 지금 배를 볼 때 (낚시배면 잡은 수)
    // 옛 앱 localStorage 의 보는 기준들 (bt_ehfrom@배 · bt_ehtot@배 …) — 이 기기에만
    fun prefGet(k: String): String? = prefs.getString(k, null)
    fun prefSet(k: String, v: String?) { prefs.edit().apply { if (v == null) remove(k) else putString(k, v) }.apply() }
    fun prefHas(k: String): Boolean = prefs.contains(k)
    fun prefBool(k: String, v: Boolean) { prefs.edit().putBoolean(k, v).apply() }

    fun saveBoat(o: JsonObject) = scope.launch {
        val id = o.s("id") ?: return@launch
        db.recs().putBoat(Boat(id, Json.str(o), System.currentTimeMillis(), dirty = true))
        kick(); Pub.refresh()
    }

    // 옛 saveBoatCloud(b, true) — 기기에 두고, 바로 클라우드에 올려 본다. 올라갔는지를 돌려준다
    //   (옛 approveJoin — 안 올라갔는데 「받았습니다」 라고 하면 다음 받아오기에서 사라진다)
    suspend fun saveBoatNow(o: JsonObject): Boolean {
        val id = o.s("id") ?: return false
        val row = Boat(id, Json.str(o), System.currentTimeMillis(), dirty = true)
        db.recs().putBoat(row)
        Pub.refresh()
        if (kr.baetnil.app.Auth.user() == null) return false
        val body = HashMap<String, Any?>()
        BOAT_FIELDS.forEach { k -> body[k] = o[k]?.let { Json.toFs(it) } }
        val ok = runCatching {
            FirebaseFirestore.getInstance().collection("boats").document(id).set(body, SetOptions.merge()).await()
            db.recs().putBoat(row.copy(dirty = false))
        }.isSuccess
        kick()
        return ok
    }

    // ── 배 공개(Pub)가 쓰는 읽기 — 지운 것은 빼고
    suspend fun boatDoc(id: String): JsonObject? =
        db.recs().boats().firstOrNull { it.id == id }?.let { Json.parse(it.json).jsonObject }
    suspend fun allRecs(boat: String, coll: String): List<JsonObject> =
        db.recs().all(boat, coll).filter { !it.deleted }.map { Json.parse(it.json).jsonObject }

    // ── 서버 맞추기 (뒤에서). 여러 번 불려도 한 번씩 차례로.
    private var job: Job? = null
    @Volatile private var again = false      // 도는 사이에 또 불렸다(배를 바꿨거나 또 고쳤다) — 끝나면 한 번 더
    fun kick() {
        if (job?.isActive == true) { again = true; return }
        job = scope.launch {
            do { again = false
                // ★ 옛 __initCloud — 받기가 안 되면 까닭을 정확히 말한다(옛 cloudErrText · cloudErrHelp).
                //   「오프라인」 한 마디로 뭉개면 사람이 엉뚱한 곳을 고친다(옛 앱: 한도 초과를 오프라인이라 띄웠던 일).
                runCatching { refresh() }.onFailure { e -> lastErr = kr.baetnil.app.I18n.t(cloudErrHelp(e)); status.value = cloudErrText(e) }
            } while (again)
        }
    }

    // ★ 옛 syncUp · syncDown — 「동기화」 한 단어로는 올리는 건지 받는 건지 알 수 없다. 둘로 나눈다.
    // 손으로 올리기 (실패하면 이유를 그대로 보여준다). 설정에서 누른 것이라 보기 전용이어도 올린다(옛 5.18 pushFree).
    fun syncUp() {
        if (cloud() == null) { kr.baetnil.app.ui.Say.tell(t("로그인한 상태에서만 클라우드를 사용합니다")); return }
        // 받아오기가 아직 안 끝났으면 지금은 못 나간다 — 올렸다고 하면 거짓말이다 (끝나면 kick 이 한 번 더 돈다)
        if (job?.isActive == true) { again = true; kr.baetnil.app.ui.Say.tell(t("클라우드에서 내려받는 중입니다. 끝나면 이어서 업로드합니다.")); return }
        lastErr = null
        seedForce = true
        job = scope.launch {
            var fail: String? = null
            try { refresh() } catch (e: CancellationException) { throw e } catch (e: Exception) {
                fail = errLine(e); lastErr = t(cloudErrHelp(e)); status.value = cloudErrText(e) }
            // 받기는 됐는데 올리기가 막힌 것은 refresh 가 lastErr 에 남긴다
            val why = fail ?: lastErr
            if (why != null) kr.baetnil.app.ui.Say.tell(t("올리지 못했습니다.\n\n") + why
                + t("\n\n같은 문제가 계속되면 고객센터로 문의해 주세요."), big = true)
            else kr.baetnil.app.ui.Say.tell(t("이 기기의 기록을 클라우드에 올렸습니다."), kind = "good")
        }
    }
    // 손으로 받아오기 — 이 기기 기록이 클라우드 것으로 바뀐다. 먼저 알린다.
    suspend fun syncDown() {
        if (cloud() == null) { kr.baetnil.app.ui.Say.tell(t("로그인한 상태에서만 클라우드를 사용합니다")); return }
        if (!kr.baetnil.app.ui.Say.ask(t("클라우드에서 가져옵니다.\n\n")
            + t("이 기기에만 있고 아직 올리지 않은 기록은\n클라우드의 기록으로 덮어쓰일 수 있습니다.\n\n")
            + t("계속할까요?"), ok = t("가져오기"), warn = true)) return
        // ★ 손으로 누른 것은 '전부 다시' 라는 뜻이다. 지난 셈을 버리고 통째로 받는다 (옛 clearSyncBase — 지금 배만).
        //   무언가 어긋났을 때 사람이 스스로 바로잡을 수 있는 유일한 길이다.
        job?.join()
        cur.value?.let { db.recs().dropBoatState(it) }
        status.value = "불러오는 중…"
        val j = scope.launch {
            try {
                refresh()
                kr.baetnil.app.ui.Say.tell(t("클라우드에서 가져왔습니다."), kind = "good")
            } catch (e: CancellationException) { throw e } catch (e: Exception) {
                lastErr = t(cloudErrHelp(e)); status.value = cloudErrText(e)
                // ★ 큰 창 — 다시 로그인하거나 한도가 풀릴 때까지 기다려야 한다. 읽고 넘어갈 말이 아니다.
                kr.baetnil.app.ui.Say.tell(t(cloudErrHelp(e)), big = true)
            }
        }
        job = j
    }

    // 옛 cloudErrText · cloudErrHelp 그대로 — 파이어베이스 오류 이름(RESOURCE_EXHAUSTED …)을 옛 앱의 code(resource-exhausted …) 꼴로 맞춰 본다
    private fun errCode(e: Throwable): String =
        (((e as? com.google.firebase.firestore.FirebaseFirestoreException)?.code?.name ?: "") + " " + (e.message ?: "")).lowercase().replace('_', '-')
    fun cloudErrText(e: Throwable): String {
        val c = errCode(e)
        if (Regex("resource-exhausted|429").containsMatchIn(c)) return "오늘 클라우드 한도 초과 · 눌러서 확인"
        if (c.contains("permission-denied")) return "권한이 없습니다 · 눌러서 확인"
        if (c.contains("unauthenticated")) return "로그아웃됨 · 눌러서 확인"
        return "오프라인 · 로컬"
    }
    fun cloudErrHelp(e: Throwable): String {
        val c = errCode(e)
        if (Regex("resource-exhausted|429").containsMatchIn(c))
            return "오늘의 클라우드 사용량을 모두 사용했습니다.\n\n· 기기에 저장된 기록은 그대로 있으며, 앱의 모든 기능을 계속 사용할 수 있습니다.\n· 다른 기기와의 동기화만 잠시 중지됩니다.\n· 매일 한 번(한국 시간 오후 4시쯤) 자동으로 초기화됩니다.\n\n이 문제가 반복되면 운영자에게 알려 주세요. 고객센터에서 보낼 수 있습니다."
        if (c.contains("permission-denied"))
            return "이 배의 자료를 볼 권한이 없습니다.\n\n선주에게 등급 확인을 요청해 주세요."
        if (c.contains("unauthenticated"))
            return "로그아웃되었습니다.\n\n메뉴 › 로그인에서 다시 로그인해 주세요."
        return "인터넷에 연결하지 못했습니다.\n\n기기에 있는 기록으로 계속 사용하실 수 있습니다."
    }
    // 옛 lastPushErr = (e.code ? e.code + ' — ' : '') + e.message
    private fun errLine(e: Throwable): String =
        ((e as? com.google.firebase.firestore.FirebaseFirestoreException)?.code?.name?.lowercase()?.replace('_', '-')?.let { "$it — " } ?: "") +
            (e.message ?: kr.baetnil.app.I18n.t("알 수 없는 오류"))

    suspend fun refresh() {
        // 옛 앱 — 로그인 안 한 상태의 말은 「오프라인 · 로컬」 이다 (옛 onAuth 4.132)
        // ★ 옛 5.24 — 혼자 쓰는 배(동기화하지 않는다)는 받아올 것이 없으니 여기서 채운다 (fuelMarkAt → voyHoursFill)
        if (cloud() == null || uidSafe() == null) cur.value?.let { id -> runCatching { fuelMarkAt(id); voyHoursFill(id) } }
        val c = cloud() ?: run { status.value = "오프라인 · 로컬"; lastErr = null; return }
        // ★ 옛 5.72 setSync — 로그인 안 한 사람에게 인터넷이 멀쩡한데 「오프라인」 이라고 하면 고장처럼 보인다 → 「로그인」 (누르면 계정 화면)
        val me = uidSafe() ?: run { status.value = if (Photos.online()) "로그인" else "오프라인 · 로컬"; lastErr = null; return }
        status.value = "연결 중…"
        var warn: String? = null      // 받기는 됐는데 일부가 안 된 것 — 끝에 「동기화됨」 대신 이것을 남긴다
        // 옛 retryBoatDels — 전에 지우다 만 배부터 (클라우드에 주인 없는 배 문서가 남지 않게)
        BoatDel.retry()
        // ★★★ 옛 4.137 — 들어올 때 앞사람 배를 내린다. 반드시 받아오기 · 올리기보다 **먼저** (나중에 하면 앞사람 배를 내 것으로 올린다)
        if (authUid != me) { authUid = me; unstashBoats(me); dropOtherBoats(me) }
        // ⓪ 로그인 전에 만든 배는 주인이 없다. 처음 로그인한 사람을 선주로 잡는다 (옛 앱 onAuth — 등급이 없으면 기본 등급을 깐다)
        for (b in db.recs().boats()) {
            val o = Json.parse(b.json).jsonObject
            if (!(o["members"] as? JsonObject).isNullOrEmpty()) continue
            val ranks = (o["ranks"] as? JsonObject)?.takeIf { it.isNotEmpty() } ?: Seeds.ranks()
            val own = ranks.values.mapNotNull { it as? JsonObject }.firstOrNull { (it["owner"] as? JsonPrimitive)?.booleanOrNull == true }?.s("id") ?: continue
            val names = (o["memberNames"] as? JsonObject) ?: JsonObject(emptyMap())
            val nb = JsonObject(o + mapOf("ranks" to ranks, "members" to buildJsonObject { put(me, own) },
                "memberNames" to JsonObject(names + (me to JsonPrimitive(MyName.get())))))
            db.recs().putBoat(b.copy(json = Json.str(nb), dirty = true))
        }
        // ① 내 배 목록 (옛 mergeCloudBoats — 구성원은 덮지 않고 합친다, 연료 설정은 나중에 고친 쪽)
        val mine = db.recs().boats().associateBy { it.id }
        // 옛 mergeCloudBoats — 목록을 못 받으면 「배 목록을 받지 못함 · 눌러서 확인」, 나머지는 계속한다
        val cloudBoats = try { c.myBoats(me) } catch (e: CancellationException) { throw e } catch (e: Exception) {
            lastErr = errLine(e); warn = "배 목록을 받지 못함 · 눌러서 확인"; status.value = warn!!; emptyList() }
        for (cb in cloudBoats) {
            val id = cb.s("id")!!
            val old = mine[id]
            if (old == null) { db.recs().putBoat(Boat(id, Json.str(cb), System.currentTimeMillis())); continue }
            val o = Json.parse(old.json).jsonObject.toMutableMap()
            for (k in BOAT_FIELDS) {
                if (k == "members" || k == "memberNames") continue
                if (k == "fuelSet") {
                    val lt = o[k]?.jsonObjectOrNull()?.n("_at") ?: 0.0; val ct = cb[k]?.jsonObjectOrNull()?.n("_at") ?: 0.0
                    if (cb[k] is JsonObject && (o[k] !is JsonObject || ct >= lt)) o[k] = cb[k]!!
                    continue
                }
                val v = cb[k]; if (v != null && v !is JsonNull && !old.dirty) o[k] = v
            }
            o["members"] = JsonObject((cb["members"]?.jsonObjectOrNull() ?: emptyMap()) + (o["members"]?.jsonObjectOrNull() ?: emptyMap()))
            o["memberNames"] = JsonObject((cb["memberNames"]?.jsonObjectOrNull() ?: emptyMap()) + (o["memberNames"]?.jsonObjectOrNull() ?: emptyMap()))
            db.recs().putBoat(old.copy(json = Json.str(JsonObject(o))))
        }
        // ② 폰에서 고친 배 올리기 (옛 __saveBoat — BOAT_FIELDS 만, merge)
        for (b in db.recs().boats().filter { it.dirty }) {
            val o = Json.parse(b.json).jsonObject
            val body = HashMap<String, Any?>()
            BOAT_FIELDS.forEach { k -> body[k] = o[k]?.let { Json.toFs(it) } }
            runCatching {
                FirebaseFirestore.getInstance().collection("boats").document(b.id).set(body, SetOptions.merge()).await()
                db.recs().putBoat(b.copy(dirty = false))
                BoatIdx.put(o)      // 운영자 목록 한 줄 (옛 __saveBoat → __boatIndex.put) — 안 돼도 배 저장은 된 것이다
            }.onFailure { e ->     // 옛 saveBoat — 「배 정보 올리지 못함 · 눌러서 확인」 (기기에는 저장, 다음에 다시 올린다)
                if (e is CancellationException) throw e
                lastErr = errLine(e); warn = "배 정보 올리지 못함 · 눌러서 확인"; status.value = warn!!
                // 옛 saveBoatCloud — 기기에는 저장되어 있다고 말해 준다 (뒤에서 다시 올리므로 켤 때마다 한 번만)
                if (!boatErrShown) {
                    boatErrShown = true
                    kr.baetnil.app.ui.Say.tell(t("배 정보를 클라우드에 올리지 못했습니다.\n\n") + t("이 기기에는 저장되어 있으며, 인터넷에 연결되면 다시 올립니다.\n") +
                        t("다른 기기에서는 아직 안 보일 수 있습니다."), big = true)
                }
            }
        }
        // 옛 ensureBoatIndex — 켤 때 한 번, 내가 선주인 배
        BoatIdx.ensure(db.recs().boats().map { Json.parse(it.json).jsonObject })
        if (cur.value == null) db.recs().boats().firstOrNull()?.let { cur.value = it.id; prefs.edit().putString("bt_curboat", it.id).apply() }
        // ③ 지금 배 기록 받기 → 올리기
        //    받기가 안 되면 위(kick)에서 옛 cloudErrText 로, 올리기가 안 되면 옛 pushNow 처럼 「동기화 실패 · 눌러서 확인」
        cur.value?.let { id ->
            val sy = Sync(db.recs(), c)
            val seeded = sy.pull(id)
            sy.gonePrune(id)   // 옛 gonePrune — 반 년 지난 완전삭제 표를 걷어낸다 (받은 뒤 · 올리기 전)
            runFormatFixers(id) // 옛 runFormatFixers — 받아온 뒤에는 고치는 문을 차례로 돌리고, 고친 것은 올린다 (표를 찍어 아래 push 가 올림)
            // ★ 옛 pushNow 의 meta: canPush('meta') — '배 정보' 쓰기 권한
            val metaOk = Perm.can(boatDoc(id), "boat", "write")
            // ★ 옛 cloudSeedCheck — 클라우드가 비었으면(meta/info 없음) 이 기기 것을 올릴지 먼저 묻는다
            val go = if (seeded) true else seedCheck(sy, id)
            if (!seeded && !go) { warn = "클라우드 비어있음"; status.value = warn!! }     // 옛 cloudPull — setSync('클라우드 비어있음')
            var skipped = emptySet<String>()
            if (go) try { skipped = sy.push(id, metaOk); if (!seeded && seedAll == id) { seedAll = null; seedAskMark(id, true) } } catch (e: CancellationException) { throw e } catch (e: Exception) {
                lastErr = errLine(e); warn = "동기화 실패 · 눌러서 확인"; status.value = warn!!
                // ★ 옛 pushNow — 왜 안 되는지 한 번은 알려 준다. 조용히 실패하는 것이 가장 나쁘다. 몇 건이 남았는지도 센다
                if (!pushErrShown) {
                    pushErrShown = true
                    val n = runCatching { db.recs().pending(id).size }.getOrDefault(0)
                    kr.baetnil.app.ui.Say.tell(t("클라우드에 올리지 못했습니다.\n\n") + lastErr + t("\n\n같은 문제가 계속되면 고객센터로 문의해 주세요.\n") +
                        t("기록은 이 기기에 그대로 저장되어 있습니다.") +
                        (if (n > 0) "\n" + kr.baetnil.app.I18n.tsub("아직 올리지 못한 기록 {n}건은 다음에 인터넷에 연결되면 자동으로 올라갑니다.", mapOf("n" to n)) else ""), big = true)
                }
            }
            if (warn == null && skipped.isNotEmpty()) {
                lastErr = null; warn = "동기화됨 (권한 없는 것 제외)"; status.value = warn!!
                // ★ 옛 pushNow — 머리줄의 작은 글씨만으로는 아무도 못 본다. 한 번은 제대로 말한다
                if (!permSkipShown) {
                    permSkipShown = true
                    kr.baetnil.app.ui.Say.tell(kr.baetnil.app.I18n.tsub("{what}은(는) 이 배에서 작성 권한이 없어 업로드하지 못했습니다.",
                        mapOf("what" to skipped.joinToString(", ") { t(sy.COLL_NAME[it] ?: it) })) +
                        "\n\n" + t("입력하신 내용은 이 기기에 그대로 남아 있습니다.") + "\n" + t("선주가 등급을 올려 주면 그때 업로드됩니다."), big = true, kind = "bad")
                }
            }
        }
        // 배 사진을 폰에 챙겨 두고, 옛 사진이 아직 기록 안에 있으면 조금씩 창고로 옮긴다 (옛 앱 — 기다리지 않는다)
        cur.value?.let { Photos.afterSync(it) }
        if (warn == null) { lastErr = null; status.value = "동기화됨" }     // 옛 cloudPull 끝 setSync('동기화됨')
    }

    // ══ 옛 4.132 dropGuestBoats · 4.137 dropOtherBoats · stashBoat · unstashBoats · boatOwnedBy
    //   ★ 지우는 것이 아니라 **내리는 것**이다 — 다시 로그인하면 클라우드에서 그대로 돌아온다. 내 배(선주) · 주인 없는 배는 안 건드린다.
    @Volatile private var authUid: String? = null
    fun signedOut(was: String?) { authUid = null; scope.launch { dropGuestBoats(was) } }      // 이번에 켠 뒤 본 계정 (옛 onAuth 가 한 번씩 부르던 자리)
    private fun boatOwnedBy(b: JsonObject, uid: String?): Boolean {
        if (uid == null) return true                                  // 로컬 전용
        val mem = b["members"] as? JsonObject
        if (mem.isNullOrEmpty()) return true                          // 아직 클라우드에 안 올라간 배
        val rid = (mem[uid] as? JsonPrimitive)?.contentOrNull
        // members 는 uid → 등급id 지도다. 등급의 owner 표시로 선주를 가린다. 옛 배는 등급이 없고 역할 문자열이 들어 있다
        val rk = rid?.let { (b["ranks"] as? JsonObject)?.get(it) as? JsonObject }
        if (rk != null) return (rk["owner"] as? JsonPrimitive)?.booleanOrNull == true
        return rid == "owner"
    }
    private suspend fun dropBoatsDone(gone: List<String>) {
        if (cur.value in gone) {
            val first = db.recs().boats().firstOrNull()?.id
            cur.value = first
            prefs.edit().apply { if (first != null) putString("bt_curboat", first) else remove("bt_curboat") }.apply()
        }
        // 다시 로그인하면 처음부터 받아오게 한다 — 안 지우면 「바뀐 것 없음」 으로 보고 안 받아온다 (옛 clearSyncBase)
        db.recs().boats().forEach { db.recs().dropBoatState(it.id) }
    }
    // 로그아웃하면 남의 배는 이 기기에서 내린다 (옛 dropGuestBoats(lastUid)) — 내 배는 안 지운다. 이 앱은 로그인 없이도 쓴다
    suspend fun dropGuestBoats(uid: String?): Int {
        val gone = db.recs().boats().filter { !boatOwnedBy(Json.parse(it.json).jsonObject, uid) }.map { it.id }
        if (gone.isEmpty()) return 0
        gone.forEach { id -> runCatching { db.recs().dropBoatRecs(id); db.recs().dropBoatState(id); db.recs().dropBoat(id) } }
        dropBoatsDone(gone)
        return gone.size
    }
    // 들어올 때 내리기 — 주인 없는 배는 이 사람 것이 되므로 안 건드리고, 내가 구성원이 아닌 배만
    private suspend fun dropOtherBoats(uid: String): Int {
        val gone = ArrayList<String>()
        for (b in db.recs().boats()) {
            val o = Json.parse(b.json).jsonObject
            val mem = o["members"] as? JsonObject
            if (mem.isNullOrEmpty() || mem.containsKey(uid)) continue
            gone.add(b.id)
            // ★★★ 아직 클라우드에 못 올린 배는 **지우지 않는다** — 목록에서만 내리고 자료는 넣어 둔다. 주인이 다시 로그인하면 그대로 돌아온다
            //   (새 앱은 기록마다 못 올린 표가 있다 — 배 정보든 기록이든 못 올린 것이 하나라도 있으면 넣어 둔다)
            if (b.dirty || db.recs().pending(b.id).isNotEmpty()) { stashBoat(o, b.json); db.recs().dropBoat(b.id); continue }
            runCatching { db.recs().dropBoatRecs(b.id); db.recs().dropBoatState(b.id); db.recs().dropBoat(b.id) }
        }
        if (gone.isEmpty()) return 0
        dropBoatsDone(gone)
        return gone.size
    }
    // 넣어 둔 배 — 클라우드에 못 올린 채 내려간 배를 주인 uid 밑에 적어 둔다 (옛 STASH_KEY 'bt_stash'). 기록은 기기 DB 에 그대로 있다
    private fun stashAll(): JsonObject = runCatching { Json.parse(prefs.getString("bt_stash", null) ?: "{}").jsonObject }.getOrDefault(JsonObject(emptyMap()))
    private fun stashBoat(o: JsonObject, json: String) {
        val owners = (o["members"] as? JsonObject)?.keys ?: return
        if (owners.isEmpty()) return
        val all = stashAll().toMutableMap()
        val id = o.s("id")
        owners.forEach { u ->
            val arr = ((all[u] as? JsonArray) ?: JsonArray(emptyList())).filter { (it as? JsonObject)?.s("id") != id } + Json.parse(json)
            all[u] = JsonArray(arr)
        }
        prefs.edit().putString("bt_stash", Json.str(JsonObject(all))).apply()
    }
    // 주인이 돌아왔다. 넣어 둔 배를 도로 꺼낸다
    private suspend fun unstashBoats(uid: String): Int {
        val all = stashAll().toMutableMap()
        val list = (all[uid] as? JsonArray)?.mapNotNull { it as? JsonObject } ?: return 0
        val have = db.recs().boats().map { it.id }.toSet()
        var n = 0
        list.forEach { b -> val id = b.s("id") ?: return@forEach
            if (id !in have) { db.recs().putBoat(Boat(id, Json.str(b), System.currentTimeMillis(), dirty = true)); n++ } }
        all.remove(uid)
        prefs.edit().putString("bt_stash", Json.str(JsonObject(all))).apply()
        return n
    }
    // ══ 옛 FORMAT_FIXERS · runFormatFixers — 「형식을 바꿨으면 반드시 올린다」 를 한 곳에서.
    //   받아온 뒤에 이 차례로만 돈다: ckRepair → itemRepair → fuelMarkAt → voyHoursFill
    //   (5.24 — 옛 「지금 잔량」 의 때를 먼저 박고, 그 뒤에 빈 엔진 시간을 채운다. 거꾸로 하면 옛 잔량의 때를 엉뚱하게 되살린다)
    //   고친 줄은 dirty 로 찍혀 같은 동기화의 올리기에 실린다. 한 문이 터져도 나머지는 돌린다.
    private suspend fun fixPut(boat: String, coll: String, r: Rec, o: JsonObject) =
        db.recs().put(r.copy(json = Json.str(o), updatedAt = System.currentTimeMillis(), dirty = true))
    private suspend fun runFormatFixers(boat: String): Boolean {
        var fixed = false
        for ((name, f) in listOf<Pair<String, suspend () -> Boolean>>(
            "ckRepair" to { ckRepair(boat) }, "itemRepair" to { itemRepair(boat) },
            "fuelMarkAt" to { fuelMarkAt(boat) }, "voyHoursFill" to { voyHoursFill(boat) })) {
            try { if (f()) fixed = true } catch (e: CancellationException) { throw e } catch (e: Exception) {
                android.util.Log.w("baetnil", "runFormatFixers/$name: ${e.message}") }
        }
        return fixed
    }
    private suspend fun live(boat: String, coll: String) = db.recs().all(boat, coll).filter { !it.deleted }.map { it to Json.parse(it.json).jsonObject }
    // 옛 ckRepair — 제자리를 잃은 기본 항목을 원래 목록으로 되돌린다 (기본 항목만 제자리를 안다: CK_HOME)
    private suspend fun ckRepair(boat: String): Boolean {
        val rows = live(boat, "checkt")
        val ids = rows.filter { it.second.s("typ") == "list" }.map { it.second.s("id") ?: it.first.id }.toSet()
        if (ids.isEmpty()) return false
        val home = HashMap<String, String>(); var cur: String? = null
        Seeds.list("CHECK_DEFAULTS").forEach { r -> if (r.s("typ") == "list") cur = r.s("id") else r.s("id")?.let { home[it] = r.s("list") ?: cur ?: "" } }
        var fixed = false
        rows.forEach { (r, c) ->
            if (c.s("typ") == "list") return@forEach
            val now = c.s("list") ?: ""
            if (now.isNotEmpty() && now in ids) return@forEach            // 제자리에 있다
            val h = home[c.s("id") ?: r.id] ?: return@forEach
            if (h in ids && now != h) { fixPut(boat, "checkt", r, JsonObject(c + ("list" to JsonPrimitive(h)))); fixed = true }
        }
        return fixed
    }
    // 옛 itemRepair — 부모 상자가 없어진 아이는 윗줄로 올린다
    private suspend fun itemRepair(boat: String): Boolean {
        val rows = live(boat, "items").filter { (it.second["gone"] as? JsonPrimitive)?.booleanOrNull != true }
        val alive = rows.map { it.second.s("id") ?: it.first.id }.toSet()
        var fixed = false
        rows.forEach { (r, i) ->
            val p = i.s("parentId")
            if (!p.isNullOrEmpty() && p !in alive) { fixPut(boat, "items", r, JsonObject(i + ("parentId" to JsonNull))); fixed = true }
        }
        return fixed
    }
    // 옛 fuelMarkAt — 옛 「지금 잔량」 에 되살린 때(at)를 박는다 — 한 번만. 배 설정(boat.fuelSet)에 산다
    private suspend fun fuelMarkAt(boat: String): Boolean {
        if (locked.value) return false
        val b = boatDoc(boat) ?: return false
        if (!Perm.can(b, "fuel", "write")) return false
        val fs = Fuel.set(b); val m = fs["mark"] as? JsonObject ?: return false
        if ((m["at"] as? JsonPrimitive)?.doubleOrNull?.isFinite() == true) return false
        val mk = Fuel.markRaw(b) ?: return false
        val uses = Fuel.uses(allRecs(boat, "voyage"), allRecs(boat, "runs"), System.currentTimeMillis())
        val at = Fuel.legacyAt(mk, uses, allRecs(boat, "fuel")) ?: return false
        saveBoatNow(JsonObject(b + ("fuelSet" to JsonObject(fs + ("mark" to JsonObject(m + ("at" to JsonPrimitive(at))))))))
        return true
    }
    // ★★★ 옛 5.24 voyHoursFill — 엔진 시간이 빈 지난 항해를 출발·도착 시각으로 채운다 (사장님 결정, 2026-09-30)
    private suspend fun voyHoursFill(boat: String): Boolean {
        if (locked.value) return false
        if (!Perm.can(boatDoc(boat), "voyage", "write")) return false
        fun blank(v: JsonElement?) = v == null || v is JsonNull || (v as? JsonPrimitive)?.content?.trim().isNullOrEmpty()
        var n = 0
        live(boat, "voyage").forEach { (r, v) ->
            if ((v["seed"] as? JsonPrimitive)?.booleanOrNull == true || Pub.truthy(v["plan"])) return@forEach
            if (!blank(v["hours"]) || !blank(v["engineH"])) return@forEach
            if (blank(v["timeOut"]) || blank(v["timeIn"])) return@forEach
            val dayIn = Regex("^\\d{4}-\\d{2}-\\d{2}$").matches((v.s("dateIn") ?: "").trim())
            if (!dayIn && trkSpanH(v) > 20) return@forEach
            val sh = kr.baetnil.app.ui.Leg.sailHours(v) ?: return@forEach
            val eh = kr.baetnil.app.ui.Leg.engineHours(v) ?: return@forEach
            fixPut(boat, "voyage", r, JsonObject(v + mapOf("hours" to JsonPrimitive(sh), "engineH" to JsonPrimitive(eh))))
            n++
        }
        if (n > 0) withContext(Dispatchers.Main) {
            kotlinx.coroutines.delay(800)
            kr.baetnil.app.ui.Say.tell(kr.baetnil.app.I18n.tsub("엔진 시간이 입력되지 않은 항해 {n}개를 출발·도착 시각으로 채웠습니다.", mapOf("n" to n)), kind = "good")
        }
        return n > 0
    }
    // 옛 voyTrkSpanH — 항적 첫 점과 끝 점 사이 시간
    private fun trkSpanH(v: JsonObject): Double {
        val ts = ((v["trk"] as? JsonArray) ?: return 0.0).mapNotNull { p -> (p as? JsonObject)?.s("t")?.let { runCatching { java.time.Instant.parse(it).toEpochMilli() }.getOrNull() } }
        if (ts.size < 2) return 0.0
        return (ts.max() - ts.min()) / 3_600_000.0
    }
    // ── 옛 cloudSeedAsked · seedAskMark · cloudSeedCheck
    //   표는 올리기가 성공한 뒤에만 찍는다 (옛 2.5 — 확인을 누르기 전에 찍어서 올리기가 실패해도 다시 안 물었다)
    private fun seedAsked(id: String) = prefs.getString("bt_seedask", null) == id
    private fun seedAskMark(id: String, on: Boolean) { prefs.edit().apply { if (on) putString("bt_seedask", id) else remove("bt_seedask") }.apply() }
    @Volatile var seedForce = false       // 옛 syncUp(pushFree) — 설정에서 손으로 누른 「클라우드에 올리기」 는 묻지 않고 다 올린다
    private var seedAll: String? = null   // 이번에 「올리기」 를 고른 배 — 올리기가 되면 표를 찍는다
    private val seedNo = HashMap<String, Long>()   // 「닫기」 를 고른 배 → 그때 시각. 옛 앱처럼 그 뒤에 고친 것이 생기면 올린다
    // 돌려주는 값: 지금 올려도 되는가
    private suspend fun seedCheck(sy: Sync, id: String): Boolean {
        if (seedForce) { seedForce = false; sy.markAll(id); return true }
        // 옛 — 보기 전용이면 묻지도 올리지도 않는다 (옛 pushNow: unlocked)
        if (locked.value) return true
        seedNo[id]?.let { at -> return db.recs().pending(id).any { it.updatedAt > at } }
        if (seedAsked(id)) return true
        val n = sy.seedCount(id)
        if (n == 0) return true
        val ok = withContext(Dispatchers.Main) {
            kr.baetnil.app.ui.Say.ask(t("클라우드에 이 배의 자료가 없습니다.") + "\n\n"
                + kr.baetnil.app.I18n.tsub("이 기기의 기록 {n}건을 올릴까요?", mapOf("n" to n)) + "\n"
                + t("올린 후에는 다시 묻지 않습니다. 메뉴 › 설정 › 클라우드에 올리기 에서 언제든 올릴 수 있습니다."), ok = t("올리기@@클라우드"))
        }
        if (!ok) { seedNo[id] = System.currentTimeMillis(); return false }
        seedNo.remove(id); sy.markAll(id); seedAll = id
        return true
    }
    private var pushErrShown = false      // 옛 pushErrShown — 올리기 실패는 한 번만 크게 말한다
    private var permSkipShown = false     // 옛 permSkipShown — 권한 없어 못 올린 것도 한 번만
    private var boatErrShown = false      // 옛 saveBoatCloud 의 알림 — 켤 때마다 한 번만
    // 옛 앱 newId — 같은 밀리초에 겹치지 않게 일련번호를 붙인다
    private var seq = 0
    fun newId(): String = System.currentTimeMillis().toString() + "-" + (++seq).toString(36)
    // 옛 앱 물품 id 는 숫자(Date.now()) — 같은 꼴로 만든다
    private var lastNum = 0L
    fun newNumId(): Long { var n = System.currentTimeMillis(); if (n <= lastNum) n = lastNum + 1; lastNum = n; return n }

    // 옛 앱 makeBoatCode — 헷갈리는 글자(0,O,1,I)는 뺀다
    fun boatCode(name: String): String {
        val ab = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        var t = name.filter { it in 'A'..'Z' || it in 'a'..'z' }.take(3).uppercase()
        while (t.length < 3) t += "X"
        return t + "-" + (1..6).map { ab.random() }.joinToString("")
    }
}

// JSON 짧은 도우미
fun JsonObject.s(k: String): String? = (this[k] as? JsonPrimitive)?.let { if (it is JsonNull) null else it.content }
fun JsonObject.n(k: String): Double? = (this[k] as? JsonPrimitive)?.doubleOrNull
fun JsonObject.b(k: String): Boolean = (this[k] as? JsonPrimitive)?.booleanOrNull == true
fun JsonElement.jsonObjectOrNull(): JsonObject? = this as? JsonObject
fun JsonObject.arr(k: String): JsonArray = (this[k] as? JsonArray) ?: JsonArray(emptyList())
