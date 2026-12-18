// 5.70 — 컴퓨터 큰 화면에서 가운데 한 줄(720px)로 (피클 점검: /app/ 데스크톱 폭 제한 없음). 폰·태블릿 세로는 그대로.
const { chromium } = require('playwright'); const http=require('http'),fs=require('fs'),path=require('path');
const FILE=path.resolve(process.argv[2] || 'www/index.html');
const server=http.createServer((rq,rs)=>{const u=rq.url.split('?')[0]; const f=u==='/'?FILE:path.join(path.dirname(FILE),u); fs.readFile(f,(e,d)=>{if(e){rs.writeHead(404);rs.end();return;} if(f.endsWith('.js'))rs.setHeader('Content-Type','text/javascript'); rs.writeHead(200);rs.end(d);});});
let pass=0, fail=0; const ok=(c,m)=>{ if(c) pass++; else { fail++; console.log('✗', m); } };
(async()=>{ await new Promise(r=>server.listen(8799,r)); const b=await chromium.launch();
 for(const [w,h,wide] of [[1440,900,true],[1920,1080,true],[390,844,false],[834,1194,false]]){
  const pg=await b.newPage({viewport:{width:w,height:h}}); const errs=[]; pg.on('pageerror',e=>errs.push(String(e)));
  await pg.goto('http://localhost:8799/'); await pg.waitForTimeout(2500);
  const r=await pg.evaluate(()=>{ const bb=document.body.getBoundingClientRect(), tb=document.getElementById('tabbar').getBoundingClientRect();
    return { bw:bb.width, bl:bb.left, tl:tb.left, tw:tb.width, sw:document.documentElement.scrollWidth, iw:innerWidth }; });
  if(wide){ ok(Math.round(r.bw)===720 && Math.abs(r.bl-(w-720)/2)<2, w+' 가운데 720px ('+JSON.stringify(r)+')');
            ok(Math.abs(r.tl-r.bl)<2 && Math.round(r.tw)===720, w+' 아래 탭 줄도 같은 줄 안'); }
  else { ok(Math.round(r.bw)===w && Math.round(r.tw)===w, w+' 폰·태블릿은 화면 가득 그대로 ('+JSON.stringify(r)+')'); }
  ok(r.sw <= r.iw + 1, w+' 옆으로 밀리지 않음');
  ok(errs.length===0, w+' 오류 없음 '+errs.slice(0,2).join('|'));
  await pg.close(); }
 console.log('통과', pass, '· 실패', fail); await b.close(); server.close(); process.exit(fail?1:0); })();
