import Foundation
import SwiftUI
import UIKit
import PhotosUI

/*
 * ★ 글 편집기 (옛 앱 Quill 편집기 — RICH_TOOLS · richCmd · richHead · richList · richTable · richPickPhoto · richDelImg
 *   · richInsert · blocksToDelta · deltaToBlocks · qlWrap · TBL_BTNS · tblDo · TBL_MAX_COL · TBL_MAX_ROW). 안드로이드 RichEdit.kt 와 같다.
 *   줄마다 서식(보통 · 소제목 · 글머리표 · 번호 목록)이 있고, 글자에는 굵게 · 기울임 · 밑줄 · 취소선만 건다.
 *   사진과 표는 줄 하나를 통째로 차지한다. 저장하는 모양은 옛 앱과 똑같은 덩이(text h:1 · head · list · photo · table)다.
 *   ★ 아이폰에서는 소제목 · 목록은 한 줄이 한 칸이다(줄 앞 표시를 칸 밖에 그린다). 저장할 때는 같은 목록끼리 묶는다.
 */

private let TBL_MAX_COL = 12
private let TBL_MAX_ROW = 60
private let TAGS = ["b", "i", "u", "s"]
private func tagKey(_ t: String) -> NSAttributedString.Key { NSAttributedString.Key("rb_" + t) }

