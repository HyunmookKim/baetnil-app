import SwiftUI
import UIKit

/*
 * ★ 9 — 회원 명부 · 등급 설정 · 참여 신청 · 함께 관리 · 참여 코드로 신청
 *   옛 앱 BOAT_TABS2 · boatTabsFor · openRoster · pickRank · removeMemberUI · editRoster · askPay · openRanks · addRankUI ·
 *   editRankUI · renameRankUI · setPermUI · delRankUI · memberBlock · copyJoinCode · editMember · toggleOpenJoin ·
 *   joinByCode · openJoinReqs · approveJoin · rejectJoin 그대로. 안드로이드 CrewUi.kt 와 같다.
 *   「게시판」 단추는 그 화면이 들어올 때 붙인다.
 */

// 옛 앱 BOAT_TABS2 — [키, 이름, 있어야 하는 권한]. 등급이 낮은 사람에게는 아예 안 보인다.
let CREW_TABS: [(String, String, String)] = [("roster", "회원명부", "roster"), ("ranks", "등급 설정", "ranks"), ("board", "게시판", "board"), ("tasks", "할일", ""),
                                             ("joins", "참여신청", "members"), ("publish", "공개설정", "publish")]

// 옛 boatHead .bsubs .tab — 11.5px · 안 7 9 · 높이 40↑ · 유리 바탕 / .on(마지막) 바탕 rgba(0,0,0,.5) · #CFE6F7 · 600 · 안쪽 선 rgba(156,198,232,.6)
//   .fleetc(「배 목록 ▾」) 바탕 #123047 · 테두리 #2f6c96 · 글 #9ed3f5
struct BsubTab: ButtonStyle {
    var on = false
    var fleet = false
    func makeBody(configuration c: Configuration) -> some View {
        let lk = UserDefaults.standard.string(forKey: "bt_theme") ?? "sunset"      // PlainStyle 과 같다 (makeBody 는 메인 스레드 약속이 없다)
        let bg = fleet ? OldColor.of(0x123047, lk) : on ? OldColor.of(0x000000, 0.5, lk) : OldColor.of(0x091827, 0.62, lk)
        let bd = fleet ? OldColor.of(0x2F6C96, lk) : on ? OldColor.of(0x9CC6E8, 0.6, lk) : OldColor.of(0xFFFFFF, 0.10, lk)
        return c.label.font(.bt(size: 11.5, weight: on ? .semibold : .regular)).lineLimit(1)
            .foregroundStyle(OldColor.of(fleet ? 0x9ED3F5 : on ? 0xCFE6F7 : 0xD6E2EC, lk))
            .padding(.horizontal, 9).padding(.vertical, 7).frame(minHeight: 40)
            .background(RoundedRectangle(cornerRadius: 11).fill(bg).opacity(c.isPressed ? 0.8 : 1))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(bd, lineWidth: 1))
    }
}

struct CrewTabs: View {
    let b: J
    // 옛 boatHead — 앞에 붙는 탭 [키, 이름] (「fleet」 = 배 목록 ▾ · 「info」 = 지금 화면)
    var head: [(String, String)] = []
    var cur = ""
    let onOpen: (String) -> Void
    var body: some View {
        let list = CREW_TABS.filter { $0.2.isEmpty || Perm.can(b, $0.2, "view") }
        if !head.isEmpty {
            // 옛 .bsubs — 한 묶음으로 줄바꿈 · 사이 5 · 안쪽 8 10 2
            FlowWrap(sp: 5) {
                ForEach(head, id: \.0) { k, n in
                    Button(I18n.t(n) + (k == "fleet" ? " ▾" : "")) { onOpen(k) }.buttonStyle(BsubTab(on: k == cur, fleet: k == "fleet"))
                }
                ForEach(list, id: \.0) { k, n, _ in
                    Button(I18n.t(n)) { tap(k) }.buttonStyle(BsubTab(on: k == cur))
                }
            }.padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 2).frame(maxWidth: .infinity, alignment: .leading)
        } else if !list.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(list, id: \.0) { k, n, _ in
                        Button(I18n.t(n)) {
                            // 옛 앱 openMyTasks — 볼 권한이 없으면 열지 않고 말해 준다
                            // 옛 앱 openRoster · openRanks — 볼(쓸) 권한이 없으면 열지 않고 말해 준다
                            if k == "tasks" && !Perm.can(b, "task", "view") {
                                Say.tell(I18n.t("할 일을 볼 권한이 없습니다"))
                            } else if k == "roster" && !Perm.can(b, "roster", "view") {
                                Say.tell(I18n.t("명부를 볼 권한이 없습니다"))
                            } else if k == "ranks" && !Perm.can(b, "ranks", "write") {
                                Say.tell(I18n.t("등급을 설정할 권한이 없습니다"))
                            } else if k == "board" && !Perm.can(b, "board", "view") {
                                Say.tell(I18n.t("게시판을 볼 권한이 없습니다"))
                            } else { onOpen(k) }
                        }.buttonStyle(OldTab(on: false, look: Store.shared.theme))   // 옛 boatHead .bsubs .tab
                    }
                }
            }
        }
    }
    private func tap(_ k: String) {
        if k == "tasks" && !Perm.can(b, "task", "view") { Say.tell(I18n.t("할 일을 볼 권한이 없습니다")) }
        else if k == "roster" && !Perm.can(b, "roster", "view") { Say.tell(I18n.t("명부를 볼 권한이 없습니다")) }
        else if k == "ranks" && !Perm.can(b, "ranks", "write") { Say.tell(I18n.t("등급을 설정할 권한이 없습니다")) }
        else if k == "board" && !Perm.can(b, "board", "view") { Say.tell(I18n.t("게시판을 볼 권한이 없습니다")) }
        else { onOpen(k) }
    }
}

