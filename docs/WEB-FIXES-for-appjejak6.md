# 옛 웹 앱(www/index.html)에 옮길 수정 — 어플제작6용

- 쓴 곳: 새 앱(native) 작업 스레드. 2026-12-18.
- 읽는 이: 어플제작6방의 Claude. 사람용 설명이 아닙니다.
- 줄 번호 기준: `www/index.html` 마지막 수정 ae77b4b (2026-12-12). 그 뒤로 이 파일은 손대지 않았습니다.
- 서버 함수 기준: `tests/fn/functions/index.js` (배포본 사본).

## 버전 규칙 (2026-12-18 사장님 결정 — 가장 먼저 읽을 것)

사장님 원문 (2026-12-18, 새 앱 스레드에 전달됨):
「네이티브 어플은 큰 업데이트니까. 앞에 머리자릿수가 바뀌어서 6. 영영으로 버전이 완전히 앞자리 수가 바뀌는 걸로 하고 그 이전에 이제 5점은 그 네이티브 어플 나오기 전에 계속 업데이트해서 사용하는 걸로 하자. … 테스트 플라이트나 이런 데 잘못 올려 가지고 업데이트 번호를 올리지 않도록 조심을 하는 게 좋을 것 같은데. … 다 준비가 됐을 때 올려 가지고 내가 한번 테스트로 사용을 해 보고 그다음에 올려야 될 거 같다. 이 부분도 다른 방에 알아들을 수 있도록 같이 넣어 놔라.」

### 규칙

1. 옛 웹 앱(`www/index.html` 을 카패시터로 감싼 앱, 어플제작6 담당)은 계속 **5.x** 로 올린다. 새 앱이 나오기 전까지의 모든 업데이트는 5.x.
2. **6.00 은 새 앱(`native/`) 전용**. 새 앱 첫 출시가 6.00(versionCode 6000), 그 뒤 6.01(6001) …. 옛 웹 앱은 6.x 를 쓰지 않는다.
3. 새 앱은 사장님이 직접 써 본 뒤, 사장님이 「올려라」라고 해야만 스토어·TestFlight 에 올린다. 그 전에는 커밋만 하고 어떤 트랙에도 올리지 않는다.
4. 앞자리를 바꾸는 것은 사장님만 정한다 (옛 `android-release.yml` 75–76 줄의 「앞자리 5」 검사는 그대로 두어야 맞다).

### 스토어에 지금 있는 번호 (2026-12-18 기준)

- 구글 플레이 **프로덕션: 5.63** (옛 웹 앱).
- 구글 플레이 **내부 테스트: 5.66 (versionCode 5066)** — 이것은 옛 웹 앱이 아니라 **새 앱**이다. 2026-12-17 사장님 「올려라」에 따라 `native-release.yml`(upload=internal) 로 올렸다. 그때는 새 앱도 5.x 를 쓰는 규칙이었다(2026-12-18 에 바뀜).
- 구글은 같은 앱(kr.baetnil.app)의 versionCode 가 **트랙과 상관없이 전부보다 커야** 받는다. 그래서:
  - **옛 웹 앱 다음 판은 versionCode 5066 보다 커야 한다 → 5.67(5067) 이상.**
  - 지금 `www/index.html` 27859 줄은 `const APP_VER = '5.65';` → 그대로 올리면 5065 라서 구글이 거절한다. 다음 판을 만들 때 **5.67 이상**으로.
  - `android-release.yml` 81–83 줄의 검사는 `CODE -le 4138` 이라 5065 를 못 막는다. **4138 → 5066 으로 바꾸기를 권한다** (이 파일은 어플제작6 몫이라 새 앱 스레드는 손대지 않았다).
  - 5.64·5.65 가 이미 어느 트랙에 올라갔는지는 확인하지 못했다(추정: 안 올라감). 올라갔더라도 5.67 이상이면 문제없다.
