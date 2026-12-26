import Foundation
import SwiftUI

// ★ 남의 배 페이지 — 옛 앱 openBoatPage · paintBoatPage · boatPageBody · pubHowBody · pubTrail 그대로.
//   위에 붙어 남는 탭 줄(5.35), [⋯] 안의 신고 · 차단하기(4.122), 목록에서 누른 그 자리로 바로 가기(expJump),
//   실제로 선 자리만 적는 뒤로 가기(4.102). 안드로이드 BoatPage.kt 와 같다.
//   댓글 · 추천(bpSocial · loadBpMeta)은 8d에서 붙였다 — 리뷰 댓글도 열릴 때 받는다.

private struct PV: Identifiable { let id = UUID(); let list: [String]; let start: Int }

private func objs(_ a: [Any]) -> [J] { a.compactMap { $0 as? [String: Any] }.map { J(o: $0) } }
private func strs(_ a: Any?) -> [String] { (a as? [Any])?.compactMap { $0 as? String } ?? [] }
private func nz(_ s: String?) -> String? { (s ?? "").isEmpty ? nil : s }
private func joinDot(_ a: [String?]) -> String { a.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }

/// 옛 앱 .mrrow — 칸 이름 + 값
private struct LRow: View {
    let lbl: String; let v: String; var color: Color? = nil
    var body: some View {
        if !v.isEmpty {
            let look = Store.shared.theme
            let w: CGFloat = I18n.lang() == "ru" ? 100 : I18n.lang() == "en" ? 76 : 58
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if !lbl.isEmpty { Text(I18n.t(lbl)).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x8FB6D2, look)).frame(width: w, alignment: .leading) }
                Text(v).fontWeight(.semibold).foregroundStyle(color ?? Sem.cur.text).frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }.padding(.vertical, 4)
        }
    }
}
private struct Para: View {
    let s: String; var color: Color? = nil
    var body: some View {
        Text(s).font(.bt(size: 14.5)).lineSpacing(5).foregroundStyle(color ?? OldColor.of(0xDFE8F2, Store.shared.theme))
            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
    }
}
private struct SecL: View {
    let s: String
    var body: some View {
        Text(I18n.t(s)).font(.bt(size: 11.5, weight: .heavy)).tracking(1.1).foregroundStyle(Sem.cur.muted)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 16)
    }
}
private struct PicRow: View {
    let list: [String]; var big = false; let open: (Int) -> Void
    var body: some View {
        if !list.isEmpty {
            if big {
                VStack(spacing: 8) {
                    ForEach(Array(list.enumerated()), id: \.offset) { i, u in
                        PhotoImg(src: u, want: 1200).frame(maxWidth: .infinity).frame(height: 220).clipShape(RoundedRectangle(cornerRadius: 10))
                            .contentShape(Rectangle()).onTapGesture { open(i) }
                    }
                }.padding(.vertical, 4)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(list.enumerated()), id: \.offset) { i, u in
                            PhotoImg(src: u, want: 400).frame(width: 90, height: 90).clipShape(RoundedRectangle(cornerRadius: 8))
                                .contentShape(Rectangle()).onTapGesture { open(i) }
                        }
                    }
                }.padding(.vertical, 4)
            }
        }
    }
}