// 배 정보에서 연 탭 화면
struct CrewDest: View {
    let boatId: String
    let k: String
    var body: some View {
        switch k {
        case "roster": RosterScreen(boatId: boatId)
        case "ranks": RanksScreen(boatId: boatId)
        case "board": BoardScreen(boatId: boatId)     // 옛 openBoard — 배 게시판
        case "tasks": MyTasksScreen()
        case "joins": JoinReqsScreen(boatId: boatId)
        case "spec": SpecScreen(boatId: boatId)       // 옛 계류장 › 제원 (openBoat('spec'))
        case "intro": IntroScreen(boatId: boatId)     // 옛 계류장 › 배 소개 (openBoat('intro'))
        case "ci": CiEditScreen(boatId: boatId)       // 옛 openCiEdit — 연락처 수정
        default: PublishScreen(boatId: boatId)
        }
    }
}

// 한 사람 줄 (옛 앱 .fleet)
private struct MemRow<R: View>: View {
    let m: CrewMem
    let sub: String?
    @ViewBuilder let right: () -> R
    // 옛 openRoster .fleet{한 줄: 왼쪽 .fmain · 오른쪽 .fbtns; padding 11px 12px; 아래 선 #12283e}
    //   .fname{14.5px; 700; #dfe8f2; 칩 사이 6px} · .fsub{12px; #8a97a8; 위 3px}
    var body: some View {
        let lk = Store.shared.theme
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(m.name).font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, lk))
                        if m.me { OChip(s: I18n.t("나")) }
                        OChip(s: m.rankName)
                    }
                    // 옛 .fleet .due{#FF9A8A} — 「회비 미납」 만 빨갛게
                    if let sub { SubDue(s: sub, lk: lk) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) { right() }
            }.padding(.horizontal, 12).padding(.vertical, 11)
            Rectangle().fill(OldColor.of(0x12283E, lk)).frame(height: 1)
        }
    }
}

@MainActor private func rankOpts(_ b: J) -> [GOpt] {
    Crew.lower(b).map { GOpt(v: $0.id, name: $0.s("name") ?? "", sub: Crew.summary($0), tr: false) }
}

