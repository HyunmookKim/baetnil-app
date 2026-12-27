// ★ 옛 앱(www/index.html)이 새 배·처음 켤 때 까는 기본값을 그대로 뽑아 새 앱에 넣는다 (빌드 때 돈다 — 손으로 옮겨 적지 않는다).
//   뽑는 것: MAINT_COMMON · MAINT_BY_TYPE(선종별 정기점검) · GRP_MAP · CHECK_DEFAULTS(출항 전 점검표) · CONTACT_COMMON · CONTACT_BY_CC · SPOT_SEED · HAT_BUILTIN
//          · SPOT_NM · SPOT_NOTE · JP_PREF · BORDER · KANA_어두 · KANA_어중 (정박지)
//   옛 앱은 이 값들을 t('…') 로 감싸 그때 말로 바꿔 깐다 → 여기서는 감싼 글자 앞에 \u0001 을 붙여 두고, 새 앱이 깔 때 I18n.t 로 바꾼다.
//   사용: node ci/seeds-extract.js  →  native/android/app/src/main/assets/i18n/seeds.json · native/ios/Baetnil/i18n/seeds.json
const fs = require('fs'), path = require('path'), vm = require('vm');
const root = path.join(__dirname, '..');
const html = fs.readFileSync(path.join(root, 'www/index.html'), 'utf8');
function grab(name){
  const i = html.indexOf('const ' + name + ' =');
  if(i < 0) throw new Error('없음: ' + name);
  let j = html.indexOf('=', i) + 1;
  while(/\s/.test(html[j])) j++;
  const open = html[j], close = open === '[' ? ']' : '}';
  let d = 0, k = j, q = null;
  for(; k < html.length; k++){
    const c = html[k];
    if(q){ if(c === '\\'){ k++; continue; } if(c === q) q = null; continue; }
    if(c === '/' && html[k+1] === '/'){ k = html.indexOf('\n', k); continue; }
    if(c === '/' && html[k+1] === '*'){ k = html.indexOf('*/', k) + 1; continue; }
    if(c === '"' || c === "'" || c === '`'){ q = c; continue; }
    if(c === open) d++; else if(c === close){ d--; if(d === 0) break; }
  }
  return html.slice(j, k + 1);
}
const names = ['MAINT_COMMON', 'MAINT_BY_TYPE', 'GRP_MAP', 'CHECK_DEFAULTS', 'CONTACT_COMMON', 'CONTACT_BY_CC',
  'SPOT_SEED', 'HAT_BUILTIN',    // 정박지 152곳(홈포트 이름 → 좌표) · 약최고고조위 기준지역 (날씨 지점)
  // ★ 커뮤니티 › 정박지 (8c) — 사람이 네 말로 적어 둔 정박지 이름 · 설명 표, 일본 현 이름, 나라별 입항 항구, 가나 → 한글 읽기 표
  'SPOT_NM', 'SPOT_NOTE', 'JP_PREF', 'BORDER', 'KANA_어두', 'KANA_어중'];
const ctx = { t: s => '\u0001' + s, out: {} };
vm.createContext(ctx);
for(const n of names) vm.runInContext('out.' + n + ' = ' + grab(n) + ';', ctx);
// ★ 웹 5.74 — 표를 만든 뒤 Object.assign(SPOT_NM, {…}) 로 덧붙인 줄도 따른다 (「한글 이름이 없던 네 곳」).
//   덧붙인 것을 빼먹으면 새 앱에만 이름이 없다.
for(const n of names){
  const key = 'Object.assign(' + n + ',';
  for(let i = html.indexOf(key); i >= 0; i = html.indexOf(key, i + 1)){
    let j = i + key.length;
    while(/\s/.test(html[j])) j++;
    if(html[j] !== '{') continue;
    let d = 0, k = j, q = null;
    for(; k < html.length; k++){
      const c = html[k];
      if(q){ if(c === '\\'){ k++; continue; } if(c === q) q = null; continue; }
      if(c === '"' || c === "'" || c === '`'){ q = c; continue; }
      if(c === '{') d++; else if(c === '}'){ d--; if(d === 0) break; }
    }
    vm.runInContext('Object.assign(out.' + n + ', ' + html.slice(j, k + 1) + ');', ctx);
  }
}
const json = JSON.stringify(ctx.out);
for(const p of ['native/android/app/src/main/assets/i18n/seeds.json', 'native/ios/Baetnil/i18n/seeds.json']){
  fs.mkdirSync(path.dirname(path.join(root, p)), { recursive: true });
  fs.writeFileSync(path.join(root, p), json);
}
console.log('seeds:', names.map(n => n + ' ' + (Array.isArray(ctx.out[n]) ? ctx.out[n].length : Object.keys(ctx.out[n]).length)).join(' · '));
