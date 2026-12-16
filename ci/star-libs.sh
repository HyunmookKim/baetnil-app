#!/usr/bin/env bash
# ★ 2026-12-16 — 이름 겹침 검사(scripts/check-names.py)에 쓸 바깥 라이브러리 이름표를 채운다.
#   앱이 별(*)로 들여오는 androidx 묶음의 공개 이름을 구글 메이븐에서 받아 scripts/kotlin-star-names.tsv 에 더한다.
#   버전은 app/build.gradle.kts 의 compose-bom · room 버전을 그대로 따른다.
set -e
cd "$(dirname "$0")/.."
G=native/android/app/build.gradle.kts
M=https://dl.google.com/dl/android/maven2
BOM=$(grep -oE 'compose-bom:[0-9.]+' $G | cut -d: -f2)
ROOM=$(grep -oE 'room-runtime:[0-9.]+' $G | cut -d: -f2)
D=$(mktemp -d)
curl -fsSL "$M/androidx/compose/compose-bom/$BOM/compose-bom-$BOM.pom" -o $D/bom.pom
ver() { python3 - "$D/bom.pom" "$1" "$2" <<'P'
import sys, re
s = open(sys.argv[1]).read()
for m in re.finditer(r'<dependency>(.*?)</dependency>', s, re.S):
    b = m.group(1)
    if f'<groupId>{sys.argv[2]}</groupId>' in b and f'<artifactId>{sys.argv[3]}</artifactId>' in b:
        print(re.search(r'<version>([^<]+)', b).group(1)); break
P
}
get() {  # 묶음 그룹 · 이름 · 버전 — 안드로이드 몫(-android) 이 있으면 그것을 받는다
  local g=$1 a=$2 v=$3 p=${1//./\/}
  curl -fsSL "$M/$p/$a-android/$v/$a-android-$v.aar" -o "$D/$a.aar" 2>/dev/null || curl -fsSL "$M/$p/$a/$v/$a-$v.aar" -o "$D/$a.aar"
  echo "$D/$a.aar"
}
L=()
L+=("$(get androidx.compose.runtime runtime "$(ver androidx.compose.runtime runtime)")")
L+=("$(get androidx.compose.foundation foundation-layout "$(ver androidx.compose.foundation foundation-layout)")")
L+=("$(get androidx.compose.material3 material3 "$(ver androidx.compose.material3 material3)")")
L+=("$(get androidx.compose.ui ui-graphics "$(ver androidx.compose.ui ui-graphics)")")
L+=("$(get androidx.compose.material material-icons-extended "$(ver androidx.compose.material material-icons-extended)")")
L+=("$(get androidx.room room-runtime "$ROOM")")
python3 scripts/check-names.py --refresh "${L[@]}"
rm -rf $D
