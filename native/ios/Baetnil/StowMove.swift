import SwiftUI

// ★ 검수 7 — 물품 옮기기 · 합치기 · 고르기 (옛 앱 itemTap · itemCardHTML · itemMenu · mvFromMap · mvHit · mvAskBox · mvDo ·
//   listMove · renderMoveSub · doMove · showItemOnMap · toggleMerge · doMerge · pickStart · pickMove · pickMerge · itemDropAsk 그대로)
//   적재표의 상태는 옛 앱처럼 한 곳에 둔다 — 도면 · 목록 · 칸 차림이 같은 것을 본다. (안드로이드 StowMove.kt 와 같다)
struct MvFocus: Equatable { let lid: String; let seq: Int }

@MainActor
final class StowMv: ObservableObject {
    static let shared = StowMv()
    @Published var view = "map"                 // 옛 view — 도면(map) · 목록(list)
    @Published var open: String? = nil          // 옛 selected + panel open — 열어 둔 칸
    @Published var inBox: String? = nil         // 옛 inBox — 칸 차림에서 들어가 본 상자
    @Published var pick: String? = nil          // 옛 mvPick — 도면에서 넣을 칸을 고르는 중인 물품
    @Published var moveId: String? = nil        // 옛 moveId — 칸 차림에서 이름으로 옮기는 중
    @Published var mergeId: String? = nil       // 옛 mergeId
    @Published var pickOn = false               // 옛 pickOn — 선택 모드
    @Published var sort = "name"                // 옛 sortMode — 목록과 칸 차림이 같은 줄 세우기를 쓴다 (sortMenu → renderPanelItems · renderList)
    @Published var pickSet: [String] = []       // 고른 차례대로 (합치기는 맨 처음 것이 남는다)
    @Published var focus: MvFocus? = nil        // 옛 mapFocusLocker — 확대할 칸
    @Published var hl: String? = nil            // 옛 hlId — 검색에서 고른 물품을 칸 차림에서 2.5초 노랗게
    @Published var editReq: String? = nil       // 옛 startEdit — 칸 창을 열면서 이 물품을 카드 안에서 고친다
    let maint = RecList()                       // 물품 카드의 「장비」 줄
    private var seq = 0
    // 도면에서 고르기 전에 있던 자리 (취소하면 그 자리로)
    private var backView: String? = nil, backOpen: String? = nil, backBox: String? = nil

    private func find(_ items: [J], _ id: String?) -> J? { id.flatMap { i in items.first { $0.id == i } } }
    func focusOn(_ lid: String) { seq += 1; focus = MvFocus(lid: lid, seq: seq) }
    func nameOf(_ it: J?) -> String { let n = it?.s("name") ?? ""; return n.trimmingCharacters(in: .whitespaces).isEmpty ? I18n.t("물품@@하나") : n }
    private func nm(_ it: J) -> String { let n = it.s("name") ?? ""; return n.trimmingCharacters(in: .whitespaces).isEmpty ? I18n.t("(이름 없음)") : n }

