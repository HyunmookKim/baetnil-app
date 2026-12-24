#!/usr/bin/env python3
# ★ 2026-12-25 — 아이폰 빌드 실패 (3b776d5 · OthersUi.swift:21 "function declares an opaque return type, but has no return statements").
#   body 가 아닌 `var x: some View {` · `func …-> some View {` 는 @ViewBuilder 가 아니어서, 안에 let/var 를 두면 마지막 줄 앞에 return 이 있어야 한다.
#   그런 몸통에서 맨 윗단에 let/var 가 있는데 맨 윗단 return 이 없으면 실패.
import re, sys, glob
head = re.compile(r'^\s*(?:(?:private|fileprivate|static|public|internal|nonisolated|@MainActor)\s+)*(?:var\s+(\w+)\s*:\s*some\s+View\s*\{|func\s+(\w+)[^{]*->\s*some\s+View\s*\{)\s*(//.*)?$')
strip = re.compile(r'"(?:\\.|[^"\\])*"')
bad = []
for f in sorted(glob.glob('native/ios/Baetnil/**/*.swift', recursive=True)):
    L = open(f, encoding='utf-8').read().split('\n')
    for i, line in enumerate(L):
        m = head.match(line)
        if not m or 'body' in (m.group(1), m.group(2)): continue     # body · body(content:) 는 프로토콜이 @ViewBuilder
        prev = L[i-1].strip() if i else ''
        if '@ViewBuilder' in line or prev.startswith('@ViewBuilder'): continue
        depth = 1; has_let = False; has_ret = False
        for j in range(i+1, len(L)):
            s = strip.sub('""', L[j].split('//')[0] if '"' not in L[j] else L[j])
            s2 = strip.sub('""', L[j]); s2 = s2.split('//')[0]
            t = s2.strip()
            if depth == 1:
                if re.match(r'(let|var)\s', t): has_let = True
                if re.match(r'return\b', t): has_ret = True
            depth += s2.count('{') - s2.count('}')
            if depth <= 0: break
        if has_let and not has_ret: bad.append(f'{f}:{i+1} — `{line.strip()[:60]}` 안에 let/var 가 있는데 return 이 없습니다 (@ViewBuilder 아님)')
for b in bad: print('실패: ' + b)
print(f'some View return 검사: 실패 {len(bad)}')
sys.exit(1 if bad else 0)
