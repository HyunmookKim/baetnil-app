import SwiftUI
import UIKit

// ★ 뉴스 — 옛 앱 renderNews: 「{내 나라} 소식」(한국어면 관 자료 · 그 밖은 그 말로 된 기사) · 「세계 소식」 · 「연재」. 안드로이드 NewsUi.kt 와 같다.
//   · 날짜별로 묶고(오늘 · 어제), 마지막으로 본 뒤에 올라온 것에 「신규」
//   · 「원문」 은 폰의 브라우저로 연다 (앱 안 브라우저는 쓰지 않는다)
//   · 옛 newsTrAuto · newsTrBar — 기사 제목 · 요약은 저절로 옮기고, 「자동 번역된 글입니다 · 원문 보기」 / 「번역 보기」 줄을 둔다.
//   · 「관심 분야 선택」 · 연재 구독 단추 — 옛 앱 catBar · notiSubBtn · notiSubBar (NotiView.swift)

@MainActor func openLink(_ url: String?) {
    guard let s = url, s.hasPrefix("http://") || s.hasPrefix("https://"), let u = URL(string: s) else { return }
    UIApplication.shared.open(u, options: [:], completionHandler: nil)
}

private struct NChip: View {
    let s: String
    let look: String
    var body: some View {
        Text(s).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x8AA0B4, look)).lineLimit(1)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(Capsule().fill(OldColor.of(0x132633, look)))
            .overlay(Capsule().stroke(OldColor.of(0x22323F, look), lineWidth: 1))
    }
}

private struct NLinkBtn: View {
    let s: String
    let look: String
    let on: () -> Void
    var body: some View {
        Button(action: on) {
            Text(s).font(.bt(size: 12.5, weight: .semibold)).foregroundStyle(OldColor.of(0xD6E2EC, look))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .overlay(Capsule().stroke(OldColor.of(0x1B2E3E, look), lineWidth: 1))
        }.buttonStyle(.plain)
    }
}

// ISO 글자 → 날짜 (밀리초가 있든 없든)
func isoDate(_ s: String?) -> Date? {
    guard let s, !s.isEmpty else { return nil }
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let d = f.date(from: s) { return d }
    f.formatOptions = [.withInternetDateTime]
    return f.date(from: s)
}
// 옛 앱 toLocaleDateString(ko-KR / en / ru / ja)
private func localDate(_ iso: String?) -> String {
    guard let d = isoDate(iso) else { return "—" }
    let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
    let y = c.year ?? 0
    let m = c.month ?? 0
    let dd = c.day ?? 0
    switch I18n.lang() {
    case "ko": return "\(y). \(m). \(dd)."
    case "ja": return "\(y)/\(m)/\(dd)"
    case "ru": return String(format: "%02d.%02d.%d", dd, m, y)
    default: return "\(m)/\(dd)/\(y)"
    }
}
private func noStr(_ v: String) -> String {
    guard let d = Double(v) else { return v }
    return d == d.rounded() ? String(Int64(d)) : v
}
private func utcDay(_ off: Int) -> String {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    let d = c.date(byAdding: .day, value: off, to: Date()) ?? Date()
    let p = c.dateComponents([.year, .month, .day], from: d)
    return String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
}

private struct NoneText: View {
    let s: String
    let look: String
    var left = false
    var body: some View {
        Text(s).font(.bt(size: 12.5)).lineSpacing(5).foregroundStyle(OldColor.of(0x7C93A8, look))
            .multilineTextAlignment(left ? .leading : .center)
            .frame(maxWidth: .infinity, alignment: left ? .leading : .center)
            .padding(.horizontal, 20).padding(.top, 26)
    }
}

private struct NDivider: View {
    let look: String
    var body: some View { Rectangle().fill(OldColor.of(0x132433, look)).frame(height: 1).padding(.horizontal, 16) }
}

struct NewsView: View {
    @ObservedObject private var st = Store.shared
    @ObservedObject private var nw = News.shared
    @ObservedObject private var tr = Tr.shared
    @State private var sub = News.shared.newsSub
    @State private var busy = false
    // 「신규」 는 이 화면을 열기 전에 마지막으로 본 시각과 견준다 (옛 앱: 그린 뒤에 newsMarkAt)
    @State private var seenAt = News.shared.newsSeenAt()
    @State private var open: J?
    @State private var apply = false
    @State private var write: SWOpen?
    @State private var cats = false
    @State private var asked = News.shared.seriesAsked()
    @State private var started = false

