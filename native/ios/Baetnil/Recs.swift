import SwiftUI

// ★ 기록 목록·기록 창 — 안드로이드 Recs.kt 와 같다. 옛 앱 openMR 의 칸을 Kinds.swift 에 그대로 옮겼다.
enum FT { case text, multi, date, time, num, check, select, stars, yesNo, dur, grp }   // grp — 옛 grpPick (정기점검 · 수리의 계통)

struct F {
    let key: String; let label: String; var type: FT = .text; var opts: [(String, String)] = []
    var ph = ""; var unit = ""; var hint = ""; var int = false
    var help = ""  // 옛 helpBtn(key) — 칸 이름 옆 「?」
    var cells = 0  // 옛 TITLE_CELLS · wClip — 칸(한글 2 · 로마자 1)으로 재서 넘으면 자르고 「n/60」 을 보인다
}
// ★ 옛 wCells · wClip — 글자 수로 자르면 언어마다 폭이 딴판이 된다. 그래서 '칸' 으로 센다 — 한글·한자·가나는 2칸, 로마자·숫자·키릴은 1칸.
func wCells(_ str: String) -> Int {
    var n = 0
    for u in str.unicodeScalars {
        let c = u.value
        let wide = c >= 0x1100 && (c <= 0x115F || (0x2E80...0xA4CF).contains(c) || (0xAC00...0xD7A3).contains(c) || (0xF900...0xFAFF).contains(c)
            || (0xFE30...0xFE6F).contains(c) || (0xFF00...0xFF60).contains(c) || (0xFFE0...0xFFE6).contains(c) || (0x1F300...0x1FAFF).contains(c))
        n += wide ? 2 : 1
    }
    return n
}
func wClip(_ str: String, _ max: Int = 60) -> String {
    var n = 0; var out = String.UnicodeScalarView()
    for u in str.unicodeScalars {
        let w = wCells(String(u))
        if n + w > max { break }
        n += w; out.append(u)
    }
    return String(out)
}

struct Kind {
    let kind: String; let coll: String; let title: String
    var match: (J) -> Bool = { _ in true }
    let name: (J) -> String
    var sub: (J) -> String = { _ in "" }
    // 아래 줄이 지금 배를 봐야 할 때 (옛 renderVoyage — 낚시배면 잡은 수)
    var subB: (@MainActor (J, J?) -> String)? = nil
    let fields: [F]
    let fresh: @MainActor () -> J
    var order: ([J]) -> [J] = { $0 }
    var emptyTitle = ""; var emptyLines: [String] = []; var addLabel = ""
    var onSet: (J, String, Any) -> J = { o, k, v in o.with([k: v]) }
    var acts: @MainActor (J) -> [(String, @MainActor (J) -> J)] = { _ in [] }
    // 기록 모양에 따라 칸이 달라지는 갈래 (옛 앱 openMR 의 엔진 가동 · 잔량 확인)
    var fieldsOf: ((J) -> [F]?)? = nil
    // 창 맨 위 틀 (옛 앱 runOnBox — 엔진 가동 중) · 칸 사이 줄 (옛 앱 정기점검의 다음 줄 같은 것)
    var top: (@MainActor (J, @escaping (J) -> Void) -> AnyView)? = nil
    var after: (@MainActor (F, J, Bool, @escaping (J) -> Void) -> AnyView)? = nil
    // 목록 줄 오른쪽 상태 글자 (옛 앱 .st late · soon · ok · none)
    var badge: ((J, Logic.VR) -> (String, String)?)? = nil
    // 목록 줄 이름 옆 칩들 [글, 종류] (옛 앱 정기점검 담당자 whochip · 알림 꺼짐 · 미룸) — 지금 배를 함께 받는다
    var chip: (@MainActor (J, J?) -> [(String, String)])? = nil
    // 단추를 누르기 전에 물을 말 (옛 앱 mrComplete 「"{name}"을(를) 오늘({d}) 완료 처리할까요?」)
    var actAsk: ((J, String) -> String?)? = nil
    // 창 맨 아래 (옛 앱 정기점검의 이력 · 이 항목의 정비수첩)
    var foot: (@MainActor (J, Bool, @escaping (J) -> Void) -> AnyView)? = nil
    // 목록 한 줄 오른쪽 끝 (옛 renderContacts — 「전화 걸기」 · 「메일」 · 「사이트」, 눌러도 줄은 안 열린다)
    var rowEnd: (@MainActor (J) -> AnyView)? = nil
}

// 빈 화면 글 — 사전 글자 그대로 (<b>…</b> 는 굵게). boldJoin 으로 이은 줄은 앞 글자를 굵게, 뒤 글자를 이어 붙인다 (옛 emptybox)
func boldJoin(_ a: String, _ b: String) -> String { "\u{1}" + a + "\u{2}" + b }
@MainActor func emptyLine(_ s: String) -> AttributedString {
    guard s.hasPrefix("\u{1}") else { return Rich.safe(I18n.t(s)) }
    let body = String(s.dropFirst())
    let parts = body.components(separatedBy: "\u{2}")
    let a = I18n.t(parts.first ?? "").replacingOccurrences(of: "<", with: "&lt;")
    let b = I18n.t(parts.count > 1 ? parts[1] : "").replacingOccurrences(of: "<", with: "&lt;")
    return Rich.safe("<b>" + a + "</b> " + b)
}
func today() -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date()) }
func nowHM() -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"; return f.string(from: Date()) }

struct RecScreen: View {
    let k: Kind
    // ★ 항해일지 — 목록 머리(옛 voyPerRow · statrow · qbox) · 찾기(옛 voyHit) · 「예정된 항해」 · 「지난 항해」 묶음(옛 renderVoyage planBox)
    var header: (@MainActor ([J]) -> AnyView)? = nil
    var hit: (@MainActor (J) -> Bool)? = nil
    var plans: (@MainActor (J) -> Bool)? = nil
    var noHit: String = ""
    // ★ 정기점검 계통 묶음 · 수리 완료 묶음 — 줄을 어떻게 늘어놓을지를 밖에서 정한다 (옛 renderMaintList · renderRepairList)
    var sections: (@MainActor ([J]) -> [RecSec])? = nil
    @ObservedObject private var st = Store.shared
    @StateObject private var list = RecList()
    @ObservedObject private var hub = VRHub.shared      // 정기점검 상태가 엔진 가동 기록을 따라 바뀐다
    @ObservedObject private var gh = GearHub.shared     // 장비·정비수첩 줄이 서로를 찾는다 (옛 앱 gearState · mlogTitle)
    @State private var open: J?
    @State private var isNew = false
    // ★ 옛 앱 정기점검 · 장비 · 수리 — 목록 / 도면 (옛 maintView · gearView2 · repairView · mrToggleView)
    @ObservedObject private var pm = PinMv.shared
    @State private var other: J?        // 정기점검 도면에서 누른 장비 핀 (옛 openMR('gear', id))
    private var pinKind: Bool { ["gear", "maint", "repair"].contains(k.kind) }
    private var onMap: Bool { pinKind && pm.viewOf(k.kind) == "map" }
    // 핀을 찍고 나면 그 기록 창을 다시 연다 (옛 mrMapClick → openMR · mrOpenNew)
    private func pinOpen() {
        guard let po = pm.open else { return }
        if po.type != k.kind {
            // 정기점검 도면에는 장비가 찍혀 있다 — 장비 핀을 누르면 장비 창이 이 자리에서 열린다
            if pinKind && po.type == "gear", let g = GearHub.shared.db.maint.first(where: { $0.id == po.id }) { other = g; pm.open = nil }
            return
        }
        if let f = po.fresh { isNew = true; open = f; pm.open = nil; return }
        if let o = list.rows.first(where: { $0.id == po.id }) { isNew = false; open = o; pm.open = nil }
    }

    // ★ 항해일지 [+] 는 「지금 나간다」 — 만들어 바로 저장하고, 열고, 항적을 켠다 (옛 앱 addVoyage → trkStartSay)
    private func add() {
        let v = k.fresh()
        if k.kind == "voyage" { Trk.addVoyage(v); isNew = false; open = v; LegAuto.shared.want = v.id }   // 옛 addVoyage — 출발 위치 · 날씨
        else { isNew = true; open = v }
    }
    // 옛 앱 addPlan — 예정 항해. 기본 날짜는 이레 뒤, 시각·위치·날씨는 비워 둔다
    private func addPlan() {
        if !Perm.ok(st.boat, "voyage") {
            Say.tell(I18n.tsub("이 배에서 {what}을(를) 작성할 권한이 없습니다.", ["what": I18n.t(Perm.NAME["voyage"] ?? "voyage")]) + "\n\n" +
                     I18n.t("작성해도 이 기기에만 저장되고 다른 사람에게는 보이지 않습니다.") + "\n" + I18n.t("선주에게 등급을 올려 달라고 요청하세요. 「등급 설정」에서 변경할 수 있습니다."),
                     big: true, kind: "bad")
            return
        }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let day = f.string(from: Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date())
        isNew = true
        open = k.fresh().with(["plan": true, "date": day, "timeOut": ""])
    }
    // 옛 addBoatReview — 내 배 리뷰 (제조사 · 모델 · 연식은 배 제원에서)
    private func addBoatReview() {
        let b = st.boat
        isNew = true
        open = k.fresh().with(["typ": "boat", "maker": b?.s("maker") ?? "", "model": b?.s("model") ?? "",
                               "year": b?.o["year"] ?? "", "kind": "", "sys": ""])
    }
    // 옛 앱 fabActs — 내 배 하위 탭마다 떠 있는 「+」 (항해일지는 「+ 기록 · + 예정」 둘이라 펼친다)
    private var fab: [FabAct] {
        if st.locked || k.addLabel.isEmpty { return [] }
        if k.kind == "voyage" { return [FabAct(label: "+ 기록") { add() }, FabAct(label: "+ 예정") { addPlan() }] }
        // 옛 repairAdd · gearAddBtn — 도면을 보고 있으면 자리부터 찍게 한다 (pinAddStart)
        if onMap { let kk = k.kind; return [FabAct(label: k.addLabel) { PinMv.shared.addStart(kk) }] }
        // 옛 앱 gearView === 'review' — 내 배 리뷰(brRows)가 아직 없으면 「+ 내 배 리뷰」 도 (옛 addBoatReview)
        if k.kind == "review" && !list.rows.contains(where: { $0.s("typ") == "boat" }) {
            return [FabAct(label: k.addLabel) { add() }, FabAct(label: "+ 내 배 리뷰") { addBoatReview() }]
        }
        return [FabAct(label: k.addLabel) { add() }]
    }

