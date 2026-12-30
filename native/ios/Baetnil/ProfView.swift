import SwiftUI
import UIKit

/*
 * ★ 8d — 글쓴이 이름 누르기 · 회원 프로필 · 내 프로필 · 프로필 수정 · 남의 배 게시물 댓글·추천
 *   옛 앱 whoLink · openProfile · profCard · copyMyUid · openProfEdit · profEditBack · profLvPick · profBoatToggle · profSave ·
 *   bpSocial · bpWriteComment · bpDelComment 그대로. 안드로이드 ui/ProfUi.kt 와 같다.
 *   ★ 「같은 배 사람이면 등급」 줄과 운영자 「관리」 단추는 9번(선원 · 관리자)에서 붙인다.
 */

// ── 글쓴이 이름 (옛 앱 whoLink) — 누르면 그 사람의 프로필이 열린다. 탈퇴한 회원은 눌리지 않는다
//   ★ 이름마다 제 자리에서 연다 — 이미 열린 화면 위에서도 열려야 한다
struct WhoLink: View {
    let uid: String?
    let name: String?
    var gone = false
    var size: CGFloat = 14
    var weight: Font.Weight = .semibold
    @ObservedObject private var st = Store.shared
    @State private var open = false
    var body: some View {
        if gone {
            Text(I18n.t("탈퇴한 회원")).font(.bt(size: size)).foregroundStyle(Sem.cur.muted)
        } else if (uid ?? "").isEmpty {
            Text(nm).font(.bt(size: size, weight: weight))
        } else {
            Text(nm).font(.bt(size: size, weight: weight)).underline()
                .foregroundStyle(OldColor.of(0x8AB4D8, st.theme))
                .onTapGesture { open = true }
                .fullScreenCover(isPresented: $open) {
                    ProfileView(uid: uid ?? "", name: name ?? "") { open = false }
                        .modifier(LookRoot(theme: st.theme, size: st.size))
                }
        }
    }
    private var nm: String { (name ?? "").isEmpty ? I18n.t("(이름 없음)") : (name ?? "") }
}

// 글의 by · byName · gone 으로 (옛 앱 po.by ? whoLink(...) : whoName(po))
struct WhoOf: View {
    let x: J?
    var size: CGFloat = 14
    var weight: Font.Weight = .semibold
    var body: some View {
        WhoLink(uid: x?.s("by"), name: x?.s("byName"), gone: Pub.truthy(x?.o["gone"]), size: size, weight: weight)
    }
}

// 이름표 + 값 (옛 앱 .mrrow · .mrlbl · .mrv)
private struct ProfRow: View {
    let lbl: String
    let v: String
    var dash = false
    var body: some View {
        if !v.isEmpty || dash {
            // 옛 profCard 줄 — .mrrow(.mrlbl · .mrv{15 · 450 · var(--th)} · 비면 .mrm 「—」)
            let lk = Store.shared.theme
            MrRowV(label: I18n.t(lbl), look: lk) {
                Text(v.isEmpty ? "—" : v).font(.bt(size: v.isEmpty ? 12 : 15))
                    .foregroundStyle(OldColor.of(v.isEmpty ? 0x8098AD : 0xF1F7FC, lk)).frame(maxWidth: .infinity, alignment: .leading)
            } under: { EmptyView() }
        }
    }
}

