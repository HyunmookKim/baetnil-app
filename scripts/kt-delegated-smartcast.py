#!/usr/bin/env python3
# ★ 코틀린 — 「val x by …」(위임 속성)은 `if (x != null)` 뒤에서도 null 아님으로 굳지 않는다 (ecf170f 빌드 실패).
#   같은 줄에서 `if (x != null)` 다음에 x 를 그대로 넘기면 잡는다. `x?.let { b -> … }` 로 받아 쓰기.
#   그 줄 위에서 x 를 마지막으로 선언한 것이 `by` 일 때만 본다 (매개변수 · 지역 val 은 굳는다).
import re, sys, subprocess
files = subprocess.run(['git', 'ls-files', 'native/android/*.kt'], capture_output=True, text=True).stdout.split()
bad = 0
for f in files:
    src = open(f, encoding='utf-8').read().split('\n')
    for i, ln in enumerate(src, 1):
        if ln.strip().startswith('//'):
            continue
        # ★ 2026-12-26 (039ae80 빌드 실패) — `x?.…let { … x.… }` 처럼 ?. 뒤 같은 줄에서 x 를 그냥 . 으로 쓴 것도 잡는다
        for m in re.finditer(r'\b(\w+)\?\.(.*)', ln):
            x, rest = m.group(1), m.group(2)
            if not re.search(r'(?<![\w.?])' + re.escape(x) + r'\.(?!\.)', rest):
                continue
            for up in reversed(src[:i - 1]):
                if re.search(r'\b(?:val|var)\s+' + x + r'\s+by\b', up):
                    print(f'{f}:{i}: {ln.strip()[:140]}  ← {x} 는 by 위임 속성이라 ?. 뒤에서도 굳지 않음 ({x}?.let {{ b -> … }} 로)')
                    bad += 1
                    break
                if re.search(r'(\b(?:val|var)\s+' + x + r'\s*[=:])|([(,]\s*' + x + r'\s*:)|(\{\s*' + x + r'\s*->)', up): break
        for m in re.finditer(r'if \((\w+) != null\)(.*)', ln):
            x, rest = m.group(1), m.group(2)
            if not re.search(r'[(,]\s*' + re.escape(x) + r'\s*[,)]', rest):
                continue
            kind = None
            for up in reversed(src[:i - 1]):
                if re.search(r'\b(?:val|var)\s+' + x + r'\s+by\b', up): kind = 'by'; break
                if re.search(r'(\b(?:val|var)\s+' + x + r'\s*[=:])|([(,]\s*' + x + r'\s*:)|(\{\s*' + x + r'\s*->)', up): kind = 'plain'; break
            if kind == 'by':
                print(f'{f}:{i}: {ln.strip()[:140]}')
                bad += 1
print(f'위임 속성 null 굳히기 검사: 실패 {bad}')
sys.exit(1 if bad else 0)
