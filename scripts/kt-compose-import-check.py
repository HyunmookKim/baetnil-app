#!/usr/bin/env python3
# ★ 2026-12-26 — 안드로이드 빌드 실패 (3598f37). 여기 kotlinc 는 Compose 가 없어 둘 다 못 잡았다.
#   1) Recs.kt — 옛 @Composable 줄 아래에 설명과 새 함수를 끼워 @Composable 이 두 번 (This annotation is not repeatable)
#   2) Shell.kt — FontWeight 를 import 없이 씀 (Unresolved reference)
#   그래서: (가) 같은 꼬리표가 설명·빈 줄만 사이에 두고 두 번 붙으면 실패
#           (나) 아래 이름을 앞에 꾸러미 없이 쓰는데 그 import(또는 꾸러미.*)가 없으면 실패
import re, sys, glob
NEED = {
 'FontWeight':'androidx.compose.ui.text.font', 'TextAlign':'androidx.compose.ui.text.style', 'TextOverflow':'androidx.compose.ui.text.style',
 'RoundedCornerShape':'androidx.compose.foundation.shape', 'CircleShape':'androidx.compose.foundation.shape',
 'Alignment':'androidx.compose.ui', 'Modifier':'androidx.compose.ui', 'Color':'androidx.compose.ui.graphics',
 'BorderStroke':'androidx.compose.foundation', 'PaddingValues':'androidx.compose.foundation.layout', 'Arrangement':'androidx.compose.foundation.layout',
}
EXT = {  # 확장 함수 .이름( — import 가 있어야 한다
 'clip':'androidx.compose.ui.draw', 'alpha':'androidx.compose.ui.draw', 'drawBehind':'androidx.compose.ui.draw', 'rotate':'androidx.compose.ui.draw',
 'background':'androidx.compose.foundation', 'border':'androidx.compose.foundation', 'clickable':'androidx.compose.foundation',
 'horizontalScroll':'androidx.compose.foundation', 'verticalScroll':'androidx.compose.foundation',
}
# ★ 2026-12-28 (브랜치 컴파일이 잡음, 90279f2 Shell.kt) — Modifier 사슬이 아닌 확장 함수 (TextFieldState 등). 어디서 부르든 import 가 있어야 한다
EXT_ANY = {'setTextAndPlaceCursorAtEnd':'androidx.compose.foundation.text.input', 'clearText':'androidx.compose.foundation.text.input',
           'contentReceiver':'androidx.compose.foundation.content', 'hasMediaType':'androidx.compose.foundation.content'}
UNIT = {'sp':'androidx.compose.ui.unit', 'dp':'androidx.compose.ui.unit', 'em':'androidx.compose.ui.unit'}
bad = []
for f in sorted(glob.glob('native/android/app/src/main/java/**/*.kt', recursive=True)):
    src = open(f, encoding='utf-8').read()
    imps = set(re.findall(r'^import\s+([\w.]*\w(?:\.\*)?)', src, re.M))
    pkg = (re.search(r'^package\s+([\w.]+)', src, re.M) or [None, ''])[1]
    def has(name, p): return (p + '.' + name) in imps or (p + '.*') in imps
    # 글자 · 설명을 지운 몸통
    body = re.sub(r'"(?:\\.|[^"\\])*"', '""', src)
    body = re.sub(r'//[^\n]*', '', body)
    body = re.sub(r'^import[^\n]*', '', body, flags=re.M)
    L = src.split('\n')
    # (가) 꼬리표 두 번
    # ★ 2026-12-26 (브랜치 컴파일이 잡음) — 사이에 다른 꼬리표(@OptIn 등)가 끼어도 같은 선언 앞이면 두 번이다
    seen = {}
    for i, l in enumerate(L, 1):
        t = l.strip()
        if not t or t.startswith('//'): continue
        m = re.match(r'^@(Composable|OptIn\([^)]*\)|Preview)\s*$', t)
        if m:
            if m.group(1) in seen: bad.append(f'{f}:{i} — @{m.group(1)} 가 {seen[m.group(1)]}줄에 이어 또 붙었습니다 (같은 선언 앞)')
            seen[m.group(1)] = i; continue
        seen = {}
    for n, p in NEED.items():
        if re.search(r'(?<![\w.])' + n + r'\b', body) and not has(n, p) and not pkg.startswith(p):
            bad.append(f'{f} — {n} 를 쓰는데 import {p}.{n} 이 없습니다')
    for n, p in EXT.items():
        if re.search(r'\.' + n + r'\s*[({]', body) and not has(n, p):
            # 같은 이름의 다른 함수(예: 스크롤 아닌 것)일 수 있어 Modifier 사슬일 때만 본다
            if re.search(r'(Modifier|\))\s*\.' + n + r'\s*[({]', body):
                bad.append(f'{f} — .{n}( 를 쓰는데 import {p}.{n} 이 없습니다')
    for n, p in EXT_ANY.items():
        if re.search(r'\.' + n + r'\s*[({]', body) and not has(n, p):
            bad.append(f'{f} — .{n}( 를 쓰는데 import {p}.{n} 이 없습니다')
    for n, p in UNIT.items():
        if re.search(r'\d\.' + n + r'\b', body) and not has(n, p):
            bad.append(f'{f} — .{n} 를 쓰는데 import {p}.{n} 이 없습니다')
for b in bad: print('실패: ' + b)
print(f'Compose import 검사: 실패 {len(bad)}')
sys.exit(1 if bad else 0)
