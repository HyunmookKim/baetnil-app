import SwiftUI

/*
 * ★ 9 — 내 할 일 · 담당자 지정 (옛 앱 openMyTasks · pickAssignee · 정기점검 「담당」 줄 · whochip 그대로)
 *   안드로이드 TaskUi.kt 와 같다.
 */

// 다른 화면에서 맨 위 틀에 「여기로 가 주세요」 를 부탁한다 (옛 앱 switchTab('check') · openMyTasks())
@MainActor
final class Go: ObservableObject {
    static let shared = Go()
    @Published var tab: String? = nil
}

// 담당자 고르기에 내놓을 사람들 (옛 앱 pickAssignee 의 opts)
@MainActor private func whoOpts(_ b: J?) -> [GOpt] {
    [GOpt(v: "", name: "없음", sub: "담당자 없음")] + Crew.rows(b).map { GOpt(v: $0.uid, name: $0.name, sub: $0.rankName, tr: false) }
}

// ── 정기점검 창의 「담당」 줄 (옛 앱 openMR('maint') · pickAssignee('maint'))
struct TaskRow: View {
    let o: J
    let set: (J) -> Void
    @ObservedObject private var st = Store.shared
    @State private var pick = false
    var body: some View {
        let who = o.s("who") ?? ""
        // 옛 .mrrow — .mrlbl 「담당」 · b.mrv(flex 1) · .minib.blu 「담당자 지정」
        MrRowV(label: I18n.t("담당"), look: st.theme) {
            Text(who.isEmpty ? I18n.t("없음") : Tasks.ownerName(st.boat, who)).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, st.theme)).frame(maxWidth: .infinity, alignment: .leading)
            if Perm.can(st.boat, "task", "write") {
                // 옛 pickAssignee — 누를 때 권한을 다시 본다
                Button(I18n.t("담당자 지정")) { if Perm.can(st.boat, "task", "write") { pick = true } else { Say.tell(I18n.t("할 일을 배정할 권한이 없습니다")) } }.buttonStyle(MiniStyle(blu: true))
            }
        } under: { EmptyView() }
        .sheet(isPresented: $pick) {
            // 옛 pickAssignee openForm — sub 「담당자」 · 칸 하나(「담당」 .fopt) · 맨 아래 [취소] [담당자 지정]
            PickPane(title: (o.s("name") ?? "").isEmpty ? I18n.t("정기점검") : o.s("name")!, label: "담당", opts: whoOpts(st.boat), cur: who, okText: "담당자 지정", sub: "담당자") { v in
                pick = false
                // 옛 앱 assignTask — 고르면 바로 저장한다 (saveMR)
                if let v, let nb = Tasks.assign(st.boat, o, v) {
                    set(nb)
                    st.put("maint", nb)
                }
            }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
    }
}

// ── 내 할 일 (옛 앱 openMyTasks)
struct MyTasksScreen: View {
    var onClose: (() -> Void)? = nil
    @ObservedObject private var st = Store.shared
    @ObservedObject private var hub = VRHub.shared
    @StateObject private var maint = RecList()
    @StateObject private var checkt = RecList()
    @State private var open: J? = nil
    var body: some View {
        let seeAll = Perm.can(st.boat, "task", "write")
        let mine = Tasks.mine(maint.rows, checkt.rows, hub.vr)
        let free = seeAll ? Tasks.openOf("", maint.rows, checkt.rows, hub.vr) : []
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if mine.isEmpty {
                    ONone(s: I18n.t("담당한 작업이 없습니다"))
                } else {
                    ForEach(mine) { tk in TaskLine(tk: tk) { tap(tk) } }
                }
                if seeAll && !free.isEmpty {
                    OldGHead(name: I18n.t("담당자 없는 업무"), n: free.count)   // 옛 .ghead · .gcnt
                    ForEach(free) { tk in TaskLine(tk: tk) { tap(tk) } }
                }
                Spacer(minLength: 30)
            }.padding(.horizontal, 16)
        }
        .navigationTitle(I18n.t("내 할 일"))
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { onClose() } label: { Image(systemName: "chevron.left") }.accessibilityLabel(I18n.t("뒤로"))
                }
            }
        }
        .onAppear { watch() }
        .onChange(of: st.cur) { _ in watch() }
        .sheet(item: $open) { o in RecEditView(k: Kinds.maint, start: o, isNew: false, locked: st.locked) { open = nil } }
    }
    private func watch() {
        maint.watch(st.boat?.id, "maint")
        checkt.watch(st.boat?.id, "checkt")
    }
    private func tap(_ tk: TaskItem) {
        if tk.kind == "maint" {
            open = maint.rows.first { $0.id == tk.id }
        } else {
            // 옛 앱 switchTab('check')
            onClose?()
            Go.shared.tab = "check"
        }
    }
}

// 할 일 한 줄 (옛 앱 openMyTasks 의 row)
private struct TaskLine: View {
    let tk: TaskItem
    let onTap: () -> Void
    var body: some View {
        // 옛 .fleet{padding 11 12 · 밑줄 #12283e} · .fname{14.5 · 700 · #dfe8f2} · .fsub{12 · #8a97a8 · 위 3}
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(tk.name.isEmpty ? I18n.t("(이름 없음)") : tk.name).font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme))
                if tk.late { OChip(s: I18n.t("기한 지남"), kind: "late") }
                OChip(s: I18n.t(tk.kind == "maint" ? "정기점검" : "체크리스트"))
            }
            let s = sub()
            if !s.isEmpty { Text(s).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 11)
        .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x12283E, Store.shared.theme)).frame(height: 1) }
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
    }
    private func sub() -> String {
        if tk.kind != "maint" {
            let g = tk.grp.trimmingCharacters(in: .whitespaces)
            return g.isEmpty ? "" : I18n.t(g)
        }
        guard let n = tk.next else { return I18n.t("기록 없음") }
        var s = I18n.tsub("다음 {d}", ["d": MaintLast.ymd(n)])
        if let d = tk.days { s += " · " + (d < 0 ? I18n.tsub("{n}일 지남", ["n": -d]) : I18n.tsub("{n}일 남음", ["n": d])) }
        return s
    }
}
