import SwiftUI

// ── 리뷰 목록의 찾아 들어오는 문 다섯 개 — 안드로이드 ReviewUi.kt 와 같다
//   (옛 앱 partsDoors · partsFind · idxKeys · idxMine · myProdKeys · myKinds · rvDoor · rvOpen · setRvDoor · rvDoorOpen)
@MainActor
final class RvDoor: ObservableObject {
    static let shared = RvDoor()
    struct N { let k: String; let n: Int }
    struct D { let prod: [N]; let kind: [N]; let sys: [N]; let mine: Int; let all: Int }
    @Published var door: (String, String)? = nil      // ("mine","1") · ("kind", 값) …
    @Published var open = ""

    private static func keys(_ x: J) -> (String, String, String) {
        (Pub.prodKey(x.s("maker"), x.s("model")), (x.s("kind") ?? "").trimmingCharacters(in: .whitespaces), (x.s("sys") ?? "").trimmingCharacters(in: .whitespaces))
    }
    private static func mineSets() -> (Set<String>, Set<String>) {
        let g = Gear.gearAll(GearHub.shared.db)
        let p = Set(g.map { Pub.prodKey($0.s("maker"), $0.s("model")) }.filter { !$0.isEmpty })
        let k = Set(g.map { ($0.s("kind") ?? "").trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        return (p, k)
    }
    private static func mine(_ x: J, _ s: (Set<String>, Set<String>)) -> Bool {
        let (p, k, _) = keys(x)
        return (!p.isEmpty && s.0.contains(p)) || (!k.isEmpty && s.1.contains(k))
    }
    static func doors(_ rows: [J]) -> D {
        var prod: [String: Int] = [:], kind: [String: Int] = [:], sys: [String: Int] = [:]
        let ms = mineSets(); var m = 0
        for x in rows {
            let (p, k, s) = keys(x)
            if !p.isEmpty { prod[p, default: 0] += 1 }
            if !k.isEmpty { kind[k, default: 0] += 1 }
            if !s.isEmpty { sys[s, default: 0] += 1 }
            if mine(x, ms) { m += 1 }
        }
        func list(_ o: [String: Int]) -> [N] { o.map { N(k: $0.key, n: $0.value) }.sorted { $0.n != $1.n ? $0.n > $1.n : $0.k < $1.k } }
        return D(prod: list(prod), kind: list(kind), sys: list(sys), mine: m, all: rows.count)
    }
    static func hit(_ x: J, _ d: (String, String)?) -> Bool {
        guard let d else { return true }
        let (p, k, s) = keys(x)
        switch d.0 {
        case "mine": return mine(x, mineSets())
        case "prod": return p == d.1
        case "kind": return k == d.1
        case "sys": return s == d.1
        default: return true
        }
    }
    func set(_ k: String, _ v: String) { door = (!k.isEmpty && !v.isEmpty) ? (k, v) : nil; if k.isEmpty { open = "" } }
    func toggle(_ k: String) { open = open == k ? "" : k }
    // 잘 채운 것이 위로. 같으면 최근 것이 위로 (옛 renderReviews · rvFull — 광고 글은 아래로)
    nonisolated static func full(_ r: J) -> Int {
        var n = 0
        if (r.n("stars") ?? 0) >= 1 { n += 1 }
        if !(r.s("used") ?? "").isEmpty { n += 1 }
        if (r.s("text") ?? "").trimmingCharacters(in: .whitespacesAndNewlines).count >= 20 { n += 1 }
        if !(r.s("bad") ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { n += 1 }
        if !r.arr("photos").isEmpty { n += 1 }
        return n
    }
    nonisolated static func order(_ l: [J]) -> [J] {
        l.sorted { a, b in
            let fa = full(a), fb = full(b)
            return fa != fb ? fa > fb : (a.s("date") ?? "") > (b.s("date") ?? "")
        }
    }
    // 줄 밑 — 후기 앞 60자(없으면 「아직 작성하지 않았습니다」), 그 밑에 사용 기간 · 재구매 · 가격 · 사진 수
    static func sub(_ r: J, _ boat: J?) -> String {
        var out: [String] = []
        if let u = r.s("used"), !u.isEmpty { out.append(Oth.rvUsedName(u)) }
        if let a = r.o["again"] as? Bool { out.append(I18n.t(a ? "재구매 의사 있음" : "재구매 의사 없음")) }
        if let n = Pub.rvPrice(r.o["price"]) {
            let f = NumberFormatter(); f.numberStyle = .decimal
            out.append((f.string(from: NSNumber(value: n)) ?? String(n)) + I18n.t((r.s("cur") ?? "").isEmpty ? "원" : r.s("cur")!))
        }
        let np = r.arr("photos").count
        if np > 0 { out.append(I18n.tsub("사진 {n}", ["n": np])) }
        let txt = (r.s("text") ?? "").isEmpty ? I18n.t("아직 작성하지 않았습니다") : String((r.s("text") ?? "").prefix(60))
        let tags = out.filter { !$0.isEmpty }.joined(separator: " · ")
        return tags.isEmpty ? txt : txt + "\n" + tags
    }
    // 이름 옆 — 별점 · 배 리뷰 표시 · 장비 이름
    static func chips(_ r: J, _ boat: J?) -> [(String, String)] {
        var out: [(String, String)] = []
        let st = r.n("stars") ?? 0
        if st > 0 { out.append((Gear.rvStarText(st), "")) }
        if Pub.isBoatRv(r.o) { out.append((I18n.t("배"), "")) }
        if let g = Gear.gearOf(GearHub.shared.db, r.s("gearId")) { out.append((Gear.label(g), "")) }
        return out
    }
}

struct ReviewHead: View {
    let all: [J]
    @ObservedObject private var rd = RvDoor.shared
    @ObservedObject private var gh = GearHub.shared
    private static let NAME = ["prod": "제품", "kind": "부품 종류", "sys": "계통"]

    var body: some View {
        if !all.isEmpty {
            let d = RvDoor.doors(all)
            VStack(alignment: .leading, spacing: 4) {
                ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 6) { doorRow(d) } }
                let l = rd.open == "prod" ? d.prod : rd.open == "kind" ? d.kind : rd.open == "sys" ? d.sys : []
                if !l.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 6) { valRow(l) } }
                }
            }.padding(.top, 8)
        }
    }

    @ViewBuilder private func doorRow(_ d: RvDoor.D) -> some View {
        chip(I18n.t("전체") + " \(d.all)", rd.door == nil) { rd.set("", "") }
        if d.mine > 0 { chip(I18n.t("내 배 관련") + " \(d.mine)", rd.door?.0 == "mine") { rd.set("mine", "1") } }
        ForEach([("kind", d.kind), ("sys", d.sys), ("prod", d.prod)].filter { !$0.1.isEmpty }, id: \.0) { k, l in
            let arrow = rd.open == k ? "▴" : "▾"
            chip(I18n.t(Self.NAME[k] ?? k) + " \(l.count) " + arrow, rd.open == k || rd.door?.0 == k) { rd.toggle(k) }
        }
    }

    @ViewBuilder private func valRow(_ l: [RvDoor.N]) -> some View {
        ForEach(Array(l.prefix(8)), id: \.k) { x in
            let lab = rd.open == "prod" ? Pub.rvTitle(all.first { Pub.prodKey($0.s("maker"), $0.s("model")) == x.k }?.o) : I18n.t(x.k)
            chip(lab + " \(x.n)", rd.door?.0 == rd.open && rd.door?.1 == x.k) { rd.set(rd.open, x.k) }
        }
        if l.count > 8 { Text(I18n.tsub("외 {n}", ["n": l.count - 8])).font(.system(size: 13)).foregroundStyle(Sem.cur.muted) }
    }

    private func chip(_ s: String, _ on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(s, action: go).buttonStyle(.bordered).tint(on ? Color.accentColor : Color.gray).font(.system(size: 14))
    }
}

struct ReviewRecScreen: View {
    @ObservedObject private var rd = RvDoor.shared
    var body: some View {
        let d = rd.door
        RecScreen(k: Kinds.review, header: { all in AnyView(ReviewHead(all: all)) }, hit: { RvDoor.hit($0, d) },
                  noHit: d == nil ? "" : "해당하는 리뷰가 없습니다")
    }
}
