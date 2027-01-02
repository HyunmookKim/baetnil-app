import SwiftUI

/*
 * ★ 계류장 › 배 소개 — 안드로이드 IntroUi.kt 와 같다
 *   (옛 앱 openBoat('intro') · introInner · editIntro · addIntro('video') · moveIntro · delIntro · saveIntro 그대로)
 *   · 글과 사진을 한 편집기에서 섞어 쓴다 (소개글 쓰기 / 소개글 수정). 유튜브 줄은 편집기가 다루지 못해 따로 떼어 두고 뒤에 그대로 붙인다.
 *   · 줄마다 ↑ ↓ 삭제 (보기 전용이거나 공개(publish) 권한이 없으면 감춘다).
 *   · 사진은 창고로 보내고 주소만 배 문서에 남긴다 (배 문서는 동기화할 때마다 오간다).
 *   · 저장하면 배 문서와 공개 사본(boatPublic)이 함께 바뀐다 (Store.saveBoat).
 */
struct IntroScreen: View {
    let boatId: String
    @ObservedObject private var st = Store.shared
    @State private var writing = false
    @State private var video = false
    @State private var pub = false

    private func save(_ b: J, _ list: [J]) { st.saveBoat(b.with(["intro": list.map { $0.o }])) }

    var body: some View {
        let sem = Sem.cur
        Group {
            if let b = st.boats.first(where: { $0.id == boatId }) {
                let intro = b.arr("intro").compactMap { ($0 as? [String: Any]).map { J(o: $0) } }
                let canEd = Perm.can(b, "publish", "write") && !st.locked
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        // ★ 꼬리표(<b>)가 든 문장은 통째로 사전에 넣는다 (옛 앱 그대로)
                        // 옛 .mrnone 왼쪽(12.5 · #7C93A8 · 줄 1.7 · 위 26) — 두 줄을 <br> 로 잇는다
                        (Text(Rich.safe(I18n.t("배를 소개하는 글입니다. <b>글과 사진을 함께 복사해 붙여넣으면 사진도 그 위치에</b> 들어갑니다."), nil))
                         + Text("\n")
                         + Text(Rich.safe(I18n.t(Pub.pubOn(b, "intro") ? "지금은 <b>공개</b> 상태라 배 소개 페이지에 실립니다."
                                              : "지금은 <b>꺼져 있어</b> 다른 사람에게 보이지 않습니다. 공개 설정에서 켤 수 있습니다."), nil)))
                            .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 16)
                        if intro.isEmpty { ONone(s: I18n.t("아직 아무것도 없습니다")) }   // 옛 .mrnone
                        ForEach(Array(intro.enumerated()), id: \.offset) { i, x in
                            // 옛 .introrow — 한 조각 + ↑ ↓ 삭제
                            VStack(alignment: .leading, spacing: 6) {
                                Blocks(blocks: [x])
                                if canEd {
                                    HStack(spacing: 6) {
                                        Spacer()
                                        Button("↑") { Task { @MainActor in
                                            guard await needEdit("배 소개 순서를 변경합니다."), i > 0 else { return }
                                            var l = intro; l.swapAt(i, i - 1); save(b, l)
                                        } }.buttonStyle(MiniStyle())
                                        Button("↓") { Task { @MainActor in
                                            guard await needEdit("배 소개 순서를 변경합니다."), i < intro.count - 1 else { return }
                                            var l = intro; l.swapAt(i, i + 1); save(b, l)
                                        } }.buttonStyle(MiniStyle())
                                        Button { Task { @MainActor in
                                            guard await needEdit("배 소개에서 삭제합니다."),
                                                  await Say.ask(I18n.t("이 부분을 삭제할까요?"), ok: I18n.t("삭제"), warn: true) else { return }
                                            var l = intro; l.remove(at: i); save(b, l)
                                            if x.s("t") == "photo", let v = x.s("v") { Photos.drop([v]) }
                                        } } label: { Text(I18n.t("삭제")) }.buttonStyle(MiniStyle(red: true))   /* 옛 .introbtns .minib.red */
                                    }
                                }
                            }
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x12283E, Store.shared.theme)).frame(height: 1) }   // 옛 .introrow{padding 12 14 · 밑줄 #12283e}
                        }
                        if canEd {
                            HStack(spacing: 8) {
                                Spacer()
                                Button(I18n.t(intro.isEmpty ? "소개글 쓰기" : "소개글 수정")) {
                                    Task { @MainActor in
                                        // 옛 editIntro — 권한부터 본다 (누른 사이에 바뀌었을 수 있다)
                                        if !Perm.can(st.boats.first(where: { $0.id == boatId }), "publish", "write") { Say.tell(I18n.t("수정할 권한이 없습니다")); return }
                                        if await needEdit("배 소개글을 수정합니다.") { writing = true }
                                    }
                                }.buttonStyle(MiniStyle(blu: true, big: true))   // 옛 .mrbtn.big.ok (14 · 20/11 · 높이 46 · 모서리 9)
                                Button("+ " + I18n.t("유튜브")) { Task { @MainActor in if await needEdit("배 소개에 추가합니다.") { video = true } } }.buttonStyle(.mr)
                                Spacer()
                            }.padding(.vertical, 14)
                            HStack { Spacer(); Button(I18n.t("공개 설정 열기")) { pub = true }.buttonStyle(.mr); Spacer() }.padding(.bottom, 14)
                        } else {
                            Text(Rich.safe(I18n.t("수정하려면 <b>공개(publish)</b> 권한이 있어야 합니다.") + "\n" +
                                           I18n.t(Login.user != nil ? "등급 설정에서 권한을 켜 주세요." : "먼저 로그인해 주세요. (메뉴 › 로그인)"), nil))
                                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 26)   // 옛 .mrnone
                        }
                        Spacer().frame(height: 40)
                    }.padding(.horizontal, 16)
                }
                .fullScreenCover(isPresented: $writing) {
                    IntroWrite(intro: intro, onClose: { writing = false }) { l in save(b, l); writing = false }
                        .modifier(LookRoot(theme: st.theme, size: st.size))
                }
                // 옛 addIntro('video') — 유튜브 주소 한 칸
                .sheet(isPresented: $video) {
                    AskSheet(title: I18n.t("유튜브 링크"), initial: "", label: "유튜브 주소", ph: "https://youtu.be/...", ok: "추가",
                             check: { v in
                                 let s = v.trimmingCharacters(in: .whitespaces)
                                 if s.isEmpty { return I18n.t("내용을 입력해 주세요") }
                                 if s.range(of: "^https?://", options: .regularExpression) == nil { return I18n.t("주소는 https:// 로 시작해야 합니다") }
                                 return nil
                             }, form: true) { v in
                        video = false
                        guard let s = v?.trimmingCharacters(in: .whitespaces) else { return }
                        if !Pub.badOk([s]) { return }          // ★ 밖으로 나가는 글 — 배 둘러보기에 그대로 실린다 (옛 openForm filter)
                        save(b, intro + [J(o: ["t": "video", "v": s])])
                    }.modifier(LookRoot(theme: st.theme, size: st.size))
                }
            }
        }
        .navigationTitle(I18n.t("배 소개"))
        .navigationDestination(isPresented: $pub) { PublishScreen(boatId: boatId) }
    }
}

