import UIKit
import SwiftUI

// ★ 옛 앱 ask · tell · snack 를 그대로 — 화면 어디서든(화면이 없는 Trk 같은 곳에서도) 부른다. 안드로이드 Say.kt 와 같다.
//   · tell(글)            — 화면 아래 잠깐 알림 (옛 4.101). 3초, 글이 40자 넘으면 5초.
//   · tell(글, big: true) — 한가운데 창, 단추 「확인」 하나 (앱 밖에서 뭔가 해야 다음이 되는 것)
//   · ask(글, ok)         — 한가운데 창, 단추 「닫기」(no) · ok.
//   창은 옛 앱처럼 하나씩 차례로 뜬다(tellShow 줄). 기록 창(시트) 위에서도 보이게 맨 위 화면에 띄운다.
@MainActor
enum Say {
    private struct Job { let msg: String; let ok: String; let no: String?; let warn: Bool; let done: (Bool) -> Void
        var title: String? = nil; var ph: String? = nil; var got: ((String?) -> Void)? = nil
        var btns: [Btn]? = nil }
    // 옛 tellShow({title, btns}) — 단추 여럿 중 하나. 닫으면 nil (안드로이드 Say.choose)
    // ok = 옛 kind:'ok' (먼저 누를 단추) · choose 의 msg = 옛 tellShow 의 msg (제목 밑 글)
    struct Btn { let name: String; let v: String?; var warn: Bool = false; var ok: Bool = false }
    private static var q: [Job] = []
    private static var showing = false

    static func tell(_ msg: String, big: Bool = false, kind: String = "") {
        if !big { snack(msg, kind); return }
        q.append(Job(msg: msg, ok: I18n.t("확인"), no: nil, warn: false, done: { _ in })); next()
    }
    static func ask(_ msg: String, ok: String = I18n.t("확인"), no: String = I18n.t("닫기"), warn: Bool = false) async -> Bool {
        await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            q.append(Job(msg: msg, ok: ok, no: no, warn: warn, done: { c.resume(returning: $0) })); next()
        }
    }

    // 옛 앱 form([{label, ph}]) 한 칸짜리 — 정해진 글자를 그대로 적게 하는 확인 (배 삭제 · 계정 삭제). 닫으면 nil
    static func askText(_ title: String, _ msg: String, ph: String, ok: String, warn: Bool = true) async -> String? {
        await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
            q.append(Job(msg: msg, ok: ok, no: I18n.t("취소"), warn: warn, done: { _ in }, title: title, ph: ph, got: { c.resume(returning: $0) })); next()
        }
    }

    static func choose(_ title: String, _ btns: [Btn], msg: String = "") async -> String? {
        await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
            q.append(Job(msg: msg, ok: "", no: nil, warn: false, done: { _ in }, title: title, got: { c.resume(returning: $0) }, btns: btns)); next()
        }
    }

    private static func top() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let win = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var v = win?.rootViewController
        while let p = v?.presentedViewController, !p.isBeingDismissed { v = p }
        return v
    }
    private static func next() {
        guard !showing, let j = q.first else { return }
        guard let vc = top() else {
            // 화면이 아직 없다(앱을 막 켰을 때) — 잠시 뒤 다시
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { MainActor.assumeIsolated { next() } }
            return
        }
        showing = true
        // ★ 옛 #tellOv .tellbox — 시스템 알림창 대신 옛 상자를 맨 위 화면에 덮어 띄운다 (안드로이드 Say.kt TellBox 와 같다)
        let box = TellBoxView(title: j.title ?? "", msg: j.msg, ph: j.ph, btns: j.btns, ok: j.ok, no: j.no, warn: j.warn) { v, txt in
            vc.presentedViewController?.dismiss(animated: true)
            q.removeFirst(); showing = false
            if j.btns != nil { j.got?(v) } else { let yes = v != nil; j.done(yes); j.got?(yes ? txt : nil) }
            next()
        }
        let h = UIHostingController(rootView: box)
        h.modalPresentationStyle = .overFullScreen
        h.modalTransitionStyle = .crossDissolve
        h.view.backgroundColor = .clear
        vc.present(h, animated: true)
    }

    // ── 옛 앱 #snack — 화면 아래 70pt 위, 바탕 #132633 · 테두리는 종류대로
    private static var snackView: UIView?
    private static var snackSeq = 0
    // 옛 snack(글, {act:{name, fn}}) — 알림에 단추 하나 (되돌리기). 단추가 붙거나 글이 길면 5초
    static func snack(_ msg: String, _ kind: String = "", act: (String, @MainActor () -> Void)? = nil) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let win = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow }) ?? scenes.first?.windows.first else { return }
        snackView?.removeFromSuperview()
        snackSeq += 1; let me = snackSeq
        let look = UserDefaults.standard.string(forKey: "bt_theme") ?? "sunset"
        let box = UIView()
        box.backgroundColor = UIColor(OldColor.of(0x132633, 0.96, look))
        box.layer.cornerRadius = 14
        box.layer.borderWidth = 1
        box.layer.borderColor = UIColor(kind == "bad" ? OldColor.of(0xE4756A, 0.5, look) : kind == "good" ? OldColor.of(0x5FB894, 0.45, look) : OldColor.of(0x1B2E3E, look)).cgColor
        let l = UILabel()
        l.text = msg; l.numberOfLines = 0
        l.font = .systemFont(ofSize: 16, weight: .medium)
        l.textColor = UIColor(kind == "bad" ? OldColor.of(0xF0B9B2, look) : OldColor.of(0xD6E2EC, look))
        l.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(l)
        var btn: UIButton? = nil
        if let act {
            let b = UIButton(type: .system)
            b.setTitle(act.0, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 15, weight: .bold)
            b.setTitleColor(UIColor(OldColor.of(0x7FD1AC, look)), for: .normal)
            b.addAction(UIAction { _ in MainActor.assumeIsolated { snackView?.removeFromSuperview(); snackView = nil; act.1() } }, for: .touchUpInside)
            b.translatesAutoresizingMaskIntoConstraints = false
            b.setContentHuggingPriority(.required, for: .horizontal)
            box.addSubview(b); btn = b
        }
        box.translatesAutoresizingMaskIntoConstraints = false
        win.addSubview(box)
        NSLayoutConstraint.activate([
            l.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 16),
            l.trailingAnchor.constraint(equalTo: btn?.leadingAnchor ?? box.trailingAnchor, constant: btn == nil ? -16 : -10),
            l.topAnchor.constraint(equalTo: box.topAnchor, constant: 12), l.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -12),
            box.centerXAnchor.constraint(equalTo: win.centerXAnchor),
            box.widthAnchor.constraint(lessThanOrEqualToConstant: 520),
            box.leadingAnchor.constraint(greaterThanOrEqualTo: win.leadingAnchor, constant: 14),
            box.bottomAnchor.constraint(equalTo: win.safeAreaLayoutGuide.bottomAnchor, constant: -70),
        ])
        if let b = btn {
            NSLayoutConstraint.activate([b.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12), b.centerYAnchor.constraint(equalTo: box.centerYAnchor)])
        }
        snackView = box
        DispatchQueue.main.asyncAfter(deadline: .now() + (act != nil || msg.count > 40 ? 5 : 3)) {
            MainActor.assumeIsolated { if snackSeq == me { snackView?.removeFromSuperview(); snackView = nil } }
        }
    }
}


