package kr.baetnil.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth
import kr.baetnil.app.ui.BaetnilTheme
import kr.baetnil.app.ui.Look
import kr.baetnil.app.ui.Welcome

// ★ 켜자마자 그린다 — 로그인은 폰에 저장된 것(currentUser)을 바로 읽는다. 서버 답을 기다리지 않는다.
//   옛 앱이 인터넷 확인을 기다리는 동안 「로그인」·「클라우드 연결 안 됨」 을 보여 주던 것을 근본에서 없앤다.
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val prefs = getSharedPreferences("baetnil", MODE_PRIVATE)
        setContent {
            BaetnilTheme(Look.Sunset) {
                // 처음 켤 때만 첫 화면(로그인). 한 번 지나가면(로그인했든 「나중에 하기」든) 다시 안 띄운다 — 옛 앱 bt_welcome
                var welcomed by remember { mutableStateOf(prefs.getBoolean("bt_welcome", false) || Auth.user() != null) }
                if (!welcomed) Welcome { prefs.edit().putBoolean("bt_welcome", true).apply(); welcomed = true }
                else Root(Auth.user()?.let { it.displayName ?: it.email })
            }
        }
    }
}

private enum class Tab(val label: String, val icon: ImageVector) {
    Today("오늘", Icons.Outlined.Home), MyBoat("내 배", Icons.Outlined.Sailing),
    Others("남의 배", Icons.Outlined.DirectionsBoat), Community("커뮤니티", Icons.Outlined.Groups)
}

@Composable
private fun Root(signedIn: String?) {
    var tab by rememberSaveable { mutableStateOf(Tab.Today) }
    Scaffold(bottomBar = {
        NavigationBar {
            Tab.entries.forEach { tb ->
                NavigationBarItem(selected = tab == tb, onClick = { tab = tb },
                    icon = { Icon(tb.icon, contentDescription = t(tb.label)) }, label = { Text(t(tb.label)) })
            }
        }
    }) { pad ->
        Column(Modifier.padding(pad).padding(20.dp)) {
            Text(t(tab.label), style = MaterialTheme.typography.headlineSmall)
            Spacer(Modifier.height(8.dp))
            Text(if (signedIn != null) "$signedIn" else t("이 기기에 기록 중"))
        }
    }
}