// ── 회원 명부 (옛 앱 openRoster)
struct RosterScreen: View {
    let boatId: String
    @ObservedObject private var st = Store.shared
    @State private var prof: CrewMem?
    @State private var rank: CrewMem?
    @State private var edit: CrewMem?
    var body: some View {
        ScrollView {
            if let b = st.boats.first(where: { $0.id == boatId }) { inner(b) }
        }
        .navigationTitle(I18n.t("회원 명부"))
        .fullScreenCover(item: $prof) { m in
            ProfileView(uid: m.uid, name: m.name) { prof = nil }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .sheet(item: $rank) { m in
            if let b = st.boats.first(where: { $0.id == boatId }) {
                // 옛 pickRank openForm — sub 「내 등급보다 낮은 등급만 지정할 수 있습니다」 · 「등급」(.fopt) · 맨 아래 [취소] [바꾸기]
                PickPane(title: I18n.tsub("{name}의 등급", ["name": m.name]), label: "등급", opts: rankOpts(b),
                         cur: m.rankId.isEmpty ? (rankOpts(b).first?.v ?? "") : m.rankId, okText: "바꾸기", sub: "내 등급보다 낮은 등급만 지정할 수 있습니다") { v in
                    rank = nil
                    if let v, let nb = Crew.assignRank(b, m.uid, v) { st.saveBoat(nb) }
                }.modifier(LookRoot(theme: st.theme, size: st.size))
            }
        }
        .sheet(item: $edit) { m in
            if let b = st.boats.first(where: { $0.id == boatId }) {
                RosterEdit(b: b, m: m) { edit = nil }.modifier(LookRoot(theme: st.theme, size: st.size))
            }
        }
    }
    private func inner(_ b: J) -> some View {
        let locked = st.locked
        let seeDues = Perm.can(b, "dues", "view")
        let editD = Perm.can(b, "dues", "write")
        let canMem = Perm.can(b, "members", "write")
        let al = seeDues ? Crew.alerts(b) : []
        return VStack(alignment: .leading, spacing: 0) {
            if !al.isEmpty {
                // 옛 .rosteral{바탕 #3a2a14 · 밑줄 #7a5a2a · #f0c98a · 12.5px · padding 10 14 · 줄 1.6}
                Text(al.joined(separator: "\n")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.6 - 4).foregroundStyle(OldColor.of(0xF0C98A, st.theme))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 10)
                    .background(OldColor.of(0x3A2A14, st.theme))
                    .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x7A5A2A, st.theme)).frame(height: 1) }
            }
            ForEach(Crew.rows(b)) { m in
                MemRow(m: m, sub: bits(b, m, seeDues)) {
                    // ★ 4.137 — 명부에서 그 사람 소개를 연다. 여기가 사람을 만나는 자리다.
                    // 옛 .fbtns — [소개](.minib) · [기록](.minib.blu) · [등급](.minib) · [내보내기](.minib.red)
                    Button(I18n.t("소개@@남")) { prof = m }.buttonStyle(MiniStyle())
                    if editD && !locked {
                        Button(I18n.t("기록@@회비")) {
                            Task { @MainActor in
                                // 옛 editRoster — 권한부터 본다 (누른 사이에 바뀌었을 수 있다)
                                if !Perm.can(st.boats.first(where: { $0.id == boatId }), "dues", "write") { Say.tell(I18n.t("기록할 권한이 없습니다")); return }
                                if await needEdit("회비 설정을 바꿉니다.") { edit = m }
                            }
                        }.buttonStyle(MiniStyle(blu: true))
                    }
                    if canMem && Crew.canTouchMember(b, m.uid) && !locked {
                        Button(I18n.t("등급")) {
                            Task { @MainActor in
                                // 옛 pickRank — 구성원 권한 → 이 사람을 건드릴 수 있나 → 보기 전용 → 줄 등급 (누른 사이에 바뀌었을 수 있다)
                                if !Perm.can(b, "members", "write") { Say.tell(I18n.t("구성원을 관리할 권한이 없습니다")); return }
                                if !Crew.canTouchMember(b, m.uid) { Say.tell(I18n.t("이 사람의 등급은 바꿀 수 없습니다")); return }
                                if !(await needEdit("이 사람의 등급을 변경합니다.")) { return }
                                if Crew.lower(b).isEmpty { Say.tell(I18n.t("부여할 수 있는 등급이 없습니다")) } else { rank = m }
                            }
                        }.buttonStyle(MiniStyle())
                        Button(I18n.t("내보내기")) { Task { await crewRemove(b, m) } }.buttonStyle(MiniStyle(red: true))
                    }
                }
            }
            Spacer(minLength: 30)
        }.padding(.horizontal, 16)
    }
    private func bits(_ b: J, _ m: CrewMem, _ seeDues: Bool) -> String {
        let r = Crew.rosterOf(b, m.uid)
        var out: [String] = []
        let cyc = r.s("duesCycle") ?? ""
        if seeDues && !cyc.isEmpty { out.append(I18n.t("회비") + " " + I18n.t(Crew.DUES.first { $0.v == cyc }?.name ?? "")) }
        if let v = r.s("visitNote"), !v.isEmpty { out.append(v) }
        if Crew.isAway(b, m.uid) {
            let note = r.s("awayNote") ?? ""
            out.append(I18n.tsub("~{to} 부재", ["to": r.s("awayTo") ?? ""]) + (note.isEmpty ? "" : " (\(note))"))
        }
        if seeDues && Crew.duesDue(b, m.uid) { out.append(I18n.t("회비 미납")) }
        let s = out.joined(separator: " · ")
        return s.isEmpty ? I18n.t("기록 없음") : s
    }
}

@MainActor private func crewRemove(_ b: J, _ m: CrewMem) async {
    if !Perm.can(b, "members", "write") {
        Say.tell(I18n.t("구성원을 관리할 권한이 없습니다"))
        return
    }
    if !(await needEdit("이 사람을 배에서 내보냅니다.")) { return }
    let msg = I18n.tsub("{name} 님을 이 배에서 내보낼까요?", ["name": m.name]) + "\n\n"
        + I18n.t("이 배의 기록을 더 이상 볼 수 없습니다.\n다시 참여시키려면 새로 참여 신청을 받아야 합니다.")
    if !(await Say.ask(msg, ok: I18n.t("내보내기"), warn: true)) { return }
    guard let nb = Crew.removeMember(b, m.uid) else { return }
    // ★ 웹 5.74 removeMemberUI — saveBoatCloud(b) (quiet 아님): 클라우드에서 못 지웠으면 알린다 (로그인 전이면 말없이 나중에)
    if !(await Store.shared.saveBoatNow(nb)) && !Me.uid().isEmpty {
        Say.tell(I18n.t("배 정보를 클라우드에 올리지 못했습니다.\n\n") + I18n.t("이 기기에는 저장되어 있으며, 인터넷에 연결되면 다시 올립니다.\n")
            + I18n.t("다른 기기에서는 아직 안 보일 수 있습니다."), big: true)
    }
}

// 날짜 글 칸 하나 (옛 앱 openForm 의 글 칸 · formErr)
// 옛 openForm .frow — FField(칸 이름 위 · 어두운 칸 · 틀리면 빨간 줄) 로 그린다
private struct CrewField: View {
    let label: String
    let ph: String
    @Binding var v: String
    var err = ""
    var multi = false
    var body: some View { FField(label: label, v: $v, ph: ph, multi: multi, err: err) }
}

