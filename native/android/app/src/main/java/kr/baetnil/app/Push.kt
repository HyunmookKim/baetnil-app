package kr.baetnil.app

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.tasks.await
import kr.baetnil.app.data.News
import kr.baetnil.app.data.Noti
import java.util.TimeZone

/*
 * 서버 알림(푸시) 받기 — 옛 앱 FCM_TOK_KEY · fcmState · fcmBody · fcmWhyNow · fcmRegister · fcmGot · fcmSync · fcmSoon ·
 *   fcmWhyText · fcmLineHtml · fcmNow · window.__fcm.save 그대로.
 * ★ 어디가 막혔는지 화면에 적는다 — 로그인을 안 해서 / 알림을 꺼 둬서 / 폰이 막아서 / 저장이 안 돼서 — 전부 다르다.
 * ★ 서버(push/{uid})에는 서버가 보고 판단할 것만 담는다. 여기 없는 것은 서버로 안 간다.
 * ★ 알림을 껐으면 서버에도 껐다고 알린다. 안 그러면 계속 온다.
 */
object Push {
    private const val TOK = "bt_pushtok"
    data class St(val ok: Boolean = false, val why: String = "", val tok: String = "")
    val st = MutableStateFlow(St())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var timer: Job? = null
    private var started = false

    private fun prefs() = I18n.app().getSharedPreferences("baetnil", Context.MODE_PRIVATE)
    private fun tokLocal(): String = prefs().getString(TOK, "") ?: ""
    private fun tokKeep(v: String) { prefs().edit().apply { if (v.isNotEmpty()) putString(TOK, v) else remove(TOK) }.apply() }

    // 서버가 보고 판단할 것만 (옛 앱 fcmBody)
    private fun body(): Map<String, Any> {
        val d = Noti.get()
        return mapOf(
            "on" to d.on, "myComment" to d.myComment, "boatPlan" to d.boatPlan,
            "series" to d.series.take(80), "krCats" to d.krCats.take(40), "wwCats" to d.wwCats.take(40),
            "quiet" to d.quiet, "from" to d.from, "to" to d.to,
            "tz" to (runCatching { TimeZone.getDefault().id }.getOrNull() ?: ""), "lang" to I18n.lang()
        )
    }

    // ★ 왜 안 되는지 한 낱말로 (옛 앱 fcmWhyNow) — 파이어베이스 설정이 없는 빌드는 「부품 없음」
    private fun whyNow(): String {
        if (!Auth.ready()) return "noplug"
        if (Auth.user() == null) return "login"
        if (!Noti.get().on) return "off"
        return ""
    }

    // 옛 앱 window.__fcm.save — push/{uid} 에 덧붙여 적는다 (열쇠는 목록에 더한다)
    private suspend fun save(b: Map<String, Any>, tok: String?) {
        val uid = Auth.user()?.uid ?: throw IllegalStateException("login")
        val m = HashMap<String, Any>()
        m["uid"] = uid
        m["at"] = News.isoNow()
        m.putAll(b)
        if (!tok.isNullOrEmpty()) m["tokens"] = FieldValue.arrayUnion(tok)
        FirebaseFirestore.getInstance().collection("push").document(uid).set(m, SetOptions.merge()).await()
    }

    // 옛 앱 fcmRegister
    suspend fun register(): St {
        val why = whyNow()
        if (why.isNotEmpty()) { st.value = St(false, why, ""); return st.value }
        if (!NotificationManagerCompat.from(I18n.app()).areNotificationsEnabled()) { st.value = St(false, "denied", ""); return st.value }
        try {
            got(FirebaseMessaging.getInstance().token.await())
        } catch (e: Throwable) {
            st.value = St(false, "reg:" + (e.message ?: e.toString()).take(60), "")
        }
        return st.value
    }

    // 열쇠가 날아왔다 — 서버에 적어 둔다 (옛 앱 fcmGot)
    suspend fun got(tok: String?) {
        val v = tok ?: ""
        if (v.isEmpty()) { st.value = St(false, "notoken", ""); return }
        st.value = try {
            save(body(), v)
            tokKeep(v)
            St(true, "", v)
        } catch (e: Throwable) {
            St(false, "save:" + (e.message ?: e.toString()).take(60), v)
        }
    }

