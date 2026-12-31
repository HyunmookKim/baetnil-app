import SwiftUI

// ★ 날씨 지점 관리 — 안드로이드 WxSpots.kt 와 같다 (옛 앱 wxSpotList · wxSpotRows · wxEditSpot · wxDelSpot · wxSpotPick · wxSpotGPS · wxSpotSave).
//   위도·경도를 손으로 치지 않는다 — 지도를 눌러 고른다(홈포트 고르는 화면과 같은 방식).

// 옛 앱 needEdit — 보기 전용이면 묻고, 「편집 모드로」 를 누르면 편집 중으로 바꾼 뒤 계속한다.
//   부르는 쪽은 한국어 그대로 넘기고 옮기는 일은 여기서만 한다(옛 앱 그대로).
@MainActor func needEdit(_ what: String) async -> Bool {
    if !Store.shared.locked { return true }
    let ok = await Say.ask(I18n.t(what) + "\n\n" + I18n.t("지금은 보기 전용입니다.") + "\n" + I18n.t("실수로 수정되지 않도록 잠가 두었습니다.")
        + "\n\n" + I18n.t("편집 모드로 바꾸고 계속할까요?"), ok: I18n.t("편집 모드로"))
    if !ok { return false }
    Store.shared.setLocked(false)
    return true
}

// 옛 앱 .chip — 이름 옆의 작은 표 (보는 중 · 홈포트)
private struct SmallChip: View {
    let s: String
    var body: some View {
        Text(s).font(.bt(size: 12)).padding(.horizontal, 8).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 10).fill(Sem.cur.line))
    }
}

// 옛 앱 wxSpotList — 「날씨 지점」 머리 · 안내 · 지점 줄(수정·삭제는 편집 중일 때만) · 「+ 지도에서 선택해 추가」
struct SpotList: View {
    let locked: Bool
    let curId: String?
    let spots: [J]
    let onBack: () -> Void
    let onAdd: () -> Void
    let onEdit: (J) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) { Image(systemName: "chevron.left").font(.bt(size: 18, weight: .semibold)).frame(minWidth: 44, minHeight: 44) }
                    .accessibilityLabel(I18n.t("뒤로"))
                Text(I18n.t("날씨 지점")).font(.bt(size: 18, weight: .bold))
                Spacer()
            }.padding(.horizontal, 4)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ONone(s: I18n.t("자주 보는 위치를 지도에서 지정해 두면 눌러서 바로 볼 수 있습니다."), left: true)   // 옛 .mrnone 왼쪽
                    if spots.isEmpty { ONone(s: I18n.t("아직 지점이 없습니다")) }
                    ForEach(spots) { s2 in row(s2) }
                    Button(action: onAdd) { Text(I18n.t("+ 지도에서 선택해 추가")) }
                        .buttonStyle(.ok).frame(maxWidth: .infinity).padding(14)   // 옛 .mrrow(가운데 · padding 14) · .mrbtn.ok
                    Spacer(minLength: 40)
                }.padding(.horizontal, 12)
            }
        }
    }

    private func row(_ s2: J) -> some View {
        let auto = s2.id.hasPrefix("port@")
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                // 옛 .fleet .fname{14.5 · 700 · #dfe8f2 · 칩 사이 6} · .chip.whochip 「보는 중」 · .chip 「홈포트」 · .fsub{12 · #8a97a8 · 위 3}
                HStack(spacing: 6) {
                    Text(s2.s("name") ?? "").font(.bt(size: 14.5, weight: .bold)).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme))
                    if curId == s2.id { OChip(s: I18n.t("보는 중"), kind: "who") }
                    if auto { OChip(s: I18n.t("홈포트")) }
                }
                Group {
                    if let la = s2.n("lat"), let lo = s2.n("lon") { Text(String(format: "%.4f, %.4f", la, lo)) } else { Text("—") }
                }.font(.bt(size: 12)).foregroundStyle(OldColor.of(0x8A97A8, Store.shared.theme)).padding(.top, 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { Spots.shared.pick(s2.id) }
            if !locked {
                Button {
                    // 옛 앱 wxEditSpot — 홈포트에서 저절로 생긴 지점은 배 정보를 고쳐야 바뀐다
                    if auto { Say.tell(I18n.t("홈포트에서 자동으로 만들어진 지점입니다.\n\n메뉴 › 계류장 › 기본정보에서 홈포트를 수정하면 함께 바뀝니다."), big: true) }
                    else { onEdit(s2) }
                } label: { Text(I18n.t("수정")) }.buttonStyle(MiniStyle(blu: true))      // 옛 .minib.blu
                Button {
                    if auto {
                        Say.tell(I18n.t("홈포트에서 자동으로 만들어진 지점입니다.\n\n삭제해도 배를 열면 다시 생깁니다.\n")
                            + I18n.t("삭제하시려면 메뉴 › 계류장 › 기본정보에서 홈포트 위치를 비워 주세요."), big: true)
                    } else {
                        let id = s2.id, nm = s2.s("name") ?? ""
                        Task { @MainActor in
                            if await Say.ask(I18n.tsub("'{name}' 지점을 지울까요?", ["name": nm]) + "\n\n" + I18n.t("날씨 기록은 삭제되지 않습니다."),
                                             ok: I18n.t("삭제"), warn: true) { Spots.shared.delete(id) }
                        }
                    }
                } label: { Text(I18n.t("삭제")) }.buttonStyle(MiniStyle(red: true))      // 옛 .minib.red
            }
        }
        // 옛 .fleet{padding 11 12 · 사이 8 · 밑줄 #12283e}
        .padding(.horizontal, 12).padding(.vertical, 11)
        .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x12283E, Store.shared.theme)).frame(height: 1) }
    }
}