// ── html ↔ 서식 든 글자
private func esc(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;") }
private func unent(_ s: String) -> String {
    var o = s
    for (a, b) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&nbsp;", " "), ("&amp;", "&")] { o = o.replacingOccurrences(of: a, with: b) }
    return o
}
/// <b><i><u><s><br> 만 든 글자 → 서식 든 글자
private func fromHtml(_ html: String?) -> NSMutableAttributedString {
    let out = NSMutableAttributedString()
    let src = Array(html ?? "")
    var open: [String: Int] = [:]
    let map = ["b": "b", "strong": "b", "i": "i", "em": "i", "u": "u", "s": "s", "strike": "s", "del": "s"]
    var i = 0
    func len() -> Int { out.length }
    while i < src.count {
        var lt = i
        while lt < src.count && src[lt] != "<" { lt += 1 }
        if lt > i { out.append(NSAttributedString(string: unent(String(src[i..<lt])))) }
        if lt >= src.count { break }
        var gt = lt
        while gt < src.count && src[gt] != ">" { gt += 1 }
        if gt >= src.count {
            out.append(NSAttributedString(string: unent(String(src[lt...]))))
            break
        }
        let tag = String(src[(lt + 1)..<gt]).trimmingCharacters(in: .whitespaces)
        let close = tag.hasPrefix("/")
        let name = String(tag.drop(while: { $0 == "/" }).prefix(while: { !$0.isWhitespace && $0 != "/" })).lowercased()
        if name == "br" { out.append(NSAttributedString(string: "\n")) }
        else if let k = map[name] {
            if close {
                if let st = open.removeValue(forKey: k), st < len() { out.addAttribute(tagKey(k), value: true, range: NSRange(location: st, length: len() - st)) }
            } else if open[k] == nil { open[k] = len() }
        }
        i = gt + 1
    }
    for (k, st) in open where st < len() { out.addAttribute(tagKey(k), value: true, range: NSRange(location: st, length: len() - st)) }
    return out
}
/// 옛 글 (서식이 없던 시절 — **굵게** 와 줄바꿈만)
private func fromOld(_ s: String?) -> NSMutableAttributedString {
    let out = NSMutableAttributedString()
    let src = s ?? ""
    guard let re = try? NSRegularExpression(pattern: "\\*\\*([^*\\n]+)\\*\\*") else { return NSMutableAttributedString(string: src) }
    let ns = src as NSString
    var at = 0
    for m in re.matches(in: src, range: NSRange(location: 0, length: ns.length)) {
        out.append(NSAttributedString(string: ns.substring(with: NSRange(location: at, length: m.range.location - at))))
        let st = out.length
        out.append(NSAttributedString(string: ns.substring(with: m.range(at: 1))))
        out.addAttribute(tagKey("b"), value: true, range: NSRange(location: st, length: out.length - st))
        at = m.range.location + m.range.length
    }
    out.append(NSAttributedString(string: ns.substring(from: at)))
    return out
}
private func tagsAt(_ a: NSAttributedString, _ i: Int) -> [String] {
    guard i >= 0 && i < a.length else { return [] }
    let at = a.attributes(at: i, effectiveRange: nil)
    return TAGS.filter { at[tagKey($0)] != nil }
}
/// 줄 한 토막을 html 로 (옛 앱 qlWrap — 꼬리표는 b · i · u · s 만)
private func lineHtml(_ a: NSAttributedString, _ s: Int, _ e: Int) -> String {
    var out = ""
    var cur: [String] = []
    func closeAll() { for t in cur.reversed() { out += "</\(t)>" } }
    let str = a.string as NSString
    var i = s
    while i < e {
        let tg = tagsAt(a, i)
        if tg != cur {
            closeAll()
            for t in tg { out += "<\(t)>" }
            cur = tg
        }
        let r = str.rangeOfComposedCharacterSequence(at: i)
        out += esc(str.substring(with: r))
        i = r.location + r.length
    }
    closeAll()
    return out
}
private func covered(_ a: NSAttributedString, _ s: Int, _ e: Int, _ tag: String) -> Bool { (s..<e).allSatisfy { tagsAt(a, $0).contains(tag) } }
private func sub(_ a: NSAttributedString, _ s: Int, _ e: Int) -> NSMutableAttributedString {
    let lo = max(0, min(s, a.length)), hi = max(lo, min(e, a.length))
    return NSMutableAttributedString(attributedString: a.attributedSubstring(from: NSRange(location: lo, length: hi - lo)))
}
private func lineStarts(_ s: String) -> [Int] {
    var l = [0]
    for (i, c) in s.utf16.enumerated() where c == 10 { l.append(i + 1) }
    return l
}
private func firstNL(_ a: NSAttributedString) -> Int { (a.string as NSString).range(of: "\n").location }

// 서식 꼬리표를 보이는 모양(굵기 · 기울임 · 밑줄 · 취소선)으로 칠한다
@MainActor private func visuals(_ tags: [String], head: Bool, col: UIColor) -> [NSAttributedString.Key: Any] {
    var f = UIFont.systemFont(ofSize: head ? 18 : 16, weight: head ? .bold : .regular)
    var tr: UIFontDescriptor.SymbolicTraits = []
    if tags.contains("b") || head { tr.insert(.traitBold) }
    if tags.contains("i") { tr.insert(.traitItalic) }
    if !tr.isEmpty, let d = f.fontDescriptor.withSymbolicTraits(tr) { f = UIFont(descriptor: d, size: f.pointSize) }
    var m: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: col]
    if tags.contains("u") { m[.underlineStyle] = NSUnderlineStyle.single.rawValue }
    if tags.contains("s") { m[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
    for t in tags { m[tagKey(t)] = true }
    return m
}
@MainActor private func paint(_ a: NSMutableAttributedString, head: Bool, col: UIColor) {
    let full = NSRange(location: 0, length: a.length)
    a.removeAttribute(.underlineStyle, range: full)
    a.removeAttribute(.strikethroughStyle, range: full)
    var i = 0
    while i < a.length {
        var r = NSRange()
        let at = a.attributes(at: i, effectiveRange: &r)
        let tags = TAGS.filter { at[tagKey($0)] != nil }
        a.addAttributes(visuals(tags, head: head, col: col), range: r)
        i = r.location + max(1, r.length)
    }
}

/// 편집기의 줄 하나
@MainActor class RRow: Identifiable {
    private static var seq = 0
    let id: Int
    init() { RRow.seq += 1; id = RRow.seq }
}
@MainActor final class TRow: RRow {
    var fmt: String           // p 보통 · head 소제목 · bul 글머리표 · num 번호 목록
    var ns: NSMutableAttributedString
    weak var tv: RTV?
    var want: Int?            // 이 자리로 커서를 옮겨 달라
    init(_ fmt: String, _ ns: NSMutableAttributedString) { self.fmt = fmt; self.ns = ns; super.init() }
    func text() -> NSMutableAttributedString { tv.map { NSMutableAttributedString(attributedString: $0.attributedText ?? NSAttributedString()) } ?? ns }
    func sel() -> NSRange { tv?.selectedRange ?? NSRange(location: text().length, length: 0) }
}
@MainActor final class PRow: RRow {
    let v: String
    init(_ v: String) { self.v = v; super.init() }
}
@MainActor final class TbRow: RRow {
    var head: Bool
    var cells: [[String]]
    var at = (-1, 0)          // 커서가 든 칸 (줄, 칸)
    init(_ head: Bool, _ cells: [[String]]) { self.head = head; self.cells = cells; super.init() }
}

/// 편집기 하나의 상태
@MainActor final class RichDoc: ObservableObject {
    @Published var rows: [RRow] = []
    @Published var focus: Int?
    @Published var selPhoto: Int?
    @Published var tblOn: Int?
    @Published var status = ""
    init(_ initial: [J]) { load(initial) }
    func changed() { objectWillChange.send() }
    private var col: UIColor { UIColor(Sem.cur.text) }

    // 옛 앱 blocksToDelta — 저장된 덩이를 편집기 줄로
    private func rowsOf(_ blocks: [J]) -> [RRow] {
        var out: [RRow] = []
        for x in blocks {
            switch x.s("t") {
            case "photo":
                if let v = x.s("v"), !v.isEmpty { out.append(PRow(v)) }
            case "table":
                let tb = Rich.tblNorm(x)
                out.append(TbRow(tb.head, tb.rows.map { r in r.map { Txt.richText($0) } }))
            case "head":
                out.append(TRow("head", fromHtml((x.s("v") ?? "").replacingOccurrences(of: "<br>", with: " "))))
            case "list":
                let ord = x.o["ord"].map { Val.str($0) == "1" || ($0 as? Bool) == true } ?? false
                for it in x.arr("items") {
                    out.append(TRow(ord ? "num" : "bul", fromHtml(Val.str(it).replacingOccurrences(of: "<br>", with: " "))))
                }
            default:
                out.append(TRow("p", Txt.hOn(x) ? fromHtml(x.s("v")) : fromOld(Val.str(x.o["v"]))))
            }
        }
        return out
    }
    private func load(_ blocks: [J]) {
        rows = rowsOf(blocks)
        rows.compactMap { $0 as? TRow }.forEach { paint($0.ns, head: $0.fmt == "head", col: col) }
        tidy(nil, 0)
    }
    // 보통 글 줄끼리 붙이고, 맨 끝에는 늘 글 줄 하나를 둔다 (Quill 도 끝줄이 늘 있다)
    @discardableResult private func tidy(_ fRow: TRow?, _ fOff: Int) -> TRow? {
        var fr = fRow, fo = fOff
        var i = 0
        while i < rows.count - 1 {
            if let a = rows[i] as? TRow, let b = rows[i + 1] as? TRow, a.fmt == "p", b.fmt == "p" {
                let at = a.text().length
                let m = sub(a.text(), 0, a.text().length)
                m.append(NSAttributedString(string: "\n"))
                m.append(sub(b.text(), 0, b.text().length))
                let n = TRow("p", m)
                if fr === a { fr = n } else if fr === b { fr = n; fo += at + 1 }
                rows[i] = n
                rows.remove(at: i + 1)
                continue
            }
            i += 1
        }
        if rows.isEmpty || !(rows.last is TRow) { rows.append(TRow("p", NSMutableAttributedString())) }
        for r in rows { if let t = r as? TRow { paint(t.ns, head: t.fmt == "head", col: col) } }
        if let f = fr {
            f.want = max(0, min(fo, f.text().length))
            focus = f.id
        }
        changed()
        return fr
    }
    func tidyUp() { tidy(nil, 0) }
    func cur() -> TRow? { rows.first { $0.id == focus } as? TRow }
    // 번호 목록의 번호 — 바로 위로 이어진 번호 줄을 센다
    func numOf(_ r: TRow) -> Int {
        guard let i = rows.firstIndex(where: { $0 === r }) else { return 1 }
        var n = 1, j = i - 1
        while j >= 0, let t = rows[j] as? TRow, t.fmt == "num" { n += 1; j -= 1 }
        return n
    }

    // 굵게 · 기울임 · 밑줄 · 취소선 (옛 앱 richCmd — 다시 누르면 되돌린다)
    func style(_ tag: String) {
        guard let r = cur(), let tv = r.tv else { return }
        let sr = tv.selectedRange
        if sr.length == 0 {
            // 커서만 있으면 다음에 치는 글자에 건다
            var ta = tv.typingAttributes
            let now = ta[tagKey(tag)] != nil
            var tags = TAGS.filter { ta[tagKey($0)] != nil }
            if now { tags.removeAll { $0 == tag } } else { tags.append(tag) }
            for t in TAGS { ta[tagKey(t)] = nil }
            ta[.underlineStyle] = nil
            ta[.strikethroughStyle] = nil
            for (k, v) in visuals(tags, head: r.fmt == "head", col: col) { ta[k] = v }
            tv.typingAttributes = ta
            return
        }
        let a = NSMutableAttributedString(attributedString: tv.attributedText ?? NSAttributedString())
        let on = !covered(a, sr.location, sr.location + sr.length, tag)
        if on { a.addAttribute(tagKey(tag), value: true, range: sr) } else { a.removeAttribute(tagKey(tag), range: sr) }
        paint(a, head: r.fmt == "head", col: col)
        tv.attributedText = a
        tv.selectedRange = sr
        r.ns = a
    }
    // 커서가 있는 줄의 서식을 바꾼다 (옛 앱 richHead · richList — 줄 전체를 바꾼다, 다시 누르면 되돌린다)
    func lineFmt(_ kind: String) {
        guard let r = cur(), let idx = rows.firstIndex(where: { $0 === r }) else { return }
        let ed = r.text()
        let pos = max(0, min(r.sel().location, ed.length))
        if r.fmt != "p" {
            // 한 줄짜리 칸 — 같은 단추면 보통 글로, 다른 단추면 그 서식으로
            let n = TRow(r.fmt == kind ? "p" : kind, sub(ed, 0, ed.length))
            rows[idx] = n
            tidy(n, pos)
            return
        }
        if kind == "p" { return }
        let ls = lineStarts(ed.string)
        let li = ls.lastIndex { $0 <= pos } ?? 0
        let ls0 = ls[li]
        let le = li + 1 < ls.count ? ls[li + 1] - 1 : ed.length
        var parts: [RRow] = []
        if ls0 > 0 { parts.append(TRow("p", sub(ed, 0, ls0 - 1))) }
        let mid = TRow(kind, sub(ed, ls0, le))
        parts.append(mid)
        if le < ed.length { parts.append(TRow("p", sub(ed, le + 1, ed.length))) }
        rows.replaceSubrange(idx...idx, with: parts)
        tidy(mid, pos - ls0)
    }
    // 커서 자리에 덩이들을 꽂는다 (옛 앱 richInsert — 사진 단추 · 기록 넣기 · 표가 모두 이 길로 온다)
    func insert(_ blocks: [J]) {
        let add = rowsOf(blocks)
        if add.isEmpty { return }
        add.compactMap { $0 as? TRow }.forEach { paint($0.ns, head: $0.fmt == "head", col: col) }
        selPhoto = nil
        guard let r = cur(), let idx = rows.firstIndex(where: { $0 === r }) else {
            let lastEmpty = (rows.last as? TRow)?.text().length == 0
            let at = lastEmpty ? rows.count - 1 : rows.count
            rows.insert(contentsOf: add, at: at)
            let tail = TRow("p", NSMutableAttributedString())
            rows.insert(tail, at: at + add.count)
            tidy(tail, 0)
            return
        }
        let ed = r.text()
        let sr = r.sel()
        let s = max(0, min(sr.location, ed.length)), e = max(s, min(sr.location + sr.length, ed.length))
        let str = ed.string as NSString
        var parts: [RRow] = []
        if s > 0 { parts.append(TRow(r.fmt, sub(ed, 0, str.character(at: s - 1) == 10 ? s - 1 : s))) }
        parts.append(contentsOf: add)
        let tail = TRow(r.fmt == "head" ? "p" : r.fmt, sub(ed, e < ed.length && str.character(at: e) == 10 ? e + 1 : e, ed.length))
        parts.append(tail)
        rows.replaceSubrange(idx...idx, with: parts)
        tidy(tail, 0)
        if let tb = add.last as? TbRow { tblOn = tb.id; tb.at = (0, 0) }
    }
    func table() { insert([J(o: ["t": "table", "head": 1, "rows": [["", ""], ["", ""], ["", ""]]])]) }
    func delPhoto() {
        guard let k = selPhoto else { Say.tell(I18n.t("삭제할 사진을 먼저 한 번 눌러 주세요.")); return }
        rows.removeAll { $0.id == k }
        selPhoto = nil
        tidy(nil, 0)
    }
    // 소제목 · 목록 줄에서 줄을 바꾼다 — 소제목 다음은 보통 글, 목록은 다음 항목. 빈 항목에서 바꾸면 목록이 끝난다
    func enter(_ r: TRow, _ at: NSRange) {
        guard let idx = rows.firstIndex(where: { $0 === r }) else { return }
        let ed = r.text()
        let s = max(0, min(at.location, ed.length)), e = max(s, min(at.location + at.length, ed.length))
        if r.fmt != "head" && ed.string.trimmingCharacters(in: .whitespaces).isEmpty {
            let n = TRow("p", NSMutableAttributedString())
            rows[idx] = n
            tidy(n, 0)
            return
        }
        let a = TRow(r.fmt, sub(ed, 0, s))
        let b = TRow(r.fmt == "head" ? "p" : r.fmt, sub(ed, e, ed.length))
        rows.replaceSubrange(idx...idx, with: [a, b])
        tidy(b, 0)
    }
    // 줄 맨 앞에서 지우기 — 사진 · 표는 글자 한 개처럼 지워지고, 목록 · 소제목은 먼저 서식이 풀린다
    func backAtStart(_ r: TRow) -> Bool {
        guard let idx = rows.firstIndex(where: { $0 === r }) else { return false }
        if r.fmt != "p" {
            let n = TRow("p", sub(r.text(), 0, r.text().length))
            rows[idx] = n
            tidy(n, 0)
            return true
        }
        if idx == 0 { return false }
        if let prev = rows[idx - 1] as? TRow {
            let pe = prev.text()
            let ed = r.text()
            let nl0 = firstNL(ed)
            let nl = nl0 == NSNotFound ? ed.length : nl0
            let m = sub(pe, 0, pe.length)
            let at = m.length
            m.append(sub(ed, 0, nl))
            let np = TRow(prev.fmt, m)
            rows[idx - 1] = np
            if nl < ed.length { rows[idx] = TRow("p", sub(ed, nl + 1, ed.length)) } else { rows.remove(at: idx) }
            tidy(np, at)
            return true
        }
        rows.remove(at: idx - 1)
        tidy(r, 0)
        return true
    }
    // 표 손보기 (옛 앱 TBL_BTNS · tblDo)
    func tblDo(_ tb: TbRow, _ k: String) {
        let n = tb.cells.count, w = tb.cells.first?.count ?? 0
        let (r0, c0) = (tb.at.0 >= 0 && tb.at.0 < n) ? tb.at : (n - 1, 0)
        switch k {
        case "row+":
            if n >= TBL_MAX_ROW { Say.tell(I18n.tsub("줄은 {n}개까지 넣을 수 있습니다.", ["n": TBL_MAX_ROW])); return }
            tb.cells.insert(Array(repeating: "", count: w), at: min(n, r0 + 1))
            tb.at = (min(n, r0 + 1), min(c0, w - 1))
        case "col+":
            if w >= TBL_MAX_COL { Say.tell(I18n.tsub("칸은 {n}개까지 넣을 수 있습니다.", ["n": TBL_MAX_COL])); return }
            let at = min(w, c0 + 1)
            tb.cells = tb.cells.map { var r = $0; r.insert("", at: at); return r }
            tb.at = (r0, at)
        case "row-":
            if n <= 1 { Say.tell(I18n.t("줄이 하나뿐이라 지울 수 없습니다.")); return }
            let at = min(r0, n - 1)
            tb.cells.remove(at: at)
            tb.at = (min(at, tb.cells.count - 1), c0)
        case "col-":
            if w <= 1 { Say.tell(I18n.t("칸이 하나뿐이라 지울 수 없습니다.")); return }
            let at = min(c0, w - 1)
            tb.cells = tb.cells.map { var r = $0; if at < r.count { r.remove(at: at) }; return r }
            tb.at = (r0, min(at, w - 2))
        case "head":
            tb.head.toggle()
        case "kill":
            Task { @MainActor in
                if await Say.ask(I18n.t("이 표를 지울까요?"), ok: I18n.t("삭제"), warn: true) {
                    rows.removeAll { $0 === tb }
                    tblOn = nil
                    tidyUp()
                }
            }
            return
        default: return
        }
        changed()
    }

    // 옛 앱 deltaToBlocks — 편집기 줄을 저장할 덩이로
    func blocks() -> [J] {
        struct L { let html: String; let attr: String; var img: String? = nil; var tbl: TbRow? = nil }
        var lines: [L] = []
        for r in rows {
            if let p = r as? PRow { lines.append(L(html: "", attr: "", img: p.v)) }
            else if let tb = r as? TbRow { lines.append(L(html: "", attr: "", tbl: tb)) }
            else if let t = r as? TRow {
                let ed = t.text()
                let ls = lineStarts(ed.string)
                for (i, st) in ls.enumerated() {
                    let en = i + 1 < ls.count ? ls[i + 1] - 1 : ed.length
                    lines.append(L(html: lineHtml(ed, st, en), attr: t.fmt))
                }
            }
        }
        var out: [[String: Any]] = []
        var buf: [String] = []
        func flush() {
            var v = buf.joined(separator: "<br>")
            v = v.replacingOccurrences(of: "^(<br>)+", with: "", options: .regularExpression).replacingOccurrences(of: "(<br>)+$", with: "", options: .regularExpression)
            buf = []
            if !Txt.richText(v).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { out.append(["t": "text", "h": 1, "v": v]) }
        }
        for l in lines {
            if let tb = l.tbl {
                flush()
                out.append(["t": "table", "head": tb.head ? 1 : 0,
                            "rows": tb.cells.map { r in r.map { c in c.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : esc(c) } }])
                continue
            }
            if let img = l.img { flush(); out.append(["t": "photo", "v": img]); continue }
            if l.attr == "bul" || l.attr == "num" {
                flush()
                let ord = l.attr == "num" ? 1 : 0
                if Txt.richText(l.html).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
                if var last = out.last, Val.str(last["t"]) == "list", Val.str(last["ord"]) == String(ord) {
                    last["items"] = ((last["items"] as? [Any]) ?? []) + [l.html]
                    out[out.count - 1] = last
                } else { out.append(["t": "list", "ord": ord, "items": [l.html]]) }
                continue
            }
            if l.attr == "head" {
                flush()
                let v = l.html.replacingOccurrences(of: "<br>", with: " ").replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
                if !Txt.richText(v).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { out.append(["t": "head", "h": 1, "v": v]) }
                continue
            }
            buf.append(l.html)
        }
        flush()
        return out.map { J(o: $0) }
    }
}

// 줄 맨 앞에서 지우기를 받으려면 UITextView 를 한 겹 감싸야 한다
final class RTV: UITextView {
    var onBackAtStart: (@MainActor () -> Bool)?
    override func deleteBackward() {
        if selectedRange.location == 0 && selectedRange.length == 0, let f = onBackAtStart, f() { return }
        super.deleteBackward()
    }
}

private struct RLine: UIViewRepresentable {
    let doc: RichDoc
    let row: TRow
    let fmt: String
    let want: Int?
    func makeCoordinator() -> Co { Co(doc, row) }
    func makeUIView(context: Context) -> RTV {
        let tv = RTV()
        tv.isScrollEnabled = false
        tv.backgroundColor = .clear
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        tv.font = UIFont.systemFont(ofSize: 16)
        tv.attributedText = row.ns
        tv.typingAttributes = visuals([], head: fmt == "head", col: UIColor(Sem.cur.text))
        tv.delegate = context.coordinator
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        row.tv = tv
        let r = row, d = doc
        tv.onBackAtStart = { d.backAtStart(r) }
        return tv
    }
    func updateUIView(_ tv: RTV, context: Context) {
        row.tv = tv
        if let w = want {
            row.want = nil
            Task { @MainActor in
                tv.becomeFirstResponder()
                tv.selectedRange = NSRange(location: min(w, tv.attributedText.length), length: 0)
            }
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: RTV, context: Context) -> CGSize? {
        let w = proposal.width ?? 320
        let s = uiView.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude))
        return CGSize(width: w, height: max(s.height, fmt == "head" ? 24 : 22))
    }
    @MainActor final class Co: NSObject, UITextViewDelegate {
        let doc: RichDoc; let row: TRow
        private var h: CGFloat = 0
        init(_ d: RichDoc, _ r: TRow) { doc = d; row = r }
        func textViewDidBeginEditing(_ tv: UITextView) {
            doc.focus = row.id
            doc.selPhoto = nil
            doc.tblOn = nil
        }
        func textView(_ tv: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            // 소제목 · 목록은 한 줄이 한 칸이다 — 줄바꿈은 칸을 나눈다
            if row.fmt != "p" && text.contains("\n") {
                if text == "\n" { doc.enter(row, range) }
                else {
                    // 여러 줄을 붙여 넣으면 줄바꿈을 띄어쓰기로 바꾼다
                    let a = NSMutableAttributedString(attributedString: tv.attributedText)
                    a.replaceCharacters(in: range, with: NSAttributedString(string: text.replacingOccurrences(of: "\n", with: " "), attributes: tv.typingAttributes))
                    tv.attributedText = a
                    row.ns = a
                }
                return false
            }
            return true
        }
        func textViewDidChange(_ tv: UITextView) {
            row.ns = NSMutableAttributedString(attributedString: tv.attributedText)
            // 줄 수가 바뀌면 칸 높이를 다시 잰다
            let nh = tv.sizeThatFits(CGSize(width: tv.bounds.width, height: .greatestFiniteMagnitude)).height
            if abs(nh - h) > 0.5 { h = nh; doc.changed() }
        }
    }
}

// 옛 앱 RICH_TOOLS — 워드패드에 있는 것을 그대로 둔다
//   옛 .rtool .rtb — 바탕 · 테두리 없음(투명 1px) · 모서리 8 · var(--tx) 14px 700 · 안쪽 8×12 · 높이 38↑ · 누르는 동안 var(--acs), .red 는 글 · 테두리 빨강
//   tbl — 옛 .qltblbar .rtb(표 도구줄): 바탕 var(--sf2) · 테두리 var(--bd) · 글 var(--th) 12px · 안쪽 6×10 · 높이 34↑
private struct Tb<Face: View>: View {
    var red = false
    var tbl = false
    let action: () -> Void
    @ViewBuilder let face: () -> Face
    var body: some View {
        Button(action: action) { face() }.buttonStyle(RtbStyle(red: red, tbl: tbl, look: Store.shared.theme))
    }
}
private struct RtbStyle: ButtonStyle {
    let red: Bool; let tbl: Bool; let look: String
    func makeBody(configuration c: Configuration) -> some View {
        let fg = red ? OldColor.of(0xE4756A, look) : OldColor.of(tbl ? 0xF1F7FC : 0xD6E2EC, look)
        let bg = c.isPressed ? OldColor.of(0x16344C, look) : tbl ? OldColor.of(0x132633, look) : Color.clear
        let bd = red ? fg : tbl ? OldColor.of(0x1B2E3E, look) : Color.clear
        return c.label
            .font(.bt(size: tbl ? 12 : 14, weight: tbl ? .regular : .bold)).lineLimit(1)
            .foregroundStyle(fg)
            .padding(.horizontal, tbl ? 10 : 12).padding(.vertical, tbl ? 6 : 8).frame(minHeight: tbl ? 34 : 38)
            .background(RoundedRectangle(cornerRadius: 8).fill(bg))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(bd, lineWidth: 1))
    }
}

