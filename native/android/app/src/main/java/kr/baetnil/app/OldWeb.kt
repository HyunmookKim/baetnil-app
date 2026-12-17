package kr.baetnil.app

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.WebViewAssetLoader
import java.io.ByteArrayInputStream

// ★ HANDOFF 11 — 옛 앱(캐퍼시터)이 이 기기에 남긴 자료를 읽는 숨은 화면.
//   옛 앱은 https://localhost 에서 돌았다. 같은 출처로 띄워야 그 localStorage · IndexedDB('baetnil' · kv)가 보인다.
//   화면에 붙이지 않는다. 읽기만 하고 아무것도 쓰지 않는다 (IndexedDB 가 없으면 새로 만들지 않는다).
object OldWeb {
    private const val PAGE = """<!DOCTYPE html><html><head><meta charset="utf-8"></head><body><script>
(async function(){
  var out = { ls: {}, kv: {}, idb: false };
  function send(){
    var s = JSON.stringify(out);
    try{ if(window.BtOld) return window.BtOld.done(s); }catch(_){}
    try{ window.webkit.messageHandlers.btOld.postMessage(s); }catch(_){}
  }
  try{ for(var i = 0; i < localStorage.length; i++){ var k = localStorage.key(i); out.ls[k] = localStorage.getItem(k); } }catch(_){}
  try{
    var has = true;
    if(indexedDB.databases){ var l = await indexedDB.databases(); has = l.some(function(d){ return d.name === 'baetnil'; }); }
    if(has){
      var db = await new Promise(function(res, rej){
        var q = indexedDB.open('baetnil');
        q.onupgradeneeded = function(){ try{ q.transaction.abort(); }catch(_){} };
        q.onsuccess = function(){ res(q.result); };
        q.onerror = function(){ rej(q.error); };
      });
      if(db.objectStoreNames.contains('kv')){
        var st = db.transaction('kv', 'readonly').objectStore('kv');
        var rk = st.getAllKeys(), rv = st.getAll();
        function done(r){ return new Promise(function(res, rej){ r.onsuccess = function(){ res(r.result); }; r.onerror = function(){ rej(r.error); }; }); }
        var keys = await done(rk), vals = await done(rv);
        keys.forEach(function(k, i){ out.kv[String(k)] = vals[i]; });
        out.idb = true;
      }
      db.close();
    }
  }catch(_){}
  // ★ 옛 앱 「아직 못 올린 것」 (unsentCount · rowMark · markFromSnap) — 옛 앱은 기록 한 줄마다
  //   strHash(JSON.stringify(줄)) 지문을 올린 자국(mark@<배>)과 대 본다. 지문은 옛 앱과 똑같이 이 화면에서 낸다
  //   (다른 언어로 다시 글자로 만들면 칸 순서 · 숫자 꼴이 달라져 지문이 어긋난다).
  //   물품 · 휴지통은 옛 앱이 읽을 때 migrate 를 거친 뒤 지문을 냈으니 여기서도 같은 migrate 를 거친다.
  function strHash(s){ var h = 0, x = String(s); for(var i = 0; i < x.length; i++) h = (h * 31 + x.charCodeAt(i)) | 0; return h.toString(36); }
  function migrate(arr){ return (arr || []).map(function(i){
    if(i && i.gone) return i;
    var o = Object.assign({ box: false, parentId: null, unit: '' }, i);
    o.photos = Array.isArray(i.photos) ? i.photos : (i.photo ? [i.photo] : []);
    o.unit = i.unit || '';
    delete o.photo;
    return o; }); }
  out.fp = {};
  function fpOf(tag, v, mig){
    if(typeof v === 'string'){ try{ v = JSON.parse(v); }catch(_){ return; } }
    if(!Array.isArray(v)) return;
    try{ if(mig) v = migrate(v); }catch(_){}
    var m = {}, any = false;
    v.forEach(function(x){ if(x && typeof x === 'object' && x.id != null){ m[String(x.id)] = strHash(JSON.stringify(x)); any = true; } });
    if(any) out.fp[tag] = m;
  }
  try{ Object.keys(out.kv).forEach(function(k){ var n = k.split('@')[0]; fpOf('kv:' + k, out.kv[k], n === 'all' || n === 'trash'); }); }catch(_){}
  try{ Object.keys(out.ls).forEach(function(k){ if(k.indexOf('bt_') !== 0) return; var n = k.split('@')[0];
    fpOf('ls:' + k, out.ls[k], n === 'bt_items' || n === 'bt_trash'); }); }catch(_){}
  send();
})();
</script></body></html>"""

    private class Bridge(val f: (String) -> Unit) {
        @JavascriptInterface fun done(s: String) = f(s)
    }

    @SuppressLint("SetJavaScriptEnabled")
    fun read(c: Context, done: (String?) -> Unit) {
        val main = Handler(Looper.getMainLooper())
        var wv: WebView? = null
        var fin = false
        fun end(s: String?) = main.post {
            if (fin) return@post
            fin = true
            runCatching { wv?.destroy() }; wv = null
            done(s)
        }
        val loader = WebViewAssetLoader.Builder().setDomain("localhost")
            .addPathHandler("/", WebViewAssetLoader.PathHandler { _ ->
                WebResourceResponse("text/html", "utf-8", ByteArrayInputStream(PAGE.toByteArray(Charsets.UTF_8)))
            }).build()
        val w = runCatching { WebView(c) }.getOrNull() ?: run { done(null); return }
        wv = w
        w.settings.javaScriptEnabled = true
        w.settings.domStorageEnabled = true
        w.addJavascriptInterface(Bridge { s -> end(s) }, "BtOld")
        w.webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(view: WebView, req: WebResourceRequest): WebResourceResponse? =
                loader.shouldInterceptRequest(req.url)
        }
        main.postDelayed({ end(null) }, 20_000)   // 답이 없으면 이번에는 넘어가고 다음에 켤 때 다시 한다
        w.loadUrl("https://localhost/")
    }
}
