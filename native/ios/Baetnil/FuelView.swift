import SwiftUI

// ★ 연료 화면 — 옛 앱 renderFuel 그대로 (안드로이드 FuelUi.kt 와 같다).
//   위: 추정 잔량(또는 게이지 눈금) · 항해 가능 시간 · L/시간 / 만탱크 후 가동 · 총 가동시간 (4.120 · 5.42 · 5.43)
//   그 밑: 「L/시간과 잔량은 눌러서 수정할 수 있습니다」 · 잔량 확인 방법(앱 추정 / 연료 게이지) · 셈 설명 줄들
//   아래: 주유 · 잔량 확인 · 엔진 가동을 한 목록에 날짜 차례로. 오른쪽 아래 「+ 주유」 · 「+ 엔진가동」.
private func fmtNum(_ n: Double) -> String {
    let v = (n * 10).rounded() / 10
    let nf = NumberFormatter()
    nf.locale = Locale(identifier: I18n.lang() == "ru" ? "ru_RU" : "ko_KR")
    nf.numberStyle = .decimal
    nf.maximumFractionDigits = 1
    return nf.string(from: NSNumber(value: v)) ?? String(v)
}
private func f1(_ v: Double) -> String { String(format: "%.1f", v) }   // 옛 앱 toFixed(1)
private func jr(_ x: Double) -> Int { Logic.jsRound(x) }

private struct FOpen: Identifiable { let id = UUID(); let k: Kind; let o: J; let isNew: Bool }
private struct FForm: Identifiable { let id: String }

struct FuelView: View {
    @ObservedObject private var st = Store.shared
    @StateObject private var fuelL = RecList()
    @StateObject private var runL = RecList()
    @StateObject private var voyL = RecList()
    @State private var tick = 0
    @State private var open: FOpen?
    @State private var form: FForm?
    @State private var spec = false
    // 돌고 있는 엔진은 「지금까지」 라 1분마다 다시 셈한다
    private let timer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    private func watch() { let b = st.boat?.id; fuelL.watch(b, "fuel"); runL.watch(b, "runs"); voyL.watch(b, "voyage") }

