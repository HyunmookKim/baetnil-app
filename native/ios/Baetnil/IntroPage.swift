import SwiftUI
import PhotosUI

// ── 공개 설정 › 소개 페이지 — 안드로이드 IntroPage.kt 와 같다
//   (옛 앱 INTRO_KINDS · openIntro · addIntro · moveIntro · delIntro · saveIntro)
//   배 소개(IntroView.swift)와 같은 intro 를 고친다. 여기서는 글 · 사진 · 유튜브를 한 조각씩 붙인다.
struct IntroPage: View {
    let boatId: String
    @ObservedObject private var st = Store.shared
    @State private var text = false
    @State private var video = false
    @State private var items: [PhotosPickerItem] = []

    private func save(_ b: J, _ list: [J]) { st.saveBoat(b.with(["intro": list.map { $0.o }])) }
    private func rows(_ b: J) -> [J] { b.arr("intro").compactMap { ($0 as? [String: Any]).map { J(o: $0) } } }

    var body: some View {
        Group {
            if let b = st.boats.first(where: { $0.id == boatId }) { inner(b) }
        }
        .navigationTitle(I18n.t("소개 페이지"))
    }

    private func inner(_ b: J) -> some View {
        let intro = rows(b)
        let sem = Sem.cur
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(I18n.t("글과 사진을 섞어서 쓰시면 됩니다.")).font(.system(size: 13)).foregroundStyle(sem.muted)
                if !Pub.pubOn(b, "intro") {
                    Text(I18n.t("소개 페이지가 꺼져 있어 다른 사람에게 보이지 않습니다.")).font(.system(size: 13, weight: .bold)).foregroundStyle(sem.muted)
                }
                if intro.isEmpty {
                    Text(I18n.t("아직 아무것도 없습니다")).font(.system(size: 12)).foregroundStyle(sem.muted).frame(maxWidth: .infinity).padding(.top, 22)
                }
                ForEach(Array(intro.enumerated()), id: \.offset) { i, x in IntroPageRow(b: b, intro: intro, i: i, x: x) }
                if !st.locked { addRow(b, intro) }
                Spacer().frame(height: 40)
            }.padding(.horizontal, 16)
        }
        .sheet(isPresented: $text) {
            IntroPageText(onClose: { text = false }) { l in text = false; save(b, rows(b) + l) }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .sheet(isPresented: $video) {
            AskSheet(title: I18n.t("유튜브 링크"), initial: "", label: "유튜브 주소", ph: "https://youtu.be/...", ok: "추가",
                     check: { v in
                         let s = v.trimmingCharacters(in: .whitespaces)
                         if s.isEmpty { return I18n.t("내용을 입력해 주세요") }
                         if s.range(of: "^https?://", options: .regularExpression) == nil { return I18n.t("주소는 https:// 로 시작해야 합니다") }
                         return nil
                     }) { v in
                video = false
                guard let s = v?.trimmingCharacters(in: .whitespaces) else { return }
                if !Pub.badOk([s]) { return }          // ★ 밖으로 나가는 글 — 배 둘러보기에 그대로 실린다 (옛 openForm filter)
                save(b, rows(b) + [J(o: ["t": "video", "v": s])])
            }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .onChange(of: items) { l in
            guard let it = l.first else { return }
            items = []
            Task { @MainActor in
                guard let d = try? await it.loadTransferable(type: Data.self) else { Say.tell(I18n.t("사진을 불러오지 못했습니다"), kind: "bad"); return }
                // 도면과 같은 방식으로 줄여서 넣는다 — 원본은 너무 커서 저장이 안 된다
                guard let url = await Task.detached(operation: { Photos.resize(d) }).value else { return }
                let sto = await Photos.store([url])
                guard let nb = st.boats.first(where: { $0.id == boatId }) else { return }
                save(nb, rows(nb) + [J(o: ["t": "photo", "v": sto.photos.first ?? url])])
            }
        }
    }

    private func addRow(_ b: J, _ intro: [J]) -> some View {
        HStack(spacing: 8) {
            Spacer()
            Button(I18n.t("+ 글")) { Task { @MainActor in if await needEdit("배 소개에 추가합니다.") { text = true } } }.buttonStyle(.bordered)
            PhotosPicker(selection: $items, maxSelectionCount: 1, matching: .images) { Text(I18n.t("+ 사진")) }.buttonStyle(.bordered).disabled(st.locked)
            Button(I18n.t("+ 유튜브")) { Task { @MainActor in if await needEdit("배 소개에 추가합니다.") { video = true } } }.buttonStyle(.bordered)
            Spacer()
        }.padding(.vertical, 14)
    }
}