// ── 회원 프로필 (옛 앱 openProfile)
struct ProfileView: View {
    let uid: String
    let name: String
    let onClose: () -> Void
    @ObservedObject private var st = Store.shared
    @ObservedObject private var myName = MyName.shared
    @ObservedObject private var prof = Prof.shared
    @State private var p: J?
    @State private var loaded = false
    @State private var failed = false
    @State private var edit = false
    @State private var person = false
    private var mine: Bool { uid == Me.uid() }
    private var adm: Bool { !mine && News.shared.isAdmin(nil) }
    private var title: String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { return n }
        if mine { return MyName.get() }
        return I18n.t("이름 미등록")
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // 같은 배 사람이면 이 배에서 무엇을 하는 사람인지 명부가 이미 안다 (옛 앱 openProfile 등급 줄)
                    if let rk = Crew.rows(st.boat).first(where: { $0.uid == uid }) {
                        ProfRow(lbl: "등급", v: rk.rankName)
                    }
                    if !loaded {
                        ONone(s: I18n.t("불러오는 중…"))
                    } else if failed {
                        Text(I18n.t("소개를 불러오지 못했습니다. 인터넷을 확인해 주세요.")).foregroundStyle(Sem.cur.muted).padding(.vertical, 12)
                    } else if !Prof.has(p) {
                        Text(mine ? I18n.t("아직 소개를 작성하지 않으셨습니다.") : I18n.t("이 회원은 소개를 작성하지 않았거나 나에게 공개하지 않았습니다."))
                            .foregroundStyle(Sem.cur.muted).padding(.vertical, 12)
                    } else {
                        ProfRow(lbl: "소개", v: p?.s("intro") ?? "")
                        ProfRow(lbl: "자주 타는 바다", v: p?.s("seas") ?? "")
                        ProfRow(lbl: "가고 싶은 곳", v: p?.s("want") ?? "")
                    }
                    // 내 프로필이면 고치는 길 — 프로필 **안의 단추**로
                    // 운영자면 관리하는 길 — 둘 다 프로필 **안의 단추**로 (보통 프로필을 대신하지 않는다)
                    if mine || adm {
                        HStack(spacing: 8) {
                            Spacer()
                            if mine { Button(I18n.t("프로필 수정")) { edit = true }.buttonStyle(.ok) }
                            if adm { Button(I18n.t("관리")) { person = true }.buttonStyle(.mr) }
                        }.padding(.vertical, 10)
                    }
                }.padding(.horizontal, 16).padding(.vertical, 8)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: onClose) { Image(systemName: "chevron.left") }
                }
            }
        }
        .task(id: prof.mine?.o.count ?? -1) { await load() }
        .fullScreenCover(isPresented: $edit) {
            ProfEdit { edit = false }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .fullScreenCover(isPresented: $person) {
            PersonScreen(uid: uid) { person = false }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
    }
    private func load() async {
        do {
            p = try await Prof.of(uid)
            failed = false
        } catch {
            failed = true
        }
        loaded = true
    }
}

