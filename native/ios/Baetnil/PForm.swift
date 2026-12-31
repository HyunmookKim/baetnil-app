import SwiftUI

// ★★★ 옛 #panel .pform — 칸 물품 창의 물품 칸. 한 벌뿐이고 쓰는 자리로 옮겨 다닌다 (옛 pformPlace).
//   · 아무것도 안 고치는 중 → 목록 맨 위 제자리 (새 물품 추가, 머리글 「물품 추가」 · [+ 추가])
//   · 무엇을 고치는 중     → 그 물품 카드 안 (.incard — 머리글 없음 · 위 2 아래 6 · 아래 선 없음, [수정 완료] [취소])
//   body.locked .pform{display:none} — 잠금 때는 부르지 않는다. 안드로이드 PForm.kt 와 같다.
//   #panel input[type=text]{bg rgba(255,255,255,.05);border .08;radius 11;color var(--tx);padding 11×12}
//   .row .q{3.6em+26} .u{2.6em+44} .m{6em+26} .n{flex 1 1 8em} · .pbtn · .chk(var(--tm) 12.5px)
//   #panel .bp{bg var(--acs);radius 12;color var(--ac);padding 12 0;14px 550;flex 1} · #panel .bs{bg .06;radius 12;color var(--tm)}
//   글자 칸은 16px (확대 막기 — 사장님 규칙).
private let UNITS = ["개", "통", "벌", "짝", "켤레", "장", "묶음", "세트", "L", "mL", "m", "롤", "병", "권"]

struct PForm: View {
    let e: J; let all: [J]; let isNew: Bool; let incard: Bool
    var onDone: () -> Void
    @ObservedObject private var store = Store.shared
    @ObservedObject private var gh = GearHub.shared
    @State private var name = ""
    @State private var qty = "1"
    @State private var unit = ""
    @State private var min = ""
    @State private var note = ""
    @State private var box = false
    @State private var gearId = ""
    @State private var photos: [String] = []
    @State private var view: ViewAt?
    @State private var loadedFor: String? = nil
    @FocusState private var unitFocus: Bool

