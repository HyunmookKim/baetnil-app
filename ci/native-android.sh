#!/usr/bin/env bash
# ★ 2026-12-11 — 새 안드로이드 앱(native/android) 빌드. 자동 작업 파일(native-build.yml)은 이것을 부르기만 한다.
#   받는 값: $1 = 할 일(build) · GOOGLE_SERVICES_JSON(있으면 파이어베이스가 붙은 빌드)
set -e
# ★ 2026-12-16 — 맨 먼저 이름 겹침 검사. 걸리면 빌드하지 않고 멈춘다 (2026-12-15 Json 겹침 같은 것)
bash "$(dirname "$0")/star-libs.sh"
grep '^androidx' "$(dirname "$0")/../scripts/kotlin-star-names.tsv" | sed 's/^/STARNAME\t/' || true   # 저장소 이름표에 옮겨 적을 수 있게 남긴다
python3 "$(dirname "$0")/../scripts/check-names.py"
node "$(dirname "$0")/i18n-extract.js"   # 화면 말 사전(옛 앱 그대로)
node "$(dirname "$0")/seeds-extract.js"   # 새 배 기본값(옛 앱 그대로)
node "$(dirname "$0")/legal-extract.js"     # 약관 · 개인정보 · 위치정보 약관(옛 앱 그대로)
node "$(dirname "$0")/dg-extract.js"      # 기본 도면 · 기본 칸 번호(옛 앱 그대로)
node "$(dirname "$0")/hc-extract.js"      # 조화상수 물때 계산기(옛 앱 그대로)
node "$(dirname "$0")/cc-extract.js"      # 나라 목록 · 나라 이름(옛 앱 CC_ALL · CC_NAME_SRC 그대로)
# ★ 2026-12-16 — 괄호 짝 · 화면 글자(옛 사전만) 검사. 푸시 전 훅(scripts/pre-push.sh)과 같은 검사를 여기서도 한 번 더
R="$(cd "$(dirname "$0")/.." && pwd)"
(cd "$R" && python3 scripts/brace-check.py $(git -C "$R" ls-files 'native/android/*.kt') && python3 scripts/i18n-check.py $(git -C "$R" ls-files 'native/android/*.kt'))
cd "$(dirname "$0")/../native/android"
if [ -n "$GOOGLE_SERVICES_JSON" ]; then
  printf '%s' "$GOOGLE_SERVICES_JSON" > /tmp/gs.raw
  if head -c1 /tmp/gs.raw | grep -q '{'; then cp /tmp/gs.raw app/google-services.json; else base64 --decode /tmp/gs.raw > app/google-services.json; fi
  echo "google-services.json 넣음"