    var body: some View {
        let _ = tick
        let boat = st.boat, bid = boat?.id
        let fuel = fuelL.rows, runs = runL.rows, voy = voyL.rows
        let locked = st.locked, look = st.theme
        let vr = Logic.VR(voy: voy, runs: runs)
        let m = Fuel.model(boat, voy, runs, fuel)
        let _ = { Fuel.tankNow = m.tank }()
        let mineLph = Fuel.lphSet(boat), mineLeft = Fuel.mark(m)
        let rate = m.rate, left = m.left
        let lphShow = mineLph ?? rate
        let goH = Fuel.hoursLeft(m)
        let ehf = Fuel.ehFrom(bid)
        let run = Fuel.ehSince(m, ehf)
        let totD = Fuel.ehTot(bid)
        let tot = Fuel.ehTotal(vr, totD)
        let gauge = Fuel.how(boat) == "gauge"
        let last = m.last
        let mark = last == nil ? "—" : last!.kind == "full" ? "F" : !last!.gauge.isEmpty ? Fuel.gaugeShow(last!.gauge) : String(jr(last!.level ?? 0)) + " L"
        let notes = Self.notes(m, voy, vr, mineLph, mineLeft, gauge, goH)
        let rows = (fuel.map { ("fuel", $0) } + runs.map { ("run", $0) }).enumerated()
            .sorted { a, b in let x = a.element.1.s("date") ?? "", y = b.element.1.s("date") ?? ""; return x != y ? x > y : a.offset < b.offset }.map(\.element)
        ZStack(alignment: .bottomTrailing) {
            List {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        if gauge { Stat(big: mark, label: I18n.t("연료 게이지")) { editLeft() } }
                        else {
                            Stat(big: left.map { String(jr($0.left)) } ?? "—", label: I18n.t("추정 잔량 L"), mine: mineLeft != nil) { editLeft() }
                            Stat(big: goH.map { Logic.durText($0) } ?? "—", label: I18n.t("항해 가능 시간"))
                        }
                        Stat(big: lphShow.map { f1($0) } ?? "—", label: I18n.t("L/시간"), mine: mineLph != nil) { editLph() }
                    }
                    HStack(spacing: 8) {
                        Stat(big: run.map { Logic.durText($0.h) } ?? "—", label: Fuel.ehFromName(ehf) + " ▾") { form = FForm(id: "from") }
                        Stat(big: { let s = Logic.durText(tot.h); return s.isEmpty ? I18n.t("0분") : s }(), label: tot.name + " ▾", sub: tot.sub) { form = FForm(id: "tot") }
                    }
                    if !locked {
                        Text(I18n.t("L/시간과 잔량은 눌러서 수정할 수 있습니다.")).foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            Text(I18n.t("잔량 확인 방법")).foregroundStyle(.secondary)
                            ForEach([(false, "앱 추정"), (true, "연료 게이지")], id: \.1) { g, l in
                                let pick: @MainActor () -> Void = { if let b = boat { Fuel.setPut(b, ["how": g ? "gauge" as Any : NSNull()]) } }
                                if g == gauge { Button(I18n.t(l), action: pick).buttonStyle(.ok).frame(maxWidth: .infinity) }
                                else { Button(I18n.t(l), action: pick).buttonStyle(.bordered).frame(maxWidth: .infinity) }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(notes.enumerated()), id: \.offset) { _, n in
                            if n.1 == 1 { Text(n.0).fontWeight(.bold).foregroundStyle(OldColor.of(0xE8B33C, look)) }
                            else { Text(n.0).foregroundStyle(.secondary) }
                            // 옛 앱 「계산값으로 되돌리기」 (보기 전용이면 감춘다 — 5.42)
                            if n.1 == 2 && !locked {
                                Button(I18n.t("계산값으로 되돌리기")) { if let b = boat { Fuel.setPut(b, ["lph": NSNull()]) } }.buttonStyle(.bordered)
                            }
                            // 옛 앱 — 탱크 용량이 없으면 [연료 탱크 입력] → 배 제원 (openBoat('spec'))
                            if n.1 == 4 { Button(I18n.t("연료 탱크 입력")) { spec = true }.buttonStyle(.bordered) }
                            if n.1 == 3 && !locked {
                                Button(I18n.t("계산값으로 되돌리기")) {
                                    guard let mk = Fuel.mark(m) else { return }
                                    if mk.legacy { if let b = boat { Fuel.setPut(b, ["mark": NSNull()]) } }
                                    else if let r = mk.rec { st.deleteRec("fuel", "fuel", r) }
                                }.buttonStyle(.bordered)
                            }
                        }
                    }.padding(.vertical, 6)
                }
                .listRowSeparator(.visible, edges: .bottom)
                if rows.isEmpty {
                    Text(I18n.t("기록이 없습니다. 주유와 엔진 가동을 기록하면 소비량과 잔량이 계산됩니다."))
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(18)
                }
                ForEach(rows.map { ($0.0 + "/" + $0.1.id, $0.0, $0.1) }, id: \.0) { _, k, o in
                    FuelRow(k: k, o: o, look: look)
                        .contentShape(Rectangle())
                        .onTapGesture { open = FOpen(k: k == "fuel" ? Kinds.fuel : Kinds.run, o: o, isNew: false) }
                }
                Color.clear.frame(height: 110).listRowSeparator(.hidden)
            }.listStyle(.plain)
        }
        // 옛 앱 fabActs: mntSub === 'fuel' → [['+ 주유','addFuel()'], ['+ 엔진가동','addRun()']] — 둘이라 「+」 를 누르면 펼친다
        .fabActs(locked ? [] : [
            FabAct(label: "+ 주유") { open = FOpen(k: Kinds.fuel, o: Kinds.fuel.fresh(), isNew: true) },
            FabAct(label: "+ 엔진가동") { open = FOpen(k: Kinds.run, o: Kinds.run.fresh(), isNew: true) }])
        .onAppear { watch() }
        .onChange(of: st.cur) { _ in watch() }
        .onReceive(timer) { _ in tick += 1 }
        .sheet(item: $open) { x in RecEditView(k: x.k, start: x.o, isNew: x.isNew, locked: locked) { open = nil } }
        .sheet(isPresented: $spec) {
            NavigationStack { SpecScreen(boatId: st.boat?.id ?? "") }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .sheet(item: $form) { f in
            switch f.id {
            case "lph": LphForm(boat: boat, rate: rate, mine: mineLph, n: m.recent.count) { form = nil }
            case "left": LeftForm(m: m, fuel: fuel, gaugeHow: gauge) { form = nil }
            case "from":
                PickForm(opts: [("full", "만탱크 후"), ("fuel", "주유 후"), ("date", "직접 입력")], cur: ehf.k, day0: ehf.d.isEmpty ? today() : ehf.d) { k, d in
                    form = nil
                    if let k {
                        UserDefaults.standard.set(JSONText.str(k == "date" ? ["k": "date", "d": d] : ["k": k == "fuel" ? "fuel" : "full"]), forKey: Fuel.ehFromKey(bid))
                        tick += 1
                    }
                }
            default:
                PickForm(opts: [("all", "전체"), ("date", "직접 입력")], cur: totD != nil ? "date" : "all", day0: totD ?? { let f = Fuel.ehFirstDay(vr); return f.isEmpty ? today() : f }()) { k, d in
                    form = nil
                    if let k {
                        if k == "date" { UserDefaults.standard.set(JSONText.str(["k": "date", "d": d]), forKey: Fuel.ehTotKey(bid)) }
                        else { UserDefaults.standard.removeObject(forKey: Fuel.ehTotKey(bid)) }
                        tick += 1
                    }
                }
            }
        }
    }

    // 옛 body.locked .stat.tapstat — 보기 전용이면 숫자 칸은 눌리지 않는다
    private func editLeft() { if st.locked { return }; Task { @MainActor in if await needEdit("현재 잔량을 입력합니다.") { form = FForm(id: "left") } } }
    private func editLph() { if st.locked { return }; Task { @MainActor in if await needEdit("연료 소비량을 수정합니다.") { form = FForm(id: "lph") } } }

    // 셈 설명 줄들 (옛 notes) — 0 보통 · 1 굵은 주의 · 2 L/시간 되돌리기 · 3 잔량 되돌리기 · 4 연료 탱크 입력
    private static func notes(_ m: Fuel.Model, _ voy: [J], _ vr: Logic.VR, _ mineLph: Double?, _ mineLeft: Fuel.MarkNow?, _ gauge: Bool, _ goH: Double?) -> [(String, Int)] {
        var out: [(String, Int)] = []
        let rate = m.rate, left = m.left, last = m.last
        let full = Fuel.sinceFull(m)
        let eh = Logic.engineHours(vr)
        if eh.total > 0 { out.append((I18n.tsub("항해 {v}h · 엔진만 사용 {r}h", ["v": f1(eh.voyage), "r": f1(eh.run)]), 0)) }
        if let f = full, f.added > 0 { out.append((I18n.tsub("{d} 만탱크 이후 {L}L를 추가 주유하셨습니다.", ["d": f.date, "L": fmtNum(f.added)]), 0)) }
        if let end = m.segs.last, let l = last, end.to.ms == l.ms && end.to.k == l.k && end.to.kind == l.kind, let diff = end.diff, m.tank > 0 {
            let lim = max(20, (end.to.gauge.isEmpty ? 0.15 : 0.3) * m.tank)
            if abs(diff) >= lim {
                out.append((I18n.tsub(end.lph != nil ? "{d} {what} 때 추정 잔량은 {p}L, 실제 잔량은 {a}L였습니다. 이 차이를 반영해 연료 소비량을 다시 계산했습니다."
                    : "{d} {what} 때 추정 잔량은 {p}L, 실제 잔량은 {a}L였습니다. 그 사이의 주유 기록이 누락되었을 수 있습니다.",
                    ["d": end.to.date.isEmpty ? "—" : end.to.date, "what": I18n.t(end.to.kind == "full" ? "만탱크 주유" : "잔량 확인"),
                     "p": jr(end.pred ?? 0), "a": jr(end.before ?? 0)]), 1))
                let empty = voy.filter { v in
                    if v.b("plan") || !Val.str(v.o["engineH"]).trimmingCharacters(in: .whitespaces).isEmpty { return false }
                    if (v.s("timeOut") ?? "").trimmingCharacters(in: .whitespaces).isEmpty || (v.s("timeIn") ?? "").trimmingCharacters(in: .whitespaces).isEmpty { return false }
                    guard let x = Fuel.at(v.s("date"), v.s("timeOut"), "23:59") else { return false }
                    return x > end.from.ms && x <= end.to.ms
                }.count
                if empty > 0 { out.append((I18n.tsub("그 사이에 엔진 시간이 입력되지 않은 항해가 {n}개 있습니다. 항해일지에서 입력해 주세요.", ["n": empty]), 0)) }
            }
        }
        if !gauge, let g = goH, g > 0 {
            out.append((I18n.tsub("연료 1/3을 남기려면 {h} 안에 귀항하는 것이 좋습니다(1/3 규칙).", ["h": Logic.durText(g * 2 / 3)]), 0))
        }
        if let mine = mineLph {
            out.append((I18n.tsub("L/시간을 {v}로 입력하셨습니다.", ["v": f1(mine)]) + (rate.map { " " + I18n.tsub("앱 계산값은 {v}입니다.", ["v": f1($0)]) } ?? ""), 2))
        } else if let r = rate {
            out.append((I18n.tsub("만탱크 주유·잔량 확인 사이에 실제로 사용한 연료를 그 기간의 엔진 가동 시간으로 나눈 값입니다. 최근 {n}개 구간: {v} L/h.",
                                  ["n": m.recent.count, "v": f1(r)]), 0))
            if let sp = m.split { out.append((I18n.tsub("충전과 항해를 따로 계산합니다. 항해 {a} L/h · 충전 {b} L/h.", ["a": f1(sp.voy), "b": f1(sp.idle)]), 0)) }
            if !gauge && goH != nil && (m.safe ?? 0) > r + 0.05 {
                out.append((I18n.tsub("항해 가능 시간은 최근 구간 중 소비량이 가장 많았던 {v} L/h로 계산했습니다.", ["v": f1(m.safe!)]), 0))
            }
        } else {
            out.append((I18n.t("연료 소비량은 만탱크 주유나 잔량 확인이 두 번 이상 있고 그 사이에 엔진을 돌린 기록이 있어야 계산됩니다. 부분 주유만으로는 얼마나 사용했는지 알 수 없습니다."), 0))
        }
        if gauge {
            out.append((I18n.t("이 배는 연료 게이지로 확인하도록 설정되어 있습니다. 출항·입항 때 게이지 눈금을 눌러 주세요."), 0))
        } else if let l = left, l.mine {
            out.append((I18n.tsub(l.added > 0 ? "잔량은 {d}에 입력하신 {L}L에 이후 주유량 {a}L를 더하고, {h}시간 가동한 사용량을 뺀 값입니다."
                : "잔량은 {d}에 입력하신 {L}L에서 이후 {h}시간 가동한 사용량을 뺀 값입니다.",
                ["d": (l.from.isEmpty ? "—" : l.from) + (l.time.isEmpty ? "" : " " + l.time), "L": jr(mineLeft?.left ?? 0),
                 "a": fmtNum(l.added), "h": f1(l.since)]), 3))
        } else if let l = left {
            out.append((I18n.tsub("잔량은 {d} 만탱크 이후 {h}시간 가동을 기준으로 추정한 값입니다. 실제 잔량은 연료 게이지로 확인해 주세요.", ["d": l.from, "h": f1(l.since)]), 0))
        } else {
            out.append((I18n.t(m.tank > 0 ? "[만탱크] 주유 기록이 두 번 이상 있어야 잔량 추정이 계산됩니다." : "연료 탱크 용량을 입력하면 잔량을 추정합니다."), m.tank > 0 ? 0 : 4))
        }
        return out
    }
}