// ── 한 사람의 명부 기록 (옛 앱 editRoster · askPay)
private struct RosterEdit: View {
    let b: J
    let m: CrewMem
    let onClose: () -> Void
    @State private var cyc: String
    @State private var from: String
    @State private var visit: String
    @State private var awayTo: String
    @State private var awayNote: String
    @State private var memo: String
    @State private var errFrom = ""
    @State private var errAway = ""
    init(b: J, m: CrewMem, onClose: @escaping () -> Void) {
        self.b = b
        self.m = m
        self.onClose = onClose
        let r = Crew.rosterOf(b, m.uid)
        _cyc = State(initialValue: r.s("duesCycle") ?? "")
        _from = State(initialValue: r.s("duesFrom") ?? "")
        _visit = State(initialValue: r.s("visitNote") ?? "")
        _awayTo = State(initialValue: r.s("awayTo") ?? "")
        _awayNote = State(initialValue: r.s("awayNote") ?? "")
        _memo = State(initialValue: r.s("memo") ?? "")
    }
    var body: some View {
        let r = Crew.rosterOf(b, m.uid)
        let nd = Crew.nextDueDate(r.s("duesFrom"), r.s("duesCycle"))
        let paid = r.arr("pays").count
        NavigationStack {
            ScrollView { VStack(alignment: .leading, spacing: 0) {
                FormSub(text: (nd.map { I18n.tsub("다음 납부일 {d}", ["d": $0]) } ?? I18n.t("회비 없음"))
                     + (paid > 0 ? " · " + I18n.tsub("납부 {n}회", ["n": paid]) : ""))
                FormPick(label: "회비 주기", opts: Crew.DUES.map { GOpt(v: $0.v, name: $0.name, sub: $0.sub) }, cur: cyc) { cyc = $0 }
                    .padding(.bottom, 13)
                CrewField(label: "회비 시작일", ph: "2026-01-15", v: $from, err: errFrom)
                CrewField(label: "방문 주기", ph: I18n.t("예: 한 달에 한 번, 격주 토요일"), v: $visit)
                CrewField(label: "복귀 예정일", ph: "2026-08-20", v: $awayTo, err: errAway)
                CrewField(label: "부재 사유", ph: I18n.t("예: 출장"), v: $awayNote)
                CrewField(label: "메모", ph: I18n.t("메모"), v: $memo, multi: true)
            }.padding(.horizontal, 36).padding(.vertical, 12) }   // 옛 .formBox 안 20 + #formBody 안 16
            .onChange(of: from) { _ in errFrom = "" }
            .onChange(of: awayTo) { _ in errAway = "" }
            .navigationTitle(m.name)
            .navigationBarTitleDisplayMode(.inline)
            // 옛 openForm — 맨 아래 [취소] [저장]
            .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: "저장", onOk: { save() }, onCancel: { onClose() }) }
        }
    }
    private func bad(_ s: String) -> Bool { !s.isEmpty && s.range(of: "^\\d{4}-\\d{2}-\\d{2}$", options: .regularExpression) == nil }
    private func save() {
        let f = from.trimmingCharacters(in: .whitespaces)
        let a = awayTo.trimmingCharacters(in: .whitespaces)
        errFrom = bad(f) ? I18n.t("날짜는 2026-08-20 형식으로 입력해 주세요") : ""
        errAway = bad(a) ? I18n.t("날짜는 2026-08-20 형식으로 입력해 주세요") : ""
        if !errFrom.isEmpty || !errAway.isEmpty { return }
        let patch: [String: Any] = [
            "duesAmount": 0,          // ★ 금액은 안 담는다 (옛 값도 여기서 지워진다)
            "duesCycle": cyc, "duesFrom": f,
            "visitNote": visit.trimmingCharacters(in: .whitespacesAndNewlines),
            "awayTo": a, "awayNote": awayNote.trimmingCharacters(in: .whitespacesAndNewlines),
            "memo": memo.trimmingCharacters(in: .whitespacesAndNewlines)
        ]
        guard let nb = Crew.setRoster(b, m.uid, patch) else { return }
        Store.shared.saveBoat(nb)
        onClose()
        // 회비를 냈는지 바로 물어본다 — 따로 들어가게 하면 아무도 안 적는다
        if Crew.duesDue(nb, m.uid) {
            let name = m.name
            let uid = m.uid
            Task { @MainActor in
                let q = I18n.tsub("{name} 님의 회비 납부일이 지났습니다.", ["name": name]) + "\n\n" + I18n.t("지금 납부한 것으로 기록할까요?")
                if !(await Say.ask(q, ok: I18n.t("기록하기"))) { return }
                if let pb = Crew.payDues(nb, uid) { Store.shared.saveBoat(pb) }
            }
        }
    }
}