struct BoatPageCover: View {
    let o: BoatOpen
    let onClose: () -> Void
    @ObservedObject private var st = Store.shared
    @State private var x: J?
    @State private var tab = "intro"
    @State private var voyId = ""
    @State private var howId = ""
    @State private var trail: [String] = []
    @State private var report = false
    @State private var join = false
    @State private var pv: PV?
    @State private var focus = ""
    @StateObject private var map = SeaMapState()
    // 남의 말로 쓴 글 옮겨 보기 — 옮긴 것이 바뀌면 다시 그린다
    @ObservedObject private var tr = Tr.shared
    // 배 문서 안의 기록 글 (옛 앱 trIn) — 옮겨 보는 중이면 옮긴 글, 아니면 적은 그대로
    private func trIn(_ arr: String, _ id: String, _ field: String, _ orig: String?) -> String {
        tr.inArr(arr, id, field, orig, x?.id ?? o.boatId)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let x { page(x) }
                else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { back() } label: { Image(systemName: "chevron.left") }
                }
                ToolbarItem(placement: .principal) {
                    Text(x.map { Names.nameFor($0.s("name")) } ?? "").fontWeight(.bold).lineLimit(1)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if x != nil {
                        Menu {
                            Button(I18n.t("신고")) { reportUI() }
                            Button(I18n.t("차단하기"), role: .destructive) { Task { await hideUI() } }
                        } label: { Image(systemName: "ellipsis") }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .modifier(LookRoot(theme: st.theme, size: st.size))
        .task { await load() }
        .sheet(isPresented: $report) {
            ReportForm(kind: "boat", target: o.boatId) { report = false }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .sheet(isPresented: $join) {
            JoinForm(boatId: o.boatId, boatName: x?.s("name") ?? "") { join = false }.modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .fullScreenCover(item: $pv) { p in PhotoViewer(list: p.list, start: p.start) { pv = nil } }
    }

    // ── 불러오기 (옛 앱 openBoatPage)
    private func load() async {
        let r: [String: Any]?
        do { r = try await Pub.one(o.boatId) }
        catch { Say.tell(I18n.t("불러오지 못했습니다"), kind: "bad"); onClose(); return }
        guard let r else { Say.tell(I18n.t("공개된 자료가 없습니다")); onClose(); return }
        let j = J(o: r)
        var t = "intro", v = "", h = ""
        // ★ 목록에서 기록 한 줄을 눌러 들어왔으면 그 자리로 바로 간다
        if !o.sec.isEmpty {
            t = o.sec
            if o.sec == "voyage" { v = o.rid }
            if o.sec == "maint" {
                // 새 정비수첩이면 그 갈래로, 옛 판이 올린 것이면 정비 기록 갈래로
                let inNew = objs(j.arr("mlog")).contains { $0.id == o.rid }
                t = inNew ? "mlog" : "maint"
                h = o.rid
            }
            if o.sec == "review" { focus = o.rid }
        }
        x = j
        tab = t
        voyId = v
        howId = h
        // ★ 8d — 이 배 기록들의 댓글 · 추천 숫자를 한 번에 (옛 앱 loadBpMeta)
        Task { await Bp.loadMeta(j) }
        tab = curTab(j)
        // ★ 들른 자리는 여기 하나다
        trail = [spot()]
    }
    private func curTab(_ x: J) -> String {
        let secs = Oth.secs(x)
        return secs.contains { $0.0 == tab } ? tab : (secs.first?.0 ?? "intro")
    }

    // ── 지나온 자리 (옛 앱 pubTrail · pubMark · pubBack)
    private func spot() -> String { [tab, voyId, howId].joined(separator: "|") }
    private func mark() {
        let now = spot()
        if trail.last == now { return }
        trail.append(now)
        if trail.count > 20 { trail.removeFirst() }
    }
    private func apply(_ sp: String) {
        let a = sp.components(separatedBy: "|")
        tab = a.first.map { $0.isEmpty ? "intro" : $0 } ?? "intro"
        voyId = a.count > 1 ? a[1] : ""
        howId = a.count > 2 ? a[2] : ""
        if let x { tab = curTab(x) }
    }
    private func pubBack() -> Bool {
        if trail.count < 2 { return false }
        trail.removeLast()
        apply(trail[trail.count - 1])
        return true
    }
    private func back() { if !pubBack() { onClose() } }
    private func setTab(_ k: String) { tab = k; voyId = ""; howId = ""; mark() }
    private func voyOpen(_ id: String) { voyId = id; mark() }
    private func voyBack() { if voyId.isEmpty { return }; if pubBack() { return }; voyId = ""; mark() }
    private func howOpen(_ id: String) { howId = id; mark() }
    private func howBack() { if howId.isEmpty { return }; if pubBack() { return }; howId = ""; mark() }

    // ── 신고 · 차단 (옛 앱 reportBoat · hideBoatUI)
    private func reportUI() {
        if Login.user == nil { Say.tell(I18n.t("신고하려면 로그인이 필요합니다")); return }
        report = true
    }
    private func hideUI() async {
        if !(await Say.ask(I18n.t("이 배를 목록에서 숨길까요?\n\n이 기기에서만 숨겨집니다.\n언제든 다시 볼 수 있습니다."), ok: I18n.t("숨기기"))) { return }
        Hide.hideBoat(o.boatId)
        onClose()
    }
    // 옛 앱 joinBoat
    private func joinUI() {
        if Login.user == nil { Say.tell(I18n.t("참여하려면 먼저 로그인해 주세요")); return }
        if st.boats.contains(where: { $0.id == o.boatId }) { Say.tell(I18n.t("이미 이 배의 구성원입니다")); return }
        join = true
    }

    // ── 화면 (옛 앱 paintBoatPage)
    @ViewBuilder private func page(_ x: J) -> some View {
        let secs = Oth.secs(x)
        let k = curTab(x)
        let mine = st.boats.contains { $0.id == x.id }
        ScrollViewReader { sp in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                OChip(s: I18n.t(x.s("typeName") ?? ""))
                                if Pub.truthy(x.o["biz"]) { OChip(s: I18n.t("영업"), kind: "notice") }
                                Text(Names.nameFor(x.s("port"))).font(.bt(size: 13)).foregroundStyle(OldColor.of(0x8A97A8, st.theme))
                            }.padding(.top, 10)
                            // ★ 4.70 — 내 말이 아닌 배 소개는 알아서 옮긴다. 단추는 「원문 보기」
                            if k == "intro" && !x.arr("intro").isEmpty { let _ = tr.keepDoc("boatPublic", x.id, x); TrBar(coll: "boatPublic", id: x.id, src: tr.pubBoatText(x)) }
                            if mine { ONone(s: I18n.t("이미 이 배의 구성원입니다")) }
                            else {
                                Button { joinUI() } label: { Text(I18n.t("이 배에 참여 신청")).fontWeight(.bold).frame(maxWidth: .infinity).frame(minHeight: 48) }
                                    .buttonStyle(.ok).padding(.vertical, 12)
                            }
                            if secs.isEmpty { ONone(s: I18n.t("아직 공개한 자료가 없습니다.")) }
                            else { secBody(x, k) }
                        }.padding(.horizontal, 14).padding(.bottom, 30)
                    } header: {
                        if !secs.isEmpty { tabRow(secs, k) }
                    }
                }
            }
            .onChange(of: voyId) { _ in sp.scrollTo("top", anchor: .top) }
            .onChange(of: howId) { _ in sp.scrollTo("top", anchor: .top) }
            .task(id: focus) {
                if focus.isEmpty { return }
                try? await Task.sleep(nanoseconds: 300_000_000)
                withAnimation { sp.scrollTo("pubrv_" + focus, anchor: .center) }
            }
        }
    }
    private func tabRow(_ secs: [(String, String)], _ k: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(secs, id: \.0) { s in
                    Button { setTab(s.0) } label: {
                        Text(I18n.t(s.1)).font(.bt(size: 14, weight: s.0 == k ? .bold : .regular))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .foregroundStyle(s.0 == k ? Sem.cur.accent : Sem.cur.muted)
                            .overlay(alignment: .bottom) { if s.0 == k { Rectangle().fill(Sem.cur.accent).frame(height: 2) } }
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 10)
        }
        .frame(maxWidth: .infinity).background(Sem.cur.bg).id("top")
    }

    // ── 탭마다 (옛 앱 boatPageBody)
    @ViewBuilder private func secBody(_ x: J, _ k: String) -> some View {
        switch k {
        case "intro":
            // 옮겨 보는 중이면 글자만 갈아 끼운다 — 사진 · 영상은 제자리에 남는다
            if let tv = tr.view("boatPublic", x.id) { Blocks(blocks: tr.blocks(objs(x.arr("intro")), tv.s("intro"))) }
            else { Blocks(blocks: objs(x.arr("intro"))) }
        case "spec": specBody(x)
        case "voyage": voyBody(x)
        case "mlog": mlogBody(x)
        case "maint": maintBody(x)
        case "review": reviewBody(x)
        case "gear": gearBody(x)
        case "roster": rosterBody(x)
        case "board": boardBody(x)
        case "phone": phoneBody(x)
        default: EmptyView()
        }
    }

    // 제원 — BOAT_SPEC 한 곳에서 이름 · 단위를 가져온다 (4.73)
    @ViewBuilder private func specBody(_ x: J) -> some View {
        let head = joinDot([nz(x.s("maker")).map { I18n.tsub("제조 {v}", ["v": $0]) }, x.s("model"),
                            Pub.truthy(x.o["year"]) ? I18n.tsub("{n}년", ["n": Val.str(x.o["year"])]) : nil])
        let sp = (x.o["spec"] as? [String: Any]) ?? [:]
        let rows = Oth.SPEC.filter { d in let v = sp[d.0]; return v != nil && !(v is NSNull) && Val.str(v) != "" }
        if !head.isEmpty { Para(s: head) }
        ForEach(rows, id: \.0) { d in
            LRow(lbl: d.1, v: Oth.specVal(sp[d.0]) + (d.2.isEmpty ? "" : " " + Oth.uSym(I18n.t(d.2))))
        }
        if rows.isEmpty && head.isEmpty { ONone(s: I18n.t("아직 입력한 제원이 없습니다.")) }
    }

    // 항해일지 — 목록, 또는 연 항해 하나
    @ViewBuilder private func voyBody(_ x: J) -> some View {
        let all = objs(x.arr("voyage"))
        if !voyId.isEmpty {
            if let v = all.first(where: { $0.id == voyId }) { voyDetail(v) }
        } else {
            let list = all.sorted { ($0.s("date") ?? "") > ($1.s("date") ?? "") }
            ForEach(list) { v in
                let nm = Oth.pubVoyName(v)
                Button { voyOpen(v.id) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(trIn("voyage", v.id, "title", nm.isEmpty ? (v.s("date") ?? "") : nm)).font(.bt(size: 15.5, weight: .semibold))
                            if !v.arr("photos").isEmpty { OChip(s: I18n.tsub("사진 {n}", ["n": v.arr("photos").count])) }
                        }
                        if !nm.isEmpty { Text(v.s("date") ?? "").font(.bt(size: 12)).foregroundStyle(Sem.cur.muted) }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Divider()
            }
        }
    }
    private func posLine(_ q: Any?) -> String {
        guard let q = q as? [String: Any] else { return "" }
        if let la = Pub.num(q["lat"]), let lo = Pub.num(q["lon"]) { return "📍 " + fmtDeg(la, ("N", "S")) + " " + fmtDeg(lo, ("E", "W")) }
        if let a = q["area"] as? String, !a.isEmpty { return I18n.t(a) }
        return ""
    }
    @ViewBuilder private func wxLine(_ w: Any?) -> some View {
        let s = Oth.wxText(w)
        if !s.isEmpty {
            let at = ((w as? [String: Any])?["at"]).map { Val.str($0) } ?? ""
            HStack(spacing: 0) {
                Text(s).fontWeight(.bold).foregroundStyle(OldColor.of(0xDFE6EE, st.theme))
                if !at.isEmpty { Text(" · " + at).foregroundStyle(OldColor.of(0x7B8794, st.theme)) }
            }.font(.bt(size: 12)).padding(.bottom, 4)
        }
    }
    @ViewBuilder private func posView(_ q: Any?) -> some View {
        let s = posLine(q)
        if !s.isEmpty {
            Text(s).font(.bt(size: 12)).foregroundStyle(OldColor.of(s.hasPrefix("📍") ? 0xB9C6D2 : 0x7B8794, st.theme)).padding(.bottom, 4)
        }
    }
    private func logPos(_ g: J) -> Any? {
        if let p = g.o["pos"], !(p is NSNull) { return p }
        if let a = nz(g.s("area")) { return ["area": a] as [String: Any] }
        return nil
    }
    private func legColor(_ c: String) -> Color { OldColor.of(c == "out" ? 0x4ADE80 : c == "in" ? 0xFF5A3C : 0xFFD24A, st.theme) }
    @ViewBuilder private func legBox<C: View>(_ c: String, @ViewBuilder _ inner: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 2) { inner() }
            .padding(.horizontal, 10).padding(.top, 2).padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 5)
            .background(OldColor.of(0x0C1E30, 0.55, st.theme))
            .overlay(alignment: .leading) { Rectangle().fill(legColor(c)).frame(width: 5) }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(OldColor.of(0x1E4060, st.theme), lineWidth: 1))
            .padding(.vertical, 6)
    }
    private func legHead(_ c: String, _ name: String, _ sub: String) -> some View {
        HStack(spacing: 8) {
            Circle().fill(legColor(c)).frame(width: 11, height: 11)
            Text(name).font(.bt(size: 16, weight: .heavy)).foregroundStyle(OldColor.of(0xDFE6EE, st.theme))
            Spacer()
            Text(sub).font(.bt(size: 11.5)).foregroundStyle(OldColor.of(0x7B8794, st.theme))
        }.padding(.top, 9).padding(.bottom, 6).padding(.leading, 2)
    }
    @ViewBuilder private func endLeg(_ v: J, _ c: String, _ name: String, _ place: String?, _ time: String?, _ wx: Any?, _ pos: Any?, _ slot: String) -> some View {
        legBox(c) {
            legHead(c, I18n.t(name), (time ?? "").isEmpty ? I18n.t("시각 없음") : Logic.hm(time))
            if let place, !place.isEmpty { LRow(lbl: "", v: place) }
            wxLine(wx)
            posView(pos)
            PicRow(list: Photos.slotGet(v, slot), big: true) { i in pv = PV(list: Photos.slotGet(v, slot), start: i) }
        }
    }
    @ViewBuilder private func voyDetail(_ v: J) -> some View {
        let logs = objs(v.arr("logs")).sorted { ($0.s("time") ?? "") < ($1.s("time") ?? "") }
        let a = Pub.num(v.o["hours"]) ?? 0, b = Pub.num(v.o["engineH"]) ?? 0
        let sail = (a > 0 && a >= b) ? Logic.durText(a - b) : ""
        let fish = objs(v.arr("fish")).filter { Pub.truthy($0.o["n"]) }
        let line: [MPt] = objs(v.arr("trk")).compactMap { p in
            guard let la = Pub.num(p.o["lat"]), let lo = Pub.num(p.o["lon"]) else { return nil }
            return MPt(lat: la, lon: lo)
        }
        let pts: [MPt] = logs.compactMap { g in
            guard let pos = g.o["pos"] as? [String: Any], let la = Pub.num(pos["lat"]), let lo = Pub.num(pos["lon"]), la.isFinite, lo.isFinite else { return nil }
            return MPt(lat: la, lon: lo, label: (g.s("kind") ?? "").isEmpty ? I18n.t("기록@@점") : I18n.t(g.s("kind")!), time: g.s("time") ?? "")
        }
        let nm = Oth.pubVoyName(v)
        let sailTxt: String = sail.isEmpty ? "" : " " + I18n.tsub("(엔진 {e} · 세일 {s})", ["e": nz(Logic.durText(b)) ?? I18n.t("0분"), "s": sail])
        let hoursTxt: String = Pub.truthy(v.o["hours"]) ? Logic.durText(a) + sailTxt : ""
        VStack(alignment: .leading, spacing: 0) {
            // ★ 4.128 — 「뒤로」 가 아니라 「이 배 안에서 한 걸음 위로」 다. 가는 곳을 이름으로 적는다
            Button(I18n.t("이 배의 항해일지")) { voyBack() }.buttonStyle(.mr).padding(.vertical, 8)
            Text(trIn("voyage", v.id, "title", nm.isEmpty ? (v.s("date") ?? "") : nm)).font(.bt(size: 17, weight: .bold)).padding(.top, 6)
            Text(v.s("date") ?? "").font(.bt(size: 13)).foregroundStyle(OldColor.of(0x8A97A8, st.theme)).padding(.vertical, 6)
            if line.count >= 2 {
                SeaMap(st: map, pts: pts, line: line, track: true).frame(height: 260).clipShape(RoundedRectangle(cornerRadius: 10))
                Text(I18n.t("계류 위치 주변은 가려져 있습니다.")).font(.bt(size: 11.5)).foregroundStyle(Sem.cur.muted).padding(.top, 2).padding(.bottom, 10)
            }
            endLeg(v, "out", "출발", v.s("from"), v.s("timeOut"), v.o["wxOut"], v.o["posOut"], "out")
            ForEach(logs) { g in
                legBox("mid") {
                    HStack(spacing: 8) {
                        Circle().fill(legColor("mid")).frame(width: 11, height: 11)
                        Text((g.s("time") ?? "").isEmpty ? I18n.t("시각 없음") : Logic.hm(g.s("time"))).font(.bt(size: 16, weight: .heavy))
                        Text(I18n.t(g.s("kind") ?? "")).font(.bt(size: 13.5, weight: .bold)).foregroundStyle(OldColor.of(0x9ED0F5, st.theme))
                        if g.s("eng") == "on" { OChip(s: I18n.t("엔진") + " " + I18n.t("켜짐"), kind: "engon") }
                        if g.s("eng") == "off" { OChip(s: I18n.t("엔진") + " " + I18n.t("꺼짐"), kind: "engoff") }
                    }.padding(.top, 9).padding(.bottom, 6).padding(.leading, 2)
                    if let t = nz(g.s("text")) { LRow(lbl: "", v: t) }
                    wxLine(g.o["wx"])
                    posView(logPos(g))
                    PicRow(list: strs(g.o["photos"]), big: true) { i in pv = PV(list: strs(g.o["photos"]), start: i) }
                }
            }
            endLeg(v, "in", "도착", v.s("to"), v.s("timeIn"), v.o["wxIn"], v.o["posIn"], "in")
            LRow(lbl: "종류", v: nz(v.s("kind")).map { I18n.t($0) } ?? "")
            LRow(lbl: "거리", v: Pub.truthy(v.o["nm"]) ? Val.str(v.o["nm"]) + " NM" : "")
            LRow(lbl: "항해 시간", v: hoursTxt)
            if !fish.isEmpty { LRow(lbl: "조과", v: fish.map { Val.str($0.o["name"]) + " " + Val.str($0.o["n"]) }.joined(separator: " · ")) }
            if let n = nz(v.s("note")) {
                LRow(lbl: "메모", v: " ")
                Para(s: trIn("voyage", v.id, "note", n))
            }
            if !v.arr("photos").isEmpty {
                SecL(s: "이 항해 사진")
                PicRow(list: strs(v.o["photos"]), big: true) { i in pv = PV(list: strs(v.o["photos"]), start: i) }
            }
            BpSocial(boatId: x?.id ?? o.boatId, recId: v.id)
        }
    }

    // 정비수첩 — 내 앱에서 적을 때와 같은 모양(칸 이름 + 값)으로 보여 준다 (옛 앱 pubHowBody)
    @ViewBuilder private func howBody(_ m: J, _ backName: String, _ back: @escaping () -> Void) -> some View {
        let gname = nz(m.s("gear")) ?? joinDot([m.s("maker"), m.s("model")]).replacingOccurrences(of: " · ", with: " ")
        let steps = objs(m.arr("how"))
        let pics = steps.compactMap { nz($0.s("p")) }
        VStack(alignment: .leading, spacing: 0) {
            Button(backName, action: back).buttonStyle(.mr).padding(.vertical, 8)
            Text(trIn("mlog", m.id, "title", m.s("title") ?? "")).font(.bt(size: 17, weight: .bold)).padding(.vertical, 8)
            LRow(lbl: "완료일", v: m.s("date") ?? "")
            LRow(lbl: "장비", v: gname)
            LRow(lbl: "부품 종류", v: nz(m.s("kind")).flatMap { $0 != gname ? I18n.t($0) : nil } ?? "")
            LRow(lbl: "계통", v: nz(m.s("sys")).map { I18n.t($0) } ?? "")
            LRow(lbl: "난이도", v: Pub.truthy(m.o["hard"]) ? Gear.hardText(Int(Pub.num(m.o["hard"]) ?? 0)) : "")
            LRow(lbl: "소요 시간", v: Pub.truthy(m.o["work"]) ? Oth.durOf(m.o["work"]) : "")
            LRow(lbl: "비용", v: Pub.truthy(m.o["cost"]) ? Oth.money(Val.str(m.o["cost"]).filter { "0123456789.".contains($0) }) + Gear.curOf(m) : "")
            LRow(lbl: "부품·공구", v: m.s("used") ?? "")
            SecL(s: "정비 절차")
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s2 in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(i + 1)").font(.bt(size: 13, weight: .bold)).frame(width: 26, height: 26)
                        .background(Sem.cur.card, in: Circle())
                    VStack(alignment: .leading, spacing: 6) {
                        if let p = nz(s2.s("p")) {
                            PhotoImg(src: p, want: 1200).frame(maxWidth: .infinity).frame(height: 200).clipShape(RoundedRectangle(cornerRadius: 8))
                                .contentShape(Rectangle())
                                .onTapGesture { pv = PV(list: pics, start: max(0, steps.prefix(i + 1).filter { nz($0.s("p")) != nil }.count - 1)) }
                        }
                        if let tx = nz(s2.s("v")) { Text(trIn("mlog", m.id, "h\(i)", tx)).font(.bt(size: 14.5)).lineSpacing(4).fixedSize(horizontal: false, vertical: true) }
                    }
                }.padding(.vertical, 10)
                Divider()
            }
            if let n = nz(m.s("note")) {
                SecL(s: "메모")
                Para(s: trIn("mlog", m.id, "note", n))
            }
            BpSocial(boatId: x?.id ?? o.boatId, recId: m.id)
        }
    }
    @ViewBuilder private func mlogBody(_ x: J) -> some View {
        let rows = objs(x.arr("mlog")).sorted { ($0.s("date") ?? "") > ($1.s("date") ?? "") }
        if !howId.isEmpty, let m = rows.first(where: { $0.id == howId }) {
            howBody(m, I18n.t("이 배의 정비수첩")) { howBack() }
        } else if rows.isEmpty {
            ONone(s: I18n.t("아직 공개된 정비수첩이 없습니다"))
        } else {
            ForEach(rows) { m in
                let n = m.arr("how").count
                let sub = joinDot([nz(m.s("gear")) ?? joinDot([m.s("maker"), m.s("model")]).replacingOccurrences(of: " · ", with: " "), m.s("date"),
                                   Pub.truthy(m.o["work"]) ? I18n.tsub("소요 시간 {v}", ["v": Oth.durOf(m.o["work"])]) : nil])
                Button { howOpen(m.id) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(trIn("mlog", m.id, "title", m.s("title") ?? "")).font(.bt(size: 15.5, weight: .semibold))
                            if n > 0 { OChip(s: I18n.tsub("{n}단계", ["n": n])) }
                            if Pub.truthy(m.o["hard"]) { Text(Gear.hardText(Int(Pub.num(m.o["hard"]) ?? 0))).font(.bt(size: 12.5)).kerning(1).foregroundStyle(OldColor.of(0xE8B33C, Store.shared.theme))   /* 옛 .rvst */ }
                        }
                        Text(sub).font(.bt(size: 12)).foregroundStyle(Sem.cur.muted)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Divider()
            }
        }
    }
    @ViewBuilder private func maintBody(_ x: J) -> some View {
        let all = objs(x.arr("maint"))
        if !howId.isEmpty, let m = all.first(where: { $0.id == howId }), !m.arr("how").isEmpty {
            howBody(J(o: ["id": m.id, "title": m.o["name"] ?? "", "date": m.o["lastDate"] ?? "", "sys": m.o["grp"] ?? "", "how": m.arr("how"),
                          "hard": m.o["hard"] ?? NSNull(), "work": m.o["work"] ?? NSNull(), "cost": m.o["cost"] ?? NSNull(), "used": m.o["used"] ?? ""]),
                    I18n.t("이 배의 정비 기록")) { howBack() }
        } else {
            let rows = all.sorted { a, b in
                let na = a.arr("how").count, nb = b.arr("how").count
                return na != nb ? na > nb : (a.s("lastDate") ?? "") > (b.s("lastDate") ?? "")
            }
            ForEach(rows) { m in
                let n = m.arr("how").count
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(m.s("name") ?? "").font(.bt(size: 15.5, weight: .semibold))
                        if n > 0 { OChip(s: I18n.tsub("{n}단계", ["n": n])) }
                        Spacer()
                        Text(m.s("lastDate") ?? "").font(.bt(size: 12)).foregroundStyle(Sem.cur.green)
                    }
                    Text((nz(m.s("grp")).map { I18n.t($0) } ?? "") + (n > 0 ? " · " + I18n.t("눌러서 절차 보기") : ""))
                        .font(.bt(size: 12)).foregroundStyle(Sem.cur.muted)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10).contentShape(Rectangle())
                .onTapGesture { if n > 0 { howOpen(m.id) } }
                Divider()
            }
        }
    }

    // 제품 리뷰 — 적는 화면과 같은 모양 (4.70)
    @ViewBuilder private func reviewBody(_ x: J) -> some View {
        let rows = objs(x.arr("review")).sorted { a, b in
            let fa = Pub.num(a.o["full"]) ?? 0, fb = Pub.num(b.o["full"]) ?? 0
            return fa != fb ? fa > fb : (a.s("date") ?? "") > (b.s("date") ?? "")
        }
        ForEach(rows) { r in reviewRow(r).id("pubrv_" + r.id) }
    }
    @ViewBuilder private func reviewRow(_ r: J) -> some View {
        let isB = r.s("typ") == "boat"
        let prod = [r.s("maker"), r.s("model")].compactMap { nz($0) }.joined(separator: " ")
        let title = nz(r.s("title")) ?? nz(prod) ?? (r.s("kind") ?? "")
        let again = Pub.isBool(r.o["again"])
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(trIn("review", r.id, "title", title)).font(.bt(size: 15.5, weight: .semibold))
                if (Pub.num(r.o["stars"]) ?? 0) > 0 { Text(Oth.rvStarText(r.o["stars"])).font(.bt(size: 12.5)).kerning(1).foregroundStyle(OldColor.of(0xE8B33C, Store.shared.theme))   /* 옛 .rvst */ }
                if isB { OChip(s: I18n.t("배")) }
            }.padding(.bottom, 4)
            LRow(lbl: "제품", v: !prod.isEmpty && prod != r.s("title") ? prod : "")
            LRow(lbl: "종류", v: nz(r.s("kind")).map { I18n.t($0) } ?? "")
            LRow(lbl: "계통", v: nz(r.s("sys")).map { I18n.t($0) } ?? "")
            LRow(lbl: "연식", v: Pub.truthy(r.o["year"]) ? Val.str(r.o["year"]) : "")
            LRow(lbl: "작성일", v: nz(r.s("date")).map { String($0.prefix(10)) } ?? "")
            LRow(lbl: isB ? "승선 기간" : "사용 기간", v: nz(r.s("used")).map { Oth.rvUsedName($0) } ?? "")
            LRow(lbl: "재구매 의사", v: again == true ? I18n.t("재구매 의사 있음") : again == false ? I18n.t("재구매 의사 없음") : "")
            LRow(lbl: "구입 가격", v: (r.o["price"] == nil || r.o["price"] is NSNull) ? "" : Oth.money(r.o["price"]) + I18n.t(nz(r.s("cur")) ?? "원"))
            if let t = nz(r.s("text")) {
                LRow(lbl: isB ? "승선 후기" : "사용 후기", v: " ")
                Para(s: trIn("review", r.id, "text", t))
            }
            if let t = nz(r.s("bad")) {
                LRow(lbl: "아쉬운 점", v: " ")
                Para(s: trIn("review", r.id, "bad", t), color: OldColor.of(0xC9A227, st.theme))
            }
            if let t = nz(r.s("note")) {
                LRow(lbl: "메모", v: " ")
                Para(s: trIn("review", r.id, "note", t))
            }
            PicRow(list: strs(r.o["photos"])) { i in pv = PV(list: strs(r.o["photos"]), start: i) }
            BpSocial(boatId: x?.id ?? o.boatId, recId: r.id)
        }
        .padding(.vertical, 10).padding(.horizontal, 6)
        .background(focus == r.id ? Sem.cur.accent.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
        Divider()
    }

    // 보유 장비 · 구성원 — 적은 것(수량 · 등급)이 있으면 그대로 (4.123)
    @ViewBuilder private func gearBody(_ x: J) -> some View {
        let l = objs(x.arr("gear"))
        if l.isEmpty { ONone(s: I18n.t("아직 입력한 내용이 없습니다.")) }
        ForEach(Array(l.enumerated()), id: \.offset) { _, g in
            HStack {
                Text(g.s("name") ?? "").fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading)
                if (Pub.num(g.o["qty"]) ?? 1) > 1 { OChip(s: Val.str(g.o["qty"])) }
            }.padding(.vertical, 6)
        }
    }
    @ViewBuilder private func rosterBody(_ x: J) -> some View {
        let l = objs(x.arr("roster"))
        if l.isEmpty { ONone(s: I18n.t("아직 입력한 내용이 없습니다.")) }
        ForEach(Array(l.enumerated()), id: \.offset) { _, r in
            HStack {
                Text(r.s("name") ?? "").fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading)
                if let k = nz(r.s("rank")) { OChip(s: I18n.t(k)) }
            }.padding(.vertical, 6)
        }
    }
    // 게시판 — 남이 볼 때도 적은 그대로 (4.123)
    @ViewBuilder private func boardBody(_ x: J) -> some View {
        ForEach(objs(x.arr("posts"))) { p in
            let kn = Oth.POST_KINDS.first { $0.0 == p.s("kind") }?.1 ?? ""
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(p.s("title") ?? "").font(.bt(size: 15.5, weight: .semibold))
                    if !kn.isEmpty { OChip(s: I18n.t(kn), kind: p.s("kind") == "notice" ? "notice" : "") }
                }
                Text(joinDot([p.s("byName"), nz(p.s("ts")).map { String($0.prefix(10)) }])).font(.bt(size: 12)).foregroundStyle(Sem.cur.muted)
                if !p.arr("blocks").isEmpty { Blocks(blocks: objs(p.arr("blocks"))) }
                else {
                    Para(s: p.s("body") ?? "")
                    PicRow(list: strs(p.o["photos"]), big: true) { i in pv = PV(list: strs(p.o["photos"]), start: i) }
                }
            }.padding(.vertical, 10)
            Divider()
        }
    }
    // 연락처 — 용도는 그 연락처 바로 위 이름 자리에 (5.36)
    @ViewBuilder private func phoneBody(_ x: J) -> some View {
        let ci = x.arr("cinfo").compactMap { $0 as? [String: Any] }
        let list: [[String: Any]] = ci.isEmpty ? [["t": "tel", "v": x.o["phone"] ?? ""]] : ci
        ForEach(Array(list.enumerated()), id: \.offset) { i, c in
            let lab = Oth.ciLabName(c)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(I18n.t(Oth.ciKindName(Val.str(c["t"]))) + (lab.isEmpty ? "" : " · " + lab)).font(.bt(size: 12)).foregroundStyle(Sem.cur.muted)
                    if i == 0 && list.count > 1 { OChip(s: I18n.t("대표"), kind: "good") }
                }
                if let u = Oth.ciHref(c) { Link(Oth.ciShow(c), destination: u).fontWeight(.semibold) }
                else { Text(Oth.ciShow(c)).fontWeight(.semibold) }
            }.padding(.vertical, 8)
            Divider()
        }
    }
}
