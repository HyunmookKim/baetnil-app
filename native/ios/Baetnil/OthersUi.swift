import Foundation
import SwiftUI

// ★ 남의 배 탭 · 커뮤니티 › 배 둘러보기 · 배 페이지 · 신고 · 숨긴 배 · 차단한 사람 화면.
//   옛 앱 openExplore · exploreRowsHtml · expRowsHtml · paintBoatPage · boatPageBody · reportBoat · openHidden · openMuted · askJoin 그대로.
//   안드로이드 OthersUi.kt 와 같다.

/// 옛 앱 .chip · .chip.notice · .chip.good — 남의 배 화면 곳곳에 쓴다
struct OChip: View {
    let s: String; var kind = ""
    var body: some View {
        if kind == "dlate" || kind == "dsoon" {
            // 옛 renderContacts 문서 줄 — 「{n}일 지남」(빨강 바탕 흰 글) · 「{n}일 남음」(노랑 바탕 검은 글), 글자에 박은 색이라 테마와 상관없다
            Text(s).font(.bt(size: 11, weight: .heavy)).lineLimit(1)
                .foregroundStyle(kind == "dlate" ? Color.white : Color(red: 0x1B / 255, green: 0x1B / 255, blue: 0x1B / 255))
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(kind == "dlate" ? Color(red: 0xF0 / 255, green: 0x5B / 255, blue: 0x52 / 255) : Color(red: 0xE8 / 255, green: 0xB3 / 255, blue: 0x3C / 255), in: Capsule())
                .fixedSize()
        } else { chip }
    }
    // 옛 마지막 규칙 — .chip{border:none; 11px; weight 500; padding 3px 9px; 바탕 rgba(9,24,39,.62); 글 var(--tm) #8AA0B4;
    //   box-shadow inset 1px rgba(255,255,255,.09)} · .nchip 도 같음 · .chip.late/.notice/.good/… 는 바탕·글색만 제 것
    private var chip: some View {
        let look = Store.shared.theme
        let fg: Int = kind == "notice" ? 0xFFE0B0 : (kind == "late" || kind == "engoff") ? 0xFF9A8A
            : (kind == "good" || kind == "engon") ? 0x7AEFAA : kind == "mute" ? 0x7B8794 : kind == "who" ? 0x9ED0F5 : kind == "yel" ? 0xE8B33C : kind == "warn" ? 0xD9AE63 : 0x8AA0B4   // yel — 옛 style="color:#E8B33C" (재고 부족)
        let bg: Color = kind == "notice" ? OldColor.of(0x7A5A2A, look) : kind == "late" ? OldColor.of(0x7A3A30, look)
            : kind == "good" ? OldColor.of(0x17453A, look) : (kind == "engon" || kind == "who") ? OldColor.of(0x14304A, look)
            : kind == "engoff" ? OldColor.of(0x2A1A1A, look) : kind == "mute" ? OldColor.of(0x1A2430, look) : kind == "warn" ? OldColor.of(0x3A2A18, look) : OldColor.of(0x091827, 0.62, look)   // warn — 옛 .chip.warn{#3A2A18 · var(--yel)}
        return Text(s).font(.bt(size: 11, weight: .medium)).foregroundStyle(OldColor.of(fg, look)).lineLimit(1)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(bg, in: Capsule())
            .overlay(Capsule().strokeBorder(OldColor.of(0xFFFFFF, 0.09, look), lineWidth: 1))
            .fixedSize()
    }
}
// 옛 .mrnone (마지막 규칙) — 12.5px #7C93A8 · 가운데 · 위 26 · 줄 1.7. left 는 style="text-align:left"
struct ONone: View {
    let s: String
    var left = false
    var body: some View {
        Text(s).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).lineSpacing(4)
            .multilineTextAlignment(left ? .leading : .center)
            .frame(maxWidth: .infinity, alignment: left ? .leading : .center).padding(.top, 26).padding(.bottom, 4)
    }
}
struct SearchBox: View {
    let ph: String; @Binding var q: String
    var body: some View {
        // ★ 2026-12-17 #98 사진 대조 — .roundedBorder 는 어두운 테마에서 검은 상자가 됐다. 옛 앱 .qbox input 그대로:
        //   앞에 돋보기, 바탕 rgba(0,0,0,.30), 테두리 1px rgba(255,255,255,.10), 모서리 13 (흰색 테마는 btLook light() 값)
        let light = !Sem.cur.dark
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").font(.bt(size: 15)).foregroundStyle(OldColor.of(0x93AABD, Store.shared.theme))   // 옛 .qbox 돋보기 stroke #93AABD
            // prompt 는 Text 여야 한다 — Text 를 돌려주는 foregroundStyle 은 iOS 17 부터라 foregroundColor (빌드 #102 실패)
            TextField("", text: $q, prompt: Text(ph).foregroundColor(OldColor.of(0x8AA0B4, Store.shared.theme)))   /* 옛 .qbox ::placeholder #8AA0B4 */.font(.bt(size: 16)).autocorrectionDisabled()
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: 13).fill(light ? Color(hex: 0xFAFAFA).opacity(0.30) : Color.black.opacity(0.30)))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(light ? Color(hex: 0x010101).opacity(0.10) : Color.white.opacity(0.10), lineWidth: 1))
    }
}

