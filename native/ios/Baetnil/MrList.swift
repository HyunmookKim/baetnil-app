import SwiftUI

// ── 정기점검 · 수리목록 목록 — 안드로이드 MrList.kt 와 같다
//   (옛 앱 renderMaintList · maintCounts · maintFilter · setMaintMode · grpFold · toggleGrp · renderRepairList · RP_ORDER ·
//    toggleDone · mrFindQ · mrFindBox · mrFindHit)
@MainActor
final class MrList: ObservableObject {
    static let shared = MrList()
    @Published var mode = "all"                      // 옛 maintMode — all · late · soon
    @Published var q: [String: String] = [:]         // 옛 mrFindQ — 칸마다 찾는 말
    @Published var fold: Set<String> = MrList.load() // 옛 grpFold (bt_gfold)

    // 옛 gearFold · toggleGearGrp — 장비 목록의 접기는 정비 목록과 따로 기억한다 (bt_gfold_gear)
    @Published var gfold: Set<String> = MrList.loadG()
    private static func loadG() -> Set<String> {
        let o = JSONText.obj(UserDefaults.standard.string(forKey: "bt_gfold_gear") ?? "{}")
        return Set(o.filter { ($0.value as? Bool) == true }.map { $0.key })
    }
    func toggleGear(_ g: String) {
        if gfold.contains(g) { gfold.remove(g) } else { gfold.insert(g) }
        var o: [String: Any] = [:]
        for g in gfold { o[g] = true }
        UserDefaults.standard.set(JSONText.str(o), forKey: "bt_gfold_gear")
    }
    // 옛 renderGear — 계통마다 묶음(GEAR_SYS 차례, 맨 끝 「기타」), 안은 이름 차례. 찾는 중에는 접어 둔 계통도 편다
    func gearSecs(_ rows: [J]) -> [RecSec] {
        let q = (self.q["gear"] ?? "").trimmingCharacters(in: .whitespaces)
        let d = GearHub.shared.db, vr = VRHub.shared.vr
        return (Gear.SYS + ["기타"]).filter { sy in rows.contains { Gear.sysOf($0) == sy } }.map { sy in
            let arr = rows.filter { Gear.sysOf($0) == sy }.sorted { Gear.label($0).compare(Gear.label($1), locale: Locale(identifier: "ko")) == .orderedAscending }
            let st = arr.map { Gear.state(d, $0.id, vr).k }
            let closed = q.isEmpty && gfold.contains(sy)
            return RecSec(id: "gs:" + sy, name: I18n.t(sy), closed: closed, red: st.filter { $0 == "late" }.count,
                          yel: st.filter { $0 == "soon" }.count, n: arr.count, rows: closed ? [] : arr, tap: { MrList.shared.toggleGear(sy) })
        }
    }
    private static func load() -> Set<String> {
        let o = JSONText.obj(UserDefaults.standard.string(forKey: "bt_gfold") ?? "{}")
        return Set(o.filter { ($0.value as? Bool) == true }.map { $0.key })
    }
    func toggle(_ g: String) {
        if fold.contains(g) { fold.remove(g) } else { fold.insert(g) }
        var o: [String: Any] = [:]
        for g in fold { o[g] = true }
        UserDefaults.standard.set(JSONText.str(o), forKey: "bt_gfold")
    }
    // 옛 mrFindHit — 이름 · 제목 · 메모 · 제조사 · 모델 · 계통 … 과 이어진 장비 이름. 띄어 쓴 말이 다 걸려야 한다
    static func hitQ(_ o: J, _ q: String) -> Bool {
        let qq = q.trimmingCharacters(in: .whitespaces).lowercased()
        if qq.isEmpty { return true }
        var see: [String] = ["name", "title", "note", "memo", "maker", "model", "sn", "grp", "sys", "kind", "label", "manual"].compactMap { o.s($0) }.filter { !$0.isEmpty }
        if let g = Gear.gearOf(GearHub.shared.db, o.s("gearId")) { see.append(Gear.label(g)) }
        let hay = see.joined(separator: " ").lowercased()
        return qq.split(separator: " ").allSatisfy { hay.contains($0) }
    }
    private static func days(_ o: J) -> Int? { Logic.mStatus(o, VRHub.shared.vr).days }
    static func late(_ o: J) -> Bool { (days(o) ?? 0) < 0 && days(o) != nil }
    static func soon(_ o: J) -> Bool { guard let d = days(o) else { return false }; return d >= 0 && d <= Logic.soonDays(o) }
    static func hitMaint(_ o: J, _ m: String, _ q: String) -> Bool {
        let ok = m == "late" ? late(o) : m == "soon" ? soon(o) : true
        return ok && hitQ(o, q)
    }
    // 계통마다 묶음 — 머리줄(접기 · 빨강 · 노랑 · 개수), 안은 남은 날이 적은 것부터
    func maintSecs(_ rows: [J]) -> [RecSec] {
        // 옛 renderMaintList — 계통 차례는 allGrps (선종 차례 → 기록에만 있는 것 → 기타), 계통이 빈 것은 맨 끝
        var order = BoatType.allGrps(Store.shared.boat?.s("type"), rows).filter { g in rows.contains { ($0.s("grp") ?? "") == g } }
        if rows.contains(where: { ($0.s("grp") ?? "").isEmpty }) { order.append("") }
        return order.map { g in
            let arr = rows.filter { ($0.s("grp") ?? "") == g }.sorted { a, b in
                let da = MrList.days(a), db = MrList.days(b)
                if da == nil && db == nil { return (a.s("name") ?? "") < (b.s("name") ?? "") }
                guard let x = da else { return false }
                guard let y = db else { return true }
                return x < y
            }
            let closed = mode == "all" && fold.contains(g)
            return RecSec(id: "g:" + g, name: g.isEmpty ? " " : I18n.t(g), closed: closed, red: arr.filter { MrList.late($0) }.count,
                          yel: arr.filter { MrList.soon($0) }.count, n: arr.count, rows: closed ? [] : arr, tap: { MrList.shared.toggle(g) })
        }
    }
    // 고장 · 진행 중이 위, 완료된 수리는 접어 둔다(찾는 중에는 편다)
    func repairSecs(_ rows: [J], _ showDone: Bool) -> [RecSec] {
        let q = self.q["repair"] ?? ""
        let rk = ["open": 0, "progress": 1]
        let open = rows.filter { $0.s("status") != "done" }.sorted { a, b in
            let x = rk[a.s("status") ?? ""] ?? 0, y = rk[b.s("status") ?? ""] ?? 0
            return x != y ? x < y : (a.s("created") ?? "") > (b.s("created") ?? "")
        }
        let done = rows.filter { $0.s("status") == "done" }.sorted { ($0.s("doneDate") ?? "") > ($1.s("doneDate") ?? "") }
        var out = [RecSec(id: "open", note: open.isEmpty ? (q.isEmpty ? "진행 중인 항목이 없습니다" : "검색 결과 없음") : "", rows: open)]
        if !done.isEmpty {
            let on = showDone || !q.isEmpty
            out.append(RecSec(id: "done", name: I18n.t("완료된 수리"), closed: !on, n: done.count, rows: on ? done : [], tap: { PinMv.shared.showDone.toggle() }))
        }
        return out
    }
}

