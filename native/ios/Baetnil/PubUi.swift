import Foundation
import SwiftUI

// ★ 배 공개 화면 — 옛 앱 pubLvRow · lvGuide · pubGateBox · pubGateOn · posLvRow · howPubRow · openPublish ·
//   setPubUI · setListedUI · setBizUI · specLvSet · setTrkHide · trkHideRows 그대로. 안드로이드 PubUi.kt 와 같다.
//   ★ 공개 스위치가 둘이다 (기록 하나하나의 것과 배 전체의 것). 배 쪽이 꺼져 있으면 왜 안 나가는지 그 자리에서 말하고,
//     켜는 단추를 같이 둔다 (옛 4.68).

@MainActor
enum PubUi {
    // 옛 앱 setPubUI — 권한을 보고, 배를 저장하면 공개 사본도 같이 다시 만든다 (Store.saveBoat → Pub.refresh)
    static func setPub(_ b: J, _ key: String, _ on: Any, _ noPerm: String = "권한이 없습니다") -> Bool {
        if !Perm.can(b, "publish", "write") { Say.tell(I18n.t(noPerm)); return false }
        guard let nb = Pub.setPub(b, key, on) else { return false }
        Store.shared.saveBoat(nb)
        return true
    }
    static func need(_ b: J) -> Bool {
        if !Perm.can(b, "publish", "write") { Say.tell(I18n.t("공개 설정을 바꿀 권한이 없습니다")); return false }
        return true
    }
    // 옛 앱 setBizUI — 켤 때는 한 번 묻고, 배 둘러보기를 꺼 두었으면 같이 켠다
    static func setBiz(_ b: J, _ on: Bool) {
        if !Perm.can(b, "publish", "write") { Say.tell(I18n.t("공개 설정을 바꿀 권한이 없습니다")); return }
        Task { @MainActor in
            if on {
                let msg = I18n.t("영업 배로 켜면 배 이름과 선종이 공개됩니다.\n\n")
                    + I18n.t("커뮤니티 › 배 둘러보기 › 영업에 표시되어 손님이 찾아볼 수 있습니다.\n")
                    + I18n.t("(물품 위치·좌표·회비·개인 메모는 켜도 공개되지 않습니다)\n\n계속할까요?")
                if !(await Say.ask(msg, ok: I18n.t("켜기"))) { return }
            }
            var nb = b
            if on && Pub.listedOff(b) { nb = Pub.setListed(nb, true) }
            if let x = Pub.setPub(nb, "biz", on) { Store.shared.saveBoat(x) }
        }
    }
    static func hideLabel(_ v: Double) -> String {
        if !(v > 0) { return I18n.t("없음") }
        let n = v == v.rounded() ? String(Int(v)) : String(v)
        return I18n.tsub("{n}해리", ["n": n])
    }
    static let HOW_PUB_NOTE = "절차·사진·난이도·걸린 시간·비용·메모가 함께 공개됩니다. 전화번호처럼 다른 사람에게 보이면 안 되는 내용은 메모에 쓰지 마세요."
    static let POS_WARN = "항적과 중간 기록의 위치도 함께 비공개됩니다. 하나라도 공개되면 나머지 위치를 알 수 있기 때문입니다."

    // Kinds 가 부르는 문 (AnyView)
    static func lvRow(_ ty: String, _ o: J, _ gate: String, _ note: String, _ edit: Bool, _ set: @escaping (J) -> Void) -> AnyView {
        AnyView(PubLvRow(ty: ty, o: o, gateKey: gate, note: note, edit: edit, set: set))
    }
    static func howRow(_ o: J, _ edit: Bool, _ set: @escaping (J) -> Void) -> AnyView {
        Gear.howSteps(o).isEmpty ? AnyView(EmptyView()) : lvRow("mlog", o, "maint", HOW_PUB_NOTE, edit, set)
    }
    static func posRow(_ o: J, _ edit: Bool, _ set: @escaping (J) -> Void) -> AnyView { AnyView(PosLvRow(o: o, edit: edit, set: set)) }
}

