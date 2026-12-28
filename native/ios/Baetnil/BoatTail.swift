import SwiftUI

// 옛 앱 openBoat('info') 맨 아래 — 기록 수 줄 · [+ 배 등록하기] [참여 코드로 신청] · 여러 척 안내
struct BoatTail: View {
    let boatId: String
    var onNew: () -> Void
    var onJoin: () -> Void
    @StateObject private var items = RecList()
    @StateObject private var maint = RecList()
    @StateObject private var repair = RecList()
    @StateObject private var voyage = RecList()
    @StateObject private var fuel = RecList()

    private func watch() {
        items.watch(boatId, "items"); maint.watch(boatId, "maint"); repair.watch(boatId, "repair")
        voyage.watch(boatId, "voyage"); fuel.watch(boatId, "fuel")
    }

    // 옛 maintRows — 장비 · 정비 기록(mlog)은 빼고 센다
    private var line: String {
        let mN = maint.rows.filter(Kinds.maint.match).count
        let a = I18n.t("물품") + " \(items.rows.count) · " + I18n.t("정기점검") + " \(mN)"
        let b = " · " + I18n.t("수리") + " \(repair.rows.count) · " + I18n.t("항해") + " \(voyage.rows.count)"
        return a + b + " · " + I18n.t("주유") + " \(fuel.rows.count)"
    }

    var body: some View {
        // 옛 openBoat('info') 끝 — .mrrow 「기록」 .mrm · 가운데 [+ 배 등록하기][참여 코드로 신청](.mrbtn.big, 사이 8 · padding 14 12) · .mrnone
        let lk = Store.shared.theme
        VStack(alignment: .leading, spacing: 0) {
            MrRowV(label: I18n.t("기록"), look: lk) {
                Text(line).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, lk)).frame(maxWidth: .infinity, alignment: .leading)
            } under: { EmptyView() }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button("+ " + I18n.t("배 등록하기"), action: onNew).buttonStyle(MiniStyle(big: true))
                Button(I18n.t("참여 코드로 신청"), action: onJoin).buttonStyle(MiniStyle(big: true))
                Spacer(minLength: 0)
            }.padding(.vertical, 14)
            Text(Rich.safe(I18n.t("배는 여러 척 등록할 수 있습니다. 등록한 배를 전환하려면 위의 <b>배 목록 ▾</b> 을 누르세요.")))
                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, lk))   // 옛 .mrnone 왼쪽
        }
        .onAppear { watch() }
    }
}

// 옛 boatField('type') — 선종이 바뀌면 그 선종에 없는 계통의 정기점검이 남을 수 있다. 지우지는 않고 알리기만 한다
@MainActor
enum BoatType {
    private static let GRPS: [String: [String]] = [
        "sail": ["엔진", "전기", "선체·수중", "리깅·세일", "안전장비"],
        "power": ["엔진", "전기", "선체·수중", "안전장비"],
        "fishing": ["엔진", "전기", "선체·수중", "어로장비", "안전장비"],
        "other": ["엔진", "전기", "선체·수중", "안전장비"]]
    // 옛 allGrps — 그 선종의 계통 차례, 그다음 기록에만 있는 계통(나온 차례), 맨 끝 「기타」
    static func allGrps(_ type: String?, _ rows: [J]) -> [String] {
        var s = GRPS[typeBase(type)] ?? GRPS["other"]!
        for r in rows { let g = r.s("grp") ?? ""; if !g.isEmpty && !s.contains(g) { s.append(g) } }
        if !s.contains("기타") { s.append("기타") }
        return s
    }
    static func changed(_ before: String?, _ after: String, _ maint: [J]) {
        if before == after { return }
        let grps = GRPS[after == "fishery" ? "fishing" : after] ?? GRPS["other"]!
        var extra: [String] = []
        for m in maint.filter(Kinds.maint.match) {
            if let g = m.s("grp"), !g.isEmpty, !grps.contains(g), !extra.contains(g) { extra.append(g) }
        }
        if extra.isEmpty { return }
        let a = I18n.t("선종을 바꾸셨습니다.") + "\n\n"
        let b = I18n.tsub("정기점검에 「{list}」 항목이 남아 있습니다.", ["list": extra.joined(separator: ", ")])
        Say.tell(a + b + "\n" + I18n.t("이 배에 없는 설비라면 정비 탭에서 삭제하시면 됩니다."), big: true)
    }
}
