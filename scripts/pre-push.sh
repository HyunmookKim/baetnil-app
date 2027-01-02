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

step "새 앱 스토어 올리기 막음 · 6.NN 판 번호 (release-guard-check.sh)"
bash scripts/release-guard-check.sh || bad "release-guard-check.sh"

step "이름 겹침 · @MainActor · return@ 꼬리표 (check-names.py)"
out=$(python3 scripts/check-names.py 2>&1); echo "$out" | tail -3
echo "$out" | grep -q "실패 0" || bad "check-names.py"
out=$(python3 scripts/check-names.py --swift 2>&1); echo "$out" | tail -3
echo "$out" | grep -q "실패 0" || bad "check-names.py --swift"
step "코틀린 위임 속성(by)을 if (x != null) 뒤에 그대로 넘김 (kt-delegated-smartcast.py)"
out=$(python3 scripts/kt-delegated-smartcast.py 2>&1); echo "$out" | tail -4
echo "$out" | grep -q "실패 0" || bad "kt-delegated-smartcast.py"

step "iOS 16 에 없는 Text 쓰임 (swift-api-check.py)"
python3 scripts/swift-api-check.py $SW || bad "swift-api-check.py"

step "스위프트 지역 var 를 db.q 블록 안에서 씀 (swift-captured-var-check.py)"
python3 scripts/swift-captured-var-check.py $SW | tail -3 || true
python3 scripts/swift-captured-var-check.py $SW >/dev/null || bad "swift-captured-var-check.py"
step "스위프트 async 함수 안에서 await 없이 db.q (swift-async-db-check.py)"
python3 scripts/swift-async-db-check.py $SW | tail -3 || true
python3 scripts/swift-async-db-check.py $SW >/dev/null || bad "swift-async-db-check.py"
step "스위프트 nonisolated 함수가 @MainActor 클래스의 static 을 씀 (swift-nonisolated-check.py)"
python3 scripts/swift-nonisolated-check.py $SW | tail -3 || true
python3 scripts/swift-nonisolated-check.py $SW >/dev/null || bad "swift-nonisolated-check.py"

step "괄호 짝 (brace-check.py)"
python3 scripts/brace-check.py $KT $SW || bad "brace-check.py"

step "화면 글자는 옛 사전에서만 (i18n-check.py)"
python3 scripts/i18n-check.py $KT $SW || bad "i18n-check.py"

# ★ 2026-12-18 — 한 줄에 글자 잇기(+)·??·삼항(? :)을 많이 섞으면 스위프트가 「unable to type-check … in reasonable time」으로
#   빌드를 실패시킨다 (084b1ab StowMove.swift:385, 느린 맥에서만). 그런 줄은 let 으로 나누어 쓴다.
#   이미 빌드가 통과한 줄은 scripts/swift-typecheck-allow.txt 에 (앞 공백 뺀 그대로) 적어 둔다.
# ★ 2026-12-20 — ?? 가 없어도 걸린다 (c4167aa BridgeView.swift:158 — + 다섯 개 · 삼항 하나). 그래서 ?? 조건을 뺐다.
step "스위프트 if 문 뒤에 붙인 꾸밈 (.sheet 등)"
ifm=$(awk 'FNR==1{prev=""} { l=$0; if (l ~ /^[ \t]*\/\//) next; if (l ~ /^[ \t]*\.[a-zA-Z]/ && prev ~ /^[ \t]*\}?[ \t]*(if|else)[ \t].*\}[ \t]*$/) print FILENAME":"FNR": "l; prev=l }' $SW)
if [ -n "$ifm" ]; then echo "$ifm" | head -10; bad "if 문 뒤 꾸밈 — 꾸밈을 앞 줄의 뷰에 붙이기"; fi
step "스위프트 긴 글자 잇기 (type-check 시간 초과)"
tc=$(awk '!/^[ \t]*\/\//{ p=gsub(/ \+ /,"&"); q=gsub(/\?\?/,"&"); t=gsub(/ \? /,"&"); i=gsub(/\\\(/,"&"); if((p>=4 && t>=1) || (p>=3 && t>=1 && i>=1)){ l=$0; sub(/^[ \t]+/,"",l); print FILENAME":"FNR"\t"l } }' $SW \
     | awk -F'\t' 'NR==FNR{a[$0]=1;next} !($2 in a){print $1": "$2}' scripts/swift-typecheck-allow.txt -)
if [ -n "$tc" ]; then echo "$tc" | head -10; bad "스위프트 긴 글자 잇기 — let 으로 나누기"; fi

step "스위프트 한 파일 안 같은 func 두 번 (swift-dup-func-check.py)"
out=$(python3 scripts/swift-dup-func-check.py 2>&1); echo "$out" | tail -3
echo "$out" | grep -q "실패 0" || bad "swift-dup-func-check.py"

# ★ 2027-01-02 — Text( … fontFeatureSettings = …) 는 없는 이름이라 컴파일이 깨졌다 (568e317 Recs.kt RecDate). TextStyle( 안에만 쓴다.
step "코틀린 Text 에 fontFeatureSettings 바로 넘김"
ff=$(grep -rn 'fontFeatureSettings *=' native/android --include=*.kt | grep 'Text(' | grep -v 'TextStyle(' || true)
if [ -n "$ff" ]; then echo "$ff" | head -5; bad "fontFeatureSettings 는 style = TextStyle(…) 안에"; fi

step "코틀린 Compose 이름 import 빠짐 · 꼬리표 두 번 (kt-compose-import-check.py)"
out=$(python3 scripts/kt-compose-import-check.py 2>&1); echo "$out" | tail -3
echo "$out" | grep -q "실패 0" || bad "kt-compose-import-check.py"

