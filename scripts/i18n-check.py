"""UI 글자 검사: .kt/.swift 의 한글 글자 묶음이 옛 사전(en.json 키)에 없으면 실패(종료 1).
이미 있던 사전 밖 글자(자료 키 · 정규식 · 요일 등)는 scripts/i18n-allow.tsv 에 파일·글자 짝으로 적혀 있고,
거기 없는 새 글자만 실패로 칩니다. 목록을 새로 만들 때만: python3 scripts/i18n-check.py --update 파일들…"""
import json,re,sys,os
upd='--update' in sys.argv
files=[a for a in sys.argv[1:] if a!='--update']
keys=set(json.load(open('native/android/app/src/main/assets/i18n/en.json')).keys())
AL=os.path.join(os.path.dirname(__file__),'i18n-allow.tsv')
allow=set()
if os.path.exists(AL) and not upd:
    for ln in open(AL,encoding='utf-8'):
        ln=ln.rstrip('\n')
        if ln: allow.add(ln)
bad=0; found=[]
for f in files:
    src=open(f,encoding='utf-8').read()
    src=re.sub(r'//[^\n]*','',src); src=re.sub(r'/\*.*?\*/','',src,flags=re.S)
    for m in re.finditer(r'"((?:[^"\\\n]|\\.)*)"',src):
        v=m.group(1).replace('\\n','\n').replace('\\"','"')
        if re.search('[가-힣]',v) and v not in keys and not v.startswith('📍'):
            row=os.path.basename(f)+'\t'+m.group(1)
            found.append(row)
            if row not in allow:
                print('사전에 없는 글자', os.path.basename(f), repr(v)); bad+=1
if upd:
    open(AL,'w',encoding='utf-8').write(''.join(r+'\n' for r in sorted(set(found))))
    print('목록', len(set(found)), '줄'); sys.exit(0)
sys.exit(1 if bad else 0)
