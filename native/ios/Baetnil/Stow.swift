import SwiftUI

// ★ 적재표 「목록」 — 옛 앱 renderList 와 같다(안드로이드 Stow.kt 와 같다).
private let SORT_MODES = [("name","가나다순"),("added","추가순"),("photo","사진순"),("box","상자순"),("qty","수량순")]

func sortItems(_ l: [J], _ mode: String) -> [J] {
    let byName: (J, J) -> Bool = { ($0.s("name") ?? "").compare($1.s("name") ?? "", locale: Locale(identifier: "ko")) == .orderedAscending }
    switch mode {
    case "added": return l.sorted { ($0.n("id") ?? 0) > ($1.n("id") ?? 0) }
    case "photo": return l.sorted { a, b in let x = !a.arr("photos").isEmpty, y = !b.arr("photos").isEmpty; return x != y ? x : byName(a, b) }
    case "qty": return l.sorted { a, b in let x = Double(a.s("qty") ?? "") ?? -1, y = Double(b.s("qty") ?? "") ?? -1; return x != y ? x > y : byName(a, b) }
    default: return l.sorted { a, b in a.b("box") != b.b("box") ? a.b("box") : byName(a, b) }
    }
}

// 옛 앱 qtyStep — 숫자가 아닌 수량은 그대로, 0 아래로 안 감, 글자로 저장 (목록 · 도면 칸 창이 같이 쓴다)
@MainActor func qtyStep(_ it: J, _ d: Double) {
    guard let n = Double(it.s("qty") ?? "") else { return }
    let v = max(0, n + d)
    Store.shared.put("items", it.with(["qty": v == v.rounded() ? String(Int64(v)) : String(v)]))
}

struct StowView: View {
    @ObservedObject private var st = Store.shared
    @ObservedObject private var mv = StowMv.shared
    @StateObject private var items = RecList()
    @StateObject private var lockers = RecList()
    @StateObject private var lkShapes = RecList()      // 칸 그리기 되돌리기에 도형도 함께 담는다
    @ObservedObject private var lkOn = LkEdit.shared
    @State private var q = ""
    @State private var srShow = false     // 옛 sRes.style.display — 결과를 누르면 닫히고, 글을 고치면 다시 뜬다
    @State private var edit: J?
    @State private var isNew = false

    private func watch() {
        items.watch(st.boat?.id, "items"); lockers.watch(st.boat?.id, "lockers"); lkShapes.watch(st.boat?.id, "shapes"); mv.maint.watch(st.boat?.id, "maint")
    }

    // 옛 #lkEditTab — 「칸 그리기」 ↔ 「그리기 완료」. 그리기를 켜면 옮기기 고르기는 그만둔다
    private func lkTab() -> some View {
        let on = lkOn.on
        // 옛 .tab.edt #lkEditTab — 켜면 #lkEditTab.on 바탕 #2a5a8a · 글 #dff2ff (.tab.on 보다 앞선다). 한 번 끄면 글이 「도면 그리기」
        return Button(I18n.t(on ? "그리기 완료" : lkOn.wasOn ? "도면 그리기" : "칸 그리기")) {
            if !on { mv.cancel() } else { LkEdit.shared.clear(); LkEdit.shared.wasOn = true }
            LkEdit.shared.on = !on; LkEdit.shared.toolHint = false
        }.buttonStyle(OldTab(on: on, look: st.theme, onBg: 0x2A5A8A, onA: 1, onFg: 0xDFF2FF))
    }

