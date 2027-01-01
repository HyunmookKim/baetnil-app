import SwiftUI
import UniformTypeIdentifiers

// ★ ☰ 차림표 — 옛 앱 서랍(로그인 · 계류장 · 설정 · 고객센터)과 설정(화면 · 언어 · 국가 · 클라우드 · 휴지통)을 한 화면에. 안드로이드 Settings.kt 와 같다.
//   「홈 화면에 추가」 · 「앱 업데이트」 는 웹 앱에만 있던 것이라 진짜 앱에는 없다(스토어가 업데이트한다).
private let THEMES = [("sunset", "노을", "새벽 바다 배경"), ("light", "흰색", "흰 바탕에 진한 글씨"), ("black", "검정", "검은 바탕에 밝은 글씨")]
private let SIZES: [(String, CGFloat)] = [("normal", 15), ("big", 19), ("bigger", 23)]
private let LANG_NAMES = ["ko": "한국어", "en": "English", "ru": "Русский", "ja": "日本語"]
private let COUNTRIES = [("kr", "대한민국"), ("jp", "일본"), ("ru", "러시아")]

struct SettingsView: View {
    var onClose: () -> Void
    var onSignOut: () -> Void
    var onNewBoat: () -> Void
    // ★ 옛 앱 ☰ 서랍 — 계정 · 계류장 · 운영자는 설정 안이 아니라 서랍에서 바로 연다 ("" = 설정 첫 화면)
    var start: String = ""
    @ObservedObject private var st = Store.shared
    @ObservedObject private var nw = News.shared
    @State private var lang = I18n.lang()
    @State private var info: String? = nil
    @State private var join = false
    @State private var wipe = false
    @State private var relog = 0      // 로그인한 뒤 계정 화면을 다시 그린다 (옛 emailSignIn → openAccount)
    @State private var pickFile = false
    @State private var ask: FormAsk? = nil      // 옛 openForm 글 칸 하나 (배 삭제 확인)

    // 옛 askDelBoat — 되돌릴 수 없으므로 무엇이 사라지는지 정확히 알린다. 그 뒤 배 이름을 그대로 적어야 지운다
    private func askDel(_ b: J) {
        Task {
            if !BoatDel.canDel(b) { Say.tell(I18n.t("선주만 배를 삭제할 수 있습니다")); return }
            if !(await needEdit("배를 삭제합니다.")) { return }
            let nm = b.s("name") ?? ""
            let isCur = b.id == st.cur
            let n = isCur ? st.allRecs(b.id, "items").count : 0
            let what = isCur ? I18n.tsub("물품 {n}개와 정비·수리·항해일지·도면", ["n": n]) : I18n.t("물품과 정비·수리·항해일지·도면")
            // ★ 검수 — 「먼저 파일로 저장해 두시길 권합니다」 라고만 하고 저장할 길이 없었다. 그 자리에서 이 배를 파일로 저장하게 한다.
            while true {
                let v = await Say.choose(I18n.tsub("'{name}' 을(를) 지울까요?", ["name": nm]),
                    [Say.Btn(name: I18n.t("파일로 먼저 저장하기"), v: "save"), Say.Btn(name: I18n.t("삭제"), v: "del", warn: true), Say.Btn(name: I18n.t("닫기"), v: nil)],
                    msg: I18n.tsub("이 배의 {what} 기록이 모두 삭제됩니다.", ["what": what]) + "\n" +
                        I18n.t("되돌릴 수 없습니다.") + "\n\n" + I18n.t("먼저 파일로 저장해 두시길 권합니다."))
                if v == "save" { backupData(b.id); continue }
                if v != "del" { return }
                break
            }
            // 옛 askDelBoat openForm — 「배 이름」 칸 하나 · 맨 아래 [취소] [삭제]
            guard let v = await FormAsk.run($ask, title: I18n.t("배 삭제 확인"), sub: I18n.tsub("되돌릴 수 없습니다. 지우려면 '{name}' 을 그대로 적어 주세요.", ["name": nm]),
                                            label: "배 이름", ph: nm, ok: "삭제") else { return }
            if v.trimmingCharacters(in: .whitespacesAndNewlines) != nm.trimmingCharacters(in: .whitespacesAndNewlines) {
                Say.tell(I18n.t("이름이 일치하지 않아 삭제하지 않았습니다"), big: true); return
            }
            await st.delBoat(b.id)
            if st.boatCount() == 0 { onClose(); onNewBoat() }
        }
    }