// ── 계정 화면의 「내 프로필」 (옛 앱 profCard) + 회원번호 (옛 앱 openAccount · copyMyUid)
struct ProfCard: View {
    @ObservedObject private var st = Store.shared
    @ObservedObject private var myName = MyName.shared
    @ObservedObject private var prof = Prof.shared
    @State private var edit = false
    var body: some View {
        let p = prof.mine ?? Prof.blank()
        VStack(alignment: .leading, spacing: 0) {
            Text(I18n.t("이 계정으로 로그인한 다른 기기에서도 같은 기록을 볼 수 있습니다.")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
            Divider().padding(.vertical, 8)
            HStack {
                Text(I18n.t("내 프로필")).fontWeight(.bold)
                Spacer()
                Button(I18n.t("프로필 수정")) { edit = true }.buttonStyle(.ok)
            }
            ProfRow(lbl: "이름@@사람", v: MyName.get(), dash: true)
            ProfRow(lbl: "소개", v: p.s("intro") ?? "", dash: true)
            ProfRow(lbl: "자주 타는 바다", v: p.s("seas") ?? "", dash: true)
            ProfRow(lbl: "가고 싶은 곳", v: p.s("want") ?? "", dash: true)
            ProfRow(lbl: "공개 범위", v: I18n.t(Prof.lvOne(p.s("lv")).name))
            Text(Prof.lvWho(p)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, Store.shared.theme)).padding(.leading, 12).padding(.bottom, 8)   // 옛 .mrm(padding 0 0 8 12)
            Divider().padding(.vertical, 8)
            // 옛 .mrrow — .mrlbl 회원번호 · .mrm · .minib.blu 복사
            MrRowV(label: I18n.t("회원번호"), look: Store.shared.theme) {
                Text(Me.uid().isEmpty ? "—" : Me.uid()).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
                Button(I18n.t("복사")) { copyUid() }.buttonStyle(MiniStyle(blu: true))   // 옛 .minib.blu
            } under: { EmptyView() }
            Text(I18n.t("운영자 지정을 요청할 때 이 번호를 알려 주세요.")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
        }
        .buttonStyle(.borderless)
        .task { if Prof.shared.mine == nil { await Prof.load() } }
        .fullScreenCover(isPresented: $edit) {
            ProfEdit { edit = false }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
    }
    private func copyUid() {
        let u = Me.uid()
        if u.isEmpty {
            Say.tell(I18n.t("로그인한 뒤에 이용할 수 있습니다"))
            return
        }
        UIPasteboard.general.string = u
        Say.tell(I18n.t("내 계정 번호를 복사했습니다.\n\n") + u, kind: "good")
    }
}

// ── 프로필 수정 (옛 앱 openProfEdit · profEditBack · profLvPick · profBoatToggle · profSave)
//   저장은 위 오른쪽 「저장」. 바꾼 것이 있으면 나가기 전에 묻는다.
struct ProfEdit: View {
    let onClose: () -> Void
    @ObservedObject private var st = Store.shared
    @State private var name: String
    @State private var intro: String
    @State private var seas: String
    @State private var want: String
    @State private var lv: String
    @State private var picked: [String]
    @State private var msg = ""
    @State private var busy = false
    private let snap: String
    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
        let p0 = Prof.shared.mine ?? Prof.blank()
        let name0 = MyName.set()
        let b0 = ((p0.o["boats"] as? [Any]) ?? []).map { Val.str($0) }
        let lv0 = Prof.lvOne(p0.s("lv")).k
        _name = State(initialValue: name0)
        _intro = State(initialValue: p0.s("intro") ?? "")
        _seas = State(initialValue: p0.s("seas") ?? "")
        _want = State(initialValue: p0.s("want") ?? "")
        _lv = State(initialValue: lv0)
        _picked = State(initialValue: b0)
        snap = [name0, p0.s("intro") ?? "", p0.s("seas") ?? "", p0.s("want") ?? "", lv0, b0.joined(separator: ",")].joined(separator: "\u{1}")
    }
    private func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func dirty() -> Bool {
        [trim(name), trim(intro), trim(seas), trim(want), lv, picked.joined(separator: ",")].joined(separator: "\u{1}") != snap
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                // 옛 openProfEdit — #mrPanel.full .mrrow 카드 줄(.mrlbl + 칸) · 줄 밑 .mrm(padding 0 0 8 12) · 공개 범위 select · 배 고르기 줄
                let lk = Store.shared.theme
                VStack(alignment: .leading, spacing: 0) {
                    MrRowV(label: I18n.t("이름@@사람"), look: lk) {
                        MrText(ph: MyName.get(), text: $name).onChange(of: name) { v in if v.count > 20 { name = String(v.prefix(20)) } }
                    } under: { EmptyView() }
                    pmrm(I18n.t("배 명부와 게시판에 이 이름으로 표시됩니다. 비워 두면 계정 이름을 사용합니다."))
                    MrRowV(label: I18n.t("소개"), look: lk) {
                        TextField("", text: $intro, prompt: Text(I18n.t("어떤 배를 얼마나 탔는지, 무엇을 잘하는지")).foregroundColor(OldColor.of(0x7C93A8, lk)), axis: .vertical)
                            .lineLimit(3...10).font(.bt(size: 16)).foregroundStyle(OldColor.of(0xF1F7FC, lk)).frame(minHeight: 44)
                            .onChange(of: intro) { v in if v.count > 200 { intro = String(v.prefix(200)) } }
                    } under: { EmptyView() }
                    MrRowV(label: I18n.t("자주 타는 바다"), look: lk) {
                        MrText(ph: "여수 · 남해", text: $seas).onChange(of: seas) { v in if v.count > 60 { seas = String(v.prefix(60)) } }
                    } under: { EmptyView() }
                    MrRowV(label: I18n.t("가고 싶은 곳"), look: lk) {
                        MrText(ph: "제주 · 대마도", text: $want).onChange(of: want) { v in if v.count > 60 { want = String(v.prefix(60)) } }
                    } under: { EmptyView() }
                    // 옛 select#pfLv — 칸 안에서 고른다
                    MrRowV(label: I18n.t("공개 범위"), look: lk) {
                        Menu {
                            ForEach(Prof.LEVELS, id: \.k) { x in Button(I18n.t(x.name)) { lv = x.k } }
                        } label: {
                            HStack {
                                Text(I18n.t(Prof.LEVELS.first { $0.k == lv }?.name ?? "")).font(.bt(size: 16)).foregroundStyle(OldColor.of(0xF1F7FC, lk))
                                Spacer()
                                Text("▾").foregroundStyle(OldColor.of(0x7C93A8, lk))
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }
                    } under: { EmptyView() }
                    pmrm(Prof.lvWho(J(o: ["lv": lv])))
                    if lv == "boat" {
                        Text(I18n.t("어느 배의 구성원에게 보일지 선택하세요.")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, lk)).padding(.leading, 12).padding(.bottom, 4)
                        if st.boats.isEmpty { pmrm(I18n.t("아직 배가 없습니다.")) }
                        ForEach(st.boats) { b in
                            let on = picked.contains(b.id)
                            // 옛 .mrrow 안 label · checkbox · 배 이름
                            Button { toggle(b.id) } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: on ? "checkmark.square.fill" : "square").font(.system(size: 18)).foregroundStyle(OldColor.of(0x5FB894, lk))
                                    Text((b.s("name") ?? "").isEmpty ? I18n.t("이름 없음") : (b.s("name") ?? "")).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, lk))
                                    Spacer()
                                }.frame(minHeight: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            .padding(.horizontal, 15).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 14).fill(OldColor.of(0x091827, 0.5, lk))).padding(.vertical, 4.5)
                        }
                    }
                    // 옛 #pfMsg .mrnone 왼쪽
                    if !msg.isEmpty { Text(msg).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, lk)).padding(.top, 26) }
                }.padding(.horizontal, 16).padding(.vertical, 8)
            }
            .navigationTitle(I18n.t("프로필 수정"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(I18n.t("취소")) { Task { await back() } }.buttonStyle(OldTab(on: false, look: Store.shared.theme))   // 옛 .nvbar [취소](.tab.nvL)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await save() } } label: { Text(I18n.t("저장")).fontWeight(.heavy) }.buttonStyle(OldTab(on: true, look: Store.shared.theme)).disabled(busy)   // 옛 .tab.on.nvsave
                }
            }
        }
    }
    // 옛 .mrm(12px #8098AD) — 칸 밑 설명 (padding 0 0 8 12)
    private func pmrm(_ t: String) -> some View {
        Text(t).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, Store.shared.theme)).padding(.leading, 12).padding(.bottom, 8)
    }
    private func toggle(_ id: String) {
        if picked.contains(id) {
            picked.removeAll { $0 == id }
        } else if picked.count >= Prof.BOAT_MAX {
            msg = I18n.tsub("배는 {n}척까지 선택할 수 있습니다.", ["n": Prof.BOAT_MAX])
        } else {
            picked.append(id)
        }
    }
    private func back() async {
        if !dirty() {
            onClose()
            return
        }
        if await Say.ask(I18n.t("수정한 내용을 저장하지 않고 나갈까요?"), ok: I18n.t("나가기"), no: I18n.t("계속 수정"), warn: true) { onClose() }
    }
    private func save() async {
        if busy { return }
        if Me.uid().isEmpty {
            msg = I18n.t("로그인이 필요합니다")
            return
        }
        // ★ 공개로 돌릴 때만 글을 훑는다. 비공개로 되돌리는 것은 언제나 되어야 한다.
        if lv != "none" && !Pub.badOk([trim(intro), trim(seas), trim(want)]) { return }
        let body = J(o: ["intro": trim(intro), "seas": trim(seas), "want": trim(want), "lv": lv, "boats": picked])
        busy = true
        msg = I18n.t("저장 중…")
        do {
            if trim(name) != MyName.set() { await MyName.save(name) }
            try await Prof.save(body)
            busy = false
            onClose()
            Say.tell(I18n.t("프로필을 저장했습니다."), kind: "good")
        } catch {
            busy = false
            msg = I18n.t("저장하지 못했습니다. 인터넷을 확인해 주세요.")
        }
    }
}