    // 옛 showItemOnMap — 목록을 닫고 도면으로 나가서 그 칸을 확대한다
    func showOnMap(_ it: J, _ items: [J]) {
        let lk = it.s("lockerId") ?? it.s("parentId").flatMap { p in find(items, p)?.s("lockerId") }
        guard let lk else { Say.tell(I18n.t("이 물품은 아직 수납칸에 넣지 않았습니다")); return }
        open = nil; inBox = nil
        view = "map"; focusOn(lk)
    }
    // 옛 goToItem — 검색 결과를 누르면: 결과를 닫고 도면으로, 그 칸(상자면 상자 속)을 열고 그 물품을 2.5초 표시
    // 옛 startEdit — 칸 창(#panel)을 열고 그 물품 카드 안에 물품 칸을 연다. 화면(도면 · 목록)은 그대로 둔다
    func startEdit(_ it: J) { inBox = it.s("parentId"); editReq = it.id; open = it.s("lockerId") }
    func goToItem(_ it: J, _ items: [J]) {
        view = "map"
        if let p = it.s("parentId"), let b = find(items, p) { inBox = p; open = b.s("lockerId") }
        else { inBox = nil; open = it.s("lockerId") }
        let id = it.id
        hl = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { MainActor.assumeIsolated { if self.hl == id { self.hl = nil } } }
    }
    // 옛 mvFromMap — 도면에서 고르기 시작
    func fromMap(_ id: String, _ items: [J], _ lockers: [J]) {
        if find(items, id) == nil { return }
        if lockers.isEmpty { Say.tell(I18n.t("도면에 수납칸이 아직 없습니다.\n\n[도면 그리기]로 칸을 먼저 만들어 주세요."), big: true); return }
        moveId = id; mergeId = nil; pick = id
        backView = view; backOpen = open; backBox = inBox
        view = "map"; open = nil
    }
    // 옛 mvCancel — 목록 쪽 이동도 같이 끈다 (한쪽만 꺼지면 다시 갇힌다)
    func cancel() { pick = nil; moveId = nil }
    // 옛 MODES mvpick off — 고르기를 끄고 왔던 자리로
    func back() {
        cancel()
        guard let v = backView else { return }
        view = v; open = backOpen; inBox = backBox
        backView = nil; backOpen = nil; backBox = nil
    }
    // 옛 mvHit — 칸을 눌렀다. 상자가 있는 칸이면 어디에 넣을지 물어야 하니 상자 목록을 돌려준다
    func hit(_ lid: String, _ items: [J], _ lockers: [J]) -> [J]? {
        guard let it = find(items, pick) else { cancel(); return nil }
        if !lockers.contains(where: { $0.id == lid }) { cancel(); return nil }
        if it.s("parentId") == nil && it.s("lockerId") == lid {
            Say.tell(I18n.tsub("이미 이 칸에 있습니다 — {name}", ["name": nameOf(it)])); return nil
        }
        let boxes = it.b("box") ? [] : items.filter { $0.b("box") && $0.s("lockerId") == lid && $0.id != it.id }
        if !boxes.isEmpty { return boxes }
        mvDo("L:" + lid, lid, items, lockers); return nil
    }
    // 옛 mvDo — 실제로 옮기고 그 칸을 보여 준다
    func mvDo(_ v: String, _ lid: String, _ items: [J], _ lockers: [J]) {
        guard let id = pick else { return }
        moveId = id
        let l = doMove(v, items, lockers)
        cancel(); backView = nil
        focusOn(lid)
        if let it = find(items, id) { Say.snack(I18n.tsub("{name} → {locker}", ["name": nameOf(it), "locker": l?.s("label") ?? ""])) }
    }
    // 옛 doMove — 옮기기는 이 한 곳에서만 한다. 상자를 옮기면 안의 것도 같이
    @discardableResult func doMove(_ v: String, _ items: [J], _ lockers: [J]) -> J? {
        guard let it = find(items, moveId) else { moveId = nil; return nil }
        let lockerId: String; var parent: Any = NSNull()
        if v.hasPrefix("B:") {
            guard let b = find(items, String(v.dropFirst(2))), let li = b.s("lockerId") else { moveId = nil; return nil }
            lockerId = li; parent = b.o["id"] ?? NSNull()
        } else { lockerId = String(v.dropFirst(2)) }
        guard let l = lockers.first(where: { $0.id == lockerId }) else { moveId = nil; return nil }
        let at: [String: Any] = ["lockerId": l.o["id"] ?? NSNull(), "zone": l.o["zone"] ?? NSNull(), "locker": l.o["label"] ?? NSNull()]
        let movedBox = it.b("box")
        for i in items {
            if i.id == it.id { Store.shared.put("items", i.with(at.merging(["parentId": parent]) { _, x in x })) }
            else if movedBox && i.s("parentId") == it.id { Store.shared.put("items", i.with(at)) }
        }
        moveId = nil
        return l
    }
    // 옛 listMove — 목록에서 [이동] : 도면으로 가서 그 칸 차림을 열고 이름으로 고르게 한다
    func listMove(_ it: J) {
        view = "map"
        inBox = it.s("parentId")
        open = it.s("lockerId")
        mergeId = nil; moveId = it.id
    }

    // ── 합치기 (옛 toggleMerge) — 합칠 것이 없으면 칸을 안 연다. 한마디 하고 끝낸다
    func toggleMerge(_ it: J, _ items: [J]) {
        moveId = nil
        if mergeId == it.id { mergeId = nil; return }
        if same(it, items).isEmpty {
            mergeId = nil
            Say.tell(I18n.tsub("다른 위치에 같은 이름(\"{name}\")의 물품이 없습니다.", ["name": nm(it)]))
            return
        }
        mergeId = it.id
    }
    // 옛 norm — 앞뒤 빈칸 · 대소문자 무시
    private func norm(_ s: String?) -> String {
        (s ?? "").trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }
    func same(_ it: J, _ items: [J]) -> [J] { items.filter { $0.id != it.id && !$0.b("box") && norm($0.s("name")) == norm(it.s("name")) } }
    // 옛 doMerge · pickMerge 의 셈 — 수량은 숫자 · 단위가 같으면 더하고, 아니면 「+」 로 잇는다. 사진은 모두, 비고는 겹치지 않게
    func merge(_ tgt: J, _ srcs: [J], _ all: [J]) {
        if srcs.isEmpty { return }
        func num(_ x: J) -> Double? { Double((x.s("qty") ?? "").trimmingCharacters(in: .whitespaces)) }
        var total = num(tgt) ?? 0; var numeric = num(tgt) != nil
        for s in srcs { if let n = num(s) { total += n } else { numeric = false } }
        let every = [tgt] + srcs
        let units = Set(every.map { $0.s("unit") ?? "" })
        let fmt: (Double) -> String = { d in d == d.rounded() ? String(Int64(d)) : String(d) }
        let qty = numeric && units.count == 1 ? fmt(total) : every.map { ($0.s("qty") ?? "") + ($0.s("unit") ?? "") }.joined(separator: "+")
        let unit = numeric && units.count == 1 ? (tgt.s("unit") ?? "") : ""
        let photos = every.flatMap { Photos.strs($0.o["photos"]) }
        var notes: [String] = []
        for x in every { if let n = x.s("note"), !n.trimmingCharacters(in: .whitespaces).isEmpty, !notes.contains(n) { notes.append(n) } }
        Store.shared.put("items", tgt.with(["qty": qty, "unit": unit, "photos": photos, "note": notes.joined(separator: " / ")]))
        // 합쳐진 것은 사라진다 (휴지통으로 가지 않는다 — 옛 앱 그대로)
        Store.shared.dropItems(srcs.map(\.id))
        Say.tell(I18n.tsub("합치기 완료: {n}곳 → {name} (수량 {qty}, 사진 {p}장)",
                           ["n": srcs.count, "name": tgt.s("name") ?? "", "qty": qty + unit, "p": photos.count]), kind: "good")
    }