/// 배 페이지를 어디서 어느 자리로 여나 (옛 앱 expJump)
struct BoatOpen: Identifiable { let id = UUID(); let boatId: String; var sec = ""; var rid = "" }

// ── 남의 배 탭 (옛 앱 expKind = expSub)
struct OthersView: View {
    let kind: String
    @ObservedObject private var ex = Explore.shared
    @ObservedObject private var hide = Hide.shared
    @ObservedObject private var st = Store.shared
    @State private var q = ""
    @State private var open: BoatOpen?
    @State private var write: CalOpen?
    private static let PH = ["voyage": "항구 · 배 이름으로 찾기", "maint": "정비 항목 · 계통으로 찾기", "review": "제품 · 제조사 · 종류로 찾기", "boatrv": "제조사 · 모델로 찾기"]
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                SearchBox(ph: I18n.t(OthersView.PH[kind] ?? ""), q: $q)
                if kind == "review" || kind == "boatrv" { writeBtn }
                content
            }.padding(14)
        }
        .task(id: ex.biz) { await ex.load(ex.biz) }
        .onChange(of: kind) { _ in q = "" }
        .fullScreenCover(item: $open) { o in BoatPageCover(o: o) { open = nil } }
        .sheet(item: $write) { o in RecEditView(k: o.k, start: o.o, isNew: true, locked: st.locked) { write = nil } }
    }
    // ★ 4.66 — 리뷰는 「쓰는 것」이다. 인터넷과 상관없이 늘 먼저 그린다.
    private var writeBtn: some View {
        Button {
            guard !st.locked, st.boat != nil else { return }    // 옛 앱 addReview — 잠금 시 조용히 무시
            var o = Kinds.review.fresh()
            if kind == "boatrv", let b = st.boat {
                o = o.with(["typ": "boat", "maker": b.s("maker") ?? "", "model": b.s("model") ?? "", "year": b.o["year"] ?? "", "kind": "", "sys": ""])
            }
            write = CalOpen(k: Kinds.review, o: o, isNew: true)
        } label: { Text(I18n.t(kind == "boatrv" ? "+ 내 배 리뷰" : "+ 제품 리뷰")).frame(maxWidth: .infinity).frame(minHeight: 40) }   // 옛 .mrbtn.ok 높이 40↑
        .buttonStyle(.ok)
    }
    @ViewBuilder private var content: some View {
        if let e = ex.err[ex.biz], ex.rows[ex.biz] == nil { ONone(s: e) }
        else if ex.rows[ex.biz] == nil { ONone(s: I18n.t("불러오는 중…")) }
        else {
            let rows = Oth.rows(ex.seen(ex.biz), kind, q)
            if rows.isEmpty { empty }
            else {
                // 옛 .fleet 줄은 화면 끝까지 (바깥 여백 14 를 되돌린다) · 줄 사이는 밑줄만
                VStack(spacing: 0) {
                    ForEach(Array(rows.prefix(200).enumerated()), id: \.offset) { _, o in
                        Button { open = BoatOpen(boatId: o.b.id, sec: kind == "boatrv" ? "review" : kind, rid: o.r.id) } label: { ExpRow(kind: kind, o: o) }
                            .buttonStyle(.plain)
                    }
                }.padding(.horizontal, -14)
                // ★ 4.70 — 목록 제목부터 옮긴다. 배마다 한 번만 부른다 (서버가 배 하나를 통째로 옮겨 담아 둔다)
                Color.clear.frame(height: 0).task(id: rows.prefix(30).map { $0.b.id + ":" + $0.r.id }.joined(separator: ",")) {
                    var seen = Set<String>()
                    for o in rows.prefix(30) where !o.b.id.isEmpty && seen.insert(o.b.id).inserted {
                        Tr.shared.auto("boatPublic", o.b.id, Tr.shared.pubBoatText(o.b), doc: o.b)
                    }
                    // ★ 2026-12-17 — 옛 정비 기록(maint 배열)과 장비 이름은 서버 tr 이 옮기는 칸에 없다.
                    //   옛 앱 4.81 「보이는 모든 글자는 보는 사람 말로」 — 문서 길로 못 가는 글자는 trText(옛 앱 trWordsAuto) 로 옮긴다.
                    if kind == "maint" {
                        Tr.shared.wordsAuto(rows.prefix(30).flatMap { o in [o.old ? o.r.s("title") : nil, o.r.s("gear")].compactMap { $0 } }.filter { !$0.isEmpty })
                    }
                }
            }
        }
    }
    @ViewBuilder private var empty: some View {
        let why = ["voyage": "아직 공개된 항해일지가 없습니다", "maint": "아직 공개된 정비수첩이 없습니다",
                   "review": "아직 공개된 제품 리뷰가 없습니다", "boatrv": "아직 공개된 배 리뷰가 없습니다"]
        ONone(s: I18n.t(q.isEmpty ? (why[kind] ?? "") : "검색 결과가 없습니다"))
        if q.isEmpty {
            Text(I18n.t(kind == "maint" ? "내 정비 기록에 「정비 절차」를 입력하고 공개를 켜면 여기에 표시됩니다."
                : (kind == "review" || kind == "boatrv") ? "위에 있는 쓰기 버튼으로 첫 리뷰를 남겨 보세요. 배 공개 설정에서 「제품 리뷰 · 배 리뷰」를 켜면 여기에 표시됩니다."
                : "배 공개 설정에서 「항해일지」를 켜면 여기에 표시됩니다."))
                .font(.bt(size: 12.5)).lineSpacing(4).foregroundStyle(OldColor.of(0x7B8794, st.theme)).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 26)   // 옛 .mrnone 왼쪽 · #7b8794
        }
    }
}

