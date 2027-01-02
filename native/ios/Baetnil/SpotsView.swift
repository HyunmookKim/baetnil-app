import Foundation
import SwiftUI
import PhotosUI

/*
 * ★ 커뮤니티 › 정박지 — 옛 앱 renderSpots · spotCcBar · borderLine · spotViewBtns · spotMapRows · spotMapFoot · spotMapDraw · spotRowsHtml ·
 *   spotFilter · spotFind · spotsForList · setSpotKind · setSpotCc · setSpotView · openSpot · openSpotRevs · spotRevPeek · spotRevBack ·
 *   spotCmtHtml · writeSpotComment · delSpotComment · writeSpot · spotPickPlace · spotUseGPS · spotPlaceNext · spotForm · spotDepthCalc ·
 *   spotDepthAdj · spotDepthTime · spotDepthNow · spotDepthApply · spotSet · spotDir · spotFac · spotKeep · spotPhoto · spotSave · delSpot · reportSpot
 *   그대로 (index.html 40758~41850). 자료는 Berth.swift. 안드로이드 SpotsUi.kt 와 같다.
 *   ★ 로그인 없이도 읽는다. 보기 전용(잠금)이면 쓰는 단추는 안 보인다 (옛 앱 .edt).
 */

@MainActor private func bLikeN(_ s: J) -> Int { Int(Pub.num(s.o["likeN"]) ?? 0) }
@MainActor private func bCmtN(_ s: J) -> Int { Int(Pub.num(s.o["cmtN"]) ?? 0) }
@MainActor private func bDay10(_ s: J?) -> String { String((s?.s("ts") ?? "").prefix(10)) }
@MainActor private func bNmText(_ nm: Double) -> String { (nm < 10 ? String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), nm) : String(Int(nm.rounded()))) + " NM" }
private struct BOpen: Identifiable { let id = UUID(); let s: J }
private struct BPv: Identifiable { let id = UUID(); let list: [String]; let start: Int }

// ★ 뱃일은 항해용 앱이 아니다 — 정박지 화면에 늘 붙인다 (옛 앱 spotDisclaimer)
private struct BerthDisclaimer: View {
    var body: some View {
        // 옛 .hwarn(마지막 규칙) — 12.5px · #E9A79E · 줄 1.65 · 위 7 · 첫 줄 굵게 · 줄바꿈 두 번
        let c = OldColor.of(0xE9A79E, Store.shared.theme)
        (Text(I18n.t("뱃일은 항해용 앱이 아닙니다.")).font(.bt(size: 12.5, weight: .bold))
         + Text("\n" + I18n.t("여기에 나온 위치 · 수심 · 요금 · 연락처는 공개 자료와 이용자가 올린 정보로, 정확하지 않을 수 있습니다.") + "\n"
                + I18n.t("실제 항해와 접안 전에는 반드시 공식 해도와 해당 시설에 확인하십시오.")).font(.bt(size: 12.5)))
            .foregroundStyle(c).lineSpacing(4).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 7).padding(.bottom, 10)
    }
}
// ★ 출처 표기 (ODbL). 지우지 마십시오 (옛 앱 spotFromLine)
private struct BerthFrom: View {
    let cc: String
    var body: some View {
        let lines = Berth.fromLines(cc)
        if !lines.isEmpty {
            // 옛 spotFromLine — .mrnone 왼쪽 · 11.5px · 줄 1.6
            Text(lines.joined(separator: "\n")).font(.bt(size: 11.5)).lineSpacing(3).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.top, 26)
        }
    }
}

