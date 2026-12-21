# 문구 기준 % 세기 — 옛 www/index.html 의 t('…') 한국어 문구가 두 앱 코드(사전 en/ru/ja · hc.js 빼고, seeds · dg · legal 포함)에 있는지. 실행: python3 scripts/str-count.py [x=빠진 것 목록]
import re,os,sys,json
import os as _o; root=_o.path.dirname(_o.path.dirname(_o.path.abspath(__file__)))
html=open(root+'/www/index.html',encoding='utf-8').read()
pat=re.compile(r"""\bt\(\s*(['"`])((?:\\.|(?!\1).)*?)\1""",re.S)
def unesc(s):
    return s.replace('\\n','\n').replace("\\'","'").replace('\\"','"').replace('\\`','`').replace('\\\\','\\')
old=set(); pos={}
for m in pat.finditer(html):
    s=unesc(m.group(2))
    if re.search('[가-힣]',s) and '${' not in s: old.add(s); pos.setdefault(s,m.start())
def src(d,exts):
    out=[]
    for dp,_,fs in os.walk(d):
        if '/build' in dp or '/.gradle' in dp: continue
        for f in fs:
            if f in ('en.json','ru.json','ja.json','hc.js','ko.json','zh.json') or (f.endswith('.json') and 'i18n' in dp and f not in ('seeds.json','dg.json','legal.json')): continue
            if f.endswith(exts): out.append(open(os.path.join(dp,f),encoding='utf-8',errors='ignore').read())
    return unesc('\n'.join(out))
A=src(root+'/native/android/app/src/main',('.kt','.json','.js','.xml'))
I=src(root+'/native/ios/Baetnil',('.swift','.json','.js','.strings'))
# also generated build-time constants
miss=[s for s in old if s not in A or s not in I]
print(len(old), sum(s in A for s in old), sum(s in I for s in old))
if len(sys.argv)>1:
    for s in sorted(miss):
        i=pos[s]; 
        # find function name before
        fn=re.findall(r'(?:function\s+(\w+)\s*\(|(\w+)\s*[:=]\s*(?:async\s*)?(?:function|\([^)]*\)\s*=>))', html[max(0,i-20000):i]); fn=[a or b for a,b in fn]
        print(('A' if s in A else '-')+('I' if s in I else '-'), i, fn[-1] if fn else '?', repr(s[:60]))