    var body: some View {
        let look = st.theme
        let lang = I18n.lang()
        let gov = (nw.kr?["gov"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) }
        let items = (nw.news?["items"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) }
        let mine = lang == "ko" ? gov : items.filter { ($0.s("lang") ?? "en") == lang }
        let world = lang == "ko" ? items : items.filter { ($0.s("lang") ?? "en") != lang }
        let tm = OldColor.of(0x8AA0B4, look)
        let th = OldColor.of(0xF1F7FC, look)
        let td = OldColor.of(0x6B8298, look)
        VStack(spacing: 0) {
            // 갈래 줄 — 옛 앱 .pinbar .subrow
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach([("kr", News.homeName(), nNew(mine)), ("ww", I18n.t("세계 소식"), nNew(world)), ("sr", I18n.t("연재"), 0)], id: \.0) { k, n, cnt in
                        Button { sub = k; nw.newsSub = k; tr.newsReset() } label: {
                            HStack(spacing: 5) {
                                // 옛 .subrow button — 15px 450 -.015em var(--tm), .on var(--th) 550
                                Text(n).font(.bt(size: 15, weight: sub == k ? .medium : .regular)).tracking(-0.225).foregroundStyle(sub == k ? th : tm)
                                if cnt > 0 {
                                    Text("\(cnt)").font(.bt(size: 10)).foregroundStyle(OldColor.of(0xBFE6FF, look)).padding(.horizontal, 5)
                                        .background(RoundedRectangle(cornerRadius: 7).fill(OldColor.of(0x1A4A7A, look)))
                                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(OldColor.of(0x2A6AA0, look), lineWidth: 1))
                                }
                            }.padding(.horizontal, 8).padding(.vertical, 10)
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, 8)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if busy && sub != "sr" { NoneText(s: I18n.t("뉴스 불러오는 중…"), look: look) }
                    else if sub == "kr" {
                        CatBar { cats = true }
                        if !mine.isEmpty { NewsTrBar(rows: mine).task(id: mine.count) { tr.newsAuto(mine) } }
                        if !mine.isEmpty { byDay(mine, look) { n in if lang == "ko" { krRow(n, look) } else { wwRow(n, look) } } }
                        else { NoneText(s: I18n.t("아직 수집된 소식이 없습니다.") + "\n\n" + I18n.t("이 언어로 소식을 제공하는 곳이 아직 많지 않습니다. 「세계 소식」은 자동으로 번역해 드립니다."), look: look, left: true) }
                    } else if sub == "ww" {
                        CatBar { cats = true }
                        if !world.isEmpty {
                            Text(I18n.tsub("마지막 수집 {d} · {n}건", ["d": localDate(J(o: nw.news ?? [:]).s("updated")), "n": world.count]))
                                .font(.bt(size: 11)).foregroundStyle(td).padding(.horizontal, 18).padding(.top, 12)
                            NewsTrBar(rows: world).task(id: world.count) { tr.newsAuto(world) }
                            byDay(world, look) { n in wwRow(n, look) }
                        } else { NoneText(s: I18n.t("아직 수집된 뉴스가 없습니다.") + "\n" + I18n.t("잠시 후 다시 확인해 주세요."), look: look) }
                    } else {
                        seriesList(look)
                    }
                }.padding(.bottom, 40)
            }
        }
        .task {
            if started { return }
            started = true
            busy = nw.news == nil || nw.kr == nil
            if busy { await nw.loadKr(); await nw.loadNews() }
            busy = false
            nw.markSeen(st.boat)
            nw.newsMarkAt()
            nw.fresh = false
            nw.wxOn = false
        }
        .task(id: sub) { if sub == "sr" { await nw.loadAdmin(); await nw.loadSeries() } }
        .fullScreenCover(item: Binding(get: { open.map { OpenJ(j: $0) } }, set: { open = $0?.j })) { o in
            SeriesView(x: o.j, rows: nw.series ?? [], onOpen: { open = $0 },
                       onEdit: nw.canEditSeries(o.j) && !st.locked ? { Task { @MainActor in if await seriesGate(o.j) {
                           // 보던 글 창이 다 닫힌 뒤에 쓰는 창을 연다 (두 창을 한꺼번에 바꾸면 아이폰이 둘째 창을 안 연다)
                           open = nil; try? await Task.sleep(nanoseconds: 450_000_000); write = SWOpen(x: o.j) } } } : nil,
                       onDel: nw.canDelSeries(o.j) && !st.locked ? { Task { @MainActor in if await seriesDelUI(o.j) { open = nil } } } : nil,
                       onClose: { open = nil })
                .modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .fullScreenCover(item: $write) { w in
            SeriesWriteView(x: w.x, rows: nw.series ?? [], onClose: { write = nil }) { b in
                write = nil
                Task { @MainActor in try? await Task.sleep(nanoseconds: 450_000_000); open = b }
            }
        }
        // 연재자면 떠 있는 「+ 연재 글 올리기」 — 옛 앱 fabActs: newsSub === 'sr' && canSeries() (보기 전용이면 없다)
        .fabActs(!st.locked && sub == "sr" && nw.admin != nil && nw.canSeries() ? [FabAct(label: "+ 연재 글 올리기") {
            Task { @MainActor in if await seriesGate(nil) { write = SWOpen(x: nil) } }
        }] : [])
        .fullScreenCover(isPresented: $cats) {
            NavigationStack { NotiCatsScreen { cats = false } }
                .modifier(LookRoot(theme: st.theme, size: st.size))
        }
        .fullScreenCover(isPresented: $apply) {
            SeriesApply(onClose: { apply = false }, onSent: { asked = nw.seriesAsked() })
                .modifier(LookRoot(theme: st.theme, size: st.size))
        }
    }

    private func nNew(_ rows: [J]) -> Int { rows.filter { News.isNew($0, seenAt) }.count }

    // 날짜별로 묶어 보여 준다 (옛 앱 newsByDay) — 오늘 · 어제는 UTC 날짜로 (옛 앱 toISOString)
    @ViewBuilder private func byDay<R: View>(_ rows: [J], _ look: String, @ViewBuilder draw: @escaping (J) -> R) -> some View {
        let days: [(String, [J])] = {
            var keys: [String] = []
            var m: [String: [J]] = [:]
            for n in rows {
                let p = String((n.s("date") ?? "").prefix(10))
                let k = p.isEmpty ? I18n.t("날짜 모름") : p
                if m[k] == nil { m[k] = []; keys.append(k) }
                m[k]?.append(n)
            }
            return keys.sorted(by: >).map { ($0, m[$0] ?? []) }
        }()
        let today = utcDay(0)
        let yest = utcDay(-1)
        ForEach(days, id: \.0) { d, list in
            let n = list.filter { News.isNew($0, seenAt) }.count
            HStack(spacing: 10) {
                Text(d == today ? I18n.t("오늘") : d == yest ? I18n.t("어제") : d).font(.bt(size: 11.5, weight: .heavy)).kerning(1.1)
                    .foregroundStyle(OldColor.of(0xA8BCCC, look))
                if n > 0 { NChip(s: I18n.tsub("신규 {n}", ["n": n]), look: look) }
            }.padding(.horizontal, 18).padding(.top, 16)
            ForEach(Array(list.enumerated()), id: \.offset) { _, x in draw(x) }
        }
    }

    // 관 자료 한 줄 (옛 앱 krRow)
    @ViewBuilder private func krRow(_ n: J, _ look: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if News.isNew(n, seenAt) { NChip(s: I18n.t("신규"), look: look) }
                Text(tr.newsShow(News.title(n))).font(.bt(size: 14, weight: .semibold)).lineSpacing(3).foregroundStyle(OldColor.of(0xF1F7FC, look))
            }
            HStack {
                let press = n.s("press") ?? ""
                Text((n.s("source") ?? "") + (press.isEmpty ? "" : " · " + press)).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x6B8298, look))
                Spacer()
                NLinkBtn(s: I18n.t("원문"), look: look) { openLink(n.s("link")) }
            }
        }.padding(.horizontal, 18).padding(.vertical, 15)
        NDivider(look: look)
    }
    // 기사 한 줄 (옛 앱 wwRow)
    @ViewBuilder private func wwRow(_ n: J, _ look: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                HStack(spacing: 6) {
                    if News.isNew(n, seenAt) { NChip(s: I18n.t("신규"), look: look) }
                    Text(tr.newsShow(News.title(n))).font(.bt(size: 15, weight: .semibold)).lineSpacing(4).foregroundStyle(OldColor.of(0xF1F7FC, look))
                }.frame(maxWidth: .infinity, alignment: .leading)
                if let cat = n.s("cat"), !cat.isEmpty { NChip(s: News.catName(cat), look: look) }
            }
            let sm = News.sum(n)
            if !sm.isEmpty { Text(tr.newsShow(sm)).font(.bt(size: 12.5)).lineSpacing(5).foregroundStyle(OldColor.of(0x9BA1A9, look)).padding(.top, 7).padding(.bottom, 10) }
            HStack {
                Text(n.s("source") ?? "").font(.bt(size: 11)).foregroundStyle(OldColor.of(0x6B8298, look))
                Spacer()
                NLinkBtn(s: I18n.t("원문 보기"), look: look) { openLink(n.s("link")) }
            }
        }.padding(.horizontal, 18).padding(.vertical, 15)
        NDivider(look: look)
    }

    // 연재 (옛 앱 seriesHtml) — 연재자면 올리는 단추, 아니면 신청하는 길
    @ViewBuilder private func seriesList(_ look: String) -> some View {
        let can = nw.admin != nil && nw.canSeries()
        let td = OldColor.of(0x6B8298, look)
        if !can { applyBox(look) }
        let rows = nw.series ?? []
        if rows.isEmpty { NoneText(s: I18n.t("아직 올라온 연재가 없습니다."), look: look, left: true) }
        else {
            // 옛 seriesHtml — 연재 목록도 보는 사람 말로 (trListAuto('series') · trRow · seriesShowName)
            Color.clear.frame(height: 0).task(id: rows.count) { tr.listAuto("series", rows) { x in (x.s("title") ?? "") + " " + (x.s("sname") ?? "") } }
            ForEach(Array(News.seriesGroups(rows).enumerated()), id: \.offset) { _, g in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .bottom) {
                        let gName = g.items.first.map { tr.row("series", $0.id, "sname", g.name) } ?? g.name
                        Text(gName.isEmpty ? I18n.t("연재에 포함되지 않은 글") : gName).font(.bt(size: 13.5, weight: .heavy)).foregroundStyle(OldColor.of(0xD6E2EC, look))
                        Spacer()
                        Text(I18n.tsub("{n}편@@개수", ["n": g.items.count])).font(.bt(size: 11)).foregroundStyle(td)
                        SubBtn(name: g.name)
                    }.padding(.horizontal, 22).padding(.bottom, 6)
                    ForEach(Array(g.items.enumerated()), id: \.offset) { _, x in
                        Button { open = x } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    if let no = x.s("no"), !no.isEmpty, no != "0" { NChip(s: I18n.tsub("{n}편", ["n": noStr(no)]), look: look) }
                                    Text(tr.row("series", x.id, "title", x.s("title"))).font(.bt(size: 16, weight: .semibold)).foregroundStyle(OldColor.of(0xF1F7FC, look)).multilineTextAlignment(.leading)
                                }
                                let meta = [x.s("author") ?? "", x.s("source") ?? "", String((x.s("date") ?? "").prefix(10))].filter { !$0.isEmpty }.joined(separator: " · ")
                                if !meta.isEmpty { Text(meta).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x8098AD, look)) }
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 15).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        NDivider(look: look)
                    }
                }.padding(.top, 18).padding(.bottom, 6)
            }
        }
    }

    // 연재자 신청 (옛 앱 seriesApplyHtml)
    @ViewBuilder private func applyBox(_ look: String) -> some View {
        let tx = OldColor.of(0x7C93A8, look)
        VStack(alignment: .leading, spacing: 8) {
            if !asked.isEmpty {
                Text(I18n.t("연재자 신청을 보냈습니다.") + " (" + String(asked.prefix(10)) + ")").font(.bt(size: 12.5, weight: .bold)).foregroundStyle(tx)
                Text(I18n.t("운영자가 확인 후 권한을 켜 드리면 여기에 글쓰기 버튼이 표시됩니다.")).font(.bt(size: 12.5)).lineSpacing(5).foregroundStyle(tx)
                Button(I18n.t("다시 보내기")) { startApply() }.buttonStyle(.mr)
            } else {
                Text(Rich.safe(I18n.t("연재는 <b>허락받은 분만</b> 올릴 수 있습니다. 다른 사람의 글을 옮겨 싣는 공간이기 때문입니다."))).font(.bt(size: 12.5)).lineSpacing(5).foregroundStyle(tx)
                Text(I18n.t("직접 쓰신 항해기나 허락을 받아 전재할 글이 있으면 신청해 주세요.")).font(.bt(size: 12.5)).lineSpacing(5).foregroundStyle(tx)
                Button(I18n.t("연재자 신청")) { startApply() }.buttonStyle(.mr)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 22)
    }
    private func startApply() {
        if Login.user == nil { Say.tell(I18n.t("연재자 신청은 로그인 후 하실 수 있습니다.")); return }
        apply = true
    }
}

