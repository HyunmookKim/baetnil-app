#!/usr/bin/env python3
# ★ 2026-12-24 — 한 파일 안에서 같은 이름 · 같은 칸 이름의 func 를 둘 만든 실수 (Recs.swift leave() 와 leave() async — 스위프트는 async 만 달라도 겹친다).
#   같은 들여쓰기에 같은 머리(이름 + 칸 이름)가 둘이면 실패. 이미 있던 것은 scripts/swift-dup-func-allow.txt 에 둔다.
import re, sys, glob, os
pat = re.compile(r'^(\s*)(?:(?:private|fileprivate|static|nonisolated|@MainActor|override|public|internal|mutating|@discardableResult)\s+)*func\s+(\w+)\s*\(([^)]*)\)')
def labels(p):
    out = []
    for a in p.split(','):
        a = a.strip()
        if not a: continue
        head = a.split(':')[0].split()
        out.append(head[0] if head else '')
    return ','.join(out)
allow = set()
af = 'scripts/swift-dup-func-allow.txt'
if os.path.exists(af): allow = {l.strip() for l in open(af, encoding='utf-8') if l.strip()}
found = []
for f in sorted(glob.glob('native/ios/Baetnil/**/*.swift', recursive=True)):
    seen = {}
    for i, line in enumerate(open(f, encoding='utf-8'), 1):
        m = pat.match(line)
        if not m: continue
        key = (len(m.group(1)), m.group(2), labels(m.group(3)))
        if key in seen:
            tag = f"{os.path.basename(f)}\t{m.group(2)}({labels(m.group(3))})"
            if tag not in allow: found.append(f"{f}:{i} 와 {seen[key]} — func {m.group(2)}({labels(m.group(3))}) 가 겹칩니다\t{tag}")
        else: seen[key] = i
if '--baseline' in sys.argv:
    print('\n'.join(x.split('\t', 1)[1] for x in found)); sys.exit(0)
for x in found: print('실패: ' + x.split('\t')[0])
print(f'스위프트 func 겹침 검사: 실패 {len(found)}')
