import SwiftUI

/*
 * 운영자 화면 — 옛 앱 ADMIN_TABS · openAdmin · setAdminTab · adminReports · adminReportBox · adminReportDone · adminUnhide · adminDel ·
 *   adminBoats · adminBoatHide · adminBoatDel · adminPeople · peopleMerge · personFilter · openPerson · personPerm · personAppoint ·
 *   personRemove · personBan · personUnban · adminAdmins · adminAdd · adminGuard · banGuard · boatModGuard · roleChip · adminFeat · setFeat 그대로.
 *   안드로이드 AdminUi.kt 와 같다.
 * ★ 운영자가 아니면 화면 자체를 열지 않는다. 갈래는 권한이 있는 것만 보인다.
 * ★ 이 화면에서 바꾸는 것은 서버 규칙이 다시 막는다. 여기서 통과시켜도 권한이 없으면 서버가 거절한다.
 * ★ 이메일은 보여 주지 않는다 — 사람은 이름과 회원번호 끝자리(uidTail)로 가른다.
 */
// 옛 앱 ADMIN_TABS — (k, 이름, 필요한 권한)
private let ADMIN_TABS: [(String, String, String)] = [
    ("support", "고객센터", ""), ("reports", "신고된 글", "postDel"), ("boats", "배", "boatMod"),
    // ★ 「사람」 은 무엇의 목록인지가 안 드러난다. 앱이 이미 「회원」 을 쓴다
    ("people", "회원", ""), ("admins", "운영자", "admin"), ("feat", "기능 잠금", "admin")]

private struct APerson: Identifiable { let id: String }
private struct ATalk: Identifiable { let id = UUID(); let po: J }

// 화면 안에서 다른 화면을 여는 문
@MainActor
private struct AGo {
    let person: (String) -> Void
    let talk: (J) -> Void
    let boat: (String) -> Void
    let reload: () -> Void
}

struct AdminScreen: View {
    @ObservedObject private var nw = News.shared
    @Environment(\.dismiss) private var dismiss
    @State private var tab = ""
    @State private var ver = 0
    @State private var person: APerson?
    @State private var talk: ATalk?
    @State private var boat: BoatOpen?
    var body: some View {
        let ok = nw.admin != nil && nw.isAdmin(nil) && !nw.amSeriesOnly()
        let tabs = ADMIN_TABS.filter { $0.2.isEmpty || nw.isAdmin($0.2) }
        let cur = tabs.contains { $0.0 == tab } ? tab : (tabs.first?.0 ?? "")
        let go = AGo(person: { person = APerson(id: $0) }, talk: { talk = ATalk(po: $0) }, boat: { boat = BoatOpen(boatId: $0) }, reload: { ver += 1 })
        ScrollView {
            if ok {
                VStack(alignment: .leading, spacing: 0) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(tabs, id: \.0) { k, n, _ in
                                if cur == k { Button(I18n.t(n)) { tab = k }.buttonStyle(.ok) }
                                else { Button(I18n.t(n)) { tab = k }.buttonStyle(.mr) }
                            }
                        }.padding(.horizontal, 16).padding(.vertical, 6)
                    }
                    Group {
                        switch cur {
                        case "support": AdminSupport(go: go)
                        case "reports": AdminReports(go: go)
                        case "boats": AdminBoats(go: go)
                        case "people": AdminPeople(go: go)
                        case "admins": AdminAdmins(go: go)
                        case "feat": AdminFeat()
                        default: EmptyView()
                        }
                    }.id("\(cur)|\(ver)")
                }.padding(.bottom, 40)
            }
        }
        .navigationTitle(I18n.t("운영자"))
        .onAppear { if !ok { Say.tell(I18n.t("운영자만 볼 수 있습니다")); dismiss() } }
        .fullScreenCover(item: $person) { p in PersonScreen(uid: p.id) { person = nil; ver += 1 } }
        .fullScreenCover(item: $talk) { o in TalkOpenView(po0: o.po, onClose: { talk = nil; ver += 1 }, onEdit: { _ in }) }
        .fullScreenCover(item: $boat) { o in BoatPageCover(o: o) { boat = nil } }
    }
}

// ── 작은 조각들
private struct ALbl: View {
    let s: String
    var body: some View {
        // 옛 .ghead(마지막 규칙) — 위 30 · 밑 8 · 밑줄 var(--bd2) · b{11.5 700 #8FA6BA .04em}
        Text(s).font(.bt(size: 11.5, weight: .bold)).tracking(0.46).foregroundStyle(OldColor.of(0x8FA6BA, Store.shared.theme))
            .padding(.horizontal, 2).padding(.top, 30).padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x132433, Store.shared.theme)).frame(height: 1) }
            .padding(.horizontal, 16).padding(.bottom, 2)
    }
}
private struct ANote: View {
    let s: String
    var body: some View { ONone(s: s, left: true).padding(.horizontal, 16) }   // 옛 .mrnone 왼쪽
}
private struct ASub: View {
    let s: String
    var body: some View { if !s.isEmpty { Text(s).font(.bt(size: 12.5)).foregroundStyle(Sem.cur.muted) } }
}
private struct AChip: View {
    let s: String; var on = false; let f: () -> Void
    var body: some View {
        // 안드로이드 AChip 과 같다 — 옛 .tab / .tab.on
        Button(s, action: f).buttonStyle(OldTab(on: on, look: Store.shared.theme))
    }
}
// 한 줄 (옛 앱 .fleet)
private struct ARow<C: View>: View {
    var onTap: (() -> Void)? = nil
    @ViewBuilder let content: () -> C
    var body: some View {
        VStack(alignment: .leading, spacing: 4) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .contentShape(Rectangle())
            .onTapGesture { onTap?() }
        Divider().overlay(Sem.cur.line)
    }
}
private struct AChips<C: View>: View {
    @ViewBuilder let content: () -> C
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 6) { content() } }.padding(.top, 4)
    }
}
@MainActor private func fail(_ head: String, _ e: Error) { Say.tell(I18n.t(head) + e.localizedDescription, kind: "bad") }
private func join(_ a: [String?]) -> String { a.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }

// 최고 관리자 — 이 앱의 주인. 앱으로는 누구도 권한을 바꾸거나 해임할 수 없다 (옛 앱 isOwnerAdmin · roleChip)
private func isOwner(_ a: J?) -> Bool { a?.b("owner") ?? false }
@MainActor private func roleName(_ a: J) -> String {
    isOwner(a) ? I18n.t("최고 관리자") : News.permOnlySeries(a.o["perms"] as? [String: Any]) ? I18n.t("연재자") : I18n.t("운영자")
}
@MainActor private func myUid() -> String { (News.shared.admin?["uid"] as? String) ?? Me.uid() }
@MainActor private func isMe(_ uid: String) -> Bool { !myUid().isEmpty && uid == myUid() }

// ★ 운영자 문서를 손대기 전 검사 — 반드시 여기 한 곳만 고친다 (옛 앱 adminGuard)
//   막을 것: 최고 관리자 · 잠김(마지막 임명 권한자가 자기 권한을 끄거나 자기를 해임) · 누구인지 모르는 상태
@MainActor private func adminGuard(_ uid: String, _ a: J?, _ what: String, _ key: String = "", _ on: Bool = true) -> String {
    if !News.shared.isAdmin("admin") { return "운영자를 지정하거나 해제할 권한이 없습니다" }
    if myUid().isEmpty { return "로그인 정보를 확인하지 못했습니다.\n\n앱을 다시 켜고 시도해 주세요." }
    if isOwner(a) { return "최고 관리자는 앱에서 변경할 수 없습니다.\n\n이 앱의 소유자이므로 권한을 변경하거나 지정을 해제할 수 없습니다." }
    if what == "remove" && isMe(uid) {
        return "본인의 운영자 지정은 직접 해제할 수 없습니다.\n\n운영자를 지정할 수 있는 사람이 아무도 없게 되는 것을 막기 위해서입니다.\n다른 분에게 지정 권한을 준 뒤 그분이 해제해 주셔야 합니다."
    }
    if what == "perm" && key == "admin" && !on && isMe(uid) {
        return "본인의 지정 권한은 직접 끌 수 없습니다.\n\n끄면 운영자를 지정할 수 있는 사람이 없어 되돌릴 수 없습니다.\n다른 분에게 지정 권한을 준 뒤 그분이 꺼 주셔야 합니다."
    }
    return ""
}
// 사람을 막기 전 검사 (옛 앱 banGuard)
@MainActor private func banGuard(_ uid: String, _ a: J?) -> String {
    if !News.shared.isAdmin("userBan") { return "사용자를 차단할 권한이 없습니다" }
    if myUid().isEmpty { return "로그인 정보를 확인하지 못했습니다.\n\n앱을 다시 켜고 시도해 주세요." }
    if isOwner(a) { return "최고 관리자는 차단할 수 없습니다.\n\n이 앱의 소유자입니다." }
    if isMe(uid) { return "본인은 차단할 수 없습니다." }
    return ""
}

// ── 고객센터 받은 글 (옛 앱 adminSupport · supportDone · SUPPORT_KINDS)
private let SUPPORT_KINDS: [(String, String)] = [("bug", "오류 신고"), ("idea", "건의"), ("ask", "질문하기"), ("etc", "그 밖"), ("series", "연재자 신청"), ("mail", "메일")]
private struct AdminSupport: View {
    let go: AGo
    @State private var all: [J]?
    @State private var supTab = "new"
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let all {
                if all.isEmpty { ONone(s: I18n.t("받은 메시지가 없습니다")) }
                else {
                    let nNew = all.filter { !$0.b("done") }.count
                    AChips {
                        AChip(s: I18n.t("새 항목") + " \(nNew)", on: supTab == "new") { supTab = "new" }
                        AChip(s: I18n.t("확인함") + " \(all.count - nNew)", on: supTab == "done") { supTab = "done" }
                        AChip(s: I18n.t("전체") + " \(all.count)", on: supTab == "all") { supTab = "all" }
                    }.padding(.horizontal, 16).padding(.vertical, 6)
                    let rows = pick(all)
                    if rows.isEmpty { ONone(s: supTab == "new" ? I18n.t("새로 들어온 것이 없습니다") : I18n.t("확인한 항목이 없습니다")) }
                    ForEach(rows) { x in SupRow(go: go, s: x) }
                }
            } else { ONone(s: I18n.t("불러오는 중…")) }
        }
        .task { all = (try? await Adm.support()) ?? [] }
    }
    // 안 읽은 것이 먼저, 그 다음 최근 순
    private func pick(_ a: [J]) -> [J] {
        a.filter { supTab == "all" ? true : supTab == "new" ? !$0.b("done") : $0.b("done") }
            .sorted { x, y in
                let dx = x.b("done") ? 1 : 0, dy = y.b("done") ? 1 : 0
                return dx != dy ? dx < dy : (x.s("ts") ?? "") > (y.s("ts") ?? "")
            }
    }
}
// ★ 본문은 접어 둔다. 메일은 길다 — 빈 줄이 수십 개면 보여 줄 때만 줄인다 (저장된 글은 그대로)
private func supTidy(_ text: String) -> String {
    let lines = text.components(separatedBy: "\n").map { l -> String in
        l.range(of: "^[\\s|\u{00a0}\u{200b}\u{200c}\u{200d}\u{feff}]*$", options: .regularExpression) != nil ? ""
            : l.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
    }
    return lines.joined(separator: "\n").replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}