    // 목록 한 줄 (이름 · 칩 · 상태 글자 · 아래 줄)
    //   옛 마지막 규칙 — .mr{padding:17px 2px; border-bottom rgba(255,255,255,.055)} · 급한 줄은 왼쪽 가는 띠(2.5px)
    //   .cn{16.5px; weight 450; var(--th)} · .mrm{12px; #8098AD; margin-top 7px} · .st{12.5px; 500} late 빨강 600 · soon 노랑 · ok/none var(--td)
    private func row(_ o: J) -> some View {
        let look = st.theme
        let red = OldColor.of(0xE4756A, look), yel = OldColor.of(0xD9AE63, look), td = OldColor.of(0x6B8298, look)
        let b = k.badge?(o, hub.vr)
        let bar: Color? = b?.1 == "late" ? red : b?.1 == "soon" ? yel : nil
        return HStack(spacing: 6) {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                let cs0 = k.chip?(o, st.boat) ?? []
                // 「pre」 칩은 이름 앞 (옛 renderVoyage 의 「예정」)
                ForEach(Array(cs0.filter { $0.1 == "pre" }.enumerated()), id: \.offset) { _, c in OChip(s: c.0) }
                Text(k.name(o).isEmpty ? I18n.t("(이름 없음)") : k.name(o)).font(.bt(size: 16.5, weight: .regular))
                    .foregroundStyle(OldColor.of(0xF1F7FC, look)).kerning(-0.02 * 16.5)
                // 옛 앱 정기점검 목록 — 이름 옆 「초안」 (seedb)
                if k.kind == "maint" && o.b("seed") { SeedBadge() }
                ForEach(Array(cs0.filter { $0.1 != "pre" }.enumerated()), id: \.offset) { _, c in OChip(s: c.0, kind: c.1) }
                Spacer(minLength: 0)
                if let b {
                    Text(b.0).font(.bt(size: 12.5, weight: b.1 == "late" ? .semibold : .medium)).lineLimit(1)
                        .foregroundStyle(b.1 == "late" ? red : b.1 == "soon" ? yel : td)
                }
            }
            let s = k.subB?(o, st.boat) ?? k.sub(o)
            if !s.isEmpty { Text(s).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, look)).lineSpacing(3).padding(.top, 7) }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { isNew = false; open = o }
        if let re = k.rowEnd { re(o) }
        }
        .overlay(alignment: .leading) { if let bar { RoundedRectangle(cornerRadius: 2).fill(bar).frame(width: 2.5).padding(.vertical, 14).offset(x: -10) } }
        .listRowSeparatorTint(OldColor.of(0xFFFFFF, 0.055, look))
    }

    var body: some View {
        let rowsAll = k.order(list.rows.filter(k.match)).filter { x in hit.map { $0(x) } ?? true }
        // 예정은 날짜가 가까운 것이 위로 (옛 voySoonFirst), 지난 항해는 최근 것이 위
        let planRows: [J] = plans.map { p in Array(rowsAll.filter { p($0) }.reversed()) } ?? []
        let rows: [J] = plans.map { p in rowsAll.filter { !p($0) } } ?? rowsAll
        VStack(spacing: 0) {
        // 옛 gearViewBtn · mntBar 도면쪽 — 「도면」/「목록」, 수리 도면이면 「완료된 수리」
        if pinKind {
            HStack(spacing: 8) {
                Spacer()
                if onMap && k.kind == "repair" {
                    Button(I18n.t("완료된 수리")) { pm.showDone.toggle() }.buttonStyle(OldTab(on: pm.showDone, look: Store.shared.theme))
                }
                Button(I18n.t(onMap ? "목록" : "도면")) { pm.toggleView(k.kind) }.buttonStyle(.mr)
            }.padding(.horizontal, 12)
        }
        if onMap {
            ScrollView { MrMap(sub: k.kind) }
                .safeAreaInset(edge: .bottom) { Color.clear.frame(height: fab.isEmpty ? 0 : 88) }
        } else {
        ZStack(alignment: .bottomTrailing) {
            List {
                if let h = header { h(list.rows) }
                if !planRows.isEmpty {
                    VoySec(s: "예정된 항해")
                    ForEach(planRows) { o in row(o) }
                    VoySec(s: "지난 항해")
                }
                if rows.isEmpty && !noHit.isEmpty {
                    Text(I18n.t(noHit)).font(.bt(size: 12.5)).lineSpacing(8).multilineTextAlignment(.center).foregroundStyle(OldColor.of(0x7C93A8, st.theme))   // 옛 .mrnone
                        .frame(maxWidth: .infinity).padding(.top, 26).padding(.bottom, 12)
                } else if rows.isEmpty && k.emptyTitle.isEmpty {
                    // 옛 .mrnone — 머리글이 없는 빈 화면(항해일지 · 연락처 · 문서)은 가운데 안내 한 줄뿐, 단추는 오른쪽 아래 + 하나
                    // 옛 마지막 .mrnone{#7C93A8; 12.5px; 가운데; margin-top 26; line-height 1.7}
                    VStack(spacing: 6) { ForEach(k.emptyLines, id: \.self) { Text(emptyLine($0)).font(.bt(size: 12.5)).lineSpacing(8).multilineTextAlignment(.center)
                        .foregroundStyle(OldColor.of(0x7C93A8, st.theme)) } }
                        .frame(maxWidth: .infinity).padding(.top, 26).padding(.bottom, 12)
                } else if rows.isEmpty {
                    EmptyBox(k: k, locked: st.locked, look: st.theme, add: { add() }, addBoat: { addBoatReview() })
                }
                if let sf = sections {
                    ForEach(sf(rows)) { sec in
                        if !sec.name.isEmpty { RecSecHead(sec: sec) }
                        if !sec.note.isEmpty { Text(I18n.t(sec.note)).font(.bt(size: 12.5)).lineSpacing(8).multilineTextAlignment(.center)   // 옛 .mrnone
                            .foregroundStyle(OldColor.of(0x7C93A8, st.theme)).frame(maxWidth: .infinity).padding(.top, 26).padding(.bottom, 12) }
                        ForEach(sec.rows) { o in row(o) }
                    }
                } else {
                    ForEach(rows) { o in row(o) }
                }
            }.listStyle(.plain)
            // 옛 body.hasfab — 「+」 가 맨 아래 줄을 가리지 않게
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: fab.isEmpty ? 0 : 88) }
        }
        }
        }
        .fabActs(fab)
        .onAppear { list.watch(st.boat?.id, k.coll); pinOpen() }
        .onChange(of: st.cur) { _ in list.watch(st.boat?.id, k.coll) }
        .onChange(of: pm.open) { _ in pinOpen() }
        .onChange(of: list.rows.count) { _ in pinOpen() }
        .sheet(item: $open) { o in RecEditView(k: k, start: o, isNew: isNew, locked: st.locked) { open = nil } }
        .sheet(item: $other) { o in RecEditView(k: Kinds.gear, start: o, isNew: false, locked: st.locked) { other = nil } }
    }
}

// 목록 묶음 하나 — 머리줄(접기 · 빨강 · 노랑 · 개수) · 안내 한 줄 · 줄들
struct RecSec: Identifiable {
    let id: String
    var name = ""; var closed = false; var red = 0; var yel = 0; var n = 0; var note = ""
    var rows: [J] = []
    var tap: (@MainActor () -> Void)? = nil
}

// 옛 마지막 .emptybox — 바탕 rgba(255,255,255,.05) · 점선 1px rgba(255,255,255,.14) · 모서리 12 · 안쪽 22×16 · line-height 1.85
//   > b 15px var(--th) 아래 10 · > div 12.5px var(--tx) · .emptysub(끝 줄) 11.5px var(--tm) 위 8 · .mrbtn 위 14
//   옛 빈 화면 단추 — 보기 전용이면 감춘다 (옛 body.locked [onclick*="needEdit("]). 리뷰는 「+ 내 배 리뷰」 도 (옛 renderReviews)
//   옛 renderContacts — 연락처 · 문서는 빈 줄 안내만 (단추는 오른쪽 아래 + 하나)
struct EmptyBox: View {
    let k: Kind; let locked: Bool; let look: String; let add: () -> Void; let addBoat: () -> Void
    var body: some View {
        let last = (!k.emptyTitle.isEmpty && k.emptyLines.count >= 2) ? k.emptyLines.count - 1 : -1
        VStack(spacing: 0) {
            if !k.emptyTitle.isEmpty { Text(I18n.t(k.emptyTitle)).font(.bt(size: 15, weight: .bold)).foregroundStyle(OldColor.of(0xF1F7FC, look)).padding(.bottom, 10) }
            ForEach(Array(k.emptyLines.enumerated()), id: \.offset) { i, s in
                if i == last { Text(emptyLine(s)).font(.bt(size: 11.5)).lineSpacing(9).foregroundStyle(OldColor.of(0x8AA0B4, look)).padding(.top, 8) }
                else { Text(emptyLine(s)).font(.bt(size: 12.5)).lineSpacing(10).foregroundStyle(OldColor.of(0xD6E2EC, look)) }
            }
            if !locked && !k.addLabel.isEmpty && k.kind != "contact" && k.kind != "vdoc" {
                Button(I18n.t(k.addLabel)) { add() }.buttonStyle(OldTab(on: false, look: look)).padding(.top, 14)
                if k.kind == "review" { Button(I18n.t("+ 내 배 리뷰")) { addBoat() }.buttonStyle(OldTab(on: false, look: look)).padding(.top, 8) }
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16).padding(.vertical, 22).frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(OldColor.of(0xFFFFFF, 0.05, look)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(OldColor.of(0xFFFFFF, 0.14, look), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        .padding(.vertical, 6)
    }
}

struct RecSecHead: View {
    let sec: RecSec
    var body: some View {
        // 옛 마지막 규칙 — .ghead{margin-top 32px; padding-bottom 9px; gap 8px} · b{10.5px; 600; #8FA6BA; .15em}
        //   .garr{#7089A0; 10px} · .gsum{11px; 700; var(--tm); .8} · .gdot{5px} · .gcnt{10.5px; #8AA0B4}
        let look = Store.shared.theme
        let tm = OldColor.of(0x8AA0B4, look)
        HStack(spacing: 8) {
            Text(sec.closed ? "▸" : "▾").font(.bt(size: 10)).foregroundStyle(OldColor.of(0x7089A0, look)).frame(width: 10)
            Text(sec.name).font(.bt(size: 10.5, weight: .semibold)).kerning(0.15 * 10.5).foregroundStyle(OldColor.of(0x8FA6BA, look))
            if sec.red > 0 || sec.yel > 0 {
                HStack(spacing: 4) {
                    if sec.red > 0 { Circle().fill(OldColor.of(0xF05B52, look)).frame(width: 5, height: 5); Text(String(sec.red)).font(.bt(size: 11, weight: .bold)).foregroundStyle(tm.opacity(0.8)) }
                    if sec.yel > 0 { Circle().fill(OldColor.of(0xE8B33C, look)).frame(width: 5, height: 5); Text(String(sec.yel)).font(.bt(size: 11, weight: .bold)).foregroundStyle(tm.opacity(0.8)) }
                }
            }
            Spacer()
            Text(String(sec.n)).font(.bt(size: 10.5)).foregroundStyle(tm)
        }
        .padding(.horizontal, 2).padding(.top, 24).padding(.bottom, 9)   // 옛 .ghead{padding 0 2 9}
        .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0xFFFFFF, 0.055, look)).frame(height: 1) }   // 옛 .ghead 아랫줄 rgba(255,255,255,.055)
        .padding(.bottom, 2)
        .contentShape(Rectangle())
        .onTapGesture { sec.tap?() }
    }
}

