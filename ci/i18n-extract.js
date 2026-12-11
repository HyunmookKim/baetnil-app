// ★ 2026-12-11 — 새 앱의 화면 말 사전을 옛 앱(www/index.html 의 I18N)에서 그대로 뽑는다.
//   자동 번역 금지(사장님 2026-10-07) — 새로 번역하지 않고, 현지 말로 대조해 다듬어 온 옛 사전만 쓴다.
//   사전이 한 곳(옛 앱)에만 있어야 두 벌로 갈라지지 않는다. 빌드할 때마다 뽑는다(저장소에는 안 올림).
//   쓰는 법: node ci/i18n-extract.js  → native/android/app/src/main/assets/i18n/{en,ru,ja}.json · native/ios/Baetnil/i18n/{en,ru,ja}.json
const fs = require('fs'), path = require('path');
const root = path.join(__dirname, '..');
const s = fs.readFileSync(path.join(root, 'www/index.html'), 'utf8');
const a = s.indexOf('const I18N = {'), b = s.indexOf('const I18N_N = null;');
if (a < 0 || b < 0) { console.error('옛 앱 사전을 못 찾음'); process.exit(1); }
const D = new Function(s.slice(a, b).replace('const I18N =', 'return '))();
const outs = ['native/android/app/src/main/assets/i18n', 'native/ios/Baetnil/i18n'];
for (const lang of ['en', 'ru', 'ja']) {
  const o = {};
  for (const [k, v] of Object.entries(D[lang] || {})) if (typeof v === 'string') o[k] = v;
  for (const dir of outs) {
    fs.mkdirSync(path.join(root, dir), { recursive: true });
    fs.writeFileSync(path.join(root, dir, lang + '.json'), JSON.stringify(o));
  }
  console.log(lang, Object.keys(o).length, '줄');
}