private struct SupRow: View {
    let go: AGo
    let s: J
    @State private var open = false
    @Environment(\.openURL) private var openURL
    var body: some View {
        let kind = s.s("kind") ?? ""
        let sr = kind == "series"     // 연재자 신청은 답장이 아니라 '권한을 켜 주는 일' 이라 눈에 띄게 둔다
        let done = s.b("done")
        let text = s.s("text") ?? ""
        let full = supTidy(text)
        let short = full.count <= 160 && full.components(separatedBy: "\n").count <= 3
        let shown = (short || open) ? full
            : String(full.prefix(160)).replacingOccurrences(of: "\\s+\\S*$", with: "", options: .regularExpression) + "…"
        let by = s.s("by") ?? ""
        ARow {
            HStack(spacing: 6) {
                if done { OChip(s: I18n.t("확인함")) } else { OChip(s: I18n.t("새 글@@문의"), kind: "notice") }
                OChip(s: I18n.t(SUPPORT_KINDS.first { $0.0 == kind }?.1 ?? "문의"), kind: sr ? "notice" : "")
                Text(String(text.prefix(40))).fontWeight(.semibold).lineLimit(1)
            }
            ASub(s: join([s.s("byName"), s.s("email"), String((s.s("ts") ?? "").prefix(16)).replacingOccurrences(of: "T", with: " ")]))
            ASub(s: s.s("info") ?? "")
            Text(shown).font(.bt(size: 14)).padding(.vertical, 6)
            if !short { AChip(s: open ? I18n.t("접기") : I18n.t("자세히")) { open.toggle() } }
            if sr && !by.isEmpty {
                ANote(s: I18n.t("허용하려면 <b>[보낸 사람]</b> → <b>연재 글 올리기</b>를 켜 주세요. 연재자는 운영자가 아니므로 운영자 화면은 열리지 않습니다.")
                    .replacingOccurrences(of: "</?b>", with: "", options: .regularExpression))
            }
            AChips {
                if !by.isEmpty && kind != "mail" { AChip(s: I18n.t("보낸 사람"), on: sr) { go.person(by) } }
                AChip(s: done ? I18n.t("읽지 않음으로 표시") : I18n.t("확인함"), on: done) { supportDone(s.s("id") ?? "", !done, go) }
                if let em = s.s("email"), !em.isEmpty { AChip(s: I18n.t("답장")) { reply(em, text) } }
            }
        }
    }
    private func reply(_ em: String, _ text: String) {
        let sub = ("Re: " + String((text.components(separatedBy: "\n").first ?? "").prefix(60)))
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let u = URL(string: "mailto:\(em)?subject=\(sub)") { openURL(u) }
    }
}
@MainActor private func supportDone(_ id: String, _ on: Bool, _ go: AGo) {
    if !News.shared.isAdmin(nil) { Say.tell(I18n.t("운영자만 할 수 있습니다")); return }
    Task { @MainActor in
        do { try await Adm.supportEdit(id, ["done": on]); News.shared.supBadgeCheck(); go.reload() } catch { fail("변경하지 못했습니다.\n\n", error) }
    }
}

