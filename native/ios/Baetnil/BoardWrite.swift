import SwiftUI

// 옛 writePost — 말머리 · 제목 · 내용(글 편집기) · 외부 공개 · 글 삭제
struct PostWrite: View {
    let b: J
    let id: String?
    let onClose: () -> Void
    let onSaved: (String?) -> Void
    @StateObject private var doc: RichDoc
    @State private var kind: String
    @State private var title: String
    @State private var pub: String
    @State private var err = ""
    @State private var busy = false

    init(b: J, id: String?, onClose: @escaping () -> Void, onSaved: @escaping (String?) -> Void) {
        self.b = b; self.id = id; self.onClose = onClose; self.onSaved = onSaved
        let p = id.flatMap { Board.post(b, $0) }
        _doc = StateObject(wrappedValue: RichDoc(p.map { Board.blocksOf($0) } ?? []))
        _kind = State(initialValue: p?.s("kind") ?? "free")
        _title = State(initialValue: p?.s("title") ?? "")
        _pub = State(initialValue: (p?.b("pub") ?? false) ? "1" : "0")
    }

    private var p: J? { id.flatMap { Board.post(b, $0) } }
    private static let PUBS = [GOpt(v: "0", name: "배 안에서만", sub: "구성원만 볼 수 있습니다"),
                               GOpt(v: "1", name: "공개", sub: "배 소개 페이지에 실립니다 (게시판 공개가 켜져 있을 때)")]

    var body: some View {
        NavigationStack {
            ScrollView { form.padding(.horizontal, 16) }
                .navigationTitle(I18n.t(p != nil ? "글 수정" : "새 글"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                    ToolbarItem(placement: .confirmationAction) { Button(I18n.t(p != nil ? "저장" : "올리기")) { ok() }.disabled(busy) }
                }
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            PickField(label: "말머리", opts: Board.KINDS.filter { $0.v != "notice" || Board.canNotice(b) }, cur: kind) { kind = $0 }
            Text(I18n.t("제목")).font(.system(size: 13)).foregroundStyle(Sem.cur.muted)
            TextField(I18n.t("제목"), text: $title).font(.system(size: 16)).textFieldStyle(.roundedBorder)
            if !err.isEmpty { Text(err).font(.system(size: 12)).foregroundStyle(Sem.cur.red) }
            Text(I18n.t("내용")).font(.system(size: 13)).foregroundStyle(Sem.cur.muted)
            RichEdit(doc: doc, placeholder: I18n.t("내용을 입력해 주세요"))
            PickField(label: "외부 공개", opts: Self.PUBS, cur: pub) { pub = $0 }
            if busy { Text(I18n.t("사진 업로드 중…")).font(.system(size: 13)).foregroundStyle(Sem.cur.muted) }
            if p != nil {
                Button { del() } label: { Text(I18n.t("글 삭제")).foregroundStyle(Sem.cur.red).frame(maxWidth: .infinity) }.buttonStyle(.bordered)
            }
            Spacer().frame(height: 40)
        }
    }

    private func pickKind() -> String {
        var k = Board.KINDS.contains(where: { $0.v == kind }) ? kind : "free"
        if k == "notice" && !Board.canNotice(b) {
            if p == nil { Say.tell(I18n.t("공지는 게시판 관리 권한이 있어야 쓸 수 있습니다.\n일반 글로 올립니다.")) }
            k = p?.s("kind") ?? "free"
        }
        return k
    }

    private func ok() {
        if busy { return }
        let ttl = title.trimmingCharacters(in: .whitespaces)
        if ttl.isEmpty { err = I18n.t("제목을 넣어 주세요"); return }
        let blocks = doc.blocks()
        let photos = blocks.filter { $0.s("t") == "photo" }.compactMap { $0.s("v") }
        let plain = Txt.blocksText(blocks)
        if plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && photos.isEmpty { Say.tell(I18n.t("내용을 입력해 주세요")); return }
        if !Pub.badOk([ttl, plain]) { return }                 // ★ 밖으로 나가는 글 (옛 openForm filter)
        if p == nil && !Perm.can(b, "board", "write") { Say.tell(I18n.t("글을 쓸 권한이 없습니다")); return }
        if p != nil && !Board.canEdit(b, p) { Say.tell(I18n.t("이 글은 수정할 수 없습니다")); return }
        let k = pickKind()
        busy = true
        Task { @MainActor in
            // ★ 사진을 창고로 보내고 주소만 남긴다 (글 하나에 700KB 가 들어가던 것)
            let sto = await Photos.store(photos)
            if !sto.ok { Say.tell(Photos.shortMsg(sto.dropped, "한 글")) }
            finish(k, ttl, plain, sto, blocks)
            busy = false
        }
    }

    private func finish(_ k: String, _ ttl: String, _ plain: String, _ sto: Photos.Stored, _ blocks: [J]) {
        let now = News.isoNow()
        let body: [String: Any] = ["kind": k, "title": ttl, "body": plain, "photos": sto.photos, "thumbs": sto.thumbs,
                                   "blocks": sto.fix(blocks).map { $0.o }, "pub": pub == "1"]
        if let pid = p?.id {
            Board.update(b, pid) { $0.with(body).with(["edited": now]) }
            onSaved(pid)
        } else {
            let nid = Store.newId()
            var o = body
            o["id"] = nid; o["by"] = Board.me ?? ""; o["byName"] = Paper.meName(); o["ts"] = now; o["comments"] = [Any]()
            Board.save(b, Board.posts(b) + [J(o: o)])
            onSaved(nid)
        }
    }

    private func del() {
        guard let p else { return }
        Task { @MainActor in
            guard await Say.ask(I18n.t("이 글을 삭제할까요?"), ok: I18n.t("삭제"), warn: true) else { return }
            if !Board.canEdit(b, p) { Say.tell(I18n.t("이 글은 삭제할 수 없습니다")); return }
            let urls = Board.blocksOf(p).filter { $0.s("t") == "photo" }.compactMap { $0.s("v") }
            Photos.drop(urls + p.arr("thumbs").compactMap { $0 as? String })
            Board.save(b, Board.posts(b).filter { $0.id != p.id })
            onSaved(nil)
        }
    }
}

// 옛 writeComment — 내용 한 칸 (3줄)
struct CommentWrite: View {
    let onClose: () -> Void
    let onOk: (String) -> Void
    @State private var v = ""
    @State private var err = ""
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 6) {
                Text(I18n.t("내용")).font(.system(size: 13)).foregroundStyle(Sem.cur.muted)
                TextField(I18n.t("댓글을 입력해 주세요"), text: $v, axis: .vertical).lineLimit(3...8).font(.system(size: 16))
                    .textFieldStyle(.roundedBorder)
                if !err.isEmpty { Text(err).font(.system(size: 12)).foregroundStyle(Sem.cur.red) }
                Spacer()
            }
            .padding(16)
            .navigationTitle(I18n.t("댓글"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("올리기")) { ok() } }
            }
        }
    }
    private func ok() {
        let s = v.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { err = I18n.t("내용을 입력해 주세요"); return }
        if !Pub.badOk([s]) { return }          // ★ 밖으로 나가는 글 (옛 openForm filter)
        onOk(s)
    }
}