    // ── 고르기 (옛 pickStart · pickToggle · pickEnd)
    func pickStart(_ id: String?) { pickOn = true; pickSet = id.map { [$0] } ?? []; moveId = nil; mergeId = nil }
    func pickToggle(_ id: String) { if pickSet.contains(id) { pickSet.removeAll { $0 == id } } else { pickSet.append(id) } }
    func pickEnd() { pickOn = false; pickSet = [] }

    // 옛 itemDropAsk — 휴지통으로. 지운 그 자리에 되돌릴 길을 둔다
    func dropAsk(_ ids: [String], _ items: [J]) async {
        let list = ids.compactMap { find(items, $0) }
        if list.isEmpty { return }
        let n = list.count == 1 ? nm(list[0]) : I18n.tsub("{n}개", ["n": list.count])
        guard await Say.ask(I18n.tsub("{name} 을(를) 휴지통으로 이동합니다.", ["name": n]) + "\n\n" + I18n.t("휴지통에서 복원할 수 있습니다."),
                            ok: I18n.t("삭제"), warn: true) else { return }
        let ids2 = list.map(\.id)
        let kids = items.filter { $0.s("parentId").map { ids2.contains($0) } == true }
        Store.shared.deleteItems(ids2, all: items)
        if pickOn { pickEnd() }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let gone = (list + kids).map { $0.with(["_delAt": now]) }
        Say.snack(I18n.t("휴지통으로 옮겼습니다"), "good", act: (I18n.t("되돌리기"), {
            for g in gone where ids2.contains(g.id) { Store.shared.restoreItem(g, trash: gone, items: items) }
        }))
    }

    // 옛 pickMove — 여러 개를 한 칸으로. 옮기기 전 자리를 적어 두고 되돌리기를 단다
    func pickMove(_ items: [J], _ lockers: [J]) async {
        let ids = pickSet
        if ids.isEmpty { Say.tell(I18n.t("옮길 물품을 먼저 선택해 주세요.")); return }
        let zones = lockers.compactMap { $0.s("zone") }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        guard let z = await Say.choose(I18n.t("구역 선택"), zones.map { Say.Btn(name: I18n.t($0), v: $0) } + [Say.Btn(name: I18n.t("취소"), v: nil)]) else { return }
        let cells = lockers.filter { $0.s("zone") == z }
        if cells.isEmpty { return }
        guard let lid = await Say.choose(I18n.t(z), cells.map { Say.Btn(name: I18n.t($0.s("label") ?? ""), v: $0.id) } + [Say.Btn(name: I18n.t("취소"), v: nil)]),
              let l = lockers.first(where: { $0.id == lid }) else { return }
        let boxes = Set(ids.filter { find(items, $0)?.b("box") == true })
        let at: [String: Any] = ["lockerId": l.o["id"] ?? NSNull(), "zone": l.o["zone"] ?? NSNull(), "locker": l.o["label"] ?? NSNull()]
        let before = items.filter { ids.contains($0.id) || $0.s("parentId").map { boxes.contains($0) } == true }
        for i in before {
            if ids.contains(i.id) { Store.shared.put("items", i.with(at.merging(["parentId": NSNull()]) { _, x in x })) }
            else { Store.shared.put("items", i.with(at)) }
        }
        pickEnd()
        Say.snack(I18n.tsub("{n}개를 {name}으로 옮겼습니다.", ["n": ids.count, "name": l.s("label") ?? ""]), "good", act: (I18n.t("되돌리기"), {
            // 되돌린 것은 목록이 눈앞에서 도로 바뀌는 것으로 보인다 — 또 알림을 띄우지 않는다
            for o in before {
                guard let cur = Store.shared.itemNow(o.id) else { continue }
                var back: [String: Any] = [:]
                for k in ["lockerId", "zone", "locker", "parentId"] { back[k] = o.o[k] ?? NSNull() }
                Store.shared.put("items", cur.with(back))
            }
        }))
    }
    // 옛 pickMerge — 남는 것은 맨 처음 고른 것이다. 어느 것이 남는지 먼저 말한다
    func pickMerge(_ items: [J]) async {
        let list = pickSet.compactMap { find(items, $0) }.filter { !$0.b("box") }
        if list.count < 2 { Say.tell(I18n.t("합치려면 두 개 이상 선택해 주세요.")); return }
        let tgt = list[0]
        guard await Say.ask(I18n.tsub("{n}개를 「{name}」 하나로 합칩니다.", ["n": list.count, "name": nm(tgt)]) +
                            "\n\n" + I18n.t("수량은 더해지고 사진은 모두 남습니다."), ok: I18n.t("합치기")) else { return }
        merge(tgt, Array(list.dropFirst()), items)
        pickEnd()
    }

