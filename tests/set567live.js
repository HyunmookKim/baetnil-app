// 5.67 — 설정 하위 화면에서 뒤로 가기(안드로이드 navNativeBack)가 설정 첫 화면으로 돌아오는지,
//        남의 배 번역: 빠진 칸 세기(trMissing) · 담아 둔 번역 다시 부르기 · 옛 정비 제목 글자 길.
const { chromium } = require('playwright');
const http=require('http'),fs=require('fs'),path=require('path');
const FILE = path.resolve(process.argv[2] || 'www/index.html');
const server=http.createServer((rq,rs)=>{const u=rq.url.split('?')[0]; const f = u==='/' ? FILE : path.join(path.dirname(FILE), u);
  fs.readFile(f,(e,d)=>{if(e){rs.writeHead(404);rs.end();return;} if(f.endsWith('.woff2'))rs.setHeader('Content-Type','font/woff2'); if(f.endsWith('.js'))rs.setHeader('Content-Type','text/javascript'); rs.writeHead(200);rs.end(d);});});
let pass=0, fail=0; const ok=(c,m)=>{ if(c){pass++;} else {fail++; console.log('✗', m);} };
(async()=>{
  await new Promise(r=>server.listen(8767,r));
  const b=await chromium.launch(); const pg=await b.newPage({viewport:{width:390,height:844}, locale:'ko-KR'});
  const errs=[]; pg.on('pageerror',e=>errs.push(String(e)));
  await pg.goto('http://localhost:8767/'); await pg.waitForFunction(()=>window.__tr && window.__tr.call, null, {timeout:30000}).catch(()=>{}); await pg.waitForTimeout(1000);
  await pg.evaluate(()=>{ try{ skipWelcome(); }catch(_){} });
  const title = () => pg.evaluate(()=>{ const P=document.getElementById('mrPanel'); return P && P.classList.contains('open') ? (P.querySelector('.mrhead b')||{}).textContent : '(닫힘)'; });
  const back = async () => { await pg.evaluate(()=>navNativeBack()); await pg.waitForTimeout(400); };
  const CASES = [['openNoti()','알림'],['openLook()','화면'],['openTrkInt()','기록 간격'],['openCc()','국가'],['openLang()','언어'],['openMuted()','차단한 사람'],["legalNext='openSettings()';openLegal('terms')",'약관 및 정책']];
  for(const [fn, nm] of CASES){
    await pg.evaluate(()=>openSettings()); await pg.waitForTimeout(300);
    await pg.evaluate(f=>(new Function(f))(), fn); await pg.waitForTimeout(500);
    ok((await title()) === nm, nm+' 열림: '+await title());
    await back(); ok((await title()) === '설정', nm+' → 뒤로 = 설정 ('+await title()+')');
    await back(); ok((await title()) === '(닫힘)', nm+' → 뒤로 두 번 = 설정 닫힘 ('+await title()+')');
  }
  // 알림 › 관심 분야 › 뒤로 = 알림 › 뒤로 = 설정
  await pg.evaluate(()=>openSettings()); await pg.waitForTimeout(300);
  await pg.evaluate(()=>openNoti()); await pg.waitForTimeout(300);
  await pg.evaluate(()=>openNotiCats()); await pg.waitForTimeout(1500);
  ok((await title()) === '관심 분야', '관심 분야 열림');
  await back(); ok((await title()) === '알림', '관심 분야 → 뒤로 = 알림 ('+await title()+')');
  await back(); ok((await title()) === '설정', '알림 → 뒤로 = 설정 ('+await title()+')');
  // 약관 탭 바꿔도 위 화면 유지
  await pg.evaluate(()=>{ legalNext='openSettings()'; openLegal('terms'); }); await pg.waitForTimeout(300);
  await pg.evaluate(()=>openLegal('privacy',1)); await pg.waitForTimeout(300);
  await back(); ok((await title()) === '설정', '약관 탭 바꾼 뒤 뒤로 = 설정 ('+await title()+')');
  // 가입 화면 쪽 약관(설정 거치지 않음)은 위 화면 없음
  await pg.evaluate(()=>{ closeBoat && closeBoat(); openLegal('terms'); }); await pg.waitForTimeout(300);
  ok(await pg.evaluate(()=>!document.querySelector('#mrPanel > .mrhead[data-up]')), '설정 밖에서 연 약관은 data-up 없음');
  // trMissing
  const m = await pg.evaluate(()=>{
    const d = { name:'여수 배', port:'여수', voyage:[{id:'v1',title:'야간 항해'},{id:'v2',title:'개도 정박', note:'바람 셈'}],
                mlog:[{id:'m1',title:'빌지펌프', how:[{v:'풀기'},{v:'끼우기'}]}], review:[] };
    const full = { name:'Yeosu', port:'Yeosu', L:{ voyage:{ v1:{title:'Night'}, v2:{title:'Gaedo', note:'Wind'} }, mlog:{ m1:{title:'Bilge', h0:'Loosen', h1:'Fit'} } } };
    const part = { name:'Yeosu', port:'Yeosu', L:{ voyage:{ v1:{title:'Night'} } } };
    return [trMissing(d, full), trMissing(d, part), trMissing(d, null)];
  });
  ok(m[0]===0, 'trMissing 다 옮김 = 0 ('+m[0]+')'); ok(m[1]===5, 'trMissing 일부 = 5 ('+m[1]+')'); ok(m[2]===8, 'trMissing 없음 = 8 ('+m[2]+')');
  // __tr.get: 빠진 칸이 있으면 call 을 부르고, 없으면 안 부른다 (getDoc 결과는 실제 서버 대신 가짜 call 로 본다)
  const g = await pg.evaluate(async ()=>{
    let calls = 0; const realCall = window.__tr.call; window.__tr.call = async ()=>{ calls++; return { name:'X' }; };
    TR_DOC['boatPublic:NOPE-567'] = { name:'가', voyage:[{id:'a', title:'나'}] };
    await window.__tr.get('boatPublic','NOPE-567','en');      // 담아 둔 것 없음 → 부름
    const c1 = calls;
    const only = await window.__tr.get('boatPublic','NOPE-567','en', true);   // 담아 둔 것만 → 안 부름
    window.__tr.call = realCall;
    return [c1, calls, only];
  });
  ok(g[0]===1, '담아 둔 것 없으면 함수 부름'); ok(g[1]===1 && g[2]===null, '담아 둔 것만 읽기는 함수 안 부름');
  ok(errs.length===0, '페이지 오류 없음 '+errs.slice(0,2).join(' | '));
  console.log('통과', pass, '· 실패', fail); await b.close(); server.close(); process.exit(fail?1:0);
})();
