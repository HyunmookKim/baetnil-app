package kr.baetnil.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.*
import kr.baetnil.app.data.Store
import kr.baetnil.app.ui.BaetnilTheme
import kr.baetnil.app.ui.Look
import kr.baetnil.app.ui.Shell
import kr.baetnil.app.ui.Welcome

// ★ 켜자마자 그린다 — 로그인은 폰에 저장된 것(currentUser)을 바로 읽고, 화면은 폰 DB 를 본다. 서버 답을 기다리지 않는다.
//   옛 앱이 인터넷 확인을 기다리는 동안 「로그인」·「클라우드 연결 안 됨」 을 보여 주던 것을 근본에서 없앤다.
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val prefs = getSharedPreferences("baetnil", MODE_PRIVATE)
        setContent {
            val theme by Store.theme.collectAsState()
            val size by Store.size.collectAsState()
            BaetnilTheme(kr.baetnil.app.ui.lookOf(theme), size) {
                // 처음 켤 때만 첫 화면(로그인). 한 번 지나가면(로그인했든 「나중에 하기」든) 다시 안 띄운다 — 옛 앱 bt_welcome
                var welcomed by remember { mutableStateOf(prefs.getBoolean("bt_welcome", false) || Auth.user() != null) }
                if (!welcomed) Welcome { prefs.edit().putBoolean("bt_welcome", true).apply(); welcomed = true; Store.kick() }
                // 지도 「현재 위치」 의 「로그인」 도 같은 첫 화면으로 간다 (옛 앱 locMay → openAccount)
                else CompositionLocalProvider(kr.baetnil.app.ui.LocalToLogin provides { welcomed = false }) { Shell(onSignOut = { welcomed = false }) }
            }
        }
    }
}