// ── 등급 설정 (옛 앱 openRanks · addRankUI)
struct RanksScreen: View {
    let boatId: String
    @ObservedObject private var st = Store.shared
    @State private var open: String? = nil
    @State private var add = false
    var body: some View {
        ScrollView {
            if let b = st.boats.first(where: { $0.id == boatId }) { inner(b) }
        }
        .navigationTitle(I18n.t("등급 설정"))
        .navigationDestination(isPresented: Binding(get: { open != nil }, set: { if !$0 { open = nil } })) {
            RankEdit(boatId: boatId, id: open ?? "") { open = nil }
        }
        .sheet(isPresented: $add) {
            AskSheet(title: I18n.t("새 등급"), initial: "", sub: I18n.t("이름은 배에 맞게 지으세요 (예: 기관장, 갑판원, 낚시꾼)"),
                     label: "등급 이름", ph: "예: 기관장", ok: "만들기",
                     check: { $0.trimmingCharacters(in: .whitespaces).isEmpty ? I18n.t("등급 이름을 입력해 주세요") : nil }, form: true) { v in
                add = false
                if let v, let b = st.boats.first(where: { $0.id == boatId }), let nb = Crew.addRank(b, v) { st.saveBoat(nb) }
            }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
    }
    private func inner(_ b: J) -> some View {
        let locked = st.locked
        return VStack(alignment: .leading, spacing: 0) {
            // 옛 openRanks — .mrnone 왼쪽 글 · 등급마다 .fleet(.fname 이름 · 칩 · .fsub 요약 · .fbtns [수정](.minib.blu))
            Text(I18n.t("위에 있을수록 높은 등급입니다. 자신보다 낮은 등급만 수정할 수 있습니다."))
                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, st.theme)).padding(.top, 26).padding(.bottom, 4)   // 옛 .mrnone{margin-top 26}
            ForEach(Crew.rankList(b)) { r in
                let own = r.b("owner")
                let lk = st.theme
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(r.s("name") ?? "").font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, lk))
                                if own { OChip(s: I18n.t("고정")) }
                                OChip(s: I18n.tsub("{n}명", ["n": Crew.memberCount(b, r.id)]))
                            }
                            Text(Crew.summary(r)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, lk))
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        if ((own && Crew.myPos(b) == 0) || (!own && Crew.canTouchRank(b, r.id))) && !locked {
                            Button(I18n.t("수정")) { open = r.id }.buttonStyle(MiniStyle(blu: true))
                        }
                    }.padding(.horizontal, 12).padding(.vertical, 11)
                    Rectangle().fill(OldColor.of(0x12283E, lk)).frame(height: 1)
                }
            }
            if !locked {
                // 옛 .mrrow.edt{가운데; padding 14px 12px} · .mrbtn.big
                HStack {
                    Spacer()
                    Button(I18n.t("+ 등급 추가")) { Task { if await needEdit("새 등급을 만듭니다.") { add = true } } }.buttonStyle(MiniStyle(big: true))
                    Spacer()
                }.padding(.vertical, 14)
            }
        }.padding(.horizontal, 16)
    }
}

// ── 등급 이름과 권한 스위치 (옛 앱 editRankUI · renameRankUI · setPermUI · delRankUI)
private struct RankEdit: View {
    let boatId: String
    let id: String
    let onClose: () -> Void
    @ObservedObject private var st = Store.shared
    @State private var name = ""
    var body: some View {
        let b = st.boats.first(where: { $0.id == boatId })
        let r = Crew.rankOf(b, id)
        ScrollView {
            if let b, let r { inner(b, r) }
        }
        .navigationTitle(r?.s("name") ?? "")
        .onAppear { name = r?.s("name") ?? "" }
    }
    private func inner(_ b: J, _ r: J) -> some View {
        let own = r.b("owner")
        let locked = st.locked
        let changed = name.trimmingCharacters(in: .whitespaces) != (r.s("name") ?? "") && !name.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(alignment: .leading, spacing: 8) {
            // 옛 .mrrow — .mrlbl 「등급 이름」 · 편집 중이면 칸, 보기 전용이면 b.mrv (#mrPanel.full 카드 줄)
            MrRowV(label: I18n.t("등급 이름"), look: st.theme) {
                if locked {
                    Text(r.s("name") ?? "").font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, st.theme))
                } else {
                    HStack {
                        MrText(ph: "", text: $name)
                        if changed {
                            Button(I18n.t("저장")) {
                                Task {
                                    if !(await needEdit("등급 이름을 바꿉니다.")) { return }
                                    if let nb = Crew.renameRank(b, id, name) { st.saveBoat(nb) }
                                }
                            }.buttonStyle(.mr)
                        }
                    }
                }
            } under: { EmptyView() }
            if own {
                Text(I18n.t("선주 등급입니다. 이름만 바꿀 수 있고 권한은 낮출 수 없습니다.")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, st.theme))   // 옛 .mrnone 왼쪽
            } else {
                // 옛 .mrnone 왼쪽 — 단계 이름은 <b>
                permNote()
                    .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, st.theme)).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Crew.PERMS, id: \.0) { k, n in
                let cur = Perm.permOf(r, k)
                // 옛 editRankUI — .permrow · .permname · 오른쪽 .permbtns.lkro 에 단계 .permb (선주 등급이면 disabled)
                PermRow(name: I18n.t(n), sub: "") {
                    // 옛 .lkro — 보기 전용이면 고른 것 하나만 글자로 남긴다
                    ForEach(Crew.LEVELS.filter { !locked || $0.v == cur }, id: \.v) { l in
                        if locked { Text(I18n.t(l.name)).font(.bt(size: 12)).padding(.horizontal, 6) } else {
                            LvButton(label: I18n.t(l.name), on: l.v == cur, off: own) {
                                if own || locked || l.v == cur { return }
                                Task {
                                    if !(await needEdit("등급의 권한을 바꿉니다.")) { return }
                                    if let nb = Crew.setPerm(b, id, k, l.v) { st.saveBoat(nb) }
                                }
                            }
                        }
                    }
                }
            }
            if !own && !locked {
                Button {
                    Task {
                        if !(await needEdit("등급을 삭제합니다.")) { return }
                        let cnt = Crew.memberCount(b, id)
                        let q = I18n.tsub("'{name}' 등급을 지울까요?", ["name": r.s("name") ?? ""])
                            + (cnt > 0 ? "\n\n" + I18n.tsub("이 등급의 {n}명은 가장 낮은 등급으로 변경됩니다.", ["n": cnt]) : "")
                        if !(await Say.ask(q, ok: I18n.t("삭제"), warn: true)) { return }
                        guard let nb = Crew.delRank(b, id) else { return }
                        st.saveBoat(nb)
                        onClose()
                    }
                } label: {
                    Text(I18n.t("이 등급 삭제"))
                }.buttonStyle(.mr).frame(maxWidth: .infinity).padding(.vertical, 14)   // 옛 .mrrow.edt{가운데; padding 14px 12px} · .mrbtn
            }
        }.padding(.horizontal, 16)
    }
}

