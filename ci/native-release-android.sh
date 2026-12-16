#!/usr/bin/env bash
# ★ 2026-12-11 — 새 안드로이드 앱 스토어용 빌드(서명한 AAB). 자동 작업 파일(native-release.yml)이 부른다.
#   받는 값: VERSION(예 6.0) · GOOGLE_SERVICES_JSON · KS(열쇠 파일 base64) · KSPW · ALIAS · KEYPW
#   ★ 열쇠는 기계의 임시 폴더에만 풀고 끝나면 지운다. 저장소·로그에 남기지 않는다.
set -e
node "$(dirname "$0")/i18n-extract.js"
node "$(dirname "$0")/seeds-extract.js"   # 새 배 기본값(옛 앱 그대로)
node "$(dirname "$0")/legal-extract.js"     # 약관 · 개인정보 · 위치정보 약관(옛 앱 그대로)
node "$(dirname "$0")/dg-extract.js"      # 기본 도면 · 기본 칸 번호(옛 앱 그대로) — 스토어용에서 빠져 있었다
cd "$(dirname "$0")/../native/android"
: "${VERSION:?판 번호가 없습니다}"
MAJ=${VERSION%%.*}; MIN=${VERSION#*.}
export BAETNIL_VERSION_NAME="$VERSION"
export BAETNIL_VERSION_CODE=$((MAJ * 1000 + 10#$MIN))   # 옛 앱과 같은 셈 (5.65 → 5065, 6.0 → 6000)
printf '%s' "$GOOGLE_SERVICES_JSON" > /tmp/gs.raw
if head -c1 /tmp/gs.raw | grep -q '{'; then cp /tmp/gs.raw app/google-services.json; else base64 --decode /tmp/gs.raw > app/google-services.json; fi
KSF="$RUNNER_TEMP/release.jks"
printf '%s' "$KS" | base64 --decode > "$KSF"
export BAETNIL_KS="$KSF" BAETNIL_KSPW="$KSPW" BAETNIL_ALIAS="$ALIAS" BAETNIL_KEYPW="$KEYPW"
trap 'rm -f "$KSF" app/google-services.json /tmp/gs.raw' EXIT
gradle --no-daemon :app:bundleRelease
ls -la app/build/outputs/bundle/release/
echo "판 $BAETNIL_VERSION_NAME ($BAETNIL_VERSION_CODE)"
