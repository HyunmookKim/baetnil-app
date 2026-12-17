# BUILD-NOTES — 새 앱(native/) 작업 기록, 어플제작6 검토용

대상 독자: 이 앱을 처음 만든 Claude 세션 「어플제작6」. 사람용 설명 아님. 확인한 사실은 그대로, 추측은 [추측]으로 표시.
작성: 2026-12-17, 뱃일 새 앱 작업 스레드(Claude Duet)의 Claude. 기준 문서: HANDOFF.md §4(1~13), §5(주의).
이 문서 아래쪽 「부록」은 스크립트로 뽑은 원자료(커밋 전체, 파일 목록)다. 판단은 위쪽 본문을 볼 것.

## 0. 한 줄 상태
- HANDOFF §4 1~12 끝. 13(스토어): 안드로이드 5.66(versionCode 5066) 구글 플레이 internal 트랙 status=completed (2026-12-17 08:03Z, run 50004861282; play-read.yml 로 읽어 확인: production 5.63/5063 completed, internal 5.66/5066 completed, internal 구글 그룹 0).
- 아이폰 TestFlight 미완. 막힌 이유 §6. 사장님이 「API 키 Admin」 길(1번)을 골랐음(2026-12-17 13:58Z). 키 역할 변경·Secrets 넣기는 사장님 몫. 끝났다고 하면 `gh workflow run native-release.yml -f platform=ios -f upload=testflight -f version=5.66` 만 다시 돌리면 됨(SIGN_MODE 기본 cloud).
- www/index.html(옛 앱)은 건드리지 않음. 사장님 결정: 옛 앱 5.63 버그는 고치지 않고 새 앱에서만 고침.

## 1. 지켜 온 규칙 (사장님 말 그대로 받은 것)
- 「원래 좋게 하던 방법이 있는데 왜 또 이상한 꼼수」 → 모든 기능은 옛 www/index.html 의 함수·순서·문구를 그대로 옮김. 새 방식 금지. 코드 주석에 대응하는 옛 함수 이름을 「옛 앱 xxx」로 적어 둠(grep "옛 앱" 으로 대응표를 얻을 수 있음).
- 「왜 하다가 네 멋대로 끄는 거야」 → 항목 사이에 멈추지 않음.
- 「이름 겹치는 실수 매번하네… 말만하고 고치질 않네」 → 같은 실수는 검사 장치로 막음(§5).
- 화면 글자는 옛 I18N 사전에 있는 문자열만(i18n-check). 원화(KRW). 세 테마(노을 sunset · 밝음 light · 검정 black). 입력칸 16px 이상, 탭해서 고르기. 앱 안 브라우저 열지 않음.
- ACCESS_BACKGROUND_LOCATION 넣지 않음. Firestore 실제 사용자 자료 건드리지 않음. 서버 함수 배포·변경 안 함. 비밀값은 Secrets 이름만(§5 of HANDOFF). 스크린샷은 커밋하지 않고 CI 로그의 `SHOT <name> <base64>` 줄로만.

