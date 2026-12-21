#!/usr/bin/env bash
# ★ 2026-12-11 — 새 아이폰 앱(native/ios) 빌드 (맥). 자동 작업 파일(native-build.yml)은 이것을 부르기만 한다.
#   받는 값: $1 = 할 일(build) · GOOGLE_SERVICE_PLIST(있으면 파이어베이스가 붙은 빌드)
set -e
# ★ 2026-12-16 — 맨 먼저 이름 겹침 검사(아이폰 몫). 걸리면 빌드하지 않고 멈춘다
python3 "$(dirname "$0")/../scripts/check-names.py" --swift
node "$(dirname "$0")/i18n-extract.js"   # 화면 말 사전(옛 앱 그대로)
node "$(dirname "$0")/seeds-extract.js"   # 새 배 기본값(옛 앱 그대로)
node "$(dirname "$0")/legal-extract.js"     # 약관 · 개인정보 · 위치정보 약관(옛 앱 그대로)
node "$(dirname "$0")/dg-extract.js"      # 기본 도면 · 기본 칸 번호(옛 앱 그대로)
node "$(dirname "$0")/hc-extract.js"      # 조화상수 물때 계산기(옛 앱 그대로)
node "$(dirname "$0")/cc-extract.js"      # 나라 목록 · 나라 이름(옛 앱 CC_ALL · CC_NAME_SRC 그대로)
# ★ 2026-12-16 — 괄호 짝 · 화면 글자(옛 사전만) 검사. 푸시 전 훅(scripts/pre-push.sh)과 같은 검사를 여기서도 한 번 더
R="$(cd "$(dirname "$0")/.." && pwd)"
(cd "$R" && python3 scripts/brace-check.py $(git -C "$R" ls-files 'native/ios/*.swift') && python3 scripts/swift-api-check.py $(git -C "$R" ls-files 'native/ios/*.swift') && python3 scripts/i18n-check.py $(git -C "$R" ls-files 'native/ios/*.swift'))
cd "$(dirname "$0")/../native/ios"
command -v xcodegen >/dev/null || brew install xcodegen
if [ -n "$GOOGLE_SERVICE_PLIST" ]; then
  printf '%s' "$GOOGLE_SERVICE_PLIST" > /tmp/gs.raw
  if head -c5 /tmp/gs.raw | grep -q '<'; then cp /tmp/gs.raw Baetnil/GoogleService-Info.plist; else base64 --decode -i /tmp/gs.raw -o Baetnil/GoogleService-Info.plist; fi
  echo "GoogleService-Info.plist 넣음"
  REV=$(/usr/libexec/PlistBuddy -c "Print :REVERSED_CLIENT_ID" Baetnil/GoogleService-Info.plist 2>/dev/null || true)
fi
export REV
xcodegen generate
case "${1:-build}" in
  build)
    set +e
    # 검사까지 돌린다 — 깔려 있는 아이폰 시뮬레이터 하나를 고른다(이름은 맥 기계마다 다르다)
    SIM=$(xcrun simctl list devices available | grep -E "^\s+iPhone" | head -n 1 | grep -oE "[0-9A-F-]{36}")
    echo "시뮬레이터: $SIM"
    xcodebuild -project Baetnil.xcodeproj -scheme Baetnil -configuration Debug \
      -destination "id=$SIM" CODE_SIGNING_ALLOWED=NO REVERSED_CLIENT_ID="${REV:-com.googleusercontent.apps.none}" test > build.log 2>&1
    rc=$?
    grep -E "Test Suite .* (passed|failed)|Executed [0-9]+ test" build.log | tail -n 5
    tail -n 60 build.log
    if [ $rc -ne 0 ]; then echo "==== 오류 줄 ===="; grep -E "error:|\*\* BUILD FAILED" build.log | head -n 60; fi
    # ★ 2026-12-17 — 스토어용 Release(기기) 빌드도 서명 없이 한 번 만든다.
    #   까닭: Swift 6 데이터 경합 검사는 Release 에서만 걸리는 것이 있다(Wx.swift 116줄, 스토어 올리기에서야 드러남). 같은 실수를 평소 빌드에서 막는다.
    if [ $rc -eq 0 ]; then
      xcodebuild -project Baetnil.xcodeproj -scheme Baetnil -configuration Release -destination 'generic/platform=iOS' \
        CODE_SIGNING_ALLOWED=NO REVERSED_CLIENT_ID="${REV:-com.googleusercontent.apps.none}" build > release.log 2>&1
      rc=$?
      if [ $rc -ne 0 ]; then echo "==== Release 빌드 오류 줄 ===="; grep -E "error:|\*\* BUILD FAILED" release.log | head -n 60; else echo "Release 빌드: 통과"; fi
    fi
    rm -f Baetnil/GoogleService-Info.plist
    exit $rc ;;
  shots)
    # ★ 2026-12-16 HANDOFF 12번 — 새 아이폰 앱 화면을 세 테마로 시뮬레이터에서 찍어 기록 줄(SHOT 이름 base64)로 남긴다.
    #   로그인하지 않는다(자동검사 계정 없음). 설정은 실행 인자(-bt_theme 등 = 옛 앱 열쇠 이름)로만 준다. 사진은 저장소에 올리지 않는다.
    set +e
    SIM=$(xcrun simctl list devices available | grep -E "^\s+iPhone" | head -n 1 | grep -oE "[0-9A-F-]{36}")
    xcodebuild -project Baetnil.xcodeproj -scheme Baetnil -configuration Debug -destination "id=$SIM" -derivedDataPath /tmp/dd \
      CODE_SIGNING_ALLOWED=NO REVERSED_CLIENT_ID="${REV:-com.googleusercontent.apps.none}" build > build.log 2>&1 \
      || { grep -E "error:|BUILD FAILED" build.log | head -n 40; rm -f Baetnil/GoogleService-Info.plist; exit 1; }
    rm -f Baetnil/GoogleService-Info.plist
    APP=$(ls -d /tmp/dd/Build/Products/Debug-iphonesimulator/*.app | head -n 1)
    BID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")
    xcrun simctl boot "$SIM"; xcrun simctl bootstatus "$SIM" -b >/dev/null
    xcrun simctl install "$SIM" "$APP"
    xcrun simctl privacy "$SIM" grant all "$BID"
    xcrun simctl spawn "$SIM" defaults write -g AppleLanguages -array ko; xcrun simctl spawn "$SIM" defaults write -g AppleLocale ko_KR   # ★ 옛 앱과 같은 한국어로 찍는다
    OUT=/tmp/shots; mkdir -p $OUT
    for theme in sunset light black; do for scr in welcome home boat others community menu; do
      xcrun simctl terminate "$SIM" "$BID" 2>/dev/null
      W=YES; [ $scr = welcome ] && W=NO
      xcrun simctl launch "$SIM" "$BID" -AppleLanguages "(ko)" -AppleLocale ko_KR -bt_theme $theme -bt_welcome $W -bt_oldmoved 1 -bt_shot_tab $scr -bt_shot_open $scr >/dev/null
      sleep 15
      xcrun simctl io "$SIM" screenshot $OUT/ios-$theme-$scr.png >/dev/null 2>&1
      echo "찍음 $theme $scr"
    done; done
    for f in $OUT/*.png; do sips -s format jpeg -s formatOptions 72 --resampleWidth 450 "$f" --out /tmp/x.jpg >/dev/null; echo "SHOT $(basename "$f" .png) $(base64 -i /tmp/x.jpg | tr -d '\n')"; done
    xcrun simctl shutdown "$SIM"
    exit 0 ;;
  *) echo "모르는 일: $1"; exit 1 ;;
esac
