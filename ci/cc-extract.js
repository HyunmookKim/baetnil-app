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
const src = grab('const CC_ALL =', ';\n') + '\n' + grab('const CC_NAME_SRC = {', '\n};') + '\n;({ CC_ALL, CC_NAME_SRC })';
const { CC_ALL, CC_NAME_SRC } = vm.runInNewContext(src);
const all = String(CC_ALL).split(',');
const names = {};
for(const l of Object.keys(CC_NAME_SRC)){
  const arr = CC_NAME_SRC[l].split('|');
  if(arr.length !== all.length) throw new Error('나라 수가 안 맞음: ' + l + ' ' + arr.length + ' / ' + all.length);
  names[l] = arr;
}
const out = JSON.stringify({ all, names });
for(const p of ['native/android/app/src/main/assets/i18n/cc.json', 'native/ios/Baetnil/i18n/cc.json']){
  fs.mkdirSync(path.dirname(path.join(root, p)), { recursive: true });
  fs.writeFileSync(path.join(root, p), out);
}
console.log('cc.json', all.length, '나라', Object.keys(names).join(','));