fi
# ★ 2026-12-18 — e44b23c 빌드가 코드가 아니라 메이븐 저장소의 「429 Too Many Requests」(받기 횟수 제한)로 실패했다.
#   그런 때만 1분 쉬고 두 번까지 다시 한다. 코드 오류로 실패한 것은 다시 하지 않는다(로그에 429 가 없으면 바로 실패).
gradle_retry() {
  for n in 1 2 3; do
    if gradle --no-daemon "$@" 2>&1 | tee /tmp/gradle.log; [ "${PIPESTATUS[0]}" -eq 0 ]; then return 0; fi
    grep -qE "status code 429|Too Many Requests|Could not GET|Read timed out|Connection reset" /tmp/gradle.log || return 1
    [ $n -lt 3 ] && { echo "::warning::저장소 받기 제한(429 등) — 60초 뒤 다시 ($n/2)"; sleep 60; }
  done
  return 1
}
case "${1:-build}" in
  # ★ 2026-12-26 — 묶음을 main 에 올리기 전에 브랜치에서 진짜 컴파일만 먼저 (android-compile.yml).
  #   이 컨테이너에는 안드로이드 SDK 를 받을 수 없어(dl.google.com 막힘) pre-push 의 kotlinc 는 Compose 오류를 못 본다.
  compile) gradle_retry :app:compileDebugKotlin ;;
  build) gradle_retry :app:assembleDebug :app:testDebugUnitTest; ls -la app/build/outputs/apk/debug/
         grep -h -o 'tests="[0-9]*" skipped="[0-9]*" failures="[0-9]*" errors="[0-9]*"' app/build/test-results/testDebugUnitTest/*.xml || true ;;
  shots)
    # ★ 2026-12-16 HANDOFF 12번 — 옛 앱 · 새 안드로이드 앱 화면을 세 테마로 찍어 기록 줄(SHOT 이름 base64)로 남긴다.
    #   검사용 디버그 빌드만 쓴다. 로그인하지 않는다(자동검사 계정 없음). 사진은 저장소에 올리지 않는다.
    gradle --no-daemon :app:assembleDebug
    APK=$PWD/app/build/outputs/apk/debug/app-debug.apk; OUT=/tmp/shots; mkdir -p $OUT
    (cd /tmp && npm i -q --no-save playwright-core@1.49.1 >/dev/null 2>&1)
    sudo apt-get install -y -q fonts-noto-cjk >/dev/null 2>&1 || true   # ★ #76 — 한글 글꼴이 없어 옛 앱 글자가 네모로 나옴
    NODE_PATH=/tmp/node_modules node ../../ci/oldshot.js "$(command -v google-chrome)" $OUT || echo "옛 앱 찍기 실패"
    command -v convert >/dev/null || sudo apt-get install -y -q imagemagick >/dev/null
    shot() { for f in "$@"; do convert "$f" -resize 450x -quality 72 /tmp/x.jpg; echo "SHOT $(basename "$f" .png) $(base64 -w0 /tmp/x.jpg)"; done; }
    shot $OUT/old-*.png   # ★ 에뮬레이터가 안 떠도 옛 앱 사진은 남게 바로 찍어 둔다
    echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee /etc/udev/rules.d/99-kvm4all.rules >/dev/null
    sudo udevadm control --reload-rules; sudo udevadm trigger --name-match=kvm; ls -l /dev/kvm || true
    SDK=${ANDROID_HOME:-$ANDROID_SDK_ROOT}; SM=$SDK/cmdline-tools/latest/bin; ADB=$SDK/platform-tools/adb
    IMG="system-images;android-35;google_apis;x86_64"
    yes | $SM/sdkmanager --install emulator "$IMG" >/dev/null
    export ANDROID_AVD_HOME=$HOME/.android/avd; mkdir -p $ANDROID_AVD_HOME   # ★ #76 — avdmanager 와 에뮬레이터가 다른 곳을 봐 「Unknown AVD name」
    echo no | $SM/avdmanager create avd -n shot -k "$IMG" -d pixel_7 2>&1 | tail -n 3
    $SM/avdmanager list avd | grep -E "Name|Error" || true
    $SDK/emulator/emulator -accel-check 2>&1 | tail -n 3
    $SDK/emulator/emulator -avd shot -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect -no-snapshot >/tmp/emu.log 2>&1 &
    # ★ 2026-12-16 #75 — 에뮬레이터가 안 뜨면 wait-for-device 가 끝없이 기다려 60분에 취소됐다. 5분 넘으면 기록을 찍고 멈춘다.
    timeout 300 $ADB wait-for-device || { echo "에뮬레이터가 5분 안에 안 떴습니다"; tail -n 40 /tmp/emu.log; exit 1; }
    n=0; until [ "$($ADB shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; do sleep 5; n=$((n+1)); [ $n -gt 120 ] && { tail -n 30 /tmp/emu.log; exit 1; }; done
    $ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0
    $ADB install -r "$APK"
    # 아래 탭 자리 — 화면 폭을 넷으로 나눈 가운데, 높이는 아래에서 (제스처 줄 24dp + 탭 줄 40dp)
    read SW SH < <($ADB shell wm size | tail -n1 | sed 's/.*: //; s/x/ /' | tr -d '\r'); DEN=$($ADB shell wm density | tail -n1 | sed 's/.*: //' | tr -d '\r')
    TY=$(( SH - (64 * DEN / 160) ))
    for theme in sunset light black; do for scr in welcome home boat others community menu; do
      $ADB shell pm clear kr.baetnil.app >/dev/null
      for pm in POST_NOTIFICATIONS ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION ACTIVITY_RECOGNITION; do $ADB shell pm grant kr.baetnil.app android.permission.$pm 2>/dev/null || true; done
      $ADB shell cmd locale set-app-locales kr.baetnil.app --locales ko-KR >/dev/null 2>&1 || true   # ★ 옛 앱과 같은 한국어로 찍는다
      W=true; [ $scr = welcome ] && W=false
      printf '<?xml version="1.0" encoding="utf-8" standalone="yes" ?>\n<map>\n<string name="bt_theme">%s</string>\n<boolean name="bt_welcome" value="%s" />\n<string name="bt_oldmoved">1</string>\n</map>\n' $theme $W > /tmp/b.xml
      $ADB push /tmp/b.xml /data/local/tmp/b.xml >/dev/null
      $ADB shell "run-as kr.baetnil.app sh -c 'mkdir -p shared_prefs && cp /data/local/tmp/b.xml shared_prefs/baetnil.xml'"
      $ADB shell am start -W -n kr.baetnil.app/.MainActivity >/dev/null
      sleep 15
      case $scr in boat) TX=3;; others) TX=5;; community) TX=7;; *) TX=0;; esac
      [ $TX -gt 0 ] && { $ADB shell input tap $(( SW * TX / 8 )) $TY; sleep 5; }
      # ☰ 메뉴: 화면 구조에서 「메뉴」 단추 자리를 찾아 누른다(옛 openDrawer 와 대조)
      if [ $scr = menu ]; then
        $ADB shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; $ADB pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
        B=$(grep -oE 'content-desc="메뉴"[^>]*bounds="\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]"' /tmp/ui.xml | grep -oE '\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]' | head -1)
        [ -z "$B" ] && B=$(grep -oE 'bounds="\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]"[^>]*content-desc="메뉴"' /tmp/ui.xml | grep -oE '\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]' | head -1)
        if [ -n "$B" ]; then set -- $(echo "$B" | tr -c '0-9' ' '); $ADB shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); sleep 5; else echo "메뉴 단추를 못 찾음"; fi
      fi
      $ADB exec-out screencap -p > $OUT/and-$theme-$scr.png
      $ADB shell am force-stop kr.baetnil.app
      echo "찍음 $theme $scr"
    done; done
    $ADB logcat -d | grep -E "AndroidRuntime|FATAL" | head -n 40 || true
    shot $OUT/and-*.png
    $ADB emu kill || true ;;
  *) echo "모르는 일: $1"; exit 1 ;;
esac
rm -f app/google-services.json
