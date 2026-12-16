"""괄호 짝 검사: 파일마다 { ( [ 의 열고 닫은 수 차이를 셉니다. 하나라도 0이 아니면 실패(종료 1)."""
import sys,re
bad=0
for p in sys.argv[1:]:
    s=open(p).read()
    out=[];i=0;n=len(s)
    while i<n:
        if s.startswith('//',i):
            j=s.find('\n',i); i=n if j<0 else j; continue
        if s.startswith('/*',i):
            j=s.find('*/',i); i=n if j<0 else j+2; continue
        if s.startswith('"""',i):
            j=s.find('"""',i+3); i=n if j<0 else j+3; continue
        if s[i]=='"':
            j=i+1; depth=0
            while j<n:
                if s[j]=='\\' and j+1<n and s[j+1]=='(':
                    depth+=1; j+=2; continue
                if depth and s[j]==')': depth-=1
                elif not depth and s[j]=='\\': j+=2; continue
                elif not depth and s[j]=='"': break
                j+=1
            i=j+1; continue
        out.append(s[i]); i+=1
    t=''.join(out)
    d=(t.count('{')-t.count('}'), t.count('(')-t.count(')'), t.count('[')-t.count(']'))
    if any(d): print('괄호 짝 안 맞음', p, *d); bad+=1
sys.exit(1 if bad else 0)
