import SwiftUI

/*
 * ★ 낚시배 항해일지 — 안드로이드 FishUi.kt 와 같다
 *   (옛 앱 isFishing · tideRow · catchBox · fishRows · fishOf · fishField · catchAdd · catchN · catchCm · catchDel · catchTotal 그대로)
 *   · 낚시배일 때만 출발 칸 위에 물때(서해식 · 남해식 · 일본식 · 사리·조금)와 출조 전체 조과가 붙는다.
 *   · 중간 기록의 종류가 「포인트」 면 수심 · 수온 · 미끼 · 채비 · 잡은 것(어종을 누르면 한 마리씩, 가장 큰 것의 길이 cm).
 *   · 마릿수는 눌러서 센다 — 배 위에서 장갑 끼고 숫자를 타이핑할 수는 없다.
 */
@MainActor
enum Fish {
    static let SPECIES = ["광어", "우럭", "참돔", "감성돔", "농어", "갈치", "고등어", "삼치", "부시리", "방어", "한치", "오징어", "갑오징어", "주꾸미", "문어", "아나고", "기타"]
    static let BAITS = ["미꾸라지", "오징어살", "새우", "갯지렁이", "크릴", "메탈지그", "인치쿠", "타이라바", "에기", "웜"]
    static let RIGS = ["다운샷", "외줄", "편대", "카드채비", "지깅", "타이라바", "에깅", "텐야", "흘림", "원투"]
    static func isFishing(_ b: J?) -> Bool { Leg.boatType(b) == "fishing" }
    // 옛 fishOf — 없으면 빈 것
    static func of(_ g: J?) -> J {
        let f = g?.o["fish"] as? [String: Any] ?? [:]
        return J(o: ["depth": f["depth"] ?? "", "temp": f["temp"] ?? "", "bait": f["bait"] ?? "", "rig": f["rig"] ?? "", "catches": f["catches"] as? [Any] ?? []])
    }
    static func catches(_ f: J) -> [J] { f.arr("catches").compactMap { ($0 as? [String: Any]).map { J(o: $0) } } }
    static func nOf(_ c: J) -> Int { Int(c.n("n") ?? 0) }
    static func cmOf(_ c: J) -> Double { c.n("cm") ?? 0 }
    // 옛 catchTotal — 출조 전체의 어종별 합계 (포인트 여러 곳을 모은다)
    struct Sum { let sp: String; let n: Int; let cm: Double }
    static func total(_ o: J) -> [Sum] {
        var order: [String] = []; var m: [String: Sum] = [:]
        for g in Leg.logs(o) { for c in catches(of(g)) {
            let sp = (c.s("sp") ?? "").trimmingCharacters(in: .whitespaces); if sp.isEmpty { continue }
            let cur = m[sp] ?? Sum(sp: sp, n: 0, cm: 0); if m[sp] == nil { order.append(sp) }
            m[sp] = Sum(sp: sp, n: cur.n + nOf(c), cm: max(cur.cm, cmOf(c)))
        } }
        return order.compactMap { m[$0] }.filter { $0.n > 0 }.sorted { $0.n > $1.n }
    }
    static func count(_ o: J) -> Int { total(o).reduce(0) { $0 + $1.n } }
    static func putFish(_ o: J, _ lid: String, _ f: (J) -> J) -> J { Leg.putLog(o, lid) { g in g.with(["fish": f(of(g)).o]) }.with(["seed": false]) }
}

private struct ChipGrid<C: View>: View {
    let items: [String]; @ViewBuilder let cell: (String) -> C
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], alignment: .leading, spacing: 6) { ForEach(items, id: \.self) { cell($0) } }
    }
}

// 옛 tideRow — 물때 + (고칠 때) 부르는 법 고르기와 설명
struct TideRow: View {
    let o: J; let edit: Bool
    @ObservedObject private var st = Store.shared
    var body: some View {
        let date = String((o.s("date") ?? "").prefix(10))
        if !date.isEmpty {
            let style = Moon.tideStyle(st.boat)
            let nm = Moon.tideName(date, style), mk = Moon.tideMark(date, style)
            // 옛 tideRow — .mrrow(.mrlbl 물때 · b.mrv · .chip.notice · .mrv2 음력) · 고칠 때 빈 .mrlbl + .tchip 넷 · .mrm(padding 0 0 8 74 · #7b8794)
            let lk = st.theme
            VStack(alignment: .leading, spacing: 0) {
                MrRowV(label: I18n.t("물때"), look: lk) {
                    Text(nm.isEmpty ? "—" : nm).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, lk))
                    if !mk.isEmpty { OChip(s: mk, kind: "notice") }
                    Text(I18n.tsub("음력 {d}일", ["d": Moon.lunarDay(date)])).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, lk))
                    Spacer(minLength: 0)
                } under: { EmptyView() }
                if edit {
                    MrRowV(label: " ", look: lk) {
                    FlowWrap(sp: 6) {
                        ForEach([("west", "서해식"), ("south", "남해식"), ("jp", "일본식"), ("sn", "사리·조금")], id: \.0) { k, l in
                            Button(I18n.t(l)) { if let b = st.boat { st.saveBoat(b.with(["tideStyle": k])) } }
                                .buttonStyle(OldTab(on: style == k, look: Store.shared.theme)).font(.bt(size: 12.5))   // 옛 .tchip
                        }
                    }
                    } under: { EmptyView() }
                    Text(I18n.t("지역마다 부르는 법이 다릅니다. 서해는 조금 다음이 무시, 남해는 바로 1물입니다.") + "\n"
                         + I18n.t("일본은 大潮·中潮·小潮·長潮·若潮 다섯 가지로 부릅니다. 공식 기준표가 없어 자료마다 하루쯤 다를 수 있습니다.") + "\n"
                         + I18n.t("음력 날짜는 달의 삭(朔) 시각으로 계산합니다.")).font(.bt(size: 12)).lineSpacing(3).foregroundStyle(OldColor.of(0x7B8794, lk)).padding(.leading, 74).padding(.bottom, 8)
                }
            }
        }
    }
}

