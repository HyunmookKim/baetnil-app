import Foundation
import SwiftUI
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions

// ── 글 덩이 → 글자 (옛 앱 richText · tblText · blocksText). 안드로이드 Talk.kt 의 Txt 와 같다.
enum Txt {
    private static let TBL_SEP = " | "
    static func richText(_ html: String?) -> String {
        var s = html ?? ""
        s = s.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
        s = s.replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'")
        return s.replacingOccurrences(of: "&amp;", with: "&")
    }
    static func tblText(_ x: J) -> String {
        Rich.tblNorm(x).rows.map { r in
            r.map { c in richText(c).replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
                .joined(separator: TBL_SEP)
        }.joined(separator: "\n")
    }
    static func hOn(_ x: J) -> Bool {
        let v = x.o["h"]
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.doubleValue != 0 }
        if let s = v as? String { return !s.isEmpty && s != "0" && s != "false" }
        return false
    }
    static func blocksText(_ blocks: [J]) -> String {
        blocks.filter { $0.s("t") != "photo" && $0.s("t") != "video" }.map { x -> String in
            let v: String
            switch x.s("t") {
            case "table": v = tblText(x)
            case "list": v = x.arr("items").map { "· " + richText(Val.str($0)) }.joined(separator: "\n")
            default: v = hOn(x) ? richText(x.s("v")) : Val.str(x.o["v"])
            }
            return v.replacingOccurrences(of: "\\n{2,}", with: "\n", options: .regularExpression)
        }.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/*
 * ★ 남의 말로 쓴 글 옮겨 보기 (옛 앱 TR_ON · TR_GOT · TR_BUSY · TR_SKIP · trKey · trSameLang · trMine · trDrop · trView
 *   · trCmt · trPick · trIn · trBlocks · trBar · trGo · trOff · trAuto · trPump · trListAuto · trRow · trLangChanged · window.__tr.get)
 *   화면 글자(I18N)와는 다른 일이다. 사람이 쓴 글(게시판 · 배 소개 · 기록)을 보는 사람 말로 옮긴다.
 *   ★ 내 말이 아닌 글은 알아서 옮겨서 보여 준다(4.70). 단추는 「원문 보기」 하나 — 누른 글은 다시 안 옮긴다.
 *   ★ 옮긴 것은 서버(함수 tr)가 글 밑 …/tr/{말} 에 담아 둔다. 담긴 것을 먼저 읽으므로 같은 글은 한 번만 값이 든다.
 *   ★ 원문을 지우지 않는다 — 기계가 옮긴 것이라 틀릴 수 있다. 안드로이드 Tr.kt 와 같다.
 */
@MainActor
final class Tr: ObservableObject {
    static let shared = Tr()
    private var on: [String: Bool] = [:]
    private var got: [String: J] = [:]
    private var busy: [String: Bool] = [:]
    private var skip: [String: Bool] = [:]
    private let PAR = 3
    private let LIST_MAX = 15
    private struct Job { let coll: String; let id: String; let key: String }
    private var q: [Job] = []
    private var run = 0
    /// 옮긴 것이 바뀌면 화면이 다시 그린다 (옛 앱 trRepaint)
    @Published private(set) var ver = 0
    private func bump() { ver += 1 }

    func key(_ coll: String, _ id: String) -> String { "\(coll):\(id)" }
    private func lang() -> String { I18n.lang() }
    private var signedIn: Bool { FirebaseApp.app() != nil && Login.user != nil }

    // 이 글이 지금 쓰는 말과 같은 말인가 — 글자를 세어서 가린다
    func sameLang(_ text: String?, _ lang: String) -> Bool {
        let x = String((text ?? "").prefix(400))
        var han = 0, cyr = 0, lat = 0, kana = 0, cjk = 0
        for u in x.unicodeScalars {
            let v = u.value
            if v >= 0xAC00 && v <= 0xD7A3 { han += 1 }
            else if (v >= 0x0410 && v <= 0x044F) || v == 0x0401 || v == 0x0451 { cyr += 1 }
            else if (v >= 0x41 && v <= 0x5A) || (v >= 0x61 && v <= 0x7A) { lat += 1 }
            else if v >= 0x3040 && v <= 0x30FF { kana += 1 }
            else if v >= 0x4E00 && v <= 0x9FFF { cjk += 1 }
        }
        let top = max(han, cyr, lat, kana + cjk)
        if top < 2 { return true }
        switch lang {
        case "ko": return han == top
        case "ru": return cyr == top
        case "en": return lat == top
        case "ja": return han == 0 && (kana > 0 || (cjk > 0 && cjk == top))
        default: return true
        }
    }
    // 「이 글은 내 말로 쓰였나」 — 판단하는 곳을 하나로 둔다
    func mine(_ src: String?, _ cmt: String?) -> Bool {
        let c = (cmt ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return sameLang(src, lang()) && (c.isEmpty || sameLang(c, lang()))
    }
    // 댓글이 달리거나 지워지면 옮겨 둔 것을 버린다
    func drop(_ coll: String, _ id: String) {
        let k = key(coll, id)
        for g in got.keys where g.hasPrefix(k + ":") { got[g] = nil }
        bump()
    }
    // 지금 이 글을 옮겨서 보고 있나 (아니면 nil — 원문 그대로다)
    func view(_ coll: String, _ id: String) -> J? {
        guard on[key(coll, id)] == true else { return nil }
        return got[key(coll, id) + ":" + lang()]
    }
    func cmt(_ tv: J?, _ id: String, _ orig: String?) -> String {
        let v = Val.str((tv?.o["c"] as? [String: Any])?[id])
        return v.isEmpty ? (orig ?? "") : v
    }
    func pick(_ tv: J?, _ field: String, _ orig: String?) -> String {
        let v = Val.str(tv?.o[field])
        return v.isEmpty ? (orig ?? "") : v
    }
    func row(_ coll: String, _ id: String, _ field: String, _ orig: String?) -> String { pick(view(coll, id), field, orig) }
    // 배 문서 「안의」 기록 (서버가 배 하나를 통째로 옮겨 out.L = { mlog:{ id:{title,h0,…} } } 로 준다)
    func inArr(_ arr: String, _ id: String, _ field: String, _ orig: String?, _ boatId: String) -> String {
        let tv = view("boatPublic", boatId)
        let l = (tv?.o["L"] as? [String: Any])?[arr] as? [String: Any]
        let v = Val.str((l?[id] as? [String: Any])?[field])
        return v.isEmpty ? (orig ?? "") : v
    }
    // 옮겨 온 글자를 덩이에 도로 끼운다 — 사진은 건드리지 않는다
    func blocks(_ blocks: [J], _ text: String?) -> [J] {
        let src = text ?? ""
        if src.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return blocks }
        // 빈 줄(줄바꿈 두 개 이상)로 가른다 — 옛 앱 split(/\n{2,}/)
        let parts = src.replacingOccurrences(of: "\n{2,}", with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}")
        let isMedia = { (b: J) in b.s("t") == "photo" || b.s("t") == "video" }
        let need = blocks.filter { !isMedia($0) }.count
        if parts.count != need {
            var flat = [J(o: ["t": "text", "v": src])]
            flat.append(contentsOf: blocks.filter(isMedia))
            return flat
        }
        var i = 0
        var out: [J] = []
        for b in blocks {
            if isMedia(b) { out.append(b); continue }
            let v = i < parts.count ? parts[i] : ""
            i += 1
            switch b.s("t") {
            case "list":
                let items = v.components(separatedBy: "\n").map { $0.replacingOccurrences(of: "^·\\s*", with: "", options: .regularExpression) }
                    .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                var o: [String: Any] = ["t": "list", "items": items.isEmpty ? [v] : items]
                if let ord = b.o["ord"] { o["ord"] = ord }
                out.append(J(o: o))
            case "table": out.append(tblFromText(v, b))
            default: out.append(J(o: ["t": b.s("t") == "head" ? "head" : "text", "v": v]))
            }
        }
        while i < parts.count {
            if !parts[i].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { out.append(J(o: ["t": "text", "v": parts[i]])) }
            i += 1
        }
        return out
    }
    // 글자 → 표 (옛 앱 tblFromText). 칸 수는 원래 표를 따른다
    private func tblFromText(_ v: String, _ like: J) -> J {
        let l = Rich.tblNorm(like)
        let w = max(l.rows.first?.count ?? 2, 1)
        let esc = { (z: String) in z.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;") }
        let rows: [[String]] = v.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.map { ln in
            var c = Array(ln.components(separatedBy: "|").map { esc($0.trimmingCharacters(in: .whitespaces)) }.prefix(12))
            while c.count < w { c.append("") }
            return c
        }
        return J(o: ["t": "table", "head": l.head ? 1 : 0, "rows": rows.isEmpty ? l.rows : rows])
    }

    // 배 소개를 글자로 (옛 앱 introText) — 사진 · 영상은 뺀다
    func introText(_ intro: [J]) -> String {
        intro.filter { $0.s("t") != "photo" && $0.s("t") != "video" }.map { p -> String in
            switch p.s("t") {
            case "table": return Txt.tblText(p).replacingOccurrences(of: "\n", with: " ")
            case "list": return p.arr("items").map { Txt.richText(Val.str($0)) }.joined(separator: " ")
            default: return Txt.hOn(p) ? Txt.richText(Val.str(p.o["v"])) : Val.str(p.o["v"])
            }
        }.joined(separator: " ")
    }
    // 배 하나를 어느 말로 썼는지 가릴 글 (옛 앱 pubBoatText) — 소개 + 기록 제목 앞 다섯 개씩
    func pubBoatText(_ x: J?) -> String {
        guard let x else { return "" }
        var bits = [introText(x.arr("intro").compactMap { ($0 as? [String: Any]).map { J(o: $0) } })]
        for k in ["mlog", "voyage", "review"] {
            for r in x.arr(k).prefix(5) {
                let t = Val.str((r as? [String: Any])?["title"])
                if !t.isEmpty { bits.append(t) }
            }
        }
        return String(bits.filter { !$0.isEmpty }.joined(separator: " ").prefix(400))
    }

    // 파이어스토어 값 → 글자로 옮길 수 있는 값
    nonisolated private static func plain(_ v: Any) -> Any {
        if let t = v as? Timestamp { return Track.iso(Int64(t.dateValue().timeIntervalSince1970 * 1000)) }
        if let m = v as? [String: Any] { return m.mapValues { plain($0) } }
        if let a = v as? [Any] { return a.map { plain($0) } }
        if v is String || v is NSNumber || v is NSNull { return v }
        return "\(v)"
    }
    // 함수를 부르기 전에 먼저 글 밑을 들여다본다 (옛 앱 window.__tr.get) — 글(JSON)로 넘긴다
    //   ★ 옛 5.67 — only 면 담아 둔 것만 읽는다 — 로그인 안 한 사람도 남이 옮겨 둔 것은 본다. 함수는 안 부른다
    nonisolated private static func fetch(_ coll: String, _ id: String, _ lang: String, force: Bool = false, only: Bool = false) async throws -> String? {
        if !force, let d = try? await Firestore.firestore().collection(coll).document(id).collection("tr").document(lang).getDocument(),
           d.exists, let m = d.data() {
            return JSONText.str((plain(m) as? [String: Any]) ?? [:])
        }
        if only { return nil }
        let r = try await Functions.functions(region: "asia-northeast3").httpsCallable("tr").call(["coll": coll, "id": id, "lang": lang])
        guard let m = r.data as? [String: Any] else { return nil }
        return JSONText.str((plain(m) as? [String: Any]) ?? [:])
    }
    //   ★ 2026-12-17 사장님 지적 — 일본어로 바꿨는데 남의 배 항해일지 · 정비수첩 제목이 한국어로 남았다.
    //     서버 함수 tr 은 배 하나에 한 번 부를 때 LIST_TOTAL(12000자)까지만 옮기고 「못 옮긴 칸은 다음에 다시 온다」 고 되어 있다.
    //     그런데 앱은 담아 둔 것(…/tr/{말})이 있으면 그것만 읽고 함수를 다시 안 불렀다 → 처음에 못 옮긴 기록은 영영 원문.
    //     그래서 배 문서를 알면, 담아 둔 것에 빠진 칸이 있을 때 함수를 부른다(서버 listNeed 와 같은 셈).
    //     서버는 빠진 칸만 옮기고 나머지는 담아 둔 것 그대로 주므로 값이 두 번 들지 않는다. 안드로이드 Tr.kt 와 같다.
    func get(_ coll: String, _ id: String, _ lang: String, force: Bool = false, only: Bool = false) async throws -> J? {
        guard let s = try await Tr.fetch(coll, id, lang, force: force, only: only) else { return nil }
        let o = JSONText.obj(s)
        if o.isEmpty { return nil }
        let g = J(o: o)
        if !force, !only, coll == "boatPublic", let doc = docs[key(coll, id)], missing(doc, g) > 0 {
            return try await get(coll, id, lang, force: true)
        }
        return g
    }
    // 배 문서 (목록에서 넘겨받는다) — 담아 둔 번역에 빠진 칸을 세는 데만 쓴다
    private var docs: [String: J] = [:]
    func keepDoc(_ coll: String, _ id: String, _ doc: J?) { if let doc { docs[key(coll, id)] = doc } }
    // 서버 함수 tr 의 OK.boatPublic 과 같은 칸 — 글자가 있는데 담아 둔 번역에 없는 칸 수 (서버 listNeed 와 같은 셈)
    private let LIST_F: [(String, [String])] = [("mlog", ["title", "note", "used"]),
        ("voyage", ["title", "note", "from", "to"]),
        ("review", ["title", "text", "bad", "note", "used"])]
    func missing(_ doc: J, _ kept: J?) -> Int {
        func has(_ m: [String: Any]?, _ f: String) -> Bool { if let v = m?[f], !(v is NSNull) { return true }; return false }
        func txt(_ v: Any?) -> Bool { !Val.str(v).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        var n = 0
        for f in ["name", "port"] where !has(kept?.o, f) && txt(doc.o[f]) { n += 1 }
        let L = kept?.o["L"] as? [String: Any]
        for (arr, fs) in LIST_F {
            for re in doc.arr(arr) {
                guard let r = re as? [String: Any] else { continue }
                let rid = Val.str(r["id"]); if rid.isEmpty { continue }
                let cur = (L?[arr] as? [String: Any])?[rid] as? [String: Any]
                for f in fs where !has(cur, f) && txt(r[f]) { n += 1 }
                if arr == "mlog" {
                    for (i, h) in ((r["how"] as? [Any]) ?? []).enumerated() where !has(cur, "h\(i)") && txt((h as? [String: Any])?["v"]) { n += 1 }
                }
            }
        }
        return n
    }

    // 글 위에 붙는 한 줄이 무엇을 보일지 (옛 앱 trBar) — "on" 원문 보기 · "busy" 번역하는 중 · "go" 번역 보기 · "" 아무것도
    func bar(_ coll: String, _ id: String, _ src: String?, _ cmt: String? = nil) -> String {
        let k = key(coll, id)
        if on[k] == true { return "on" }
        if busy[k] == true { return "busy" }
        let kept = skip[k] == true && got[k + ":" + lang()] != nil
        let c = (cmt ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        // ★ 옛 5.67 — 로그인 안 했어도 남이 옮겨 둔 것은 읽어 보여 준다 (함수는 안 부른다). 단추는 안 낸다
        if !kept && !signedIn {
            if skip[k] != true && !mine(src, c) { Task { @MainActor in self.auto(coll, id, src, c) } }
            return ""
        }
        if mine(src, c) { return "" }
        // 그리는 도중에 상태를 바꾸지 않는다 — 그린 뒤에 줄을 세운다
        if skip[k] != true {
            Task { @MainActor in self.auto(coll, id, src, c) }
            return ""
        }
        return "go"
    }
    func go(_ coll: String, _ id: String) {
        let k = key(coll, id), lg = lang()
        if got["\(k):\(lg)"] != nil { on[k] = true; bump(); return }
        if busy[k] == true { return }
        busy[k] = true
        bump()
        Task { @MainActor in
            do {
                guard let g = try await self.get(coll, id, lg) else { throw NSError(domain: "tr", code: 0, userInfo: [NSLocalizedDescriptionKey: I18n.t("번역할 내용이 없습니다")]) }
                self.got["\(k):\(lg)"] = g
                self.on[k] = true
            } catch {
                Say.tell(I18n.t("번역하지 못했습니다") + "\n\n" + I18n.t(error.localizedDescription), kind: "bad")
            }
            self.busy[k] = false
            self.bump()
        }
    }
    func off(_ coll: String, _ id: String) {
        on[key(coll, id)] = false
        skip[key(coll, id)] = true      // 원어로 보겠다고 했으면 다시 자동으로 옮기지 않는다
        bump()
    }
    func auto(_ coll: String, _ id: String, _ src: String?, _ cmt: String? = nil, doc: J? = nil) {
        keepDoc(coll, id, doc)
        // ★ 옛 5.67 — 로그인 안 했어도 남이 옮겨 둔 것은 읽는다 (pump 가 함수는 안 부른다). 파이어베이스가 없는 빌드면 그만
        guard FirebaseApp.app() != nil else { return }
        let k = key(coll, id), lg = lang()
        if skip[k] == true || on[k] == true || busy[k] == true { return }
        if got["\(k):\(lg)"] != nil { on[k] = true; bump(); return }
        if mine(src, cmt) { return }
        if q.contains(where: { $0.key == k }) { return }
        q.append(Job(coll: coll, id: id, key: k))
        pump()
    }
    private func pump() {
        while run < PAR && !q.isEmpty {
            let job = q.removeFirst()
            run += 1
            Task { @MainActor in
                let lg = self.lang()
                self.busy[job.key] = true
                let login = self.signedIn
                if var g = try? await self.get(job.coll, job.id, lg, only: !login) {
                    self.got[job.key + ":" + lg] = g
                    self.on[job.key] = true
                    // ★ 한 번에 12000자까지만 옮기므로 기록이 많은 배는 여러 번 불러야 다 옮겨진다.
                    //   빠진 칸이 줄어드는 동안만 다시 부른다 (안 줄면 오늘 한도를 다 썼거나 옮길 수 없는 칸 — 맴돌지 않는다)
                    if login, job.coll == "boatPublic", let doc = self.docs[job.key] {
                        var left = self.missing(doc, g), round = 0
                        while left > 0 && round < 4 {
                            round += 1
                            self.bump()
                            guard let g2 = try? await self.get(job.coll, job.id, lg, force: true) else { break }
                            let left2 = self.missing(doc, g2)
                            self.got[job.key + ":" + lg] = g2
                            g = g2
                            if left2 >= left { break }
                            left = left2
                        }
                    }
                }       // 조용히 넘어간다 — 못 옮겼다고 화면을 막지 않는다
                self.busy[job.key] = false
                self.run -= 1
                self.bump()
                self.pump()
            }
        }
    }
    // 목록도 옮긴다 (4.79) — 눈에 들어오는 앞쪽 몇 줄만
    func listAuto(_ coll: String, _ rows: [J], _ srcOf: @escaping (J) -> String) {
        Task { @MainActor in
            for r in rows.prefix(self.LIST_MAX) {
                let id = r.id
                if id.isEmpty { continue }
                let k = self.key(coll, id)
                if self.skip[k] == true { continue }
                if self.got[k + ":" + self.lang()] != nil {
                    if self.on[k] != true { self.on[k] = true; self.bump() }
                    continue
                }
                let src = srcOf(r)
                if src.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
                self.auto(coll, id, src, doc: r)
            }
        }
    }
    // 말을 바꾸면 옮겨 둔 것을 다시 고른다
    func langChanged() {
        for k in on.keys where got[k + ":" + lang()] == nil { on[k] = false }
        q.removeAll()
        bump()
    }

    // ══ 문서가 없고 글자만 있는 것 (옛 앱 TR_WORD · trChunks · trSend · trWord · trWordsAuto · window.__tr.text)
    //   앱에 든 정박지 · 나라 꾸러미 · 뉴스 · 이름표처럼 파이어스토어에 문서가 없는 글자는 함수 trText 가 해시로 한 번만 옮기고 담아 둔다.
    //   ★ 서버가 정한 한도다(TXT_N · TXT_TOTAL). 넘기면 통째로 거절당한다.
    private let TR_SEND_N = 60          // 한 번에 몇 도막까지
    private let TR_SEND_CHARS = 6000    // 한 번에 몇 글자까지
    private let TR_WORD_MAX = 120       // 한 화면에서 모을 도막 수 (나눠서 여러 번 보낸다)
    private var wordGot: [String: [String: String]] = [:]     // '말' → { 원문: 옮긴 글 }
    private var wordBusy = false
    // 한도에 맞게 나눈다 (옛 앱 trChunks)
    private func chunks(_ words: [String]) -> [[String]] {
        var out: [[String]] = []
        var cur: [String] = []
        var n = 0
        for k in words {
            if cur.count >= TR_SEND_N || n + k.count > TR_SEND_CHARS {
                if !cur.isEmpty { out.append(cur) }
                cur = []
                n = 0
            }
            cur.append(k)
            n += k.count
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
    nonisolated private static func fetchText(_ part: [String], _ lang: String) async throws -> [String?] {
        let r = try await Functions.functions(region: "asia-northeast3").httpsCallable("trText").call(["texts": part, "lang": lang])
        let arr = ((r.data as? [String: Any])?["out"] as? [Any]) ?? []
        return arr.map { $0 as? String }
    }
    // 한 묶음을 보내 담아 둔다. 옮긴 것이 하나라도 있으면 true. ★ 실패한 것은 못 박지 않는다 — 다음에 다시 온다 (옛 앱 trSend)
    private func send(_ part: [String], _ lang: String) async -> Bool {
        guard let arr = try? await Tr.fetchText(part, lang) else { return false }   // 오늘치를 다 썼거나 서버가 거절했다
        var n = 0
        for (i, k) in part.enumerated() {
            guard i < arr.count, let v = arr[i] else { continue }
            wordGot[lang, default: [:]][k] = v
            if v != k { n += 1 }
        }
        return n > 0
    }
    // ══ 뉴스 (옛 앱 TR_NEWS · trNewsOn · newsShow · newsNeedTr · newsTrBar · newsTrOff · newsTrBack · newsTrAuto — 안드로이드 Tr 와 같다)
    //   ★ 4.81 — 보이는 글자는 누르지 않아도 제 말로 나온다. 남는 단추는 「원문 보기」 하나, 누른 뒤 돌아갈 「번역 보기」.
    private let NEWS_TR_MAX = 40        // 기사 수 (제목+요약이므로 도막은 그 두 배)
    private var newsGot: [String: [String: String]] = [:]     // '말' → { 원문: 옮긴 글 }
    private(set) var newsOn = false      // 지금 옮겨서 보고 있나 (옛 trNewsOn)
    private var newsSkip = false         // 「원문 보기」 를 누른 사람에게는 다시 안 옮긴다 (그 화면에 있는 동안)
    private var newsBusy = false
    func newsGotNow() -> [String: String] { newsGot[lang()] ?? [:] }
    // 화면에 낼 글자 — 옮겨서 보기를 켰고 옮긴 것이 있으면 그것을 쓴다
    func newsShow(_ v: String?) -> String {
        let k = v ?? ""
        if newsOn, let g = newsGot[lang()]?[k], !g.isEmpty { return g }
        return k
    }
    private func newsNeed(_ rows: [J]) -> Bool { rows.contains { !sameLang(News.title($0) + " " + News.sum($0), lang()) } }
    // 줄 모양: "" (아무것도) · "busy" · "back"(번역 보기) · "on"(자동 번역된 글입니다 · 원문 보기)
    func newsBar(_ rows: [J]) -> String {
        if rows.isEmpty { return "" }
        if newsBusy { return "busy" }
        let got = newsGot[lang()] ?? [:]
        if !newsOn {
            if !newsSkip || !newsNeed(rows) { return "" }
            // 옮겨 둔 것이 없으면 새로 옮겨야 한다 — 로그인 · 인터넷이 없으면 단추를 내지 않는다 (trBar 와 같다)
            if got.isEmpty && (!signedIn || !Photos.isOnline) { return "" }
            return "back"
        }
        if !newsNeed(rows) { return "" }          // 원래 내 말이면 아무 말도 안 낸다
        // ★ 실제로 바뀐 글자가 하나라도 있어야 「옮겼다」 고 말한다 (2026-08-31)
        let changed = rows.contains { n in [News.title(n), News.sum(n)].contains { v in
            let k = v.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !k.isEmpty, let g = got[k], !g.isEmpty else { return false }
            return g != k
        } }
        return changed ? "on" : ""
    }
    func newsOff() { newsOn = false; newsSkip = true; bump() }
    // 「번역 보기」 — 옮겨 둔 것이 있으면 그것을 바로 쓴다(값이 다시 들지 않는다). 없는 것은 newsAuto 가 옮긴다
    func newsBack(_ rows: [J]) {
        newsSkip = false
        let got = newsGot[lang()] ?? [:]
        if got.contains(where: { !$0.value.isEmpty && $0.value != $0.key }) { newsOn = true }
        bump()
        newsAuto(rows)
    }
    // 갈래를 옮기면 원어부터 보여 준다 (옛 setNewsSub)
    func newsReset() { newsOn = false; bump() }
    // 목록을 그릴 때 저절로 부른다. 사람이 누를 것이 없다 (옛 newsTrAuto)
    func newsAuto(_ rows: [J]) {
        if newsSkip || newsBusy { return }
        let lang = lang()
        if !signedIn || !Photos.isOnline { return }
        var got = newsGot[lang] ?? [:]
        // 같은 글자는 한 번만 보낸다 — 값이 그만큼 덜 든다
        var want: [String] = []
        for n in rows.prefix(NEWS_TR_MAX) {
            for v0 in [News.title(n), News.sum(n)] {
                let v = v0.trimmingCharacters(in: .whitespacesAndNewlines)
                if v.isEmpty || got[v] != nil { continue }
                if sameLang(v, lang) { got[v] = v; continue }
                if !want.contains(v) { want.append(v) }
            }
        }
        newsGot[lang] = got
        // ★ 옮길 것이 없다 = 이미 다 내 말이거나 이미 다 옮겼다. 그때만 「옮겼다」 고 한다
        if want.isEmpty {
            let already = rows.contains { n in
                let a = News.title(n).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !a.isEmpty, let g = got[a], !g.isEmpty else { return false }
                return g != a
            }
            if already && !newsOn { newsOn = true; bump() }
            return
        }
        newsBusy = true; bump()
        let parts = chunks(want)
        Task { @MainActor in
            var ok = false
            for part in parts {
                guard let arr = try? await Tr.fetchText(part, lang) else { continue }   // 오늘치를 다 썼거나 서버가 거절했다
                for (i, k) in part.enumerated() {
                    guard i < arr.count, let v = arr[i] else { continue }
                    self.newsGot[lang, default: [:]][k] = v
                    if v != k { ok = true }
                }
            }
            self.newsBusy = false
            // ★★★ 못 옮겼으면 「자동 번역된 글입니다」 라고 하지 않는다 — 못 옮겼는데 옮겼다고 띄우는 것이 제일 나쁘다
            if ok { self.newsOn = true }
            self.bump()
        }
    }
    // 글자 하나를 낸다 — 옮긴 것이 있으면 그것을, 없으면 원문을 (옛 앱 trWord)
    func word(_ v: String?) -> String {
        let k = v ?? ""
        if let g = wordGot[lang()]?[k], !g.isEmpty { return g }
        return k
    }
    // 글자 여럿을 한 번에 옮긴다. 사람이 누르지 않는다 — 그리면 알아서 간다 (옛 앱 trWordsAuto)
    //   ★ 하나라도 옮겼을 때만 다시 그린다(ver). 아무것도 못 옮겼는데 다시 그리면 같은 화면을 또 그리면서 또 부른다.
    func wordsAuto(_ words: [String]) {
        if wordBusy || !signedIn { return }
        let lang = lang()
        var got = wordGot[lang] ?? [:]
        var want: [String] = []
        for v in words {
            if want.count >= TR_WORD_MAX { break }
            let k = v.trimmingCharacters(in: .whitespacesAndNewlines)
            if k.isEmpty || got[k] != nil { continue }          // 이미 봤다 (옮겼거나 옮길 필요가 없었다)
            if sameLang(k, lang) { got[k] = k; continue }       // 내 말이면 그대로 둔다
            if !want.contains(k) { want.append(k) }
        }
        wordGot[lang] = got
        if want.isEmpty { return }
        wordBusy = true
        Task { @MainActor in
            var ok = false
            for part in self.chunks(want) { if await self.send(part, lang) { ok = true } }
            self.wordBusy = false
            if ok { self.bump() }
        }
    }
}

/// 글 위에 붙는 번역 한 줄 (옛 앱 trBar · .trbar) — src 는 글, cmt 는 댓글을 다 이어 붙인 것 (어느 말로 쓰였나 가릴 때만 쓴다)
struct TrBar: View {
    let coll: String
    let id: String
    let src: String
    var cmt: String = ""
    @ObservedObject private var tr = Tr.shared
    var body: some View {
        let _ = tr.ver
        switch tr.bar(coll, id, src, cmt) {
        // 옛 .trbar{padding:8px 14px; #8a97a8; 12.5px; border-bottom #12283e} · 단추 .minib(원문 보기) · .minib.blu(번역 보기)
        case "on":
            line {
                Text(I18n.t("자동 번역된 글입니다")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme))
                Spacer()
                Button(I18n.t("원문 보기")) { tr.off(coll, id) }.buttonStyle(MiniStyle())
            }
        case "busy":
            line { Text(I18n.t("번역하는 중…")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme)); Spacer() }
        case "go":
            line {
                Spacer()
                Button(I18n.t("번역 보기")) { tr.go(coll, id) }.buttonStyle(MiniStyle(blu: true))
            }
        default:
            EmptyView()
        }
    }
    private func line<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) { c() }.padding(.vertical, 8)
            Rectangle().fill(OldColor.of(0x12283E, Store.shared.theme)).frame(height: 1)
        }
    }
}

/// 옛 newsTrBar — 「자동 번역된 글입니다 · 원문 보기」 / 「번역 보기」 / 「번역하는 중…」
struct NewsTrBar: View {
    let rows: [J]
    @ObservedObject private var tr = Tr.shared
    var body: some View {
        let _ = tr.ver
        // 옛 .trbar{padding 8 14 · #8a97a8 · 12.5px · 아래 선 #12283e} · [원문 보기](.minib) · [번역 보기](.minib.blu)
        let lk = Store.shared.theme
        switch tr.newsBar(rows) {
        case "on":
            bar {
                Text(I18n.t("자동 번역된 글입니다")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x8A97A8, lk))
                Spacer()
                Button(I18n.t("원문 보기")) { tr.newsOff() }.buttonStyle(MiniStyle())
            }
        case "busy":
            bar { Text(I18n.t("번역하는 중…")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x8A97A8, lk)); Spacer() }
        case "back":
            bar {
                Spacer()
                Button(I18n.t("번역 보기")) { tr.newsBack(rows) }.buttonStyle(MiniStyle(blu: true))
            }
        default:
            EmptyView()
        }
    }
    private func bar<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) { c() }.padding(.horizontal, 14).padding(.vertical, 8)
            Rectangle().fill(OldColor.of(0x12283E, Store.shared.theme)).frame(height: 1)
        }
    }
}
