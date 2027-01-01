import SwiftUI

/*
 * 알림 — 옛 앱 openNoti · notiToggleAll · notiToggle · notiTime · notiPick · notiWakeAll ·
 *   notiSubToggle · notiCatToggle · notiSubBtn · notiSubBar · newsCats · openNotiCats · openNotiSubs · notiSoonHtml ·
 *   maintNotiRow · maintNotiToggle · maintSnooze 그대로. 안드로이드 NotiUi.kt 와 같다.
 */

@MainActor private func notiDeniedTell() {
    Say.tell(I18n.t("휴대폰에서 이 앱의 알림이 차단되어 있습니다.\n\n휴대폰 설정 → 앱 → 뱃일 → 알림에서 켜 주세요."), big: true)
}

// ★ 전체 알림이 꺼져 있으면 구독해 봐야 아무것도 안 온다. 처음 구독할 때 같이 켜 주되, 말없이 켜지는 않는다.
@MainActor private func notiWakeAll() async -> Bool {
    let n = Noti.shared
    if n.cfg.on { return true }
    if await Noti.ask() == "denied" {
        notiDeniedTell()
        return false
    }
    var c = n.cfg
    c.on = true
    n.set(c)
    Say.tell(I18n.t("알림을 함께 켰습니다.\n\n메뉴 › 설정 › 알림 에서 언제든 끄실 수 있습니다."), kind: "good")
    return true
}

@MainActor func notiSubToggle(_ name: String) {
    let s = name.trimmingCharacters(in: .whitespaces)
    if s.isEmpty { return }
    Task { @MainActor in
        var list = Noti.shared.cfg.series
        if let i = list.firstIndex(of: s) { list.remove(at: i) }
        else {
            if !(await notiWakeAll()) { return }
            list.append(s)
        }
        var c = Noti.shared.cfg
        c.series = list
        Noti.shared.set(c)
    }
}

@MainActor func notiCatToggle(_ kind: String, _ cat: String) {
    let s = cat.trimmingCharacters(in: .whitespaces)
    if s.isEmpty { return }
    Task { @MainActor in
        var list = Noti.cats(Noti.shared.cfg, kind)
        if let i = list.firstIndex(of: s) { list.remove(at: i) }
        else {
            if !(await notiWakeAll()) { return }
            list.append(s)
        }
        Noti.shared.set(Noti.withCats(Noti.shared.cfg, kind, list))
    }
}

// 연재 구독 단추 — 세 자리가 같은 것을 쓴다 (옛 앱 notiSubBtn)
struct SubBtn: View {
    let name: String
    @ObservedObject private var nt = Noti.shared
    var body: some View {
        let n = name.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty {
            if nt.cfg.series.contains(n) {
                Button(I18n.t("구독 중")) { notiSubToggle(n) }.buttonStyle(.ok)
            } else {
                Button(I18n.t("구독")) { notiSubToggle(n) }.buttonStyle(.mr)
            }
        }
    }
}

// 연재 글 위쪽 — 어느 연재인지와 구독 단추 (옛 앱 notiSubBar)
struct SubBar: View {
    let name: String
    var body: some View {
        let n = name.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty {
            HStack {
                Text(n).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)   // 옛 .subbar .mrm
                SubBtn(name: n)
            }.padding(.horizontal, 18).padding(.vertical, 4)
        }
    }
}

// 뉴스 위 「관심 분야 선택」 단추 (옛 앱 catBar)
struct CatBar: View {
    let onOpen: () -> Void
    @ObservedObject private var nt = Noti.shared
    var body: some View {
        let n = nt.cfg.krCats.count + nt.cfg.wwCats.count
        HStack {
            Spacer()
            Button(action: onOpen) {
                HStack(spacing: 6) {
                    Text(I18n.t("관심 분야 선택"))
                    if n > 0 { OChip(s: String(n)) }
                }
            }.buttonStyle(.mr)
        }.padding(.horizontal, 20).padding(.vertical, 6)
    }
}