// ── 목록 · 지도 (옛 앱 renderSpots)
struct SpotsView: View {
    @ObservedObject private var feat = Feat.shared
    @ObservedObject private var news = News.shared
    @ObservedObject private var lists = Lists.shared
    @ObservedObject private var hide = Hide.shared
    @ObservedObject private var st = Store.shared
    @ObservedObject private var tr = Tr.shared
    @ObservedObject private var berth = Berth.shared
    @StateObject private var mapSt = SeaMapState()
    @State private var cc = UserDefaults.standard.string(forKey: "bt_spotcc") ?? ""
    @State private var srg = ""      // ★ 옛 5.69 spotRg — 그 나라 안 지역 (기억 안 함)
    // 아직 안 골랐으면 배 종류를 보고 정한다 — 낚싯배는 항·부두부터 (옛 앱 spotKindNow)
    @State private var kind: String? = UserDefaults.standard.string(forKey: "bt_spotkind")
    @State private var view = UserDefaults.standard.string(forKey: "bt_spotview") == "map" ? "map" : "list"
    @State private var q = ""
    @State private var found: [J]?
    @State private var finding = false
    @State private var offline = false
    @State private var open: BOpen?
    @State private var writeNew = false
    @State private var hidN = 0
    var body: some View {
        Group {
            if !Feat.on("spots") {
                FeatClosed(k: "spots")   // 옛 featClosedHtml
            } else {
                GeometryReader { geo in
                    ScrollView { LazyVStack(alignment: .leading, spacing: 0) { listRows(geo.size.height) } }
                        // 옛 body.hasfab — 「+」 가 맨 아래 줄을 가리지 않게
                        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: st.locked || offline ? 0 : 88) }
                }
            }
        }
        // 옛 앱 fabActs: comSub === 'spots' → 오프라인이면 안 띄운다 (눌러 놓고 안 된다고 하느니)
        .fabActs(!st.locked && !offline && Feat.on("spots") ? [FabAct(label: "+ 정박지 올리기") { Task { await newSpot() } }] : [])
        .task {
            await feat.load()
            Berth.sync()
            await news.loadAdmin()
            await Bans.loadMine()
        }
        .task(id: "\(lists.ver)|\(feat.off.count)") { await load() }
        // ── 정박지 찾기 (옛 앱 spotFilter · spotFind) — 앱이 든 것부터 곧바로, 서버는 350ms 뒤
        .task(id: q) { await findNow() }
        .fullScreenCover(item: $open) { o in
            BerthOpenView(s0: o.s, onClose: { open = nil })
        }
        .fullScreenCover(isPresented: $writeNew) {
            BerthWriteView(s: nil, onClose: { writeNew = false }) { saved in
                writeNew = false
                open = BOpen(s: saved)
            }
        }
    }
    private var kindNow: String { kind ?? (typeBase(st.boat?.s("type")) == "fishing" ? "port" : "") }
    private func load() async {
        if !Feat.on("spots") || Lists.fresh("spots") { return }
        // ★ 인터넷이 없으면 공공 자료 정박지만 보인다 (옛 앱 spotsOffline)
        do {
            let r = try await Berth.list(false)
            Lists.set("spots", r.rows, r.done)
            offline = false
        } catch {
            offline = true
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
        let r = (try? await Berth.find(Kw.query(qq), 60)) ?? []
        if Task.isCancelled { return }
        found = r.filter { Kw.hit($0, qq) }
        finding = false
    }
    // 받아 둔 것 + 서버에서 찾은 것 (옛 앱 spotsForList)
    private func forList() -> [J] {
        // ★★ 옛 muteListOn (4.106) — 정박지 자리 자체는 차단으로 안 뺀다. 여럿이 함께 채우는 자리라서, 처음 올린 사람 하나
        //   때문에 지우면 남들이 쓸 수심·요금·연락처가 통째로 사라진다. 그 사람이 남긴 다녀온 이야기만 뺀다 (MUTE_LISTS = talk · market · explore)
        let all = Berth.all(Lists.rows("spots"))
        let f = found ?? []
        if f.isEmpty { return all }
        let have = Set(all.map { $0.id })
        return all + f.filter { !have.contains($0.id) }
    }
    private func setCc(_ v: String) {
        cc = v; srg = ""
        UserDefaults.standard.set(v, forKey: "bt_spotcc")
    }
    private func setKind(_ v: String) {
        kind = v
        UserDefaults.standard.set(v, forKey: "bt_spotkind")
    }
    private func setView(_ v: String) {
        view = v == "map" ? "map" : "list"
        UserDefaults.standard.set(view, forKey: "bt_spotview")
    }
    @ViewBuilder private func listRows(_ h: CGFloat) -> some View {
        let _ = berth.ver
        let list = forList()
        let ccs = Berth.countriesIn(list)
        let ccNow = ccs.count < 2 ? "" : cc
        let rgs = Berth.regionsSeen(list, ccNow)
        let rgNow = rgs.contains(srg) ? srg : ""        // 옛 spotRgBar — 띠가 없으면 지역 거르기도 없다
        let canMod = news.admin != nil && news.isAdmin("postDel")
        let here = Berth.here(st.boat)
        let rows = list.filter { !Berth.isHidden($0) || canMod }
            .filter { ccNow.isEmpty || Berth.countryOf($0) == ccNow }          // ★ 4.74 — 나라
            .filter { rgNow.isEmpty || $0.s("region") == rgNow }               // ★ 5.69 — 그 나라 안 지역
            .filter { kindNow.isEmpty || $0.s("kind") == kindNow }
            .filter { Berth.match($0, q) }
            .sorted { a, b in
                if here != nil {
                    let x = Berth.nm(a, here), y = Berth.nm(b, here)
                    if let x, let y { return x < y }
                    if x != nil { return true }
                    if y != nil { return false }
                }
                return (a.s("name") ?? "") < (b.s("name") ?? "")
            }
        if offline {
            Text(I18n.t("인터넷이 없습니다 — 공공 자료 정박지는 그대로 보입니다. 사람들이 올린 곳과 다녀온 이야기는 연결되면 보입니다."))
                // 옛 .spotoff{margin 10 14 2 · padding 10 12 · 모서리 12 · 바탕 rgba(217,174,99,.10) · 테두리 .35 · #D9AE63 · 12.5 · 1.55}
                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.55 - 3).foregroundStyle(OldColor.of(0xD9AE63, Store.shared.theme))
                .padding(.horizontal, 12).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(OldColor.of(0xD9AE63, 0.10, Store.shared.theme)))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(OldColor.of(0xD9AE63, 0.35, Store.shared.theme), lineWidth: 1))
                .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 2)
        }
        // 지금 자료에 실제로 있는 나라만 띠에 올린다 — 한 나라뿐이면 띠를 안 보인다 (옛 앱 spotCcBar)
        if ccs.count >= 2 { Chips(list: [("", "전체")] + ccs.map { ($0.k, $0.name) }, sel: ccNow) { setCc($0) } }
        if !rgs.isEmpty { Chips(list: [("", "전 지역")] + rgs.map { ($0, Berth.regionName($0)) }, sel: rgNow) { srg = $0 } }
        // 다른 나라에서 배로 들어올 때 (옛 앱 borderLine · borderHelp)
        if Berth.border(ccNow) != nil {
            // 옛 borderLine — .wxwarn(margin 12 16 0 · 11px var(--tm)) 안에 글 + helpBtn('border_'+cc) → openHelp 상자
            HStack(spacing: 4) {
                Text(I18n.t("다른 국가에서 배로 입국할 때는 지정된 항구로만 입항할 수 있습니다."))
                HelpBtn(key: "border_" + ccNow)
                Spacer(minLength: 0)
            }.modifier(WxWarn()).padding(.horizontal, 16)
        }
        HStack(spacing: 6) {
            Chips(list: [("", "전체")] + Berth.KINDS.map { ($0.v, $0.name) }, sel: kindNow) { setKind($0) }
            OldSeg(opts: [("list", "목록"), ("map", "지도")], sel: view) { setView($0) }.frame(width: 140).padding(.trailing, 12)      // 옛 .seg
        }
        SearchBox(ph: I18n.t("정박지 이름 · 지역으로 찾기"), q: $q).padding(.horizontal, 14).padding(.vertical, 8)
        // ★ 옛 앱 정박지에는 머리줄 단추가 없다 — 떠 있는 「+ 정박지 올리기」 하나 (아래 .fabActs)
        Color.clear.frame(height: 0).task(id: rows.prefix(15).map { $0.id }.joined(separator: ",")) {
            Tr.shared.listAuto("spots", rows.filter { !Berth.isSeed($0) }) { s in (s.s("name") ?? "") + " " + (s.s("note") ?? "") }
            Tr.shared.wordsAuto(rows.filter { Berth.isSeed($0) }.flatMap { Berth.noteRest($0) })
        }
        if view == "map" {
            let mapAll = rows.filter { $0.n("lat") != nil && $0.n("lon") != nil }
            let mapRows = Berth.thin(mapAll, Berth.MAP_MAX)
            let pts = mapRows.map { MPt(lat: $0.n("lat") ?? 0, lon: $0.n("lon") ?? 0, label: Berth.showName($0), key: "spot:" + $0.id) }
            VStack(alignment: .leading, spacing: 0) {
                SeaMap(st: mapSt, pts: pts, onFlag: { k in
                    if let s = rows.first(where: { "spot:" + $0.id == k }) { open = BOpen(s: s) }
                }, onHidden: { hidN = $0 }).frame(height: h * 0.58)
                    .task(id: pts.count) { if !pts.isEmpty { mapSt.fit() } }
                let all = mapAll.count
                let n = min(all, Berth.MAP_MAX)
                if all == 0 { ONone(s: I18n.t("지도에 표시할 장소가 없습니다.")) }
                else {
                    ONone(s: all > n ? I18n.tsub("가까운 {n}곳만 표시했습니다 (전체 {a}곳). 검색이나 위쪽 필터로 범위를 좁히면 해당 장소가 표시됩니다.", ["n": n, "a": all])
                          : I18n.tsub("{n}곳. 핀을 누르면 해당 장소가 열립니다.", ["n": n]))
                    // ★ 몇 개를 가렸는지 밖에서도 알 수 있게 — 사람이 「왜 이름이 없지」 하지 않게
                    if hidN > 0 { ONone(s: I18n.tsub("이름표 {n}개는 겹쳐서 숨겼습니다. 확대하면 보입니다.", ["n": hidN])) }
                    BerthFrom(cc: ccNow)
                }
            }.padding(.horizontal, 12)
        } else {
            if !q.trimmingCharacters(in: .whitespaces).isEmpty && finding { ONone(s: I18n.t("서버에서도 검색하는 중…")) }
            if rows.isEmpty {
                // 옛 .mrnone 왼쪽(12.5 · #7C93A8 · 줄 1.7 · 위 26) — <b>제목</b><br><br>줄<br>줄<br><br>줄
                VStack(alignment: .leading, spacing: 12.5 * 1.7 - 12.5) {
                    if !q.isEmpty {
                        if !finding { Text(I18n.t("검색된 정박지가 없습니다. 이름과 올린 사람으로 검색합니다.")) }
                    } else {
                        Text(I18n.t("아직 올라온 정박지가 없습니다.")).bold()
                        Text(I18n.t("다녀오신 마리나·항구·묘박지를 한 곳이라도 올려 주세요.") + "\n" +
                             I18n.t("이름과 위치만 입력해도 됩니다. 수심·요금·연락처는 아는 만큼만 입력해 주세요."))
                        Text(I18n.t("나중에 오는 사람이 이 내용을 보고 배를 댑니다."))
                    }
                }.font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 8)
            } else {
                ForEach(rows) { s in
                    Button { open = BOpen(s: s) } label: { BerthRowV(s: s, here: here) }.buttonStyle(.plain)
                    Divider()
                }
            }
            if !offline { ListFootV(k: "spots") { Task { await Berth.more() } } }
            BerthFrom(cc: ccNow)
        }
    }
    private func newSpot() async {
        if !(await needEdit("정박지를 올리거나 수정합니다.")) { return }
        if Me.uid().isEmpty {
            Say.tell(I18n.t("로그인해야 올릴 수 있습니다"))
            return
        }
        if Bans.me != nil {
            Say.tell(Bans.notice())
            return
        }
        writeNew = true
    }
}

// 정박지 한 줄 (옛 앱 spotRowsHtml 의 .fleet)
private struct BerthRowV: View {
    let s: J
    let here: (Double, Double)?
    @ObservedObject private var tr = Tr.shared
    var body: some View {
        let _ = tr.ver
        let nm = Berth.nm(s, here)
        let sub = [nm.map { bNmText($0) } ?? "", Berth.regionName(s.s("region")), Berth.depthText(s), Berth.shelterText(s)].filter { !$0.isEmpty }.joined(separator: " · ")
        let nmS = Berth.showName(s)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                if Berth.isHidden(s) { OChip(s: I18n.t("숨김"), kind: "notice") }
                // 옛 .fleet .fname{14.5px; 700; #dfe8f2} · .fsub{12px; #8a97a8} · 다녀온 이야기 수 .tnum
                Text(nmS.isEmpty ? I18n.t("이름 없음") : nmS).font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme)).lineLimit(2)
                OChip(s: Berth.kindName(s.s("kind")))
                if Pub.truthy(s.o["plan"]) { OChip(s: I18n.t("계획"), kind: "notice") }
                if Berth.unsure(s) { OChip(s: I18n.t("확인 안 됨"), kind: "notice") }
                if bCmtN(s) > 0 { TNum(s: "\(bCmtN(s))") }
            }
            if !sub.isEmpty { Text(sub).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 11).contentShape(Rectangle())
    }
}

// 이름표 + 값 한 줄 (옛 앱 .mrrow · .mrlbl)
private struct BRowL: View {
    let label: String
    let v: String
    var body: some View {
        if !v.isEmpty {
            // 옛 #mrPanel .mrrow 카드 — .mrlbl · b.mrv(15 · 450 · var(--th))
            MrRowV(label: label, look: Store.shared.theme) {
                Text(v).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
            } under: { EmptyView() }
        }
    }
}