// 옛 editRankUI 안내 — 단계 이름은 <b>. 긴 Text 잇기는 type-check 가 느려 한 조각씩 let 으로
@MainActor private func permNote() -> Text {
    var out = Text(I18n.t("이 등급의 구성원이 각 화면에서 할 수 있는 일입니다.") + "\n")
    for (i, l) in Crew.LEVELS.enumerated() {
        if i > 0 { out = out + Text(verbatim: " · ") }
        let nm = Text(I18n.t(l.name)).bold()
        let sb = Text(" " + I18n.t(l.sub))
        out = out + nm
        out = out + sb
    }
    let tail = Text("\n" + I18n.t("오른쪽 권한은 왼쪽 권한을 모두 포함합니다. 「쓰기」 권한이 있으면 보기도 가능합니다."))
    return out + tail
}

// ── 참여 신청 (옛 앱 openJoinReqs · approveJoin · rejectJoin)
struct JoinReqsScreen: View {
    let boatId: String
    @ObservedObject private var st = Store.shared
    @State private var list: [J]? = nil
    @State private var err = ""
    @State private var ver = 0
    @State private var take: J? = nil
    var body: some View {
        let b = st.boats.first(where: { $0.id == boatId })
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if list == nil {
                    ONone(s: I18n.t("불러오는 중…"))
                } else if !err.isEmpty {
                    ONone(s: err)
                } else if list?.isEmpty == true {
                    ONone(s: I18n.t("받은 참여 신청이 없습니다"))
                } else {
                    ForEach(list ?? []) { v in row(b, v) }
                }
            }.padding(.horizontal, 20)   // 옛 #mrPanel 안 여백 14px 20px
        }
        .navigationTitle(I18n.t("참여 신청"))
        .task(id: ver) { await load() }
        .sheet(item: $take) { v in
            if let b {
                let opts = rankOpts(b)
                let nm0 = v.s("name") ?? ""
                // 옛 approveJoin openForm — sub 「어떤 권한으로 받을까요?」 · 「등급」(.fopt) · 맨 아래 [취소] [수락]
                PickPane(title: nm0.isEmpty ? I18n.t("참여 신청") : nm0, label: "등급", opts: opts, cur: opts.last?.v ?? "", okText: "수락", sub: "어떤 권한으로 받을까요?") { role in
                    take = nil
                    guard let role else { return }
                    let nb = Crew.admit(b, v.s("uid") ?? "", role, nm0)
                    let vid = v.id
                    let who = nm0.isEmpty ? I18n.t("이분") : nm0
                    Task { @MainActor in
                        // ★ 옛 approveJoin — 클라우드에 올라간 것을 확인하고 알린다
                        let ok = await st.saveBoatNow(nb)
                        try? await Crew.close(vid)
                        ver += 1
                        if ok { Say.tell(I18n.tsub("{name} 님이 구성원으로 등록되었습니다", ["name": who]), kind: "good") }
                        else {
                            let a = I18n.tsub("{name} 님의 가입을 이 기기에서만 승인했습니다.", ["name": who]) + "\n\n"
                            Say.tell(a + I18n.t("다만 클라우드에 올리지 못했습니다. 인터넷에 연결되면 다시 올립니다.\n") + I18n.t("그때까지 다른 기기에서는 안 보일 수 있습니다."), big: true)
                        }
                    }
                }.modifier(LookRoot(theme: st.theme, size: st.size))
            }
        }
    }
    private func load() async {
        do {
            list = try await Crew.pending(boatId)
            err = ""
        } catch {
            err = I18n.t("신청을 불러오지 못했습니다: ") + error.localizedDescription
            list = []
        }
    }
    // 옛 .fleet — 가로 줄(사이 8 · 안 11 12 · 아래 선 #12283e): .fmain(.fname 14.5 700 #dfe8f2 + .chip 「·uid 끝 6자」 ·
    //   .postbody(안 6 0 · 14.5 · 줄 1.7) · .fsub 12 #8a97a8 위 3) | .fbtns.edt(사이 6 · 잠금이면 감춤) [수락](.minib.blu) [거절](.minib.red)
    private func row(_ b: J?, _ v: J) -> some View {
        let nm = v.s("name") ?? ""
        let lk = st.theme
        let u = v.s("uid") ?? ""
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(nm.isEmpty ? I18n.t("이름 미등록") : nm).font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, lk))
                    if !u.isEmpty { OChip(s: "·" + String(u.suffix(6))) }       // 옛 uidTail
                }
                if let msg = v.s("msg"), !msg.isEmpty {
                    Text(msg).font(.bt(size: 14.5)).lineSpacing(14.5 * 0.7 - 4).foregroundStyle(OldColor.of(0xDFE8F2, lk)).padding(.vertical, 6)
                }
                Text(String((v.s("ts") ?? "").prefix(10))).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, lk)).padding(.top, 3)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if !st.locked {
                HStack(spacing: 6) {
                    Button(I18n.t("수락")) {
                        Task {
                            guard let b, Perm.can(b, "members", "write") else { return }
                            if await needEdit("참여 신청을 받습니다.") { take = v }
                        }
                    }.buttonStyle(MiniStyle(blu: true))      // 옛 .minib.blu
                    Button {
                        Task {
                            if !(await Say.ask(I18n.t("이 신청을 거절할까요?"), ok: I18n.t("거절하기"), warn: true)) { return }
                            try? await Crew.close(v.id, "rejected")
                            ver += 1
                        }
                    } label: { Text(I18n.t("거절")) }.buttonStyle(MiniStyle(red: true))      // 옛 .minib.red
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 11)
        .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x12283E, lk)).frame(height: 1) }
    }
}

