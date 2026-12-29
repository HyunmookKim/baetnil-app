#!/usr/bin/env python3
# ★ 2026-12-17 빌드 #102 아이폰 실패 — 앱은 iOS 16 부터인데, Text 를 돌려줘야 하는 자리
#   (TextField 의 prompt: · Text + Text 이어 붙이기)에 Text.foregroundStyle 을 써서 「iOS 17 부터」 오류가 났다.
#   그런 자리는 foregroundColor 를 쓴다. 맥 기계를 기다리기 전에 여기서 막는다.
import re, sys
pats = [
    (re.compile(r'prompt:\s*Text\([^()]*(\([^()]*\))?[^()]*\)\s*\.foregroundStyle'), 'prompt: Text(...).foregroundStyle — iOS 17 부터. foregroundColor 를 쓰세요'),
    (re.compile(r'\.foregroundStyle\([^()]*(\([^()]*\))?[^()]*\)\s*\+\s*Text\('), 'Text(...).foregroundStyle(...) + Text — iOS 17 부터. foregroundColor 를 쓰세요'),
    (re.compile(r'Text\([^()]*(\([^()]*\))?[^()]*\)\s*\+\s*Text\([^()]*(\([^()]*\))?[^()]*\)\s*\.foregroundStyle'), 'Text + Text(...).foregroundStyle — iOS 17 부터. foregroundColor 를 쓰세요'),
    # ★ 2026-12-30 — main 139e89e 아이폰 빌드 실패: 우리 FlowWrap 은 sp: 만 받는다 (spacing: 은 없음)
    (re.compile(r'FlowWrap\(\s*spacing:'), 'FlowWrap(spacing:) — 우리 FlowWrap 은 sp: 를 받습니다 (Look.swift)'),
    # ★ 2026-12-30 — b74dc3e 아이폰 빌드 실패: .map { " · " + … } 처럼 $0 을 안 쓰는 닫힘은 「_ in」 이 있어야 한다
    (re.compile(r'\.map\s*\{\s*"[^{}$]*\}'), '.map { … } 안에서 $0 을 안 씁니다 — Swift 는 「_ in」 없이 받지 않습니다. if let 으로 쓰세요'),
    (re.compile(r'\bUnevenRoundedRectangle\('), 'UnevenRoundedRectangle — iOS 17 부터. 직접 Shape 를 만드세요 (BridgeView RightRound8 처럼)'),
]
bad = 0
for f in sys.argv[1:]:
    if not f.endswith('.swift'): continue
    for i, line in enumerate(open(f, encoding='utf-8'), 1):
        code = line.split('//')[0]
        for p, msg in pats:
            if p.search(code):
                print(f'{f}:{i}: {msg}'); bad += 1
print(f'iOS 16 API 검사: 실패 {bad}')
sys.exit(1 if bad else 0)