// ── 정박지 하나 (옛 앱 openSpot · spotCmtHtml)
private struct BerthOpenView: View {
    let s0: J
    let onClose: () -> Void
    @ObservedObject private var st = Store.shared
    @ObservedObject private var news = News.shared
    @ObservedObject private var like = Like.shared
    @ObservedObject private var tr = Tr.shared
    @ObservedObject private var lists = Lists.shared
    @ObservedObject private var hide = Hide.shared
    @StateObject private var mapSt = SeaMapState()
    @State private var s: J?
    @State private var cmts: [J]?
    @State private var report = false
    @State private var revs = false
    @State private var edit = false
    @State private var comment = false
    @State private var pv: BPv?
    private var cur: J { s ?? s0 }
    var body: some View {
        let x = cur
        let id = x.id
        let seed = Berth.isSeed(x)
        let all = Hide.filterMuted(cmts ?? []).sorted { ($0.s("ts") ?? "") < ($1.s("ts") ?? "") }
        let tv: J? = seed ? nil : tr.view("spots", id)
        let photos = Photos.strs(x.o["photos"])
        let la = x.n("lat"), lo = x.n("lon")
        let name = Berth.showName(x)
        let canDel = Berth.canDel(x) && !st.locked
        let me = Me.uid()
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        // 표에 적힌 이름으로 보일 때는 원래 이름을 밑에 둔다 — 현지 표지판 · 해도와 맞춰야 한다
                        if Berth.nmRow(x) != nil && name != (x.s("name") ?? "") { Text(x.s("name") ?? "").font(.bt(size: 12.5)).lineSpacing(4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)) }   // 옛 .mrnone 왼쪽 · padding-top 0
                        HStack(spacing: 6) {
                            OChip(s: Berth.kindName(x.s("kind")))
                            if let r = x.s("region"), !r.isEmpty { OChip(s: Berth.regionName(r)) }
                            // 옛 .postmeta{padding:10px 14px; #8a97a8; 12.5px; border-bottom #12283e}
                            Text((x.s("byName") ?? "") + " · " + bDay10(x)).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x8A97A8, st.theme)).lineLimit(1)
                            Spacer(minLength: 0)
                            if Berth.canEdit(x) && !st.locked { Button(I18n.t("수정")) { Task { await writeSpot() } }.buttonStyle(.mr) }
                        }.padding(.vertical, 10)
                        Rectangle().fill(OldColor.of(0x12283E, st.theme)).frame(height: 1)
                        if !seed { TrBar(coll: "spots", id: id, src: (x.s("name") ?? "") + " " + (x.s("note") ?? ""), cmt: all.map { $0.s("text") ?? "" }.joined(separator: " ")) }
                        if Berth.isHidden(x) { Text(I18n.t("신고가 누적되어 목록에서 숨겨진 자리입니다.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.65 - 4).foregroundStyle(OldColor.of(0xE9A79E, st.theme))   /* 옛 .hwarn */.padding(.vertical, 6) }
                        if Berth.unsure(x) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(I18n.t("아직 확인되지 않은 곳입니다.")).font(.bt(size: 14, weight: .bold))
                                Text(I18n.t("지도 데이터에 「마리나」로 표시되어 있어 추가한 곳입니다. 배를 댈 수 있는지, 위치가 맞는지 아직 아무도 확인하지 않았습니다.")).font(.bt(size: 14))
                                Text(I18n.t("다녀오신 분이 내용을 입력해 주시면 이 표시가 사라집니다.")).font(.bt(size: 14))
                            }.foregroundStyle(Sem.cur.amber).padding(.vertical, 6)
                        }
                        if seed { seedBox(x) }
                        let sh = Berth.shelterText(x)
                        // 옛 .hwarn 마지막 규칙{margin-top 7 · 12.5px · 400 · #E9A79E · 1.65}
                        if !sh.isEmpty { Text(sh).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.65 - 4).foregroundStyle(OldColor.of(0xE9A79E, Store.shared.theme)).padding(.top, 7).padding(.bottom, 6) }
                        BRowL(label: I18n.t("수심"), v: Berth.depthText(x))
                        BRowL(label: I18n.t("바닥"), v: x.s("bottom") ?? "")
                        BRowL(label: I18n.t("물때"), v: x.s("tideNote") ?? "")
                        let fac = Berth.FAC.filter { Pub.truthy(Berth.facs(x)[$0.k]) }
                        if !fac.isEmpty {
                            // 옛 .mrrow — .mrlbl 시설 · .fchips
                            MrRowV(label: I18n.t("시설"), look: Store.shared.theme) {
                                FlowWrap(sp: 6) { ForEach(fac, id: \.k) { f in OChip(s: I18n.t(f.name)) } }.frame(maxWidth: .infinity, alignment: .leading)
                            } under: { EmptyView() }
                        }
                        BRowL(label: I18n.t("요금"), v: x.s("fee") ?? "")
                        BRowL(label: I18n.t("연락처"), v: x.s("tel") ?? "")
                        if let note = x.s("note"), !note.isEmpty {
                            // 옛 .ghead 마지막 규칙(위 32 · 밑 9 · b{10.5 600 #8FA6BA .15em} · 밑줄 흰 .055) — 다른 화면과 같은 OldGHead
                            OldGHead(name: I18n.t("한마디"))
                            Text(seed ? Berth.showNote(x) : tr.pick(tv, "note", note)).font(.bt(size: 15))
                        }
                        if !photos.isEmpty {
                            Secl(text: I18n.t("이곳 사진")).padding(.top, 16)   // 옛 .secl
                            Text(I18n.t("수심 · 바닥 · 접안 위치 등 이곳을 알 수 있는 사진")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme))
                                .padding(.horizontal, 14).padding(.top, 2).padding(.bottom, 6)   // 옛 .mrm(padding 2 14 6 · #7b8794)
                        }
                        ForEach(Array(photos.enumerated()), id: \.offset) { it in
                            PhotoImg(src: it.element, want: 1600, crop: false).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 8))
                                .padding(.vertical, 6).onTapGesture { pv = BPv(list: photos, start: it.offset) }
                        }
                        if let la, let lo {
                            SeaMap(st: mapSt, pts: [MPt(lat: la, lon: lo, label: name)]).frame(height: geo.size.height * 0.4).padding(.vertical, 8)
                                .onAppear { mapSt.go(la, lo, fitView([LL(lat: la, lon: lo)], 360, 300).z) }
                        }
                        if !seed {
                            HStack {
                                Button { Task { await likeUI() } } label: {
                                    Text(Like.text("spots", id, Double(bLikeN(x)))).foregroundStyle(Like.on("spots", id) ? Sem.cur.green : Sem.cur.text)
                                }.buttonStyle(.mr)
                                Spacer()
                                Button(I18n.t("수정 기록")) { revs = true }.buttonStyle(.mr)
                            }.padding(.vertical, 12)
                        }
                        BerthDisclaimer()
                        let fo = Berth.fromOf(x)
                        if !fo.isEmpty { Text(fo).font(.bt(size: 11.5)).lineSpacing(4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 26) }   // 옛 .mrnone 왼쪽 · 11.5px
                        // ── 다녀온 이야기 (옛 앱 spotCmtHtml)
                        OldGHead(name: I18n.t("다녀온 이야기"), n: all.count)
                        if all.isEmpty { Text(I18n.t("아직 없습니다. 다녀오셨다면 어땠는지 남겨 주세요.") + "\n" + I18n.t("사진도 함께 올리실 수 있습니다.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, st.theme)).padding(.top, 26)   /* 옛 .mrnone 왼쪽 */ }
                        ForEach(all) { c in
                            let cm = !me.isEmpty && c.s("by") == me
                            let cph = Array(Photos.strs(c.o["photos"]).prefix(Berth.CMT_PH_MAX))
                            VStack(alignment: .leading, spacing: 4) {
                                // 옛 .cmt{padding:10px 14px; border-bottom #12283e} · .cmthead{12.5px 600; span #93AABD} · .cmtbody{#dfe8f2; 14px; 1.6} · .ckdel{var(--td); 15px}
                                HStack(spacing: 8) {
                                    WhoOf(x: c, size: 12.5, weight: .semibold)
                                    Text(bDay10(c)).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x93AABD, st.theme))
                                    Spacer()
                                    if (cm || news.isAdmin("postDel")) && !st.locked {
                                        Button { Task { await delCmt(c) } } label: { Text("✕").font(.bt(size: 15)).foregroundStyle(OldColor.of(0x6B8298, st.theme)) }
                                    }
                                }
                                if let t0 = c.s("text"), !t0.isEmpty {
                                    Text(tr.cmt(tr.view("spots", id), c.id, t0)).font(.bt(size: 14)).lineSpacing(14 * 0.6 - 4).foregroundStyle(OldColor.of(0xDFE8F2, st.theme))
                                }
                                ForEach(Array(cph.enumerated()), id: \.offset) { it in
                                    PhotoImg(src: it.element, want: 1600, crop: false).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 8))
                                        .padding(.vertical, 6).onTapGesture { pv = BPv(list: cph, start: it.offset) }
                                }
                            }.padding(.vertical, 10)
                            Rectangle().fill(OldColor.of(0x12283E, st.theme)).frame(height: 1)
                        }
                        if !st.locked {
                            Button { Task { await writeCmt() } } label: { Text(I18n.t("글 남기기")).frame(maxWidth: .infinity) }
                                .buttonStyle(MiniStyle(big: true))   /* 옛 .mrbtn.big */.padding(.vertical, 12)
                        }
                        Spacer().frame(height: 30)
                    }.padding(.horizontal, 14)
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button(action: onClose) { Image(systemName: "chevron.left") } }
                ToolbarItem(placement: .principal) { Text(name).fontWeight(.bold).lineLimit(1) }
                // ★ 관 자료에는 [⋯] 이 없다. 사람이 올린 곳만 신고 · 지우기(관 자료 위에 덮은 것은 「공공 자료로 되돌리기」)
                ToolbarItem(placement: .navigationBarTrailing) {
                    // 옛 actHead — 하나면 .tab 단추, 여럿이면 [⋯] → 아래에서 올라오는 칸(.actbox, 지우기는 .warn)
                    if !seed {
                        ActHead(acts: [HeadAct(name: "신고") { reportUI() }]
                            + (canDel ? [HeadAct(name: Berth.overSeed(x) ? "공공 자료로 되돌리기" : "삭제", warn: true) { Task { await delSpot() } }] : []))
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .modifier(LookRoot(theme: st.theme, size: st.size))
        .task(id: s0.id) {
            cmts = (try? await Cmt.list("spots", s0.id)) ?? []
            if Berth.isSeed(s0) { Tr.shared.wordsAuto(Berth.noteRest(s0)) }
        }
        .onChange(of: lists.ver) { _ in if let y = Lists.rows("spots").first(where: { $0.id == s0.id }) { s = y } }
        .fullScreenCover(item: $pv) { p in PhotoViewer(list: p.list, start: p.start) { pv = nil } }
        .fullScreenCover(isPresented: $revs) {
            BerthRevsView(s0: cur, onClose: { revs = false }) { body in
                s = body
                Tr.shared.drop("spots", body.id)
            }
        }
        .fullScreenCover(isPresented: $edit) {
            BerthWriteView(s: cur, onClose: { edit = false }) { saved in
                edit = false
                s = saved
            }
        }
        .sheet(isPresented: $comment) {
            BerthCmtForm(onClose: { comment = false }) { c in
                comment = false
                Task { await addCmt(c) }
            }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .sheet(isPresented: $report) {
            BerthReportForm(onClose: { report = false }) { why in
                report = false
                Task { await sendReport(why) }
            }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
    }
    @ViewBuilder private func seedBox(_ x: J) -> some View {
        let byName = x.s("byName") ?? ""
        let own = !byName.isEmpty && byName != Berth.SEED_FROM
        // 옛 .mrnone 왼쪽 — <b>{src}입니다.</b> 이름과 위치만 … <br> 계획 단계 <br> 다녀오셨다면 … · [상세 정보 입력](.mrbtn.ok.edt, 위 10)
        VStack(alignment: .leading, spacing: 0) {
            (Text(I18n.tsub("{src}입니다.", ["src": own ? byName : I18n.t(Berth.SEED_FROM)])).bold() + Text(own ? "" : " " + I18n.t("이름과 위치만 들어 있습니다.")))
            if Pub.truthy(x.o["plan"]) { Text(Rich.safe(I18n.t("국가 마리나 <b>계획 단계</b>에 있는 곳입니다. 가시기 전에 확인해 주세요."))) }
            Text(I18n.t("다녀오셨다면 수심 · 바닥 · 트인 방향을 입력해 주세요."))
            if !Me.uid().isEmpty && !st.locked {
                Button(I18n.t("상세 정보 입력")) { Task { await writeSpot() } }.buttonStyle(.ok).padding(.top, 10)
            }
        }.font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))
        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 26 - 8).padding(.vertical, 8)
    }
    private func delSpot() async {
        if !(await needEdit("정박지를 삭제합니다.")) { return }
        if !Berth.canDel(cur) {
            Say.tell(I18n.t("작성자와 운영자만 삭제할 수 있습니다"))
            return
        }
        let over = Berth.overSeed(cur)
        let nm0 = cur.s("name") ?? ""
        let msg = over ? I18n.tsub("'{name}'을 공공 자료로 되돌릴까요?", ["name": nm0]) + "\n\n" + I18n.t("입력하신 내용은 삭제되고, 공공 자료의 이름과 위치만 남습니다.")
            : I18n.tsub("'{name}' 을 지울까요?", ["name": nm0]) + "\n\n" + I18n.t("되돌릴 수 없습니다.")
        if !(await Say.ask(msg, ok: over ? I18n.t("되돌리기") : I18n.t("삭제"), warn: true)) { return }
        do {
            try await Berth.del(cur.id)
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
            Say.tell(I18n.t("이미 신고하신 장소입니다"))
            return
        }
        report = true
    }
    private func sendReport(_ why: String) async {
        var next = (cur.o["reports"] as? [String: Any]) ?? [:]
        next[Me.uid()] = why
        let n = next.count
        let patch: [String: Any] = ["reports": next, "reportN": n, "hidden": n >= Berth.HIDE_AT]
        do {
            try await Berth.edit(cur.id, patch)
            s = cur.with(patch)
            Say.tell(I18n.t("신고했습니다"), kind: "good")
        } catch {
            Say.tell(I18n.t("신고하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    // 화면을 먼저 바꾼다 (옛 앱 toggleLike)
    private func likeUI() async {
        if Me.needLogin("로그인해야 누를 수 있습니다") { return }
        let id = cur.id
        let was = Like.on("spots", id)
        let before = bLikeN(cur)
        s = cur.with(["likeN": max(0, before + (was ? -1 : 1))])
        Like.mark("spots", id, !was)
        do { try await Like.set("spots", id, !was) }
        catch {
            s = cur.with(["likeN": before])
            Like.mark("spots", id, was)
            Say.tell(I18n.t("반영하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    private func writeSpot() async {
        if !(await needEdit("정박지를 올리거나 수정합니다.")) { return }
        if Me.uid().isEmpty {
            Say.tell(I18n.t("로그인해야 올릴 수 있습니다"))
            return
        }
        if Bans.me != nil {
            Say.tell(Bans.notice())
            return
        }
        edit = true
    }
    private func writeCmt() async {
        if !(await needEdit("다녀온 이야기를 남깁니다.")) { return }
        if Me.uid().isEmpty {
            Say.tell(I18n.t("로그인해야 글을 남길 수 있습니다"))
            return
        }
        if Bans.me != nil {
            Say.tell(Bans.notice())
            return
        }
        comment = true
    }
    private func addCmt(_ c: [String: Any]) async {
        do {
            try await Cmt.add("spots", cur.id, c)
            cmts = (cmts ?? []) + [J(o: c)]
            s = cur.with(["cmtN": bCmtN(cur) + 1])
            Tr.shared.drop("spots", cur.id)
        } catch {
            Say.tell(I18n.t("등록하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
    private func delCmt(_ c: J) async {
        if !(await needEdit("다녀온 이야기를 삭제합니다.")) { return }
        if !(await Say.ask(I18n.t("이 글을 삭제할까요?"), ok: I18n.t("삭제"), warn: true)) { return }
        do {
            try await Cmt.del("spots", cur.id, c.id)
            Photos.drop(Photos.strs(c.o["photos"]) + Photos.strs(c.o["thumbs"]))
            cmts = (cmts ?? []).filter { $0.id != c.id }
            s = cur.with(["cmtN": max(0, bCmtN(cur) - 1)])
            Tr.shared.drop("spots", cur.id)
        } catch {
            Say.tell(I18n.t("삭제하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
}

// ── 정박지 신고 (옛 앱 reportSpot — 사유 하나만 고른다)
private struct BerthReportForm: View {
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
            }.padding(.horizontal, 36).padding(.vertical, 12) }   // 옛 .formBox 안 20 + #formBody 안 16
            .navigationTitle(I18n.t("정박지 신고"))
            .navigationBarTitleDisplayMode(.inline)
            // 옛 openForm — 맨 아래 [취소] [신고]
            .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: "신고", onOk: { onOk(why) }, onCancel: onClose) }
        }
    }
}

// ── 다녀온 이야기 쓰기 (옛 앱 writeSpotComment) — 사진은 셋까지
private struct BerthCmtForm: View {
    let onClose: () -> Void
    let onOk: ([String: Any]) -> Void
    @State private var text = ""
    @State private var err = ""
    @State private var shots: [String] = []
    @State private var busy = false
    @State private var photoMenu = false
    @State private var cam = false
    @State private var album = false
    @State private var items: [PhotosPickerItem] = []
    var body: some View {
        NavigationStack {
            ScrollView {
                // 옛 #formBody — #formSub · .frow
                VStack(alignment: .leading, spacing: 0) {
                    FormSub(text: "수심 · 바닥 · 접안 상태처럼 다음 사람에게 도움이 될 내용을 남겨 주세요")
                    FField(label: "내용", v: $text, ph: "언제 다녀오셨는지도 함께 입력해 주시면 좋습니다", multi: true, rows: 4, err: err, onImages: { take($0) })   // 옛 onFormPaste
                    // 옛 openForm 의 photos 칸 (label 「사진」 · 64 썸네일 · 번호 · ✕ · 「아직 사진이 없습니다」 · [+ 사진 추가])
                    FLabel(text: "사진").padding(.bottom, 5)
                    FormPhotos(list: shots, canAdd: shots.count < Berth.CMT_PH_MAX, onFiles: { take($0) }, onDel: { i in if shots.indices.contains(i) { shots.remove(at: i) } })
                    FHint()   // 옛 photos 칸 밑 .fhint
                    if busy { Text(I18n.t("사진 업로드 중…")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme)).padding(.top, 7) /* 옛 .fhint */ }
                }.padding(.horizontal, 36).padding(.vertical, 12)   // 옛 .formBox 안 20 + #formBody 안 16
            }
            .onChange(of: text) { _ in err = "" }
            .navigationTitle(I18n.t("다녀온 이야기"))
            .navigationBarTitleDisplayMode(.inline)
            // 옛 spotCmtWrite openForm — 맨 아래 [취소] [등록]
            .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: "등록", onOk: { save() }, onCancel: onClose, enabled: !busy) }
        }
        .confirmationDialog(I18n.tsub("+ 사진 추가 ({n}장)", ["n": shots.count]), isPresented: $photoMenu) {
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
    private func take(_ files: [Data]) {
        resizeEach(files) { url in shots = Array((shots + [url]).prefix(Berth.CMT_PH_MAX)) }
    }
    private func save() {
        if busy { return }
        let v = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if v.isEmpty && shots.isEmpty {
            err = I18n.t("내용을 입력해 주세요")
            return
        }
        // ★ 밖으로 나가는 글 — 여기서 거른다 (옛 앱 openForm filter)
        if !Pub.badOk([v]) { return }
        busy = true
        Task {
            var ph: [String] = []
            var th: [String] = []
            if !shots.isEmpty {
                let sto = await Photos.store(shots)
                if !sto.ok {
                    Say.tell(Photos.shortMsg(sto.dropped, "다녀온 이야기"))
                    busy = false
                    return
                }
                ph = sto.photos
                th = sto.thumbs
            }
            busy = false
            onOk(["id": Store.newId(), "by": Me.uid(), "byName": Me.name(), "text": v, "ts": News.isoNow(), "photos": ph, "thumbs": th])
        }
    }
}

// ── 수정 기록 (옛 앱 openSpotRevs · spotRevPeek · spotRevBack)
private struct BerthRevsView: View {
    let s0: J
    let onClose: () -> Void
    let onBack: (J) -> Void
    @ObservedObject private var st = Store.shared
    @State private var list: [J]?
    @State private var peek = ""
    @State private var cur: J?
    var body: some View {
        let now = Berth.revPick(cur ?? s0)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let l = list {
                        // 옛 .mrnone(text-align:left) — 12.5px #7C93A8 · 위 26 · 줄 1.7
                        ONone(s: I18n.t("수정할 때마다 버전이 하나씩 저장됩니다. 어느 버전으로든 되돌릴 수 있습니다.") + "\n" + I18n.t("글만 되돌립니다. 사진과 위치는 그대로 유지됩니다."), left: true)
                        if l.isEmpty { ONone(s: I18n.t("아직 수정된 적이 없습니다."), left: true) }
                        ForEach(Array(l.enumerated()), id: \.offset) { it in
                            revRow(l, it.offset, it.element, now)
                            Rectangle().fill(OldColor.of(0x12283E, st.theme)).frame(height: 1)     // 옛 .cmt 아래 선
                        }
                    } else {
                        ONone(s: I18n.t("불러오는 중…"), left: true)
                    }
                    Spacer().frame(height: 30)
                }.padding(.horizontal, 20)   // 옛 #mrPanel 안 여백 14px 20px
            }
            .navigationTitle(I18n.t("수정 기록"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("돌아가기"), action: onClose) } }
        }
        .modifier(LookRoot(theme: st.theme, size: st.size))
        .task { list = ((try? await Berth.revList(s0.id)) ?? []).sorted { ($0.s("ts") ?? "") < ($1.s("ts") ?? "") } }
    }
    @ViewBuilder private func revRow(_ l: [J], _ i: Int, _ r: J, _ now: [String: Any]) -> some View {
        let changed = i > 0 ? Berth.revDiff(l[i - 1], r) : []
        let open = peek == r.id
        let same = Berth.revDiff(r, J(o: now)).isEmpty
        let lk = st.theme
        // 옛 openSpotRevs — 버전마다 .cmt{padding 10 14} · .cmthead{#8ab4d8 12.5px 600 · 사이 8; span #93AABD 400} · .cmtbody{#dfe8f2 14px 1.6 · 위 4}
        //   · .mrrow{사이 8; padding 6 12 10} [자세히/접기](.minib.blu) · [이 버전 복원하기](.minib.edt) · 펼치면 .postbody
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(I18n.tsub("{n}번째 버전", ["n": i + 1])).font(.bt(size: 12.5, weight: .bold)).foregroundStyle(OldColor.of(0x8AB4D8, lk))
                Text(r.s("byName") ?? "").font(.bt(size: 12.5, weight: .semibold)).foregroundStyle(OldColor.of(0x8AB4D8, lk))
                Text(String((r.s("ts") ?? "").prefix(10))).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x93AABD, lk))
                if same { OChip(s: I18n.t("최신 버전")) }
            }
            let body0 = i == 0 ? I18n.t("처음 올린 버전입니다.") : !changed.isEmpty ? I18n.tsub("변경된 부분: {what}", ["what": changed.joined(separator: " · ")])
                 : I18n.t("글은 변경되지 않았습니다.")
            let memo = (r.s("memo") ?? "").isEmpty ? "" : "\n" + I18n.t(r.s("memo") ?? "")
            Text(body0 + memo).font(.bt(size: 14)).lineSpacing(14 * 0.6 - 4).foregroundStyle(OldColor.of(0xDFE8F2, lk)).padding(.top, 4)
            HStack(spacing: 8) {
                Button(open ? I18n.t("접기") : I18n.t("자세히")) { peek = open ? "" : r.id }.buttonStyle(MiniStyle(blu: true))
                if !same { Button(I18n.t("이 버전 복원하기")) { Task { await back(r, i + 1) } }.buttonStyle(MiniStyle()) }
            }.padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 10)   // 옛 .mrrow style="padding:6px 12px 10px"
            if open {
                // 옛 .postbody — 안 14 · 14.5px · 줄 1.7 · #dfe8f2, b 700 var(--th)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Berth.REV_FIELDS.filter { $0 != "lowTide" && $0 != "depthFrom" }, id: \.self) { k in
                        let txt = fieldText(r.o[k])
                        if !txt.isEmpty {
                            (Text(I18n.t(Berth.REV_LABEL[k] ?? k)).bold().foregroundColor(OldColor.of(0xF1F7FC, lk)) + Text(" — " + txt).foregroundColor(OldColor.of(0xDFE8F2, lk)))
                                .font(.bt(size: 14.5)).lineSpacing(14.5 * 0.7 - 4)
                        }
                    }
                }.padding(14)
            }
        }.padding(.horizontal, 14).padding(.vertical, 10)   // 옛 .cmt padding 10px 14px
    }
    private func fieldText(_ v: Any?) -> String {
        guard let v, !(v is NSNull) else { return "" }
        if let a = v as? [Any] { return a.compactMap { $0 as? String }.joined(separator: " · ") }
        if let o = v as? [String: Any] { return o.filter { Pub.truthy($0.value) }.keys.sorted().joined(separator: " · ") }
        return Berth.numStr(v) ?? ""
    }
    private func back(_ r: J, _ n: Int) async {
        if !(await needEdit("정박지를 이전 버전으로 되돌립니다.")) { return }
        if Me.uid().isEmpty {
            Say.tell(I18n.t("로그인해야 올릴 수 있습니다"))
            return
        }
        if Bans.me != nil {
            Say.tell(Bans.notice())
            return
        }
        let q = I18n.tsub("{n}번째 버전으로 되돌릴까요?", ["n": n]) + "\n\n" + I18n.t("글만 되돌립니다. 사진과 위치는 그대로 유지됩니다.") + "\n" + I18n.t("되돌린 내용도 새 버전으로 저장됩니다.")
        if !(await Say.ask(q, ok: I18n.t("되돌리기"))) { return }
        var m = (cur ?? s0).o
        Berth.revPick(r).forEach { m[$0.key] = $0.value }
        m["seed"] = nil
        m["plan"] = nil
        m["kw"] = Kw.of(m["name"] as? String, m["byName"] as? String, m["region"] as? String)
        do {
            try await Berth.put(m)
            let body = J(o: m)
            let memo = I18n.tsub("{n}번째 버전으로 되돌렸습니다.", ["n": n])
            if let kept = await Berth.revKeep(body.id, body, memo) { list = (list ?? []) + [kept] }
            cur = body
            onBack(body)
            Say.tell(memo, kind: "good")
        } catch {
            Say.tell(I18n.t("되돌리지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
        }
    }
}

// ── 올리기 · 고치기 (옛 앱 writeSpot · spotPickPlace · spotUseGPS · spotPlaceNext · spotForm · spotSet · spotDir · spotFac · spotKeep · spotPhoto · spotSave)
private struct BerthWriteView: View {
    let s: J?
    let onClose: () -> Void
    let onSaved: (J) -> Void
    @ObservedObject private var st = Store.shared
    @State private var lat: Double?
    @State private var lon: Double?
    @State private var step: String
    @State private var name: String
    @State private var kind: String
    @State private var open: [String]
    @State private var depth: String
    @State private var lowTide: Bool
    @State private var depthFrom: [String: Any]?
    @State private var bottom: String
    @State private var tideNote: String
    @State private var fac: Set<String>
    @State private var fee: String
    @State private var tel: String
    @State private var note: String
    @State private var photos: [String]
    @State private var errName = ""
    @State private var busy = false
    @State private var photoMenu = false
    @State private var cam = false
    @State private var album = false
    @State private var items: [PhotosPickerItem] = []
    private let move: Bool
    init(s: J?, onClose: @escaping () -> Void, onSaved: @escaping (J) -> Void) {
        self.s = s
        self.onClose = onClose
        self.onSaved = onSaved
        let mv = Berth.canMove(s)
        move = mv
        _lat = State(initialValue: s?.n("lat"))
        _lon = State(initialValue: s?.n("lon"))
        // ★ 자리를 옮길 수 없거나 이미 자리가 있으면 바로 칸으로 간다 (옛 앱 writeSpot)
        _step = State(initialValue: (!mv || (s?.n("lat") != nil && s?.n("lon") != nil)) ? "form" : "pick")
        _name = State(initialValue: s?.s("name") ?? "")
        _kind = State(initialValue: s?.s("kind") ?? "")
        _open = State(initialValue: Berth.opens(s))
        _depth = State(initialValue: Berth.numStr(s?.o["depth"]) ?? "")
        _lowTide = State(initialValue: (s?.o["lowTide"] as? Bool) == true)
        _depthFrom = State(initialValue: s?.o["depthFrom"] as? [String: Any])
        _bottom = State(initialValue: s?.s("bottom") ?? "")
        _tideNote = State(initialValue: s?.s("tideNote") ?? "")
        _fac = State(initialValue: Set(Berth.FAC.map { $0.k }.filter { Pub.truthy(Berth.facs(s)[$0]) }))
        _fee = State(initialValue: s?.s("fee") ?? "")
        _tel = State(initialValue: s?.s("tel") ?? "")
        _note = State(initialValue: s?.s("note") ?? "")
        _photos = State(initialValue: Photos.strs(s?.o["photos"]))
    }
    var body: some View {
        Group {
            if step == "pick" {
                BerthPickView(cur: lat.flatMap { la in lon.map { LL(lat: la, lon: $0) } }, onCancel: onClose) { p in
                    lat = p.lat
                    lon = p.lon
                    step = "form"
                }
            } else if step == "depth", let la = lat, let lo = lon {
                BerthDepthView(lat: la, lon: lo, cur: Double(depth.trimmingCharacters(in: .whitespaces)), onCancel: { step = "form" }) { out, from in
                    depth = out
                    lowTide = true
                    depthFrom = from
                    step = "form"
                }
            } else {
                form
            }
        }
        .modifier(LookRoot(theme: st.theme, size: st.size))
    }
    private var form: some View {
        NavigationStack {
            ScrollView {
                // 옛 spotForm — .fhint · .mrrow(MrRowV · 바탕 없는 칸) · .ghead 묶음 이름 · .fchips 의 .tchip(줄바꿈) · .frow 한마디 · .fchip
                VStack(alignment: .leading, spacing: 0) {
                    if move { Button(I18n.t("← 위치")) { step = "pick" } }
                    Text(I18n.t("올린 글은 누구나 볼 수 있습니다. 이름·연락처를 입력하시면 함께 공개됩니다. 올린 뒤에도 직접 삭제할 수 있습니다."))
                        .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme))   // 옛 .fhint
                    if !move { Text(I18n.t("위치(핀)는 운영자만 옮길 수 있습니다. 위치가 틀렸다면 다녀온 이야기로 알려 주세요.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)) }   // 옛 .mrnone 왼쪽
                    mrField("이름", "예: 안도항 물양장", $name, err: errName)
                    MrRowV(label: I18n.t("종류"), look: Store.shared.theme) { EmptyView() } under: { EmptyView() }
                    FlowWrap(sp: 6) {
                        ForEach(Berth.KINDS, id: \.v) { k in
                            Button(I18n.t(k.name)) { kind = kind == k.v ? "" : k.v }.buttonStyle(OldTab(on: (kind.isEmpty ? "port" : kind) == k.v, look: Store.shared.theme))   // 옛 .tchip
                        }
                    }.padding(.bottom, 8)
                    Text(I18n.t("바람막이")).font(.bt(size: 13, weight: .heavy)).kerning(0.04 * 13).foregroundStyle(OldColor.of(0xC4C8CD, Store.shared.theme)).padding(.top, 16).padding(.bottom, 4)   // 옛 .ghead b
                    Text(Rich.safe(I18n.t("여기서 <b>트여 있는</b> 방향을 눌러 주세요. 그 방향에서 바람이 불면 배가 흔들리거나 위험합니다."))).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
                    FlowWrap(sp: 6) {
                        ForEach(Berth.DIRS, id: \.self) { d in
                            Button(I18n.t(Berth.DIR_KO[d] ?? d)) { open = open.contains(d) ? open.filter { $0 != d } : open + [d] }
                                .buttonStyle(OldTab(on: open.contains(d), look: Store.shared.theme))
                        }
                    }.padding(.top, 8).padding(.bottom, 10)
                    Text(I18n.t("수심과 바닥")).font(.bt(size: 13, weight: .heavy)).kerning(0.04 * 13).foregroundStyle(OldColor.of(0xC4C8CD, Store.shared.theme)).padding(.top, 16).padding(.bottom, 4)   // 옛 .ghead b
                    // 옛 .mrrow — 수심 [90] m · .tchip 저조위 기준
                    MrRowV(label: I18n.t("수심"), look: Store.shared.theme) {
                        MrText(ph: "", text: $depth, kb: .decimalPad).frame(width: 90)
                        Text(verbatim: "m").foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme))
                        Button(I18n.t("저조위 기준")) { lowTide.toggle() }.buttonStyle(OldTab(on: lowTide, look: Store.shared.theme)).padding(.leading, 8)
                        Spacer(minLength: 0)
                    } under: { EmptyView() }
                    Button { step = "depth" } label: { Text(I18n.t("수심계로 측정한 값을 입력하면 저조위 기준으로 환산합니다")).multilineTextAlignment(.center).frame(maxWidth: .infinity) }
                        .buttonStyle(.mr)
                    if let f = depthFrom {
                        Text(I18n.tsub("측정값 {raw}m에서 당시 조위 {tide}m를 뺐습니다 · {spot} 조위 기준",
                                       ["raw": Berth.numStr(f["raw"]) ?? "", "tide": Berth.numStr(f["tide"]) ?? "", "spot": Val.str(f["spot"])]))
                            .font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x46B87C, Store.shared.theme))   // 옛 .mrnone #46B87C
                    } else {
                        (Text(Rich.safe(I18n.t("우리나라 바다는 조차가 큽니다. 수심계 값은 <b>측정한 시점</b> 기준이라 그대로 입력하면 저조 때 좌초할 수 있습니다.")))
                         + Text("\n" + I18n.t("해도에서 저조위 기준 수심을 이미 알고 계시면 그 값을 입력하고 칩을 켜 주세요.")))
                            .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
                    }
                    MrRowV(label: I18n.t("바닥"), look: Store.shared.theme) { EmptyView() } under: { EmptyView() }
                    FlowWrap(sp: 6) {
                        ForEach(Berth.BOTTOM, id: \.self) { v in
                            Button(I18n.t(v)) { bottom = bottom == v ? "" : v }.buttonStyle(OldTab(on: bottom == v, look: Store.shared.theme))
                        }
                    }.padding(.bottom, 8)
                    mrField("물때", "예: 중조 이상에만 접안", $tideNote)
                    Text(I18n.t("시설")).font(.bt(size: 13, weight: .heavy)).kerning(0.04 * 13).foregroundStyle(OldColor.of(0xC4C8CD, Store.shared.theme)).padding(.top, 16).padding(.bottom, 4)   // 옛 .ghead b
                    FlowWrap(sp: 6) {
                        ForEach(Berth.FAC, id: \.k) { f in
                            Button(I18n.t(f.name)) { if fac.contains(f.k) { fac.remove(f.k) } else { fac.insert(f.k) } }
                                .buttonStyle(OldTab(on: fac.contains(f.k), look: Store.shared.theme))
                        }
                    }.padding(.bottom, 8)
                    mrField("요금", "예: 하루 3만원 / 무료", $fee)
                    MrRowV(label: I18n.t("연락처"), look: Store.shared.theme) { MrText(ph: "예: 061-000-0000", text: $tel, kb: .phonePad) } under: { EmptyView() }
                    FField(label: "한마디", v: $note, ph: "다녀와서 알게 된 것을 입력해 주세요", multi: true, rows: 4).padding(.top, 9)   // 옛 .frow
                    if Berth.canPhoto(s) {
                        ForEach(Array(photos.enumerated()), id: \.offset) { it in
                            ZStack(alignment: .topTrailing) {
                                PhotoImg(src: it.element, want: 800, crop: false).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 8))
                                Button("✕") { photos.remove(at: it.offset) }.buttonStyle(.mr).padding(6)
                            }
                        }
                        Button(I18n.tsub("+ 사진 추가 ({n}장)", ["n": photos.count])) { photoMenu = true }.buttonStyle(FChipStyle(look: Store.shared.theme)).padding(.top, 8)   // 옛 .fchip
                    } else {
                        Text(I18n.t("사진은 올린 분과 운영자만 변경할 수 있습니다.")).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).padding(.top, 8)   // 옛 .mrm #7b8794
                    }
                    if busy { Text(I18n.t("사진 업로드 중…")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme)).padding(.top, 7) /* 옛 .fhint */ }
                    Spacer().frame(height: 30)
                }.padding(.horizontal, 16).padding(.top, 8)
            }
            .onChange(of: name) { _ in errName = "" }
            .onChange(of: depth) { v in
                let clean = v.filter { $0.isNumber || $0 == "." }
                if clean != v { depth = clean }
                // ★ 손으로 고치면 환산한 근거는 버린다 (옛 앱 spotKeep)
                if let f = depthFrom, clean.trimmingCharacters(in: .whitespaces) != (Berth.numStr(f["out"]) ?? "") { depthFrom = nil }
            }
            .navigationTitle(I18n.t(s != nil ? "정박지 수정" : "정박지 올리기"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button { save() } label: { Text(I18n.t("올리기")).fontWeight(.heavy) }.buttonStyle(OldTab(on: true, look: Store.shared.theme)).disabled(busy) }   // 옛 .tab.on.nvsave
            }
        }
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
    private func field(_ label: String, _ ph: String, _ v: Binding<String>, err: String = "") -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(I18n.t(label)).font(.bt(size: 13)).foregroundStyle(Sem.cur.muted)
            TextField(I18n.t(ph), text: v).font(.bt(size: 16)).textFieldStyle(.oldBox)
            if !err.isEmpty { Text(err).font(.bt(size: 13)).foregroundStyle(Sem.cur.red) }
        }
    }
    // 옛 .mrrow — 왼쪽 .mrlbl · 오른쪽 칸 (#mrPanel.full input)
    private func mrField(_ label: String, _ ph: String, _ v: Binding<String>, err: String = "") -> some View {
        MrRowV(label: I18n.t(label), look: Store.shared.theme) {
            MrText(ph: ph, text: v)
        } under: {
            if !err.isEmpty { Text(err).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0xE4756A, Store.shared.theme)) }
        }
    }
    // 용량 때문에 넉 장까지 (옛 앱 spotPhoto)
    private func take(_ files: [Data]) {
        resizeEach(files) { url in photos = Array((photos + [url]).prefix(4)) }
    }
    private func save() {
        if busy { return }
        let nm0 = name.trimmingCharacters(in: .whitespaces)
        if nm0.isEmpty {
            errName = I18n.t("이름을 입력해 주세요")
            return
        }
        guard let la = lat, let lo = lon else {
            Say.tell(I18n.t("위치를 먼저 지정해 주세요"))
            return
        }
        if !Pub.badOk([nm0, note]) { return }
        busy = true
        let old = s
        // 자리를 옮길 수 없으면 옛 자리를 그대로 둔다
        let keep = old != nil && !Berth.canMove(old) && old?.n("lat") != nil
        let pla = keep ? (old?.n("lat") ?? la) : la
        let plo = keep ? (old?.n("lon") ?? lo) : lo
        let oldRegion = old?.s("region") ?? ""
        let rp = News.regionOfPoint(pla, plo)
        let region = !rp.isEmpty ? rp : ((!oldRegion.isEmpty && !Talk.REGIONS.contains(oldRegion)) ? oldRegion : "")
        let byName0 = old?.s("byName") ?? ""
        let byName = byName0.isEmpty ? Me.name() : byName0
        let by0 = old?.s("by") ?? ""
        let ts0 = old?.s("ts") ?? ""
        var facO: [String: Any] = [:]
        for f in Berth.FAC where fac.contains(f.k) { facO[f.k] = true }
        Task {
            var ph: [String]
            var th: [String]
            if let old, !Berth.canPhoto(old) {
                ph = Photos.strs(old.o["photos"])
                th = Photos.strs(old.o["thumbs"])
            } else {
                let sto = await Photos.store(Array(photos.prefix(4)))
                if !sto.ok {
                    Say.tell(Photos.shortMsg(sto.dropped, "한 자리"))
                    busy = false
                    return
                }
                ph = sto.photos
                th = sto.thumbs
            }
            let body: [String: Any] = [
                "id": old?.id ?? Berth.newId(),
                "name": nm0, "kind": kind.isEmpty ? "port" : kind,
                "lat": pla, "lon": plo, "region": region,
                "open": open, "depth": depth.trimmingCharacters(in: .whitespaces), "lowTide": lowTide,
                "depthFrom": depthFrom.map { $0 as Any } ?? NSNull(), "bottom": bottom, "tideNote": tideNote.trimmingCharacters(in: .whitespaces),
                "fac": facO, "fee": fee.trimmingCharacters(in: .whitespaces), "tel": tel.trimmingCharacters(in: .whitespaces),
                "note": note.trimmingCharacters(in: .whitespacesAndNewlines),
                "photos": ph, "thumbs": th,
                "likeN": old.map { bLikeN($0) } ?? 0,
                "by": by0.isEmpty ? Me.uid() : by0, "byName": byName,
                "ts": ts0.isEmpty ? News.isoNow() : ts0,
                "reports": (old?.o["reports"] as? [String: Any]) ?? [String: Any](),
                "reportN": Int(Pub.num(old?.o["reportN"]) ?? 0),
                "hidden": Berth.isHidden(old),
                // ★ 찾기용 조각. 이것이 없으면 서버에서 영영 안 찾힌다
                "kw": Kw.of(nm0, byName, region)]
            do {
                try await Berth.put(body)
                Loc.lgAdd("제공", "정박지 위치를 커뮤니티에 올림")
                let j = J(o: body)
                await Berth.revKeep(j.id, j, old != nil ? "" : "처음 올린 버전입니다.")
                onSaved(j)
            } catch {
                Say.tell(I18n.t("올리지 못했습니다.\n\n") + error.localizedDescription, kind: "bad")
            }
            busy = false
        }
    }
}