// 옛 catchBox — 출조 전체 조과
struct CatchBox: View {
    let o: J; let edit: Bool
    var body: some View {
        let tot = Fish.total(o)
        // 옛 catchBox — .mrrow(.mrlbl 조과 · .mrm #7b8794 또는 b.mrv 총 · .mrv2 종) · .fchips(padding 0 12 10)
        let lk = Store.shared.theme
        VStack(alignment: .leading, spacing: 0) {
            MrRowV(label: I18n.t("조과"), look: lk) {
                if tot.isEmpty { Text(I18n.t(edit ? "포인트에서 어종을 누르면 여기에 표시됩니다" : "기록 없음")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, lk)).frame(maxWidth: .infinity, alignment: .leading) }
                else {
                    Text(I18n.tsub("총 {n}마리", ["n": Fish.count(o)])).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, lk))
                    Text(I18n.tsub("{n}종", ["n": tot.count])).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, lk))
                    Spacer(minLength: 0)
                }
            } under: { EmptyView() }
            if !tot.isEmpty {
                ChipGrid(items: tot.map { x in I18n.t(x.sp) + " " + I18n.tsub("{n}마리", ["n": x.n]) + (x.cm > 0 ? " · " + I18n.t("최대") + " " + Leg.numS(x.cm) + "cm" : "") }) { OChip(s: $0) }
                    .padding(.horizontal, 12).padding(.top, 7).padding(.bottom, 10)
            }
        }
    }
}