    var body: some View {
        let its = items.rows, lks = lockers.rows
        let lockerOf = Dictionary(lks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let alive = Set(its.map(\.id))
        // 옛 앱 view — 처음은 「도면」. 단추 글은 갈 곳(도면이면 「목록」, 목록이면 「도면」). 옮기기 · 도면 보기가 같은 것을 바꾼다
        let view = mv.view
        VStack(alignment: .leading, spacing: 8) {
            // 옛 #stowTools — 한 줄(사이 8 · 줄바꿈 없이 옆으로 밀림) [목록/도면](.tab) [가나다순 ▾](.tab) [선택](.tab.edt) [칸 그리기](.tab.edt)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button(I18n.t(view == "map" ? "목록" : "도면")) {
                        // 옛 toggleView — 목록으로 가면 도면이 없으니 고르기도 그만두고 칸 차림도 닫는다
                        if view == "map" { mv.cancel(); mv.open = nil; mv.inBox = nil }
                        mv.view = view == "map" ? "list" : "map"
                    }.buttonStyle(OldTab(on: false, look: st.theme))
                    Menu { ForEach(SORT_MODES, id: \.0) { k, v in Button(I18n.t(v)) { mv.sort = k } } }
                        label: { Text(I18n.t(SORT_MODES.first { $0.0 == mv.sort }!.1) + " ▾") }.buttonStyle(OldTab(on: false, look: st.theme))
                    // 옛 #pickTab · #lkEditTab — 편집 중일 때만 (.edt)
                    if !st.locked { Button(I18n.t("선택")) { mv.pickStart(nil) }.buttonStyle(OldTab(on: false, look: st.theme)) }
                    if !st.locked && view == "map" { lkTab() }
                }
            }
            if lkOn.on && !st.locked && view == "map" { LkToolsView(lockers: lks, shapes: lkShapes.rows.filter { !$0.b("gone") }) }
            TextField(I18n.t("물품 검색 (이름 또는 비고로 위치 찾기)"), text: $q).textFieldStyle(.oldBox)
                .onChange(of: q) { _ in srShow = true }
                .overlay(alignment: .top) {
                    if srShow && !q.trimmingCharacters(in: .whitespaces).isEmpty {
                        SearchResults(q: q, items: its, lockers: lks) { it in
                            srShow = false
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                            mv.goToItem(it, its)
                        }
                        .alignmentGuide(.top) { d in -46 }
                    }
                }
                .zIndex(40)
            if view == "map" {
                ScrollView { StowPlan(lockers: lks, items: its, locked: st.locked) }
            } else if lks.isEmpty {
                // 옛 renderList — .emptybox (바탕 .05 · 점선 .14 · 모서리 12 · 안쪽 22×16 · b 15px var(--th) · div 12.5px var(--tx))
                VStack(spacing: 0) {
                    Text(I18n.t("아직 수납칸이 없습니다")).font(.bt(size: 15, weight: .bold)).foregroundStyle(OldColor.of(0xF1F7FC, st.theme)).padding(.bottom, 10)
                    Text(I18n.t("이 배의 도면과 수납칸을 만들면 여기에 표시됩니다.")).font(.bt(size: 12.5)).lineSpacing(10).foregroundStyle(OldColor.of(0xD6E2EC, st.theme))
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 22).frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 12).fill(OldColor.of(0xFFFFFF, 0.05, st.theme)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(OldColor.of(0xFFFFFF, 0.14, st.theme), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .padding(.vertical, 6)
                Spacer()
            } else {
            List {
                let zones = lks.compactMap { $0.s("zone") }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                ForEach(zones, id: \.self) { z in
                    let locs = lks.filter { $0.s("zone") == z }
                    Section {
                        ForEach(locs) { l in
                            // 옛 .lkh — 12px, .lbl #8ac0e8 (벽 칸 .w #d8b878), 단추 바탕 없음 #93AABD 12px
                            HStack {
                                Text("▸ " + I18n.t(l.s("label") ?? "")).font(.bt(size: 12)).foregroundStyle(OldColor.of(l.b("wall") ? 0xD8B878 : 0x8AC0E8, st.theme))
                                Spacer()
                                // 옛 renderList [+ 추가] — 도면으로 가서 그 칸을 연다
                                Button { mv.inBox = nil; mv.open = l.id; mv.view = "map" } label: {
                                    Text("+ " + I18n.t("추가")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x93AABD, st.theme))
                                }.buttonStyle(.borderless)
                            }
                            let top = sortItems(its.filter { $0.s("lockerId") == l.id && $0.s("parentId") == nil }, mv.sort)
                            if top.isEmpty { Text("—").font(.bt(size: 12)).foregroundStyle(OldColor.of(0x93AABD, st.theme)).frame(maxWidth: .infinity) }
                            ForEach(top) { it in
                                ListRow(it: it, child: false, locked: st.locked, items: its) { goEdit(it, lks) }
                                if it.b("box") { ForEach(sortItems(its.filter { $0.s("parentId") == it.id }, mv.sort)) { c in
                                    ListRow(it: c, child: true, locked: st.locked, items: its) { goEdit(c, lks) }
                                } }
                            }
                        }
                    } header: { ZoneHead(name: I18n.t(z), fl: I18n.t(locs.first?.b("deck2") == true ? "2층" : "1층"), look: st.theme) }
                }
                // ★ 4.135 — 부모 상자가 없어진 아이도 여기서는 윗줄로 본다. 안 그러면 또 사라진다
                let stray = its.filter { x in guard let l = x.s("lockerId") else { return true }; return lockerOf[l] == nil }
                let strayTop = stray.filter { x in guard let p = x.s("parentId") else { return true }; return !alive.contains(p) }
                if !strayTop.isEmpty {
                    Section {
                        Text("▸ " + I18n.t("수납칸을 찾지 못한 물품")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AC0E8, st.theme))
                        Text(I18n.t("기록은 그대로 있습니다. 도면에서 칸을 만든 뒤 [이동]으로 옮겨 주세요.")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x93AABD, st.theme))
                        ForEach(sortItems(strayTop, mv.sort)) { it in
                            ListRow(it: it, child: false, locked: st.locked, items: its) { goEdit(it, lks) }
                            if it.b("box") { ForEach(sortItems(its.filter { $0.s("parentId") == it.id }, mv.sort)) { c in
                                ListRow(it: c, child: true, locked: st.locked, items: its) { goEdit(c, lks) }
                            } }
                        }
                    } header: { ZoneHead(name: I18n.t("미배치"), fl: I18n.tsub("{n}개", ["n": strayTop.count]), look: st.theme) }
                }
                Text(I18n.tsub("전체 {a}개 물품 · {b}개 수납칸", ["a": its.count, "b": lks.count])).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x93AABD, st.theme))   // 옛 .pf 11px #93AABD
            }.listStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .onAppear { watch() }
        .onChange(of: st.cur) { _ in watch() }
        // ★ 칸을 못 찾은 물품 고치기 — 옛 startEdit 은 그 물품 카드 안에 .pform(옛 #panel 칸)을 연다. 같은 칸(PForm incard)을 띄운다
        .sheet(item: $edit) { e in
            NavigationStack {
                ScrollView { PForm(e: e, all: its, isNew: isNew, incard: true) { edit = nil }.padding(16) }
                    .navigationTitle(I18n.t("물품 수정 (아래에서 사진 추가 가능)")).navigationBarTitleDisplayMode(.inline)
            }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
        // 옛 #panel 은 도면 · 목록 어디서나 뜬다 — 목록 화면에서 연 칸 창 (도면 화면은 StowPlan 이 띄운다)
        // 옛 #panel 은 창이 아니라 화면(screenPush) — 도면 화면과 같이 화면으로 띄운다
        .fullScreenCover(isPresented: Binding(get: { mv.view != "map" && mv.open != nil && lks.contains { $0.id == mv.open } },
                                    set: { if !$0 { mv.open = nil; mv.inBox = nil } })) {
            if let l = lks.first(where: { $0.id == mv.open }) {
                LockerScreen(l: l, items: its, lockers: lks, locked: st.locked, inBox: mv.inBox) { mv.open = nil; mv.inBox = nil }
                    .modifier(LookRoot(theme: st.theme, size: Store.shared.size))
            }
        }
    }
    // 옛 startEdit — 칸이 있는 물품은 그 칸 창을 열어 카드 안에서 고친다. 칸을 못 찾은(미배치) 물품만 작은 창으로 고친다
    private func goEdit(_ it: J, _ lks: [J]) {
        if lks.contains(where: { $0.id == it.s("lockerId") }) { mv.startEdit(it) } else { isNew = false; edit = it }
    }
}