- 아이폰: **새 앱은 TestFlight 에 한 번도 올라가지 않았다** (확인함). `native-release.yml` 의 iOS 일은 모두 10번 중 5번이 testflight 로 돌았고 전부 실패·취소:
  - run 50089412562: 취소 (맥 기계를 못 잡음)
  - run 50060542622: 실패 — 「클라우드 서명으로 내보내지 못했습니다」 (API 키가 Admin 아님, 그 뒤 사장님이 Admin 키로 바꿈)
  - run 50055921992: 실패 — 「보관본(archive)을 만들지 못했습니다」
  - run 50012850684: 실패 (exit 1, 인증서 보관함·배포 인증서 한도)
  - run 50004877006: 취소
  - 로그에 「테스트플라이트로 올렸습니다」가 나온 적 0번. 나머지 5번은 안드로이드만 돌린 것.
  - 옛 웹 앱의 `ios-release.yml` 기록은 보지 않았다. 앱스토어·TestFlight 의 옛 웹 앱 번호는 어플제작6이 확인할 것. 새 앱 6.00 은 어떤 5.x 보다 크므로 걸리지 않는다.

### 새 앱 쪽에 넣은 막음 (커밋 이 절과 같은 커밋)

- `native/android/app/build.gradle.kts` 18–19: 기본 versionCode 6000, versionName "6.00" (스토어 빌드 때는 `ci/native-release-android.sh` 가 판 번호에서 셈: 6.00 → 6000, 6.01 → 6001).
- `native/ios/project.yml` 55–56: MARKETING_VERSION "6.00", CURRENT_PROJECT_VERSION "6000" (스토어 빌드 때 빌드 번호는 날짜시각).
- `ci/native-version-check.sh`: 새 앱 판 번호는 `6.NN` 꼴만 통과. 5.x 를 넣으면 「5.x 는 옛 웹 앱 몫」 으로 멈춘다.
- `.github/workflows/native-release.yml` (새 앱 전용, 손으로만 돌림):
  - 입력 `version` 기본값 '6.00', 새 입력 `confirm`(기본 빈칸).
  - 맨 앞 `guard` 일: `upload` 가 none 이 아니고 `confirm` 이 정확히 「올려라」가 아니면 실패 → android·ios 일은 `needs: guard` 라 돌지도 않는다.
  - 구글 플레이 올리기 단계 조건에도 `&& inputs.confirm == '올려라'` 를 겹쳐 넣음.
  - `ci/native-release-ios.sh` 안에서도 `UPLOAD != none` 인데 `CONFIRM != 올려라` 면 멈춤 (이중 막음).
- `scripts/release-guard-check.sh` (푸시 전 검사 `scripts/pre-push.sh` 가 부름): 위 막음이 하나라도 빠지면 푸시를 막는다.
- 옛 웹 앱용 `android-release.yml` · `ios-release.yml` 은 건드리지 않았다.

### 어플제작6이 할 일 (권함)

1. 옛 웹 앱 다음 판은 `APP_VER` 를 **5.67 이상**으로.
2. `android-release.yml` 81–83 줄 `4138` → `5066`.
3. 6.x 는 쓰지 않는다.

## 0. 범위

- 넣은 것: 사장님이 새 앱 작업 동안 이 방에서 신고하고 「새 앱에서 같이 고치라」 고 한 문제만. 신고는 2026-12-17 한 번, 두 건입니다.
  - 신고 원문: 「이거 보니까 언어 바꿨는데 게시물들 제목 번역 하나도 안되네 / 그리고 설정에서 하위목록 들어갔다가 뒤로 가기하면 왜 설정탭이 꺼져버리냐」
  - 사장님이 본 판: 스토어의 옛 앱 5.63 (index.html 을 감싼 앱).
- 뺀 것: 검수 1~11(옛 앱 기능을 새 앱으로 옮긴 일). 옛 앱에는 이미 있는 기능입니다.
- 옮기다 발견한 옛 앱 자체 버그: 확인한 범위에서 없음 (아래 3절).
- 새 앱 수정 커밋: c57dd8f (2026-12-17, 안드로이드 + 아이폰).
- 「확인함」 = index.html 코드를 읽어 확인. 「추정」 = 코드만 읽고 기기·브라우저에서 돌려 보지 않음. 웹 쪽 원인은 모두 코드를 읽고 찾은 것이고, 브라우저에서 재현해 보지는 않았습니다.

