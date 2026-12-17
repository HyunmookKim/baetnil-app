#!/usr/bin/env bash
# ★ 2026-12-17 HANDOFF 13번 — R8 로 줄인 release APK 를 에뮬레이터에서 실제로 돌려 본다. 하나라도 죽으면 실패(종료 1).
#   R8 은 「안 쓰는 것 같은」 코드를 지운다. 리플렉션 · 직렬화로만 부르는 것이 지워지면 디버그 빌드는 멀쩡하고
#   스토어용만 켜자마자(또는 그 화면에 들어가자마자) 죽는다. 그래서 스토어에 올리기 전에 이것으로 막는다.
#   ① 켜기 ② 아래 탭 넷을 차례로 누르기 ③ monkey(정해 둔 씨앗으로 같은 순서) 1500번 누르기 — 로그인하지 않는다(자동검사 계정 없음).
#   받는 값: $1 = release APK 경로
set -e
APK="$1"; [ -f "$APK" ] || { echo "::error::release APK 가 없습니다: $APK"; exit 1; }
echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee /etc/udev/rules.d/99-kvm4all.rules >/dev/null
sudo udevadm control --reload-rules; sudo udevadm trigger --name-match=kvm
SDK=${ANDROID_HOME:-$ANDROID_SDK_ROOT}; SM=$SDK/cmdline-tools/latest/bin; ADB=$SDK/platform-tools/adb
IMG="system-images;android-35;google_apis;x86_64"
yes | $SM/sdkmanager --install emulator "$IMG" >/dev/null
export ANDROID_AVD_HOME=$HOME/.android/avd; mkdir -p $ANDROID_AVD_HOME
echo no | $SM/avdmanager create avd -n r8 -k "$IMG" -d pixel_7 2>&1 | tail -n 3
$SDK/emulator/emulator -avd r8 -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect -no-snapshot >/tmp/emu.log 2>&1 &
timeout 300 $ADB wait-for-device || { echo "::error::에뮬레이터가 5분 안에 안 떴습니다"; tail -n 40 /tmp/emu.log; exit 1; }
n=0; until [ "$($ADB shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; do sleep 5; n=$((n+1)); [ $n -gt 120 ] && { echo "::error::에뮬레이터가 다 켜지지 않았습니다"; exit 1; }; done
$ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0
$ADB install -r "$APK"
for pm in POST_NOTIFICATIONS ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION ACTIVITY_RECOGNITION; do $ADB shell pm grant kr.baetnil.app android.permission.$pm 2>/dev/null || true; done
$ADB logcat -c
$ADB shell am start -W -n kr.baetnil.app/.MainActivity >/dev/null
sleep 15
read SW SH < <($ADB shell wm size | tail -n1 | sed 's/.*: //; s/x/ /' | tr -d '\r'); DEN=$($ADB shell wm density | tail -n1 | sed 's/.*: //' | tr -d '\r')
TY=$(( SH - (64 * DEN / 160) ))
for TX in 1 3 5 7; do $ADB shell input tap $(( SW * TX / 8 )) $TY; sleep 4; done
set +e
$ADB shell monkey -p kr.baetnil.app -s 20261217 --throttle 250 --pct-syskeys 0 --ignore-security-exceptions -v 1500 > /tmp/monkey.log 2>&1
set -e
tail -n 5 /tmp/monkey.log
$ADB logcat -d > /tmp/logcat.txt
# AndroidRuntime 은 죽은 앱을 「Process: kr.baetnil.app」 으로 적는다 — 에뮬레이터의 다른 앱이 죽은 것은 세지 않는다
if grep -q "// CRASH: kr.baetnil.app" /tmp/monkey.log || grep -q "AndroidRuntime.*Process: kr.baetnil.app" /tmp/logcat.txt; then
  echo "::error::R8 release 빌드가 에뮬레이터에서 죽었습니다 — 스토어에 올리지 않습니다"
  grep -A 30 "FATAL EXCEPTION" /tmp/logcat.txt | head -n 80
  grep -A 20 "// CRASH" /tmp/monkey.log | head -n 40
  exit 1
fi
echo "R8 release 빌드 검사: 죽은 곳 0"
$ADB emu kill >/dev/null 2>&1 || true