// 옛 앱 pubGateBox — 배 공개설정에서 그 항목이 꺼져 있으면 왜 안 나가는지 말하고 켜는 단추를 둔다
struct PubGateBox: View {
    let key: String; let edit: Bool
    @ObservedObject private var st = Store.shared
    var body: some View {
        if let b = st.boat, !Pub.pubOn(b, key) {
            let nm = I18n.t(Pub.KEYS.first { $0.k == key }?.name ?? key)
            VStack(alignment: .leading, spacing: 8) {
                Text(I18n.tsub("배 공개설정에서 「{name}」이(가) 꺼져 있어 아직 공개되지 않습니다.", ["name": nm]))
                    .font(.bt(size: 13)).lineSpacing(6).foregroundStyle(OldColor.of(0xE9A79E, st.theme))
                    .fixedSize(horizontal: false, vertical: true)
                if edit {
                    Button {
                        // 옛 앱 pubGateOn
                        if PubUi.setPub(b, key, true) {
                            Say.tell(I18n.tsub("{name} 공개를 켰습니다. 잠시 뒤 남의 배에 실립니다.", ["name": nm]), kind: "good")
                        }
                    } label: { Text(I18n.tsub("{name} 공개 켜기", ["name": nm])) }
                        .buttonStyle(.mr)
                }
            }.padding(.bottom, 4)
        }
    }
}

