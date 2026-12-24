import SwiftUI

// 옛 openPost — 글 한 편 · 도움됐어요 · 댓글 · 수정 · 댓글 쓰기 · 신고
struct PostView: View {
    let boatId: String
    let id: String
    @ObservedObject private var st = Store.shared
    @ObservedObject private var like = Like.shared
    @Environment(\.dismiss) private var dismiss
    @State private var cmt = false
    @State private var report = false
    @State private var edit = false

    var body: some View {
        Group {
            if let b = st.boats.first(where: { $0.id == boatId }), let p = Board.post(b, id) { inner(b, p) }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func writeCmt() { Task { @MainActor in if await needEdit("배 게시판 글에 댓글을 씁니다.") { cmt = true } } }

    private func inner(_ b: J, _ p: J) -> some View {
        let canW = Perm.can(b, "board", "write") && !st.locked   // 옛 .edt · actSet edit
        let cs = Board.comments(p)
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                PostMeta(p: p)
                Blocks(blocks: Board.blocksOf(p))
                Button(Like.text("post", id, p.n("likeN"))) { toggleLike(b, p) }.buttonStyle(.bordered)
                HStack(spacing: 6) {
                    Text(I18n.t("댓글")).fontWeight(.bold)
                    Text(String(cs.count)).foregroundStyle(Sem.cur.muted)
                }
                ForEach(cs, id: \.id) { c in PostCmt(b: b, postId: id, c: c) }
                if canW { Button(action: writeCmt) { Text(I18n.t("댓글 쓰기")).frame(maxWidth: .infinity) }.buttonStyle(.ok) }
                Spacer().frame(height: 40)
            }.padding(.horizontal, 16)
        }
        .navigationTitle(p.s("title") ?? "")
        .toolbar { ToolbarItemGroup(placement: .primaryAction) { tools(b, p, canW) } }
        .sheet(isPresented: $cmt) {
            CommentWrite(onClose: { cmt = false }) { txt in cmt = false; addCmt(b, txt) }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .sheet(isPresented: $report) {
            ReportForm(kind: "boatPost", target: b.id, extra: reportExtra(b, p), more: "운영자에게는 신고하신 이 글만 전해집니다.") { report = false }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .fullScreenCover(isPresented: $edit) {
            PostWrite(b: b, id: id, onClose: { edit = false }) { nid in edit = false; if nid == nil { dismiss() } }
                .modifier(LookRoot(theme: st.theme, size: st.size))
        }
    }

    @ViewBuilder private func tools(_ b: J, _ p: J, _ canW: Bool) -> some View {
        if Board.canEdit(b, p) && !st.locked { Button(I18n.t("수정")) { edit = true } }
        if canW { Button(I18n.t("댓글 쓰기"), action: writeCmt) }
        // 남이 쓴 글만 신고한다. 신고는 안전장치라 보기 전용이어도 된다.
        if let by = p.s("by"), !by.isEmpty, by != Board.me {
            Button(I18n.t("신고")) {
                if Login.user == nil { Say.tell(I18n.t("신고하려면 로그인이 필요합니다")) } else { report = true }
            }
        }
    }

    // 옛 likeBtn('post') — 배 게시판은 배 자료라 배 문서에 숫자를 둔다
    private func toggleLike(_ b: J, _ p: J) {
        let was = Like.on("post", id)
        let n = max(0, (p.n("likeN") ?? 0) + (was ? -1 : 1))
        Like.mark("post", id, !was)
        Board.update(b, id) { $0.with(["likeN": n]) }
    }

    private func addCmt(_ b: J, _ txt: String) {
        if !Perm.can(b, "board", "write") { Say.tell(I18n.t("댓글을 쓸 권한이 없습니다")); return }
        let c: [String: Any] = ["id": Store.newId(), "text": txt, "by": Board.me ?? "", "byName": Paper.meName(), "ts": News.isoNow()]
        Board.update(b, id) { x in x.with(["comments": Board.comments(x).map { $0.o } + [c]]) }
    }

    private func reportExtra(_ b: J, _ p: J) -> [String: Any] {
        let snap: [String: Any] = ["title": String((p.s("title") ?? "").prefix(200)), "body": String((p.s("body") ?? "").prefix(3000)),
                                   "by": p.s("by") ?? "", "byName": p.s("byName") ?? "", "ts": p.s("ts") ?? ""]
        return ["postId": id, "boatName": b.s("name") ?? "", "snap": snap]
    }
}

private struct PostMeta: View {
    let p: J
    var body: some View {
        HStack(spacing: 6) {
            OChip(s: I18n.t(Board.kindName(p.s("kind"))), kind: p.s("kind") == "notice" ? "notice" : "")
            if p.b("pub") { OChip(s: I18n.t("공개")) }
            Text((p.s("byName") ?? "") + " · " + Board.date(p)).font(.system(size: 12)).foregroundStyle(Sem.cur.muted)
        }
    }
}

private struct PostCmt: View {
    let b: J; let postId: String; let c: J
    @ObservedObject private var st = Store.shared
    var body: some View {
        let mine = c.s("by") == Board.me
        let canDel = !st.locked && (mine ? Perm.can(b, "board", "write") : Perm.can(b, "board", "full"))
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                // 옛 whoLink — 이름을 누르면 그 사람 프로필
                WhoLink(uid: c.s("by"), name: c.s("byName"), gone: c.b("gone"), size: 13)
                Text(Board.date(c)).font(.system(size: 12)).foregroundStyle(Sem.cur.muted)
                Spacer()
                if canDel { Button { del() } label: { Text("✕").foregroundStyle(Sem.cur.red) }.buttonStyle(.borderless) }
            }
            Text(c.s("text") ?? "")
        }
        .padding(10)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3), lineWidth: 1))
    }
    private func del() {
        Task { @MainActor in
            guard await needEdit("댓글을 삭제합니다."),
                  await Say.ask(I18n.t("이 댓글을 삭제할까요?"), ok: I18n.t("삭제"), warn: true) else { return }
            let cid = c.id
            Board.update(b, postId) { x in x.with(["comments": Board.comments(x).filter { $0.id != cid }.map { $0.o }]) }
        }
    }
}
