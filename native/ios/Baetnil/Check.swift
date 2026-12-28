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
        var out: [(String, String)] = lists.map { ($0.id, ($0.s("name") ?? "") + "\u{1F}" + String(Logic.ckItems(all.rows, $0.id).count)) }
        if !orph.isEmpty { out.append(("__orphan", I18n.t("미분류") + "\u{1F}" + String(orph.count))) }
        if !st.locked { out.append(("__add", I18n.t("+ 목록"))) }
        return out
    }

    var body: some View {
        let lists = Logic.ckLists(all.rows)
        let orph = orphans(lists)
        let isOrph = sel == "__orphan" && !orph.isEmpty
        let cur: J? = isOrph ? J(o: ["id": "__orphan", "name": I18n.t("미분류"), "cycle": "n"]) : (lists.first { $0.id == sel } ?? lists.first)
        VStack(spacing: 0) {
            // 옛 .ckchips — 목록마다 .ckchip(이름 + 개수 i) · 미분류 · [+ 목록](.ckchip.add, 점선)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(chips(lists, orph), id: \.0) { k, l in
                        Button { if k == "__add" { editList = J(o: ["id": Store.newId(), "typ": "list", "name": "", "cycle": "d"]) } else { pick(k) } } label: { ckChipLabel(l) }
                            .buttonStyle(CkChipStyle(on: k == (cur?.id ?? ""), add: k == "__add", look: st.theme))
                    }
                }.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 2)
            }
            if let cur {
                let its = (isOrph ? orph : Logic.ckItems(all.rows, cur.id)).sorted { $0.id < $1.id }
                listBody(cur, its, isOrph)
            } else {
                Text(I18n.t("목록이 없습니다.")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, st.theme)).padding(.top, 26)   // 옛 .mrnone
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
    // 옛 .ckchip 글 — 이름 뒤 개수는 <i>(11.5px · 흐리게 .55, 고른 칩은 .8 · 왼쪽 6)
    private func ckChipLabel(_ l: String) -> some View {
        let p = l.components(separatedBy: "\u{1F}")
        return HStack(spacing: 6) {
            Text(p[0])
            if p.count > 1 { Text(p[1]).font(.bt(size: 11.5, weight: .bold)).opacity(0.7) }
        }
    }
    @ViewBuilder private func listBody(_ cur: J, _ its: [J], _ isOrph: Bool) -> some View {
        let done = ck.done(cur.id, cur.s("cycle"))
        let look = st.theme
        let bd = OldColor.of(0xFFFFFF, 0.055, look)
        // 옛 .statrow — .stat(b 「n / 전체」 31px 250 · span 반복 9.5px .16em) + .ckman([목록 수정](.minib) [초기화](.mrbtn))
        HStack(spacing: 2) {
            VStack(spacing: 0) {
                Text("\(its.filter { done.contains($0.id) }.count) / \(its.count)").font(.bt(size: 31, weight: .light)).kerning(-0.03 * 31)
                    .foregroundStyle(OldColor.of(0xF1F7FC, look)).lineLimit(1).minimumScaleFactor(0.6)
                Text(I18n.t(CYCLES.first { $0.0 == cur.s("cycle") }?.1 ?? "매일 초기화")).font(.bt(size: 9.5, weight: .semibold)).kerning(0.16 * 9.5)
                    .foregroundStyle(OldColor.of(0x6B8298, look)).padding(.top, 7)
            }.frame(maxWidth: .infinity).padding(.horizontal, 4).padding(.top, 16).padding(.bottom, 15)
            if !st.locked && !isOrph { Button(I18n.t("목록 수정")) { editList = cur }.buttonStyle(MiniStyle()) }
            Button(I18n.t("초기화")) { ck.set(cur.id, cur.s("cycle"), []) }.buttonStyle(.mr)
        }
        .overlay(alignment: .top) { Rectangle().fill(bd).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(bd).frame(height: 1) }
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 6)
        ScrollView {
            VStack(spacing: 0) {
                if its.isEmpty {
                    Text(I18n.t(isOrph ? "미분류 항목이 없습니다." : "항목이 없습니다. 아래에서 추가해 주세요.")).font(.bt(size: 12.5)).lineSpacing(8)
                        .multilineTextAlignment(.center).foregroundStyle(OldColor.of(0x7C93A8, look))   // 옛 .mrnone
                        .frame(maxWidth: .infinity).padding(.top, 26).padding(.horizontal, 20)
                }
                ForEach(its) { c in row(cur, c, done) }
                // 옛 padding 12px 18px · [+ 항목 추가](.tab)
                if !st.locked && !isOrph {
                    HStack {
                        Button(I18n.t("+ 항목 추가")) { editItem = J(o: ["id": Store.newId(), "label": "", "url": "", "list": cur.id]) }
                            .buttonStyle(OldTab(on: false, look: look))
                        Spacer()
                    }.padding(.horizontal, 18).padding(.vertical, 12)
                }
            }
        }
    }
    // 옛 .ckrow — 바탕 rgba(9,24,39,.55) · 모서리 14 · margin 8 20 0 · padding 14 15 · 사이 12 · 고른 줄 흐리게 .5
    //   .ckbox 22 · 모서리 7 · 선 2px rgba(255,255,255,.22) — 고르면 var(--grn) 바탕에 var(--acd) ✓
    //   .cklbl 14px 450 var(--tx) — 고르면 가운데 줄 · var(--tm)
    private func row(_ cur: J, _ c: J, _ done: [String]) -> some View {
        let on = done.contains(c.id)
        let look = st.theme
        let grn = OldColor.of(0x5FB894, look)
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 7).fill(on ? grn : Color.clear)
                RoundedRectangle(cornerRadius: 7).strokeBorder(on ? grn : OldColor.of(0xFFFFFF, 0.22, look), lineWidth: 2)
                if on { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(OldColor.of(0x08131F, look)) }
            }.frame(width: 22, height: 22)
            Text(c.s("label") ?? "").font(.bt(size: 14)).strikethrough(on)
                .foregroundStyle(on ? OldColor.of(0x8AA0B4, look) : OldColor.of(0xD6E2EC, look))
                .frame(maxWidth: .infinity, alignment: .leading)
            // 옛 앱 renderCheck — 담당자가 있으면 이름 칩 (whochip)
            if let w = c.s("who"), !w.isEmpty { OChip(s: Tasks.ownerName(st.boat, w)) }
            // 옛 .ckacts — 링크를 넣어 둔 항목은 [바로가기](.mrbtn.cklink, 밖의 브라우저로 연다) · [수정](.minib)
            if let u = linkOf(c) { Button(I18n.t("바로가기")) { openURL(u) }.buttonStyle(.mr) }
            if !st.locked { Button(I18n.t("수정")) { editItem = c }.buttonStyle(MiniStyle()) }
        }
        .padding(.horizontal, 15).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 14).fill(OldColor.of(0x091827, 0.55, look)))
        .opacity(on ? 0.5 : 1)
        .padding(.horizontal, 20).padding(.top, 8)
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
            // 옛 #formBody — #formSub · .frow(칸 이름 위 · 어두운 칸)
            ScrollView { VStack(alignment: .leading, spacing: 0) {
                if isNew { FormSub(text: "출항 전, 입항 후처럼 상황별로 나눠 두면 찾기 쉽습니다") }
                FField(label: "목록 이름", v: $name, ph: "예: 출항 전 점검", err: err.map { I18n.t($0) } ?? "")
                // 옛 .fpick · .fopt — 셋을 다 보여 준다
                FoptPick(label: "반복", opts: CK_OPTS.map { ($0.0, I18n.t($0.1), I18n.t($0.2)) }, cur: cyc) { cyc = $0 }
            }.padding(.horizontal, 16).padding(.vertical, 12) }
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
            // 옛 #formBody — #formSub · .frow(칸 이름 위 · 어두운 칸)
            ScrollView { VStack(alignment: .leading, spacing: 0) {
                if isNew { FormSub(text: "링크를 넣어 두면 항목에서 바로 열 수 있습니다") }
                FField(label: "점검 항목", v: $label, ph: "예: 연료 잔량 확인", err: err.map { I18n.t($0) } ?? "")
                FField(label: "링크 (없으면 비워 두세요)", v: $url, ph: "https://", url: true)
                // 옛 editCheckItem 의 「담당자」 · 「목록」 pick 칸 — 6개 밑이면 .fopt 를 펼치고, 그 이상이면 접어 둔다
                if canWho {
                    FormPick(label: "담당자", opts: [GOpt(v: "", name: "없음", sub: "담당자 없음")] + Crew.rows(st.boat).map { GOpt(v: $0.uid, name: $0.name, sub: $0.rankName, tr: false) },
                             cur: who) { who = $0 }.padding(.bottom, 13)
                }
                if canList {
                    FormPick(label: "목록", opts: lists.map { GOpt(v: $0.id, name: $0.s("name") ?? "", sub: cycName($0), tr: false) }, cur: lid) { lid = $0 }
                }
            }.padding(.horizontal, 16).padding(.vertical, 12) }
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

// 옛 .ckchip — 바탕 var(--sf2) · 선 var(--bd) · 알약 · #C4C8CD 12.5px 700 · 안쪽 8×13 · 높이 40↑
//   .on — 바탕 · 선 var(--acd), 흰 글 · .add — 글 var(--tm), 점선
struct CkChipStyle: ButtonStyle {
    let on: Bool; let add: Bool; let look: String
    func makeBody(configuration c: Configuration) -> some View {
        let fill = on ? OldColor.of(0x08131F, look) : OldColor.of(0x132633, look)
        let line = on ? OldColor.of(0x08131F, look) : OldColor.of(0x1B2E3E, look)
        return c.label
            .font(.bt(size: 12.5, weight: .bold)).lineLimit(1)
            .foregroundStyle(on ? Color.white : add ? OldColor.of(0x8AA0B4, look) : OldColor.of(0xC4C8CD, look))
            .padding(.horizontal, 13).padding(.vertical, 8).frame(minHeight: 40)
            .background(Capsule().fill(fill))
            .overlay(Capsule().strokeBorder(line, style: StrokeStyle(lineWidth: 1, dash: add ? [4, 3] : [])))
            .opacity(c.isPressed ? 0.7 : 1)
    }
}
