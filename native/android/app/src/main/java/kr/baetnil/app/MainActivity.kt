package kr.baetnil.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import kr.baetnil.app.ui.Say
import kr.baetnil.app.ui.SayHost
import androidx.compose.runtime.*
import kotlinx.coroutines.launch
import kr.baetnil.app.data.Store
import kr.baetnil.app.ui.BaetnilTheme
import kr.baetnil.app.ui.Look
import kr.baetnil.app.ui.Shell
import kr.baetnil.app.ui.Welcome

// ★ 켜자마자 그린다 — 로그인은 폰에 저장된 것(currentUser)을 바로 읽고, 화면은 폰 DB 를 본다. 서버 답을 기다리지 않는다.
//   옛 앱이 인터넷 확인을 기다리는 동안 「로그인」·「클라우드 연결 안 됨」 을 보여 주던 것을 근본에서 없앤다.
class MainActivity : ComponentActivity() {
    // ★ 권한 창 — 옛 앱 Geolocation.requestPermissions · LocalNotifications.requestPermissions · askMotion 자리.
    //   registerForActivityResult 는 화면이 뜨기 전에만 걸 수 있어서 여기 걸어 두고, 부르는 쪽(Trk)은 Say.perms 로 부른다.
    private var permDone: ((Map<String, Boolean>) -> Unit)? = null
    private val permLauncher = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { r ->
        val f = permDone; permDone = null; f?.invoke(r)
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        Rate.launch(this)   // 옛 reviewLaunch — 스토어 평가 문턱(실행 횟수)
        Say.permAsk = { arr, done -> permDone?.invoke(emptyMap()); permDone = done; permLauncher.launch(arr) }
        val prefs = getSharedPreferences("baetnil", MODE_PRIVATE)
        // ★ HANDOFF 11 — 옛 앱이 이 기기에 남긴 자료를 처음 한 번 옮긴다. 옮기는 동안은 빈 바탕만 (첫 화면 · 배 목록이 옛 자료를 보고 정해진다)
        var moved by mutableStateOf(!kr.baetnil.app.data.OldData.needed())
        if (!moved) OldWeb.read(this) { s ->
            if (s == null) { moved = true; return@read }
            kotlinx.coroutines.MainScope().launch {
                runCatching { kr.baetnil.app.data.OldData.apply(s) }
                moved = true
                Store.kick()
            }
        }
        setContent {
            val theme by Store.theme.collectAsState()
            val size by Store.size.collectAsState()
            BaetnilTheme(kr.baetnil.app.ui.lookOf(theme), size) { Box(Modifier.fillMaxSize()) {
                if (!moved) return@Box
                // 처음 켤 때만 첫 화면(로그인). 한 번 지나가면(로그인했든 「나중에 하기」든) 다시 안 띄운다 — 옛 앱 bt_welcome
                var welcomed by remember { mutableStateOf(prefs.getBoolean("bt_welcome", false) || Auth.user() != null) }
                // ★ 5.31 — 처음 켠 분: 로그인 화면 → (로그인 또는 나중에 하기) → 말 · 나라 고르기 (옛 afterWelcome · openSetup)
                var setupNow by remember { mutableStateOf(false) }
                if (!welcomed) Welcome { prefs.edit().putBoolean("bt_welcome", true).apply(); welcomed = true; Store.kick(); Loc.pushAgree0(); if (!kr.baetnil.app.ui.setupDone()) setupNow = true }
                if (welcomed && setupNow) { kr.baetnil.app.ui.SetupScreen { setupNow = false }; return@Box }
                // 지도 「현재 위치」 의 「로그인」 도 같은 첫 화면으로 간다 (옛 앱 locMay → openAccount)
                Loc.toLogin = { welcomed = false }
                if (welcomed) CompositionLocalProvider(kr.baetnil.app.ui.LocalToLogin provides { welcomed = false }) { Shell(onSignOut = { welcomed = false }) }
                // 옛 앱 #tellOv · #snack — 맨 위에 한 번 (항적 기록 안내 · 권한 안내가 여기 뜬다)
                // 옛 #mobOv — 사람 빠짐 화면은 어느 화면 위에서든 덮는다
                kr.baetnil.app.ui.MobLayer()
                SayHost()
            } }
        }
    }
    // ★★★ 4.124 · 5.3 — 옛 앱 visibilitychange → appHidden · appVisible (화면을 끈 동안 위치가 들어왔는지 잰다)
    override fun onStart() { super.onStart(); Trk.appVisible(); kr.baetnil.app.data.News.supBadgeCheck() }   // 옛 visibilitychange → supBadgeCheck
    override fun onStop() { Trk.appHidden(); super.onStop() }
    override fun onDestroy() { if (Say.permAsk != null && isFinishing) Say.permAsk = null; super.onDestroy() }
}