    // 옛 itemMenu — 누르기 전에 차림표에 몇 개인지 적는다. 없어도 단추는 안 감춘다 (누르면 왜 안 되는지 말해 준다)
    func menu(_ it: J, _ items: [J], _ lockers: [J], _ locked: Bool) async {
        if locked { return }
        let n = same(it, items).count
        let mergeName = I18n.t("합치기") + " · " + (n > 0 ? I18n.tsub("같은 이름 {n}개", ["n": n]) : I18n.t("같은 이름 없음"))
        let moveName = I18n.t("이동") + (lockers.isEmpty ? " · " + I18n.t("수납칸 없음") : "")
        switch await Say.choose(nm(it), [Say.Btn(name: moveName, v: "move"), Say.Btn(name: mergeName, v: "merge"), Say.Btn(name: I18n.t("선택"), v: "pick"),
                                          Say.Btn(name: I18n.t("삭제"), v: "del", warn: true), Say.Btn(name: I18n.t("닫기"), v: nil)]) {
        case "move": fromMap(it.id, items, lockers)
        case "merge": toggleMerge(it, items)
        case "pick": pickStart(it.id)
        case "del": await dropAsk([it.id], items)
        default: break
        }
    }
}

// 옛 locPath — 구역 · 칸 › 📦 상자
func locPath(_ it: J, _ items: [J], _ lockers: [J]) -> String {
    let l = lockers.first { $0.id == it.s("lockerId") }
    var p = l.map { I18n.t($0.s("zone") ?? "") + " · " + I18n.t($0.s("label") ?? "") } ?? "?"
    if let pid = it.s("parentId"), let b = items.first(where: { $0.id == pid }) { p += " › 📦 " + (b.s("name") ?? "") }
    return p
}

// 옛 qtyStep — 숫자가 아닌 수량은 「수정」 에서
@MainActor private func stepQty(_ it: J, _ d: Double) {
    if Double(it.s("qty") ?? "") == nil { Say.tell(I18n.t("숫자가 아닌 수량은 「수정」에서 바꿔 주세요.")); return }
    qtyStep(it, d)
}

// ── 물품 줄 (옛 renderPanelItems 의 .it) — 누르면 열린다 · − + 수량 · 사진 · ⋮
struct ItemRow: View {
    let it: J, child: Bool, opened: Bool, locked: Bool, items: [J], lockers: [J]
    let onTap: () -> Void, onEdit: () -> Void
    // 옛 .it.editing · itemCardHTML 의 .itcard.edcard — 고치는 물품은 카드 자리에 물품 칸(.pform.incard)이 들어온다
    var editing = false
    var edForm: AnyView? = nil
    @ObservedObject private var mv = StowMv.shared
    @ObservedObject private var maint = StowMv.shared.maint
    @ObservedObject private var store = Store.shared
    @State private var view: ViewAt? = nil

