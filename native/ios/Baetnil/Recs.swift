import SwiftUI

// ★ 기록 목록·기록 창 — 안드로이드 Recs.kt 와 같다. 옛 앱 openMR 의 칸을 Kinds.swift 에 그대로 옮겼다.
enum FT { case text, multi, date, time, num, check, select, stars, yesNo, dur }

struct F {
    let key: String; let label: String; var type: FT = .text; var opts: [(String, String)] = []
    var ph = ""; var unit = ""; var hint = ""; var int = false
}

struct Kind {
    let kind: String; let coll: String; let title: String
    var match: (J) -> Bool = { _ in true }
    let name: (J) -> String
    var sub: (J) -> String = { _ in "" }
    let fields: [F]
    let fresh: @MainActor () -> J
    var order: ([J]) -> [J] = { $0 }
    var emptyTitle = ""; var emptyLines: [String] = []; var addLabel = ""
    var onSet: (J, String, Any) -> J = { o, k, v in o.with([k: v]) }
    var acts: (J) -> [(String, (J) -> J)] = { _ in [] }
}

func today() -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date()) }
func nowHM() -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"; return f.string(from: Date()) }

struct RecScreen: View {
    let k: Kind
    @ObservedObject private var st = Store.shared
    @StateObject private var list = RecList()
    @State private var open: J?
    @State private var isNew = false

