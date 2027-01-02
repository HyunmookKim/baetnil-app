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
    var edit = false
    var set: (J) -> Void = { _ in }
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
        let look = Store.shared.theme
        return VStack(alignment: .leading, spacing: 9) {
            // 옛 mLastRow — 한 칸: 「마지막」 [날짜] · .mrv2(12px var(--tm) · 왼쪽 10) 「가동시간 n시간」 · .st(12.5 · 500, 지남 600)
            MrRowV(label: I18n.t("마지막"), look: look) {
                if edit { RecDate(value: o.s("lastDate") ?? "") { v in set(o.with(["lastDate": v, "seed": false])) } }   // 옛 mrField — 고치면 초안 표시가 사라진다
                else { Text((o.s("lastDate") ?? "").isEmpty ? "—" : o.s("lastDate")!).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, look)) }
                if let u = used { Text(I18n.t("가동시간") + " " + numU(u, I18n.t("시간"))).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, look)).lineLimit(1).padding(.leading, 10) }
                Text(s.text).font(.bt(size: 12.5, weight: s.k == "late" ? .semibold : .medium)).kerning(0.01 * 12.5).lineLimit(1)
                    .foregroundStyle(s.k == "late" ? sem.red : s.k == "soon" ? sem.amber : OldColor.of(0x6B8298, look))
                Spacer(minLength: 0)
            } under: { EmptyView() }
            if !next.isEmpty {
                // 옛 「다음」 은 제 .mrrow 한 줄(칸 바탕 · .mrlbl 58) · b.mrv(450)
                MrRowV(label: I18n.t("다음"), look: Store.shared.theme) {
                    Text(next.joined(separator: " · ")).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading)
                } under: { EmptyView() }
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
        if !h.isEmpty { Text(I18n.t("이력") + ": " + h.joined(separator: " · ")).font(.bt(size: 11)).foregroundStyle(OldColor.of(0x8AA0B4, Store.shared.theme)).padding(.vertical, 4).padding(.horizontal, 15) }   // #mrPanel.full .mhist{padding:0 15px} · 옛 .mhist{11px · var(--tm) · 위아래 4}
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