struct RecEditView: View {
    let k: Kind; let start: J; let isNew: Bool; let locked: Bool; var onClose: () -> Void
    @State private var o: J
    @State private var errs: [String: String] = [:]
    @ObservedObject private var tick = TrkTick.shared
    @ObservedObject private var vgo = VoyMapGo.shared
    @State private var live = PhotoLive()
    init(k: Kind, start: J, isNew: Bool, locked: Bool, onClose: @escaping () -> Void) {
        self.k = k; self.start = start; self.isNew = isNew; self.locked = locked; self.onClose = onClose
        _o = State(initialValue: start)
    }
    private var voy: Bool { k.kind == "voyage" }
    // ★ 사진 — 옛 앱 mrPickPhoto · vphFilePick: 고르면 바로 줄여서 창고로 보내고 주소를 붙인다(기다리지 않는다).
    //   창이 열려 있으면 창에, 저장하고 닫은 뒤에 올라온 것은 기록에 바로, 취소했으면 창고에서도 치운다.
    //   ✕ 로 뺀 사진은 저장할 때 창고에서 치운다 (옛 mrDelPhoto · vphDel 의 dropPhotos). 취소하면 그대로 둔다.
    // ★ 출항 예정 알림 — 알림 칸은 고르는 그 자리에서 서버로 나간다(옛 planNotiSync). 창에서 바꾼 날짜 · 시각은 [저장] 해야 들어가니
    //   저장하면 저장한 것으로 다시 맞추고, 취소하면 기록에 있는 것으로 되돌린다 (없는 기록이면 지운다). 남의 폰이 엉뚱한 때 울리지 않게.
    private func planSave(_ x: J) {
        guard voy, !PlanNoti.get(x).who.isEmpty, let bid = Store.shared.boat?.id else { return }
        Task { @MainActor in _ = await PlanNoti.sync(Store.shared.boatDoc(bid), x) }
    }
    private func planBack() {
        guard voy, !PlanNoti.get(o).who.isEmpty, let bid = Store.shared.boat?.id, !o.id.isEmpty else { return }
        let vid = o.id, coll = k.coll
        Task { @MainActor in
            if let db = Store.shared.getRec(bid, coll, vid) { _ = await PlanNoti.sync(Store.shared.boatDoc(bid), db) }
            else { await PlanNoti.drop(PlanNoti.id(bid, vid)) }
        }
    }
    private func calc(_ eng: Bool) {
        guard let h = eng ? Leg.engineHours(o) : Leg.sailHours(o) else { Say.tell(I18n.t("출발 시각과 도착 시각을 먼저 입력해 주세요")); return }
        if !eng { o = o.with(["hours": h]); return }
        let n = Leg.logs(o).filter { Leg.SAIL_ENGINE[$0.s("kind") ?? ""] != nil || $0.s("kind") == "엔진ON" || $0.s("kind") == "엔진OFF" }.count
        if n > 0 { o = o.with(["engineH": h]); return }
        let q = I18n.t("중간 기록에 엔진을 끄고 켠 기록이 없습니다.\n\n") + I18n.tsub("항해 내내 엔진을 켠 것으로 간주하고 {h}시간으로 입력할까요?", ["h": Leg.numS(h)]) + "\n"
            + I18n.t("세일링을 하셨다면 중간 기록에 \"세일 올림\"을 먼저 추가해 주세요.")
        Task { @MainActor in if await Say.ask(q, ok: I18n.t("추가")) { o = o.with(["engineH": h]) } }
    }
    private var hasPhotos: Bool { ["maint", "gear", "mlog", "review", "repair", "vdoc"].contains(k.kind) }
    // ★ 옛 pinBtns — 정기점검 · 장비 · 수리 창의 「도면」 줄. 핀을 찍으러 갈 때는 고친 것을 저장하고 창을 닫는다
    //   (옛 앱 창은 고치는 그대로 저장됐다. 여기는 [저장] 이 있으니 그 일을 대신 한다)
    private var pinHere: Bool { ["maint", "gear", "repair"].contains(k.kind) }
    private func leave() {
        live.open = false; live.saved = true
        let now = Set(Photos.urlsOf(o)); Photos.drop(Photos.urlsOf(start).filter { !now.contains($0) })
        Store.shared.put(k.coll, o)
        onClose()
    }
    // ★★★ 5.36 옛 mrNeedTitle · mrTitleErr — 이름(내용) 없는 기록은 저장하지 않는다. 칸 바로 아래에 알린다.
    //   옛 rvSetPrice — 산 값은 숫자만 받는다 (「50만원쯤」 을 그대로 담으면 값을 견주는 자리에서 못 쓴다)
    // 옛 mrLeaveOk (5.36) — 바뀐 것이 있으면 묻는다 (「수정한 내용을 저장하지 않고 나갈까요?」 · 계속 수정 / 나가기)
    private func askLeave() async {
        if JSONText.str(o.o) != JSONText.str(start.o) {
            if !(await Say.ask(I18n.t("수정한 내용을 저장하지 않고 나갈까요?"), ok: I18n.t("나가기"), no: I18n.t("계속 수정"), warn: true)) { return }
        }
        cancel(); planBack(); onClose()
    }
    // 옛 NUM_FIELD — 숫자여야 하는 칸과 그 성한 범위 (엔진 가동 -5시간, 주유 999999L 가 그대로 들어갔다)
    private static let NUM_FIELD: [(String, Double, String)] = [("liters", 100000, "주유량"), ("cost", 100000000, "금액"), ("hours", 10000, "시간"),
        ("engineH", 10000, "엔진 시간"), ("nm", 100000, "거리"), ("soonDays", 365, "임박")]
    private func numErr(_ x: J) -> (String, String)? {
        let keys = Set((k.fieldsOf?(x) ?? k.fields).map { $0.key })
        for (key, mx, name) in RecEditView.NUM_FIELD where keys.contains(key) {
            let raw = Val.str(x.o[key]).trimmingCharacters(in: .whitespaces)
            if raw.isEmpty { continue }
            let pre = I18n.t(name) + " — "
            guard let n = Double(raw), n.isFinite else { return (key, pre + I18n.t("숫자를 입력해 주세요.")) }
            if n < 0 { return (key, pre + I18n.t("0보다 작은 값은 입력할 수 없습니다.")) }
            if n > mx { return (key, pre + I18n.tsub("{n}까지 입력할 수 있습니다.", ["n": Int64(mx)])) }
        }
        return nil
    }
    private func needErr(_ x: J) -> (String, String)? {
        if let e = numErr(x) { return e }
        let blank = { (k0: String) -> Bool in (x.s(k0) ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
        if k.kind == "repair" && blank("title") { return ("title", I18n.t("내용을 입력해 주세요")) }
        if k.kind == "maint" && blank("name") { return ("name", I18n.t("점검 항목을 입력해 주세요")) }
        if k.kind == "sched" && blank("title") { return ("title", I18n.t("제목을 입력해 주세요")) }
        if k.coll == "reviews" {
            let raw = Val.str(x.o["price"]).trimmingCharacters(in: .whitespaces)
            if !raw.isEmpty && Pub.rvPrice(raw) == nil {
                return ("price", I18n.t("구입 가격") + " — " + I18n.t("숫자만 입력해 주세요.") + "\n" + I18n.t("예: 120000"))
            }
        }
        return nil
    }
    private func priceFix(_ x: J) -> J {
        if k.coll != "reviews" { return x }
        let raw = Val.str(x.o["price"]).trimmingCharacters(in: .whitespaces)
        var s = ""
        if !raw.isEmpty, let n = Pub.rvPrice(raw) { s = n == n.rounded() && abs(n) < 1e15 ? String(Int64(n)) : String(n) }
        return Val.str(x.o["price"]) == s ? x : x.with(["price": s])
    }
    // 옛 mrDelete — 묻고 휴지통으로 옮긴 뒤 「되돌리기」 를 단다
    private func del() async {
        let n0 = k.name(start)
        let nm = !n0.isEmpty ? n0 : (start.s("name") ?? start.s("title") ?? "").isEmpty ? I18n.t("항목") : (start.s("name") ?? start.s("title") ?? "")
        let q = I18n.tsub("\"{name}\"을(를) 휴지통으로 옮길까요?\n\n휴지통에서 되돌릴 수 있습니다.", ["name": nm])
        if !(await Say.ask(q, ok: I18n.t("휴지통으로"))) { return }
        cancel()
        // ★★★ 4.139 — 기록 중인 항해를 지우면 먼저 멈춘다. 그래야 여태 모은 점이 휴지통 사본에도 들어간다 (옛 trkStopFor)
        let s0 = start, c = k.coll, kd = k.kind
        if voy { Trk.beforeDelete(s0.id) { Store.shared.deleteRec(c, kd, s0) } }
        else { Store.shared.deleteRec(c, kd, s0) }
        onClose()
        let te = J(o: ["id": kd + "_" + s0.id, "kind": kd, "data": s0.o])
        Say.snack(I18n.t("휴지통으로 옮겼습니다"), "good", act: (I18n.t("되돌리기"), { Store.shared.mrRestore(te) }))
    }
    private func cancel() {
        guard live.open else { return }
        live.open = false
        let s0 = Set(Photos.urlsOf(start)); Photos.drop(Photos.urlsOf(o).filter { !s0.contains($0) })
    }
    // 옛 logAddAt — 항적 선을 짚은 자리 · 시각으로 중간 기록을 꽂고, 그 자리 날씨도 받아 둔다. 실패해도 조용히 넘어간다
    private func voyLogAt(_ la: Double, _ lo: Double, _ tm: String) -> String {
        let id = Store.newId(), slot = "log:" + id
        let g: [String: Any] = ["id": id, "time": tm, "kind": Fish.isFishing(Store.shared.boat) ? "포인트" : "세일", "text": "", "wx": NSNull(),
                                "pos": ["lat": la, "lon": lo, "acc": NSNull(), "manual": true] as [String: Any]]
        let x = o.with(["logs": o.arr("logs") + [g], "seed": false])
        o = x; Trk.saveVoyage(x)
        if !tm.isEmpty {
            o = Leg.putWx(o, slot, ["text": I18n.t("불러오는 중…"), "at": "", "spot": ""] as [String: Any])
            Task { @MainActor in
                let w = await Leg.capture(o, slot)
                let y = Leg.putWx(o, slot, w); o = y; Trk.saveVoyage(y)
            }
        }
        return slot
    }
    private func addPhotos(_ slot: String, _ files: [Data]) {
        if voy && Photos.slotGet(o, slot).count + files.count > Photos.VPH_MAX {
            Say.tell(I18n.tsub("사진은 한 곳에 최대 {n}장까지 추가할 수 있습니다.", ["n": Photos.VPH_MAX])); return
        }
        guard let b = Store.shared.boat?.id else { return }
        let id = o.id, coll = k.coll, lv = live
        resizeEach(files) { url in
            Task {
                let u = await Task.detached { await Photos.store([url]).photos.first }.value ?? url
                if lv.open { o = Photos.slotSet(o, slot, Photos.slotGet(o, slot) + [u]) }
                else if lv.saved {
                    if let db = Store.shared.getRec(b, coll, id) { Store.shared.putRec(b, coll, Photos.slotSet(db, slot, Photos.slotGet(db, slot) + [u]), push: true) }
                } else { Photos.drop([u]) }
            }
        }
    }
    private func delPhoto(_ slot: String, _ i: Int) {
        var l = Photos.slotGet(o, slot); guard l.indices.contains(i) else { return }
        l.remove(at: i); o = Photos.slotSet(o, slot, l)
    }
    // ★ 항해일지 — 항적 칸(점 · 받은 수 · 화면 꺼짐 기록)은 기록 장치가 뒤에서 고친다. 창이 들고 있는 사본에 그것만 다시 읽어 온다
    //   (옛 앱은 창이 항해 그 자체를 보고 다시 그렸다 — renderVoyage · openMR)
    private func reread() {
        guard voy, let b = Store.shared.boat?.id, !o.id.isEmpty, let db = Store.shared.getRec(b, k.coll, o.id) else { return }
        var m = o.o
        for key in ["trk", "trkSvc", "trkBg", "trkStat", "trkRule"] { if let v = db.o[key] { m[key] = v } }
        o = J(o: m)
    }
    var body: some View {
        NavigationStack {
            // 옛 logFocus · logShowOnMap — 목록의 그 줄로 · 지도 쪽으로 옮겨 간다 (scrollIntoView)
            ScrollViewReader { proxy in
            Form {
                if let top = k.top { top(o) { x in o = x } }
                let fields = k.fieldsOf?(o) ?? k.fields
                ForEach(fields, id: \.key) { f in
                    // 옛 앱 항해일지 — 위치 공개 바로 밑, 동승자 위에 항적 기록 줄 (trkBox)
                    if voy && f.key == "crew" { TrkBox(o: o); TrkPubBox(o: o) { x in o = x }; RideBox(o: o, edit: !locked) { x in o = x }; CrewPickRow(o: o, edit: !locked) { x in o = x } }
                    // 옛 앱 mrField — 칸을 하나라도 고치면 초안 표시(seed)가 사라진다 (it[k]=v; it.seed=false)
                    // 옛 앱 — 낚시배일 때만 출발 칸 위에 물때와 조과가 붙는다 (tideRow · catchBox). 요트 · 보트 항해일지는 그대로다
                    if voy && !Ride.isPlan(o) && f.key == "from" && Fish.isFishing(Store.shared.boat) { TideRow(o: o, edit: !locked); CatchBox(o: o, edit: !locked) }
                    // 옛 앱 — 출발 칸과 도착 칸 사이에 중간 기록 (출발 → 중간 기록 → 도착 순서로 읽힌다)
                    if voy && !Ride.isPlan(o) && f.key == "to" { LogsBox(o: o, edit: !locked) { x in o = x }.id("vlogs") }
                    // ★ 옛 앱 4.99 — 항해 전체를 말하는 숫자들도 제 묶음 「이 항해」
                    if voy && !Ride.isPlan(o) && f.key == "nm" {      // 옛 <div class="secl">이 항해</div> — .secl(11.5 · 800 · .1em · #A8BCCC · margin 16 18 0)
                        Secl(text: I18n.t("이 항해")).padding(.top, 16).padding(.leading, 18)
                            .listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4.5, trailing: 0)) }
                    // 옛 mCycleRow — 정기점검 「주기」 는 한 줄(주기 숫자 · 일/주/개월 · 엔진 n 시간) — 단위 · 엔진 칸은 그 줄 안에
                    if k.kind == "maint" && (f.key == "unit" || f.key == "hrs" || f.key == "lastDate") { EmptyView() }
                    // 옛 legRow — 출발 · 도착의 지명 · 시각 칸은 그 칸(.legc) 안에 (LegBox 가 그린다)
                    else if voy && !Ride.isPlan(o) && ["from", "timeOut", "to", "timeIn"].contains(f.key) { EmptyView() }   // 마지막 칸은 MaintLast 가 그린다
                    else if k.kind == "maint" && f.key == "soonDays" {
                        SoonRow(o: o, edit: !locked) { v in o = k.onSet(o, "soonDays", v).with(["seed": false]) }
                    }
                    else if k.kind == "maint" && f.key == "months" {
                        CycleRow(o: o, edit: !locked, err: errs["months"] ?? errs["hrs"]) { key, v in
                            errs["months"] = nil; errs["hrs"] = nil
                            let n = k.onSet(o, key, v); o = n.b("seed") ? n.with(["seed": false]) : n
                        }
                    } else {
                    // 옛 durRow(…, .minib.blu 「출발·도착 시각으로 계산」 · 「중간 기록으로 계산」) — 계산 단추는 그 칸 줄 끝에
                    let calcTrail: AnyView? = (voy && !locked && !Ride.isPlan(o) && (f.key == "hours" || f.key == "engineH"))
                        ? AnyView(Button(I18n.t(f.key == "engineH" ? "중간 기록으로 계산" : "출발·도착 시각으로 계산")) { calc(f.key == "engineH") }.buttonStyle(MiniStyle(blu: true)))
                        : (k.kind == "vdoc" && f.key == "expiry" ? Vdoc.due(o) : nil)
                    FieldView(f: f, o: o, edit: !locked, seed: k.kind == "maint", err: errs[f.key], trail: calcTrail) { v in
                        if errs[f.key] != nil { errs[f.key] = nil }
                        let n = k.onSet(o, f.key, v); o = n.b("seed") ? n.with(["seed": false]) : n
                    }
                    }
                    if voy && !Ride.isPlan(o) && f.key == "nm" { VoyNmNote(o: o, edit: !locked) { v in o = o.with(["nm": v]) }.listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)) }
                    // 옛 fillSailHours · fillEngineHours — 칸 옆 계산 단추
                    if voy && !Ride.isPlan(o) && f.key == "engineH" { VoyEngNote(o: o, edit: !locked) { v in o = o.with(["engineH": v]) }.listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)) }
                    // 옛 앱 — 동승 칸 바로 밑에 출항 예정 알림 (planNotiBox, 예정 항해에서만)
                    if voy && f.key == "crew" { PlanNotiBox(o: o) { x in o = x } }
                    // 옛 앱 항해일지 — 출발 · 도착 칸에 그 자리 사진 (phOut · phIn)
                    if voy && !Ride.isPlan(o) && (f.key == "timeOut" || f.key == "timeIn") {
                        let slot = f.key == "timeOut" ? "out" : "in"
                        // 옛 legRow — 지금 출발 / 도착 · 다시 시작 · 도착 날짜 · 날씨 · 좌표 (LegView.swift)
                        // 옛 .legc 한 칸 — ● 출발/도착 · 단추 · [지명][시각] · 날짜 · 게이지 · 날씨 · 좌표 · 그 자리 사진
                        let ph: AnyView? = (!locked || !Photos.slotGet(o, slot).isEmpty)
                            ? AnyView(VoyPhotoBox(list: Photos.slotGet(o, slot), edit: !locked, onFiles: { addPhotos(slot, $0) }, onDel: { delPhoto(slot, $0) }))
                            : nil
                        LegBox(o: o, slot: slot, edit: !locked, tail: ph) { x in o = x }
                            .listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    }
                    // 항해일지 — 엔진 시간 다음에 항적 지도 (옛 앱 openVoyage 의 trkmap 자리)
                    //   기록 중이면 아직 저장 안 된 점까지 그린다 (옛 trkRaw)
                    if voy && f.key == "engineH" {
                        // 옛 logAddAt — 항적 선을 짚으면 그 자리 · 그 시각으로 중간 기록 하나 (종류: 낚시배는 포인트, 아니면 세일), 날씨도 받아 둔다
                        VoyageMap(o: Trk.withLive(o), onLine: locked ? nil : { la, lo, tm in voyLogAt(la, lo, tm) }).id("trkMap")
                        // ★ 옛 앱 4.99 — 자리와 상관없는 사진은 지도 밑 「이 항해 사진」
                        VStack(alignment: .leading, spacing: 6) {
                            Secl(text: I18n.t("이 항해 사진")).padding(.top, 16).padding(.leading, 18)      // 옛 .secl(margin 16 18 0)
                            Text(I18n.t("출발·도착·중간 기록에 넣지 않은 사진입니다")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme))   // 옛 .mrm(padding 2 14 6)
                                .padding(.horizontal, 14).padding(.top, 2 - 6).padding(.bottom, 6 - 6)
                            VoyPhotoBox(list: Photos.slotGet(o, "all"), edit: !locked, onFiles: { addPhotos("all", $0) }, onDel: { delPhoto("all", $0) })
                        }
                        .listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4.5, trailing: 0))
                    }
                    if let after = k.after {
                        // 칸 밑에 붙는 줄들(장비 · 담당 · 알림 · 마지막 · 정비수첩 …)도 칸과 같은 판 — 회색 목록 바탕 없이, 좌우 0 · 위아래 4.5
                        after(f, o, !locked) { x in o = x }
                            .listRowBackground(Color.clear).listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 4.5, leading: 0, bottom: 4.5, trailing: 0))
                    }
                    // 옛 앱 기록 창 — 메모 밑 「사진」 줄 (정기점검 · 장비 · 정비수첩 · 리뷰 · 수리 · 문서)
                    if hasPhotos && f.key == "note" {
                        MrPhotoRow(list: Photos.slotGet(o, "all"), edit: !locked, onFiles: { addPhotos("all", $0) }, onDel: { delPhoto("all", $0) })
                        if pinHere { PinRow(type: k.kind, o: o, edit: !locked, set: { x in o = x }) { leave() } }
                    }
                }
                if hasPhotos && !fields.contains(where: { $0.key == "note" }) {
                    MrPhotoRow(list: Photos.slotGet(o, "all"), edit: !locked, onFiles: { addPhotos("all", $0) }, onDel: { delPhoto("all", $0) })
                    if pinHere { PinRow(type: k.kind, o: o, edit: !locked, set: { x in o = x }) { leave() } }
                }
                if !locked { ForEach(Array(k.acts(o).enumerated()), id: \.offset) { _, a in ActBtn(label: I18n.t(a.0), ok: a.0 == "완료 처리") {
                    if let q = k.actAsk?(o, a.0) {
                        let fn = a.1, label = I18n.t(a.0)
                        Task { @MainActor in if await Say.ask(q, ok: label) { o = fn(o) } }
                    } else { o = a.1(o) }
                }   // 옛 .mrrow.edt > .mrbtn.ok 「완료 처리」 · .mrbtn 「아직 가동 중입니다」 — 바탕 없는 줄(위아래 2 · 사이 6)
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0)) } }
                if let foot = k.foot, k.kind != "gear" { foot(o, !locked) { x in o = x } }
            }
            .scrollContentBackground(.hidden)      // 옛 판 바탕(#071522)이 보이게
            // 장비의 할 일은 폼 줄이 아니라 머리줄 [⋯] 목록 (옛 actOv) — 빈 줄이 생기지 않게 바탕에 단다
            .background { if k.kind == "gear", let foot = k.foot { foot(o, !locked) { x in o = x } } }
            .onChange(of: vgo.focus) { f in if voy && f != nil { withAnimation { proxy.scrollTo("vlogs", anchor: .top) } } }
            .onChange(of: vgo.want) { w in if voy && w != nil { withAnimation { proxy.scrollTo("trkMap", anchor: .center) } } }
            }
            .navigationTitle(I18n.t(k.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소")) { Task { await askLeave() } }.buttonStyle(OldTab(on: false, look: Store.shared.theme)) }   // 옛 .tab.nvL
                // 옛 openMR .mrtop.nvbar — [취소] · 제목 · [삭제](.tab.acthead.warn) · [저장](.tab.on.nvsave 800). 삭제는 맨 아래가 아니라 머리줄에 (옛 4.120)
                // 옛 actHead — 할 일이 삭제 하나뿐이면 그 단추, 여럿(장비)이면 [⋯]
                if k.kind == "gear" && !locked { ToolbarItem(placement: .navigationBarTrailing) { Button {
                    let dl: (() -> Void)? = isNew ? nil : { Task { await del() } }
                    ActSheet.shared.del = dl; ActSheet.shared.open = true
                } label: { Text(verbatim: "⋯") }.buttonStyle(OldTab(on: false, look: Store.shared.theme)) } }
                if k.kind != "gear" && !isNew && !locked { ToolbarItem(placement: .navigationBarTrailing) { Button { Task { await del() } } label: {
                    // .tab.acthead.warn — 옛 CSS 에 .tab.warn 규칙이 없어 보통 .tab 과 같은 색이다 (빨강은 [⋯] 칸 안의 .actlist button.warn 만)
                    Text(I18n.t("삭제")) }.buttonStyle(OldTab(on: false, look: Store.shared.theme)) } }
                if !locked { ToolbarItem(placement: .confirmationAction) { Button {
                    if let e = needErr(o) { errs = [e.0: e.1]; RecFocus.shared.want = e.0; return }
                    o = priceFix(o)
                    live.open = false; live.saved = true
                    let now = Set(Photos.urlsOf(o)); Photos.drop(Photos.urlsOf(start).filter { !now.contains($0) })
                    if voy { Trk.saveVoyage(o); planSave(o) } else { Store.shared.put(k.coll, o) }
                    onClose() } label: { Text(I18n.t("저장")).fontWeight(.heavy) }.buttonStyle(OldTab(on: true, look: Store.shared.theme)) } }   // 옛 .tab.on.nvsave 800
            }
            .onChange(of: tick.n) { _ in reread() }
            // 정비 절차 단계 사진이 다 올라갔을 때 창이 아직 열려 있나 본다 (GearUi HowBlock)
            .environment(\.photoLive, live)
            // 고치는 중에는 쓸어서 닫지 않는다 — [취소]·[저장]으로 닫아야 올리던 사진이 어디로 갈지 정해진다
            .interactiveDismissDisabled(!locked)
        }
    }
}

