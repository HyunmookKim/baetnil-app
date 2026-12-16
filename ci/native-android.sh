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
  shots)
    # ★ 2026-12-16 HANDOFF 12번 — 옛 앱 · 새 안드로이드 앱 화면을 세 테마로 찍어 기록 줄(SHOT 이름 base64)로 남긴다.
    #   검사용 디버그 빌드만 쓴다. 로그인하지 않는다(자동검사 계정 없음). 사진은 저장소에 올리지 않는다.
    gradle --no-daemon :app:assembleDebug
    APK=$PWD/app/build/outputs/apk/debug/app-debug.apk; OUT=/tmp/shots; mkdir -p $OUT
    (cd /tmp && npm i -q --no-save playwright-core@1.49.1 >/dev/null 2>&1)
    NODE_PATH=/tmp/node_modules node ../../ci/oldshot.js "$(command -v google-chrome)" $OUT || echo "옛 앱 찍기 실패"
    echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee /etc/udev/rules.d/99-kvm4all.rules >/dev/null
    sudo udevadm control --reload-rules; sudo udevadm trigger --name-match=kvm
    SDK=${ANDROID_HOME:-$ANDROID_SDK_ROOT}; SM=$SDK/cmdline-tools/latest/bin; ADB=$SDK/platform-tools/adb
    IMG="system-images;android-35;google_apis;x86_64"
    yes | $SM/sdkmanager --install emulator "$IMG" >/dev/null
    echo no | $SM/avdmanager create avd -n shot -k "$IMG" -d pixel_7 >/dev/null
    $SDK/emulator/emulator -avd shot -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect -no-snapshot >/tmp/emu.log 2>&1 &
    $ADB wait-for-device
    n=0; until [ "$($ADB shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; do sleep 5; n=$((n+1)); [ $n -gt 120 ] && { tail -n 30 /tmp/emu.log; exit 1; }; done
    $ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0
    $ADB install -r "$APK"
    for theme in sunset light black; do for scr in welcome home; do
      $ADB shell pm clear kr.baetnil.app >/dev/null
      for pm in POST_NOTIFICATIONS ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION ACTIVITY_RECOGNITION; do $ADB shell pm grant kr.baetnil.app android.permission.$pm 2>/dev/null || true; done
      W=false; [ $scr = home ] && W=true
      printf '<?xml version="1.0" encoding="utf-8" standalone="yes" ?>\n<map>\n<string name="bt_theme">%s</string>\n<boolean name="bt_welcome" value="%s" />\n<string name="bt_oldmoved">1</string>\n</map>\n' $theme $W > /tmp/b.xml
      $ADB push /tmp/b.xml /data/local/tmp/b.xml >/dev/null
      $ADB shell "run-as kr.baetnil.app sh -c 'mkdir -p shared_prefs && cp /data/local/tmp/b.xml shared_prefs/baetnil.xml'"
      $ADB shell am start -W -n kr.baetnil.app/.MainActivity >/dev/null
      sleep 15
      $ADB exec-out screencap -p > $OUT/and-$theme-$scr.png
      $ADB shell am force-stop kr.baetnil.app
      echo "찍음 $theme $scr"
    done; done
    $ADB logcat -d | grep -E "AndroidRuntime|FATAL" | head -n 40 || true
    command -v convert >/dev/null || sudo apt-get install -y -q imagemagick >/dev/null
    for f in $OUT/*.png; do convert "$f" -resize 450x -quality 72 /tmp/x.jpg; echo "SHOT $(basename "$f" .png) $(base64 -w0 /tmp/x.jpg)"; done
    $ADB emu kill || true ;;
  *) echo "모르는 일: $1"; exit 1 ;;
esac
rm -f app/google-services.json