private struct OpenJ: Identifiable { let j: J; var id: String { j.id } }
private struct SWOpen: Identifiable { let id = UUID(); let x: J? }

// 연재자 신청 창 (옛 앱 applySeries — openForm: 글 종류 고르기 · 작성할 글 소개 · 그동안 쓰신 글)
private struct SeriesApply: View {
    let onClose: () -> Void
    let onSent: () -> Void
    @State private var mine = true
    @State private var about = ""
    @State private var link = ""
    @State private var err = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(I18n.t("운영자가 확인한 후 켜 드립니다. 켜지면 뉴스 ▸ 연재에 글쓰기 버튼이 나타납니다.")).font(.bt(size: 14)).foregroundStyle(Sem.cur.muted)
                    Text(I18n.t("글 종류")).font(.bt(size: 14)).foregroundStyle(Sem.cur.muted)
                    ForEach([(true, "직접 쓴 글", "항해기 · 정비기 · 기고"), (false, "옮긴 글", "원작자 허락을 받아 옮긴 글")], id: \.1) { v, n, s in
                        let on = mine == v
                        Button { mine = v } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(I18n.t(n)).font(.bt(size: 17, weight: .semibold)).foregroundStyle(.primary)
                                Text(I18n.t(s)).font(.bt(size: 14)).foregroundStyle(Sem.cur.muted)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                            .background(RoundedRectangle(cornerRadius: 12).fill(on ? Color.accentColor.opacity(0.18) : Color.clear))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? Color.accentColor : Color.gray.opacity(0.5), lineWidth: 1))
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    Text(I18n.t("작성할 글 소개")).font(.bt(size: 14)).foregroundStyle(Sem.cur.muted)
                    ZStack(alignment: .topLeading) {
                        if about.isEmpty { Text(I18n.t("무엇을 얼마나 쓰실 생각인지 입력해 주세요")).font(.bt(size: 17)).foregroundStyle(Sem.cur.muted).padding(.horizontal, 5).padding(.vertical, 8) }
                        TextEditor(text: $about).font(.bt(size: 17)).frame(minHeight: 140).scrollContentBackground(.hidden)
                    }.padding(6).overlay(RoundedRectangle(cornerRadius: 8).stroke(err ? Sem.cur.red : Color.gray.opacity(0.5), lineWidth: 1))
                    if err { Text(I18n.t("어떤 글인지 입력해 주세요")).font(.bt(size: 13)).foregroundStyle(Sem.cur.red) }
                    Text(I18n.t("그동안 쓰신 글 (선택)")).font(.bt(size: 14)).foregroundStyle(Sem.cur.muted)
                    TextField("https://…", text: $link).font(.bt(size: 17)).textFieldStyle(.oldBox)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                }.padding(16)
            }
            .navigationTitle(I18n.t("연재자 신청"))
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: about) { _ in err = false }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(I18n.t("취소"), action: onClose) }
                ToolbarItem(placement: .confirmationAction) { Button(I18n.t("보내기")) { send() } }
            }
        }
    }
    private func send() {
        if about.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { err = true; return }
        let isMine = mine
        let ab = about.trimmingCharacters(in: .whitespacesAndNewlines)
        let lk = link.trimmingCharacters(in: .whitespacesAndNewlines)
        let close = onClose
        let sent = onSent
        Task { @MainActor in
            // 옮긴 글은 허락이 조건이다 — 신청 단계에서 미리 알려 둔다
            if !isMine, !(await Say.ask(I18n.t("옮긴 글은 저자·매체·원문 링크가 모두 있어야 등록됩니다.\n") + I18n.t("저작권자의 허락도 미리 받으셔야 합니다.\n\n확인하셨으면 신청하시겠습니까?"), ok: I18n.t("신청하기"))) { return }
            let text = [isMine ? "직접 쓴 글" : "옮긴 글 (허락 필요)", ab, lk.isEmpty ? "" : "그동안 쓴 글: " + lk].filter { !$0.isEmpty }.joined(separator: "\n")
            close()
            let r = await News.shared.supportSend(kind: "series", text: text, where: "home/news")
            if r == nil {
                News.shared.setSeriesAsked()
                sent()
                Say.tell(I18n.t("보내 주셔서 감사합니다.\n\n확인 후 수정하겠습니다."), kind: "good")
            } else if await Say.ask(I18n.t("보내지 못했습니다.\n\n") + (r ?? "") + I18n.t("\n\n메일로 보내시겠습니까?"), ok: I18n.t("보내기")) {
                // 옛 앱 supportMail — 제목에 [뱃일] 을 붙인다
                let ver = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""
                let who = Login.user?.email.map { "계정 " + $0 } ?? "로그인 안 함"
                let body = text + "\n\n─────────────\n" + "앱 " + ver + "\n" + who
                var q = URLComponents()
                q.scheme = "mailto"
                q.path = "help@baetnil.com"
                q.queryItems = [URLQueryItem(name: "subject", value: "[뱃일] " + I18n.t("연재자 신청")), URLQueryItem(name: "body", value: body)]
                if let u = q.url, UIApplication.shared.canOpenURL(u) { UIApplication.shared.open(u, options: [:], completionHandler: nil) }
                else { Say.tell(I18n.t("메일 앱을 열지 못했습니다.") + "\n\n" + I18n.tsub("{addr}으로 보내 주세요.", ["addr": "help@baetnil.com"]), kind: "bad") }
            }
        }
    }
}

