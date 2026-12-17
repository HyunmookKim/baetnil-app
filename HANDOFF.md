# 뱃일 새 앱(네이티브) — 작업 넘김 (2026-12-12)

이 문서는 다음 세션이 이어서 일하도록 쓴 것입니다. 먼저 이 문서를 읽으시고, 프로젝트 「요트」의 규칙 메모리 `ways-of-working.md`와 진행기록 `claude/뱃일-네이티브-진행기록.md`도 함께 읽어 주십시오.

> 새 앱 작업 상세 기록(어플제작6 검토용): docs/BUILD-NOTES-for-appjejak6.md

## 1. 지금까지 한 작업

사장님 지시는 「근본부터 다시 똑바로 만들라」입니다. 뱃일을 웹 껍데기가 아닌 진짜 앱으로 새로 만들고 있습니다.

- 안드로이드: Kotlin · Compose · Room
- 아이폰: Swift · SwiftUI · GRDB
- 위치: `native/`
- Firebase 프로젝트와 번들 ID(`kr.baetnil.app`)는 옛 앱과 같습니다.
- 원칙: 폰 DB로 바로 그리고 서버 맞추기는 뒤에서 합니다. 옛 앱 사용자 자료가 하나도 잃지 않고 그대로 들어와야 합니다.
- 기준 자료: 옛 앱 `www/index.html` 입니다. 모든 것을 이 파일과 똑같이 옮기며, 출처 없이 정하지 않습니다.

두 앱에 모두 옮겨진 것:
- 로그인(구글 · 애플 · 이메일), 첫 화면(bt_welcome)
- 배 목록 · 고르기 · 등록. 등록할 때 옛 createBoat처럼 등급, 연료 설정, 공개 기본값, `spec` 날씨 한도를 넣고 기본 정기점검 · 연락처 · 체크리스트를 씨앗으로 넣습니다.
- 동기화(옛 앱 규칙 그대로):
  - `_u`(올린 때) · `_m`(고친 때) 비교
  - trash / mrtrash의 deadIds는 되살리지 않음
  - 완전삭제는 goneStub 표만 남김
- 적재표, 정비수첩, 수리, 연료, 엔진 가동, 장비, 정기점검, 제품 리뷰, 항해일지, 문서, 연락처, 일정(목록 · 편집)
- 오늘 카드 — 출항 가능 여부, 체크리스트, 곧 만료되는 서류, 재고 부족, 곧 해야 할 정비, 수리 필요
- 체크리스트 — 체크 상태는 기기에만 저장(bt_check2_<배>)
- 날씨 · 물때 — Open-Meteo를 쓰고, 물때는 `https://baetnil.com/app/tide.json`(코사인 보간). 「현재 위치」는 로그인했을 때만 됩니다.
- 2026-12-12 추가: ☰ 설정 화면
  - 계정, 계류장, 화면(노을 · 흰색 · 검정, 글자 크기 15 · 19 · 23px), 언어(ko · en · ru · ja), 국가(kr · jp · ru)
  - 클라우드 올리기 · 가져오기
  - 휴지통: 옛 TRASH_GRPS 갈래, 되돌리기, 완전삭제, 모두 비우기
  - 세 테마 색은 옛 앱 btLook(OKLab) 코드를 그대로 돌려 얻은 값입니다. 노을 바탕은 옛 body SVG를 그대로 그립니다.
- 씨앗 자료(기본 정기점검 · 체크리스트 · 연락처)는 빌드 때 `ci/seeds-extract.js`가 옛 index.html에서 뽑습니다. 결과 seeds.json은 저장소에 넣지 않습니다(gitignore).

## 2. 브랜치와 마지막 커밋

- 브랜치: `main` (작업 브랜치 없음)
- 이 문서 직전의 마지막 코드 커밋: `232d09d` 「새 앱 빌드 다시 돌림 (ios-settings 패치 붙인 뒤)」
  - 그 앞 `39c17fe` 「패치 붙임: ios-settings」 (아이폰 설정 · 테마 · 휴지통)
- 이 문서(HANDOFF.md)를 올린 커밋이 그 뒤에 하나 더 있습니다.

## 3. 빌드 상태

- 「새 앱 빌드」(native-build.yml, 안드로이드 + 아이폰 함께): #30 성공 (커밋 232d09d)
  - 결과는 `ci-results` 가지의 `LOG.tsv`와 `native-build/<번호>.txt`에 남습니다.
- 마지막 실패와 원인:
  - native-build #27 (아이폰): Today.swift 31줄의 긴 식 → 「unable to type-check expression in reasonable time」. `wxLine()` 함수로 나눠 고쳤습니다.
  - native-build #28 (아이폰): Wx.swift 165줄 → 「sending 'manager' risks causing data races」(Swift 6). 권한 상태를 MainActor 밖에서 먼저 읽도록 고쳤고, #29부터 성공입니다.
  - apply-patch #9: 제가 patches/ios-settings.patch를 옮겨 적다가 날씨 화면 부분의 앞뒤 줄을 틀렸습니다. 아무것도 안 바뀐 채 멈췄고, 패치를 바로잡아 #10에서 붙었습니다.
  - 그 전의 #10 · #12 · #13 · #16 · #20~22 · #24~26 실패는 서로 기대는 파일을 여러 커밋으로 나눠 올려 생긴 중간 실패입니다. 앱 코드 문제는 아니었습니다.
