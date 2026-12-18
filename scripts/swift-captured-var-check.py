#!/usr/bin/env python3
# ★ 2026-12-18 — dafe6ca 아이폰 빌드 실패 「reference to captured var 'list' in concurrently-executing code」.
#   함수 안의 지역 var 를 db.q.write { } / db.q.read { } (다른 실에서 도는 닫힌 블록) 안에서 읽으면 Swift 6 가 막는다.
#   같은 함수 안에서 `var 이름` 뒤에 나오는 db.q.write/read 블록 안에 그 이름이 쓰이면 실패로 친다.
#   (블록 안에서 새로 만든 var 는 상관없다 — 블록 바깥 함수 몸에서 만든 것만 본다)
import re, sys
bad = 0
for p in sys.argv[1:]:
    L = open(p, encoding='utf-8').read().split('\n')
    i = 0
    while i < len(L):
        m = re.match(r'^(\s*)(?:nonisolated\s+)?(?:private\s+|static\s+|fileprivate\s+)*func\s', L[i])
        if not m or 'async' not in L[i]:
            i += 1; continue
        # 함수 몸 끝 찾기
        depth = 0; j = i; started = False
        while j < len(L):
            depth += L[j].count('{') - L[j].count('}')
            if '{' in L[j]: started = True
            if started and depth <= 0: break
            j += 1
        body = L[i:j+1]
        vars_ = {}
        k = 0
        while k < len(body):
            ln = body[k]
            vm = re.match(r'^\s*var\s+([A-Za-z_][A-Za-z0-9_]*)\b', ln)
            if vm: vars_[vm.group(1)] = k
            if re.search(r'db\.q\.(write|read)\s*\{|db\.q\.(write|read)\(\{', ln):
                d = 0; e = k; seg = []
                while e < len(body):
                    d += body[e].count('{') - body[e].count('}')
                    seg.append(body[e])
                    if d <= 0 and e > k or (d <= 0 and body[e].count('{') and e == k and body[e].count('}') >= body[e].count('{')): break
                    e += 1
                inner = '\n'.join(seg)
                inner_new = set(re.findall(r'\bvar\s+([A-Za-z_][A-Za-z0-9_]*)', inner))
                for v, at in vars_.items():
                    if at < k and v not in inner_new and re.search(r'(?<![.\w])' + re.escape(v) + r'\b', inner):
                        print(f'{p}:{i+k+1}: 지역 var \'{v}\' 를 db.q 블록 안에서 씀 — let 으로 바꾸거나 블록 앞에서 let 사본을 만들 것')
                        bad += 1
            k += 1
        i = j + 1
print(f'Swift 붙잡힌 var 검사: 실패 {bad}')
sys.exit(1 if bad else 0)
