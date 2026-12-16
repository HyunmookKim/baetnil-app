package kr.baetnil.app

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import kotlinx.serialization.json.*
import kr.baetnil.app.data.*
import kr.baetnil.app.data.Json
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.temporal.ChronoUnit

/*
 * 정비 · 점검 기한 알람 — 폰이 스스로 건다 (서버 없음). 옛 앱 MAINT_CH · NEWS_CH · MAINT_ALARM_MAX · maintChannel ·
 *   maintAlarmId · maintAlarmAt · maintAlarmPlan · vdocAlarmPlan · maintAlarmClear · maintAlarmSync · maintAlarmSoon · maintAlarmLast 그대로.
 * ★ 문 하나(sync)에서 통째로 지우고 다시 건다. 기한이 바뀌거나, 배를 바꾸거나, 설정을 만지면 부른다.
 * ★ 조용히 실패하지 않는다 — 못 걸었으면 왜 못 걸었는지 알림 화면에 적는다 (last).
 * ★ 옛 앱 부품(LocalNotifications)처럼 정확한 시각 권한 없이 「잠든 사이에도」 울리는 알람으로 걸고,
 *   폰을 다시 켜면 걸어 둔 목록으로 되살린다.
 */
object Alarm {
    const val MAINT_CH = "baetnil-maint"
    const val NEWS_CH = "baetnil-news"        // 서버가 보내는 것 (functions 의 channelId 와 같아야 한다)
    const val MAX = 60
    private const val KEEP = "bt_maintalarms" // 걸어 둔 목록 (지우고 되살리는 데만 쓴다)

    data class Last(val n: Int = 0, val why: String = "", val at: String = "")
    val last = MutableStateFlow(Last())

    data class Plan(val id: Int, val at: LocalDateTime, val body: String)

    private fun prefs(c: Context) = c.getSharedPreferences("baetnil", Context.MODE_PRIVATE)

    // ★ 안드로이드는 채널이 없으면 알림이 조용히 안 뜬다. 먼저 만든다.
    fun channels(c: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = c.getSystemService(NotificationManager::class.java) ?: return
        runCatching { nm.createNotificationChannel(NotificationChannel(MAINT_CH, t("정비 · 점검"), NotificationManager.IMPORTANCE_HIGH)) }
        // ★ 서버 코드의 channelId 와 글자가 한 자라도 다르면 조용히 기본 채널로 간다.
        runCatching { nm.createNotificationChannel(NotificationChannel(NEWS_CH, t("소식"), NotificationManager.IMPORTANCE_HIGH)) }
    }

    // 알림 번호 — 같은 항목이면 늘 같은 수가 나와야 다시 걸 때 겹치지 않는다 (옛 앱 maintAlarmId)
    fun id(itemId: String, slot: Int): Int {
        var h = 0
        for (ch in itemId) h = h * 31 + ch.code
        return Math.abs(h % 200000) * 10 + slot
    }

    // 그날 몇 시에 울릴까 — 밤 시간에 걸리면 아침(밤이 끝나는 시각)으로 민다 (옛 앱 maintAlarmAt)
    fun at(day: LocalDate, d: Noti.Cfg): LocalDateTime {
        val hm = { v: String -> val a = v.split(":"); (a.getOrNull(0)?.toIntOrNull() ?: 0) to (a.getOrNull(1)?.toIntOrNull() ?: 0) }
        val (hh, mm) = hm(d.maintAt.ifEmpty { "09:00" })
        val x = day.atTime(hh.coerceIn(0, 23), mm.coerceIn(0, 59))
        if (!Noti.quietAt(x.hour, x.minute, d)) return x
        val (th, tm) = hm(d.to.ifEmpty { "06:00" })
        var y = day.atTime(th.coerceIn(0, 23), tm.coerceIn(0, 59))
        if (!y.isAfter(x)) y = y.plusDays(1)
        return y
    }

