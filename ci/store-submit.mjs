// ★ 2026-12-27 — 스토어 「심사 보내기」 를 크롬 없이 한다 (사장님: 「심사올리는거 크롬없이 니가 되게한다 하지 않았나」)
//   .github/workflows/store-submit.yml 이 부른다. 구글 · 애플의 공식 API 만 쓴다. 열쇠는 저장소 비밀값(올리기에 쓰던 것 그대로).
//   받는 값: PLATFORM(android|ios|both) · VERSION(5.NN) · MODE(check|submit) · PLAY_SA · ASC_KEY_P8 · ASC_KEY_ID · ASC_KEY_ID_PLAIN · ASC_ISSUER_ID
//   글: ci/store/<VERSION>.json — { ko, en, ja, ru, testflight }
//   ★ check 는 읽기만 한다. submit 이어야 바꾸고 보낸다. 5.x 만 보낸다(새 앱 6.x 는 사장님이 써 보신 뒤 따로).
//   ★ 열쇠 · 토큰은 절대 찍지 않는다.
import crypto from 'node:crypto';
import fs from 'node:fs';
const { PLATFORM = 'both', VERSION = '', MODE = 'check' } = process.env;
const SUBMIT = MODE === 'submit';
if(!/^5\.\d{2,3}$/.test(VERSION)) die(`버전이 5.NN 꼴이 아닙니다: ${VERSION}`);
const NOTE = JSON.parse(fs.readFileSync(`ci/store/${VERSION}.json`, 'utf8'));
for(const k of ['ko', 'en', 'ja', 'ru', 'testflight']) if(!String(NOTE[k] || '').trim()) die(`출시 노트가 비었습니다: ${k}`);
for(const k of ['ko', 'en', 'ja', 'ru']) if([...NOTE[k]].length > 500) die(`구글은 500자까지입니다: ${k}`);
function die(m){ console.log('::error::' + m); process.exit(1); }
const b64u = b => Buffer.from(b).toString('base64url');
const sleep = ms => new Promise(r => setTimeout(r, ms));
async function call(base, tok, method, url, body){
  const r = await fetch(url.startsWith('http') ? url : base + url, { method, headers: Object.assign({ Authorization: 'Bearer ' + tok }, body ? { 'Content-Type': 'application/json' } : {}), body: body ? JSON.stringify(body) : undefined });
  const t = await r.text(); let j = null; try{ j = t ? JSON.parse(t) : {}; }catch(_){}
  if(!r.ok) throw new Error(`${method} ${url.split('?')[0]} → ${r.status} ${t.slice(0, 900)}`);
  return j;
}

