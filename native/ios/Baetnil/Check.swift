import SwiftUI

// ★ 체크리스트 — 옛 앱 renderCheck 그대로 (안드로이드 Check.kt 와 같다).
private let CYCLES: [(String, String)] = [("d","매일 초기화"),("w","매주 초기화"),("n","반복 안 함")]

struct CheckView: View {
    @ObservedObject private var st = Store.shared
    @ObservedObject private var ck = CheckState.shared
    @StateObject private var all = RecList()
    @State private var sel: String?
    @State private var editList: J?
    @State private var editItem: J?

    var body: some View {
        let lists = Logic.ckLists(all.rows)
        let cur = lists.first { $0.id == sel } ?? lists.first
        VStack(spacing: 0) {
            Chips(list: lists.map { ($0.id, ($0.s("name") ?? "") + "  " + String(Logic.ckItems(all.rows, $0.id).count)) } + (st.locked ? [] : [("__add", "+ 목록")]),
                  sel: cur?.id ?? "") { k in
                if k == "__add" { editList = J(o: ["id": Store.newId(), "typ": "list", "name": "", "cycle": "d"]) } else { sel = k }
            }
            if let cur {
                let its = Logic.ckItems(all.rows, cur.id).sorted { $0.id < $1.id }
                let done = ck.done(cur.id, cur.s("cycle"))
                HStack {
                    VStack {
                        Text("\(its.filter { done.contains($0.id) }.count) / \(its.count)").font(.system(size: 36, weight: .light))
                        Text(I18n.t(CYCLES.first { $0.0 == cur.s("cycle") }?.1 ?? "매일 초기화")).font(.caption)
                    }.frame(maxWidth: .infinity)
                    if !st.locked { Button(I18n.t("목록 수정")) { editList = cur }.buttonStyle(.bordered) }
                    Button(I18n.t("초기화")) { ck.set(cur.id, cur.s("cycle"), []) }.buttonStyle(.bordered)
                }.padding(16)
                List {
                    ForEach(its) { c in
                        let on = done.contains(c.id)
                        HStack {
                            Image(systemName: on ? "checkmark.square.fill" : "square")
                            Text(c.s("label") ?? "")
                            // 옛 앱 renderCheck — 담당자가 있으면 이름 칩 (whochip)
                            if let w = c.s("who"), !w.isEmpty { OChip(s: Tasks.ownerName(st.boat, w)) }
                            Spacer()
                            if !st.locked { Button(I18n.t("수정")) { editItem = c }.buttonStyle(.bordered) }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { ck.set(cur.id, cur.s("cycle"), on ? done.filter { $0 != c.id } : done + [c.id]) }
                    }
                    if !st.locked { Button("+ " + I18n.t("항목")) { editItem = J(o: ["id": Store.newId(), "label": "", "url": "", "list": cur.id]) } }
                }.listStyle(.plain)
            }
        }
        .onAppear { all.watch(st.boat?.id, "checkt") }
        .onChange(of: st.cur) { _ in all.watch(st.boat?.id, "checkt") }
        .sheet(item: $editList) { l in ListEdit(l: l) { editList = nil; sel = l.id } }
        .sheet(item: $editItem) { c in ItemEdit(c: c, isNew: !all.rows.contains { $0.id == c.id }) { editItem = nil } }
    }
}

private struct ListEdit: View {
    let l: J; var onClose: () -> Void
    @State private var name = ""
    @State private var cyc = "d"
    var body: some View {
        NavigationStack {
            Form {
                TextField(I18n.t("이름"), text: $name)
                Picker(I18n.t("주기"), selection: $cyc) { ForEach(CYCLES, id: \.0) { k, v in Text(I18n.t(v)).tag(k) } }.pickerStyle(.inline)
            }
            .navigationTitle(I18n.t("목록 수정"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("저장")) {
                    let n = name.trimmingCharacters(in: .whitespaces)
                    if !n.isEmpty { Store.shared.put("checkt", l.with(["name": n, "cycle": cyc])) }
                    onClose()
                } }
            }
            .onAppear { name = l.s("name") ?? ""; cyc = l.s("cycle") ?? "d" }
        }
    }
}

private struct ItemEdit: View {
    let c: J; let isNew: Bool; var onClose: () -> Void
    @State private var label = ""
    var body: some View {
        NavigationStack {
            Form {
                TextField("", text: $label)
                if !isNew { Button(I18n.t("삭제"), role: .destructive) { Store.shared.deleteRec("checkt", "check", c); onClose() } }
            }
            .navigationTitle(I18n.t("수정"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("저장")) {
                    let n = label.trimmingCharacters(in: .whitespaces)
                    if !n.isEmpty { Store.shared.put("checkt", c.with(["label": n])) }
                    onClose()
                } }
            }
            .onAppear { label = c.s("label") ?? "" }
        }
    }
}
