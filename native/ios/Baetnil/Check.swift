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
    @Environment(\.openURL) private var openURL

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
                            // 옛 .cklink — 링크를 넣어 둔 항목은 「바로가기」 (밖의 브라우저로 연다)
                            if let u = linkOf(c) { Button(I18n.t("바로가기")) { openURL(u) }.buttonStyle(.bordered) }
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
        .sheet(item: $editItem) { c in ItemEdit(c: c, isNew: !all.rows.contains { $0.id == c.id }, lists: Logic.ckLists(all.rows)) { editItem = nil } }
    }
    private func linkOf(_ c: J) -> URL? {
        guard let u = c.s("url"), u.hasPrefix("http://") || u.hasPrefix("https://") else { return nil }
        return URL(string: u)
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

// ★★★ 옛 addCheckItem · editCheckItem (5.35) — 항목 하나를 한 화면에서 다 고친다: 이름 · 링크 · 담당자 · 목록 · 삭제
private struct ItemEdit: View {
    let c: J
    let isNew: Bool
    let lists: [J]
    var onClose: () -> Void
    @ObservedObject private var st = Store.shared
    @State private var label = ""
    @State private var url = ""
    @State private var who = ""
    @State private var lid = ""
    @State private var err: String? = nil
    private var canWho: Bool { !isNew && Perm.can(st.boat, "task", "write") && !Crew.rows(st.boat).isEmpty }
    private var canList: Bool { !isNew && lists.count > 1 }
    private func cycName(_ l: J) -> String {
        let c0: String = l.s("cycle") ?? "d"
        if c0 == "w" { return I18n.t("매주 초기화") }
        if c0 == "n" { return I18n.t("반복 안 함") }
        return I18n.t("매일 초기화")
    }
    private func save() {
        let l = label.trimmingCharacters(in: .whitespaces)
        if l.isEmpty { err = "점검 항목을 입력해 주세요"; return }
        let u = url.trimmingCharacters(in: .whitespaces)
        var o: J = c.with(["label": l, "url": u])
        // 옛 assignTask — 이 배의 구성원에게만 맡길 수 있다
        if canWho && who != (c.s("who") ?? "") {
            guard let a = Tasks.assign(st.boat, o, who) else { return }
            o = a
        }
        if canList && lists.contains(where: { $0.id == lid }) { o = o.with(["list": lid]) }
        Store.shared.put("checkt", o)
        onClose()
    }
    var body: some View {
        NavigationStack {
            Form {
                if isNew { Text(I18n.t("링크를 넣어 두면 항목에서 바로 열 수 있습니다")).font(.footnote).foregroundStyle(Sem.cur.muted) }
                Section(I18n.t("점검 항목")) {
                    TextField(I18n.t("예: 연료 잔량 확인"), text: $label).font(.system(size: 16))
                    if let err { Text(I18n.t(err)).font(.footnote).foregroundStyle(Sem.cur.red) }
                }
                Section(I18n.t("링크 (없으면 비워 두세요)")) {
                    TextField("https://", text: $url).font(.system(size: 16)).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                }
                if canWho {
                    Picker(I18n.t("담당자"), selection: $who) {
                        Text(I18n.t("없음")).tag("")
                        ForEach(Crew.rows(st.boat)) { m in Text(m.name).tag(m.uid) }
                    }
                }
                if canList {
                    Picker(I18n.t("목록"), selection: $lid) {
                        ForEach(lists) { l in Text((l.s("name") ?? "") + " · " + cycName(l)).tag(l.id) }
                    }
                }
                if !isNew { Button(I18n.t("항목 삭제"), role: .destructive) { Store.shared.deleteRec("checkt", "check", c); onClose() } }
            }
            .navigationTitle(I18n.t(isNew ? "점검 항목 추가" : "점검 항목 수정"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t(isNew ? "추가" : "저장")) { save() } }
            }
            .onAppear { label = c.s("label") ?? ""; url = c.s("url") ?? ""; who = c.s("who") ?? ""; lid = c.s("list") ?? "" }
        }
    }
}
