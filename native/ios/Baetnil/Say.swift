import UIKit

// ★ 옛 앱 ask · tell · snack 를 그대로 — 화면 어디서든(화면이 없는 Trk 같은 곳에서도) 부른다. 안드로이드 Say.kt 와 같다.
//   · tell(글)            — 화면 아래 잠깐 알림 (옛 4.101). 3초, 글이 40자 넘으면 5초.
//   · tell(글, big: true) — 한가운데 창, 단추 「확인」 하나 (앱 밖에서 뭔가 해야 다음이 되는 것)
//   · ask(글, ok)         — 한가운데 창, 단추 「닫기」(no) · ok.
//   창은 옛 앱처럼 하나씩 차례로 뜬다(tellShow 줄). 기록 창(시트) 위에서도 보이게 맨 위 화면에 띄운다.
@MainActor
enum Say {
    private struct Job { let msg: String; let ok: String; let no: String?; let warn: Bool; let done: (Bool) -> Void
        var title: String? = nil; var ph: String? = nil; var got: ((String?) -> Void)? = nil }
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
        let a = UIAlertController(title: j.title, message: j.msg, preferredStyle: .alert)
        if let ph = j.ph { a.addTextField { tf in tf.placeholder = ph; tf.font = .systemFont(ofSize: 17); tf.autocorrectionType = .no; tf.autocapitalizationType = .none } }
        func fin(_ v: Bool) {
            let txt = a.textFields?.first?.text ?? ""
            q.removeFirst(); showing = false; j.done(v); j.got?(v ? txt : nil); next()
        }
        if let n = j.no { a.addAction(UIAlertAction(title: n, style: .cancel) { _ in MainActor.assumeIsolated { fin(false) } }) }
        a.addAction(UIAlertAction(title: j.ok, style: j.warn ? .destructive : .default) { _ in MainActor.assumeIsolated { fin(true) } })
        vc.present(a, animated: true)
    }

    // ── 옛 앱 #snack — 화면 아래 70pt 위, 바탕 #132633 · 테두리는 종류대로
    private static var snackView: UIView?
    private static var snackSeq = 0
    static func snack(_ msg: String, _ kind: String = "") {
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
        box.translatesAutoresizingMaskIntoConstraints = false
        win.addSubview(box)
        NSLayoutConstraint.activate([
            l.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 16), l.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -16),
            l.topAnchor.constraint(equalTo: box.topAnchor, constant: 12), l.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -12),
            box.centerXAnchor.constraint(equalTo: win.centerXAnchor),
            box.widthAnchor.constraint(lessThanOrEqualToConstant: 520),
            box.leadingAnchor.constraint(greaterThanOrEqualTo: win.leadingAnchor, constant: 14),
            box.bottomAnchor.constraint(equalTo: win.safeAreaLayoutGuide.bottomAnchor, constant: -70),
        ])
        snackView = box
        DispatchQueue.main.asyncAfter(deadline: .now() + (msg.count > 40 ? 5 : 3)) {
            MainActor.assumeIsolated { if snackSeq == me { snackView?.removeFromSuperview(); snackView = nil } }
        }
    }
}