    var body: some View {
        let look = store.theme
        let tm = OldColor.of(0x8AA0B4, look)
        let inBox = e.s("parentId") != nil
        let hasKids = all.contains { $0.s("parentId") == e.id }
        let gears = gearsSorted()
        VStack(alignment: .leading, spacing: 0) {
            if !incard {
                Text(I18n.t("물품 추가")).font(.bt(size: 10.5, weight: .semibold)).tracking(1.26)
                    .foregroundStyle(OldColor.of(0x9DB3C6, look)).padding(.bottom, 10)   // 옛 마지막 #panel .pform .t #9DB3C6
            }
            pin(I18n.t("물품명"), $name)
            HStack(spacing: 6) {
                pin(I18n.t("수량"), $qty).frame(width: 16 * 3.6 + 26)
                pin(I18n.t("단위"), $unit).focused($unitFocus).frame(width: 16 * 2.6 + 44)
                pin(I18n.t("최소 수량"), $min, kb: .numberPad, num: true).frame(width: 16 * 6 + 26)
            }.padding(.top, 6)
            pin(I18n.t("비고"), $note).padding(.top, 6)
            // 옛 <input list="unitList"> — 단위 칸에 있을 때 맞는 단위를 밑에 보여 준다 (datalist)
            if unitFocus {
                let hits = UNITS.filter { $0 != unit && (unit.isEmpty || $0.lowercased().hasPrefix(unit.lowercased())) }
                if !hits.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(hits, id: \.self) { u in
                                Button { unit = u; unitFocus = false } label: {
                                    Text(u).font(.bt(size: 16)).foregroundStyle(OldColor.of(0xD6E2EC, look))
                                        .padding(.horizontal, 12).padding(.vertical, 8)
                                        .background(OldColor.of(0xFFFFFF, 0.06, look), in: RoundedRectangle(cornerRadius: 10))
                                }.buttonStyle(.plain)
                            }
                        }
                    }.padding(.top, 6)
                }
            }
            HStack(spacing: 6) {
                PickBtns { files in resizeEach(files) { u in photos.append(u) } }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(photos.enumerated()), id: \.offset) { i, p in
                            Thumb(src: p, size: 42, onOpen: { view = ViewAt(id: i) }, onDel: { if photos.indices.contains(i) { photos.remove(at: i) } })
                        }
                    }
                }
            }.padding(.vertical, 6)
            if !gears.isEmpty {       // 옛 gearSelSync — 장비가 하나도 없으면 줄을 감춘다
                HStack(spacing: 8) {
                    Text(I18n.t("장비")).font(.bt(size: 12)).foregroundStyle(tm)   // 옛 .fglbl 12px
                    PickField(label: "", opts: [GOpt(v: "", name: "선택 안 함")] + gears.map { GOpt(v: $0.id, name: I18n.t(Gear.sysOf($0)) + " · " + Gear.label($0), tr: false) },
                              cur: gearId) { gearId = $0 }
                }.padding(.vertical, 6)
            }
            if !inBox {           // 옛 #boxChkWrap
                Button { if !(e.b("box") && hasKids) { box.toggle() } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: box ? "checkmark.square.fill" : "square").font(.system(size: 15))
                            .foregroundStyle(box ? OldColor.of(0xB58A3A, look) : tm)
                        Text(I18n.t("📦 상자/공구함 (안에 물품 추가 가능)")).font(.bt(size: 12.5)).foregroundStyle(tm)
                    }
                }.buttonStyle(.plain).padding(.vertical, 6).opacity(e.b("box") && hasKids ? 0.5 : 1)
            }
            HStack(spacing: 6) {
                Button(action: ok) {
                    Text(I18n.t(isNew ? "+ 추가" : "수정 완료")).font(.bt(size: 14, weight: .medium)).foregroundStyle(OldColor.of(0x9CC6E8, look))
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(OldColor.of(0x16344C, look), in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(.plain)
                if !isNew {
                    Button { reset(); onDone() } label: {
                        Text(I18n.t("취소")).font(.bt(size: 13)).foregroundStyle(tm).padding(.horizontal, 10).padding(.vertical, 8)   // 옛 .bs 안 8 10
                            .background(OldColor.of(0xFFFFFF, 0.06, look), in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain)
                }
            }.padding(.vertical, 6)
        }
        .padding(.top, incard ? 2 : 14).padding(.bottom, incard ? 6 : 12)
        .overlay(alignment: .bottom) { if !incard { Rectangle().fill(OldColor.of(0xFFFFFF, 0.06, look)).frame(height: 1) } }
        .onAppear(perform: load)
        .onChange(of: e.id) { _ in load() }
        .fullScreenCover(item: $view) { v in PhotoViewer(list: photos, start: v.id) { view = nil } }
    }

    // 옛 마지막 #panel input[type=text] 바탕 검정 .28 · 줄 흰 .08 — 최소 수량(type=number)은 #panel input 흰 .05 · 줄 .09
    private func pin(_ ph: String, _ v: Binding<String>, kb: UIKeyboardType = .default, num: Bool = false) -> some View {
        let look = store.theme
        return TextField("", text: v, prompt: Text(ph).foregroundColor(OldColor.of(0x6E8497, look)))
            .font(.bt(size: 16)).foregroundStyle(OldColor.of(0xD6E2EC, look)).keyboardType(kb)
            .padding(.horizontal, 12).padding(.vertical, 11)
            .background(num ? OldColor.of(0xFFFFFF, 0.05, look) : OldColor.of(0x000000, 0.28, look), in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(OldColor.of(0xFFFFFF, num ? 0.09 : 0.08, look), lineWidth: 1))
    }
    private func gearsSorted() -> [J] {
        func si(_ g: J) -> Int { Gear.SYS.firstIndex(of: Gear.sysOf(g)) ?? 99 }
        return Gear.gearRows(gh.db).sorted { a, b in si(a) != si(b) ? si(a) < si(b) : Gear.label(a) < Gear.label(b) }
    }
    private func load() {
        // 사진기·사진 보기 화면이 닫힐 때 다시 불려도 고치던 것을 되돌리지 않는다
        guard loadedFor != e.id else { return }; loadedFor = e.id
        name = e.s("name") ?? ""; qty = e.s("qty") ?? "1"; unit = e.s("unit") ?? ""; min = e.s("min") ?? ""; note = e.s("note") ?? ""
        box = e.b("box"); gearId = e.s("gearId") ?? ""; photos = Photos.strs(e.o["photos"])
    }
    private func reset() { name = ""; qty = "1"; unit = ""; min = ""; note = ""; box = false; gearId = ""; photos = [] }
    private func ok() {
        let n = name.trimmingCharacters(in: .whitespaces); if n.isEmpty { return }
        let inBox = e.s("parentId") != nil
        if !isNew && e.b("box") && !box && all.contains(where: { $0.s("parentId") == e.id }) {
            Say.tell(I18n.t("안에 물품이 들어 있는 상자는 일반 물품으로 바꿀 수 없습니다. 내부 물품을 먼저 옮겨 주세요."), big: true); return
        }
        let mt = min.trimmingCharacters(in: .whitespaces)
        var m: Any = NSNull()
        if !mt.isEmpty { let d = Swift.max(0, Double(mt) ?? 0); m = d == d.rounded() ? (Int64(d) as Any) : (d as Any) }
        let q = qty.trimmingCharacters(in: .whitespaces)
        let g = gearsSorted().contains { $0.id == gearId } ? gearId : ""
        let rec = e.with(["name": n, "qty": q.isEmpty ? "1" : q, "unit": unit.trimmingCharacters(in: .whitespaces),
                           "min": m, "note": note.trimmingCharacters(in: .whitespaces), "gearId": g, "box": !inBox && box])
        // ★ 화면은 먼저 비워 준다 — 사진 올라가는 동안 손이 묶이면 다음 물품을 못 넣는다 (옛 addItem)
        let my = photos
        Task {
            let st = await Task.detached { await Photos.store(my) }.value
            if !st.ok { Say.tell(Photos.shortMsg(st.dropped, "한 물품"), big: true) }
            Store.shared.put("items", rec.with(["photos": st.photos]))
        }
        reset(); onDone()
    }
}