    // 무엇을 언제 울릴지 (옛 앱 maintAlarmPlan) — ★ 장비는 기한이 없다. 알람에 안 든다
    fun maintPlan(now: LocalDateTime, rows: List<JsonObject>, vr: Logic.VR, d: Noti.Cfg = Noti.get()): List<Plan> {
        val out = ArrayList<Plan>()
        if (!d.on || !d.maint) return out
        rows.forEach { o ->
            val iid = o.s("id") ?: return@forEach
            if (iid.isEmpty()) return@forEach
            if (!(o.s("typ") ?: "").isEmpty()) return@forEach
            if (!Noti.itemOn(o)) return@forEach              // 이 항목은 안 받겠다고 껐다
            if (Noti.snoozed(o, now.toLocalDate())) return@forEach   // 미뤄 뒀다
            val nd = Logic.mStatus(o, vr).next ?: return@forEach      // 한 번도 안 한 것은 기한이 없다
            val nm = o.s("name") ?: ""
            fun put(day: LocalDate, slot: Int, body: String) {
                val a = at(day, d)
                if (!a.isAfter(now)) return                        // 지난 시각에는 못 건다
                out.add(Plan(id(iid, slot), a, body))
            }
            if (d.maintBefore > 0) put(nd.minusDays(d.maintBefore.toLong()), 0, I18n.tsub("{name} · {n}일 뒤가 기한입니다", mapOf("name" to nm, "n" to d.maintBefore)))
            put(nd, 1, I18n.tsub("{name} · 오늘이 기한입니다", mapOf("name" to nm)))
            if (d.maintAgain > 0) {
                // ★ 기한이 한참 지난 것도 잊히면 안 된다. 「지금 뒤에 오는 것」부터 센다.
                val step = d.maintAgain
                val past = ChronoUnit.DAYS.between(nd, now.toLocalDate())
                val k0 = if (past > 0) past / step + 1 else 1
                for (j in 0 until Noti.AGAIN_TIMES) put(nd.plusDays(step * (k0 + j)), 2 + j, I18n.tsub("{name} · 기한이 지났습니다", mapOf("name" to nm)))
            }
        }
        return out.sortedBy { it.at }.take(MAX)
    }

    // 서류 만료 (옛 앱 vdocAlarmPlan) — 정비 알림 스위치를 같이 쓴다
    fun vdocPlan(now: LocalDateTime, rows: List<JsonObject>, d: Noti.Cfg = Noti.get()): List<Plan> {
        val out = ArrayList<Plan>()
        if (!d.on || !d.maint) return out
        rows.forEach { o ->
            val iid = o.s("id") ?: return@forEach
            if (iid.isEmpty()) return@forEach
            val nd = runCatching { LocalDate.parse((o.s("expiry") ?: "").take(10)) }.getOrNull() ?: return@forEach
            val nm = (o.s("title") ?: "").ifEmpty { t("서류") }
            val before = o.n("before")?.takeIf { b -> b > 0 }?.toInt() ?: 90
            fun put(day: LocalDate, slot: Int, body: String) {
                val a = at(day, d)
                if (!a.isAfter(now)) return
                out.add(Plan(id("vdoc:$iid", slot), a, body))
            }
            put(nd.minusDays(before.toLong()), 0, I18n.tsub("{name} · {n}일 뒤 만료입니다", mapOf("name" to nm, "n" to before)))
            // 만료가 가까워지면 한 번 더 (기본값의 3분의 1 지점)
            val b1 = maxOf(7, Math.round(before / 3.0).toInt())
            put(nd.minusDays(b1.toLong()), 1, I18n.tsub("{name} · {n}일 뒤 만료입니다", mapOf("name" to nm, "n" to b1)))
            put(nd, 2, I18n.tsub("{name} · 오늘 만료입니다", mapOf("name" to nm)))
            for (j in 0 until Noti.AGAIN_TIMES) put(nd.plusDays(7L * (j + 1)), 3 + j, I18n.tsub("{name} · 만료되었습니다", mapOf("name" to nm)))
        }
        return out.sortedBy { it.at }
    }