    var body: some View {
        let look = store.theme
        let id = it.id, picked = mv.pickSet.contains(id)
        let photos = Photos.strs(it.o["photos"])
        let gear = it.s("gearId").flatMap { g in g.isEmpty ? nil : maint.rows.first { $0.id == g && $0.s("typ") == "gear" } }
        let box = it.b("box")
        let note = it.s("note").flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                if mv.pickOn {
                    ZStack {
                        Circle().fill(picked ? OldColor.of(0x7FD1AC, look) : .clear)
                        Circle().stroke(picked ? OldColor.of(0x7FD1AC, look) : OldColor.of(0xFFFFFF, 0.3, look), lineWidth: 1.5)
                        if picked { Text("✓").font(.bt(size: 13)).foregroundStyle(OldColor.of(0x0E1B24, look)) }
                    }.frame(width: 24, height: 24)
                }
                VStack(alignment: .leading, spacing: 2) {
                    (Text((box ? "📦 " : "") + ((it.s("name") ?? "").trimmingCharacters(in: .whitespaces).isEmpty ? I18n.t("(이름 없음)") : it.s("name")!))
                        .foregroundColor(OldColor.of(box ? 0xE4C58E : 0xF1F7FC, look))   // 옛 .it .nm 14.5 · var(--th) / 상자 #E4C58E
                     + (box ? Text(" " + I18n.tsub("({n}개)", ["n": items.filter { $0.s("parentId") == id }.count]))
                        .font(.bt(size: 11)).foregroundColor(OldColor.of(0xB58A3A, look)) : Text("")))
                        .font(.bt(size: 14.5)).lineLimit(2)
                    if gear != nil || note != nil {
                        // 옛 .it .meta — 11.5px · 위 4 · <i> 는 기울이지 않음(옛 font-style:normal) · 장비 #9CC6E8 · 메모 #93AABD · i 사이 8
                        (Text(gear.map { Gear.label($0) } ?? "").foregroundColor(OldColor.of(0x9CC6E8, look))
                         + Text(gear != nil && note != nil ? "  " : "") + Text(note ?? "").foregroundColor(OldColor.of(0x93AABD, look)))
                            .font(.bt(size: 11.5)).padding(.top, 2)
                    }
                }
                Spacer(minLength: 4)
                // 수량 고치는 자리 — 선택 중에는 안 보인다. 잠그면 − + 를 감춘다 (수는 그대로)
                if !mv.pickOn { QAdj(q: (it.s("qty") ?? "") + (it.s("unit") ?? ""), locked: locked, look: look, minus: { stepQty(it, -1) }, plus: { stepQty(it, 1) }) }
                if let p0 = photos.first {
                    ZStack(alignment: .bottomTrailing) {
                        Thumb(src: p0, size: 36, onOpen: { view = ViewAt(id: 0) }, onDel: nil)
                        if photos.count > 1 { Text("+\(photos.count - 1)").font(.bt(size: 10)).foregroundStyle(OldColor.of(0xFFFFFF, look)) }
                    }
                }
                // ★ 4.93 — 줄마다 ⋮ (길게 누르기가 유일한 길이면 안 된다)
                if !mv.pickOn && !locked {
                    // 옛 .itdots — 너비 34 · 높이 38↑ · 바탕 없음 · var(--tm) 17px · 모서리 9
                    Button { Task { await mv.menu(it, items, lockers, locked) } } label: {
                        Text("⋮").font(.bt(size: 17)).foregroundStyle(OldColor.of(0x6E8497, look)).frame(width: 34).frame(minHeight: 38).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14).frame(minHeight: 60)   // 옛 .itrow 높이 60 · #pitems .it 안 0 14
            .contentShape(Rectangle())
            .onTapGesture { if mv.pickOn { mv.pickToggle(id) } else { onTap() } }
            // 옛 bindHold · holdTick — 줄을 길게 누르면 그 물품 차림표 (애플 햅틱 가벼운 충돌 한 번). ⋮ 도 그대로 있다 (4.93)
            .onLongPressGesture(minimumDuration: 0.5) {
                if locked { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                Task { await mv.menu(it, items, lockers, locked) }
            }
            // 옛 .itcard.edcard{위 2} — 고치는 중이면 카드 안이 물품 칸 하나뿐이다
            if editing, let f = edForm {
                f.padding(.top, 2)
                    .overlay(alignment: .top) { Rectangle().fill(OldColor.of(0xFFFFFF, 0.08, Store.shared.theme)).frame(height: 1) }
                    .padding(.top, 10)
                    .padding(.leading, 12).padding(.trailing, 8).padding(.bottom, 12)
            }
            // 열린 물품 카드 (옛 itemCardHTML) — 이 안에서 도면으로 건너간다
            else if opened && !mv.pickOn {
                VStack(alignment: .leading, spacing: 4) {   // 옛 .itcard .cardline{12.5 · var(--tm) · 위 4}
                    let line = Sem.cur.muted
                    if let n = note { Text(n).font(.bt(size: 12.5)).foregroundStyle(line) }
                    if let g = gear { Text(I18n.t("장비") + " · " + Gear.label(g)).font(.bt(size: 12.5)).foregroundStyle(line) }
                    if let m = it.s("min"), !m.isEmpty {
                        Text(I18n.tsub("최소 수량 {n}", ["n": m + (it.s("unit") ?? "")]) + (Logic.stockLow([it]).isEmpty ? "" : " · " + I18n.t("재고 부족")))
                            .font(.bt(size: 12.5)).foregroundStyle(line)
                    }
                    Text(locPath(it, items, lockers)).font(.bt(size: 12.5)).foregroundStyle(line)
                    if let p0 = photos.first { Thumb(src: p0, size: 120, onOpen: { view = ViewAt(id: 0) }, onDel: nil) }
                    // 옛 .itcard .cardrow — 사이 8 · 위 10 · 단추 .pbtn(flex 1 · 높이 44↑ · 폭 92↑)
                    HStack(spacing: 8) {
                        Button(I18n.t("도면 보기")) { mv.showOnMap(it, items) }.buttonStyle(PBtnStyle())
                        if !locked { Button(I18n.t("수정"), action: onEdit).buttonStyle(PBtnStyle()) }
                        if !locked { Button(I18n.t("더 보기")) { Task { await mv.menu(it, items, lockers, locked) } }.buttonStyle(PBtnStyle()) }
                    }.padding(.top, 6)
                }
                .padding(.top, 10)
                .overlay(alignment: .top) { Rectangle().fill(OldColor.of(0xFFFFFF, 0.08, Store.shared.theme)).frame(height: 1) }   // 옛 .itcard{안 10 2 2 · 윗줄 rgba(255,255,255,.08) · 위 10}
                .padding(.top, 10)
                .padding(.leading, 12).padding(.trailing, 8).padding(.bottom, 12)
            }
            if mv.moveId == id { MoveRow(it: it, items: items, lockers: lockers) }
            if mv.mergeId == id { MergePanel(it: it, items: items, lockers: lockers) }
        }
        .padding(.leading, child ? 24 : 0)
        // 옛 마지막 .it — 바탕 rgba(9,24,39,.55)(2246줄 묶음 규칙) · 모서리 13 · 아래 6 / .it.isbox — rgba(60,45,20,.55) · 안쪽 선 rgba(217,174,99,.34)
        //   .it.editing — rgba(156,198,232,.14) (상자는 뒤의 .it.isbox 묶음 규칙이 이긴다)
        .background(RoundedRectangle(cornerRadius: 13).fill(box ? OldColor.of(0x3C2D14, 0.55, look) : editing ? OldColor.of(0x9CC6E8, 0.14, look) : OldColor.of(0x091827, 0.55, look)))
        .overlay(box ? RoundedRectangle(cornerRadius: 13).strokeBorder(OldColor.of(0xD9AE63, 0.34, look), lineWidth: 1) : nil)
        // 옛 .it.hl — 검색에서 찾아온 물품 (노란 안쪽 테두리 1.5px)
        .overlay(mv.hl == id ? RoundedRectangle(cornerRadius: 13).strokeBorder(OldColor.of(0xD9AE63, look), lineWidth: 1.5) : nil)
        .padding(.bottom, 6)
        .fullScreenCover(item: $view) { v in PhotoViewer(list: photos, start: v.id) { view = nil } }
    }
}

// 옛 moveId 줄 — [도면에서 선택] [취소] + 이름으로 고르기 (구역 → 칸 · 상자, renderMoveSub)
private struct MoveRow: View {
    let it: J, items: [J], lockers: [J]
    @State private var zone: String? = nil
    var body: some View {
        let mv = StowMv.shared
        let zones = lockers.compactMap { $0.s("zone") }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                // 옛 .mrrow(padding 0 · gap 6) — .minib.grn(flex 1) 「도면에서 선택」 · .minib 「취소」
                Button { mv.fromMap(it.id, items, lockers) } label: { Text(I18n.t("도면에서 선택")).frame(maxWidth: .infinity) }.buttonStyle(MiniStyle(grn: true))
                Button(I18n.t("취소")) { mv.cancel() }.buttonStyle(MiniStyle())
            }
            Menu {
                ForEach(zones, id: \.self) { z in Button(I18n.t(z)) { zone = z } }
            } label: { MvSel(s: zone.map { I18n.t($0) } ?? I18n.t("이름으로 선택 — 구역 선택…")) }
            if let z = zone {
                Menu {
                    ForEach(lockers.filter { $0.s("zone") == z }) { l in
                        let cur = it.s("parentId") == nil && it.s("lockerId") == l.id
                        Button(I18n.t(l.s("label") ?? "") + (cur ? I18n.t(" (현재 위치)") : "")) { mv.doMove("L:" + l.id, items, lockers) }.disabled(cur)
                        if !it.b("box") {
                            ForEach(items.filter { $0.b("box") && $0.s("lockerId") == l.id }) { b in
                                let curB = it.s("parentId") == b.id
                                Button(I18n.t(l.s("label") ?? "") + " › 📦 " + (b.s("name") ?? "") + (curB ? I18n.t(" (현재 위치)") : "")) {
                                    mv.doMove("B:" + b.id, items, lockers)
                                }.disabled(curB)
                            }
                        }
                    }
                } label: { MvSel(s: I18n.t("칸 선택…")) }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
    }
}

// 옛 select.mv — #panel select 가 이긴다: 너비 100% · 위 7 · 바탕 rgba(255,255,255,.05) · 선 rgba(255,255,255,.09) · 모서리 11 · var(--tx) · 안 11 12 · 14px 450 · 높이 44↑
private struct MvSel: View {
    let s: String
    var body: some View {
        let lk = Store.shared.theme
        HStack {
            Text(s).font(.bt(size: 14)).foregroundStyle(OldColor.of(0xD6E2EC, lk)).lineLimit(1)
            Spacer(minLength: 4)
            Text("▾").font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, lk))
        }
        .padding(.horizontal, 12).padding(.vertical, 11).frame(maxWidth: .infinity, minHeight: 44)
        .background(RoundedRectangle(cornerRadius: 11).fill(OldColor.of(0xFFFFFF, 0.05, lk)))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(OldColor.of(0xFFFFFF, 0.09, lk), lineWidth: 1))
        .padding(.top, 1)
    }
}