// 목록에 실제로 있는 분야만 (옛 앱 newsCats) — 이미 골라 둔 것은 오늘 목록에 없어도 남긴다
@MainActor func newsCats(_ kind: String) -> [String] {
    let nw = News.shared
    let lang = I18n.lang()
    let gov = (nw.kr?["gov"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) }
    let items = (nw.news?["items"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }.map { J(o: $0) }
    let home = lang == "ko" ? gov : items.filter { ($0.s("lang") ?? "en") == lang }
    let world = lang == "ko" ? items : items.filter { ($0.s("lang") ?? "en") != lang }
    var out: [String] = []
    for n in (kind == "ww" ? world : home) {
        let c = (n.s("cat") ?? "").trimmingCharacters(in: .whitespaces)
        if !c.isEmpty && !out.contains(c) { out.append(c) }
    }
    for c in Noti.cats(Noti.shared.cfg, kind) where !out.contains(c) { out.append(c) }
    let ko = Locale(identifier: "ko")
    return out.sorted { $0.compare($1, locale: ko) == .orderedAscending }
}

private struct NotiSoon: View {
    var body: some View {
        // 옛 notiSoonHtml — .mrnone 왼쪽
        ONone(s: I18n.t("알림 발송 기능은 아직 준비 중입니다. 여기서 선택하신 설정은 저장해 두었다가 준비가 끝나면 적용합니다."), left: true).padding(.horizontal, 20)
    }
}

private struct NotiLbl: View {
    let s: String
    var body: some View {
        // 옛 .notilbl{12px; #7b8794; 600; padding:14px 12px 2px}
        Text(s).font(.bt(size: 12, weight: .semibold)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme))
            .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 6)
    }
}

// 고르는 칩 (옛 앱 .catbtn · .optb)
private struct NotiChip: View {
    let s: String
    let on: Bool
    let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            Text(s).font(.bt(size: 16)).padding(.horizontal, 12).padding(.vertical, 6)
                .foregroundStyle(on ? Color.white : Color.primary)
                .background(Capsule().fill(on ? Sem.cur.accent : Color.clear))
                .overlay(Capsule().stroke(Sem.cur.line, lineWidth: 1))
        }.buttonStyle(.plain)
    }
}

// 관심 분야 고르기 (옛 앱 openNotiCats)
struct NotiCatsScreen: View {
    var onClose: (() -> Void)? = nil
    @ObservedObject private var nt = Noti.shared
    @ObservedObject private var nw = News.shared
    @State private var ready = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !ready {
                    ONone(s: I18n.t("불러오는 중…"))
                } else {
                    ONone(s: I18n.t("선택한 분야의 소식만 매일 아침 한 번에 알려 드립니다."), left: true).padding(.horizontal, 20)   // 옛 .mrnone 왼쪽
                    let blocks = [("kr", News.homeName()), ("ww", I18n.t("세계 소식"))].map { ($0.0, $0.1, newsCats($0.0)) }.filter { !$0.2.isEmpty }
                    ForEach(blocks, id: \.0) { kind, title, cats in
                        NotiLbl(s: title)
                        // 옛 .catwrap{flex-wrap; gap 8px; padding 4px 20px 16px} · .catbtn
                        FlowWrap(sp: 8) {
                            ForEach(cats, id: \.self) { c in
                                OptB(label: News.catName(c), on: Noti.cats(nt.cfg, kind).contains(c), cat: true) { notiCatToggle(kind, c) }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 16)
                    }
                    if blocks.isEmpty { ONone(s: I18n.t("아직 수집된 소식이 없어 선택할 분야가 없습니다.")) }
                    NotiSoon()
                }
            }
        }
        .navigationTitle(I18n.t("관심 분야"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { onClose() } label: { Image(systemName: "chevron.left") }.accessibilityLabel(I18n.t("뒤로"))
                }
            }
        }
        .task {
            if nw.kr == nil { await nw.loadKr() }
            if nw.news == nil { await nw.loadNews() }
            ready = true
        }
    }
}

