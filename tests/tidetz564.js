// ★ 5.64 — 관측소 물때 시각을 폰 시간대가 아니라 관측소 시간(+09:00)으로 읽는가 · 나라 모를 때 「원」 안 붙나 · 한국 밖 지역
//   사용: node tests/tidetz564.js www/index.html   (TZ 를 바꿔 여러 번 돌린다)
const fs = require('fs');
const src = fs.readFileSync(process.argv[2] || 'www/index.html', 'utf8');
let ok = 0, bad = 0;
const T = (n, c, w) => { if(c){ ok++; console.log('통과: ' + n); } else { bad++; console.log('★ 실패: ' + n + (w !== undefined ? ' — ' + JSON.stringify(w) : '')); } };
function grab(name){
  const i = src.indexOf('function ' + name + '(');
  if(i < 0) return '';
  let d = 0, j = src.indexOf('{', i);
  for(let k = j; k < src.length; k++){ if(src[k] === '{') d++; else if(src[k] === '}'){ d--; if(d === 0) return src.slice(i, k + 1); } }
  return '';
}
const tz = process.env.TZ || '(기본)';
// 1) 물때
const tidePtsOf = new Function(grab('tideHiLo') + '\n' + grab('tidePtsOf') + '\nreturn tidePtsOf;')();
const sp = { days:[{ d:'2026-12-10', h:[{t:'09:08', v:113},{t:'21:03', v:102}], l:[{t:'02:29', v:16},{t:'15:09', v:14}] }] };
const pts = tidePtsOf(sp);
const iso = pts.map(p => new Date(p.t).toISOString());
T(`[${tz}] 부산 02:29 간조 = 2026-12-09T17:29Z`, iso[0] === '2026-12-09T17:29:00.000Z', iso[0]);
T(`[${tz}] 부산 09:08 만조 = 2026-12-10T00:08Z`, iso[1] === '2026-12-10T00:08:00.000Z', iso[1]);
T(`[${tz}] 만조·간조 구분이 그대로`, pts[1].hi === true && pts[0].hi === false);
const sp2 = { tz:'+10:00', days:[{ d:'2026-12-10', h:[{t:'09:00', v:100}], l:[] }] };
T(`[${tz}] 자료에 tz 가 있으면 그것을 쓴다`, new Date(tidePtsOf(sp2)[0].t).toISOString() === '2026-12-09T23:00:00.000Z');
// 2) 옛 조류 자료(krCurrentKt) — KST 로 읽는 줄이 있다
T('옛 조류 자료도 KST 로 읽는다', /const d = new Date\(ts \+ 9 \* 3600e3\);\n  const day = d\.getUTCFullYear\(\)/.test(src));
// 3) 지역
const RP = src.match(/const REGION_POINTS = \[[\s\S]*?\n\];/)[0];
const regionOfPoint = new Function('const REGION_FAR = 1.3;\n' + RP + '\n' + grab('regionOfPoint') + '\nreturn regionOfPoint;')();
T('여수 → 전남', regionOfPoint(34.74, 127.74) === '전남');
T('부산 → 부산', regionOfPoint(35.10, 129.04) === '부산');
T('블라디보스토크 → 빈 값 (강원 아님)', regionOfPoint(43.11, 131.88) === '', regionOfPoint(43.11, 131.88));
T('후쿠오카 → 빈 값 (부산 아님)', regionOfPoint(33.60, 130.40) === '', regionOfPoint(33.60, 130.40));
T('정박지 지역은 정박지 자리로 잡는다', /region: regionOfPoint\(자리\.lat, 자리\.lon\)/.test(src) && !/region: \(typeof boatRegion === 'function' \? boatRegion\(\) : ''\) \|\| regionOfPoint\(자리/.test(src));
// 4) 돈 단위
const mk = cc => new Function('boatCc', 't', "const CUR_BY_CC = { kr:'원', jp:'円', ru:'₽' };\n" + grab('curNow') + '\n' + grab('curOf') + '\nreturn {curNow, curOf};')(() => cc, x => x);
T('나라 모름 → 단위 없음', mk('').curNow() === '');
T('러시아 → ₽', mk('ru').curNow() === '₽');
T('한국 → 원', mk('kr').curNow() === '원');
T('단위 빈 값으로 담긴 기록 → 단위 없이', mk('').curOf({ cost: 5, cur: '' }) === '');
T('옛 기록(cur 칸 없음) → 원', mk('').curOf({ cost: 5 }) === '원');
T('엔 기록 → 円', mk('').curOf({ cur: '円' }) === '円');
T('후기 가격 단위에 ₽ 가 있다', /const RV_CURS = \['원','엔','₽','달러','유로'\];/.test(src));
console.log(`\n통과 ${ok} · 실패 ${bad}`);
process.exit(bad ? 1 : 0);