// 옛 voyNm 설명 줄 · suggestRow(it, 'nm') — 거리를 어떻게 쟀는지, 비어 있으면 잰 값을 [적용]
private struct VoyNmNote: View {
    let o: J; let edit: Bool; let fill: (String) -> Void
    var body: some View {
        if let d = Oth.voyNm(o) {
            VStack(alignment: .leading, spacing: 4) {
                // 옛 .mrm(padding 0 0 8 74 · #7b8794)
                if d.from == "track" { Text(I18n.tsub("항적 {n}개로 측정한 거리입니다", ["n": d.pts])).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).padding(.leading, 74).padding(.bottom, 8) }
                if d.from == "marks" { Text(I18n.tsub("기록한 위치 {n}곳을 직선으로 연결한 거리입니다. 실제 항로보다 짧습니다.", ["n": d.pts])).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).padding(.leading, 74).padding(.bottom, 8) }
                if edit && (o.s("nm") ?? "").trimmingCharacters(in: .whitespaces).isEmpty && d.from != "typed" {
                    let v = String(format: "%.1f", d.nm)
                    HStack {
                        Text(I18n.tsub(d.from == "track" ? "항적 {p}개로 측정한 {v} NM" : "위치 {p}개를 직선으로 이은 거리 {v} NM · 실제 항로보다 짧음", ["p": d.pts, "v": v]))
                            .font(.bt(size: 12)).lineSpacing(3).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
                        Button(I18n.t("적용")) { fill(v) }.buttonStyle(MiniStyle(grn: true))   // 옛 .posrow · .minib.grn
                    }.padding(.leading, 74).padding(.top, 2).padding(.bottom, 8)
                }
            }
        }
    }
}