// ── 신고된 글 (옛 앱 adminReports · adminReportBox)
//   ★ 5.18 — 신고함(reports). 배 신고와 배 게시판 글 신고가 여기로 온다.
private struct AdminReports: View {
    let go: AGo
    @State private var reps: [J]?
    @State private var repFail = false
    @State private var list: [J] = []
    @State private var loaded = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !loaded { ONone(s: I18n.t("불러오는 중…")) }
            else {
                if repFail || reps == nil {
                    ALbl(s: I18n.t("신고 관리"))
                    ONone(s: I18n.t("불러오지 못했습니다."))
                } else { RepBox(go: go, rows: sorted(reps ?? [])) }
                ALbl(s: I18n.t("커뮤니티 글"))
                let flagged = list.filter { Talk.isHidden($0) || ($0.n("reportN") ?? 0) > 0 }.sorted { ($0.n("reportN") ?? 0) > ($1.n("reportN") ?? 0) }
                if flagged.isEmpty { ONone(s: I18n.t("신고된 글이 없습니다")) }
                ForEach(flagged) { p in FlagRow(go: go, p: p) }
            }
        }
        .task {
            do { reps = try await Adm.reports() } catch { repFail = true }
            list = (try? await Talk.list(false, "ts").rows) ?? []
            loaded = true
        }
    }
    private func sorted(_ r: [J]) -> [J] {
        r.sorted { a, b in
            let da = a.s("status") == "done" ? 1 : 0, db = b.s("status") == "done" ? 1 : 0
            return da != db ? da < db : (a.s("ts") ?? "") > (b.s("ts") ?? "")
        }
    }
}
private struct RepBox: View {
    let go: AGo
    let rows: [J]
    var body: some View {
        ALbl(s: I18n.tsub("신고 관리 · 미처리 {n}건", ["n": rows.filter { $0.s("status") != "done" }.count]))
        if rows.isEmpty { ONone(s: I18n.t("신고가 없습니다")) }
        ForEach(rows) { x in RepRow(go: go, x: x) }
    }
}
private struct RepRow: View {
    let go: AGo
    let x: J
    var body: some View {
        let done = x.s("status") == "done"
        let r = Report.REASONS.first { $0.v == x.s("reason") }
        let sn = (x.o["snap"] as? [String: Any]).map { J(o: $0) }
        let kind = x.s("kind") ?? ""
        let kindName = kind == "boat" ? I18n.t("배") : kind == "boatPost" ? I18n.t("배 게시판 글") : kind
        ARow {
            HStack(spacing: 6) {
                if done { OChip(s: I18n.t("처리 완료")) } else { OChip(s: I18n.t("미처리"), kind: "notice") }
                Text(join([kindName, x.s("boatName")])).fontWeight(.semibold)
            }
            ASub(s: join([r.map { I18n.t($0.name) } ?? x.s("reason"), ((x.s("byName") ?? "") + " " + Adm.uidTail(x.s("by"))).trimmingCharacters(in: .whitespaces),
                          String((x.s("ts") ?? "").prefix(10))]))
            if let n = x.s("note"), !n.isEmpty { Text(n).font(.bt(size: 14)) }
            if let sn { SnapBox(sn: sn) }
            AChips {
                if kind == "boat" { AChip(s: I18n.t("배 보기")) { go.boat(x.s("target") ?? "") } }
                if let u = sn?.s("by"), !u.isEmpty { AChip(s: I18n.t("작성자")) { go.person(u) } }
                AChip(s: done ? I18n.t("처리 취소") : I18n.t("처리 완료@@단추"), on: done) {
                    Task { @MainActor in
                        do { try await Adm.reportDone(x.s("id") ?? "", !done); go.reload() } catch { fail("변경하지 못했습니다.\n\n", error) }
                    }
                }
            }
        }
    }
}
private struct SnapBox: View {
    let sn: J
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(sn.s("title") ?? "").fontWeight(.bold)
            ASub(s: ((sn.s("byName") ?? "") + " " + Adm.uidTail(sn.s("by"))).trimmingCharacters(in: .whitespaces))
            Text(sn.s("body") ?? "").font(.bt(size: 13))
        }.frame(maxWidth: .infinity, alignment: .leading).padding(10).background(Sem.cur.line, in: RoundedRectangle(cornerRadius: 8))
    }
}
@MainActor private func reportWhy(_ p: J) -> String {
    // 같은 사유가 여러 번이면 「광고·도배 3건」 처럼 묶는다
    var order: [String] = []
    var cnt: [String: Int] = [:]
    for v in ((p.o["reports"] as? [String: Any]) ?? [:]).values {
        let raw = Val.str(v)
        let nm = Report.REASONS.first { $0.v == raw }?.name ?? raw
        if cnt[nm] == nil { order.append(nm) }
        cnt[nm, default: 0] += 1
    }
    return order.map { k in
        let n = cnt[k] ?? 0
        return n > 1 ? I18n.t(k) + " " + I18n.tsub("{n}건", ["n": n]) : I18n.t(k)
    }.joined(separator: ", ")
}
private struct FlagRow: View {
    let go: AGo
    let p: J
    var body: some View {
        let hid = Talk.isHidden(p)
        ARow {
            HStack(spacing: 6) {
                if hid { OChip(s: I18n.t("숨김"), kind: "notice") }
                Text(p.s("title").flatMap { $0.isEmpty ? nil : $0 } ?? I18n.t("(제목 없음)")).fontWeight(.semibold)
            }
            ASub(s: join([Talk.whoName(p), p.s("boatName"), I18n.tsub("신고 {n}건", ["n": Int(p.n("reportN") ?? 0)]), reportWhy(p)]))
            AChips {
                AChip(s: I18n.t("글 보기")) { go.talk(p) }
                if let u = p.s("by"), !u.isEmpty { AChip(s: I18n.t("작성자")) { go.person(u) } }
                if hid { AChip(s: I18n.t("숨김 해제")) { unhide(p.s("id") ?? "", go) } }
                AChip(s: I18n.t("삭제")) { delTalk(p.s("id") ?? "", go) }
            }
        }
    }
}
// 신고가 잘못된 것이면 숨김을 푼다 (옛 앱 adminUnhide)
@MainActor private func unhide(_ id: String, _ go: AGo) {
    if !News.shared.isAdmin("postDel") { Say.tell(I18n.t("글을 관리할 권한이 없습니다")); return }
    Task { @MainActor in
        guard await Say.ask(I18n.t("이 글의 숨김을 해제할까요?\n\n목록에 다시 표시됩니다."), ok: I18n.t("숨김 해제")) else { return }
        do { try await Talk.edit(id, ["hidden": false, "reports": [String: Any](), "reportN": 0]); go.reload() } catch { fail("변경하지 못했습니다.\n\n", error) }
    }
}
@MainActor private func delTalk(_ id: String, _ go: AGo) {
    if !News.shared.isAdmin("postDel") { Say.tell(I18n.t("글을 지울 권한이 없습니다")); return }
    Task { @MainActor in
        guard await Say.ask(I18n.t("이 글을 삭제할까요?\n\n되돌릴 수 없습니다."), ok: I18n.t("삭제"), warn: true) else { return }
        do { try await Talk.del(id); go.reload() } catch { fail("삭제하지 못했습니다.\n\n", error) }
    }
}

