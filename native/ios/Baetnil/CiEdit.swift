import SwiftUI

/*
 * ===== 배 연락처 (옛 CI_KINDS · CI_MAX · ciList · ciClean · ciRowsHtml · openCiEdit · paintCiEdit · ciSet · ciAdd · ciDel · ciMove · ciSave 그대로)
 *   ★ 자료: b.cinfo = [{ t:종류, v:값, lab:용도, cl:직접 입력한 용도 }] — 맨 위가 대표.
 *     예전 한 칸(b.phone)은 그대로 둔다 — 대표 전화를 늘 b.phone 에도 넣어, 옛 버전 앱 · 옛 공개 사본이 그대로 읽는다.
 *   ★ 공개는 예전처럼 공개 설정 「연락처」 하나가 정한다(기본 꺼짐 — 5.32).
 *   ★★★ 5.36 — 용도는 그 연락처 바로 위 이름 자리에. 「직접 입력」 을 고르면 용도 칸 그 자리가 글 칸으로 바뀐다.
 */
enum Ci {
    static let MAX = 10
    // 옛 CI_KINDS 의 ph · type
    private static let PH: [String: String] = ["tel": "예: 010-1234-5678", "email": "예: name@example.com", "insta": "예: @baetnil", "kakao": "예: open.kakao.com/o/…",
                                               "fb": "예: facebook.com/…", "yt": "예: youtube.com/@…", "web": "예: baetnil.com", "etc": "https://"]
    static func ph(_ k: String) -> String { PH[k] ?? "예: 010-1234-5678" }
    static func kb(_ k: String) -> UIKeyboardType { k == "tel" ? .phonePad : k == "email" ? .emailAddress : k == "insta" ? .asciiCapable : .URL }
    // 옛 ciList — 배의 연락처 목록 (없으면 옛 한 칸을 첫 줄로)
    static func list(_ b: J?) -> [[String: Any]] {
        if let a = b?.o["cinfo"] as? [Any] {
            return a.compactMap { $0 as? [String: Any] }.filter { !Val.str($0["v"]).trimmingCharacters(in: .whitespaces).isEmpty }
        }
        let p = (b?.s("phone") ?? "").trimmingCharacters(in: .whitespaces)
        return p.isEmpty ? [] : [["t": "tel", "v": p, "lab": ""]]
    }
    private static func full(_ pat: String, _ v: String) -> Bool { v.range(of: "^" + pat + "$", options: .regularExpression) != nil }
    // 옛 ciClean — 값을 다듬고 맞는지 본다 → (v, err)
    static func clean(_ kind: String, _ raw: String) -> (String, String?) {
        var v = raw.trimmingCharacters(in: .whitespaces)
        if v.isEmpty { return ("", nil) }
        if kind == "tel" { return (v, full("\\+?[0-9][0-9 ()\\-.]{4,24}", v) ? nil : I18n.t("전화번호를 확인해 주세요")) }
        if kind == "email" { return (v, full("[^\\s@]+@[^\\s@]+\\.[^\\s@]+", v) ? nil : I18n.t("이메일 주소를 확인해 주세요")) }
        if kind == "insta" {
            // @아이디만 넣어도 되고 주소를 넣어도 된다 → 아이디만 남긴다 (영문 · 숫자 · 마침표 · 밑줄 30자까지)
            v = v.replacingOccurrences(of: "^https?://(www\\.)?instagram\\.com/", with: "", options: [.regularExpression, .caseInsensitive])
            if v.hasPrefix("@") { v.removeFirst() }
            v = v.replacingOccurrences(of: "[/?#].*$", with: "", options: .regularExpression)
            return full("[A-Za-z0-9._]{1,30}", v) ? (v, nil) : (raw.trimmingCharacters(in: .whitespaces), I18n.t("인스타그램 아이디를 확인해 주세요"))
        }
        if v.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) == nil { v = "https://" + v }
        let host = URL(string: v)?.host ?? ""
        if !host.contains(".") { return (raw.trimmingCharacters(in: .whitespaces), I18n.t("주소를 확인해 주세요")) }
        if kind == "kakao" && host.range(of: "(^|\\.)kakao\\.com$", options: [.regularExpression, .caseInsensitive]) == nil {
            return (raw.trimmingCharacters(in: .whitespaces), I18n.t("카카오톡 오픈채팅(open.kakao.com) 또는 채널(pf.kakao.com) 주소를 넣어 주세요"))
        }
        return (v, nil)
    }
    struct D: Identifiable { let id = UUID(); var t = "tel"; var v = ""; var lab = ""; var cl = "" }
}

