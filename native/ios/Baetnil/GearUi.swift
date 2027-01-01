import SwiftUI

// ★ 장비 연결 · 정비수첩 단계 — 옛 앱 gearPickRow · gearPick · gearMakeFor · mlogBody · howBlock · gearBody ·
//   gearStatePick · gearRepairAsk · gearTieBlock · gearFindBlock · gearHistBlock · mrActs(장비) · gearReplace 를 그대로.
//   옛 앱 openMR(kind, id) 처럼 다른 기록을 그 자리에서 연다 — 지금 창은 밑에 그대로 둔다. 안드로이드 GearUi.kt 와 같다.

// 이 화면들이 띄우는 것 하나 — 다른 기록 창(rec) · 고르기(pick) · 글 받기(type · repair)
struct GPop: Identifiable {
    let id = UUID()
    var kind = "rec"
    var k: Kind? = nil
    var o: J? = nil
    var isNew = false
}

// 기록 창 안에서 연 다른 기록 창 (옛 앱 openMR)
struct GRec: View {
    let p: GPop
    let close: () -> Void
    @ObservedObject private var st = Store.shared
    var body: some View {
        if let k = p.k, let o = p.o {
            RecEditView(k: k, start: o, isNew: p.isNew, locked: st.locked, onClose: close)
        }
    }
}

// 기록 창의 사진 상태 — 정비 절차 단계 사진이 다 올라갔을 때 창이 아직 열려 있나 본다 (RecEditView 가 넣어 준다)
private struct PhotoLiveKey: EnvironmentKey { static let defaultValue: PhotoLive? = nil }
extension EnvironmentValues {
    var photoLive: PhotoLive? {
        get { self[PhotoLiveKey.self] }
        set { self[PhotoLiveKey.self] = newValue }
    }
}

// 옛 앱 .mrrow — 라벨 80 · 값 · 작은 단추
private struct LinkRow: View {
    let label: String; let value: String; let btn: String; let onBtn: () -> Void
    var body: some View {
        MrRowV(label: I18n.t(label), look: Store.shared.theme) {   // 옛 .mrrow .mrlbl
            Text(value).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
            Button(I18n.t(btn)) { onBtn() }.buttonStyle(MiniStyle(blu: true))   // 옛 .minib.blu
        } under: { EmptyView() }
    }
}

// 옛 앱 .ghead (마지막 규칙) — 위 30 · 밑 8 · 밑줄 var(--bd2) · b{11.5 700 #8FA6BA .04em} · .gcnt{10.5 #7C93A8 · 오른쪽}
//   n 이 nil 이면 개수 자리에 화살표만 (옛 gearFind 머리) · 아니면 개수 뒤 화살표(#7b8794)
private struct GHead: View {
    let title: String; let n: Int?; var arrow: String? = nil; var onTap: (() -> Void)? = nil
    var body: some View {
        let lk = Store.shared.theme
        HStack(spacing: 8) {
            Text(I18n.t(title)).font(.bt(size: 11.5, weight: .bold)).tracking(0.46).foregroundStyle(OldColor.of(0x8FA6BA, lk))
            Spacer(minLength: 0)
            if let n { Text(String(n)).font(.bt(size: 10.5)).foregroundStyle(OldColor.of(0x7C93A8, lk)) }
            if let a = arrow { Text(a).font(.bt(size: n == nil ? 10.5 : 15)).foregroundStyle(OldColor.of(n == nil ? 0x7C93A8 : 0x7B8794, lk)) }
        }
        .padding(.horizontal, 2).padding(.top, 30).padding(.bottom, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x132433, lk)).frame(height: 1) }
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { onTap?() }
    }
}

// 옛 앱 .mrbtn.gbtn — 제목 단추, 오른쪽에 상태 글자
private struct GBtn: View {
    let title: String; let st: String; let k: String; let onTap: () -> Void
    var body: some View {
        let sem = Sem.cur
        Button { onTap() } label: {
            HStack {
                Text(title).frame(maxWidth: .infinity, alignment: .leading)
                if !st.isEmpty {
                    Text(st).font(.bt(size: 13, weight: .bold))
                        .foregroundStyle(k == "late" ? sem.red : k == "soon" ? sem.amber : k == "ok" ? sem.green : sem.muted)
                }
            }.contentShape(Rectangle())
        }.buttonStyle(.mr)
    }
}

// 옛 앱 openForm 의 pick — 누르면 고른다
struct GOpt: Identifiable {
    let v: String; let name: String; var sub = ""; var tr = true
    var id: String { v }
}