// ── 배 — 둘러보기에 올라온 공개 자료만 다룬다 (옛 앱 adminBoats)
//    ★ 배 안의 물품·정비 기록에는 운영자도 손대지 못한다 (규칙에서 막혀 있다).
private struct AdminBoats: View {
    let go: AGo
    @State private var pub: [J] = []
    @State private var idx: [J]?
    @State private var loaded = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !loaded { ONone(s: I18n.t("불러오는 중…")) }
            else {
                ALbl(s: I18n.t("공개된 배"))
                if pub.isEmpty { ONone(s: I18n.t("공개된 배가 없습니다")) }
                else { ANote(s: I18n.t("숨기면 둘러보기에 표시되지 않습니다. 배 주인의 물품·정비 기록은 그대로 유지됩니다.")) }
                ForEach(pub) { x in PubRow(go: go, x: x) }
                // ★ 5.18 — 공개하지 않은 배도 있다는 것은 보인다 (사장님 2026-09-27). 기록은 규칙으로 막혀 있어 운영자도 못 연다.
                let ids = Set(pub.map { $0.s("id") ?? "" })
                let priv = (idx ?? []).filter { !ids.contains($0.s("id") ?? "") }
                    .sorted { ($0.s("createdAt") ?? $0.s("updatedAt") ?? "") > ($1.s("createdAt") ?? $1.s("updatedAt") ?? "") }
                ALbl(s: I18n.tsub("비공개 배 {n}척", ["n": priv.count]))
                ANote(s: I18n.t("이름·선종·선주·인원·만든 날만 보입니다. 배의 기록은 운영자도 볼 수 없습니다.") + "\n" + I18n.t("구성원이 게시판 글을 신고하면 그 글만 「신고된 글」에 표시됩니다."))
                if idx == nil { ONone(s: I18n.t("불러오지 못했습니다.")) }
                ForEach(priv) { x in PrivRow(go: go, x: x) }
            }
        }
        .task {
            let a = (try? await Pub.list(false)) ?? []
            let b = (try? await Pub.list(true)) ?? []
            pub = (a + b).map { J(o: $0) }
            idx = try? await Adm.boatIndex()
            loaded = true
        }
    }
}
private struct PubRow: View {
    let go: AGo
    let x: J
    var body: some View {
        let id = x.s("id") ?? ""
        let hid = x.b("adminHidden")
        ARow {
            HStack(spacing: 6) {
                if hid { OChip(s: I18n.t("숨김"), kind: "notice") }
                Text(x.s("name").flatMap { $0.isEmpty ? nil : $0 } ?? I18n.t("이름 없음")).fontWeight(.semibold)
            }
            AChips {
                OChip(s: I18n.t(x.s("typeName") ?? ""))
                if x.b("biz") { OChip(s: I18n.t("영업"), kind: "notice") }
            }
            ASub(s: join([x.s("port"), x.s("maker"), x.s("model")]))
            AChips {
                AChip(s: I18n.t("보기")) { go.boat(id) }
                AChip(s: hid ? I18n.t("다시 올리기") : I18n.t("숨기기"), on: hid) { boatHide(id, x.s("name"), !hid, go) }
                if let u = x.s("owner"), !u.isEmpty { AChip(s: I18n.t("선주")) { go.person(u) } }
                AChip(s: I18n.t("공개 자료 삭제")) { boatDel(id, x.s("name"), go) }
            }
        }
    }
}
private struct PrivRow: View {
    let go: AGo
    let x: J
    var body: some View {
        let type = Store.BOAT_TYPES.first { $0.0 == (x.s("type") ?? "") }?.1 ?? ""
        let who = ((x.s("ownerName").flatMap { $0.isEmpty ? nil : $0 } ?? I18n.t("이름 미등록")) + " " + Adm.uidTail(x.s("owner"))).trimmingCharacters(in: .whitespaces)
        ARow {
            Text(x.s("name").flatMap { $0.isEmpty ? nil : $0 } ?? I18n.t("이름 없음")).fontWeight(.semibold)
            AChips { OChip(s: I18n.t(type)) }
            ASub(s: join([who, I18n.tsub("{n}명", ["n": String(Int(x.n("memberN") ?? 0))]), String((x.s("createdAt") ?? x.s("updatedAt") ?? "").prefix(10))]))
            if let u = x.s("owner"), !u.isEmpty { AChips { AChip(s: I18n.t("선주")) { go.person(u) } } }
        }
    }
}
@MainActor private func boatHide(_ id: String, _ name: String?, _ on: Bool, _ go: AGo) {
    if !News.shared.isAdmin("boatMod") { Say.tell(I18n.t("배를 숨기거나 삭제할 권한이 없습니다")); return }
    Task { @MainActor in
        let nm = (name ?? "").isEmpty ? I18n.t("이 배") : (name ?? "")
        if on {
            guard await Say.ask(I18n.tsub("{name}을(를) 둘러보기에서 숨길까요?", ["name": nm]) + "\n\n" + I18n.t("배 주인의 기록은 그대로입니다. 다시 올릴 수 있습니다."),
                                ok: I18n.t("숨기기")) else { return }
        }
        do { try await Pub.patch(id, ["adminHidden": on]); go.reload() } catch { fail("변경하지 못했습니다.\n\n", error) }
    }
}
@MainActor private func boatDel(_ id: String, _ name: String?, _ go: AGo) {
    if !News.shared.isAdmin("boatMod") { Say.tell(I18n.t("배를 숨기거나 삭제할 권한이 없습니다")); return }
    Task { @MainActor in
        let nm = (name ?? "").isEmpty ? I18n.t("이 배") : (name ?? "")
        guard await Say.ask(I18n.tsub("{name}의 공개 자료를 삭제할까요?", ["name": nm]) + "\n\n" + I18n.t("되돌릴 수 없습니다. 배 주인의 물품·정비 기록은 그대로 남습니다.\n")
                            + I18n.t("먼저 숨기기를 사용해 보시길 권합니다."), ok: I18n.t("삭제"), warn: true) else { return }
        await Pub.remove(id)
        go.reload()
    }
}

