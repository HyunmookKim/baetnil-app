import SwiftUI

// ===== 예정 항해 머리 줄 · 같이 타기 (옛 앱 rideBox · rideEdit · ridePush · rideStop · rideGoPost · planStart · planLate
//       — www/index.html 35674~35905 · 안드로이드 ui/RideUi.kt 와 같다)
//   ★ 창이 들고 있는 사본(o)을 바꾸고 바로 기록에도 넣는다 — 옛 앱은 고치는 그대로 저장됐고,
//     글판 글(ridePost)은 기록과 어긋나면 안 된다.

private struct RidePostOpen: Identifiable { let id = UUID(); let po: J }

struct RideBox: View {
    let o: J
    let edit: Bool
    var set: (J) -> Void
    @ObservedObject private var st = Store.shared
    @State private var form = false
    @State private var post: RidePostOpen?

    // 기록에 바로 넣는다 (옛 saveMR)
    private func put(_ x: J) { set(x); Trk.saveVoyage(x) }

    // 옛 rideEdit 첫머리
    private func openForm() {
        if Me.uid().isEmpty { Say.tell(I18n.t("로그인해야 같이 탈 사람을 구할 수 있습니다")); return }
        if (o.s("date") ?? "").isEmpty { Say.tell(I18n.t("먼저 출항 날짜를 정해 주세요")); return }
        form = true
    }

    var body: some View {
        if Ride.isPlan(o) {
            let look = st.theme
            let grey = OldColor.of(0x7B8794, look)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(I18n.t("예정")).foregroundStyle(Sem.cur.muted).frame(width: 80, alignment: .leading)
                    Text(I18n.t("아직 출항하지 않은 항해입니다")).fontWeight(.bold).frame(maxWidth: .infinity, alignment: .leading)
                    // 옛 .minib.grn — [출항했습니다]
                    if edit {
                        Button {
                            let cur = o, boat = st.boat
                            Task { @MainActor in await planStart(cur, boat) }
                        } label: {
                            Text(I18n.t("출항했습니다")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x5FB894, look))
                                .padding(.horizontal, 14).padding(.vertical, 7).frame(minHeight: 34)
                                .background(RoundedRectangle(cornerRadius: 11).fill(OldColor.of(0x5FB894, look).opacity(0.22)))
                        }.buttonStyle(.plain)
                    }
                }
                if !o.b("rideOn") {
                    HStack(spacing: 6) {
                        Text(I18n.t("같이 타기")).foregroundStyle(Sem.cur.muted).frame(width: 80, alignment: .leading)
                        Text(I18n.t("모집하면 게시판에 올라갑니다")).foregroundStyle(grey).frame(maxWidth: .infinity, alignment: .leading)
                        if edit { Button(I18n.t("크루 모집")) { openForm() }.buttonStyle(.ok) }
                    }
                } else {
                    RideSummary(o: o, grey: grey)
                    if edit {
                        HStack(spacing: 8) {
                            Spacer()
                            Button(I18n.t("모집 수정")) { openForm() }.buttonStyle(.mr)
                            // 옛 rideGoPost — 그 글을 연다
                            if !(o.s("ridePost") ?? "").isEmpty {
                                Button(I18n.t("게시판에서 보기")) {
                                    let pid = o.s("ridePost") ?? ""
                                    Task { @MainActor in
                                        if let p = await Ride.post(pid) { post = RidePostOpen(po: p) }
                                        else { Say.tell(I18n.t("게시판에 올리지 못했습니다.\n\n").trimmingCharacters(in: .whitespacesAndNewlines)) }
                                    }
                                }.buttonStyle(.mr)
                            }
                            // 옛 rideStop
                            Button {
                                let cur = o, boat = st.boat
                                Task { @MainActor in
                                    if !(await Say.ask(I18n.t("모집을 마감할까요?\n\n게시판에 올린 글은 마감 상태로 바뀝니다."), ok: I18n.t("마감@@단추"), warn: true)) { return }
                                    let x = cur.with(["rideOn": false]); put(x)
                                    await Ride.closePost(x, boat)
                                }
                            } label: { Text(I18n.t("모집 마감")).foregroundStyle(OldColor.of(0xE4756A, look)) }.buttonStyle(.mr)
                        }
                    }
                }
            }
            .sheet(isPresented: $form) {
                RideForm(o: o, boat: st.boat, onClose: { form = false }) { x in
                    form = false
                    put(x)
                    // 옛 ridePush — 게시판 길이 없으면(로그인 전) 저장만 했다고 말한다
                    if Login.user == nil { Say.tell(I18n.t("인터넷에 연결되면 게시판에 올라갑니다.\n\n모집 내용은 저장했습니다."), kind: "good"); return }
                    let boat = st.boat
                    Task { @MainActor in
                        let (y, why) = await Ride.push(x, boat)
                        if !why.isEmpty { Say.tell(I18n.t("게시판에 올리지 못했습니다.\n\n") + why, kind: "bad"); return }
                        if y.s("ridePost") != x.s("ridePost") { put(y) }
                    }
                }
            }
            .fullScreenCover(item: $post) { p in TalkOpenView(po0: p.po, onClose: { post = nil }, onEdit: { _ in }) }
        }
    }

    // ── 예정 → 진짜 항해 (옛 planStart · planLate)
    //   ★ 5.50 — 예정 시각이 지났으면 「지금 / 예정 시각대로 / 시각 직접 입력」 셋을 고른다.
    private func planStart(_ o: J, _ boat: J?) async {
        if !Ride.isPlan(o) { return }
        var how = "now"
        if Ride.past(o) {
            let msg: String = I18n.tsub("예정: {d}", ["d": Ride.whenText(o)]) + "\n\n" + I18n.t("「지금 출항」을 선택하면 지금 시각·위치·날씨를 기록하고 항적 기록을 시작합니다.")
            let btns: [Say.Btn] = [Say.Btn(name: I18n.t("지금 출항"), v: "now", ok: true), Say.Btn(name: I18n.t("예정 시각으로 기록"), v: "plan"),
                                   Say.Btn(name: I18n.t("시각 직접 입력"), v: "set"), Say.Btn(name: I18n.t("닫기"), v: nil)]
            guard let h = await Say.choose(I18n.t("언제 출항하셨습니까?"), btns, msg: msg) else { return }
            how = h
        } else if !(await Say.ask(I18n.t("지금 출항하셨습니까?\n\n이 예정을 항해일지로 바꾸고, 지금 시각·위치·날씨를 기록합니다."), ok: I18n.t("출항 기록"))) { return }
        var x = o.with(["plan": false])
        if how == "now" { x = x.with(["date": today(), "timeOut": nowHM()]) }
        let rideWas = x.b("rideOn")
        if rideWas { x = x.with(["rideOn": false]) }      // 나갔으면 모집은 닫는다
        put(x)
        if rideWas { await Ride.closePost(x, boat) }
        // 옛 planLate('set') — 출발 시각 칸으로 데려가 바로 고치게 한다
        if how == "set" { RecFocus.shared.want = "timeOut" }
        // 옛 planStart — 위치를 먼저 잡고, 그 좌표로 날씨를 받는다 (지금 출항일 때만. 지난 항해로 적을 때는 받지 않는다 5.50)
        if how == "now" { LegAuto.shared.want = x.id }
        // ★ 껍데기 앱이면 여기서부터 항적을 그린다 (옛 trkStartSay). 지난 항해로 적을 때는 켜지 않는다 (5.50)
        if how == "now" && !x.id.isEmpty { Trk.startSay(x.id) }
    }
}