// 옛 editIntro — 소개글을 통째로 한 화면에서 쓴다. 유튜브 줄은 떼어 두고 뒤에 그대로 붙인다
private struct IntroWrite: View {
    let vids: [J]
    let onClose: () -> Void
    let onSave: ([J]) -> Void
    @StateObject private var doc: RichDoc
    @State private var busy = false
    init(intro: [J], onClose: @escaping () -> Void, onSave: @escaping ([J]) -> Void) {
        vids = intro.filter { $0.s("t") == "video" }
        self.onClose = onClose; self.onSave = onSave
        _doc = StateObject(wrappedValue: RichDoc(intro.filter { $0.s("t") != "video" }))
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    FLabel(text: "내용")
                    RichEdit(doc: doc, placeholder: I18n.t("배 소개, 연혁, 자랑거리를 자유롭게 쓰세요"))
                    if busy { Text(I18n.t("사진 업로드 중…")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme)).padding(.top, 7) /* 옛 .fhint */ }
                }.padding(.horizontal, 36)   // 옛 .formBox 안 20 + #formBody 안 16
            }
            .navigationTitle(I18n.t("배 소개글"))
            .navigationBarTitleDisplayMode(.inline)
            // 옛 editIntro openForm — 맨 아래 [취소] [저장]
            .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: "저장", onOk: { ok() }, onCancel: onClose, enabled: !busy) }
        }
    }
    private func ok() {
        if busy { return }
        let blocks = doc.blocks()
        if !Pub.badOk([Txt.blocksText(blocks)]) { return }      // ★ 밖으로 나가는 글 (옛 openForm filter)
        busy = true
        let v = vids
        Task {
            // ★ 소개는 배 문서 본체에 들어간다 — 사진은 창고로 보내고 주소만 남긴다
            let sto = await Photos.store(blocks.filter { $0.s("t") == "photo" }.compactMap { $0.s("v") })
            if !sto.ok { Say.tell(Photos.shortMsg(sto.dropped, "소개 페이지")) }
            onSave(sto.fix(blocks) + v)
            busy = false
        }
    }
}
