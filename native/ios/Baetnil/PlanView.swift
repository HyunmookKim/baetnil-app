import SwiftUI

// ===== 출항 예정 알림 · 탄 사람 고르기 (옛 앱 planNotiBox · crewPickRow · planWhoPaint — www/index.html 20824 · 35483 · 35618 · 안드로이드 PlanUi.kt)
//   ★ 고르는 화면은 하나뿐이다 (옛 4.128). 「알릴 사람」 과 「동승자」 가 같은 화면을 쓰고, 다른 것은 제목과 넣는 곳뿐.

@MainActor private func isPlan(_ o: J) -> Bool { o.b("plan") }

// 고르는 중인 것 (옛 planPick) — what: "noti" | "crew"
private struct Pick: Identifiable { let what: String; let who: [String]; var id: String { what } }

// 예정의 알림 설정을 기록과 서버에 같이 넣는다 (옛 planNotiSet 의 saveMR + planNotiSync)
//   ★ 창은 [저장] 을 눌러야 기록에 들어가지만, 알림은 남의 폰을 울리는 일이라 서버와 기록이 어긋나면 안 된다.
//     그래서 알림 칸만은 옛 앱처럼 그 자리에서 기록에도 넣는다.
@MainActor func planPersist(_ o: J) async -> String {
    let st = Store.shared
    guard let bid = st.boat?.id, !o.id.isEmpty else { return "login" }
    if let db = st.getRec(bid, "voyage", o.id), let p = o.o["pnoti"] { st.putRec(bid, "voyage", db.with(["pnoti": p]), push: true) }
    return await PlanNoti.sync(st.boatDoc(bid), o)
}