// 목록 한 줄 — 주유 · 잔량 확인 · 엔진 가동
private struct FuelRow: View {
    let k: String; let o: J; let look: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if k == "fuel" && o.s("kind") == "level" {
                    Text("⛽ " + I18n.tsub("잔량 {L} L", ["L": fmtNum(Logic.pf(o, "level") ?? 0)])).fontWeight(.semibold)
                    if let g = o.s("gauge"), !g.isEmpty { Tag(s: Fuel.gaugeShow(g)) }
                    Spacer(); Tag(s: I18n.t("잔량 확인"))
                } else if k == "fuel" {
                    Text("⛽ " + (Logic.pf(o, "liters").map { fmtNum($0) + " L" } ?? "—")).fontWeight(.semibold)
                    if o.b("full") { Tag(s: I18n.t("만탱크")) }
                    Spacer()
                    if let c = Logic.pf(o, "cost"), c > 0 {
                        let cur: String = (o.o["cur"] as? String).map { $0.isEmpty ? "" : I18n.t($0) } ?? I18n.t("원")
                        Tag(s: Self.won(c) + cur)
                    }
                } else {
                    let on = Logic.runOn(o)
                    Text("⚙ " + runText(on)).fontWeight(.semibold)
                    Spacer()
                    if on { Tag(s: I18n.t("가동 중"), c: OldColor.of(0xD9AE63, look)) }
                    Tag(s: { let p = (o.s("purpose") ?? "").trimmingCharacters(in: .whitespaces); return p.isEmpty ? I18n.t("기타") : I18n.t(p) }())
                }
            }
            Text(sub).font(.footnote).foregroundStyle(.secondary)
        }
    }
    private func runText(_ on: Bool) -> String {
        if on { let s = Logic.durText((Logic.runMins(o) ?? 0) / 60); return s.isEmpty ? I18n.t("0분") : s }
        guard let h = Logic.pf(o, "hours") else { return "—" }
        let s = Logic.durText(h)
        return s.isEmpty ? "\(h) " + I18n.t("시간") : s
    }
    private var sub: String {
        var s = (o.s("date").flatMap { $0.isEmpty ? nil : $0 } ?? "—")
        if let t = o.s("time"), !t.isEmpty { s += " " + Logic.hm(t) }
        if k == "run", let e = o.s("endTime"), !e.isEmpty { s += " → " + Logic.hm(e) }
        if let n = o.s("note"), !n.isEmpty { s += " · " + String(n.prefix(40)) }
        return s
    }
    static func won(_ c: Double) -> String {
        let nf = NumberFormatter(); nf.locale = Locale(identifier: "ko_KR"); nf.numberStyle = .decimal; nf.maximumFractionDigits = 3
        return nf.string(from: NSNumber(value: c)) ?? String(c)
    }
}

