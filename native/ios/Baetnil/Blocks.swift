import SwiftUI

// ★ 글 덩이 그리기 — 옛 앱 renderBlocks · richInl · richSafe · richInline · richListHtml · tblNorm · tblHtml 그대로. 안드로이드 Blocks.kt 와 같다.
//   덩이: text(h:1 이면 <b><i><u><s><br> 만 든 안전한 글자, 없으면 옛 글 — **굵게** 와 줄바꿈만) · head · list(ord · items) · table · photo
//   연재(뉴스 ▸ 연재)와 커뮤니티 글이 함께 쓴다 — 문 하나.
enum Rich {
    private static let ENT = ["&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&nbsp;": " ", "&amp;": "&"]
    static func unent(_ s: String) -> String {
        guard s.contains("&"), let re = try? NSRegularExpression(pattern: "&(#\\d+|#x[0-9a-fA-F]+|lt|gt|quot|amp|nbsp|#39);") else { return s.replacingOccurrences(of: "\u{00A0}", with: " ") }
        var out = ""
        var at = s.startIndex
        for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
            guard let r = Range(m.range, in: s) else { continue }
            out += s[at..<r.lowerBound]
            let v = String(s[r])
            if let e = ENT[v] { out += e }
            else {
                let hex = v.hasPrefix("&#x")
                let body = String(v.dropFirst(hex ? 3 : 2).dropLast())
                if let cp = UInt32(body, radix: hex ? 16 : 10), let u = Unicode.Scalar(cp) { out += String(Character(u)) } else { out += v }
            }
            at = r.upperBound
        }
        out += s[at...]
        return out.replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    private static func styled(_ txt: String, _ tags: [String], _ bold: Color?, _ col: Color? = nil) -> AttributedString {
        var a = AttributedString(txt)   // 크기는 그리는 쪽이 정한다 — 굵기 · 기울임 · 밑줄 · 가운데줄만 쓴다
        if tags.contains("b") { a.inlinePresentationIntent = .stronglyEmphasized; if let bold { a.foregroundColor = bold } }
        if let col { a.foregroundColor = col }
        if tags.contains("i") { a.inlinePresentationIntent = (a.inlinePresentationIntent ?? []).union(.emphasized) }
        if tags.contains("u") { a.underlineStyle = .single }
        if tags.contains("s") { a.strikethroughStyle = .single }
        return a
    }

    /// 서식이 든 글자 (richSafe) — 허락한 꼬리표만 살리고 나머지는 알맹이 글자만
    //   ui = 앱이 쓴 사전 글자일 때만 — 꼬리표의 style="color:#…" 를 살린다 (옛 앱은 그런 글자를 innerHTML 로 넣었다.
    //   사람이 쓴 글은 옛 richClean 처럼 색을 버린다). 색은 고른 모양에 맞춰 바꿔 준다 (OldColor).
    static func safe(_ html: String?, _ bold: Color? = nil, ui: ((Int) -> Color)? = nil) -> AttributedString {
        let src = html ?? ""
        if !src.contains("<") { return AttributedString(unent(src)) }
        let map = ["b": "b", "strong": "b", "i": "i", "em": "i", "u": "u", "s": "s", "strike": "s", "del": "s"]
        var stack: [String] = []
        var cols: [Color?] = []   // stack 과 같은 자리 — 그 꼬리표가 연 색
        var out = AttributedString()
        var i = src.startIndex
        while i < src.endIndex {
            let lt = src[i...].firstIndex(of: "<")
            let txt = String(src[i..<(lt ?? src.endIndex)])
            if !txt.isEmpty { out += styled(unent(txt), stack, bold, cols.last(where: { $0 != nil }) ?? nil) }
            guard let lt else { break }
            guard let gt = src[lt...].firstIndex(of: ">") else { out += AttributedString(unent(String(src[lt...]))); break }
            let tag = src[src.index(after: lt)..<gt].trimmingCharacters(in: .whitespaces)
            let close = tag.hasPrefix("/")
            let name = String((close ? String(tag.dropFirst()) : tag).split(whereSeparator: { $0 == " " || $0 == "/" || $0 == "\t" || $0 == "\n" }).first ?? "").lowercased()
            if name == "br" { out += AttributedString("\n") }
            else if let k = map[name] {
                if close { if let at = stack.lastIndex(of: k) { stack.remove(at: at); cols.remove(at: at) } }
                else {
                    stack.append(k)
                    var c: Color? = nil
                    if let ui, let r = tag.range(of: "color\\s*:\\s*#[0-9a-fA-F]{6}", options: .regularExpression),
                       let v = Int(String(tag[r].suffix(6)), radix: 16) { c = ui(v) }
                    cols.append(c)
                }
            }
            i = src.index(after: gt)
        }
        return out
    }
    /// 옛 글자 한 덩이 (richInline) — **굵게** 와 줄바꿈만
    static func inline(_ s: String?, _ bold: Color? = nil) -> AttributedString {
        let src = s ?? ""
        guard let re = try? NSRegularExpression(pattern: "\\*\\*([^*\\n]+)\\*\\*") else { return AttributedString(src) }
        var out = AttributedString()
        var at = src.startIndex
        for m in re.matches(in: src, range: NSRange(src.startIndex..., in: src)) {
            guard let r = Range(m.range, in: src), let g = Range(m.range(at: 1), in: src) else { continue }
            out += AttributedString(String(src[at..<r.lowerBound]))
            out += styled(String(src[g]), ["b"], bold)
            at = r.upperBound
        }
        out += AttributedString(String(src[at...]))
        return out
    }
    private static func flag(_ v: Any?) -> Bool {
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.doubleValue != 0 }
        if let s = v as? String { return s == "1" || s == "true" }
        return false
    }
    static func inl(_ x: J, _ bold: Color? = nil) -> AttributedString { flag(x.o["h"]) ? safe(x.s("v"), bold) : inline(x.s("v"), bold) }

    // 표를 반듯하게 (tblNorm) — 클라우드에서 온 표는 {w, cells} 로 눕혀서 온다
    struct Tbl { let head: Bool; let rows: [[String]] }
    private static func cell(_ c: Any?) -> String { (c is NSNull || c == nil) ? "" : Val.str(c) }
    static func tblNorm(_ x: J) -> Tbl {
        var rows: [[String]] = (x.o["rows"] as? [Any] ?? []).prefix(60).map { r in
            ((r as? [Any]) ?? [r]).prefix(12).map { cell($0) }
        }
        if rows.isEmpty, let cells = x.o["cells"] as? [Any] {
            let w = max(1, min(12, Int(x.n("w") ?? 1)))
            var i = 0
            while i < cells.count && rows.count < 60 { rows.append(cells[i..<min(cells.count, i + w)].map { cell($0) }); i += w }
        }
        let w = rows.map { $0.count }.max() ?? 0
        rows = rows.map { $0 + Array(repeating: "", count: w - $0.count) }
        if rows.isEmpty { rows = [["", ""], ["", ""]] }
        return Tbl(head: flag(x.o["head"]), rows: rows)
    }
}

