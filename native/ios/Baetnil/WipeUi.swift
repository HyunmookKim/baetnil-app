import SwiftUI

// ★ 검수 1 — 계정 삭제 (옛 앱 openWipe · askWipe · doWipe · wipeSay · wipeLocal 그대로, 4.132 · 5.29 · 5.40 · 5.45). 안드로이드 WipeUi.kt 와 같다.
//   1. 무엇이 사라지는지 숫자로 먼저 보여 준다 (배 몇 척, 글 몇 개)
//   2. 정해진 글자를 그대로 적어야 지운다 — 잘못 눌러서 지워지면 안 된다
//   3. 계정을 못 지웠으면 지웠다고 하지 않는다 (기기 기록도 그대로 둔다)
//   아이폰은 앱을 스스로 다시 켤 수 없다 — 옛 location.reload 대신 로그인 전 첫 화면으로 돌린다.
struct WipeView: View {
    var onClose: () -> Void
    var onSignOut: () -> Void
    @ObservedObject private var st = Store.shared
    @State private var cnt: Wipe.Cnt? = nil
    @State private var cntFail = false
    // 진행 상태 — "" 처음 화면, run 삭제 중, relogin 다시 로그인, fail 못 지움, done 지움
    @State private var stt = ""
    @State private var ask: FormAsk? = nil      // 옛 askWipe openForm 글 칸 하나

    private var mine: [J] { st.boats.filter { BoatDel.canDel($0) } }
    private var guest: [J] { st.boats.filter { !BoatDel.canDel($0) } }