- 로컬 확인 방법:
  - 안드로이드: `cd native/android && gradle :app:assembleDebug`
  - 아이폰: CI(macOS)에서만 확인합니다. Swift 6 엄격 동시성 검사가 켜져 있습니다.

## 4. 남은 할 일 (순서대로)

1. 지도: 홈포트 고르기, 적재 배치도, 항해 항적 보기
2. 항해 백그라운드 기록. 단, `ACCESS_BACKGROUND_LOCATION` 권한은 넣지 않습니다(사장님 지시). 옛 앱과 다른 내비 앱 방식을 먼저 조사합니다.
3. 사진(Firebase Storage)
4. 달력 보기 (지금은 일정 목록만 있습니다)
5. 뉴스 · 특보
6. 날씨 「지점 관리」
7. mStatus의 엔진 시간 부분, 연료 계산, 정비수첩 단계, 장비 연결
8. 커뮤니티, 남의 배, 프로필, 신고
9. 선원 · 등급 · 초대, 푸시 알림, 관리자 기능
10. cc가 비었을 때 countryOf로 나라를 짐작하는 부분(옛 앱 그대로)
11. 로그인 없이 쓰던 옛 사용자 자료 옮기기
    - 방법: 숨은 WebView를 옛 앱과 같은 출처로 띄워 localStorage와 IndexedDB를 읽습니다.
      - 안드로이드: WebViewAssetLoader의 `https://localhost`
      - 아이폰: `capacitor://localhost` scheme handler
12. 옛 앱과 화면 대조 — 노을 · 흰색 · 검정 세 테마를 모두 확인합니다(옛 앱 화면은 Playwright로 찍습니다).
13. 마지막으로 「새 앱 스토어」 올리기. `ci/native-release-ios.sh`를 채우고, 안드로이드는 R8 켠 release 빌드의 전체 검사가 실패 0일 때만 올립니다. 판 번호는 5.x 소수점 뒤만 올립니다.

## 5. 주의할 점

- 푸시 전 검사(2026-12-16): 저장소를 받으면 먼저 `ln -sf ../../scripts/pre-push.sh .git/hooks/pre-push` 로 훅을 겁니다.
  - 이름 겹침·@MainActor·return@ 꼬리표(check-names.py), 괄호 짝(brace-check.py), 화면 글자는 옛 사전만(i18n-check.py), kotlinc 문법·꼬리표 오류 중 하나라도 걸리면 git 이 푸시를 하지 않습니다.
  - 이미 있던 사전 밖 글자(자료 키·정규식 등)는 scripts/i18n-allow.tsv 에 있고, 새로 생긴 것만 걸립니다.
  - 같은 검사(kotlinc 빼고)를 ci/native-*.sh 도 빌드 전에 다시 합니다.
- 올리는 방법(깃허브 커넥터):
  - 보통 파일은 push_files로 올립니다. 커넥터로는 `.github/workflows`를 바꿀 수 없습니다.
  - 이미 있는 큰 파일을 고칠 때는 `patches/<이름>.patch`와 `patches/<이름>.sha256`(결과 파일들의 sha256)을 main에 올립니다. 「패치 붙이기」(apply-patch.yml)가 git apply → sha256 확인 → 커밋까지 합니다.
  - 그 커밋은 빌드를 돌리지 않습니다. 붙은 뒤 `native/BUILD`의 숫자를 하나 올려(지금 3) 「새 앱 빌드」를 돌립니다.
  - 서로 기대는 파일은 한 커밋(또는 한 패치)에 함께 올립니다. 나눠 올리면 중간 빌드가 실패합니다.
  - 올린 뒤에는 반드시 `git hash-object`와 원격 blob을 비교합니다. 한글 글자를 틀리게 옮겨 적은 일이 여러 번 있었습니다(뱃/뱱, 까/깔, 껐/꺼).
- 사장님께 파일을 올려 달라고 절대 부탁하지 않습니다. 깃허브 일은 모두 Claude가 합니다.
- 비밀값은 저장소에 없습니다. 깃허브 저장소 Secrets에 이름만 있습니다.
  - `ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`
  - `APPLE_TEAM_ID`, `ASC_ISSUER_ID`, `ASC_KEY_ID`, `ASC_KEY_P8`
  - `GOOGLE_SERVICES_JSON`, `GOOGLE_SERVICE_PLIST`, `PLAY_SERVICE_ACCOUNT_JSON`

  빌드 스크립트(ci/native-*.sh)가 실행될 때만 파일로 풉니다. 값을 보거나 어디에 적지 않습니다. 키스토어 · .jks · .p8은 절대 올리지 않습니다. 공공데이터(data.go.kr) API 키도 어디에도 적지 않습니다.
- 사용자 자료(Firestore의 실제 배 · 기록)는 건드리지 않습니다. 자동검사 계정이 실제 앱 어디에도 보이면 안 됩니다.
- 옛 웹 앱 index.html은 줄이지 않습니다.
- 중국 본토 · 홍콩 · 마카오는 배포하지 않습니다.
- 비용은 원화로 적습니다.
- 자동 번역은 하지 않습니다. 화면 말은 옛 앱 사전(I18N)을 그대로 씁니다.
- 실패가 나면 그때마다 무엇이 · 어디서 · 왜 실패했는지 사장님께 바로 말씀드립니다.
