import SwiftUI

/**
 * ★ 적재표 「칸 그리기」 — 안드로이드 LkEdit.kt 와 같다 (옛 앱 toggleLkEdit · setLkTool · lkCanEdit · lkSnap · lkAdd · lkMove ·
 *   lkResize · lkOverlapOk · lkMenu · lkDelete · shMenu · undo · toggleLkLock · toggleDgLock 그대로)
 *   ★ 식은 짧게 나누어 쓴다 — 맥의 셈틀이 긴 식을 시간 안에 못 푼다 (c4167aa · e1eb5a0 빌드 실패)
 */
struct LkDrag { var mode: String; var id: String?; var x0: Double; var y0: Double; var ox: Double; var oy: Double; var ow: Double; var oh: Double; var px: Double; var py: Double }

@MainActor final class LkEdit: ObservableObject {
    static let shared = LkEdit()
    @Published var on = false                 // 옛 lkEdit
    // 옛 toggleLkEdit — 그리기를 한 번 끄고 나면 단추 글이 data-t 「칸 그리기」가 아니라 「도면 그리기」가 된다 (앱을 다시 열 때까지)
    @Published var wasOn = false
    @Published var tool = "locker"            // 옛 lkTool — locker · line · rect · tri
    // 옛 #hint — 그리기를 켠 직후에는 두 줄 안내(toggleLkEdit), 도구 · 잠금을 바꾼 뒤에는 setLkTool 의 한 줄 안내
    @Published var toolHint = false
    // 옛 lkLocked — 기기에 기억한다 (bt_lklock)
    @Published var lkLocked = UserDefaults.standard.string(forKey: "bt_lklock") == "1"
    func setLock(_ v: Bool) { lkLocked = v; UserDefaults.standard.set(v ? "1" : "0", forKey: "bt_lklock") }
    // 옛 undoStack — 칸과 도형을 통째로 찍어 둔다 (40장까지)
    private let UNDO_MAX = 40
    private var undoS: [([J]?, [J])] = []
    private var redoS: [([J]?, [J])] = []
    @Published var depth = (0, 0)
    private func paint() { depth = (undoS.count, redoS.count) }
    // ★ 정비 화면 도면 그리기도 이 되돌리기 하나를 쓴다 (옛 undoStack 하나) — 그쪽은 칸 없이(nil) 찍는다
    func push(_ lk: [J]?, _ sh: [J]) { undoS.append((lk, sh)); if undoS.count > UNDO_MAX { undoS.removeFirst() }; redoS = []; paint() }
    func clear() { undoS = []; redoS = []; paint() }
    private func apply(_ coll: String, _ now: [J], _ to: [J]) {
        let keep = Set(to.map { $0.id })
        let gone = now.filter { !keep.contains($0.id) }
        if !gone.isEmpty { Store.shared.purge(coll, gone) }
        for x in to { Store.shared.put(coll, x) }
    }
    // 칸을 찍어 둔 장일 때만, 그리고 지금 칸 목록이 있을 때만 칸을 갈아 끼운다
    private func flip(_ fromUndo: Bool, _ lk: [J], _ sh: [J]) {
        guard let x = fromUndo ? undoS.popLast() : redoS.popLast() else { return }
        let lkNow: [J]? = (x.0 != nil && !lk.isEmpty) ? lk : nil
        if fromUndo { redoS.append((lkNow, sh)) } else { undoS.append((lkNow, sh)) }
        if let to = x.0, let now = lkNow { apply("lockers", now, to) }
        apply("shapes", sh, x.1); paint()
    }
    func undo(_ lk: [J], _ sh: [J]) { flip(true, lk, sh) }
    func redo(_ lk: [J], _ sh: [J]) { flip(false, lk, sh) }

