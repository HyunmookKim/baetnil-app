import SwiftUI

/*
 * 연재 글 올리기 · 고치기 · 지우기 — 옛 앱 writeSeries · delSeries 그대로. 안드로이드 SeriesWrite.kt 와 같다.
 * ★ 옮긴 글은 저자 · 매체 · 원문 링크가 반드시 있어야 한다 (허락 조건). 직접 쓴 글은 저자만 있으면 된다.
 * ★ 남이 올린 연재는 고치지 못한다 (규칙에서도 막혀 있다).
 */
struct SeriesWriteView: View {
    let x: J?
    let rows: [J]
    let onClose: () -> Void
    let onSaved: (J) -> Void
    @ObservedObject private var st = Store.shared
    @StateObject private var doc: RichDoc
    @State private var mine: Bool
    @State private var sname: String
    @State private var no: String
    @State private var title: String
    @State private var author: String
    @State private var origTitle: String
    @State private var source: String
    @State private var link: String
    @State private var err: [String: String] = [:]
    @State private var busy = false
    init(x: J?, rows: [J], onClose: @escaping () -> Void, onSaved: @escaping (J) -> Void) {
        self.x = x; self.rows = rows; self.onClose = onClose; self.onSaved = onSaved
        _doc = StateObject(wrappedValue: RichDoc(x.map { News.seriesBody($0) } ?? []))
        _mine = State(initialValue: x.map { News.seriesMine($0) } ?? true)
        _sname = State(initialValue: x?.s("sname") ?? "")
        let n = x?.s("no") ?? ""
        _no = State(initialValue: n == "0" ? "" : n)
        _title = State(initialValue: x?.s("title") ?? "")
        _author = State(initialValue: x?.s("author") ?? Me.name())
        _origTitle = State(initialValue: x?.s("origTitle") ?? "")
        _source = State(initialValue: x?.s("source") ?? "")
        _link = State(initialValue: x?.s("link") ?? "")
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(I18n.t("옮긴 글은 저자 · 매체 · 원문 링크가 반드시 있어야 합니다 (허락 조건). 직접 쓴 글은 저자만 있으면 됩니다."))
                        .font(.system(size: 13)).foregroundStyle(Sem.cur.muted)
                    PickField(label: "글 종류", opts: [GOpt(v: "1", name: "직접 쓴 글", sub: "기고 · 연재"), GOpt(v: "0", name: "옮긴 글", sub: "원작자 허락을 받아 옮긴 글")],
                              cur: mine ? "1" : "0") { mine = $0 == "1" }
                    SWField(label: "연재 이름", ph: "예: 요트인을 위한 인공지능", v: $sname, err: err["sname"])
                    let names = News.seriesNames(rows)
                    if !names.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(names, id: \.self) { n in
                                    if sname.trimmingCharacters(in: .whitespaces) == n { Button(n) { sname = n }.buttonStyle(.borderedProminent).controlSize(.small) }
                                    else { Button(n) { sname = n }.buttonStyle(.bordered).controlSize(.small) }
                                }
                            }
                        }
                    }
                    SWField(label: "회차", ph: "1", v: $no, err: err["no"], num: true)
                    SWField(label: "제목", ph: "제목", v: $title, err: err["title"])
                    SWField(label: "저자", ph: "작성자", v: $author, err: err["author"])
                    SWField(label: "원제", ph: "옮긴 글일 때만", v: $origTitle, err: err["origTitle"])
                    SWField(label: "매체", ph: "옮긴 글일 때만 · 예: Yacht Russia", v: $source, err: err["source"])
                    SWField(label: "원문 링크", ph: "옮긴 글일 때만 · https://…", v: $link, err: err["link"])
                    Text(I18n.t("본문")).font(.system(size: 13)).foregroundStyle(Sem.cur.muted)
                    RichEdit(doc: doc, placeholder: I18n.t("본문"), isError: err["doc"] != nil, extra: nil)
                    if let e = err["doc"] { Text(e).font(.system(size: 13)).foregroundStyle(Sem.cur.red) }
                    if busy { Text(I18n.t("사진 업로드 중…")).font(.system(size: 13)).foregroundStyle(Sem.cur.muted) }
                    Spacer().frame(height: 30)
                }.padding(.horizontal, 16)
            }
            .navigationTitle(I18n.t(x != nil ? "연재 수정" : "연재 글 올리기"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t(x != nil ? "저장" : "올리기")) { ok() }.disabled(busy) }
            }
        }
        .modifier(LookRoot(theme: st.theme, size: st.size))
    }
    private func bad(_ k: String, _ m: String) { err = [k: I18n.t(m)] }
    private func ok() {
        if busy { return }
        let ws = CharacterSet.whitespacesAndNewlines
        if title.trimmingCharacters(in: ws).isEmpty { return bad("title", "제목을 넣어 주세요") }
        if author.trimmingCharacters(in: ws).isEmpty { return bad("author", "저자를 넣어 주세요") }
        // ★ 옮긴 글일 때만 매체·원문 링크가 필수다. 그것이 허락 조건이다.
        if !mine {
            if source.trimmingCharacters(in: ws).isEmpty {
                return bad("source", "매체 이름을 입력해 주세요.\n\n매체 이름 표기가 전재 허락 조건이므로 생략할 수 없습니다.")
            }
            if link.trimmingCharacters(in: ws).range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) == nil {
                return bad("link", "원문 링크를 입력해 주세요 (https://로 시작).\n\n옮긴 글은 원문 링크가 게재 허락 조건이므로 반드시 있어야 합니다.")
            }
        }
        // 편집기는 덩이를 그대로 돌려준다. 사진은 그 안에 섞여 있다.
        let blocks = doc.blocks()
        let plain = Txt.blocksText(blocks)
        let photos = blocks.filter { $0.s("t") == "photo" }.compactMap { $0.s("v") }
        if plain.trimmingCharacters(in: ws).isEmpty && photos.isEmpty { return bad("doc", "본문을 입력해 주세요") }
        // ★ 밖으로 나가는 글 — 거른다 (옛 앱 openForm filter)
        if !Pub.badOk([sname, title, author, origTitle, source, plain]) { return }
        err = [:]
        busy = true
        Task { @MainActor in
            // ★ 사진을 창고로 보내고 주소만 남긴다. 문서 안에 담으면 연재는 긴 글이라 금세 문서 한 개 크기(1MB)에 걸린다.
            let sto = await Photos.store(photos)
            if !sto.ok { Say.tell(Photos.shortMsg(sto.dropped, "한 연재 글")) }
            let b2 = sto.fix(blocks)
            let now = News.isoNow()
            let id = x?.id ?? ("sr" + String(Int64(Date().timeIntervalSince1970 * 1000), radix: 36) + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(4)))
            let nn = Double(no.trimmingCharacters(in: ws)) ?? 0
            let body: [String: Any] = [
                "id": id, "no": nn == nn.rounded() ? Int64(nn) as Any : nn as Any, "mine": mine,
                "sname": sname.trimmingCharacters(in: ws), "title": title.trimmingCharacters(in: ws),
                "origTitle": mine ? "" : origTitle.trimmingCharacters(in: ws),
                "author": author.trimmingCharacters(in: ws),
                "source": mine ? "" : source.trimmingCharacters(in: ws),
                "link": mine ? "" : link.trimmingCharacters(in: ws),
                // body 는 글자 그대로 남긴다 — 옛 판 앱이 이것을 읽는다
                "body": plain, "blocks": b2.map { $0.o }, "photos": sto.photos, "thumbs": sto.thumbs,
                "by": Me.uid(), "byName": Me.name(), "date": x?.s("date") ?? now, "ts": now]
            do {
                try await News.seriesPut(body)
                await News.shared.loadSeries(force: true)
                onSaved(J(o: body))
            } catch {
                // 쓴 글을 날리지 않는다 (옛 앱 formReopen) — 창은 그대로 둔다
                Say.tell(I18n.t("올리지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
            }
            busy = false
        }
    }
}
private struct SWField: View {
    let label: String
    let ph: String
    @Binding var v: String
    let err: String?
    var num = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(I18n.t(label)).font(.system(size: 13)).foregroundStyle(Sem.cur.muted)
            TextField(I18n.t(ph), text: $v).font(.system(size: 16)).textFieldStyle(.roundedBorder)
                .keyboardType(num ? .decimalPad : .default)
            if let err { Text(err).font(.system(size: 13)).foregroundStyle(Sem.cur.red) }
        }
    }
}

// 연재 글 지우기 (옛 앱 delSeries) — true 면 지웠다
@MainActor func seriesDelUI(_ x: J) async -> Bool {
    if !(await needEdit("연재 글을 삭제합니다.")) { return false }
    if !News.shared.canDelSeries(x) { return false }
    if !(await Say.ask(I18n.t("이 연재 글을 삭제할까요?"), ok: I18n.t("삭제"), warn: true)) { return false }
    do {
        try await News.seriesDel(x.id)
        await News.shared.loadSeries(force: true)
        return true
    } catch {
        Say.tell(I18n.t("삭제하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        return false
    }
}
