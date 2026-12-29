import SwiftUI

// ★ 오늘 맨 위의 「시작하기」 — 옛 앱 startCard · crewCard · cvOfferCard 그대로 (안드로이드 Start.kt 와 같다).
//   배가 있으면 걸음 넷 (① 배 등록은 이미 끝나 있다 ② 계류 위치 ③ 출항 전 점검 한 번 ④ 정비 한 건), 다음 할 것 하나에만 단추.
//   배가 없고 「타기만 합니다」 를 고르셨으면 크루의 걸음 셋 (현재 위치 날씨 · 빈자리 찾기 · 타는 배에 참여).
//   한 번 해 본 것은 그대로 한 것으로 둔다 (bt_startmark · bt_crewmark). 「다시 보지 않기」 는 bt_start = hide.
//   다 마치면 마무리 말을 한 번 하고 사라진다 (bt_startend). 기록이 셋을 넘으면 배 이력서를 한 번 권한다 (bt_cvoff · bt_cvdone).

@MainActor
enum StartMarks {
    static func get(_ key: String) -> [String: Any] { JSONText.obj(PStore.get(key) ?? "{}") }   // 옛 pGet — 계정마다 따로 (PERSONAL_KEYS)
    static func has(_ key: String, _ k: String) -> Bool { get(key)[k] != nil }
    static func mark(_ key: String, _ k: String) {
        var o = get(key)
        if o[k] != nil { return }
        o[k] = 1
        PStore.set(key, JSONText.str(o))
    }
    // 옛 앱 — 정비 한 건: 정비수첩 줄 + 한 번이라도 한 정기점검
    static func mlogN(_ maint: [J]) -> Int {
        maint.filter { $0.s("typ") == "log" }.count
            + maint.filter { ($0.s("typ") ?? "").isEmpty && (!($0.s("lastDate") ?? "").isEmpty || !(($0.o["history"] as? [Any]) ?? []).isEmpty) }.count
    }
}

// 옛 앱 .stprow — 동그라미(된 것은 초록 ✓) · 이름 · 곁말 · 다음 할 것에만 단추
private struct StepRow<B: View>: View {
    let done: Bool, name: String, sub: String, first: Bool
    @ViewBuilder let btn: () -> B
    var body: some View {
        VStack(spacing: 0) {
            if !first { Divider().overlay(Sem.cur.line) }
            HStack(spacing: 10) {
                ZStack {
                    if done { Circle().fill(Color(hex: 0x2C6E52)); Text("✓").font(.bt(size: 12, weight: .heavy)).foregroundStyle(Color.white) }
                    else { Circle().strokeBorder(Sem.cur.line, lineWidth: 1.5) }
                }.frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(I18n.t(name)).font(.bt(size: 14, weight: done ? .semibold : .bold)).foregroundStyle(done ? OldColor.of(0x6E8497, Store.shared.theme) : Sem.cur.text)
                    Text(sub).font(.bt(size: 11.5)).foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme))
                }.frame(maxWidth: .infinity, alignment: .leading)
                if !done { btn() }
            }.padding(.vertical, 9)
        }
    }
}

private struct StartBox<C: View>: View {
    let title: String, count: String
    @ViewBuilder let body0: () -> C
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Text(title).font(.bt(size: 16, weight: .bold)); Spacer(); Text(count).font(.bt(size: 11)).foregroundStyle(Color(hex: 0x8AA0B4)) }
            body0()
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(Sem.cur.glass))
    }
}

// 옛 앱 .hmute + .stpskip — 흐린 한 줄과 밑줄 친 「다시 보지 않기」
private struct SkipLine: View {
    let say: String
    let skip: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(say).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme)).padding(.top, 10)
            Button(action: skip) { Text(I18n.t("다시 보지 않기")).font(.bt(size: 11.5)).underline().foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme)).frame(minHeight: 44) }
                .buttonStyle(.plain)
        }
    }
}

/// 옛 앱 startCard — 배가 있을 때
struct StartCard: View {
    let boat: J
    let maint: [J]
    let checkt: [J]
    var onPort: () -> Void
    var onCheck: () -> Void
    var onMlog: () -> Void
    var onLogin: () -> Void = {}
    @ObservedObject private var ck = CheckState.shared
    @State private var start = PStore.get("bt_start") ?? ""   // 옛 pGet — 계정마다 따로
    @State private var ended = PStore.get("bt_startend") ?? ""

