#!/usr/bin/env bash
# ★ 2026-12-11 — 새 안드로이드 앱 스토어용 빌드(서명한 AAB). 자동 작업 파일(native-release.yml)이 부른다.
#   받는 값: VERSION(예 6.0) · GOOGLE_SERVICES_JSON · KS(열쇠 파일 base64) · KSPW · ALIAS · KEYPW
#   ★ 열쇠는 기계의 임시 폴더에만 풀고 끝나면 지운다. 저장소·로그에 남기지 않는다.
set -e
# ★ 2026-12-17 시험 #3 실패 — 아래에서 cd 한 뒤 $(dirname "$0")(=ci) 가 안 맞아 native-r8check.sh 를 못 찾았다. 처음에 절대 경로로 잡아 둔다
HERE="$(cd "$(dirname "$0")" && pwd)"
# ★ 2026-12-17 HANDOFF 13번 — 판 번호는 5.x 소수점 뒤만 (옛 앱 APP_VER 보다 커야 한다)
: "${VERSION:?판 번호가 없습니다}"
bash "$(dirname "$0")/native-version-check.sh" "$VERSION"
python3 "$(dirname "$0")/../scripts/check-names.py"
node "$(dirname "$0")/i18n-extract.js"
node "$(dirname "$0")/seeds-extract.js"   # 새 배 기본값(옛 앱 그대로)
node "$(dirname "$0")/legal-extract.js"     # 약관 · 개인정보 · 위치정보 약관(옛 앱 그대로)
node "$(dirname "$0")/dg-extract.js"      # 기본 도면 · 기본 칸 번호(옛 앱 그대로) — 스토어용에서 빠져 있었다
node "$(dirname "$0")/hc-extract.js"      # 조화상수 물때 계산기(옛 앱 그대로)
cd "$(dirname "$0")/../native/android"
: "${VERSION:?판 번호가 없습니다}"
MAJ=${VERSION%%.*}; MIN=${VERSION#*.}
export BAETNIL_VERSION_NAME="$VERSION"
export BAETNIL_VERSION_CODE=$((MAJ * 1000 + 10#$MIN))   # 옛 앱과 같은 셈 (6.00 → 6000, 6.01 → 6001)
printf '%s' "$GOOGLE_SERVICES_JSON" > /tmp/gs.raw
if head -c1 /tmp/gs.raw | grep -q '{'; then cp /tmp/gs.raw app/google-services.json; else base64 --decode /tmp/gs.raw > app/google-services.json; fi
KSF="$RUNNER_TEMP/release.jks"
printf '%s' "$KS" | base64 --decode > "$KSF"
export BAETNIL_KS="$KSF" BAETNIL_KSPW="$KSPW" BAETNIL_ALIAS="$ALIAS" BAETNIL_KEYPW="$KEYPW"
trap 'rm -f "$KSF" app/google-services.json /tmp/gs.raw' EXIT
# ★ 2026-12-17 HANDOFF 13번 — 「R8 켠 release 빌드의 전체 검사가 실패 0일 때만 올립니다」
#   ① 단위 검사(이 판의 AGP 는 단위 검사를 debug 에만 만든다 — 같은 코드다) ② R8 로 줄인 스토어용 release APK 를
#   에뮬레이터에서 실제로 돌려 보고(아래 탭 넷 · monkey) 앱이 하나라도 죽으면 여기서 멈춘다 → 구글 플레이에 올리는 단계가 돌지 않는다.
gradle --no-daemon :app:bundleRelease :app:assembleRelease :app:testDebugUnitTest
grep -h -o 'tests="[0-9]*" skipped="[0-9]*" failures="[0-9]*" errors="[0-9]*"' app/build/test-results/testDebugUnitTest/*.xml || true
if grep -h -o 'failures="[1-9][0-9]*"\|errors="[1-9][0-9]*"' app/build/test-results/testDebugUnitTest/*.xml >/dev/null 2>&1; then
  echo "::error::단위 검사에 실패가 있습니다 — 올리지 않습니다"; exit 1; fi
bash "$HERE/native-r8check.sh" "$PWD/app/build/outputs/apk/release/app-release.apk"
ls -la app/build/outputs/bundle/release/
echo "판 $BAETNIL_VERSION_NAME ($BAETNIL_VERSION_CODE)"