// 구독한 연재 (옛 앱 openNotiSubs) — 없어진 연재라도 구독해 두었으면 보여 준다
struct NotiSubsScreen: View {
    @ObservedObject private var nt = Noti.shared
    @ObservedObject private var nw = News.shared
    @State private var ready = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !ready {
                    ONone(s: I18n.t("불러오는 중…"))
                } else {
                    let names = subNames()
                    if names.isEmpty { ONone(s: I18n.t("아직 올라온 연재가 없습니다.")) }
                    ForEach(names, id: \.self) { n in
                        HStack {
                            Text(n).font(.bt(size: 16)).frame(maxWidth: .infinity, alignment: .leading)
                            SubBtn(name: n)
                        }.padding(.horizontal, 20).padding(.vertical, 8)
                        Divider()
                    }
                    NotiSoon()
                }
            }
        }
        .navigationTitle(I18n.t("구독한 연재"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await nw.loadSeries()
            ready = true
        }
    }
    private func subNames() -> [String] {
        var names: [String] = []
        for x in nw.series ?? [] {
            let n = News.seriesName(x)
            if !n.isEmpty && !names.contains(n) { names.append(n) }
        }
        for n in nt.cfg.series where !names.contains(n) { names.append(n) }
        return names
    }
}

// 켜고 끄는 줄 (옛 앱 openNoti row)
private struct NotiRow: View {
    let title: String
    let sub: String
    let on: Bool
    let flip: () -> Void
    var body: some View {
        HStack {
            NotiText(title: title, sub: sub)
            NotiSw(on: on, look: Store.shared.theme) { flip() }
        }.modifier(NotiCell())
    }
}

// 골라 둔 것이 몇 개인가를 보여 주고 고르러 가는 줄 (옛 앱 openNoti go)
private struct NotiGo: View {
    let title: String
    let sub: String
    let n: Int
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack {
                NotiText(title: title, sub: sub)
                if n > 0 { OChip(s: I18n.tsub("{n}개", ["n": n])) }
                Text("›").font(.bt(size: 18)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).padding(.leading, 8)
            }.modifier(NotiCell())
        }.buttonStyle(.plain)
    }
}

// 눌러서 고르는 줄 (옛 앱 maintWhenRows pick) — 숫자를 손으로 찍게 하지 않는다
private struct NotiPick: View {
    let lbl: String
    let opts: [Int]
    let cur: Int
    let name: (Int) -> String
    let pick: (Int) -> Void
    var body: some View {
        // 옛 maintWhenRows — .mrrow.optrow{gap 6px; 넘치면 다음 줄; padding-bottom 10px} · .lbl{12px; #7b8794; 74px}
        //   .optb{높이 38 · 모서리 19 · 13px · #1B2733 · 선 #2A3B4C · #C6D3DF} · .optb.on{#173A2C · 선 #2E6B4F · #8FD9B4 · 700}
        let lk = Store.shared.theme
        HStack(alignment: .top, spacing: 6) {
            Text(lbl).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, lk)).frame(width: 74, alignment: .leading).padding(.top, 10)
            FlowWrap(sp: 6) {
                ForEach(opts, id: \.self) { v in OptB(label: name(v), on: cur == v) { pick(v) } }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 10)
    }
}

// 시각 칸 (옛 앱 hmField) — 숫자 자판으로 치고, 친 것을 말로 되비친다
struct HmField: View {
    let value: String
    let onSet: (String) -> Void
    @State private var txt = ""
    @FocusState private var focus: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            TextField("--:--", text: $txt)
                .keyboardType(.numberPad)
                .font(.bt(size: 16))
                .frame(width: 90)
                .textFieldStyle(.oldBox)
                .focused($focus)
                .onChange(of: txt) { v in
                    let x = Hm.type(v)
                    if x != v { txt = x }
                }
                .onChange(of: focus) { f in if !f { commit() } }
                .onSubmit { commit() }
            let say = Hm.say(txt)
            if !say.isEmpty { Text(say).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).lineLimit(1).frame(width: 90).padding(.top, 3) }   // 옛 .hmsay
        }
        .onAppear { txt = Hm.norm(value) }
        .onChange(of: value) { v in txt = Hm.norm(v) }
    }
    private func commit() {
        guard let v = Hm.parse(txt) else {
            Say.tell(I18n.t("시각은 0000~2359 사이로 입력해 주세요."))
            txt = Hm.norm(value)
            return
        }
        txt = v
        if !v.isEmpty && v != Hm.norm(value) { onSet(v) }
    }
}