struct PickSheet: View {
    let title: String; let opts: [GOpt]; let cur: String; let onPick: (String?) -> Void
    var body: some View {
        NavigationStack {
            // 옛 openForm pick — .fopt 상자(b 14.5 · 700 · span 12 #8a97a8, 고른 것 #12314a · 선 #4ad9ff)
            ScrollView {
                FoptPick(opts: opts.map { ($0.v, $0.tr ? I18n.t($0.name) : $0.name, $0.sub.isEmpty ? "" : I18n.t($0.sub)) }, cur: cur) { onPick($0) }
                    .padding(.horizontal, 16).padding(.vertical, 12)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소")) { onPick(nil) } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// 옛 앱 askText · openForm 의 글 칸 하나
struct AskSheet: View {
    let title: String; let initial: String
    var sub = ""; var label = ""; var ph = ""; var ok = "확인"
    var check: (String) -> String? = { _ in nil }
    // ★ 옛 openForm 의 글 칸 하나(form) — 화면 전체 쓰기 창, 맨 아래 [취소] [ok]. 옛 askText(작은 창)는 그대로 작은 창
    var form = false
    let onDone: (String?) -> Void
    @State private var v = ""
    @State private var err = ""
    @FocusState private var focus: Bool
    private func okNow() { if let e = check(v) { err = e } else { onDone(v) } }
    var body: some View {
        if form {
            NavigationStack {
                // 옛 #formBody — #formSub · .frow(칸 이름 위 · 어두운 칸)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if !sub.isEmpty { FormSub(text: sub) }
                        FField(label: label, v: $v, ph: ph, err: err)
                    }.padding(.horizontal, 36).padding(.vertical, 12)   // 옛 .formBox 안 20 + #formBody 안 16
                }
                .onChange(of: v) { _ in err = "" }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: ok, onOk: { okNow() }, onCancel: { onDone(nil) }) }
            }
            .onAppear { v = initial; focus = true }
        } else {
            // 옛 askText — tellShow 상자(.tellbox) 안 입력칸 .tellinp · [취소] [확인(.ok)] (안드로이드 AskText TellBox 와 같다)
            TellBoxView(title: title, msg: sub, ph: I18n.t(ph), btns: nil, ok: I18n.t(ok), no: I18n.t("취소"), warn: false,
                        done: { v, txt in onDone(v == nil ? nil : txt) }, initial: initial, check: check)
                .modifier(ClearSheet())
        }
    }
}

