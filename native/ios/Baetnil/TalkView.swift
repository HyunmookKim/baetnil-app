import Foundation
import SwiftUI
import UIKit

/*
 * ★ 커뮤니티 › 게시판 — 옛 앱 renderTalk · talkRow · talkFilterUI · talkFind · setTalkSort · setTalkKind · setTalkRegion ·
 *   listFoot · writeTalk · openTalk · rideHead · writeTalkComment · delTalkComment · reportTalk · delTalk · toggleLike ·
 *   talkPickRecord · recPickTake · talkRecordBlocks · talkRecordText · boatLine · loaText · pinShot 그대로 (index.html 21640~22680).
 *   안드로이드 TalkUi.kt 와 같다.
 *   ★ 로그인 없이도 읽는다(4.20). 쓰는 것(글·댓글·좋아요·신고)은 Me.needLogin 이 막는다.
 *   ★ 보기 전용(잠금)이면 쓰는 단추는 안 보인다 (옛 앱 body.locked .edt).
 */

private let REP_LABEL = ["open": "고장", "progress": "진행중", "done": "완료"]    // 옛 앱 RP_LABEL
private let UNIT_LABEL = ["d": "일", "w": "주", "m": "개월"]                    // 옛 앱 UNIT_LABEL

@MainActor private func likeN(_ po: J) -> Int { Int(Pub.num(po.o["likeN"]) ?? 0) }
@MainActor private func cmtCount(_ po: J) -> Int { po.arr("comments").count + Int(Pub.num(po.o["cmtN"]) ?? 0) }
@MainActor private func day10(_ po: J?) -> String { String((po?.s("ts") ?? "").prefix(10)) }

private struct OpenPo: Identifiable { let id = UUID(); let po: J }
private struct EditPo: Identifiable { let id = UUID(); let po: J? }

// ── 목록 (옛 앱 renderTalk)
struct TalkView: View {
    @ObservedObject private var feat = Feat.shared
    @ObservedObject private var news = News.shared
    @ObservedObject private var lists = Lists.shared
    @ObservedObject private var hide = Hide.shared
    @ObservedObject private var talk = Talk.shared
    @ObservedObject private var st = Store.shared
    @ObservedObject private var tr = Tr.shared
    @State private var kind = ""
    @State private var region = ""
    @State private var tcc = ""      // ★ 옛 5.69 talkCc — 나라 ('' 는 전체). 지역은 나라를 고른 뒤에 고른다
    @State private var q = ""
    @State private var found: [J]?
    @State private var finding = false
    @State private var err = ""
    @State private var open: OpenPo?
    @State private var write: EditPo?
    var body: some View {
        Group {
            if !Feat.on("talk") {
                VStack(alignment: .leading, spacing: 12) {
                    Text(Feat.closedTitle("talk")).fontWeight(.bold)
                    Text(Feat.closedBody()).foregroundStyle(Sem.cur.muted)
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        // 옛 앱 .qbox — 어두운 테마에서 .roundedBorder 는 검은 상자가 된다
                        SearchBox(ph: I18n.t("제목 · 올린 사람으로 찾기"), q: $q).padding(.horizontal, 14).padding(.vertical, 8)
                        if !q.trimmingCharacters(in: .whitespaces).isEmpty { findRows } else { listRows }
                    }
                }
                // 옛 body.hasfab — 「+」 가 맨 아래 줄을 가리지 않게
                .safeAreaInset(edge: .bottom) { Color.clear.frame(height: st.locked ? 0 : 88) }
            }
        }
        // 옛 앱 fabActs: comSub === 'talk' → [['+ 글쓰기', 'writeTalk()']] (보기 전용이면 없다). 머리줄 「글쓰기」 와 같은 일
        .fabActs(!st.locked && Feat.on("talk") ? [FabAct(label: "+ 글쓰기") { Task { await newPost() } }] : [])
        .task {
            await feat.load()
            await news.loadAdmin()
            await Bans.loadMine()
        }
        // 받아 둔 것이 낡았으면 처음부터 받는다 (옛 앱 listFresh · listSet)
        .task(id: "\(lists.ver)|\(talk.sort)|\(feat.off.count)") { await load() }
        // 한 글자 칠 때마다 서버에 물어보면 돈이 샌다. 손을 멈추면 그때 물어본다 (옛 앱 talkFilterUI · talkFind)
        .task(id: q) { await findNow() }
        .fullScreenCover(item: $open) { o in
            TalkOpenView(po0: o.po, onClose: { open = nil }, onEdit: { p in
                open = nil
                write = EditPo(po: p)
            })
        }
        .fullScreenCover(item: $write) { w in
            TalkWriteView(po: w.po, onClose: { write = nil }, onDeleted: { write = nil }) { saved in
                write = nil
                open = OpenPo(po: saved)
            }
        }
    }
    private var canMod: Bool { news.admin != nil && news.isAdmin("postDel") }
    private func load() async {
        if !Feat.on("talk") || Lists.fresh("talk") { return }
        err = ""
        do {
            let r = try await Talk.list(false, talk.sort)
            Lists.set("talk", r.rows, r.done)
        } catch {
            err = I18n.tsub("불러오지 못했습니다: {why}", ["why": error.localizedDescription])
        }
    }
    private func findNow() async {
        let qq = q.trimmingCharacters(in: .whitespaces)
        if qq.isEmpty {
            found = nil
            finding = false
            return
        }
        try? await Task.sleep(nanoseconds: 350_000_000)
        if Task.isCancelled { return }
        finding = true
        let r = (try? await Talk.find(Kw.query(qq), 60)) ?? []
        if Task.isCancelled { return }
        found = r.filter { Kw.hit($0, qq) }.sorted { ($0.s("ts") ?? "") > ($1.s("ts") ?? "") }
        finding = false
    }
    // 찾는 중이면 찾은 것만 보여 준다 (말머리·지역·정렬은 찾을 때 뜻이 없다)
    @ViewBuilder private var findRows: some View {
        let f = (found ?? []).filter { !Talk.isHidden($0) || canMod }
        if finding || found == nil { ONone(s: I18n.t("찾는 중…")) }
        else if f.isEmpty {
            ONone(s: I18n.tsub("'{q}' 로 찾은 글이 없습니다.", ["q": q.trimmingCharacters(in: .whitespaces)]) + "\n\n" + I18n.t("제목과 올린 사람 이름에서 찾습니다. 글 내용은 찾지 않습니다."))
        } else {
            ForEach(f) { po in
                Button { open = OpenPo(po: po) } label: { TalkRowV(po: po) }.buttonStyle(.plain)
                Divider()
            }
        }
    }
    @ViewBuilder private var listRows: some View {
        let got = Lists.fresh("talk") || !Lists.rows("talk").isEmpty
        let rows = Hide.filterMuted(Lists.rows("talk"))
            .filter { !Talk.isHidden($0) || canMod }
            .filter { kind.isEmpty || $0.s("kind") == kind }
            .filter { Place.match($0, tcc, region) }
        Chips(list: [("", "전체")] + Talk.KINDS.map { ($0.v, $0.name) }, sel: kind) { kind = $0 }
        // ★ 옛 5.69 placeBar — 나라 띠 → (나라를 고르면) 그 나라 지역 띠. 글이 있는 나라·지역만 올린다
        let allRows = Hide.filterMuted(Lists.rows("talk"))
        let pcs = Place.ccsIn(allRows)
        if !pcs.isEmpty { Chips(list: [("", "전체")] + pcs.map { ($0, Cc.name($0)) }, sel: tcc) { tcc = $0; region = "" } }
        let prs = tcc.isEmpty ? [] : Place.regionsIn(allRows, tcc)
        if !prs.isEmpty { Chips(list: [("", "전 지역")] + prs, sel: region) { region = $0 } }
        // 줄 세우기가 바뀌면 받아 둔 것은 못 쓴다 (옛 앱 setTalkSort)
        Chips(list: [("ts", "최신순"), ("likeN", "도움이 된 순")], sel: talk.sort) { k in
            talk.sort = k
            Lists.drop("talk")
        }
        if talk.sort == "likeN" {
            Text(I18n.t("「도움됐어요」를 많이 받은 순서입니다. 아주 오래된 글은 여기에 표시되지 않을 수 있습니다."))
                .font(.bt(size: 13)).foregroundStyle(Sem.cur.muted).padding(.horizontal, 14).padding(.vertical, 6)
        }
        if !st.locked {
            HStack {
                Spacer()
                Button(I18n.t("글쓰기")) { Task { await newPost() } }.buttonStyle(.ok)
            }.padding(.horizontal, 12).padding(.vertical, 8)
        }
        // ★ 4.79 — 목록도 옮긴다. 제목만 보고 뭘 열지 고르는 것이라 여기가 먼저다
        Color.clear.frame(height: 0).task(id: rows.prefix(15).map { $0.id }.joined(separator: ",")) {
            Tr.shared.listAuto("community", rows) { po in (po.s("title") ?? "") + " " + (po.s("text") ?? "") }
        }
        if !err.isEmpty && !got { ONone(s: err) }
        else if !got { ONone(s: I18n.t("불러오는 중…")) }
        else if rows.isEmpty { ONone(s: I18n.t("아직 글이 없습니다. 첫 글을 써 보세요.")) }
        else {
            ForEach(rows) { po in
                Button { open = OpenPo(po: po) } label: { TalkRowV(po: po) }.buttonStyle(.plain)
                Divider()
            }
        }
        if got { ListFootV(k: "talk") { Task { await Talk.more() } } }
    }
    private func newPost() async {
        if !(await needEdit("커뮤니티에 글을 씁니다.")) { return }
        if Me.needLogin("로그인해야 글을 쓸 수 있습니다") { return }
        if Bans.me != nil {
            Say.tell(Bans.notice())
            return
        }
        write = EditPo(po: nil)
    }
}