    nonisolated static func r1(_ v: Double) -> Double { (v * 10).rounded() / 10 }
    nonisolated static func box(_ l: J) -> [Double] { [l.n("x") ?? 0, l.n("y") ?? 0, l.n("w") ?? 0, l.n("h") ?? 0] }
    // ═══ 붙기(스냅) — 가까우면(1.6%) 도면 가장자리 · 다른 칸의 네 변 · 다른 칸과 같은 크기에 딱 붙여 준다 (옛 lkSnap)
    nonisolated private static func near(_ v: Double, _ list: [Double]) -> Double? {
        var best: Double? = nil
        var bd = 1.6
        for x in list { let d = abs(x - v); if d < bd { bd = d; best = x } }
        return best
    }
    nonisolated static func snap(_ r0: [Double], _ skip: String?, _ mode: String, _ lockers: [J]) -> [Double] {
        var xs: [Double] = [0, 100], ys: [Double] = [0, 100], ws: [Double] = [], hs: [Double] = []
        for l in lockers where skip == nil || l.id != skip! {
            let b = box(l)
            xs.append(b[0]); xs.append(b[0] + b[2]); ys.append(b[1]); ys.append(b[1] + b[3]); ws.append(b[2]); hs.append(b[3])
        }
        var x = r0[0], y = r0[1], w = r0[2], h = r0[3]
        if mode == "move" {
            let l = near(x, xs), rr = near(x + w, xs)
            if let l, rr == nil || abs(l - x) <= abs(rr! - (x + w)) { x = l } else if let rr { x = rr - w }
            let tp = near(y, ys), bt = near(y + h, ys)
            if let tp, bt == nil || abs(tp - y) <= abs(bt! - (y + h)) { y = tp } else if let bt { y = bt - h }
        } else {
            if mode == "new" {
                if let l = near(x, xs) { w += x - l; x = l }
                if let tp = near(y, ys) { h += y - tp; y = tp }
            }
            if let rr = near(x + w, xs) { w = rr - x }
            if let bt = near(y + h, ys) { h = bt - y }
            if let sw = near(w, ws) { w = sw }
            if let sh = near(h, hs) { h = sh }
        }
        if mode == "size" { w = max(1.5, min(100 - x, w)); h = max(1.5, min(100 - y, h)) }
        else if mode == "move" { x = max(0, min(100 - w, x)); y = max(0, min(100 - h, y)) }
        else { w = max(1.5, min(100, w)); h = max(1.5, min(100, h)); x = max(0, min(100 - w, x)); y = max(0, min(100 - h, y)) }
        return [r1(x), r1(y), r1(w), r1(h)]
    }
    // 옛 lkOverlap — 모서리만 맞닿는 것은 겹침으로 보지 않는다
    nonisolated static func overlap(_ r: [Double], _ skip: String?, _ lockers: [J]) -> [J] {
        let ax = min(r[0], r[0] + r[2]), aw = abs(r[2]), ay = min(r[1], r[1] + r[3]), ah = abs(r[3])
        return lockers.filter { l in
            if let skip, l.id == skip { return false }
            let b = box(l)
            return ax < b[0] + b[2] && b[0] < ax + aw && ay < b[1] + b[3] && b[1] < ay + ah
        }
    }
    // 옛 lkOverlapOk — 겹치면 물어본다. 일부러 겹쳐 두는 경우(2층 등)도 있어서 막지는 않는다
    static func overlapOk(_ r: [Double], _ skip: String?, _ lockers: [J]) async -> Bool {
        let hit = overlap(r, skip, lockers)
        if hit.isEmpty { return true }
        var names: String = hit.prefix(3).map { I18n.t($0.s("label") ?? "") }.joined(separator: ", ")
        if hit.count > 3 { names += " " + I18n.tsub("외 {n}개", ["n": hit.count - 3]) }
        var msg: String = I18n.tsub("이 자리에 이미 '{names}' 칸이 있습니다.", ["names": names])
        msg += "\n\n" + I18n.t("칸이 겹치면 도면에서 누를 때 어느 칸인지 헷갈립니다.\n그래도 이대로 둘까요?")
        return await Say.ask(msg)
    }
    nonisolated static func newId(_ lockers: [J]) -> String { let used = Set(lockers.map { $0.id }); var n = 1; while used.contains("lk\(n)") { n += 1 }; return "lk\(n)" }
    nonisolated static func zoneOrder(_ lockers: [J]) -> [String] {
        var out: [String] = []
        for l in lockers { if let z = l.s("zone"), !z.isEmpty, !out.contains(z) { out.append(z) } }
        return out
    }
    // 옛 lkScale — 가운데를 그대로 두고 제자리에서 키우거나 줄인다
    nonisolated static func scaled(_ l: J, _ k: Double) -> [Double]? {
        let b = box(l), cx = b[0] + b[2] / 2, cy = b[1] + b[3] / 2
        let w = r1(max(1.5, min(100, b[2] * k))), h = r1(max(1.5, min(100, b[3] * k)))
        let x = r1(max(0, min(100 - w, cx - w / 2))), y = r1(max(0, min(100 - h, cy - h / 2)))
        if w == b[2] && h == b[3] { return nil }
        return [x, y, w, h]
    }
    nonisolated static func withBox(_ l: J, _ r: [Double]) -> J { l.with(["x": r[0], "y": r[1], "w": r[2], "h": r[3]]) }
}