// 연재 글 보기 (옛 앱 openSeries — 머리줄 · 편 · 저자 · 매체 · 날짜 · 원문 상자 · 본문 덩이 · 이 연재의 다른 글)
private struct SeriesView: View {
    let x: J
    let rows: [J]
    let onOpen: (J) -> Void
    var onEdit: (() -> Void)? = nil
    var onDel: (() -> Void)? = nil
    let onClose: () -> Void
    @ObservedObject private var st = Store.shared
    @ObservedObject private var tr = Tr.shared     // 옛 openSeries — trView('series') · trPick 제목 · trBar · trBlocks 본문
    var body: some View {
        let look = st.theme
        let tv = tr.view("series", x.id)
        let th = OldColor.of(0xF1F7FC, look)
        let tm = OldColor.of(0x8AA0B4, look)
        let td = OldColor.of(0x6B8298, look)
        VStack(spacing: 0) {
            HStack {
                Text(tr.row("series", x.id, "title", x.s("title"))).font(.bt(size: 17, weight: .bold)).foregroundStyle(th).padding(.leading, 8)
                Spacer()
                // ★ 4.120 — 할 일은 머리줄에 모은다. 긴 글 끝까지 내려가지 않아도 닿는다
                // 옛 openSeries actSet([수정, 삭제(.warn)]) → actHead — 하나면 .tab 단추, 둘이면 [⋯] → 아래에서 올라오는 칸
                ActHead(acts: [onEdit.map { HeadAct(name: "수정", run: $0) }, onDel.map { HeadAct(name: "삭제", warn: true, run: $0) }].compactMap { $0 })
                Button(action: onClose) { Text("✕").font(.bt(size: 20)).padding(8) }
            }.padding(.horizontal, 8).padding(.vertical, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        if let no = x.s("no"), !no.isEmpty, no != "0" { NChip(s: I18n.tsub("{n}편", ["n": noStr(no)]), look: look) }
                        Text([x.s("author") ?? "", x.s("source") ?? "", String((x.s("date") ?? "").prefix(10))].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x8A97A8, look))
                    }.padding(.horizontal, 14).padding(.vertical, 10)
                    Rectangle().fill(OldColor.of(0x12283E, look)).frame(height: 1)      // 옛 .postmeta border-bottom
                    // 옛 앱 notiSubBar — 어느 연재인지와 구독 단추
                    SubBar(name: News.seriesName(x))
                    TrBar(coll: "series", id: x.id, src: (x.s("title") ?? "") + " " + (x.s("body") ?? "")).padding(.horizontal, 14)
                    if !News.seriesMine(x) {
                        AlertCard(warn: false, title: I18n.t("원문")) {
                            if let ot = x.s("origTitle"), !ot.isEmpty { Text(ot).font(.bt(size: 13)).foregroundStyle(OldColor.of(0xD6E2EC, look)) }
                            if let l = x.s("link"), !l.isEmpty {
                                Button { openLink(l) } label: { Text(l).font(.bt(size: 11)).underline().foregroundStyle(OldColor.of(0x9CC6E8, look)).multilineTextAlignment(.leading) }
                                    .buttonStyle(.plain).padding(.top, 7)
                            }
                            Text(I18n.t("저작권자의 허락을 받아 게재했습니다. 무단 전재를 금합니다.")).font(.bt(size: 11)).foregroundStyle(tm).padding(.top, 7)
                        }
                    }
                    Blocks(blocks: tv != nil ? tr.blocks(News.seriesBody(x), tv?.s("body")) : News.seriesBody(x))
                    // 이 연재의 다른 글 — 혼자면 붙일 것이 없다
                    let name = News.seriesName(x)
                    if let g = News.seriesGroups(rows).first(where: { $0.name == name }), g.items.count >= 2 {
                        VStack(alignment: .leading, spacing: 0) {
                            Rectangle().fill(OldColor.of(0x1F2C38, look)).frame(height: 1)
                            Text(name.isEmpty ? I18n.t("연재에 포함되지 않은 글") : name).font(.bt(size: 12, weight: .bold)).foregroundStyle(td).padding(.top, 14).padding(.bottom, 8)
                            ForEach(Array(g.items.enumerated()), id: \.offset) { _, z in
                                let now = z.s("id") == x.s("id")
                                Button { if !now { onOpen(z) } } label: {
                                    HStack(spacing: 7) {
                                        if let no = z.s("no"), !no.isEmpty, no != "0" { NChip(s: I18n.tsub("{n}편", ["n": noStr(no)]), look: look) }
                                        Text(z.s("title") ?? "").font(.bt(size: 13.5, weight: now ? .heavy : .regular))
                                            .foregroundStyle(now ? OldColor.of(0xD6E2EC, look) : OldColor.of(0xC4C8CD, look)).multilineTextAlignment(.leading)
                                        Spacer(minLength: 0)
                                    }.padding(.vertical, 10).padding(.horizontal, 2).contentShape(Rectangle())
                                }.buttonStyle(.plain).disabled(now)
                            }
                        }.padding(.horizontal, 16).padding(.top, 26).padding(.bottom, 30)
                    }
                    Spacer(minLength: 40)
                }
            }
        }
    }
}

