import SwiftUI

// ── 문서 기록 — 안드로이드 VdocUi.kt 와 같다 (옛 앱 mrDetail vdoc · DOC_CYCLE · docCycleHint · vdocDue · VDOC_BEFORE)
enum Vdoc {
    static let BEFORE = 90
    // ★ 나라마다 다른 주기 — 날짜는 앱이 채우지 않는다. 주기만 알려 준다 (지금은 일본만, 근거 있는 것만)
    static let CYCLE: [String: [String: String]] = ["ja": [
        "선박검사증서": "정기검사(定期検査)는 6년마다입니다. 그 사이에 중간검사(中間検査)를 한 번 받습니다. 정기검사는 만료 3개월 전, 중간검사는 6개월 전부터 받을 수 있고, 그 기간에 받으면 다음 검사일이 앞당겨지지 않습니다.",
        "조종면허": "소형선박조종면허증(小型船舶操縦免許証)은 5년마다 갱신합니다. 만료일 1년 전부터 갱신할 수 있습니다. 갱신 없이 만료되면 면허증이 실효되어 선장으로 탈 수 없습니다."]]
    @MainActor static func cycleHint(_ kind: String?) -> String {
        guard let kind else { return "" }
        return CYCLE[I18n.lang()]?[kind] ?? ""
    }
    // 옛 mrDetail vdoc — 만료일을 적었을 때만 「미리 알림」 (며칠 전부터 알릴지, 비우면 90일)
    static func fields(_ o: J) -> [F] {
        var l = [F(key: "title", label: "제목"),
                 F(key: "dkind", label: "종류", type: .select, opts: [("", "선택 안 함")] + ["선박검사증서","보험증권","조종면허","무선국 허가증","등록필증","안전장비 유효기간","기타"].map { ($0, $0) }),
                 F(key: "expiry", label: "만료일", type: .date)]
        if !(o.s("expiry") ?? "").isEmpty {
            l.append(F(key: "before", label: "미리 알림", type: .num, ph: String(BEFORE), unit: "일 전부터",
                       hint: "선박검사·보험처럼 발급에 시간이 걸리는 서류는 알림을 넉넉히 설정해 두세요.", int: true))
        }
        l.append(F(key: "note", label: "메모", type: .multi))
        return l
    }
    // 종류 밑 — 그 나라 주기 안내 · 만료일 밑 — 「{n}일 지남」 · 「{n}일 남음」
    @MainActor static func after(_ f: F, _ o: J, _ edit: Bool, _ set: @escaping (J) -> Void) -> AnyView {
        if f.key == "dkind" {
            let h = cycleHint(o.s("dkind"))
            return h.isEmpty ? AnyView(EmptyView()) : AnyView(Text(I18n.t(h)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, Store.shared.theme)).padding(.horizontal, 14).padding(.bottom, 8))   // 옛 .mrm · padding 0 14 8
        }
        return AnyView(EmptyView())
    }
    // 만료일 줄 끝(같은 줄) — 옛 b.mrv 15 · 450 · late #F05B52 · soon #E8B33C · 그 밖 #7b8794
    @MainActor static func due(_ o: J) -> AnyView? {
        guard let d = Logic.vdocDue(o) else { return nil }
        let c = OldColor.of(d.k == "late" ? 0xF05B52 : d.k == "soon" ? 0xE8B33C : 0x7B8794, Store.shared.theme)
        let s = d.k == "late" ? I18n.tsub("{n}일 지남", ["n": -d.days]) : I18n.tsub("{n}일 남음", ["n": d.days])
        return AnyView(Text(s).font(.bt(size: 15)).foregroundStyle(c))
    }
}
