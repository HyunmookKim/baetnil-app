// 5.63 — 진짜 브라우저: 고를 것이 6개 이상인 칸은 접혀 있다가, 누르면 바로 아래로 목록이 펼쳐진다 · 세 테마
// ★ 사장님 (2026-12-06, 새 글의 말머리·지역 사진): 「이거 왜 쫙 목록이 뜨냐 · 누르면 목록 아래로 뜨게 하는게 원래 어플들 기본」
// 근거: NN/g Listboxes vs. Dropdown Lists (5개 이하는 다 보여 줌, 5~15개 드롭다운, 15개 넘으면 찾기) · Baymard (5개 미만은 드롭다운 피함)
const { chromium } = require('playwright');
const http = require('http'), fs = require('fs'), path = require('path');
const FILE = path.resolve(process.argv[2] || '../www/index.html');
const SHOT = process.argv[3] || '';
const ROOT = path.dirname(FILE);
const server = http.createServer((rq, rs) => { const u = rq.url.split('?')[0];
  fs.readFile(u === '/' ? FILE : path.join(ROOT, u), (e, d) => { if(e){ rs.writeHead(404); rs.end(); return; } rs.writeHead(200); rs.end(d); }); });
let ok = 0, bad = 0;
const T = (n, c, w) => { if(c){ ok++; console.log('통과: ' + n); }
  else { bad++; console.log('★ 실패: ' + n + (w !== undefined ? ' — ' + JSON.stringify(w).slice(0, 300) : '')); } };
