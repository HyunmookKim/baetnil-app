import SwiftUI
import PhotosUI

/*
 * ★ 정비 · 장비 · 수리 도면 핀 — 안드로이드 PinMap.kt 와 같다 (옛 앱 #mrMapWrap · setMapKind · pinLayer · pinGroups · pinTap · pinCluster ·
 *   pinStart · pinGoMap · pinAddStart · pinNewRec · mrMapClick · pinShow · pinRemove · dgTabsHtml · dgAdd · dgRename · dgDrop · uploadDg 그대로).
 *   · 도면은 평면도 · 측면도 둘이 기본이고, 사람이 이름을 지어 더 넣을 수 있다 (dgimgs 의 {id, name}).
 *   · 「장비」 통(장비 · 정기점검)의 도면에는 장비만, 수리 도면에는 수리만 찍힌다 (옛 mrPinRows — 사장님이 정하신 것).
 *   · 장비에 연결된 수리는 제 핀이 없으면 장비 핀 자리에 선다 (옛 pinAt).
 *   · 가까운 핀은 수로 묶고, 누르면 펼친다. 핀은 한 번 누르면 이름, 다시 누르면 그 기록이 열린다.
 *   · 핀 지정은 목록에서 온 것이면 목록으로, 도면에서 시작한 것이면 도면으로 돌아간다 (옛 pinViewBack).
 *   · 아직 없는 것: 정비 화면의 「도면 그리기」(도형). 그려 둔 도형은 보인다. 도면 공개(🌐/🔒)는 DgLib.
 */

// 옛 앱 dgNames — 더 넣은 도면 이름 (고르기 창이 이름을 잃지 않게 저장할 때 같이 넣는다)
@MainActor enum DgSt { static var names: [String: String] = [:] }

// ===== 정비 화면에서 도면 그리기 (옛 mrDraw · mrTool · shStyle · dgLocked · undoStack) =====
// 측면도는 여기에만 있으므로, 측면도 도형은 이 화면에서 그린다.
// 평면도도 여기서 그릴 수 있다 — 어느 쪽이 떠 있든 그 도면에 저장된다 (더 넣은 도면은 평면도 것으로, 옛 shMapOf).
let SH_NAME = ["wall": "벽", "part": "칸막이", "dash": "점선", "warn": "주의", "note": "표시"]     // 옛 SHAPE_STYLES 이름
struct ShDrag { var mode: String; var id: String?; var x0: Double; var y0: Double; var ow: Double; var oh: Double; var px: Double; var py: Double }
@MainActor final class MrDraw: ObservableObject {
    static let shared = MrDraw()
    @Published var on = false
    @Published var tool = "line"
    @Published var style = "wall"      // 옛 shStyle
    // 옛 dgLocked — 기기에 기억한다 (bt_dglock)
    @Published var locked = UserDefaults.standard.string(forKey: "bt_dglock") == "1"
    func setLock(_ v: Bool) { locked = v; UserDefaults.standard.set(v ? "1" : "0", forKey: "bt_dglock") }
    // 옛 undoStack · redoStack — 도형을 통째로 찍어 둔다 (40장까지)
    private let UNDO_MAX = 40
    private var undoS: [[J]] = [], redoS: [[J]] = []
    @Published var depth = (0, 0)
    private func paint() { depth = (undoS.count, redoS.count) }
    func push(_ now: [J]) { undoS.append(now); if undoS.count > UNDO_MAX { undoS.removeFirst() }; redoS = []; paint() }
    func clear() { undoS = []; redoS = []; paint() }
    // 옛 undoApply — 그 장으로 갈아 끼운다: 없어진 것은 지우고 있던 것은 되살린다
    private func apply(_ now: [J], _ to: [J]) {
        let keep = Set(to.map { $0.id })
        let gone = now.filter { !keep.contains($0.id) }
        if !gone.isEmpty { Store.shared.purge("shapes", gone) }
        for x in to { Store.shared.put("shapes", x) }
    }
    func undo(_ now: [J]) { guard let x = undoS.popLast() else { return }; redoS.append(now); apply(now, x); paint() }
    func redo(_ now: [J]) { guard let x = redoS.popLast() else { return }; undoS.append(now); apply(now, x); paint() }
    static let TYPES = ["line", "rect", "tri"]
    nonisolated static func r1(_ v: Double) -> Double { (v * 10).rounded() / 10 }      // 옛 lkRound
    // 옛 lkRect — 어느 방향으로 끌어도 같은 사각형, 도면 밖은 잘라낸다
    nonisolated static func rect(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> (Double, Double, Double, Double) {
        func cl(_ v: Double) -> Double { min(100, max(0, v)) }
        let ax = cl(x0), ay = cl(y0), bx = cl(x1), by = cl(y1)
        return (r1(min(ax, bx)), r1(min(ay, by)), r1(abs(bx - ax)), r1(abs(by - ay)))
    }
    // 옛 shBox — 선을 거꾸로 그어도(음수 w·h) 제자리 상자
    nonisolated static func box(_ sh: J) -> (Double, Double, Double, Double) {
        let x = sh.n("x") ?? 0, y = sh.n("y") ?? 0, w = sh.n("w") ?? 0, h = sh.n("h") ?? 0
        return (r1(min(x, x + w)), r1(min(y, y + h)), r1(abs(w)), r1(abs(h)))
    }
    // 옛 shPreview · shMove · shResize 의 셈 — 옮기면 도면 밖으로 안 나가고, 크기는 방향을 지킨다
    nonisolated static func moved(_ sh: J, _ dx: Double, _ dy: Double) -> J {
        let b = box(sh)
        let nbx = min(max(0, 100 - b.2), max(0, b.0 + dx)), nby = min(max(0, 100 - b.3), max(0, b.1 + dy))
        return sh.with(["x": r1((sh.n("x") ?? 0) + (nbx - b.0)), "y": r1((sh.n("y") ?? 0) + (nby - b.1))])
    }
    nonisolated static func sized(_ sh: J, _ nw: Double, _ nh: Double) -> J? {
        let x = sh.n("x") ?? 0, y = sh.n("y") ?? 0
        let sx: Double = (sh.n("w") ?? 0) < 0 ? -1 : 1, sy: Double = (sh.n("h") ?? 0) < 0 ? -1 : 1
        let mn: Double = sh.s("t") == "line" ? 0 : 1
        let room = sx > 0 ? 100 - x : x, roomY = sy > 0 ? 100 - y : y
        let aw = max(mn, min(room, abs(nw))), ah = max(mn, min(roomY, abs(nh)))
        if sh.s("t") == "line" && aw < 1 && ah < 1 { return nil }      // 선이 점이 되지 않게
        return sh.with(["w": r1(aw * sx), "h": r1(ah * sy)])
    }
    // 옛 shNewId — sh1, sh2 … 비어 있는 첫 번호
    nonisolated static func newId(_ all: [J]) -> String { let used = Set(all.map { $0.id }); var n = 1; while used.contains("sh\(n)") { n += 1 }; return "sh\(n)" }
}

@MainActor final class PinMv: ObservableObject {
    static let shared = PinMv()
    // 옛 pinTarget {type, id, 새로, 온자리}
    struct Target: Equatable { let type: String; let id: String?; let fresh: Bool; let back: String }
    @Published var target: Target? = nil
    // 옛 maintView · repairView · gearView2 — 갈래마다 목록/도면
    @Published var view: [String: String] = [:]
    @Published var kind = "side"                  // 옛 mrMapKind (처음은 측면도)
    @Published var sel: String? = nil             // 옛 pinSel
    @Published var clu: Int? = nil                // 옛 pinOpenClu
    @Published var showDone = false               // 옛 showDone — 「완료된 수리」
    @Published var focus: CGPoint? = nil          // 옛 dgFocus(px, py)
    // 핀을 찍은 뒤 그 기록 창을 다시 연다 (옛 openMR · mrOpenNew) — 새 것이면 아직 저장 안 한 기록째
    struct Open: Equatable { let type: String; let id: String; var fresh: J? = nil
        static func == (a: Open, b: Open) -> Bool { a.type == b.type && a.id == b.id && (a.fresh == nil) == (b.fresh == nil) } }
    @Published var open: Open? = nil