// ── 정기점검 · 수리의 「장비」 줄 (옛 앱 gearPickRow · gearPick · gearMakeFor)
//   등록 안 한 장비는 이름만 쳐 둘 수 있다 (gearName). 장비 목록 끝에 「직접 입력」 · 「장비 추가」.
struct GearPickRow: View {
    let o: J; let edit: Bool; let set: (J) -> Void
    @ObservedObject private var gh = GearHub.shared
    @State private var pop: GPop?
    var body: some View {
        let d = gh.db
        let now = Gear.gearOf(d, o.s("gearId"))
        let typed = now == nil ? (o.s("gearName") ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let v = now != nil ? I18n.t(Gear.sysOf(now)) + " · " + Gear.label(now) : (typed.isEmpty ? I18n.t("선택 안 함") : typed)
        let shown = now != nil ? Gear.label(now) : (typed.isEmpty ? "—" : typed)
        MrRowV(label: I18n.t("장비"), look: Store.shared.theme) {   // 옛 .mrrow .mrlbl
            if edit {
                Button { pop = GPop(kind: "pick") } label: { Text(v).frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.mr)
            } else {
                Text(shown).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let g = now { Button(I18n.t("장비 보기")) { pop = GPop(k: Kinds.gear, o: g) }.buttonStyle(MiniStyle(blu: true)) }   // 옛 .minib.blu
        } under: { EmptyView() }
        .sheet(item: $pop) { p in pane(p, d, typed) }
    }
    @ViewBuilder private func pane(_ p: GPop, _ d: Gear.Db, _ typed: String) -> some View {
        if p.kind == "pick" {
            // 옛 gearPick openForm — 칸 하나(「장비」 .fopt), 맨 아래 [취소] [선택]
            PickPane(title: nzs(o.s("name")) ?? nzs(o.s("title")) ?? I18n.t("장비"), label: "장비", opts: opts(d),
                     cur: typed.isEmpty ? (o.s("gearId") ?? "") : "__type") { x in picked(x) }
        } else if p.kind == "type" {
            AskSheet(title: I18n.t("장비"), initial: o.s("gearName") ?? "") { s in
                pop = nil
                if let s { set(o.with(["gearId": "", "gearName": s.trimmingCharacters(in: .whitespacesAndNewlines)])) }
            }
        } else {
            GRec(p: p) { pop = nil }
        }
    }
    private func nzs(_ s: String?) -> String? { (s ?? "").isEmpty ? nil : s }
    // 이 기록의 계통에 맞는 장비가 먼저, 나머지는 계통 차례 · 가나다
    private func opts(_ d: Gear.Db) -> [GOpt] {
        let pri = Gear.sysFor(o.s("grp") ?? "")
        func rank(_ g: J) -> Int { Gear.SYS.firstIndex(of: Gear.sysOf(g)) ?? 99 }
        func less(_ a: J, _ b: J) -> Bool {
            let ra = rank(a), rb = rank(b)
            if ra != rb { return ra < rb }
            return Gear.ko(Gear.label(a), Gear.label(b)) == .orderedAscending
        }
        let rows = Gear.gearRows(d)
        let first = rows.filter { pri.contains(Gear.sysOf($0)) }.sorted(by: less)
        let rest = rows.filter { !pri.contains(Gear.sysOf($0)) }.sorted(by: less)
        var out: [GOpt] = [GOpt(v: "", name: "선택 안 함")]
        for g in first + rest { out.append(GOpt(v: g.s("id") ?? "", name: Gear.label(g), sub: Gear.sysOf(g), tr: false)) }
        out.append(GOpt(v: "__type", name: "직접 입력"))
        out.append(GOpt(v: "__add", name: "장비 추가"))
        return out
    }
    private func picked(_ x: String?) {
        guard let x else { pop = nil; return }
        if x == "__type" { pop = GPop(kind: "type"); return }
        pop = nil
        if x == "__add" { let (g, r) = Gear.makeFor(o); Store.shared.put("maint", g); set(r); return }
        set(x.isEmpty ? o.with(["gearId": x]) : o.with(["gearId": x, "gearName": ""]))
    }
}

// ── 정비수첩 창의 이어진 것 (옛 앱 mlogBody — 정기점검 · 수리 · 장비 줄) 과 「정비 절차」 머리
struct MlogLinks: View {
    let o: J; let edit: Bool; let set: (J) -> Void
    @ObservedObject private var gh = GearHub.shared
    @State private var pop: GPop?
    var body: some View {
        let d = gh.db
        let m = Gear.maintOf(d, o.s("maintId"))
        let rp = Gear.repairOf(d, o.s("repairId"))
        let gears = Gear.gearRows(d).sorted { Gear.ko(Gear.label($0), Gear.label($1)) == .orderedAscending }
        let g = Gear.gearOf(d, o.s("gearId"))
        VStack(alignment: .leading, spacing: 8) {
            if let m { LinkRow(label: "정기점검", value: m.s("name") ?? "", btn: "항목 보기") { pop = GPop(k: Kinds.maint, o: m) } }
            if let rp { LinkRow(label: "수리", value: rp.s("title") ?? "", btn: "수리 보기") { pop = GPop(k: Kinds.repair, o: rp) } }
            if !gears.isEmpty { gearRow(gears, g) }
            // 옛 .secl(위 16) 「정비 절차」 · .mrm(padding 0 14 8 · #7b8794)
            Secl(text: I18n.t("정비 절차")).padding(.top, 16 - 8)
            Text(I18n.t("한 단계 = 사진 한 장 + 설명 한 줄. 다음에 같은 작업을 할 때나 같은 배를 타는 다른 사람이 참고할 수 있습니다."))
                .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).padding(.horizontal, 14).padding(.bottom, 8)
        }
        .sheet(item: $pop) { p in GRec(p: p) { pop = nil } }
    }
    private func gearRow(_ gears: [J], _ g: J?) -> some View {
        MrRowV(label: I18n.t("장비"), look: Store.shared.theme) {   // 옛 .mrrow .mrlbl
            if edit {
                Menu {
                    Button(I18n.t("선택 안 함")) { set(o.with(["gearId": ""])) }
                    ForEach(gears) { x in
                        Button(I18n.t(Gear.sysOf(x)) + " · " + Gear.label(x)) { set(o.with(["gearId": x.s("id") ?? ""])) }
                    }
                } label: {
                    Text(g.map { I18n.t(Gear.sysOf($0)) + " · " + Gear.label($0) } ?? I18n.t("선택 안 함")).frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(.mr)
            } else {
                Text(g.map { Gear.label($0) } ?? "—").font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let g { Button(I18n.t("장비 보기")) { pop = GPop(k: Kinds.gear, o: g) }.buttonStyle(MiniStyle(blu: true)) }   // 옛 .minib.blu
        } under: { EmptyView() }
    }
}

// ── 정비 절차 단계들 (옛 앱 howBlock 의 단계 · howAdd · howDel · howMove · howText · howPhoto · howPhotoDel)
//   한 단계 = 사진 한 장 + 설명 한 줄. 고치는 단추는 보기 전용일 때 감춘다 (옛 4.69 edt).
//   사진은 고르면 바로 줄여서 창고로 보낸다. 다 올라갔을 때 창이 열려 있으면 창에, 저장하고 닫았으면 기록에 바로, 취소했으면 창고에서도 치운다.
@MainActor final class HowBox { var o = J(o: [:]) }

struct HowBlock: View {
    let o: J; let edit: Bool; let set: (J) -> Void
    @Environment(\.photoLive) private var live
    @State private var box = HowBox()
    var body: some View {
        let _ = keep()
        let steps = Gear.howSteps(o)
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, x in
                HowStep(i: i, x: x, edit: edit,
                        onText: { v in step(i) { $0.with(["v": v]) } },
                        onPhoto: { files in photo(i, files) },
                        onPhotoDel: { step(i) { $0.with(["p": ""]) } },
                        onMove: { dd in move(i, dd) },
                        onDel: { del(i) })
            }
            if edit {
                Button {
                    if steps.count >= Gear.HOW_MAX { Say.tell(I18n.tsub("단계는 {n}개까지입니다.", ["n": Gear.HOW_MAX])) }
                    else { save(Gear.howSteps(box.o) + [J(o: ["v": "", "p": ""])]) }
                } label: {
                    Text(I18n.tsub("+ 단계 추가 ({n}/{m})", ["n": steps.count, "m": Gear.HOW_MAX])).frame(maxWidth: .infinity)
                }.buttonStyle(.mr)
            }
        }
    }
    private func keep() { box.o = o }
    private func save(_ a: [J]) { set(box.o.with(["how": a.map { $0.o }])) }
    private func step(_ i: Int, _ f: (J) -> J) {
        var a = Gear.howSteps(box.o)
        guard a.indices.contains(i) else { return }
        a[i] = f(a[i]); save(a)
    }
    private func move(_ i: Int, _ dd: Int) {
        var a = Gear.howSteps(box.o)
        let j = i + dd
        guard a.indices.contains(i), a.indices.contains(j) else { return }
        a.swapAt(i, j); save(a)
    }
    private func del(_ i: Int) {
        var a = Gear.howSteps(box.o)
        guard a.indices.contains(i) else { return }
        a.remove(at: i); save(a)
    }
    private func photo(_ i: Int, _ files: [Data]) {
        let lv = live, bx = box, put = set
        let recId = box.o.id
        let boatId = Store.shared.boat?.id
        resizeEach(Array(files.prefix(1))) { url in
            Task {
                let u = await Task.detached { await Photos.store([url]).photos.first }.value ?? url
                if lv == nil || lv?.open == true {
                    var a = Gear.howSteps(bx.o)
                    if a.indices.contains(i) { a[i] = a[i].with(["p": u]); put(bx.o.with(["how": a.map { $0.o }])) }
                } else if lv?.saved == true, let b = boatId, let db = Store.shared.getRec(b, "maint", recId) {
                    var a = Gear.howSteps(db)
                    if a.indices.contains(i) { a[i] = a[i].with(["p": u]); Store.shared.putRec(b, "maint", db.with(["how": a.map { $0.o }]), push: true) }
                    else { Photos.drop([u]) }
                } else {
                    Photos.drop([u])
                }
            }
        }
    }
}

private struct HowStep: View {
    let i: Int; let x: J; let edit: Bool
    let onText: (String) -> Void; let onPhoto: ([Data]) -> Void; let onPhotoDel: () -> Void
    let onMove: (Int) -> Void; let onDel: () -> Void
    @ObservedObject private var store = Store.shared
    @State private var view: ViewAt?
    var body: some View {
        let look = store.theme
        let p = x.s("p") ?? ""
        HStack(alignment: .top, spacing: 10) {
            Text(String(i + 1)).font(.bt(size: 14, weight: .bold))
                .frame(width: 28, height: 28).background(Circle().fill(OldColor.of(0x1B2E3E, look)))
            VStack(alignment: .leading, spacing: 6) {
                if !p.isEmpty {
                    PhotoImg(src: p, want: 1600, crop: false).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle()).onTapGesture { view = ViewAt(id: 0) }
                    if edit {
                        Button { onPhotoDel() } label: { Text(I18n.t("사진 삭제")).foregroundStyle(OldColor.of(0xE4756A, look)) }.buttonStyle(.mr)
                    }
                } else if edit {
                    PickBtns(onFiles: onPhoto)
                }
                TextField(I18n.t("이 단계의 작업 내용"), text: Binding(get: { x.s("v") ?? "" }, set: { onText($0) }), axis: .vertical)
                    .font(.bt(size: 17)).lineLimit(2...8).disabled(!edit)
                if edit {
                    HStack(spacing: 6) {
                        Button("↑") { onMove(-1) }.buttonStyle(.mr)
                        Button("↓") { onMove(1) }.buttonStyle(.mr)
                        Button { onDel() } label: { Text(I18n.t("삭제")).foregroundStyle(OldColor.of(0xE4756A, look)) }.buttonStyle(.mr)
                    }
                }
            }
        }
        .fullScreenCover(item: $view) { _ in PhotoViewer(list: [p], start: 0) { view = nil } }
    }
}