// 기록 한 줄 — 어느 배 것인지 늘 붙인다 (옛 앱 expRowsHtml)
private struct ExpRow: View {
    let kind: String; let o: Oth.Row
    @ObservedObject private var tr = Tr.shared
    var body: some View {
        let r = o.r
        // 옛 .fleet{padding 11 12 · 밑줄 #12283e} · .fname{14.5 · 700 · #dfe8f2 · 사이 6} · .fsub{12 · #8a97a8 · 위 3}
        let fs = OldColor.of(0x8A97A8, Store.shared.theme)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(title).font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme))
                if kind == "voyage", !r.arr("photos").isEmpty { OChip(s: I18n.tsub("사진 {n}", ["n": r.arr("photos").count])) }
                if kind == "maint" { OChip(s: I18n.tsub("{n}단계", ["n": r.arr("how").count])) }
                if kind == "maint", let h = Pub.num(r.o["hard"]), h > 0 { Text(Gear.hardText(Int(h))).font(.bt(size: 12.5)).kerning(1).foregroundStyle(OldColor.of(0xE8B33C, Store.shared.theme))   /* 옛 .rvst */ }
                if (kind == "review" || kind == "boatrv"), (Pub.num(r.o["stars"]) ?? 0) > 0 { Text(Oth.rvStarText(r.o["stars"])).font(.bt(size: 12.5)).kerning(1).foregroundStyle(OldColor.of(0xE8B33C, Store.shared.theme))   /* 옛 .rvst */ }
            }
            ForEach(subs, id: \.self) { s in Text(s).font(.bt(size: 12)).foregroundStyle(fs) }
            Text([o.b.s("name"), o.b.s("port")].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.bt(size: 12)).foregroundStyle(fs)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 11)
        .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x12283E, Store.shared.theme)).frame(height: 1) }
        .contentShape(Rectangle())
    }
    private var title: String {
        let r = o.r
        if kind == "voyage" { let n = Oth.pubVoyName(r); return tr.inArr("voyage", r.id, "title", n.isEmpty ? (r.s("date") ?? "") : n, o.b.id) }
        if kind == "maint" { let v = tr.inArr(o.old ? "maint" : "mlog", r.id, "title", r.s("title") ?? "", o.b.id); return o.old ? tr.word(v) : v }
        return tr.inArr("review", r.id, "title", (r.s("title") ?? "").isEmpty ? (r.s("kind") ?? "") : r.s("title")!, o.b.id)
    }
    private var subs: [String] {
        let r = o.r
        if kind == "voyage" {
            let d = Oth.voyNmNum(r)
            return [[r.s("date"), d > 0 ? Oth.jsNum((d * 10).rounded() / 10) + " NM" : nil, (r.s("kind") ?? "").isEmpty ? nil : I18n.t(r.s("kind")!)]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")]
        }
        if kind == "maint" {
            let g = (r.s("gear") ?? "").isEmpty ? [r.s("maker"), r.s("model")].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") : tr.word(r.s("gear")!)
            let w: String? = Pub.truthy(r.o["work"]) ? I18n.tsub("소요 시간 {v}", ["v": Oth.durOf(r.o["work"])]) : nil
            // 웹 5.74 — 장비 이름과 종류가 같으면 한 번만 (.filter((x, i, a) => x && a.indexOf(x) === i))
            var seen = Set<String>()
            return [[g, (r.s("kind") ?? "").isEmpty ? nil : I18n.t(r.s("kind")!), r.s("date"), w].compactMap { $0 }.filter { !$0.isEmpty && seen.insert($0).inserted }.joined(separator: " · ")]
        }
        var tags: [String] = []
        if Pub.truthy(r.o["year"]) { tags.append(I18n.tsub("{n}년식", ["n": Val.str(r.o["year"])])) }
        if let u = r.s("used"), !u.isEmpty { tags.append(Oth.rvUsedName(u)) }
        if Pub.isBool(r.o["again"]) == true { tags.append(I18n.t("재구매 의사 있음")) }
        if Pub.isBool(r.o["again"]) == false { tags.append(I18n.t("재구매 의사 없음")) }
        if let p = r.o["price"], !(p is NSNull) { tags.append(Oth.money(p) + I18n.t((r.s("cur") ?? "").isEmpty ? "원" : r.s("cur")!)) }
        return [String(tr.inArr("review", r.id, "text", r.s("text") ?? "", o.b.id).prefix(70)), tags.joined(separator: " · ")].filter { !$0.isEmpty }
    }
}