    // 설정만 바뀐 것 — 다시 등록할 것 없이 서버 것만 고친다 (옛 앱 fcmSync)
    suspend fun sync(): St {
        val why = whyNow()
        if (why.isNotEmpty()) {
            if (why == "off" && Auth.user() != null) runCatching { save(mapOf("on" to false), null) }
            st.value = St(false, why, st.value.tok)
            return st.value
        }
        if (tokLocal().isEmpty()) return register()
        st.value = try {
            save(body(), tokLocal())
            St(true, "", tokLocal())
        } catch (e: Throwable) {
            St(false, "save:" + (e.message ?: e.toString()).take(60), tokLocal())
        }
        return st.value
    }

    // 저장할 때마다 바로 올리면 한 번에 여러 번 간다. 조금 모았다가 한 번만 (옛 앱 fcmSoon)
    fun soon() {
        timer?.cancel()
        timer = scope.launch { delay(900); runCatching { sync() } }
    }

    // ★ 로그인해야 「누구에게 보낼지」가 정해진다. 로그인한 그때 이 폰을 등록한다 — 알림을 이미 켜 둔 사람만, 허락을 새로 묻지 않는다.
    //   설정이 바뀌면 서버 것도 같이 바뀐다 (옛 앱 notiSet → fcmSoon)
    fun start() {
        if (started) return
        started = true
        if (Auth.ready()) runCatching { FirebaseAuth.getInstance().addAuthStateListener { a -> if (a.currentUser != null) soon() } }
        scope.launch { Noti.cfg.drop(1).collect { soon() } }
    }

    // ★ 어디가 막혔는지 사람 말로 (옛 앱 fcmWhyText)
    fun whyText(w: String): String = when {
        w == "web" -> t("앱에서만 받을 수 있습니다. 웹에서는 받을 수 없습니다.")
        w == "noplug" -> t("이 버전에는 알림 기능이 없습니다. 앱을 다시 설치해 주세요.")
        w == "login" -> t("로그인하셔야 받을 수 있습니다.")
        w == "off" -> t("맨 위 「알림 받기」가 꺼져 있습니다.")
        w == "denied" -> t("휴대폰에서 이 앱의 알림이 차단되어 있습니다.")
        w == "notoken" -> t("알림을 켜지 못했습니다. 인터넷 연결을 확인하고 다시 시도해 주세요.")
        w.startsWith("save:") -> t("서버에 저장하지 못했습니다") + " — " + w.substring(5)
        w.startsWith("reg:") -> t("휴대폰에 등록하지 못했습니다") + " — " + w.substring(4)
        else -> w
    }
    fun line(s: St): Pair<Boolean, String> {
        val ok = s.ok && s.tok.isNotEmpty()
        return ok to (if (ok) t("이 휴대폰이 등록되었습니다. 서버에서 알림을 보내면 도착합니다.") else whyText(s.why.ifEmpty { whyNow() }))
    }
}

// ★ 열쇠는 나중에 저절로 바뀐다. 바뀌면 서버 것도 고친다.
// ★ 앱을 켜 둔 채로 오면 안드로이드는 알림을 안 그려 준다 (조용히 사라진다). 그때는 같은 내용으로 하나 띄운다.
class PushService : FirebaseMessagingService() {
    override fun onNewToken(token: String) {
        CoroutineScope(Dispatchers.Main).launch { runCatching { if (Noti.get().on && Auth.user() != null) Push.got(token) } }
    }

    override fun onMessageReceived(m: RemoteMessage) {
        val n = m.notification
        val title = n?.title ?: m.data["title"] ?: t("소식")
        val body = n?.body ?: m.data["body"] ?: ""
        runCatching {
            Alarm.channels(this)
            val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val nb = NotificationCompat.Builder(this, Alarm.NEWS_CH)
                .setSmallIcon(android.R.drawable.ic_dialog_info)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setAutoCancel(true)
                .setContentIntent(open)
                .build()
            NotificationManagerCompat.from(this).notify((Math.random() * 900000).toInt() + 3000000, nb)
        }
    }
}