// ★ 옛 앱 mCycleRow — .mrrow 「주기」(?) 한 줄: [숫자 56] [일·주·개월] · 「엔진」 [숫자 64] 「시간」, 밑 .mrm(74 들여씀 · #7b8794) 안내
//   보기 전용이면 b.mrv 「12개월 · 엔진 100시간」 (둘 다 없으면 —)
struct CycleRow: View {
    let o: J; let edit: Bool; var err: String? = nil
    let set: (String, Any) -> Void
    var body: some View {
        let look = Store.shared.theme
        let th = OldColor.of(0xF1F7FC, look), tm = OldColor.of(0x8AA0B4, look)
        let hasM = Logic.mHasMonths(o)
        let per = Logic.pf(o, "hrs") ?? 0
        let unit = (o.s("unit") ?? "").isEmpty ? "m" : o.s("unit")!
        let uName: String = unit == "d" ? "일" : unit == "w" ? "주" : "개월"
        let mTxt: String = hasM ? numU(Double(Logic.pi(o, "months") ?? 0), I18n.t(uName)) : ""
        let hTxt: String = per > 0 ? I18n.tsub("엔진 {n}시간", ["n": Logic.n1(per)]) : ""
        let lockTxt: String = [mTxt, hTxt].filter { !$0.isEmpty }.joined(separator: " · ")
        let hint: String = per > 0 && !hasM ? "" : per > 0 ? I18n.t("달력과 엔진 시간 중 먼저 돌아오는 기한을 알려 드립니다.")
            : I18n.t("엔진 시간 기준으로 하는 작업이면 「엔진」 칸에 시간을 입력하세요. 비워 두면 달력으로만 계산합니다.")
        MrRowV(label: I18n.t("주기"), help: "cycle", look: look) {
            if !edit {
                Text(lockTxt.isEmpty ? "—" : lockTxt).font(.bt(size: 15)).foregroundStyle(th).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                FlowWrap(sp: 10) {
                    HStack(spacing: 6) {
                        TextField("", text: Binding(get: { hasM ? String(Logic.pi(o, "months") ?? 0) : "" }, set: { v in
                            set("months", v.isEmpty ? "" as Any : (Int64(v).map { $0 > 0 ? $0 as Any : "" as Any } ?? "" as Any))
                        })).keyboardType(.numberPad).frame(width: 56)
                        Menu {
                            ForEach([("d", "일"), ("w", "주"), ("m", "개월")], id: \.0) { k, n in Button(I18n.t(n)) { set("unit", k) } }
                        } label: {
                            HStack(spacing: 4) {
                                Text(I18n.t(uName)).font(.bt(size: 16)).foregroundStyle(th)
                                Image(systemName: "chevron.down").font(.bt(size: 11, weight: .semibold)).foregroundStyle(OldColor.of(0x6E8497, look))
                            }.frame(minHeight: 44)
                        }
                    }
                    HStack(spacing: 6) {
                        Text(I18n.t("엔진")).font(.bt(size: 12)).foregroundStyle(tm)
                        TextField("", text: Binding(get: { Logic.pf(o, "hrs").map { Logic.n1($0) } ?? "" }, set: { v in
                            set("hrs", v.isEmpty ? "" as Any : (Double(v).map { $0 > 0 ? $0 as Any : "" as Any } ?? "" as Any))
                        })).keyboardType(.decimalPad).frame(width: 64)
                        Text(I18n.t("시간")).font(.bt(size: 12)).foregroundStyle(tm)
                    }
                }
                .font(.bt(size: 16)).foregroundStyle(th).frame(maxWidth: .infinity, alignment: .leading)
            }
        } under: {
            if let err { Text(err).font(.bt(size: 12)).foregroundStyle(OldColor.of(0xE4756A, look)).padding(.leading, 15) }
            else if edit && !hint.isEmpty {
                Text(hint).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, look)).padding(.leading, 74).padding(.bottom, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .listRowBackground(Color.clear).listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 4.5, leading: 0, bottom: 4.5, trailing: 0))
    }
}

// ★ 옛 앱 mSoonRow — 달력 주기가 있을 때만: 「임박」 [숫자 70] .mrv2 「일 전부터」, 보기 전용이면 b.mrv 「30일 전부터」(한국어는 붙여 쓴다)
struct SoonRow: View {
    let o: J; let edit: Bool
    let set: (Any) -> Void
    @State private var txt = ""
    var body: some View {
        let look = Store.shared.theme
        let raw = Logic.pi(o, "soonDays") ?? 0
        let n = raw > 0 ? min(365, raw) : 30          // 옛 mSoonDays — 없으면 MAINT_SOON 30
        let sp = I18n.lang() == "ko" ? "" : " "
        if Logic.mHasMonths(o) {
            MrRowV(label: I18n.t("임박"), look: look) {
                if edit {
                    HStack(spacing: 6) {
                        TextField("", text: $txt).keyboardType(.numberPad).font(.bt(size: 16)).foregroundStyle(OldColor.of(0xF1F7FC, look))
                            .frame(width: 70, alignment: .leading).frame(minHeight: 44)
                            .onChange(of: txt) { v in if let x = Int(v) { set(Int64(x)) } else if v.isEmpty { set(Int64(0)) } }
                        Text(I18n.t("일 전부터")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8AA0B4, look))
                    }
                } else {
                    Text(String(n) + sp + I18n.t("일 전부터")).font(.bt(size: 15)).foregroundStyle(OldColor.of(0xF1F7FC, look))
                }
                Spacer(minLength: 0)
            } under: { EmptyView() }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4.5, leading: 0, bottom: 4.5, trailing: 0))
            .onAppear { txt = String(n) }
        }
    }
}
