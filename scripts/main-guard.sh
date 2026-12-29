#!/usr/bin/env bash
# ★ 2026-12-28 — main 에는 「안드로이드 컴파일 (브랜치)」와 아이폰 검사를 둘 다 통과한 바로 그 커밋(같은 sha)만 합친다.
# ★ 2026-12-30 — 아이폰 검사를 ios-check.yml 에서 「새 앱 빌드」(native-build.yml, 안드로이드 · 아이폰 둘 다)로 바꿨다.
#   ios-check.yml 은 옛 웹 앱(ios/App, 캐퍼시터)을 만드는 것이라 새 앱(native/ios)을 한 줄도 안 봤다.
#   그래서 139e89e 가 「아이폰 검사 통과」 로 main 에 들어갔는데 새 앱 아이폰 빌드는 FlowWrap(spacing:) 오류로 깨졌다.
#   (a500233: 아이폰 검사는 2bde57a 에서만 통과했는데 그 뒤 커밋까지 합쳐 main 아이폰 빌드가 깨졌다.)
#   쓰는 법: bash scripts/main-guard.sh <sha>  — 둘 다 성공한 기록이 깃허브에 없으면 종료 1.
#   pre-push 훅이 main 으로 가는 푸시마다 부른다. 검사 뒤에 커밋이 더 붙었거나 rebase 로 sha 가 바뀌었으면 브랜치에서 다시 검사한다.
set -u
sha=${1:-}
[ -n "$sha" ] || { echo "main-guard: sha 가 없습니다"; exit 1; }
R=HyunmookKim/baetnil-app
J=$(gh api "repos/$R/actions/runs?head_sha=$sha&per_page=100" 2>/dev/null) || { echo "main-guard: 깃허브 검사 기록을 읽지 못했습니다 ($sha)"; exit 1; }
cnt() { echo "$J" | python3 -c "import json,sys; d=json.load(sys.stdin); print(sum(1 for r in d.get('workflow_runs',[]) if r.get('path')=='$1' and r.get('conclusion')=='success'))"; }
a=$(cnt .github/workflows/android-compile.yml); i=$(cnt .github/workflows/native-build.yml)
s=${sha:0:7}
# 이 sha 에 기록이 없으면, 그 쪽 파일이 한 글자도 안 바뀐 바로 앞 조상에서 통과한 기록을 찾는다 (검사 입력이 똑같다).
#   안드로이드 컴파일은 native/android 가 바뀐 푸시에만 돌고(paths), 스크립트만 고친 커밋에 맥을 다시 돌리지 않으려는 것.
anc_ok() {   # $1 = 워크플로 경로, 나머지 = 그 검사가 보는 파일
  local wf=$1; shift
  for anc in $(git rev-list --max-count=40 "$sha" | tail -n +2); do
    # ★ 2026-12-28 — main 과 합친 커밋(merge)은 rev-list 에 main 쪽 조상이 먼저 나온다. 다른 조상은 건너뛰고, 그 쪽 파일이 똑같은 조상만 본다
    git diff --quiet "$anc" "$sha" -- "$@" || continue
    JA=$(gh api "repos/$R/actions/runs?head_sha=$anc&per_page=100" 2>/dev/null) || return 1
    n=$(echo "$JA" | python3 -c "import json,sys; d=json.load(sys.stdin); print(sum(1 for r in d.get('workflow_runs',[]) if r.get('path')=='$wf' and r.get('conclusion')=='success'))")
    if [ "${n:-0}" -ge 1 ]; then echo "main-guard: $* 는 ${anc:0:7} 과 똑같음 — 그 통과 기록으로 봄"; return 0; fi
  done
  return 1
}
[ "${a:-0}" -ge 1 ] || { anc_ok .github/workflows/android-compile.yml native/android ci/native-android.sh && a=1; }
[ "${i:-0}" -ge 1 ] || { anc_ok .github/workflows/native-build.yml native ci/native-android.sh ci/native-ios.sh .github/workflows/native-build.yml && i=1; }
if [ "${a:-0}" -ge 1 ] && [ "${i:-0}" -ge 1 ]; then echo "main-guard: $s 안드로이드 컴파일 · 새 앱 빌드(아이폰 포함) 둘 다 통과 기록 있음"; exit 0; fi
echo "main-guard: $s 는 main 에 못 올립니다 — 안드로이드 컴파일 성공 ${a:-0}번 · 새 앱 빌드(아이폰 포함) 성공 ${i:-0}번."
echo "  이 sha 를 브랜치(claude/**)에 올려 두 검사를 통과시킨 뒤 다시 합치세요. (아이폰: native-build.yml 을 그 브랜치로 dispatch — gh api -X POST repos/$R/actions/workflows/native-build.yml/dispatches -f ref=<브랜치>)"
exit 1