// ── 정기점검 · 수리 창 아래 「이 항목의 정비수첩」 · 「이 수리의 정비수첩」 과 「+ 정비수첩에 … 기록」
//   (옛 앱 openMR('maint' · 'repair') · addMlogForItem · addMlogForRepair — 제목·장비를 물려받는다)
struct MlogList: View {
    let o: J; let edit: Bool; let repair: Bool
    @ObservedObject private var gh = GearHub.shared
    @State private var pop: GPop?
    var body: some View {
        let d = gh.db
        let id = o.s("id") ?? ""
        let rows = repair ? Gear.mlogForRepair(d, id) : Gear.mlogForItem(d, id).sorted { ($0.s("date") ?? "") > ($1.s("date") ?? "") }
        VStack(alignment: .leading, spacing: 6) {
            if !rows.isEmpty {
                GHead(title: repair ? "이 수리의 정비수첩" : "이 항목의 정비수첩", n: rows.count)
                ForEach(rows) { x in row(d, x) }
            }
            if edit {
                Button { add(id) } label: {
                    Text(I18n.t(repair ? "+ 정비수첩에 수리 방법 기록" : "+ 정비수첩에 작업 방법 기록")).frame(maxWidth: .infinity)
                }.buttonStyle(.mr)
            }
        }
        .sheet(item: $pop) { p in GRec(p: p) { pop = nil } }
    }
    private func row(_ d: Gear.Db, _ x: J) -> some View {
        let n = Gear.howSteps(x).count
        // 옛 .mr.gitem — .ct(.cn{16.5 · 450 · #F1F7FC} · .chip 「n단계」) · .mrm{12 · #8098AD · 위 7} · padding 17 2 · 밑줄 var(--bd2)
        let lk = Store.shared.theme
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(Gear.mlogTitle(d, x)).font(.bt(size: 16.5)).kerning(-0.02 * 16.5).foregroundStyle(OldColor.of(0xF1F7FC, lk)).frame(maxWidth: .infinity, alignment: .leading)
                if n > 0 { OChip(s: I18n.tsub("{n}단계", ["n": n])) }
            }
            Text(x.s("date") ?? "").font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, lk)).padding(.top, 7)
        }
        .padding(.horizontal, 2).padding(.vertical, 17)
        .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x132433, lk)).frame(height: 1) }
        .contentShape(Rectangle())
        .onTapGesture { pop = GPop(k: Kinds.mlog, o: x) }
    }
    private func add(_ id: String) {
        let seed: [String: String] = repair
            ? ["repairId": id, "gearId": o.s("gearId") ?? "", "title": o.s("title") ?? ""]
            : ["maintId": id, "gearId": o.s("gearId") ?? "", "title": o.s("name") ?? ""]
        pop = GPop(k: Kinds.mlog, o: Gear.mlogNew(seed), isNew: true)
    }
}