// 알림 화면 (옛 앱 openNoti)
struct NotiScreen: View {
    @ObservedObject private var nt = Noti.shared
    @State private var page: String? = nil
    var body: some View {
        let d = nt.cfg
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                NotiRow(title: I18n.t("알림 받기"), sub: I18n.t("이 설정을 끄면 아래 알림이 모두 꺼집니다"), on: d.on) {
                    if d.on {
                        flip { $0.on = false }
                    } else {
                        Task { @MainActor in
                            if await Noti.ask() == "denied" { notiDeniedTell() } else { flip { $0.on = true } }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    NotiLbl(s: I18n.t("나에게 오는 알림"))
                    NotiRow(title: I18n.t("내 글에 댓글"), sub: I18n.t("게시판 · 정박지"), on: d.myComment) { flip { $0.myComment.toggle() } }
                    FcmLine()
                    NotiLbl(s: I18n.t("내 배"))
                    NotiRow(title: I18n.t("정비 · 점검 기한"), sub: Noti.whenText(d), on: d.maint) { flip { $0.maint.toggle() } }
                    if d.maint {
                        NotiPick(lbl: I18n.t("사전 알림"), opts: Noti.BEFORE_OPT, cur: d.maintBefore, name: Noti.beforeName) { v in flip { $0.maintBefore = v } }
                        NotiPick(lbl: I18n.t("기한 경과 후 다시 알림"), opts: Noti.AGAIN_OPT, cur: d.maintAgain, name: Noti.againName) { v in flip { $0.maintAgain = v } }
                        // 옛 .mrrow.optrow — .lbl(12px #7b8794 · 74px) + 시각 칸
                        HStack(alignment: .top, spacing: 6) {
                            Text(I18n.t("알림 시각")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).frame(width: 74, alignment: .leading).padding(.top, 10)
                            HmField(value: d.maintAt) { v in flip { $0.maintAt = v.isEmpty ? "09:00" : v } }
                            Spacer(minLength: 0)
                        }.padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 10)
                        if d.maintAgain > 0 {
                            // 옛 빈 .lbl 뒤 .mrm(12px #7b8794)
                            HStack(spacing: 6) {
                                Color.clear.frame(width: 74, height: 1)
                                Text(I18n.tsub("기한이 지난 후 최대 {n}번 다시 알립니다", ["n": Noti.AGAIN_TIMES]))
                                    .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
                            }.padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 10)
                        }
                        if d.on { AlarmLine() }
                    }
                    NotiRow(title: I18n.t("우리 배 출항 예정"), sub: I18n.t("일정을 등록한 분이 선택한 사람에게만 전송됩니다"), on: d.boatPlan) { flip { $0.boatPlan.toggle() } }
                    NotiLbl(s: I18n.t("구독 · 관심"))
                    NotiGo(title: I18n.t("구독한 연재"), sub: I18n.t("연재에서 [구독]을 누르면 새 글이 올라올 때 알려 드립니다"), n: d.series.count) { page = "subs" }
                    NotiGo(title: I18n.t("관심 분야 소식"), sub: I18n.t("뉴스에서 [관심 분야 선택]을 누르면 선택할 수 있습니다"), n: d.krCats.count + d.wwCats.count) { page = "cats" }
                    NotiLbl(s: I18n.t("야간"))
                    NotiRow(title: I18n.t("야간 알림 끄기"), sub: I18n.t("그 사이에 온 알림은 아침에 한 번에 보내 드립니다"), on: d.quiet) { flip { $0.quiet.toggle() } }
                    HStack(spacing: 8) {
                        Text(I18n.t("시각")).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)   // 옛 .mrrow.notirow b.mrv
                        HmField(value: d.from) { v in if !v.isEmpty { flip { $0.from = v } } }
                        Text("~").foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme))
                        HmField(value: d.to) { v in if !v.isEmpty { flip { $0.to = v } } }
                    }.modifier(NotiCell())
                }.opacity(d.on ? 1 : 0.42).disabled(!d.on)   // 옛 .notioff{opacity:.42; pointer-events:none}
                // 옛 notiSoonHtml2 · 휴대폰 차단 안내 — .mrnone 왼쪽
                ONone(s: I18n.t("정비 · 점검 기한 알림은 휴대폰에서 직접 울립니다. 댓글 · 구독한 연재 · 관심 분야 알림은 로그인 후 앱에서만 받을 수 있습니다."), left: true).padding(.horizontal, 20)
                ONone(s: I18n.t("휴대폰에서 알림이 차단되어 있으면 여기서 켜도 알림이 오지 않습니다. 휴대폰 설정에서도 허용해 주세요."), left: true).padding(.horizontal, 20)
            }.padding(.bottom, 40)
        }
        .navigationTitle(I18n.t("알림"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: Binding(get: { page != nil }, set: { if !$0 { page = nil } })) {
            if page == "subs" { NotiSubsScreen() } else { NotiCatsScreen() }
        }
    }
    private func flip(_ f: (inout NotiCfg) -> Void) {
        var c = nt.cfg
        f(&c)
        nt.set(c)
    }
}