    var body: some View {
        if start != "hide" { content }
    }
    @ViewBuilder private var content: some View {
        // 옛 앱 startState
        let 자리0 = boat.n("lat") != nil && boat.n("lon") != nil
        let 정기N = maint.filter { ($0.s("typ") ?? "").isEmpty }.count
        let cur = Logic.ckLists(checkt).first
        let its = cur.map { Logic.ckItems(checkt, $0.id) } ?? []
        let done = cur.map { ck.done($0.id, $0.s("cycle")) } ?? []
        let 점검N = its.count
        let 점검한N = its.filter { done.contains($0.id) }.count
        let 정비N = StartMarks.mlogN(maint)
        let _ = { if 자리0 { StartMarks.mark("bt_startmark", "port") }; if 점검한N > 0 { StartMarks.mark("bt_startmark", "ck") }; if 정비N > 0 { StartMarks.mark("bt_startmark", "mlog") } }()
        let 자리 = 자리0 || StartMarks.has("bt_startmark", "port")
        let 점검 = StartMarks.has("bt_startmark", "ck"), 정비 = StartMarks.has("bt_startmark", "mlog")
        let n = [true, 자리, 점검, 정비].filter { $0 }.count
        let 항구 = boat.s("port") ?? ""
        let next = !자리 ? "port" : !점검 ? "ck" : "mlog"
        if n >= 4 {
            if ended != "done" {
                StartBox(title: I18n.t("첫 단계를 모두 마치셨습니다"), count: "4/4") {
                    Text(I18n.t("이제 뱃일에 이 배가 등록되었습니다.")).font(.bt(size: 13.5))
                    Text(I18n.t("다음은 출항입니다. 출항을 기록하면 항적이 지도에 남습니다.")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme))
                    Button { ended = "done"; PStore.set("bt_startend", "done") } label: { Text(I18n.t("알겠습니다")).frame(maxWidth: .infinity) }.buttonStyle(.ok).padding(.top, 12)
                }
            }
        } else {
            StartBox(title: I18n.t("시작하기@@카드"), count: "\(n)/4") {
                // ★ 옛 5.72 — 로그인하지 않고 만든 배는 이 기기에만 있다. 맨 위에 로그인 한 줄
                if Login.user == nil {
                    StepRow(done: false, name: "로그인", sub: I18n.t("로그인하면 사용하던 배와 기록을 그대로 불러오고, 휴대폰과 컴퓨터에서 같은 내용을 볼 수 있습니다."), first: true) {
                        Button(I18n.t("로그인"), action: onLogin).buttonStyle(MiniStyle(blu: true))
                    }
                }
                StepRow(done: true, name: "배 등록", sub: I18n.tsub("정기점검 {n}건과 출항 전 점검 {m}건이 함께 들어와 있습니다", ["n": 정기N, "m": 점검N]), first: Login.user != nil) { EmptyView() }
                StepRow(done: 자리, name: "계류 위치 지정",
                        sub: 자리 ? (항구.isEmpty ? I18n.t("날씨와 물때가 이 위치를 기준으로 표시됩니다") : I18n.tsub("{p}: 날씨와 물때가 이 위치를 기준으로 표시됩니다", ["p": 항구]))
                                  : I18n.t("지도에서 위치를 한 번 눌러 주시면 됩니다"), first: false) {
                    if next == "port" { Button(I18n.t("위치 지정"), action: onPort).buttonStyle(MiniStyle(blu: true)) }
                }
                StepRow(done: 점검, name: "출항 전 점검 한 번 해 보기",
                        sub: 점검 ? I18n.tsub("{d}/{n} · 출항할 때마다 이 목록을 사용하시면 됩니다", ["d": 점검한N, "n": 점검N])
                                  : I18n.t("입력할 것은 없습니다. 항목을 눌러 넘기기만 하시면 됩니다"), first: false) {
                    if next == "ck" { Button(I18n.t("점검하기"), action: onCheck).buttonStyle(MiniStyle(blu: true)) }
                }
                StepRow(done: 정비, name: "정비 기록 추가",
                        sub: 정비 ? I18n.tsub("{n}건 · 다음에도 그대로 따라 하실 수 있습니다", ["n": 정비N])
                                  : I18n.t("사진 한 장과 한 줄이면 됩니다. 예전에 한 작업이어도 괜찮습니다"), first: false) {
                    if next == "mlog" { Button(I18n.t("기록하기"), action: onMlog).buttonStyle(MiniStyle(blu: true)) }
                }
                SkipLine(say: I18n.t("이 앱의 기본 사용법은 여기까지입니다. 나머지는 기록이 쌓이면서 자동으로 채워집니다.")) { start = "hide"; PStore.set("bt_start", "hide") }
            }
        }
    }
}