    var body: some View { body0.formAsk($ask) }
    @ViewBuilder private var body0: some View {
        if start == "acct" && relog >= 0 && Login.user == nil {
            // ★ 옛 openAccount — 로그인하지 않은 사람에게는 로그인 화면(동의 → 로그인 · 회원가입)
            AuthFlowView(start: "acct", onDone: { relog += 1; Store.shared.kick(); Task { await Loc.pushAgree() } }, onExit: onClose)
        } else if start == "admin" {
            // 옛 서랍 「운영자」 (dAdmin → openAdmin)
            NavigationStack {
                AdminScreen().toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("닫기"), action: onClose) } }
            }
        } else { page }
    }

    private var page: some View {
        NavigationStack {
            List {
                // 계정 (옛 openAccount — 서랍 「로그인」)
                if start == "acct" {
                Section {
                    if let u = Login.user {
                        // 옛 openAccount .mrrow — .mrlbl 「로그인」 · b.mrv 이메일
                        HStack(spacing: 12) {
                            Text(I18n.t("로그인")).font(.bt(size: 10.5, weight: .semibold)).kerning(0.12 * 10.5).foregroundStyle(OldColor.of(0x8398AC, st.theme)).frame(width: 58, alignment: .leading)
                            Text(u.email ?? u.displayName ?? "—").font(.bt(size: 15, weight: .bold)).foregroundStyle(Sem.cur.text)
                        }
                        ProfCard()
                        // 옛 openAccount — 오른쪽 [로그아웃] .mrbtn.warn
                        HStack {
                            Spacer()
                            Button(I18n.t("로그아웃")) {
                                let was = Login.user?.uid
                                Login.out()
                                // ★★★ 옛 4.132 — 로그아웃하면 남의 배는 이 기기에서 내린다 (내 배는 그대로)
                                Store.shared.signedOut(was)
                                Prof.drop()
                                Spots.shared.wipeDevice()
                                Trk.boatChanged()
                                onClose()
                                onSignOut()
                            }.buttonStyle(.warn)
                        }
                        // 옛 wipeLink — 계정 지우기는 한 겹 안으로. 단추가 아니라 글씨 하나로 두어 손이 미끄러져 눌리는 자리에서 뺀다
                        // 옛 .wipelink — 바탕 없음 · 12.5px · #8b98a5 · 밑줄(3) · 안 6 10 / .mrnone 가운데 · padding-top 0
                        VStack(spacing: 0) {
                            Button { wipe = true } label: {
                                Text(I18n.t("계정 삭제")).font(.bt(size: 12.5)).underline().foregroundStyle(OldColor.of(0x8B98A5, Store.shared.theme)).padding(.horizontal, 10).padding(.vertical, 6)
                            }.buttonStyle(.borderless).padding(.top, 14).padding(.bottom, 4)
                            Text(I18n.t("계정을 삭제하면 클라우드 기록과 내가 올린 정박지·중고 장터가 함께 삭제됩니다. 커뮤니티 글·댓글은 남고, 글쓴이는 「탈퇴한 회원」으로 보입니다."))
                                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).multilineTextAlignment(.center).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).padding(.top, 26)
                        }.frame(maxWidth: .infinity)
                    }
                } header: { Notilbl(text: I18n.t("계정")) }
                }
                if start == "berth" {
                Section {
                    ForEach(st.boats) { b in
                        HStack {
                            Button { st.pick(b.id); onClose() } label: {
                                HStack {
                                    // 옛 openFleet .fmain — 이름 · 종류 딱지, 밑줄에 홈포트(없으면 「홈포트 미입력」) · 모델 · 연식
                                    //   .fname{#dfe8f2 14.5px 700; 사이 6} · 지금 배는 .fdot{#2faa6a 11px} ● · .fsub{#8a97a8 12px; 위 3}
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            if b.id == st.boat?.id { Text(verbatim: "●").font(.bt(size: 11)).foregroundStyle(OldColor.of(0x2FAA6A, st.theme)) }
                                            Text(b.s("name") ?? "").font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, st.theme))
                                            if let ty = Store.BOAT_TYPES.first(where: { $0.0 == b.s("type") }) { OChip(s: I18n.t(ty.1)) }
                                        }
                                        Text(fleetSub(b)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, st.theme))
                                    }
                                    Spacer()
                                }.contentShape(Rectangle())
                            }.buttonStyle(.borderless)
                            // 배 정보 — 이름 · 종류 · 홈포트 · 지도 위치 · 제조사 · 모델 · 연식
                            // 옛 .fbtns — [정보](.minib.blu) · [삭제](.minib.red)
                            Button(I18n.t("정보")) { info = b.id }.buttonStyle(MiniStyle(blu: true))
                            // 옛 openFleet — 선주에게만 [삭제] (감추지 않는다 — 누르면 잠금을 되묻는다)
                            // 옛 openFleet — class edt 라 보기 전용이면 감춰진다 (옛 body.locked .edt)
                            if BoatDel.canDel(b) && !st.locked { Button { askDel(b) } label: { Text(I18n.t("삭제")) }.buttonStyle(MiniStyle(red: true)) }
                        }
                    }
                    // 옛 openFleet 아래 — 가운데 [+ 배 등록하기][참여 코드로 신청] .mrbtn.big
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        Button(I18n.t("+ 배 등록하기")) { onNewBoat() }.buttonStyle(MiniStyle(big: true))
                        // 옛 앱 editGo(joinByCode) — 보기 전용이면 풀고 연다
                        Button(I18n.t("참여 코드로 신청")) {
                            if Login.user == nil {
                                Say.tell(I18n.t("참여하려면 먼저 로그인해 주세요"))
                            } else {
                                if st.locked { st.setLocked(false) }
                                join = true
                            }
                        }.buttonStyle(MiniStyle(big: true))
                        Spacer(minLength: 0)
                    }.padding(.vertical, 6).listRowBackground(Color.clear)
                } header: {
                    Text(I18n.t("계류장"))
                } footer: {
                    Text(I18n.t("배는 여러 척 등록할 수 있습니다. 위에서 배를 누르면 그 배로 바뀌고, 기록·날씨·물때가 모두 그 배 기준이 됩니다."))
                }
                }
                // 운영자는 옛 앱처럼 서랍에만 있다 (dAdmin)
                if start == "" {
                // ★ 옛 openSettings 차례 — 알림 · 화면 · 언어 · 국가 … 한 줄씩, 누르면 그 화면 (openNoti · openLook · openLang · openCc)
                // 옛 앱 설정 첫 네 줄 — 묶음 이름 없이 한 줄씩 (row(제목, 곁말) · 곁말은 제목 밑 .mrm #7b8794)
                Section {
                    NavigationLink { NotiScreen() } label: { SetLabel(title: I18n.t("알림"), sub: I18n.t("댓글 · 정비 기한 · 관심 있는 글")) }
                    NavigationLink { LookView() } label: { SetLabel(title: I18n.t("화면"), sub: I18n.t(THEMES.first { $0.0 == st.theme }?.1 ?? "")) }
                    // 옛 앱 — 고를 말이 둘 이상일 때만 (many)
                    if I18n.langs.count > 1 {
                        NavigationLink { LangView { l in lang = l } } label: { SetLabel(title: I18n.t("언어 · Language"), sub: LANG_NAMES[lang] ?? "") }
                    }
                    // 국가 — 옛 앱 COUNTRIES (긴급 연락처·법 안내·통화가 이것을 따른다)
                    //   ★ 4.102 — 나라는 말과 따로 고른다. 긴급 연락처·출항 전 점검표가 이것을 본다 (옛 앱 row(t('국가'), …, 'openCc()'))
                    NavigationLink { CcView() } label: {
                        SetLabel(title: I18n.t("국가"), sub: COUNTRIES.first { $0.0 == st.cc }.map { I18n.t($0.1) } ?? (Cc.name(st.cc).isEmpty ? I18n.t("선택 안 함") : Cc.name(st.cc)))
                    }
                }
                // ★ 5.40 — 항적 기록 간격 (옛 앱 「설정 › 항적 › 기록 간격」 — OsmAnd 「여행 레코딩 › 기록 간격」)
                Section {
                    NavigationLink { TrkIntView() } label: { SetLabel(title: I18n.t("기록 간격"), sub: Trk.intLabel(Trk.intSec())) }
                } header: { Notilbl(text: I18n.t("항적")) }
                Section {
                    // 옛 act(…, 'syncUp()') · act(…, 'syncDown()') — 로그인 안 했으면 누를 때 까닭을 말한다
                    Button { st.syncUp() } label: {
                        SetLabel(title: I18n.t("클라우드에 올리기"), sub: I18n.t("이 기기의 기록을 클라우드로 보냅니다"))
                    }
                    Button { Task { await st.syncDown() } } label: {
                        SetLabel(title: I18n.t("클라우드에서 가져오기"), sub: I18n.t("클라우드 기록을 이 기기로 가져옵니다"))
                    }
                } header: { Notilbl(text: I18n.t("클라우드")) }
                // ★ 옛 앱 — 클라우드와 파일은 하는 일이 다르다. 묶음을 갈라 놓는다 (「동기화」와 「백업」을 같은 층에 안 둔다)
                Section {
                    Button { backupData() } label: {
                        SetLabel(title: I18n.t("파일로 저장"), sub: I18n.t("휴대폰의 Baetnil 폴더에 기록을 파일 하나로 저장합니다"))
                    }
                    Button { pickFile = true } label: {
                        SetLabel(title: I18n.t("파일에서 불러오기"), sub: I18n.t("저장해 둔 파일로 이 기기의 기록을 대체합니다"))
                    }
                } header: { Notilbl(text: I18n.t("파일")) }
                // ★ 옛 앱 4.132 — 「삭제한 기록」 › 휴지통 (곁말 trashSay — 몇 개인지, 없으면 비어 있다고)
                Section {
                    NavigationLink { TrashView() } label: { TrashRowLabel() }
                } header: { Notilbl(text: I18n.t("삭제한 기록")) }
                // ★ 이 기기 — 옛 앱 「이 기기에 저장한 사진」 (장수 · 쓰는 자리). 누르면 내 배 사진을 지금 챙긴다 (keepBoatPhotos)
                Section { KeptPhotoRow() } header: { Notilbl(text: I18n.t("이 기기")) }
                // 옛 앱 「커뮤니티 › 차단한 사람」 (openMuted) — 되돌릴 길이 없으면 막는 기능을 아무도 안 쓴다
                Section {
                    NavigationLink { MutedView() } label: {
                        SetLabel(title: I18n.t("차단한 사람"), sub: I18n.t("차단을 해제하면 그 사람의 글이 다시 보입니다"))
                    }
                } header: { Notilbl(text: I18n.t("커뮤니티")) }
                // ★ 앱 — 옛 앱 「약관 · 개인정보」 (openLegal). 법이 「언제든 볼 수 있게」 하라는 것이라 감추지 않는다
                Section {
                    NavigationLink { LegalView("terms") } label: {
                        SetLabel(title: I18n.t("약관 · 개인정보"), sub: I18n.t("이용약관 · 개인정보 처리방침"))
                    }
                } header: { Notilbl(text: I18n.t("앱")) }
                }
            }
            .scrollContentBackground(.hidden)
            // 옛 drawerRestore — 설정 안 일이라 보기 전용과 상관없이 바로 파일을 고른다
            .fileImporter(isPresented: $pickFile, allowedContentTypes: [.json, .plainText, .data]) { r in
                if case .success(let u) = r { Task { await restoreFrom(u) } }
            }
            .navigationDestination(isPresented: Binding(get: { info != nil }, set: { if !$0 { info = nil } })) {
                BoatInfo(boatId: info ?? "", onNew: { info = nil; onNewBoat() }, onJoin: {
                    if Login.user == nil {
                        Say.tell(I18n.t("참여하려면 먼저 로그인해 주세요"))
                    } else {
                        if st.locked { st.setLocked(false) }
                        info = nil; join = true
                    }
                })
            }
            .navigationDestination(isPresented: $join) { JoinByCode { join = false } }
            .navigationDestination(isPresented: $wipe) { WipeView(onClose: { wipe = false }, onSignOut: { onClose(); onSignOut() }) }
            .navigationTitle(I18n.t(start == "acct" ? "계정" : start == "berth" ? "계류장" : "설정"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("닫기"), action: onClose) } }
        }
    }
}

