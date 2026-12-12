#!/usr/bin/env bash
# ★ 2026-12-11 — 새 안드로이드 앱(native/android) 빌드. 자동 작업 파일(native-build.yml)은 이것을 부르기만 한다.
#   받는 값: $1 = 할 일(build) · GOOGLE_SERVICES_JSON(있으면 파이어베이스가 붙은 빌드)
set -e
node "$(dirname "$0")/i18n-extract.js"   # 화면 말 사전(옛 앱 그대로)
node "$(dirname "$0")/seeds-extract.js"   # 새 배 기본값(옛 앱 그대로)
node "$(dirname "$0")/dg-extract.js"      # 기본 도면 · 기본 칸 번호(옛 앱 그대로)
cd "$(dirname "$0")/../native/android"
if [ -n "$GOOGLE_SERVICES_JSON" ]; then
  printf '%s' "$GOOGLE_SERVICES_JSON" > /tmp/gs.raw
  if head -c1 /tmp/gs.raw | grep -q '{'; then cp /tmp/gs.raw app/google-services.json; else base64 --decode /tmp/gs.raw > app/google-services.json; fi
  echo "google-services.json 넣음"
fi
case "${1:-build}" in
  build) gradle --no-daemon :app:assembleDebug :app:testDebugUnitTest; ls -la app/build/outputs/apk/debug/
         grep -h -o 'tests="[0-9]*" skipped="[0-9]*" failures="[0-9]*" errors="[0-9]*"' app/build/test-results/testDebugUnitTest/*.xml || true ;;
  *) echo "모르는 일: $1"; exit 1 ;;
esac
rm -f app/google-services.json