// ── 커뮤니티 › 배 둘러보기 (옛 앱 openExplore · exploreRowsHtml)
struct ExploreView: View {
    @ObservedObject private var ex = Explore.shared
    @ObservedObject private var hide = Hide.shared
    @State private var q = ""
    @State private var open: BoatOpen?
    @State private var hidden = false
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Button(I18n.t("전체")) { ex.biz = false }.buttonStyle(OldTab(on: !(ex.biz), look: Store.shared.theme))
                    Button(I18n.t("영업")) { ex.biz = true }.buttonStyle(OldTab(on: ex.biz, look: Store.shared.theme))
                }
                SearchBox(ph: I18n.t("배 이름 · 항구 · 제조사 · 모델로 찾기"), q: $q)
                rows
            }.padding(14)
        }
        .task(id: ex.biz) { await ex.load(ex.biz) }
        .fullScreenCover(item: $open) { o in BoatPageCover(o: o) { open = nil } }
        .sheet(isPresented: $hidden) { NavigationStack { HiddenBoatsView() }.modifier(LookRoot(theme: Store.shared.theme, size: Store.shared.size)) }
    }
    @ViewBuilder private var rows: some View {
        if let e = ex.err[ex.biz], ex.rows[ex.biz] == nil { ONone(s: e) }
        else if ex.rows[ex.biz] == nil { ONone(s: I18n.t("불러오는 중…")) }
        else {
            let list = Oth.boatFilter(Explore.visible(Hide.filterHidden(ex.seen(ex.biz))), q)
            let hid = Hide.hiddenBoats().count
            if list.isEmpty { ONone(s: I18n.t(!q.isEmpty ? "찾는 배가 없습니다" : ex.biz ? "영업 배가 아직 없습니다" : "공개된 배가 아직 없습니다")) }
            // ★ 4.81 — 배도 문서 길로 미리 옮겨 둔다. 이름 · 매어 둔 곳은 기계로 옮기지 않는다(nameFor)
            Color.clear.frame(height: 0).task(id: list.prefix(15).map { $0.id }.joined(separator: ",")) {
                Tr.shared.listAuto("boatPublic", list) { x in (x.s("name") ?? "") + " " + (x.s("port") ?? "") }
            }
            // 옛 .fleet 줄은 화면 끝까지 (바깥 여백 14 를 되돌린다) · 줄 사이는 밑줄만
            VStack(spacing: 0) {
                ForEach(list) { x in
                    Button { open = BoatOpen(boatId: x.id) } label: { ExpBoatRow(x: x) }.buttonStyle(.plain)
                }
            }.padding(.horizontal, -14)
            if hid > 0 {
                // 옛 .mrrow(가운데 · padding 12) [숨긴 배 {n}척 보기](.minib)
                HStack { Spacer(); Button(I18n.tsub("숨긴 배 {n}척 보기", ["n": hid])) { hidden = true }.buttonStyle(MiniStyle()); Spacer() }.padding(12)
            }
        }
    }
}
private struct ExpBoatRow: View {
    let x: J
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                // 옛 .fleet .fname{14.5px; 700; #dfe8f2} · .fsub{12px; #8a97a8}
                Text((x.s("name") ?? "").isEmpty ? I18n.t("이름 없음") : x.s("name")!).font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme))
                OChip(s: I18n.t(x.s("typeName") ?? ""))
                if Pub.truthy(x.o["adminHidden"]) { OChip(s: I18n.t("숨김"), kind: "notice") }   // 옛 x.adminHidden — 운영자에게만 보이는 줄
                if Pub.truthy(x.o["biz"]) { OChip(s: I18n.t("영업"), kind: "notice") }
            }
            Text([x.s("port"), x.s("maker"), x.s("model")].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme))
        }
        // 옛 .fleet{padding 11 12 · 밑줄 #12283e}
        .padding(.horizontal, 12).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x12283E, Store.shared.theme)).frame(height: 1) }
        .contentShape(Rectangle())
    }
}