// ★★★ 5.40 — 기록 간격 고르기 (옛 앱 openTrkInt). 고르는 값은 OsmAnd 그대로. 글은 이름과 값뿐이다.
// ★★★ 4.102 — 나라를 바꾼다 (옛 앱 openCc · pickCc · reseedCc). **이미 있는 기록은 안 건드린다** (사장님이 정하신 것)
//   사장님 말씀: 「나중에 언어를 바꿨다고 해서 기본 정보들이 따라서 다 바뀌게 만들면 안 된다.」
//   ★ 그래서 나라를 바꿔도 연락처·점검표는 그대로다. 「되돌리기」 를 **눌렀을 때만** 바뀐다.
private struct CcView: View {
    @ObservedObject private var st = Store.shared
    private func ccOthers(_ cur: String) -> [(String, String)] { Cc.options(cur).filter { o in !COUNTRIES.contains { $0.0 == o.0 } } }
    var body: some View {
        let cur = st.cc
        List {
            Section {
                ForEach(COUNTRIES + [("", "선택 안 함")], id: \.0) { k, n in
                    let on = k == cur
                    HStack {
                        Text(I18n.t(n)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, st.theme))   // 옛 .mrm
                        Spacer()
                        Button { st.setCc(k) } label: {
                            Text(I18n.t(on ? "사용 중" : "바꾸기"))
                        }.buttonStyle(MiniStyle(blu: !on, grn: on))   // 옛 .minib.grn / .minib.blu
                    }
                }
                // 옛 openCc — 「다른 국가 또는 지역」 (옛 ccOtherOpts — 한국 · 일본 · 러시아 말고 나머지 나라)
                Picker(I18n.t("다른 국가 또는 지역"), selection: Binding(get: { COUNTRIES.contains { $0.0 == cur } ? "" : cur }, set: { if !$0.isEmpty { st.setCc($0) } })) {
                    Text(I18n.t("선택")).tag("")
                    ForEach(ccOthers(cur), id: \.0) { k, n in Text(n).tag(k) }
                }.pickerStyle(.navigationLink)
            } footer: {
                Text(I18n.t("이 국가의 긴급 연락처와 출항 전 점검표가 기본으로 입력됩니다.") + "\n" + I18n.t("국가를 바꿔도 이미 입력하신 내용은 그대로 유지됩니다."))
                    .font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, st.theme))   // 옛 .mrnone 왼쪽
            }
            // 옛 openCc — .secl 「기본값으로 되돌리기」 · .mrnone 글 · [연락처를 …][점검표를 …](.mrbtn.warn, 사이 6)
            Section {
                Text(I18n.t("현재 내용을 이 국가의 기본값으로 되돌립니다. 수정하신 내용은 사라집니다.")).font(.bt(size: 12.5))
                    .foregroundStyle(OldColor.of(0x7C93A8, st.theme))
                    .listRowBackground(Color.clear)
                HStack(spacing: 6) {
                    Button(I18n.t("연락처를 기본값으로 되돌리기")) { Task { await reseed("contacts") } }.buttonStyle(.warn)
                    Button(I18n.t("점검표를 기본값으로 되돌리기")) { Task { await reseed("check") } }.buttonStyle(.warn)
                }.listRowBackground(Color.clear)
            } header: {
                Secl(text: I18n.t("기본값으로 되돌리기"))
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle(I18n.t("국가"))
    }
    // 옛 reseedCc — 지금 배의 연락처 · 출항 전 점검표를 이 나라 기본값으로 통째로 바꾼다
    private func reseed(_ what: String) async {
        let name = what == "contacts" ? I18n.t("연락처") : I18n.t("출항 전 점검표")
        guard await Say.ask(I18n.tsub("{what}를 이 국가의 기본값으로 되돌릴까요?\n\n수정하신 내용은 사라집니다.", ["what": name]),
                            ok: I18n.t("되돌리기"), warn: true) else { return }
        guard let b = st.cur else { return }
        let c = st.cc
        if what == "contacts" { Backup.replace(b, "contacts", Seeds.contacts(c)) } else { Backup.replace(b, "checkt", Seeds.checks(c)) }
        st.kick()
        Say.tell(I18n.tsub("{what}를 기본값으로 되돌렸습니다.", ["what": name]), kind: "good")
    }
}

