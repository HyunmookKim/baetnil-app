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
        kr.baetnil.app.data.Store.init(this)   // 폰 DB 를 열고, 뒤에서 서버와 맞춘다
        kr.baetnil.app.data.Wx.init(this)      // 담아 둔 날씨·물때를 먼저 읽는다
    }
}
