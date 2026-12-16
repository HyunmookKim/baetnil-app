import Foundation
import WebKit

// ★ HANDOFF 11 — 옛 앱(캐퍼시터)이 이 기기에 남긴 자료를 읽는 숨은 화면.
//   옛 앱은 capacitor://localhost 에서 돌았다. 같은 출처로 띄워야 그 localStorage · IndexedDB('baetnil' · kv)가 보인다.
//   화면에 붙이지 않는다. 읽기만 하고 아무것도 쓰지 않는다 (IndexedDB 가 없으면 새로 만들지 않는다).
@MainActor
final class OldWeb: NSObject, @preconcurrency WKScriptMessageHandler, @preconcurrency WKURLSchemeHandler {
    private static var keep: OldWeb?
    private var wv: WKWebView?
    private var done: ((String?) -> Void)?

    private static let PAGE = #"""
<!DOCTYPE html><html><head><meta charset="utf-8"></head><body><script>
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
  send();
})();
</script></body></html>
"""#

    static func read(_ f: @escaping (String?) -> Void) {
        let o = OldWeb(); keep = o; o.start(f)
    }
    private func start(_ f: @escaping (String?) -> Void) {
        done = f
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()                       // 옛 앱과 같은 저장소
        cfg.setURLSchemeHandler(self, forURLScheme: "capacitor")
        cfg.userContentController.add(self, name: "btOld")
        let w = WKWebView(frame: .zero, configuration: cfg)
        wv = w
        w.load(URLRequest(url: URL(string: "capacitor://localhost/")!))
        // 답이 없으면 이번에는 넘어가고 다음에 켤 때 다시 한다
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.end(nil) }
    }
    private func end(_ s: String?) {
        guard let f = done else { return }
        done = nil
        wv?.configuration.userContentController.removeScriptMessageHandler(forName: "btOld")
        wv = nil
        OldWeb.keep = nil
        f(s)
    }
    func userContentController(_ uc: WKUserContentController, didReceive message: WKScriptMessage) {
        end(message.body as? String)
    }
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        let data = Data(OldWeb.PAGE.utf8)
        let url = task.request.url ?? URL(string: "capacitor://localhost/")!
        task.didReceive(URLResponse(url: url, mimeType: "text/html", expectedContentLength: data.count, textEncodingName: "utf-8"))
        task.didReceive(data)
        task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