// 옛 mergePanelHTML · doMerge — 같은 이름 중 고른 것을 이곳으로 (수량 합산 · 사진 통합)
private struct MergePanel: View {
    let it: J, items: [J], lockers: [J]
    @State private var on: Set<String>? = nil
    var body: some View {
        let mv = StowMv.shared
        let same = mv.same(it, items)
        let sel = on ?? Set(same.map(\.id))
        if !same.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                (Text(I18n.tsub("같은 이름 {n}개 중 선택한 항목을", ["n": same.count]) + " ") + Text(I18n.t("이곳으로")).bold()
                 + Text(" " + I18n.t("합치기 (수량 합산·사진 통합)"))).font(.bt(size: 12))
                ForEach(same) { o in
                    let np = Photos.strs(o.o["photos"]).count
                    let qty: String = (o.s("qty") ?? "") + (o.s("unit") ?? "")
                    let pic: String = np > 0 ? " · 📷\(np)" : ""
                    let line: String = locPath(o, items, lockers) + " · ×" + qty + pic
                    Button {
                        var s = sel; if s.contains(o.id) { s.remove(o.id) } else { s.insert(o.id) }; on = s
                    } label: {
                        HStack {
                            Image(systemName: sel.contains(o.id) ? "checkmark.square.fill" : "square")
                            Text(line)
                                .font(.bt(size: 13)).multilineTextAlignment(.leading)
                        }
                    }.buttonStyle(.borderless)
                }
                HStack(spacing: 6) {
                    Button { mv.merge(it, same.filter { sel.contains($0.id) }, items); mv.mergeId = nil } label: {
                        Text(I18n.t("선택 항목 합치기")).frame(maxWidth: .infinity)
                    }.buttonStyle(.ok)
                    Button(I18n.t("닫기")) { mv.mergeId = nil }.buttonStyle(.mr)
                }.padding(.top, 7)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
        }
    }
}