// 옛 rowHTML — 목록 한 줄: 📷 · 이름(└ 상자 속 · 📦 상자) · ×수량(최소 밑이면 빨강·노랑) · 비고 · [이동][수정][✕]
//   잠그면 [이동][수정][✕] 는 감춘다 (body.locked .pm .pe .pd)
private struct ListRow: View {
    let it: J, child: Bool, locked: Bool, items: [J]
    let onEdit: () -> Void
    @State private var view: ViewAt? = nil
    var body: some View {
        let look = Store.shared.theme
        let photos = Photos.strs(it.o["photos"])
        let low = Logic.stockLow([it]).first
        let name = (it.s("name") ?? "").trimmingCharacters(in: .whitespaces).isEmpty ? I18n.t("(이름 없음)") : it.s("name")!
        HStack(spacing: 4) {
            if !photos.isEmpty {
                Button("📷" + (photos.count > 1 ? "\(photos.count)" : "")) { view = ViewAt(id: 0) }.buttonStyle(.borderless)
            }
            Text((child ? "└ " : "") + (it.b("box") ? "📦 " : "") + name).lineLimit(2)
                .foregroundStyle(it.b("box") ? OldColor.of(0xE8C890, look) : child ? OldColor.of(0xA8C0D8, look) : OldColor.of(0xC0D8F0, look))
            Text("×" + (it.s("qty") ?? "") + (it.s("unit") ?? "")).foregroundStyle(OldColor.of(0x7AEFAA, look)).padding(.horizontal, 4)
            if let low {
                Text(low.have == 0 ? I18n.t("없음") : I18n.tsub("최소 {n}", ["n": fmtN(low.need) + (it.s("unit") ?? "")]))
                    .bold().foregroundStyle(OldColor.of(low.have == 0 ? 0xF05B52 : 0xE8B33C, look))
            }
            if let n = it.s("note"), !n.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(n).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x7A98B0, look)).lineLimit(2)
            }
            Spacer(minLength: 2)
            if !locked {
                Button(I18n.t("이동")) { StowMv.shared.listMove(it) }.font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7FD1AC, look)).buttonStyle(.borderless)
                Button(I18n.t("수정"), action: onEdit).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x9CC6E8, look)).buttonStyle(.borderless)
                // 옛 deleteItem — 묻지 않고 휴지통으로 (휴지통에서 되살린다)
                Button("✕") { Store.shared.deleteItems([it.id], all: items) }.font(.bt(size: 12)).foregroundStyle(OldColor.of(0xDD8078, look)).buttonStyle(.borderless)
            }
        }
        .padding(.leading, child ? 18 : 0)
        .fullScreenCover(item: $view) { v in PhotoViewer(list: photos, start: v.id) { view = nil } }
    }
}
private func fmtN(_ d: Double) -> String { d == d.rounded() ? String(Int64(d)) : String(d) }