---

## 1. 언어를 바꿔도 남의 배 기록 제목이 원문(한국어)으로 남음

### 1-1. 증상
일본어 등으로 바꾼 뒤 「남의 배」 탭의 항해일지 · 정비수첩 · 리뷰 목록과 배 페이지에서 기록 제목이 한국어 그대로입니다. 기록이 많은 배일수록 심합니다.

### 1-2. 원인 A — 담아 둔 번역이 있으면 함수를 다시 안 부름 (확인함)

- 서버 `tr` 함수(`tests/fn/functions/index.js`):
  - `OK.boatPublic`(59~68줄): 배 하나를 통째로 옮깁니다. `text: name, port` · `blocks: intro` · `list: { mlog: title·note·used, voyage: title·note·from·to, review: title·text·bad·note·used }` · `steps: { mlog: 'how' }`(절차 한 줄씩 `h0, h1 …`).
  - `LIST_TOTAL = 12000`(73줄): 한 번 부를 때 배열 글은 12000자까지만 옮깁니다.
  - 못 옮긴 칸은 담아 둔 문서(`boatPublic/{id}/tr/{말}`)에 빠진 채 남습니다. 다음에 부르면 `listNeed`(313~329줄)가 빠진 칸만 골라 마저 옮깁니다. 빠진 칸이 없으면 `kept` 를 그대로 돌려주어 값이 들지 않습니다(331줄).
- 옛 앱 `window.__tr.get`(53661~53668줄):
  ```js
  const d = await getDoc(doc(fdb, coll, id, 'tr', lang));
  if(d.exists()) return d.data();   // ← 담아 둔 것이 있으면 바로 끝
  const r = await httpsCallable(ffn, 'tr')(...);
  ```
  담아 둔 문서가 한 번 생기면 함수를 다시 부르지 않습니다. 그래서 첫 호출에서 12000자 밖으로 밀린 기록은 영영 원문으로 남습니다.
- 받는 쪽 `trIn`(37148줄)은 `tv.L[arr][id][field]` 가 없으면 원문을 냅니다. 그래서 화면에는 한국어가 그대로 보입니다.

### 1-3. 원인 B — 옛 정비 기록(maint 배열) 제목과 장비 이름은 서버가 옮기지 않음 (확인함)

- `expRows`(23267줄)의 maint 갈래는 `mlog` 와 옛 판(4.54~4.62)이 올린 `maint` 배열을 함께 씁니다. 옛 것은 `_old:true`, `title: o.r.name` 입니다(23289~23293줄).
- `expRowsHtml`(23348줄) maint 줄은 `trIn(r._old ? 'maint' : 'mlog', …)` 을 부릅니다(23387줄 maint 갈래).
- 그런데 서버 `OK.boatPublic.list` 에 `maint` 가 없습니다. 그래서 `L.maint` 는 늘 비고, 옛 정비 제목은 늘 원문입니다.
- 장비 이름 `r.gear`(23388줄 sub 줄)는 아무 번역도 거치지 않습니다.

### 1-4. 새 앱에서 고친 방법 (c57dd8f)