## 2. 구조
- native/android: Kotlin + Jetpack Compose + Room. 패키지 kr.baetnil.app (`native/android/app/src/main/java/kr/baetnil/app/*.kt`, 파일 목록 부록 B).
- native/ios: Swift 6 + SwiftUI + GRDB (`native/ios/Baetnil/*.swift`, iOS 16 대상). 프로젝트 Baetnil.xcodeproj, 타깃 Baetnil, 번들 kr.baetnil.app.
- 두 앱 파일 이름을 거의 1:1로 맞춤(예: Recs.kt ↔ Recs.swift, TalkUi.kt ↔ TalkView.swift). 한쪽을 고치면 다른 쪽 같은 이름 파일을 볼 것.
- Shell(Shell.kt / Shell.swift): 아래 탭 4개(home·boat·others·community, 옛 #tabbar), ☰ 메뉴(옛 #menuBtn), 화면 쌓기, 뒤로 가기(옛 navNativeBack: 하위 화면 한 단계씩, 첫 화면은 두 번 눌러 닫기).
  - 아이폰은 TabView 를 쓰지 않음. VStack{ZStack(한 번 본 탭만 남겨 opacity 로 숨김) + 직접 그린 tabBar}. 옛 탭줄 그라데이션 rgba(c,.35)→rgba(c,.86), 아이콘은 TabIcons.swift 가 옛 svg path 를 UIGraphicsImageRenderer 로 그림. 안드로이드 TabIcons.kt 는 ImageVector + addPathNodes.
  - 「+」 단추(옛 .fab/.fabwrap/.fabitem/.fabscrim): 안드로이드 Fab.kt `FabBus` + 화면이 `FabActs(list)` 호출, Shell 의 Box 안 `OldFab()` 이 그림. 아이폰 Fab.swift `FabKey` PreferenceKey + `.fabActs([...])`, Shell `.overlayPreferenceValue`. 목록 아래 여백 88(옛 body.hasfab).
- 색/모양: Theme.kt / Look.swift(Sem, OldColor). 입력칸 아이폰 `.oldBox`(OldFieldStyle, 옛 #mrPanel input). 
- i18n: I18n.kt/.swift 는 ci/i18n-extract.js 가 옛 index.html 의 I18N 사전을 뽑아 만든 자료를 씀. 게시물 번역은 Tr.kt/.swift(옛 번역 함수 방식, 캐시에 빠진 칸이 있으면 다시 부름 — c57dd8f).
- 옛 자료 뽑기 스크립트(ci/*-extract.js): i18n-extract(I18N 사전), seeds-extract(기본 목록·씨앗 자료 → Seeds), legal-extract(약관 → Legal), dg-extract. 빌드 때 돌아 생성물을 만든다(생성물 커밋 여부는 각 스크립트 머리 주석 참고).
- 옛 로그아웃 사용자 자료 옮기기(HANDOFF 11): OldWeb.kt/.swift 숨은 WebView 로 옛 localStorage 를 읽어 OldData 로 넘김.

## 3. HANDOFF §4 항목별 (파일 중심, 커밋은 부록 A 에서 제목으로 찾을 것)
1. 지도(모항 고르기·적재 배치·항적 보기): Port, Stow/StowPlan, SeaMap, TrkView.
2. 백그라운드 항적 기록(ACCESS_BACKGROUND_LOCATION 없이, 포그라운드 서비스/옛 방식): Trk, TrkDev, Track, Loc. 시험 TrackTest.kt / TrackTests.swift.
3. 사진(Firebase Storage): Photos, PhotoUi.
4. 달력: Cal.
5. 소식·알림: News/NewsUi(NewsView), Noti/NotiUi, Push, Alarm.
6. 날씨 「지점 관리」: Wx, WxScreen(WxView), WxSpots.
7. 엔진 시간(mStatus)·연료 계산·정비 단계·장비 링크: Fuel/FuelUi, MaintUi, Gear/GearUi, Logic.
8. 커뮤니티·남의 배·프로필·신고: Talk/TalkUi, Market/MarketUi, Spots/SpotsUi, Others/OthersUi, Pub/PubUi, BoatPage, Prof/ProfUi.
9. 선원·등급·초대·푸시·운영자: Crew/CrewUi, Perm, Push, Admin/AdminUi, SeriesWrite, RichEdit.
10. cc 비었을 때 countryOf 로 나라 짐작: Names/Logic(옛 countryOf).
11. 옛 로그아웃 사용자 자료 옮기기: OldWeb, OldData.
12. 옛 앱과 세 테마 화면 대조: ci/oldshot.js(옛 index.html 을 헤드리스로 찍음) + ci/native-android.sh·native-ios.sh 의 SHOT 줄. 이름 old-/and-/ios-{sunset,light,black}-{welcome,home,boat,others,community}. 2026-12-17 run 49973375406 에서 45장 모두 찍힘, 탭줄·아이콘·☰·「+」·입력칸 일치 확인. 남은 차이: 옛 머리줄 「클라우드 연결 안 됨」 글자(찍는 환경 차이), 옛 others/community 내용은 찍는 환경에서 오프라인이라 대조 못 함. 설정·입력 양식 같은 안쪽 화면은 사진 대조 안 함.
13. 스토어: §6.

## 4. 빌드·CI
- `.github/workflows/native-build.yml`: push 마다 안드로이드(ubuntu)·아이폰(macos-latest) 디버그 빌드. `inputs[what]=shots` 로 손 실행하면 사진(SHOT 줄).
- `ios-check.yml`(옛 앱용 아이폰 빌드 검사)도 push 마다 돈다 — 새 앱과 무관.
- `native-release.yml`: 손 실행만. inputs platform(both/android/ios) · upload(none/internal/production/testflight) · version(예 5.66). 안드로이드는 ci/native-release-android.sh 후 r0adkll/upload-google-play 로 track=upload. 아이폰은 ci/native-release-ios.sh (upload=testflight 일 때만 올림).
- `play-read.yml`(2026-12-17 새로 만듦): 플레이 API 로 트랙·판·테스터 그룹 수만 읽고 edit 를 지움. 바꾸는 것 없음. 저장소가 공개라 주소·이메일은 찍지 않음.
- 실행 규칙: 맨 sleep 120초 이상은 거부됨 → 30초 × 19번 정도 폴링.
- 맥 러너: 2026-12-17 에 macos-latest 작업이 15분 안에 러너를 못 받아 「The job was not acquired by Runner of type hosted」로 세 번 취소됨. 깃허브 쪽 공급 부족 안내가 붙어 있었고 같은 시각 다른 macos-latest 작업은 받음 → 설정 문제 아님. 다시 돌리면 됨.

## 5. 검사 장치 (푸시 전에 막는다)
- scripts/pre-push.sh: 아래 검사를 모두 돌리고 하나라도 실패면 푸시 거부. 새 컨테이너마다 걸어야 함: `ln -sf ../../scripts/pre-push.sh .git/hooks/pre-push`. 새 파일은 먼저 `git add` (검사가 git ls-files 기준).
  - check-names.py (kt, --swift): 같은 이름 겹침, @MainActor 누락 등 — 사장님이 화낸 「이름 겹침」 재발 방지.
  - swift-api-check.py: iOS 16 에 없는 API(예: TextField prompt 의 foregroundStyle) 잡음. 빌드 #102 실패에서 생김.
  - brace-check.py: 괄호 짝.
  - i18n-check.py: 화면 문자열이 옛 사전에 있는지(i18n-allow.tsv 예외).
  - kotlinc: 코틀린 컴파일 오류.
- ci/native-version-check.sh: 판 번호가 ^5\.[0-9]+$ 이고 옛 APP_VER(5.65)보다 큰지. 사장님 규칙 「판 번호는 5.x 소수점 뒤만 올린다」. versionCode = 5*1000 + 소수점 뒤(5.66 → 5066), 옛 android/app/build.gradle 과 같은 계산.
- ci/native-r8check.sh: R8 켠 release APK 를 에뮬레이터에 깔고 탭 4개 + monkey 1500번, 「R8 release 빌드 검사: 죽은 곳 N」. 사장님 규칙 「R8 켠 release 빌드의 전체 검사가 실패 0일 때만 올린다」. native-release-android.sh 가 단위 시험(testDebugUnitTest) 다음에 부름.
- 알려진 틈 [확인됨]: 평소 아이폰 빌드(디버그)는 Swift 6 영역 격리 검사가 Release 보다 약해서 Release archive 에서만 나는 오류가 있다. 2026-12-17 Wx.swift 116줄 「sending 'spec' risks causing data races」(?? 뒤 autoclosure 가 [String:Any]? 를 잡음) — 클로저 없이 풀어 고침. 재발 방지 장치는 아직 없음. [제안] native-build 의 아이폰 쪽에 `-configuration Release` 빌드(서명 없이) 한 번 추가.

## 6. 스토어 (HANDOFF 13)
- 안드로이드: 위 §0. 시험 #4(run 49967260878, upload none)와 실제(run 50004861282) 모두 단위 시험 3/실패 0, monkey 1500, 죽은 곳 0.
- 사장님 폰에서 써 보려면: 플레이 콘솔 내부 테스트의 테스터 목록에 계정 이메일을 넣고 참여 링크로 「테스터 되기」. 이메일 목록과 참여 링크는 퍼블리셔 API 로 읽을 수 없어 확인 못 함.
- 아이폰 막힌 순서:
  1. 옛 방식(fastlane cert/sigh): 옛 배포 인증서의 비밀 열쇠를 깃허브 Actions 캐시 `ios-dist-cert-v1`(path certs)에 보관해 왔는데 캐시가 사라짐. ios-cert-keep.yml(캐시를 열어 7일 만료를 늦추는 작업)이 2026-12-16 「보관함 없음」으로 이미 실패. [추측] 7일 미사용 또는 저장소 캐시 용량 정리로 지워짐. fastlane 이 새로 만들려다 「배포 인증서 한도(3개: 847BL8JU9T, CJ6VUP2FLN, D3C5QVTMSP)」로 실패. 새 인증서는 만들어지지 않음.
  2. 클라우드 서명(2026-12-17 커밋 「아이폰 스토어: 애플 클라우드 서명으로」): ci/native-release-ios.sh 에 SIGN_MODE(기본 cloud, 옛 방식은 SIGN_MODE=fastlane 으로 남김). cloud: 타깃 CODE_SIGN_STYLE=Automatic, archive 는 CODE_SIGNING_ALLOWED=NO, exportArchive 는 signingStyle automatic + -allowProvisioningUpdates + API 키 → 로컬 .ipa → 권한(applesignin, aps-environment) 검사(entcheck) → `xcrun altool --upload-app --apiKey --apiIssuer`(열쇠는 ~/private_keys/AuthKey_<ID>.p8).
     결과(run 50060542622): archive 통과, export 에서 「Cloud signing permission error」+「No signing certificate "iOS Distribution" found」. 애플 문서상 클라우드 서명은 Admin 역할 키가 필요 → 현재 ASC 키가 Admin 아님 [추측이지만 오류 문구와 일치].
  3. 남은 길(사장님 선택 = 1): ① 키를 Admin 으로 또는 Admin 키를 새로 만들어 Secrets(ASC_KEY_P8, ASC_KEY_ID, vars.ASC_KEY_ID_PLAIN, ASC_ISSUER_ID) 교체 ② 안 쓰는 배포 인증서 하나 취소(사장님 몫) ③ 맥 키체인의 옛 인증서 .p12 를 Secrets 로. ②③이면 SIGN_MODE=fastlane 쪽을 손봐야 하고 인증서는 캐시 말고 Secrets 에 두는 게 맞음.
- 빌드 번호: 아이폰 CURRENT_PROJECT_VERSION = UTC yyyyMMddHHmm.

## 7. 옮기지 않았거나 다르게 한 것 / 남은 틈
- 아이폰 탭: TabView 대신 직접 그림(옛 모양을 맞추려고). 키보드가 뜨면 탭줄 숨김.
- 「+」 단추: 옛 앱에 없던 안쪽 「+ 내 물건 팔기」「+ 정박지 올리기」 줄은 지움. 게시판 안쪽 「글쓰기」 단추는 남김(옛 앱에도 있음).
- 제품리뷰 탭: 내 배 리뷰가 없으면 FAB 에 「+ 내 배 리뷰」 추가(옛 fabActs·addBoatReview).
- 안쪽 화면(설정 하위·입력 양식) 옛 앱과 사진 대조 안 함.
- ☰ 메뉴 [확인됨, 2026-12-17 사진 대조 run 50074435396 의 old-/and-*-menu]: 옛 앱 ☰ 은 openDrawer() → 오른쪽 서랍(#drawerOv/#drawer, index.html 2974줄): 머리 「뱃일」+✕, 로그인(acctBtn → openAccount, 로그인 뒤 글자 바뀜) · 계류장(openBoat) · 내 승선 이력(dCrewCv → crewCvExport) · 운영자(dAdmin, 권한 있을 때만) · 구분선 · 설정(openSettings) · 고객센터 · 건의하기(openSupport) · 홈 화면에 추가(insBtn, PWA 만) · 구분선 · 앱 업데이트(reloadBtn) · 판 번호(dVer, paintVer). paintMenuPerms 가 권한 없는 줄을 감춘다. 새 앱은 ☰ 이 곧바로 설정 전체 화면(Settings.kt / SettingsView)을 연다 → 서랍을 옮겨야 함(다음 할 일). 네이티브에서는 「홈 화면에 추가」「앱 업데이트」는 [추측] 감추는 게 맞음(옛 앱도 네이티브에서 감추는지 paintMenuPerms·paintVer 로 확인할 것).
- 이 스레드에서 검토 안 된 것 [추측으로 위험]: 실제 기기에서 백그라운드 항적이 오래 도는지, 푸시가 실제로 오는지(시뮬/에뮬에서만 봄).

## 8. 알려진 실패와 원인 (다시 만나면)
- 아이폰 빌드 #102: OthersUi.swift foregroundStyle(iOS 17 전용) → foregroundColor, swift-api-check 추가.
- 스토어 시험 #3: native-release-android.sh 가 cd 뒤 상대 경로로 native-r8check.sh 를 못 찾음 → `HERE=$(cd "$(dirname "$0")" && pwd)`.
- Release archive Swift 6 데이터 경합: §5.
- 맥 러너 못 받음: §4.
- 인증서 캐시 사라짐·한도: §6.

## 부록 A. 커밋 전체 (git log --reverse, 이 저장소 main)
```
ae77b4b 2026-12-12 새 앱 작업 넘김 문서 (HANDOFF.md)
1c13094 2026-12-12 새 앱 지도 (안드로이드): 홈포트 고르기 · 항해일지 항적 · 적재 배치도
37d8500 2026-12-12 새 앱 지도 (아이폰): 홈포트 고르기 · 항해일지 항적 · 적재 배치도 / 안드로이드 Json · Auth 불러오기 고침
ff94ed9 2026-12-12 새 앱 안드로이드: 항해 항적 기록 — 옛 앱 기록 장치(BaetnilTrackService)와 trk 엔진 그대로
944c414 2026-12-12 새 앱 안드로이드: Track.kt 문법 고침 · 옛 앱 위치정보 동의와 확인자료(위치정보법) 옮김
9610a38 2026-12-12 새 앱 아이폰: 항해 항적 기록 — 옛 앱 BaetnilTrackRec · trk 엔진 · 위치정보 동의와 확인자료 그대로 / 위치 권한은 옛 앱처럼 안내 뒤에
21c3f1c 2026-12-12 새 앱 안드로이드: 사진 — 옛 앱 사진 길 그대로 (줄이기 · 창고 올리기 · 기록 안 작은 사진 · 용량 한도 · 폰에 챙겨 두기 · 옛 사진 옮기기 · 사진 보기 · 기록 창 사진 줄 · 항해 출발/도착/이 항해 사진 · 물품 사진)
06cd773 2026-12-12 새 앱 아이폰: 사진 (옛 앱 방식 그대로 — 줄이기·Firebase Storage·기기에 챙기기·옛 인라인 사진 옮기기·보기 화면)
63ac50c 2026-12-12 새 앱 아이폰: 사진 보기 화면 상태 칸을 하나씩 (빌드 #37 실패 고침)
8cdebf1 2026-12-12 새 앱: 달력 보기 — 옛 앱 renderCal 그대로 (달 칸 · 물때 · 갈래 색 · 반복 일정 · 고른 날 · 폰 달력에 넣기 · 달력 파일 · 밀어서 달 넘기기 · 등급 권한)
c8530ca 2026-12-12 새 앱 5번 뉴스·특보 (Android): 옛 앱 renderNews · wxAlertBox 그대로
051a1ee 2026-12-12 iOS 달력 파일: icsEsc 의 ; 바꾸기 글자를 \\; 로 (빌드 #39 실패 고침)
e486bc9 2026-12-12 새 앱 5번 뉴스·특보 (iOS) + Android 빌드 #40 고침
d3f7132 2026-12-12 새 앱 빌드 #42 iOS 고침: UIApplication.open 을 async 판으로 잘못 고르던 것 — 네 곳 모두 completionHandler 판으로
15d53c0 2026-12-12 새 앱 6번 날씨 「지점 관리」 — 옛 앱 wxSpots 그대로 (두 플랫폼)
f9c1539 2026-12-12 새 앱 7번 엔진 시간·연료 계산 — 옛 앱 그대로 (두 플랫폼)
184942e 2026-12-12 새 앱 아이폰 빌드 고침 — Kinds.swift SwiftUI 불러오기 · 엔진 가동 식 나눔
672a176 2026-12-12 새 앱 7번 — 정비수첩 단계 · 장비 연결 (옛 앱 howBlock · gearPickRow · gearBody 그대로, 두 플랫폼)
f6816b9 2026-12-12 안드로이드 정비 장비 화면: 정기점검 버튼 괄호 하나 더 닫힌 것 고침 (빌드 #47)
e395b8e 2026-12-12 8a: 배 공개 사본(boatPublic) 옮기기 — 옛 앱 buildPublic·pushPublic·pubFit·pubRefresh·공개 줄·배 공개 설정
aba2693 2026-12-12 8b: 남의 배 탭 · 배 둘러보기 · 배 페이지 · 신고/차단 · 숨긴 배 · 참여 신청 · 차단한 사람 (안드로이드 · 아이폰)
b65e66b 2026-12-12 8b: 아이폰 NoneText 이름 겹침 고침 (뉴스 화면에 같은 이름이 있음) → ONone
4ac60e6 2026-12-12 새 앱: 남의 말로 쓴 글 옮겨 보기(옛 앱 tr) — 배 소개 · 기록 · 남의 배 목록, 게시판 자료층 · 글 편집기 준비
f6b5796 2026-12-12 8c 게시판: 옛 앱 renderTalk·openTalk·writeTalk 등 안드로이드·아이폰 화면, 커뮤니티 닫힌 탭(comSubList)
b634a4d 2026-12-12 8c 중고 장터(옛 앱 renderMarket·openItem·itemForm 등) 두 플랫폼, 아이폰 TalkView 빌드 오류(MainActor) 고침
4fef0ae 2026-12-12 8c 정박지 안드로이드(옛 앱 renderSpots·openSpot·writeSpot·spotDepthCalc·수정 기록·다녀온 이야기), 글자 번역(trWord) 두 플랫폼, 씨앗에 SPOT_NM·SPOT_NOTE·JP_PREF·BORDER·KANA 표
faca4b8 2026-12-12 8c 정박지 아이폰(Berth.swift · SpotsView.swift · Shell 연결) 작업 중 보관, 안드로이드 Berth.kt 줄 나눔
a340075 2026-12-15 8d 프로필 · 글쓴이 이름 누르기 · 남의 배 게시물 댓글 · 추천 (두 플랫폼)
66602bd 2026-12-15 9a 선원 · 등급 · 참여 신청 (두 플랫폼)
1a619f9 2026-12-15 9b 내 할 일 · 담당자 (두 플랫폼)
0ef7a0d 2026-12-15 빌드 고침: 아이폰 PRow 이름 겹침, 안드로이드 프로필 배 목록 타입
70c2441 2026-12-15 9c-1 알림 설정 · 연재 구독 · 관심 분야 · 항목별 알림 (두 플랫폼)
e4b1891 2026-12-15 9c-2 정비 · 점검 기한 알람 (두 플랫폼)
b5048e7 2026-12-15 9c-3 서버 알림(푸시) 받기 — 이 폰 등록 · 받은 알림 보이기 (두 플랫폼)
41288df 2026-12-15 9d-1 첫 운영자 세우기 (claimOwner, 두 플랫폼)
01c4b63 2026-12-15 9d-2 운영자 화면 · 기능 잠금 (두 플랫폼)
9cd7b37 2026-12-16 빌드 고침 — Alarm.kt Json 이름 겹침, TalkView 긴 식 나눔
b7a461c 2026-12-16 이름 겹침 검사를 빌드 맨 앞에 넣음 (scripts/check-names.py)
36e956e 2026-12-16 9d-3 운영자 화면: 신고된 글 · 배 · 회원 · 운영자 지정 · 사람 화면
7acde1a 2026-12-16 9d-4 운영자 고객센터 받은 글 · 이름 겹침 검사 이름표 채움
0ef3af9 2026-12-16 9d-5 연재 글 쓰기·지우기 (옛 앱 writeSeries · delSeries)
2c0e3b3 2026-12-16 9d-6 프로필 안 「관리」 단추 (옛 앱 openProfile) · 이름 겹침 이름표에 androidx 이름 채움
edce525 2026-12-16 10 배 나라 짐작 (옛 앱 boatCc · countryOf): 고른 나라 → 배가 매인 자리 → 모르면 빈 값. 항해 종류 고르기 · 원거리 신고 안내(한국만)
f657b3e 2026-12-16 11 옛 앱 기기 자료 옮기기 (숨은 화면: 안드로이드 https://localhost · 아이폰 capacitor://localhost) · 로그인 전 배를 처음 로그인한 사람 배로 (옛 앱 onAuth)
0410b57 2026-12-16 빌드 고침: 운영자 화면 fail 을 MainActor 로 (아이폰 #69~#71 실패)
e69f42c 2026-12-16 빌드 전 검사에 아이폰 메인 스레드 검사 더함: @MainActor 없는 함수가 Say.tell·Pub.num 같은 메인 전용을 부르면 실패 (같은 실수 두 번 — TalkView #53, AdminView #69~#71)
42764b1 2026-12-16 12 세 테마 화면 대조 준비: 빌드 「shots」 — 옛 앱(Playwright) · 안드로이드 에뮬레이터 · 아이폰 시뮬레이터에서 노을·흰색·검정 첫 화면·홈 찍기 (로그인 없음, 사진은 기록 줄로만)
8c083a6 2026-12-16 화면 찍기 고침: 에뮬레이터가 안 뜨면 5분에 멈추고 기록 남김(#75 는 60분 기다리다 취소), 옛 앱 사진은 먼저 남김
b9d61db 2026-12-16 화면 찍기 고침: 에뮬레이터 AVD 자리를 한 곳으로 (#76 Unknown AVD name)
b3717e4 2026-12-16 화면 찍기 고침: 옛 앱 찍을 때 한글 글꼴 넣기 (#76 글자가 네모)
6648ea2 2026-12-16 12 화면 대조 고침(아이폰): 노을 테마에서 탭마다 노을 바탕을 깖 — 시스템 탭 바탕에 가려 검정처럼 나오던 것. 화면 찍기는 한국어로
37687ab 2026-12-16 화면 찍기: 안드로이드도 한국어로 (앱 언어 ko-KR)
6e631e3 2026-12-16 12 화면 대조 고침(두 플랫폼): 배가 없을 때 오늘 화면 맨 위 소개 칸 — 옛 앱 introCard(어느 쪽에 해당하시나요? 배가 있습니다·타기만 합니다 / 배 한 척의 기록을 한 곳에 · 배 등록하기 / 배가 없어도 · 커뮤니티 둘러보기, 일본어판 차례 그대로)
a9c78d2 2026-12-16 12: 단추를 옛 앱 모양으로 (.mrbtn.ok · .minib · 로그인 단추 · 로고) · 빠져 있던 약관 및 정책 화면을 옮김
86eeefc 2026-12-16 12: 오늘 날씨 칸에 「현재 위치 날씨 보기」 단추 (옛 homeUseGPS) — 양쪽
1a9c9cd 2026-12-16 12: 오늘 맨 위 「시작하기」 칸 — 옛 startCard · crewCard · cvOfferCard 그대로 (양쪽)
f798b89 2026-12-16 빌드 #86 안드로이드 실패 고침: Button → OkButton 으로 바꾸며 남은 return@Button 세 곳 · 같은 실수를 막는 검사 (5) 추가
e073e06 2026-12-16 푸시 전 검사 장치: scripts/pre-push.sh (git pre-push 훅) — 검사 하나라도 걸리면 푸시 안 됨
522f080 2026-12-16 빌드 #88 아이폰 실패 고침: Legal.swift LegalDocs.raw([String: Any]) 를 nonisolated(unsafe) 로 · 같은 실수를 막는 검사 (6) 추가
21e988f 2026-12-16 12: 하위 탭 밑줄 · 「보기 전용 / 편집 중」 칩 색 — 옛 .hsub · #lockBtn 그대로 (양쪽, 세 테마)
c57dd8f 2026-12-17 번역: 남의 배 캐시에 빠진 칸이 있으면 함수를 다시 부름 · 옛 정비 제목·장비 낱말 번역 / 안드로이드 뒤로 가기: 화면마다 한 단계씩, 첫 화면은 두 번 눌러 닫기
7e00636 2026-12-17 12번 사진 #93 대조: 글자색 검정 버그 · 카드 · 바탕 · 단추 · 아래 탭을 옛 앱 값으로
c99e76d 2026-12-17 12번 로그인 화면: 단추마다 옛 줄 칸(#mrPanel.full .mrrow) 바탕을 깐다
87da9d6 2026-12-17 12번 사진: 내 배 · 남의 배 · 커뮤니티 탭도 옛 앱 · 안드로이드 · 아이폰에서 찍는다
444c4bf 2026-12-17 13번 새 앱 스토어: 아이폰 스토어용 빌드 채움 · 판 번호 5.x 검사 · 안드로이드 R8 release 실제 실행 검사
0dd0943 2026-12-17 13번: 단위 검사는 testDebugUnitTest (AGP 가 release 단위 검사 작업을 만들지 않음 — 스토어 작업 #1 실패 원인)
a43f035 2026-12-17 안드로이드: fragment 1.8.5 를 직접 넣음 — 스토어용 빌드 lintVitalRelease 오류(InvalidFragmentVersionForActivityResult)
f964ca1 2026-12-17 12번 사진 #98 대조: 배 없을 때 안내 · 찾기 칸을 옛 앱 그대로
e951072 2026-12-17 옛 앱 떠 있는 「+」 단추(.fab · fabActs) 옮김 — 커뮤니티 · 내 배 하위 탭 · 주유 · 연재
728c367 2026-12-17 빌드 #102 아이폰 · 스토어 시험 #3 실패 고침 + 같은 실수 막는 검사
d773da7 2026-12-17 아이폰 입력칸 .roundedBorder → 옛 앱 #mrPanel input 모양(.oldBox)
fd71ed1 2026-12-17 아래 탭 그림을 옛 앱 #tabbar svg 그대로 (집 · 배 · 남의 배 · 사람들)
1198c8c 2026-12-17 사진 #106 대조: 아이폰 탭줄 · ☰ 단추를 옛 앱 모양으로
4038ac7 2026-12-17 제품리뷰 탭 「+」: 내 배 리뷰가 없으면 「+ 내 배 리뷰」 도 (옛 fabActs · addBoatReview)
0f753f4 2026-12-17 플레이 읽기: 내부 테스트 트랙 판·상태·테스터 그룹 수만 읽는 손 실행 작업 (바꾸지 않음)
ca1aa69 2026-12-17 아이폰 스토어: 애플 클라우드 서명으로 (인증서 취소·비밀 열쇠 보관 없이). 옛 fastlane 방식은 SIGN_MODE=fastlane 으로 남김
99a068e 2026-12-17 아이폰 Release 빌드: 날씨 경고 한계값을 클로저 없이 읽음 (Swift 6 데이터 경합 오류)
```

## 부록 B. 파일 목록
```
[android] Admin.kt AdminUi.kt Alarm.kt Auth.kt BaetnilApp.kt Berth.kt Blocks.kt BoatPage.kt Cal.kt Check.kt Cloud.kt Crew.kt CrewUi.kt Db.kt Fab.kt Fuel.kt FuelUi.kt Gear.kt GearUi.kt I18n.kt Json.kt Kinds.kt Legal.kt Loc.kt Logic.kt MainActivity.kt MaintUi.kt Market.kt MarketUi.kt Moon.kt Names.kt News.kt NewsUi.kt Noti.kt NotiUi.kt OldColor.kt OldData.kt OldWeb.kt Others.kt OthersUi.kt Perm.kt PhotoUi.kt Photos.kt Port.kt Prof.kt ProfUi.kt Pub.kt PubUi.kt Push.kt Recs.kt RichEdit.kt Say.kt SeaMap.kt Seeds.kt SeriesWrite.kt Settings.kt Shell.kt Spots.kt SpotsUi.kt Start.kt Store.kt Stow.kt StowPlan.kt Sync.kt TabIcons.kt Talk.kt TalkUi.kt TaskUi.kt Tasks.kt Theme.kt Today.kt Tr.kt TrUi.kt Track.kt TrackTest.kt Trk.kt TrkDev.kt TrkView.kt Welcome.kt Wx.kt WxScreen.kt WxSpots.kt 

[ios] Admin.swift AdminView.swift Alarm.swift BaetnilApp.swift Berth.swift Blocks.swift BoatPage.swift Cal.swift Check.swift Cloud.swift Crew.swift CrewView.swift Fab.swift Fuel.swift FuelView.swift Gear.swift GearUi.swift I18n.swift Kinds.swift Legal.swift Loc.swift LocalDb.swift Logic.swift Login.swift Look.swift MaintUi.swift Market.swift MarketView.swift Moon.swift Names.swift News.swift NewsView.swift Noti.swift NotiView.swift OldColor.swift OldData.swift OldWeb.swift Others.swift OthersUi.swift Perm.swift PhotoUi.swift Photos.swift Port.swift Prof.swift ProfView.swift Pub.swift PubUi.swift Push.swift Recs.swift RichEdit.swift Say.swift SeaMap.swift Seeds.swift SeriesWrite.swift Settings.swift Shell.swift Spots.swift SpotsView.swift Start.swift Store.swift Stow.swift StowPlan.swift Sync.swift TabIcons.swift Talk.swift TalkView.swift TaskView.swift Tasks.swift Today.swift Tr.swift Track.swift TrackTests.swift Trk.swift TrkDev.swift TrkView.swift Welcome.swift Wx.swift WxSpots.swift WxView.swift 

[ci] dg-extract.js i18n-extract.js legal-extract.js native-android.sh native-ios.sh native-r8check.sh native-release-android.sh native-release-ios.sh native-version-check.sh oldshot.js report.sh seeds-extract.js star-libs.sh 
[scripts] brace-check.py check-names.py i18n-allow.tsv i18n-check.py kotlin-star-names.tsv pre-push.sh swift-api-check.py 
[workflows] android-e2e.yml android-perf.yml android-release.yml apply-patch.yml ci-report.yml ios-cert-keep.yml ios-check.yml ios-crash.yml ios-e2e.yml ios-perf.yml ios-release.yml native-build.yml native-release.yml play-read.yml 
```
