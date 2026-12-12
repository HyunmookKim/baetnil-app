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
    @StateObject private var items = RecList()
    @StateObject private var lockers = RecList()
    @State private var q = ""
    @State private var sort = "name"
    @State private var open: String?
    @State private var edit: J?
    @State private var isNew = false
    @State private var view = "map"      // 옛 앱 적재표 기본 = 도면 (#viewToggle)

    var body: some View {
        let its = items.rows, lks = lockers.rows
        let lockerOf = Dictionary(lks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let alive = Set(its.map(\.id))
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                // 옛 앱 #viewToggle — 도면일 때 「목록」, 목록일 때 「도면」
                Button(I18n.t(view == "map" ? "목록" : "도면")) { view = view == "map" ? "list" : "map" }.buttonStyle(.bordered)
                Menu { ForEach(SORT_MODES, id: \.0) { k, v in Button(I18n.t(v)) { sort = k } } }
                    label: { Text(I18n.t(SORT_MODES.first { $0.0 == sort }!.1) + " ▾") }.buttonStyle(.bordered)
            }
            TextField(I18n.t("물품 검색 (이름 또는 비고로 위치 찾기)"), text: $q).textFieldStyle(.roundedBorder)
            if q.isEmpty && view == "map" {
                ScrollView { StowPlan(lockers: lks, items: its, locked: st.locked) }
            } else {
            List {
                if !q.isEmpty {
                    let hit = its.filter { ($0.s("name") ?? "").localizedCaseInsensitiveContains(q) || ($0.s("note") ?? "").localizedCaseInsensitiveContains(q) }
                    ForEach(sortItems(hit, sort)) { row($0, child: false, its, lockerOf) }
                } else if lks.isEmpty && its.isEmpty {
                    Text(I18n.t("아직 수납칸이 없습니다")).bold()
                    Text(I18n.t("이 배의 도면과 수납칸을 만들면 여기에 표시됩니다."))
                } else {
                    let zones = lks.compactMap { $0.s("zone") }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                    ForEach(zones, id: \.self) { z in
                        let locs = lks.filter { $0.s("zone") == z }
                        Section(I18n.t(z) + "  ·  " + I18n.t(locs.first?.b("deck2") == true ? "2층" : "1층")) {
                            ForEach(locs) { l in
                                HStack {
                                    Text("▸ " + I18n.t(l.s("label") ?? ""))
                                    Spacer()
                                    if !st.locked { Button("+ " + I18n.t("추가")) { addTo(l) }.buttonStyle(.borderless) }
                                }
                                let top = sortItems(its.filter { $0.s("lockerId") == l.id && $0.s("parentId") == nil }, sort)
                                if top.isEmpty { Text("—").foregroundStyle(.secondary) }
                                ForEach(top) { it in
                                    row(it, child: false, its, lockerOf)
                                    if it.b("box") { ForEach(sortItems(its.filter { $0.s("parentId") == it.id }, sort)) { row($0, child: true, its, lockerOf) } }
                                }
                            }
                        }
                    }
                    let stray = its.filter { x in
                        guard let l = x.s("lockerId"), lockerOf[l] != nil else { return true }
                        if let p = x.s("parentId"), !alive.contains(p) { return true }
                        return false
                    }
                    if !stray.isEmpty {
                        Section(I18n.t("미배치")) {
                            Text("▸ " + I18n.t("수납칸을 찾지 못한 물품"))
                            Text(I18n.t("기록은 그대로 있습니다. 도면에서 칸을 만든 뒤 [이동]으로 옮겨 주세요.")).font(.caption)
                            ForEach(sortItems(stray, sort)) { row($0, child: false, its, lockerOf) }
                        }
                    }
                    Text(I18n.tsub("전체 {a}개 물품 · {b}개 수납칸", ["a": its.count, "b": lks.count])).font(.caption)
                }
            }.listStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .onAppear { items.watch(st.boat?.id, "items"); lockers.watch(st.boat?.id, "lockers") }
        .onChange(of: st.cur) { _ in items.watch(st.boat?.id, "items"); lockers.watch(st.boat?.id, "lockers") }
        .sheet(item: $edit) { e in ItemEditView(e: e, all: its, isNew: isNew) { edit = nil } }
    }

    private func addTo(_ l: J) {
        isNew = true
        edit = J(o: ["id": Store.newNumId(), "lockerId": l.o["id"] ?? NSNull(), "locker": l.o["label"] ?? NSNull(), "zone": l.o["zone"] ?? NSNull(),
                     "name": "", "qty": "1", "unit": "", "note": "", "min": NSNull(), "gearId": "", "photos": [Any](), "box": false, "parentId": NSNull()])
    }

    private func path(_ it: J, _ its: [J], _ lockerOf: [String: J]) -> String {
        var p = lockerOf[it.s("lockerId") ?? ""].map { I18n.t($0.s("zone") ?? "") + " · " + I18n.t($0.s("label") ?? "") } ?? "?"
        if let pid = it.s("parentId"), let b = its.first(where: { $0.id == pid }) { p += " › 📦 " + (b.s("name") ?? "") }
        return p
    }

    @ViewBuilder private func row(_ it: J, child: Bool, _ its: [J], _ lockerOf: [String: J]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading) {
                    Text((it.b("box") ? "📦 " : "") + ((it.s("name") ?? "").isEmpty ? I18n.t("(이름 없음)") : it.s("name")!)).lineLimit(2)
                    if let n = it.s("note"), !n.isEmpty { Text(n).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if !st.locked { Button("−") { step(it, -1) }.buttonStyle(.borderless) }
                Text((it.s("qty") ?? "") + (it.s("unit") ?? ""))
                if !st.locked { Button("+") { step(it, 1) }.buttonStyle(.borderless) }
            }
            if open == it.id {
                Text(path(it, its, lockerOf)).font(.caption)
                if !st.locked { Button(I18n.t("수정")) { isNew = false; edit = it }.buttonStyle(.borderless) }
            }
        }
        .padding(.leading, child ? 20 : 0)
        .contentShape(Rectangle())
        .onTapGesture { open = open == it.id ? nil : it.id }
    }

    private func step(_ it: J, _ d: Double) { qtyStep(it, d) }
}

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
                    if photos.isEmpty { Text(I18n.t("사진 없음")).font(.caption).foregroundStyle(OldColor.of(0x2A4A6A, Store.shared.theme)) }
                    else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 52), alignment: .leading)], alignment: .leading, spacing: 10) {
                            ForEach(Array(photos.enumerated()), id: \.offset) { i, p in
                                Thumb(src: p, size: 42, onOpen: { view = ViewAt(id: i) }, onDel: { if photos.indices.contains(i) { photos.remove(at: i) } })
                            }
                        }
                    }
                }
                if e.s("parentId") == nil { Toggle(I18n.t("상자"), isOn: $box) }
                if let err { Text(err).foregroundStyle(.red) }
                if !isNew { Button(I18n.t("삭제"), role: .destructive) { Store.shared.deleteItems([e.id], all: all); onClose() } }
            }
            .navigationTitle(I18n.t(isNew ? "물품 추가" : "수정"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("저장"), action: save) }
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