- 안드로이드 `native/android/app/src/main/java/kr/baetnil/app/data/Tr.kt`
  - `get()`(146줄): 담아 둔 문서가 있어도 `coll == "boatPublic"` 이고 배 문서를 알며 `missing(doc, kept) > 0` 이면 함수를 부릅니다.
  - `callTr()`(157줄): 함수만 부르는 부분을 따로 뺐습니다.
  - `keepDoc()`(164줄) · `docs` 맵: 목록 · 배 페이지에서 받은 배 문서를 key 로 담아 둡니다. 빠진 칸을 세는 데만 씁니다.
  - `missing()`(169줄): 서버 `listNeed` 와 같은 셈입니다. `name · port` + 세 배열의 글자 칸 + `mlog.how[i].v` → `h{i}` 중 글자가 있는데 번역에 없는 칸의 수를 셉니다.
  - 펌프(263줄 무렵): 받은 뒤 `missing > 0` 이면 함수를 다시 부릅니다. 빠진 칸이 줄어드는 동안만, 최대 4번 더 부릅니다. 안 줄면 멈춥니다(하루 한도를 다 썼거나 옮길 수 없는 칸이라 맴돌지 않게).
  - `auto(…, doc)`: 마지막 인자로 배 문서를 받아 `keepDoc` 합니다.
- 안드로이드 `ui/OthersUi.kt`
  - 143줄: `kind == "maint"` 이면 `Tr.wordsAuto(옛 정비 제목 + 장비 이름, 앞 30줄)` 을 부릅니다(옛 `trWordsAuto` = 서버 `trText`).
  - 171줄: 옛 정비 제목은 `Tr.word(…)` 로 냅니다(옛 `trWord`).
  - 181줄: 장비 이름도 `Tr.word(gear)` 로 냅니다.
  - 목록의 `Tr.auto("boatPublic", bid, …, doc = o.b)`.
- 안드로이드 `ui/BoatPage.kt`: 소개 탭 `TrBar` 앞에 `Tr.keepDoc("boatPublic", cur.id(), cur)`.
- 아이폰도 같은 내용입니다.
  - `native/ios/Baetnil/Tr.swift`: `get` 222줄, `keepDoc` 234줄, `missing` 239줄, 다시 부르기 323줄 무렵.
  - `OthersUi.swift`: 106 · 147 · 158줄.
  - `BoatPage.swift`: 222줄.
- 빠진 것: 새 앱 `missing()` 은 `intro`(blocks) 칸을 세지 않습니다. 서버는 `intro` 가 빠져도 다시 옮깁니다. 웹에 넣을 때 `intro` 를 세려면 `blocksText(doc.intro).trim()` 이 있고 `kept.intro == null` 일 때 1을 더하면 됩니다(선택).

### 1-5. 옛 index.html 에 넣는 방법 (제안 — 추정, 돌려 보지 않음)

**(1) `window.__tr`(53660줄) — 함수만 부르는 길을 따로 내고, `get` 이 빠진 칸을 보게 합니다.**
```js
window.__tr = {
  async call(coll, id, lang){
    const r = await httpsCallable(ffn, 'tr')({ coll:String(coll), id:String(id), lang:String(lang) });
    return (r && r.data) || null;
  },
  async get(coll, id, lang){
    try{
      const d = await getDoc(doc(fdb, String(coll), String(id), 'tr', String(lang)));
      if(d.exists()){
        const kept = d.data();
        const src = (String(coll) === 'boatPublic') ? TR_DOC[trKey(coll, id)] : null;
        if(!src || trMissing(src, kept) === 0) return kept;
      }
    }catch(_){}
    return await this.call(coll, id, lang);
  },
  async text(texts, lang){ /* 그대로 */ }
};
```
`TR_DOC` · `trMissing` · `trKey` 는 본문 스크립트(37090줄 무렵)에 있어야 합니다. `__tr` 은 모듈 스크립트 안이므로 `window.TR_DOC` · `window.trMissing` 으로 부르는 편이 안전합니다. 기존 함수들이 어떻게 노출됐는지 보고 맞추세요.

