// 5.61 — 화면이 옆으로 넘치지 않는가 (폭 360·390·412·430 × 노을·검정·흰)
// ★ 사장님 (2026-12-02): neoapp 운영자가 baetnil.com/app/ 을 412 폭에서 열었더니 가로로 4px 넘친다고 함 → 「고쳐라」
//   원인: 기록 창 머리줄 흐림 판(::before)이 좌우 -24px 로 박혀 있었음(창 여백 20px). 5.37 의 .pinbar 와 같은 꼴.
//   여기서는 첫 화면과 주요 화면을 열고, 창을 내린 상태(흐림 판이 보일 때)까지 문서 폭이 화면 폭을 넘는지 잰다.
const { chromium } = require('playwright');
const http = require('http'), fs = require('fs'), path = require('path');
const FILE = path.resolve(process.argv[2] || '../www/index.html');
const ROOT = path.dirname(FILE);
const server = http.createServer((rq, rs) => { const u = rq.url.split('?')[0];
  fs.readFile(u === '/' ? FILE : path.join(ROOT, u), (e, d) => { if(e){ rs.writeHead(404); rs.end(); return; } rs.writeHead(200); rs.end(d); }); });
let ok = 0, bad = 0;
const T = (n, c, w) => { if(c){ ok++; console.log('통과: ' + n); }
  else { bad++; console.log('★ 실패: ' + n + (w !== undefined ? ' — ' + JSON.stringify(w).slice(0, 300) : '')); } };
const SCREENS = [
  ['첫 화면', null],
  ['오늘', `switchTab('home')`],
  ['날씨', `switchTab('home'); setHomeSub('weather')`],
  ['적재표', `switchTab('boat'); setBoatSubTab('stow')`],
  ['장비', `switchTab('boat'); setBoatSubTab('gear')`],
  ['연료', `switchTab('boat'); goMaint('fuel')`],
  ['항해일지', `switchTab('boat'); setBoatSubTab('voyage')`],
  ['엔진 가동 기록', `switchTab('boat'); goMaint('fuel'); addRun()`],
  ['남의 배', `switchTab('others')`],
  ['커뮤니티', `switchTab('community')`],
  ['설정', `openSettings()`],
  ['화면', `openLook()`]
];
(async () => {
  await new Promise(r => server.listen(0, r));
  const br = await chromium.launch(fs.existsSync('/opt/pw-browsers/chromium-1194/chrome-linux/chrome') ? { executablePath:'/opt/pw-browsers/chromium-1194/chrome-linux/chrome' } : {});
  const errs = [];
  for(const theme of ['sunset', 'black', 'light']) for(const W of [360, 390, 412, 430]){
    const ctx = await br.newContext({ viewport:{ width:W, height:900 }, isMobile:true, hasTouch:true, locale:'ko-KR' });
    await ctx.route(/googleapis|gstatic|firebaseio|firestore|open-meteo|openstreetmap|openseamap/, r => r.abort());
    const pg = await ctx.newPage();
    pg.on('pageerror', e => errs.push(theme + W + ' ' + String(e).slice(0, 120)));
    await pg.goto('http://127.0.0.1:' + server.address().port + '/', { waitUntil:'domcontentloaded' });
    await pg.waitForTimeout(1500);
    const 잰다 = async () => { await pg.evaluate(() => window.scrollTo(0, 400)); await pg.waitForTimeout(400);
      return pg.evaluate(() => ({ cw: document.documentElement.clientWidth, sw: document.documentElement.scrollWidth, iw: innerWidth })); };
    const 처음 = await 잰다();
    T(`${theme} ${W} 첫 화면 넘침 없음`, 처음.sw <= 처음.cw && 처음.iw <= W, 처음);
    await pg.evaluate((th) => { window.alert = () => {}; window.confirm = () => true; window.ask = () => Promise.resolve(true);
      try{ skipWelcome(); }catch(_){} unlocked = true; try{ lookPick('theme', th); }catch(_){}
      try{ openBoatSetup(); }catch(_){} }, theme);
    await pg.waitForTimeout(400);
    await pg.evaluate(() => { const n = document.getElementById('nbName'); if(n){ n.value = '시험호'; createBoat(); } });
    await pg.waitForTimeout(900);
    for(const [name, js] of SCREENS.slice(1)){
      await pg.evaluate((js) => { try{ closeMR && closeMR(); }catch(_){} window.scrollTo(0, 0); try{ (new Function(js))(); }catch(e){} }, js);
      await pg.waitForTimeout(500);
      const m = await 잰다();
      T(`${theme} ${W} ${name} 넘침 없음`, m.sw <= m.cw && m.iw <= W, m);
    }
    await ctx.close();
  }
  T('화면 오류 없음', errs.length === 0, errs.slice(0, 5));
  console.log('\n합계: ' + ok + '개 통과 / ' + bad + '개 실패');
  await br.close(); server.close(); process.exit(bad ? 1 : 0);
})();