/// 덩이들을 차례대로 그린다 (renderBlocks). 사진을 누르면 그 글의 사진만 모아 크게 본다.
struct Blocks: View {
    let blocks: [J]
    @ObservedObject private var st = Store.shared
    @State private var view: ViewAt?
    var body: some View {
        let look = st.theme
        let th = OldColor.of(0xF1F7FC, look)
        let bodyC = OldColor.of(0xDFE8F2, look)
        let bd = OldColor.of(0x1B2E3E, look)
        let sf2 = OldColor.of(0x0E1B26, look)
        let photos = blocks.filter { $0.s("t") == "photo" }.compactMap { $0.s("v") }
        let idx = photoIndex()
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { bi, x in
                one(x, idx[bi] ?? 0, th, bodyC, bd, sf2)
            }
        }
        .fullScreenCover(item: $view) { v in PhotoViewer(list: photos, start: v.id) { view = nil } }
    }
    @ViewBuilder private func one(_ x: J, _ pi: Int, _ th: Color, _ bodyC: Color, _ bd: Color, _ sf2: Color) -> some View {
        let t = x.s("t") ?? ""
        if t == "photo" {
            PhotoImg(src: x.s("v") ?? "", want: 1200, crop: false).frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 10)).padding(.vertical, 10)
                .contentShape(Rectangle()).onTapGesture { view = ViewAt(id: pi) }
        } else if t == "head" {
            Text(Rich.inl(x, th)).font(.system(size: 16.5, weight: .bold)).lineSpacing(4).foregroundStyle(th)
                .padding(.leading, 14).padding(.trailing, 14).padding(.top, 18).padding(.bottom, 2)
        } else if t == "table" {
            table(Rich.tblNorm(x), th, bodyC, bd, sf2)
        } else if t == "list" {
            let ord = isOrd(x)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array((x.o["items"] as? [Any] ?? []).enumerated()), id: \.offset) { i, it in
                    HStack(alignment: .top, spacing: 0) {
                        Text(ord ? "\(i + 1)." : "•").font(.system(size: 14.5)).foregroundStyle(bodyC).frame(width: 26, alignment: .leading)
                        Text(Rich.safe(it as? String, th)).font(.system(size: 14.5)).lineSpacing(4).foregroundStyle(bodyC)
                    }.padding(.vertical, 3)
                }
            }.padding(.horizontal, 14).padding(.vertical, 8)
        } else if t == "video" {
            // 옛 introInner — 유튜브 줄은 눌러서 여는 단추 하나 (앱 안에 띄우지 않는다)
            if let u = URL(string: x.s("v") ?? "") {
                Button(I18n.t("유튜브 열기")) { UIApplication.shared.open(u) }.buttonStyle(.bordered).padding(.vertical, 6)
            }
        } else {
            Text(Rich.inl(x, th)).font(.system(size: 14.5)).lineSpacing(5).foregroundStyle(bodyC).padding(14)
        }
    }
    private func table(_ T: Rich.Tbl, _ th: Color, _ bodyC: Color, _ bd: Color, _ sf2: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(T.rows.enumerated()), id: \.offset) { ri, r in
                    let hd = T.head && ri == 0
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(Array(r.enumerated()), id: \.offset) { ci, c in
                            Text(Rich.safe(c, th)).font(.system(size: 14, weight: hd ? .heavy : .regular)).foregroundStyle(hd ? th : bodyC)
                                .padding(.horizontal, 10).padding(.vertical, 7).frame(minWidth: 60, maxWidth: 260, alignment: .leading)
                                .overlay(Rectangle().stroke(ci > 0 ? bd : Color.clear, lineWidth: 0.5))
                        }
                    }.background(hd ? sf2 : Color.clear)
                }
            }.overlay(RoundedRectangle(cornerRadius: 6).stroke(bd, lineWidth: 1))
        }.padding(14)
    }
    private func isOrd(_ x: J) -> Bool {
        let v = x.o["ord"]
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.doubleValue != 0 }
        return false
    }
    // 덩이 차례 → 사진 차례
    private func photoIndex() -> [Int: Int] {
        var m: [Int: Int] = [:]
        var n = 0
        for (i, b) in blocks.enumerated() where b.s("t") == "photo" { m[i] = n; n += 1 }
        return m
    }
}