private struct Stat: View {
    let big: String; let label: String
    var mine = false
    var sub = ""
    var onTap: (() -> Void)? = nil
    var body: some View {
        VStack(spacing: 2) {
            Text(big).font(.system(size: 22, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.system(size: 13)).multilineTextAlignment(.center).foregroundStyle(.secondary)
            if mine { Text(I18n.t("직접 입력")).font(.system(size: 12)).foregroundStyle(Color.accentColor) }
            if !sub.isEmpty { Text(sub).font(.system(size: 12)).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity).padding(10)
        .background(Sem.cur.card, in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
        .onTapGesture { onTap?() }
    }
}

private struct Tag: View {
    let s: String
    var c: Color? = nil
    var body: some View {
        Text(s).font(.system(size: 12)).foregroundStyle(c ?? Color.secondary)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
    }
}

// 옛 앱 fuelEditLph — L/시간 창
private struct LphForm: View {
    let boat: J?; let rate: Double?; let mine: Double?; let n: Int; let onClose: () -> Void
    @State private var v = ""
    @State private var err = ""
    var body: some View {
        NavigationStack {
            Form {
                Text(rate != nil ? I18n.tsub("앱 계산값은 {v} L/h입니다 (구간 {n}개). 실제 값이 다르면 여기에 입력해 주세요.", ["v": f1(rate!), "n": n])
                     : I18n.t("만탱크 주유 기록이 2회 이상 있으면 자동으로 계산됩니다. 그 전에는 여기에 입력해 주세요."))
                VStack(alignment: .leading, spacing: 2) {
                    Text(I18n.t("L/시간")).font(.footnote).foregroundStyle(.secondary)
                    TextField(rate.map { f1($0) } ?? "3.0", text: $v).keyboardType(.decimalPad).font(.system(size: 17))
                        .onChange(of: v) { _ in err = "" }
                    if !err.isEmpty { Text(err).font(.caption).foregroundStyle(Sem.cur.red) }
                }
            }
            .navigationTitle(I18n.t("L/시간")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소")) { onClose() } }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("저장")) { save() } }
            }
        }
        .onAppear { if let x = mine { v = x == x.rounded() ? String(Int64(x)) : String(x) } }
    }
    private func save() {
        guard let b = boat else { onClose(); return }
        let s = v.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { Fuel.setPut(b, ["lph": NSNull()]); onClose(); return }
        guard let x = Double(s), x > 0 else { err = I18n.t("0보다 큰 값을 입력해 주세요."); return }
        Fuel.setPut(b, ["lph": x]); onClose()
    }
}

// 옛 앱 fuelEditLeft — 현재 잔량 창 (게이지 배는 눈금을 누른다). 덮어쓰지 않고 「잔량 확인」 으로 쌓는다
private struct LeftForm: View {
    let m: Fuel.Model; let fuel: [J]; let gaugeHow: Bool; let onClose: () -> Void
    @State private var v = ""
    @State private var g = ""
    @State private var err = ""
    var body: some View {
        let tank = m.tank
        let gauge = gaugeHow && tank > 0
        let td = today()
        let todayFill = fuel.filter { $0.s("kind") != "level" && (Logic.pf($0, "liters") ?? 0) > 0 && ($0.s("date") ?? "") == td }
            .max { Fuel.key($0) < Fuel.key($1) }
        let sub = I18n.t("연료계나 눈으로 확인한 현재 연료 잔량을 입력해 주세요. 이후 잔량은 이 값을 기준으로 계산됩니다.") +
            (tank > 0 ? " " + I18n.tsub("탱크 {L}L.", ["L": jr(tank)]) : "") +
            (todayFill.map { f in " " + I18n.tsub("오늘 {t}에 주유하신 {L}L를 포함한 현재 잔량을 입력해 주세요.",
                ["t": { let h = Logic.hm(f.s("time") ?? ""); return h.isEmpty ? "—" : h }(), "L": fmtNum(Logic.pf(f, "liters") ?? 0)]) } ?? "")
        return NavigationStack {
            Form {
                Text(sub)
                if gauge {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(I18n.t("연료 게이지")).foregroundStyle(.secondary)
                        HStack(spacing: 4) {
                            ForEach(Fuel.GAUGE, id: \.0) { k, fr in
                                let lab = VStack(spacing: 0) { Text(Fuel.gaugeShow(k)).font(.system(size: 17)); Text(String(jr(tank * fr)) + " L").font(.system(size: 11)) }
                                    .frame(maxWidth: .infinity)
                                if g == k { Button { g = k } label: { lab }.buttonStyle(.ok) }
                                else { Button { g = k } label: { lab }.buttonStyle(.bordered) }
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(I18n.t("연료 잔량 (L)")).font(.footnote).foregroundStyle(.secondary)
                    TextField(tank > 0 ? String(jr(tank)) : "", text: $v).keyboardType(.decimalPad).font(.system(size: 17))
                        .onChange(of: v) { _ in err = "" }
                    if !err.isEmpty { Text(err).font(.caption).foregroundStyle(Sem.cur.red) }
                }
            }
            .navigationTitle(I18n.t("현재 잔량")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소")) { onClose() } }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("저장")) { save(tank) } }
            }
        }
        .onAppear { if let now = m.left, !gauge { v = String(jr(now.left)) } }
    }
    private func save(_ tank: Double) {
        let fr = Fuel.GAUGE.first { $0.0 == g }?.1
        let s = v.trimmingCharacters(in: .whitespaces)
        let n: Double? = fr != nil && s.isEmpty ? Double(jr(tank * fr!)) : Double(s)
        guard let x = n, x.isFinite, x >= 0 else { err = I18n.t("0 이상의 값을 입력해 주세요."); return }
        if tank > 0 && x > tank { err = I18n.tsub("탱크 용량({L}L)보다 많습니다.", ["L": jr(tank)]); return }
        Fuel.levelAdd(x, fr != nil ? g : ""); onClose()
    }
}

// 옛 앱 ehFromPick · ehTotPick — 「시작 시점」 고르기, 「직접 입력」 이면 「시작일」 을 한 번 더
private struct PickForm: View {
    let opts: [(String, String)]; let cur: String; let day0: String; let onDone: (String?, String) -> Void
    @State private var step = 0
    @State private var d = ""
    @State private var err = ""
    var body: some View {
        NavigationStack {
            Form {
                if step == 0 {
                    ForEach(opts, id: \.0) { k, l in
                        Button { if k == "date" { step = 1 } else { onDone(k, "") } } label: {
                            HStack {
                                Image(systemName: k == cur ? "largecircle.fill.circle" : "circle")
                                Text(I18n.t(l)).font(.system(size: 17))
                                Spacer()
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(I18n.t("시작일")).font(.footnote).foregroundStyle(.secondary)
                        TextField("", text: $d).font(.system(size: 17)).onChange(of: d) { _ in err = "" }
                        if !err.isEmpty { Text(err).font(.caption).foregroundStyle(Sem.cur.red) }
                    }
                }
            }
            .navigationTitle(I18n.t(step == 0 ? "시작 시점" : "직접 입력")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소")) { onDone(nil, "") } }
                if step == 1 {
                    ToolbarItem(placement: .confirmationAction) { Button(I18n.t("적용")) {
                        let x = d.trimmingCharacters(in: .whitespaces)
                        if !Logic.isDay(x) { err = I18n.t("시작일을 입력해 주세요") } else { onDone("date", x) }
                    } }
                }
            }
        }
        .onAppear { d = day0 }
    }
}
