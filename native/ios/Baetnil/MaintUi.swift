import SwiftUI

// ★ 정기점검 · 엔진 가동 창의 계산 줄 — 안드로이드 MaintUi.kt 와 같다.

// 옛 앱 numU — 영어·러시아어는 띄우고, 한국어·일본어는 붙인다
private func numU(_ n: Double, _ u: String) -> String {
    let l = I18n.lang()
    return Logic.n1(n) + (l == "ru" || l == "en" ? " " : "") + u
}

// ★ 옛 앱 mLastRow — 「마지막」 날짜 밑: 그 뒤 가동시간(앱이 기록에서 센다) · 상태, 「다음」 줄
struct MaintLast: View {
    let o: J
    @ObservedObject private var hub = VRHub.shared
    var body: some View {
        let vr = hub.vr
        let sem = Sem.cur
        let s = Logic.mStatus(o, vr)
        let hrsOn = (Logic.pf(o, "hrs") ?? 0) > 0
        let used = hrsOn ? Logic.mHoursUsed(o, vr) : nil
        let left = Logic.mHourLeft(o, vr)
        var next: [String] = []
        if let nd = s.next { next.append(Self.ymd(nd)) }
        if hrsOn, let l = left {
            next.append(l < 0 ? I18n.tsub("{n}시간 지남", ["n": Logic.n1(-l)]) : I18n.tsub("{n}시간 남음", ["n": Logic.n1(l)]))
        }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                // 옛 mLastRow — .mrv2(12px var(--tm)) 「가동시간 n시간」 · .st(12.5 · 500, 지남 600) ok/none var(--td) · soon var(--yel) · late var(--red)
                let look = Store.shared.theme
                if let u = used { Text(I18n.t("가동시간") + " " + numU(u, I18n.t("시간"))).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, look)) }
                Spacer()
                Text(s.text).font(.bt(size: 12.5, weight: s.k == "late" ? .semibold : .medium)).kerning(0.01 * 12.5).lineLimit(1)
                    .foregroundStyle(s.k == "late" ? sem.red : s.k == "soon" ? sem.amber : OldColor.of(0x6B8298, look))
            }
            if !next.isEmpty {
                HStack {
                    // 옛 .mrlbl 「다음」 · b.mrv(450)
                    Text(I18n.t("다음")).font(.bt(size: 10.5, weight: .semibold)).kerning(0.12 * 10.5).foregroundStyle(OldColor.of(0x8398AC, Store.shared.theme)).frame(width: 80, alignment: .leading)
                    Text(next.joined(separator: " · ")).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
    static func ymd(_ d: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: d) }
}

// ★ 옛 앱 정기점검 창 아래 — 이력 (그때 날짜들)
struct MaintFoot: View {
    let o: J
    var body: some View {
        let h = o.arr("history").compactMap { ($0 as? [String: Any]).map { J(o: $0) }?.s("date") }
        if !h.isEmpty { Text(I18n.t("이력") + ": " + h.joined(separator: " · ")).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme)).padding(.vertical, 4) }   // 옛 .mhist{11px · var(--tm) · 위아래 4}
    }
}

// ★ 옛 앱 runOnBox — 엔진이 돌고 있을 때 창 맨 위. 「지금 껐습니다」 는 class edt 라 보기 전용이면 감춰진다 (옛 body.locked .edt) — 예전 설명: (누르면 편집 중으로 바꿀지 묻는다)
struct RunOnBox: View {
    let o: J
    let set: (J) -> Void
    @ObservedObject private var store = Store.shared
    @State private var now = Logic.nowMs()
    private let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    var body: some View {
        if Logic.runOn(o) {
            let look = store.theme
            let min = Logic.runMins(o, now)
            let long = min != nil && min! > Double(Kinds.RUN_MAXH * 60)
            VStack(spacing: 6) {
                // 옛 .runon — .runlab(12 · 700 · .06em · #5FB894) · .runbig(34 · 800 · var(--th)) · .runsub(12 · var(--tm)) · .runwarn(12 · var(--yel) · 위 8)
                Text(I18n.t("엔진 가동 중")).font(.bt(size: 12, weight: .bold)).kerning(0.06 * 12).foregroundStyle(OldColor.of(0x5FB894, look))
                Text(min.map { m in let s = Logic.durText(m / 60); return s.isEmpty ? I18n.t("0분") : s } ?? "—")
                    .font(.bt(size: 34, weight: .heavy)).monospacedDigit().foregroundStyle(OldColor.of(0xF1F7FC, look)).padding(.top, 0).padding(.bottom, 2 - 6)
                Text(I18n.tsub("{d} {t}부터", ["d": o.s("date") ?? "", "t": Logic.hm(o.s("time") ?? "")])).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, look))
                if long {
                    Text(I18n.tsub("{h}시간이 넘었습니다. 엔진 끄는 것을 잊으셨다면 시각을 수정해 주세요.", ["h": Kinds.RUN_MAXH]))
                        .font(.bt(size: 12)).lineSpacing(2).foregroundStyle(OldColor.of(0xD9AE63, look)).multilineTextAlignment(.center).padding(.top, 8 - 6)
                }
                if !store.locked { Button {
                    let start = o, done = set
                    Task { @MainActor in
                        if !(await needEdit("엔진 가동을 마칩니다.")) { return }
                        // 옛 앱 runStop — 끈 시각을 찍고 가동시간을 셈해 넣고 바로 저장한다
                        let x = Kinds.runSync(start.with(["endDate": today(), "endTime": nowHM(), "on": false]))
                        Store.shared.put("runs", x); done(x)
                        if let m = Logic.runMins(x) { Say.tell(I18n.tsub("엔진을 껐습니다. 가동 시간 {v}", ["v": Logic.durText(m / 60)]), kind: "good") }
                    }
                } label: { Text(I18n.t("지금 껐습니다")).font(.bt(size: 17, weight: .bold)).frame(maxWidth: .infinity, minHeight: 56 - 18) }.buttonStyle(.ok).padding(.top, 12 - 6) }   // 옛 .runstop 17 · 700 · 높이 56 (단추 위아래 9씩)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 14).padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: 15).fill(OldColor.of(0x0E1D2B, look)))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(OldColor.of(0x2F6B4E, look), lineWidth: 1))
            .padding(.vertical, 12 - 8)
            .onReceive(timer) { _ in now = Logic.nowMs() }
        }
    }
}
