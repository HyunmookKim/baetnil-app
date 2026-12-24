package kr.baetnil.app

import android.content.Context
import android.content.SharedPreferences
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.*
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import kr.baetnil.app.data.Json
import kr.baetnil.app.data.Store
import kr.baetnil.app.data.s
import kr.baetnil.app.ui.Say
import java.time.Instant

/**
 * ★ 위치정보 — 옛 앱 index.html 의 locOK · locSet · locAsk · locSignedIn · locMay 와
 *   위치정보 이용·제공사실 확인자료(lgAdd · lgTrack · lgPrune · lgPush · pushAgree) 를 그대로 옮긴 것.
 *   (위치정보법 제15조·제16조 제2항·제18조 — 동의 없이는 안 받고, 받은 사실은 6개월 남긴다)
 *
 *   · 로그인한 회원에게만 위치를 받는다 (옛 locSignedIn).
 *   · 동의(bt_agree.loc)가 없으면 그 자리에서 묻는다 (옛 locAsk). 「설정에 가서 켜세요」 는 배 위에서 쓸 수 있는 안내가 아니다.
 *   · 확인자료에는 좌표를 넣지 않는다 (옛 LG_KEEP_POS = false). 기기에 6개월 · 3000줄, 클라우드 loclog/{uid}/rows 에도 둔다.
 */
object Loc {
    private const val LEGAL_VER = "2.2"
    private const val LG_KEEP_D = 180        // 6개월 — 위치정보법 제16조 제2항
    private const val LG_MAX = 3000          // 기기에 쌓아 둘 최대 줄 수
    private lateinit var prefs: SharedPreferences
    private val main = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    /** 로그인 화면으로 가는 길 — MainActivity 가 걸어 둔다 (옛 openAccount) */
    var toLogin: (() -> Unit)? = null

    fun init(c: Context) { prefs = c.applicationContext.getSharedPreferences("baetnil", Context.MODE_PRIVATE) }

    private fun agree(): JsonObject? = runCatching { kr.baetnil.app.data.PStore.get("bt_agree")?.let { Json.parse(it) as? JsonObject } }.getOrNull()
    /** 옛 needAgree — 동의한 판을 기억한다. 판이 올라가면 다시 받는다 */
    fun need(): Boolean = agree()?.s("ver") != LEGAL_VER
    /** 옛 doAgree — { ver, at, loc } 를 그대로 남긴다 */
    fun agreeSave(loc: Boolean) {
        val o = buildJsonObject { put("ver", LEGAL_VER); put("at", iso(System.currentTimeMillis())); put("loc", loc) }
        kr.baetnil.app.data.PStore.set("bt_agree", Json.str(o))
    }
    /** 옛 locOK — 동의 기록에 loc 가 켜져 있나 */
    fun ok(): Boolean = (agree()?.get("loc") as? JsonPrimitive)?.booleanOrNull == true
    /** 옛 locSet — 켜고 끄기. 끄는 것이 곧 철회다 (법 제24조 제1항) */
    fun set(on: Boolean): Boolean {
        val now = iso(System.currentTimeMillis())
        val a = agree()
        val m = LinkedHashMap<String, JsonElement>(a ?: buildJsonObject { put("ver", LEGAL_VER); put("at", now) })
        m["loc"] = JsonPrimitive(on); m["locAt"] = JsonPrimitive(now)
        kr.baetnil.app.data.PStore.set("bt_agree", Json.str(JsonObject(m)))
        runCatching { lgAdd("동의·철회", if (on) "위치정보 수집에 동의" else "위치정보 수집 동의 철회") }
        main.launch { runCatching { pushAgree() } }
        return on
    }
    /** 옛 locAsk — 동의를 안 했을 때 그 자리에서 묻는다 (quiet 는 화면을 열자마자 저절로 부르는 자리 — 창을 안 띄운다) */
    suspend fun ask(quiet: Boolean): Boolean {
        if (ok()) return true
        if (quiet) return false
        val yes = Say.ask(t("위치정보 이용에 동의하셔야 현재 위치를 확인할 수 있습니다.\n\n동의하시겠습니까?\n(메뉴 › 설정 › 약관 · 개인정보 › 위치정보 이용약관에서 언제든 동의하거나 철회할 수 있습니다.)"), ok = t("동의하기"))
        if (!yes) return false
        set(true)
        return true
    }
    /** 옛 locMay — 로그인과 동의, 둘 다 있어야 한다 */
    suspend fun may(quiet: Boolean): Boolean {
        if (Auth.user() == null) {
            if (!quiet && Say.ask(t("현재 위치는 로그인하신 분만 사용할 수 있습니다.\n\n로그인하시겠습니까?\n(로그인하지 않아도 지도에서 위치를 직접 지정할 수 있습니다.)"), ok = t("로그인")))
                runCatching { toLogin?.invoke() }
            return false
        }
        return ask(quiet)
    }

