import Foundation
import SwiftUI
import PhotosUI

/*
 * ★ 커뮤니티 › 중고 장터 — 옛 앱 renderMarket · marketRowsHtml · marketFilter · marketFind · marketForList · setMarketCat ·
 *   marketNotice · marketSafety · openItem · writeItem · itemForm · itemSet · itemPhoto · itemSave · setItemState · delItem · reportItem
 *   그대로 (index.html 39686~40110). 안드로이드 MarketUi.kt 와 같다.
 *   ★ 로그인 없이도 읽는다(4.20). 보기 전용(잠금)이면 쓰는 단추는 안 보인다 (옛 앱 .edt).
 */

@MainActor private func mLikeN(_ m: J) -> Int { Int(Pub.num(m.o["likeN"]) ?? 0) }
@MainActor private func mDay10(_ m: J?) -> String { String((m?.s("ts") ?? "").prefix(10)) }
// 목록에 보일 작은 사진. 없으면 원본을 쓴다 (옛 앱 thumbOf — 옛 글은 썸네일이 없다)
@MainActor private func thumbOf(_ o: J, _ i: Int = 0) -> String {
    let th = Photos.strs(o.o["thumbs"]), ph = Photos.strs(o.o["photos"])
    if i < th.count && !th[i].isEmpty { return th[i] }
    return i < ph.count ? ph[i] : ""
}
private struct MOpen: Identifiable { let id = UUID(); let m: J }
private struct MEdit: Identifiable { let id = UUID(); let m: J? }
private struct MPv: Identifiable { let id: Int }

// ★ 법으로 정해진 고지. 목록에도, 물건 하나하나에도 보인다 (옛 앱 marketNotice)
private struct MarketNotice: View {
    var body: some View {
        // 옛 marketNotice — .mrnone 왼쪽(12.5 · #7C93A8 · 줄 1.7) · 위 선 #12283e · margin-top 10
        let lk = Store.shared.theme
        VStack(alignment: .leading, spacing: 0) {
            Text(I18n.t("뱃일은 거래의 당사자가 아닙니다.")).font(.bt(size: 12.5, weight: .bold)).foregroundStyle(OldColor.of(0x7C93A8, lk))
            Text(I18n.t("뱃일은 장터 공간만 제공하는 중개자이며, 물건과 거래에 관한 책임은 판매자와 구매자에게 있습니다. 물건 정보와 거래 조건은 반드시 직접 확인해 주세요."))
                .font(.bt(size: 12.5)).lineSpacing(4).foregroundStyle(OldColor.of(0x7C93A8, lk))
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.top, 8)
        .overlay(alignment: .top) { Rectangle().fill(OldColor.of(0x12283E, lk)).frame(height: 1) }
        .padding(.top, 10).padding(.bottom, 10)
    }
}
// ★ 선입금이 사기의 거의 전부다. 물건 화면에 늘 붙인다 (옛 앱 marketSafety)
private struct MarketSafety: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(I18n.t("거래 전에 꼭 확인하세요")).fontWeight(.bold).foregroundStyle(Sem.cur.amber)
            Text(Rich.safe(I18n.t("· 물건을 보기 전에 <b>선입금하지 마세요</b>. 계약금도 마찬가지입니다."))).font(.bt(size: 14))
            Text(Rich.safe(I18n.t("· 배·엔진은 직접 가서 <b>시운전</b>까지 보고 판단하세요."))).font(.bt(size: 14))
            Text(I18n.t("· 배는 등록·저당·압류가 남아 있을 수 있습니다. 서류를 확인하세요.")).font(.bt(size: 14))
            Text(I18n.t("· 시세보다 크게 싸면 한 번 더 의심하세요.")).font(.bt(size: 14))
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Sem.cur.amber, lineWidth: 1))
        .padding(.vertical, 10)
    }
}