(async () => {
  await new Promise(r => server.listen(0, r));
  const br = await chromium.launch(fs.existsSync('/opt/pw-browsers/chromium-1194/chrome-linux/chrome') ? { executablePath:'/opt/pw-browsers/chromium-1194/chrome-linux/chrome' } : {});
  const errs = [];
  for(const theme of ['sunset', 'black', 'light']){
    const ctx = await br.newContext({ locale:'ko-KR', timezoneId:'Asia/Seoul', viewport:{ width:390, height:844 }, isMobile:true, hasTouch:true, deviceScaleFactor: SHOT ? 2 : 1 });
    await ctx.route(/googleapis|gstatic|firebaseio|firestore|open-meteo|openstreetmap|openseamap/, r => r.abort());
    const pg = await ctx.newPage();
    pg.on('pageerror', e => errs.push(theme + ' ' + String(e).slice(0, 160)));
    await pg.goto('http://127.0.0.1:' + server.address().port + '/', { waitUntil:'domcontentloaded' });
    await pg.waitForTimeout(1400);
    await pg.evaluate((th) => { window.alert = () => {}; window.confirm = () => true; window.ask = () => Promise.resolve(true);
      try{ skipWelcome(); }catch(_){} unlocked = true;
      try{ window.btLook.set ? window.btLook.set('theme', th) : lookPick('theme', th); }catch(_){ try{ lookPick('theme', th); }catch(__){} }
      window.__user = { uid:'t1', email:'', name:'시험' }; myBan = null;
      try{ guardEdit = () => false; }catch(_){}
      writeTalk(); }, theme);
    await pg.waitForTimeout(700);
    const 처음 = await pg.evaluate(() => {
      const L = [...document.querySelectorAll('#formBody .frow')].map(r => ({ lbl: (r.querySelector('label')||{}).textContent || '',
        dd: !!r.querySelector('.fdd'), face: (r.querySelector('.fdd .fddv b')||{}).textContent || '',
        open: r.querySelector('.fddl') ? !r.querySelector('.fddl').hidden : null }));
      return L;
    });
    const 말 = 처음.find(x => x.lbl === '말머리'), 지 = 처음.find(x => x.lbl === '지역');
    T(theme + ' ① 말머리(6개)는 접혀 있고 고른 것(질문)만 보인다', 말 && 말.dd && 말.open === false && 말.face === '질문', 말);
    T(theme + ' ② 지역(한국 10곳 — 5.69 부터 「그 밖」 은 나라로)도 접혀 있다', 지 && 지.dd && 지.open === false, 지);
    if(SHOT) await pg.screenshot({ path: path.join(SHOT, theme + '-1-shut.png') });
    // 손가락으로: 지역 단추를 누르면 바로 아래로 펼쳐진다
    await pg.locator('#formBody .frow').filter({ has: pg.locator('label', { hasText:/^지역$/ }) }).locator('.fdd').click();
    await pg.waitForTimeout(400);
    const 펼침 = await pg.evaluate(() => {
      const r = [...document.querySelectorAll('#formBody .frow')].find(x => (x.querySelector('label')||{}).textContent === '지역');
      const btn = r.querySelector('.fdd').getBoundingClientRect(), l = r.querySelector('.fddl');
      const lr = l.getBoundingClientRect();
      return { open: !l.hidden, below: lr.top >= btn.bottom - 1, n: l.querySelectorAll('.fopt').length,
               aria: r.querySelector('.fdd').getAttribute('aria-expanded') };
    });
    T(theme + ' ③ 누르면 단추 바로 아래로 지역 10개가 펼쳐진다', 펼침.open && 펼침.below && 펼침.n === 10 && 펼침.aria === 'true', 펼침);
    if(SHOT) await pg.screenshot({ path: path.join(SHOT, theme + '-2-open.png') });
    await pg.locator('#formBody .frow').filter({ has: pg.locator('label', { hasText:/^지역$/ }) }).locator('.fopt', { hasText:'제주' }).click();
    await pg.waitForTimeout(300);
    const 고름 = await pg.evaluate(() => {
      const r = [...document.querySelectorAll('#formBody .frow')].find(x => (x.querySelector('label')||{}).textContent === '지역');
      return { face: r.querySelector('.fdd .fddv b').textContent, open: !r.querySelector('.fddl').hidden, v: formVals().region };
    });
    T(theme + ' ④ 제주를 고르면 접히고 단추에 제주 · 값도 제주', 고름.face === '제주' && !고름.open && 고름.v === '제주', 고름);
    // 말머리: 이름과 설명이 같이 보인다
    await pg.locator('#formBody .frow', { hasText:'말머리' }).locator('.fdd').click();
    await pg.waitForTimeout(250);
    await pg.locator('#formBody .frow', { hasText:'말머리' }).locator('.fopt', { hasText:'항해기' }).click();
    await pg.waitForTimeout(250);
    const 말2 = await pg.evaluate(() => {
      const r = [...document.querySelectorAll('#formBody .frow')].find(x => (x.querySelector('label')||{}).textContent === '말머리');
      return { face: r.querySelector('.fdd .fddv').textContent, v: formVals().kind };
    });
    T(theme + ' ⑤ 말머리 항해기 — 이름·설명이 단추에 · 값 trip', /항해기/.test(말2.face) && /다녀온 곳/.test(말2.face) && 말2.v === 'trip', 말2);
    // 다시 누르면 닫힌다
    const dd = pg.locator('#formBody .frow', { hasText:'말머리' }).locator('.fdd');
    await dd.click(); await pg.waitForTimeout(150); await dd.click(); await pg.waitForTimeout(150);
    T(theme + ' ⑥ 한 번 더 누르면 닫힌다', await dd.getAttribute('aria-expanded') === 'false');
    // 고를 것이 5개 이하인 칸은 그대로 다 보인다 · 15개 넘으면 찾기 칸
    const 기타 = await pg.evaluate(() => {
      closeForm && closeForm();
      openForm({ title:'시험', fields:[
        { key:'a', label:'둘', type:'pick', value:'0', options:[{v:'0',name:'아니요'},{v:'1',name:'예'}] },
        { key:'b', label:'다섯', type:'pick', value:'1', options:[1,2,3,4,5].map(n=>({v:String(n),name:'다섯'+n})) },
        { key:'c', label:'스물', type:'pick', value:'', options:Array.from({length:20},(_, n)=>({v:String(n),name:'장비 '+n+(n===13?' 발전기':'')})) } ],
        onOk: () => true });
      const rows0 = [...document.querySelectorAll('#formBody .frow')];
      const res = rows0.map(r => ({ dd: !!r.querySelector('.fdd'), q: !!r.querySelector('.fddq'), face: (r.querySelector('.fdd b')||{}).textContent || '' }));
      // 칸이 하나뿐인 고르기 창(이미 눌러서 연 목록)은 접지 않는다
      closeForm && closeForm();
      openForm({ title:'계통', fields:[ { key:'g', label:'', type:'pick', value:'1', options:Array.from({length:9},(_, n)=>({v:String(n),name:'계통'+n})) } ], onOk: () => true });
      res.push({ single: !document.querySelector('#formBody .fdd') && document.querySelectorAll('#formBody .fopt').length === 9 });
      closeForm && closeForm();
      openForm({ title:'시험', fields:[
        { key:'a', label:'둘', type:'pick', value:'0', options:[{v:'0',name:'아니요'},{v:'1',name:'예'}] },
        { key:'b', label:'다섯', type:'pick', value:'1', options:[1,2,3,4,5].map(n=>({v:String(n),name:'다섯'+n})) },
        { key:'c', label:'스물', type:'pick', value:'', options:Array.from({length:20},(_, n)=>({v:String(n),name:'장비 '+n+(n===13?' 발전기':'')})) } ],
        onOk: () => true });
      return res;
    });
    T(theme + ' ⑦ 2개·5개 칸은 접지 않는다', !기타[0].dd && !기타[1].dd, 기타);
    T(theme + ' ⑦-2 칸이 하나뿐인 고르기 창(9개)은 접지 않고 바로 다 보인다', 기타[3] && 기타[3].single, 기타);
    T(theme + ' ⑧ 20개 칸은 접혀 있고 찾기 칸이 있다 · 안 고르면 「선택」', 기타[2].dd && 기타[2].q && 기타[2].face === '선택', 기타);
    await pg.locator('#formBody .frow', { hasText:'스물' }).locator('.fdd').click();
    await pg.locator('#formBody .fddq').fill('발전');
    await pg.waitForTimeout(200);
    const 찾 = await pg.evaluate(() => [...document.querySelectorAll('#fp2 .fopt')].filter(b => b.style.display !== 'none').map(b => b.textContent));
    T(theme + ' ⑨ 찾기에 「발전」 → 발전기 하나만 남는다', 찾.length === 1 && /발전기/.test(찾[0]), 찾);
    if(SHOT) await pg.screenshot({ path: path.join(SHOT, theme + '-3-search.png') });
    // 글자·바탕 대비 (흰 테마에서 안 보이는 글씨가 없게)
    const 색 = await pg.evaluate(() => { const b = document.querySelector('#formBody .fdd'); const cs = getComputedStyle(b);
      return { bg: cs.backgroundColor, fg: getComputedStyle(b.querySelector('b')).color }; });
    T(theme + ' ⑩ 단추 글씨와 바탕이 다르다', 색.bg !== 색.fg, 색);
    await ctx.close();
  }
  T('페이지 오류 없음', errs.length === 0, errs);
  await br.close(); server.close();
  console.log(`\n통과 ${ok} · 실패 ${bad}`);
  process.exit(bad ? 1 : 0);
})();
