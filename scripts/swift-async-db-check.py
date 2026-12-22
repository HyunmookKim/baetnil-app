#!/usr/bin/env python3
# ★ 2026-12-22 — 17346d1 아이폰 빌드 실패 「expression is 'async' but is not marked with 'await'」 (Store.swift saveBoatNow).
#   async 함수 몸 안에서 db.q.write { } / db.q.read { } 를 await 없이 부르면, GRDB 의 async 판이 골라져 빌드가 깨진다.
#   async 함수 안에서 await 없이 db.q.write/read 를 부르는 줄을 실패로 친다 (동기 도우미 함수로 빼거나 await 를 붙일 것).
import re, sys
bad = 0
for p in sys.argv[1:]:
    L = open(p, encoding='utf-8').read().split('\n')
    i = 0
    while i < len(L):
        if not (re.match(r'^\s*(?:@\w+\s+)*(?:nonisolated\s+|private\s+|static\s+|fileprivate\s+|public\s+)*func\s', L[i]) and re.search(r'\)\s*async\b', L[i])):
            i += 1; continue
        depth = 0; j = i; started = False
        while j < len(L):
            depth += L[j].count('{') - L[j].count('}')
            if '{' in L[j]: started = True
            if started and depth <= 0: break
            j += 1
        for k in range(i, j + 1):
            ln = L[k].split('//')[0]
            for m in re.finditer(r'db\.q\.(write|read)\b', ln):
                pre = ln[:m.start()]
                if not re.search(r'\bawait\s+(try\??\s+)?$|\bawait\b[^;{}]*$', pre):
                    print(f'{p}:{k+1}: async 함수 안에서 await 없이 db.q.{m.group(1)} — 동기 도우미로 빼거나 await 를 붙일 것')
                    bad += 1
        i = j + 1
print(f'async 안 db.q 검사: 실패 {bad}')
sys.exit(1 if bad else 0)