// 옛 앱 — 엔진 시간 밑 설명 (세일링 · 엔진을 끈 시간) · suggestRow(it, 'engineH') (navEngine 으로 잰 값을 [적용])
private struct VoyEngNote: View {
    let o: J; let edit: Bool; let fill: (String) -> Void
    @ObservedObject private var st = Store.shared
    var body: some View {
        let a = Double(o.s("hours") ?? "") ?? 0, b = Double(o.s("engineH") ?? "") ?? 0
        let h = (a > 0 && b >= 0 && a >= b) ? (Logic.durText(a - b).isEmpty ? I18n.t("0분") : Logic.durText(a - b)) : "—"
        VStack(alignment: .leading, spacing: 4) {
            Text(I18n.t("엔진 시간은 항해 시간 안에 들어 있습니다.") + " " + I18n.tsub(Fish.isFishing(st.boat) ? "엔진을 끈 시간은 {h}입니다." : "세일링 시간은 {h}입니다.", ["h": h]))
                .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).padding(.leading, 74).padding(.bottom, 8)   // 옛 .mrm(padding 0 0 8 74)
            if edit && (o.s("engineH") ?? "").trimmingCharacters(in: .whitespaces).isEmpty, let e = Leg.navEngine(o) {
                let v = String(format: "%.1f", e.h)
                HStack {
                    Text(I18n.tsub("출발~도착 기준 {v} 시간", ["v": v]) + " · " + (e.marks > 0 ? I18n.tsub("엔진 표시 {n}개 반영", ["n": e.marks]) : I18n.t("계속 켜 둔 것으로 처리")))
                        .font(.bt(size: 12)).lineSpacing(3).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
                    Button(I18n.t("적용")) { fill(v) }.buttonStyle(MiniStyle(grn: true))   // 옛 .posrow · .minib.grn
                }.padding(.leading, 74).padding(.top, 2).padding(.bottom, 8)
            }
        }
    }
}