    private func esc(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;") }

    // 옛 location.reload — 로그인 전 화면으로
    private func restart() {
        Store.shared.cur = nil
        Prof.drop(); Spots.shared.wipeDevice(); Trk.boatChanged()
        onSignOut()
    }

    private func askWipe() {
        Task {
            // 옛 askWipe — 확인 창 한 번으로는 잘못 눌린다. 정해진 글자를 그대로 적게 한다
            // 옛 askWipe openForm — 「확인 문구」 칸 하나 · 맨 아래 [취소] [삭제]
            guard let v = await FormAsk.run($ask, title: I18n.t("정말 삭제할까요"),
                sub: I18n.tsub("되돌릴 수 없습니다. 계속하려면 아래에 «{word}»를 그대로 입력해 주세요.", ["word": I18n.t(Wipe.WORD)]),
                label: "확인 문구", ph: Wipe.WORD, ok: "삭제") else { return }
            if !Wipe.wordOk(v, I18n.t(Wipe.WORD)) { Say.tell(I18n.t("입력한 문구가 일치하지 않아 삭제하지 않았습니다."), big: true); return }
            await doWipe()
        }
    }

    private func doWipe() async {
        // ★ 5.40 — 인터넷이 없으면 시작하지 않는다. 클라우드만 반쯤 지워지고 계정은 남는다.
        if !Photos.isOnline { Say.tell(I18n.t("인터넷에 연결되어 있지 않습니다") + "\n\n" + I18n.t("인터넷 연결을 확인한 뒤 다시 시도해 주세요."), big: true); return }
        stt = "run"
        // 0) 전에 지우다 만 배부터 — 계정이 없어지면 다시는 못 지운다
        await BoatDel.retry()
        // 1) 내가 선주인 배 — 클라우드와 기기 양쪽
        for b in mine { await BoatDel.local(b.id); await BoatDel.cloud(b.id) }
        // 2) 커뮤니티에 올린 것
        _ = try? await Wipe.minePosts(true)
        // 3) 내 명부 기록
        await Wipe.userDoc()
        // 4) 로그인 계정 자체
        let r = await Wipe.removeAuth()
        if r == "relogin" { stt = "relogin"; return }
        if r != "ok" { stt = "fail"; return }
        // 5) 이 기기에 남은 것 — 여기까지 왔으면 계정은 없어졌다
        await Wipe.local()
        stt = "done"
        try? await Task.sleep(nanoseconds: 4_000_000_000)
        if stt == "done" { stt = "gone"; restart() }
    }

    @ViewBuilder private func line(_ lbl: String, _ mid: String, _ right: String? = nil) -> some View {
        // 옛 .mrrow — .mrlbl · .mrm(12 · #8098AD) · b.mrv(15 · 450 · var(--th))
        let lk = Store.shared.theme
        MrRowV(label: lbl, look: lk) {
            Text(mid).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, lk)).frame(maxWidth: .infinity, alignment: .leading)
            if let right { Text(right).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, lk)) }
        } under: { EmptyView() }
    }

    var body: some View { body0.formAsk($ask) }
    private var body0: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                switch stt {
                case "run":
                    Text(I18n.t("삭제 중입니다. 앱을 닫지 말아 주세요…")).foregroundStyle(Sem.cur.text)
                case "relogin":
                    // ★ 파이어베이스는 오래된 로그인으로는 계정을 못 지우게 한다. 기기 자료까지 지우면 사람만 붕 뜬다 — 멈추고 알린다
                    Text(Rich.safe(I18n.t("보안을 위해 <b>다시 로그인한 뒤</b>에 삭제할 수 있습니다."))).foregroundStyle(Sem.cur.text)
                    Text(I18n.t("클라우드에 저장된 배 기록은 이미 삭제했고, 커뮤니티 글·댓글은 「탈퇴한 회원」으로 표시됩니다.")).foregroundStyle(Sem.cur.text)
                    Text(I18n.t("로그아웃했다가 다시 로그인하신 뒤 한 번 더 눌러 주세요.")).foregroundStyle(Sem.cur.text)
                    Button(I18n.t("로그아웃")) {
                        Login.out(); Prof.drop(); Spots.shared.wipeDevice(); Trk.boatChanged(); onSignOut()
                    }.buttonStyle(MiniStyle(big: true)).frame(maxWidth: .infinity)   // 옛 .mrbtn.big
                case "fail":
                    // ★ 5.40 — 계정을 못 지웠으면 지웠다고 하지 않는다. 앞 단계는 여러 번 해도 같다
                    Text(I18n.t("삭제하지 못했습니다.\n\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n" + I18n.t("인터넷 연결을 확인한 뒤 다시 시도해 주세요."))
                        .foregroundStyle(Sem.cur.text)
                    Button(I18n.t("다시 시도")) { Task { await doWipe() } }
                        .buttonStyle(MiniStyle(big: true, red: true)).frame(maxWidth: .infinity)   // 옛 .mrbtn.big.warn
                case "done", "gone":
                    Text(I18n.t("계정을 지웠습니다.") + "\n\n" + I18n.t("그동안 이용해 주셔서 감사합니다.")).foregroundStyle(Sem.cur.text)
                    Button(I18n.t("새로고침")) { if stt == "done" { stt = "gone"; restart() } }
                        .buttonStyle(MiniStyle(big: true)).frame(maxWidth: .infinity)   // 옛 .mrbtn.big
                default:
                    // 옛 .mrnone(text-align:left) — 12.5px #7C93A8 · 위 26 · 줄 1.7
                    Text(Rich.safe(esc(I18n.t("삭제하면")) + " <b>" + esc(I18n.t("되돌릴 수 없습니다.")) + "</b> " + esc(I18n.t("먼저 파일로 저장해 두시길 권합니다.")), OldColor.of(0x7C93A8, Store.shared.theme)))
                        .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).padding(.top, 26)
                    // 옛 openWipe — <button class="mrbtn big" onclick="backupData()">파일로 먼저 저장하기</button> (가운데)
                    Button { backupData() } label: { Text(I18n.t("파일로 먼저 저장하기")) }
                        .buttonStyle(MiniStyle(big: true)).frame(maxWidth: .infinity).padding(.vertical, 10).padding(.horizontal, 12)
                    Text(I18n.t("삭제되는 항목")).font(.bt(size: 10.5, weight: .semibold)).kerning(0.15 * 10.5).foregroundStyle(OldColor.of(0x8398AC, Store.shared.theme)).padding(.top, 14)   // 옛 .mrsecthead
                    line(I18n.t("내 배"), mine.isEmpty ? I18n.t("없음") : mine.map { $0.s("name") ?? "" }.joined(separator: ", "), I18n.tsub("{n}척", ["n": mine.count]))
                    line(I18n.t("배 기록"), I18n.t("물품·정비·수리·항해일지·서류·도면·게시판"))
                    line(I18n.t("커뮤니티"), I18n.t("내가 올린 정박지·중고 장터"),
                         cntFail ? I18n.t("계산 불가") : cnt.map { I18n.tsub("{n}개", ["n": $0.del]) } ?? I18n.t("집계 중…"))
                    line(I18n.t("계정"), Login.user?.email ?? I18n.t("로그인 계정"))
                    line(I18n.t("이 기기"), I18n.t("기기에 저장된 기록도 함께 삭제"))
                    if !guest.isEmpty {
                        // 옛 .mrnone 왼쪽 — 두 줄
                        Text(Rich.safe(I18n.tsub("<b>남의 배 {n}척</b>에 참여 중입니다 —", ["n": guest.count]) + " " + esc(guest.map { $0.s("name") ?? "" }.joined(separator: ", "))))
                            .font(.bt(size: 12.5)).lineSpacing(4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))
                        Text(I18n.t("그 배의 기록은 삭제되지 않습니다. 다만 명부에 이름이 남을 수 있으니, 먼저 그 배의 선주에게 내보내 달라고 요청하시는 것이 좋습니다."))
                            .font(.bt(size: 12.5)).lineSpacing(4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))
                    }
                    Text(I18n.t("남는 것")).font(.bt(size: 10.5, weight: .semibold)).kerning(0.15 * 10.5).foregroundStyle(OldColor.of(0x8398AC, Store.shared.theme)).padding(.top, 14)   // 옛 .mrsecthead
                    line(I18n.t("커뮤니티 글·댓글"), I18n.t("글쓴이는 「탈퇴한 회원」으로 보입니다"),
                         cntFail ? I18n.t("계산 불가") : cnt.map { I18n.tsub("글 {a}개 · 댓글 {b}개", ["a": $0.keep, "b": $0.cmt]) } ?? I18n.t("집계 중…"))
                    Text(I18n.t("탈퇴해도 커뮤니티에 쓴 글과 댓글은 삭제되지 않습니다. 삭제하고 싶은 글·댓글은 탈퇴하기 전에 직접 삭제해 주세요.")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
                    Text(I18n.t("문의·신고 기록 등은 정한 기간 동안 따로 보관합니다 (개인정보처리방침 참고).")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
                    Button(I18n.t("계정 삭제")) { askWipe() }
                        .buttonStyle(MiniStyle(big: true, red: true)).frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                Spacer(minLength: 40)
            }.padding(16)
        }
        .navigationTitle(I18n.t("계정 삭제"))
        .navigationBarBackButtonHidden(stt == "run")
        .task {
            if Login.user == nil { Say.tell(I18n.t("로그인한 상태에서만 삭제할 수 있습니다")); onClose(); return }
            // 몇 개인지는 세어 봐야 안다 — 화면은 먼저 띄우고 숫자만 나중에 채운다
            do { cnt = try await Wipe.minePosts(false) } catch { cntFail = true }
        }
    }
}
