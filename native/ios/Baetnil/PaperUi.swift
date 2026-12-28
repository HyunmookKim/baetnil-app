import SwiftUI
import WebKit

// ★ 옛 앱 문서 › 이력 갈래 (4.128 docSub === 'papers') — 「넣어 둔 것」 과 「뽑는 것」 을 나눈다. 안드로이드 PaperUi.kt 와 같다.
//   잠금(편집 중)을 안 붙인다 — 뽑아 보는 것은 고치는 일이 아니다.
struct PaperDoc: Identifiable { let id = UUID(); let name: String; let html: String }

struct PapersView: View {
    @ObservedObject private var st = Store.shared
    @State private var paper: PaperDoc?
    var body: some View {
        List {
            row("배 이력서 만들기", "장비 · 정비 · 수리 · 항해를 한 장으로 정리합니다. 배를 팔거나 넘길 때 그대로 건네면 됩니다.") { cv() }
            // ★ 배 이력서는 **배**의 종이고, 승선 이력은 **사람**의 종이다. 짝이라 나란히 둔다.
            row("내 승선 이력 출력", "언제, 어느 배로, 몇 해리를 항해했는지 한 장으로 출력합니다. 직접 입력하는 것이 아니라 배의 항해일지에서 그대로 가져옵니다.") { crew() }
            Text(I18n.t("여기 있는 문서는 보관용 서류가 아니라 앱이 만들어 주는 문서입니다. 기록이 쌓일수록 내용이 채워집니다."))
                .font(.bt(size: 12.5)).lineSpacing(8).multilineTextAlignment(.leading)      // 옛 .mrnone style="text-align:left"
                .foregroundStyle(OldColor.of(0x7C93A8, st.theme))
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 26).listRowSeparator(.hidden)
        }.listStyle(.plain)
        .fullScreenCover(item: $paper) { p in PaperView(name: p.name, html: p.html) { paper = nil } }
    }
    private func row(_ title: String, _ sub: String, _ go: @escaping () -> Void) -> some View {
        // 옛 .mr 한 줄 — .cn{16.5 · 450 · #F1F7FC} + .chip 「한 장」 · .mrm{12 · #8098AD · 위 7} (기록 목록 줄과 같다)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(I18n.t(title)).font(.bt(size: 16.5)).kerning(-0.02 * 16.5).foregroundStyle(OldColor.of(0xF1F7FC, st.theme))
                OChip(s: I18n.t("한 장")); Spacer(minLength: 0)
            }
            Text(I18n.t(sub)).font(.bt(size: 12)).lineSpacing(3).foregroundStyle(OldColor.of(0x8098AD, st.theme)).padding(.top, 7)
        }.padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).onTapGesture(perform: go)
    }
    // 옛 cvExport
    private func cv() {
        guard let bid = st.cur, !bid.isEmpty, st.boatDoc(bid) != nil else { Say.tell(I18n.t("배를 먼저 등록해 주세요.")); return }
        let p = Paper.cvHtml(bid)
        PStore.set("bt_cvdone", "1")   // ★ 뽑아 보신 것으로 친다
        paper = PaperDoc(name: p.0, html: p.1)
    }
    // 옛 crewCvExport
    private func crew() {
        guard let uid = Login.user?.uid, !uid.isEmpty else { Say.tell(I18n.t("내 승선 이력을 출력하려면 먼저 로그인해 주세요.")); return }
        let rows = Paper.crewVoys(uid)
        // ★ 4.138 — 문단이 나뉜 안내문은 큰 창으로 띄운다
        if rows.isEmpty {
            Say.tell(I18n.t("아직 승선한 것으로 기록된 항해가 없습니다.") + "\n\n" + I18n.t("선장님이 항해일지의 「함께 탄 사람」에서 선택하시면 여기에 기록됩니다."), big: true)
            return
        }
        let p = Paper.crewHtml(rows)
        paper = PaperDoc(name: p.0, html: p.1)
    }
}

// 옛 paperOpen — 뽑은 종이를 그 자리에서 보여 준다 (틀 안에 종이 HTML 그대로, 앱 화면과 안 섞인다)
//   ★ 옛 iframe sandbox="allow-same-origin" — 스크립트는 안 돈다. 여기 웹뷰도 스크립트를 끈다.
struct PaperView: View {
    let name: String; let html: String; let close: () -> Void
    @ObservedObject private var st = Store.shared
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button(I18n.t("닫기"), action: close)
                Text(name).fontWeight(.bold).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                // 옛 paperSave — 파일에는 [인쇄] 단추를 그대로 둔다 (브라우저에서 열면 인쇄가 된다)
                Button(I18n.t("파일로 저장")) {
                    let fn = name + ".html"
                    tellSaved(Backup.saveHere("papers", fn, html), fn)
                }.buttonStyle(.mr)
            }
            PaperWeb(html: Paper.inApp(html))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.4), lineWidth: 1))
            Text(I18n.t("종이로 출력하거나 PDF로 만들려면 [파일로 저장]을 누른 뒤, 저장된 파일을 열어 인쇄해 주세요."))
                .font(.bt(size: 12.5)).lineSpacing(8).foregroundStyle(OldColor.of(0x7C93A8, st.theme))
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
        }.padding(12)
    }
}

private struct PaperWeb: UIViewRepresentable {
    let html: String
    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.defaultWebpagePreferences.allowsContentJavaScript = false
        let w = WKWebView(frame: .zero, configuration: cfg)
        w.isOpaque = false; w.backgroundColor = .white
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) { w.loadHTMLString(html, baseURL: nil) }
}
