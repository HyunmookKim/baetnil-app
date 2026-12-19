// 5.73 — 애플 심사용 계정(test@test.com) 것이 다른 사람에게 안 보이게 (사장님: 「심사용배는 갑자기 왜 튀어나왔냐」)
const fs=require('fs'), path=require('path');
const src=fs.readFileSync(path.resolve(process.argv[2]||'../www/index.html'),'utf8');
let pass=0, fail=0; const T=(m,c)=>{ if(c){pass++;console.log('통과:',m);} else {fail++;console.log('★ 실패:',m);} };
T('심사용 계정 이메일을 안다', /const REVIEW_EMAIL = 'test@test\.com';/.test(src));
T('심사용 계정도 검사 계정처럼 취급(amE2E 안에 amReview)', /const amE2E = \(\) => \{[^\n]*amReview\(\)/.test(src));
const put=(src.match(/window\.__pub = \{[\s\S]*?async put\(boatId, data\)\{([\s\S]*?)\n      \},/)||[])[1]||'';
T('심사용 계정의 배는 공개 사본을 만들지 않고 거둔다', /if\(amReview\(\)\)\{[^\n]*deleteDoc\(doc\(fdb, 'boatPublic'/.test(put) && put.indexOf('amReview') < put.indexOf('setDoc'));
const re=eval((src.match(/const E2E_NAME = (\/[^;]+\/);/)||[])[1]);
T('이름으로도 거른다: 「심사용 배」', re && re.test('심사용 배'));
T('이름으로도 거른다: 「자동검사배2」 그대로', re && re.test('자동검사배2'));
T('보통 배 이름은 안 걸린다', re && !re.test('여수 Shunshine') && !re.test('FORTUNER号') && !re.test('第七太海丸'));
const lst=(src.match(/async list\(biz\)\{[\s\S]*?\.filter\(([^\n]*)\)\n/)||[])[1]||'';
T('배 둘러보기 목록이 그 이름 거르기를 쓴다', /E2E_NAME\.test/.test(lst));
console.log('통과', pass, '· 실패', fail); process.exit(fail?1:0);