// ── 남의 배 게시물의 댓글·추천 한 덩어리 (옛 앱 bpSocial · bpWriteComment · bpDelComment)
//   항해일지 · 정비수첩 · 리뷰가 같은 것을 쓴다.
struct BpSocial: View {
    let boatId: String
    let recId: String
    @ObservedObject private var st = Store.shared
    @ObservedObject private var bp = Bp.shared
    @ObservedObject private var like = Like.shared
    @ObservedObject private var hide = Hide.shared
    @ObservedObject private var news = News.shared
    @State private var write = false
    private var key: String { Bp.key(boatId, recId) }
    var body: some View {
        if !boatId.isEmpty && !recId.isEmpty {
            let all = Hide.filterMuted(bp.cmts[key] ?? []).sorted { ($0.s("ts") ?? "") < ($1.s("ts") ?? "") }
            let on = Like.on("bp", key)
            let me = Me.uid()
            VStack(alignment: .leading, spacing: 0) {
                Button { Task { await likeUI() } } label: {
                    Text(Like.text("bp", key, Double(Bp.n(key, "likeN")))).foregroundStyle(on ? Sem.cur.green : Sem.cur.text)
                }.buttonStyle(.mr)
                OldGHead(name: I18n.t("댓글"), n: all.count)
                if all.isEmpty {
                    Text(I18n.t("아직 댓글이 없습니다. 해 보셨다면 경험을 남겨 주세요.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, st.theme)).padding(.top, 26)   /* 옛 .mrnone 왼쪽 */
                }
                ForEach(all) { c in
                    let cm = !me.isEmpty && c.s("by") == me
                    // 옛 .cmt{padding:10px 14px; border-bottom #12283e} · .cmthead{12.5px 600; span #93AABD} · .cmtbody{#dfe8f2; 14px; 1.6} · .ckdel{var(--td); 15px}
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            WhoOf(x: c, size: 12.5, weight: .semibold)
                            Text(String((c.s("ts") ?? "").prefix(10))).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x93AABD, st.theme))
                            Spacer()
                            if (cm || (news.admin != nil && news.isAdmin("postDel"))) && !st.locked {
                                Button { Task { await delCmt(c) } } label: { Text("✕").font(.bt(size: 15)).foregroundStyle(OldColor.of(0x6B8298, st.theme)) }.buttonStyle(.borderless)
                            }
                        }
                        Text(c.s("text") ?? "").font(.bt(size: 14)).lineSpacing(14 * 0.6 - 4).foregroundStyle(OldColor.of(0xDFE8F2, st.theme))
                    }.padding(.vertical, 10)
                    Rectangle().fill(OldColor.of(0x12283E, st.theme)).frame(height: 1)
                }
                if !st.locked {
                    Button { Task { await writeCmt() } } label: { Text(I18n.t("댓글 남기기")).frame(maxWidth: .infinity) }
                        .buttonStyle(MiniStyle(big: true))   /* 옛 .mrbtn.big */.padding(.vertical, 12)
                }
            }
            .padding(.top, 10)
            .task(id: key) { await Bp.loadCmts(boatId, recId) }
            .sheet(isPresented: $write) {
                BpComment(onClose: { write = false }) { text in
                    write = false
                    Task { await addCmt(text) }
                }.modifier(LookRoot(theme: st.theme, size: st.size))
            }
        }
    }
    // 화면을 먼저 바꾼다. 인터넷을 기다리게 하면 안 눌린 줄 알고 또 누른다.
    private func likeUI() async {
        if Me.needLogin("로그인해야 누를 수 있습니다") { return }
        let k = key
        let on = Like.on("bp", k)
        let before = Bp.n(k, "likeN")
        Bp.setN(k, "likeN", before + (on ? -1 : 1))
        Like.mark("bp", k, !on)
        do {
            try await Like.set(Bp.COLL, k, !on)
        } catch {
            Bp.setN(k, "likeN", before)
            Like.mark("bp", k, on)
            Say.tell(I18n.t("반영하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    private func writeCmt() async {
        if !(await needEdit("댓글을 남깁니다.")) { return }
        if Me.uid().isEmpty {
            Say.tell(I18n.t("로그인해야 글을 남길 수 있습니다"))
            return
        }
        if Bans.me != nil {
            Say.tell(Bans.notice())
            return
        }
        write = true
    }
    private func addCmt(_ text: String) async {
        let k = key
        let c: [String: Any] = ["id": Store.newId(), "by": Me.uid(), "byName": Me.name(), "boat": boatId, "rec": recId, "text": text, "ts": News.isoNow()]
        do {
            try await Cmt.add(Bp.COLL, k, c)
            Bp.addLocal(k, J(o: c))
        } catch {
            Say.tell(I18n.t("등록하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    private func delCmt(_ c: J) async {
        if !(await needEdit("댓글을 삭제합니다.")) { return }
        if !(await Say.ask(I18n.t("이 댓글을 삭제합니다."), ok: I18n.t("삭제"))) { return }
        let k = key
        do {
            try await Cmt.del(Bp.COLL, k, c.id)
            Bp.delLocal(k, c.id)
        } catch {
            Say.tell(I18n.t("삭제하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
}

private struct BpComment: View {
    let onClose: () -> Void
    let onOk: (String) -> Void
    @State private var text = ""
    @State private var err = ""
    var body: some View {
        NavigationStack {
            ScrollView {
                // 옛 #formBody — #formSub · .frow
                VStack(alignment: .leading, spacing: 0) {
                    FormSub(text: "해 보셨거나 가 보셨다면 경험을 남겨 주세요")
                    FField(label: "내용", v: $text, multi: true, rows: 4, err: err)
                }.padding(.horizontal, 16).padding(.vertical, 12)
            }
            .onChange(of: text) { _ in err = "" }
            .navigationTitle(I18n.t("댓글"))
            .navigationBarTitleDisplayMode(.inline)
            // 옛 openForm — 맨 아래 [취소] [등록]
            .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: "등록", onOk: { ok() }, onCancel: onClose) }
        }
    }
    private func ok() {
        let v = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if v.isEmpty {
            err = I18n.t("내용을 입력해 주세요")
            return
        }
        // ★ 밖으로 나가는 글 — 여기서 거른다 (옛 앱 openForm filter)
        if !Pub.badOk([v]) { return }
        onOk(v)
    }
}