// 목록 아래에 붙는 줄 — 한 곳에서만 만든다 (옛 앱 listFoot)
struct ListFootV: View {
    let k: String
    let more: () -> Void
    @ObservedObject private var lists = Lists.shared
    var body: some View {
        HStack(spacing: 8) {
            Spacer()
            if Lists.done(k) {
                Text(I18n.t("여기까지입니다 ·")).foregroundStyle(Sem.cur.muted)
                Button(I18n.t("새로고침")) { Lists.drop(k) }
            } else {
                Button(I18n.t("더 불러오기"), action: more).buttonStyle(.mr)
                Button(I18n.t("새로고침")) { Lists.drop(k) }.buttonStyle(.mr)
            }
            Spacer()
        }.padding(12)
    }
}

// ★ 글 한 줄 — 목록과 찾은 결과가 같은 모양이어야 한다. 한 군데서 그린다 (옛 앱 talkRow)
/// 옛 .tnum — 댓글 수(파랑) · 도움됐어요 수(.good 초록) 작은 네모
struct TNum: View {
    let s: String; var good = false
    @ObservedObject private var st = Store.shared
    var body: some View {
        Text(s).font(.bt(size: 10)).foregroundStyle(OldColor.of(good ? 0x8EE6B4 : 0xBFE6FF, st.theme))
            .padding(.horizontal, 5).frame(minHeight: 14)
            .background(RoundedRectangle(cornerRadius: 7).fill(OldColor.of(good ? 0x143A2A : 0x1A4A7A, st.theme)))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(OldColor.of(0x2A6AA0, st.theme), lineWidth: 1))
    }
}

private struct TalkRowV: View {
    let po: J
    @ObservedObject private var tr = Tr.shared
    var body: some View {
        let rd = po.o["ride"] as? [String: Any]
        // ★ 같이 타기는 날짜가 지나면 흐리게 두고 「마감」 을 붙인다
        let dim = Talk.rideDim(rd.map { J(o: $0) })
        let n = cmtCount(po), ln = likeN(po)
        let t0 = tr.row("community", po.id, "title", po.s("title"))
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                OChip(s: Talk.kindName(po.s("kind")))
                // 옛 .fname{14.5px; 700; #dfe8f2}
                Text(t0.isEmpty ? I18n.t("(제목 없음)") : t0).font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme)).lineLimit(2)
                if let rd {
                    if dim { OChip(s: I18n.t("마감")) }
                    else { OChip(s: I18n.tsub("{n}자리", ["n": max(1, Int(Pub.num(rd["n"]) ?? 1))]), kind: "good") }
                }
                if n > 0 { TNum(s: "\(n)") }
                if ln > 0 { TNum(s: "\(ln)", good: true) }
                if Talk.isHidden(po) { OChip(s: I18n.t("숨김"), kind: "notice") }
            }
            // ★ 8d — 글쓴이 이름을 누르면 그 사람의 프로필 (옛 앱 talkRow whoLink)
            HStack(spacing: 0) {
                // 옛 .fsub{12px; #8a97a8}
                WhoOf(x: po, size: 12, weight: .regular).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme))
                Text(talkMeta(po)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme)).lineLimit(1)
            }
        }
        .opacity(dim ? 0.5 : 1)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 11).contentShape(Rectangle())
    }
}