// ── 위치 지정 (옛 앱 spotPickPlace · spotUseGPS · spotPlaceNext) — 홈포트 고르기와 같은 지도
private struct BerthPickView: View {
    let cur: LL?
    let onCancel: () -> Void
    let onNext: (LL) -> Void
    @StateObject private var st = SeaMapState()
    @StateObject private var gate = FixGate("정박지 위치 지정")
    @State private var picked: LL? = nil
    @State private var err: String? = nil
    @State private var started = false
    private func gps(_ quiet: Bool) {
        gate.fix(quiet, 0) { ll in
            if let ll {
                let p = LL(lat: fix5(ll.lat), lon: fix5(ll.lon))
                st.pickAt(p, 14)
                picked = p
            } else if !quiet {
                err = I18n.t("위치를 가져오지 못했습니다.")
            }
        }
    }
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                HStack {
                    Button(I18n.t("취소"), action: onCancel)
                    Text(I18n.t("위치 지정")).fontWeight(.bold).frame(maxWidth: .infinity)
                    Button(I18n.t("다음으로")) {
                        if let p = picked { onNext(p) } else { Say.tell(I18n.t("지도를 눌러 위치를 지정해 주세요")) }
                    }
                }.padding(12)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        SeaMap(st: st, pickMode: true, onPick: { picked = $0 }).frame(height: geo.size.height * 0.48)
                        Text(I18n.t("지도를 누르면 그 위치가 지정됩니다 · 끌어서 이동 · 두 손가락으로 확대") + "\n" + I18n.t("배를 대는 위치에 최대한 가깝게 표시해 주세요."))
                            .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 18)   // 옛 .mrnone 왼쪽
                        if let e = err { Text(e).foregroundStyle(Sem.cur.red) }
                        Button {
                            err = nil
                            gps(false)
                        } label: { Text(I18n.t("현재 위치로")).font(.bt(size: 16)).frame(minHeight: 52) }
                            .buttonStyle(.mr).frame(maxWidth: .infinity)
                        Spacer(minLength: 40)
                    }.padding(.horizontal, 12)
                }
            }
        }
        .onAppear {
            if started { return }
            started = true
            picked = cur
            st.pick = cur
            if let c = cur { st.go(c.lat, c.lon, fitView([c], 360, 300).z) } else { gps(true) }
        }
        .loginAsk(gate)
    }
}