// ───────────── 구글 플레이
async function play(){
  const sa = JSON.parse(process.env.PLAY_SA), now = Math.floor(Date.now() / 1000), PKG = 'kr.baetnil.app';
  const [maj, min] = VERSION.split('.').map(Number), code = String(maj * 1000 + min);
  const h = b64u(JSON.stringify({ alg: 'RS256', typ: 'JWT' })) + '.' + b64u(JSON.stringify({ iss: sa.client_email, scope: 'https://www.googleapis.com/auth/androidpublisher', aud: sa.token_uri, iat: now, exp: now + 3000 }));
  const tr = await fetch(sa.token_uri, { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: h + '.' + crypto.createSign('RSA-SHA256').update(h).sign(sa.private_key, 'base64url') }) });
  const tok = (await tr.json()).access_token; if(!tok) throw new Error('구글 토큰을 받지 못했습니다 ' + tr.status);
  const B = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PKG}`, g = (m, u, b) => call(B, tok, m, u, b);
  const e = (await g('POST', '/edits', {})).id; let done = false;
  try{
    const T = await g('GET', `/edits/${e}/tracks/production`);
    for(const r of T.releases || []) console.log('구글 프로덕션 |', r.name, '|', (r.versionCodes || []).join(','), '|', r.status, '| 노트', (r.releaseNotes || []).map(x => x.language).join(','));
    const r = (T.releases || []).find(x => (x.versionCodes || []).includes(code));
    if(!r){ if(SUBMIT) throw new Error(`프로덕션에 ${code} 초안이 없습니다`); console.log(`구글: ${code} 는 아직 안 올라감`); return; }
    if(r.status === 'completed'){ console.log(`구글: ${code} 는 이미 보냈습니다`); return; }
    if(!SUBMIT) return;
    if(r.status !== 'draft') throw new Error(`${code} 상태가 초안이 아닙니다: ${r.status}`);
    const rel = { name: VERSION, versionCodes: [code], status: 'completed', releaseNotes: [['ko-KR', 'ko'], ['en-US', 'en'], ['ja-JP', 'ja'], ['ru-RU', 'ru']].map(([language, k]) => ({ language, text: NOTE[k] })) };
    await g('PUT', `/edits/${e}/tracks/production`, { track: 'production', releases: [rel] });
    await g('POST', `/edits/${e}:validate`);
    await g('POST', `/edits/${e}:commit`);          // 바뀐 것이 그대로 구글 검토로 간다 (changesNotSentForReview 를 안 켠다)
    done = true; console.log(`★ 구글: ${VERSION}(${code}) 100% 출시로 검토에 보냈습니다`);
  } finally { if(!done) await g('DELETE', `/edits/${e}`).catch(() => {}); }
}

// ───────────── 애플
function appleKey(){
  for(const raw of [process.env.ASC_KEY_P8, process.env.ASC_KEY_ID]){
    const body = String(raw || '').replace(/-----[A-Z ]+-----/g, '').replace(/[^A-Za-z0-9+/=]/g, ''); if(body.length < 100) continue;
    try{ return crypto.createPrivateKey({ key: Buffer.from(body, 'base64'), format: 'der', type: 'pkcs8' }); }catch(_){}
  }
  throw new Error('애플 열쇠를 읽지 못했습니다');
}
async function apple(){
  const key = appleKey(), kid = String(process.env.ASC_KEY_ID_PLAIN || '').trim(), iss = String(process.env.ASC_ISSUER_ID || '').trim(), APP = '6811930420';
  const tok = () => { const n = Math.floor(Date.now() / 1000), h = b64u(JSON.stringify({ alg: 'ES256', kid, typ: 'JWT' })) + '.' + b64u(JSON.stringify({ iss, iat: n, exp: n + 900, aud: 'appstoreconnect-v1' })); return h + '.' + crypto.sign('sha256', Buffer.from(h), { key, dsaEncoding: 'ieee-p1363' }).toString('base64url'); };
  const a = (m, u, b) => call('https://api.appstoreconnect.apple.com', tok(), m, u, b);
  const rel = (type, id) => ({ data: { type, id } });
  // 지금 상태
  const vs = (await a('GET', `/v1/apps/${APP}/appStoreVersions?filter[platform]=IOS&limit=5`)).data;
  for(const v of vs) console.log('앱스토어 |', v.attributes.versionString, '|', v.attributes.appVersionState || v.attributes.appStoreState, '| 출시', v.attributes.releaseType);
  const groups = (await a('GET', `/v1/apps/${APP}/betaGroups?limit=50`)).data.filter(x => !x.attributes.isInternalGroup);
  console.log('외부 테스트 그룹 |', groups.map(x => x.attributes.name).join(', ') || '없음');
  const findBuild = async () => (await a('GET', `/v1/builds?filter[app]=${APP}&filter[preReleaseVersion.version]=${VERSION}&filter[preReleaseVersion.platform]=IOS&sort=-uploadedDate&limit=1`)).data[0];
  let bd = await findBuild();
  if(!SUBMIT){ console.log('빌드 |', bd ? `${VERSION}(${bd.attributes.version}) ${bd.attributes.processingState}` : `${VERSION} 은 아직 안 올라감`); return; }
  for(let i = 0; i < 80 && (!bd || bd.attributes.processingState === 'PROCESSING'); i++){ console.log('빌드 처리 기다리는 중…'); await sleep(30000); bd = await findBuild(); }
  if(!bd || bd.attributes.processingState !== 'VALID') throw new Error('쓸 수 있는 빌드가 없습니다: ' + (bd ? bd.attributes.processingState : '없음'));
  console.log(`빌드 | ${VERSION}(${bd.attributes.version}) VALID`);

  // 1) 앱스토어 심사 — ★ ci/store/<버전>.testflight-only 파일이 있으면 건너뛰고 테스트플라이트만 보낸다
  //    (2026-12-28 사장님 「그래」: 서명 방식이 바뀐 5.74 는 실제 아이폰에서 먼저 써 본 뒤 앱스토어로)
  if(fs.existsSync(`ci/store/${VERSION}.testflight-only`)) console.log('앱스토어: 이번에는 보내지 않습니다 (테스트플라이트만)');
  else await appStore();
  async function appStore(){
  let v = vs.find(x => x.attributes.versionString === VERSION);
  const st = x => x.attributes.appVersionState || x.attributes.appStoreState;
  if(v && !['PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED', 'INVALID_BINARY'].includes(st(v))) console.log(`앱스토어: ${VERSION} 은 이미 보냈습니다 (${st(v)})`);
  else {
    if(!v){ v = (await a('POST', '/v1/appStoreVersions', { data: { type: 'appStoreVersions', attributes: { platform: 'IOS', versionString: VERSION, releaseType: 'AFTER_APPROVAL' }, relationships: { app: rel('apps', APP) } } })).data; console.log('앱스토어: 새 버전', VERSION); }
    const L = (await a('GET', `/v1/appStoreVersions/${v.id}/appStoreVersionLocalizations?limit=50`)).data;
    if(!L.length) throw new Error('새 버전에 언어가 하나도 없습니다');
    for(const x of L){
      const k = x.attributes.locale.slice(0, 2); if(!NOTE[k]) throw new Error('노트가 없는 언어: ' + x.attributes.locale);
      if(!x.attributes.description) throw new Error('설명이 비어 있는 언어: ' + x.attributes.locale);
      await a('PATCH', `/v1/appStoreVersionLocalizations/${x.id}`, { data: { type: 'appStoreVersionLocalizations', id: x.id, attributes: { whatsNew: NOTE[k] } } });
    }
    console.log('앱스토어: 새로운 기능', L.map(x => x.attributes.locale).join(', '));
    await a('PATCH', `/v1/appStoreVersions/${v.id}/relationships/build`, rel('builds', bd.id));
    const rv = await a('GET', `/v1/appStoreVersions/${v.id}/appStoreReviewDetail`);          // 심사용 계정 안내가 이어졌는지 (내용은 찍지 않는다)
    if(!rv.data) throw new Error('심사 정보(연락처 · 심사용 계정)가 비어 있어 보내지 않습니다');
    const open = (await a('GET', `/v1/reviewSubmissions?filter[app]=${APP}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW&limit=5`)).data[0];
    const sub = open || (await a('POST', '/v1/reviewSubmissions', { data: { type: 'reviewSubmissions', attributes: { platform: 'IOS' }, relationships: { app: rel('apps', APP) } } })).data;
    const items = (await a('GET', `/v1/reviewSubmissions/${sub.id}/items?limit=20`)).data;
    if(!items.length) await a('POST', '/v1/reviewSubmissionItems', { data: { type: 'reviewSubmissionItems', relationships: { reviewSubmission: rel('reviewSubmissions', sub.id), appStoreVersion: rel('appStoreVersions', v.id) } } });
    else if(items.length > 1) throw new Error('심사 묶음에 다른 것이 같이 들어 있어 보내지 않습니다');
    await a('PATCH', `/v1/reviewSubmissions/${sub.id}`, { data: { type: 'reviewSubmissions', id: sub.id, attributes: { submitted: true } } });
    const s2 = (await a('GET', `/v1/reviewSubmissions/${sub.id}`)).data.attributes.state;
    console.log(`★ 앱스토어: ${VERSION}(${bd.attributes.version}) 심사에 보냈습니다 — ${s2}`);
  }
  }

  // 2) 테스트플라이트 외부 테스트
  if(groups.length !== 1) throw new Error('외부 테스트 그룹이 하나가 아니라 테스트플라이트는 보내지 않았습니다');
  const bl = (await a('GET', `/v1/builds/${bd.id}/betaBuildLocalizations?limit=50`)).data, kr = bl.find(x => x.attributes.locale === 'ko');
  if(kr) await a('PATCH', `/v1/betaBuildLocalizations/${kr.id}`, { data: { type: 'betaBuildLocalizations', id: kr.id, attributes: { whatsNew: NOTE.testflight } } });
  else await a('POST', '/v1/betaBuildLocalizations', { data: { type: 'betaBuildLocalizations', attributes: { locale: 'ko', whatsNew: NOTE.testflight }, relationships: { build: rel('builds', bd.id) } } });
  await a('POST', `/v1/betaGroups/${groups[0].id}/relationships/builds`, { data: [{ type: 'builds', id: bd.id }] });
  const bs = (await a('GET', `/v1/betaAppReviewSubmissions?filter[build]=${bd.id}`)).data[0];
  if(!bs) await a('POST', '/v1/betaAppReviewSubmissions', { data: { type: 'betaAppReviewSubmissions', relationships: { build: rel('builds', bd.id) } } });
  console.log(`★ 테스트플라이트: ${VERSION}(${bd.attributes.version}) 외부 테스트 「${groups[0].attributes.name}」 — ${bs ? bs.attributes.betaReviewState : '심사에 보냈습니다'}`);
}

let bad = 0;
for(const [k, f] of [['android', play], ['ios', apple]]){
  if(PLATFORM !== 'both' && PLATFORM !== k) continue;
  try{ await f(); }catch(e){ bad++; console.log(`::error::${k} — ${e.message}`); }
}
process.exit(bad ? 1 : 0);
