import SwiftUI

/*
 * 운영자 화면 — 옛 앱 ADMIN_TABS · openAdmin · setAdminTab · adminFeat · setFeat 그대로. 안드로이드 AdminUi.kt 와 같다.
 * ★ 운영자가 아니면 화면 자체를 열지 않는다. 갈래는 권한이 있는 것만 보인다.
 * ★ 이 화면에서 바꾸는 것은 서버 규칙이 다시 막는다. 여기서 통과시켜도 권한이 없으면 서버가 거절한다.
 */
// 옛 앱 ADMIN_TABS — (k, 이름, 필요한 권한)
private let ADMIN_TABS: [(String, String, String)] = [("feat", "기능 잠금", "admin")]

struct AdminScreen: View {
    @ObservedObject private var nw = News.shared
    @Environment(\.dismiss) private var dismiss
    @State private var tab = ""
    var body: some View {
        let ok = nw.admin != nil && nw.isAdmin(nil) && !nw.amSeriesOnly()
        let tabs = ADMIN_TABS.filter { $0.2.isEmpty || nw.isAdmin($0.2) }
        let cur = tabs.contains { $0.0 == tab } ? tab : (tabs.first?.0 ?? "")
        ScrollView {
            if ok {
                VStack(alignment: .leading, spacing: 0) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(tabs, id: \.0) { k, n, _ in
                                if cur == k { Button(I18n.t(n)) { tab = k }.buttonStyle(.borderedProminent) }
                                else { Button(I18n.t(n)) { tab = k }.buttonStyle(.bordered) }
                            }
                        }.padding(.horizontal, 16).padding(.vertical, 6)
                    }
                    switch cur {
                    case "feat": AdminFeat()
                    default: EmptyView()
                    }
                }.padding(.bottom, 40)
            }
        }
        .navigationTitle(I18n.t("운영자"))
        .onAppear { if !ok { Say.tell(I18n.t("운영자만 볼 수 있습니다")); dismiss() } }
    }
}

// ── 기능 잠금 (옛 앱 adminFeat · setFeat)
private struct AdminFeat: View {
    @ObservedObject private var feat = Feat.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(I18n.t("문제가 생긴 기능을 즉시 잠글 수 있습니다. 앱을 업데이트하지 않아도 모든 사용자에게 바로 적용됩니다.") + "\n"
                 + I18n.t("잠가도 이미 올린 자료는 삭제되지 않습니다. 잠금을 해제하면 그대로 다시 보입니다."))
                .font(.system(size: 13)).foregroundStyle(Sem.cur.muted).padding(16)
            ForEach(Feat.FEATURES, id: \.k) { f in
                let on = !feat.off.contains(f.k)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(I18n.t(f.name)).fontWeight(.semibold)
                        Text(I18n.t(f.why)).font(.system(size: 12.5)).foregroundStyle(Sem.cur.muted)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if !on { Button(I18n.t("잠금")) { setFeat(f.k, false) }.buttonStyle(.borderedProminent) }
                    else { Button(I18n.t("잠금")) { setFeat(f.k, false) }.buttonStyle(.bordered) }
                    if on { Button(I18n.t("열림")) { setFeat(f.k, true) }.buttonStyle(.borderedProminent) }
                    else { Button(I18n.t("열림")) { setFeat(f.k, true) }.buttonStyle(.bordered) }
                }.padding(.horizontal, 16).padding(.vertical, 8)
            }
        }
    }
    private func setFeat(_ k: String, _ on: Bool) {
        if !News.shared.isAdmin(nil) { Say.tell(I18n.t("운영자만 바꿀 수 있습니다")); return }
        Task { @MainActor in
            do { try await Feat.shared.set(k, on) }
            catch { Say.tell(I18n.t("변경하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad") }
        }
    }
}