// ── 회원 명부 — 운영자만 본다 (옛 앱 adminPeople · peopleMerge · personFilter)
// ★ 명부(users)는 로그인할 때 만들어진다. 그 전에 가입한 사람은 문서가 없으므로 배 구성원과 글쓴이에서도 이름을 모은다.
private struct PR0: Identifiable { let id: String; var name: String }
private struct AdminPeople: View {
    let go: AGo
    @ObservedObject private var st = Store.shared
    @State private var q = ""
    @State private var users: [J] = []
    @State private var talk: [J] = []
    @State private var admins: [J] = []
    @State private var bans: [J] = []
    @State private var loaded = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !loaded { ONone(s: I18n.t("불러오는 중…")) }
            else {
                let all = merge()
                let rows = filter(all)
                SearchBox(ph: I18n.t("이름 또는 계정 번호로 찾기"), q: $q).padding(.horizontal, 16).padding(.vertical, 6)
                ANote(s: I18n.tsub("모두 {n}명.", ["n": all.count]) + " " + I18n.t("명부는 앱을 열고 로그인할 때 만들어집니다. 오랫동안 접속하지 않은 분은 다음에 앱을 열면 자동으로 표시됩니다."))
                if rows.isEmpty { ONone(s: I18n.t("찾는 사람이 없습니다")) }
                ForEach(Array(rows.prefix(200))) { p in PeopleRow(go: go, p: p, a: admins.first { $0.s("uid") == p.id }, banned: bans.contains { $0.s("uid") == p.id }) }
                if rows.count > 200 { ONone(s: I18n.t("최대 200명까지 표시됩니다. 이름으로 검색해 주세요.")) }
            }
        }
        .task {
            users = (try? await Adm.people()) ?? []
            talk = (try? await Talk.list(false, "ts").rows) ?? []
            admins = (try? await Adm.admins()) ?? []
            if News.shared.isAdmin("userBan") { bans = (try? await Adm.bans()) ?? [] }
            loaded = true
        }
    }
    private func merge() -> [PR0] {
        var order: [String] = []
        var map: [String: PR0] = [:]
        func put(_ uid: String?, _ name: String?) {
            let u = (uid ?? "").trimmingCharacters(in: .whitespaces)
            if u.isEmpty { return }
            if var had = map[u] {
                if had.name.isEmpty, let n = name, !n.isEmpty { had.name = n; map[u] = had }
                return
            }
            order.append(u)
            map[u] = PR0(id: u, name: name ?? "")
        }
        users.forEach { put($0.s("uid"), $0.s("name")) }
        // 내 배들의 구성원
        for b in st.boats {
            let nm = b.o["memberNames"] as? [String: Any]
            for u in ((b.o["members"] as? [String: Any]) ?? [:]).keys.sorted() { put(u, nm.map { Val.str($0[u]) }) }
        }
        // 글판에 글을 쓴 사람
        talk.forEach { put($0.s("by"), $0.s("byName")) }
        return order.compactMap { map[$0] }
    }
    private func filter(_ all: [PR0]) -> [PR0] {
        let s = q.trimmingCharacters(in: .whitespaces).lowercased()
        let r = s.isEmpty ? all : all.filter { $0.name.lowercased().contains(s) || $0.id.lowercased().contains(s) }
        return r.sorted { $0.name < $1.name }
    }
}
private struct PeopleRow: View {
    let go: AGo
    let p: PR0
    let a: J?
    let banned: Bool
    var body: some View {
        ARow(onTap: { go.person(p.id) }) {
            Text(p.name.isEmpty ? I18n.t("(이름 없음)") : p.name).fontWeight(.semibold)
            if a != nil || banned {
                AChips {
                    if let a { OChip(s: roleName(a)) }
                    if banned { OChip(s: I18n.t("차단됨"), kind: "late") }
                }
            }
            ASub(s: Adm.uidTail(p.id))
        }
    }
}

// ── 운영자 목록 (옛 앱 adminAdmins · adminAdd)
private struct AdminAdmins: View {
    let go: AGo
    @State private var list: [J]?
    @State private var failed = false
    @State private var add = false
    @State private var uid = ""
    @State private var nm = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if failed { ONone(s: I18n.t("불러오지 못했습니다.")) }
            else if let list {
                ANote(s: I18n.tsub("사람을 눌러 권한을 켜고 끕니다. {tab}에서 이름으로 찾아 지정할 수도 있습니다.", ["tab": I18n.t("회원")]))
                ForEach(list) { a in AdminRow(go: go, a: a) }
                HStack {
                    Spacer()
                    Button(I18n.t("+ 회원번호로 지정")) {
                        let why = adminGuard("", nil, "add")
                        if !why.isEmpty { Say.tell(I18n.t(why)) } else { uid = ""; nm = ""; add = true }
                    }.buttonStyle(.ok)
                    Spacer()
                }.padding(14)
            } else { ONone(s: I18n.t("불러오는 중…")) }
        }
        .task { do { list = try await Adm.admins() } catch { failed = true } }
        // 명부에 아직 없는 사람은 계정 번호를 받아 세운다
        // 옛 adminAdd openForm — 회원번호 · 이름, 맨 아래 [취소] [지정]
        .sheet(isPresented: $add) {
            OForm(title: "운영자 지정", sub: I18n.t("상대방의 계정 번호를 붙여넣으세요"), okText: "지정",
                  onOk: { if save() { add = false } }, onCancel: { add = false }) {
                FField(label: "회원번호", v: $uid, ph: "상대가 복사해 준 번호")
                FField(label: "이름", v: $nm, ph: "다른 사람이 알아볼 수 있는 이름")
            }
        }
    }
    @discardableResult private func save() -> Bool {
        let u = uid.trimmingCharacters(in: .whitespaces)
        if u.isEmpty { Say.tell(I18n.t("계정 번호를 입력해 주세요")); return false }
        if (list ?? []).contains(where: { $0.s("uid") == u }) { Say.tell(I18n.t("이미 운영자입니다")); return false }
        let name = nm.trimmingCharacters(in: .whitespaces)
        Task { @MainActor in
            do { try await Adm.adminSet(u, ["name": name, "perms": ["postDel": true]]); go.person(u) } catch { fail("지정하지 못했습니다.\n\n", error) }
        }
        return true
    }
}
private struct AdminRow: View {
    let go: AGo
    let a: J
    var body: some View {
        let perms = a.o["perms"] as? [String: Any]
        let on = News.ADMIN_PERMS.filter { (perms?[$0.k] as? Bool) == true }.map { I18n.t($0.name) }.joined(separator: " · ")
        ARow(onTap: { go.person(a.s("uid") ?? "") }) {
            Text(a.s("name").flatMap { $0.isEmpty ? nil : $0 } ?? I18n.t("(이름 없음)")).fontWeight(.semibold)
            AChips {
                OChip(s: roleName(a))
                if isMe(a.s("uid") ?? "") { OChip(s: I18n.t("나")) }
            }
            ASub(s: on.isEmpty ? I18n.t("할 수 있는 일이 없습니다") : on)
        }
    }
}