// ── 목록 (옛 앱 renderMarket · marketRowsHtml)
struct MarketView: View {
    @ObservedObject private var feat = Feat.shared
    @ObservedObject private var news = News.shared
    @ObservedObject private var lists = Lists.shared
    @ObservedObject private var hide = Hide.shared
    @ObservedObject private var st = Store.shared
    @ObservedObject private var tr = Tr.shared
    @State private var cat = ""
    @State private var mcc = ""      // ★ 옛 5.69 marketCc · marketRegion — 나라 → 지역 거르기
    @State private var mrg = ""
    @State private var q = ""
    @State private var found: [J]?
    @State private var finding = false
    @State private var err = ""
    @State private var open: MOpen?
    @State private var write: MEdit?
    var body: some View {
        Group {
            if !Feat.on("market") {
                VStack(alignment: .leading, spacing: 12) {
                    Text(Feat.closedTitle("market")).fontWeight(.bold)
                    Text(Feat.closedBody()).foregroundStyle(Sem.cur.muted)
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView { LazyVStack(alignment: .leading, spacing: 0) { listRows } }
                    // 옛 body.hasfab — 「+」 가 맨 아래 줄을 가리지 않게
                    .safeAreaInset(edge: .bottom) { Color.clear.frame(height: st.locked ? 0 : 88) }
            }
        }
        // 옛 앱 fabActs: comSub === 'market' → [['+ 내 물건 팔기', 'writeItem()']] (보기 전용이면 없다)
        .fabActs(!st.locked && Feat.on("market") ? [FabAct(label: "+ 내 물건 팔기") { Task { await newItem() } }] : [])
        .task {
            await feat.load()
            if Feat.on("market") { Market.firstNotice() }      // 처음 들어올 때 한 번은 눈으로 읽게 한다
            await news.loadAdmin()
            await Bans.loadMine()
        }
        .task(id: "\(lists.ver)|\(feat.off.count)") { await load() }
        // ── 장터 찾기 (정박지와 같은 길. 장터는 관 자료가 없어 서버가 전부다 — 옛 앱 marketFilter · marketFind)
        .task(id: q) { await findNow() }
        .fullScreenCover(item: $open) { o in
            MarketOpenView(m0: o.m, onClose: { open = nil }, onEdit: { m in
                Task { @MainActor in await newItem(m) }
            })
        }
        .fullScreenCover(item: $write) { w in
            MarketWriteView(m: w.m, onClose: { write = nil }) { saved in
                write = nil
                open = MOpen(m: saved)
            }
        }
    }
    private func load() async {
        if !Feat.on("market") || Lists.fresh("market") { return }
        err = ""
        do {
            let r = try await Market.list(false)
            Lists.set("market", r.rows, r.done)
        } catch {
            err = I18n.tsub("불러오지 못했습니다: {why}", ["why": error.localizedDescription])
        }
    }
    private func findNow() async {
        found = nil
        let qq = q.trimmingCharacters(in: .whitespaces)
        if qq.isEmpty {
            finding = false
            return
        }
        try? await Task.sleep(nanoseconds: 350_000_000)
        if Task.isCancelled { return }
        finding = true
        let r = (try? await Market.find(Kw.query(qq), 60)) ?? []
        if Task.isCancelled { return }
        found = r.filter { Kw.hit($0, qq) }
        finding = false
    }
    // 받아 둔 것 + 서버에서 찾은 것 (옛 앱 marketForList)
    private func rowsNow() -> [J] {
        let list = Hide.filterMuted(Lists.rows("market"))
        let f = found ?? []
        let have = Set(list.map { $0.id })
        let all = f.isEmpty ? list : list + f.filter { !have.contains($0.id) }
        let canMod = news.admin != nil && news.isAdmin("postDel")
        return all.filter { !Market.isHidden($0) || canMod }
            .filter { cat.isEmpty || $0.s("cat") == cat }
            .filter { Place.match($0, mcc, mrg) }
            .filter { Market.match($0, q) }
            // 판 물건은 뒤로 보낸다. 아직 살 수 있는 것이 먼저다
            .sorted { a, b in
                let da = a.s("state") == "done" ? 1 : 0, db = b.s("state") == "done" ? 1 : 0
                if da != db { return da < db }
                return (a.s("ts") ?? "") > (b.s("ts") ?? "")
            }
    }
    @ViewBuilder private var listRows: some View {
        let got = Lists.fresh("market") || !Lists.rows("market").isEmpty
        let rows = rowsNow()
        Chips(list: [("", "전체")] + Market.CATS.map { ($0.v, $0.name) }, sel: cat) { cat = $0 }
        // ★ 옛 5.69 placeBar — 나라 띠 → (나라를 고르면) 그 나라 지역 띠. 글이 있는 나라·지역만
        let allRows = Hide.filterMuted(Lists.rows("market"))
        let pcs = Place.ccsIn(allRows)
        if !pcs.isEmpty { Chips(list: [("", "전체")] + pcs.map { ($0, Cc.name($0)) }, sel: mcc) { mcc = $0; mrg = "" } }
        let prs = mcc.isEmpty ? [] : Place.regionsIn(allRows, mcc)
        if !prs.isEmpty { Chips(list: [("", "전 지역")] + prs, sel: mrg) { mrg = $0 } }
        // 옛 앱 .qbox — 어두운 테마에서 .roundedBorder 는 검은 상자가 된다
        SearchBox(ph: I18n.t("물건 이름 · 내용으로 찾기"), q: $q).padding(.horizontal, 14).padding(.vertical, 8)
        // ★ 옛 앱 장터에는 머리줄 단추가 없다 — 떠 있는 「+ 내 물건 팔기」 하나 (아래 .fabActs)
        // ★ 4.79 — 목록도 옮긴다. 물건 이름이 남의 말이면 고를 수가 없다
        Color.clear.frame(height: 0).task(id: rows.prefix(15).map { $0.id }.joined(separator: ",")) {
            Tr.shared.listAuto("market", rows) { m in (m.s("title") ?? "") + " " + (m.s("text") ?? "") }
        }
        if !q.trimmingCharacters(in: .whitespaces).isEmpty && finding { ONone(s: I18n.t("서버에서도 검색하는 중…")) }
        if !err.isEmpty && !got { ONone(s: err) }
        else if !got { ONone(s: I18n.t("불러오는 중…")) }
        else if rows.isEmpty {
            if !q.isEmpty { if !finding { ONone(s: I18n.t("검색된 물건이 없습니다. 물건 이름과 올린 사람으로 검색합니다.")) } }
            else { ONone(s: I18n.t("아직 올라온 물건이 없습니다.")) }
        } else {
            ForEach(rows) { m in
                Button { open = MOpen(m: m) } label: { MarketRowV(m: m) }.buttonStyle(.plain)
                Divider()
            }
        }
        if got { ListFootV(k: "market") { Task { await Market.more() } } }
        MarketNotice()
    }
    private func newItem(_ m: J? = nil) async {
        if !(await needEdit("장터에 물건을 올리거나 수정합니다.")) { return }
        if Me.uid().isEmpty {
            Say.tell(I18n.t("로그인해야 올릴 수 있습니다"))
            return
        }
        if Bans.me != nil {
            Say.tell(Bans.notice())
            return
        }
        // 옛 writeItem(id) — 고치는 것이면 작성자 · 운영자만 (같은 문을 쓴다: 보기 전용 → 로그인 → 차단 → 권한)
        if let m {
            if !Market.canEdit(m) { Say.tell(I18n.t("작성자와 운영자만 수정할 수 있습니다")); return }
            open = nil
        }
        write = MEdit(m: m)
    }
}

// 물건 한 줄 (옛 앱 marketRowsHtml 의 .fleet)
private struct MarketRowV: View {
    let m: J
    @ObservedObject private var tr = Tr.shared
    var body: some View {
        // ★ 56픽셀 자리에 원본을 내려받지 않는다
        let tsrc = thumbOf(m, 0)
        let stt = m.s("state") ?? ""
        let t0 = tr.row("market", m.id, "title", m.s("title"))
        let ptx = Place.text(m)
        let pl: String = ptx.isEmpty ? "" : " · " + ptx
        let sub: String = " · " + Market.catName(m.s("cat")) + pl + " · " + mDay10(m)
        // 옛 .fleet{padding:11px 12px; gap 8} · .fname{14.5px; 700; #dfe8f2} · .fsub{12px; #8a97a8} · 값은 굵게 #dfe8f2
        let look = Store.shared.theme
        return HStack(spacing: 8) {
            if !tsrc.isEmpty { PhotoImg(src: tsrc, want: 160).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 8)) }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if Market.isHidden(m) { OChip(s: I18n.t("숨김"), kind: "notice") }
                    if !stt.isEmpty && stt != "sale" { OChip(s: Market.stateName(stt), kind: stt == "done" ? "late" : "notice") }
                    Text(t0.isEmpty ? I18n.t("제목 없음") : t0).font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, look)).lineLimit(2)
                }
                (Text(Market.priceText(m).isEmpty ? I18n.t("가격 미정") : Market.priceText(m)).fontWeight(.bold).foregroundColor(OldColor.of(0xDFE8F2, look))
                 + Text(sub))
                    .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, look))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 11).contentShape(Rectangle())
    }
}