// 옛 앱 .wxbox — 특보가 떠 있을 때만 붉게
struct AlertCard<Content: View>: View {
    let warn: Bool
    let title: String
    @ViewBuilder let content: () -> Content
    @ObservedObject private var st = Store.shared
    var body: some View {
        let look = st.theme
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.bt(size: 13, weight: .medium)).foregroundStyle(OldColor.of(warn ? 0xF0958C : 0xF1F7FC, look)).padding(.bottom, 4)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 15).padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: 16).fill(OldColor.of(warn ? 0x2A181B : 0x13202B, look)))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(warn ? OldColor.of(0x53363A, look) : Color.clear, lineWidth: 1))
        .padding(.horizontal, 16).padding(.vertical, 6)
    }
}

/// 해상 특보 상자 — 옛 앱 wxAlertBox: 일본 예보구면 気象庁 · 러시아 극동·먼 바다면 METAREA XI · 그 밖은 기상청
struct WxAlertBox: View {
    let la: Double?
    let lo: Double?
    let boat: J?
    @ObservedObject private var st = Store.shared
    @ObservedObject private var nw = News.shared

    private var key: String { "\(la ?? -999),\(lo ?? -999),\(boat?.id ?? ""),\(boat?.n("lat") ?? -999),\(boat?.n("lon") ?? -999)" }

