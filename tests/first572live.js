// 5.72 — 처음 온 사람의 길 (사장님 「신규유저 6명 늘었는데 … 글 올라온 건 아무것도 없어」 → 「가장 최적으로 고쳐서 올려라」)
//   ① 「내 배」 첫 칸은 정비 (전에는 적재표 「평면도가 아직 없습니다」) — 이미 보던 칸이 있으면 그 칸
//   ② 로그인 안 한 사람의 위쪽 띠: 인터넷이 되는데 「오프라인 · 로컬」 → 「로그인」, 누르면 계정 화면
//   ③ 시작하기 카드 맨 위에 로그인 한 줄 (로그인 안 했을 때만) — 세 테마
//   ④ 로그인 화면 「먼저 로그인해 주세요.」 뒤 띄어쓰기
const { chromium } = require('playwright'); const http=require('http'),fs=require('fs'),path=require('path');
const FILE=path.resolve(process.argv[2] || 'www/index.html');
const server=http.createServer((rq,rs)=>{const u=rq.url.split('?')[0]; const f=u==='/'?FILE:path.join(path.dirname(FILE),u); fs.readFile(f,(e,d)=>{if(e){rs.writeHead(404);rs.end();return;} if(f.endsWith('.js'))rs.setHeader('Content-Type','text/javascript'); rs.writeHead(200);rs.end(d);});});
let pass=0, fail=0; const ok=(c,m)=>{ if(c) pass++; else { fail++; console.log('★ 실패:', m); } };
(async()=>{ await new Promise(r=>server.listen(8802,r)); const b=await chromium.launch();
 for(const th of ['sunset','black','light']){
  const pg=await b.newPage({viewport:{width:390,height:844}, locale:'ko-KR'}); const errs=[]; pg.on('pageerror',e=>errs.push(String(e)));
  await pg.addInitScript(t=>{ try{ localStorage.setItem('bt_theme',t); }catch(_){} }, th);
  await pg.route(/baetnil\.com|githubusercontent|gstatic|googleapis|firebase/, r=>r.fulfill({status:200,body:''}));
  await pg.goto('http://localhost:8802/'); await pg.waitForTimeout(2500);
  // 로그인 화면 띄어쓰기
  const lg = await pg.evaluate(()=>document.body.innerText);
  if(th==='sunset') ok(!/주세요\.로그인하면/.test(lg), '로그인 화면 「먼저 로그인해 주세요.」 뒤 띄어쓰기');
  await pg.getByText('나중에 하기',{exact:true}).first().click(); await pg.waitForTimeout(800);
  await pg.getByText('시작하기',{exact:true}).first().click(); await pg.waitForTimeout(1500);
  await pg.evaluate(()=>{ window.tell=()=>Promise.resolve(); window.ask=()=>Promise.resolve(true); try{ authSeenNow(); }catch(_){} unlocked=true; openBoatSetup(); });
  await pg.waitForTimeout(500);
  await pg.evaluate(()=>{ document.getElementById('nbName').value='시험호'; createBoat(); });
  await pg.waitForTimeout(1500);
  // ② 위쪽 띠
  const st = await pg.evaluate(()=>{ setSync('오프라인 · 로컬'); return document.getElementById('syncState').textContent; });
  ok(st === '로그인', th+' 로그인 안 한 사람의 위쪽 띠는 「로그인」: '+st);
  // ③ 시작하기 카드 로그인 줄
  const card = await pg.evaluate(()=>{ renderHome(); const c=document.querySelector('.hcard.intro'); return c ? c.innerText : ''; });
  ok(/로그인하면 사용하던 배와 기록을/.test(card), th+' 시작하기 카드에 로그인 줄');
  ok(/정비 기록 추가/.test(card) && /계류 위치 지정/.test(card), th+' 시작하기 카드 네 걸음 그대로');
  const btn = await pg.evaluate(()=>{ const x=[...document.querySelectorAll('.hcard.intro button')].find(b=>b.textContent.trim()==='로그인'); if(!x) return null; const cs=getComputedStyle(x); return {w:x.getBoundingClientRect().width, c:cs.color, bg:cs.backgroundColor}; });
  ok(btn && btn.w > 30, th+' 로그인 단추가 보인다 '+JSON.stringify(btn));
  await pg.screenshot({path:`/tmp/first572-${th}.png`});
  // 누르면 계정 화면
  const opened = await pg.evaluate(async()=>{ let hit=false; const o=window.openAccount; window.openAccount=()=>{hit=true;}; await syncTap(); window.openAccount=o; return hit; });
  ok(opened, th+' 위쪽 띠 「로그인」 을 누르면 계정 화면');
  // ① 내 배 첫 칸
  await pg.evaluate(()=>switchTab('boat')); await pg.waitForTimeout(800);
  const sub = await pg.evaluate(()=>({ cur: boatSubTab, first: Object.keys(BOATSUB_TITLES)[0], txt: document.body.innerText.slice(0,600) }));
  ok(sub.cur === 'maint' && sub.first === 'maint', th+' 내 배 첫 칸은 정비 '+sub.cur);
  ok(!/평면도가 아직 없습니다/.test(sub.txt), th+' 처음 내 배에 「평면도가 아직 없습니다」 가 안 뜬다');
  // 로그인한 사람에게는 로그인 줄이 없다
  const card2 = await pg.evaluate(()=>{ window.__user={uid:'x'}; renderHome(); const c=document.querySelector('.hcard.intro'); const t=c?c.innerText:''; window.__user=undefined; return t; });
  ok(!/로그인하면 사용하던 배와 기록을/.test(card2), th+' 로그인했으면 로그인 줄 없음');
  ok(errs.length===0, th+' 오류 없음 '+errs.slice(0,2));
  await pg.close(); }
 // 이미 보던 칸이 있으면 그 칸
 { const pg=await b.newPage({viewport:{width:390,height:844}});
   await pg.addInitScript(()=>{ try{ localStorage.setItem('bt_boatsub','stow'); }catch(_){} });
   await pg.route(/baetnil\.com|githubusercontent|gstatic|googleapis|firebase/, r=>r.fulfill({status:200,body:''}));
   await pg.goto('http://localhost:8802/'); await pg.waitForTimeout(2000);
   ok(await pg.evaluate(()=>boatSubTab) === 'stow', '이미 적재표를 보던 분은 적재표 그대로'); await pg.close(); }
 console.log('통과', pass, '· 실패', fail); await b.close(); server.close(); process.exit(fail?1:0); })();