**(2) `TR_GOT`(37092줄) 옆에 배 문서 맵과 셈 함수를 둡니다.** 서버 `listNeed`(313~329줄)와 같은 셈입니다.
```js
const TR_DOC = {};   // 'boatPublic:id' → 목록·배 페이지에서 받은 배 문서 (빠진 칸 세기에만 씀)
window.TR_DOC = TR_DOC;
const TR_LIST_F = { mlog:['title','note','used'], voyage:['title','note','from','to'],
                    review:['title','text','bad','note','used'] };
function trMissing(d, kept){
  let n = 0;
  ['name','port'].forEach(f => { if((kept||{})[f] == null && String(d[f]||'').trim()) n++; });
  const L = (kept && kept.L) || {};
  Object.keys(TR_LIST_F).forEach(arr => {
    (Array.isArray(d[arr]) ? d[arr] : []).forEach(r => {
      if(!r || !r.id) return;
      const cur = (L[arr] || {})[String(r.id)] || {};
      TR_LIST_F[arr].forEach(f => { if(cur[f] == null && String(r[f]||'').trim()) n++; });
      if(arr === 'mlog' && Array.isArray(r.how))
        r.how.forEach((h, i) => { if(cur['h'+i] == null && String((h||{}).v||'').trim()) n++; });
    });
  });
  return n;
}
window.trMissing = trMissing;
```
`TR_LIST_F` 는 서버 `OK.boatPublic.list` 와 같아야 합니다. 서버를 바꾸면 여기도 바꿉니다.

**(3) `trAuto`(37272줄)가 배 문서를 받게 합니다.**
```js
function trAuto(coll, id, src, cmt, doc){
  try{
    if(doc) TR_DOC[trKey(coll, id)] = doc;
    ... (나머지 그대로)
```

**(4) `trPump`(37285줄) — 받은 뒤 빠진 칸이 줄어드는 동안 최대 4번 더 부릅니다.**
```js
const got = await window.__tr.get(job.coll, job.id, lang);
if(got){ TR_GOT[key + ':' + lang] = got; TR_ON[key] = true; }
const d = TR_DOC[key];
if(job.coll === 'boatPublic' && d && got){
  let left = trMissing(d, got), round = 0, g = got;
  while(left > 0 && round < 4){
    round++;
    try{ trRepaint(job.coll, job.id); }catch(_){}      // 옮긴 만큼 먼저 보여 준다
    const g2 = await window.__tr.call(job.coll, job.id, lang);
    if(!g2) break;
    TR_GOT[key + ':' + lang] = g2; g = g2;
    const left2 = trMissing(d, g2);
    if(left2 >= left) break;                              // 안 줄면 멈춘다 (하루 한도 · 옮길 수 없는 칸)
    left = left2;
  }
}
```

**(5) 배 문서를 넘기는 세 곳.**
- `expRowsHtml`(23372줄): `trAuto('boatPublic', bid, pubBoatText(o.b), '', o.b);`
- `trListAuto`(37327줄)의 `trAuto(coll, r.id, src);` → `trAuto(coll, r.id, src, '', coll === 'boatPublic' ? r : null);` (`exploreRowsHtml` 23333줄이 배 문서 목록 `보일것` 을 넘깁니다.)
- 배 페이지(23863줄) `trBar('boatPublic', x.id, pubBoatText(x))` 바로 앞에서 `TR_DOC[trKey('boatPublic', x.id)] = x;`. 같은 함수 23880줄에 `boatPageData = x` 가 있으니 그 옆에 넣어도 됩니다.

**(6) 옛 정비 제목 · 장비 이름 (`expRowsHtml` maint 갈래, 23387~23395줄).**
- 제목: `trIn(r._old ? 'maint' : 'mlog', r.id, 'title', r.title||'', b.id)` → `r._old` 일 때만 `trWord(…)` 로 한 번 더 감쌉니다.
- sub 줄 첫 칸: `r.gear || [r.maker, r.model]…` → `trWord(r.gear || '') || [r.maker, r.model]…`. 제조사·모델은 옮기지 않습니다(옛 4.81 규칙, 23328~23330줄 주석).
- `rows.slice(0, 200).map` 앞, 23367~23374줄의 `try{ … trAuto('boatPublic' …) }` 블록 안:
  ```js
  if(kind === 'maint'){
    const ws = [];
    rows.slice(0, 30).forEach(o => { if(o.r._old && o.r.title) ws.push(o.r.title); if(o.r.gear) ws.push(o.r.gear); });
    trWordsAuto(ws, () => { const W = document.getElementById('exploreRows'); if(W) W.innerHTML = exploreRowsHtml(); });
  }
  ```
  `trWordsAuto`(37408줄)는 이미 있습니다. 하나라도 옮겼을 때만 `again` 을 부르므로 맴돌지 않습니다.

