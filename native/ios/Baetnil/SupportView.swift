import SwiftUI

// ★ 옛 앱 openSupport (서랍 「고객센터 · 건의하기」) 그대로 — openForm({ title:'고객센터', sub:'불편한 점, …',
//   okText:'보내기', fields: [문의 유형(pick, 기본 bug) · 내용(multi 6줄)] }) → sendSupport → 안 되면 메일(supportMail)
//   wh 는 옛 supportInfo 의 「보던 곳」 (curTab/sub). 안드로이드 SupportUi.kt 와 같다.
struct SupportView: View {
    let wh: String
    let onClose: () -> Void
    @State private var kind = "bug"
    @State private var text = ""
    @State private var err = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(I18n.t("불편한 점, 이상한 점, 필요한 기능을 알려 주세요")).font(.system(size: 14)).foregroundStyle(Sem.cur.muted)
                    Text(I18n.t("문의 유형")).font(.system(size: 14)).foregroundStyle(Sem.cur.muted)
                    // 옛 .fpick · .fopt — 눌러서 고른다 (이름 · 설명)
                    ForEach(News.SUPPORT_ASK, id: \.v) { k in
                        let on = kind == k.v
                        Button { kind = k.v } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(I18n.t(k.name)).font(.system(size: 17, weight: .semibold)).foregroundStyle(.primary)
                                Text(I18n.t(k.sub)).font(.system(size: 14)).foregroundStyle(Sem.cur.muted)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                            .background(RoundedRectangle(cornerRadius: 12).fill(on ? Color.accentColor.opacity(0.18) : Color.clear))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? Color.accentColor : Color.gray.opacity(0.5), lineWidth: 1))
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    Text(I18n.t("내용")).font(.system(size: 14)).foregroundStyle(Sem.cur.muted)
                    ZStack(alignment: .topLeading) {
                        if text.isEmpty {
                            Text(I18n.t("어떤 화면에서 무엇을 하셨을 때 문제가 생겼는지 입력해 주시면 빨리 수정할 수 있습니다"))
                                .font(.system(size: 17)).foregroundStyle(Sem.cur.muted).padding(.horizontal, 5).padding(.vertical, 8)
                        }
                        TextEditor(text: $text).font(.system(size: 17)).frame(minHeight: 150).scrollContentBackground(.hidden)
                    }.padding(6).overlay(RoundedRectangle(cornerRadius: 8).stroke(err ? Sem.cur.red : Color.gray.opacity(0.5), lineWidth: 1))
                    if err { Text(I18n.t("내용을 입력해 주세요")).font(.system(size: 13)).foregroundStyle(Sem.cur.red) }
                }.padding(16)
            }
            .navigationTitle(I18n.t("고객센터"))
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: text) { _ in err = false }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("보내기")) { send() } }
            }
        }
    }

    private func send() {
        let msg = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if msg.isEmpty { err = true; return }
        let k = kind
        let w = wh
        onClose()
        Task { @MainActor in
            let r = await News.shared.supportSend(kind: k, text: msg, where: w)
            if r == nil {
                Say.tell(I18n.t("보내 주셔서 감사합니다.\n\n확인 후 수정하겠습니다."), kind: "good")
            } else if r == "" {
                // 로그인 전이거나 인터넷이 없을 때 — 메일 길을 알려 준다
                if await Say.ask(I18n.t("지금은 앱으로 보낼 수 없습니다.\n\n메일로 보내시겠습니까?"), ok: I18n.t("보내기")) { News.shared.supportMail(kind: k, text: msg, where: w) }
            } else if await Say.ask(I18n.t("보내지 못했습니다.\n\n") + (r ?? "") + I18n.t("\n\n메일로 보내시겠습니까?"), ok: I18n.t("보내기")) {
                News.shared.supportMail(kind: k, text: msg, where: w)
            }
        }
    }
}