// ── 배 정보 화면의 참여 코드 · 신청 받기 · 함께 관리 (옛 앱 openBoat('info') · copyJoinCode · toggleOpenJoin · memberBlock · editMember)
struct CrewInfoRows: View {
    let b: J
    @ObservedObject private var st = Store.shared
    @State private var who: CrewMem? = nil
    var body: some View {
        let locked = st.locked
        let open = (b.o["openJoin"] as? Bool) != false
        VStack(alignment: .leading, spacing: 12) {
            // 옛 .mrrow 카드 — 참여 코드 b.mrv(15 · 450 · th · 글자 사이 1) · [복사](.minib.blu)
            MrRowV(label: I18n.t("참여 코드"), look: st.theme) {
                Text(b.id).font(.bt(size: 15)).tracking(1).foregroundStyle(OldColor.of(0xF1F7FC, st.theme)).frame(maxWidth: .infinity, alignment: .leading)
                Button(I18n.t("복사")) {
                    UIPasteboard.general.string = b.id
                    Say.tell(I18n.t("참여 코드를 복사했습니다.\n\n") + b.id, kind: "good")
                }.buttonStyle(MiniStyle(blu: true))   // 옛 .minib.blu
            } under: { EmptyView() }
            MrRowV(label: I18n.t("신청 받기"), look: st.theme) {
                Text(I18n.t(open ? "받는 중" : "받지 않음")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, st.theme)).frame(maxWidth: .infinity, alignment: .leading)   // 옛 .mrm
                if Perm.can(b, "members", "write") && !locked {
                    Button(I18n.t(open ? "닫기" : "열기")) {
                        Task {
                            if !(await needEdit("참여 신청 받기를 켜거나 끕니다.")) { return }
                            st.saveBoat(b.with(["openJoin": !open]))
                        }
                    }.buttonStyle(MiniStyle(blu: !open, grn: open))   // 옛 .minib.edt grn(받는 중) / blu
                }
            } under: { EmptyView() }
            Text(Rich.safe(I18n.t("함께 관리할 사람에게 참여 코드를 알려 주세요.") + "<br>"
                           + I18n.t("그 사람이 <b>메뉴 › 계류장 › 참여 코드로 신청</b>에서 코드를 입력하면 신청이 들어옵니다.") + "<br>"
                           + I18n.t("신청을 받지 않으려면 위에서 닫아 두세요.")))
                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, st.theme)).fixedSize(horizontal: false, vertical: true)   // 옛 .mrnone 왼쪽
            // 함께 관리 (옛 앱 memberBlock) — .mrrow 「함께 관리」 n명 · 사람마다 .fleet(.fname 이름 · 칩) · [등급](.minib.blu)
            if Me.uid().isEmpty {
                Text(I18n.t("로그인하면 다른 사람과 함께 관리할 수 있습니다.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, st.theme))
            } else {
                let rows = Crew.rows(b)
                MrRowV(label: I18n.t("함께 관리"), look: st.theme) {
                    Text(I18n.tsub("{n}명", ["n": rows.count])).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, st.theme)).frame(maxWidth: .infinity, alignment: .leading)
                } under: { EmptyView() }
                ForEach(rows) { m in
                    HStack(spacing: 6) {
                        Text(m.name).font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, st.theme))
                        if m.me { OChip(s: I18n.t("나")) }
                        OChip(s: m.rankName)
                        Spacer()
                        if Crew.canTouchMember(b, m.uid) && !locked {
                            Button(I18n.t("등급")) {
                                Task { @MainActor in
                                    // 옛 editMember — 이 사람을 건드릴 수 있나 → 보기 전용 → 줄 등급
                                    if !Crew.canTouchMember(b, m.uid) { Say.tell(I18n.t("이 사람의 등급은 바꿀 수 없습니다")); return }
                                    if !(await needEdit("이 사람의 등급을 변경합니다.")) { return }
                                    if Crew.lower(b).isEmpty { Say.tell(I18n.t("부여할 수 있는 등급이 없습니다")) } else { who = m }
                                }
                            }.buttonStyle(MiniStyle(blu: true))   // 옛 .fbtns .minib.blu
                        }
                    }
                }
            }
        }
        .sheet(item: $who) { m in
            MemberEdit(b: b, m: m) { who = nil }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
    }
}