// ★ 옛 #tellOv(바탕 rgba(3,10,17,.72)) .tellbox — 바탕 --sf · 테두리 --bd · 모서리 16 · 안쪽 20 18 14 · 너비 340 까지.
//   .telltit(--th 16 800) · .tellmsg(--tx 14.5 · 줄 1.6) · .tellinp(--sf2 · --bd · 모서리 10 · 15 · 높이 44 · 위 12)
//   .tellbtns(오른쪽 · 사이 8 · 위 16) · 단추 알약 42(.col 46 · 너비 다) — 기본 --sf2/--bd/#C4C8CD · .ok --ac/--acd · .warn 바탕 없음 #5A3030/#E08A8A
//   done(v, 글): 고르기는 그 단추 값(닫으면 nil), 묻기는 확인이면 "1"
struct TellBoxView: View {
    let title: String; let msg: String; let ph: String?; let btns: [Say.Btn]?; let ok: String; let no: String?; let warn: Bool
    let done: (String?, String) -> Void
    // 옛 askText(글 칸 하나 작은 창) — 처음 글 · 확인 전 검사(틀리면 칸 밑 빨간 글, 창은 그대로)
    var initial: String = ""
    var check: ((String) -> String?)? = nil
    @State private var txt = ""
    @State private var err = ""
    @FocusState private var focus: Bool
    private struct Pal { let sf, sf2, bd, th, tx, ac, acd: Color }
    private var pal: Pal {
        switch UserDefaults.standard.string(forKey: "bt_theme") ?? "sunset" {
        case "light": return Pal(sf: Color(hex: 0xEBEFF4), sf2: Color(hex: 0xDDF3FF), bd: Color(hex: 0xDAF0FF), th: Color(hex: 0x010305), tx: Color(hex: 0x040E17), ac: Color(hex: 0x002347), acd: Color(hex: 0xEDF1F6))
        case "black": return Pal(sf: Color(hex: 0x040505), sf2: Color(hex: 0x090B0C), bd: Color(hex: 0x101214), th: Color(hex: 0xF5F6F7), tx: Color(hex: 0xDFE0E1), ac: Color(hex: 0xBCC1C5), acd: Color(hex: 0x010101))
        default: return Pal(sf: Color(hex: 0x0E1D2B), sf2: Color(hex: 0x132633), bd: Color(hex: 0x1B2E3E), th: Color(hex: 0xF1F7FC), tx: Color(hex: 0xD6E2EC), ac: Color(hex: 0x9CC6E8), acd: Color(hex: 0x08131F))
        }
    }
    private func btn(_ name: String, _ kind: String, col: Bool, _ f: @escaping () -> Void) -> some View {
        let p = pal; let look = UserDefaults.standard.string(forKey: "bt_theme") ?? "sunset"
        let bg: Color = kind == "ok" ? p.ac : kind == "warn" ? .clear : p.sf2
        let bd: Color = kind == "ok" ? p.ac : kind == "warn" ? OldColor.of(0x5A3030, look) : p.bd
        let fg: Color = kind == "ok" ? p.acd : kind == "warn" ? OldColor.of(0xE08A8A, look) : OldColor.of(0xC4C8CD, look)
        return Button(action: f) {
            Text(name).font(.bt(size: 14, weight: .bold)).foregroundStyle(fg).lineLimit(2)
                .padding(.horizontal, 17).padding(.vertical, 10)
                .frame(maxWidth: col ? .infinity : nil, minHeight: col ? 46 : 42)
                .background(Capsule().fill(bg)).overlay(Capsule().strokeBorder(bd, lineWidth: 1))
        }.buttonStyle(.plain)
    }
    var body: some View {
        let p = pal
        ZStack {
            Color(red: 3/255, green: 10/255, blue: 17/255).opacity(0.72).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                if !title.isEmpty { Text(title).font(.bt(size: 16, weight: .heavy)).foregroundStyle(p.th).padding(.bottom, 8) }
                if !msg.isEmpty {
                    ScrollView { Text(msg).font(.bt(size: 14.5)).foregroundStyle(p.tx).lineSpacing(6).frame(maxWidth: .infinity, alignment: .leading) }
                        .frame(maxHeight: UIScreen.main.bounds.height * 0.46).fixedSize(horizontal: false, vertical: true)
                }
                if let ph {
                    TextField(ph, text: $txt).font(.bt(size: 15)).foregroundStyle(p.tx).focused($focus)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .padding(.horizontal, 12).padding(.vertical, 10).frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 10).fill(p.sf2))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.bd, lineWidth: 1))
                        .padding(.top, 12)
                        .onChange(of: txt) { _ in err = "" }
                    if !err.isEmpty { Text(err).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0xE4756A, UserDefaults.standard.string(forKey: "bt_theme") ?? "sunset")).padding(.top, 5) }
                }
                if let bs = btns {
                    VStack(spacing: 8) {
                        ForEach(Array(bs.enumerated()), id: \.offset) { _, b in
                            btn(b.name, b.ok ? "ok" : b.warn ? "warn" : "", col: true) { done(b.v, "") }
                        }
                    }.padding(.top, 16)
                } else {
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        if let no { btn(no, "", col: false) { done(nil, txt) } }
                        btn(ok, warn ? "warn" : "ok", col: false) {
                            if let check, let e = check(txt) { err = e; return }
                            done("1", txt)
                        }
                    }.padding(.top, 16)
                }
            }
            .padding(.top, 20).padding(.horizontal, 18).padding(.bottom, 14)
            .frame(maxWidth: 340)
            .background(RoundedRectangle(cornerRadius: 16).fill(p.sf))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(p.bd, lineWidth: 1))
            .padding(22)
        }
        .onAppear { if ph != nil { txt = initial; focus = true } }
    }
}

// ★ 옛 #tellOv 를 시트로 띄울 때 — 시트 바탕을 비워 옛 어두운 덮개(rgba(3,10,17,.72))와 상자만 보이게. 바깥을 끌어 닫지 않는다 (옛 상자도 바깥 눌러 안 닫힘)
struct ClearSheet: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.4, *) { content.presentationBackground(.clear).interactiveDismissDisabled() }
        else { content.background(ClearHost()).interactiveDismissDisabled() }
    }
}
private struct ClearHost: UIViewRepresentable {
    final class V: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            DispatchQueue.main.async { [weak self] in self?.superview?.superview?.backgroundColor = .clear }
        }
    }
    func makeUIView(context: Context) -> UIView { V() }
    func updateUIView(_ v: UIView, context: Context) {}
}