// ── 장비의 「상태」 줄 (옛 앱 gearBody 상태줄 · gearStatePick · gearRepairAsk)
//   상태는 연결된 고장 기록에서 나온다. 「고장」 을 고르면 내용을 받아 수리목록에 추가하고, 「이상 없음」 이면 그 고장들을 완료 처리한다.
struct GearStateRow: View {
    let o: J; let edit: Bool
    @ObservedObject private var gh = GearHub.shared
    @State private var pop: GPop?
    var body: some View {
        let d = gh.db
        let sem = Sem.cur
        let open = Gear.gearRepair(d, o.s("id") ?? "").filter { $0.s("status") != "done" }
        let txt = open.isEmpty ? I18n.t("이상 없음") : I18n.tsub("고장 {n}", ["n": open.count])
        let col = open.isEmpty ? sem.green : sem.red
        MrRowV(label: I18n.t("상태"), look: Store.shared.theme) {   // 옛 .mrrow .mrlbl
            if edit {
                Button { pop = GPop(kind: "pick") } label: {
                    Text(txt).fontWeight(.bold).foregroundStyle(col).frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(.mr)
            } else {
                Text(txt).fontWeight(.bold).foregroundStyle(col).frame(maxWidth: .infinity, alignment: .leading)
            }
        } under: { EmptyView() }
        .sheet(item: $pop) { p in pane(p, open) }
    }
    @ViewBuilder private func pane(_ p: GPop, _ open: [J]) -> some View {
        if p.kind == "pick" {
            // 옛 gearStatePick openForm — 「상태」(.fopt 둘) · 맨 아래 [취소] [선택]
            PickPane(title: Gear.label(o), label: "상태", opts: [GOpt(v: "ok", name: "이상 없음"), GOpt(v: "bad", name: "고장", sub: "수리목록에 추가됩니다")],
                     cur: open.isEmpty ? "ok" : "bad") { v in picked(v, open) }
        } else if p.kind == "repair" {
            RepairAsk(g: o) { pop = nil }
        } else {
            GRec(p: p) { pop = nil }
        }
    }
    private func picked(_ v: String?, _ open: [J]) {
        if v == "bad" {
            pop = open.isEmpty ? GPop(kind: "repair") : GPop(k: Kinds.repair, o: open[0])
            return
        }
        pop = nil
        guard v == "ok", !open.isEmpty else { return }
        let list = open
        Task { @MainActor in
            if !(await Say.ask(I18n.tsub("이 장비의 고장 {n}건을 완료 처리할까요?", ["n": list.count]), ok: I18n.t("완료 처리"))) { return }
            for r in list { Store.shared.put("repair", r.with(["status": "done", "doneDate": today()])) }
        }
    }
}

// 옛 앱 gearRepairAsk — 내용을 먼저 받는다 (빈 제목으로는 안 만든다)
struct RepairAsk: View {
    let g: J; let close: () -> Void
    var body: some View {
        AskSheet(title: I18n.t("+ 고장"), initial: "", sub: I18n.tsub("{gear} · 수리목록에 추가됩니다", ["gear": Gear.label(g)]),
                 label: "내용", ph: "고장·수리 내용", ok: "추가",
                 check: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? I18n.t("내용을 입력해 주세요") : nil }, form: true) { v in
            close()
            guard let s = v?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return }
            let sys = Gear.sysOf(g)
            Store.shared.put("repair", J(o: ["id": Store.newId(), "grp": sys == "기타" ? "" : sys, "title": s, "status": "open", "gearId": g.s("id") ?? "",
                                             "note": "", "photos": [Any](), "pin": NSNull(), "created": today(), "doneDate": ""]))
            Say.tell(I18n.t("수리목록에 추가했습니다"), kind: "good")
        }
    }
}

// ── 장비 창의 「종류」 · 「제조사」 고르기 (옛 앱 datalist — 고르거나 직접 입력)
struct SuggestMenu: View {
    let list: [String]; let tr: Bool; let onPick: (String) -> Void
    var body: some View {
        if !list.isEmpty {
            Menu {
                ForEach(list, id: \.self) { v in Button(tr ? I18n.t(v) : v) { onPick(v) } }
            } label: {
                Text(I18n.t("선택") + " ▾")
            }.buttonStyle(.borderless)
        }
    }
}