// 정비 상세 — 이 항목 알림 · 미루기 (옛 앱 maintNotiRow · maintNotiToggle · maintSnooze)
struct MaintNotiRow: View {
    let o: J
    let locked: Bool
    let set: (J) -> Void
    var body: some View {
        let on = Noti.itemOn(o)
        let sn = Noti.snoozed(o)
        // 옛 maintNotiRow — .mrrow.notirow(b.mrv · .mrm #7b8794 · 스위치) · 켜져 있으면 .mrrow(.mrm 미루기 · .minib · .minib.grn)
        let lk = Store.shared.theme
        VStack(alignment: .leading, spacing: 0) {
            MrRowV(label: "", look: lk) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(I18n.t("이 항목 알림")).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, lk))
                    Text(!on ? I18n.t("알림 받지 않음") : sn ? I18n.tsub("{d}까지 미뤄 둠", ["d": o.s("snooze") ?? ""]) : I18n.t("기한이 다가오면 알려 드립니다"))
                        .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, lk))
                }.frame(maxWidth: .infinity, alignment: .leading)
                // ★ 5.42 — 보기 전용이면 감춘다. 배 기록 it.noti 를 바꾼다
                if !locked {
                    NotiSw(on: on, look: Store.shared.theme) {
                        let v = !on
                        put { m in
                            m["noti"] = v
                            if v { m["snooze"] = "" }
                        }
                    }
                }
            } under: { EmptyView() }
            if !locked && on {
                MrRowV(label: "", look: lk) {
                    FlowWrap(sp: 6) {
                        Text(I18n.t("미루기")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, lk)).frame(minHeight: 32)
                        ForEach(Noti.SNOOZE, id: \.0) { days, name in
                            Button(I18n.t(name)) {
                                let d = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
                                put { m in
                                    m["snooze"] = MaintLast.ymd(d)
                                    m["noti"] = true
                                }
                            }.buttonStyle(MiniStyle())   // 옛 .minib
                        }
                        if !(o.s("snooze") ?? "").isEmpty {
                            Button(I18n.t("알림 다시 받기")) { put { m in m["snooze"] = "" } }.buttonStyle(MiniStyle(grn: true))   // 옛 .minib.grn
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                } under: { EmptyView() }
            }
        }
    }
    private func put(_ f: (inout [String: Any]) -> Void) {
        var m = o.o
        f(&m)
        m["seed"] = false
        set(J(o: m))
    }
}

// 몇 개 걸어 뒀는지, 못 걸었으면 왜 못 걸었는지 (옛 앱 maintAlarmHtml · maintAlarmNow)
private struct AlarmLine: View {
    @ObservedObject private var al = Alarm.shared
    var body: some View {
        let l = al.last
        let msg = !l.why.isEmpty ? I18n.t("알람을 설정하지 못했습니다") + " — " + l.why
            : l.n > 0 ? I18n.tsub("설정된 알람 {n}개", ["n": l.n])
            : I18n.t("설정할 기한이 없습니다. 정비 항목에 마지막 정비일을 입력하면 알람이 설정됩니다.")
        HStack(spacing: 8) {
            Text(msg).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)).padding(.top, 7).frame(maxWidth: .infinity, alignment: .leading)   // 옛 .mrm · color:#7b8794
            Button(I18n.t("다시 설정")) { Task { @MainActor in await Alarm.shared.sync() } }.buttonStyle(.mr)
        }.padding(.horizontal, 20).padding(.vertical, 4)
    }
}