// 옛 ciRowsHtml — 한 줄 (보기)
struct CiRows: View {
    let list: [[String: Any]]
    @Environment(\.openURL) private var openURL
    var body: some View {
        // 옛 .cilist{세로 · 사이 6 · 위아래 4 8} · .cirow{rgba(255,255,255,.045) · 모서리 12 · 10 13 · 사이 3}
        //   .cikind{12px var(--tm)} · a.mrv.cival{15px · 450 · var(--th)}
        let lk = Store.shared.theme
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, c in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(head(c)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, lk))
                        if i == 0 && list.count > 1 { OChip(s: I18n.t("대표"), kind: "good") }
                    }
                    Button { if let u = Oth.ciHref(c) { openURL(u) } } label: {
                        Text(Oth.ciShow(c)).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, lk)).multilineTextAlignment(.leading)
                    }.buttonStyle(.plain)
                }
                .padding(.horizontal, 13).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(OldColor.of(0xFFFFFF, 0.045, lk)))
            }
        }.padding(.top, 4).padding(.bottom, 8)
    }
    private func head(_ c: [String: Any]) -> String {
        let lab = Oth.ciLabName(c)
        let k = I18n.t(Oth.ciKindName(Val.str(c["t"])))
        return lab.isEmpty ? k : k + " · " + lab
    }
}

// 옛 openBoat('info') — 연락처 줄 · 목록 · 공개 안내
struct BoatCiRow: View {
    let b: J; let locked: Bool; let onEdit: () -> Void
    var body: some View {
        let list = Ci.list(b)
        VStack(alignment: .leading, spacing: 4) {
            // 옛 .mrrow — .mrlbl 「연락처」 · 빈 칸 · [연락처 수정](.minib.edt.blu)
            MrRowV(label: I18n.t("연락처"), look: Store.shared.theme) {
                Spacer(minLength: 0)
                if !locked { Button(I18n.t(list.isEmpty ? "+ 연락처 추가" : "연락처 수정"), action: onEdit).buttonStyle(MiniStyle(blu: true)) }
            } under: { EmptyView() }
            if !list.isEmpty { CiRows(list: list) }
            Text(I18n.t(Pub.pubOn(b, "phone") ? "배 공개 설정에서 연락처가 켜져 있습니다. 「남의 배」에서 이 번호가 표시됩니다."
                        : "배 공개 설정에서 연락처를 켜야 다른 사람에게 표시됩니다. 켜지 않으면 공개되지 않습니다."))
                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
        }
    }
}

// 옛 paintCiEdit — 구글 주소록처럼 줄마다 종류 · 용도 · 내용, 아래 「+ 연락처 추가」
struct CiEditScreen: View {
    let boatId: String
    @ObservedObject private var st = Store.shared
    @Environment(\.dismiss) private var dismiss
    @State private var draft: [Ci.D] = []
    @State private var errs: [UUID: String] = [:]
    @State private var loaded = false
    private func load() {
        if loaded { return }
        loaded = true
        let b = st.boats.first { $0.id == boatId }
        draft = Ci.list(b).map { c in Ci.D(t: Val.str(c["t"]).isEmpty ? "tel" : Val.str(c["t"]), v: Val.str(c["v"]), lab: Val.str(c["lab"]), cl: Val.str(c["cl"])) }
        if draft.isEmpty { draft.append(Ci.D()) }
    }
    private func save() {
        guard let b = st.boats.first(where: { $0.id == boatId }) else { return }
        var out: [[String: Any]] = []
        var e: [UUID: String] = [:]
        for c in draft {
            let r = Ci.clean(c.t, c.v)
            if let err = r.1 { e[c.id] = err; continue }
            if r.0.isEmpty { continue }                       // 빈 줄은 버린다
            var o: [String: Any] = ["t": c.t, "v": r.0]
            let cl = String(c.cl.trimmingCharacters(in: .whitespaces).prefix(20))
            if !c.lab.isEmpty && !(c.lab == "custom" && cl.isEmpty) { o["lab"] = c.lab }
            if c.lab == "custom" && !cl.isEmpty { o["cl"] = cl }
            out.append(o)
        }
        errs = e
        if !e.isEmpty { return }
        let tel = out.first { Val.str($0["t"]) == "tel" }
        Store.shared.saveBoat(b.with(["cinfo": out, "phone": Val.str(tel?["v"])]))   // 옛 버전 · 옛 공개 사본이 읽는 한 칸
        Say.snack(I18n.t("저장했습니다"), "good")
        dismiss()
    }
    var body: some View {
        Form {
            Text(I18n.t("맨 위 연락처가 대표 연락처입니다.") + " " + I18n.t("공개 설정에서 연락처를 켜야 다른 사람에게 표시됩니다."))
                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme))   // 옛 .mrnone 왼쪽
            ForEach($draft) { $d in
                let id = d.id
                // 옛 .ciedit{bg rgba(255,255,255,.045) · radius 14 · padding 12 · margin 9 0}
                Section { CiLine(d: $d, first: draft.first?.id == id, err: errs[id], up: { up(id) }, del: { draft.removeAll { $0.id == id } })
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                    .listRowBackground(RoundedRectangle(cornerRadius: 14).fill(OldColor.of(0xFFFFFF, 0.045, Store.shared.theme))) }
            }
            // 옛 .mrrow(padding 10 0) [+ 연락처 추가](.tab)
            if draft.count < Ci.MAX { Button(I18n.t("+ 연락처 추가")) { draft.append(Ci.D()) }.buttonStyle(OldTab(on: false, look: Store.shared.theme)).padding(.vertical, 10) }
        }
        .scrollContentBackground(.hidden)      // 옛 판 바탕(#071522)이 보이게
        .navigationTitle(I18n.t("연락처 수정")).navigationBarTitleDisplayMode(.inline)
        // 옛 ciEdit .nvbar — [저장](.tab.on.nvsave 800)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button { save() } label: { Text(I18n.t("저장")).fontWeight(.heavy) }.buttonStyle(OldTab(on: true, look: Store.shared.theme)) } }
        .onAppear { load() }
    }
    private func up(_ id: UUID) {
        guard let i = draft.firstIndex(where: { $0.id == id }), i > 0 else { return }
        let x = draft.remove(at: i); draft.insert(x, at: i - 1)
    }
}