// 정기점검 머리 — 전체 · 기한 초과 · 임박 (있을 때만) · 찾기
struct MaintHead: View {
    let all: [J]
    @ObservedObject private var ml = MrList.shared
    @ObservedObject private var hub = VRHub.shared
    var body: some View {
        if !all.isEmpty {
            let late = all.filter { MrList.late($0) }.count, soon = all.filter { MrList.soon($0) }.count
            VStack(alignment: .leading, spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        chip(I18n.t("전체") + " \(all.count)", "all", .primary)
                        if late > 0 { chip(I18n.t("기한 초과") + " \(late)", "late", Sem.cur.red) }
                        if soon > 0 { chip(I18n.t("임박") + " \(soon)", "soon", Sem.cur.amber) }
                    }
                }
                MrFindBox(kind: "maint")
            }.padding(.top, 8)
        }
    }
    private func chip(_ s: String, _ m: String, _ c: Color) -> some View {
        Button { ml.mode = m } label: { Text(s).foregroundStyle(c) }.buttonStyle(.bordered).tint(ml.mode == m ? Color.accentColor : Color.gray)
    }
}

// 옛 mrFindBox — 「찾기」 한 칸
struct MrFindBox: View {
    let kind: String
    @ObservedObject private var ml = MrList.shared
    var body: some View {
        TextField(I18n.t("찾기"), text: Binding(get: { ml.q[kind] ?? "" }, set: { ml.q[kind] = $0 }))
            .font(.system(size: 16)).textFieldStyle(.roundedBorder)
    }
}