// 옛 앱 lvGuide — 단계마다 한 줄, 지금 단계만 진하게
struct LvGuide: View {
    let levels: [Pub.Lv]; let cur: String; let note: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(levels, id: \.k) { x in
                Text(Rich.safe("<b>" + I18n.t(x.name) + "</b> " + I18n.t(x.sub)))
                    .font(.bt(size: 13)).lineSpacing(4).opacity(x.k == cur ? 1 : 0.6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !note.isEmpty {
                Text(I18n.t(note)).font(.bt(size: 13)).lineSpacing(4).opacity(0.6).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// 고르는 줄 — 기록 창의 다른 「고르기」 칸과 같은 모양
private struct PubPick: View {
    let label: String; let opts: [(String, String)]; let cur: String; let edit: Bool; let onPick: (String) -> Void
    var body: some View {
        Picker(I18n.t(label), selection: Binding(get: { cur }, set: { onPick($0) })) {
            ForEach(opts, id: \.0) { v, l in Text(I18n.t(l)).tag(v) }
        }.disabled(!edit)
    }
}

// 옛 앱 pubLvRow — 항해일지 · 정비수첩 · 리뷰가 같은 문을 쓴다
struct PubLvRow: View {
    let ty: String; let o: J; let gateKey: String; let note: String; let edit: Bool; let set: (J) -> Void
    @ObservedObject private var st = Store.shared
    var body: some View {
        let k = Pub.mrLv(ty, o.o)
        let one = Pub.pubLvOne(k)
        VStack(alignment: .leading, spacing: 6) {
            PubPick(label: "공개", opts: Pub.PUB_LEVELS.map { ($0.k, $0.name) }, cur: k, edit: edit) { v in
                // 옛 앱 pubLvSet — 공개로 돌릴 때만 거른다. 비공개로 되돌리는 것은 언제나 된다.
                if v != "none" && !Pub.badOk(Pub.pubTexts(o.o)) { return }
                set(Pub.withLv(o, v))
            }
            if k != "none" { PubGateBox(key: gateKey, edit: edit) }
            if edit { LvGuide(levels: Pub.PUB_LEVELS, cur: k, note: note) }
            else {
                Text(I18n.t(one.sub) + (note.isEmpty ? "" : " " + I18n.t(note)))
                    .font(.bt(size: 13)).foregroundStyle(OldColor.of(0x7B8794, st.theme)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// 기록 창 맨 위의 공개 줄 (리뷰) — 잠금을 따라 고칠 수 있는지 정한다
struct PubLvTop: View {
    let ty: String; let o: J; let gateKey: String; let note: String; let set: (J) -> Void
    @ObservedObject private var st = Store.shared
    var body: some View { PubLvRow(ty: ty, o: o, gateKey: gateKey, note: note, edit: !st.locked, set: set) }
}

// 옛 앱 posLvRow — 배의 항해일지 공개가 꺼져 있으면 안 나온다
struct PosLvRow: View {
    let o: J; let edit: Bool; let set: (J) -> Void
    @ObservedObject private var st = Store.shared
    var body: some View {
        if Pub.pubOn(st.boat, "voyage") {
            let cur = Pub.posLv(o.o)
            let one = Pub.posLvOne(o.o)
            VStack(alignment: .leading, spacing: 6) {
                PubPick(label: "위치 공개", opts: Pub.POS_LEVELS.map { ($0.k, $0.name) }, cur: cur, edit: edit) { v in set(o.with(["posLv": v])) }
                Text(I18n.t(one.sub) + (cur != "exact" ? "\n" + I18n.t(PubUi.POS_WARN) : ""))
                    .font(.bt(size: 13)).lineSpacing(4).foregroundStyle(OldColor.of(0x7B8794, st.theme))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// ── 이 항해의 항적 공개 (옛 앱 trkPubBox · trkPubToggle — www/index.html 35299~35328 · 안드로이드 PubUi.kt TrkPubBox)
//   ★ 공개 항해일지에 지나온 길을 보일지 항해마다 고른다. 출발·도착 근처는 가린다 (trkPublicLine).
//   보기 전용이어도 스위치는 보인다 (옛 data-lkro) — 누르면 편집 모드로 바꿀지 묻는다 (옛 guardEdit).
struct TrkPubBox: View {
    let o: J; let set: (J) -> Void
    @ObservedObject private var st = Store.shared
    var body: some View {
        let b = st.boat
        let pts: Int = (o.o["trk"] as? [Any])?.count ?? 0
        if !Ride.isPlan(o), let b, Pub.pubOn(b, "voyage"), pts >= 2 {
            let grey = OldColor.of(0x7B8794, st.theme)
            let on: Bool = (o.o["pubTrk"] as? Bool) == true
            let nm: Double = Pub.trkHideNm(b)
            let nmS: String = nm.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(nm)) : String(nm)
            let kept: Int = on ? (Pub.trkPublicLine(o.o, nm)?.count ?? 0) : 0
            let sub: String = on ? I18n.tsub("출발·도착 지점 반경 {n}해리를 가리고 {k}개 지점을 표시합니다", ["n": nmS, "k": String(kept)])
                                 : I18n.t("공개 항해일지에 지나온 경로를 표시합니다")
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(I18n.t("항적 표시")).fontWeight(.bold)
                        Text(sub).font(.bt(size: 14)).foregroundStyle(grey).fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Toggle("", isOn: Binding(get: { on }, set: { _ in
                        let cur = o
                        Task { @MainActor in
                            if !(await needEdit("항적 공개 여부를 변경합니다.")) { return }
                            let x = cur.with(["pubTrk": !on])
                            set(x); Trk.saveVoyage(x)      // 저장하면 공개 자료도 다시 올라간다 (옛 pushPublic)
                        }
                    })).labelsHidden().disabled(st.locked).opacity(st.locked ? 0.45 : 1)   // 옛 body.locked .notisw[data-lkro]
                }
                if on {
                    Text(I18n.t("배의 계류 위치는 공개되지 않습니다. 가림 반경은 메뉴 › 계류장 › 공개설정에서 변경할 수 있습니다."))
                        .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14)   // 옛 .mrnone 왼쪽
                }
            }
        }
    }
}

// ── 배 정보의 공개 두 줄 (옛 앱 openBoat('info') — 배 둘러보기 · 영업용)
struct BoatPubRows: View {
    let b: J; let onPublish: () -> Void
    @ObservedObject private var st = Store.shared
    var body: some View {
        let canPub = Perm.can(b, "publish", "write")
        let biz = Pub.pubOn(b, "biz")
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(I18n.t("배 둘러보기")).font(.bt(size: 10.5, weight: .semibold)).kerning(0.12 * 10.5).foregroundStyle(OldColor.of(0x8398AC, st.theme)).frame(width: 80, alignment: .leading)   // 옛 .mrlbl
                Text(I18n.t(Pub.isPublic(b) ? "켜짐" : "꺼짐")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, st.theme)).frame(maxWidth: .infinity, alignment: .leading)   // 옛 .mrm
                if canPub { Button(I18n.t("배 공개 설정"), action: onPublish).buttonStyle(MiniStyle(blu: true)) }   // 옛 .minib.blu
            }
            HStack {
                Text(I18n.t("영업용")).font(.bt(size: 10.5, weight: .semibold)).kerning(0.12 * 10.5).foregroundStyle(OldColor.of(0x8398AC, st.theme)).frame(width: 80, alignment: .leading)   // 옛 .mrlbl
                Text(I18n.t(biz ? "영업용 배입니다" : "개인 배입니다")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, st.theme)).frame(maxWidth: .infinity, alignment: .leading)   // 옛 .mrm
                if canPub && !st.locked { Button(I18n.t(biz ? "개인용으로 전환" : "영업용으로 전환")) { PubUi.setBiz(b, !biz) }.buttonStyle(MiniStyle(blu: !biz, grn: biz)) }   // 옛 .minib.edt grn/blu
            }
            Text(Rich.safe(I18n.t(biz ? "커뮤니티 <b>배 둘러보기 › 영업</b> 에 게시되어 있습니다. 손님이 검색해 볼 수 있습니다."
                : "낚싯배·유어선·체험처럼 손님을 받는 배라면 켜 주세요. <b>배 둘러보기 › 영업</b> 에 게시됩니다.") + "<br>"
                + I18n.t("나중에 사정이 바뀌면 여기서 언제든 되돌릴 수 있습니다.")))
                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, st.theme))   // 옛 .mrnone 왼쪽
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// ── 배 공개 설정 (옛 앱 openPublish)
struct PublishScreen: View {
    let boatId: String
    @ObservedObject private var st = Store.shared
    @State private var intro = false
    var body: some View {
        ScrollView {
            if let b = st.boats.first(where: { $0.id == boatId }) { inner(b) }
        }
        .navigationTitle(I18n.t("배 공개 설정"))
        .navigationDestination(isPresented: $intro) { IntroPage(boatId: boatId) }
    }
    private func inner(_ b: J) -> some View {
        let edit = !st.locked
        let grey = OldColor.of(0x7B8794, st.theme)
        let shown = Pub.isPublic(b)
        let head = shown ? "<b>" + I18n.t("지금 공개 중입니다.") + "</b> " + I18n.t("배 이름과 선종은 항상 함께 보입니다.")
            : "<b>" + I18n.t("지금은 비공개입니다.") + "</b> " + (Pub.listedOff(b) ? "" : I18n.t("하나라도 켜면 배 둘러보기에 표시됩니다."))
        return VStack(alignment: .leading, spacing: 0) {
            // 맨 위 — 배 둘러보기에 표시 (옛 4.x listed)
            OnOffRow(name: I18n.t("배 둘러보기에 표시"),
                     sub: I18n.t(shown ? "지금 커뮤니티 › 배 둘러보기에 이 배가 보입니다."
                        : "지금 배 둘러보기에 이 배가 보이지 않습니다. 아래 항목 설정은 그대로 남아 있어, 다시 켜면 그대로 공개됩니다."),
                     on: shown, edit: edit, master: true) { on in if PubUi.need(b) { st.saveBoat(Pub.setListed(b, on)) } }
            Text(Rich.safe(head + "<br>" + I18n.t("물품 위치, 좌표, 회비, 개인 메모는 <b>켜도 공개되지 않습니다.</b>")))
                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, st.theme)).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 26)   // 옛 .mrnone 왼쪽(위 26) — 바로 밑은 .permrow 들, 사이에 선 없음
            ForEach(Pub.KEYS, id: \.k) { k in
                if k.k == "spec" { SpecRow(b: b, name: k.name, edit: edit, grey: grey) }
                else {
                    // 옛 앱 — 이 화면의 영업용 줄은 묻지 않고 바로 (묻는 것은 배 정보의 「영업용으로 전환」)
                    OnOffRow(name: I18n.t(k.name), sub: I18n.t(k.sub), on: Pub.pubOn(b, k.k), edit: edit) { on in
                        if PubUi.need(b), let nb = Pub.setPub(b, k.k, on) { st.saveBoat(nb) }
                    }
                }
            }
            // 옛 앱 trkHideRows — 항해일지를 켰을 때만
            if Pub.pubOn(b, "voyage") {
                TrkHideRows(b: b, edit: edit, grey: grey)
            }
            // 옛 openPublish 맨 아래 — 「소개 페이지 작성」 (옛 openIntro — 쓸 권한이 없으면 열지 않고 말해 준다)
            HStack {
                Spacer()
                Button(I18n.t("소개 페이지 작성")) {
                    if Perm.can(b, "publish", "write") { intro = true } else { Say.tell(I18n.t("권한이 없습니다")) }
                }.buttonStyle(MiniStyle(big: true))   // 옛 .mrbtn.big
                Spacer()
            }.padding(.vertical, 14)
            Spacer(minLength: 40)
        }.padding(.horizontal, 20).padding(.top, 14)   // 옛 #mrPanel 안 여백 14px 20px
    }
}

// 제원 — 세 단계 (옛 앱 specLvSet)
private struct SpecRow: View {
    let b: J; let name: String; let edit: Bool; let grey: Color
    var body: some View {
        let cur = Pub.specLv(b)
        // 옛 — 제원도 .permrow, 오른쪽 .permbtns 에 세 단계 .permb
        return PermRow(name: I18n.t(name), sub: I18n.t(Pub.specLvOne(b).sub)) {
                // 옛 .lkro — 보기 전용이면 고른 것 하나만 글자로 남긴다
                ForEach(Pub.SPEC_LEVELS.filter { edit || cur == $0.k }, id: \.k) { x in
                    if !edit { Text(I18n.t(x.name)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, Store.shared.theme)).padding(.horizontal, 6) } else {
                        LvButton(label: I18n.t(x.name), on: cur == x.k) {
                            guard edit, PubUi.need(b) else { return }
                            let v: Any = x.k == "none" ? false : x.k == "full" ? "full" : true
                            if let nb = Pub.setPub(b, "spec", v) { Store.shared.saveBoat(nb) }
                        }
                    }
                }
        }
    }
}

// 항적 숨기기 — 가림 반경 (옛 앱 setTrkHide)
private struct TrkHideRows: View {
    let b: J; let edit: Bool; let grey: Color
    var body: some View {
        let cur = Pub.trkHideNm(b)
        let lk = Store.shared.theme
        // 옛 trkHideRows — .notilbl 「항적 숨기기」 · .optrow.lkro 「가림 반경」 + .optb · .mrnone 설명
        return VStack(alignment: .leading, spacing: 0) {
            // 옛 .notilbl{12px 600 #7b8794; 14px 12px 2px}
            Text(I18n.t("항적 숨기기")).font(.bt(size: 12, weight: .semibold)).foregroundStyle(OldColor.of(0x7B8794, lk))
                .padding(.top, 14).padding(.horizontal, 12).padding(.bottom, 2)
            // 옛 .mrrow.optrow{margin 7 0 · padding 2 0 10 · gap 6}
            HStack(alignment: .top, spacing: 6) {
                Text(I18n.t("가림 반경")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, lk)).frame(width: 74, alignment: .leading).padding(.top, 10)
                FlowWrap(sp: 6) {
                    ForEach(Pub.TRK_HIDE.filter { edit || cur == $0 }, id: \.self) { v in
                        if !edit { Text(PubUi.hideLabel(v)).font(.bt(size: 13)).padding(.top, 10) } else {
                            OptB(label: PubUi.hideLabel(v), on: cur == v) {
                                guard edit, PubUi.need(b) else { return }
                                Store.shared.saveBoat(b.with(["trkHide": Pub.numOut(v)]))
                            }
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.top, 9).padding(.bottom, 17)
            Text(I18n.t("항적을 켠 항해는 출발·도착 지점에서 이 반경 안의 항적을 잘라내고 표시합니다. 배의 계류 위치를 가리기 위한 것입니다."))
                .font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, lk)).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 26)   // 옛 .mrnone 왼쪽 (위 26)
        }
    }
}

// 옛 .permb{#0c1e30; 선 #24486c; 모서리 7; #8ab4d8; 11.5px; 6px 9px} · .permb.on{#2a5a8a; 선 #4ad9ff; #dff2ff}
struct LvButton: View {
    let label: String; let on: Bool; var off = false; let go: () -> Void
    @ObservedObject private var st = Store.shared
    var body: some View {
        let lk = st.theme
        Button(action: go) {
            Text(label).font(.bt(size: 11.5)).lineLimit(1).foregroundStyle(OldColor.of(on ? 0xDFF2FF : 0x8AB4D8, lk))
                .padding(.horizontal, 9).padding(.vertical, 6).frame(minHeight: 32)
                .background(RoundedRectangle(cornerRadius: 7).fill(OldColor.of(on ? 0x2A5A8A : 0x0C1E30, lk)))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(OldColor.of(on ? 0x4AD9FF : 0x24486C, lk), lineWidth: 1))
        }.buttonStyle(.plain).disabled(off).opacity(off ? 0.4 : 1)
    }
}