// ── 숨긴 배 (옛 앱 openHidden)
struct HiddenBoatsView: View {
    @ObservedObject private var hide = Hide.shared
    @State private var names: [String: J] = [:]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let ids = Hide.hiddenBoats()
        List {
            // 옛 openHidden — 배마다 .fleet(.fname · .fsub) · [다시 보기](.minib.blu) · 없으면 .mrnone
            if ids.isEmpty { ONone(s: I18n.t("숨긴 배가 없습니다")).listRowBackground(Color.clear) }
            ForEach(ids, id: \.self) { id in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(names[id]?.s("name") ?? I18n.t(names[id] == nil ? "불러오는 중…" : "(삭제된 배)")).font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme))
                        Text(I18n.t(names[id]?.s("typeName") ?? "")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme))
                    }
                    Spacer()
                    Button(I18n.t("다시 보기")) { Hide.unhideBoat(id) }.buttonStyle(MiniStyle(blu: true))
                }
            }
        }
        .navigationTitle(I18n.t("숨긴 배"))
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("닫기")) { dismiss() } } }
        .task {
            for id in ids where names[id] == nil {
                let x = try? await Pub.one(id)
                names[id] = J(o: x ?? ["id": id, "name": I18n.t("(삭제된 배)")])
            }
        }
    }
}

// ── 차단한 사람 (옛 앱 openMuted) — 되돌릴 길이 없으면 막는 기능을 아무도 안 쓴다
struct MutedView: View {
    @ObservedObject private var hide = Hide.shared
    var body: some View {
        let ids = Hide.hiddenPeople()
        List {
            // 옛 openMuted — 사람마다 .fleet(.fname · .fsub 끝 6자리) · [다시 보기](.minib.blu) · 없으면 .mrnone
            if ids.isEmpty { ONone(s: I18n.t("차단한 사람이 없습니다")).listRowBackground(Color.clear) }
            ForEach(ids, id: \.self) { id in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(Hide.mutedName(id).isEmpty ? I18n.t("(이름 없음)") : Hide.mutedName(id)).font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme))
                        Text(String(id.suffix(6))).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme))
                    }
                    Spacer()
                    Button(I18n.t("다시 보기")) { Hide.unmutePerson(id) }.buttonStyle(MiniStyle(blu: true))
                }
            }
        }
        .navigationTitle(I18n.t("차단한 사람"))
    }
}