// ★ 항적 기록 줄 — 옛 앱 trkBox. 기록 중이면 「기록 중 · 점 수」 와 [새로고침] [중지],
//   아직 안 켜진 항해(예정 항해가 아니고, 도착을 안 적은 것, 다른 항해를 기록하는 중이 아닌 것)에는 [항적 기록 시작].
//   켤 길이 화면에 없으면 사람은 켤 수가 없다.
private struct TrkBox: View {
    let o: J
    @ObservedObject private var store = Store.shared
    @ObservedObject private var tick = TrkTick.shared
    var body: some View {
        let look = store.theme
        let id = o.id
        let _ = tick.n
        if Trk.isOn(id) {
            // ★ 4.117 — 점 개수 글과 색은 countText · quietFor 한 군데서만 정한다
            let quiet = Trk.quietFor() >= Trk.QUIET_S
            // 옛 trkBox — .mrrow(.mrlbl 항적 · b.mrv 기록 중 · .minib 새로고침 · .minib 중지) + .mrnone 왼쪽
            VStack(alignment: .leading, spacing: 0) {
                MrRowV(label: I18n.t("항적"), look: look) {
                    Text(I18n.t("기록 중") + " · " + Trk.countText()).font(.bt(size: 15))
                        .foregroundStyle(OldColor.of(quiet ? 0xD9AE63 : 0x5FB894, look)).frame(maxWidth: .infinity, alignment: .leading)
                    Button(I18n.t("새로고침")) { Trk.drain(); Trk.bufStat(); Trk.live() }.buttonStyle(MiniStyle())
                    Button(I18n.t("중지")) { Trk.stopSay() }.buttonStyle(MiniStyle())   // 옛 .minib.warn (따로 꾸밈 없음)
                } under: { EmptyView() }
                ONone(s: I18n.t("알림이 떠 있는 동안 기록됩니다. 알림을 지우면 기록도 멈춥니다.") + "\n" + I18n.t("입항을 기록하면 자동으로 멈추고 저장됩니다."), left: true)
            }
        } else if !o.b("plan") && (o.s("timeIn") ?? "").trimmingCharacters(in: .whitespaces).isEmpty && !Trk.on() {
            // 옛 .mrrow — .mrlbl 항적 · .mrm · .mrbtn.ok
            MrRowV(label: I18n.t("항적"), look: look) {
                Text(I18n.t("아직 기록하지 않고 있습니다")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, look)).frame(maxWidth: .infinity, alignment: .leading)
                Button(I18n.t("항적 기록 시작")) { Trk.startSay(id) }.buttonStyle(.ok)
            } under: { EmptyView() }
        }
    }
}

// 옛 앱 trkBgRow — 화면이 꺼진 동안 위치가 안 들어온 적이 있으면 늘 남겨 둔다 + [해결 방법 보기]
private struct TrkBgRow: View {
    let o: J; let look: String
    var body: some View {
        let b = o.o["trkBg"] as? [String: Any]
        let n = (b?["n"] as? NSNumber)?.doubleValue ?? 0
        if n > 0 {
            let min = max(1, Int((((b?["sec"] as? NSNumber)?.doubleValue ?? 0) / 60).rounded()))
            VStack(alignment: .leading, spacing: 8) {
                Text(I18n.tsub("화면이 꺼져 있는 동안 위치 정보가 수신되지 않은 경우가 {n}번 있었습니다 (총 {m}분).", ["n": Int64(n), "m": min]))
                    .foregroundStyle(OldColor.of(0xD9AE63, look))
                Button(I18n.t("해결 방법 보기")) { Trk.wakeHelpSay() }.buttonStyle(.mr)
            }
        }
    }
}

// ★ 항해 한 건의 항적 지도 — 옛 앱 openVoyage 의 지도 · 끊긴 곳 안내 · 출처 · 빈 틀(.trkempty) 그대로 (안드로이드 Recs.kt VoyageMap 과 같다)
private struct VoyageMap: View {
    let o: J
    var onLine: ((Double, Double, String) -> String)? = nil
    @ObservedObject private var store = Store.shared
    @StateObject private var st = SeaMapState()
    @ObservedObject private var go = VoyMapGo.shared
    var body: some View {
        let look = store.theme
        let pts = TrkView.points(o), line = TrkView.line(o), has = TrkView.has(o)
        VStack(alignment: .leading, spacing: 6) {
            // 옛 .mrrow — .mrlbl 항적 · .mrm(#7b8794)
            MrRowV(label: I18n.t("항적"), look: look) {
                Text(I18n.t(has ? "끌어서 이동 · 두 손가락으로 확대" : "저장된 위치가 없습니다")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, look)).frame(maxWidth: .infinity, alignment: .leading)
            } under: { EmptyView() }
            // ★ 항적 선 위를 누르면 그 자리에 중간 기록을 꽂는다 — 사람은 몇 시였는지 기억 못 한다. 어디쯤이었는지를 기억한다 (옛 trkNearOnLine → logAddAt)
            // 옛 mapFlagTap — 깃발을 누르면 목록의 그 줄로 · 옛 logAddAt — 방금 꽂은 것도 그 줄로 (logFocus)
            SeaMap(st: st, pts: pts, line: line, track: true,
                   onFlag: { k in if k.hasPrefix("log:") { VoyMapGo.shared.focus = String(k.dropFirst(4)) } },
                   onTap: onLine.map { add in { q in if let hit = trkNearOnLine(o, st, Double(q.x), Double(q.y)) {
                       let k = add(hit.lat, hit.lon, hit.time); st.hot = k
                       if k.hasPrefix("log:") { VoyMapGo.shared.focus = String(k.dropFirst(4)) } } } })
                .frame(height: UIScreen.main.bounds.height * 0.44)
                // 옛 logShowOnMap — 목록의 중간 기록에서 「지도에서 보기」 를 누르면 지도를 그 자리로 옮기고 깃발을 도드라지게
                .onChange(of: go.want) { w in guard let w else { return }; st.go(w.lat, w.lon); st.hot = w.key; go.want = nil }
            if has {
                let gaps = TrkView.gaps(o)
                if !gaps.isEmpty {
                    Text(I18n.tsub("기록이 {n}곳에서 끊겼습니다. 끊긴 구간은 점선으로 표시됩니다.", ["n": gaps.count]) + "\n" +
                         gaps.map { TrkView.gapText($0) }.joined(separator: "\n") + "\n" +
                         I18n.t("점선은 마지막으로 수신한 위치와 다시 수신한 위치를 연결한 선입니다."))
                        .font(.bt(size: 12.5)).lineSpacing(4).foregroundStyle(OldColor.of(0xD9AE63, look)).padding(.top, 26)   // 옛 .mrnone 왼쪽 · var(--yel)
                }
                TrkBgRow(o: o, look: look)
                Text(I18n.t("기록 확인용 지도입니다. 실제 항해에는 공식 해도를 사용해 주세요.") + "\n" +
                     I18n.t("지도 © OpenSeaMap (CC BY-SA) · © OpenStreetMap contributors (ODbL)")).font(.bt(size: 12.5)).lineSpacing(4).foregroundStyle(OldColor.of(0x7C93A8, look)).padding(.top, 26)   // 옛 .mrnone 왼쪽
            } else {
                // 옛 앱 .trkempty — 점선 틀 · 가운데 글 · 어디를 누르면 되는지 · 「현재 위치를 출발 위치로 설정」
                VStack(spacing: 6) {
                    Text(I18n.t("위치를 기록하면 여기에 항적이 표시됩니다")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x9AA8B6, look))
                    Text(Rich.safe(I18n.t("출발·도착·중간 기록에서 <b style=\"color:#6FD9A0\">지금 여기</b> 또는 <b style=\"color:#8ab4d8\">지도에서</b>를 누르면 됩니다"), nil, ui: { OldColor.of($0, look) }))
                        .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, look))
                    if !store.locked { Button(I18n.t("현재 위치를 출발 위치로 설정")) { LegHere.shared.want = o.id }.buttonStyle(.mr).padding(.top, 4) }
                }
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

// ★ 옛 planLate('set') — 「시각 직접 입력」 이면 출발 시각 칸으로 데려가 바로 고치게 한다 (Medisafe 「Set Time」).
//   기록 창이 그 칸 열쇠를 보면 그 칸에 글자판을 띄운다. 안드로이드 Recs.kt RecFocus 와 같다.
@MainActor
final class RecFocus: ObservableObject {
    static let shared = RecFocus()
    @Published var want: String? = nil
}

// 옛 마지막 #mrPanel.full .mrrow — 바탕 rgba(9,24,39,.5) · 모서리 14 · 안쪽 13×15 · 사이 12 · 높이 70↑(기록 창 .rec)
//   .mrlbl{58px(영 76 · 러 100); 10.5px; 600; .12em; #8398AC} · 입력 칸은 바탕 없이 var(--th) (글자 크기는 16 — 사장님 규칙) · 자리글 #7C93A8
struct MrRowV<B: View, U: View>: View {
    let label: String; var help = ""; let look: String
    var lc = 0x8398AC      // 칸 이름 색 — 옛 .mrrow.wxauto .mrlbl 은 #d8b878
    @ViewBuilder let body0: () -> B
    @ViewBuilder let under: () -> U
    init(label: String, help: String = "", look: String, lc: Int = 0x8398AC, @ViewBuilder _ body0: @escaping () -> B, @ViewBuilder under: @escaping () -> U) {
        self.label = label; self.help = help; self.look = look; self.lc = lc; self.body0 = body0; self.under = under
    }
    var body: some View {
        // 옛 btLook — 글자를 키우면 칸 이름 자리를 넓힌다 (wide = 아주 크게 96 · 크게 84, 러 +30 · 영 +12), 보통은 58 · 영 76 · 러 100
        let fs = Store.shared.size, ln = I18n.lang()
        let wide: CGFloat = fs == "bigger" ? 96 : fs == "big" ? 84 : 0
        let lw: CGFloat = wide > 0 ? wide + (ln == "ru" ? 30 : ln == "en" ? 12 : 0) : (ln == "ru" ? 100 : ln == "en" ? 76 : 58)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                if !label.isEmpty {
                    HStack(spacing: 0) {
                        Text(label).font(.bt(size: 10.5, weight: .semibold)).kerning(0.12 * 10.5).foregroundStyle(OldColor.of(lc, look))
                            .fixedSize(horizontal: false, vertical: true)
                        if !help.isEmpty { HelpBtn(key: help) }
                    }.frame(width: lw, alignment: .leading)
                }
                body0()
            }
            .padding(.horizontal, 15).padding(.vertical, 13).frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(OldColor.of(0x091827, 0.5, look)))
            under()
        }
    }
}

