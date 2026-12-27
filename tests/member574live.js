// 5.74 — 내보낸 회원·삭제한 등급이 되살아나던 것 (사장님: 「내보내기 했는데 왜 다시 회원으로 들어와 있지?」)
//   앱의 진짜 __saveBoat 를 꺼내, 파이어스토어의 「합쳐서 저장」 을 흉내 낸 서버에 붙여 두 기기로 본다. + 작은 고침들(세 테마)
//   쓰는 법: node tests/member574live.js www/index.html
const { chromium } = require('playwright'); const http=require('http'),fs=require('fs'),path=require('path');
const FILE=path.resolve(process.argv[2]||'www/index.html'); const src=fs.readFileSync(FILE,'utf8');
const server=http.createServer((rq,rs)=>{const u=rq.url.split('?')[0]; const f=u==='/'?FILE:path.join(path.dirname(FILE),u); fs.readFile(f,(e,d)=>{if(e){rs.writeHead(404);rs.end();return;} if(f.endsWith('.js'))rs.setHeader('Content-Type','text/javascript'); rs.writeHead(200);rs.end(d);});});
let pass=0,fail=0; const ok=(c,m,x)=>{ if(c) pass++; else { fail++; console.log('★ 실패:',m,x===undefined?'':JSON.stringify(x).slice(0,400)); } };
const i0=src.indexOf('window.__saveBoat = async (boat) => {'), i1=src.indexOf('\n    };',i0); const SAVE=src.slice(i0,i1)+'\n    };';
(async()=>{ await new Promise(r=>server.listen(8803,r)); const br=await chromium.launch();
 const open=async th=>{ const pg=await br.newPage({viewport:{width:390,height:844},locale:'ko-KR'}); pg.errs=[]; pg.on('pageerror',e=>pg.errs.push(String(e)));
  await pg.addInitScript(t=>{ try{ localStorage.setItem('bt_theme',t); localStorage.setItem('bt_setup','done'); localStorage.setItem('bt_welcome','done'); }catch(_){} },th);
  await pg.route(/baetnil\.com|githubusercontent|gstatic|googleapis|firebase/,r=>r.fulfill({status:200,body:''}));
  await pg.goto('http://localhost:8803/'); await pg.waitForTimeout(2500); return pg; };
 const pg=await open('sunset');
 const R=await pg.evaluate(async SAVE=>{ const out={};
  const tells=[]; window.tell=m=>{ tells.push(m); return Promise.resolve(); }; window.ask=()=>Promise.resolve(true); unlocked=true;
  const cp=x=>JSON.parse(JSON.stringify(x));
  const DEL={ __proto__:{ d:1 } }; let SV={}, net=true;                       // 흉내 서버
  const merge=(t,s)=>{ for(const k in s){ const v=s[k]; if(v===DEL){ delete t[k]; continue; }
    if(v&&typeof v==='object'&&!Array.isArray(v)&&Object.keys(v).length){ if(!t[k]||typeof t[k]!=='object'||Array.isArray(t[k])) t[k]={}; merge(t[k],v); } else t[k]=v; } };
  const uid=()=>window.__user.uid;
  const getDoc=async r=>{ if(!net) throw Object.assign(new Error('net'),{code:'unavailable'}); const d=SV[r]; if(!d||!d.members[uid()]) throw Object.assign(new Error('no'),{code:'permission-denied'}); return { exists:()=>true, data:()=>cp(d) }; };
  let 쓴수=0; const setDoc=async(r,b)=>{ 쓴수++; if(!net) throw new Error('net'); if(SV[r]&&!SV[r].members[uid()]) throw Object.assign(new Error('no'),{code:'permission-denied'}); SV[r]=SV[r]||{}; merge(SV[r],b); ver++; };
  // 흉내 트랜잭션 — 읽은 뒤 다른 저장이 끼면 처음부터 다시 (진짜와 같게)
  let ver=0, 늦게=null; const runTransaction=async(_,fn)=>{ for(let n=0;n<5;n++){ const v0=ver; let w=null; await fn({ get:getDoc, set:(r,b)=>{ w=[r,b]; } }); if(늦게){ const f=늦게; 늦게=null; await f(); } if(ver!==v0) continue; await setDoc(w[0],w[1]); return; } throw new Error('contention'); };
  new Function('fauth','doc','fdb','getDoc','setDoc','deleteField','BOAT_DEFAULTS','runTransaction','netWait','NET_SEC','fsSafe',SAVE)({ get currentUser(){ return window.__user; } },(d,c,id)=>id,null,getDoc,setDoc,()=>DEL,{},runTransaction,p=>p,15,x=>x);
  window.__boatIndex={ put:async()=>{} };
  window.__myBoats=async()=>Object.keys(SV).filter(k=>SV[k].members[uid()]).map(k=>Object.assign(cp(SV[k]),{id:k}));
  window.__boatLeft=async id=>net && !(SV[id]&&SV[id].members[uid()]);
  window.cloudPull=async()=>{}; 
  const on=(u,L)=>{ window.__user={uid:u}; boats=L; currentBoatId=L.length?L[0].id:null; window.currentBoatId=currentBoatId; };
  const B={ id:'B1', name:'견본', type:'sail', members:{}, memberNames:{me:'선주',x:'성주나',y:'다른이'}, ranks:{}, spec:{engine:'Yanmar'} }; seedRanks(B);
  const ls=rankList(B), low=ls[ls.length-1].id, mid=ls[2].id; B.members={ me:ownerRank(B).id, x:mid, y:low };
  on('me',[cp(B)]); out.first=await window.__saveBoat(boats[0]) && Object.keys(SV.B1.members).length;
  const 폰=boats, 컴=cp(boats), x기기=cp(boats);                                // 컴·x기기 = 옛 명단을 든 다른 기기
  await removeMemberUI('x'); await new Promise(r=>setTimeout(r,200)); out.afterRemove=cp(SV.B1); out.phone=cp(폰[0].members);
  on('me',컴); await window.__saveBoat(컴[0]); out.oldSave=cp(SV.B1.members); out.oldLocal=cp(컴[0].members);
  // 느린 저장이 읽은 뒤, 그 사이에 내보내기가 끝난 경우
  { const z=cp(SV.B1); SV.B1.members.q=mid; SV.B1.memAt=Object.assign({},SV.B1.memAt); on('me',폰); await mergeCloudBoats(); const 느린=cp(boats[0]), 빠른=boats[0]; 늦게=async()=>{ removeMember(빠른,'q'); await window.__saveBoat(빠른); }; await window.__saveBoat(느린); out.race=!!SV.B1.members.q; }
  // 옛 버전(5.73) 기기가 되살려 놓으면 5.74 가 다시 지운다
  SV.B1.members.x=mid; on('me',폰); await mergeCloudBoats(); out.v573local=cp(boats[0].members); await window.__saveBoat(boats[0]); out.v573srv=cp(SV.B1.members);
  // 내보내진 사람의 기기
  on('x',cp(x기기)); { const n0=쓴수; out.xSave=await window.__saveBoat(boats[0]); out.xTry=쓴수-n0; }
  on('x',x기기); await mergeCloudBoats(); out.xGone=boats.length;
  // 인터넷이 없을 때는 남의 배도 안 내린다 / 선주의 배는 거절당해도 안 내린다
  on('x',[cp(B)]); net=false; window.__myBoats=async()=>[]; await mergeCloudBoats(); out.offlineKeep=boats.length; net=true;
  on('me',[cp(B)]); const q=SV; SV={}; await mergeCloudBoats(); out.ownerKeep=boats.length; SV=q;
  window.__myBoats=async()=>Object.keys(SV).filter(k=>SV[k].members[uid()]).map(k=>Object.assign(cp(SV[k]),{id:k}));
  // 다시 받기
  on('me',폰); approveJoin('i1','x','성주나'); await new Promise(r=>setTimeout(r,300)); window.__invites={close:async()=>{}}; formOk(); await new Promise(r=>setTimeout(r,400));
  out.again=cp(SV.B1.members); await mergeCloudBoats(); out.againLocal=cp(boats[0].members);
  // 등급 바꾸기 — 옛 기기가 되돌리지 못한다
  assignRank(boats[0],'x',low); await window.__saveBoat(boats[0]); on('me',컴); await mergeCloudBoats(); await window.__saveBoat(컴[0]); out.rank=[SV.B1.members.x===low,컴[0].members.x===low];
  // 인터넷 없이 내보내면 알리고, 이어지면 지워진다
  on('me',폰); await mergeCloudBoats(); tells.length=0; net=false; await removeMemberUI('y'); await new Promise(r=>setTimeout(r,300)); out.offTell=tells.join('|'); out.offSrv=!!SV.B1.members.y; net=true; await mergeCloudBoats(); await new Promise(r=>setTimeout(r,200)); out.offLater=[!!SV.B1.members.y,!!boats[0].members.y];
  // 등급 삭제 · 제원 비우기
  const r=addRank(boats[0],'기관장'); await window.__saveBoat(boats[0]); out.rk1=!!SV.B1.ranks[r.id]; delRank(boats[0],r.id); await window.__saveBoat(boats[0]); await mergeCloudBoats(); out.rk2=[!!SV.B1.ranks[r.id],!!boats[0].ranks[r.id]];
  setBoatSpec('engine',''); await new Promise(z=>setTimeout(z,200)); await mergeCloudBoats(); out.spec=[SV.B1.spec.engine,boatSpec('engine')];
  // 권한 없는 크루가 저장해도 서버 명단을 안 건드린다
  SV.B1.members.c=low; SV.B1.members.z=low; SV.B1.memAt.z=Date.now(); on('c',[Object.assign(cp(SV.B1),{id:'B1'})]); const before=cp(SV.B1.members); await window.__saveBoat(boats[0]); out.crew=[before,cp(SV.B1.members)];
  // 처음 만드는 배
  on('me',[]); const N=cp(B); N.id='B2'; N.members={me:ownerRank(N).id}; boats=[N]; out.newBoat=await window.__saveBoat(N) && Object.keys(SV.B2.members);
  return out; },SAVE);
 ok(R.first===3,'처음 저장',R.first);
 ok(!R.afterRemove.members.x&&!R.afterRemove.memberNames.x&&R.afterRemove.members.me&&R.afterRemove.members.y,'내보내면 서버 명단·이름에서 지워지고 나머지는 그대로',R.afterRemove.members);
 ok(!R.phone.x,'기기 명단에서도',R.phone); ok(!R.oldSave.x&&!R.oldLocal.x,'옛 명단을 든 기기가 저장해도 안 살아난다',[R.oldSave,R.oldLocal]);
 ok(R.race===false,'읽고 쓰는 사이에 내보내기가 끝나도 안 살아난다');
 ok(!R.v573local.x&&!R.v573srv.x,'5.73 기기가 되살려 놓아도 다시 지운다',[R.v573local,R.v573srv]);
 ok(R.xSave===false&&R.xTry===0,'내보내진 사람의 저장은 시도조차 안 한다',[R.xSave,R.xTry]); ok(R.xGone===0,'내보내진 사람 기기에서 배가 내려간다',R.xGone); ok(R.offlineKeep===1,'인터넷이 없으면 안 내린다'); ok(R.ownerKeep===1,'선주의 배는 절대 안 내린다');
 ok(!!R.again.x&&!!R.againLocal.x,'다시 받으면 회원으로 남는다',[R.again,R.againLocal]); ok(R.rank[0]&&R.rank[1],'바꾼 등급을 옛 기기가 되돌리지 못한다',R.rank);
 ok(/클라우드에 올리지 못했습니다/.test(R.offTell)&&R.offSrv,'인터넷 없이 내보내면 못 올렸다고 알린다',R.offTell); ok(!R.offLater[0]&&!R.offLater[1],'이어지면 서버에서도 지워진다',R.offLater);
 ok(R.rk1&&!R.rk2[0]&&!R.rk2[1],'삭제한 등급이 되살아나지 않는다',R.rk2); ok(!R.spec[0]&&!R.spec[1],'비운 제원이 되살아나지 않는다',R.spec);
 ok(JSON.stringify(R.crew[0])===JSON.stringify(R.crew[1]),'권한 없는 크루의 저장은 명단을 안 바꾼다',R.crew); ok(R.newBoat&&R.newBoat.length===1,'처음 만드는 배가 저장된다',R.newBoat);
 ok(!pg.errs.length,'오류 없음',pg.errs); await pg.close();
 for(const th of ['sunset','black','light']){ const p=await open(th);
  const o=await p.evaluate(async()=>{ const o={}; window.tell=()=>Promise.resolve(); unlocked=true; window.__user={uid:'me'};
   window.__pub=Object.assign(window.__pub||{},{list:async()=>[{id:'p1',name:'견본',mlog:[{id:'m1',title:'교체',gear:'빌지펌프',kind:'빌지펌프',how:[1],lv:'com'}],review:[]}]});
   switchTab('others'); await new Promise(r=>setTimeout(r,500)); o.subs=typeof othersSub!=='undefined'?othersSub:''; 
   exploreAll=[{id:'p1',name:'견본',mlog:[{id:'m1',title:'교체',gear:'빌지펌프',kind:'빌지펌프',how:[1],lv:'com'}],review:[]}];
   const k0=window.expKind; window.expKind=()=>'maint'; expQ=''; const d=document.createElement('div'); d.innerHTML=expRowsHtml(); o.maint=d.querySelector('.fsub').textContent;
   window.expKind=()=>'boatrv'; d.innerHTML=expRowsHtml(); o.empty=d.textContent; window.expKind=k0;
   switchTab('community'); setComSub('talk'); await new Promise(r=>setTimeout(r,1500)); paintFab();
   o.write=[...document.querySelectorAll('button')].filter(b=>b.offsetParent!==null||getComputedStyle(b).position==='fixed').map(b=>b.textContent.trim()).filter(x=>/^\+? ?글쓰기$/.test(x)); o.fab=document.getElementById('fabHost').innerText; o.html=document.getElementById('fabHost').innerHTML.slice(0,200);
   o.nm=['東京湾マリーナ','女川町ビジターバース','ステラポラリス（スカンジナビア）元停泊地','小型船着場'].map(n=>(SPOT_NM['jp|'+n]||[])[0]); return o; });
  ok(o.maint==='빌지펌프',th+' 빌지펌프 한 번만',o.maint); ok(/「제품 리뷰 · 배 리뷰」/.test(o.empty),th+' 배 리뷰 안내',o.empty);
  ok(/writeTalk|글쓰기|fab/.test(o.fab+o.html)&&o.write.length<=1,th+' 글쓰기 버튼은 하나',[o.write,o.fab,o.html]); ok(o.nm.every(Boolean),th+' 일본 마리나 한글 이름',o.nm); ok(!p.errs.length,th+' 오류 없음',p.errs);
  await p.screenshot({path:'/tmp/talk574-'+th+'.png'}).catch(()=>{}); await p.close(); }
 console.log('통과',pass,'· 실패',fail); await br.close(); server.close(); process.exit(fail?1:0); })().catch(e=>{console.log('★ 멈춤',e);process.exit(1);});