private struct TrkIntView: View {
    @ObservedObject private var st = Store.shared
    @State private var cur = Trk.intSec()
    var body: some View {
        List {
            ForEach(Trk.INT_OPTS, id: \.self) { sec in
                let on = sec == cur
                HStack {
                    Text(Trk.intLabel(sec)).fontWeight(.bold).foregroundStyle(Sem.cur.text)
                    Spacer()
                    Button { Trk.intPick(sec); cur = sec } label: {
                        Text(I18n.t(on ? "선택됨" : "선택"))
                    }.buttonStyle(MiniStyle(blu: !on, grn: on))   // 옛 .minib.grn / .minib.blu
                }
                .contentShape(Rectangle())
                .onTapGesture { Trk.intPick(sec); cur = sec }
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle(I18n.t("기록 간격"))
    }
}

// ★ 휴지통 — 옛 앱 TRASH_GRPS 갈래(적재표·정비·장비·항해일지·문서·체크리스트·달력) · 되살리기 · 완전삭제(표만 남김) · 모두 비우기
private let TRASH_GRP = ["item": "stow", "gear": "gear", "maint": "gear", "review": "gear", "mlog": "maint", "repair": "maint",
    "fuel": "maint", "run": "maint", "voyage": "voyage", "vdoc": "docs", "contact": "docs", "check": "check", "sched": "cal"]
private let TRASH_GRPS = [("stow", "적재표"), ("maint", "정비"), ("gear", "장비"), ("voyage", "항해일지"), ("docs", "문서"), ("check", "체크리스트"), ("cal", "달력")]
private let KIND_LABEL = ["sched": "일정", "maint": "정기점검", "gear": "장비", "mlog": "정비수첩", "review": "제품 리뷰", "repair": "수리",
    "voyage": "항해일지", "fuel": "연료", "contact": "연락처", "vdoc": "문서", "check": "체크항목"]

private struct TrashRow: Identifiable {
    let id: String, g: String, tag: String, name: String, qty: String, sub: String, thumb: String, purgeMsg: String
    let restore: () -> Void, purge: () -> Void
}

// 옛 앱 openTrash — 갈래 칩(둘 이상일 때) · 사진 34 · 수량은 초록 따로 · 「복원」 · 둘 이상이면 맨 아래 「휴지통 비우기 (전체 완전삭제)」
struct TrashView: View {
    @ObservedObject private var st = Store.shared
    @StateObject private var trash = RecList()
    @StateObject private var mr = RecList()
    @StateObject private var items = RecList()
    @StateObject private var lockers = RecList()
    @State private var ask: (String, () -> Void)?
    @State private var asking = false
    @State private var sub = "all"      // 옛 trashSub

    private var tShown: [J] { trash.rows.filter { !$0.b("gone") } }
    private var mShown: [J] { mr.rows.filter { !$0.b("gone") } }

    private func path(_ x: J) -> String {
        // 옛 path — 칸이 지워졌으면 「(삭제된 칸)」, 상자 안이면 › 📦 상자 이름 (상자는 휴지통 · 물품 어느 쪽이든)
        var p: String
        if let l = lockers.rows.first(where: { $0.id == (x.s("lockerId") ?? "") }) {
            p = I18n.t(l.s("zone") ?? "") + " · " + I18n.t(l.s("label") ?? "")
        } else { p = I18n.t("(삭제된 칸)") }
        if let pid = x.s("parentId"), !pid.isEmpty,
           let bx = trash.rows.first(where: { $0.id == pid }) ?? items.rows.first(where: { $0.id == pid }) {
            p += " › 📦 " + (bx.s("name") ?? "")
        }
        return p
    }

    private var rows: [TrashRow] {
        let tr = trash.rows, it = items.rows
        let a: [TrashRow] = tShown.map { x in
            let raw = x.s("name") ?? ""
            let nm = (x.b("box") ? "📦 " : "") + (raw.isEmpty ? I18n.t("(이름 없음)") : raw)
            let th = Photos.strs(x.o["thumbs"]).first { !$0.isEmpty } ?? Photos.strs(x.o["photos"]).first ?? ""
            let q = "×" + (x.s("qty") ?? "") + (x.s("unit") ?? "")
            return TrashRow(id: "t" + x.id, g: "stow", tag: "", name: nm, qty: q, sub: path(x), thumb: th,
                            purgeMsg: I18n.tsub("\"{name}\"을(를) 완전히 삭제합니다. 복구할 수 없습니다. 계속할까요?", ["name": raw]),
                            restore: { Store.shared.restoreItem(x, trash: tr, items: it) },
                            purge: { Store.shared.purge("trash", [x] + tr.filter { $0.s("parentId") == x.id }) })
        }
        let b: [TrashRow] = mShown.reversed().map { e in
            let d = J(o: e.o["data"] as? [String: Any] ?? [:])
            let k = e.s("kind") ?? ""
            let nm = ["name", "title", "label"].compactMap { d.s($0) }.first { !$0.isEmpty }
                ?? (k == "voyage" ? Kinds.voyName(d) : k == "gear" ? Kinds.gearName(d) : I18n.t("항목"))
            return TrashRow(id: "m" + e.id, g: TRASH_GRP[k] ?? "docs", tag: I18n.t(KIND_LABEL[k] ?? k), name: nm, qty: "",
                            sub: I18n.tsub("{date} 삭제", ["date": String((e.s("delAt") ?? "").prefix(10))]), thumb: "",
                            purgeMsg: I18n.tsub("\"{name}\" 항목을 완전히 삭제합니다. 복구할 수 없습니다. 계속할까요?", ["name": nm]),
                            restore: { Store.shared.mrRestore(e) }, purge: { Store.shared.purge("mrtrash", [e]) })
        }
        let order = { (g: String) in TRASH_GRPS.firstIndex { $0.0 == g } ?? 99 }
        return (a + b).enumerated().sorted { x, y in
            order(x.element.g) != order(y.element.g) ? order(x.element.g) < order(y.element.g) : x.offset < y.offset
        }.map { $0.element }
    }

    @ViewBuilder private func line(_ r: TrashRow, _ anyThumb: Bool) -> some View {
        let look = st.theme
        HStack(spacing: 8) {
            if !r.thumb.isEmpty {
                PhotoImg(src: r.thumb, want: 120).frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(OldColor.of(0x2A5A8A, look), lineWidth: 1))
            } else if anyThumb { Color.clear.frame(width: 34, height: 34) }      // 옛 5.30 — 사진 자리만큼 비워 줄을 맞춘다
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if !r.tag.isEmpty { OChip(s: r.tag) }
                    (Text(r.name).foregroundColor(OldColor.of(0xD7D9DC, look)) + Text(r.qty.isEmpty ? "" : " " + r.qty).foregroundColor(OldColor.of(0x7AEFAA, look)))
                        .font(.bt(size: 13, weight: .semibold))   // 옛 13px · #D7D9DC · 600
                }
                if !r.sub.isEmpty { Text(r.sub).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x5A5F66, look)) }
            }
            Spacer()
            // 옛 .trestore (초록 바탕 #13351f · 테두리 #2faa6a · 글 #7aefaa) · .tdelp (바탕 없음 · 테두리 #5a2a2a · 글 #c87a7a) — 12px · 안쪽 6×10 · 모서리 5
            Button(I18n.t("복원"), action: r.restore).buttonStyle(TrashBtnStyle(restore: true, look: look))
            Button(I18n.t("완전삭제")) { ask = (r.purgeMsg, r.purge); asking = true }
                .buttonStyle(TrashBtnStyle(restore: false, look: look))
        }
        // 옛 마지막 .trow — 바탕 rgba(9,24,39,.55) · 모서리 13 · 안 11 13 · 아래 7
        .listRowBackground(RoundedRectangle(cornerRadius: 13).fill(OldColor.of(0x091827, 0.55, look)).padding(.vertical, 3.5))
        .listRowInsets(EdgeInsets(top: 11, leading: 13, bottom: 11, trailing: 13))
    }

    var body: some View {
        let all = rows
        let has = TRASH_GRPS.filter { g in all.contains { $0.g == g.0 } }
        let cur = (sub != "all" && !has.contains { $0.0 == sub }) ? "all" : sub
        let shown = cur == "all" ? all : all.filter { $0.g == cur }
        let anyThumb = shown.contains { !$0.thumb.isEmpty }
        let look = st.theme
        List {
            if all.isEmpty {
                Text(I18n.t("휴지통이 비어 있습니다")).font(.bt(size: 13)).foregroundStyle(OldColor.of(0x3A5A7A, look))
                    .frame(maxWidth: .infinity).padding(.vertical, 30).listRowBackground(Color.clear)
            } else {
                // ★ 든 것이 있는 갈래만 칩으로 — 빈 칸을 눌러 보게 하지 않는다 (옛 있는갈래)
                if has.count > 1 {
                    let chips = [("all", I18n.t("전체") + " " + String(all.count))]
                        + has.map { g in (g.0, I18n.t(g.1) + " " + String(all.filter { $0.g == g.0 }.count)) }
                    // 옛 #trashBody(안 10 14) .trchips(안 8 0 6 · 위 -10 · 아래 2) — 화면 여백 20 + 14
                    Chips(list: chips, sel: cur, padH: 34, padT: 8, padB: 8) { sub = $0 }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
                if cur == "all" {
                    ForEach(has, id: \.0) { g, label in
                        Section { ForEach(shown.filter { $0.g == g }) { r in line(r, anyThumb) } } header: { Secl(text: I18n.t(label)) }
                    }
                } else {
                    // 갈래를 골라 놓은 때는 머리줄을 또 적지 않는다 — 칩이 이미 그 이름이다
                    Section { ForEach(shown) { r in line(r, anyThumb) } }
                }
                if all.count > 1 {
                    Button {
                        let t = tShown, m = mShown
                        ask = (I18n.tsub("휴지통의 {n}개 항목을 모두 삭제합니다. 복구할 수 없습니다. 계속할까요?", ["n": all.count]),
                               { Store.shared.purge("trash", t); Store.shared.purge("mrtrash", m) })
                        asking = true
                    } label: {
                        Text(I18n.t("휴지통 비우기 (전체 완전삭제)")).foregroundStyle(OldColor.of(0xC87A7A, look))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(OldColor.of(0x7A3A3A, look), lineWidth: 1))
                    }.buttonStyle(.borderless).listRowBackground(Color.clear)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle(I18n.t("휴지통"))
        .alert(ask?.0 ?? "", isPresented: $asking) {
            Button(I18n.t("완전삭제"), role: .destructive) { ask?.1(); ask = nil }
            Button(I18n.t("취소"), role: .cancel) { ask = nil }
        }
        .onAppear {
            trash.watch(st.boat?.id, "trash"); mr.watch(st.boat?.id, "mrtrash"); items.watch(st.boat?.id, "items")
            lockers.watch(st.boat?.id, "lockers")
        }
    }
}

// 옛 앱 paintPhotoRow — 「{n}장 · {a}MB / {b}MB」
private struct KeptPhotoRow: View {
    @State private var stat = Photos.keptStat()
    var body: some View {
        Button {
            Task { if let b = Store.shared.boat?.id { _ = await Photos.keepBoat(b) }; stat = Photos.keptStat() }
        } label: {
            let mb = { (b: Int64) in Int((Double(b) / 1048576).rounded()) }
            SetLabel(title: I18n.t("이 기기에 저장한 사진"), sub: I18n.tsub("{n}장", ["n": stat.0]) + " · " + I18n.tsub("{a}MB / {b}MB", ["a": mb(stat.1), "b": mb(stat.1 + Photos.freeBytes())]))
        }
    }
}

// 옛 openFleet .fsub — 홈포트(없으면 「홈포트 미입력」) · 모델 · 연식
private func fleetSub(_ b: J) -> String {
    let port = (b.s("port") ?? "").trimmingCharacters(in: .whitespaces)
    var out = port.isEmpty ? I18n.t("홈포트 미입력") : port
    if let m = b.s("model"), !m.isEmpty { out += " · " + m }
    if let y = b.n("year") { out += " · " + String(Int(y)) + I18n.t("년") }
    return out
}

// 설정 › 삭제한 기록 › 휴지통 줄 (옛 trashSay)
private struct TrashRowLabel: View {
    @StateObject private var tr = RecList()
    @StateObject private var mt = RecList()
    @ObservedObject private var st = Store.shared
    var body: some View {
        let n = tr.rows.filter { !$0.b("gone") }.count + mt.rows.filter { !$0.b("gone") }.count
        SetLabel(title: I18n.t("휴지통"), sub: n > 0 ? I18n.tsub("{n}개", ["n": n]) : I18n.t("휴지통이 비어 있습니다"))
        .onAppear { tr.watch(st.boat?.id, "trash"); mt.watch(st.boat?.id, "mrtrash") }
    }
}

// 옛 openLook — 테마(이름 · 설명 · 「선택됨」/「선택」) · 글자 크기 · 보기 줄 · 아래 글
private struct LookView: View {
    @ObservedObject private var st = Store.shared
    var body: some View {
        Form {
            Section {
                ForEach(THEMES, id: \.0) { k, n, sub in
                    let on = st.theme == k
                    HStack {
                        VStack(alignment: .leading) {
                            Text(I18n.t(n)).font(.bt(size: 15, weight: .bold)).foregroundStyle(Sem.cur.text)      // 옛 b.mrv
                            Text(I18n.t(sub)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, st.theme)).padding(.top, 7 - 8)   // 옛 .mrm
                        }
                        Spacer()
                        Button { st.setLook("theme", k) } label: {
                            Text(I18n.t(on ? "선택됨" : "선택"))
                        }.buttonStyle(MiniStyle(blu: !on, grn: on))   // 옛 .minib.grn / .minib.blu
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { st.setLook("theme", k) }
                }
            } header: { Secl(text: I18n.t("테마")) }
            Section {
                HStack(spacing: 10) {      // 옛 .mrrow.lookfs gap 10 · 단추 min-height 56
                    ForEach(SIZES, id: \.0) { k, px in
                        Button { st.setLook("size", k) } label: {
                            Text(I18n.t("가")).font(.bt(size: px)).frame(maxWidth: .infinity, minHeight: 56)
                        }
                        .buttonStyle(OldTab(on: st.size == k, look: Store.shared.theme))
                    }
                }
                // 옛 openLook — 고른 크기를 바로 보는 줄 (바람 12kt · 파고 0.8m · 간조 16:21)
                Text(I18n.t("바람") + " ") + Text(Oth.nU("12", "kt")).bold() + Text(" · " + I18n.t("파고") + " ") + Text(Oth.nU("0.8", "m")).bold()
                    + Text(" · " + I18n.t("간조") + " ") + Text("16:21").bold()
            } header: {
                Secl(text: I18n.t("글자 크기"))      // 옛 .secl
            } footer: {
                Text(I18n.t("앱 전체에 바로 적용됩니다.")).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, st.theme))     // 옛 .mrnone 왼쪽
            }
        }
        .scrollContentBackground(.hidden)      // 옛 판 바탕(#071522)이 보이게
        .navigationTitle(I18n.t("화면"))
    }
}

