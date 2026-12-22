// ★ 2026-12-20 — 조화상수 물때 셈(옛 앱 5.2 · 5.10)을 새 앱에 그대로 싣는다.
//   손으로 다시 쓰지 않는다 — 옛 앱 index.html 의 조석 계산기(@neaps/tide-predictor 0.11.0, MIT) · HC_PACK ·
//   hcUnpack · hav · hcRowName · hcNearest · hcTidePts · hcVal 을 글자 그대로 떼어 i18n/hc.js 하나로 만든다.
//   새 앱은 이것을 숨은 자바스크립트 엔진(안드로이드 WebView · 아이폰 JavaScriptCore)에서 돌린다.
//   이 셈은 틀려도 티가 안 나는 자리라, 관 자료와 맞대어 검증된 옛 코드를 그대로 쓰는 편이 안전하다.
const fs = require('fs'), path = require('path');
const root = path.join(__dirname, '..');
const html = fs.readFileSync(path.join(root, 'www/index.html'), 'utf8');
function block(start){
  const i = html.indexOf(start);
  if(i < 0) throw new Error('없음: ' + start);
  let j = html.indexOf('{', i), d = 0, k = j, q = null;
  for(; k < html.length; k++){
    const c = html[k];
    if(q){ if(c === '\\'){ k++; continue; } if(c === q) q = null; continue; }
    if(c === '/' && html[k+1] === '/'){ k = html.indexOf('\n', k); continue; }
    if(c === '"' || c === "'" || c === '`'){ q = c; continue; }
    if(c === '{') d++; else if(c === '}'){ d--; if(d === 0) break; }
  }
  return html.slice(i, k + 1);
}
function line(start){ const i = html.indexOf(start); if(i < 0) throw new Error('없음: ' + start); return html.slice(i, html.indexOf('\n', i)); }
// 계산기 — 한 줄짜리 묶음 (globalThis.NEAPS 를 놓는다)
const a = html.indexOf('(()=>{var i=Math.PI/180');
const b = html.indexOf('globalThis.NEAPS=', a);
const e = html.indexOf('})();', b) + 5;
if(a < 0 || b < 0 || e < 5) throw new Error('없음: NEAPS');
const neaps = html.slice(a, e);
const pi = html.indexOf('const HC_PACK = [');
const pe = html.indexOf('].join(\'\');', pi) + 11;
const pack = html.slice(pi, pe);
const out = [
  '// 자동 생성 — ci/hc-extract.js (옛 앱 index.html 에서 그대로). 고치지 말 것.',
  // JavaScriptCore 에는 atob 이 없다 — 같은 일을 하는 것을 놓는다
  "if(typeof atob==='undefined'){var atob=function(s){var c='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/',o='',b=0,n=0;s=String(s).replace(/[^A-Za-z0-9+/]/g,'');for(var i=0;i<s.length;i++){b=(b<<6)|c.indexOf(s[i]);n+=6;if(n>=8){n-=8;o+=String.fromCharCode((b>>n)&255);}}return o;};}",
  neaps, pack,
  'let hcRows = null;', 'let hcTried = false;',
  line('const HC_NEAR_KM   ='), line('const HC_SAFE_KM   ='),
  line('const HC_MODEL_SAFE_KM ='), line('const HC_MODEL_PAD ='),
  'let hcModelRows = null;', 'let hcCache = null;',
  block('function hcUnpack(b64){'), block('function hcAll(){'), block('function hav(a,b,c,d){'),
  block('function hcRowName(r){'), block('function hcNearest(lat, lon){'),
  block('function hcTidePts(lat, lon){'), block('function hcVal(near, pts){'),
  // 새 앱의 문 — 옛 loadHcModel 의 받은 뒤 갈래(위성 조석 모형 점을 얹는다) · 셈 한 번
  "function btHcModel(b64){ try{ const rows = hcUnpack(String(b64||'').trim()).map(r => ({ ...r, model: true, dok: false })); if(rows.length){ hcModelRows = rows; if(hcRows) hcRows = hcRows.filter(r => !r._m).concat(rows.map(r => ({ ...r, _m: 1 }))); hcCache = null; } return rows.length; }catch(_){ return 0; } }",
  "function btHc(lat, lon){ const H = hcTidePts(Number(lat), Number(lon)); return JSON.stringify(H && H.pts && H.pts.length >= 4 ? H : null); }",
  // ★ 옛 omCalib(5.10) — Open-Meteo 참고용 물때를 가까운 조화상수 점(500km 안)에 맞춰 바로잡는다.
  //   옛 앱은 이 안에서 그 점의 Open-Meteo 해수면을 받았다. 숨은 엔진에는 fetch 가 없어서 앱이 받아 넘긴다:
  //   btCalNear 가 받을 자리를 알려 주고, btCalFit 이 옛 omCalib 의 받은 뒤 셈(시간차 −120~+120분 5분 간격 · 상관 0.8 · 조차 0.3~3배)을 그대로 한다.
  line('const OM_CAL_KM ='),
  "function btCalNear(lat, lon){ try{ const near = hcNearest(Number(lat), Number(lon)); if(!near || near.dist > OM_CAL_KM || near.row.off == null) return 'null'; return JSON.stringify({ lat: near.row.lat, lon: near.row.lon }); }catch(_){ return 'null'; } }",
  "function btCalFit(lat, lon, tJ, vJ){ try{ const near = hcNearest(Number(lat), Number(lon)); if(!near || near.dist > OM_CAL_KM || near.row.off == null) return 'null'; const r = near.row; const T = JSON.parse(tJ), V = JSON.parse(vJ); const om = []; T.forEach((tt, i) => { const v = V[i]; if(v != null) om.push({ t: Number(tt), v: Number(v) }); }); if(om.length < 48) return 'null'; const pr = NEAPS.createTidePredictor(r.cons); const t0 = om[0].t - 3 * 3600e3, t1 = om[om.length - 1].t + 3 * 3600e3; const tl = pr.getTimelinePrediction({ start: new Date(t0), end: new Date(t1), timeFidelity: 300 }); const base = tl.length ? +tl[0].time : t0; const hcAt = ms => { const k = Math.round((ms - base) / 300e3); const p = tl[k]; return (p && Math.abs(+p.time - ms) <= 150e3) ? p.level : null; }; const mean = a => a.reduce((x, y) => x + y, 0) / a.length; const omMean = mean(om.map(p => p.v)); let best = null; for(let L = -120; L <= 120; L += 5){ const a = [], b = []; om.forEach(p => { const h = hcAt(p.t + L * 60e3); if(h != null){ a.push(p.v); b.push(h); } }); if(a.length < 40) continue; const ma = mean(a), mb = mean(b); let sab = 0, saa = 0, sbb = 0; for(let i = 0; i < a.length; i++){ const x = a[i] - ma, y = b[i] - mb; sab += x * y; saa += x * x; sbb += y * y; } const cor = sab / Math.sqrt(saa * sbb || 1); if(!best || cor > best.cor) best = { L, cor, k: Math.sqrt(sbb / (saa || 1)), hcMean: mb }; } if(!best || !(best.cor >= 0.8) || !(best.k > 0.3 && best.k < 3)) return 'null'; return JSON.stringify({ ok: true, lagMs: best.L * 60e3, lagMin: best.L, k: best.k, cor: best.cor, omMean, hcMean: best.hcMean + r.off, ref: hcRowName(r), refKm: near.dist, model: r.model === true }); }catch(_){ return 'null'; } }",
].join('\n');
for(const p of ['native/android/app/src/main/assets/i18n/hc.js', 'native/ios/Baetnil/i18n/hc.js']){
  fs.mkdirSync(path.dirname(path.join(root, p)), { recursive: true });
  fs.writeFileSync(path.join(root, p), out);
}
console.log('hc.js', out.length, 'bytes');