### 1-6. 확인할 것
- 기록이 많은(배열 글자 12000자가 넘는) 공개 배를 하나 골라 언어를 일본어로 바꾸고 「남의 배 › 항해일지 · 정비수첩」 을 열어 봅니다. 몇 초 안에 아래쪽 제목까지 바뀌어야 합니다.
- 담아 둔 문서가 다 찬 배에서는 함수가 불리지 않아야 합니다. 개발자 도구 네트워크 탭에서 `tr` 호출이 없는지 봅니다.

---

## 2. 설정 하위 목록에서 뒤로 가면 설정 전체가 닫힘

### 2-1. 증상
설정 › 알림(또는 화면 · 언어 · 국가 · 기록 간격 · 차단한 사람 · 약관)에 들어갔다가 안드로이드 뒤로 가기를 누르면 설정 첫 화면이 아니라 탭 화면으로 나갑니다.

### 2-2. 원인 (웹 쪽 — 코드를 읽고 찾음, 기기 재현은 안 함)
- 설정(`openSettings`, 36815줄)과 하위 화면들은 모두 같은 창 `#mrPanel` 의 `innerHTML` 을 갈아 끼웁니다. 화면 쌓기(`SCREEN_STACK`, 34187줄)에는 `mrPanel` 하나만 올라갑니다.
- 뒤로 가기: `navNativeBack`(28591줄) → `navDoBack` → `'screen'` → `closeTopScreen`(34226줄) → `F.mrPanel`.
- `F.mrPanel` 은 `#mrPanel.open > .mrhead[data-up]` 이 있으면 그 식을 돌려 위 화면으로 갑니다(5.36). 없고 `mrBack` 도 비었으면 `closeBoat()`(25654줄)로 창을 통째로 닫습니다.
- 설정 하위 화면의 머리줄에는 `data-up` 이 없습니다.
  - `openNoti`(36759줄, 머리줄 36780줄)
  - `openLook`(36889줄, 36892줄)
  - `openTrkInt`(36912줄, 36915줄)
  - `openCc`(37027줄, 37031줄)
  - `openLang`(37063줄, 37067줄)
  - `openMuted`(21173줄, 21177줄)
  - `openLegal`(39411줄, 39416줄)
  - 알림 안의 `openNotiCats`(36707줄, 머리줄 36710 · 36724줄)와 `openNotiSubs`(36730줄, 36733 · 36741줄)도 위(`openNoti`)로 가는 `data-up` 이 없습니다.
  - 그래서 뒤로 가면 `closeBoat()` 가 불려 설정이 통째로 닫힙니다.
- 휴지통(`openTrash`, 29613줄)은 다릅니다. `#trashView` 는 따로 쌓이는 화면이라(`SCREEN_IDS` 34168줄) 뒤로 가면 설정으로 돌아올 것으로 보입니다(추정).

### 2-3. 새 앱에서 고친 방법 (c57dd8f)
- 안드로이드에는 뒤로 가기 받는 곳(`BackHandler`)이 하나도 없어서 같은 증상이 났습니다. 옛 `navNativeBack` 순서 그대로 넣었습니다.
  - `ui/Settings.kt` 41줄: 하위 화면이 열려 있으면 설정 첫 화면으로, 아니면 설정을 닫습니다. 하위 화면(국가 262줄 · 기록 간격 316줄 · 휴지통 357줄 등)은 저마다 `BackHandler { onClose() }` 를 둡니다.
  - `ui/Shell.kt` 85~95줄: 맨 아래 받는 자리입니다. 탭이 오늘이 아니면 오늘로 갑니다. 오늘이면 2초 안에 한 번 더 눌러야 닫힙니다(`navExitAt` · `navSayExit` 과 같은 글 「한 번 더 누르면 앱이 닫힙니다」).
  - 그 밖의 위에 뜨는 화면들(BoatPage · Legal · PhotoUi · Port · ProfUi · PubUi · Recs · SeriesWrite · TalkUi · TaskUi · WxSpots · AdminUi 등)에도 `BackHandler { onClose() }` 를 넣었습니다.