// 이름표 + 값 한 줄 (옛 앱 .mrrow · .mrlbl)
private struct MRow<V: View>: View {
    let label: String
    @ViewBuilder let value: () -> V
    var body: some View {
        // 옛 #mrPanel .mrrow 카드 — .mrlbl · b.mrv(15 · 450 · var(--th))
        MrRowV(label: label, look: Store.shared.theme) {
            value().foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme))
            Spacer(minLength: 0)
        } under: { EmptyView() }
    }
}

// ── 물건 하나 (옛 앱 openItem)
private struct MarketOpenView: View {
    let m0: J
    let onClose: () -> Void
    let onEdit: (J) -> Void
    @ObservedObject private var st = Store.shared
    @ObservedObject private var news = News.shared
    @ObservedObject private var like = Like.shared
    @ObservedObject private var tr = Tr.shared
    @ObservedObject private var lists = Lists.shared
    @State private var m: J?
    @State private var report = false
    @State private var pv: MPv?
    var body: some View {
        let x = m ?? m0
        let mine = Market.canEdit(x)
        let tv = tr.view("market", x.id)
        let photos = Photos.strs(x.o["photos"])
        let stt = x.s("state") ?? ""
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if !stt.isEmpty && stt != "sale" { OChip(s: Market.stateName(stt), kind: stt == "done" ? "late" : "notice") }
                        OChip(s: Market.catName(x.s("cat")))
                        if !Place.text(x).isEmpty { OChip(s: Place.text(x)) }      // 옛 5.69 placeText
                        // 옛 .postmeta{padding:10px 14px; #8a97a8; 12.5px; border-bottom #12283e}
                        Text((x.s("byName") ?? "") + " · " + mDay10(x)).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x8A97A8, st.theme))
                        Spacer(minLength: 0)
                        if mine && !st.locked { Button(I18n.t("수정")) { onEdit(x) }.buttonStyle(.mr) }
                    }.padding(.vertical, 10)
                    Rectangle().fill(OldColor.of(0x12283E, st.theme)).frame(height: 1)
                    TrBar(coll: "market", id: x.id, src: (x.s("title") ?? "") + " " + (x.s("note") ?? ""))
                    if Market.isHidden(x) { Text(I18n.t("신고가 누적되어 목록에서 숨겨진 글입니다.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.65 - 4).foregroundStyle(OldColor.of(0xE9A79E, st.theme))   /* 옛 .hwarn */ }
                    MRow(label: I18n.t("가격")) {
                        Text(Market.priceText(x).isEmpty ? I18n.t("가격 미정") : Market.priceText(x)).font(.bt(size: 18))   // 옛 b.mrv font-size 18
                    }
                    if let v = x.s("year"), !v.isEmpty { MRow(label: I18n.t("연식")) { Text(v).font(.bt(size: 15)) } }
                    if let v = x.s("hours"), !v.isEmpty {
                        MRow(label: I18n.t("사용 시간")) { Text(v + ((I18n.lang() == "ru" || I18n.lang() == "en") ? " " : "") + I18n.t("시간")).font(.bt(size: 15)) }
                    }
                    if let v = x.s("place"), !v.isEmpty { MRow(label: I18n.t("위치")) { Text(v).font(.bt(size: 15)) } }
                    if let v = x.s("contact"), !v.isEmpty { MRow(label: I18n.t("연락")) { Text(v).font(.bt(size: 15)) } }
                    ForEach(Array(photos.enumerated()), id: \.offset) { it in
                        PhotoImg(src: it.element, want: 1600, crop: false).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 8))
                            .padding(.vertical, 6).onTapGesture { pv = MPv(id: it.offset) }
                    }
                    if let note = x.s("note"), !note.isEmpty {
                        // 옛 .ghead(마지막 규칙) — 위 30 · 밑 8 · 밑줄 var(--bd2) · b{11.5 700 #8FA6BA .04em}
                        Text(I18n.t("설명")).font(.bt(size: 11.5, weight: .bold)).tracking(0.46).foregroundStyle(OldColor.of(0x8FA6BA, st.theme))
                            .padding(.horizontal, 2).padding(.top, 30).padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading)
                            .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x132433, st.theme)).frame(height: 1) }.padding(.bottom, 2)
                        Text(tr.pick(tv, "note", note)).font(.bt(size: 15))
                    }
                    if mine && !st.locked {
                        // 옛 .mrrow(사이 6 · padding 10 12) — .mrlbl 상태 · .tchip
                        HStack(spacing: 6) {
                            Text(I18n.t("상태")).font(.bt(size: 10.5, weight: .semibold)).kerning(1.26).foregroundStyle(OldColor.of(0x8398AC, st.theme)).frame(width: 58, alignment: .leading)
                            let cur = stt.isEmpty ? "sale" : stt
                            ForEach(Market.STATES, id: \.v) { s2 in
                                Button(I18n.t(s2.name)) { Task { await setState(s2.v) } }
                                    .buttonStyle(OldTab(on: cur == s2.v, look: Store.shared.theme))
                            }
                        }.padding(.vertical, 10)
                    }
                    MarketSafety()
                    Button { Task { await likeUI() } } label: {
                        Text(Like.text("market", x.id, Double(mLikeN(x)))).foregroundStyle(Like.on("market", x.id) ? Sem.cur.green : Sem.cur.text)
                    }.buttonStyle(.mr).padding(.vertical, 12)
                    MarketNotice()
                    Spacer().frame(height: 30)
                }.padding(.horizontal, 14)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button(action: onClose) { Image(systemName: "chevron.left") } }
                ToolbarItem(placement: .principal) { Text(tr.pick(tv, "title", x.s("title"))).fontWeight(.bold).lineLimit(1) }
                // ★ 4.122 — 신고·지우기는 [⋯] 안으로 (보기 전용이면 지우기는 뺀다 — 옛 앱 actSet edit)
                ToolbarItem(placement: .navigationBarTrailing) {
                    // 옛 actHead — 하나면 .tab 단추, 여럿이면 [⋯] → 아래에서 올라오는 칸(.actbox, 삭제는 .warn)
                    ActHead(acts: [HeadAct(name: "신고") { reportUI() }] + (Market.canDel(x) && !st.locked ? [HeadAct(name: "삭제", warn: true) { Task { await delItem() } }] : []))
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .modifier(LookRoot(theme: st.theme, size: st.size))
        .onChange(of: lists.ver) { _ in if let y = Lists.rows("market").first(where: { $0.id == m0.id }) { m = y } }
        .fullScreenCover(item: $pv) { p in PhotoViewer(list: photos, start: p.id) { pv = nil } }
        .sheet(isPresented: $report) {
            MarketReportForm(onClose: { report = false }) { why in
                report = false
                Task { await sendReport(why) }
            }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
    }
    private var cur: J { m ?? m0 }
    private func delItem() async {
        if !(await needEdit("장터 글을 삭제합니다.")) { return }
        if !Market.canDel(cur) {
            Say.tell(I18n.t("작성자와 운영자만 삭제할 수 있습니다"))
            return
        }
        let q = I18n.tsub("'{name}' 을 지울까요?", ["name": cur.s("title") ?? ""]) + "\n\n" + I18n.t("되돌릴 수 없습니다.")
        if !(await Say.ask(q, ok: I18n.t("삭제"), warn: true)) { return }
        do {
            try await Market.del(cur.id)
            Photos.drop(Photos.urlsOf(cur))
            onClose()
        } catch {
            Say.tell(I18n.t("삭제하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    private func reportUI() {
        let me = Me.uid()
        if me.isEmpty {
            Say.tell(I18n.t("신고하려면 로그인이 필요합니다"))
            return
        }
        if (cur.o["reports"] as? [String: Any])?[me] != nil {
            Say.tell(I18n.t("이미 신고하신 글입니다"))
            return
        }
        report = true
    }
    private func sendReport(_ why: String) async {
        var next = (cur.o["reports"] as? [String: Any]) ?? [:]
        next[Me.uid()] = why
        let n = next.count
        let patch: [String: Any] = ["reports": next, "reportN": n, "hidden": n >= Market.HIDE_AT]
        do {
            try await Market.edit(cur.id, patch)
            m = cur.with(patch)
            Say.tell(I18n.t("신고했습니다"), kind: "good")
        } catch {
            Say.tell(I18n.t("신고하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    // 팔렸는지 표시 — 올린 사람만 (옛 앱 setItemState)
    private func setState(_ s: String) async {
        if !Market.canEdit(cur) {
            Say.tell(I18n.t("작성자만 변경할 수 있습니다"))
            return
        }
        do {
            try await Market.edit(cur.id, ["state": s])
            m = cur.with(["state": s])
        } catch {
            Say.tell(I18n.t("변경하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    // 화면을 먼저 바꾼다 (옛 앱 toggleLike)
    private func likeUI() async {
        if Me.needLogin("로그인해야 누를 수 있습니다") { return }
        let id = cur.id
        let was = Like.on("market", id)
        let before = mLikeN(cur)
        m = cur.with(["likeN": max(0, before + (was ? -1 : 1))])
        Like.mark("market", id, !was)
        do { try await Like.set("market", id, !was) }
        catch {
            m = cur.with(["likeN": before])
            Like.mark("market", id, was)
            Say.tell(I18n.t("반영하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
}

// ── 물건 신고 (옛 앱 reportItem — 사유 하나만 고른다)
private struct MarketReportForm: View {
    let onClose: () -> Void
    let onOk: (String) -> Void
    @State private var why = Report.REASONS.first?.v ?? "spam"
    var body: some View {
        NavigationStack {
            // 옛 #formBody — #formSub · .frow(칸 이름 위 · 어두운 칸)
            ScrollView { VStack(alignment: .leading, spacing: 0) {
                FormSub(text: "무엇이 잘못됐나요?")
                // 옛 openForm pick — 칸이 하나뿐이라 .fopt 를 다 보인다
                FoptPick(label: "사유", opts: Report.REASONS.map { ($0.v, I18n.t($0.name), I18n.t($0.sub)) }, cur: why) { why = $0 }
            }.padding(.horizontal, 16).padding(.vertical, 12) }
            .navigationTitle(I18n.t("물건 신고"))
            .navigationBarTitleDisplayMode(.inline)
            // 옛 openForm — 맨 아래 [취소] [신고]
            .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: "신고", onOk: { onOk(why) }, onCancel: onClose) }
        }
    }
}

// ── 올리기 · 고치기 (옛 앱 writeItem · itemForm · itemSet · itemPhoto · itemSave)
private struct MarketWriteView: View {
    let m: J?
    let onClose: () -> Void
    let onSaved: (J) -> Void
    @ObservedObject private var st = Store.shared
    @State private var title: String
    @State private var cat: String
    @State private var price: String
    @State private var free: Bool
    @State private var offer: Bool
    @State private var year: String
    @State private var hours: String
    @State private var place: String
    @State private var contact: String
    @State private var note: String
    @State private var photos: [String]
    @State private var pcc: String      // ★ 옛 5.69 — 나라 → 지역, 돈 단위는 나라를 따른다
    @State private var region: String
    @State private var cur: String?
    @State private var errTitle = ""
    @State private var errPrice = ""
    @State private var busy = false
    @State private var photoMenu = false
    @State private var cam = false
    @State private var album = false
    @State private var items: [PhotosPickerItem] = []
    init(m: J?, onClose: @escaping () -> Void, onSaved: @escaping (J) -> Void) {
        self.m = m
        self.onClose = onClose
        self.onSaved = onSaved
        _title = State(initialValue: m?.s("title") ?? "")
        _cat = State(initialValue: (m?.s("cat") ?? "").isEmpty ? "etc" : m!.s("cat")!)
        let p = Pub.num(m?.o["price"]) ?? 0
        _price = State(initialValue: p > 0 ? Oth.jsNum(p) : "")
        _free = State(initialValue: Pub.truthy(m?.o["free"]))
        _offer = State(initialValue: Pub.truthy(m?.o["offer"]))
        _year = State(initialValue: m?.s("year") ?? "")
        _hours = State(initialValue: m?.s("hours") ?? "")
        _place = State(initialValue: m?.s("place") ?? "")
        _contact = State(initialValue: m?.s("contact") ?? "")
        _note = State(initialValue: m?.s("note") ?? "")
        _photos = State(initialValue: Photos.strs(m?.o["photos"]))
        let c0 = m != nil ? Place.cc(m) : Place.defaultCc()
        _pcc = State(initialValue: c0)
        _region = State(initialValue: m != nil ? (m!.s("region") ?? "") : Place.defaultRegion(c0, Store.shared.boat))
        _cur = State(initialValue: m != nil ? (m!.o["cur"] as? String) : Gear.curNow())
    }
    // 옛 itemSetCc — 나라를 바꾸면 지역은 그 나라 것으로 새로 고른다. 돈 단위도 그 나라 것으로
    @ViewBuilder private var placePicks: some View {
        PickField(label: "국가", opts: Cc.options(st.cc).map { GOpt(v: $0.0, name: $0.1, tr: false) }, cur: pcc) { v in
            pcc = v; region = Place.defaultRegion(v, st.boat); cur = v.isEmpty ? Gear.curNow() : Gear.curForCc(v)
        }
        if !Place.regions(pcc).isEmpty {
            PickField(label: "지역", opts: Place.regions(pcc).map { GOpt(v: $0.0, name: $0.1, tr: false) }, cur: region) { region = $0 }
        }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                // 옛 itemForm — .fhint · .mrrow(왼쪽 .mrlbl · 오른쪽 칸, #mrPanel.full 줄 = MrRowV) · .fchips 의 .tchip · .frow 설명 · .fchip [+ 사진 추가]
                VStack(alignment: .leading, spacing: 0) {
                    Text(I18n.t("올린 글은 누구나 볼 수 있습니다. 이름·연락처를 입력하시면 함께 공개됩니다. 올린 뒤에도 직접 삭제할 수 있습니다."))
                        .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme)).padding(.top, 8)
                    field("제목", "예: 야마하 9.9마력 선외기", $title, err: errTitle)
                    MrRowV(label: I18n.t("품목"), look: Store.shared.theme) { EmptyView() } under: { EmptyView() }
                    FlowWrap(sp: 6) {
                        ForEach(Market.CATS, id: \.v) { c in
                            Button(I18n.t(c.name)) { cat = c.v }.buttonStyle(OldTab(on: cat == c.v, look: Store.shared.theme))   // 옛 .tchip
                        }
                    }.padding(.bottom, 8)
                    placePicks
                    MrRowV(label: I18n.t("가격"), look: Store.shared.theme) {
                        MrText(ph: "숫자만", text: (free || offer) ? .constant("") : $price, kb: .decimalPad, disabled: free || offer)
                        Text(pcc.isEmpty ? Gear.curNow() : Gear.curForCc(pcc)).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme))
                    } under: {
                        if !errPrice.isEmpty { Text(errPrice).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0xE4756A, Store.shared.theme)) }
                    }
                    // 무료 나눔과 가격 제안은 같이 켤 수 없다 — 옛 .fchips .tchip
                    HStack(spacing: 6) {
                        Button(I18n.t("무료 나눔")) {
                            free.toggle()
                            if free { offer = false }
                            errPrice = ""
                        }.buttonStyle(OldTab(on: free, look: Store.shared.theme))
                        Button(I18n.t("가격 제안 받기")) {
                            offer.toggle()
                            if offer { free = false }
                            errPrice = ""
                        }.buttonStyle(OldTab(on: offer, look: Store.shared.theme))
                    }.padding(.bottom, 8)
                    // 옛 .mrrow — 연식 [110] 년 · 사용 시간 [100] h 가 한 줄
                    MrRowV(label: I18n.t("연식"), look: Store.shared.theme) {
                        MrText(ph: "예: 2015", text: $year, kb: .numberPad).frame(width: 110)
                        Text(I18n.t("년")).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme))
                        Text(I18n.t("사용 시간")).font(.bt(size: 10.5, weight: .semibold)).kerning(0.12 * 10.5).foregroundStyle(OldColor.of(0x8398AC, Store.shared.theme)).padding(.leading, 10)
                        MrText(ph: "예: 450", text: $hours, kb: .decimalPad).frame(width: 100)
                        Text(verbatim: "h").foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme))
                    } under: { EmptyView() }
                    Text(I18n.t("배와 엔진은 연식과 사용 시간이 가격을 좌우합니다. 아는 만큼 입력해 주세요.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4)
                        .foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
                    field("위치", "예: 여수 원형마리나", $place)
                    field("연락", "예: 010-0000-0000 / 게시판 쪽지", $contact)
                    FField(label: "설명", v: $note, ph: "상태·수리 이력·구성품 등을 입력해 주세요", multi: true, rows: 5).padding(.top, 9)   // 옛 .frow
                    Button(I18n.tsub("+ 사진 추가 ({n}장)", ["n": photos.count])) { photoMenu = true }.buttonStyle(FChipStyle(look: Store.shared.theme)).padding(.bottom, 8)   // 옛 .fchip
                    if busy { Text(I18n.t("사진 업로드 중…")).font(.bt(size: 13)).foregroundStyle(Sem.cur.muted) }
                    MarketSafety()
                    Spacer().frame(height: 30)
                }.padding(.horizontal, 16)
            }
            .onChange(of: title) { _ in errTitle = "" }
            .onChange(of: price) { _ in errPrice = "" }
            .navigationTitle(I18n.t(m != nil ? "물건 수정" : "판매 글 올리기"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button { save() } label: { Text(I18n.t("올리기")).fontWeight(.heavy) }.buttonStyle(OldTab(on: true, look: Store.shared.theme)).disabled(busy) }   // 옛 .tab.on.nvsave
            }
        }
        .modifier(LookRoot(theme: st.theme, size: st.size))
        .confirmationDialog(I18n.tsub("+ 사진 추가 ({n}장)", ["n": photos.count]), isPresented: $photoMenu) {
            Button(I18n.t("촬영")) { cam = true }
            Button(I18n.t("앨범")) { album = true }
        }
        .fullScreenCover(isPresented: $cam) {
            CameraPick { d in
                cam = false
                if let d { take([d]) }
            }.ignoresSafeArea()
        }
        .photosPicker(isPresented: $album, selection: $items, matching: .images)
        .onChange(of: items) { l in
            guard !l.isEmpty else { return }
            items = []
            Task {
                var out: [Data] = []
                var bad = false
                for it in l {
                    if let d = try? await it.loadTransferable(type: Data.self) { out.append(d) } else { bad = true }
                }
                if bad { Say.tell(I18n.t("사진을 불러오지 못했습니다"), kind: "bad") }
                if !out.isEmpty { take(out) }
            }
        }
    }
    // 옛 .mrrow — 왼쪽 .mrlbl · 오른쪽 칸 (#mrPanel.full input)
    private func field(_ label: String, _ ph: String, _ v: Binding<String>, err: String = "") -> some View {
        MrRowV(label: I18n.t(label), look: Store.shared.theme) {
            MrText(ph: ph, text: v)
        } under: {
            if !err.isEmpty { Text(err).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0xE4756A, Store.shared.theme)) }
        }
    }
    // 사진은 다섯 장까지 (옛 앱 itemPhoto)
    private func take(_ files: [Data]) {
        resizeEach(files) { url in photos = Array((photos + [url]).prefix(5)) }
    }
    private func save() {
        if busy { return }
        let tt = title.trimmingCharacters(in: .whitespaces)
        if tt.isEmpty {
            errTitle = I18n.t("제목을 넣어 주세요")
            return
        }
        if !free && !offer && !((Double(price) ?? 0) > 0) {
            errPrice = I18n.t("가격을 입력해 주세요.\n\n무료로 나눔하시거나 가격을 정하지 않으셨다면\n[무료 나눔] 또는 [가격 제안 받기]를 눌러 주세요.")
            return
        }
        // ★ 이 화면은 openForm 을 안 쓴다 — 여기서 거른다
        if !Pub.badOk([tt, note, place]) { return }
        busy = true
        let old = m
        let nm = old?.s("byName") ?? Me.name()
        let (cc2, region) = Place.clean(pcc, self.region)
        // ★ 4.102 — 올릴 때 그 사람 나라의 화폐 단위를 함께 담는다. 안 담으면 볼 때 알 길이 없다 (5.69 — 나라를 따른다)
        let cur = self.cur ?? Gear.curNow()
        Task {
            // 사진은 창고로 보내고 주소만 문서에 남긴다
            let sto = await Photos.store(Array(photos.prefix(5)))
            if !sto.ok {
                Say.tell(Photos.shortMsg(sto.dropped, "한 글"))
                busy = false
                return
            }
            var nb: [String: Any] = [
                "id": old?.id ?? Market.newId(),
                "title": tt, "cat": cat.isEmpty ? "etc" : cat,
                "state": (old?.s("state") ?? "").isEmpty ? "sale" : old!.s("state")!,
                "price": (free || offer) ? 0 : (Double(price) ?? 0),
                "free": free, "offer": offer,
                "year": year.trimmingCharacters(in: .whitespaces), "hours": hours.trimmingCharacters(in: .whitespaces),
                "place": place.trimmingCharacters(in: .whitespaces), "contact": contact.trimmingCharacters(in: .whitespaces),
                "note": note.trimmingCharacters(in: .whitespacesAndNewlines),
                "photos": sto.photos, "thumbs": sto.thumbs,
                "likeN": old.map { mLikeN($0) } ?? 0,
                "cc": cc2, "region": region,
                "by": old?.s("by") ?? Me.uid(), "byName": nm,
                "ts": old?.s("ts") ?? ISO8601DateFormatter.ms.string(from: Date()),
                "reports": (old?.o["reports"] as? [String: Any]) ?? [String: Any](),
                "reportN": Int(Pub.num(old?.o["reportN"]) ?? 0),
                "hidden": old.map { Market.isHidden($0) } ?? false,
                // ★ 찾기용 조각. 이것이 없으면 서버에서 영영 안 찾힌다
                "kw": Kw.of(tt, nm, Place.text(J(o: ["cc": cc2, "region": region])))]
            nb["cur"] = cur
            do {
                try await Market.put(nb)
                onSaved(J(o: nb))
            } catch {
                Say.tell(I18n.t("올리지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
            }
            busy = false
        }
    }
}