// 옛 .wxbox — 모집 내용 요약
private struct RideSummary: View {
    let o: J
    let grey: Color
    var body: some View {
        let wantList: [String] = Ride.want(o).map { Talk.rideName(Talk.RIDE_WANT, $0) }
        let want: String = wantList.isEmpty ? I18n.t("누구나") : wantList.joined(separator: " · ")
        let until: String = o.s("rideUntil") ?? ""
        let over: Bool = !until.isEmpty && until < Talk.today()
        let head: String = over ? I18n.t("같이 타기") + " — " + I18n.t("마감됐습니다") : I18n.t("같이 타기")
        let n: Int = max(1, Int(o.n("rideN") ?? 1))
        let seats: String = I18n.tsub("{n}자리", ["n": n])
        let trip: String = Talk.rideName(Talk.RIDE_TRIP, o.s("rideTrip"))
        let cost: String = Talk.rideName(Talk.RIDE_COST, o.s("rideCost"))
        let line1: String = seats + " · " + trip + " · " + cost
        let note: String = o.s("rideNote") ?? ""
        VStack(alignment: .leading, spacing: 4) {
            Text(head).fontWeight(.bold)
            Text(line1)
            Text(I18n.t("모집 대상") + " — " + want)
            if !note.isEmpty { Text(note).font(.bt(size: 14)).foregroundStyle(grey) }
            if !until.isEmpty { Text(I18n.t("{d}까지 모집합니다").replacingOccurrences(of: "{d}", with: until)).font(.bt(size: 14)).foregroundStyle(grey) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(MiniStyle.sf2(Sem.cur)))
    }
}

// 옛 openForm({ title:'같이 탈 사람 구하기' … }) — 고르는 칸은 눌러서 고른다
private struct RideForm: View {
    let o: J
    let boat: J?
    let onClose: () -> Void
    let onOk: (J) -> Void
    @State private var n = "1"
    @State private var trip = "air"
    @State private var want: [String] = ["new"]
    @State private var cost = "none"
    @State private var close = "1"
    @State private var note = ""
    @State private var err: (String, String)?
    @State private var ready = false

