import SwiftUI

// ★ 옛 앱 계류장 › 제원 (openBoat('spec') 25954~25985) 그대로. 안드로이드 SpecUi.kt 와 같다.
//   BOAT_SPEC 의 칸 — 선종에 맞는 것만(only), 이름 옆 도움말(helpBtn('spec_'+k)), 숫자 칸 / 엔진은 글 칸.
//   맨 위 공개 줄(specPubRow), 편집 중이면 [저장] · [날씨 한계값 다시 계산], 덮어써지는 칸(WX_AUTO_KEYS) 표시.
//   값 검사는 옛 specNumOk · SPEC_MAX, 길이를 처음 넣으면 비어 있는 날씨 한계값을 채운다(setBoatSpecUI → applyWxLimits).
@MainActor
enum SpecDef {
    static let ONLY: [String: String] = ["reef1": "sail", "reef2": "sail", "reef3": "sail", "jibDown": "sail", "sailArea": "sail", "mastH": "sail",
        "cruiseKt": "power", "burnLph": "power", "planeKt": "power",
        "maxPax": "fishing", "fishDepth": "fishing", "anchorRope": "fishing", "liveTank": "fishing"]
    static let DEF: [String: String] = ["margin": "1.0"]
    static let TEXT: Set<String> = ["engine"]
    static let WX_AUTO = ["maxWind", "maxGust", "maxWave", "maxPeriod", "minVis", "maxCurrent", "reef1", "reef2", "reef3", "jibDown"]
    static let MAX: [String: Double] = ["loa": 200, "draft": 20, "airDraft": 100, "margin": 20, "fuelTank": 100000,
        "maxWind": 100, "maxGust": 150, "maxWave": 30, "maxPeriod": 60, "minVis": 100,
        "maxCurrent": 20, "reef1": 100, "reef2": 100, "reef3": 100, "jibDown": 100,
        "sailArea": 2000, "mastH": 120, "waterTank": 100000, "cruiseKt": 100, "burnLph": 2000, "planeKt": 100]
    static func numStr(_ v: Double) -> String { v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int64(v)) : String(v) }
    // 옛 specNumOk — 문제가 없으면 nil
    static func numOk(_ k: String, _ n: Double?) -> String? {
        guard let n, n.isFinite else { return I18n.t("숫자를 입력해 주세요.") }
        if n < 0 { return I18n.t("0보다 작은 값은 입력할 수 없습니다.") }
        if let mx = MAX[k], n > mx { return I18n.tsub("{n}까지 입력할 수 있습니다.", ["n": numStr(mx)]) }
        return nil
    }
    static func rows(_ b: J) -> [(String, String, String)] {
        let t = typeBase(b.s("type")); let bt = t.isEmpty ? "other" : t
        return Oth.SPEC.filter { ONLY[$0.0] == nil || ONLY[$0.0] == bt }
    }
    static func raw(_ b: J, _ k: String) -> String { Val.str((b.o["spec"] as? [String: Any])?[k]) }
    static func label(_ k: String) -> String { Oth.SPEC.first { $0.0 == k }?.1 ?? k }
    static func unit(_ k: String) -> String { Oth.SPEC.first { $0.0 == k }?.2 ?? "" }
}

struct SpecScreen: View {
    let boatId: String
    @ObservedObject private var st = Store.shared
    @State private var vals: [String: String] = [:]
    @State private var errs: [String: String] = [:]
    @State private var loaded = false