// 한 조각 + ↑ ↓ 삭제 (보기 전용이면 감춘다)
private struct IntroPageRow: View {
    let b: J; let intro: [J]; let i: Int; let x: J
    @ObservedObject private var st = Store.shared
    private func save(_ list: [J]) { st.saveBoat(b.with(["intro": list.map { $0.o }])) }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Blocks(blocks: [x])
            if !st.locked {
                HStack(spacing: 6) {
                    Spacer()
                    Button("↑") { Task { @MainActor in
                        guard await needEdit("배 소개 순서를 변경합니다."), i > 0 else { return }
                        var l = intro; l.swapAt(i, i - 1); save(l)
                    } }.buttonStyle(.bordered)
                    Button("↓") { Task { @MainActor in
                        guard await needEdit("배 소개 순서를 변경합니다."), i < intro.count - 1 else { return }
                        var l = intro; l.swapAt(i, i + 1); save(l)
                    } }.buttonStyle(.bordered)
                    Button { del() } label: { Text(I18n.t("삭제")).foregroundStyle(Sem.cur.red) }.buttonStyle(.bordered)
                }
            }
        }
        .padding(8)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.3), lineWidth: 1))
    }
    private func del() {
        Task { @MainActor in
            guard await needEdit("배 소개에서 삭제합니다."),
                  await Say.ask(I18n.t("이 부분을 삭제할까요?"), ok: I18n.t("삭제"), warn: true) else { return }
            var l = intro; l.remove(at: i); save(l)
            if x.s("t") == "photo", let v = x.s("v") { Photos.drop([v]) }
        }
    }
}

// 옛 addIntro('text') — 내용(5줄) · 사진
private struct IntroPageText: View {
    let onClose: () -> Void
    let onOk: ([J]) -> Void
    @State private var v = ""
    @State private var err = ""
    @State private var busy = false
    @State private var photos: [String] = []
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(I18n.t("내용")).font(.system(size: 13)).foregroundStyle(Sem.cur.muted)
                    TextField(I18n.t("배 소개, 연혁, 자랑거리 (사진과 함께 복사해 붙여넣어도 됩니다)"), text: $v, axis: .vertical)
                        .lineLimit(5...12).font(.system(size: 16)).textFieldStyle(.roundedBorder)
                    if !err.isEmpty { Text(err).font(.system(size: 12)).foregroundStyle(Sem.cur.red) }
                    Text(I18n.t("사진")).font(.system(size: 13)).foregroundStyle(Sem.cur.muted)
                    ForEach(Array(photos.enumerated()), id: \.offset) { i, u in
                        VStack(alignment: .leading) {
                            Blocks(blocks: [J(o: ["t": "photo", "v": u])])
                            Button { photos.remove(at: i) } label: { Text(I18n.t("삭제")).foregroundStyle(Sem.cur.red) }.buttonStyle(.borderless)
                        }
                    }
                    PickBtns { files in resizeEach(files) { photos.append($0) } }
                    if busy { Text(I18n.t("사진 업로드 중…")).font(.system(size: 13)).foregroundStyle(Sem.cur.muted) }
                }.padding(16)
            }
            .navigationTitle(I18n.t("글"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("추가")) { ok() }.disabled(busy) }
            }
        }
    }
    private func ok() {
        if busy { return }
        let s = v.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty && photos.isEmpty { err = I18n.t("내용을 입력해 주세요"); return }
        if !Pub.badOk([s]) { return }                 // ★ 밖으로 나가는 글 (옛 openForm filter)
        busy = true
        let ph = photos
        Task { @MainActor in
            // 소개 페이지는 배 문서 안에 들어간다 — 사진은 창고로 보내고 주소만
            let sto = await Photos.store(ph)
            if !sto.ok { Say.tell(Photos.shortMsg(sto.dropped, "소개 페이지")) }
            var out: [J] = []
            if !s.isEmpty { out.append(J(o: ["t": "text", "v": s])) }
            for u in sto.photos { out.append(J(o: ["t": "photo", "v": u])) }
            busy = false
            onOk(out)
        }
    }
}
