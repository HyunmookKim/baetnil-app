// 5.62 — 링크 미리보기 (사장님 2026-12-04 「해라」: 디시에 붙인 baetnil.com/app/ 이 빈 그림·옛 이름으로 나왔음)
// ogp.me 필수 4개(og:title·og:type·og:image·og:url) + 설명 · 그림 크기·대체 글 · X summary_large_image
const fs = require('fs'), path = require('path');
const src = fs.readFileSync(process.argv[2] || path.join(__dirname, '..', 'www', 'index.html'), 'utf8');
const head = src.slice(0, src.indexOf('<style>')).replace(/<!--[\s\S]*?-->/g, '');
let ok = 0, bad = 0;
const T = (n, c, w) => { if(c){ ok++; console.log('통과: ' + n); } else { bad++; console.log('★ 실패: ' + n + (w !== undefined ? ' — ' + w : '')); } };
const meta = (attr, name) => { const m = head.match(new RegExp('<meta ' + attr + '="' + name + '" content="([^"]*)">')); return m ? m[1] : null; };
T('제목이 스토어 이름과 같다', /<title>뱃일 - 요트·보트 항해일지와 정비수첩<\/title>/.test(head));
T('옛 이름 「배 타는 사람들」 이 머리에 없다', !/배 타는 사람들/.test(head));
['og:title','og:type','og:image','og:url','og:description','og:site_name','og:locale','og:image:alt'].forEach(k => T(k + ' 있음', !!meta('property', k), k));
T('description 있음', !!meta('name', 'description'));
T('og:url 은 앱 주소', meta('property','og:url') === 'https://baetnil.com/app/');
T('그림은 https 절대 주소', /^https:\/\/baetnil\.com\/og\/og-ko\.png$/.test(meta('property','og:image') || ''));
T('그림 크기 1200×630', meta('property','og:image:width') === '1200' && meta('property','og:image:height') === '630');
T('X 큰 그림 카드', meta('name','twitter:card') === 'summary_large_image' && meta('name','twitter:image') === meta('property','og:image'));
console.log('\n합계: ' + ok + '개 통과 / ' + bad + '개 실패');
process.exit(bad ? 1 : 0);
