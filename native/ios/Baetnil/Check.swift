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

    // 옛 ckCurId · selectCheckList — 고른 목록은 배마다 기기에 기억한다 (bt_cklist_<배>)
    private var selKey: String { "bt_cklist_" + (st.boat?.id ?? "x") }
    private func pick(_ k: String) { sel = k; UserDefaults.standard.set(k, forKey: selKey) }
    // ★ 옛 ckOrphans — 갈 곳을 잃은 항목. 지우지 않고 「미분류」 로 보여 준다 (list 가 아예 없는 것도)
    private func orphans(_ lists: [J]) -> [J] {
        let ids = Set(lists.map { $0.id })
        return all.rows.filter { $0.s("typ") != "list" && !ids.contains($0.s("list") ?? "") }
    }
    private func chips(_ lists: [J], _ orph: [J]) -> [(String, String)] {
        var out: [(String, String)] = lists.map { ($0.id, ($0.s("name") ?? "") + "  " + String(Logic.ckItems(all.rows, $0.id).count)) }
        if !orph.isEmpty { out.append(("__orphan", I18n.t("미분류") + "  " + String(orph.count))) }
        if !st.locked { out.append(("__add", "+ 목록")) }
        return out
    }

    var body: some View {
        let lists = Logic.ckLists(all.rows)
        let orph = orphans(lists)
        let isOrph = sel == "__orphan" && !orph.isEmpty
        let cur: J? = isOrph ? J(o: ["id": "__orphan", "name": I18n.t("미분류"), "cycle": "n"]) : (lists.first { $0.id == sel } ?? lists.first)
        VStack(spacing: 0) {
            Chips(list: chips(lists, orph), sel: cur?.id ?? "") { k in
                if k == "__add" { editList = J(o: ["id": Store.newId(), "typ": "list", "name": "", "cycle": "d"]) } else { pick(k) }
            }
            if let cur {
                let its = (isOrph ? orph : Logic.ckItems(all.rows, cur.id)).sorted { $0.id < $1.id }
                listBody(cur, its, isOrph)
            } else {
                Text(I18n.t("목록이 없습니다.")).foregroundStyle(Sem.cur.muted).padding(24)
                Spacer()
            }
        }
        .onAppear { all.watch(st.boat?.id, "checkt"); sel = UserDefaults.standard.string(forKey: selKey); st.ensureCheckLists() }   // 옛 renderCheck — if(ensureCheckLists()) sysSave()
        .onChange(of: st.cur) { _ in all.watch(st.boat?.id, "checkt"); sel = UserDefaults.standard.string(forKey: selKey) }
        .sheet(item: $editList) { l in
            ListEdit(l: l, all: all.rows, lists: Logic.ckLists(all.rows), isNew: !all.rows.contains { $0.id == l.id }) { saved in
                editList = nil; if let saved { pick(saved) }
            }
        }
        .sheet(item: $editItem) { c in ItemEdit(c: c, isNew: !all.rows.contains { $0.id == c.id }, lists: Logic.ckLists(all.rows)) { editItem = nil } }
    }
    @ViewBuilder private func listBody(_ cur: J, _ its: [J], _ isOrph: Bool) -> some View {
        let done = ck.done(cur.id, cur.s("cycle"))
        HStack {
            VStack {
                Text("\(its.filter { done.contains($0.id) }.count) / \(its.count)").font(.bt(size: 36, weight: .light))
                Text(I18n.t(CYCLES.first { $0.0 == cur.s("cycle") }?.1 ?? "매일 초기화")).font(.caption)
            }.frame(maxWidth: .infinity)
            if !st.locked && !isOrph { Button(I18n.t("목록 수정")) { editList = cur }.buttonStyle(.mr) }
            Button(I18n.t("초기화")) { ck.set(cur.id, cur.s("cycle"), []) }.buttonStyle(.mr)
        }.padding(16)
        List {
            if its.isEmpty {
                Text(I18n.t(isOrph ? "미분류 항목이 없습니다." : "항목이 없습니다. 아래에서 추가해 주세요.")).foregroundStyle(Sem.cur.muted)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            ForEach(its) { c in row(cur, c, done) }
            if !st.locked && !isOrph { Button(I18n.t("+ 항목 추가")) { editItem = J(o: ["id": Store.newId(), "label": "", "url": "", "list": cur.id]) } }
        }.listStyle(.plain)
    }
    private func row(_ cur: J, _ c: J, _ done: [String]) -> some View {
        let on = done.contains(c.id)
        return HStack {
            Image(systemName: on ? "checkmark.square.fill" : "square")
            Text(c.s("label") ?? "")
            // 옛 앱 renderCheck — 담당자가 있으면 이름 칩 (whochip)
            if let w = c.s("who"), !w.isEmpty { OChip(s: Tasks.ownerName(st.boat, w)) }
            Spacer()
            // 옛 .cklink — 링크를 넣어 둔 항목은 「바로가기」 (밖의 브라우저로 연다)
            if let u = linkOf(c) { Button(I18n.t("바로가기")) { openURL(u) }.buttonStyle(.mr) }
            if !st.locked { Button(I18n.t("수정")) { editItem = c }.buttonStyle(.mr) }
        }
        .contentShape(Rectangle())
        .onTapGesture { ck.set(cur.id, cur.s("cycle"), on ? done.filter { $0 != c.id } : done + [c.id]) }
    }
    private func linkOf(_ c: J) -> URL? {
        guard let u = c.s("url"), u.hasPrefix("http://") || u.hasPrefix("https://") else { return nil }
        return URL(string: u)
    }
}

