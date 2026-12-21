#!/usr/bin/env python3
# 스위프트 nonisolated 함수가 @MainActor 클래스의 static let/var 를 씀 (2823697 Mob.swift:81 'N' 실패에서 생긴 검사)
#   @MainActor final class X { private static let N = [...]; nonisolated static func f() { N[0] } }  → 빌드 실패
#   static let 앞에 nonisolated 를 붙였으면 괜찮다.
import re, sys, os
def files(args):
    for a in args:
        if os.path.isdir(a):
            for dp, _, fs in os.walk(a):
                for f in fs:
                    if f.endswith('.swift'): yield os.path.join(dp, f)
        elif a.endswith('.swift'): yield a
def body(src, i):
    j = src.index('{', i); d = 0
    for k in range(j, len(src)):
        c = src[k]
        if c == '{': d += 1
        elif c == '}':
            d -= 1
            if d == 0: return j, k
    return j, len(src)
bad = 0
for p in files(sys.argv[1:] or ['native/ios/Baetnil']):
    s = open(p, encoding='utf-8').read()
    for m in re.finditer(r'@MainActor\s+(?:final\s+)?class\s+(\w+)[^{]*', s):
        a, b = body(s, m.end())
        cls = s[a:b]
        names = set(re.findall(r'^\s*(?:private\s+|fileprivate\s+)?static\s+(?:let|var)\s+(\w+)', cls, re.M))
        names -= set(re.findall(r'nonisolated(?:\(unsafe\))?\s+(?:private\s+)?static\s+(?:let|var)\s+(\w+)', cls))
        if not names: continue
        for f in re.finditer(r'nonisolated\s+(?:private\s+|fileprivate\s+)?static\s+func\s+(\w+)', cls):
            fa, fb = body(cls, f.end())
            fbody = re.sub(r'"(?:\\.|[^"\\])*"', '""', cls[fa:fb])
            for n in names:
                if re.search(r'(?<![\w.])' + re.escape(n) + r'\b', fbody) or re.search(r'\b' + m.group(1) + r'\.' + re.escape(n) + r'\b', fbody) or re.search(r'\bSelf\.' + re.escape(n) + r'\b', fbody):
                    ln = s.count('\n', 0, a + f.start()) + 1
                    print(f"실패: {p}:{ln} nonisolated func {f.group(1)} 가 @MainActor {m.group(1)} 의 static '{n}' 를 씀 — static let 에 nonisolated 를 붙이거나 func 의 nonisolated 를 빼 주세요")
                    bad += 1
print(f"nonisolated 검사: 실패 {bad}")
sys.exit(1 if bad else 0)