    private func load() {
        if ready { return }; ready = true
        n = String(max(1, Int(o.n("rideN") ?? 1)))
        let fish: Bool = typeBase(boat?.s("type")) == "fishing"
        let tr: String = o.s("rideTrip") ?? ""
        trip = tr.isEmpty ? (fish ? "fish" : "air") : tr
        let w = Ride.want(o); want = w.isEmpty ? ["new"] : w
        let c: String = o.s("rideCost") ?? ""; cost = c.isEmpty ? "none" : c
        close = o.n("rideClose").map { String(Int($0)) } ?? "1"
        note = o.s("rideNote") ?? ""
    }
    private func done() {
        // 옛 onOk 검사
        if want.isEmpty { err = ("want", I18n.t("어떤 분을 구하시는지 하나 이상 선택해 주세요")); return }
        if Ride.hasMoney(note) { err = ("note", I18n.t("금액은 입력할 수 없습니다.\n\n") + Talk.rideLaw()); return }
        // ★ 밖으로 나가는 글 — 글판에 그대로 올라간다 (옛 filter:true)
        if !Pub.badOk([note]) { return }
        let c: Int = Int(close) ?? 0
        let m: [String: Any] = ["rideOn": true, "rideN": Int(n) ?? 1, "rideTrip": trip, "rideWant": want, "rideCost": cost,
                                "rideClose": c, "rideUntil": Ride.deadline(o.s("date"), c),
                                "rideNote": note.trimmingCharacters(in: .whitespacesAndNewlines)]
        onOk(o.with(m))
    }
    // 옛 rideEdit 의 pick · picks 칸 — 고를 것이 모두 6개 밑이라 .fopt 를 펼친다 (모집 대상은 여러 개 고르기)
    @ViewBuilder private func chips(_ opts: [Talk.K], _ isOn: @escaping (String) -> Bool, _ tap: @escaping (String) -> Void) -> some View {
        FoptPick(opts: opts.map { ($0.v, I18n.t($0.name), $0.sub.isEmpty ? "" : I18n.t($0.sub)) }, isOn: isOn, pick: tap)
    }
    @ViewBuilder private func chipsOld(_ opts: [Talk.K], _ isOn: @escaping (String) -> Bool, _ tap: @escaping (String) -> Void) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(opts, id: \.v) { k in
                let lbl: String = k.sub.isEmpty ? I18n.t(k.name) : I18n.t(k.name) + " · " + I18n.t(k.sub)
                if isOn(k.v) { Button(lbl) { tap(k.v) }.buttonStyle(.ok) }
                else { Button(lbl) { tap(k.v) }.buttonStyle(.mr) }
            }
        }
    }
    private func lbl(_ s: String) -> some View { Text(I18n.t(s)).font(.bt(size: 13)).foregroundStyle(Sem.cur.muted).padding(.top, 6) }
    @ViewBuilder private func errText(_ k: String) -> some View {
        if let e = err, e.0 == k { Text(e.1).font(.bt(size: 13)).foregroundStyle(Sem.cur.red) }
    }
    var body: some View {
        let on = o.b("rideOn")
        let seats: [Talk.K] = [Talk.K(v: "1", name: "1자리", sub: ""), Talk.K(v: "2", name: "2자리", sub: ""), Talk.K(v: "3", name: "3자리", sub: ""),
                               Talk.K(v: "4", name: "4자리", sub: ""), Talk.K(v: "5", name: "5자리 이상", sub: "")]
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(Talk.rideLaw()).font(.bt(size: 13)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme))
                    lbl("모집 인원")
                    chips(seats, { $0 == n }) { n = $0 }
                    lbl("항해 종류")
                    chips(Talk.RIDE_TRIP, { $0 == trip }) { trip = $0 }
                    lbl("모집 대상")
                    chips(Talk.RIDE_WANT, { want.contains($0) }) { v in
                        if want.contains(v) { want.removeAll { $0 == v } } else { want.append(v) }
                        err = nil
                    }
                    errText("want")
                    lbl("비용")
                    chips(Talk.RIDE_COST, { $0 == cost }) { cost = $0 }
                    lbl("모집 마감")
                    chips(Talk.RIDE_CLOSE, { $0 == close }) { close = $0 }
                    lbl("한마디")
                    TextField(I18n.t("집결 장소, 준비물, 기타 전달 사항"), text: $note, axis: .vertical)
                        .lineLimit(4...10).font(.bt(size: 16)).textFieldStyle(.oldBox)
                        .onChange(of: note) { _ in err = nil }
                    errText("note")
                    Spacer(minLength: 40)
                }.padding(16)
            }
            .navigationTitle(I18n.t(on ? "모집 수정" : "같이 탈 사람 구하기"))
            .navigationBarTitleDisplayMode(.inline)
            // 옛 rideEdit openForm — 맨 아래 [취소] [저장/게시판에 올리기]
            .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: on ? "저장" : "게시판에 올리기", onOk: { done() }, onCancel: { onClose() }) }
        }
        .onAppear { load() }
    }
}