    // 옛 setBoatSpec — 비우면 빈 값으로 덮고, 글 칸은 그대로, 숫자는 검사해서 맞을 때만
    private func put(_ cur: J, _ k: String, _ v: String) -> J? {
        var m = (cur.o["spec"] as? [String: Any]) ?? [:]
        let raw = v.trimmingCharacters(in: .whitespaces)
        // ★ 웹 5.74 — 칸을 없애면 클라우드(합쳐서 저장)에는 옛 값이 남아 되살아난다. 빈 값으로 덮어쓴다
        if raw.isEmpty { m[k] = "" }
        else if SpecDef.TEXT.contains(k) { m[k] = raw }
        else {
            let n = Double(raw.replacingOccurrences(of: ",", with: "."))
            if let bad = SpecDef.numOk(k, n) { errs[k] = I18n.t(SpecDef.label(k)) + " — " + bad; return nil }
            m[k] = n!
        }
        errs[k] = nil
        return cur.with(["spec": m])
    }
    // 옛 applyWxLimits — overwrite 가 아니면 비어 있는 칸만
    private func fillWx(_ o: J, _ overwrite: Bool) -> (J, Int) {
        var m = (o.o["spec"] as? [String: Any]) ?? [:]
        let loa = Double(SpecDef.raw(o, "loa"))
        var n = 0
        for (k, v) in Wx.suggest(o.s("type") ?? "other", loa) {
            let have = (m[k] as? NSNumber)?.doubleValue ?? 0
            if overwrite || have <= 0 { m[k] = v; n += 1 }
        }
        return (o.with(["spec": m]), n)
    }
    private func one(_ b: J, _ k: String) {
        guard !st.locked, let o = put(b, k, vals[k] ?? "") else { return }
        if k == "loa" {
            let (o2, n) = fillWx(o, false)
            if n > 0 { st.saveBoat(o2); for kk in SpecDef.WX_AUTO { vals[kk] = SpecDef.raw(o2, kk) }; return }
        }
        st.saveBoat(o)
    }
    private func refill(_ b: J) {
        Task { @MainActor in
            let d = Wx.suggest(b.s("type") ?? "other", Double(SpecDef.raw(b, "loa")))
            let lines: [String] = d.keys.sorted().map { k in
                let lbl = I18n.t(SpecDef.label(k))
                let u = Oth.uSym(I18n.t(SpecDef.unit(k)))
                return lbl + " " + Oth.decL(SpecDef.numStr(d[k] ?? 0)) + u
            }
            let head = I18n.t("배 길이와 선종으로 다시 계산합니다.\n\n")
            let tail = I18n.t("\n\n직접 수정하신 값도 이 값으로 덮어씁니다. 계속할까요?")
            if !(await Say.ask(head + lines.joined(separator: "\n") + tail, ok: I18n.t("다시 계산"))) { return }
            let (o2, _) = fillWx(b, true)
            st.saveBoat(o2)
            for kk in SpecDef.WX_AUTO { vals[kk] = SpecDef.raw(o2, kk) }
        }
    }
    private func saveAll(_ b: J) {
        var o = b; var n = 0
        for d in SpecDef.rows(b) { if let x = put(o, d.0, vals[d.0] ?? "") { o = x }; n += 1 }
        st.saveBoat(o)
        Say.tell(I18n.tsub("제원 {n}개 항목을 저장했습니다.", ["n": n]), kind: "good")
    }

    var body: some View {
        Group {
            if let b = st.boats.first(where: { $0.id == boatId }) { page(b) } else { EmptyView() }
        }
        .navigationTitle(I18n.t("제원"))
    }