    private fun pi(c: Context, id: Int, body: String?): PendingIntent {
        val i = Intent(c, AlarmReceiver::class.java).setAction("kr.baetnil.app.MAINT_ALARM").putExtra("id", id)
        if (body != null) i.putExtra("body", body)
        return PendingIntent.getBroadcast(c, id, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun arm(c: Context, plan: List<Plan>) {
        val am = c.getSystemService(AlarmManager::class.java) ?: return
        plan.forEach { p ->
            val ms = p.at.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, ms, pi(c, p.id, p.body))
        }
    }

    // 전에 걸어 둔 것을 지운다 (우리가 건 것만) — 옛 앱 maintAlarmClear
    private fun clear(c: Context) {
        val am = c.getSystemService(AlarmManager::class.java) ?: return
        val keep = runCatching { Json.parse(prefs(c).getString(KEEP, "[]") ?: "[]").jsonArray }.getOrNull() ?: return
        keep.forEach { e -> (e as? JsonObject)?.n("id")?.toInt()?.let { am.cancel(pi(c, it, null)) } }
        prefs(c).edit().remove(KEEP).apply()
    }

    private fun keep(c: Context, plan: List<Plan>) {
        val arr = JsonArray(plan.map { p -> buildJsonObject { put("id", p.id); put("at", p.at.toString()); put("body", p.body) } })
        prefs(c).edit().putString(KEEP, Json.str(arr)).apply()
    }

    // 옛 앱 maintAlarmSync — 통째로 지우고 다시 건다
    suspend fun sync(c: Context): Last {
        val r = runCatching {
            channels(c)
            clear(c)
            val boat = Store.cur.value
            val now = LocalDateTime.now()
            val maint = if (boat != null) Store.allRecs(boat, "maint") else emptyList()
            val vdocs = if (boat != null) Store.allRecs(boat, "vdocs") else emptyList()
            // ★ 정비와 서류를 한 길로 내보낸다
            val plan = (maintPlan(now, maint, Logic.vrFlow.value) + vdocPlan(now, vdocs)).sortedBy { it.at }.take(MAX)
            arm(c, plan)
            keep(c, plan)
            Last(plan.size, "", News.isoNow())
        }.getOrElse { e -> Last(0, (e.message ?: e.toString()).take(120), "") }
        last.value = r
        return r
    }

    // 폰을 다시 켰을 때 — 걸어 둔 목록 가운데 아직 안 지난 것을 되살린다
    fun restore(c: Context) {
        val keep = runCatching { Json.parse(prefs(c).getString(KEEP, "[]") ?: "[]").jsonArray }.getOrNull() ?: return
        val now = LocalDateTime.now()
        val plan = keep.mapNotNull { e ->
            val o = e as? JsonObject ?: return@mapNotNull null
            val at = runCatching { LocalDateTime.parse(o.s("at") ?: "") }.getOrNull() ?: return@mapNotNull null
            if (!at.isAfter(now)) null else Plan(o.n("id")?.toInt() ?: return@mapNotNull null, at, o.s("body") ?: "")
        }
        arm(c, plan)
    }

    // 저장할 때마다 바로 걸면 한 번 저장에 여러 번 돈다. 조금 모았다가 한 번만 건다 (옛 앱 maintAlarmSoon)
    @OptIn(FlowPreview::class, ExperimentalCoroutinesApi::class)
    fun start(c: Context) {
        val app = c.applicationContext
        // ★ 서버 알림 채널은 켤 때 미리 만든다 — 없으면 서버가 보낸 것이 기본 채널로 간다
        Alarm.channels(app)
        CoroutineScope(SupervisorJob() + Dispatchers.Default).launch {
            combine(Store.recs("maint"), Store.recs("vdocs"), Logic.vrFlow, Noti.cfg) { a, b, v, n -> listOf(a, b, v, n) }
                .debounce(900)
                .collect { sync(app) }
        }
    }
}

// 울릴 때 — 알림 하나를 그린다
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val id = i.getIntExtra("id", 0)
        val body = i.getStringExtra("body") ?: return
        Alarm.channels(c)
        val open = PendingIntent.getActivity(c, id, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val n = androidx.core.app.NotificationCompat.Builder(c, Alarm.MAINT_CH)
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle(t("정비 · 점검"))
            .setContentText(body)
            .setStyle(androidx.core.app.NotificationCompat.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        runCatching { androidx.core.app.NotificationManagerCompat.from(c).notify(id, n) }
    }
}

// 폰을 다시 켰을 때 (옛 앱 부품 LocalNotificationRestoreReceiver 자리)
class AlarmBootReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        if (i.action == Intent.ACTION_BOOT_COMPLETED || i.action == Intent.ACTION_MY_PACKAGE_REPLACED) Alarm.restore(c)
    }
}