    // ══ 확인자료 (옛 lgLoad · lgSave · lgPrune · lgAdd · lgTrack · lgPush)
    private fun iso(ms: Long) = kr.baetnil.app.data.Track.iso(ms)
    private fun ms(s: String?): Long? = runCatching { Instant.parse(s ?: return null).toEpochMilli() }.getOrNull()
    private fun load(): MutableList<JsonObject> = runCatching {
        (Json.parse(kr.baetnil.app.data.PStore.get("bt_loclog") ?: "[]") as? JsonArray)?.mapNotNull { it as? JsonObject }?.toMutableList()
    }.getOrNull() ?: mutableListOf()
    // 오래된 것을 버리고 최근 것부터 놓는다 — 날짜가 없는 줄은 버린다(언제 것인지 모르는 기록은 확인자료가 못 된다)
    private fun prune(rows: List<JsonObject>, now: Long): List<JsonObject> {
        val cut = now - LG_KEEP_D * 864e5.toLong()
        return rows.filter { (ms(it.s("ts")) ?: Long.MIN_VALUE) >= cut }.sortedByDescending { it.s("ts") ?: "" }
    }
    private fun save(rows: List<JsonObject>) { kr.baetnil.app.data.PStore.set("bt_loclog", Json.str(JsonArray(rows))) }
    // ★ 수집요청인 — 이 앱은 남의 위치를 받아 오지 않는다. 언제나 본인이다 (옛 lgWho)
    private fun who(): String {
        val u = Auth.user() ?: return t("본인").ifEmpty { "본인" }
        val n = (u.displayName ?: u.email ?: "").trim().ifEmpty { t("이름 미등록") }
        return if (n.isNotEmpty() && u.uid.isNotEmpty()) "$n(${u.uid})" else n.ifEmpty { u.uid }.ifEmpty { "본인" }
    }
    private var seq = 0
    /** 한 줄 남긴다. k = 수집 · 이용 · 제공 · 접근 · 동의·철회, w = 무엇에 썼는지. 좌표를 받을 자리가 없다. */
    @Synchronized fun lgAdd(k: String, w: String, n: Int = 0, from: String? = null, to: String? = null, how: String? = null, every: String? = null) {
        val row = buildJsonObject {
            put("id", System.currentTimeMillis().toString() + "-" + (++seq).toString(36))
            put("ts", iso(System.currentTimeMillis()))
            put("k", k.ifEmpty { "수집" }); put("w", w)
            put("who", who())
            if (how != null) put("how", how) else if (k == "수집") put("how", "단말기 GPS")
            if (n > 0) put("n", n)
            if (!from.isNullOrEmpty()) put("from", from)
            if (!to.isNullOrEmpty()) put("to", to)
            if (!every.isNullOrEmpty()) put("every", every)
        }
        val rows = load(); rows.add(0, row)
        save(prune(rows, System.currentTimeMillis()).take(LG_MAX))
        schedUp()
    }
    /** ★ 항적 한 묶음 — 「켠 시각 ~ 끈 시각 ~ 점 몇 개」 한 줄 (옛 lgTrack). 수집주기는 실제로 위치를 받는 주기다. */
    fun lgTrack(from: String, to: String, n: Int) =
        lgAdd("수집", "항해 항적 기록", n = n, from = from, to = to, how = "단말기 GPS · 이어서 기록", every = Trk.intLabel(Trk.intSec()) + "마다")

    // 클라우드에는 몰아서 올린다 — 한 줄마다 올리면 배 위에서 없는 기지국을 찾느라 배터리를 더 먹는다 (옛 lgSchedUp)
    private var upJob: Job? = null
    private fun schedUp() {
        if (upJob != null) return
        upJob = main.launch { delay(10000); upJob = null; runCatching { push() } }
    }
    private fun fbUid(): String? = runCatching { FirebaseApp.getInstance(); FirebaseAuth.getInstance().currentUser?.uid }.getOrNull()
    // 옛 lgPush · __loclog.put — 사람마다 방이 갈린다(loclog/{uid}/rows). 남의 것은 서버 규칙에서 막혀 있다.
    suspend fun push() {
        val uid = fbUid() ?: return
        val all = load()
        val wait = all.filter { (it["up"] as? JsonPrimitive)?.booleanOrNull != true }.take(200)
        if (wait.isEmpty()) return
        val fdb = FirebaseFirestore.getInstance()
        val b = fdb.batch()
        wait.forEach { o ->
            val id = o.s("id") ?: return@forEach
            b.set(fdb.collection("loclog").document(uid).collection("rows").document(id), mapOf(
                "id" to id, "ts" to (o.s("ts") ?: ""), "k" to (o.s("k") ?: ""), "w" to (o.s("w") ?: ""),
                "n" to ((o["n"] as? JsonPrimitive)?.longOrNull ?: 0L), "from" to (o.s("from") ?: ""), "to" to (o.s("to") ?: "")))
        }
        b.commit().await()
        val ids = wait.mapNotNull { it.s("id") }.toHashSet()
        synchronized(this) {
            save(load().map { o -> if (o.s("id") in ids) JsonObject(o + ("up" to JsonPrimitive(true))) else o })
        }
    }
    /** 로그인한 뒤 (옛 앱은 로그인하면 pushAgree 를 불렀다) */
    fun pushAgree0() = main.launch { runCatching { pushAgree() } }
    // 옛 pushAgree — 로그인 전에 쌓인 확인자료도 올리고, 동의 기록을 명부(users)에 남긴다. 이메일은 담지 않는다.
    suspend fun pushAgree() {
        runCatching { push() }
        val a = agree() ?: return
        val u = runCatching { FirebaseApp.getInstance(); FirebaseAuth.getInstance().currentUser }.getOrNull() ?: return
        runCatching {
            FirebaseFirestore.getInstance().collection("users").document(u.uid).set(mapOf(
                "uid" to u.uid, "name" to (u.displayName ?: ""), "email" to FieldValue.delete(),
                "ts" to iso(System.currentTimeMillis()),
                "agreeVer" to (a.s("ver") ?: ""), "agreeAt" to (a.s("at") ?: ""),
                "agreeLoc" to ((a["loc"] as? JsonPrimitive)?.booleanOrNull == true)), SetOptions.merge()).await()
        }
    }
}
