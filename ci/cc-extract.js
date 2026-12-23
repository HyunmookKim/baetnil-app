// ★ 2026-12-21 — 나라 목록(옛 앱 CC_ALL · CC_NAME_SRC)을 새 앱에 그대로 싣는다.
//   손으로 다시 쓰지 않는다 — 옛 앱 index.html 의 두 상수를 글자 그대로 떼어 i18n/cc.json 하나로 만든다.
//   처음 켤 때 고르기(옛 openSetup) · 설정 › 국가(옛 openCc) 의 「다른 국가 또는 지역」 이 이것을 쓴다.
const fs = require('fs'), path = require('path'), vm = require('vm');
const root = path.join(__dirname, '..');
const html = fs.readFileSync(path.join(root, 'www/index.html'), 'utf8');
function grab(start, endMark){
  const i = html.indexOf(start); if(i < 0) throw new Error('없음: ' + start);
  const e = html.indexOf(endMark, i); if(e < 0) throw new Error('끝 없음: ' + start);
  return html.slice(i, e + endMark.length);
}
// ★ 2026-12-23 — 옛 5.69 RU_SUBJ(러시아 연방 주체 — 나라 → 지역 고르기)도 같이 싣는다
const src = grab('const CC_ALL =', ';\n') + '\n' + grab('const CC_NAME_SRC = {', '\n};') + '\n' + grab('const RU_SUBJ = [', '\n];')
  + '\n' + grab('const JP_PREF = {', '\n};') + '\n' + grab('const CC_CUR =', ';\n') + '\n;({ CC_ALL, CC_NAME_SRC, RU_SUBJ, JP_PREF, CC_CUR })';
const { CC_ALL, CC_NAME_SRC, RU_SUBJ, JP_PREF, CC_CUR } = vm.runInNewContext(src);
// 옛 ccRegions('jp') — Object.keys(JP_PREF) 차례 그대로의 값 (아이폰 사전은 차례를 잃으므로 줄로 싣는다)
const jp = Object.keys(JP_PREF).map(k => JP_PREF[k]);
const all = String(CC_ALL).split(',');
const names = {};
for(const l of Object.keys(CC_NAME_SRC)){
  const arr = CC_NAME_SRC[l].split('|');
  if(arr.length !== all.length) throw new Error('나라 수가 안 맞음: ' + l + ' ' + arr.length + ' / ' + all.length);
  names[l] = arr;
}
if(!Array.isArray(RU_SUBJ) || RU_SUBJ.length < 80) throw new Error('RU_SUBJ 이 이상함');
// 옛 5.69 CC_CUR — 나라 → 돈 단위 코드 (장터 글의 돈 단위)
const out = JSON.stringify({ all, names, ru: RU_SUBJ, jp, cur: CC_CUR });
for(const p of ['native/android/app/src/main/assets/i18n/cc.json', 'native/ios/Baetnil/i18n/cc.json']){
  fs.mkdirSync(path.dirname(path.join(root, p)), { recursive: true });
  fs.writeFileSync(path.join(root, p), out);
}
console.log('cc.json', all.length, '나라', Object.keys(names).join(','));