// ── 한 사람 화면 — 여기서 운영자로 세우고, 권한을 켜고 끄고, 막는다 (옛 앱 openPerson)
struct PersonScreen: View {
    let uid: String
    let onClose: () -> Void
    @State private var u: J?
    @State private var a: J?
    @State private var ban: J?
    @State private var loaded = false
    @State private var ver = 0
    @State private var banAsk = false
    @State private var why = ""
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !loaded { ONone(s: I18n.t("불러오는 중…")) } else { PersonBody(uid: uid, u: u, a: a, ban: ban, again: { ver += 1 }, askBan: { why = ""; banAsk = true }) }
                }.padding(.bottom, 40)
            }
            .navigationTitle(I18n.t("사람"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(I18n.t("닫기"), action: onClose) } }
        }
        .task(id: ver) {
            u = try? await Adm.person(uid)
            a = try? await Adm.adminOne(uid)
            ban = News.shared.isAdmin("userBan") ? (try? await Adm.banOne(uid)) ?? nil : nil
            loaded = true
        }
        // 옛 personBan openForm — 사유, 맨 아래 [취소] [차단]
        .sheet(isPresented: $banAsk) {
            OForm(title: "글쓰기 차단", sub: I18n.tsub("{name} 님은 글과 댓글을 쓸 수 없게 됩니다. 읽기는 가능합니다.", ["name": (u?.s("name")).flatMap { $0.isEmpty ? nil : $0 } ?? uid]),
                  okText: "차단", onOk: { banAsk = false; doBan() }, onCancel: { banAsk = false }) {
                FField(label: "사유", v: $why, ph: "나중에 차단 이유를 확인할 수 있도록")
            }
        }
    }
    private func doBan() {
        let w = why.trimmingCharacters(in: .whitespaces)
        Task { @MainActor in
            do {
                try await Adm.banSet(uid, ["uid": uid, "why": w, "by": myUid(), "byName": MyName.get(), "ts": News.isoNow()])
                ver += 1
            } catch { fail("차단하지 못했습니다.\n\n", error) }
        }
    }
}
private struct PersonBody: View {
    let uid: String
    let u: J?
    let a: J?
    let ban: J?
    let again: () -> Void
    let askBan: () -> Void
    var body: some View {
        let name = u?.s("name") ?? ""
        let owner = isOwner(a)
        let canAppoint = News.shared.isAdmin("admin") && !owner
        // 옛 .mrrow — .mrlbl 성함 · b.mrv
        MrRowV(label: I18n.t("성함"), look: Store.shared.theme) {
            Text(name.isEmpty ? I18n.t("(이름 없음)") : name).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
        } under: { EmptyView() }.padding(.horizontal, 16)
        // ★ 이메일은 보여 주지 않는다. 앱 명부에 담지도 않는다 — 목적에 필요한 최소한만 다룬다
        // 옛 .mrrow — .mrlbl 회원번호 · .mrm
        MrRowV(label: I18n.t("회원번호"), look: Store.shared.theme) {
            Text(uid).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, Store.shared.theme)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        } under: { EmptyView() }.padding(.horizontal, 16)
        ALbl(s: I18n.t("운영자 권한"))
        if owner { ANote(s: I18n.t("최고 관리자입니다.") + " " + I18n.t("앱 소유자이므로 앱에서 권한을 변경하거나 지정을 해제할 수 없습니다.")) }
        else if canAppoint {
            ANote(s: a != nil ? I18n.t("할 수 있는 일을 켜거나 끕니다. 모두 끄면 운영자 지정이 해제됩니다.") : I18n.t("아직 맡은 업무가 없습니다. 아래에서 맡길 업무를 켜 주세요."))
            PermChips(uid: uid, name: name, a: a, again: again).padding(.horizontal, 16)
        } else {
            ANote(s: (a != nil ? I18n.t("운영자입니다.") : I18n.t("운영자가 아닙니다.")) + " " + I18n.t("권한을 바꾸려면 운영자 지정 권한이 필요합니다."))
        }
        if a != nil && canAppoint {
            HStack {
                Spacer()
                Button(I18n.t("운영자 지정 해제")) { personRemove(uid, name, a, again) }.buttonStyle(.warn)   // 옛 .mrbtn.warn
            }.padding(.horizontal, 16).padding(.vertical, 8)
        }
        if News.shared.isAdmin("userBan") && !owner {
            ALbl(s: I18n.t("글쓰기 차단"))
            // 옛 .mrrow — .mrlbl 글쓰기 · b.mrv · .minib.grn 차단 해제 / .minib.red 차단
            MrRowV(label: I18n.t("글쓰기"), look: Store.shared.theme) {
                Text(ban != nil ? I18n.t("차단되어 있습니다") : I18n.t("쓸 수 있습니다")).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
                if ban != nil { Button(I18n.t("차단 해제")) { personUnban(uid, again) }.buttonStyle(MiniStyle(grn: true)) }
                else {
                    Button(I18n.t("차단")) {
                        let w = banGuard(uid, a)
                        if !w.isEmpty { Say.tell(I18n.t(w)) } else { askBan() }
                    }.buttonStyle(MiniStyle(red: true))
                }
            } under: { EmptyView() }.padding(.horizontal, 16)
            if let w = ban?.s("why"), !w.isEmpty { ANote(s: I18n.t("사유") + ": " + w) }
        }
    }
}
private struct PermChips: View {
    let uid: String
    let name: String
    let a: J?
    let again: () -> Void
    var body: some View {
        let perms = a?.o["perms"] as? [String: Any]
        AChips {
            ForEach(News.ADMIN_PERMS, id: \.k) { pm in
                let on = (perms?[pm.k] as? Bool) == true
                AChip(s: I18n.t(pm.name), on: on) { personPerm(uid, name, a, pm.k, !on, again) }
            }
        }
    }
}
// 권한 칩 하나를 켜고 끈다. 아직 운영자가 아니면 이때 세운다 (옛 앱 personPerm · personAppoint)
@MainActor private func personPerm(_ uid: String, _ name: String, _ a: J?, _ key: String, _ on: Bool, _ again: @escaping () -> Void) {
    let why = adminGuard(uid, a, a == nil ? "add" : "perm", key, on)
    if !why.isEmpty { Say.tell(I18n.t(why)); return }
    Task { @MainActor in
        guard let a else {
            let pm = News.ADMIN_PERMS.first { $0.k == key }
            let msg = I18n.tsub("{name} 님을 운영자로 지정합니다.", ["name": name.isEmpty ? uid : name]) + "\n\n"
                + I18n.tsub("할 수 있는 일: {what}", ["what": pm.map { I18n.t($0.name) } ?? key]) + "\n"
                + I18n.t("지정한 후에 다른 권한도 켜고 끌 수 있습니다.\n계속할까요?")
            guard await Say.ask(msg, ok: I18n.t("지정")) else { return }
            do { try await Adm.adminSet(uid, ["name": name, "perms": [key: true]]); again() } catch { fail("지정하지 못했습니다.\n\n", error) }
            return
        }
        var perms: [String: Bool] = [:]
        for (k, v) in (a.o["perms"] as? [String: Any]) ?? [:] { perms[k] = (v as? Bool) == true }
        perms[key] = on
        // 다 꺼지면 아무것도 못 하는 운영자가 남는다. 그럴 바에는 내리는 편이 낫다
        if !News.ADMIN_PERMS.contains(where: { perms[$0.k] == true }) {
            if await Say.ask(I18n.t("할 수 있는 일이 하나도 남지 않습니다.\n\n이 사람의 운영자 지정을 해제할까요?"), ok: I18n.t("해제"), warn: true) {
                personRemove(uid, name, a, again)
            }
            return
        }
        do {
            try await Adm.adminSet(uid, ["perms": perms])
            if isMe(uid) { await News.shared.loadAdmin() }
            again()
        } catch { fail("변경하지 못했습니다.\n\n", error) }
    }
}
@MainActor private func personRemove(_ uid: String, _ name: String, _ a: J?, _ again: @escaping () -> Void) {
    let why = adminGuard(uid, a, "remove")
    if !why.isEmpty { Say.tell(I18n.t(why)); return }
    Task { @MainActor in
        guard await Say.ask(I18n.tsub("{name} 님의 운영자 지정을 해제할까요?", ["name": name.isEmpty ? uid : name]), ok: I18n.t("해제"), warn: true) else { return }
        do { try await Adm.adminRemove(uid); again() } catch { fail("내리지 못했습니다.\n\n", error) }
    }
}
@MainActor private func personUnban(_ uid: String, _ again: @escaping () -> Void) {
    if !News.shared.isAdmin("userBan") { Say.tell(I18n.t("사용자를 차단할 권한이 없습니다")); return }
    Task { @MainActor in
        guard await Say.ask(I18n.t("차단을 해제할까요?\n\n다시 글과 댓글을 쓸 수 있게 됩니다."), ok: I18n.t("차단 해제")) else { return }
        do { try await Adm.banRemove(uid); again() } catch { fail("차단을 해제하지 못했습니다.\n\n", error) }
    }
}