private struct FieldView: View {
    let f: F; let o: J; let edit: Bool; var seed = false; var err: String? = nil; var trail: AnyView? = nil; let set: (Any) -> Void
    @State private var hh = ""
    @State private var mm = ""
    @State private var grpPop: GPop? = nil              // 옛 grpPick 창 (kind: pick · type)
    @StateObject private var grpAll = RecList()         // 옛 maintRows — allGrps 에 쓴다
    @ObservedObject private var rf = RecFocus.shared
    @FocusState private var focused: Bool
    private func takeFocus() {
        guard rf.want == f.key, edit else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)     // 옛 setTimeout 350 — 창이 다 그려진 뒤
            focused = true
            rf.want = nil
        }
    }
    var body: some View {
        content
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4.5, leading: 0, bottom: 4.5, trailing: 0))
    }
    // 틀린 곳 · 안내 — 줄 밑에
    @ViewBuilder private func note(_ look: String) -> some View {
        if let err { Text(err).font(.bt(size: 12)).foregroundStyle(OldColor.of(0xE4756A, look)).padding(.leading, 15) }
        // 옛 문서 미리 알림 밑 .mrm{padding 0 0 8 74 · #7b8794} — 값 칸 줄에 맞춘다
        else if !f.hint.isEmpty && f.key == "before" { Text(I18n.t(f.hint)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, look)).padding(.leading, 74).padding(.bottom, 8) }
        else if !f.hint.isEmpty && (edit || f.type != .check) { Text(I18n.t(f.hint)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, look)).padding(.leading, 15) }
    }
    // 옛 allGrps (maintRows = 장비 · 정비수첩이 아닌 것) — 지금 값이 목록에 없으면 끝에 붙인다
    private func grpList(_ cur: String) -> [String] {
        var gs = BoatType.allGrps(Store.shared.boat?.s("type"), grpAll.rows.filter { Kinds.maint.match($0) })
        if !cur.isEmpty && !gs.contains(cur) { gs.append(cur) }
        return gs
    }
    // 옛 mrGrpSet — 그 사람 말로 적은 것을 한국어 열쇠로 되돌려 저장 (keyBack(v, allGrps().concat(GEAR_SYS)))
    private func grpSet(_ v: String, _ gs: [String], _ dflt: String) {
        let back = (gs + Gear.SYS).first { $0 == v || I18n.t($0) == v } ?? v
        set(back.isEmpty ? dflt : back)
    }
    @ViewBuilder private var content: some View {
        let label = I18n.t(f.label)
        let cur = o.s(f.key) ?? ""
        let look = Store.shared.theme
        let th = OldColor.of(0xF1F7FC, look), tm = OldColor.of(0x8AA0B4, look)
        switch f.type {
        case .date where !edit && (f.key == "created" || f.key == "doneDate"):
            EmptyView()   // 옛 수리 — 보기 전용이면 발견 · 완료 날짜 줄은 없고 상태 줄 .mrv2 에 붙는다
        case .select where !edit && f.help == "status":
            // 옛 수리 보기 전용 — .st(고장 빨강 · 진행중 노랑 · 완료 흐림) + .mrv2 「발견 {d} · 완료 {d}」
            let stv = o.s("status") ?? "open"
            let cd: String = (o.s("created") ?? "").isEmpty ? "—" : o.s("created")!
            let dd: String = o.s("doneDate") ?? ""
            let dtail: String = dd.isEmpty ? "" : " · " + I18n.t("완료") + " " + dd
            let mrv2: String = I18n.t("발견") + " " + cd + dtail
            MrRowV(label: label, help: f.help, look: look) {
                Text(I18n.t(f.opts.first(where: { $0.0 == stv })?.1 ?? "고장"))
                    .font(.bt(size: 12.5, weight: stv == "open" ? .semibold : .medium)).kerning(0.01 * 12.5)
                    .foregroundStyle(OldColor.of(stv == "open" ? 0xE4756A : stv == "progress" ? 0xD9AE63 : 0x6B8298, look))
                Text(mrv2).font(.bt(size: 12)).foregroundStyle(tm)
                Spacer(minLength: 0)
            } under: { EmptyView() }
        case .check where f.key == "pubPrice":
            // 옛 리뷰 「가격 공개」 — .permb [공개] [나만 보기] · 보기 전용이면 b.mrv · 밑 .mrm(#7b8794) 안내
            MrRowV(label: label, help: f.help, look: look) {
                if edit {
                    HStack(spacing: 4) {   // 옛 .permb 사이 4
                        LvButton(label: I18n.t("공개"), on: o.b(f.key)) { set(true) }
                        LvButton(label: I18n.t("나만 보기"), on: !o.b(f.key)) { set(false) }
                    }
                    Spacer(minLength: 0)
                } else { Text(I18n.t(o.b(f.key) ? "공개" : "나만 보기")).font(.bt(size: 15)).foregroundStyle(th) }
            } under: {
                if let err { Text(err).font(.bt(size: 12)).foregroundStyle(OldColor.of(0xE4756A, look)).padding(.leading, 15) }
                else if !f.hint.isEmpty { Text(I18n.t(f.hint)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, look)).padding(.leading, 15).fixedSize(horizontal: false, vertical: true) }
            }
        case .check:
            // 옛 만탱크 — 체크 칸 + 같은 줄 안내(13px #7b8794) · 보기 전용이면 b.mrv 예 / —
            MrRowV(label: label, help: f.help, look: look) {
                if edit { HStack(spacing: 6) {   // 옛 label{gap 6}
                    OldCheck(on: o.b(f.key), look: look) { set(!o.b(f.key)) }
                    if !f.hint.isEmpty {
                        Text(I18n.t(f.hint)).font(.bt(size: 13)).foregroundStyle(OldColor.of(0x7B8794, look))
                            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                            .contentShape(Rectangle()).onTapGesture { set(!o.b(f.key)) }   // 옛 label — 글을 눌러도 켜진다
                    } else { Spacer(minLength: 0) }
                } } else { Text(o.b(f.key) ? I18n.t("예") : "—").font(.bt(size: 15)).foregroundStyle(th) }   // 옛 b.mrv
            } under: {
                if let err { Text(err).font(.bt(size: 12)).foregroundStyle(OldColor.of(0xE4756A, look)).padding(.leading, 15) }
            }
        case .select where edit && f.key == "gauge":
            // 옛 잔량 확인 창 — 연료 게이지는 .minib 단추들(고른 것 .grn)
            MrRowV(label: label, help: f.help, look: look) {
                FlowWrap(sp: 6) {
                    ForEach(f.opts.filter { !$0.0.isEmpty }, id: \.0) { v, l in
                        Button(l) { set(v) }.buttonStyle(MiniStyle(grn: cur == v))
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            } under: { note(look) }
        case .select:
            MrRowV(label: label, help: f.help, look: look) {
                Menu {
                    ForEach(f.opts, id: \.0) { v, l in Button(I18n.t(l)) { set(f.int ? (Int(v) ?? 0) as Any : v as Any) } }
                } label: {
                    HStack {
                        Text(I18n.t(f.opts.first(where: { $0.0 == cur })?.1 ?? f.opts.first?.1 ?? "")).font(.bt(size: 16)).foregroundStyle(th).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down").font(.bt(size: 11, weight: .semibold)).foregroundStyle(OldColor.of(0x6E8497, look))   // 옛 select 오른쪽 꺾쇠
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.disabled(!edit)
            } under: { note(look) }
        case .grp:
            // ★ 옛 grpPick · mrPickBtn(.mrpickb) — 누르면 고르기 창(계통 하나 · [선택]). 목록에 없는 것은 「직접 입력」 → askText('계통').
            //   정기점검은 비우지 않는다(기본 「기타」), 수리는 비워 둘 수 있다(「선택 안 함」, opts 로 알린다) (옛 5.27)
            let rep = !f.opts.isEmpty
            let dflt = rep ? "" : "기타"
            MrRowV(label: label, help: f.help, look: look) {
                Button { if edit { grpPop = GPop(kind: "pick") } } label: {
                    HStack {
                        Text(cur.isEmpty && rep ? (edit ? I18n.t("선택 안 함") : "—") : I18n.t(cur.isEmpty ? dflt : cur))
                            .font(.bt(size: 15)).foregroundStyle(th).lineLimit(1)
                        Spacer(minLength: 0)
                        if edit { Image(systemName: "chevron.down").font(.bt(size: 11, weight: .semibold)).foregroundStyle(OldColor.of(0x6E8497, look)) }   // 옛 .mrpickb 꺾쇠
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(!edit)
            } under: { note(look) }
            .onAppear { grpAll.watch(Store.shared.boat?.id, "maint") }
            .sheet(item: $grpPop) { p in
                let gs = grpList(cur)
                if p.kind == "pick" {
                    PickPane(title: (o.s("name") ?? "").isEmpty ? ((o.s("title") ?? "").isEmpty ? I18n.t(rep ? "수리" : "정기점검") : o.s("title")!) : o.s("name")!,
                             label: "계통",
                             opts: (rep ? [GOpt(v: "", name: "선택 안 함")] : []) + gs.map { GOpt(v: $0, name: $0) } + [GOpt(v: "__new", name: "직접 입력")],
                             cur: cur.isEmpty ? dflt : cur) { v in
                        guard let v else { grpPop = nil; return }
                        if v == "__new" { grpPop = GPop(kind: "type"); return }
                        grpPop = nil
                        if v.isEmpty { set(""); return }
                        grpSet(v, gs, dflt)
                    }
                } else {
                    AskSheet(title: I18n.t("계통"), initial: "") { s in
                        grpPop = nil
                        let x = (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        if !x.isEmpty { grpSet(x, gs, dflt) }
                    }
                }
            }
        case .stars:
            // 옛 리뷰 별점 — .rvstars 의 .rvsb(★ 23px · 꺼짐 #3a4653 · 켜짐 #E8B33C) · 별이 있으면 [초기화](.minib) · 보기 전용이면 b.mrv 별 글
            MrRowV(label: label, help: f.help, look: look) {
                let n = Int(o.n(f.key) ?? 0)
                if edit {
                    HStack(spacing: 0) {
                        ForEach(1...5, id: \.self) { i in
                            Button { set(i) } label: {
                                Text("★").font(.bt(size: 23)).foregroundStyle(OldColor.of(i <= n ? 0xE8B33C : 0x3A4653, look)).padding(.horizontal, 2)
                            }.buttonStyle(.plain)
                        }
                    }
                    if n > 0 { Button(I18n.t("초기화")) { set(0) }.buttonStyle(MiniStyle()) }
                } else {
                    Text(n > 0 ? Oth.rvStarText(n) : "—").font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, look))
                }
                Spacer(minLength: 0)
            } under: { EmptyView() }
        case .yesNo:
            MrRowV(label: label, help: f.help, look: look) {
                HStack(spacing: 8) { ForEach(f.opts, id: \.0) { v, l in
                    let on = (o.o[f.key] as? Bool).map { $0 ? "true" : "false" } == v
                    Button(I18n.t(l)) { if edit { set(v == "true") } }.buttonStyle(OldTab(on: on, look: look))
                } }
                Spacer(minLength: 0)
            } under: { note(look) }
        case .time where edit:
            // 옛 hmRow — .hmwrap(128 · 왼쪽 12) 숫자만 치는 시각 칸 + 밑 .hmsay, 안내가 있으면 같은 줄 .mrm(flex 1 · #7b8794)
            MrRowV(label: label, help: f.help, look: look) {
                RecHm(value: cur) { set($0) }
                if !f.hint.isEmpty {
                    Text(I18n.t(f.hint)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, look))
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                } else { Spacer(minLength: 0) }
            } under: {
                if let err { Text(err).font(.bt(size: 12)).foregroundStyle(OldColor.of(0xE4756A, look)).padding(.leading, 15) }
            }
        case .date where edit:
            // 옛 input[type=date] — 투명 칸(15 · 450 · th · 폭 142 이상), 누르면 휴대폰 날짜 고르기
            MrRowV(label: label, help: f.help, look: look) {
                RecDate(value: cur) { set($0) }
                if let trail { trail }   // 옛 문서 만료일 — 같은 줄 뒤 b.mrv 「{n}일 지남 · 남음」
                Spacer(minLength: 0)
            } under: { note(look) }
        case .dur:
            // 옛 앱 durJoin — 시간 + 분/60, 소수 둘째 자리, 둘 다 0 이면 ''
            MrRowV(label: label, help: f.help, look: look) {
                HStack(spacing: 6) {
                    TextField("", text: $hh).keyboardType(.numberPad).font(.bt(size: 16)).foregroundStyle(th).frame(width: 56).onChange(of: hh) { _ in push() }
                    Text(I18n.t("시간")).font(.bt(size: 14)).foregroundStyle(tm)
                    TextField("", text: $mm).keyboardType(.numberPad).font(.bt(size: 16)).foregroundStyle(th).frame(width: 56).onChange(of: mm) { _ in push() }
                    Text(I18n.t("분")).font(.bt(size: 14)).foregroundStyle(tm)
                }.disabled(!edit)
                if let trail { trail }
                Spacer(minLength: 0)
            } under: { note(look) }
            .onAppear {
                let h = o.n(f.key) ?? 0
                // 옛 durParts — 전체 분으로 반올림한 뒤 나눈다 (1.999 → 2시간 0분, 1시간 60분이 되지 않게)
                if h > 0 { let t2 = Int((h * 60).rounded()); hh = String(t2 / 60); mm = String(t2 % 60) }
            }
        default:
            MrRowV(label: label, help: f.help, look: look) {
                if !edit && f.type != .multi {
                    // 옛 보기 전용 — b.mrv(15 · 450) 값, 비면 「—」 (점검 이름은 「(이름 없음)」 · 수리 내용은 「(제목 없음)」)
                    let empty: String = f.ph == "점검 항목 이름" ? I18n.t("(이름 없음)") : f.ph == "고장·수리 내용" ? I18n.t("(제목 없음)") : "—"
                    if let trail {
                        Text(cur.isEmpty ? empty : cur).font(.bt(size: 15)).foregroundStyle(th)
                        trail; Spacer(minLength: 0)
                    } else {
                    Text(cur.isEmpty ? empty : cur).font(.bt(size: 15)).foregroundStyle(th)
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                Group {
                    if f.type == .multi {
                        TextField("", text: Binding(get: { cur }, set: { set($0) }), prompt: Text(I18n.t(f.ph)).foregroundColor(OldColor.of(0x7C93A8, look)), axis: .vertical)
                            .lineLimit(3...8).lineSpacing(6)
                    } else {
                        TextField("", text: Binding(get: { cur }, set: { v in
                            if f.type == .num {
                                if v.isEmpty { set("") } else if let d = Double(v) { set(f.int || d == d.rounded() ? Int64(d) as Any : d as Any) } else { set(v) }
                            } else { set(f.cells > 0 && wCells(v) > f.cells ? wClip(v, f.cells) : v) }
                        }), prompt: Text(I18n.t(f.ph)).foregroundColor(OldColor.of(0x7C93A8, look)))
                        .keyboardType(f.type == .num ? .decimalPad : .default).focused($focused)
                    }
                }
                .font(.bt(size: 16)).foregroundStyle(th).frame(minHeight: 44).disabled(!edit)
                }
                if !f.unit.isEmpty { Text(I18n.t(f.unit)).font(.bt(size: 14)).foregroundStyle(tm) }
                else if f.cells > 0 { Text("\(wCells(cur))/\(f.cells)").font(.bt(size: 12)).foregroundStyle(tm) }
                // 옛 앱 openMR('maint') 이름 줄 — 초안이면 「초안」 + helpBtn('seed')
                if seed && f.key == "name" && o.b("seed") { SeedBadge(); HelpBtn(key: "seed") }
            } under: { note(look) }
            .onAppear { takeFocus() }
            .onChange(of: rf.want) { _ in takeFocus() }
        }
    }
    private func push() {
        var a = max(0, Int(hh) ?? 0), b = max(0, Int(mm) ?? 0)
        if b >= 60 { a += b / 60; b %= 60; hh = String(a); mm = String(b) }
        set(a == 0 && b == 0 ? "" as Any : ((Double(a) + Double(b) / 60) * 100).rounded() / 100 as Any)
    }
}

// ── 항적 선 위의 한 점 찾기 (옛 trkNearOnLine 그대로)
//   화면 좌표(x,y)에서 가장 가까운 선분 위 점을 찾는다. TRK_TAP 안에 없으면 nil.
//   좌표는 두 점 사이를 그 비율로, 시각도 두 점 사이를 그 비율로 나눈다.
private let TRK_TAP = 26.0   // 손가락 굵기. 이보다 작으면 배 위에서 못 누른다.
@MainActor private func trkNearOnLine(_ o: J, _ st: SeaMapState, _ x: Double, _ y: Double) -> (lat: Double, lon: Double, time: String)? {
    let raw = TrkView.raw(o)
    if raw.count < 2 { return nil }
    let left = st.cx - st.w / 2, top = st.cy - st.h / 2, z = st.z
    func px(_ p: TrkView.Raw) -> Double { Merc.x(p.lo, z) - left }
    func py(_ p: TrkView.Raw) -> Double { Merc.y(p.la, z) - top }
    var bd = Double.greatestFiniteMagnitude, bi = -1, bu = 0.0
    for i in 1..<raw.count {
        let a = raw[i - 1], b = raw[i]
        let ax = px(a), ay = py(a), bx = px(b), by = py(b)
        let dx = bx - ax, dy = by - ay
        let len2 = dx * dx + dy * dy
        // 두 점이 같은 자리면 나눗셈이 터진다
        let u = len2 > 0 ? max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / len2)) : 0
        let qx = ax + dx * u, qy = ay + dy * u
        let d = hypot(x - qx, y - qy)
        if bi < 0 || d < bd { bd = d; bi = i; bu = u }
    }
    if bi < 0 || bd > TRK_TAP { return nil }
    let a = raw[bi - 1], b = raw[bi]
    let lat = a.la + (b.la - a.la) * bu
    let lon = a.lo + (b.lo - a.lo) * bu
    var time = ""
    if let ta = Track.ms(a.t), let tb = Track.ms(b.t) {
        let d = Date(timeIntervalSince1970: (Double(ta) + Double(tb - ta) * bu) / 1000)
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        time = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
    return (fix5(lat), fix5(lon), time)
}

// 옛 기록 창 시각 칸 (hmField · .tin.logtime) — 숫자 자판, 친 것을 다듬어 넣고 밑에 말로 되비친다(.hmsay). 비우면 지운다
struct RecHm: View {
    let value: String
    let onSet: (String) -> Void
    @State private var txt = ""
    @FocusState private var focus: Bool
    var body: some View {
        let look = Store.shared.theme
        VStack(alignment: .leading, spacing: 0) {
            TextField("", text: $txt, prompt: Text("--:--").foregroundColor(OldColor.of(0x7C93A8, look)))
                .keyboardType(.numberPad).font(.bt(size: 16)).monospacedDigit().kerning(0.08 * 16)
                .foregroundStyle(OldColor.of(0xF1F7FC, look)).frame(minHeight: 44)
                .focused($focus)
                .onChange(of: txt) { v in let x = Hm.type(v); if x != v { txt = x } }
                .onChange(of: focus) { f in if !f { commit() } }
                .onSubmit { commit() }
            let say = Hm.say(txt)
            if !say.isEmpty { Text(say).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x7B8794, look)).lineLimit(1).padding(.top, 3) }
        }
        .padding(.leading, 12).frame(width: 128, alignment: .leading)
        .onAppear { txt = Hm.norm(value) }
        .onChange(of: value) { v in if !focus { txt = Hm.norm(v) } }
    }
    private func commit() {
        guard let v = Hm.parse(txt) else {
            Say.tell(I18n.t("시각은 0000~2359 사이로 입력해 주세요."))
            txt = Hm.norm(value)
            return
        }
        txt = v
        if v != Hm.norm(value) { onSet(v) }
    }
}

