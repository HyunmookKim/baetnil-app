import SwiftUI

// ★ 오늘 — 옛 앱 renderHome 카드 차례 그대로 (안드로이드 Today.kt 와 같다).
private var RED: Color { Sem.cur.red }       // 테마마다 옛 앱 규칙으로 바꾼 색
private var AMBER: Color { Sem.cur.amber }

struct TodayView: View {
    var go: (MainTab, String, String?) -> Void
    @ObservedObject private var st = Store.shared
    @ObservedObject private var ck = CheckState.shared
    @ObservedObject private var wx = Wx.shared
    @StateObject private var items = RecList()
    @StateObject private var checkt = RecList()
    @StateObject private var vdocs = RecList()
    @ObservedObject private var spots = Spots.shared   // 날씨 지점이 바뀌면 다시 그린다
    @StateObject private var maint = RecList()
    @ObservedObject private var hub = VRHub.shared     // 정기점검 상태가 엔진 가동 기록을 따라 바뀐다
    @StateObject private var repair = RecList()

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                card(I18n.t("출항 가능 여부"), I18n.t("날씨 · 물때"), { go(.home, "wx", nil) }) {
                    let place = wxPlace(st.boat)
                    if place == nil {
                        Text(I18n.t("날씨를 볼 위치를 아직 선택하지 않았습니다.") + "\n" + I18n.t("배를 등록하지 않아도 날씨와 물때는 볼 수 있습니다.")).foregroundStyle(.secondary)
                    } else if let n = wx.now() {
                        // 옛 앱 — 한계를 넘으면 「출항하지 마세요」, 주의만 있으면 「조심하세요」, 없으면 「출항해도 좋습니다」
                        let warns = Wx.warnings(st.boat?.o["spec"] as? [String: Any], n)
                        let bad = warns.contains { $0.high }
                        Text(I18n.t(bad ? "출항하지 마세요" : warns.isEmpty ? "출항해도 좋습니다" : "조심하세요")).bold()
                            .foregroundStyle(bad ? RED : warns.isEmpty ? Sem.cur.green : AMBER)
                        Text(wxLine(n))
                    } else {
                        Text(I18n.t(wx.err ? "날씨 정보를 불러오지 못했습니다" : "날씨 정보를 불러오는 중입니다…")).foregroundStyle(.secondary)
                    }
                }
                .task(id: wxPlace(st.boat)) { if let p = wxPlace(st.boat) { await wx.load(p.lat, p.lon) } }
                if st.boat != nil {
                    let lists = Logic.ckLists(checkt.rows)
                    if let cur = lists.first {
                        let its = Logic.ckItems(checkt.rows, cur.id)
                        let d = ck.done(cur.id, cur.s("cycle"))
                        card(cur.s("name") ?? I18n.t("체크리스트"), I18n.t("점검하기"), { go(.home, "check", nil) }) {
                            Text("\(its.filter { d.contains($0.id) }.count) / \(its.count)").font(.system(size: 40, weight: .light))
                            Text(I18n.tsub("{n}개 목록 중", ["n": lists.count])).foregroundStyle(.secondary)
                        }
                    }
                    let dsoon = vdocs.rows.compactMap { d -> (J, (k: String, days: Int))? in guard let x = Logic.vdocDue(d), x.k != "ok" else { return nil }; return (d, x) }.sorted { $0.1.days < $1.1.days }
                    if !dsoon.isEmpty {
                        card(I18n.t("곧 만료되는 서류"), I18n.t("문서"), { go(.boat, "docs", "docs") }) {
                            ForEach(Array(dsoon.prefix(4).enumerated()), id: \.offset) { _, p in
                                line(p.1.k == "late" ? I18n.tsub("{n}일 지남", ["n": -p.1.days]) : I18n.tsub("{n}일 남음", ["n": p.1.days]), p.1.k == "late" ? RED : AMBER,
                                     (p.0.s("title") ?? "").isEmpty ? I18n.t("서류") : p.0.s("title")!)
                            }
                        }
                    }
                    let low = Logic.stockLow(items.rows)
                    if !low.isEmpty {
                        card(I18n.t("재고 부족"), I18n.t("적재표"), { go(.boat, "stow", nil) }) {
                            ForEach(Array(low.prefix(4).enumerated()), id: \.offset) { _, o in
                                let u = o.it.s("unit") ?? ""
                                line(o.have == 0 ? I18n.t("없음") : num(o.have) + u, o.have == 0 ? RED : AMBER,
                                     (o.it.s("name") ?? "") + "  " + I18n.tsub("(최소 {n})", ["n": num(o.need) + u]))
                            }
                        }
                    }
                    let soon = maint.rows.filter { ($0.s("typ") ?? "").isEmpty }.map { ($0, Logic.mStatus($0, hub.vr)) }.filter { $0.1.k == "late" || $0.1.k == "soon" }
                    if !soon.isEmpty {
                        card(I18n.t("곧 해야 할 정비"), I18n.t("정기점검"), { go(.boat, "gear", "maint") }) {
                            ForEach(Array(soon.prefix(4).enumerated()), id: \.offset) { _, p in
                                line(I18n.t(p.1.k == "late" ? "기한 지남" : "임박"), p.1.k == "late" ? RED : AMBER, p.0.s("name") ?? "")
                            }
                        }
                    }
                    // 옛 앱 — 오늘 할 일 (myTasks · openMyTasks)
                    let mine = Tasks.mine(maint.rows, checkt.rows, hub.vr)
                    if !mine.isEmpty {
                        card(I18n.t("내 할 일"), I18n.t("할 일"), { Go.shared.tab = "tasks" }) {
                            ForEach(Array(mine.prefix(4))) { tk in Text(tk.name) }
                        }
                    }
                    let rp = repair.rows.filter { $0.s("status") != "done" }
                    if !rp.isEmpty {
                        card(I18n.t("수리 필요"), I18n.t("수리"), { go(.boat, "maint", "repair") }) {
                            ForEach(Array(rp.prefix(4).enumerated()), id: \.offset) { _, x in
                                line(I18n.t(x.s("status") == "progress" ? "진행중" : "고장"), x.s("status") == "progress" ? AMBER : RED,
                                     x.s("name") ?? ((x.s("title") ?? "").isEmpty ? I18n.t("(이름 없음)") : x.s("title")!))
                            }
                        }
                    }
                }
            }.padding(12)
        }
        .onAppear { watch() }
        .onChange(of: st.cur) { _ in watch() }
    }

    private func watch() {
        let b = st.boat?.id
        items.watch(b, "items"); checkt.watch(b, "checkt"); vdocs.watch(b, "vdocs"); maint.watch(b, "maint"); repair.watch(b, "repair")
    }
    // 바람 · 돌풍 · 파고 한 줄 (식을 나눠 둔다 — 한 줄로 쓰면 스위프트 컴파일러가 못 푼다)
    private func wxLine(_ n: Wx.Now) -> String {
        let wind: String = n.wind.map { "\(Int($0.rounded()))kt" } ?? "—"
        let gust: String = n.gust.map { "\(Int($0.rounded()))kt" } ?? "—"
        let wave: String = n.wave.map { String(format: "%.1fm", $0) } ?? "—"
        let a: String = I18n.t("바람") + " " + wind
        let b: String = I18n.t("돌풍") + " " + gust
        let c: String = I18n.t("파고") + " " + wave
        return [a, b, c].joined(separator: " · ")
    }
    private func num(_ d: Double) -> String { d == d.rounded() ? String(Int64(d)) : String(d) }
    private func line(_ tag: String, _ c: Color, _ text: String) -> some View {
        HStack(spacing: 8) { Text(tag).bold().foregroundStyle(c); Text(text); Spacer() }
    }
    private func card<C: View>(_ title: String, _ btn: String, _ action: @escaping () -> Void, @ViewBuilder _ body: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Text(title).font(.title3.weight(.semibold)); Spacer(); Button(btn, action: action).buttonStyle(.bordered) }
            body()
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Sem.cur.card))
        .onTapGesture(perform: action)
    }
}