// 옛 .pickbar — 고른 것을 한꺼번에 옮기고 합치고 지운다
struct PickBar: View {
    let items: [J], lockers: [J], locked: Bool
    @ObservedObject private var mv = StowMv.shared
    var body: some View {
        let look = Store.shared.theme
        if mv.pickOn {
            HStack(spacing: 6) {
                Button { Task { await mv.pickMove(items, lockers) } } label: { Text(I18n.t("이동")).frame(maxWidth: .infinity) }.buttonStyle(.mr)
                Button { Task { await mv.pickMerge(items) } } label: { Text(I18n.t("합치기")).frame(maxWidth: .infinity) }.buttonStyle(.mr)
                if !locked {
                    Button { Task { await mv.dropAsk(mv.pickSet, items) } } label: {
                        Text(I18n.t("삭제")).foregroundStyle(OldColor.of(0xE4756A, look)).frame(maxWidth: .infinity)
                    }.buttonStyle(.mr)
                }
                Button { mv.pickEnd() } label: { Text(I18n.t("취소")).frame(maxWidth: .infinity) }.buttonStyle(.mr)
            }
            .padding(.horizontal, 10).padding(.vertical, 9)
            .background(OldColor.of(0x0E1B24, 0.96, look))
        }
    }
}

// 옛 mvAskBox — 칸에 그냥 둘까, 안의 상자에 넣을까
struct MvAsk: Identifiable { let lid: String; let boxes: [J]; var id: String { lid } }
struct MvAskBox: View {
    let ask: MvAsk, items: [J], lockers: [J]
    let onClose: () -> Void
    @State private var v: String? = nil
    var body: some View {
        let l = lockers.first { $0.id == ask.lid }
        let lname = I18n.t(l?.s("label") ?? "")
        let opts: [(String, String, String)] = [("L:" + ask.lid, lname, I18n.t("칸에 그대로 둡니다"))] +
            ask.boxes.map { ("B:" + $0.id, "📦 " + ($0.s("name") ?? ""), I18n.t("이 상자 안에 넣습니다")) }
        let cur = v ?? "L:" + ask.lid
        NavigationStack {
            // 옛 mvAskBox openForm — 고르기는 .fopt, 맨 아래 [취소] [추가]
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    FormSub(text: I18n.tsub("{locker} 안에 상자가 있습니다.", ["locker": lname]))   // 옛 #formSub
                    FoptPick(opts: opts, cur: cur) { v = $0 }
                }.padding(.horizontal, 36).padding(.vertical, 16)   // 옛 .formBox 안 20 + #formBody 안 16
            }
            .navigationTitle(I18n.t("어디에 넣을까요")).navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FormFoot(okText: "추가", onOk: { onClose(); StowMv.shared.mvDo(cur, ask.lid, items, lockers) }, onCancel: onClose)
            }
        }
    }
}

