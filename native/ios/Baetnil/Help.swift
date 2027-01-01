import SwiftUI

// ★ 옛 앱 도움말 (HELP · helpBtn · openHelp · closeHelp) 그대로 — 안드로이드 Help.kt 와 같다.
//   개념 설명은 화면에 늘 띄우면 방해가 되고, 아예 없으면 처음 쓰는 사람이 막힌다. 필요한 자리에 작은 물음표를 두고 누를 때만 펼친다.
//   ★★★ 4.102 — 화면이 스스로 말하게 고쳤으니 도움말은 **화면에 안 적히는 것**만 담는다.
//   본문은 옛 사전의 조각을 하나씩 번역해 잇는다 (옛 앱 t(…) + t(…) 그대로).
@MainActor enum Help {
    static let HELP: [String: (String, [String])] = [
        "maintVsRepair": ("정기점검과 수리목록", [
            "<b>정기점검</b>은 주기가 정해진 일입니다. 엔진오일 6개월, 아연 아노드 12개월처럼 때가 되면 해야 하는 작업을 등록해 두면 남은 기간을 알려 드립니다.<br><br>",
            "<b>수리목록</b>은 고장이 생겼을 때 기록합니다. 발견한 날부터 고칠 때까지의 상태(고장 → 진행 중 → 완료)를 관리합니다.<br><br>",
            "주기적으로 하는 일이면 정기점검, 갑자기 생긴 문제면 수리목록이라고 생각하시면 됩니다."]),
        "cycle": ("점검 주기", [
            "반복 주기를 정합니다. 단위는 <b>일 · 주 · 개월</b> 중에서 선택할 수 있습니다.<br><br>",
            "마지막 점검일을 입력하면 다음 예정일이 자동으로 계산되고, 목록에 남은 기간이 표시됩니다. ",
            "기한이 지나면 빨간색, 30일 이내면 노란색으로 나타납니다.<br><br>",
            "노란색이 되는 날은 항목마다 「임박」 칸에서 바꿀 수 있습니다.<br><br>",
            "<b>엔진 시간</b>: 엔진 가동 시간 기준으로 하는 작업이면 오른쪽 칸에 입력합니다. ",
            "<b>주기는 엔진마다 다릅니다.</b> 얀마·볼보펜타·베타·나니·선외기가 다 다르고, 같은 회사라도 기종마다 다릅니다. ",
            "<b>내 엔진 설명서의 정비 주기표</b>를 보고 그 숫자를 입력하세요. 앱이 임의로 숫자를 정하지 않습니다.<br><br>",
            "시간은 앱의 <b>엔진 가동 기록</b>과 항해일지의 가동시간을 합해서 계산합니다. 계기판 수치를 따로 입력할 필요가 없습니다."]),
        "pin": ("도면 핀", [
            "항목이 배의 어느 위치인지 도면에 표시해 둘 수 있습니다.<br><br>",
            "항목을 연 뒤 <b>핀 지정</b>을 누르고 도면에서 그 위치를 누르면 됩니다.",
            "등록한 뒤에는 <b>도면에서 보기</b>로 그 위치를 확대해서 볼 수 있습니다.<br><br>",
            "처음 정비하는 곳이나, 다른 사람에게 위치를 알려 줄 때 유용합니다."]),
        "seed": ("초안 표시", [
            "앱에 기본으로 들어 있는 항목입니다. 일반적인 정비 주기를 참고용으로 넣은 것이며, 실제 주기는 배마다 다릅니다.<br><br>",
            "설명서를 확인하고 주기와 내용을 배에 맞게 수정해 주세요. 한 번이라도 수정하면 초안 표시가 사라집니다."]),
        "model": ("제조사 · 모델 · 연식", [
            "배의 제조사와 모델, 건조 연도입니다. 예를 들어 <b>Beneteau · First 45f5 · 1991</b> 처럼 입력합니다.<br><br>",
            "나중에 정비 문제로 도움을 구할 때, 상대방이 배를 알아야 정확한 답을 받을 수 있습니다. ",
            "같은 모델을 사용하는 사람의 경험도 그만큼 잘 맞습니다.<br><br>",
            "모르면 비워 두어도 됩니다. 선체나 엔진룸의 명판, 선박검사증에서 확인할 수 있습니다."]),
        "status": ("수리 상태", [
            "<b>고장</b>은 발견했지만 아직 손대지 않은 상태입니다.<br>",
            "<b>진행 중</b>은 부품을 주문했거나 작업을 시작한 상태입니다.<br>",
            "<b>완료</b>로 바꾸면 완료일이 기록되고 목록 아래로 접힙니다.<br><br>",
            "고장난 곳을 사진과 함께 남겨 두면 나중에 같은 문제가 생겼을 때 참고가 됩니다."]),
    ]
    // 옛 BOAT_SPEC 의 help — 제원 도움말은 BOAT_SPEC 에서 가져온다 (spec_<칸>)
    static let SPEC_HELP: [String: String] = [
        "loa": "배의 전체 길이입니다. 계류 자리를 알아보거나 입출항 신고를 할 때 사용됩니다.",
        "draft": "수면 아래로 잠기는 깊이입니다. 수심이 얕은 곳을 지날 때 기준이 됩니다.",
        "airDraft": "수면부터 배의 가장 높은 곳까지의 높이입니다. 안테나를 포함한 실측값을 입력해 주세요. 교량 통과 판단에 사용됩니다.",
        "margin": "교량 아래를 지날 때 확보할 최소 여유 높이입니다. 여유가 이 값보다 작으면 통과 불가로 표시됩니다.",
        "fuelTank": "연료 탱크의 총 용량입니다. 잔량 추정의 기준이 됩니다.",
        "maxWind": "풍속이 이 값을 넘으면 출항하지 않기로 정한 기준값입니다. 날씨 화면에서 경고합니다.",
        "maxGust": "평균 바람은 괜찮아도 돌풍이 이 값을 넘으면 위험합니다. 보통 한계 풍속보다 조금 높게 잡습니다.",
        "maxWave": "파고가 이 값을 넘으면 출항하지 않기로 정한 기준값입니다.",
        "maxPeriod": "파고가 낮아도 주기가 짧으면 배가 심하게 흔들립니다. 이 값보다 짧으면 알려 드립니다.",
        "minVis": "시정이 이 거리보다 나쁘면 출항하지 않기로 정한 기준값입니다.",
        "maxCurrent": "좁은 수로를 지날 때 감당할 수 있는 조류 세기입니다.",
        "reef1": "이 풍속부터 메인세일을 1단 줄입니다. 핸드북이나 세일메이커 기준을 입력해 주세요.",
        "reef2": "이 풍속부터 메인세일을 2단으로 줄입니다.",
        "reef3": "이 풍속부터 메인세일을 3단으로 줄입니다. 없으면 비워 두세요.",
        "jibDown": "제노아를 접거나 작은 집으로 바꾸는 기준 풍속입니다.",
        "sailArea": "세일 주문이나 수리를 맡길 때 사용됩니다.",
        "mastH": "수면부터 마스트 끝까지입니다. 교량 통과 계산에 사용되는 공기흘수와 함께 입력해 두면 좋습니다.",
        "cruiseKt": "평소 다니는 속력입니다. 배 이력서에 실립니다.",
        "burnLph": "순항 속력에서 한 시간에 소모하는 연료입니다.",
        "planeKt": "선체가 물 위로 뜨기 시작하는 속력입니다. 이 아래에서는 연비가 나쁩니다.",
        "maxPax": "검사증서에 기재된 최대 승선 인원입니다. 출항 신고하실 때 사용하는 숫자입니다.",
        "fishDepth": "평소 조업하는 수심대입니다. 어군탐지와 채비 준비에 참고합니다.",
        "anchorRope": "묘박 가능한 수심을 추정합니다. 앵커줄은 보통 수심의 5~7배가 필요합니다.",
        "liveTank": "살림통 총 용량입니다.",
        "waterTank": "식수·생활용수 탱크의 총 용량입니다. 며칠간의 항해를 준비할 때 참고가 됩니다.",
        "engine": "제조사와 모델을 입력해 두면 부품을 찾을 때 편합니다.",
    ]

