#!/usr/bin/env bash
# ★ 2026-12-11 — 결과 남기기(ci-report)가 하는 일. 자동 작업 파일(.github/workflows/ci-report.yml)은 이것을 부르기만 한다.
#   커넥터는 자동 작업 파일을 못 고치지만 이 파일은 고칠 수 있다 — 바꿀 때 사장님 손이 들지 않게.
#   받는 값(환경): GH_TOKEN REPO RID WNAME WFILE RUNNO CONC SHA TITLE STARTED UPDATED
set -e
base=$(basename "$WFILE" .yml)
R="$RUNNER_TEMP/report.txt"
{
  echo "워크플로: $WNAME ($base) #$RUNNO"
  echo "결과: $CONC"
  echo "커밋: ${SHA:0:7} $TITLE"
  echo "시작: $STARTED · 끝: $UPDATED"
  echo "주소: https://github.com/$REPO/actions/runs/$RID"
  echo
  gh api "repos/$REPO/actions/runs/$RID/jobs?per_page=100" \
    --jq '.jobs[] | "── 작업: \(.name) → \(.conclusion)\n" + ([.steps[] | "  \(.number). \(.name) → \(.conclusion // .status)"] | join("\n"))' || echo "(단계 목록을 못 받음)"
} > "$R"
for jid in $(gh api "repos/$REPO/actions/runs/$RID/jobs?per_page=100" --jq '.jobs[] | select(.conclusion=="failure" or .conclusion=="timed_out") | .id' || true); do
  echo >> "$R"; echo "── 실패한 작업 $jid — 로그 끝 200줄" >> "$R"
  # ★ 2026-12-11 — 여태 실패 로그가 늘 비어 있었다(gh api 로 받던 것 — 로그 주소는 다른 저장소로 넘겨 주는 302 주소라 못 받은 것으로 보인다).
  #   curl -L 로 따라가서 받는다. 그래도 비면 비었다고 적는다(조용히 넘어가지 않는다).
  L="$RUNNER_TEMP/job-$jid.log"
  curl -sSL -H "Authorization: Bearer $GH_TOKEN" -H "Accept: application/vnd.github+json" \
    "https://api.github.com/repos/$REPO/actions/jobs/$jid/logs" -o "$L" || true
  if [ -s "$L" ]; then
    echo "(오류 줄만 먼저)" >> "$R"; grep -E "error:|Error:|FAILED|BUILD FAILED" "$L" | head -n 40 >> "$R" || true
    echo "(로그 끝)" >> "$R"; tail -n 200 "$L" >> "$R"
  else
    echo "(로그를 못 받음 — 빈 응답)" >> "$R"
  fi
done
cat "$R"
# 여러 개가 거의 같이 끝나도 결과가 빠지지 않게 — 받아서 붙이고, 그사이 바뀌었으면 다시 (최대 8번)
for TRY in 1 2 3 4 5 6 7 8; do
  W="$RUNNER_TEMP/w$TRY"; rm -rf "$W"; mkdir -p "$W"; cd "$W"
  git init -q -b ci-results
  git config user.name "github-actions[bot]"; git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
  git remote add o "https://x-access-token:${GH_TOKEN}@github.com/$REPO.git"
  BASE=""
  if git fetch -q o ci-results 2>/dev/null; then BASE=$(git rev-parse FETCH_HEAD); git checkout -q -B ci-results FETCH_HEAD; fi
  mkdir -p "$base"
  cp "$R" "$base/$RUNNO.txt"; cp "$R" "$base/latest.txt"
  printf '%s\t%s\t%s #%s\t%s\n' "$UPDATED" "$CONC" "$base" "$RUNNO" "${SHA:0:7}" >> LOG.tsv
  git add -A
  git commit -qm "$base #$RUNNO $CONC"
  if [ -n "$BASE" ]; then LEASE="--force-with-lease=ci-results:$BASE"; else LEASE=""; fi
  if git push -q $LEASE o HEAD:ci-results; then exit 0; fi
  sleep $((5 + RANDOM % 20))
done
echo "결과를 8번 다 못 올림"; exit 1