// ── 기능 잠금 (옛 앱 adminFeat · setFeat)
private struct AdminFeat: View {
    @ObservedObject private var feat = Feat.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(I18n.t("문제가 생긴 기능을 즉시 잠글 수 있습니다. 앱을 업데이트하지 않아도 모든 사용자에게 바로 적용됩니다.") + "\n"
                 + I18n.t("잠가도 이미 올린 자료는 삭제되지 않습니다. 잠금을 해제하면 그대로 다시 보입니다."))
                .font(.bt(size: 13)).foregroundStyle(Sem.cur.muted).padding(16)
            ForEach(Feat.FEATURES, id: \.k) { f in
                let on = !feat.off.contains(f.k)
                // 옛 adminFeat — .permrow · .permname · .permsub · .permb
                PermRow(name: I18n.t(f.name), sub: I18n.t(f.why)) {
                    LvButton(label: I18n.t("잠금"), on: !on) { setFeat(f.k, false) }
                    LvButton(label: I18n.t("열림"), on: on) { setFeat(f.k, true) }
                }.padding(.horizontal, 12)
            }
        }
    }
    private func setFeat(_ k: String, _ on: Bool) {
        if !News.shared.isAdmin(nil) { Say.tell(I18n.t("운영자만 바꿀 수 있습니다")); return }
        Task { @MainActor in
            do { try await Feat.shared.set(k, on) }
            catch { Say.tell(I18n.t("변경하지 못했습니다.\n\n") + error.localizedDescription, kind: "bad") }
        }
    }
}
