// ★ 2026-12-12 — 옛 앱(www/index.html)에 들어 있는 기본 도면(퍼스트45 평면도 · 선종별 평면도)과 기본 칸 번호(LOCKER_SEED)를
//   그대로 뽑아 새 앱에 넣는다 (빌드 때 돈다 — 손으로 옮겨 적지 않는다. seeds-extract.js 와 같은 방식).
//   사용: node ci/dg-extract.js  →  native/android/app/src/main/assets/i18n/dg.json · native/ios/Baetnil/i18n/dg.json
//   { first45: { name, type, plan: "data:image/png;base64,…" }, sail|power|fishing: { name, type, planSvg: "<svg …>" }, seedLockers: [칸 번호…] }
const fs = require('fs'), path = require('path'), vm = require('vm');
const root = path.join(__dirname, '..');
const html = fs.readFileSync(path.join(root, 'www/index.html'), 'utf8');
function grab(name){
  const i = html.indexOf('const ' + name + ' =');
  if(i < 0) throw new Error('없음: ' + name);
  let j = html.indexOf('=', i) + 1;
  while(/\s/.test(html[j])) j++;
  if(html[j] === '"'){                       // 글자 하나 (FLOORPLAN)
    const k = html.indexOf('"', j + 1);
    return html.slice(j, k + 1);
  }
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
const ctx = { t: s => s, out: {} };
vm.createContext(ctx);
vm.runInContext('out.FLOORPLAN = ' + grab('FLOORPLAN') + ';', ctx);
vm.runInContext('out.SIDEVIEW = ' + grab('SIDEVIEW') + ';', ctx);
vm.runInContext('out.DG_BUILTIN = ' + grab('DG_BUILTIN') + ';', ctx);
vm.runInContext('out.LOCKER_SEED = ' + grab('LOCKER_SEED') + ';', ctx);
const B = ctx.out.DG_BUILTIN, o = {};
for(const k of Object.keys(B)){
  const b = B[k];
  o[k] = { name: b.name, type: b.type };
  if(k === 'first45'){ o[k].plan = ctx.out.FLOORPLAN; o[k].side = ctx.out.SIDEVIEW; }
  else if(b.planSvg) o[k].planSvg = b.planSvg;
  // 옛 dgPickBuiltin('side') · seedDgIfNeeded — 측면도도 기본 도면이 있다 (퍼스트45 는 사진, 나머지는 선 그림)
  if(k !== 'first45' && b.sideSvg) o[k].sideSvg = b.sideSvg;
}
// 옛 앱 seedDgIfNeeded — 칸이 전부 퍼스트45 기본 칸이면 기본 도면을 쓴다. 그 칸 번호들.
o.seedLockers = ctx.out.LOCKER_SEED.map(l => String(l.id));
// 옛 앱 restoreData — 칸 정보가 없는 예전 백업이 옛 기본 71칸과 맞아떨어지면 그 칸을 통째로 쓴다. 칸 전체.
o.lockerSeed = ctx.out.LOCKER_SEED;
if(!/^data:image\/png;base64,/.test(o.first45.plan || '')) throw new Error('퍼스트45 평면도를 못 찾음');
if(!/^data:image\/png;base64,/.test(o.first45.side || '')) throw new Error('퍼스트45 측면도를 못 찾음');
const json = JSON.stringify(o);
for(const p of ['native/android/app/src/main/assets/i18n/dg.json', 'native/ios/Baetnil/i18n/dg.json']){
  fs.mkdirSync(path.dirname(path.join(root, p)), { recursive: true });
  fs.writeFileSync(path.join(root, p), json);
}
console.log('dg:', Object.keys(o).filter(k => k !== 'seedLockers' && k !== 'lockerSeed').map(k => k + (o[k].plan ? ' png ' + o[k].plan.length : ' svg ' + (o[k].planSvg || '').length)).join(' · '));