    /// 옛 openHelp 가 찾는 순서 — HELP → spec_ (BOAT_SPEC) → border_ (나라별 입항 안내)
    static func of(_ key: String, _ bold: Color) -> (String, AttributedString)? {
        if let h = HELP[key] { return (I18n.t(h.0), Rich.safe(h.1.map { I18n.t($0) }.joined(), bold)) }
        if key.hasPrefix("spec_") {
            let k = String(key.dropFirst(5))
            guard let h = SPEC_HELP[k], let lab = Oth.SPEC.first(where: { $0.0 == k })?.1 else { return nil }
            return (I18n.t(lab), Rich.safe(I18n.t(h), bold))
        }
        if key.hasPrefix("border_") { return border(String(key.dropFirst(7)), bold) }
        return nil
    }

    /// 옛 borderHelp — 본문에 굵은 「입항 가능한 항구 n곳」 과 회색(#7b8794) 근거 줄이 있어 따로 짠다
    static func border(_ cc: String, _ bold: Color) -> (String, AttributedString)? {
        guard let b = Berth.border(cc) else { return nil }
        let ports = (b["ports"] as? [Any])?.compactMap { $0 as? String } ?? []
        var a = AttributedString(I18n.t("다른 국가에서 배로 입국할 때는 지정된 항구로만 입항할 수 있습니다.") + "\n\n")
        var n = AttributedString(I18n.tsub("입항 가능한 항구 {n}곳", ["n": ports.count]))
        n.inlinePresentationIntent = .stronglyEmphasized; n.foregroundColor = bold
        a += n
        a += AttributedString("\n" + ports.joined(separator: " · ") + "\n\n")
        a += AttributedString(I18n.t("목록에 없는 항구로 입항하려면 미리 세관의 허가를 받아야 합니다.") + "\n\n")
        var g = AttributedString(I18n.t("근거") + " — " + Val.str(b["law"]) + "\n" + I18n.t("※ 법이 바뀔 수 있습니다. 출항 전에 반드시 다시 확인해 주세요."))
        g.foregroundColor = Color(hex: 0x7B8794)
        a += g
        return (I18n.t(Val.str(b["name"])), a)
    }
}

