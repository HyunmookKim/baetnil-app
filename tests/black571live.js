// 5.71 — 검정 화면의 글씨·아이콘은 무채색 (사장님 사진: 「검정인데 왜 하단 아이콘 푸르스름한걸로 노을이랑 같냐」)
//   푸른 회색만 무채색으로, 빨강·초록·노랑(뜻 있는 색)은 그대로. 노을·흰 화면은 안 바뀜.
const { chromium } = require('playwright'); const http=require('http'),fs=require('fs'),path=require('path');
const FILE=path.resolve(process.argv[2] || 'www/index.html');
const server=http.createServer((rq,rs)=>{const u=rq.url.split('?')[0]; const f=u==='/'?FILE:path.join(path.dirname(FILE),u); fs.readFile(f,(e,d)=>{if(e){rs.writeHead(404);rs.end();return;} if(f.endsWith('.js'))rs.setHeader('Content-Type','text/javascript'); rs.writeHead(200);rs.end(d);});});
let pass=0, fail=0; const ok=(c,m)=>{ if(c) pass++; else { fail++; console.log('✗', m); } };
const rgb = s => (s.match(/\d+/g)||[]).slice(0,3).map(Number);
const spread = s => { const [r,g,b]=rgb(s); return Math.max(r,g,b)-Math.min(r,g,b); };
(async()=>{ await new Promise(r=>server.listen(8801,r)); const b=await chromium.launch(); const res={};
 for(const th of ['sunset','black','light']){
  const pg=await b.newPage({viewport:{width:390,height:844}}); const errs=[]; pg.on('pageerror',e=>errs.push(String(e)));
  await pg.addInitScript(t=>{ try{ localStorage.setItem('bt_theme',t); localStorage.setItem('bt_seen_setup','1'); }catch(_){} }, th);
  await pg.route(/baetnil\.com|githubusercontent/, r=>r.fulfill({status:200,body:'{}'}));
  await pg.goto('http://localhost:8801/'); await pg.waitForTimeout(2500);
  await pg.evaluate(()=>{ try{ switchTab('community'); }catch(_){} }); await pg.waitForTimeout(800);
  res[th] = await pg.evaluate(()=>{ const bs=[...document.querySelectorAll('#tabbar button')]; const on=bs.find(x=>x.classList.contains('on'))||bs[0], off=bs.find(x=>!x.classList.contains('on'));
    const red=document.createElement('span'); red.style.color='var(--red)'; document.body.appendChild(red);
    return { on:getComputedStyle(on).color, off:getComputedStyle(off).color, red:getComputedStyle(red).color }; });
  ok(errs.length===0, th+' 오류 없음 '+errs.slice(0,1));
  await pg.close(); }
 ok(spread(res.black.on) <= 12 && spread(res.black.off) <= 12, '검정: 아래 탭 아이콘·글씨가 무채색 '+JSON.stringify(res.black));
 ok(rgb(res.black.on)[0] > rgb(res.black.off)[0] + 30, '검정: 고른 탭이 더 밝다');
 ok(spread(res.sunset.on) > 40, '노을: 그대로 푸른 기 '+res.sunset.on);
 const [r,g,bb] = rgb(res.black.red); ok(r - Math.max(g,bb) > 60, '검정: 빨강은 그대로 빨강 '+res.black.red);
 console.log('통과', pass, '· 실패', fail); await b.close(); server.close(); process.exit(fail?1:0); })();
