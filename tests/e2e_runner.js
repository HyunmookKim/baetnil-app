/* 뱃일 — 아이폰 시뮬레이터 전체 기능 자동 검사 (6.0)
 *
 * ★ 스토어에 나가는 앱에는 들어가지 않는다. 깃허브 맥 기계가 시뮬레이터용 빌드를 만들 때만
 *   ios/App/App/public/index.html 에 이 파일을 끼워 넣고, 애플에 올리는 빌드 전에는 다시 뺀다
 *   (ios-release.yml 의 「검사 파일이 섞이지 않았는가」 단계가 확인한다).
 *
 * 하는 일 — 앱 화면 안에서 앱의 함수와 단추를 차례로 눌러 본다.
 *   [baetnil-e2e] OK <이름>         통과
 *   [baetnil-e2e] FAIL <이름> — 까닭  실패
 *   [baetnil-e2e] SHOT <이름>       깃허브 맥이 이 줄을 보고 화면 사진을 찍는다
 *   [baetnil-e2e] BG <초>           깃허브 맥이 앱을 뒤로 보냈다가 <초> 뒤에 다시 연다
 *   [baetnil-e2e] NATIVE <이름>     깃허브 맥이 6초 뒤 사진을 찍고 앱을 껐다 다시 켠다(네이티브 창 닫기)
 *   [baetnil-e2e] DONE <통과>/<전체>
 * 앱이 스스로 다시 켜지는 단계(첫 설정·언어 바꾸기·계정 삭제)가 있어서, 어디까지 했는지는
 * localStorage 'e2e_state' 에 남기고 다시 켜지면 이어서 한다.
 */