    func viewOf(_ sub: String) -> String { view[sub] ?? "list" }
    func setView(_ sub: String, _ v: String) { view[sub] = v }
    func toggleView(_ sub: String) {
        setView(sub, viewOf(sub) == "map" ? "list" : "map")
        sel = nil; clu = nil      // 옛 setMapKind(…) — 도면을 다시 열면 고른 것 · 펼친 묶음을 잊는다
    }
    nonisolated static func subOf(_ type: String) -> String { type == "repair" ? "repair" : type == "maint" ? "maint" : "gear" }

    // 옛 pinAt — 제 핀이 있으면 그것, 없으면 연결된 장비의 핀
    nonisolated static func pinAt(_ d: Gear.Db, _ it: J?) -> [String: Any]? {
        guard let it else { return nil }
        if let p = it.o["pin"] as? [String: Any] { return p }
        return Gear.gearOf(d, it.s("gearId"))?.o["pin"] as? [String: Any]
    }

    // 옛 pinGoMap — 그 갈래의 도면 화면으로 데려간다
    func goMap(_ type: String) { setView(PinMv.subOf(type), "map"); Go.shared.tab = "pin:" + PinMv.subOf(type) }
    // 옛 pinStart — 연 기록의 핀을 찍으러 간다 (창은 닫는다. 그 전 고친 것은 창이 저장했다)
    func start(_ type: String, _ id: String) { MrDraw.shared.on = false; target = Target(type: type, id: id, fresh: false, back: viewOf(PinMv.subOf(type))); goMap(type) }
    // 옛 pinAddStart — 도면에서 바로 새로 넣기: 자리부터
    func addStart(_ type: String) { MrDraw.shared.on = false; target = Target(type: type, id: nil, fresh: true, back: viewOf(PinMv.subOf(type))) }
    // 옛 pinCancel · pinViewBack — 그만두어도 원래 자리로
    func cancel() { if let t = target { setView(PinMv.subOf(t.type), t.back) }; target = nil }
    // 옛 pinShow — 그 핀을 이름표와 함께 도면에서 확대해서 보여 준다
    func show(_ type: String, _ id: String, _ pin: [String: Any]) {
        kind = Val.str(pin["map"]).isEmpty ? "plan" : Val.str(pin["map"])
        sel = id; clu = nil
        goMap(type)
        focus = CGPoint(x: (pin["x"] as? NSNumber)?.doubleValue ?? 0, y: (pin["y"] as? NSNumber)?.doubleValue ?? 0)
    }
}

private func pinXY(_ p: [String: Any]) -> (Double, Double) { ((p["x"] as? NSNumber)?.doubleValue ?? 0, (p["y"] as? NSNumber)?.doubleValue ?? 0) }

// 옛 GEAR_ICON — 계통마다 그림 하나. 모르는 계통이면 ⚙
private let GEAR_ICON: [String: String] = ["선체·의장": "⛵", "추진": "⚙", "조타": "🧭", "연료": "⛽", "전기": "⚡", "항해장비": "📡",
    "돛·삭구": "🪢", "갑판장비": "🔩", "계류·묘박": "⚓", "배관·위생": "🚿", "주거설비": "🛏", "안전장비": "🦺", "기타": "⚙"]
private let PIN_ICON: [String: String] = ["open": "!", "progress": "⋯", "done": "✓"]
private let RP_COLOR: [String: Int] = ["open": 0xE4756A, "progress": 0xD9AE63, "done": 0x5FB894]
private let RP_LABEL: [String: String] = ["open": "고장", "progress": "진행중", "done": "완료"]

// 옛 gearBroken — 매달린 수리 중 안 끝난 것이 있으면 고장 (상태를 따로 적지 않는다)
private func gearBroken(_ d: Gear.Db, _ g: J) -> Bool { !g.id.isEmpty && Gear.gearRepair(d, g.id).contains { $0.s("status") != "done" } }
private func gearIcon(_ d: Gear.Db, _ g: J) -> String { gearBroken(d, g) ? "❗" : (GEAR_ICON[Gear.sysOf(g)] ?? "⚙") }
private func pinColor(_ d: Gear.Db, _ i: J, _ cur: String, _ vr: Logic.VR) -> Int {
    if Gear.isGear(i) { return gearBroken(d, i) ? 0xE4756A : 0x8AB4D8 }
    if cur == "repair" { return RP_COLOR[i.s("status") ?? ""] ?? 0x8A97A8 }
    switch Logic.mStatus(i, vr).k { case "late": return 0xE4756A; case "soon": return 0xD9AE63; case "ok": return 0x5FB894; default: return 0x5A5F66 }
}
private func pinKindOf(_ i: J, _ cur: String) -> String { cur == "repair" ? "repair" : Gear.isGear(i) ? "gear" : "maint" }

private struct PinGroup { var x: Double; var y: Double; var items: [J] }
// 옛 pinGroups — 도면 폭의 5% 보다 가까우면 묶는다
private func pinGroups(_ d: Gear.Db, _ pins: [J]) -> [PinGroup] {
    var gs: [PinGroup] = []
    for p in pins {
        guard let pp = PinMv.pinAt(d, p) else { continue }
        let (px, py) = pinXY(pp)
        if let gi = gs.firstIndex(where: { hypot($0.x - px, $0.y - py) < 5 }) {
            gs[gi].items.append(p); let n = Double(gs[gi].items.count)
            gs[gi].x = (gs[gi].x * (n - 1) + px) / n; gs[gi].y = (gs[gi].y * (n - 1) + py) / n
        } else { gs.append(PinGroup(x: px, y: py, items: [p])) }
    }
    return gs
}
// 묶음을 펼치면 겹치지 않게 살짝 벌린다 (옛 pinLayer — 둘레 4.5%)
private func spread(_ g: PinGroup, _ k: Int) -> (Double, Double) {
    let n = g.items.count; if n <= 1 { return (0, 0) }
    let a = Double(k) / Double(n) * .pi * 2; return (cos(a) * 4.5, sin(a) * 4.5)
}

// 이 배의 도면들 (옛 dgKeys · dgName · dgShowSrc · seedDgIfNeeded)
struct DgList {
    let keys: [String]; let names: [String: String]; let recs: [String: J]; let seeded: Bool
    func name(_ k: String) -> String { k == "plan" ? I18n.t("평면도") : k == "side" ? I18n.t("측면도") : (names[k] ?? I18n.t("도면")) }
    func fixed(_ k: String) -> Bool { k == "plan" || k == "side" }
    // 그림이 있는 기록. 칸이 전부 기본 칸이고 평면도 · 측면도가 둘 다 없으면 퍼스트45 그림 (옛 seedDgIfNeeded)
    func rec(_ k: String) -> J? {
        if let r = recs[k], ["url", "img", "ref", "small"].contains(where: { !(r.s($0) ?? "").isEmpty }) { return r }
        if seeded && fixed(k) { return J(o: ["id": k, "ref": "seed"]) }
        return nil
    }
    func has(_ k: String) -> Bool { rec(k) != nil }
    @MainActor static func of(_ dg: [J], _ lockers: [J]) -> DgList {
        let live = dg.filter { !$0.b("gone") && !$0.id.isEmpty }
        var recs: [String: J] = [:]; for r in live { recs[r.id] = r }
        let extra = live.filter { !["plan", "side"].contains($0.id) }.sorted { $0.id < $1.id }
        var names: [String: String] = [:]
        for r in extra { let n = (r.s("name") ?? "").trimmingCharacters(in: .whitespaces); names[r.id] = n.isEmpty ? "도면" : n }
        DgSt.names = names
        let ids = Dg.seedIds()
        let seeded = recs["plan"] == nil && recs["side"] == nil && !lockers.isEmpty && lockers.allSatisfy { ids.contains($0.id) }
        return DgList(keys: ["plan", "side"] + extra.map { $0.id }, names: names, recs: recs, seeded: seeded)
    }
}

/**
 * 옛 #mrMapWrap — sub: gear · maint · repair
 */
struct MrMap: View {
    let sub: String
    @ObservedObject private var store = Store.shared
    @ObservedObject private var pm = PinMv.shared
    @ObservedObject private var gh = GearHub.shared
    @ObservedObject private var hub = VRHub.shared
    @StateObject private var dgRecs = RecList()
    @StateObject private var lockers = RecList()
    @StateObject private var shapes = RecList()
    @State private var pic: Pic? = nil
    @State private var pick: String? = nil        // builtin · lib
    @State private var album = false
    @State private var items: [PhotosPickerItem] = []
    @State private var s: CGFloat = 1
    @State private var tx: CGFloat = 0
    @State private var ty: CGFloat = 0
    @State private var availW: CGFloat = 0
    @ObservedObject private var drw = MrDraw.shared
    @ObservedObject private var lkE = LkEdit.shared     // ★ 적재표 칸 그리기와 같은 되돌리기 (옛 undoStack 하나)
    @State private var drag: ShDrag? = nil

