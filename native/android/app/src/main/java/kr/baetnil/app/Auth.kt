package kr.baetnil.app

import android.app.Activity
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.GoogleAuthProvider
import com.google.firebase.auth.OAuthProvider
import kotlinx.coroutines.tasks.await

// ★ 로그인 — 옛 앱과 같은 세 가지: 구글 · 애플 · 이메일(+비밀번호 찾기). 같은 파이어베이스 계정이라 옛 앱 사용자가 그대로 들어온다.
//   · 구글: 안드로이드 공식 Credential Manager(구글 ID 토큰) → 파이어베이스. 웹 클라이언트 id 는 google-services.json 이
//     만들어 주는 default_web_client_id 를 그때 읽는다(개발 빌드엔 없다).
//   · 애플: 파이어베이스 OAuthProvider("apple.com") — 안드로이드에는 애플 네이티브 로그인이 없어 파이어베이스 공식 방식을 쓴다.
//   · 켤 때는 폰에 저장된 로그인(currentUser)을 바로 쓴다 — 서버를 기다리지 않는다.
object Auth {
    fun ready() = runCatching { FirebaseApp.getInstance(); true }.getOrDefault(false)
    fun user() = if (ready()) FirebaseAuth.getInstance().currentUser else null

    suspend fun google(a: Activity) {
        val id = a.resources.getIdentifier("default_web_client_id", "string", a.packageName)
        require(id != 0) { "구글 로그인 설정이 없는 빌드입니다" }
        val opt = GetGoogleIdOption.Builder().setFilterByAuthorizedAccounts(false).setServerClientId(a.getString(id)).build()
        val r = CredentialManager.create(a).getCredential(a, GetCredentialRequest.Builder().addCredentialOption(opt).build())
        val tok = GoogleIdTokenCredential.createFrom(r.credential.data).idToken
        FirebaseAuth.getInstance().signInWithCredential(GoogleAuthProvider.getCredential(tok, null)).await()
    }

    suspend fun apple(a: Activity) {
        val p = OAuthProvider.newBuilder("apple.com").setScopes(listOf("email", "name")).build()
        val fa = FirebaseAuth.getInstance()
        (fa.pendingAuthResult ?: fa.startActivityForSignInWithProvider(a, p)).await()
    }

    suspend fun emailIn(em: String, pw: String) { FirebaseAuth.getInstance().signInWithEmailAndPassword(em, pw).await() }
    suspend fun emailUp(em: String, pw: String) { FirebaseAuth.getInstance().createUserWithEmailAndPassword(em, pw).await() }
    suspend fun reset(em: String) { FirebaseAuth.getInstance().sendPasswordResetEmail(em).await() }
    fun out() { if (ready()) FirebaseAuth.getInstance().signOut() }
}