// 옛 fishRows — 포인트 한 곳: 수심 · 수온 · 미끼 · 채비 · 잡은 것
struct FishRows: View {
    let o: J; let lid: String; let edit: Bool; let set: (J) -> Void
    @State private var ref = LegRef()
    @State private var other = false
    private var cur: J { ref.o ?? o }
    private func put(_ fn: (J) -> J) { let x = Fish.putFish(cur, lid, fn); ref.o = x; set(x) }
    // 옛 catchAdd — 있던 어종이면 한 마리 더, 없으면 새 줄
    private func add(_ nm0: String) {
        let nm = nm0.trimmingCharacters(in: .whitespaces); if nm.isEmpty { return }
        put { ff in
            var l = Fish.catches(ff)
            if let i = l.firstIndex(where: { $0.s("sp") == nm }) { l[i] = l[i].with(["n": Fish.nOf(l[i]) + 1]) }
            else { l.append(J(o: ["id": Store.newId(), "sp": nm, "n": 1, "cm": ""])) }
            return ff.with(["catches": l.map { $0.o }])
        }
    }
    private func cput(_ cid: String, _ fn: (J) -> J?) {
        put { ff in ff.with(["catches": Fish.catches(ff).compactMap { $0.id == cid ? fn($0) : $0 }.map { $0.o }]) }
    }
    var body: some View {
        let _ = { ref.o = o }()
        let f = Fish.of(Leg.logOf(o, lid))
        let cs = Fish.catches(f)
        if !edit {
            let info = [f.s("depth").flatMap { $0.isEmpty ? nil : $0 + "m" }, f.s("temp").flatMap { $0.isEmpty ? nil : $0 + "℃" },
                        f.s("bait").flatMap { $0.isEmpty ? nil : $0 }, f.s("rig").flatMap { $0.isEmpty ? nil : $0 }].compactMap { $0 }.joined(separator: " · ")
            let got = cs.filter { Fish.nOf($0) > 0 }
            if !info.isEmpty || !got.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    // 옛 .mrrow — 빈 .mrlbl · .mrm(12 · #7b8794)
                    MrRowV(label: "", look: Store.shared.theme) {
                        Text(info.isEmpty ? "—" : info).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).padding(.top, 7).frame(maxWidth: .infinity, alignment: .leading)
                    } under: { EmptyView() }
                    if !got.isEmpty {
                        ChipGrid(items: got.map { c in I18n.t(c.s("sp") ?? "") + " " + I18n.tsub("{n}마리", ["n": Fish.nOf(c)])
                            + (Fish.cmOf(c) > 0 ? " · " + I18n.t("최대") + " " + Leg.numS(Fish.cmOf(c)) + "cm" : "") }) { OChip(s: $0) }
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                // 옛 .fishbox .mrrow — .mrlbl 수심 · 칸 m · .mrlbl(width auto · 왼쪽 10) 수온 · 칸 ℃
                MrRowV(label: I18n.t("수심"), look: Store.shared.theme) {
                    NumBox(v: f.s("depth") ?? "") { v in put { $0.with(["depth": v]) } }
                    Text("m")
                    Text(I18n.t("수온")).font(.bt(size: 10.5, weight: .semibold)).kerning(0.12 * 10.5).foregroundStyle(OldColor.of(0x8398AC, Store.shared.theme)).padding(.leading, 10)
                    NumBox(v: f.s("temp") ?? "") { v in put { $0.with(["temp": v]) } }
                    Text("℃")
                    Spacer(minLength: 0)
                } under: { EmptyView() }
                // 미끼 · 채비 — 같은 것을 다시 누르면 해제 (옛 fishField)
                ForEach([("bait", "미끼", Fish.BAITS), ("rig", "채비", Fish.RIGS)], id: \.0) { k, l, list in
                    MrRowV(label: I18n.t(l), look: Store.shared.theme) { Spacer(minLength: 0) } under: { EmptyView() }   // 옛 .mrrow .mrlbl
                    ChipGrid(items: list) { x in
                        Button(x) { put { $0.with([k: $0.s(k) == x ? "" : x]) } }.buttonStyle(OldTab(on: f.s(k) == x, look: Store.shared.theme))
                    }
                }
                // 옛 .mrrow — .mrlbl 조과 · .mrm(12 · #7b8794)
                MrRowV(label: I18n.t("조과"), look: Store.shared.theme) {
                    Text(I18n.t("어종을 누르면 한 마리씩 추가 · 오른쪽 칸은 가장 큰 것의 길이(cm)")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).padding(.top, 7).frame(maxWidth: .infinity, alignment: .leading)
                } under: { EmptyView() }
                ChipGrid(items: Fish.SPECIES) { x in
                    // 옛 .tchip (마지막 규칙 — .tab 과 같은 모양) — 미끼 · 채비와 같다
                    Button(I18n.t(x) + (x == "기타" ? " " + I18n.t("직접") : "")) { if x == "기타" { other = true } else { add(x) } }.buttonStyle(OldTab(on: false, look: Store.shared.theme))
                }
                ForEach(cs) { c in
                    HStack(spacing: 6) {
                        Text(I18n.t(c.s("sp") ?? "")).fontWeight(.bold).frame(maxWidth: .infinity, alignment: .leading)
                        Button("−") { cput(c.id) { $0.with(["n": max(0, Fish.nOf($0) - 1)]) } }.buttonStyle(MiniStyle())
                        Text(String(Fish.nOf(c))).fontWeight(.bold)
                        Button("+") { cput(c.id) { $0.with(["n": Fish.nOf($0) + 1]) } }.buttonStyle(MiniStyle(grn: true))
                        NumBox(v: c.s("cm") ?? "", ph: "cm") { v in cput(c.id) { $0.with(["cm": v]) } }
                        Button { cput(c.id) { _ in nil } } label: { Text(verbatim: "×") }.buttonStyle(MiniStyle(red: true))   /* 옛 .catchrow .minib.grn · .minib.red */
                    }
                }
            }
            // 옛 .fishbox — 바탕 #0b1a29 · 테두리 #12283e · 모서리 10 · 안 4 0 (안 칸들은 .mrrow 가 양옆 12)
            .padding(.vertical, 4).padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 10).fill(OldColor.of(0x0B1A29, Store.shared.theme)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(OldColor.of(0x12283E, Store.shared.theme), lineWidth: 1))
            .padding(.top, 2).padding(.bottom, 10)
            // 목록에 없는 어종 — 직접 넣는다 (옛 openForm 어종 직접 입력)
            .sheet(isPresented: $other) {
                AskSheet(title: I18n.t("어종 직접 입력"), initial: "", sub: I18n.t("목록에 없는 항목을 직접 입력해 주세요"), label: "어종", ph: "예: 열기", ok: "추가",
                         check: { v in v.trimmingCharacters(in: .whitespaces).isEmpty ? I18n.t("어종을 입력해 주세요") : nil }, form: true) { v in
                    other = false
                    if let v { add(v) }
                }
            }
        }
    }
}

// 숫자 칸 — 친 그대로 넣는다 (창의 [저장] 이 담는다)
private struct NumBox: View {
    let v: String; var ph = ""; let onSet: (String) -> Void
    var body: some View {
        TextField(ph, text: Binding(get: { v }, set: { s in onSet(s.filter { $0.isNumber || $0 == "." }) }))
            .keyboardType(.decimalPad).font(.bt(size: 16)).textFieldStyle(.oldBox).frame(width: 80)
    }
}