// 옛 앱 permrow — 이름 · 밑에 설명 · 오른쪽 [끄기][켜기] (잠겨 있으면 「켜짐」/「꺼짐」 글자만)
//   .permrow{padding:9px 12px; border-bottom #12283e} · .permname{#dfe8f2; 13.5px} · .permsub{#93AABD; 11.5px; margin-top 2px}
//   맨 위 「배 둘러보기에 표시」 는 .pubmaster .permname{16px; 800}
struct PermRow<B: View>: View {
    let name: String; let sub: String; var master = false
    @ViewBuilder let btns: () -> B
    @ObservedObject private var st = Store.shared
    var body: some View {
        let lk = st.theme
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.bt(size: master ? 16 : 13.5, weight: master ? .heavy : .regular)).foregroundStyle(OldColor.of(0xDFE8F2, lk))
                    if !sub.isEmpty {
                        Text(sub).font(.bt(size: 11.5)).foregroundStyle(OldColor.of(0x93AABD, lk)).fixedSize(horizontal: false, vertical: true)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 4) { btns() }
            }.padding(.horizontal, master ? 15 : 12).padding(.vertical, master ? 14 : 9)   // 옛 .permrow{9 12} · .pubmaster{14 15}
            Rectangle().fill(OldColor.of(0x12283E, lk)).frame(height: 1)
        }
        // 옛 .pubmaster{바탕 rgba(156,198,232,.08) · 모서리 14 · 위 6 아래 4}
        .background(master ? RoundedRectangle(cornerRadius: 14).fill(OldColor.of(0x9CC6E8, 0.08, lk)) : nil)
        .clipShape(RoundedRectangle(cornerRadius: master ? 14 : 0))
        .padding(.top, master ? 6 : 0).padding(.bottom, master ? 4 : 0)
    }
}

private struct OnOffRow: View {
    let name: String; let sub: String; let on: Bool; let edit: Bool; var master = false; let set: (Bool) -> Void
    @ObservedObject private var st = Store.shared
    var body: some View {
        PermRow(name: name, sub: sub, master: master) {
            if !edit { Text(I18n.t(on ? "켜짐" : "꺼짐")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8098AD, st.theme)).padding(.horizontal, 6) }
            else {
                LvButton(label: I18n.t("끄기"), on: !on) { if on { set(false) } }
                LvButton(label: I18n.t("켜기"), on: on) { if !on { set(true) } }
            }
        }
    }
}