    private var cur: String { sub == "repair" ? "repair" : sub == "gear" ? "gear" : "maint" }
    private func canEdit(_ why: String = "보기 전용일 때는 도면을 수정할 수 없습니다.") -> Bool { if store.locked { Say.tell(I18n.t(why)); return false }; return true }
    private func setKind(_ k: String) { pm.kind = k; pm.sel = nil; pm.clu = nil; s = 1; tx = 0; ty = 0 }
    private func clamp(_ W: CGFloat, _ H: CGFloat) {
        let pw = W * s, ph = H * s
        tx = pw <= W ? (W - pw) / 2 : min(0, max(W - pw, tx))
        ty = ph <= H ? (H - ph) / 2 : min(0, max(H - ph, ty))
    }
    private func zoomAt(_ mul: CGFloat, _ cx: CGFloat, _ cy: CGFloat, _ W: CGFloat, _ H: CGFloat) {
        let ns = min(6, max(1, s * mul)); if ns == s { return }
        let k = ns / s; tx = cx - (cx - tx) * k; ty = cy - (cy - ty) * k; s = ns; clamp(W, H)
    }
    // 이 도면의 도형 — 표시가 없는 옛 도형 · 더 넣은 도면은 평면도로 본다 (옛 shMapOf · shOf)
    private func allSh() -> [J] { shapes.rows.filter { !$0.b("gone") } }
    private func planOf(_ kind: String) -> [J] { shapes.rows.filter { !$0.b("gone") && (kind == "side" ? $0.s("map") == "side" : $0.s("map") != "side") } }
    // 옛 shCanEdit — 보기 전용이면 어디를 누르는지 알려 주고, 도형 잠금이면 그 자리에서 풀 수 있게 묻는다
    private func shCanEdit() -> Bool {
        if store.locked { Say.tell(I18n.t("지금은 보기 전용(편집 잠금)입니다.\n\n오른쪽 위 [보기 전용]을 눌러\n[편집 중]으로 바꾸시면 됩니다.")); return false }
        if drw.locked {
            Task { if await Say.ask(I18n.t("도면 도형이 잠겨 있습니다.\n\n지금 잠금을 해제할까요?\n해제한 뒤 다시 시도해 주세요.\n(도구 막대의 자물쇠 버튼으로도 잠그거나 해제할 수 있습니다)"), ok: I18n.t("잠금 해제")) { MrDraw.shared.setLock(false) } }
            return false
        }
        return true
    }
    // 옛 shAdd — 선은 한쪽만 길어도 된다. 네모·세모는 양쪽 다 있어야 한다
    private func shAdd(_ kind: String, _ x0: Double, _ y0: Double, _ w: Double, _ h: Double) {
        if !shCanEdit() { return }
        let type = drw.tool; if !MrDraw.TYPES.contains(type) { return }
        if type == "line" { if abs(w) < 1 && abs(h) < 1 { return } } else { if abs(w) < 1 || abs(h) < 1 { return } }
        lkE.push(nil, allSh())
        let o: [String: Any] = ["id": MrDraw.newId(shapes.rows.filter { !$0.b("gone") }), "t": type, "map": kind == "side" ? "side" : "plan",
                                "s": SH_STYLES[drw.style] != nil ? drw.style : "wall",
                                "x": MrDraw.r1(x0), "y": MrDraw.r1(y0), "w": MrDraw.r1(w), "h": MrDraw.r1(h)]
        store.put("shapes", J(o: o))
    }
    // 옛 finish — 새로 그리기 · 옮기기 · 크기 바꾸기, 안 움직였으면 지울지 묻는다
    private func shFinish(_ kind: String, _ dd: ShDrag) {
        if dd.mode == "new" { shAdd(kind, dd.x0, dd.y0, dd.px - dd.x0, dd.py - dd.y0); return }
        let plan = planOf(kind)
        guard let sh = plan.first(where: { $0.id == dd.id }) else { return }
        let mv = abs(dd.px - dd.x0) > 0.7 || abs(dd.py - dd.y0) > 0.7
        if !mv {
            Task {
                if await Say.ask(I18n.t("이 도형을 삭제할까요?\n\n도형은 그림일 뿐이므로 물품이나 정비 기록에는 영향이 없습니다."), ok: I18n.t("삭제"), warn: true) {
                    if !shCanEdit() { return }
                    lkE.push(nil, allSh()); store.purge("shapes", [sh])
                }
            }
            return
        }
        if !shCanEdit() { return }
        let nx: J? = dd.mode == "move" ? MrDraw.moved(sh, dd.px - dd.x0, dd.py - dd.y0) : MrDraw.sized(sh, dd.ow + (dd.px - dd.x0), dd.oh + (dd.py - dd.y0))
        guard let nx else { return }
        lkE.push(nil, allSh()); store.put("shapes", nx)
    }
    // 옛 mrDrawBind — 누른 자리에 도형이 있으면 잡고(오른쪽 아래 모서리면 크기), 없으면 새로 그린다
    private func drawEv(_ ph: Int, _ q: CGPoint, _ kind: String, _ ox: CGFloat, _ mw: CGFloat, _ mh: CGFloat) {
        if mw <= 0 || mh <= 0 { return }
        let x = Double((q.x - ox - tx) / s / mw * 100), y = Double((q.y - ty) / s / mh * 100)
        switch ph {
        case 0:
            let tol = Double(8 / s / mw * 100)
            let hit = planOf(kind).reversed().first { sh in
                if sh.s("t") == "line" {
                    let ax = sh.n("x") ?? 0, ay = sh.n("y") ?? 0, ddx = sh.n("w") ?? 0, ddy = sh.n("h") ?? 0
                    let l2 = ddx * ddx + ddy * ddy
                    let u = l2 > 0 ? min(1, max(0, ((x - ax) * ddx + (y - ay) * ddy) / l2)) : 0
                    return hypot(x - (ax + ddx * u), y - (ay + ddy * u)) <= tol
                }
                let b = MrDraw.box(sh); return x >= b.0 && x <= b.0 + b.2 && y >= b.1 && y <= b.1 + b.3
            }
            if let hit {
                let b = MrDraw.box(hit); let near = x > b.0 + b.2 - 4 && y > b.1 + b.3 - 4
                drag = ShDrag(mode: near ? "size" : "move", id: hit.id, x0: x, y0: y, ow: hit.n("w") ?? 0, oh: hit.n("h") ?? 0, px: x, py: y)
            } else { drag = ShDrag(mode: "new", id: nil, x0: x, y0: y, ow: 0, oh: 0, px: x, py: y) }
        case 1: drag?.px = x; drag?.py = y
        case 2: guard var dd = drag else { return }; drag = nil; dd.px = x; dd.py = y; shFinish(kind, dd)
        default: drag = nil
        }
    }
    // 끄는 중이면 그 도형은 옮긴 · 늘린 모양으로 미리 보인다 (옛 shPreview — 저장은 손을 뗄 때)
    private func shown(_ plan: [J]) -> [J] {
        guard let dr = drag, dr.mode != "new" else { return plan }
        return plan.map { sh in
            if sh.id != dr.id { return sh }
            return dr.mode == "move" ? MrDraw.moved(sh, dr.px - dr.x0, dr.py - dr.y0) : (MrDraw.sized(sh, dr.ow + (dr.px - dr.x0), dr.oh + (dr.py - dr.y0)) ?? sh)
        }
    }
    // 옛 #mrDrawTools — ↶ ↷ · 선 사각형 삼각형 · 벽 칸막이 점선 주의 표시 · 도면 🔓
    @ViewBuilder private func drawTools(_ kind: String, _ look: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                // 옛 #mrUndoBtn · #mrRedoBtn .tab.lkt.undo — 18px, 못 누를 때 .35 (적재표 칸 그리기와 같다)
                Button("↶") { if drw.locked { _ = shCanEdit() } else { lkE.undo(lockers.rows, allSh()) } }.buttonStyle(OldTab(on: false, look: Store.shared.theme, size: 18, offA: 0.35)).disabled(lkE.depth.0 == 0)
                Button("↷") { if drw.locked { _ = shCanEdit() } else { lkE.redo(lockers.rows, allSh()) } }.buttonStyle(OldTab(on: false, look: Store.shared.theme, size: 18, offA: 0.35)).disabled(lkE.depth.1 == 0)
                ForEach(["line", "rect", "tri"], id: \.self) { k in
                    Button(I18n.t(k == "line" ? "선" : k == "rect" ? "사각형" : "삼각형")) { drw.tool = k }.buttonStyle(OldTab(on: drw.tool == k, look: Store.shared.theme, offA: 0.35)).disabled(drw.locked)
                }
                // 옛 .tab.lkt.st — 마지막 .tab 은 border:none 이라 고른 것의 테두리 색은 보이지 않는다
                ForEach(["wall", "part", "dash", "warn", "note"], id: \.self) { id in
                    Button(I18n.t(SH_NAME[id] ?? "")) { drw.style = id }.buttonStyle(OldTab(on: drw.style == id, look: Store.shared.theme))
                }
                // 옛 #mrLockBtn .lkt.lock.on — 바탕 #3a2a14 · 글 #f0c98a
                Button(I18n.t("도면") + " " + (drw.locked ? "🔒" : "🔓")) { drw.setLock(!drw.locked) }.buttonStyle(OldTab(on: drw.locked, look: Store.shared.theme, onBg: 0x3A2A14, onA: 1, onFg: 0xF0C98A))
            }.padding(.horizontal, 2)
        }.padding(.bottom, 8)
    }

    var body: some View {
        let look = store.theme
        let d = gh.db
        let dg = DgList.of(dgRecs.rows, lockers.rows)
        let kind = dg.keys.contains(pm.kind) ? pm.kind : dg.keys[0]
        // ★ 장비 통은 장비만, 수리는 수리만 (옛 mrPinRows). 도면에는 아직 안 고친 수리만 (「완료된 수리」를 켜면 다)
        let rows = cur == "repair" ? d.repair : Gear.gearRows(d)
        let pins = rows.filter { i in
            guard let pp = PinMv.pinAt(d, i) else { return false }
            return Val.str(pp["map"]) == kind && !(cur == "repair" && !pm.showDone && i.s("status") == "done")
        }
        let groups = pinGroups(d, pins)
        let rec = dg.rec(kind)
        return VStack(spacing: 0) {
            // 옛 #dgTabs — 도면 고르는 줄 + 「+ 도면」
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(dg.keys, id: \.self) { k in
                        Button(dg.name(k)) { setKind(k) }.buttonStyle(OldTab(on: k == kind, look: Store.shared.theme))
                    }
                    Button("+ " + I18n.t("도면")) { if canEdit() { Task { await addDg() } } }.buttonStyle(.mr)
                    // 옛 #mrDrawTab — 도면 그리기 / 그리기 완료
                    Button(I18n.t(drw.on ? "그리기 완료" : "도면 그리기")) {
                        if !drw.on && rec == nil { Say.tell(I18n.t("먼저 도면을 선택하거나 올려 주세요")); return }
                        if !drw.on && pm.target != nil { pm.cancel() }     // 그리기를 켜면 핀 지정은 그만둔다
                        if drw.on { lkE.clear(); drag = nil }
                        drw.on.toggle()
                    }.buttonStyle(OldTab(on: drw.on, look: Store.shared.theme))
                }.padding(.horizontal, 2)
            }.padding(.bottom, 8)
            if drw.on { drawTools(kind, look) }
            // 옛 #pinBanner
            if pm.target != nil {
                HStack(spacing: 8) {
                    Text(I18n.t("도면을 누르면 핀 위치가 지정됩니다")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0xE8C87A, look))
                    Button(I18n.t("취소")) { pm.cancel() }.buttonStyle(.mr)
                }
                .frame(maxWidth: .infinity).padding(.horizontal, 12).padding(.vertical, 8)
                .background(OldColor.of(0x3A2A08, look), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(OldColor.of(0xB58A3A, look), lineWidth: 1))
                .padding(.bottom, 8)
            }
            Color.clear.frame(height: 0).background(GeometryReader { g in
                Color.clear.onAppear { availW = g.size.width }.onChange(of: g.size.width) { availW = $0 }
            })
            if rec == nil {
                // 옛 setMapKind — 이 배의 {kind}가 아직 없습니다 + 고르는 길 셋
                VStack(spacing: 0) {
                    Text(I18n.tsub("이 배의 {kind}가 아직 없습니다.", ["kind": dg.name(kind)])).foregroundStyle(OldColor.of(0x8A97A8, look)).multilineTextAlignment(.center)
                    VStack(spacing: 8) {
                        if !store.locked { Button { pick = "builtin" } label: { Text(I18n.t("기본 도면에서 선택")).frame(maxWidth: .infinity, minHeight: 46) }.buttonStyle(.ok) }
                        Button { if canEdit("잠금 상태에서는 도면을 바꿀 수 없습니다") { album = true } } label: { Text(I18n.t("도면 사진 올리기")).frame(maxWidth: .infinity, minHeight: 46) }.buttonStyle(.mr)
                        Button { if canEdit() { pick = "lib" } } label: { Text(I18n.t("공개 도면에서 선택")).frame(maxWidth: .infinity, minHeight: 46) }.buttonStyle(.mr)
                    }.frame(maxWidth: 280).padding(.top, 14)
                }.frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.vertical, 60)
            } else {
                let mw = min(500, max(0, availW))
                let mh: CGFloat = pic.map { mw * ($0.h / max(1, $0.w)) } ?? mw * 1.56
                let ox = (availW - mw) / 2
                let plan = shown(planOf(kind))
                let ghost = drag.flatMap { $0.mode == "new" ? MrDraw.rect($0.x0, $0.y0, $0.px, $0.py) : nil }
                ZStack(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        if let p = pic {
                            PicView(pic: p).clipShape(RoundedRectangle(cornerRadius: 12))
                                .shadow(color: p.photo ? .black.opacity(0.6) : .clear, radius: p.photo ? 7.5 : 0, y: p.photo ? 4 : 0)
                        }
                        Canvas { g, size in
                            drawShapeList(g, size, plan, look)
                            // 옛 #mrGhost — 새로 그리는 자리 (점선 테두리 · 옅은 바탕)
                            if let r = ghost {
                                let kx = size.width / 100, ky = size.height / 100
                                let rr = CGRect(x: CGFloat(r.0) * kx, y: CGFloat(r.1) * ky, width: CGFloat(r.2) * kx, height: CGFloat(r.3) * ky)
                                let gc = OldColor.of(0x4AD9FF, look)
                                g.fill(Path(rr), with: .color(gc.opacity(0.13)))
                                g.stroke(Path(rr), with: .color(gc), style: StrokeStyle(lineWidth: 2 / s, dash: [5 / s, 4 / s]))
                            }
                        }
                        // 옛 pinLayer
                        ForEach(Array(groups.enumerated()), id: \.offset) { gi, g in
                            if g.items.count > 1 && pm.clu != gi {
                                Text(String(g.items.count)).font(.bt(size: 12, weight: .bold)).foregroundStyle(.white)
                                    .frame(width: 28, height: 28).background(OldColor.of(0x2B3A4A, look), in: Circle())
                                    .overlay(Circle().stroke(Color.white.opacity(0.92), lineWidth: 2)).shadow(color: .black.opacity(0.5), radius: 3, y: 2)
                                    .position(x: CGFloat(g.x / 100) * mw, y: CGFloat(g.y / 100) * mh)
                            } else {
                                ForEach(Array(g.items.enumerated()), id: \.offset) { k, i in pinView(d, g, k, i, mw, mh, look) }
                            }
                        }
                    }
                    .frame(width: mw, height: mh, alignment: .topLeading)
                    .scaleEffect(s, anchor: .topLeading)
                    .offset(x: ox + tx, y: ty)
                    .allowsHitTesting(false)
                    PlanTouch(canPan: { s > 1 },
                              onPinch: { k, m in zoomAt(k, m.x - ox, m.y, mw, mh) },
                              onPan: { dd in tx += dd.width; ty += dd.height; clamp(mw, mh) },
                              onTap: { q in tap(q, groups, d, kind, ox, mw, mh) },
                              // ★ 그리는 중에는 핀을 찍지 않는다 — 도면을 누르면 도형 (옛 mrDrawBind)
                              drawing: { MrDraw.shared.on },
                              onDraw: { ph, q in drawEv(ph, q, kind, ox, mw, mh) })
                        .frame(width: availW, height: mh)
                    // 옛 .mrzoom — + − ⤢ 🖼 ⛵ 📚 (더 넣은 도면은 ✎ 🗑)
                    VStack(spacing: 4) {
                        MrZoomBtn(label: "+", desc: I18n.t("확대")) { zoomAt(1.5, mw / 2, mh / 2, mw, mh) }
                        MrZoomBtn(label: "−", desc: I18n.t("축소")) { zoomAt(1 / 1.5, mw / 2, mh / 2, mw, mh) }
                        MrZoomBtn(label: "⤢", desc: I18n.t("전체 보기")) { s = 1; tx = 0; ty = 0 }
                        MrZoomBtn(label: "🖼", desc: I18n.t("도면 사진 변경")) { if canEdit("잠금 상태에서는 도면을 바꿀 수 없습니다") { album = true } }
                        if !store.locked { MrZoomBtn(label: "⛵", desc: I18n.t("기본 도면에서 선택")) { pick = "builtin" } }
                        MrZoomBtn(label: "📚", desc: I18n.t("공개 도면에서 선택")) { if canEdit() { pick = "lib" } }
                        // 옛 dgPub[k] ? 🌐(비공개로) : dgRef[k] ? 🔒(공개하기) : 없음
                        if dg.recs[kind]?.b("pub") == true {
                            MrZoomBtn(label: "🌐", desc: I18n.t("비공개로 전환 (현재 공개 중)")) { Task { await setPublic(dg, kind, false) } }
                        } else if (dg.recs[kind]?.s("ref") ?? "").hasPrefix("lib:") {
                            MrZoomBtn(label: "🔒", desc: I18n.t("이 도면 공개하기")) { Task { await setPublic(dg, kind, true) } }
                        }
                        if !dg.fixed(kind) {
                            MrZoomBtn(label: "✎", desc: I18n.t("도면 이름 변경")) { if canEdit() { Task { await renameDg(dg, kind) } } }
                            MrZoomBtn(label: "🗑", desc: I18n.t("이 도면 삭제")) { if canEdit() { Task { await dropDg(d, dg, kind) } } }
                        }
                    }
                    .padding(.top, 8).padding(.trailing, 8 + ox)
                    .frame(width: availW, alignment: .topTrailing)
                }
                .frame(width: availW, height: mh, alignment: .topLeading)
                .modifier(ClipIf(on: s > 1))
                .onChange(of: pm.focus) { f in focusTo(f, mw, mh) }
                .onAppear { focusTo(pm.focus, mw, mh) }
                .task(id: JSONText.str(rec!.o)) { pic = await PicLoad.plan(rec!); focusTo(pm.focus, mw, mh) }
            }
        }
        .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 10)
        .onAppear { watch() }
        .onChange(of: store.cur) { _ in watch() }
        .fullScreenCover(isPresented: Binding(get: { pick != nil }, set: { if !$0 { pick = nil } })) {
            DgPick(kind: pick ?? "builtin", map: kind) { pick = nil }.modifier(LookRoot(theme: store.theme, size: store.size))
        }
        .photosPicker(isPresented: $album, selection: $items, maxSelectionCount: 1, matching: .images)
        .onChange(of: items) { l in
            guard let it = l.first else { return }
            items = []
            let key = kind, nm = dg.fixed(kind) ? nil : dg.name(kind)
            Task { if let b = try? await it.loadTransferable(type: Data.self) { await upload(b, key, nm) } else { Say.tell(I18n.t("사진을 불러오지 못했습니다"), kind: "bad") } }
        }
    }

    private func watch() { dgRecs.watch(store.boat?.id, "dgimgs"); lockers.watch(store.boat?.id, "lockers"); shapes.watch(store.boat?.id, "shapes") }

    // 옛 dgFocus — 그 핀을 가운데 두고 2.6배
    private func focusTo(_ f: CGPoint?, _ W: CGFloat, _ H: CGFloat) {
        guard let f, W > 0, H > 0, pic != nil else { return }
        s = 2.6; tx = W / 2 - (f.x / 100) * W * s; ty = H / 2 - (f.y / 100) * H * s; clamp(W, H)
        pm.focus = nil
    }

    @ViewBuilder private func pinView(_ d: Gear.Db, _ g: PinGroup, _ k: Int, _ i: J, _ W: CGFloat, _ H: CGFloat, _ look: String) -> some View {
        if let pp = PinMv.pinAt(d, i) {
            let sp = spread(g, k), xy = pinXY(pp)
            let px = CGFloat((xy.0 + sp.0) / 100) * W, py = CGFloat((xy.1 + sp.1) / 100) * H
            let on = pm.sel == i.id
            let ty2 = pinKindOf(i, cur)
            let ico = ty2 == "gear" ? gearIcon(d, i) : ty2 == "maint" ? "🔧" : (PIN_ICON[i.s("status") ?? ""] ?? "!")
            let sz: CGFloat = on ? 34 : 26
            Text(ico).font(.bt(size: on ? 16 : 13)).foregroundStyle(.white)
                .frame(width: sz, height: sz).background(OldColor.of(pinColor(d, i, cur, hub.vr), look), in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.92), lineWidth: 2))
                .shadow(color: .black.opacity(on ? 0.6 : 0.5), radius: on ? 4 : 3, y: 2)
                .position(x: px, y: py)
            if on {
                let st = ty2 == "repair" ? (RP_LABEL[i.s("status") ?? ""].map { I18n.t($0) } ?? "") : ""
                let nm = (i.s("name").flatMap { $0.isEmpty ? nil : $0 } ?? i.s("title").flatMap { $0.isEmpty ? nil : $0 }) ?? I18n.t("(이름 없음)")
                HStack(spacing: 5) {
                    Text(nm).foregroundStyle(.white)
                    if !st.isEmpty { Text(st).foregroundStyle(Color(red: 0x9A / 255, green: 0xA8 / 255, blue: 0xB6 / 255)) }
                }
                .font(.bt(size: 11)).lineLimit(1).fixedSize()
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(Color(red: 11 / 255, green: 16 / 255, blue: 23 / 255).opacity(0.86), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
                .position(x: px, y: py + 6 + 10)      // 옛 .mtip translate(-50%, 6px) — 핀 가운데에서 6 아래가 이름표 위끝
            }
        }
    }

    // 누른 자리 — 핀 · 묶음을 먼저, 아니면 핀 지정 (옛 pinTap · pinCluster · mrMapClick)
    private func tap(_ q: CGPoint, _ groups: [PinGroup], _ d: Gear.Db, _ kind: String, _ ox: CGFloat, _ W: CGFloat, _ H: CGFloat) {
        guard W > 0, H > 0 else { return }
        let lx = Double((q.x - ox - tx) / s), ly = Double((q.y - ty) / s)
        for (gi, g) in groups.enumerated().reversed() {
            if g.items.count > 1 && pm.clu != gi {
                if hypot(lx - g.x / 100 * Double(W), ly - g.y / 100 * Double(H)) <= 14 { pm.clu = pm.clu == gi ? nil : gi; pm.sel = nil; return }
                continue
            }
            for (k, i) in g.items.enumerated() {
                guard let pp = PinMv.pinAt(d, i) else { continue }
                let (dx, dy) = spread(g, k); let (x0, y0) = pinXY(pp)
                let px = (x0 + dx) / 100 * Double(W), py = (y0 + dy) / 100 * Double(H)
                if hypot(lx - px, ly - py) <= (pm.sel == i.id ? 17 : 13) {
                    // 옛 pinTap — 한 번 누르면 이름, 다시 누르면 열린다
                    if pm.sel == i.id { pm.sel = nil; pm.open = PinMv.Open(type: pinKindOf(i, cur), id: i.id) } else { pm.sel = i.id }
                    return
                }
            }
        }
        guard let tg = pm.target else { return }
        let x = (lx / Double(W) * 1000).rounded() / 10, y = (ly / Double(H) * 1000).rounded() / 10
        if x < 0 || x > 100 || y < 0 || y > 100 { return }
        let pin: [String: Any] = ["map": kind, "x": x, "y": y]
        pm.target = nil
        pm.setView(PinMv.subOf(tg.type), tg.back)     // 도면에서 시작했으면 도면에, 목록에서 왔으면 목록으로
        if tg.fresh {
            // 옛 pinNewRec — 이 자리에서 그 갈래의 빈 기록을 만든다 (창에서 취소하면 남기지 않는다)
            let k = tg.type == "repair" ? Kinds.repair : tg.type == "maint" ? Kinds.maint : Kinds.gear
            let o = k.fresh().with(["pin": pin])
            pm.open = PinMv.Open(type: tg.type, id: o.id, fresh: o)
        } else if let id = tg.id, let b = store.boat?.id {
            let coll = tg.type == "repair" ? "repair" : "maint"
            if let o = store.getRec(b, coll, id) {
                store.putRec(b, coll, o.with(["pin": pin, "_m": Int64(Date().timeIntervalSince1970 * 1000)]), push: true)
                pm.open = PinMv.Open(type: tg.type, id: id)
            }
        }
    }

    // 옛 uploadDg — 큰 도면은 창고로, 작은 사본(760)은 같이 남긴다 (인터넷이 없을 때 · 핀 그림)
    private func upload(_ b: Data, _ key: String, _ name: String?) async {
        guard let main = await Task.detached(operation: { Photos.resize(b, px: 1600, kb: 700) }).value else {
            Say.tell(I18n.t("사진을 읽지 못했습니다"), kind: "bad"); return
        }
        let small = await Task.detached(operation: { Photos.resize(b, px: 760) }).value
        let st = await Task.detached(operation: { await Photos.store([main]).photos.first }).value ?? main
        var o: [String: Any] = ["id": key]
        if st.hasPrefix("http") { o["url"] = st } else { o["img"] = st }
        if let small { o["small"] = small }
        if let name { o["name"] = name }
        // 앱 도면 창고 번호는 아직 없다 · 공개 안 함 (옛 dgRef[key]=null · dgPub[key]=false)
        store.put("dgimgs", J(o: o))
        // 도면은 앱 창고에 올린다. 그래야 백업이 번호만 갖고도 되살아난다.
        // 공개(남에게 보이기)는 따로 묻는다 — 기본은 '공개 안 함'이다.
        if DgLib.can() {
            let pub = await Say.ask(I18n.t("이 도면을 다른 사람도 사용할 수 있게 공개할까요?\n\n") +
                I18n.t("공개되는 것: 도면 그림, 제조사·모델, 내가 정한 도면 이름\n") +
                I18n.t("공개되지 않는 것: 배 이름, 물품 목록, 정비·항해·연락처 등 모든 기록\n\n") +
                I18n.t("\"취소\"를 눌러도 도면은 내 배에 그대로 적용됩니다.\n") +
                I18n.t("언제든 공개하거나 비공개로 전환할 수 있습니다."), ok: I18n.t("공개하기"))
            let bt = store.boat
            let def = [bt?.s("maker") ?? "", bt?.s("model") ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
            do {
                let id = try await DgLib.store(key, main, def.isEmpty ? "도면" : def, pub, bt)
                // 옛 dgArr — 창고 번호가 생기면 그림 대신 번호(ref:'lib:…')와 작은 사본만 남는다
                var r: [String: Any] = ["id": key, "ref": "lib:" + id]
                if let small { r["small"] = small }
                if pub { r["pub"] = true }
                if let name { r["name"] = name }
                store.put("dgimgs", J(o: r))
            } catch {
                // 못 올려도 그림은 이미 기기에 있다 — 다음에 다시 시도한다
                Say.tell(I18n.t("도면은 이 기기에 저장했습니다.\n클라우드에 올리지 못했습니다: ") + error.localizedDescription, kind: "bad")
            }
        }
    }
    // 옛 dgSetPublic — 공개 목록에 띄울지 여부만 바꾼다 (창고에서 빼는 것이 아니다)
    private func setPublic(_ dg: DgList, _ k: String, _ on: Bool) async {
        let r = dg.recs[k]
        let ref = r?.s("ref") ?? ""
        let id = ref.hasPrefix("lib:") ? String(ref.dropFirst(4)).trimmingCharacters(in: .whitespaces) : ""
        if id.isEmpty { Say.tell(I18n.t("아직 클라우드에 올라가지 않은 도면입니다")); return }
        if !DgLib.can() { Say.tell(I18n.t("로그인한 상태에서만 바꿀 수 있습니다")); return }
        do {
            try await DgLib.setPublic(id, on)
            var o = r?.o ?? ["id": k]
            o["pub"] = nil
            if on { o["pub"] = true }
            store.put("dgimgs", J(o: o))
            Say.tell(on ? I18n.t("공개했습니다. 다른 사용자가 \"공개 도면에서 선택\"으로 사용할 수 있습니다.")
                : I18n.t("비공개로 전환했습니다.\n이미 가져간 사용자의 도면은 그대로 남습니다."), kind: "good")
        } catch { Say.tell(I18n.t("변경하지 못했습니다: ") + error.localizedDescription, kind: "bad") }
    }
    // 옛 dgAdd — 이름부터. 열쇠는 겹치면 안 된다 — 시각+난수 (옛 dgNewKey)
    private func addDg() async {
        guard let v = await Say.askText(I18n.t("도면 이름"), "", ph: I18n.t("예: 전기 배선도"), ok: I18n.t("확인"), warn: false) else { return }
        let n = v.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { Say.tell(I18n.t("이름을 입력해 주세요.")); return }
        let key = "d" + String(Int64(Date().timeIntervalSince1970 * 1000), radix: 36) + String(String(Int.random(in: 46656...1679615), radix: 36).suffix(3))
        store.put("dgimgs", J(o: ["id": key, "name": n]))
        setKind(key)                                 // 바로 그 도면으로 — 그림을 올리라고
    }
    private func renameDg(_ dg: DgList, _ k: String) async {
        guard let v = await Say.askText(I18n.t("도면 이름"), dg.name(k), ph: dg.name(k), ok: I18n.t("확인"), warn: false) else { return }
        let n = v.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { Say.tell(I18n.t("이름을 입력해 주세요.")); return }
        store.put("dgimgs", (dg.recs[k] ?? J(o: ["id": k])).with(["name": n]))
    }
    // 옛 dgDrop — 지우기 전에 그 도면에 찍힌 핀이 몇인지 말한다 · 되돌리기
    private func dropDg(_ d: Gear.Db, _ dg: DgList, _ k: String) async {
        if dg.fixed(k) { Say.tell(I18n.t("평면도와 측면도는 지울 수 없습니다.")); return }
        let name = dg.name(k)
        var seen = Set<String>(); var n = 0
        for x in Gear.gearRows(d) + d.maint + d.repair where seen.insert(x.id).inserted { if Val.str(PinMv.pinAt(d, x)?["map"]) == k { n += 1 } }
        let msg = I18n.tsub("「{name}」 도면을 삭제합니다.", ["name": name])
            + (n > 0 ? "\n\n" + I18n.tsub("이 도면에 표시한 핀 {n}개도 함께 표시되지 않습니다.", ["n": n]) : "")
            + "\n\n" + I18n.t("「되돌리기」로 복원할 수 있습니다.")
        guard await Say.ask(msg, ok: I18n.t("삭제"), warn: true), let rec = dg.recs[k] else { return }
        store.purge("dgimgs", [rec])
        pm.kind = dg.keys[0]
        Say.snack(I18n.tsub("「{name}」 도면을 삭제했습니다.", ["name": name]), "good", act: (I18n.t("되돌리기"), { Store.shared.put("dgimgs", rec) }))
    }
}