// 옛 #lkTools — ↶ ↷ · 수납칸 선 사각형 삼각형 · (도형일 때) 벽 칸막이 점선 주의 표시 · 수납칸 🔓 · 도형 🔓
struct LkToolsView: View {
    let lockers: [J]
    let shapes: [J]
    @ObservedObject private var lk = LkEdit.shared
    @ObservedObject private var drw = MrDraw.shared
    // 옛 setLkTool — 잠긴 쪽 도구는 고를 수 없다
    private func setTool(_ k0: String, _ lkL: Bool, _ dgL: Bool) {
        var k = k0
        if k == "locker" && lkL { k = dgL ? "locker" : "rect" }
        else if k != "locker" && dgL { k = lkL ? k : "locker" }
        lk.tool = k
        lk.toolHint = true
    }
    // 옛 undoRun · redoRun — 잠근 것을 되돌리기로 우회할 수 없게 한다
    private func runUndo(_ redo: Bool) {
        if lk.lkLocked && drw.locked {
            Task { if await Say.ask(I18n.t("수납칸과 도형이 모두 잠겨 있습니다.\n\n지금 둘 다 잠금 해제할까요?"), ok: I18n.t("잠금 해제")) { LkEdit.shared.setLock(false); MrDraw.shared.setLock(false) } }
            return
        }
        let plan = shapes.filter { !$0.b("gone") }
        if redo { lk.redo(lockers, plan) } else { lk.undo(lockers, plan) }
    }
    private func lockLbl(_ name: String, _ on: Bool) -> String { I18n.t(name) + " " + (on ? "🔒" : "🔓") }
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                // 옛 .tab.lkt.undo — 마지막 규칙 18px · 높이 40↑, 못 누를 때(:disabled) .35
                Button("↶") { runUndo(false) }.buttonStyle(OldTab(on: false, look: Store.shared.theme, size: 18, offA: 0.35)).disabled(lk.depth.0 == 0)
                Button("↷") { runUndo(true) }.buttonStyle(OldTab(on: false, look: Store.shared.theme, size: 18, offA: 0.35)).disabled(lk.depth.1 == 0)
                Button(I18n.t("수납칸")) { setTool("locker", lk.lkLocked, drw.locked) }.buttonStyle(OldTab(on: lk.tool == "locker", look: Store.shared.theme, offA: 0.35)).disabled(lk.lkLocked)
                ForEach(["line", "rect", "tri"], id: \.self) { k in
                    Button(I18n.t(k == "line" ? "선" : k == "rect" ? "사각형" : "삼각형")) { setTool(k, lk.lkLocked, drw.locked) }.buttonStyle(OldTab(on: lk.tool == k, look: Store.shared.theme, offA: 0.35)).disabled(drw.locked)
                }
                if lk.tool != "locker" {
                    ForEach(["wall", "part", "dash", "warn", "note"], id: \.self) { id in
                        Button(I18n.t(SH_NAME[id] ?? "")) { drw.style = id }.buttonStyle(OldTab(on: drw.style == id, look: Store.shared.theme))
                    }
                }
                // 옛 toggleLkLock · toggleDgLock — 잠근 도구를 쓰고 있었으면 열려 있는 쪽으로 옮긴다
                Button(lockLbl("수납칸@@잠금", lk.lkLocked)) {
                    let v = !lk.lkLocked; lk.setLock(v)
                    if v && lk.tool == "locker" && !drw.locked { setTool("rect", v, drw.locked) } else { setTool(lk.tool, v, drw.locked) }
                }.buttonStyle(OldTab(on: lk.lkLocked, look: Store.shared.theme, onBg: 0x3A2A14, onA: 1, onFg: 0xF0C98A))   // 옛 .lkt.lock.on
                Button(lockLbl("도형", drw.locked)) {
                    let v = !drw.locked; drw.setLock(v)
                    if v && lk.tool != "locker" && !lk.lkLocked { setTool("locker", lk.lkLocked, v) } else { setTool(lk.tool, lk.lkLocked, v) }
                }.buttonStyle(OldTab(on: drw.locked, look: Store.shared.theme, onBg: 0x3A2A14, onA: 1, onFg: 0xF0C98A))
            }.padding(.horizontal, 2)
        }
    }
}