private struct CiLine: View {
    @Binding var d: Ci.D
    let first: Bool; let err: String?
    let up: () -> Void; let del: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {   // 옛 .ciline{gap 6}
                Menu { ForEach(Oth.CI_KINDS, id: \.0) { k, n in Button(I18n.t(n)) { d.t = k } } } label: { box(I18n.t(Oth.ciKindName(d.t))) }
                if d.lab == "custom" {
                    // 옛 .cicus — 칸 안 오른쪽 끝에 ▾(.cicx 30×34 · 15px #9ed0f5)
                    TextField(I18n.t("직접 입력"), text: $d.cl).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme))
                        .padding(.leading, 8).padding(.trailing, 34).frame(maxWidth: .infinity, minHeight: 44).modifier(CiBoxMod())
                        .overlay(alignment: .trailing) {
                            Button { d.lab = "" } label: { Text("▾").font(.bt(size: 15)).foregroundStyle(OldColor.of(0x9ED0F5, Store.shared.theme)).frame(width: 30, height: 34) }
                                .buttonStyle(.plain).padding(.trailing, 4) }   // ▾ 를 누르면 다시 목록에서 고른다
                } else {
                    Menu { ForEach(Oth.CI_LABS, id: \.0) { k, n in Button(I18n.t(n)) { d.lab = k } } } label: { box(labName) }
                }
            }
            // 옛 .ciinput{16px · padding 10 12 · min-height 44 · radius 10 · bg #0c1e30 · border #24486c}
            TextField(I18n.t(Ci.ph(d.t)), text: $d.v).font(.bt(size: 16)).keyboardType(Ci.kb(d.t))
                .textInputAutocapitalization(.never).autocorrectionDisabled().foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme))
                .padding(.horizontal, 12).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).modifier(CiBoxMod())
            if let err { Text(err).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0xE4756A, Store.shared.theme)).padding(.top, 5 - 8) }   // 옛 .ferr
            HStack(spacing: 8) {
                Spacer()
                // 옛 .ciline — [위로 이동](.minib) 또는 「대표」 · [삭제](.minib.red)
                if first { OChip(s: I18n.t("대표"), kind: "good") } else { Button(I18n.t("위로 이동"), action: up).buttonStyle(MiniStyle()) }
                Button(I18n.t("삭제"), action: del).buttonStyle(MiniStyle(red: true))
            }
        }
    }
    private var labName: String { I18n.t(Oth.CI_LABS.first { $0.0 == d.lab }?.1 ?? "선택 안 함") }
    private func box(_ s: String) -> some View {
        // 옛 .cisel{15px · min-height 44 · radius 10 · padding 0 8 · bg #0c1e30 · color #dfe8f2 · border #24486c}
        Text(s + " ▾").font(.bt(size: 15)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme)).lineLimit(1)
            .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).modifier(CiBoxMod())
    }
}

private struct CiBoxMod: ViewModifier {
    func body(content: Content) -> some View {
        let lk = Store.shared.theme
        content.background(RoundedRectangle(cornerRadius: 10).fill(OldColor.of(0x0C1E30, lk)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(OldColor.of(0x24486C, lk), lineWidth: 1))
    }
}
