package kr.baetnil.app

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.ContextCompat
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kr.baetnil.app.data.Json
import java.io.File

/**
 * 뱃일 — 옛 앱 BaetnilTrack.java(쌓아 둔 항적 점을 가져가는 문) · BaetnilWake.java(CPU 깨워 두기 · 배터리 절전) 를
 * 그대로 옮긴 것. 옛 앱은 웹뷰가 캐퍼시터 부품으로 불렀고, 새 앱은 Trk 가 바로 부른다. 하는 일은 한 줄도 안 바꿨다.
 *
 * ★ 문 넷 — start · drain · stop · status (옛 BaetnilTrack) + askMotion 은 Trk 가 권한 창으로 묻는다.
 * ★ drain() 은 **가져가면서 비운다.** 두 번 가져가 같은 점이 두 번 담기지 않는다.
 */
object TrkDev {
    data class Start(val started: Boolean, val why: String? = null)
    data class Drained(val pts: List<JsonObject>, val bad: Int)
    data class Status(val running: Boolean, val bytes: Long, val still: Boolean, val pauses: Int, val pausedMs: Long)

    private fun noPermission(c: Context): Boolean =
        ContextCompat.checkSelfPermission(c, Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED &&
        ContextCompat.checkSelfPermission(c, Manifest.permission.ACCESS_COARSE_LOCATION) != PackageManager.PERMISSION_GRANTED

    /** 위성 위치를 받을 수 없는 까닭. 받을 수 있으면 null (옛 noSatellite 그대로) */
    private fun noSatellite(c: Context): String? {
        try { if (!c.packageManager.hasSystemFeature(PackageManager.FEATURE_LOCATION_GPS)) return "no-gps" } catch (_: Exception) {}
        if (ContextCompat.checkSelfPermission(c, Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) return "coarse"
        try {
            val lm = c.getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return "no-gps"
            if (!lm.allProviders.contains(LocationManager.GPS_PROVIDER)) return "no-gps"
            if (!lm.isProviderEnabled(LocationManager.GPS_PROVIDER)) return "gps-off"
        } catch (_: Exception) {}
        return null
    }

    /** 기록을 켠다 — 사람이 앱 안에서 [기록 시작] 을 눌렀을 때만 불린다 */
    fun start(c: Context, title: String?, text: String?, ms: Long): Start {
        // ★ 권한이 없으면 켜지 않는다. 켜 봐야 안드로이드가 곧 죽인다.
        if (noPermission(c)) return Start(false, "no-permission")
        // ★★★ 5.32 — 위성 위치를 받을 수 없으면 켜지 않고 까닭을 돌려준다 (no-gps · coarse · gps-off)
        noSatellite(c)?.let { return Start(false, it) }
        return try {
            val i = Intent(c, BaetnilTrackService::class.java)
            i.putExtra("title", title ?: c.getString(R.string.trk_noti_title))
            i.putExtra("text", text ?: c.getString(R.string.trk_noti_text))
            // ★ 5.40 — 기록 간격 (사람이 설정에서 정한다 · OsmAnd 「기록 간격」 값)
            i.putExtra("ms", ms)
            if (Build.VERSION.SDK_INT >= 26) ContextCompat.startForegroundService(c, i) else c.startService(i)
            Start(true)
        } catch (e: Exception) { Start(false, e.message.toString()) }
    }

    /** 쌓인 점을 통째로 가져가고 파일을 비운다 */
    fun drain(c: Context): Drained {
        val out = ArrayList<JsonObject>(); var bad = 0
        synchronized(TrkDev::class.java) {
            val f = File(c.filesDir, BaetnilTrackService.FILE)
            if (f.exists()) {
                try {
                    f.bufferedReader(Charsets.UTF_8).useLines { ls ->
                        ls.forEach { raw ->
                            val line = raw.trim()
                            if (line.length < 2) return@forEach
                            try { out.add(Json.parse(line).jsonObject) } catch (_: Exception) { bad++ }   // ★ 한 줄이 깨져도 나머지는 살린다
                        }
                    }
                } catch (_: Exception) {}
                try { f.delete() } catch (_: Exception) {}
            }
        }
        return Drained(out, bad)
    }

    /** 입항을 적었다 — 서비스를 내린다 */
    fun stop(c: Context): Boolean = try { c.stopService(Intent(c, BaetnilTrackService::class.java)); true } catch (_: Exception) { false }

    /** 지금 돌고 있나 · 몇 바이트 쌓였나 · 멈춰서 위성을 꺼 둔 상태인가 · 몇 번 · 얼마 동안 */
    fun status(c: Context): Status {
        var n = 0L
        try { val f = File(c.filesDir, BaetnilTrackService.FILE); if (f.exists()) n = f.length() } catch (_: Exception) {}
        return Status(BaetnilTrackService.isRunning(), n, BaetnilTrackService.isPaused(), BaetnilTrackService.pauseCount(), BaetnilTrackService.pausedTotalMs())
    }

    // ── 옛 BaetnilWake — 기록하는 동안 CPU 를 깨워 둔다 (기록 장치가 못 켜진 옛 길에서만 쓴다)
    private var lock: PowerManager.WakeLock? = null
    fun keepAwake(c: Context): Boolean = try {
        if (lock == null) {
            lock = (c.getSystemService(Context.POWER_SERVICE) as PowerManager).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "baetnil:track")
            // ★ 셈하지 않게 둔다. 두 번 잡았다가 한 번만 놓아 영영 안 풀리는 일을 막는다.
            lock!!.setReferenceCounted(false)
        }
        if (!lock!!.isHeld) lock!!.acquire()
        lock!!.isHeld
    } catch (_: Exception) { false }
    fun letSleep() { try { if (lock?.isHeld == true) lock!!.release() } catch (_: Exception) {} }

    /** 이 앱이 배터리 절전에서 빠져 있나 — 못 물어보면 「그렇다」 로 본다(겁주지 않는다) */
    fun batteryFree(c: Context): Boolean = try {
        if (Build.VERSION.SDK_INT >= 23) (c.getSystemService(Context.POWER_SERVICE) as PowerManager).isIgnoringBatteryOptimizations(c.packageName) else true
    } catch (_: Exception) { true }

    /**
     * 배터리 절전 목록을 연다.
     * ★ 곧바로 묻는 창(ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)은 안 쓴다 — 구글이 따로 들여다보는 권한이다.
     */
    fun openBattery(c: Context): Boolean {
        try {
            c.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); return true
        } catch (_: Exception) {
            try {
                c.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(android.net.Uri.parse("package:" + c.packageName))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); return true
            } catch (_: Exception) { return false }
        }
    }

    /** 앱 설정 화면 (옛 앱 bgGeo().openSettings() — 「해결 방법 보기」 › 설정 열기) */
    fun openSettings(c: Context) {
        try {
            c.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(android.net.Uri.parse("package:" + c.packageName))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: Exception) {}
    }
}