    var body: some View {
        let rows = k.order(list.rows.filter(k.match))
        ZStack(alignment: .bottomTrailing) {
            List {
                if rows.isEmpty {
                    VStack(spacing: 8) {
                        if !k.emptyTitle.isEmpty { Text(I18n.t(k.emptyTitle)).font(.headline) }
                        ForEach(k.emptyLines, id: \.self) { Text(I18n.t($0)).multilineTextAlignment(.center) }
                        if !st.locked && !k.addLabel.isEmpty { Button(I18n.t(k.addLabel)) { isNew = true; open = k.fresh() }.buttonStyle(.bordered) }
                    }.frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                ForEach(rows) { o in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(k.name(o).isEmpty ? I18n.t("(이름 없음)") : k.name(o)).fontWeight(.semibold)
                        let s = k.sub(o); if !s.isEmpty { Text(s).font(.footnote).foregroundStyle(.secondary) }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { isNew = false; open = o }
                }
            }.listStyle(.plain)
            if !st.locked && !k.addLabel.isEmpty {
                Button { isNew = true; open = k.fresh() } label: { Image(systemName: "plus").font(.title2).padding(18) }
                    .background(Circle().fill(Color.accentColor.opacity(0.25))).padding(18)
            }
        }
        .onAppear { list.watch(st.boat?.id, k.coll) }
        .onChange(of: st.cur) { _ in list.watch(st.boat?.id, k.coll) }
        .sheet(item: $open) { o in RecEditView(k: k, start: o, isNew: isNew, locked: st.locked) { open = nil } }
    }
}

struct RecEditView: View {
    let k: Kind; let start: J; let isNew: Bool; let locked: Bool; var onClose: () -> Void
    @State private var o: J
    init(k: Kind, start: J, isNew: Bool, locked: Bool, onClose: @escaping () -> Void) {
        self.k = k; self.start = start; self.isNew = isNew; self.locked = locked; self.onClose = onClose
        _o = State(initialValue: start)
    }
    var body: some View {
        NavigationStack {
            Form {
                ForEach(k.fields, id: \.key) { f in
                    FieldView(f: f, o: o, edit: !locked) { v in o = k.onSet(o, f.key, v) }
                    // 항해일지 — 엔진 시간 다음에 항적 지도 (옛 앱 openVoyage 의 trkmap 자리)
                    if k.kind == "voyage" && f.key == "engineH" { VoyageMap(o: o) }
                }
                if !locked { ForEach(Array(k.acts(o).enumerated()), id: \.offset) { _, a in Button(I18n.t(a.0)) { o = a.1(o) } } }
                if !isNew && !locked { Button(I18n.t("삭제"), role: .destructive) { Store.shared.deleteRec(k.coll, k.kind, start); onClose() } }
            }
            .navigationTitle(I18n.t(k.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                if !locked { ToolbarItem(placement: .confirmationAction) { Button(I18n.t("저장")) { Store.shared.put(k.coll, o); onClose() } } }
            }
        }
    }
}

// ★ 항해 한 건의 항적 지도 — 옛 앱 openVoyage 의 지도 · 끊긴 곳 안내 · 출처 · 빈 틀(.trkempty) 그대로 (안드로이드 Recs.kt VoyageMap 과 같다)
private struct VoyageMap: View {
    let o: J
    @ObservedObject private var store = Store.shared
    @StateObject private var st = SeaMapState()
    var body: some View {
        let look = store.theme
        let pts = TrkView.points(o), line = TrkView.line(o), has = TrkView.has(o)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(I18n.t("항적")).foregroundStyle(Sem.cur.muted).frame(width: 80, alignment: .leading)
                Text(I18n.t(has ? "끌어서 이동 · 두 손가락으로 확대" : "저장된 위치가 없습니다")).foregroundStyle(OldColor.of(0x7B8794, look))
            }
            SeaMap(st: st, pts: pts, line: line, track: true).frame(height: UIScreen.main.bounds.height * 0.44)
            if has {
                let gaps = TrkView.gaps(o)
                if !gaps.isEmpty {
                    Text(I18n.tsub("기록이 {n}곳에서 끊겼습니다. 끊긴 구간은 점선으로 표시됩니다.", ["n": gaps.count]) + "\n" +
                         gaps.map { TrkView.gapText($0) }.joined(separator: "\n") + "\n" +
                         I18n.t("점선은 마지막으로 수신한 위치와 다시 수신한 위치를 연결한 선입니다."))
                        .foregroundStyle(OldColor.of(0xD9AE63, look))
                }
                Text(I18n.t("기록 확인용 지도입니다. 실제 항해에는 공식 해도를 사용해 주세요.") + "\n" +
                     I18n.t("지도 © OpenSeaMap (CC BY-SA) · © OpenStreetMap contributors (ODbL)")).foregroundStyle(Sem.cur.muted)
            } else {
                // 옛 앱 .trkempty — 점선 틀 · 가운데 글
                Text(I18n.t("위치를 기록하면 여기에 항적이 표시됩니다")).font(.system(size: 12)).foregroundStyle(OldColor.of(0x9AA8B6, look))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 14).padding(.vertical, 20)
                    .background(OldColor.of(0x0E1620, look), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(OldColor.of(0x2A3B4C, look), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            }
        }
        .onAppear { st.fit() }
    }
}

private struct FieldView: View {
    let f: F; let o: J; let edit: Bool; let set: (Any) -> Void
    @State private var hh = ""
    @State private var mm = ""
    var body: some View {
        let label = I18n.t(f.label)
        let cur = o.s(f.key) ?? ""
        switch f.type {
        case .check:
            Toggle(label, isOn: Binding(get: { o.b(f.key) }, set: { set($0) })).disabled(!edit)
        case .select:
            Picker(label, selection: Binding(get: { cur }, set: { v in set(f.int ? (Int(v) ?? 0) as Any : v as Any) })) {
                ForEach(f.opts, id: \.0) { v, l in Text(I18n.t(l)).tag(v) }
            }.disabled(!edit)
        case .stars:
            HStack {
                Text(label); Spacer()
                let n = Int(o.n(f.key) ?? 0)
                ForEach(1...5, id: \.self) { i in Button(i <= n ? "★" : "☆") { if edit { set(i) } }.buttonStyle(.borderless).font(.title3) }
            }
        case .yesNo:
            VStack(alignment: .leading) {
                Text(label).font(.footnote).foregroundStyle(.secondary)
                HStack { ForEach(f.opts, id: \.0) { v, l in
                    let on = (o.o[f.key] as? Bool).map { $0 ? "true" : "false" } == v
                    Button(I18n.t(l)) { if edit { set(v == "true") } }.buttonStyle(.bordered).tint(on ? Color.accentColor : Color.gray)
                } }
            }
        case .dur:
            // 옛 앱 durJoin — 시간 + 분/60, 소수 둘째 자리, 둘 다 0 이면 ''
            VStack(alignment: .leading) {
                Text(label).font(.footnote).foregroundStyle(.secondary)
                HStack {
                    TextField("", text: $hh).keyboardType(.numberPad).frame(width: 70).onChange(of: hh) { _ in push() }; Text(I18n.t("시간"))
                    TextField("", text: $mm).keyboardType(.numberPad).frame(width: 70).onChange(of: mm) { _ in push() }; Text(I18n.t("분"))
                }.disabled(!edit)
            }.onAppear {
                let h = o.n(f.key) ?? 0
                if h > 0 { hh = String(Int(h)); mm = String(Int(((h - Double(Int(h))) * 60).rounded())) }
            }
        default:
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.footnote).foregroundStyle(.secondary)
                HStack {
                    if f.type == .multi {
                        TextField(I18n.t(f.ph), text: Binding(get: { cur }, set: { set($0) }), axis: .vertical).lineLimit(3...8)
                    } else {
                        TextField(I18n.t(f.ph), text: Binding(get: { cur }, set: { v in
                            if f.type == .num {
                                if v.isEmpty { set("") } else if let d = Double(v) { set(f.int || d == d.rounded() ? Int64(d) as Any : d as Any) } else { set(v) }
                            } else { set(v) }
                        })).keyboardType(f.type == .num ? .decimalPad : .default)
                    }
                    if !f.unit.isEmpty { Text(I18n.t(f.unit)) }
                }.disabled(!edit)
                if !f.hint.isEmpty { Text(I18n.t(f.hint)).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
    private func push() {
        var a = max(0, Int(hh) ?? 0), b = max(0, Int(mm) ?? 0)
        if b >= 60 { a += b / 60; b %= 60; hh = String(a); mm = String(b) }
        set(a == 0 && b == 0 ? "" as Any : ((Double(a) + Double(b) / 60) * 100).rounded() / 100 as Any)
    }
}