// 권한 바꾸기 · 내보내기 (옛 앱 editMember)
private struct MemberEdit: View {
    let b: J
    let m: CrewMem
    let onClose: () -> Void
    @State private var role = ""
    var body: some View {
        NavigationStack {
            // 옛 editMember openForm — sub 「이 사람의 등급」 · 「등급」(.fopt, 칸 하나라 펼친다) · 맨 아래 [내보내기] [취소] [저장]
            ScrollView {      // 옛 #formBody — #formSub · .frow
                VStack(alignment: .leading, spacing: 0) {
                    FormSub(text: "이 사람의 등급")
                    FoptPick(label: "등급", opts: rankOpts(b).map { ($0.v, $0.name, $0.sub.isEmpty ? "" : I18n.t($0.sub)) }, cur: role) { role = $0 }
                }.padding(.horizontal, 36).padding(.vertical, 12)   // 옛 .formBox 안 20 + #formBody 안 16
            }
            .navigationTitle(m.name)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FormFoot(okText: "저장", onOk: {
                    if let nb = Crew.assignRank(b, m.uid, role) { Store.shared.saveBoat(nb) }
                    onClose()
                }, onCancel: { onClose() }, delText: "내보내기", onDel: {
                    let uid = m.uid
                    let name = m.name
                    Task { @MainActor in
                        let q = I18n.tsub("'{name}' 을(를) 이 배에서 내보낼까요?", ["name": name]) + "\n\n" + I18n.t("상대방은 더 이상 이 배의 기록을 볼 수 없습니다.")
                        if !(await Say.ask(q, ok: I18n.t("내보내기"), warn: true)) { return }
                        if let nb = Crew.removeMember(b, uid) { Store.shared.saveBoat(nb) }
                        onClose()
                    }
                })
            }
        }
        .onAppear { if role.isEmpty { role = m.rankId } }
    }
}

// ── 참여 코드로 신청 (옛 앱 joinByCode) — 둘러보기에 안 올라온 배에 들어갈 때 쓴다
struct JoinByCode: View {
    let onClose: () -> Void
    @ObservedObject private var st = Store.shared
    @State private var code = ""
    @State private var msg = ""
    @State private var errCode = ""
    @State private var errMsg = ""
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 0) {
            FormSub(text: "「배 둘러보기」에 없는 배는 선주에게 받은 참여 코드로 신청합니다")
            CrewField(label: "참여 코드", ph: "b1723…", v: $code, err: errCode)
            CrewField(label: "선장님께 한마디", ph: I18n.t("누구인지, 어떻게 알게 되었는지 입력해 주세요"), v: $msg, err: errMsg, multi: true)
        }.padding(.horizontal, 36).padding(.vertical, 12) }   // 옛 .formBox 안 20 + #formBody 안 16
        .onChange(of: code) { _ in errCode = "" }
        .onChange(of: msg) { _ in errMsg = "" }
        .navigationTitle(I18n.t("참여 코드로 신청"))
        // 옛 joinByCode openForm — 맨 아래 [취소] [신청]
        .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: "신청", onOk: { send() }, onCancel: onClose) }
    }
    private func send() {
        let c = code.trimmingCharacters(in: .whitespacesAndNewlines)
        let m = msg.trimmingCharacters(in: .whitespacesAndNewlines)
        if c.isEmpty {
            errCode = I18n.t("참여 코드를 입력해 주세요")
            return
        }
        if st.boats.contains(where: { $0.id == c }) {
            Say.tell(I18n.t("이미 이 배의 구성원입니다"))
            return
        }
        if m.isEmpty {
            errMsg = I18n.t("메시지를 입력해 주세요. 선주가 보고 승인 여부를 결정합니다.")
            return
        }
        onClose()
        Task { @MainActor in
            do {
                try await Invite.request(c, m)
                Say.tell(I18n.t("신청했습니다.") + "\n\n" + I18n.t("선주가 승인하면 배 목록에 나타납니다."), kind: "good")
            } catch {
                Say.tell(I18n.t("신청하지 못했습니다") + ": " + error.localizedDescription, kind: "bad")
            }
        }
    }
}


private struct SubDue: View {
    let s: String; let lk: String
    var body: some View {
        let due = I18n.t("회비 미납")
        let grey = OldColor.of(0x8A97A8, lk)
        if let r = s.range(of: due) {
            (Text(String(s[s.startIndex..<r.lowerBound])).foregroundColor(grey)
             + Text(due).foregroundColor(OldColor.of(0xFF9A8A, lk))
             + Text(String(s[r.upperBound...])).foregroundColor(grey)).font(.bt(size: 12))
        } else {
            Text(s).font(.bt(size: 12)).foregroundStyle(grey)
        }
    }
}