// 옛 .mrzoom button — 32×32 · 둥근 8 · #2A3B4C 테두리 · rgba(11,16,23,.82) 바탕 · #DFE6EE 글씨 16
private struct MrZoomBtn: View {
    let label: String; let desc: String; let run: () -> Void
    var body: some View {
        Button(action: run) {
            Text(label).font(.bt(size: 16)).foregroundStyle(Color(red: 0xDF / 255, green: 0xE6 / 255, blue: 0xEE / 255))
                .frame(width: 32, height: 32)
                .background(Color(red: 11 / 255, green: 16 / 255, blue: 23 / 255).opacity(0.82), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(red: 0x2A / 255, green: 0x3B / 255, blue: 0x4C / 255), lineWidth: 1))
        }.buttonStyle(.plain).accessibilityLabel(desc)
    }
}

/**
 * 기록 창의 「도면」 줄 (옛 openMR pinBtns — 정기점검 · 장비 · 수리)
 *   핀 지정 / 핀 이동 · 핀 삭제 · 도면에서 보기
 *   onLeave — 지금 고친 것을 저장하고 창을 닫는다 (옛 앱 창은 고치는 그대로 저장됐다)
 */
struct PinRow: View {
    let type: String; let o: J; let edit: Bool; let set: (J) -> Void; let onLeave: () -> Void
    @ObservedObject private var gh = GearHub.shared
    @ObservedObject private var store = Store.shared
    @StateObject private var dgRecs = RecList()
    @StateObject private var lockers = RecList()
    var body: some View {
        let pin = o.o["pin"] as? [String: Any]
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) { Text(I18n.t("도면")).font(.bt(size: 13)).foregroundStyle(Sem.cur.muted); HelpBtn(key: "pin") }
            HStack(spacing: 8) {
                if edit {
                    Button(I18n.t(pin != nil ? "핀 이동" : "핀 지정")) {
                        let dg = DgList.of(dgRecs.rows, lockers.rows)
                        // 옛 pinStart — 도면이 한 장도 없으면 찍을 자리가 없다. 빈 화면을 띄우지 말고 말해 준다
                        if !dg.has("plan") && !dg.has("side") {
                            Say.tell(I18n.t("먼저 도면을 추가해 주세요.\n\n도면 화면에서 기본 도면을 선택하거나 사진을 올릴 수 있습니다."), big: true); return
                        }
                        // ★ 기본값이 측면도인데 측면도까지 올린 사람은 드물다
                        let k = PinMv.shared.kind
                        if !dg.has(k) { PinMv.shared.kind = k == "side" ? "plan" : "side" }
                        guard !o.id.isEmpty else { return }
                        let id = o.id
                        onLeave()
                        PinMv.shared.start(type, id)
                    }.buttonStyle(.mr)
                }
                if pin != nil {
                    if edit { Button(I18n.t("핀 삭제")) { set(o.with(["pin": NSNull()])) }.buttonStyle(.mr) }
                    Button(I18n.t("도면에서 보기")) {
                        guard let pp = PinMv.pinAt(gh.db, o), !o.id.isEmpty else { return }
                        let id = o.id
                        onLeave()
                        PinMv.shared.show(type, id, pp)
                    }.buttonStyle(.mr)
                }
            }
        }
        .onAppear { dgRecs.watch(store.boat?.id, "dgimgs"); lockers.watch(store.boat?.id, "lockers") }
    }
}
