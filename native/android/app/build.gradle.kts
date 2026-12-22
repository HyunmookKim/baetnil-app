// 뱃일 — 진짜 안드로이드 앱 (Kotlin · Jetpack Compose · Room · Firebase)
// 사장님: 「근본부터 다시 똑바로 만들라고」 (2026-12-11)
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    id("com.google.devtools.ksp")
}
// google-services.json 은 저장소에 안 올린다(깃허브 비밀 칸에서 빌드 때 넣는다). 있을 때만 붙인다.
if (file("google-services.json").exists()) apply(plugin = "com.google.gms.google-services")

android {
    namespace = "kr.baetnil.app"
    compileSdk { version = release(37) { minorApiLevel = 2 } }
    defaultConfig {
        applicationId = "kr.baetnil.app"   // 옛 앱과 같은 번호 — 스토어에서 같은 앱 업데이트
        minSdk = 24
        targetSdk = 36
        versionCode = (System.getenv("BAETNIL_VERSION_CODE") ?: "6000").toInt()
        versionName = System.getenv("BAETNIL_VERSION_NAME") ?: "6.00"   // ★ 2026-12-18 사장님: 새 앱은 6.00부터(앞자리 6). 옛 웹 앱(카패시터)은 5.x 그대로
    }
    // 스토어용 서명 — 열쇠는 빌드 기계(ci/native-release-android.sh)가 그때만 넘긴다. 저장소에는 없다.
    signingConfigs {
        create("release") {
            System.getenv("BAETNIL_KS")?.let { storeFile = file(it) }
            storePassword = System.getenv("BAETNIL_KSPW")
            keyAlias = System.getenv("BAETNIL_ALIAS")
            keyPassword = System.getenv("BAETNIL_KEYPW")
        }
    }
    buildTypes {
        release {
            if (System.getenv("BAETNIL_KS") != null) signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildFeatures { compose = true; buildConfig = true }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2026.12.00")
    implementation(composeBom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.activity:activity-compose:1.13.0")
    // ★ 2026-12-17 스토어용 빌드 lintVitalRelease 오류 — 다른 라이브러리(구글 플레이 서비스)가 끌고 오는 옛 fragment(1.3.0 아래)는
    //   registerForActivityResult(권한 창) 결과를 잃을 수 있다. 1.3.0 이상으로 올려 둔다.
    implementation("androidx.fragment:fragment-ktx:1.8.5")
    implementation("androidx.navigation:navigation-compose:2.10.2")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.11.1")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.11.1")
    implementation("androidx.room:room-runtime:2.8.5")
    implementation("androidx.room:room-ktx:2.8.5")
    implementation("androidx.webkit:webkit:1.14.0")   // 옛 앱 자료 옮기기 — 옛 앱과 같은 출처(https://localhost)로 숨은 화면을 띄운다 (WebViewAssetLoader)
    ksp("androidx.room:room-compiler:2.8.5")
    implementation(platform("com.google.firebase:firebase-bom:35.3.0"))
    implementation("com.google.firebase:firebase-auth")
    implementation("com.google.firebase:firebase-firestore")
    implementation("com.google.firebase:firebase-functions")   // 글 옮기기 (옛 앱 getFunctions · httpsCallable tr)
    implementation("com.google.firebase:firebase-storage")   // 사진 창고 (옛 앱 getStorage)
    implementation("com.google.firebase:firebase-messaging")   // 서버 알림 (옛 앱 @capacitor/push-notifications)
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.6.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.2.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.11.0")
    // 옛 앱과 같은 활동 인식(멈춤 감지) 부품 — BaetnilTrackService · BaetnilMotionReceiver
    implementation("com.google.android.gms:play-services-location:21.0.1")
    implementation("com.google.android.play:review:2.0.2")   // 스토어 평가 묻기 (옛 앱 Capacitor InAppReview · reviewSoon)
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
    testImplementation("junit:junit:4.13.2")
}
