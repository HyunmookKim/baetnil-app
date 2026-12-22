package kr.baetnil.app

import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import com.google.android.play.core.review.ReviewManagerFactory
import java.lang.ref.WeakReference

// ★ 옛 앱 reviewLaunch · reviewDue · reviewSoon (5.46) 그대로 — 스토어 평가는 항해를 마친 때 · 정비를 끝낸 때 묻는다.
//   문턱: 처음 켠 지 7일 · 10번 켬 · 지난번 물은 지 120일. 저장 알림이 먼저 보이게 2.5초 뒤에 묻는다.
//   (옛 앱은 Capacitor InAppReview 부품 — 안드로이드는 구글 플레이 인앱 리뷰. 물어볼지 말지는 플레이가 마지막으로 정한다)
object Rate {
    private const val KEY = "bt_review"; private const val MIN_DAYS = 7; private const val MIN_LAUNCH = 10; private const val GAP_DAYS = 120
    private const val D = 86_400_000L
    private var act: WeakReference<Activity>? = null
    private fun p(c: Context) = c.getSharedPreferences("baetnil", Context.MODE_PRIVATE)

    // 옛 reviewLaunch — 앱을 켤 때 한 번
    fun launch(a: Activity) {
        act = WeakReference(a)
        val sp = p(a); val e = sp.edit()
        if (sp.getLong("$KEY.first", 0L) == 0L) e.putLong("$KEY.first", System.currentTimeMillis())
        e.putInt("$KEY.launches", sp.getInt("$KEY.launches", 0) + 1).apply()
    }

    // 옛 reviewDue
    private fun due(c: Context, now: Long = System.currentTimeMillis()): Boolean {
        val sp = p(c); val first = sp.getLong("$KEY.first", 0L); val last = sp.getLong("$KEY.last", 0L)
        if (first == 0L || now - first < MIN_DAYS * D) return false
        if (sp.getInt("$KEY.launches", 0) < MIN_LAUNCH) return false
        if (last != 0L && now - last < GAP_DAYS * D) return false
        return true
    }

    // 옛 reviewSoon — 조건이 맞을 때만, 조용히 (실패해도 아무 말 없다)
    fun soon() {
        val a = act?.get() ?: return
        runCatching {
            if (!due(a)) return
            p(a).edit().putLong("$KEY.last", System.currentTimeMillis()).apply()
            Handler(Looper.getMainLooper()).postDelayed({
                runCatching {
                    val m = ReviewManagerFactory.create(a)
                    m.requestReviewFlow().addOnCompleteListener { r -> if (r.isSuccessful && !a.isFinishing) runCatching { m.launchReviewFlow(a, r.result) } }
                }
            }, 2500)
        }
    }
}
