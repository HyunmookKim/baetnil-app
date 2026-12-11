#!/usr/bin/env bash
# ★ 2026-12-11 — 새 아이폰 앱 스토어용 빌드·테스트플라이트 올리기. 자동 작업 파일(native-release.yml)이 부른다.
#   받는 값: VERSION · UPLOAD · GOOGLE_SERVICE_PLIST · ASC_KEY_P8 · ASC_KEY_ID · ASC_KEY_ID_PLAIN · ASC_ISSUER_ID · APPLE_TEAM_ID
#   ★ 서명은 옛 앱(ios-release.yml)과 같은 배포 인증서(certs/ 보관함)를 쓴다.
#   ★ 새 아이폰 앱이 스토어에 낼 만큼 되면 옛 앱의 서명·올리기 단계를 여기로 옮긴다. 그 전에는 잘못 올라가지 않게 멈춘다.
set -e
echo "새 아이폰 앱은 아직 스토어용 빌드를 만들 단계가 아닙니다 — 기능을 다 옮긴 뒤에 채웁니다."
exit 1
