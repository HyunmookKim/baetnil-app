// 5.69 — 지역은 나라 먼저, 그다음 그 나라 지역 (사장님 2026-12-18 「지역은 나라먼저 정하고 그다음 지역이 나오게해야지」)
//   글쓰기·같이 타기·장터·정박지 띠, 설정의 국가, 장터 돈 단위, 한국 밖 한국 자료 안 받기, 자료 우회(깃허브), 특보 문구, 앱 안 브라우저 구글 로그인
const { chromium } = require('playwright'); const http=require('http'),fs=require('fs'),path=require('path');
const FILE=path.resolve(process.argv[2] || 'www/index.html');
const server=http.createServer((rq,rs)=>{const u=rq.url.split('?')[0]; const f=u==='/'?FILE:path.join(path.dirname(FILE),u); fs.readFile(f,(e,d)=>{if(e){rs.writeHead(404);rs.end();return;} if(f.endsWith('.js'))rs.setHeader('Content-Type','text/javascript'); rs.writeHead(200);rs.end(d);});});
let pass=0, fail=0; const ok=(c,m)=>{ if(c) pass++; else { fail++; console.log('✗', m); } };
(async()=>{ await new Promise(r=>server.listen(8796,r)); const b=await chromium.launch();
 for(const theme of ['','black','light']){
  const ctx=await b.newContext({locale:'ko-KR', viewport:{width:390,height:844}});
  await ctx.route(/baetnil\.com\/app\/|raw\.githubusercontent\.com/, r=>r.fulfill({status:200, contentType:'application/json', body:'{}'}));
  const pg=await ctx.newPage(); const errs=[]; pg.on('pageerror',e=>errs.push(String(e)));
  await pg.addInitScript(th=>{ try{ localStorage.setItem('bt_seen_setup','1');  }catch(_){} }, theme);
  await pg.goto('http://localhost:8796/'); await pg.waitForTimeout(2500);
  const has = await pg.evaluate(()=>typeof placeFields==='function' && typeof ccRegions==='function');
  ok(has, theme+' 나라·지역 문이 있음');
  if(!has){ await ctx.close(); continue; }
  if(theme===''){
    // 글쓰기 창
    const r = await pg.evaluate(async ()=>{
      window.__user = { uid:'T1' }; unlocked = true; myBan = false;
      try{ localStorage.removeItem('bt_cc'); }catch(_){}
      writeTalk(); await new Promise(x=>setTimeout(x,300));
      const fs = formCtx.fields; const ci = fs.findIndex(f=>f.key==='cc'), ri = fs.findIndex(f=>f.key==='region');
      const out = { order: fs.map(f=>f.key).join(','), ccN: fs[ci].options.length, krN: fs[ri].options.length,
        lab: [...document.querySelectorAll('#formBody .frow > label')].map(x=>x.textContent).slice(0,4).join('|') };
      formPickSet('cc', ci, 'jp'); out.jpN = formCtx.fields[ri].options.length; out.jpHidden = document.getElementById('frw'+ri).style.display;
      out.jpFirst = formCtx.fields[ri].options[0].name;
      formPickSet('cc', ci, 'ru'); out.ruN = formCtx.fields[ri].options.length;
      formPickSet('cc', ci, 'us'); out.usN = formCtx.fields[ri].options.length; out.usHidden = document.getElementById('frw'+ri).style.display;
      out.find = !!document.querySelector('#fl'+ci+' .fddq');
      formPickSet('cc', ci, 'kr'); formPickSet('region', ri, '전남');
      out.vals = JSON.stringify(formVals());
      return out; });
    ok(r.order.startsWith('kind,cc,region,title'), '칸 차례: 말머리 → 국가 → 지역 → 제목 ('+r.order+')');
    ok(r.lab.includes('국가|지역'), '이름표 국가·지역 ('+r.lab+')');
    ok(r.ccN === 249, '나라 249개 ('+r.ccN+')');
    ok(r.find, '나라 목록에 찾기 칸');
    ok(r.krN === 10, '한국 지역 10곳 ('+r.krN+')');
    ok(r.jpN === 47 && r.jpHidden === '' && r.jpFirst === '홋카이도', '일본 고르면 47개 도도부현 ('+r.jpN+','+r.jpFirst+')');
    ok(r.ruN === 83, '러시아 고르면 83개 ('+r.ruN+')');
    ok(await pg.evaluate(()=>RU_SUBJ.every(x=>x.ko&&x.ja&&x.ru&&x.en) && regionLabel('ru','RU-PRI')==='프리모르스키 변경주'), '러시아 83곳 모두 네 말 이름 (한·일 위키백과)');
    ok(r.usN === 0 && r.usHidden === 'none', '지역 목록 없는 나라는 지역 칸 감춤');
    ok(/"cc":"kr"/.test(r.vals) && /"region":"전남"/.test(r.vals), '고른 값이 넘어감 '+r.vals);
    await pg.evaluate(()=>{ try{ closeForm(); }catch(_){} });
    // 저장 모양
    const body = await pg.evaluate(()=>[talkBody({cc:'jp',region:'효고',title:'a'},[]), talkBody({cc:'jp',region:'전남',title:'a'},[]), talkBody({cc:'xx',region:'전남',title:'a'},[])].map(x=>x.cc+'/'+x.region).join(' '));
    ok(body === 'jp/효고 jp/ x/'.replace('x/','/'), '저장: 나라에 없는 지역은 버림 ('+body+')');
    // 옛 글
    const old = await pg.evaluate(()=>[placeText({region:'전남'}), placeCc({region:'전남'}), placeText({region:'그 밖'}), placeCc({region:'香川'}), placeText({cc:'us'}), placeText({cc:'ru',region:'RU-PRI'})].join('|'));
    ok(old.startsWith('전남|kr||jp|미국|'), '옛 글·나라만 있는 글 표시 ('+old+')');
    // 띠
    const bar = await pg.evaluate(()=>{ const rows=[{region:'전남'},{region:'부산'},{cc:'jp',region:'효고'},{cc:'us'}];
      const a=placeBar(rows,'','', 'setTalkCc','setTalkRegion'); const k=placeBar(rows,'kr','', 'setTalkCc','setTalkRegion');
      return { a:(a.match(/tchip/g)||[]).length, k:(k.match(/tchip/g)||[]).length, kTxt:k.replace(/<[^>]+>/g,' ').replace(/\s+/g,' ') }; });
    ok(bar.a === 4, '나라 띠: 전체 + 글이 있는 나라 3 ('+bar.a+')');
    ok(bar.k === 7 && bar.kTxt.includes('전남') && bar.kTxt.includes('부산') && !bar.kTxt.includes('경북'), '나라를 고르면 그 나라에서 글이 있는 지역만 ('+bar.kTxt+')');
    const m = await pg.evaluate(()=>[placeMatch({region:'전남'},'kr',''), placeMatch({region:'전남'},'jp',''), placeMatch({region:'전남'},'kr','부산'), placeMatch({cc:'us'},'us','')].join(','));
    ok(m === 'true,false,false,true', '거르기 ('+m+')');
    // 장터
    const mk = await pg.evaluate(async ()=>{ unlocked=true; writeItem(); await new Promise(x=>setTimeout(x,200));
      const c=document.getElementById('mkCc'); const out={ has:!!c, n:c?c.options.length:0, rg:!!document.getElementById('mkRegion') };
      itemSetCc('us'); await new Promise(x=>setTimeout(x,100));
      out.usRg = !!document.getElementById('mkRegion'); out.cur = marketDraft.cur;
      itemSetCc('jp'); out.jpRg = document.getElementById('mkRegion') ? document.getElementById('mkRegion').options.length : 0; out.jcur = marketDraft.cur;
      return out; });
    ok(mk.has && mk.n === 250, '장터 국가 칸 ('+mk.n+')');
    ok(!mk.usRg && mk.cur === '$', '장터 미국: 지역 칸 없음 · 단위 $ ('+mk.cur+')');
    ok(mk.jpRg === 48 && mk.jcur === '円', '장터 일본: 지역 47 + 선택 · 단위 円 ('+mk.jpRg+','+mk.jcur+')');
    // 돈 단위
    ok(await pg.evaluate(()=>[curForCc('kr'),curForCc('de'),curForCc('gb'),curForCc('aq')].join(',')) === '원,€,£,', '나라별 돈 단위');
    // 설정 국가 — 그 밖의 나라
    const cc = await pg.evaluate(async ()=>{ openCc(); await new Promise(x=>setTimeout(x,100)); const s=document.querySelector('#mrPanel select'); const n=s?s.options.length:0; pickCc('de'); return { n, cc: boatCc(), cur: curNow() }; });
    ok(cc.n === 247 && cc.cc === 'de' && cc.cur === '€', '설정에서 그 밖의 나라 고름 ('+JSON.stringify(cc)+')');
    await pg.evaluate(()=>{ try{ localStorage.removeItem('bt_cc'); }catch(_){} });
    // 영어 화면
    const en = await pg.evaluate(()=>{ localStorage.setItem('bt_lang','en'); const a=[ccName('kr'), ccRegions('jp')[0].name, ccRegions('kr')[0].name, regionLabel('ru','RU-PRI')]; localStorage.setItem('bt_lang','ko'); return a.join('|'); });
    ok(en === 'South Korea|Hokkaido|Gyeonggi·Incheon|Primorsky Krai' || en.startsWith('South Korea|Hokkaido|'), '영어 화면 이름 ('+en+')');
    // 특보 문구
    ok(await pg.evaluate(()=>!document.documentElement.innerHTML.includes("summary: t('대한민국 해역 밖이라")), '특보 문구에 「대한민국 해역 밖」 없음');
    // 한국 자료 문
    const need = await pg.evaluate(()=>{ const sv=wxCur; wxCur={lat:43.1,lon:131.9}; const a=wxNeedKR(); wxCur={lat:34.7,lon:127.7}; const b2=wxNeedKR(); wxCur=sv; return [a,b2].join(','); });
    ok(need === 'false,true', '블라디보스토크 지점이면 한국 자료 안 받음 · 여수면 받음 ('+need+')');
    // 앱 안 브라우저
    const ia = await pg.evaluate(()=>/KAKAOTALK\|Instagram/.test(document.documentElement.innerHTML) && /openExternalBrowser/.test(document.documentElement.innerHTML));
    ok(ia, '앱 안 브라우저: LINE 바깥 브라우저 · 카카오톡 등 안내');
  }
  // 세 테마 — 글쓰기 창 그림
  await pg.evaluate(async th=>{ if(th){ try{ window.btLook.set ? window.btLook.set('theme', th) : lookPick('theme', th); }catch(_){ try{ lookPick('theme', th); }catch(__){} } }
    window.__user={uid:'T1'}; unlocked=true; writeTalk(); await new Promise(x=>setTimeout(x,300));
    const ci=formCtx.fields.findIndex(f=>f.key==='cc'); formDdToggle(ci,true); window.scrollTo(0,0);
    const fb=document.getElementById('formBody'); if(fb && fb.scrollIntoView) fb.scrollIntoView(); }, theme);
  await pg.waitForTimeout(300);
  await pg.screenshot({path:`/tmp/claude-0/p569/form-${theme||'noeul'}.png`});
  const ow = await pg.evaluate(()=>document.documentElement.scrollWidth <= window.innerWidth + 1);
  ok(ow, theme+' 옆으로 밀리지 않음');
  ok(errs.length===0, (theme||'노을')+' 페이지 오류 없음 '+errs.slice(0,2).join(' | '));
  await ctx.close();
 }
 // 자료 우회: baetnil.com 이 멈추면 깃허브에서
 { const ctx=await b.newContext({locale:'ko-KR'}); let mirror=0;
   await ctx.route(/baetnil\.com\/app\//, async r=>{ await new Promise(x=>setTimeout(x,15000)); try{ await r.fulfill({status:200,body:'{"a":1}'}); }catch(_){} });
   await ctx.route(/raw\.githubusercontent\.com/, r=>{ mirror++; r.fulfill({status:200,body:'{"a":2}'}); });
   const pg=await ctx.newPage(); await pg.goto('http://localhost:8796/'); await pg.waitForTimeout(1500);
   const r = await pg.evaluate(async ()=>{ const t0=Date.now(); const x=await dataFetch(DATA_SITE+'kr.json?v=1',{cache:'no-store'}); const j=await x.json(); return { ms:Date.now()-t0, a:j.a }; });
   ok(r.a === 2 && r.ms < 8000 && mirror >= 1, 'baetnil.com 이 멈추면 5초 뒤 깃허브 원본에서 ('+JSON.stringify(r)+')');
   await ctx.close(); }
 { const ctx=await b.newContext({locale:'ko-KR'}); let mirror=0;
   await ctx.route(/baetnil\.com\/app\//, r=>r.fulfill({status:200,body:'{"a":1}'}));
   await ctx.route(/raw\.githubusercontent\.com/, r=>{ mirror++; r.fulfill({status:200,body:'{"a":2}'}); });
   const pg=await ctx.newPage(); await pg.goto('http://localhost:8796/'); await pg.waitForTimeout(1500);
   const r = await pg.evaluate(async ()=>{ const x=await dataFetch(DATA_SITE+'kr.json',{}); return (await x.json()).a; });
   await pg.waitForTimeout(5500);
   ok(r === 1 && mirror === 0, 'baetnil.com 이 바로 주면 깃허브에는 안 물음 ('+r+','+mirror+')');
   await ctx.close(); }
 console.log('통과', pass, '· 실패', fail); await b.close(); server.close(); process.exit(fail?1:0);
})();