// ── 장비 창의 이어진 기록들 (옛 앱 gearBody 의 hung · gearTieBlock · gearHistBlock · 이 장비의 부품)
struct GearLinks: View {
    let o: J; let edit: Bool
    @ObservedObject private var gh = GearHub.shared
    @ObservedObject private var hub = VRHub.shared
    @ObservedObject private var store = Store.shared
    @State private var pop: GPop?
    var body: some View {
        let d = gh.db
        let id = o.s("id") ?? ""
        let mts = Gear.gearMaint(d, id), rps = Gear.gearRepair(d, id), pts = Gear.gearParts(d, id)
        let logs = Gear.mlogForGear(d, id), rvs = Gear.rvForGear(d, id)
        let man = (o.s("manual") ?? "").trimmingCharacters(in: .whitespaces)
        VStack(alignment: .leading, spacing: 6) {
            // 옛 gearBody — 보기 전용이면 설명서 칸 대신 [설명서 열기]
            if !edit, !man.isEmpty, let u = URL(string: man), u.scheme == "http" || u.scheme == "https" {
                Link(destination: u) { Text(I18n.t("설명서 열기")) }.buttonStyle(.mr)
            }
            if !mts.isEmpty { maintList(mts) }
            if !rps.isEmpty { repairList(rps) }
            if !logs.isEmpty {
                GHead(title: "이 장비의 정비수첩", n: logs.count)
                ForEach(logs) { x in GBtn(title: Gear.mlogTitle(d, x), st: x.s("date") ?? "", k: "none") { pop = GPop(k: Kinds.mlog, o: x) } }
            }
            if !rvs.isEmpty {
                GHead(title: "이 장비의 리뷰", n: rvs.count)
                ForEach(rvs) { r in
                    GBtn(title: Gear.rvTitle(r), st: (r.n("stars") ?? 0) != 0 ? Gear.rvStarText(r.n("stars")) : "", k: "none") { pop = GPop(k: Kinds.review, o: r) }
                }
            }
            if edit { GearTie(g: o) }
            GearHist(g: o) { k, x in pop = GPop(k: k, o: x) }
            if !pts.isEmpty { partList(d, pts) }
            if mts.isEmpty && rps.isEmpty && pts.isEmpty && rvs.isEmpty && logs.isEmpty {
                Text(I18n.t("아직 연결된 기록이 없습니다. 아래에서 찾아 연결하실 수 있습니다.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
            }
        }
        .sheet(item: $pop) { p in GRec(p: p) { pop = nil } }
    }
    private func maintList(_ mts: [J]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            GHead(title: "이 장비의 정기점검", n: mts.count)
            ForEach(mts) { m in
                let s = Logic.mStatus(m, hub.vr)
                GBtn(title: (m.s("name") ?? "").isEmpty ? I18n.t("(이름 없음)") : (m.s("name") ?? ""), st: s.text, k: s.k) { pop = GPop(k: Kinds.maint, o: m) }
            }
        }
    }
    private func repairList(_ rps: [J]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            GHead(title: "이 장비의 수리", n: rps.count)
            ForEach(rps) { r in
                let st = r.s("status") ?? ""
                let lbl = st == "open" ? I18n.t("고장") : st == "progress" ? I18n.t("진행중") : st == "done" ? I18n.t("완료") : ""
                let k = st == "open" ? "late" : st == "progress" ? "soon" : st == "done" ? "ok" : "none"
                GBtn(title: (r.s("title") ?? "").isEmpty ? I18n.t("(제목 없음)") : (r.s("title") ?? ""), st: lbl, k: k) { pop = GPop(k: Kinds.repair, o: r) }
            }
        }
    }
    private func partList(_ d: Gear.Db, _ pts: [J]) -> some View {
        let look = store.theme
        return VStack(alignment: .leading, spacing: 6) {
            GHead(title: "이 장비의 부품", n: pts.count)
            ForEach(pts) { x in
                let l = Gear.lockerName(d, x)
                // 옛 .mr.gitem — .cn · .chip(#E8B33C) 「재고 부족」 · .mrm 수량 · 보관함
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        Text(x.s("name") ?? "").font(.bt(size: 16.5)).kerning(-0.02 * 16.5).foregroundStyle(OldColor.of(0xF1F7FC, look)).frame(maxWidth: .infinity, alignment: .leading)
                        if Self.low(x) { OChip(s: I18n.t("재고 부족"), kind: "yel") }
                    }
                    Text((x.s("qty") ?? "") + (x.s("unit") ?? "") + (l.isEmpty ? "" : " · " + l)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, look)).padding(.top, 7)
                }.padding(.horizontal, 2).padding(.vertical, 17)
                .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x132433, look)).frame(height: 1) }
            }
        }
    }
    // 옛 앱 stockLow — 최소 수량보다 적으면
    private static func low(_ x: J) -> Bool {
        let mn = x.n("min") ?? 0
        let qs = (x.s("qty") ?? "").trimmingCharacters(in: .whitespaces)
        guard mn > 0, qs.range(of: "^\\d+(\\.\\d+)?$", options: .regularExpression) != nil, let q = Double(qs) else { return false }
        return q < mn
    }
}