// 글쓴이 뒤에 붙는 배 · 해역 · 날짜 — 한 식에 다 넣으면 아이폰 컴파일러가 시간 안에 못 푼다
@MainActor private func talkMeta(_ po: J) -> String {
    var parts: [String] = []
    let bn = po.s("boatName") ?? ""
    if !bn.isEmpty { parts.append(bn) }
    let rg = Place.text(po)      // 옛 5.69 placeText
    if !rg.isEmpty { parts.append(rg) }
    parts.append(day10(po))
    return parts.map { " · " + $0 }.joined()
}

// ── 글 하나 (옛 앱 openTalk)
struct TalkOpenView: View {
    let po0: J
    let onClose: () -> Void
    let onEdit: (J) -> Void
    @ObservedObject private var st = Store.shared
    @ObservedObject private var hide = Hide.shared
    @ObservedObject private var news = News.shared
    @ObservedObject private var like = Like.shared
    @ObservedObject private var tr = Tr.shared
    @ObservedObject private var lists = Lists.shared
    @State private var po: J?
    @State private var cmts: [J]?
    @State private var comment = false
    @State private var report = false
    var body: some View {
        let p = po ?? po0
        let me = Me.uid()
        let mine = !me.isEmpty && p.s("by") == me
        let tv = tr.view("community", p.id)
        // ★ 옛 글은 댓글이 글 안에 배열로 들어 있다. 새 글은 글 밖의 방에 하나씩. 둘 다 읽어서 시간순으로 합친다
        let all = allCmts(p)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    // 옛 .postmeta{padding:10px 14px; #8a97a8; 12.5px; border-bottom #12283e}
                    HStack(spacing: 8) {
                        OChip(s: Talk.kindName(p.s("kind")))
                        if !Place.text(p).isEmpty { OChip(s: Place.text(p)) }
                        HStack(spacing: 0) {
                            WhoOf(x: p, size: 12.5, weight: .regular).foregroundStyle(OldColor.of(0x8A97A8, st.theme))
                            Text([p.s("boatName") ?? "", p.s("boatType") ?? ""].filter { !$0.isEmpty }.map { " · " + $0 }.joined() + " · " + day10(p))
                                .font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x8A97A8, st.theme))
                        }
                    }.padding(.vertical, 4)
                    Rectangle().fill(OldColor.of(0x12283E, st.theme)).frame(height: 1)
                    TrBar(coll: "community", id: p.id, src: (p.s("title") ?? "") + " " + (p.s("body") ?? ""),
                          cmt: all.map { $0.s("text") ?? "" }.joined(separator: " "))
                    if Talk.isHidden(p) { Text(I18n.t("신고가 누적되어 목록에서 숨겨진 글입니다.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.65 - 4).foregroundStyle(OldColor.of(0xE9A79E, st.theme))   /* 옛 .hwarn */ }
                    RideHeadV(po: p)
                    let blocks = Talk.objs(p.o["blocks"])
                    Blocks(blocks: tv != nil ? tr.blocks(blocks, tv?.s("body")) : blocks)
                    if p.s("kind") == "ride" {
                        (Text(Rich.safe(I18n.t("승선을 원하시면 아래 <b>댓글</b>로 알려 주세요. 모집자가 보고 결정합니다."))) + Text("\n" + Talk.rideLaw()))
                            .font(.bt(size: 13)).foregroundStyle(Sem.cur.muted).padding(.vertical, 8)
                    }
                    Button { Task { await likeUI() } } label: {
                        Text(Like.text("talk", p.id, Double(likeN(p)))).foregroundStyle(Like.on("talk", p.id) ? Sem.cur.green : Sem.cur.text)
                    }.buttonStyle(.mr).padding(.vertical, 12)
                    OldGHead(name: I18n.t("댓글"), n: all.count)
                    ForEach(all) { c in
                        let cm = !me.isEmpty && c.s("by") == me
                        // 옛 .cmt{padding:10px 14px; border-bottom #12283e} · .cmthead{12.5px 600; span #93AABD} · .cmtbody{#dfe8f2; 14px; 1.6; margin-top 4px}
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                WhoOf(x: c, size: 12.5, weight: .semibold)
                                Text(day10(c)).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x93AABD, st.theme))
                                Spacer()
                                if (cm || news.isAdmin("postDel")) && !st.locked {
                                    Button { Task { await delCmt(c) } } label: { Text(verbatim: "✕").font(.bt(size: 15)).foregroundStyle(OldColor.of(0x6B8298, st.theme)) }
                                }
                            }
                            Text(tr.cmt(tv, c.id, c.s("text"))).font(.bt(size: 14)).lineSpacing(14 * 0.6 - 4).foregroundStyle(OldColor.of(0xDFE8F2, st.theme))
                        }.padding(.vertical, 10)
                        Rectangle().fill(OldColor.of(0x12283E, st.theme)).frame(height: 1)
                    }
                    if !st.locked {
                        Button { Task { await writeCmt() } } label: { Text(I18n.t("댓글 쓰기")).frame(maxWidth: .infinity) }
                            .buttonStyle(MiniStyle(big: true))   /* 옛 .mrbtn.big */.padding(.vertical, 12)
                    }
                    Spacer().frame(height: 30)
                }.padding(.horizontal, 14)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button(action: onClose) { Image(systemName: "chevron.left") } }
                ToolbarItem(placement: .principal) { Text(tr.pick(tv, "title", p.s("title"))).fontWeight(.bold).lineLimit(1) }
                ToolbarItem(placement: .navigationBarTrailing) { actsView(p, mine, me) }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .modifier(LookRoot(theme: st.theme, size: st.size))
        // 글 밖의 방에 든 댓글을 받아 온다 (옛 앱 loadTalkCmts)
        .task { cmts = (try? await Cmt.list("community", po0.id)) ?? [] }
        // 남이 고친 것 · 내가 고친 것이 목록에 새로 들어오면 따라간다
        .onChange(of: lists.ver) { _ in if let x = Lists.rows("talk").first(where: { $0.id == po0.id }) { po = x } }
        .sheet(isPresented: $comment) {
            TalkCommentForm(onClose: { comment = false }) { c in
                comment = false
                addCmt(c)
            }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .sheet(isPresented: $report) {
            TalkReportForm(po: p, onClose: { report = false }) { patch in
                report = false
                Task { await sendReport(patch) }
            }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
    }

    private func allCmts(_ p: J) -> [J] {
        let old: [J] = p.arr("comments").compactMap { $0 as? [String: Any] }.map { J(o: $0).with(["old": true]) }
        let now: [J] = Hide.filterMuted(cmts ?? [])
        return (old + now).sorted { ($0.s("ts") ?? "") < ($1.s("ts") ?? "") }
    }
    // ★ 4.120 — 할 일은 머리줄에 모은다 (보기 전용이면 쓰는 일은 뺀다 — 옛 앱 actSet edit)
    private struct Act { let name: String; let warn: Bool; let run: () -> Void }
    private func actList(_ p: J, _ mine: Bool, _ me: String) -> [Act] {
        var acts: [Act] = []
        if mine && !st.locked {
            acts.append(Act(name: "수정", warn: false, run: { onEdit(p) }))
        }
        if Talk.canDel(p) && !st.locked {
            acts.append(Act(name: "삭제", warn: true, run: { Task { await delPost() } }))
        }
        if !st.locked {
            acts.append(Act(name: "댓글 쓰기", warn: false, run: { Task { await writeCmt() } }))
        }
        acts.append(Act(name: "신고", warn: false, run: { reportUI() }))
        let by = p.s("by") ?? ""
        if !by.isEmpty && !Talk.isGone(p) && by != me {
            let nm = p.s("byName") ?? ""
            acts.append(Act(name: "이 사람 차단", warn: false, run: { Hide.mutePersonUI(by, nm, after: { onClose() }) }))
        }
        return acts
    }
    @ViewBuilder private func actsView(_ p: J, _ mine: Bool, _ me: String) -> some View {
        let acts = actList(p, mine, me)
        if acts.count == 1 {
            Button(I18n.t(acts[0].name), role: acts[0].warn ? .destructive : nil, action: acts[0].run)
        } else if !acts.isEmpty {
            Menu {
                ForEach(acts.indices, id: \.self) { i in
                    Button(I18n.t(acts[i].name), role: acts[i].warn ? .destructive : nil, action: acts[i].run)
                }
            } label: { Image(systemName: "ellipsis") }
        }
    }
    private var cur: J { po ?? po0 }
    private func delPost() async {
        if !(await needEdit("커뮤니티 글을 삭제합니다.")) { return }
        if !Talk.canDel(cur) {
            Say.tell(I18n.t("이 글은 삭제할 수 없습니다"))
            return
        }
        if !(await Say.ask(I18n.t("이 글을 삭제할까요?\n\n되돌릴 수 없습니다."), ok: I18n.t("삭제"), warn: true)) { return }
        do {
            try await Talk.del(cur.id)
            Photos.drop(Photos.urlsOf(cur))          // 창고에 남은 사진도 함께 치운다
            onClose()
        } catch {
            Say.tell(I18n.t("삭제하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    private func writeCmt() async {
        if !(await needEdit("커뮤니티 글에 댓글을 씁니다.")) { return }
        if Me.needLogin("로그인해야 댓글을 쓸 수 있습니다") { return }
        if Bans.me != nil {
            Say.tell(Bans.notice())
            return
        }
        comment = true
    }
    private func addCmt(_ c: [String: Any]) {
        let id = cur.id
        let cj = J(o: c)
        cmts = (cmts ?? []) + [cj]
        po = cur.with(["cmtN": Int(Pub.num(cur.o["cmtN"]) ?? 0) + 1])
        tr.drop("community", id)        // 옮겨 둔 것에 이 댓글이 없다
        Task {
            do { try await Cmt.add("community", id, c) }
            catch {
                cmts = (cmts ?? []).filter { $0.id != cj.id }
                Say.tell(I18n.t("올리지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
            }
        }
    }
    private func delCmt(_ c: J) async {
        if !(await needEdit("댓글을 삭제합니다.")) { return }
        if !(await Say.ask(I18n.t("이 댓글을 삭제할까요?"), ok: I18n.t("삭제"), warn: true)) { return }
        let id = cur.id
        do {
            if (c.o["old"] as? Bool) == true {
                // 옛 글에 배열로 남아 있던 댓글은 배열에서 뺀다
                let next = cur.arr("comments").filter { Val.str(($0 as? [String: Any])?["id"]) != c.id }
                try await Talk.edit(id, ["comments": next])
                po = cur.with(["comments": next])
            } else {
                try await Cmt.del("community", id, c.id)
                cmts = (cmts ?? []).filter { $0.id != c.id }
                po = cur.with(["cmtN": max(0, Int(Pub.num(cur.o["cmtN"]) ?? 0) - 1)])
            }
            tr.drop("community", id)
        } catch {
            Say.tell(I18n.t("삭제하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    private func reportUI() {
        let m = Me.uid()
        if m.isEmpty {
            Say.tell(I18n.t("로그인해야 신고할 수 있습니다"))
            return
        }
        if (cur.o["reports"] as? [String: Any])?[m] != nil {
            Say.tell(I18n.t("이미 신고하신 글입니다"))
            return
        }
        report = true
    }
    private func sendReport(_ patch: [String: Any]) async {
        do {
            try await Talk.edit(cur.id, patch)
            let n = Int(Pub.num(patch["reportN"]) ?? 0)
            Say.tell((patch["hidden"] as? Bool) == true ? I18n.t("신고했습니다.\n\n신고가 누적되어 이 글은 목록에서 숨겨졌습니다.")
                     : I18n.tsub("신고했습니다. ({n}/{max})", ["n": n, "max": Talk.HIDE_AT]), kind: "good")
            onClose()
        } catch {
            Say.tell(I18n.t("신고하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    // 화면을 먼저 바꾼다. 인터넷을 기다리게 하면 안 눌린 줄 알고 또 누른다 (옛 앱 toggleLike)
    private func likeUI() async {
        if Me.needLogin("로그인해야 누를 수 있습니다") { return }
        let id = cur.id
        let was = Like.on("talk", id)
        let before = likeN(cur)
        po = cur.with(["likeN": max(0, before + (was ? -1 : 1))])
        Like.mark("talk", id, !was)
        do { try await Like.set("community", id, !was) }
        catch {
            po = cur.with(["likeN": before])
            Like.mark("talk", id, was)
            Say.tell(I18n.t("반영하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
}

// ★ 같이 타기 글 맨 위 요약 (옛 앱 rideHead) — 예정 항해에서 올린 글에만 붙는다
private struct RideHeadV: View {
    let po: J
    var body: some View {
        if let o = po.o["ride"] as? [String: Any] {
            let r = J(o: o)
            let dim = Talk.rideDim(r)
            let want = r.arr("want").map { Talk.rideName(Talk.RIDE_WANT, $0) }.filter { !$0.isEmpty }.joined(separator: " · ")
            let n = max(1, Int(Pub.num(r.o["n"]) ?? 1))
            VStack(alignment: .leading, spacing: 3) {
                Text(I18n.t(dim ? "마감된 모집입니다" : "같이 탈 사람을 구합니다")).fontWeight(.bold)
                Text(I18n.tsub("{d} 출항", ["d": r.s("date") ?? ""]) + " · " + I18n.tsub("{n}자리", ["n": n]) + " · " + Talk.rideName(Talk.RIDE_TRIP, r.o["trip"]))
                if !(r.s("from") ?? "").isEmpty || !(r.s("to") ?? "").isEmpty {
                    Text(((r.s("from") ?? "").isEmpty ? "—" : r.s("from")!) + " → " + ((r.s("to") ?? "").isEmpty ? "—" : r.s("to")!))
                }
                Text(I18n.t("모집 대상") + " — " + (want.isEmpty ? I18n.t("누구나") : want))
                Text(I18n.t("비용") + " — " + Talk.rideName(Talk.RIDE_COST, r.o["cost"]))
                Text((r.s("boatType") ?? "") + ((r.s("port") ?? "").isEmpty ? "" : " · " + r.s("port")!)).font(.bt(size: 13)).foregroundStyle(Sem.cur.muted)
                if !(r.s("until") ?? "").isEmpty && !dim {
                    Text(I18n.tsub("{d}까지 모집합니다", ["d": r.s("until") ?? ""])).font(.bt(size: 13)).foregroundStyle(Sem.cur.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Sem.cur.line, lineWidth: 1))
            .padding(.vertical, 8)
        }
    }
}

// openForm 의 pick 칸 — 누르면 그 자리에서 고른다
struct PickField: View {
    let label: String
    let opts: [GOpt]
    let cur: String
    let onPick: (String) -> Void
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(I18n.t(label)).font(.bt(size: 13)).foregroundStyle(Sem.cur.muted)
            Button { open = true } label: {
                HStack {
                    Text(opts.first { $0.v == cur }.map { $0.tr ? I18n.t($0.name) : $0.name } ?? cur).font(.bt(size: 16))
                    Spacer()
                    Text("▾").foregroundStyle(Sem.cur.muted)
                }.padding(12).overlay(RoundedRectangle(cornerRadius: 8).stroke(Sem.cur.line, lineWidth: 1)).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .sheet(isPresented: $open) {
            PickSheet(title: I18n.t(label), opts: opts, cur: cur) { v in
                open = false
                if let v { onPick(v) }
            }.modifier(LookRoot(theme: Store.shared.theme, size: Store.shared.size))
        }
    }
}

// ── 글쓰기 · 고치기 (옛 앱 writeTalk)
private struct TalkWriteView: View {
    let po: J?
    let onClose: () -> Void
    var onDeleted: () -> Void = {}
    let onSaved: (J) -> Void
    @ObservedObject private var st = Store.shared
    @StateObject private var doc: RichDoc
    @State private var kind: String
    @State private var pcc: String
    @State private var region: String
    @State private var title: String
    @State private var errTitle = ""
    @State private var errDoc = ""
    @State private var busy = false
    @State private var picking = false
    init(po: J?, onClose: @escaping () -> Void, onDeleted: @escaping () -> Void = {}, onSaved: @escaping (J) -> Void) {
        self.po = po
        self.onClose = onClose
        self.onDeleted = onDeleted
        self.onSaved = onSaved
        _doc = StateObject(wrappedValue: RichDoc(po.map { Talk.objs($0.o["blocks"]) } ?? []))
        _kind = State(initialValue: po?.s("kind") ?? "ask")
        // ★ 옛 5.69 — 나라 먼저, 그다음 그 나라 지역. 고친 글이면 그 글의 나라·지역 그대로
        let c0 = po.map { Place.cc($0) } ?? Place.defaultCc()
        _pcc = State(initialValue: c0)
        if let po {
            let r = po.s("region") ?? ""
            _region = State(initialValue: Place.regions(c0).contains(where: { $0.0 == r }) ? r : "")
        } else { _region = State(initialValue: Place.defaultRegion(c0, Store.shared.boat)) }
        _title = State(initialValue: po?.s("title") ?? "")
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // ★★★ 4.103 — 「올리면 누구나 본다」 를 올리기 전에 말한다
                    Text(I18n.t("올린 글은 누구나 볼 수 있습니다. 이름·연락처를 입력하시면 함께 공개됩니다. 올린 뒤에도 직접 삭제할 수 있습니다."))
                        .font(.bt(size: 13)).foregroundStyle(Sem.cur.muted)
                    PickField(label: "말머리", opts: Talk.KINDS.map { GOpt(v: $0.v, name: $0.name, sub: $0.sub) }, cur: kind) { kind = $0 }
                    // 옛 placeFields — 국가를 바꾸면 지역 목록이 그 나라 것으로 바뀐다. 지역이 없는 나라는 지역 칸을 감춘다
                    PickField(label: "국가", opts: Cc.options(st.cc).map { GOpt(v: $0.0, name: $0.1, tr: false) }, cur: pcc) { v in pcc = v; region = Place.defaultRegion(v, st.boat) }
                    if !Place.regions(pcc).isEmpty {
                        PickField(label: "지역", opts: Place.regions(pcc).map { GOpt(v: $0.0, name: $0.1, tr: false) }, cur: region) { region = $0 }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(I18n.t("제목")).font(.bt(size: 13)).foregroundStyle(Sem.cur.muted)
                        TextField(I18n.t("제목"), text: $title).font(.bt(size: 16)).textFieldStyle(.oldBox)
                        if !errTitle.isEmpty { Text(errTitle).font(.bt(size: 13)).foregroundStyle(Sem.cur.red) }
                    }
                    Text(I18n.t("내용")).font(.bt(size: 13)).foregroundStyle(Sem.cur.muted)
                    RichEdit(doc: doc, placeholder: I18n.t("내용을 입력해 주세요"), isError: !errDoc.isEmpty,
                             extra: st.boat != nil ? AnyView(Button(I18n.t("+ 내 배 정비 기록 추가")) { picking = true }.buttonStyle(.mr).font(.bt(size: 14))) : nil)
                    if !errDoc.isEmpty { Text(errDoc).font(.bt(size: 13)).foregroundStyle(Sem.cur.red) }
                    if busy { Text(I18n.t("사진 업로드 중…")).font(.bt(size: 13)).foregroundStyle(Sem.cur.muted) }
                    if let po, Talk.canDel(po) {
                        Button(I18n.t("글 삭제"), role: .destructive) { Task { await delPost(po) } }
                    }
                    Spacer().frame(height: 30)
                }.padding(.horizontal, 16)
            }
            .onChange(of: title) { _ in errTitle = "" }
            .navigationTitle(I18n.t(po != nil ? "글 수정" : "새 글"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t(po != nil ? "저장" : "올리기")) { ok() }.disabled(busy) }
            }
        }
        .modifier(LookRoot(theme: st.theme, size: st.size))
        .sheet(isPresented: $picking) {
            RecPickView(onClose: { picking = false }) { k, rid in
                picking = false
                take(k, rid)
            }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
    }
    private func ok() {
        if busy { return }
        let tt = title.trimmingCharacters(in: .whitespaces)
        if tt.isEmpty {
            errTitle = I18n.t("제목을 넣어 주세요")
            return
        }
        let blocks = doc.blocks()
        if blocks.isEmpty {
            errDoc = I18n.t("내용을 입력해 주세요")
            return
        }
        errDoc = ""
        // 올리는 글은 거른다 (옛 앱 openForm filter)
        if !Pub.badOk([tt, Txt.blocksText(blocks)]) { return }
        let (cc2, rg) = Place.clean(pcc, region)
        PStore.set("bt_talkcc", cc2); Talk.setLastRegion(rg)
        busy = true
        let k = kind, boat = st.boat
        Task {
            // ★ 사진을 창고로 보내고 주소만 남긴다. 글 안의 사진 자리와 사진 목록이 같은 것을 가리켜야 한다
            let sto = await Photos.store(blocks.filter { $0.s("t") == "photo" }.compactMap { $0.s("v") })
            if !sto.ok { Say.tell(Photos.shortMsg(sto.dropped, "한 글")) }
            let b2 = sto.fix(blocks)
            do {
                if let po {
                    let patch: [String: Any] = ["kind": k, "cc": cc2, "region": rg, "title": tt, "blocks": b2.map { $0.o },
                                                "photos": sto.photos, "thumbs": sto.thumbs, "body": Txt.blocksText(b2),
                                                "kw": Kw.of(tt, po.s("byName") ?? Me.name()), "edited": ISO8601DateFormatter.ms.string(from: Date())]
                    try await Talk.edit(po.id, patch)
                    onSaved(po.with(patch))
                } else {
                    var nb = Talk.body(k, cc2, rg, tt, b2, boat)
                    nb["photos"] = sto.photos
                    nb["thumbs"] = sto.thumbs
                    try await Talk.add(nb)
                    onSaved(J(o: nb))
                }
            } catch {
                // 쓴 글을 날리지 않는다 (옛 앱 formReopen) — 창은 그대로 둔다
                Say.tell(I18n.t("올리지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
            }
            busy = false
        }
    }
    private func delPost(_ po: J) async {
        if !(await needEdit("커뮤니티 글을 삭제합니다.")) { return }
        if !(await Say.ask(I18n.t("이 글을 삭제할까요?\n\n되돌릴 수 없습니다."), ok: I18n.t("삭제"), warn: true)) { return }
        do {
            try await Talk.del(po.id)
            Photos.drop(Photos.urlsOf(po))
            onDeleted()
        } catch {
            Say.tell(I18n.t("삭제하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    private func take(_ k: String, _ rid: String) {
        let d = doc
        Task { @MainActor in
            let blocks = await TalkRec.blocks(k, rid)
            if blocks.isEmpty {
                Say.tell(I18n.t("그 기록을 찾지 못했습니다"), kind: "bad")
                return
            }
            // 사진까지 들어가므로 용량을 먼저 본다
            let bud = Photos.budget(blocks.filter { $0.s("t") == "photo" }.compactMap { $0.s("v") })
            if !bud.ok {
                Say.tell(I18n.tsub("사진이 너무 많아 {n}장은 추가하지 못했습니다.", ["n": bud.dropped]) + "\n\n" + I18n.t("글을 올린 뒤 따로 올려 주세요."), big: true)
            }
            d.insert(blocks)      // 편집기 안 커서 자리에 넣는다
        }
    }
}

// ── 내 배 정비·수리 기록을 글에 붙인다 (옛 앱 talkPickRecord · recPickTake) — 내 배 것만
private struct RecPickView: View {
    let onClose: () -> Void
    let onTake: (String, String) -> Void
    @ObservedObject private var hub = GearHub.shared
    private struct R: Identifiable { let k: String; let rid: String; let name: String; let sub: String; var id: String { k + ":" + rid } }
    private var rows: [R] {
        var out: [R] = []
        for m in hub.db.maint {
            let last = m.s("lastDate") ?? ""
            if last.isEmpty { continue }          // 한 번도 안 한 것은 쓸 이야기가 없다
            let nm = m.s("name") ?? ""
            out.append(R(k: "maint", rid: m.id, name: nm.isEmpty ? I18n.t("(이름 없음)") : nm,
                         sub: I18n.tsub("정기점검 · 마지막 {date}", ["date": last]) + ((m.s("grp") ?? "").isEmpty ? "" : " · " + I18n.t(m.s("grp")!))
                         + (m.o["pin"] is [String: Any] ? " · " + I18n.t("도면 위치") : "")
                         + (m.arr("photos").isEmpty ? "" : " · " + I18n.tsub("사진 {n}", ["n": m.arr("photos").count]))))
        }
        for r in hub.db.repair {
            let tt = r.s("title") ?? ""
            out.append(R(k: "repair", rid: r.id, name: tt.isEmpty ? I18n.t("(제목 없음)") : tt,
                         sub: I18n.t("수리") + " · " + I18n.t(REP_LABEL[r.s("status") ?? ""] ?? "") + ((r.s("doneDate") ?? "").isEmpty ? "" : " · " + r.s("doneDate")!)
                         + (r.o["pin"] is [String: Any] ? " · " + I18n.t("도면 위치") : "")
                         + (r.arr("photos").isEmpty ? "" : " · " + I18n.tsub("사진 {n}", ["n": r.arr("photos").count]))))
        }
        return out
    }
    var body: some View {
        NavigationStack {
            List(rows) { x in
                // 하나를 눌러서 곧바로 넣는다. 고르고 또 「넣기」 를 누르게 할 이유가 없다
                Button { onTake(x.k, x.rid) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(x.name).fontWeight(.bold)
                        Text(x.sub).font(.bt(size: 13)).foregroundStyle(Sem.cur.muted)
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            .navigationTitle(I18n.t("+ 내 배 정비 기록 추가"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) } }
        }
        .task {
            if rows.isEmpty {
                Say.tell(I18n.t("추가할 정비·수리 기록이 없습니다.\n\n정기점검을 완료 처리하거나 수리 항목을 추가하면 여기에 표시됩니다."), big: true)
                onClose()
            }
        }
    }
}

// ★ 기록 하나를 글에 넣을 덩어리로 (옛 앱 talkRecordBlocks · talkRecordText · boatLine · loaText · pinShot)
@MainActor
enum TalkRec {
    static func blocks(_ kind: String, _ id: String) async -> [J] {
        let list = kind == "maint" ? GearHub.shared.db.maint : GearHub.shared.db.repair
        guard let it = list.first(where: { $0.id == id }) else { return [] }
        var out: [J] = [J(o: ["t": "text", "v": text(kind, it, Store.shared.boat)])]
        if let pin = it.o["pin"] as? [String: Any], let shot = await pinShot(J(o: pin)) { out.append(J(o: ["t": "photo", "v": shot])) }
        for u in Photos.strs(it.o["photos"]) where !u.isEmpty { out.append(J(o: ["t": "photo", "v": u])) }
        return out
    }
    private static func numU(_ n: Double, _ u: String) -> String { Logic.n1(n) + ((I18n.lang() == "ru" || I18n.lang() == "en") ? " " : "") + u }
    // 해(年) 같은 숫자 칸은 숫자로도 글자로도 들어 있다. 2015.0 처럼 나오지 않게 한다
    private static func strOf(_ v: Any?) -> String {
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return Oth.jsNum(n.doubleValue) }
        return ""
    }
    // 미터 → 피트. 배 크기는 요트 하는 사람들 사이에서 피트로 말한다 (옛 앱 mToFt · loaText)
    private static func loaText(_ m: String) -> String {
        guard let v = Double(m), v > 0 else { return "" }
        let ft = (v * 3.28084 * 10).rounded() / 10
        return Oth.nU(Oth.jsNum(ft), "ft") + " (" + Oth.nU(Oth.jsNum(v), "m") + ")"
    }
    // ★ 글에 붙일 「어떤 배인가」 한 줄 (옛 앱 boatLine)
    private static func boatLine(_ b: J?) -> String {
        guard let b else { return "" }
        let sp = b.o["spec"] as? [String: Any]
        let yr = strOf(b.o["year"])
        let bits = [b.s("maker") ?? "", b.s("model") ?? "",
                    Pub.truthy(b.o["year"]) ? I18n.tsub("{y}년", ["y": yr]) : "",
                    Store.BOAT_TYPES.first { $0.0 == (b.s("type") ?? "") }.map { I18n.t($0.1) } ?? "",
                    loaText(strOf(b.o["loa"]))].filter { !$0.isEmpty }
        var out: [String] = []
        if !bits.isEmpty { out.append(I18n.t("배") + ": " + bits.joined(separator: " · ")) }
        if let e = sp?["engine"] as? String, !e.isEmpty { out.append(I18n.t("엔진") + ": " + e) }
        return out.joined(separator: "\n")
    }
    // 기록 하나를 사람이 읽을 글로 (옛 앱 talkRecordText)
    static func text(_ kind: String, _ it: J, _ boat: J?) -> String {
        var l: [String] = []
        let bl = boatLine(boat)
        if kind == "maint" {
            l.append(I18n.t("[정비 기록]") + " " + (it.s("name") ?? ""))
            if !bl.isEmpty { l.append(bl) }
            if let g = it.s("grp"), !g.isEmpty { l.append(I18n.t("계통") + ": " + I18n.t(g)) }
            let months = Logic.pf(it, "months") ?? 0
            let hrs = Logic.pf(it, "hrs") ?? 0
            let u = (it.s("unit") ?? "").isEmpty ? "m" : it.s("unit")!
            l.append(I18n.t("주기") + ": " + [Logic.mHasMonths(it) ? numU(months, I18n.t(UNIT_LABEL[u] ?? "")) : "",
                                              hrs > 0 ? I18n.tsub("엔진 {n}시간", ["n": Logic.n1(hrs)]) : ""].filter { !$0.isEmpty }.joined(separator: " · "))
            l.append(I18n.t("마지막") + ": " + ((it.s("lastDate") ?? "").isEmpty ? "—" : it.s("lastDate")!))
            let hist = it.arr("history").compactMap { ($0 as? [String: Any])?["date"] as? String }
            if !hist.isEmpty {
                l.append(I18n.t("이력") + ": " + hist.suffix(5).joined(separator: ", ") + " " + I18n.tsub("(총 {n}회)", ["n": it.arr("history").count]))
            }
        } else {
            l.append(I18n.t("[수리 기록]") + " " + (it.s("title") ?? ""))
            if !bl.isEmpty { l.append(bl) }
            if let g = it.s("grp"), !g.isEmpty { l.append(I18n.t("계통") + ": " + I18n.t(g)) }
            l.append(I18n.t("상태") + ": " + I18n.t(REP_LABEL[it.s("status") ?? ""] ?? ""))
            let dd = it.s("doneDate") ?? ""
            l.append(I18n.t("발견") + ": " + ((it.s("created") ?? "").isEmpty ? "—" : it.s("created")!) + (dd.isEmpty ? "" : " · " + I18n.t("완료") + ": " + dd))
        }
        if let pin = it.o["pin"] as? [String: Any] {
            l.append(I18n.t("도면 위치") + ": " + (Val.str(pin["map"]) == "side" ? I18n.t("측면도") : I18n.t("평면도")) + " " + I18n.t("(아래 그림)"))
        }
        if !it.arr("photos").isEmpty { l.append(I18n.tsub("사진 {n}장", ["n": it.arr("photos").count])) }
        if let n = it.s("note"), !n.isEmpty {
            l.append("")
            l.append(n)
        }
        return l.joined(separator: "\n")
    }
    // 도면 그림 위에 핀을 찍어 한 장으로 만든다 (옛 앱 pinShot) — 작은 사본(small)을 먼저 쓴다
    static func pinShot(_ pin: J) async -> String? {
        let key = pin.s("map") == "side" ? "side" : "plan"
        let dg = RecList()
        dg.watch(Store.shared.boat?.id, "dgimgs")
        guard let rec = dg.rows.first(where: { $0.id == key }) else { return nil }
        var src: CGImage? = nil
        if let small = rec.s("small"), small.hasPrefix("data:"),
           let d = Data(base64Encoded: String(small.split(separator: ",", maxSplits: 1).last ?? "")) {
            src = UIImage(data: d)?.cgImage
        } else if case .bmp(let img, _, _, _)? = await PicLoad.plan(rec) {
            src = img
        }
        // 그림(svg)으로 된 도면은 여기서 바로 못 그린다 — 그때는 핀 그림을 빼고 글만 넣는다
        guard let src, src.width > 0 else { return nil }
        let w = CGFloat(min(900, src.width))
        let h = (w * CGFloat(src.height) / CGFloat(src.width)).rounded()
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let x = w * CGFloat(pin.n("x") ?? 0) / 100, y = h * CGFloat(pin.n("y") ?? 0) / 100
        let r = CGFloat(max(9, Int((w / 60).rounded())))
        let img = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: fmt).image { c in
            UIColor(red: 0x0B / 255, green: 0x1A / 255, blue: 0x29 / 255, alpha: 1).setFill()
            c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            UIImage(cgImage: src).draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            // 바깥 흰 테두리 + 안쪽 주황. 어떤 도면 위에서도 눈에 띈다
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: x - r - 3, y: y - r - 3, width: (r + 3) * 2, height: (r + 3) * 2)).fill()
            UIColor(red: 1, green: 0x5A / 255, blue: 0x3C / 255, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
        }
        guard let jp = img.jpegData(compressionQuality: 0.8) else { return nil }
        return "data:image/jpeg;base64," + jp.base64EncodedString()
    }
}

// ── 댓글 쓰기 (옛 앱 writeTalkComment)
private struct TalkCommentForm: View {
    let onClose: () -> Void
    let onOk: ([String: Any]) -> Void
    @State private var text = ""
    @State private var err = ""
    var body: some View {
        NavigationStack {
            Form {
                Section(I18n.t("내용")) {
                    TextField(I18n.t("댓글을 입력해 주세요"), text: $text, axis: .vertical).lineLimit(4...10).font(.bt(size: 16))
                    if !err.isEmpty { Text(err).foregroundStyle(Sem.cur.red) }
                }
            }
            .scrollContentBackground(.hidden)      // 옛 판 바탕(#071522)이 보이게
            .onChange(of: text) { _ in err = "" }
            .navigationTitle(I18n.t("댓글"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("올리기")) { ok() } }
            }
        }
    }
    private func ok() {
        let v = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if v.isEmpty {
            err = I18n.t("내용을 입력해 주세요")
            return
        }
        if !Pub.badOk([v]) { return }
        onOk(["id": Store.newId(), "by": Me.uid(), "byName": Me.name(), "text": text, "ts": ISO8601DateFormatter.ms.string(from: Date())])
    }
}

// ── 글 신고 (옛 앱 reportTalk) — 한 사람이 두 번 세지 않는다. 쌓이면 스스로 내려간다
private struct TalkReportForm: View {
    let po: J
    let onClose: () -> Void
    let onOk: ([String: Any]) -> Void
    @State private var why = "spam"
    @State private var memo = ""
    var body: some View {
        NavigationStack {
            Form {
                Text(I18n.t("신고 사유를 선택해 주세요")).foregroundStyle(Sem.cur.muted)
                Section(I18n.t("사유")) {
                    ForEach(Report.REASONS, id: \.v) { r in
                        Button { why = r.v } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(I18n.t(r.name)).fontWeight(.bold)
                                    Text(I18n.t(r.sub)).font(.caption).foregroundStyle(Sem.cur.muted)
                                }
                                Spacer()
                                if why == r.v { Image(systemName: "checkmark") }
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
                Section(I18n.t("추가 내용")) {
                    TextField(I18n.t("없으면 비워 두세요"), text: $memo, axis: .vertical).lineLimit(3...8).font(.bt(size: 16))
                }
            }
            .scrollContentBackground(.hidden)      // 옛 판 바탕(#071522)이 보이게
            .navigationTitle(I18n.t("글 신고"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("신고")) { ok() } }
            }
        }
    }
    private func ok() {
        var next = (po.o["reports"] as? [String: Any]) ?? [:]
        next[Me.uid()] = why.isEmpty ? "etc" : why
        let n = next.count
        onOk(["reports": next, "reportN": n, "hidden": n >= Talk.HIDE_AT])
    }
}