// 옛 openLang — 말 이름 · 「사용 중」(초록) / 「바꾸기」(파랑) 단추 · 아래 글
private struct LangView: View {
    var picked: (String) -> Void
    @ObservedObject private var st = Store.shared
    @State private var lang = I18n.lang()
    var body: some View {
        Form {
            Section {
                ForEach(I18n.langs, id: \.self) { l in
                    let on = lang == l
                    HStack {
                        Text(LANG_NAMES[l]!).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, st.theme))   // 옛 .mrm
                        Spacer()
                        Button { I18n.setLang(l); lang = l; picked(l); st.objectWillChange.send() } label: {
                            Text(I18n.t(on ? "사용 중" : "바꾸기"))
                        }.buttonStyle(MiniStyle(blu: !on, grn: on))   // 옛 .minib.grn / .minib.blu
                    }
                }
            } footer: {
                Text(I18n.t("앱 화면에 표시되는 언어가 바뀝니다.") + " " + I18n.t("다른 사람이 올린 글은 작성한 언어 그대로 표시됩니다. 글을 열면 번역 버튼이 나옵니다."))
                    .font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, st.theme))   // 옛 .mrnone 왼쪽
            }
        }
        .scrollContentBackground(.hidden)      // 옛 판 바탕(#071522)이 보이게
        .navigationTitle(I18n.t("언어"))
    }
}

// 옛 openSettings 한 줄 — 제목 .mrv{15px; 450; var(--th)} · 곁말 .mrm{12px; #7b8794; 위 6}
struct SetLabel: View {
    let title: String; let sub: String
    @ObservedObject private var st = Store.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, st.theme))
            if !sub.isEmpty { Text(sub).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, st.theme)) }
        }.padding(.vertical, 4)
    }
}

/// 옛 휴지통 줄 .trestore · .tdelp
private struct TrashBtnStyle: ButtonStyle {
    let restore: Bool; let look: String
    func makeBody(configuration c: Configuration) -> some View {
        c.label
            .font(.bt(size: 12)).lineLimit(1)
            .foregroundStyle(OldColor.of(restore ? 0x7AEFAA : 0xC87A7A, look))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 5).fill(restore ? OldColor.of(0x13351F, look) : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(OldColor.of(restore ? 0x2FAA6A : 0x5A2A2A, look), lineWidth: 1))
            .opacity(c.isPressed ? 0.7 : 1)
    }
}