// 옛 openForm 「새 수납칸」 · 「수납칸 수정」
struct LkFormSheet: View {
    let edit: J?
    let n: Int
    let zones: [String]
    let onDel: () -> Void
    let onDone: ([String: String]?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var label = ""
    @State private var zone = ""
    @State private var shape = "rect"
    @State private var deck = "1"
    @State private var kind = "box"
    @State private var size = "1"
    @State private var err = ""
    private var subText: String {
        if edit == nil { return I18n.t("물품이 들어가는 칸입니다. 벽이나 구획선은 \"선·네모·세모\"로 그리세요.") }
        return n > 0 ? I18n.tsub("이 칸에 물품 {n}개가 들어 있습니다", ["n": n]) : I18n.t("이 칸은 비어 있습니다")
    }
    private func picker(_ title: String, _ cur: Binding<String>, _ opts: [(String, String, String)]) -> some View {
        Section(I18n.t(title)) {
            ForEach(opts, id: \.0) { o in
                Button { cur.wrappedValue = o.0 } label: {
                    HStack {
                        Image(systemName: cur.wrappedValue == o.0 ? "largecircle.fill.circle" : "circle")
                        Text(I18n.t(o.1))
                        Text(I18n.t(o.2)).font(.footnote).foregroundStyle(.secondary)
                    }
                }.buttonStyle(.plain)
            }
        }
    }
    var body: some View {
        NavigationStack {
            Form {
                Text(subText).font(.footnote).foregroundStyle(.secondary)
                Section(I18n.t("칸 이름")) { TextField(I18n.t("예: 싱크대 아래"), text: $label).font(.bt(size: 16)) }
                Section(I18n.t("구역")) {
                    TextField(I18n.t("예: 갤리"), text: $zone).font(.bt(size: 16))
                    if !zones.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack { ForEach(zones, id: \.self) { z in Button(I18n.t(z)) { zone = z }.buttonStyle(OldTab(on: zone == z, look: Store.shared.theme)) } }
                        }
                    }
                }
                if edit != nil {
                    picker("모양", $shape, [("rect", "사각형", "기본"), ("circ", "원@@모양", "원형 수납칸"), ("tri", "삼각형", "선수·구석")])
                    picker("층", $deck, [("1", "1층", "선실 안"), ("2", "2층 (갑판)", "연보라로 표시")])
                    picker("종류", $kind, [("box", "수납칸", "물품을 보관합니다"), ("wall", "벽면·선반", "점선으로 표시")])
                    picker("크기", $size, [("0.8", "작게", "20% 축소"), ("1", "그대로", "원본"), ("1.2", "크게", "20% 확대")])
                }
                if !err.isEmpty { Text(err).foregroundStyle(.red).font(.footnote) }
            }
            .scrollContentBackground(.hidden)      // 옛 판 바탕(#071522)이 보이게
            .navigationTitle(I18n.t(edit == nil ? "새 수납칸" : "수납칸 수정")).navigationBarTitleDisplayMode(.inline)
            // 옛 openForm — 맨 아래 [수납칸 삭제](고칠 때) [취소] [만들기/저장]
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FormFoot(okText: edit == nil ? "만들기" : "저장", onOk: { ok() }, onCancel: { onDone(nil); dismiss() },
                         delText: edit != nil ? "수납칸 삭제" : nil, onDel: edit != nil ? { dismiss(); onDel() } : nil)
            }
        }
        .onAppear {
            label = edit?.s("label") ?? ""
            zone = edit?.s("zone") ?? (zones.last ?? "")
            let sh = edit?.s("shape") ?? ""
            shape = (sh == "circ" || sh == "tri") ? sh : "rect"
            deck = edit?.b("deck2") == true ? "2" : "1"
            kind = edit?.b("wall") == true ? "wall" : "box"
        }
    }
    private func ok() {
        let l = label.trimmingCharacters(in: .whitespaces), z = zone.trimmingCharacters(in: .whitespaces)
        if l.isEmpty || z.isEmpty { err = I18n.t("칸 이름과 구역을 모두 입력해 주세요"); return }
        onDone(["label": l, "zone": z, "shape": shape, "deck": deck, "kind": kind, "size": size]); dismiss()
    }
}

