#!/usr/bin/env bash
# ★ 2026-12-17 HANDOFF 13번 — 새 앱 스토어 판 번호 검사. 「판 번호는 5.x 소수점 뒤만 올립니다.」
#   5.<숫자> 꼴이어야 하고, 옛 앱(www/index.html 의 APP_VER)보다 커야 한다(같은 스토어 앱의 업데이트라서).
#   스토어 작업(native-release.yml)의 기본값 6.0 은 여기서 막힌다 — 판 번호를 직접 적어 돌린다.
set -e
V="$1"
echo "$V" | grep -Eq '^5\.[0-9]+$' || { echo "::error::판 번호 $V — 5.x 꼴(예 5.66)이어야 합니다. 5 뒤 소수점 아래만 올립니다."; exit 1; }
OLD=$(grep -oE "^const APP_VER = '5\.[0-9]+'" "$(dirname "$0")/../www/index.html" | grep -oE "5\.[0-9]+")
[ -n "$OLD" ] || { echo "::error::옛 앱 판(APP_VER)을 못 읽었습니다"; exit 1; }
[ "${V#5.}" -gt "${OLD#5.}" ] 2>/dev/null || { echo "::error::판 번호 $V 가 옛 앱 판 $OLD 보다 크지 않습니다."; exit 1; }
echo "판 번호 $V (옛 앱 $OLD 다음) — 좋습니다"
