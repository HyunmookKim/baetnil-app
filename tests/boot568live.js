// 5.68 — 켜자마자 지난번 계정으로 그리기: 파이어베이스가 늦게 붙어도 머리줄이 「로그인」·「오프라인 · 로컬」 이 아니어야 하고,
//        서버가 로그인 안 됨이라고 하면 로그아웃 상태로 돌아가야 한다(적어 둔 계정도 지움). 메일은 적어 두지 않는다.
const { chromium } = require('playwright'); const http=require('http'),fs=require('fs'),path=require('path');
const FILE=path.resolve(process.argv[2] || 'www/index.html');
const server=http.createServer((rq,rs)=>{const u=rq.url.split('?')[0]; const f=u==='/'?FILE:path.join(path.dirname(FILE),u); fs.readFile(f,(e,d)=>{if(e){rs.writeHead(404);rs.end();return;} if(f.endsWith('.js'))rs.setHeader('Content-Type','text/javascript'); rs.writeHead(200);rs.end(d);});});
let pass=0, fail=0; const ok=(c,m)=>{ if(c) pass++; else { fail++; console.log('✗', m); } };
(async()=>{ await new Promise(r=>server.listen(8795,r)); const b=await chromium.launch(); const ctx=await b.newContext({locale:'ko-KR'});
  let slow = 0;
  await ctx.route(/\/firebase\//, async r=>{ if(slow) await new Promise(x=>setTimeout(x,slow)); try{ await r.continue(); }catch(_){} });
  const pg=await ctx.newPage(); const errs=[]; pg.on('pageerror',e=>errs.push(String(e)));
  const st = () => pg.evaluate(()=>({acct:(document.getElementById('acctBtn')||{}).textContent, sync:(document.getElementById('syncState')||{}).textContent,
      prov: !!(typeof me!=='undefined' && me && me._prov), saved: localStorage.getItem('bt_lastUser')}));
  await pg.goto('http://localhost:8795/'); await pg.waitForTimeout(2500);
  ok((await st()).saved === null, '처음에는 적어 둔 계정 없음');
  // 로그인 처리 문을 진짜처럼 불러 적어 두기를 본다
  await pg.evaluate(()=>{ window.__onAuth({ uid:'TESTU', email:'x@example.com', name:'김선장' }); });
  const sv = JSON.parse((await st()).saved || '{}');
  ok(sv.uid === 'TESTU' && sv.name === '김선장', '로그인하면 번호·이름을 적어 둠');
  ok(!JSON.stringify(sv).includes('example.com'), '메일은 적어 두지 않음');
  // 파이어베이스를 늦게 붙게 하고 다시 켠다
  slow = 2500; await pg.reload(); await pg.waitForTimeout(600);
  let s = await st();
  ok(s.acct === '김선장', '켜자마자 머리줄에 지난번 계정 ('+s.acct+')');
  ok(s.sync === '연결 중…', '켜자마자 「연결 중…」 ('+s.sync+')');
  ok(s.prov, '임시 계정 표시');
  ok(await pg.evaluate(()=>locSignedIn()), '현재 위치 날씨: 지난번 계정이면 로그인으로 봄');
  ok(await pg.evaluate(()=>!window.__user && !meUid()), '서버 일에 쓰는 진짜 로그인은 아직 없음');
  // 서버가 로그인 안 됨이라고 답하면
  await pg.waitForTimeout(20000);
  s = await st();
  ok(s.acct === '로그인' && !s.prov, '서버가 로그아웃이면 「로그인」 으로 ('+s.acct+')');
  ok(s.saved === null, '적어 둔 계정 지움');
  ok(s.sync === '오프라인 · 로컬', '머리줄 「오프라인 · 로컬」 ('+s.sync+')');
  ok(errs.length===0, '페이지 오류 없음 '+errs.slice(0,2).join(' | '));
  console.log('통과', pass, '· 실패', fail); await b.close(); server.close(); process.exit(fail?1:0);
})();