// ── 수심 환산 (옛 앱 spotDepthCalc · spotDepthAdj · spotDepthTime · spotDepthNow · spotDepthApply)
//   저조위 기준 = 잰 수심 − 그 시각 조위. 사람이 넣을 것은 '잰 값' 하나뿐이다.
private struct BerthDepthView: View {
    let lat: Double
    let lon: Double
    let onCancel: () -> Void
    let onApply: (String, [String: Any]) -> Void
    @ObservedObject private var wx = Wx.shared
    @ObservedObject private var hcj = HcJs.shared
    @State private var raw: Double
    @State private var ts = Date().timeIntervalSince1970 * 1000
    @State private var loading = true
    init(lat: Double, lon: Double, cur: Double?, onCancel: @escaping () -> Void, onApply: @escaping (String, [String: Any]) -> Void) {
        self.lat = lat
        self.lon = lon
        self.onCancel = onCancel
        self.onApply = onApply
        _raw = State(initialValue: (cur.map { $0.isFinite && $0 > 0 } ?? false) ? cur! : 3)
    }
    private func r1(_ v: Double) -> String { String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), v) }
    private func nowMs() -> Double { Date().timeIntervalSince1970 * 1000 }
    var body: some View {
        let _ = wx.tide
        let _ = hcj.ver
        let ta = Berth.tideAtPlace(lat, lon, ts)
        let low = ta.flatMap { Berth.lowTideDepth(raw, $0.v) }
        let col: Color = OldColor.of(low == nil ? 0x7B8794 : (low! < 1 ? 0xF05B52 : (low! < 2 ? 0xE8B33C : 0x46B87C)), Store.shared.theme)
        let d = Date(timeIntervalSince1970: ts / 1000)
        let c = Calendar.current.dateComponents([.month, .day, .hour, .minute], from: d)
        let wtxt = "\(c.month ?? 0)/\(c.day ?? 0) " + String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if loading {
                        ONone(s: I18n.t("물때 정보를 불러오는 중…"))
                    } else {
                        (Text(Rich.safe(I18n.t("수심계 값은 <b>측정한 시점의 수위 기준</b>입니다. 만조 때 측정한 값을 그대로 입력하면 저조 때 좌초할 수 있습니다.")))
                         + Text("\n" + I18n.t("측정값과 측정 시각을 입력하면 그 시각")) + Text(I18n.t("조위를 빼서")).fontWeight(.bold) + Text(" " + I18n.t("저조위 기준으로 환산합니다.")))
                            .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 26)   // 옛 .mrnone 왼쪽
                        OldGHead(name: I18n.t("수심계 표시값"))
                        HStack(spacing: 6) {
                            Spacer(minLength: 0)
                            stepBtn("−1") { raw = (max(0, raw - 1) * 10).rounded() / 10 }
                            stepBtn("−0.1") { raw = (max(0, raw - 0.1) * 10).rounded() / 10 }
                            Text(Oth.nU(r1(raw), "m")).font(.bt(size: 26, weight: .bold)).frame(minWidth: 88)
                            stepBtn("+0.1") { raw = ((raw + 0.1) * 10).rounded() / 10 }
                            stepBtn("+1") { raw = ((raw + 1) * 10).rounded() / 10 }
                            Spacer(minLength: 0)
                        }.padding(.vertical, 7)   // 옛 .mrrow margin 7
                        OldGHead(name: I18n.t("측정 시각"))
                        HStack(spacing: 6) {
                            Spacer(minLength: 0)
                            // 앞날은 못 잰다 — 지금보다 뒤로는 안 간다
                            stepBtn(I18n.t("−1시간")) { ts = min(nowMs(), ts - 3_600_000) }
                            stepBtn(I18n.t("−10분")) { ts = min(nowMs(), ts - 600_000) }
                            Text(wtxt).fontWeight(.bold).lineLimit(1).frame(minWidth: 88)
                            stepBtn(I18n.t("+10분")) { ts = min(nowMs(), ts + 600_000) }
                            stepBtn(I18n.t("+1시간")) { ts = min(nowMs(), ts + 3_600_000) }
                            Spacer(minLength: 0)
                        }.padding(.vertical, 7)   // 옛 .mrrow margin 7
                        HStack {
                            Spacer()
                            Button(I18n.t("현재 시각")) { ts = nowMs() }.buttonStyle(.mr)
                            Spacer()
                        }.padding(.vertical, 7)
                        OldGHead(name: I18n.t("환산"))
                        if let ta {
                            (Text(I18n.t("가까운 조위관측소")) + Text(Names.nameFor(ta.spot)).fontWeight(.bold) + Text(" · \(Int(ta.dist.rounded()))km\n")
                             + Text(I18n.tsub("측정값 {raw}m에서 그 시각의 조위 {v}m를 뺍니다.", ["v": String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), ta.v), "raw": r1(raw)])))
                                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 26)   // 옛 .mrnone 왼쪽
                            if ta.dist > 50 {
                                Text(I18n.tsub("가장 가까운 조위관측소가 {km}km 떨어져 있습니다. 해도 수심과 함께 확인해 주세요.", ["km": Int(ta.dist.rounded())]))
                                    .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0xE8B33C, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 26)   // 옛 .mrnone 왼쪽 #E8B33C
                            }
                            Text(I18n.tsub("저조위 기준 {v}", ["v": low == nil ? "—" : Oth.nU(r1(low!), "m")])).font(.bt(size: 30, weight: .bold))
                                .foregroundStyle(col).frame(maxWidth: .infinity).padding(.vertical, 7)
                            if let low, low < 0 { Text(I18n.t("계산 결과가 0보다 작습니다. 측정값이나 측정 시각을 다시 확인해 주세요.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).multilineTextAlignment(.center).foregroundStyle(OldColor.of(0xF05B52, Store.shared.theme)).frame(maxWidth: .infinity).padding(.top, 26) }   // 옛 .mrnone #F05B52
                        } else {
                            (Text(Rich.safe(I18n.t("이 위치·이 시각은 조위 자료가 없어 <b>환산할 수 없습니다</b>.")))
                             + Text("\n" + I18n.t("관측소 자료가 없는 해역이거나, 측정 시각이 자료 기간을 벗어났습니다. 임의의 값을 넣으면 좌초 위험이 있어 비워 둡니다."))
                             + Text("\n" + I18n.t("수심을 직접 입력하고, 기준을 아시면 '저조위 기준'을 눌러 주세요.")))
                                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0xF05B52, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 26)   // 옛 .mrnone 왼쪽 #F05B52
                        }
                    }
                    Spacer().frame(height: 24)
                }.padding(.horizontal, 14)
            }
            .navigationTitle(I18n.t("수심 환산"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onCancel) }
                ToolbarItem(placement: .confirmationAction) { Button { apply() } label: { Text(I18n.t("적용")).fontWeight(.heavy) }.buttonStyle(OldTab(on: low != nil, look: Store.shared.theme)).disabled(low == nil) }   // 옛 .tab.nvsave (값이 있을 때만 .on)
            }
        }
        .task {
            if wx.tide == nil { await wx.loadTide() }
            loading = false
            // 관 물때표가 없으면 조화상수 셈을 부탁한다 (옛 tideAtPlace 의 둘째 갈래)
            if !hcj.tried(lat, lon) { await hcj.want(lat, lon) }
        }
    }
    private func stepBtn(_ label: String, _ f: @escaping () -> Void) -> some View {
        Button(label, action: f).buttonStyle(.mr).frame(minWidth: 52)
    }
    private func apply() {
        guard let t0 = Berth.tideAtPlace(lat, lon, ts), let l = Berth.lowTideDepth(raw, t0.v) else {
            Say.tell(I18n.t("조위 자료가 없어 환산할 수 없습니다.\n\n수심을 직접 입력해 주세요."))
            return
        }
        if l < 0 {
            Say.tell(I18n.t("환산값이 0보다 작습니다.\n\n측정값이나 측정 시각을 다시 확인해 주세요."))
            return
        }
        let out = Oth.jsNum(l)
        onApply(out, ["raw": raw, "tide": (t0.v * 100).rounded() / 100, "spot": t0.spot, "out": out, "ts": Track.iso(Int64(ts))])
    }
}