// 옛 기록 창 날짜 칸 (input[type=date]) — 글자는 칸 그대로, 누르면 휴대폰 달력(투명하게 덮은 날짜 고르기)
struct RecDate: View {
    let value: String
    let onSet: (String) -> Void
    private static let fmt: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"; return f
    }()
    var body: some View {
        let look = Store.shared.theme
        let d: Date = Self.fmt.date(from: String(value.prefix(10))) ?? Date()
        ZStack(alignment: .leading) {
            Text(value.isEmpty ? " " : String(value.prefix(10))).font(.bt(size: 16)).monospacedDigit().foregroundStyle(OldColor.of(0xF1F7FC, look))
            DatePicker("", selection: Binding(get: { d }, set: { onSet(Self.fmt.string(from: $0)) }), displayedComponents: .date)
                .labelsHidden().datePickerStyle(.compact).opacity(0.011)
        }
        .frame(minWidth: 142, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// 기록 창 맨 아래 할 일 단추 — 옛 .mrbtn.ok(완료 처리) · .mrbtn(그 밖)
private struct ActBtn: View {
    let label: String; let ok: Bool; let go: () -> Void
    var body: some View {
        if ok { Button(label, action: go).buttonStyle(.ok) } else { Button(label, action: go).buttonStyle(.mr) }
    }
}