struct ItemEditView: View {
    let e: J; let all: [J]; let isNew: Bool; var onClose: () -> Void
    @State private var name = ""
    @State private var qty = "1"
    @State private var unit = ""
    @State private var min = ""
    @State private var note = ""
    @State private var box = false
    @State private var err: String?
    // ★ 사진 — 옛 앱 formPhotos: 고르면 줄여서(resizePhoto) 칸에 둔다. 창고에는 [저장] 때 보낸다 (옛 addItem → storePhotos)
    @State private var photos: [String] = []
    @State private var view: ViewAt?
    @State private var loaded = false
    var body: some View {
        NavigationStack {
            Form {
                TextField(I18n.t("물품명"), text: $name)
                HStack { TextField(I18n.t("수량"), text: $qty); TextField(I18n.t("단위"), text: $unit) }
                TextField(I18n.t("최소 수량"), text: $min).keyboardType(.numberPad)
                TextField(I18n.t("비고"), text: $note)
                VStack(alignment: .leading, spacing: 8) {
                    PickBtns { files in resizeEach(files) { u in photos.append(u) } }
                    if photos.isEmpty { Text(I18n.t("사진 없음")).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x2A4A6A, Store.shared.theme)) }   // 옛 span 11px #2a4a6a
                    else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 52), alignment: .leading)], alignment: .leading, spacing: 10) {
                            ForEach(Array(photos.enumerated()), id: \.offset) { i, p in
                                Thumb(src: p, size: 42, onOpen: { view = ViewAt(id: i) }, onDel: { if photos.indices.contains(i) { photos.remove(at: i) } })
                            }
                        }
                    }
                }
                if e.s("parentId") == nil { Toggle(I18n.t("📦 상자/공구함 (안에 물품 추가 가능)"), isOn: $box) }     // 옛 #boxChkWrap
                if let err { Text(err).foregroundStyle(.red) }
                if !isNew { Button(I18n.t("삭제"), role: .destructive) { Store.shared.deleteItems([e.id], all: all); onClose() } }
            }
            .scrollContentBackground(.hidden)      // 옛 판 바탕(#071522)이 보이게
            .navigationTitle(I18n.t(isNew ? "물품 추가" : "물품 수정 (아래에서 사진 추가 가능)"))   // 옛 startEdit · formTitle
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t(isNew ? "+ 추가" : "수정 완료"), action: save) }
            }
            .onAppear {
                // 사진기·사진 보기 화면이 닫힐 때 다시 불려도 고치던 것을 되돌리지 않는다
                guard !loaded else { return }; loaded = true
                name = e.s("name") ?? ""; qty = e.s("qty") ?? "1"; unit = e.s("unit") ?? ""; min = e.s("min") ?? ""; note = e.s("note") ?? ""; box = e.b("box")
                photos = Photos.strs(e.o["photos"])
            }
            .fullScreenCover(item: $view) { v in PhotoViewer(list: photos, start: v.id) { view = nil } }
        }
    }
    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces); if n.isEmpty { return }
        let inBox = e.s("parentId") != nil
        if !isNew && e.b("box") && !box && all.contains(where: { $0.s("parentId") == e.id }) {
            err = I18n.t("안에 물품이 들어 있는 상자는 일반 물품으로 바꿀 수 없습니다. 내부 물품을 먼저 옮겨 주세요."); return
        }
        let mt = min.trimmingCharacters(in: .whitespaces)
        var m: Any = NSNull()
        if !mt.isEmpty { let d = Swift.max(0, Double(mt) ?? 0); m = d == d.rounded() ? (Int64(d) as Any) : (d as Any) }
        let q = qty.trimmingCharacters(in: .whitespaces)
        let rec = e.with(["name": n, "qty": q.isEmpty ? "1" : q, "unit": unit.trimmingCharacters(in: .whitespaces),
                           "min": m, "note": note.trimmingCharacters(in: .whitespaces), "box": !inBox && box])
        // ★ 화면은 먼저 닫는다 — 사진 올라가는 동안 손이 묶이면 다음 물품을 못 넣는다 (옛 addItem)
        let my = photos
        Task {
            let st = await Task.detached { await Photos.store(my) }.value
            if !st.ok { Say.tell(Photos.shortMsg(st.dropped, "한 물품"), big: true) }
            Store.shared.put("items", rec.with(["photos": st.photos]))
        }
        onClose()
    }
}

/// 옛 .zh — 12px 700 #6aa8cc · 글자 사이 1px · 아래 선 #1e3a5a · 아래 5, .fl 10px #93AABD (안드로이드 ZoneHead 와 같다)
private struct ZoneHead: View {
    let name: String; let fl: String; let look: String
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(name).font(.bt(size: 12, weight: .bold)).tracking(1).foregroundStyle(OldColor.of(0x6AA8CC, look))
                Spacer()
                Text(fl).font(.bt(size: 10)).foregroundStyle(OldColor.of(0x93AABD, look))
            }.padding(.bottom, 5)
            Rectangle().fill(OldColor.of(0x1E3A5A, look)).frame(height: 1)
        }.textCase(nil)
    }
}
