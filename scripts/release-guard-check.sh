#!/usr/bin/env bash
# ★ 2026-12-18 사장님 — 새 앱이 실수로 스토어 · 테스트플라이트에 올라가 판 번호가 오르지 않게 하는 막음이
#   빠지지 않았는지 본다. 하나라도 빠지면 푸시를 막는다(scripts/pre-push.sh 가 부른다).
set -e
cd "$(dirname "$0")/.."
W=.github/workflows/native-release.yml; I=ci/native-release-ios.sh; V=ci/native-version-check.sh
f=0; no() { echo "올리기 막음 빠짐: $1"; f=1; }
grep -q "^  guard:" $W || no "$W guard 일"
[ "$(grep -c '^    needs: guard' $W)" -ge 2 ] || no "$W android · ios 가 guard 뒤에 돌아야 함"
grep -q 'CONFIRM" != "올려라"' $W || no "$W guard 안의 「올려라」 확인"
grep -q "upload: none\|default: none" $W || true
grep -A4 "^      upload:" $W | grep -q "default: none" || no "$W upload 기본값은 none 이어야 함"
grep -q "&& inputs.confirm == '올려라'" $W || no "$W 구글 플레이 올리기 단계의 confirm 조건"
grep -q 'CONFIRM: ${{ inputs.confirm }}' $W || no "$W ios 에 CONFIRM 넘기기"
grep -q 'CONFIRM:-}" != "올려라"' $I || no "$I 안의 「올려라」 확인"
grep -q "workflow_dispatch" $W && ! grep -qE "^  (push|pull_request|schedule):" $W || no "$W 는 손으로만 돌아야 함"
grep -q "\^6" $V || no "$V 새 앱 6.NN 판 번호 검사"
[ $f -eq 0 ] && echo "올리기 막음 검사 통과" || exit 1
