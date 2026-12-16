// ★ 옛 앱(www/index.html)의 약관 · 개인정보처리방침 · 위치정보 이용약관을 그대로 뽑아 새 앱에 넣는다 (빌드 때 돈다 — 손으로 옮겨 적지 않는다).
//   뽑는 것: LEGAL_VER · LEGAL_DATES · LEGAL_OWNER · LEGAL_BIZ · LEGAL_LBS · LEGAL_DOCS(_EN · _JA · _RU) 와 legalSet · legalText 함수.
//   옛 앱 legalText 를 그대로 돌려 말마다 다 채운 글을 만든다 ({OWNER}·{EMAIL}·{DATE}·{VER}·{BIZ}·{LBS}).
//   사용: node ci/legal-extract.js  →  native/android/app/src/main/assets/i18n/legal.json · native/ios/Baetnil/i18n/legal.json
//   모양: { "ver": "2.2", "keys": ["terms", …], "ko": { "terms": { "title": "이용약관", "body": "…" }, … }, "en": …, "ru": …, "ja": … }
const fs = require('fs'), path = require('path'), vm = require('vm');
const root = path.join(__dirname, '..');
const html = fs.readFileSync(path.join(root, 'www/index.html'), 'utf8');
// 여는 괄호부터 짝이 맞는 닫는 괄호까지 (글자 · 주석 안의 괄호는 센다고 치지 않는다)
function block(j){
  const open = html[j], close = open === '[' ? ']' : open === '(' ? ')' : '}';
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
function grabConst(name){
  const i = html.indexOf('const ' + name + ' ');
  if(i < 0) throw new Error('없음: ' + name);
  let j = html.indexOf('=', i) + 1;
  while(/\s/.test(html[j])) j++;
  if(html[j] === '{' || html[j] === '[') return 'var ' + name + ' = ' + block(j) + ';';
  return 'var ' + name + ' = ' + html.slice(j, html.indexOf(';', j)) + ';';   // 글자 하나짜리 ('2.2' 따위)
}
function grabFn(name){
  const i = html.indexOf('function ' + name + '(');
  if(i < 0) throw new Error('없음: ' + name);
  return html.slice(i, html.indexOf('{', i)) + block(html.indexOf('{', i));
}
const LANGS = ['ko', 'en', 'ru', 'ja'];
const ctx = { langNow: () => 'ko', out: {} };
vm.createContext(ctx);
const src = ['LEGAL_VER', 'LEGAL_DATES', 'LEGAL_OWNER', 'LEGAL_BIZ', 'LEGAL_LBS', 'LEGAL_DOCS', 'LEGAL_DOCS_EN', 'LEGAL_DOCS_JA', 'LEGAL_DOCS_RU']
  .map(grabConst).join('\n') + '\n' + grabFn('legalSet') + '\n' + grabFn('legalText');
vm.runInContext(src, ctx);
const o = vm.runInContext(`(() => {
  const keys = Object.keys(LEGAL_DOCS), r = { ver: LEGAL_VER, keys };
  for(const l of ${JSON.stringify(LANGS)}){
    const set = legalSet(l); r[l] = {};
    for(const k of keys) r[l][k] = { title: (set[k] || LEGAL_DOCS[k]).title, body: legalText(k, l) };
  }
  return JSON.stringify(r);
})()`, ctx);
const r = JSON.parse(o);
for(const l of LANGS) for(const k of r.keys)
  if(!r[l][k].body || /\{(OWNER|EMAIL|DATE|VER|BIZ|LBS)\}/.test(r[l][k].body)) throw new Error('채우지 못함: ' + l + ' ' + k);
for(const p of ['native/android/app/src/main/assets/i18n/legal.json', 'native/ios/Baetnil/i18n/legal.json']){
  fs.mkdirSync(path.dirname(path.join(root, p)), { recursive: true });
  fs.writeFileSync(path.join(root, p), o);
}
console.log('legal:', 'ver ' + r.ver, r.keys.join(' · '), LANGS.map(l => l + ' ' + r.keys.map(k => r[l][k].body.length).join('/')).join(' · '));