step "스위프트 some View 몸통에 let 이 있는데 return 없음 (swift-opaque-return-check.py)"
out=$(python3 scripts/swift-opaque-return-check.py 2>&1); echo "$out" | tail -3
echo "$out" | grep -q "실패 0" || bad "swift-opaque-return-check.py"

# ★ 2026-12-24 — 손가락 입력 함수(PointerInputScope 의 확장 함수)를 꾸러미 이름째로 부른 실수 (42f8272 StowPlan.kt detectTapGestures).
#   확장 함수는 「androidx.….detectTapGestures(」 처럼 부를 수 없다 — import 하고 이름만 쓴다. 여기 kotlinc 는 Compose 가 없어 못 잡는다.
step "코틀린 확장 함수를 꾸러미 이름째로 부름 (detectTapGestures 등)"
qx=$(grep -nE "androidx\.compose\.[a-z0-9_.]+\.(detect[A-Za-z]*Gestures|awaitEachGesture|awaitFirstDown|awaitPointerEvent|forEachGesture)\(" native/android/app/src/main/java/kr/baetnil/app/*.kt native/android/app/src/main/java/kr/baetnil/app/*/*.kt || true)
if [ -n "$qx" ]; then echo "$qx" | head -10; bad "확장 함수는 import 하고 이름만 쓰기"; fi

# ★ 2026-12-24 — 줄 끝 설명(//)을 단추와 그 꼬리 { Text(…) } 사이에 끼워 넣어 꼬리 블록이 설명이 된 실수 (14e5078 PubUi.kt:174 「No value passed for parameter 'content'」).
#   여기 kotlinc 는 Compose 가 없어 못 잡는다. 설명 안에 「{ Text(」 · 「{ Icon(」 가 있으면 실패.
step "줄 끝 설명 안에 꼬리 블록이 들어감 (// … { Text( )"
cm=$(grep -nE "\)\s*//[^\"]*\{ *(Text|Icon|Image|Label)\(" native/android/app/src/main/java/kr/baetnil/app/*.kt native/android/app/src/main/java/kr/baetnil/app/*/*.kt native/ios/Baetnil/*.swift || true)
if [ -n "$cm" ]; then echo "$cm" | head -10; bad "설명(//)은 꼬리 블록 뒤에"; fi

# ★ 2026-12-28 — 색 함수의 테마 인자를 세 갈래(? :) 괄호 안에 넣은 실수 (a500233 Shell.swift:731
#   「OldColor.of(c ? A : (on ? B : C, look))」 → 「static method 'of' expects 2 separate arguments」). 맥이 없어 여기서 못 잡는다.
step "색 함수 테마 인자가 세 갈래 괄호 안에 들어감 (OldColor.of(… ? A : B, look))"
oc=$(grep -nE "[?:] *\\([^()]*\\? *0x[0-9A-Fa-f]{6} *: *0x[0-9A-Fa-f]{6}, *(look|Store\\.shared\\.theme|st\\.theme|theme)\\)" native/android/app/src/main/java/kr/baetnil/app/*/*.kt native/ios/Baetnil/*.swift || true)
if [ -n "$oc" ]; then echo "$oc" | head -10; bad "테마 인자는 세 갈래 괄호 밖에"; fi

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
  # ★ 2026-12-18 — 다른 꾸러미(package)에 있는 우리 이름을 import 없이 쓴 실수 (084b1ab PlanNoti.kt 의 Auth).
  #   여기 검사는 안드로이드 · Compose 가 없어 「Unresolved reference」가 많이 나오므로,
  #   우리 소스에서 맨 위에 선언한 object 이름(Auth · Store · Say …)을 못 찾은 것만 실패로 친다.
  own=$(grep -hoE "^(private |internal )?object +[A-Za-z_][A-Za-z0-9_]*" $A/*.kt $A/ui/*.kt $A/data/*.kt | awk '{print $NF}' | sort -u)
  unr=$(grep -oE "[^/ ]+\.kt:[0-9]+:[0-9]+: error: [Uu]nresolved reference[: ]+'?[A-Za-z_][A-Za-z0-9_]*" "$L" \
        | sed -E "s/error: [Uu]nresolved reference[: ]+'?/\t/" | sort -u)
  miss=$(printf '%s\n' "$unr" | awk -F'\t' 'NR==FNR{o[$0]=1;next} ($2 in o){print}' <(printf '%s\n' "$own") - )
  if [ -n "$miss" ]; then echo "우리 이름인데 못 찾음 (import 빠짐?):"; echo "$miss" | head -20; bad "kotlinc import"; fi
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

# ★ 2026-12-28 — main 으로 가는 푸시는 그 sha 의 두 검사(안드로이드 컴파일 · 아이폰 검사) 성공이 깃허브에 있어야 한다 (main-guard.sh).
#   git 이 훅으로 부를 때만 표준 입력으로 「로컬ref 로컬sha 원격ref 원격sha」 가 온다. 손으로 부를 때는 건너뛴다.
if [ ! -t 0 ]; then
  while read -r lref lsha rref rsha; do
    [ "${rref:-}" = "refs/heads/main" ] || continue
    case "${lsha:-}" in 0000000000000000000000000000000000000000|"") continue;; esac
    step "main 으로 가는 커밋의 두 검사 기록 (main-guard.sh)"
    bash scripts/main-guard.sh "$lsha" || bad "main 에는 두 검사를 통과한 같은 커밋만"
  done
fi

if [ $fail -ne 0 ]; then echo "푸시 막음: 위 검사가 실패했습니다."; exit 1; fi
echo "검사 모두 통과"