// ── 신고하기 (옛 앱 reportBoat · openForm 'pick')
struct ReportForm: View {
    let kind: String; let target: String; var extra: [String: Any] = [:]; var good = "신고했습니다.\n확인 후 조치하겠습니다."; var more: String? = nil
    let onClose: () -> Void
    @State private var reason = "spam"
    @State private var note = ""
    var body: some View {
        NavigationStack {
            // 옛 #formBody — #formSub · .frow(칸 이름 위 · 어두운 칸)
            ScrollView { VStack(alignment: .leading, spacing: 0) {
                FormSub(text: "무엇이 문제인지 알려 주세요")
                // 옛 openForm pick — 칸이 둘이고 사유가 여섯이라 접어 둔다(누르면 목록)
                FormPick(label: "사유", opts: Report.REASONS.map { GOpt(v: $0.v, name: $0.name, sub: $0.sub) }, cur: reason) { reason = $0 }.padding(.bottom, 13)
                FField(label: "설명 (선택)", v: $note, ph: "상황 설명", multi: true, rows: 3)
            }.padding(.horizontal, 36).padding(.vertical, 12) }   // 옛 .formBox 안 20 + #formBody 안 16
            .navigationTitle(I18n.t("신고하기"))
            // 옛 openForm — 맨 아래 [취소] [보내기]
            .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: "보내기", onOk: { send() }, onCancel: onClose) }
        }
    }
    private func send() {
        guard var b = Report.body(kind, target, reason, note) else { Say.tell(I18n.t("신고를 접수하지 못했습니다"), kind: "bad"); return }
        for (k, v) in extra { b[k] = v }
        let msg = good
        let msg2 = more
        onClose()
        Task { @MainActor in
            do { try await Report.send(b); Say.tell(I18n.t(msg) + (msg2.map { "\n\n" + I18n.t($0) } ?? ""), kind: "good") }
            catch { Say.tell(I18n.t("보내지 못했습니다: ") + error.localizedDescription, kind: "bad") }
        }
    }
}

// ── 참여 신청 (옛 앱 askJoin) — 선주에게 한마디를 남긴다
struct JoinForm: View {
    let boatId: String; let boatName: String; let onClose: () -> Void
    @State private var msg = ""
    @State private var err = false
    var body: some View {
        NavigationStack {
            // 옛 #formBody — #formSub · .frow(칸 이름 위 · 어두운 칸)
            ScrollView { VStack(alignment: .leading, spacing: 0) {
                FormSub(text: (boatName.isEmpty ? "" : boatName + " — ") + I18n.t("선주가 승인하면 배 목록에 나타납니다."))
                FField(label: "선장님께 한마디", v: $msg, ph: "누구인지, 어떻게 알게 되었는지 입력해 주세요", multi: true, rows: 4,
                       err: err ? I18n.t("메시지를 입력해 주세요. 선주가 보고 승인 여부를 결정합니다.") : "")
            }.padding(.horizontal, 36).padding(.vertical, 12) }   // 옛 .formBox 안 20 + #formBody 안 16
            .navigationTitle(I18n.t("참여 신청@@보내기"))
            // 옛 openForm — 맨 아래 [취소] [신청]
            .safeAreaInset(edge: .bottom, spacing: 0) { FormFoot(okText: "신청", onOk: { send() }, onCancel: onClose) }
        }
    }
    private func send() {
        let m = msg.trimmingCharacters(in: .whitespacesAndNewlines)
        if m.isEmpty { err = true; return }
        let id = boatId
        onClose()
        Task { @MainActor in
            do { try await Invite.request(id, m); Say.tell(I18n.t("신청했습니다.") + "\n\n" + I18n.t("선주가 승인하면 배 목록에 나타납니다."), kind: "good") }
            catch { Say.tell(I18n.t("신청하지 못했습니다") + ": " + error.localizedDescription, kind: "bad") }
        }
    }
}