// 이 폰이 서버 알림을 받을 수 있는 상태인가 (옛 앱 fcmLineHtml · fcmNow)
private struct FcmLine: View {
    @ObservedObject private var p = Push.shared
    var body: some View {
        let (ok, msg) = p.line()
        HStack(spacing: 8) {
            Text(msg).font(.bt(size: 12)).foregroundStyle(OldColor.of(ok ? 0x5FB894 : 0x7B8794, Store.shared.theme)).padding(.top, 7)   // 옛 .mrm · fcmline
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(I18n.t("다시 등록")) {
                Task { @MainActor in
                    if Noti.shared.cfg.on, await Noti.ask() == "denied" { notiDeniedTell() }
                    await Push.shared.register()
                }
            }.buttonStyle(.mr)
        }.padding(.horizontal, 20).padding(.bottom, 4)
    }
}


struct OptB: View {
    let label: String; let on: Bool; var cat = false; let go: () -> Void   // cat — 옛 .catbtn{9px 15px; #14304a · 선 #2a5a8a · #9ed0f5}
    @ObservedObject private var st = Store.shared
    var body: some View {
        let lk = st.theme
        Button(action: go) {
            Text(label).font(.bt(size: 13, weight: on ? .bold : .regular)).foregroundStyle(OldColor.of(on ? 0x8FD9B4 : cat ? 0x9ED0F5 : 0xC6D3DF, lk))
                .padding(.horizontal, cat ? 15 : 13).padding(.vertical, cat ? 9 : 8).frame(minHeight: 38)
                .background(Capsule().fill(OldColor.of(on ? 0x173A2C : cat ? 0x14304A : 0x1B2733, lk)))
                .overlay(Capsule().stroke(OldColor.of(on ? 0x2E6B4F : cat ? 0x2A5A8A : 0x2A3B4C, lk), lineWidth: 1))
        }.buttonStyle(.plain)
    }
}


// 옛 #mrPanel.full .mrrow.notirow — 유리 칸(rgba(9,24,39,.5) · 모서리 14 · 13px 15px) · b.mrv{450; var(--th)} · .mrm{12px; #7b8794}
private struct NotiCell: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.horizontal, 15).padding(.vertical, 13).frame(minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 14).fill(OldColor.of(0x091827, 0.5, Store.shared.theme)))
            .contentShape(Rectangle())
            .padding(.horizontal, 20).padding(.vertical, 4.5)
    }
}
private struct NotiText: View {
    let title: String; let sub: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme))
            if !sub.isEmpty { Text(sub).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, Store.shared.theme)) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}


// 옛 .notisw — 52×31 · 모서리 999 · 바탕 #2A3F55 (켜면 #5FB894) · 흰 동그라미 25 (왼쪽 3 → 24) · .16초
struct NotiSw: View {
    let on: Bool; let look: String
    let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            ZStack(alignment: .leading) {
                Capsule().fill(OldColor.of(on ? 0x5FB894 : 0x2A3F55, look))
                Circle().fill(Color.white).frame(width: 25, height: 25).offset(x: on ? 24 : 3)
            }
            .frame(width: 52, height: 31)
            .animation(.easeInOut(duration: 0.16), value: on)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

// 옛 input[type=checkbox] — 22×22 · accent-color #5FB894 · 어두운 화면은 color-scheme:dark
struct OldCheck: View {
    let on: Bool; let look: String
    let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(on ? OldColor.of(0x5FB894, look) : (look == "light" ? Color.white : Color(white: 0.23)))
                RoundedRectangle(cornerRadius: 4)
                    .stroke(on ? Color.clear : (look == "light" ? Color(white: 0.46) : Color(white: 0.52)), lineWidth: 1)
                if on { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.white) }
            }.frame(width: 22, height: 22).frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}