/// 옛 helpBtn — 이름 옆 작은 물음표 (18px 동그라미). 누르면 옛 #helpOv 상자: 머리(굵은 제목 · 닫기) + 본문
struct HelpBtn: View {
    let key: String
    @State private var open = false
    var body: some View {
        Button { open = true } label: {
            // 옛 .helpb(마지막) — 30×30 · 14px · 바탕 #1B2733 · 테두리 #3A4B5C · 글 #8FA3B5
            let lk = Store.shared.theme
            Text("?").font(.bt(size: 14)).foregroundStyle(OldColor.of(0x8FA3B5, lk))
                .frame(width: 30, height: 30).background(Circle().fill(OldColor.of(0x1B2733, lk))).overlay(Circle().stroke(OldColor.of(0x3A4B5C, lk), lineWidth: 1))
        }
        .buttonStyle(.borderless).padding(.leading, 5)
        .accessibilityLabel(I18n.t("도움말"))
        // ★ 옛 #helpOv 는 마지막 판에서 창이 아니라 「화면」 이다 (SCREEN_IDS)
        .fullScreenCover(isPresented: $open) { HelpBox(key: key) { open = false }.modifier(LookRoot(theme: Store.shared.theme, size: Store.shared.size)) }
    }
}

private struct HelpBox: View {
    let key: String; let close: () -> Void
    var body: some View {
        let lk = Store.shared.theme
        let h = Help.of(key, OldColor.of(0xDFE6EE, lk))      // 옛 .helpbd b #DFE6EE
        // 옛 .helpbox(화면 여백 14 20) — .helphd.pinbar(안 14 14 10 · 사이 8 · 아래 선 없음) b 15px · [닫기](.tab)
        //   · .helpbd(안 14 · 13px · 줄 1.85 · #C6D3DF)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(h?.0 ?? "").font(.bt(size: 15, weight: .bold)).foregroundStyle(OldColor.of(0xD6E2EC, lk)).frame(maxWidth: .infinity, alignment: .leading)
                    Button(I18n.t("닫기")) { close() }.buttonStyle(OldTab(on: false, look: lk))
                }.padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 10)
                Text(h?.1 ?? AttributedString()).font(.bt(size: 13)).lineSpacing(13 * 0.85).foregroundStyle(OldColor.of(0xC6D3DF, lk))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14)
            }.padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 24)
        }
    }
}

/// 옛 .seedb — 작은 「초안」 표 (노란 글자 · 테두리)
struct SeedBadge: View {
    var body: some View {
        Text(I18n.t("초안")).font(.bt(size: 12)).foregroundStyle(Sem.cur.amber).padding(.horizontal, 4)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Sem.cur.amber.opacity(0.6), lineWidth: 1))
    }
}