// 옛 shMenu — 그려 둔 도형을 톡 눌렀을 때: 모양을 바꾸거나 지운다
struct ShFormSheet: View {
    let sh: J
    let onDel: () -> Void
    let onDone: (String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var st = "wall"
    var body: some View {
        NavigationStack {
            Form {
                Text(I18n.t("도형은 그림일 뿐이라 물품이나 수납칸에는 영향이 없습니다.")).font(.footnote).foregroundStyle(.secondary)
                Section(I18n.t("모양")) {
                    ForEach(["wall", "part", "dash", "warn", "note"], id: \.self) { id in
                        Button { st = id } label: { HStack { Image(systemName: st == id ? "largecircle.fill.circle" : "circle"); Text(I18n.t(SH_NAME[id] ?? "")) } }.buttonStyle(.plain)
                    }
                }
                Button(I18n.t("도형 삭제"), role: .destructive) { dismiss(); onDel() }
            }
            .scrollContentBackground(.hidden)      // 옛 판 바탕(#071522)이 보이게
            .navigationTitle(I18n.t("도형 수정")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소")) { onDone(nil); dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("저장")) { onDone(st); dismiss() } }
            }
        }
        .onAppear { let v = sh.s("s") ?? ""; st = SH_STYLES[v] != nil ? v : "wall" }
    }
}

// 칸 그리기 중 안내 (옛 setLkTool · toggleLkEdit 의 #hint)
struct LkHint: View {
    let look: String
    @ObservedObject private var lk = LkEdit.shared
    @ObservedObject private var drw = MrDraw.shared
    private var text: String {
        if lk.toolHint && lk.lkLocked && drw.locked { return I18n.t("수납칸과 도형이 모두 잠겨 있습니다 · 자물쇠를 눌러 잠금을 해제하세요") }
        if lk.toolHint && lk.tool == "locker" { return I18n.t("빈 곳을 끌어 수납칸 추가 · 칸을 끌어 이동 · 파란 모서리로 크기 조절 · 눌러서 이름 변경·삭제") }
        if lk.toolHint && lk.tool != "locker" { return I18n.t("빈 곳을 끌어 도형 추가 · 도형을 끌어 이동 · 오른쪽 아래 모서리로 크기 조절 · 눌러서 삭제") }
        var s: String = I18n.t("빈 곳을 끌면 <b>새 수납칸</b> · 수납칸을 끌면 <b>이동</b> · 파란 모서리는 <b>크기</b>")
        s += "\n" + I18n.t("<b>수납칸을 누르면</b> 이름 · 구역 · <b>모양(네모·동그라미·세모)</b> · 크기 · 삭제")
        return s
    }
    var body: some View {
        Text(Rich.safe(text, nil)).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x9DB3C6, look)).multilineTextAlignment(.center)
    }
}