// 옛 앱 wxSpotPick — 취소 · 「지점 수정」/「날씨 지점 추가」 · 저장 / 이름 / 지도 48vh / 안내 / 「현재 위치로」
struct SpotPick: View {
    let cur: J?
    let onCancel: () -> Void
    let onSaved: () -> Void
    @StateObject private var st = SeaMapState()
    @StateObject private var gate = FixGate("날씨 지점 지정")
    @State private var name = ""
    @State private var nameErr: String? = nil
    @State private var picked: LL? = nil
    @State private var started = false
    private var start: LL? { cur.flatMap { c in c.n("lat").flatMap { la in c.n("lon").map { LL(lat: la, lon: $0) } } } }

    // 옛 앱 wxSpotGPS — 받으면 그 자리를 고르고 13 이상으로 당겨 본다
    private func gps(_ quiet: Bool) {
        gate.fix(quiet, 0) { ll in
            if let ll { let p = LL(lat: fix5(ll.lat), lon: fix5(ll.lon)); st.pickAt(p, 13); picked = p }
            else if !quiet { Say.tell(I18n.t("위치를 가져오지 못했습니다.\n설정에서 위치 권한을 허용해 주세요."), kind: "bad") }
        }
    }
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                HStack {
                    // 옛 wxSpot .nvbar — [취소](.tab.nvL) · 제목 · [저장](.tab.on.nvsave 800)
                    Button(I18n.t("취소"), action: onCancel).buttonStyle(OldTab(on: false, look: Store.shared.theme))
                    Text(I18n.t(cur != nil ? "지점 수정" : "날씨 지점 추가")).fontWeight(.bold).frame(maxWidth: .infinity)
                    Button {
                        // 옛 앱 wxSpotSave — 이름이 먼저, 그다음 자리
                        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if n.isEmpty { nameErr = I18n.t("지점 이름을 입력해 주세요"); return }
                        guard let p = picked ?? st.pick else { Say.tell(I18n.t("지도를 눌러 위치를 지정해 주세요")); return }
                        Spots.shared.save(cur?.id, n, p.lat, p.lon)
                        onSaved()
                    } label: { Text(I18n.t("저장")).fontWeight(.heavy) }.buttonStyle(OldTab(on: true, look: Store.shared.theme))
                }.padding(12)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Text(I18n.t("이름")).font(.bt(size: 16))
                            TextField(I18n.t("예: 안도항"), text: $name).font(.bt(size: 17)).textFieldStyle(.oldBox)
                                .autocorrectionDisabled().onChange(of: name) { _ in nameErr = nil }
                        }
                        if let e = nameErr { Text(e).foregroundStyle(Sem.cur.red) }
                        SeaMap(st: st, pickMode: true, onPick: { picked = $0 }).frame(height: geo.size.height * 0.48)
                        Text(I18n.t("지도를 누르면 그 위치가 지정됩니다 · 끌어서 이동 · 두 손가락으로 확대")).font(.bt(size: 12.5)).lineSpacing(12.5 * 0.7 - 4).foregroundStyle(OldColor.of(0x7C93A8, Store.shared.theme)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 18)   // 옛 .mrnone 왼쪽
                        Button { gps(false) } label: { Text(I18n.t("현재 위치로")).font(.bt(size: 16)).frame(minHeight: 52) }
                            .buttonStyle(.mr).frame(maxWidth: .infinity)
                        Spacer(minLength: 40)
                    }.padding(.horizontal, 12)
                }
            }
        }
        .onAppear {
            if started { return }
            started = true
            name = cur?.s("name") ?? ""
            picked = start; st.pick = start
            // 이미 정한 자리가 있으면 그 자리를 가운데에 두고 연다
            if let c = start { st.go(c.lat, c.lon, fitView([c], 360, 300).z) } else { gps(true) }
        }
        .loginAsk(gate)
    }
}