struct MaintRecScreen: View {
    @ObservedObject private var ml = MrList.shared
    @ObservedObject private var hub = VRHub.shared
    var body: some View {
        let m = ml.mode, q = ml.q["maint"] ?? ""
        RecScreen(k: Kinds.maint, header: { all in
            // 옛 renderMaintList — 정기점검이 하나도 없으면 머리줄 없이 빈 화면 안내만
            let mine = all.filter(Kinds.maint.match)
            return mine.isEmpty ? AnyView(EmptyView()) : AnyView(MaintHead(all: mine)) }, hit: { MrList.hitMaint($0, m, q) },
                  noHit: !q.isEmpty ? "검색 결과 없음" : m != "all" ? "해당하는 항목이 없습니다" : "",
                  sections: { MrList.shared.maintSecs($0) })
            .onAppear { Store.shared.normalizeMaint() }      // 옛 renderMaintList — normalizeMaint()
    }
}

// 옛 renderMLog — 찾기 칸 (mrFindBox('mlog'))
struct MlogRecScreen: View {
    @ObservedObject private var ml = MrList.shared
    var body: some View {
        let q = ml.q["mlog"] ?? ""
        // 옛 renderMLog — 정비수첩이 하나도 없으면 찾기 칸 없이 빈 화면 안내만
        RecScreen(k: Kinds.mlog, header: { all in all.contains(where: Kinds.mlog.match) ? AnyView(MrFindBox(kind: "mlog")) : AnyView(EmptyView()) }, hit: { MrList.hitQ($0, q) },
                  noHit: q.isEmpty ? "" : "검색 결과 없음")
    }
}
// 옛 renderGear — 찾기 · 계통마다 묶음(접기, bt_gfold_gear)
struct GearRecScreen: View {
    @ObservedObject private var ml = MrList.shared
    var body: some View {
        let q = ml.q["gear"] ?? ""
        // 옛 renderGear — 장비가 하나도 없으면 찾기 칸 없이 빈 화면 안내만
        RecScreen(k: Kinds.gear, header: { all in all.contains(where: Kinds.gear.match) ? AnyView(MrFindBox(kind: "gear")) : AnyView(EmptyView()) }, hit: { MrList.hitQ($0, q) },
                  noHit: q.isEmpty ? "" : "검색 결과 없음", sections: { MrList.shared.gearSecs($0) })
    }
}
struct RepairRecScreen: View {
    @ObservedObject private var ml = MrList.shared
    @ObservedObject private var pm = PinMv.shared
    var body: some View {
        let q = ml.q["repair"] ?? "", sd = pm.showDone
        RecScreen(k: Kinds.repair, header: { _ in AnyView(MrFindBox(kind: "repair")) }, hit: { MrList.hitQ($0, q) },
                  noHit: q.isEmpty ? "" : "검색 결과 없음", sections: { MrList.shared.repairSecs($0, sd) })
    }
}