/// 옛 앱 crewCard — 배가 없고 「타기만 합니다」 를 고르셨을 때
struct CrewCard: View {
    let hasWx: Bool
    var onWx: () -> Void
    var onRide: () -> Void
    var onJoin: () -> Void
    @State private var start = PStore.get("bt_start") ?? ""   // 옛 pGet — 계정마다 따로
    @State private var tick = 0      // 「보러 가기」 를 눌러 표를 남기면 다시 그린다

    var body: some View {
        if start != "hide" { content }
    }
    @ViewBuilder private var content: some View {
        let _ = { if hasWx { StartMarks.mark("bt_crewmark", "wx") } }()
        let 날씨 = StartMarks.has("bt_crewmark", "wx"), 타기 = StartMarks.has("bt_crewmark", "ride")
        let n = [날씨, 타기].filter { $0 }.count + tick * 0
        let next = !날씨 ? "wx" : !타기 ? "ride" : "join"
        StartBox(title: I18n.t("시작하기@@카드"), count: "\(n)/3") {
            StepRow(done: 날씨, name: "현재 위치 날씨 보기",
                    sub: 날씨 ? I18n.t("바람·돌풍·파고·물때가 이 위치를 기준으로 표시됩니다") : I18n.t("배가 없어도 그대로 사용하실 수 있습니다"), first: true) {
                if next == "wx" { Button(I18n.t("날씨 보기"), action: onWx).buttonStyle(MiniStyle(blu: true)) }
            }
            StepRow(done: 타기, name: "빈자리 찾기",
                    sub: 타기 ? I18n.t("같이 탈 사람을 찾는 배들입니다") : I18n.t("빈자리가 있는 배를 볼 수 있습니다"), first: false) {
                if next == "ride" { Button(I18n.t("보러 가기")) { StartMarks.mark("bt_crewmark", "ride"); tick += 1; onRide() }.buttonStyle(MiniStyle(blu: true)) }
            }
            StepRow(done: false, name: "타는 배에 참여하기",
                    sub: I18n.t("선장님께 받은 참여 코드를 입력하시면 그 배의 정비수첩과 항해일지를 함께 사용하실 수 있습니다"), first: false) {
                if next == "join" { Button(I18n.t("코드 입력"), action: onJoin).buttonStyle(MiniStyle(blu: true)) }
            }
            // ★ 4.126 — 크루에게 남는 것 (승선 이력)
            Text(I18n.t("배에 참여하시면 승선한 항해가 「내 승선 이력」에 기록됩니다.")).font(.bt(size: 13.5)).lineSpacing(3).foregroundStyle(OldColor.of(0xD6E2EC, Store.shared.theme)).padding(.top, 10)   // 옛 .introsay
            Text(I18n.t("언제, 어느 배로, 몇 해리를 항해했는지 한 장으로 출력할 수 있습니다. 직접 입력하는 것이 아니라 배의 항해일지에서 그대로 가져옵니다."))
                .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme))
            SkipLine(say: I18n.t("배가 생기면 그때 등록하시면 됩니다. 여기까지는 배가 없어도 모두 사용하실 수 있습니다.")) { start = "hide"; PStore.set("bt_start", "hide") }
        }
    }
}

/// 옛 앱 cvOfferCard — 기록이 셋을 넘으면 배 이력서를 한 번 권한다 (CV_OFFER_MIN = 3)
struct CvOfferCard: View {
    let maint: [J]
    let repairN: Int
    let voyages: [J]
    var onGo: () -> Void
    @State private var off = PStore.get("bt_cvoff") ?? ""
    @State private var made = PStore.get("bt_cvdone") ?? ""

    var body: some View {
        let plan: (J) -> Bool = { v in let p = v.s("plan") ?? ""; return !(p.isEmpty || p == "false" || p == "0") }
        let n = StartMarks.mlogN(maint) + repairN + voyages.filter { !plan($0) }.count
        if off != "hide" && made != "1" && n >= 3 {
            StartBox(title: I18n.t("배 이력서"), count: "\(n)") {
                Text(I18n.tsub("기록이 {n}건이 되었습니다.", ["n": n])).font(.bt(size: 13.5))
                Text(I18n.t("이제 장비·정비·수리·항해 기록을 한 장의 문서로 출력할 수 있습니다. 배를 넘길 때 그대로 전해 주시면 됩니다."))
                    .font(.bt(size: 12)).foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme))
                Button(action: onGo) { Text(I18n.t("만들어 보기")).frame(maxWidth: .infinity) }.buttonStyle(.ok).padding(.top, 12)
                Button { off = "hide"; PStore.set("bt_cvoff", "hide") } label: { Text(I18n.t("다시 보지 않기")).font(.bt(size: 11.5)).underline().foregroundStyle(OldColor.of(0x6E8497, Store.shared.theme)).frame(minHeight: 44) }
                    .buttonStyle(.plain)
            }
        }
    }
}
