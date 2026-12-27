#!/usr/bin/env bash
# ★ 2026-12-28 — main 에는 「안드로이드 컴파일 (브랜치)」와 「iOS build check」를 둘 다 통과한 바로 그 커밋(같은 sha)만 합친다.
#   (a500233: 아이폰 검사는 2bde57a 에서만 통과했는데 그 뒤 커밋까지 합쳐 main 아이폰 빌드가 깨졌다.)
#   쓰는 법: bash scripts/main-guard.sh <sha>  — 둘 다 성공한 기록이 깃허브에 없으면 종료 1.
#   pre-push 훅이 main 으로 가는 푸시마다 부른다. 검사 뒤에 커밋이 더 붙었거나 rebase 로 sha 가 바뀌었으면 브랜치에서 다시 검사한다.
set -u
sha=${1:-}
[ -n "$sha" ] || { echo "main-guard: sha 가 없습니다"; exit 1; }
R=HyunmookKim/baetnil-app
J=$(gh api "repos/$R/actions/runs?head_sha=$sha&per_page=100" 2>/dev/null) || { echo "main-guard: 깃허브 검사 기록을 읽지 못했습니다 ($sha)"; exit 1; }
cnt() { echo "$J" | python3 -c "import json,sys; d=json.load(sys.stdin); print(sum(1 for r in d.get('workflow_runs',[]) if r.get('path')=='$1' and r.get('conclusion')=='success'))"; }
a=$(cnt .github/workflows/android-compile.yml); i=$(cnt .github/workflows/ios-check.yml)
s=${sha:0:7}
if [ "${a:-0}" -ge 1 ] && [ "${i:-0}" -ge 1 ]; then echo "main-guard: $s 안드로이드 컴파일 · 아이폰 검사 둘 다 통과 기록 있음"; exit 0; fi
echo "main-guard: $s 는 main 에 못 올립니다 — 안드로이드 컴파일 성공 ${a:-0}번 · 아이폰 검사 성공 ${i:-0}번."
echo "  이 sha 를 브랜치(claude/**)에 올려 두 검사를 통과시킨 뒤 다시 합치세요. (아이폰 검사: ios-check.yml 을 그 브랜치로 dispatch)"
exit 1