// 옛 #searchResults — 검색창 밑에 뜨는 결과 (최대 40개): 사진 · 이름 · 위치 · ×수량. 누르면 goToItem
struct SearchResults: View {
    let q: String, items: [J], lockers: [J]
    let onPick: (J) -> Void
    var body: some View {
        let look = Store.shared.theme
        let nq = q.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        let norm: (String?) -> String = { ($0 ?? "").trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression) }
        let hits = Array(items.filter { norm($0.s("name")).contains(nq) || norm($0.s("note")).contains(nq) }.prefix(40))
        ScrollView {
            VStack(spacing: 0) {
                if hits.isEmpty {
                    Text(I18n.t("검색 결과 없음")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x3A5A7A, look)).frame(maxWidth: .infinity).padding(11)
                }
                ForEach(hits) { it in
                    Button { onPick(it) } label: {
                        HStack(spacing: 9) {
                            if let p0 = Photos.strs(it.o["photos"]).first {
                                PhotoImg(src: p0, want: 120).frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 4))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(OldColor.of(0x2A5A8A, look), lineWidth: 1))
                            }
                            VStack(alignment: .leading, spacing: 1) {
                                Text((it.b("box") ? "📦 " : "") + (it.s("name") ?? "")).font(.bt(size: 13, weight: .semibold)).foregroundStyle(OldColor.of(0xC8DFF0, look))
                                Text(locPath(it, items, lockers)).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x5A9AC0, look))
                            }
                            Spacer(minLength: 4)
                            Text("×" + (it.s("qty") ?? "") + (it.s("unit") ?? "")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7AEFAA, look))
                        }
                        .padding(.horizontal, 13).padding(.vertical, 11).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Divider().overlay(OldColor.of(0xFFFFFF, 0.06, look))
                }
            }
        }
        .frame(maxHeight: UIScreen.main.bounds.height * 0.55).fixedSize(horizontal: false, vertical: true)
        .background(OldColor.of(0x0B1B2A, look), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(OldColor.of(0xFFFFFF, 0.10, look), lineWidth: 1))
        .shadow(color: .black.opacity(0.55), radius: 17, y: 14)
        .padding(.horizontal, 8).padding(.top, 4)
    }
}

/// 옛 .qadj — [−][수][+] 한 덩어리 (안드로이드 QAdj 와 같다). 단추 38×42 · 테두리 rgba(255,255,255,.14) · 바탕 .05 · var(--th) 18px,
/// 수 칸 46↑ × 42 · 13.5px 600 · 바탕 rgba(0,0,0,.18). [+] 는 border-left:0 이라 수와 [+] 사이에는 선이 없다.
/// 잠그면(body.locked) − + 를 감추고 수 칸만 사방 테두리 · 모서리 9
private struct QAdj: View {
    let q: String; let locked: Bool; let look: String
    let minus: () -> Void; let plus: () -> Void
    var body: some View {
        let line = OldColor.of(0xFFFFFF, 0.14, look)
        let qn = Text(q).font(.bt(size: 13.5, weight: .semibold)).foregroundStyle(OldColor.of(0xF1F7FC, look)).lineLimit(1)
            .padding(.horizontal, 4).frame(minWidth: 46).frame(height: 42).background(OldColor.of(0x000000, 0.18, look))
        if locked {
            qn.clipShape(RoundedRectangle(cornerRadius: 9)).overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(line, lineWidth: 1))
        } else {
            HStack(spacing: 0) {
                btn("−", minus)
                Rectangle().fill(line).frame(width: 1, height: 42)
                qn
                btn("+", plus)
            }
            .clipShape(RoundedRectangle(cornerRadius: 9)).overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(line, lineWidth: 1))
        }
    }
    private func btn(_ s: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            Text(s).font(.bt(size: 18)).foregroundStyle(OldColor.of(0xF1F7FC, look)).frame(width: 38, height: 42).background(OldColor.of(0xFFFFFF, 0.05, look))
        }.buttonStyle(.plain)
    }
}


// 옛 마지막 .pbtn — 바탕 rgba(255,255,255,.06) · 테두리 없음 · 모서리 10 · 글 var(--tx) · 안 8 12 · 12.5px 450 (.cardrow 안: flex 1 · 높이 44↑ · 폭 92↑)
private struct PBtnStyle: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        let lk = Sem.cur.dark ? (Sem.cur.bg == Sem.black.bg ? "black" : "sunset") : "light"
        return c.label.font(.bt(size: 12.5)).lineLimit(1).foregroundStyle(OldColor.of(0xD6E2EC, lk))
            .padding(.horizontal, 12).padding(.vertical, 8).frame(minWidth: 92, maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 10).fill(OldColor.of(0xFFFFFF, 0.06, lk)))
            .opacity(c.isPressed ? 0.7 : 1)
    }
}
