// ★ 5.65 — 「삭제된 물품」 갈래 줄이 목록 한가운데 떠서 겹치던 것 (사장님 사진 · 「고쳐」)
//   세 테마 × 위·중간·아래로 넘겨 가며: 갈래 줄이 머리줄 바로 밑에 붙는가 · 물품 줄과 겹치지 않는가 · 옛 ✕ 줄이 없는가
//   사용: node tests/trashpin565live.js /절대경로/www/index.html [사진폴더]
const { chromium } = require('playwright');
const http=require('http'), fs=require('fs'), path=require('path');
const FILE = path.resolve(process.argv[2] || 'www/index.html'); const DIR = path.dirname(FILE);
const SHOT = process.argv[3] || '';
const server = http.createServer((rq,rs)=>{ const f = rq.url==='/'?FILE:path.join(DIR, rq.url.split('?')[0]);
  fs.readFile(f,(e,d)=>{ if(e){rs.writeHead(404);rs.end();return;} rs.writeHead(200); rs.end(d); }); });
let ok=0,bad=0;
const T=(n,c,w)=>{ if(c){ok++;console.log('통과: '+n);} else{bad++;console.log('★ 실패: '+n+(w!==undefined?' — '+JSON.stringify(w).slice(0,240):''));} };
(async()=>{
  await new Promise(r=>server.listen(0,r));
  const br=await chromium.launch();
  for(const theme of ['sunset','black','light']){
    const ctx=await br.newContext({ locale:'ko-KR',viewport:{width:390,height:844},isMobile:true,hasTouch:true});
    const pg=await ctx.newPage();
    const errs=[]; pg.on('pageerror',e=>errs.push(String(e).slice(0,140)));
    await pg.goto('http://127.0.0.1:'+server.address().port+'/',{waitUntil:'networkidle'});
    await pg.waitForTimeout(900);
    await pg.evaluate(th=>{ window.tell=()=>Promise.resolve(); window.ask=()=>Promise.resolve(true);
      try{ btLook.set('theme', th); }catch(_){}
      try{skipWelcome();}catch(_){} unlocked=true; openBoatSetup(); }, theme);
    await pg.waitForTimeout(400);
    await pg.evaluate(()=>{ document.getElementById('nbName').value='시험호'; createBoat(); });
    await pg.waitForTimeout(1500);
    await pg.evaluate(()=>{
      if(!lockers.length){ try{ seedLockersIfNeeded(); }catch(_){} }
      const lk = (lockers[0] && lockers[0].id) != null ? lockers[0].id : 1;
      for(let i=0;i<30;i++) items.push({id:9000+i,name:'물품'+i,qty:1,lockerId:lk,photos:[],box:false,parentId:null,unit:''});
      maint.push({id:9101,name:'엔진오일 교환',every:180});
      save(); saveMR();
      for(let i=0;i<30;i++) deleteItem(9000+i);
      const it = maint.find(x=>x.id===9101);
      mrTrash.push({ id:'maint_'+it.id, kind:'maint', data:JSON.parse(JSON.stringify(it)), delAt:new Date().toISOString() });
      maint = maint.filter(x=>x.id!==9101); saveMR();
    });
    await pg.waitForTimeout(400);
    await pg.evaluate(()=>drawerTrash()); await pg.waitForTimeout(900);
    for(const y of [0, 400, 99999]){
      await pg.evaluate(v=>window.scrollTo(0,v), y); await pg.waitForTimeout(500);
      const r = await pg.evaluate(()=>{
        const hd=document.querySelector('header').getBoundingClientRect();
        const pb=document.querySelector('#trashBody .pinbar'); const pr=pb.getBoundingClientRect();
        // 갈래 줄과 겹치는 물품 줄이 있나 (머리줄 밑에 붙어 있을 때는 줄이 그 밑으로 지나가는 것이 맞다 — 줄 글이 갈래 줄 **아래 반쪽** 위에 그려지면 겹침)
        const mid = pr.top + pr.height/2, cx = pr.left + 30;
        const top = document.elementFromPoint(cx, mid);
        const head = document.querySelector('#trashView .trashHead');
        return { theme: document.documentElement.dataset.theme || '', hb:Math.round(hd.bottom), pt:Math.round(pr.top), ph:Math.round(pr.height),
          onChip: !!(top && top.closest('.pinbar')), headShown: head ? getComputedStyle(head).display !== 'none' : false,
          stickyTop: getComputedStyle(document.documentElement).getPropertyValue('--stickyTop').trim(),
          sx: document.documentElement.scrollWidth, vw: innerWidth };
      });
      const tag = `[${theme} · ${y===99999?'맨 아래':y+'px'}]`;
      T(`${tag} 붙일 높이가 실제 머리줄 높이다 (${r.stickyTop} = ${r.hb}px)`, r.stickyTop === r.hb + 'px', r);
      T(`${tag} 갈래 줄이 머리줄 밑에 있다 (가려지지 않는다)`, r.pt >= r.hb - 1, r);
      if(y > 0) T(`${tag} 넘기면 갈래 줄이 머리줄 바로 밑에 붙는다`, Math.abs(r.pt - r.hb) <= 2, r);
      else T(`${tag} 맨 위에서 갈래 줄이 목록 위(머리줄에서 80px 안)에 있다`, r.pt - r.hb < 80, r);
      T(`${tag} 갈래 줄 가운데를 누르면 갈래 단추가 눌린다 (물품 줄이 위에 안 덮인다)`, r.onChip, r);
      T(`${tag} 옛 ✕ 제목 줄이 안 보인다`, !r.headShown, r);
      T(`${tag} 화면이 옆으로 안 밀린다`, r.sx <= r.vw, r);
      if(SHOT) await pg.screenshot({ path: path.join(SHOT, `trash565-${theme}-${y===99999?'end':y}.png`) });
    }
    // 갈래 하나 눌러도 그대로
    await pg.evaluate(()=>setTrashSub('maint')); await pg.waitForTimeout(400);
    T(`[${theme}] 갈래를 눌러도 휴지통이 그대로 열려 있다`, await pg.evaluate(()=>getComputedStyle(document.getElementById('trashView')).display !== 'none'));
    // 닫으면 머리줄 높이를 다시 잰다
    await pg.evaluate(()=>closeTopScreen()); await pg.waitForTimeout(600);
    const c = await pg.evaluate(()=>({ st:getComputedStyle(document.documentElement).getPropertyValue('--stickyTop').trim(),
      hh: document.querySelector('header').offsetHeight + 'px' }));
    T(`[${theme}] 닫은 뒤 붙일 높이가 펴진 머리줄 높이다`, c.st === c.hh, c);
    T(`[${theme}] 페이지 오류 없음`, errs.length === 0, errs);
    await ctx.close();
  }
  await br.close(); server.close();
  console.log(`\n통과 ${ok} · 실패 ${bad}`);
  process.exit(bad?1:0);
})();