// 옛 앱 gearTieBlock · gearFindBlock · gearTieGo · gearTieUndo — 고른 것만 매단다. 매단 뒤에도 되돌릴 수 있다.
private struct GearTie: View {
    let g: J
    @ObservedObject private var gh = GearHub.shared
    @State private var picked: [String: Bool] = [:]
    @State private var last: [Gear.Tie] = []
    @State private var findOpen = false
    @State private var q = ""
    var body: some View {
        let d = gh.db
        let cs = Gear.guess(d, g)
        let find = Gear.findRows(d, Set(cs.map { $0.key }))
        VStack(alignment: .leading, spacing: 6) {
            if !last.isEmpty { undoRow(d) }
            if !cs.isEmpty { guessBlock(cs) }
            if !find.isEmpty { findBlock(find) }
            if !cs.isEmpty || !find.isEmpty {
                Button { tie(d, cs + find) } label: { Text(I18n.t("선택 항목 연결")).frame(maxWidth: .infinity) }.buttonStyle(.ok)
            }
        }
        .onChange(of: q) { _ in unpickHidden(find) }
    }
    private func undoRow(_ d: Gear.Db) -> some View {
        // 옛 .mrrow — b.mrv · .minib
        MrRowV(label: "", look: Store.shared.theme) {
            Text(I18n.tsub("방금 {n}건을 연결했습니다.", ["n": last.count])).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
            Button(I18n.t("되돌리기")) {
                let gid = g.s("id") ?? ""
                for c in last {
                    if let r = Gear.recOf(d, c.kind, c.id), Gear.gid(r) == gid { Store.shared.put(Gear.collOf(c.kind), r.with(["gearId": ""])) }
                }
                last = []
            }.buttonStyle(MiniStyle())   // 옛 gearTieUndo .minib
        } under: { EmptyView() }
    }
    private func tieRow(_ c: Gear.Tie) -> some View {
        let on = picked[c.key] ?? false
        // 옛 label.mrrow.gtierow — checkbox · .mrlbl 종류 · b.mrv 제목 · .st 곁말
        let lk = Store.shared.theme
        return MrRowV(label: "", look: lk) {
            Image(systemName: on ? "checkmark.square.fill" : "square").font(.system(size: 18)).foregroundStyle(OldColor.of(0x5FB894, lk))
            Text(I18n.t(Gear.TIE_LBL[c.kind] ?? "")).font(.bt(size: 10.5, weight: .semibold)).kerning(1.26).foregroundStyle(OldColor.of(0x8398AC, lk)).frame(width: 58, alignment: .leading)
            Text(c.title.isEmpty ? I18n.t("(제목 없음)") : c.title).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, lk)).frame(maxWidth: .infinity, alignment: .leading)
            Text(c.side).font(.bt(size: 12.5, weight: .semibold)).foregroundStyle(OldColor.of(0x8AA0B4, lk)).lineLimit(1)
        } under: { EmptyView() }
        .contentShape(Rectangle())
        .onTapGesture { picked[c.key] = !on }
    }
    private func guessBlock(_ cs: [Gear.Tie]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            GHead(title: "이 장비와 관련된 기록", n: cs.count)
            Text(I18n.t("선택한 것만 연결합니다. 연결한 뒤에도 되돌릴 수 있습니다.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
            // ★ 「모두 선택」 은 후보 칸만 건드린다 (찾기 칸은 하나씩 고르는 자리)
            HStack(spacing: 6) {
                Button(I18n.t("모두 선택")) { for c in cs { picked[c.key] = true } }.buttonStyle(MiniStyle())   // 옛 .minib
                Button(I18n.t("선택 해제")) { for c in cs { picked[c.key] = false } }.buttonStyle(MiniStyle())
            }
            ForEach(cs, id: \.key) { c in tieRow(c) }
        }
    }
    // 부품은 삼백 개가 넘어 처음엔 접어 둔다 — 글자를 치면 나온다
    private func shown(_ find: [Gear.Tie]) -> [Gear.Tie] {
        let qn = Gear.norm(q)
        return find.filter { qn.isEmpty ? $0.kind != "part" : Gear.norm($0.title).contains(qn) }
    }
    // ★ 안 보이게 된 줄은 고른 것도 푼다 — 보이는 것만 매달린다
    private func unpickHidden(_ find: [Gear.Tie]) {
        let vis = Set(shown(find).map { $0.key })
        for c in find where !vis.contains(c.key) { picked[c.key] = nil }
    }
    private func findBlock(_ find: [Gear.Tie]) -> some View {
        let list = shown(find)
        return VStack(alignment: .leading, spacing: 6) {
            GHead(title: "다른 기록에서 찾아 연결", n: nil, arrow: findOpen ? "▾" : "▸") { findOpen.toggle() }
            if findOpen {
                // 옛 .mrrow — 칸(테두리 없음) · .st 개수
                MrRowV(label: "", look: Store.shared.theme) {
                    MrText(ph: "제목으로 검색 (부품은 검색어를 입력해야 표시됩니다)", text: $q)
                    Text(String(list.count)).font(.bt(size: 12.5, weight: .semibold)).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme))
                } under: { EmptyView() }
                ForEach(list, id: \.key) { c in tieRow(c) }
            }
        }
    }
    private func tie(_ d: Gear.Db, _ all: [Gear.Tie]) {
        let keys = Set(picked.filter { $0.value }.map { $0.key })
        if keys.isEmpty { Say.tell(I18n.t("연결할 항목을 선택해 주세요.")); return }
        let gid = g.s("id") ?? ""
        var done: [Gear.Tie] = []
        for c in all where keys.contains(c.key) {
            if let r = Gear.recOf(d, c.kind, c.id), Gear.gid(r).isEmpty {
                Store.shared.put(Gear.collOf(c.kind), r.with(["gearId": gid])); done.append(c)
            }
        }
        last = done; picked = [:]
        Say.tell(I18n.tsub("{n}건을 이 장비에 연결했습니다.", ["n": done.count]), kind: "good")
    }
}

// 옛 앱 gearHistBlock — 설치 기간 · 교체 이력 · 정기점검 이력(접어 둔다)
private struct GearHist: View {
    let g: J; let open: (Kind, J) -> Void
    @ObservedObject private var gh = GearHub.shared
    @State private var unfold = false
    var body: some View {
        let d = gh.db
        let past = Gear.past(d, g)
        let sp = Gear.span(d, g)
        let lines = Self.lines(d, g)
        VStack(alignment: .leading, spacing: 6) {
            if Gear.isRetired(g) {
                Text(I18n.tsub("{a} ~ {b}에 설치돼 있던 장비입니다.", ["a": sp.0.isEmpty ? "?" : sp.0, "b": sp.1.isEmpty ? "?" : sp.1]) + "\n" +
                     I18n.t("현재 설치된 장비는 「교체 이력」 위쪽에 있습니다."))
                    .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
            }
            if !past.isEmpty {
                GHead(title: "교체 이력", n: past.count)
                ForEach(past) { x in
                    let s2 = Gear.span(d, x)
                    GBtn(title: Gear.label(x), st: (s2.0.isEmpty ? "?" : s2.0) + " ~ " + (s2.1.isEmpty ? "?" : s2.1), k: "none") { open(Kinds.gear, x) }
                }
            }
            if !lines.isEmpty {
                GHead(title: "정기점검 이력", n: lines.count, arrow: unfold ? "▾" : "▸") { unfold.toggle() }
                if unfold {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, ln in
                        // 옛 .mrrow — .mrlbl 날짜 · b.mrv 항목 이름
                        MrRowV(label: ln.0, look: Store.shared.theme) {
                            Text(ln.1).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
                        } under: { EmptyView() }
                    }
                }
            }
        }
    }
    private static func lines(_ d: Gear.Db, _ g: J) -> [(String, String)] {
        var out: [(String, String)] = []
        for m in Gear.gearMaint(d, g.s("id") ?? "") { for h in Gear.hist(d, g, m) { out.append((h, m.s("name") ?? "")) } }
        // 교체된 장비는 점검이 새것으로 옮겨 갔다 — 새것 쪽에서 이 장비 몫을 가져온다
        if Gear.isRetired(g), !(g.s("newId") ?? "").isEmpty {
            var cur = Gear.gearOf(d, g.s("newId")); var n = 0
            while let c = cur, n < 30 {
                n += 1
                for m in Gear.gearMaint(d, c.s("id") ?? "") { for h in Gear.hist(d, g, m) { out.append((h, m.s("name") ?? "")) } }
                cur = Gear.gearOf(d, c.s("newId"))
            }
        }
        return out.sorted { $0.0 > $1.0 }
    }
}