/// 글 편집기 (옛 앱 openForm 의 type:'rich' 칸) — 도구줄은 글 칸 위에 붙인다
struct RichEdit: View {
    @ObservedObject var doc: RichDoc
    let placeholder: String
    var isError = false
    var extra: AnyView? = nil
    @State private var photoMenu = false
    @State private var cam = false
    @State private var album = false
    @State private var items: [PhotosPickerItem] = []
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // 옛 .rtool — 바탕 var(--sf2) · 테두리 var(--bd) · 위 모서리 10 · 안쪽 6×7 · 사이 4
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    Tb(action: { doc.style("b") }) { Text(I18n.t("가")).fontWeight(.bold) }
                    Tb(action: { doc.style("i") }) { Text(I18n.t("가")).italic() }
                    Tb(action: { doc.style("u") }) { Text(I18n.t("가")).underline() }
                    Tb(action: { doc.style("s") }) { Text(I18n.t("가")).strikethrough() }
                    Spacer().frame(width: 6)
                    Tb(action: { doc.lineFmt("head") }) { Text(I18n.t("소제목")) }
                    Tb(action: { doc.lineFmt("bul") }) { Text("•") }
                    Tb(action: { doc.lineFmt("num") }) { Text("1.") }
                    Spacer().frame(width: 6)
                    Tb(action: { doc.table() }) { Text(I18n.t("표")) }
                    Spacer().frame(width: 6)
                    Tb(action: { photoMenu = true }) { Text(I18n.t("사진")) }
                    if doc.selPhoto != nil { Tb(red: true, action: { doc.delPhoto() }) { Text(I18n.t("사진 삭제")) } }
                    if let extra { extra }
                }.padding(.horizontal, 7).padding(.vertical, 6)
            }
            .background(UnevenRoundedRectangle10Top().fill(OldColor.of(0x132633, Store.shared.theme)))
            .overlay(UnevenRoundedRectangle10Top().stroke(OldColor.of(0x1B2E3E, Store.shared.theme), lineWidth: 1))
            VStack(alignment: .leading, spacing: 6) {
                let empty = doc.rows.count == 1 && (doc.rows.first as? TRow)?.text().length == 0
                ForEach(doc.rows, id: \.id) { r in
                    if let t = r as? TRow {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            if t.fmt == "bul" { Text("•").foregroundStyle(Sem.cur.text).frame(width: 22, alignment: .trailing) }
                            if t.fmt == "num" { Text("\(doc.numOf(t)).").foregroundStyle(Sem.cur.text).frame(width: 22, alignment: .trailing) }
                            RLine(doc: doc, row: t, fmt: t.fmt, want: t.want)
                                .overlay(alignment: .topLeading) {
                                    if empty && t.text().length == 0 {
                                        Text(placeholder).font(.bt(size: 16)).foregroundStyle(Sem.cur.text.opacity(0.45))   /* 옛 .ql-blank:before — 글자 색 · .45 */.allowsHitTesting(false)
                                    }
                                }
                        }
                    } else if let p = r as? PRow {
                        PhotoImg(src: p.v, want: 1200, crop: false)
                            .frame(maxWidth: .infinity, maxHeight: 320)
                            .overlay(Rectangle().stroke(doc.selPhoto == p.id ? Sem.cur.accent : Color.clear, lineWidth: 3))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                doc.selPhoto = p.id
                                doc.tblOn = nil
                            }
                    } else if let tb = r as? TbRow {
                        TableEdit(doc: doc, tb: tb)
                    }
                }
            }
            .padding(10)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(isError ? Sem.cur.red : Sem.cur.line, lineWidth: 1))
            // 옛 .rst{12px · .8 · 위 6 · #7ab5d8} — 사진 올리는 중 같은 알림
            if !doc.status.isEmpty { Text(doc.status).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7AB5D8, Store.shared.theme)).opacity(0.8).padding(.top, 6) }
            // 옛 .fhint(12px · var(--tm) · 위 7) — 두 줄
            Text(I18n.t("자유롭게 작성하세요. 사진이 포함된 글을 복사해 붙여넣으면 사진도 그 위치에 들어갑니다.") + "\n" + I18n.t("사진은 글자처럼 백스페이스로 삭제할 수 있습니다."))
                .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme)).padding(.top, 7)
        }
        .confirmationDialog(I18n.t("사진"), isPresented: $photoMenu) {
            Button(I18n.t("촬영")) { cam = true }
            Button(I18n.t("앨범")) { album = true }
        }
        .fullScreenCover(isPresented: $cam) {
            CameraPick { d in
                cam = false
                if let d { take([d]) }
            }.ignoresSafeArea()
        }
        .photosPicker(isPresented: $album, selection: $items, matching: .images)
        .onChange(of: items) { l in
            guard !l.isEmpty else { return }
            items = []
            Task {
                var out: [Data] = []
                var bad = false
                for it in l { if let d = try? await it.loadTransferable(type: Data.self) { out.append(d) } else { bad = true } }
                if bad { Say.tell(I18n.t("사진을 불러오지 못했습니다"), kind: "bad") }
                if !out.isEmpty { take(out) }
            }
        }
    }
    private func take(_ files: [Data]) {
        doc.status = I18n.t("사진 업로드 중…")
        let d = doc
        Task { @MainActor in
            for b in files {
                let url = await Task.detached { Photos.resize(b) }.value
                if let url { d.insert([J(o: ["t": "photo", "v": url])]) } else { Say.tell(I18n.t("사진을 불러오지 못했습니다"), kind: "bad") }
            }
            d.status = ""
        }
    }
}