(function(){
  'use strict';
  var TAG = '[baetnil-e2e] ';
  // full · quick — 아이패드와 작은 아이폰(SE)은 계정을 만들지 않고 화면만 훑는다
  // ★ 5.10 — 사장님: 작은 아이폰·아이패드도 기능 전체를 누른다. 모든 기기 full.
  var MODE_OLD = (function(){
    try{
      var u = navigator.userAgent || '';
      if(/iPad/.test(u) || (/Macintosh/.test(u) && (navigator.maxTouchPoints || 0) > 1)) return 'quick';
      if(Math.min(screen.width, screen.height) <= 400) return 'quick';   // 아이폰 16e·17(390~402)은 작은 쪽
    }catch(_){}
    return 'full';
  })();
  var MODE = 'full';
  var KEY = 'e2e_state';
  function load(){ try{ return JSON.parse(localStorage.getItem(KEY) || 'null'); }catch(_){ return null; } }
  function keep(s){ try{ localStorage.setItem(KEY, JSON.stringify(s)); }catch(_){} }
  var S = load();
  if(!S){
    var r = Date.now().toString(36);
    S = { i:0, ok:0, fail:0, run:r,
          a:{ em:'e2e-'+r+'-a@baetnil.com', pw:'E2e!'+r+'Aa9' },
          b:{ em:'e2e-'+r+'-b@baetnil.com', pw:'E2e!'+r+'Bb9' } };
    keep(S);
    console.log(TAG + 'ACCOUNTS ' + S.a.em + ' ' + S.b.em + ' mode=' + MODE);
  }
  // ★ 6.0 — 앱의 console.log 는 파일로 돌리면 한참 모였다가 한꺼번에 나온다(2회째: 사진이 전부 마지막 화면).
  //   그래서 같은 줄을 앱 안 Documents/e2e_cmd.txt 에도 적는다. 깃허브 맥은 이 파일을 곧바로 읽는다.
  var FS = null; try{ FS = window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.Filesystem; }catch(_){}
  // ★ 5.15 — 안드로이드 에뮬레이터에서도 돈다. 안드로이드는 깃허브 기계가 logcat 으로 줄을 읽고,
  //   사진 답(e2e_ack.txt)은 못 준다(앱 문서 폴더를 밖에서 못 씀) — 그래서 사진은 기다리지 않고 3초만 쉰다.
  var PLAT = 'web'; try{ PLAT = window.Capacitor.getPlatform(); }catch(_){}
  var fq = Promise.resolve();
  function fileLog(line){
    if(!FS) return;
    fq = fq.then(function(){
      return FS.appendFile({ path:'e2e_cmd.txt', directory:'DOCUMENTS', data: line + '\n', encoding:'utf8' })
        .catch(function(){ return FS.writeFile({ path:'e2e_cmd.txt', directory:'DOCUMENTS', data: line + '\n', encoding:'utf8' }); });
    }).catch(function(){});
  }
  function log(m){ console.log(TAG + m); fileLog(TAG + m); }
  function sleep(ms){ return new Promise(function(r){ setTimeout(r, ms); }); }
  async function until(fn, ms, what){
    var t0 = Date.now();
    while(Date.now() - t0 < (ms || 15000)){
      try{ var v = fn(); if(v) return v; }catch(_){}
      await sleep(250);
    }
    throw new Error('기다려도 안 됨: ' + (what || fn.toString().slice(0, 80)));
  }
  function $(q){ return document.querySelector(q); }
  function txt(q){ var e = $(q); return e ? (e.innerText || e.textContent || '') : ''; }
  function setv(id, v){
    var e = document.getElementById(id);
    if(!e) throw new Error('#' + id + ' 칸이 없음');
    e.value = v; e.dispatchEvent(new Event('input', {bubbles:true})); e.dispatchEvent(new Event('change', {bubbles:true}));
  }
  // 사진을 찍었다는 답(Documents/e2e_ack.txt)이 올 때까지 화면을 그대로 둔다
  async function shot(name){
    log('SHOT ' + name);
    if(!FS || PLAT === 'android'){ await sleep(PLAT === 'android' ? 3000 : 2500); return; }
    var t0 = Date.now();
    while(Date.now() - t0 < 20000){
      try{
        var r = await FS.readFile({ path:'e2e_ack.txt', directory:'DOCUMENTS', encoding:'utf8' });
        if(String(r && r.data || '').trim() === name) return;
      }catch(_){}
      await sleep(300);
    }
    console.log(TAG + 'INFO 사진 답 없음 ' + name);
  }
  // 앱의 확인 창(ask)이 뜨면 「확인」 쪽으로 답한다
  var autoYes = true;
  setInterval(function(){
    try{ if(autoYes && typeof tellIsOpen === 'function' && tellIsOpen()) tellDone(true); }catch(_){}
  }, 400);
  window.confirm = function(){ return true; };
  window.alert = function(m){ log('alert: ' + m); };
  // 앱 화면이 앱 밖(구글 페이지 등)으로 넘어가는지 지켜본다 — 동생분이 본 고장
  var HOME = location.origin;
  window.addEventListener('beforeunload', function(){ log('UNLOAD ' + location.href); });
  // 오류 자국을 모은다
  var ERRS = [];
  var _ce = console.error;
  console.error = function(){ try{ ERRS.push([].slice.call(arguments).join(' ')); }catch(_){} return _ce.apply(console, arguments); };
  function errsSince(n){ return ERRS.slice(n).filter(function(x){ return /baetnil-err/.test(x); }); }

  // 작은 사진(빨간 점) — 사진 붙이기 검사에 쓴다
  function dot(){
    var c = document.createElement('canvas'); c.width = 64; c.height = 48;
    var g = c.getContext('2d'); g.fillStyle = '#c33'; g.fillRect(0,0,64,48); g.fillStyle = '#fff'; g.fillText('E2E', 18, 28);
    return c.toDataURL('image/jpeg', 0.8);
  }
  async function agreeIfAsked(){
    await sleep(600);
    if($('#mrPanel .agchk')){ agreeAll(); doAgree(); await sleep(800); }
  }
  // ★ 5.15 — 회원가입은 따로 된 화면: 「회원가입」 → 약관 동의 → 이메일·비밀번호·비밀번호 확인 → 가입하기.
  //   사람이 누르는 순서 그대로 누른다 (단추를 글자로 찾아 누른다).
  function tapBtn(label){
    // ★ 화면 언어가 영어일 때도 찾는다 (18회째 — 영어로 바꾼 뒤 「로그인」 을 못 찾아 테스트 계정이 안 지워졌다)
    var tr = (typeof t === 'function') ? t(label) : label;
    var b = [].slice.call(document.querySelectorAll('#mrPanel button')).find(function(x){ var s = x.textContent.trim(); return s === label || s === tr; });
    if(!b) throw new Error('「' + label + '」 단추 없음 — 화면: ' + txt('#mrPanel').slice(0, 80));
    b.click();
  }
  async function emailLogin(acc, isNew){
    openAccount(); await sleep(400);
    if(isNew){
      tapBtn('회원가입');
      await agreeIfAsked();
      await until(function(){ return !!$('#suPw2'); }, 10000, '동의 뒤 회원가입 화면 (화면: ' + txt('#mrPanel').slice(0, 60) + ')');
      setv('suEm', acc.em); setv('suPw', acc.pw); setv('suPw2', acc.pw);
      tapBtn('가입하기');
    } else {
      setv('acEm', acc.em); setv('acPw', acc.pw);
      tapBtn('로그인');
      await agreeIfAsked();
    }
    await until(function(){ return window.__user && window.__user.email === acc.em; }, 30000,
      '로그인 상태 (acMsg: ' + txt('#acMsg') + ' / suMsg: ' + txt('#suMsg') + ' / 칸 밑: ' + txt('#mrPanel .ferr.on') + ')');
  }
  async function signOut(){
    if(!window.__user) return;
    await doSignOut();
    await until(function(){ return !window.__user; }, 15000, '로그아웃');
  }
  function unlock(){ try{ if(!unlocked){ unlocked = true; if(typeof applyLock === 'function') applyLock(); } }catch(_){} }
  function newest(arr, pred){ var a = (arr || []).filter(pred || function(){ return true; }); return a[a.length - 1]; }

  // ─────────────────────────────── 단계들 ───────────────────────────────
  var STEPS = [];
  function step(name, fn, opt){ STEPS.push({ name:name, fn:fn, opt:opt || {} }); }

  step('부팅 — 파이어베이스 붙기', async function(){
    await until(function(){ return /붙었습니다/.test(String(window.__boot || '')) && window.__auth; }, 60000, '__boot=' + window.__boot);
  });
  step('첫 설정 화면', async function(){
    if(typeof setupDone === 'function' && setupDone()) return;
    if(typeof openSetup === 'function' && !$('#mrPanel.open')) openSetup();
    await sleep(800); await shot('01-first-setup');
    setupPick('lang', 'ko'); setupPick('cc', 'kr');
    S.i++; keep(S);                    // 다시 켜진 뒤 다음 단계로
    log('OK 첫 설정 화면'); S.ok++; keep(S);
    setupSave();                       // 앱이 스스로 다시 켜진다
    await sleep(60000);
  }, { reloads:true });
  step('환영 화면 넘기기', async function(){
    await sleep(1500);
    if($('#mrPanel.open') && /이메일로 시작하기/.test(txt('#mrPanel'))){ await shot('02-welcome'); skipWelcome(); }
  });
  step('로그인 화면 — 단추가 다 있는가', async function(){
    await signOut();
    // 앱이 막 켜졌을 때 첫 화면(환영)이 늦게 떠서 로그인 화면을 덮을 수 있다(5회째 아이패드) — 로그인 칸이 보일 때까지 다시 연다
    await until(function(){ if(!$('#acEm')) openAccount(); return !!$('#acEm'); }, 15000, '로그인 화면');
    await sleep(600); await shot('03-login');
    if(!$('.lgbtn.lg-a')) throw new Error('애플 단추 없음');
    if(!$('.lgbtn.lg-g')) throw new Error('구글 단추 없음');
    if(!$('#acEm') || !$('#acPw')) throw new Error('이메일 칸 없음');
    if(!/비밀번호 찾기/.test(txt('#mrPanel'))) throw new Error('비밀번호 찾기 없음');
    if(!/회원가입/.test(txt('#mrPanel'))) throw new Error('회원가입 단추 없음');
    if($('#suPw2')) throw new Error('로그인 화면에 비밀번호 확인 칸이 있음');
  });
  // ★ 5.15 — 키보드가 입력칸을 가리는가 (안드로이드 15 이상에서 여러 앱이 겪는 문제 — Capacitor #8166).
  //   안드로이드에서는 깃허브 기계가 칸을 손가락처럼 눌러 키보드를 띄운다(TAP). 아이폰 시뮬레이터는 누를 길이 없어 사진만.
  // ★ 5.15 — 키보드가 입력칸을 가리는가 (안드로이드 15 이상 — Capacitor #8166).
  //   안드로이드에서는 깃허브 기계가 칸을 손가락처럼 눌러 키보드를 띄운다(TAP).
  //   3회째: 키보드가 떴는데 웹뷰가 안 줄었다(보이는 높이 915/924) → 5.15 에서 MainActivity 가 키보드만큼 웹뷰를 줄인다.
  //   이제는 「키보드가 뜨면 보이는 높이가 준다」 와 「누른 칸이 키보드 위에 있다」 둘 다 본다. 로그인 비밀번호 칸(아래쪽)도 본다.
  async function kbdCheck(id, shotName){
    var el = $('#' + id);
    if(!el) throw new Error('#' + id + ' 칸 없음');
    el.scrollIntoView({ block:'end' }); await sleep(600);
    var r = el.getBoundingClientRect();
    var h0 = window.innerHeight;
    var hd = document.querySelector('header'); var pad0 = hd ? getComputedStyle(hd).paddingTop : '';
    // ★ 7회째 — 머리줄 글씨가 시계·배터리 줄에 겹쳤다(키보드와 상관없이). 앱 안에서는 시계 줄이 안 보이므로
    //   머리줄 위 여백을 알려 주고, 바깥(e2e_emu_loop.py)에서 웹뷰 자리와 합쳐 본다.
    log('TOPCHK ' + (parseFloat(pad0) || 0) + ' ' + (window.devicePixelRatio || 1) + ' ' + id + '-키보드전');
    await sleep(3000);
    log('TAP ' + Math.round(r.left + r.width / 2) + ' ' + Math.round(r.top + r.height / 2) + ' ' + (window.devicePixelRatio || 1) + ' ' + window.innerWidth + ' ' + window.innerHeight);
    // ★ 5.16 — 키보드가 뜨면 화면(웹뷰)은 그대로, 누른 칸만 스크롤로 키보드 위에 올라와야 한다.
    //   아래 탭 줄은 키보드에 가려져야 한다(위로 따라 올라오면 안 된다 — 5.15 사장님 지적).
    //   키보드 높이는 앱 껍데기가 알려 준 값(window.__kbdH)으로 본다. 에뮬레이터는 처음 띄울 때 몇 초 걸린다 — 12초까지 기다린다.
    var tb = document.getElementById('tabbar');
    var tb0 = tb ? Math.round(tb.getBoundingClientRect().bottom) : -1;
    // ★ 13회째 — 에뮬레이터 「응답 없음」 창을 닫는 사이에 누름이 빗나갔다. 6초 안에 칸이 안 잡히면 한 번 더 누른다.
    var tw = Date.now();
    while(Date.now() - tw < 6000 && document.activeElement !== el) await sleep(300);
    if(document.activeElement !== el){
      log('INFO ' + id + ' 칸이 안 잡혀 한 번 더 누름');
      var rr = el.getBoundingClientRect();
      log('TAP ' + Math.round(rr.left + rr.width / 2) + ' ' + Math.round(rr.top + rr.height / 2) + ' ' + (window.devicePixelRatio || 1) + ' ' + window.innerWidth + ' ' + window.innerHeight);
    }
    await sleep(1500);
    // ★ 5.34 — 안드로이드 14 에뮬레이터: 손가락 누름이 바로 위 칸(suPw)에 잡히고 그 사이 키보드가 떠 화면이 줄었다(#90).
    //   두 번째 누름도 빗나가면, 키보드는 이미 떠 있으므로 칸만 앱 안에서 잡아 「키보드가 칸을 가리나」 를 본다.
    if(document.activeElement !== el){
      log('INFO ' + id + ' — 누름이 ' + ((document.activeElement && document.activeElement.id) || '다른 곳') + ' 에 잡힘, 칸을 앱 안에서 잡음');
      try{ el.focus(); }catch(_){}
      await sleep(1200);
    }
    var t0 = Date.now();
    // ★ 5.34 — 안드로이드 14 이하는 키보드가 뜨면 화면(웹뷰)이 줄어든다(MainActivity 5.27 — 그래야 칸이 안 가려짐).
    //   그때는 앱 껍데기가 키보드 높이를 0 으로 준다. 「줄어든 만큼」 이 키보드 높이다.
    while(Date.now() - t0 < 12000 && !((window.__kbdH || 0) > 100) && !(h0 - window.innerHeight > 100)) await sleep(300);
    await sleep(900);
    var h1 = window.innerHeight;
    var andVer = parseInt((navigator.userAgent.match(/Android (\d+)/) || [])[1] || '0', 10);
    // 화면이 줄어드는 방식은 안드로이드 14 이하에서만 맞다. 15 이상에서 줄면 예전처럼 실패로 본다.
    var rsMode = andVer > 0 && andVer <= 14 && (h0 - h1 > 100) && !((window.__kbdH || 0) > 100);
    var kb = rsMode ? 0 : (window.__kbdH || 0);
    var kbTop = h1 - kb;
    var r2 = el.getBoundingClientRect();
    var tb1 = tb ? Math.round(tb.getBoundingClientRect().bottom) : -1;
    log('INFO 키보드(' + id + ') — 눌린 칸=' + (document.activeElement && document.activeElement.id) + ' 키보드 높이=' + Math.round(kb) + ' 화면 높이=' + h1 + '/' + h0 + ' 칸 아래끝=' + Math.round(r2.bottom) + ' 키보드 윗줄=' + Math.round(kbTop) + ' 탭 줄 아래끝=' + tb0 + '→' + tb1);
    await shot(shotName);
    if(!document.activeElement || document.activeElement.id !== id) throw new Error(id + ' 칸을 눌렀는데 입력칸이 안 잡힘');
    if(rsMode){
      // 안드로이드 14 이하 — 화면이 줄었다. 탭 줄은 감춰져야 한다(키보드 위로 따라 올라오지 않게 — 5.26 kbdrs).
      log('INFO 키보드(' + id + ') — 화면이 줄어드는 방식(안드로이드 14 이하) ' + h0 + ' → ' + h1);
      if(tb && tb.getBoundingClientRect().height > 0) throw new Error('화면이 줄었는데 아래 탭 줄이 키보드 위에 보임');
    }else{
      if(!(kb > 100)) throw new Error('키보드가 떴는데 앱이 키보드 높이를 못 받음 (' + Math.round(kb) + ')');
      if(Math.abs(h1 - h0) > 2) throw new Error('키보드가 뜨니 화면이 줄었음 (' + h0 + ' → ' + h1 + ') — 줄이지 말고 스크롤해야 함');
      if(tb && Math.abs(tb1 - tb0) > 2) throw new Error('아래 탭 줄이 키보드를 따라 움직였음 (' + tb0 + ' → ' + tb1 + ')');
    }
    if(r2.bottom > kbTop + 2) throw new Error('키보드가 ' + id + ' 칸을 가림 (칸 아래끝 ' + Math.round(r2.bottom) + ' > 키보드 윗줄 ' + Math.round(kbTop) + ')');
    var hdb = hd ? hd.getBoundingClientRect().bottom : 0;
    if(r2.top < hdb - 2) throw new Error(id + ' 칸이 머리줄 밑으로 올라가 숨었음 (칸 윗끝 ' + Math.round(r2.top) + ' < 머리줄 아래끝 ' + Math.round(hdb) + ')');
    // ★ 키보드가 뜬 동안에도 머리줄 위 여백이 그대로인지 본다
    var pad1 = hd ? getComputedStyle(hd).paddingTop : '';
    log('INFO 머리줄 위 여백 ' + pad0 + ' → ' + pad1);
    log('TOPCHK ' + (parseFloat(pad1) || 0) + ' ' + (window.devicePixelRatio || 1) + ' ' + id + '-키보드뜸');
    await sleep(3000);
    if(pad0 !== pad1) throw new Error('키보드가 뜨니 머리줄 위 여백이 바뀜 (' + pad0 + ' → ' + pad1 + ') — 글씨가 시계 줄 밑으로 들어감');
    try{ el.blur(); }catch(_){}
    await sleep(1200);
    var t1 = Date.now();
    while(Date.now() - t1 < 8000 && (window.__kbdH || 0) > 0) await sleep(300);
    var spc = document.getElementById('kbdSpacer');
    log('INFO 키보드 내린 뒤 — 키보드 높이=' + Math.round(window.__kbdH || 0) + ' 덧붙인 여백=' + (spc ? spc.style.height : '없음'));
    if(spc && parseFloat(spc.style.height) > 0) throw new Error('키보드를 내렸는데 스크롤용 여백이 남음 (' + spc.style.height + ')');
  }
  // ★★★ 5.34 — 안드로이드: 아래 탭 줄이 내비게이션 줄(세 단추·제스처 막대) 밑으로 들어가지 않는가.
  //   14 이하도 화면 끝까지 그리게 바꿨다(EdgeToEdge.enable). 앱이 내비게이션 줄 높이를 웹에 알려 줘야 탭 줄이 비켜 간다.
  step('아래 탭 줄이 내비게이션 줄을 비키는가', async function(){
    if(PLAT !== 'android'){ log('INFO 아래 탭 줄 — 안드로이드만'); return; }
    switchTab('home'); await sleep(800);
    var t0 = Date.now();
    while(Date.now() - t0 < 8000 && !document.documentElement.classList.contains('sabn')) await sleep(300);
    var sab = parseFloat(document.documentElement.style.getPropertyValue('--sabn')) || 0;
    var tb = document.getElementById('tabbar');
    var bs = tb ? tb.querySelectorAll('button') : [];
    var lowest = 0; for(var i = 0; i < bs.length; i++){ var r = bs[i].getBoundingClientRect(); if(r.height > 0) lowest = Math.max(lowest, r.bottom); }
    var H = window.innerHeight;
    log('INFO 아래 내비게이션 줄 ' + sab + ' · 탭 단추 아래끝 ' + Math.round(lowest) + ' · 화면 높이 ' + H + ' · 탭 줄 아래끝 ' + (tb ? Math.round(tb.getBoundingClientRect().bottom) : -1));
    await shot('02b-tabbar-bottom');
    if(!(sab > 0)) throw new Error('앱이 내비게이션 줄 높이를 웹에 안 알려 줌');
    if(lowest > H - sab + 1) throw new Error('탭 단추가 내비게이션 줄 밑으로 들어감 (단추 아래끝 ' + Math.round(lowest) + ' > ' + Math.round(H - sab) + ')');
  });
  step('회원가입·로그인 화면 — 키보드가 칸을 가리지 않는가', async function(){
    openAccount(); await sleep(400);
    tapBtn('회원가입');
    await agreeIfAsked();
    await until(function(){ return !!$('#suPw2'); }, 10000, '회원가입 화면');
    await sleep(600); await shot('03b-signup');
    if(PLAT !== 'android'){ openAccount(); return; }
    await kbdCheck('suPw2', '03c-signup-keyboard');
    openAccount(); await sleep(600);
    // 5.74 #176 — 로그인 화면이 다시 그려지는 찰나에 봐서 「칸 없음」 이 났다(2초 뒤 사진에는 멀쩡함). 보일 때까지 기다린다
    await until(function(){ if(!$('#acPw')) openAccount(); return !!$('#acPw'); }, 10000, '로그인 화면 비밀번호 칸');
    await sleep(600);
    await kbdCheck('acPw', '03d-login-keyboard');
    openAccount();
  });
  step('메일로 회원가입 (A)', async function(){
    await emailLogin(S.a, true);
    if(location.origin !== HOME) throw new Error('앱 밖으로 넘어감: ' + location.href);
    S.a.uid = window.__user.uid; keep(S);
    await shot('04-signed-up');
  });
  step('로그아웃', async function(){ await signOut(); openAccount(); await sleep(500); await shot('05-signed-out'); });
  step('비밀번호 찾기 메일', async function(){
    openAccount(); await sleep(300); setv('acEm', S.a.em);
    doPwReset();
    await until(function(){ return /보냈습니다/.test(txt('#acMsg')); }, 20000, '재설정 메일 (acMsg: ' + txt('#acMsg') + ')');
  });
  step('다시 로그인 (A)', async function(){ await emailLogin(S.a, false); await shot('06-signed-in'); });
  step('배 등록', async function(){
    unlock();
    // 로그인 뒤 앱이 계정 화면을 늦게 다시 열 수 있다(8회째) — 배 등록 칸이 보일 때까지 다시 연다
    await sleep(1500);
    // ★ 11회째 아이패드 — 배 등록 칸이 한 번 보인 뒤에 계정 화면이 늦게 다시 덮었다.
    //   그래서 칸이 2초 동안 그대로 있을 때까지 다시 연다. 값을 넣기 직전에도 한 번 더 본다.
    var steady = 0;
    await until(function(){
      if(!$('#nbName')){ steady = 0; openBoatSetup(); return false; }
      return ++steady >= 8;   // 0.25초마다 보니 8번 = 2초
    }, 30000, '배 등록 화면');
    await sleep(500); await shot('07-boat-setup');
    if(!$('#nbName')){ openBoatSetup(); await until(function(){ return !!$('#nbName'); }, 10000, '배 등록 화면(다시)'); }
    setv('nbName', '자동검사배');
    try{ mapS.pick = { lat:34.7404, lon:127.7449 }; }catch(_){}
    createBoat();
    await until(function(){ return boats.some(function(b){ return b.name === '자동검사배'; }) && currentBoatId; }, 15000, '배 목록');
    S.boat = String(currentBoatId); keep(S);
  });
  step('배 이름 고치기', async function(){
    boatField('name', '자동검사배2');
    await until(function(){ return curBoat().name === '자동검사배2'; }, 5000);
  });
  step('적재표 — 칸 만들기', async function(){
    unlock(); switchTab('boat'); setBoatSubTab('stow'); await sleep(800);
    try{ if(typeof lkLocked !== 'undefined' && lkLocked) toggleLkLock(); }catch(_){}
    var l = lkAdd({ x:8, y:30, w:18, h:14 }, '선실', '검사칸');
    if(!l) throw new Error('칸이 안 만들어짐 (lkCanEdit=' + (typeof lkCanEdit === 'function' && lkCanEdit()) + ')');
    S.locker = l.id; keep(S);
    await shot('08-stow');
  });
  step('적재표 — 물품 넣기(사진 포함)', async function(){
    openLocker(S.locker); await sleep(600);
    setv('fName', '검사물품'); setv('fQty', '2');
    formPhotos.push(dot()); if(typeof renderPhotoPreview === 'function') renderPhotoPreview();
    addItem();
    var it = await until(function(){ return items.find(function(x){ return x.name === '검사물품'; }); }, 30000, '물품');
    S.item = it.id; keep(S);
    await until(function(){ var x = items.find(function(y){ return y.id === S.item; }); return x && x.photos && x.photos.length; }, 30000, '사진 붙음');
    await shot('09-item');
  });
  step('적재표 — 물품 지우기·되살리기', async function(){
    deleteItem(S.item);
    await until(function(){ return !items.some(function(x){ return x.id === S.item; }); }, 5000, '지워짐');
    restoreItem(S.item);
    await until(function(){ return items.some(function(x){ return x.id === S.item; }); }, 5000, '되살아남');
  });
  step('장비 넣기', async function(){
    unlock(); switchTab('boat'); setBoatSubTab('gear'); setGearSub('gear'); await sleep(500);
    var n = maint.length; addGear();
    await until(function(){ return maint.length > n; }, 5000);
    mrField('name', '검사엔진'); mrSaveClose(); await shot('10-gear');
  });
  step('정비수첩 쓰기', async function(){
    unlock(); goMaint('mlog'); await sleep(400);
    var n = maint.length; addMlog({ title:'엔진오일 교체(자동검사)' });
    await until(function(){ return maint.length > n; }, 5000);
    mrSaveClose(); await shot('11-mlog');
  });
  step('수리 적기', async function(){
    unlock(); goMaint('repair'); await sleep(400);
    try{ if(typeof repairView !== 'undefined' && repairView === 'map') mrToggleView('repair'); }catch(_){}
    var n = (repair || []).length; repairAdd();
    await until(function(){ return (repair || []).length > n; }, 5000);
    mrSaveClose();
  });
  step('연료 적기', async function(){
    unlock(); goMaint('fuel'); await sleep(400);
    var n = fuel.length; addFuel();
    await until(function(){ return fuel.length > n; }, 5000);
    mrField('liters', '30'); mrSaveClose(); await shot('12-fuel');
  });
  step('도면 열기', async function(){
    switchTab('boat'); setBoatSubTab('stow'); await sleep(500);
    try{ dgPickBuiltin('plan'); }catch(e){ throw new Error('dgPickBuiltin: ' + e.message); }
    await sleep(800); await shot('13-plan');
    try{ var ov = document.getElementById('dgPick'); if(ov) ov.remove(); }catch(_){}
  });
  step('항해 — 기록 시작과 항적', async function(){
    unlock(); goVoyage(); await sleep(500);
    var n = voyage.length; addVoyage();
    await until(function(){ return voyage.length > n; }, 5000);
    S.voy = String(newest(voyage).id); keep(S);
    await until(function(){ return typeof trkNow !== 'undefined' && trkNow && trkNow.vid; }, 30000, '항적 켜짐');
    // ★ 5.38 — 위치를 받는 곳이 기록 장치 하나가 되면서, 앱은 **화면이 보일 때만** 5초마다 쌓인 점을 가져와 그린다.
    //   기록을 시작하면 앱이 배터리 설정 화면(「앱 배터리 사용량」)을 띄워 뱃일 화면이 가려진다(#102 fail-20 사진).
    //   가려진 동안은 점이 기록 장치 파일에 쌓이는지 보고, 그 점이 앱으로 오는지는 다음 단계(뒤로 보냈다 돌아오기)에서 본다.
    //   실패하면 그때 상태를 남긴다 (예전 「지금 0」 은 기다리기 **전** 수였다)
    var TP = window.Capacitor.Plugins.BaetnilTrack, stNow = null;
    async function stPoll(){ try{ stNow = await Promise.race([TP.status(), sleep(3000).then(function(){ return null; })]); }catch(_){ stNow = null; } }
    try{
      var t0 = Date.now();
      while(true){
        if(trkNow.pts && trkNow.pts.length >= 3) break;
        if(document.visibilityState !== 'visible'){
          await stPoll();
          // 기록 장치 파일 한 줄은 약 100바이트 — 세 점이 넘게 쌓였는가
          if(stNow && stNow.running && Number(stNow.bytes) >= 300){
            log('INFO 화면이 가려진 동안 기록 장치 파일에 쌓임 ' + stNow.bytes + '바이트 (앱 그리기는 화면이 보일 때)');
            S.hiddenStart = true; keep(S);
            break;
          }
        }
        if(Date.now() - t0 > 60000) throw new Error('기다려도 안 됨: 점이 쌓임');
        await sleep(1000);
      }
    }
    catch(e){
      var d = {};
      try{ ['nat','id','pad','bufGot','bufAdd','sat','net','old','mock','often','part'].forEach(function(k){ d[k] = trkNow[k]; });
           d.pts = (trkNow.pts || []).length; d.cnt = trkNow.cnt; }catch(_){}
      try{ d.timer = (typeof trkLiveDrainTimer !== 'undefined') ? !!trkLiveDrainTimer : 'none'; }catch(_){}
      try{ d.draining = (typeof trkDraining !== 'undefined') ? trkDraining : 'none'; }catch(_){}
      try{ d.vis = document.visibilityState; }catch(_){}
      try{ var P = window.Capacitor.Plugins.BaetnilTrack; d.st = await Promise.race([P.status(), sleep(3000).then(function(){ return 'timeout'; })]); }catch(x){ d.st = 'err ' + x; }
      log('INFO 점이 안 쌓일 때 상태 ' + JSON.stringify(d));
      throw new Error(e.message + ' (지금 ' + d.pts + ')');
    }
    S.pts1 = trkNow.pts.length; keep(S);
    await shot('14-track');
  });
  step('항해 — 앱을 뒤로 보냈다가 돌아와도 항적이 이어지는가', async function(){
    var before = (trkNow && trkNow.pts) ? trkNow.pts.length : 0;
    log('BG 30'); await sleep(45000);
    await until(function(){ return trkNow && trkNow.pts && trkNow.pts.length > before + 2; }, 30000,
      '뒤에 있던 동안 점 (전 ' + before + ', 지금 ' + ((trkNow&&trkNow.pts)?trkNow.pts.length:0) + ')');
  });
  // 5.10 — 거짓 위치 거르기: 시뮬레이터 위치는 iOS 가 「소프트웨어가 만든 위치」 로 표시한다.
  //   그 표시를 그대로 두면 앱이 그 점을 버려야 한다(mock 수가 늘고 점은 안 는다).
  step('항해 — 거짓 위치는 버리는가', async function(){
    // ★ 5.15 — 안드로이드 에뮬레이터의 위치(adb emu geo fix)는 「가짜 위치 앱」 표시가 안 붙는 진짜 GPS 로 들어온다.
    //   그래서 이 단계는 안드로이드 에뮬레이터로는 확인할 길이 없다 — 통과로 치지 않고 따로 적는다.
    if(PLAT === 'android'){ log('INFO 거짓 위치 — 안드로이드 에뮬레이터로는 확인 불가 (아이폰 검사로 확인)'); return; }
    var m0 = Number(trkNow.mock) || 0, p0 = trkNow.pts.length;
    window.__e2eKeepMock = true;
    try{ await until(function(){ return (Number(trkNow.mock) || 0) >= m0 + 3; }, 30000, '거짓 위치 버림 (버린 수 ' + ((Number(trkNow.mock)||0) - m0) + ')'); }
    finally{ window.__e2eKeepMock = false; }
    var grew = trkNow.pts.length - p0;
    log('INFO 거짓 위치 버린 수 ' + ((Number(trkNow.mock)||0) - m0) + ' · 그동안 늘어난 점 ' + grew);
    if(grew > 1) throw new Error('거짓 위치인데 점이 ' + grew + '개 늘었음');
  });
  // ★★★ 5.34 — 아이폰이 기록 중에 앱을 꺼도 기록 장치가 다시 살아나는가 (사장님: 「아이폰 똑바로 되는 거 맞아?」)
  //   깃허브 맥이 앱을 끄고(simctl terminate) 150초 기다린다. 그동안 위치는 계속 움직인다(초속 5m → 750m).
  //   ① 앱이 켜질 때 기록 장치가 웹 화면보다 먼저 스스로 이어 붙었는가(relaunch) — 꼭 되어야 한다.
  //   ② 꺼져 있던 동안 아이폰이 앱을 뒤에서 다시 깨워 점을 쌓았는가 — 시뮬레이터가 큰 위치 변화 알림을
  //      실제 폰처럼 주는지는 알 수 없어 숫자만 남긴다(실제 폰 확인 필요).
  step('항해 — 아이폰이 앱을 꺼도 기록 장치가 다시 켜지는가 (끔)', async function(){
    if(PLAT !== 'ios'){ log('INFO 앱 끄기 — 아이폰 시뮬레이터에서만 (안드로이드는 START_STICKY)'); return; }
    S.killAt = Date.now(); S.killPts = trkNow.pts.length; S.killMock = Number(trkNow.mock) || 0;
    S.i++; keep(S);
    log('KILL 150');
    await sleep(240000);
  }, { reloads:true });
  step('항해 — 다시 켠 뒤 항적이 이어지는가', async function(){
    if(PLAT !== 'ios' || !S.killAt) return;
    var P = window.Capacitor.Plugins.BaetnilTrack;
    var st = null; try{ st = await P.status(); }catch(_){}
    log('INFO 다시 켠 뒤 기록 장치 running=' + (st && st.running) + ' relaunch=' + (st && st.relaunch));
    if(!(st && st.relaunch)) throw new Error('앱이 켜질 때 기록 장치가 스스로 이어 붙지 않음');
    // ★ 5.35 — 5.34 검사(#36)에서 아이폰 16e·아이패드가 여기서 실패했다. 기록 장치는 되살아났는데(relaunch=true),
    //   아이폰이 앱을 **뒤에서** 깨운 그 순간(끈 지 150초가 되기 전)에 이 단계가 돌아,
    //   「끈 뒤 150초 넘은 점」 을 60초만 기다리다 끝났다(바깥 손은 그때 아직 자고 있었다 — 줄이 한꺼번에 읽힘).
    //   그래서 먼저 150초가 지나 앱이 앞으로 나올 때까지 기다린 뒤 새 점을 본다.
    var bgWoke = document.visibilityState !== 'visible';
    log('INFO 이 단계가 시작된 때: 끈 뒤 ' + Math.round((Date.now() - S.killAt) / 1000) + '초 · ' + (bgWoke ? '뒤에서(아이폰이 깨움)' : '앞에서'));
    await until(function(){ return Date.now() > S.killAt + 152000 && document.visibilityState === 'visible'; }, 240000, '앱이 앞으로 나옴');
    await until(function(){ return trkNow && trkNow.pts && trkNow.pts.some(function(p){ return Date.parse(p.t) > S.killAt + 150000; }); },
      90000, '다시 켠 뒤 새 점');
    var during = trkNow.pts.filter(function(p){ var t = Date.parse(p.t); return t > S.killAt + 5000 && t < S.killAt + 145000; }).length;
    log('INFO 꺼져 있던 150초 동안 쌓인 점 ' + during + ' · 끄기 전 ' + S.killPts + ' · 지금 ' + trkNow.pts.length
        + ' · 거짓 위치로 버린 수 +' + ((Number(trkNow.mock) || 0) - (S.killMock || 0)));
    await shot('14b-track-after-kill');
  });
  step('항해 — 입항하면 항적이 멈추고 남는가', async function(){
    openMR('voyage', S.voy); await sleep(400);
    arriveNow();
    await until(function(){ return !(typeof trkNow !== 'undefined' && trkNow && trkNow.vid); }, 20000, '항적 멈춤');
    var v = getMR('voyage', S.voy);
    await until(function(){ return v && v.trk && v.trk.length >= 2; }, 10000, '항해에 항적 저장');
    await shot('15-voyage-done');
  });
  // ★★★ 5.50 — 예정 항해에서 「출항했습니다」 → 「출항 기록」 을 누르면 앱이 꺼졌다 (사장님, 2026-10-14)
  //   지난 날짜의 예정 항해(사장님 화면: 10/7 17:30 예정을 10/14 에 기록)를 사람이 누르는 순서 그대로 누른다.
  //   ① 기록 중인 항해가 없을 때 ② 다른 항해를 기록하는 중일 때 — 두 경우 다 본다.
  async function planGo(tag){
    unlock(); goVoyage(); await sleep(500);
    var d = new Date(); d.setDate(d.getDate() - 7);
    var p2 = function(n){ return String(n).padStart(2, '0'); };
    var n = voyage.length; addPlan(d.getFullYear() + '-' + p2(d.getMonth() + 1) + '-' + p2(d.getDate()));
    await until(function(){ return voyage.length > n; }, 5000);
    var v = newest(voyage); v.timeOut = '17:30'; saveMR(); openMR('voyage', v.id); await sleep(600);
    var b = [].slice.call(document.querySelectorAll('#mrPanel button')).find(function(x){ return /출항했습니다/.test(x.textContent); });
    if(!b) throw new Error('「출항했습니다」 단추 없음');
    log('INFO 출항했습니다 누름 (' + tag + ')');
    b.click();
    await until(function(){ return !isPlan(getMR('voyage', v.id)); }, 15000, '예정이 항해일지로 바뀜');
    await until(function(){ return typeof trkNow !== 'undefined' && trkNow && String(trkNow.vid) === String(v.id); }, 30000, '항적 켜짐');
    await sleep(8000);   // 안드로이드가 전경 서비스를 못 올리면 5~10초 안에 앱을 죽인다 — 그 뒤까지 살아 있는가
    var st = null; try{ st = await window.Capacitor.Plugins.BaetnilTrack.status(); }catch(_){}
    log('INFO 출항 뒤 기록 장치 ' + JSON.stringify(st));
    return v;
  }
  step('항해 — 예정에서 출항했습니다 (기록 중인 항해 없음)', async function(){
    var v = await planGo('기록 없음'); S.plan1 = String(v.id); keep(S);
    await shot('15b-plan-start');
  });
  step('항해 — 예정에서 출항했습니다 (다른 항해 기록 중)', async function(){
    var v = await planGo('기록 중');
    openMR('voyage', v.id); await sleep(400);
    arriveNow();
    await until(function(){ return !(typeof trkNow !== 'undefined' && trkNow && trkNow.vid); }, 20000, '항적 멈춤');
  });
  // ★ 5.50 — 지난 예정을 「예정 시각으로 기록」 하면 날짜·시각이 그대로 남고 항적은 안 켜진다
  step('항해 — 지난 예정을 예정 시각으로 기록', async function(){
    unlock(); goVoyage(); await sleep(500);
    var d = new Date(); d.setDate(d.getDate() - 7);
    var p2 = function(n){ return String(n).padStart(2, '0'); };
    var day = d.getFullYear() + '-' + p2(d.getMonth() + 1) + '-' + p2(d.getDate());
    var n = voyage.length; addPlan(day);
    await until(function(){ return voyage.length > n; }, 5000);
    var v = newest(voyage); v.timeOut = '17:30'; saveMR(); openMR('voyage', v.id); await sleep(600);
    autoYes = false;
    try{
      planStart();
      await until(function(){ return typeof tellIsOpen === 'function' && tellIsOpen(); }, 5000, '고르는 창');
      await shot('15c-plan-choice');
      tellDone('plan');
      await until(function(){ return !isPlan(getMR('voyage', v.id)); }, 5000, '항해일지로 바뀜');
    } finally { autoYes = true; }
    var w = getMR('voyage', v.id);
    if(w.date !== day || w.timeOut !== '17:30') throw new Error('날짜·시각이 바뀜 ' + w.date + ' ' + w.timeOut);
    await sleep(3000);
    if(typeof trkNow !== 'undefined' && trkNow && String(trkNow.vid) === String(v.id)) throw new Error('항적이 켜짐');
  });
  step('승선 이력 종이', async function(){
    crewCvExport();
    // ★ 5.15 — 승선 이력은 서버에서 항해를 찾아온 뒤에 뜬다. 에뮬레이터는 1.5초 안에 못 받는다 → 15초까지 기다린다.
    await until(function(){ return $('#mrPanel .paperfr') || (typeof tellIsOpen === 'function' && tellIsOpen()); }, 15000, '종이도 안내도 안 뜸');
    await sleep(600); await shot('16-crewcv');
  });
  // ★ 12회째 작은 아이폰 — 날씨 서버가 한 번 대답을 안 해 「날씨를 불러오지 못했습니다」 가 떴다.
  //   앱은 「다시 시도」 단추를 내주고 있었다(맞는 동작). 검사는 그 단추를 눌러 한 번 더 기다린다.
  async function wxWait(pred, ms, what){
    var t0 = Date.now(), tried = 0;
    while(Date.now() - t0 < ms){
      try{ if(pred()) return true; }catch(_){}
      if(/불러오지 못했습니다|Could not load|Не удалось|読み込めませんでした/.test(txt('#weatherList')) && tried < 3){
        tried++; log('INFO 날씨를 못 받아 다시 시도 ' + tried);
        try{ wxData = null; renderWeather(); }catch(_){}
        await sleep(3000);
      }
      await sleep(250);
    }
    throw new Error('기다려도 안 됨: ' + what);
  }
  step('날씨·물때 — 여수', async function(){
    wxCur = { id:'e2e1', name:'여수', lat:34.7404, lon:127.7449 }; wxData = null;
    switchTab('home'); setHomeSub('weather');
    await wxWait(function(){ return wxData && /물때|만조|간조/.test(txt('#weatherList')); }, 60000, '여수 물때');
    await shot('17-wx-yeosu');
  });
  step('날씨·물때 — 도쿄', async function(){
    wxCur = { id:'e2e2', name:'東京', lat:35.62, lon:139.77 }; wxData = null; setHomeSub('weather');
    await wxWait(function(){ return wxData && wxData.key === (wxCur.lat+','+wxCur.lon) && /만조|간조/.test(txt('#weatherList')); }, 60000, '도쿄 물때');
    // ★ 6.0 — 1회째는 1000km 떨어진 한국 관측소 물때를 보고도 통과했다. 가까운 일본 관측소인지 본다.
    var sp = nearestTideSpot();
    if(!sp || !(sp.dist <= 150)) throw new Error('도쿄 물때가 먼 관측소 것 (' + (sp ? sp.name + ' ' + Math.round(sp.dist) + 'km' : '없음') + ')');
    log('INFO 도쿄 물때 관측소: ' + sp.name + ' ' + Math.round(sp.dist) + 'km');
    await shot('18-wx-tokyo');
  });
  step('날씨·물때 — 블라디보스토크(EOT20)', async function(){
    wxCur = { id:'e2e3', name:'Владивосток', lat:43.11, lon:131.88 }; wxData = null; setHomeSub('weather');
    await wxWait(function(){ return wxData && wxData.key === (wxCur.lat+','+wxCur.lon) && /EOT20/.test(txt('#weatherList')); }, 60000, 'EOT20 표시');
    await shot('19-wx-vlad');
  });
  step('다리 통과높이', async function(){
    wxCur = { id:'e2e1', name:'여수', lat:34.7404, lon:127.7449 }; wxData = null; setHomeSub('weather');
    await wxWait(function(){ return wxData; }, 60000, '여수 날씨(다리 칸)');
    quickClrInput('20'); await sleep(800);
    if(!/통과|배 높이/.test(txt('#weatherList'))) throw new Error('다리 칸 결과 없음');
    await shot('20-bridge');
  });
  step('체크리스트', async function(){
    setHomeSub('check'); await sleep(600);
    var el = $('#checkList [onclick^="toggleCheck("]') || $('[onclick^="toggleCheck("]');
    if(!el) throw new Error('체크 항목 없음');
    el.click(); await sleep(400); await shot('21-check');
  });
  step('달력', async function(){ setHomeSub('cal'); await sleep(800); await shot('22-cal'); });
  step('커뮤니티 — 글쓰기(사진 포함)', async function(){
    unlock(); switchTab('community'); setComSub('talk'); await sleep(800);
    writeTalk(); await sleep(600);
    // ★ 5.69 — 칸을 번호가 아니라 이름(key)으로 찾는다. 「국가」 칸이 생겨 제목이 ff2 → ff3 으로 밀렸다.
    var fi = function(k){ return ((formCtx && formCtx.fields) || []).findIndex(function(f){ return f.key === k; }); };
    var o0 = $('#fp' + fi('kind') + ' .fopt'); if(o0) o0.click();
    var oc = $('#fp' + fi('cc') + ' .fopt'); if(oc) oc.click();
    var o1 = $('#fp' + fi('region') + ' .fopt'); if(o1) o1.click();
    var 제목 = 'ff' + fi('title'), 본문 = 'ff' + fi('doc');
    setv(제목, '[자동검사] 지워질 글 ' + S.run);
    if(typeof QL !== 'undefined' && QL[본문]){ QL[본문].setText('자동 검사가 올린 글입니다. 곧 지워집니다.'); }
    try{ richInsert(본문, [{ t:'photo', v:dot() }]); }catch(_){}
    formOk();
    var po = await until(function(){ return (talkList || []).find(function(x){ return String(x.title || '').indexOf(S.run) >= 0; }); }, 30000, '글 올라감');
    S.post = String(po.id); keep(S);
    await shot('23-post');
  });
  step('커뮤니티 — 댓글', async function(){
    writeTalkComment(S.post); await sleep(500);
    setv('ff0', '자동검사 댓글'); formOk();
    // ★ 13회째 아이패드 — 댓글은 화면에 달렸는데 목록(talkList)의 댓글 수가 아직 안 바뀌어 실패했다.
    //   글 화면에 댓글이 보이면 달린 것이다. 둘 중 하나면 통과로 본다.
    await until(function(){
      var p = (talkList || []).find(function(x){ return String(x.id) === S.post; });
      if(p && Number(p.cmtN) > 0) return true;
      return /자동검사 댓글/.test(txt('#mrPanel')) || /자동검사 댓글/.test(txt('body'));
    }, 30000, '댓글');
  });
  step('장터 — 물건 올리기(사진 포함)', async function(){
    unlock(); setComSub('market'); await sleep(600);
    writeItem(); await sleep(500);
    setv('mkTitle', '[자동검사] 물건 ' + S.run);
    try{ itemSet('free', true); }catch(_){}
    marketDraft.photos = [dot()];
    await itemSave();
    await until(function(){ return /자동검사/.test(txt('#mrPanel') + txt('body')); }, 20000, '장터');
    await sleep(2500);   // ★ 사진 올리기가 끝난 뒤 물건 화면이 늦게 열려 다음 단계 화면을 덮는다(안드로이드 3회째)
    await shot('24-market');
  });
  // ★★ 5.27 — 사장님: 「자동검사글은 언제 지울래」 → 「그래 1 2 다해라」
  //   ① 올린 것이 제대로 올라갔는지 보고 **그 자리에서 바로** 지운다 (검사 끝까지 두지 않는다)
  //   ② 검사 계정이 올린 것에는 e2e 표가 달려 다른 사람 목록에 안 나온다 — 표가 달렸는지도 본다
  step('장터 — 표 확인 후 바로 지우기', async function(){
    var m = await until(function(){ return (marketList || []).find(function(x){ return String(x.title || '').indexOf(S.run) >= 0; }); }, 20000, '장터 물건 찾기');
    if(m.e2e !== true) throw new Error('검사 표(e2e)가 안 달림');
    try{ closeMR(); }catch(_){}
    await delItem(m.id);
    await until(function(){ return !(marketList || []).some(function(x){ return String(x.id) === String(m.id); }); }, 20000, '장터 물건 지워짐');
    // 목록을 클라우드에서 새로 받아 봐도 없어야 한다
    listRefresh('market'); await sleep(2500);
    await until(function(){ return !(marketList || []).some(function(x){ return String(x.id) === String(m.id); }); }, 20000, '새로 받아도 없음');
  });
  step('장터·정박지 사진 붙이기 함수(고친 것)', async function(){
    var out = await resizePhotos([dot()]);
    if(!Array.isArray(out) || !out.length) throw new Error('resizePhotos 가 사진을 안 돌려줌');
  });
  step('정박지 올리기', async function(){
    // 장터 글이 열린 채면 글쓰기 화면이 안 뜰 때가 있다(5회째) — 닫고 들어가서, 이름 칸이 보일 때까지 기다린다
    unlock(); try{ closeBoat(); }catch(_){} switchTab('community'); setComSub('spots'); await sleep(800);
    // ★ 22회째 큰 아이폰 — 이름 칸이 한 번 보인 뒤, 앞 단계(장터)의 물건 화면이 늦게 열려 덮었다.
    //   배 등록과 같이 칸이 2초 동안 그대로 있을 때까지 다시 열고, 값을 넣기 직전에도 한 번 더 본다.
    function openSpotForm(){
      try{ if(typeof closeMR === 'function') closeMR(); }catch(_){}
      try{ writeSpot(); }catch(_){}
      try{ spotPickCtx.draft = spotPickCtx.draft || {}; spotPickCtx.draft.lat = 34.73; spotPickCtx.draft.lon = 127.74; spotForm(); }catch(_){}
    }
    var steadySp = 0;
    await until(function(){
      if(!$('#spName')){ steadySp = 0; openSpotForm(); return false; }
      return ++steadySp >= 8;   // 0.25초마다 보니 8번 = 2초
    }, 30000, '정박지 이름 칸');
    await sleep(300);
    if(!$('#spName')){ openSpotForm(); await until(function(){ return !!$('#spName'); }, 10000, '정박지 이름 칸(다시)'); }
    setv('spName', '[자동검사] 정박지 ' + S.run);
    await spotSave();
    await sleep(2000); await shot('25-spot');
  });
  step('정박지 — 표 확인 후 바로 지우기', async function(){
    var sp = await until(function(){ return (spotList || []).find(function(x){ return String(x.name || '').indexOf(S.run) >= 0; }); }, 20000, '정박지 찾기');
    if(sp.e2e !== true) throw new Error('검사 표(e2e)가 안 달림');
    try{ closeMR(); }catch(_){}
    await delSpot(sp.id);
    await until(function(){ return !(spotList || []).some(function(x){ return String(x.id) === String(sp.id); }); }, 20000, '정박지 지워짐');
  });
  step('다른 배 보기', async function(){ switchTab('others'); await sleep(1500); await shot('26-others'); });
  step('뉴스', async function(){ switchTab('home'); setHomeSub('news'); await sleep(2500); await shot('27-news'); });
  step('백업 파일 저장', async function(){
    var n = ERRS.length;
    await backupData(); await sleep(1500);
    var F = window.Capacitor.Plugins.Filesystem, found = false;
    for(var d of ['DOCUMENTS','DATA']){
      try{ var r = await F.readdir({ path:'Baetnil/backup', directory:d }); if(r && r.files && r.files.length){ found = d; break; } }catch(_){}
    }
    if(!found) throw new Error('백업 파일이 안 생김');
    S.bkdir = found; keep(S);
    if(errsSince(n).length) throw new Error(errsSince(n).join(' / '));
  });
  step('백업 되살리기', async function(){
    var F = window.Capacitor.Plugins.Filesystem;
    var r = await F.readdir({ path:'Baetnil/backup', directory:S.bkdir });
    var nm = (r.files[0].name || r.files[0]);
    var f = await F.readFile({ path:'Baetnil/backup/' + nm, directory:S.bkdir, encoding:'utf8' });
    var json = f.data;
    unlock();
    restoreData({ target:{ files:[ new File([json], 'b.json', { type:'application/json' }) ], value:'' } });
    await sleep(4000);
    if(!items.some(function(x){ return x.name === '검사물품'; })) throw new Error('되살린 뒤 물품이 없음');
  });
  // ★ 5.59 — R8(코드 줄이기)을 다시 켰다(구글 2027-02 DEX 25%). 사장님: 「켜는데 모든 문제가 없을때만 올려라」.
  //   5.48 때 R8 이 캐퍼시터 주석을 지워 항적을 켜자마자 앱이 꺼졌다(권한을 묻는 자리 getPermissionState).
  //   그래서 앱이 쓰는 네이티브 부품을 **하나도 빼지 않고** 실제로 한 번씩 부른다 — 권한 묻기·알림 걸고 지우기·파일 쓰고 읽기 등.
  //   부품이 없거나, 10초 안에 답이 없거나, R8 탓으로 보이는 오류(NullPointer·ClassNotFound·NoSuchMethod …)가 나면 실패.
  //   거절(권한 없음·지원 안 함 같은 보통 거절)은 통과 — 앱이 꺼지지 않고 답을 돌려줬다는 뜻이다.
  //   앱이 꺼지면 이 단계에서 줄이 끊겨 바깥 손(e2e_emu_loop.py)이 멈춤으로 잡는다.
  step('네이티브 부품 — 하나씩 불러 보기 (R8)', async function(){
    var P = (window.Capacitor && window.Capacitor.Plugins) || {};
    var BAD = /NullPointer|null object|ClassNotFound|NoSuchMethod|NoSuchField|AbstractMethod|IncompatibleClassChange|annotation|not implemented|UNIMPLEMENTED/i;
    var probs = [], seen = [];
    function wait(pr, ms){ return Promise.race([ Promise.resolve(pr).then(function(v){ return { ok:true, v:v }; }, function(e){ return { ok:false, e:e }; }),
      new Promise(function(r){ setTimeout(function(){ r({ ok:false, timeout:true }); }, ms || 10000); }) ]); }
    async function call(plug, fn, arg, mustResolve){
      var name = plug + '.' + fn;
      var p = P[plug];
      if(!p || typeof p[fn] !== 'function'){ probs.push(name + ' 없음'); return null; }
      var r = await wait(p[fn](arg));
      if(r.timeout){ probs.push(name + ' 답 없음(10초)'); return null; }
      if(!r.ok){
        var m = String((r.e && (r.e.message || r.e.code)) || r.e).slice(0, 160);
        if(BAD.test(m) || mustResolve) probs.push(name + ' — ' + m);
        seen.push(name + ' 거절(' + m.slice(0, 60) + ')');
        return null;
      }
      seen.push(name + ' OK');
      return r.v;
    }
    var android = PLAT === 'android';
    // 앱 정보
    var inf = await call('App', 'getInfo', undefined, true);
    if(inf && inf.id !== 'kr.baetnil.app') probs.push('App.getInfo id=' + inf.id);
    // 파일 — 쓰고 읽고 지우기
    await call('Filesystem', 'writeFile', { path:'r8probe.txt', directory:'CACHE', data:'뱃일 R8', encoding:'utf8' }, true);
    var rd = await call('Filesystem', 'readFile', { path:'r8probe.txt', directory:'CACHE', encoding:'utf8' }, true);
    if(rd && rd.data !== '뱃일 R8') probs.push('Filesystem.readFile 내용이 다름');
    await call('Filesystem', 'deleteFile', { path:'r8probe.txt', directory:'CACHE' }, true);
    await call('Filesystem', 'checkPermissions', undefined, true);
    // 진동
    await call('Haptics', 'impact', { style:'LIGHT' }, true);
    // 폰이 거는 알림 — 권한 묻기 · 하루 뒤로 하나 걸고 · 걸렸는지 보고 · 지우기
    var lnPerm = await call('LocalNotifications', 'checkPermissions', undefined, true);
    var NID = 990059;
    await call('LocalNotifications', 'schedule', { notifications:[{ id:NID, title:'뱃일 자동검사', body:'R8', schedule:{ at:new Date(Date.now() + 864e5) }, extra:{ bt:'e2e' } }] }, true);
    // ★ 5.60 — 아이폰은 schedule 이 알림을 걸기 **전에** 답한다(@capacitor/local-notifications 7.0.7
    //   LocalNotificationsPlugin.swift: center.add(…) 는 비동기, call.resolve 는 바로). 그리고 알림 권한이
    //   없으면 애플이 그 알림을 받지 않는다(add 가 오류) — 시뮬레이터는 권한을 안 준 채로 돈다.
    //   그래서 아이폰은 ① 권한이 있을 때만 「목록에 있어야 한다」를 따지고 ② 잠깐씩 다시 본다.
    //   안드로이드는 권한과 상관없이 걸리므로 예전 그대로 바로 따진다.
    var lnMust = android || (lnPerm && lnPerm.display === 'granted');
    var lnHas = false, pend = null;
    for(var li = 0; li < (android ? 1 : 6); li++){
      if(li) await new Promise(function(r){ setTimeout(r, 500); });
      pend = await call('LocalNotifications', 'getPending', undefined, true);
      lnHas = !!(pend && (pend.notifications || []).some(function(n){ return Number(n.id) === NID; }));
      if(lnHas) break;
    }
    if(pend && !lnHas){
      if(lnMust) probs.push('LocalNotifications — 건 알림이 목록에 없음');
      else seen.push('LocalNotifications 목록 확인 건너뜀(알림 권한 ' + (lnPerm && lnPerm.display) + ')');
    }
    await call('LocalNotifications', 'cancel', { notifications:[{ id:NID }] }, true);
    // 서버 알림(FCM)
    await call('FirebaseMessaging', 'checkPermissions', undefined, true);
    await call('FirebaseMessaging', 'isSupported', undefined, true);
    // 로그인 부품(네이티브)
    await call('FirebaseAuthentication', 'getCurrentUser', undefined, true);
    // 달력
    await call('CapacitorCalendar', 'checkAllPermissions', undefined, false);
    // 공유
    await call('Share', 'canShare', undefined, true);
    // 별점 요청 — 에뮬레이터에는 플레이 스토어가 없어 거절될 수 있다(보통 거절은 통과)
    await call('InAppReview', 'requestReview', undefined, false);
    // 위치 기록 부품 — 권한 묻는 자리(5.48 에 꺼진 곳)
    if(P.BackgroundGeolocation && typeof P.BackgroundGeolocation.checkPermissions === 'function') await call('BackgroundGeolocation', 'checkPermissions', undefined, false);
    if(android){
      // 뱃일 자체 부품
      await call('BaetnilWake', 'isHeld', undefined, true);
      await call('BaetnilWake', 'batteryFree', undefined, true);
      await call('BaetnilTrack', 'status', undefined, true);
      await call('BaetnilBars', 'setStyle', { light:false, color:'#122A44' }, true);
      try{ statusBar(); }catch(_){}
    }
    log('INFO 네이티브 부품: ' + seen.join(' · ').slice(0, 1500));
    if(probs.length) throw new Error(probs.join(' / '));
  });
  step('설정·약관·알림 화면', async function(){
    openSettings(); await sleep(500); await shot('28-settings');
    openLegal('terms'); await sleep(500); await shot('29-terms');
    openNoti(); await sleep(500); await shot('30-noti');
    if(!window.Capacitor.Plugins.FirebaseMessaging) throw new Error('알림 부품(FirebaseMessaging) 없음');
  });
  step('언어 바꾸기 — 영어', async function(){
    S.i++; keep(S); log('OK 언어 바꾸기 — 영어(누름)'); S.ok++; keep(S);
    setLang('en'); await sleep(60000);
  }, { reloads:true });
  step('영어 화면 확인 후 한국어로', async function(){
    await sleep(1500);
    if(langNow() !== 'en') throw new Error('영어로 안 바뀜');
    await shot('31-english');
    S.i++; keep(S); log('OK 영어 화면 확인 후 한국어로'); S.ok++; keep(S);
    setLang('ko'); await sleep(60000);
  }, { reloads:true });
  step('다른 계정(B) 가입', async function(){
    await sleep(1500);
    await signOut();
    await emailLogin(S.b, true);
    S.b.uid = window.__user.uid; keep(S);
  });
  step('B — 참여 코드로 신청', async function(){
    joinByCode(); await sleep(500);
    setv('ff0', S.boat); setv('ff1', '자동검사 참여 신청'); formOk();
    await sleep(3000); await shot('32-join');
  });
  // ★ 5.74 — 내보낸 회원이 되살아나던 것 (사장님: 「내보내기 했는데 왜 다시 회원으로 들어와 있지?」)
  //   진짜 서버에서 계정 둘로 본다: 받기 → B 에게 배가 보임 → 내보내기 → 서버 명단에 없음 → 옛 명단을 든 기기가 저장해도 안 살아남 → B 는 못 봄
  // 깃허브 맥의 아이폰 시뮬레이터는 계정을 바꾼 직후 서버 답이 20초를 넘길 때가 있다(#66) — 느린 것만 다시 묻고, 걸린 시간을 남긴다
  async function slowRetry(what, fn){
    for(var i = 1; ; i++){
      var t0 = Date.now();
      try{ var v = await fn(); if(i > 1 || Date.now() - t0 > 8000) log('INFO ' + what + ' ' + Math.round((Date.now() - t0) / 1000) + '초 (' + i + '번째)'); return v; }
      catch(e){ log('INFO ' + what + ' 안 됨 ' + Math.round((Date.now() - t0) / 1000) + '초 — ' + ((e && e.message) || e)); if(i >= 4) throw e; await sleep(3000); }
    }
  }
  async function serverBoat(){ var L = await slowRetry('서버 배', function(){ return window.__myBoats(); }); return (L || []).find(function(x){ return String(x.id) === S.boat; }) || null; }
  async function boatHere(){
    await until(function(){ return boats.some(function(b){ return String(b.id) === S.boat; }); }, 40000, '클라우드에서 배 받아옴');
    if(String(currentBoatId) !== S.boat) await switchBoat(S.boat);
    unlock(); await sleep(4000);
  }
  step('A — 참여 신청 수락', async function(){
    await signOut(); await emailLogin(S.a, false); await boatHere();
    var L = await slowRetry('참여 신청 목록', function(){ return window.__invites.pending(S.boat); });
    var v = (L || []).find(function(x){ return String(x.uid) === S.b.uid; });
    if(!v) throw new Error('B 의 신청이 안 보임');
    approveJoin(v.id, v.uid, '자동검사B'); await sleep(500); formOk();
    var t0 = Date.now(), sb = null;
    while(Date.now() - t0 < 30000){ sb = await serverBoat(); if(sb && sb.members[S.b.uid]) break; await sleep(1500); }
    if(!sb || !sb.members[S.b.uid]) throw new Error('서버 명단에 B 가 안 들어감');
  });
  step('B — 받아 준 배가 보이는가', async function(){
    await signOut(); await emailLogin(S.b, false); await boatHere();
    S.old = JSON.stringify(curBoat()); keep(S);          // B 기기에 남은 옛 명단 (아래에서 쓴다)
    if(await slowRetry('명단 확인', function(){ return window.__boatLeft(S.boat); })) throw new Error('회원인데 명단에 없다고 함');
    await mergeCloudBoats();
    if(!boats.some(function(x){ return String(x.id) === S.boat; })) throw new Error('회원의 배가 내려감');
    var c = await slowRetry('물품', function(){ return cloud.pullColl('items'); }); if(!c) throw new Error('회원인데 물품을 못 받음');
  });
  step('A — B 내보내기 · 서버 명단에서 정말 지워지는가', async function(){
    await signOut(); await emailLogin(S.a, false); await boatHere();
    var b = curBoat(), was = b.members[S.b.uid];
    if(!was) throw new Error('A 기기 명단에 B 가 없음');
    await removeMemberUI(S.b.uid);
    var sb = null, t0 = Date.now();
    while(Date.now() - t0 < 30000){ sb = await serverBoat(); if(sb && !sb.members[S.b.uid]) break; await sleep(1500); }
    if(!sb) throw new Error('서버 배를 못 읽음');
    if(sb.members[S.b.uid] || (sb.memberNames || {})[S.b.uid]) throw new Error('서버 명단에 아직 있음');
    if(!sb.members[S.a.uid]) throw new Error('선주가 명단에서 사라짐');
    // 옛 명단을 든 다른 기기 흉내 — 도장 없이 B 가 들어 있는 채로 저장하고 다시 받아온다
    b = curBoat(); b.members[S.b.uid] = was; b.memAt = {};
    await slowRetry('배 저장', async function(){ if(!(await saveBoatCloud(b, true))) throw new Error('저장 실패'); });
    sb = await serverBoat();
    if(sb.members[S.b.uid]) throw new Error('옛 기기가 저장하자 되살아남');
    b.members[S.b.uid] = was; b.memAt = {};
    await mergeCloudBoats();
    if(curBoat().members[S.b.uid]) throw new Error('받아오자 기기 명단에 되살아남');
    await shot('32b-removed');
  });
  step('A — 삭제한 등급 · 비운 제원이 되살아나지 않는가', async function(){
    unlock(); var b = curBoat(), r = addRank(b, '검사등급');
    setBoatSpec('engine', '검사엔진');
    if(!r) throw new Error('등급을 못 만듦');
    await slowRetry('등급 저장', async function(){ if(!(await saveBoatCloud(b, true))) throw new Error('저장 실패'); });
    var sb = await serverBoat();
    if(!sb.ranks[r.id] || sb.spec.engine !== '검사엔진') throw new Error('서버에 안 올라감');
    delRank(b, r.id); setBoatSpec('engine', '');
    await slowRetry('배 저장', async function(){ if(!(await saveBoatCloud(b, true))) throw new Error('저장 실패'); });
    await mergeCloudBoats(); sb = await serverBoat();
    if(sb.ranks[r.id] || curBoat().ranks[r.id]) throw new Error('삭제한 등급이 남음');
    if(sb.spec.engine || curBoat().spec.engine) throw new Error('비운 제원이 남음');
  });
  step('B — 내보낸 뒤에는 배 기록을 볼 수 없는가', async function(){
    await signOut(); await emailLogin(S.b, false); await sleep(4000);
    if(await serverBoat()) throw new Error('서버가 아직 배를 내줌');
    if(!(await slowRetry('명단 확인', function(){ return window.__boatLeft(S.boat); }))) throw new Error('서버 명단에 아직 있음');
    if(!boats.some(function(x){ return String(x.id) === S.boat; })) { if(!S.old) throw new Error('앞 단계에서 옛 명단을 못 남김'); boats.push(JSON.parse(S.old)); }
    currentBoatId = S.boat; window.currentBoatId = S.boat;
    var 답 = ''; for(var k = 0; k < 4 && 답 !== 'permission-denied'; k++){ try{ await cloud.pullColl('items'); 답 = '열림'; break; }catch(e){ 답 = (e && e.code) || String(e); await sleep(1500); } }
    if(답 !== 'permission-denied') throw new Error('내보낸 뒤 물품 읽기가 거절되지 않음: ' + 답);
    await mergeCloudBoats();
    if(boats.some(function(x){ return String(x.id) === S.boat; })) throw new Error('이 기기에 배가 남아 있음');
    S.old = ''; keep(S);
  });
  step('B — A 의 글 신고', async function(){
    switchTab('community'); setComSub('talk'); await sleep(2000);
    var seen = function(){
      var byId = (talkList || []).some(function(x){ return String(x.id) === S.post; });
      if(byId) return true;
      var byT = (talkList || []).find(function(x){ return String(x.title || '').indexOf(S.run) >= 0; });
      if(byT){ log('INFO A 글이 다른 번호로 보임 ' + S.post + ' → ' + byT.id); S.post = String(byT.id); keep(S); return true; }
      return false;
    };
    try{ await until(seen, 10000, 'A 글 보임'); }
    catch(e){
      // 무엇이 보였는지 남기고, 사람이 하듯 목록을 새로 받아 본다
      log('INFO 글판 ' + (talkList || []).length + '개 · 찾는 글 ' + S.post + ' · 앞 3개 ' + (talkList || []).slice(0,3).map(function(x){ return x.id; }).join(','));
      listRefresh('talk');
      await until(seen, 20000, 'A 글 보임 (새로 받은 뒤)');
    }
    reportTalk(S.post); await sleep(500);
    var o = $('#fp0 .fopt'); if(o) o.click();
    formOk();
    await until(function(){ var p = talkList.find(function(x){ return String(x.id) === S.post; }); return p && p.reports && p.reports[S.b.uid]; }, 20000, '신고 들어감');
    await shot('33-report');
  });
  step('B — A 차단', async function(){
    await mutePersonUI(S.a.uid, 'A');
    if(hiddenPeople().indexOf(S.a.uid) < 0) throw new Error('차단 목록에 없음');
    openMuted(); await sleep(500); await shot('34-muted');
  });
  step('B — 계정 삭제', async function(){
    S.i++; keep(S);
    await openWipe(); await sleep(800); await shot('35-wipe');
    askWipe(); await sleep(400); setv('ff0', WIPE_WORD); formOk();
    await sleep(8000);
    log('OK B — 계정 삭제(누름)'); S.ok++; keep(S);
    await sleep(60000);
  }, { reloads:true });
  step('B 가 지워졌는가 — 다시 로그인 안 됨', async function(){
    await sleep(2000);
    if(window.__user) throw new Error('아직 로그인되어 있음');
    openAccount(); await sleep(300); setv('acEm', S.b.em); setv('acPw', S.b.pw); doEmail(false);
    await sleep(6000);
    if(!window.__user){ S.bGone = true; keep(S); }
    if(window.__user) throw new Error('지운 계정으로 로그인됨');
  });
  step('A 다시 로그인 · 배 지우기', async function(){
    await emailLogin(S.a, false);
    // ★ 5.27 — 신고 검사가 끝났으니 A 의 글을 곧바로 지운다. 댓글을 먼저 지운다 —
    //   글을 지워도 댓글은 따로 남는다(파이어스토어는 딸린 칸을 같이 지우지 않는다).
    try{
      var cs = await window.__cmt.list('community', S.post);
      for(var ci = 0; ci < (cs || []).length; ci++){
        if(String(cs[ci].by) === String(S.a.uid)) await window.__cmt.del('community', S.post, cs[ci].id);
      }
      unlock(); switchTab('community'); setComSub('talk'); listRefresh('talk');
      await until(function(){ return (talkList || []).some(function(x){ return String(x.id) === S.post; }); }, 20000, 'A 글 받아옴');
      await delTalk(S.post);
      await until(function(){ return !(talkList || []).some(function(x){ return String(x.id) === S.post; }); }, 20000, 'A 글 지워짐');
      log('INFO A 글·댓글 지움');
    }catch(e){ log('INFO A 글 바로 지우기 못함(계정 삭제 때 지워짐): ' + ((e && e.message) || e)); }
    await until(function(){ return boats.some(function(b){ return String(b.id) === S.boat; }); }, 30000, '클라우드에서 배 받아옴');
    unlock();
    askDelBoat(S.boat); await sleep(1500);
    var b = boats.find(function(x){ return String(x.id) === S.boat; });
    setv('ff0', b ? b.name : '자동검사배2'); formOk();
    await until(function(){ return !boats.some(function(x){ return String(x.id) === S.boat; }); }, 20000, '배 지워짐');
    // ★ 5.18 — 기기에서 빠진 것만 보면 안 된다. 클라우드 배 문서까지 지워졌는지 본다.
    //   전에는 여기서 바로 계정 삭제로 넘어가 클라우드 지우기가 끊겼고, 배 문서가 스무 척 넘게 남았다.
    var t0 = Date.now();
    await until(function(){ return typeof boatDelPend !== 'undefined' && !boatDelPend.has(String(S.boat)); }, 150000, '클라우드에서 배 지워짐');
    log('INFO 클라우드 배 지우기 ' + Math.round((Date.now() - t0) / 1000) + '초');
  });
  step('A — 계정 삭제(글·장터·정박지도 함께)', async function(){
    S.i++; keep(S);
    await openWipe(); await sleep(1500);
    askWipe(); await sleep(400); setv('ff0', WIPE_WORD); formOk();
    await sleep(8000);
    log('OK A — 계정 삭제(누름)'); S.ok++; keep(S);
    await sleep(60000);
  }, { reloads:true });
  step('A 가 지워졌는가', async function(){
    await sleep(2000);
    if(window.__user) throw new Error('아직 로그인되어 있음');
    S.aGone = true; keep(S);
  });
  // ── 네이티브 창 — 깃허브 맥이 사진을 찍고 앱을 다시 켠다 ──
  step('애플 로그인 — 아이폰 로그인 창이 뜨는가', async function(){
    openAccount(); await sleep(500);
    if(needAgree()){ openAgree(function(){}); await sleep(300); agreeAll(); doAgree(); await sleep(300); openAccount(); }
    S.i++; keep(S);
    log('NATIVE apple');
    doApple();
    await sleep(60000);
  }, { reloads:true });
  step('구글 로그인 — 아이폰 로그인 창이 뜨는가', async function(){
    await sleep(2000);
    openAccount(); await sleep(500);
    S.i++; keep(S);
    if(needAgree()){ openAgree(function(){}); await sleep(300); agreeAll(); doAgree(); await sleep(300); openAccount(); }
    log('NATIVE google');
    doGoogle();
    await sleep(60000);
  }, { reloads:true });
  step('공유 창', async function(){
    await sleep(2000);
    S.i++; keep(S);
    log('NATIVE share');
    saveFile('baetnil-e2e.txt', 'text/plain', 'e2e');
    await sleep(60000);
  }, { reloads:true });
  step('폰 달력에 넣기 창', async function(){
    await sleep(2000);
    var P = window.Capacitor.Plugins.CapacitorCalendar;
    if(!P) throw new Error('달력 부품 없음');
    S.i++; keep(S);
    log('NATIVE calendar');
    P.createEventWithPrompt({ title:'뱃일 자동검사', isAllDay:true, startDate:Date.now(), endDate:Date.now() + 864e5 });
    await sleep(60000);
  }, { reloads:true });

  if(MODE === 'quick'){
    // 아이패드·작은 아이폰 — 계정은 만들지 않고 화면만 훑는다
    STEPS = STEPS.filter(function(s){ return /부팅|첫 설정|환영|로그인 화면|날씨·물때 — 여수|달력$|뉴스|설정·약관/.test(s.name); });
  }

  // 시스템 권한 창(알림)은 시뮬레이터에서 미리 허락해 둘 수가 없어 화면을 막는다 — 묻는 문만 비켜 둔다.
  // (위치·사진·달력 권한은 깃허브 맥이 simctl privacy 로 미리 허락해 둔다.)
  try{ window.trkAskNoti = async function(){ return 'granted'; }; }catch(_){}
  try{ window.notiAsk = async function(){ return 'granted'; }; }catch(_){}
  // 시뮬레이터가 주는 위치는 iOS 가 「소프트웨어가 만든 위치」 로 표시한다(isSimulatedBySoftware).
  // 앱은 거짓 위치 앱을 막으려고 그런 점을 버린다 — 검사에서만 그 표시를 떼고 넘긴다.
  // (그래서 이 검사는 「거짓 위치 거르기」 자체는 재지 않는다. 보고에 그렇게 적는다.)
  try{
    if(typeof trkPush === 'function'){
      var _tp = trkPush;
      window.trkPush = function(pos){ try{ if(pos && !window.__e2eKeepMock) pos.simulated = false; }catch(_){} return _tp.apply(this, arguments); };
    }
  }catch(_){}
  // 화면이 꺼진 동안 쌓인 점(BaetnilTrack.drain)에도 거짓 위치 표시("mk":1)가 붙는다 — 검사에서만 뗀다
  try{
    var BT = window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.BaetnilTrack;
    if(BT && typeof BT.drain === 'function'){
      var _dr = BT.drain.bind(BT);
      BT.drain = function(){ return _dr.apply(null, arguments).then(function(r){
        try{ if(!window.__e2eKeepMock && r && r.pts) r.pts.forEach(function(q){ if(q) delete q.mk; }); }catch(_){}
        return r; }); };
    }
  }catch(_){}

  // ── 뒷정리 (5.18) ─────────────────────────────────────────────
  // ★ 검사가 중간에 멈추면(에뮬레이터가 굳음) 계정 삭제 단계까지 못 가서 검사 계정과 그 배가 남았다.
  //   2026-09-25 에 그렇게 계정 5개와 배가 남아 운영자 명부에 「이름 없음」 으로 떴다 (사장님 지적 9/27).
  //   그래서 ① 같은 단계에서 앱이 세 번 다시 켜졌으면(= 세 번 멈춤) ② 끝까지 갔는데 계정이 안 지워졌으면
  //   남은 계정으로 다시 로그인해 앱의 「계정 삭제」 를 그대로 부른다 — 선주인 배·글·명부·로그인 계정이 같이 지워진다.
  //   계정 삭제는 앱을 다시 켜므로, 어디까지 했는지 S 에 적고 이어서 한다.
  if(S.lastBootI === S.i){ S.sameBoot = (S.sameBoot || 0) + 1; } else { S.sameBoot = 0; S.lastBootI = S.i; }
  keep(S);
  function leftover(){ return (S.a && S.a.uid && !S.aGone) || (S.b && S.b.uid && !S.bGone); }
  async function cleanup(){
    S.cleaning = true; keep(S);
    log('INFO 뒷정리 — 남은 검사 계정을 지웁니다');
    var keys = ['b', 'a'];
    for(var j = 0; j < keys.length; j++){
      var k = keys[j], acc = S[k], K = k.toUpperCase();
      if(!acc || !acc.uid || S[k + 'Gone']) continue;
      if(S['wiped_' + k]){
        // 지우기를 눌렀고 앱이 다시 켜졌다 — 정말 지워졌는지 로그인으로 확인한다
        await sleep(3000);
        try{ await signOut(); }catch(_){}
        var still = true;
        try{ await emailLogin(acc, false); }catch(_){ still = false; }
        if(still){ log('FAIL 뒷정리 — ' + K + ' 계정이 안 지워짐'); try{ await signOut(); }catch(_){} }
        else log('OK 뒷정리 — ' + K + ' 계정 지워짐');
        S[k + 'Gone'] = true; keep(S);
        continue;
      }
      try{ await signOut(); }catch(_){}
      try{ await emailLogin(acc, false); }
      catch(e){ log('INFO 뒷정리 — ' + K + ' 로그인 안 됨 (이미 지워진 것으로 봄)'); S[k + 'Gone'] = true; keep(S); continue; }
      unlock();
      await sleep(8000);                      // 클라우드에서 배를 받아 올 틈
      S['wiped_' + k] = true; keep(S);
      try{ await doWipe(); }catch(e){ log('INFO 뒷정리 — 계정 삭제 중 오류 ' + String((e && e.message) || e).slice(0, 200)); }
      await sleep(60000);                     // 계정 삭제가 끝나면 앱이 스스로 다시 켜진다
      return;                                 // 다시 켜지면 위에서 이어서 한다
    }
    S.cleaning = false; S.cleaned = true; keep(S);
    log('CLEANUP END');
    if(S.i >= STEPS.length) log('DONE ' + S.ok + '/' + STEPS.length + ' fail=' + S.fail);
  }

  async function run(){
    await sleep(1500);
    if(S.cleaning){ await cleanup(); return; }
    if(S.sameBoot >= 3 && !S.cleaned){
      log('FAIL ' + (STEPS[S.i] ? STEPS[S.i].name : '?') + ' — 같은 단계에서 세 번 멈춤, 뒷정리로 넘어감');
      S.fail++; S.i = STEPS.length; keep(S);
      if(leftover()){ await cleanup(); return; }
      log('CLEANUP END');
      return;
    }
    while(S.i < STEPS.length){
      var st = STEPS[S.i];
      var n0 = ERRS.length, i0 = S.i;
      try{
        await st.fn();
        if(S.i !== i0){
          // 다시 켜져야 하는 단계인데 60초가 지나도 안 켜졌다
          log('FAIL ' + st.name + ' — 앱이 다시 켜지지 않음'); S.fail++; keep(S);
          continue;
        }
        var e = errsSince(n0);
        if(e.length) throw new Error('오류 자국: ' + e.join(' / ').slice(0, 300));
        log('OK ' + st.name); S.ok++;
      }catch(err){
        log('FAIL ' + st.name + ' — ' + String((err && err.message) || err).slice(0, 400));
        S.fail++;
        try{ await shot('fail-' + S.i); }catch(_){}
      }
      S.i++; keep(S);
    }
    if(leftover() && !S.cleaned){ await cleanup(); return; }
    log('DONE ' + S.ok + '/' + STEPS.length + ' fail=' + S.fail);
  }
  if(document.readyState === 'complete') run(); else window.addEventListener('load', run);
})();