// 옛 ACT_LIST · actOv — 기록 창 머리줄 [⋯] 이 열고 닫는다
@MainActor final class ActSheet: ObservableObject {
    static let shared = ActSheet()
    @Published var open = false
    var del: (() -> Void)?
}

// ── 장비 창의 할 일 (옛 앱 mrActs: + 정비수첩 · + 정기점검 · + 고장 · + 제품 리뷰 · 교체)
struct GearActs: View {
    let o: J; let edit: Bool; let set: (J) -> Void
    @ObservedObject private var gh = GearHub.shared
    @ObservedObject private var sh = ActSheet.shared
    @State private var pop: GPop?
    @State private var pending: Int?          // 고른 할 일 — 칸이 다 내려간 뒤에 한다
    var body: some View {
        if edit {
            let id = o.s("id") ?? ""
            // 옛 actOpen — 머리줄 [⋯] 을 누르면 단추 목록이 올라온다(제목 없음, 맨 끝 [닫기]). 삭제는 .warn
            // 옛 .actbox — 공통 ActBoxView (아래에서 올라오는 칸 · 삭제는 .warn · 맨 끝 [닫기])
            let o0 = o
            let acts: [HeadAct] = [
                HeadAct(name: "+ 정비수첩") { pop = GPop(k: Kinds.mlog, o: Gear.mlogNew(["gearId": id, "title": ""]), isNew: true) },
                HeadAct(name: "+ 정기점검") { pop = GPop(k: Kinds.maint, o: Kinds.maint.fresh().with(["grp": Gear.sysOf(o0), "gearId": id]), isNew: true) },
                HeadAct(name: "+ 고장") { pop = GPop(kind: "repair") },
                HeadAct(name: "+ 제품 리뷰") {
                    let r = Kinds.review.fresh().with(["gearId": id, "maker": o0.s("maker") ?? "", "model": o0.s("model") ?? "",
                                                        "kind": o0.s("kind") ?? "", "sys": o0.s("sys") ?? ""])
                    pop = GPop(k: Kinds.review, o: r, isNew: true)
                },
            ] + (Gear.isRetired(o) ? [] : [HeadAct(name: "교체") { replace() }]) + (sh.del.map { d in [HeadAct(name: "삭제", warn: true) { d() }] } ?? [])
            Color.clear.frame(height: 0)
                .sheet(isPresented: $sh.open, onDismiss: { if let i = pending, i < acts.count { acts[i].run() }; pending = nil }) {
                    ActBoxView(acts: acts, close: { sh.open = false }, pick: { i in pending = i; sh.open = false })
                }
            .sheet(item: $pop) { p in pane(p) }
        }
    }
    @ViewBuilder private func pane(_ p: GPop) -> some View {
        if p.kind == "repair" { RepairAsk(g: o) { pop = nil } }
        else { GRec(p: p) { pop = nil } }
    }
    private func wide(_ label: String, _ act: @escaping () -> Void) -> some View {
        Button(I18n.t(label)) { act() }
    }
    // 옛 앱 gearReplace — 지난 장비는 지우지 않고 「교체 이력」 에 남긴다. 점검 · 부품 · 계통 · 종류 · 도면 핀은 새것으로 옮긴다
    private func replace() {
        let d = gh.db
        let o0 = o, put = set
        let id = o0.s("id") ?? ""
        let mts = Gear.gearMaint(d, id), pts = Gear.gearParts(d, id), rps = Gear.gearRepair(d, id)
        let msg = I18n.tsub("\"{name}\" 을(를) 새것으로 교체합니다.", ["name": Gear.label(o0)]) + "\n\n" +
            I18n.t("기존 장비는 삭제되지 않고 「교체 이력」에 남습니다.") + "\n\n" +
            I18n.tsub("새 장비로 옮겨지는 항목: 정기점검 {a}건 · 부품 {b}개 · 계통 · 종류 · 도면 핀", ["a": mts.count, "b": pts.count]) + "\n" +
            I18n.tsub("기존 장비에 남는 항목: 수리 {n}건 · 제조사 · 모델 · 일련번호 · 사진", ["n": rps.count])
        Task { @MainActor in
            if !(await Say.ask(msg, ok: I18n.t("교체"))) { return }
            let day = today()
            var pin: Any = NSNull()
            if let p = o0.o["pin"] as? [String: Any] {
                var np: [String: Any] = [:]
                for k in ["map", "x", "y"] { if let v = p[k] { np[k] = v } }
                pin = np
            }
            let g = Gear.gearNew().with(["sys": o0.s("sys") ?? "", "kind": o0.s("kind") ?? "", "pin": pin, "since": day, "oldId": id])
            let nid = g.s("id") ?? ""
            let old = o0.with(["retired": day, "newId": nid])
            Store.shared.put("maint", g); Store.shared.put("maint", old); put(old)
            for m in mts { Store.shared.put("maint", m.with(["gearId": nid])) }
            for x in pts { Store.shared.put("items", x.with(["gearId": nid])) }
            pop = GPop(k: Kinds.gear, o: g)
        }
    }
}