    @ViewBuilder private func page(_ b: J) -> some View {
        let edit = !st.locked
        let may = Perm.can(b, "publish", "write")
        let t0 = typeBase(b.s("type"))
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                // 옛 specPubRow — 공개 줄은 맨 위 (4.73 사장님: 「공개하고 안하고 버튼 없네」)
                // 옛 specPubRow — .mrrow 「공개」 select · 고칠 수 있으면 lvGuide(단계마다 <b>이름</b> 설명, 지금 것 말고는 흐리게), 아니면 b.mrv + .mrm 설명
                let lk = st.theme
                let cur = Pub.specLv(b)
                MrRowV(label: I18n.t("공개"), look: lk) {
                    if may && edit {
                        Menu {
                            ForEach(Pub.SPEC_LEVELS, id: \.k) { x in
                                Button(I18n.t(x.name)) {
                                    let v: Any = x.k == "none" ? false : x.k == "full" ? "full" : true
                                    if let nb = Pub.setPub(b, "spec", v) { st.saveBoat(nb) }
                                }
                            }
                        } label: {
                            HStack {
                                Text(I18n.t(Pub.specLvOne(b).name)).font(.bt(size: 16)).foregroundStyle(OldColor.of(0xF1F7FC, lk))
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.down").font(.bt(size: 11, weight: .semibold)).foregroundStyle(OldColor.of(0x6E8497, lk))
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }
                    } else {
                        Text(I18n.t(Pub.specLvOne(b).name)).font(.bt(size: 15)).foregroundStyle(Sem.cur.text).frame(maxWidth: .infinity, alignment: .leading)
                    }
                } under: { EmptyView() }
                if may && edit {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Pub.SPEC_LEVELS, id: \.k) { x in
                            (Text(I18n.t(x.name)).bold() + Text(" " + I18n.t(x.sub))).font(.bt(size: 12)).lineSpacing(2)
                                .foregroundStyle(OldColor.of(0x8098AD, lk)).opacity(x.k == cur ? 1 : 0.6)
                        }
                    }.padding(.horizontal, 14).padding(.bottom, 8)
                } else {
                    Text(I18n.t(Pub.specLvOne(b).sub)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, lk)).padding(.horizontal, 14).padding(.bottom, 8)
                }
                Divider()
                ForEach(SpecDef.rows(b), id: \.0) { d in specRow(b, d, edit) }
                if edit {
                    HStack(spacing: 8) {
                        Spacer()
                        // 옛 saveSpecNow — 칸을 모두 한 번에 저장
                        Button { saveAll(b) } label: { Text(I18n.t("저장")).font(.bt(size: 14, weight: .semibold)).frame(minHeight: 46).padding(.horizontal, 8) }.buttonStyle(.ok)   // 옛 .mrbtn.big.ok
                        // 옛 refillWxLimits — 배 길이 · 선종으로 다시 계산 (직접 고친 값도 덮어쓴다)
                        Button(I18n.t("날씨 한계값 다시 계산")) { refill(b) }.buttonStyle(MiniStyle(big: true))   // 옛 .mrbtn.big
                        Spacer()
                    }.padding(.vertical, 8)
                    let note = I18n.t("표시된 칸은 <b>[날씨 한계값 다시 계산]</b> 을 누르면 배 길이·선종으로 <b>덮어써지는</b> 값입니다. 직접 입력하신 값도 바뀝니다.")
                    // 옛 .wxdot — 10px 네모(모서리 3 · 테두리 #b8862f · 바탕 #2a1f0a) 뒤에 글 · .mrnone 왼쪽
                    HStack(alignment: .top, spacing: 4) {
                        RoundedRectangle(cornerRadius: 3).fill(OldColor.of(0x2A1F0A, st.theme))
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(OldColor.of(0xB8862F, st.theme), lineWidth: 1))
                            .frame(width: 10, height: 10).padding(.top, 4)
                        Text(Rich.safe(note)).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x7C93A8, st.theme))
                    }
                }
                let a = I18n.t(t0 == "sail" ? "풍속·파고 한계와 리프 풍속은 배 길이와 선종으로 <b>자동 입력된 값</b>입니다." : "풍속·파고 한계는 배 길이와 선종으로 <b>자동 입력된 값</b>입니다.")
                let bb = I18n.t("실제 배와 다를 수 있으니 직접 타 보시고 수정해 주세요.")
                let c = I18n.t("앱이 계산에 사용하는 것은 <b>연료 탱크</b>(잔량 추정) · <b>공기흘수</b>와 <b>교량 안전여유</b>(교량 통과) · <b>날씨 한계값</b>(출항 경고)입니다. 비워 두면 그 계산만 하지 않습니다. 나머지 제원은 <b>배 이력서</b>와 배 소개에 그대로 표시됩니다.")
                Text(Rich.safe(a + " " + bb + "<br>" + c)).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, st.theme))   // 옛 .mrnone 왼쪽
                Spacer(minLength: 40)
            }.padding(16)
        }
        .onAppear {
            if !loaded { loaded = true; for d in SpecDef.rows(b) { vals[d.0] = SpecDef.raw(b, d.0) } }
        }
    }

    @ViewBuilder private func specRow(_ b: J, _ d: (String, String, String), _ edit: Bool) -> some View {
        let k = d.0
        let u = d.2.isEmpty ? "" : Oth.uSym(I18n.t(d.2))
        // 옛 BOAT_SPEC 줄 — .mrrow(.mrlbl + 도움말 · 칸) · 다시 계산하면 덮어써지는 칸은 .mrrow.wxauto
        //   (.mrlbl #d8b878 · 칸 바탕 #2a1f0a · 테두리 #b8862f · 글 #f0d79a) · 보기 전용은 b.mrv
        let auto = SpecDef.WX_AUTO.contains(k)
        let lk = st.theme
        MrRowV(label: I18n.t(d.1), help: "spec_" + k, look: lk, lc: auto ? 0xD8B878 : 0x8398AC) {
            if !edit {
                let v = SpecDef.raw(b, k)
                Text(v.isEmpty ? "—" : Oth.decL(v) + (u.isEmpty ? "" : " " + u)).font(.bt(size: 15)).foregroundStyle(Sem.cur.text).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                let bind = Binding<String>(get: { vals[k] ?? "" }, set: { vals[k] = $0; errs[k] = nil })
                if SpecDef.TEXT.contains(k) {
                    MrText(ph: "예: Yanmar 4JH4E", text: bind).onSubmit { one(b, k) }
                } else {
                    TextField("", text: bind, prompt: Text(SpecDef.DEF[k] ?? "").foregroundColor(OldColor.of(0x7C93A8, lk)))
                        .font(.bt(size: 16)).foregroundStyle(OldColor.of(auto ? 0xF0D79A : 0xF1F7FC, lk)).keyboardType(.decimalPad)
                        .padding(.horizontal, auto ? 8 : 0).frame(width: 110, height: 44)
                        .background(RoundedRectangle(cornerRadius: 6).fill(auto ? OldColor.of(0x2A1F0A, lk) : Color.clear))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(auto ? OldColor.of(0xB8862F, lk) : Color.clear, lineWidth: 1))
                    if !u.isEmpty { Text(u).foregroundStyle(OldColor.of(0xF1F7FC, lk)) }
                    Spacer(minLength: 0)
                }
            }
        } under: {
            if let e = errs[k] { Text(e).font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0xE4756A, lk)) }
        }
        // 옛 onchange — 치다가 멈추면 그 칸만 저장
        .task(id: vals[k] ?? "") {
            guard edit, loaded, (vals[k] ?? "") != SpecDef.raw(b, k) else { return }
            try? await Task.sleep(nanoseconds: 900_000_000)
            if !Task.isCancelled { one(b, k) }
        }
    }
}
