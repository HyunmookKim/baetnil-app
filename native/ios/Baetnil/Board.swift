import SwiftUI

// ── 배별 게시판 — 안드로이드 BoardUi.kt 와 같다
//   (옛 앱 POST_KINDS · canNotice · canEditPost · addPost · editPost · delPost · postList · addComment · delComment ·
//    openBoard · writePost · openPost · writeComment · delCommentUI · reportBoatPost)
//   글은 배 문서의 posts 배열에 든다 — 저장하면 공개 사본도 함께 바뀐다 (Store.saveBoat → Pub.refresh)
@MainActor
enum Board {
    static let KINDS = [GOpt(v: "notice", name: "공지", sub: "맨 위에 고정됩니다"), GOpt(v: "hand", name: "인수인계", sub: "교대 시 인계 사항"),
                        GOpt(v: "free", name: "일반", sub: "자유게시판")]
    static func kindName(_ v: String?) -> String { KINDS.first { $0.v == v }?.name ?? "일반" }
    static var me: String? { Login.user?.uid }
    static func canNotice(_ b: J) -> Bool { Perm.can(b, "board", "full") }
    static func canEdit(_ b: J, _ p: J?) -> Bool {
        guard let m = me, let p else { return false }
        return p.s("by") == m ? Perm.can(b, "board", "write") : Perm.can(b, "board", "full")
    }
    static func posts(_ b: J) -> [J] { b.arr("posts").compactMap { ($0 as? [String: Any]).map { J(o: $0) } } }
    static func post(_ b: J, _ id: String) -> J? { posts(b).first { $0.id == id } }
    // 공지가 맨 위, 나머지는 최신순
    static func list(_ b: J) -> [J] {
        posts(b).sorted { a, c in
            let an = a.s("kind") == "notice" ? 0 : 1, cn = c.s("kind") == "notice" ? 0 : 1
            if an != cn { return an < cn }
            return (a.s("ts") ?? "") > (c.s("ts") ?? "")
        }
    }
    static func hit(_ p: J, _ q: String) -> Bool {
        let w = Kw.norm(q)
        if w.isEmpty { return true }
        let hay = Kw.norm((p.s("title") ?? "") + " " + (p.s("byName") ?? ""))
        return w.split(separator: " ").allSatisfy { hay.contains($0) }
    }
    static func save(_ b: J, _ list: [J]) { Store.shared.saveBoat(b.with(["posts": list.map { $0.o }])) }
    // 한 글만 바꿔 저장
    static func update(_ b: J, _ id: String, _ f: (J) -> J) { save(b, posts(b).map { $0.id == id ? f($0) : $0 }) }
    static func comments(_ p: J) -> [J] { p.arr("comments").compactMap { ($0 as? [String: Any]).map { J(o: $0) } } }
    // 옛 blocksFromText — 덩이가 없는 옛 글은 글 한 덩이 + 사진
    static func blocksOf(_ p: J) -> [J] {
        let bl = p.arr("blocks").compactMap { ($0 as? [String: Any]).map { J(o: $0) } }
        if !bl.isEmpty { return bl }
        var out: [J] = []
        let body = (p.s("body") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !body.isEmpty { out.append(J(o: ["t": "text", "v": body])) }
        for u in p.arr("photos").compactMap({ $0 as? String }) { out.append(J(o: ["t": "photo", "v": u])) }
        return out
    }
    static func date(_ x: J) -> String { String((x.s("ts") ?? "").prefix(10)) }
}

struct BoardScreen: View {
    let boatId: String
    @ObservedObject private var st = Store.shared
    @State private var q = ""
    @State private var open: String? = nil
    @State private var write = false

    var body: some View {
        Group {
            if let b = st.boats.first(where: { $0.id == boatId }) { inner(b) }
        }
        .navigationTitle(I18n.t("게시판"))
        .navigationDestination(isPresented: Binding(get: { open != nil }, set: { if !$0 { open = nil } })) {
            PostView(boatId: boatId, id: open ?? "")
        }
        .fullScreenCover(isPresented: $write) {
            if let b = st.boats.first(where: { $0.id == boatId }) {
                PostWrite(b: b, id: nil, onClose: { write = false }) { id in write = false; open = id }
                    .modifier(LookRoot(theme: st.theme, size: st.size))
            }
        }
    }

    private func inner(_ b: J) -> some View {
        let rows = Board.list(b).filter { Board.hit($0, q) }
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                SearchBox(ph: I18n.t("제목 · 올린 사람으로 찾기"), q: $q)      // 옛 .qbox
                if Perm.can(b, "board", "write") && !st.locked {   // 옛 .edt
                    HStack {
                        Spacer()
                        Button(I18n.t("+ 글쓰기")) { Task { @MainActor in if await needEdit("배 게시판에 글을 씁니다.") { write = true } } }
                            .buttonStyle(MiniStyle(big: true))   // 옛 .mrbtn.big
                        Spacer()
                    }.padding(.top, 4)
                }
                ForEach(rows, id: \.id) { p in
                    BoardRow(p: p) { open = p.id }
                    Divider()
                }
                if rows.isEmpty { empty }
                Spacer().frame(height: 40)
            }.padding(.horizontal, 16)
        }
    }

    private var empty: some View {
        let s = q.trimmingCharacters(in: .whitespaces)
        let msg = s.isEmpty ? I18n.t("아직 글이 없습니다") : I18n.t("'{q}' 로 찾은 글이 없습니다").replacingOccurrences(of: "{q}", with: s)
        return Text(msg).font(.bt(size: 12)).foregroundStyle(Sem.cur.muted).frame(maxWidth: .infinity).padding(.top, 22)
    }
}

private struct BoardRow: View {
    let p: J
    let onTap: () -> Void
    var body: some View {
        let nc = Board.comments(p).count
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    OChip(s: I18n.t(Board.kindName(p.s("kind"))), kind: p.s("kind") == "notice" ? "notice" : "")
                    // 옛 .fleet .fname{14.5px; 700; #dfe8f2} · .fsub{12px; #8a97a8}
                    Text(p.s("title") ?? "").font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme))
                    if nc > 0 { OChip(s: I18n.t("댓글 {n}").replacingOccurrences(of: "{n}", with: String(nc))) }
                }
                Text((p.s("byName") ?? "") + " · " + Board.date(p)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme))
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 11).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