// ★ 옛 addCheckList · renameCheckList · delCheckList — 「새 체크리스트」 / 「체크리스트 수정」: 이름 · 반복 · 목록 삭제
private let CK_OPTS: [(String, String, String)] = [("d", "매일", "매일 0시에 체크가 초기화됩니다"), ("w", "매주", "매주 월요일 0시에 체크가 초기화됩니다"),
                                                ("n", "반복 안 함", "[초기화]를 누를 때까지 체크가 유지됩니다")]

private struct ListEdit: View {
    let l: J; let all: [J]; let lists: [J]; let isNew: Bool
    var onClose: (String?) -> Void
    @State private var name = ""
    @State private var cyc = "d"
    @State private var err: String? = nil
    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { err = "목록 이름을 넣어 주세요"; return }
        Store.shared.put("checkt", l.with(["name": n, "cycle": cyc]))
        onClose(l.id)
    }
    private func del() {
        Task { @MainActor in
            if lists.count < 2 { Say.tell(I18n.t("마지막 남은 목록은 삭제할 수 없습니다.")); return }
            let its = Logic.ckItems(all, l.id)
            let q = I18n.tsub("\"{name}\" 목록을 항목 {n}개와 함께 휴지통으로 옮길까요?", ["name": l.s("name") ?? "", "n": its.count])
            if !(await Say.ask(q, ok: I18n.t("휴지통으로"))) { return }
            Store.shared.deleteRec("checkt", "check", l)
            for x in its { Store.shared.deleteRec("checkt", "check", x) }
            onClose(nil)
        }
    }
    private func opt(_ o: (String, String, String)) -> some View {
        Button { cyc = o.0 } label: {
            HStack {
                Image(systemName: cyc == o.0 ? "largecircle.fill.circle" : "circle")
                VStack(alignment: .leading, spacing: 2) {
                    Text(I18n.t(o.1)).font(.bt(size: 16))
                    Text(I18n.t(o.2)).font(.footnote).foregroundStyle(Sem.cur.muted)
                }
            }
        }.buttonStyle(.plain)
    }
    var body: some View {
        NavigationStack {
            Form {
                if isNew { Text(I18n.t("출항 전, 입항 후처럼 상황별로 나눠 두면 찾기 쉽습니다")).font(.footnote).foregroundStyle(Sem.cur.muted) }
                Section(I18n.t("목록 이름")) {
                    TextField(I18n.t("예: 출항 전 점검"), text: $name).font(.bt(size: 16))
                    if let err { Text(I18n.t(err)).font(.footnote).foregroundStyle(Sem.cur.red) }
                }
                // 옛 .fpick · .fopt — 셋을 다 보여 준다
                Section(I18n.t("반복")) { FoptPick(opts: CK_OPTS.map { ($0.0, I18n.t($0.1), I18n.t($0.2)) }, cur: cyc) { cyc = $0 } }
            }
            .scrollContentBackground(.hidden)      // 옛 판 바탕(#071522)이 보이게
            .navigationTitle(I18n.t(isNew ? "새 체크리스트" : "체크리스트 수정"))
            // 옛 addCheckList · editCheckList openForm — 맨 아래 [목록 삭제](고칠 때) [취소] [만들기/저장]
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FormFoot(okText: isNew ? "만들기" : "저장", onOk: { save() }, onCancel: { onClose(nil) },
                         delText: isNew ? nil : "목록 삭제", onDel: isNew ? nil : { del() })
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
    // 옛 delCheckItem — 휴지통으로 옮길지 묻는다
    private func del() {
        Task { @MainActor in
            let q = I18n.tsub("\"{name}\" 항목을 휴지통으로 옮길까요?", ["name": c.s("label") ?? ""])
            if await Say.ask(q, ok: I18n.t("휴지통으로")) { Store.shared.deleteRec("checkt", "check", c); onClose() }
        }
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
                    TextField(I18n.t("예: 연료 잔량 확인"), text: $label).font(.bt(size: 16))
                    if let err { Text(I18n.t(err)).font(.footnote).foregroundStyle(Sem.cur.red) }
                }
                Section(I18n.t("링크 (없으면 비워 두세요)")) {
                    TextField("https://", text: $url).font(.bt(size: 16)).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                }
                // 옛 editCheckItem 의 「담당자」 · 「목록」 pick 칸 — 6개 밑이면 .fopt 를 펼치고, 그 이상이면 접어 둔다
                if canWho {
                    FormPick(label: "담당자", opts: [GOpt(v: "", name: "없음", sub: "담당자 없음")] + Crew.rows(st.boat).map { GOpt(v: $0.uid, name: $0.name, sub: $0.rankName, tr: false) },
                             cur: who) { who = $0 }.listRowBackground(Color.clear)
                }
                if canList {
                    FormPick(label: "목록", opts: lists.map { GOpt(v: $0.id, name: $0.s("name") ?? "", sub: cycName($0), tr: false) }, cur: lid) { lid = $0 }
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)      // 옛 판 바탕(#071522)이 보이게
            .navigationTitle(I18n.t(isNew ? "점검 항목 추가" : "점검 항목 수정"))
            // 옛 addCheckItem · editCheckItem openForm — 맨 아래 [항목 삭제](고칠 때) [취소] [추가/저장]
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FormFoot(okText: isNew ? "추가" : "저장", onOk: { save() }, onCancel: onClose,
                         delText: isNew ? nil : "항목 삭제", onDel: isNew ? nil : { del() })
            }
            .onAppear { label = c.s("label") ?? ""; url = c.s("url") ?? ""; who = c.s("who") ?? ""; lid = c.s("list") ?? "" }
        }
    }
}