// ── 편집기 안의 표 — 칸을 누르면 그 자리에서 고친다 (옛 앱 4.118 · TBL_BTNS · tblDo)
private struct TableEdit: View {
    @ObservedObject var doc: RichDoc
    let tb: TbRow
    private func cell(_ ri: Int, _ ci: Int) -> Binding<String> {
        Binding(get: { ri < tb.cells.count && ci < tb.cells[ri].count ? tb.cells[ri][ci] : "" },
                set: { v in
                    if ri < tb.cells.count && ci < tb.cells[ri].count { tb.cells[ri][ci] = v }
                })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal) {
                VStack(spacing: 0) {
                    ForEach(0..<tb.cells.count, id: \.self) { ri in
                        HStack(spacing: 0) {
                            ForEach(0..<(tb.cells[ri].count), id: \.self) { ci in
                                let hd = tb.head && ri == 0
                                TextField("", text: cell(ri, ci), axis: .vertical)
                                    .font(.bt(size: 16, weight: hd ? .bold : .regular))
                                    .padding(6).frame(width: 120)
                                    .overlay(Rectangle().stroke(Sem.cur.line, lineWidth: 1))
                                    .simultaneousGesture(TapGesture().onEnded {
                                        doc.tblOn = tb.id
                                        doc.focus = nil
                                        doc.selPhoto = nil
                                        tb.at = (ri, ci)
                                    })
                            }
                        }
                    }
                }
            }
            if doc.tblOn == tb.id {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach([("row+", "+ 줄"), ("col+", "+ 칸"), ("row-", "행 삭제"), ("col-", "칸 삭제"), ("head", "머리글 행"), ("kill", "표 삭제")], id: \.0) { it in
                            Tb(red: it.0 == "kill", tbl: true, action: { doc.tblDo(tb, it.0) }) { Text(I18n.t(it.1)) }
                        }
                    }.padding(6)
                }
            }
        }
        .overlay(Rectangle().stroke(doc.tblOn == tb.id ? Sem.cur.accent : Sem.cur.line, lineWidth: 1))
    }
}

// 옛 .rtool 위 모서리만 10 (iOS 16 에는 UnevenRoundedRectangle 이 없다)
private struct UnevenRoundedRectangle10Top: Shape {
    func path(in r: CGRect) -> Path {
        let k: CGFloat = 10
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + k))
        p.addQuadCurve(to: CGPoint(x: r.minX + k, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - k, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + k), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}
