package kr.baetnil.app

import android.app.Application
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions

class BaetnilApp : Application() {
    override fun onCreate() {
        super.onCreate()
        I18n.init(this)
        // google-services.json 이 붙은 빌드(스토어·깃허브)는 저절로 켜진다.
        // 여기(개발 빌드)처럼 없으면 켜지 않는다 — 폰 안 기록만으로도 앱은 다 돈다.
        if (FirebaseApp.getApps(this).isEmpty()) {
            runCatching { FirebaseApp.initializeApp(this) }
        }
        kr.baetnil.app.data.Photos.init(this)  // 사진 창고 · 폰에 챙겨 둔 사진
        kr.baetnil.app.data.Store.init(this)   // 폰 DB 를 열고, 뒤에서 서버와 맞춘다
        kr.baetnil.app.data.News.init(this)    // 뉴스 · 특보
        kr.baetnil.app.data.Wx.init(this)      // 담아 둔 날씨·물때를 먼저 읽는다
        kr.baetnil.app.data.Cur.init(this)     // 담아 둔 조류예보 (옛 idbGet('curcache'))
        // ★ 옛 앱 시작 때 trkResume — 기록 중이던 항해가 있으면 이어 붙이고, 없는데 장치만 돌면 끈다
        Loc.init(this)
        Trk.init(this)
        // 정비 · 점검 기한 알람 — 기한 · 배 · 설정이 바뀌면 다시 건다 (옛 앱 maintAlarmSoon)
        Alarm.start(this)
        // 서버 알림(푸시) — 로그인 · 설정이 바뀌면 이 폰을 서버에 적는다 (옛 fcmSoon)
        Push.start()
        Trk.resume()
    }
}
