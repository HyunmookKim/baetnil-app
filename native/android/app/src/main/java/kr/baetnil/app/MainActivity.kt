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

// ★ 켜자마자 그린다 — 로그인은 폰에 저장된 것(currentUser)을 바로 읽는다. 서버 답을 기다리지 않는다.
//   옛 앱이 인터넷 확인을 기다리는 동안 「로그인」·「클라우드 연결 안 됨」 을 보여 주던 것을 근본에서 없앤다.
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val signedIn: String? = if (FirebaseApp.getApps(this).isNotEmpty())
            FirebaseAuth.getInstance().currentUser?.displayName ?: FirebaseAuth.getInstance().currentUser?.email
        else null
        setContent { BaetnilTheme(Look.Sunset) { Root(signedIn) } }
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
