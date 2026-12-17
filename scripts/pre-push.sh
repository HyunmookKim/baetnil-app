#!/usr/bin/env bash
# 푸시 전 검사. 하나라도 걸리면 종료 1 → git 이 푸시를 하지 않습니다.
# 설치: ln -sf ../../scripts/pre-push.sh .git/hooks/pre-push
# (git 이 pre-push 훅으로 부를 때와 손으로 부를 때 둘 다 같습니다.)
set -u
cd "$(git rev-parse --show-toplevel)" || exit 1
fail=0
step() { echo "── $1"; }
bad()  { echo "✗ 실패: $1"; fail=1; }

# 0) 사전(en.json)은 빌드 때 만들어지므로, 없거나 옛 앱보다 오래됐으면 새로 만듭니다.
EN=native/android/app/src/main/assets/i18n/en.json
if [ ! -f "$EN" ] || [ www/index.html -nt "$EN" ]; then
  step "화면 말 사전 만들기"
  node ci/i18n-extract.js >/dev/null || bad "i18n-extract.js"
fi

KT=$(git ls-files 'native/android/*.kt')
SW=$(git ls-files 'native/ios/*.swift')

step "이름 겹침 · @MainActor · return@ 꼬리표 (check-names.py)"
out=$(python3 scripts/check-names.py 2>&1); echo "$out" | tail -3
echo "$out" | grep -q "실패 0" || bad "check-names.py"
out=$(python3 scripts/check-names.py --swift 2>&1); echo "$out" | tail -3
echo "$out" | grep -q "실패 0" || bad "check-names.py --swift"

step "iOS 16 에 없는 Text 쓰임 (swift-api-check.py)"
python3 scripts/swift-api-check.py $SW || bad "swift-api-check.py"

step "괄호 짝 (brace-check.py)"
python3 scripts/brace-check.py $KT $SW || bad "brace-check.py"

step "화면 글자는 옛 사전에서만 (i18n-check.py)"
python3 scripts/i18n-check.py $KT $SW || bad "i18n-check.py"

# 4) 코틀린 컴파일러가 있으면 문법 · 겹침 · 꼬리표 오류를 미리 봅니다.
T=${KOTLINC_TOOLS:-/home/claude/tools}
if [ -x "$T/kotlinc/bin/kotlinc" ]; then
  step "코틀린 컴파일 오류 (kotlinc)"
  D=$(mktemp -d); L=$(mktemp)
  A=native/android/app/src/main/java/kr/baetnil/app
  timeout 580 "$T/kotlinc/bin/kotlinc" $A/ui/*.kt $A/*.kt $A/data/*.kt \
    -cp "$T/kotlinx-coroutines-core-jvm-1.9.0.jar:$T/kotlinx-serialization-core-jvm-1.7.3.jar:$T/kotlinx-serialization-json-jvm-1.7.3.jar" \
    -d "$D" >"$L" 2>&1
  hits=$(grep -iE "syntax|expecting|unexpected|unclosed|redeclaration|conflicting|ambiguity|unresolved label|no parameter with name" "$L" \
         | grep -v "component[12]()' is ambiguous")
  if [ -n "$hits" ]; then echo "$hits" | head -20; bad "kotlinc"; fi
  # ★ 2026-12-18 — 기다림이 드는 함수(suspend)를 보통 블록(알림 단추 등)에서 부른 실수 (272c661 빌드 실패).
  #   여기 검사는 Compose 가 없어서 LaunchedEffect 안의 것도 걸린다 — 이미 있던 것은 scripts/suspend-allow.tsv 에
  #   「파일 · 함수」 짝으로 적어 두고, 거기 없는 새 것만 실패로 친다.
  sus=$(grep -iE "suspension functions can only be called|should be called only from a coroutine" "$L" \
        | sed -E "s#^.*/([^/]+\.kt):[0-9]+:[0-9]+: error: (suspend function '([^']*)'|([Ss]uspension functions can only be called within coroutine body)).*#\1\t\3\4#" | sort -u)
  if [ -n "$sus" ]; then
    new=$(printf '%s\n' "$sus" | grep -vxF -f scripts/suspend-allow.tsv || true)
    if [ -n "$new" ]; then echo "새로 생긴 suspend 부름 (코루틴 밖):"; echo "$new" | head -20; bad "kotlinc suspend"; fi
  fi
  rm -rf "$D" "$L"
else
  echo "(kotlinc 없음 — 이 검사는 건너뜀)"
fi

if [ $fail -ne 0 ]; then echo "푸시 막음: 위 검사가 실패했습니다."; exit 1; fi
echo "검사 모두 통과"