- 아이폰은 설정이 `NavigationStack` + `NavigationLink`(`Settings.swift` 53 · 142~161줄)라 쓸어 넘기면 한 단계씩 돌아옵니다. 고칠 것이 없었습니다.

### 2-4. 옛 index.html 에 넣는 방법 (제안 — 추정)
- 아래 머리줄의 `<div class="mrhead">` 를 `<div class="mrhead" data-up="openSettings()">` 로 바꿉니다.
  - `openNoti` 36780줄, `openLook` 36892줄, `openTrkInt` 36915줄, `openCc` 37031줄, `openLang` 37067줄, `openMuted` 21177줄.
- `openNotiCats`(36710 · 36724줄)와 `openNotiSubs`(36733 · 36741줄)는 `data-up="openNoti()"` 로 바꿉니다.
- `openLegal` 은 가입 화면(17486 · 17992줄)에서도 열립니다. 그래서 설정에서 열었을 때만 붙입니다.
  - 예: `let legalUp = '';` 를 둡니다.
  - 설정 줄(36870줄)은 `onclick="legalUp='openSettings()';openLegal('terms')"` 로 바꿉니다.
  - 가입 쪽 버튼은 `legalUp=''` 로 엽니다.
  - `openLegal` 머리줄은 `` `<div class="mrhead"${legalUp ? ` data-up="${legalUp}"` : ''}>` `` 로 바꿉니다.
  - 탭 단추(39419줄 `openLegal('${kk}')`)는 `legalUp` 을 그대로 두므로 유지됩니다.
- `closeTopScreen` 의 `data-up` 길(34234~34242줄)은 위 화면으로 간 뒤 `navPush('screen:mrPanel')` 로 뒤로 칸을 되살립니다. 그래서 설정에서 한 번 더 뒤로 가면 설정이 닫힙니다. 원하는 동작입니다.
- 설정 첫 화면(36835줄)에는 `data-up` 을 붙이지 않습니다. 붙이면 설정에서 뒤로 가기가 끝나지 않습니다.
- `openWipe`(17538줄)는 로그인 화면(17309줄)에서 열리므로 이번 일과 상관없습니다.

### 2-5. 확인할 것
안드로이드 앱(캐퍼시터)에서 설정 › 알림 › 관심 분야로 들어갑니다. 뒤로 가기를 세 번 눌러 관심 분야 → 알림 → 설정 → (탭) 순서로 나오는지 봅니다. 화면 · 언어 · 국가 · 기록 간격 · 차단한 사람 · 약관도 한 번씩 봅니다.

---

## 3. 옮기다 발견해 고친 옛 앱 자체 버그

확인한 범위에서는 없습니다.

- 검수 1~11을 옮기며 옛 index.html 과 기능 단위로 견줬습니다. 다른 점은 모두 새 앱이 빠뜨리거나 잘못 옮긴 것이었고, 새 앱 쪽만 고쳤습니다.
  - 예: 검수 2 OldData 옮기기에서 `dirty=false` 로 못 올린 기록을 잃을 수 있던 것. 이것은 새 앱의 옮기기 코드 문제입니다.
- 검수 11의 번역 안 된 글자 「로그인 안 함」 · 「온라인/오프라인」 · 「보던 곳」 · 「옮긴 글 (허락 필요)」 · 「그동안 쓴 글」 은 옛 앱도 운영자에게 보내는 글이라 일부러 번역하지 않습니다(옛 39542~39606 · 50230~50232줄). 버그가 아닙니다.