    var body: some View {
        let look = st.theme
        Group {
            if let here = nw.seaHere(la, lo, boat) { jpBox(here, look) }
            else if News.farSea(la, lo) { mwBox(look) }
            else { krBox(look) }
        }
        .task(id: key) {
            await nw.loadKr()
            if News.farSea(la, lo) { await nw.loadMW() }
            await nw.loadSeaJP()
            if nw.seaMine(boat) != nil || (la != nil && lo != nil && nw.seaAt(la, lo) != nil) { await nw.loadJW(force: true) }
            nw.markWxSeen(boat)
        }
    }

    private func bodyT(_ s: String, _ look: String) -> some View { Text(s).font(.bt(size: 13)).lineSpacing(5).foregroundStyle(OldColor.of(0xD6E2EC, look)) }
    private func foot(_ s: String, _ look: String, link: String? = nil, url: String? = nil, mono: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 0) {
            let tail = (link != nil && !s.isEmpty) ? " · " : ""
            if !(s + tail).isEmpty { Text(s + tail).font(mono ? .bt(size: 11, design: .monospaced) : .bt(size: 11)).foregroundStyle(OldColor.of(0x8AA0B4, look)) }
            if let link {
                Button { openLink(url) } label: { Text(link).font(.bt(size: 11)).underline().foregroundStyle(OldColor.of(0x9CC6E8, look)) }.buttonStyle(.plain)
            }
        }.padding(.top, 7)
    }
    private func hm(_ iso: String?) -> String {
        guard let d = isoDate(iso) else { return "" }
        let c = Calendar.current.dateComponents([.month, .day, .hour, .minute], from: d)
        return String(format: "%02d-%02d %02d:%02d", c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }

    // ① 일본 해상경보 (jwAlertBox)
    @ViewBuilder private func jpBox(_ here: News.Here, _ look: String) -> some View {
        let area = J(o: here.area)
        let haeyeok = News.jwSeaName(area.s("n"))
        let jlink = I18n.t("일본 기상청에서 실시간 확인")
        let jurl = "https://www.jma.go.jp/bosai/seawarning/"
        let src = I18n.t("출처: 일본 기상청(気象庁) 해상경보 · 해역 경계는 기상청 예보구 자료")
        let w = nw.jw
        if w == nil || (w?["ok"] as? Bool) != true {
            AlertCard(warn: false, title: I18n.t("일본 해상경보") + " · " + haeyeok) {
                bodyT(I18n.t("일본 기상청 해상경보를 가져오지 못했습니다. 아래에서 직접 확인해 주세요"), look)
                foot("", look, link: jlink, url: jurl)
                foot(src, look)
            }
        } else {
            let mine = News.jwMineZones(w, here.area)
            let rest = ((w?["zones"] as? [Any])?.count ?? 0) - mine.count
            let whenS = hm(J(o: w ?? [:]).s("read"))
            if !mine.isEmpty {
                AlertCard(warn: true, title: I18n.t("일본 해상경보 발효 중")) {
                    ForEach(Array(mine.enumerated()), id: \.offset) { _, z in
                        let k = News.JMA_KIND[z.s("kind") ?? ""]
                        let name = News.jwSeaName(z.s("reg"))
                        let orig = [name == z.s("reg") ? "" : (z.s("reg") ?? ""), z.s("kind") ?? "", k.map { $0.en + " [" + $0.sym + "]" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                        let under = [k.map { $0.how.isEmpty ? "" : I18n.t($0.how) } ?? "", orig].filter { !$0.isEmpty }.joined(separator: " · ")
                        (Text(name).font(.bt(size: 15, weight: .bold)) + Text(" — " + (k.map { I18n.t($0.ko) } ?? (z.s("kind") ?? ""))).font(.bt(size: 15)))
                            .foregroundStyle(OldColor.of(0xD6E2EC, look)).padding(.top, 6)
                        Text(under).font(.bt(size: 12)).lineSpacing(3).foregroundStyle(OldColor.of(0x8AA0B4, look)).padding(.bottom, 2)
                    }
                    foot(I18n.tsub(here.byWx ? "날씨 지점 {r}" : "내 배 위치 {r}", ["r": haeyeok]) + " · " + I18n.t("읽음") + " " + whenS, look, link: jlink, url: jurl)
                    foot(src, look)
                }
            } else {
                AlertCard(warn: false, title: I18n.t("일본 해상경보") + " · " + haeyeok) {
                    bodyT(I18n.t("이 해역에 발효 중인 일본 해상경보 없음") + (rest > 0 ? " · " + I18n.tsub("다른 해역 {n}구역 발효 중", ["n": rest]) : ""), look)
                    foot(I18n.t("읽음") + " " + whenS, look, link: jlink, url: jurl)
                    foot(src, look)
                }
            }
        }
    }

    // ② 러시아 극동 · 먼 바다 — METAREA XI (mwAlertBox)
    @ViewBuilder private func mwBox(_ look: String) -> some View {
        let W = nw.mw.map { J(o: $0) }
        let noaa = W?.s("via") == "noaa"
        let fl = noaa ? I18n.t("원문 보기") + " (NOAA)" : I18n.t("원문 보기 (WMO)")
        let fu = noaa ? "https://tgftp.nws.noaa.gov/data/raw/ww/wwjp27.rjtd..txt" : "https://wwmiws.wmo.int/index.php/metareas/bulletinset/11/html"
        let src = I18n.t(noaa ? "출처 — 일본 기상청 먼바다 경보 (WWJP27 · 미국 NOAA 사본)" : "출처 — WMO METAREA XI 먼바다 경보 (일본 기상청 발표 WWJP90)")
        if W == nil || W?.b("ok") != true || la == nil || lo == nil {
            AlertCard(warn: false, title: I18n.t("먼바다 해상경보")) {
                bodyT(I18n.t("먼바다 해상경보를 불러오지 못했습니다. 아래에서 직접 확인해 주세요"), look)
                foot("", look, link: fl, url: fu)
                foot(src, look)
            }
        } else {
            let mine = nw.mwFor(la ?? 0, lo ?? 0)
            let whenS = hm(W?.s("read")) + (W?.b("stale") == true ? " · " + I18n.t("저장해 둔 자료") : "")
            if !mine.isEmpty {
                AlertCard(warn: true, title: I18n.t("먼바다 해상경보 발효 중")) {
                    ForEach(Array(mine.enumerated()), id: \.offset) { _, w in
                        let kt = (w.o["kt"] as? [Any])?.map { Val.str($0) }
                        bodyT(News.mwKindName(w) + ((kt?.count ?? 0) >= 2 ? " · " + I18n.tsub("바람 {a}~{b}kt", ["a": kt![0], "b": kt![1]]) : ""), look)
                        foot(String((w.s("text") ?? "").prefix(240)), look, mono: true)
                    }
                    foot(I18n.t("읽음") + " " + whenS, look, link: fl, url: fu)
                    foot(src, look)
                }
            } else {
                AlertCard(warn: false, title: I18n.t("먼바다 해상경보")) {
                    bodyT(I18n.t("이 지점에 발효 중인 먼바다 경보는 없습니다"), look)
                    foot(I18n.t("읽음") + " " + whenS, look, link: fl, url: fu)
                    foot(src, look)
                }
            }
        }
    }

    // ③ 기상청 해상 특보
    @ViewBuilder private func krBox(_ look: String) -> some View {
        let w = nw.myWarnings(boat)
        let kl = I18n.t("기상청 실시간 확인")
        let ku = "https://www.weather.go.kr/w/special-report/overall.do"
        let up = J(o: nw.kr ?? [:]).s("updated") ?? ""
        let whenS: String = up.count >= 16 ? String(Array(up)[5..<16]).replacingOccurrences(of: "T", with: " ") : ""
        let landL = w?.land ?? []
        let reg = (w?.region ?? "").isEmpty ? "" : " · " + I18n.tsub("{r} 해역", ["r": I18n.t(w?.region ?? "")])
        if let w, !w.active.isEmpty || !landL.isEmpty {
            AlertCard(warn: true, title: I18n.t("해상 특보 발효 중") + reg) {
                // 해상과 육상을 줄을 나눠 보여 준다 — 해상은 「나갈 수 있나」, 육상은 「매어 둔 배가 괜찮나」
                if !w.active.isEmpty { ForEach(Array(w.active.enumerated()), id: \.offset) { _, s in bodyT(s, look) } }
                else { foot(I18n.t("해상 특보는 없습니다"), look) }
                if !landL.isEmpty {
                    Text(I18n.t("육상 특보")).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x8AA0B4, look)).padding(.top, 6)
                    ForEach(Array(landL.enumerated()), id: \.offset) { _, s in bodyT(s, look) }
                }
                if !w.note.isEmpty { foot(w.note, look) }
                foot(I18n.tsub("수집 {when}", ["when": whenS]), look, link: kl, url: ku)
            }
        } else {
            AlertCard(warn: false, title: I18n.t("해상 특보") + reg) {
                bodyT(w.map { $0.summary.isEmpty ? I18n.t("수집된 특보 없음") : $0.summary } ?? I18n.t("특보 수집 대기 중"), look)
                if let w, !w.note.isEmpty { foot(w.note, look) }
                HStack(spacing: 0) {
                    Button { openLink(ku) } label: { Text(kl).font(.bt(size: 11)).underline().foregroundStyle(OldColor.of(0x9CC6E8, look)) }.buttonStyle(.plain)
                    Text(" · " + I18n.t("출항 판단은 실시간 페이지 기준")).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x8AA0B4, look))
                }.padding(.top, 7)
            }
        }
    }
}

// 옛 writeSeries 의 문 — 보기 전용(guardEdit) → 연재 권한 → 남이 올린 연재는 못 고친다
@MainActor private func seriesGate(_ x: J?) async -> Bool {
    if !(await needEdit("연재 글을 올리거나 수정합니다.")) { return false }
    if !News.shared.canSeries() { Say.tell(I18n.t("연재 글을 올릴 권한이 없습니다")); return false }
    if let x, !News.shared.canEditSeries(x) { Say.tell(I18n.t("다른 사람이 올린 연재는 수정할 수 없습니다.\n\n작성자만 수정할 수 있습니다.")); return false }
    return true
}
