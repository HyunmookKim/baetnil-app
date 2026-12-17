// ★ 2026-12-16 HANDOFF 12번 — 옛 앱(www/index.html) 화면을 세 테마(노을 sunset · 흰색 light · 검정 black)로 찍는다.
//   새 앱 화면과 나란히 놓고 보려고. tests/themelive.js 와 같은 방법(로컬 서버 · 캐퍼시터 흉내 · 바깥 연결 끊기).
//   찍은 것: <출력폴더>/old-<테마>-welcome.png (첫 화면) · old-<테마>-home.png (첫 화면 지난 뒤)
//   부르는 법: node ci/oldshot.js <크롬 경로> <출력폴더>
const { chromium } = require('playwright-core');
const http = require('http'), fs = require('fs'), path = require('path');
const FILE = path.resolve(__dirname, '../www/index.html'), ROOT = path.dirname(FILE);
const OUT = path.resolve(process.argv[3] || 'shots'); fs.mkdirSync(OUT, { recursive: true });
const server = http.createServer((rq, rs) => {
  const u = decodeURIComponent(rq.url.split('?')[0]);
  const f = u === '/' ? FILE : path.join(ROOT, u);
  fs.readFile(f, (e, d) => { if (e) { rs.writeHead(404); rs.end(); return; } rs.writeHead(200); rs.end(d); });
});
const sleep = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  await new Promise(r => server.listen(0, r));
  const url = 'http://127.0.0.1:' + server.address().port + '/';
  const br = await chromium.launch({ executablePath: process.argv[2] });
  for (const theme of ['sunset', 'light', 'black']) {
    for (const scr of ['welcome', 'home', 'boat', 'others', 'community', 'menu']) {   // ★ 12번 — 내 배 · 남의 배 · 커뮤니티 탭도 · ☰ 메뉴(옛 openDrawer)
      const ctx = await br.newContext({ locale: 'ko-KR', viewport: { width: 393, height: 852 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
      await ctx.route(/googleapis|gstatic|firebaseio|firestore|open-meteo/, r => r.abort());
      await ctx.addInitScript(({ theme, scr }) => {
        try { localStorage.setItem('bt_setup', 'done'); localStorage.setItem('bt_theme', theme);
          if (scr !== 'welcome') localStorage.setItem('bt_welcome', 'done'); } catch (_) {}
        window.Capacitor = { isNativePlatform: () => true, getPlatform: () => 'android',
          Plugins: { StatusBar: { setStyle: () => Promise.resolve(), setBackgroundColor: () => Promise.resolve() },
                     App: { addListener: () => Promise.resolve({ remove() {} }) } } };
      }, { theme, scr });
      const pg = await ctx.newPage();
      pg.on('pageerror', e => console.log('페이지 오류', theme, scr, String(e).slice(0, 200)));
      await pg.goto(url, { waitUntil: 'domcontentloaded' });
      await sleep(2500);
      if (scr !== 'welcome') { await pg.evaluate(() => { try { skipWelcome(); } catch (_) {} }); await sleep(1200); }
      if (scr === 'menu') { await pg.evaluate(() => { try { openDrawer(); } catch (_) {} }); await sleep(2000); }
      else if (!['welcome', 'home'].includes(scr)) { await pg.evaluate(t => { try { switchTab(t); } catch (_) {} }, scr); await sleep(2500); }
      await pg.screenshot({ path: path.join(OUT, `old-${theme}-${scr}.png`) });
      console.log('찍음', theme, scr);
      await ctx.close();
    }
  }
  await br.close(); server.close();
})().catch(e => { console.error(e); process.exit(1); });