// ── 예정 항해에 붙는 줄 (옛 planNotiBox)
struct PlanNotiBox: View {
    let o: J
    var set: (J) -> Void
    @State private var pick: Pick?
    var body: some View {
        if isPlan(o) {
            let grey = OldColor.of(0x7B8794, Store.shared.theme)
            let d = PlanNoti.get(o)
            let n = d.who.count
            // 옛 planNotiBox — .mrrow(.mrlbl · .mrm #7b8794 · .mrbtn) · .mrrow(.mrlbl 출항 전에 · .fopt2) · .mrrow(오른쪽 .mrbtn.ok) · .mrnone 왼쪽
            let lk = Store.shared.theme
            VStack(alignment: .leading, spacing: 0) {
                MrRowV(label: I18n.t("출항 예정 알림"), look: lk) {
                    Text(n > 0 ? I18n.tsub("{n}명에게 · {when}", ["n": String(n), "when": PlanNoti.beforeName(d.before)]) : I18n.t("선택한 사람이 없습니다"))
                        .font(.bt(size: 12)).foregroundStyle(grey).frame(maxWidth: .infinity, alignment: .leading)
                    Button(I18n.t("알릴 사람 선택")) { pick = Pick(what: "noti", who: d.who) }.buttonStyle(.mr)
                } under: { EmptyView() }
                if n > 0 {
                    MrRowV(label: I18n.t("출항 전에"), look: lk) {
                        FlowWrap(sp: 6) {
                            ForEach(PlanNoti.BEFORE, id: \.self) { h in
                                // 옛 planSetBefore
                                let go: () -> Void = { let no = PlanNoti.with(o, before: h); set(no); Task { @MainActor in _ = await planPersist(no) } }
                                Button(PlanNoti.beforeName(h), action: go).buttonStyle(Fopt2Style(on: h == d.before))   // 옛 .fopt2
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    } under: { EmptyView() }
                    MrRowV(label: "", look: lk) {
                        Spacer()
                        // 옛 planNotiNow — 누를 때마다 새 표시를 남긴다. 서버는 그 표시가 바뀌었을 때만 보낸다.
                        Button(I18n.t("지금 알리기")) {
                            let cur = o
                            Task { @MainActor in
                                let c = PlanNoti.get(cur)
                                if c.who.isEmpty { Say.tell(I18n.t("알릴 사람을 먼저 선택해 주세요.")); return }
                                if !(await Say.ask(I18n.tsub("{n}명에게 지금 알릴까요?", ["n": String(c.who.count)]), ok: I18n.t("지금 알리기"))) { return }
                                let no = PlanNoti.with(cur, now: PlanNoti.nowIso()); set(no)
                                let why = await planPersist(no)
                                if !why.isEmpty { Say.tell(I18n.t("알림을 보내지 못했습니다.") + "\n\n" + PlanNoti.whyText(why), kind: "bad"); return }
                                Say.tell(I18n.t("알림을 보냈습니다."), kind: "good")
                            }
                        }.buttonStyle(.ok)
                    } under: { EmptyView() }
                }
                ONone(s: I18n.t("선택한 분의 휴대폰으로 전송됩니다. 받는 분이 설정에서 알림을 끄면 전송되지 않습니다."), left: true)
            }
            .sheet(item: $pick) { p in
                WhoPicker(o: o, start: p, onClose: { pick = nil }) { who in
                    pick = nil
                    // 옛 planWhoDone (noti)
                    let no = PlanNoti.with(o, who: who); set(no)
                    Task { @MainActor in
                        let why = await planPersist(no)
                        if !why.isEmpty { Say.tell(I18n.t("알림 예약을 저장하지 못했습니다.") + "\n\n" + PlanNoti.whyText(why), kind: "bad") }
                    }
                }
            }
        }
    }
}

// ── 선장 · 동승자 줄 (옛 crewPickRow) — 보여 주기만 하고 고르는 일은 고르는 화면이 한다
struct CrewPickRow: View {
    let o: J
    let edit: Bool
    var set: (J) -> Void
    @ObservedObject private var st = Store.shared
    @State private var pick: Pick?
    var body: some View {
        let b = st.boat
        let list = PlanNoti.crewList(b)
        // 혼자 쓰는 배에는 이 줄을 안 낸다 — 고를 사람이 나뿐이면 묻는 것이 성가시다.
        if list.count >= 2 {
            let grey = OldColor.of(0x7B8794, st.theme)
            let nameOf = { (u: String) in list.first { $0.uid == u }?.name ?? "" }
            let rode = PlanNoti.crewIds(o).map(nameOf).filter { !$0.isEmpty }
            let sk = PlanNoti.skipper(o, b)
            // 옛 crewPickRow — .mrrow(.mrlbl 선장 · select / b.mrv) · .mrrow(.mrlbl 동승자 · .chip 들 · .minib.blu) · .mrm(padding 0 14 8 · #7b8794)
            let lk = st.theme
            VStack(alignment: .leading, spacing: 0) {
                MrRowV(label: I18n.t("선장"), look: lk) {
                    if edit {
                        Menu {
                            ForEach(list) { m in Button(m.name) { set(o.with(["skipper": m.uid])) } }
                        } label: {
                            HStack {
                                Text(nameOf(sk)).font(.bt(size: 16)).foregroundStyle(OldColor.of(0xF1F7FC, lk)).lineLimit(1)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.down").font(.bt(size: 11, weight: .semibold)).foregroundStyle(OldColor.of(0x6E8497, lk))   // 옛 select 오른쪽 꺾쇠
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }
                    } else {
                        Text(nameOf(sk).isEmpty ? "—" : nameOf(sk)).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, lk)).frame(maxWidth: .infinity, alignment: .leading)
                    }
                } under: { EmptyView() }
                MrRowV(label: I18n.t("동승자"), look: lk) {
                    if rode.isEmpty { Text(I18n.t("아직 선택하지 않았습니다")).font(.bt(size: 12)).foregroundStyle(grey).frame(maxWidth: .infinity, alignment: .leading) }
                    else {
                        FlowWrap(sp: 5) {
                            ForEach(Array(rode.enumerated()), id: \.offset) { _, nm in OChip(s: nm) }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    // ★ 보기 전용이면 고른 사람만 보인다. 단추도 안 낸다 (옛 .edt)
                    if edit { Button(I18n.t("선택")) { pick = Pick(what: "crew", who: PlanNoti.crewIds(o)) }.buttonStyle(MiniStyle(blu: true)) }
                } under: { EmptyView() }
                if edit {
                    Text(I18n.t("여기서 선택한 사람의 앱 「내 승선 이력」에 이 항해가 기록됩니다. 명부에 없는 손님은 아래 「동승」에 이름을 입력해 주세요."))
                        .font(.bt(size: 12)).lineSpacing(3).foregroundStyle(grey).padding(.horizontal, 14).padding(.bottom, 8)
                }
            }
            // 옛 planWhoDone (crew) — 「탄 사람」 은 기록에 바로 넣는다. 알림 예약과는 상관이 없다.
            .sheet(item: $pick) { p in
                WhoPicker(o: o, start: p, onClose: { pick = nil }) { who in pick = nil; set(o.with(["crewIds": who])) }
            }
        }
    }
}

// ── 고르는 화면 (옛 planWhoPaint)
private struct WhoPicker: View {
    let o: J
    let start: Pick
    var onClose: () -> Void
    var onDone: ([String]) -> Void
    @ObservedObject private var st = Store.shared
    @State private var who: [String]
    @State private var ask: FormAsk? = nil      // 옛 planWhoSaveSet openForm 글 칸 하나
    init(o: J, start: Pick, onClose: @escaping () -> Void, onDone: @escaping ([String]) -> Void) {
        self.o = o; self.start = start; self.onClose = onClose; self.onDone = onDone
        _who = State(initialValue: start.who)
    }
    private var crew: Bool { start.what == "crew" }
    private func add(_ list: [String]) -> Int {
        var n = 0
        for u in list where !u.isEmpty && !who.contains(u) { who.append(u); n += 1 }
        return n
    }
    var body: some View {
        let boat = st.boat
        let grey = OldColor.of(0x7B8794, st.theme)
        let me = Me.uid()
        // ★ 알림은 나에게 보낼 일이 없으니 나를 뺀다. 「탄 사람」 에는 내가 들어가야 한다 (옛 4.128).
        let uids = ((boat?.o["members"] as? [String: Any])?.keys.map { $0 } ?? []).filter { crew || $0 != me }.sorted()
        let sets = PlanNoti.sets(boat)
        NavigationStack {
            // 옛 openPlanWho — #panel .whobox: .mrnone(왼쪽) · .notilbl · .mrrow · .mrrow.notirow(.mrv + .notisw)
            ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                let th = OldColor.of(0xF1F7FC, st.theme)
                Text(I18n.tsub("{n}명 선택됨", ["n": String(who.count)]) + (crew ? "\n" + I18n.t("선택한 분들의 앱 「내 승선 이력」에 이 항해가 기록됩니다.") : ""))
                    .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, st.theme)).padding(.top, 26)   // 옛 .mrnone 왼쪽
                if !(o.s("ridePost") ?? "").isEmpty {
                    Notilbl(text: I18n.t("같이 타기 신청한 분"))   // 옛 .notilbl
                    HStack(spacing: 8) {
                        Text(I18n.t("모집 글에 댓글을 남긴 분들입니다")).font(.bt(size: 12)).foregroundStyle(grey).frame(maxWidth: .infinity, alignment: .leading)
                        // 옛 planWhoRide
                        Button(I18n.t("한 번에 추가")) {
                            Task { @MainActor in
                                let arr = await PlanNoti.ride(o)
                                if arr.isEmpty { Say.tell(I18n.t("같이 타기에 신청한 분이 없습니다.")); return }
                                let n = add(arr)
                                Say.tell(n > 0 ? I18n.tsub("{n}명을 추가했습니다.", ["n": String(n)]) : I18n.t("이미 모두 선택하셨습니다."), kind: "good")
                            }
                        }.buttonStyle(.mr)
                    }.padding(.vertical, 7)
                }
                if !sets.isEmpty {
                    Notilbl(text: I18n.t("저장해 둔 그룹"))   // 옛 .notilbl
                    ForEach(sets) { x in
                        HStack(spacing: 8) {
                            // 옛 .mrv 이름 + .mrm(#7b8794) 「 · n명」
                            (Text(x.name).font(.bt(size: 15)).foregroundColor(th)
                             + Text(" · " + I18n.tsub("{n}명", ["n": String(x.who.count)])).font(.bt(size: 12)).foregroundColor(grey))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button(I18n.t("추가")) { _ = add(x.who) }.buttonStyle(.mr)
                            // 옛 planWhoDelSet
                            if !st.locked {
                                Button(I18n.t("삭제")) {
                                    Task { @MainActor in
                                        if !(await Say.ask(I18n.tsub("묶음 '{name}' 을 지울까요?", ["name": x.name]), ok: I18n.t("삭제"), warn: true)) { return }
                                        guard let b = Store.shared.boat, let nb = PlanNoti.setDel(b, x.id) else { return }
                                        Store.shared.saveBoat(nb)
                                    }
                                }.buttonStyle(.warn)
                            }
                        }.padding(.vertical, 7)
                    }
                }
                Notilbl(text: I18n.t("배 명부"))   // 옛 .notilbl
                if uids.isEmpty {
                    Text(I18n.t("이 배에 다른 구성원이 없습니다.")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, st.theme)).padding(.top, 26)   // 옛 .mrnone 왼쪽
                }
                ForEach(uids, id: \.self) { u in
                    // 옛 .mrrow.notirow{min-height 56} — .mrv 이름 · .notisw
                    HStack(spacing: 8) {
                        Text(PlanNoti.whoName(boat, u)).font(.bt(size: 15)).foregroundStyle(th).frame(maxWidth: .infinity, alignment: .leading)
                        NotiSw(on: who.contains(u), look: Store.shared.theme) {   // 옛 .notisw
                            if who.contains(u) { who.removeAll { $0 == u } } else { who.append(u) }
                        }
                    }.frame(minHeight: 56)
                }
                // 옛 .mrrow(gap 8 · 오른쪽 끝 · 위 10) [선택 해제] [이대로 그룹으로 저장]
                HStack(spacing: 8) {
                    Spacer()
                    Button(I18n.t("선택 해제")) { who = [] }.buttonStyle(.mr)
                    // 옛 planWhoSaveSet
                    Button(I18n.t("이대로 그룹으로 저장")) {
                        if who.isEmpty { Say.tell(I18n.t("먼저 사람을 선택해 주세요.")); return }
                        let w = who
                        Task { @MainActor in
                            // 옛 planWhoSaveSet openForm — 「그룹 이름」 칸 하나 · 맨 아래 [취소] [저장]
                            guard let name = await FormAsk.run($ask, title: I18n.t("그룹으로 저장"), label: "그룹 이름", ph: "예: 주말 크루", ok: "저장") else { return }
                            let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
                            if n.isEmpty { Say.tell(I18n.t("그룹 이름을 입력해 주세요")); return }
                            guard let b = Store.shared.boat, let nb = PlanNoti.setSave(b, n, w) else { return }
                            Store.shared.saveBoat(nb)
                            Say.tell(I18n.t("그룹으로 저장했습니다."), kind: "good")
                        }
                    }.buttonStyle(.mr)
                }.padding(.top, 10 + 7).padding(.bottom, 7)
            }.padding(.horizontal, 20).padding(.bottom, 24)
            }
            .navigationTitle(I18n.t(crew ? "동승자 선택" : "알릴 사람 선택"))
            .formAsk($ask)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 옛 앱 — 뒤로 가기는 고른 것을 넣지 않고 닫는다 ([완료] 만 넣는다)
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소")) { onClose() } }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("완료")) { onDone(who) }.buttonStyle(.ok) }   // 옛 .mrhead [완료](.mrbtn.ok)
            }
        }
    }
}
