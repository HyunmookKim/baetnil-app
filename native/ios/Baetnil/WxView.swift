import SwiftUI

// ★ 날씨 · 물때 — 안드로이드 WxScreen.kt 와 같다 (옛 앱 renderWeather).
private let WD = ["월","화","수","목","금","토","일"]

struct WxView: View {
    var onLogin: () -> Void
    @ObservedObject private var st = Store.shared
    @ObservedObject private var w = Wx.shared
    @State private var place: WxPlace?
    @State private var msg: String?
    @State private var sel = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Button(I18n.t("현재 위치")) {
                        if Login.user == nil { msg = "login"; return }
                        OneFix.shared.get { c in
                            if let c { let p = WxPlace(id: "gps", name: I18n.t("현재 위치"), lat: c.latitude, lon: c.longitude); setWxPlace(p); place = p }
                            else { msg = I18n.t("위치를 가져오지 못했습니다.") }
                        }
                    }.buttonStyle(.bordered)
                    if let p = place { Text(p.name).fontWeight(.semibold) }
                }
                if msg == "login" {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(I18n.t("현재 위치는 로그인하신 분만 사용할 수 있습니다.") + "\n" + I18n.t("로그인하시거나, 지점을 직접 추가해 주세요."))
                        Button(I18n.t("로그인"), action: onLogin).buttonStyle(.borderedProminent)
                    }.padding().background(RoundedRectangle(cornerRadius: 12).fill(Sem.cur.card))
                } else if let m = msg { Text(m).foregroundStyle(.red) }
                // 해상 특보 — 옛 앱 wxAlertBox (머리 바로 밑)
                WxAlertBox(la: place?.lat, lo: place?.lon, boat: st.boat).padding(.horizontal, -12)
                content
            }.padding(12)
        }
        .onAppear { place = wxPlace(st.boat) }
        .onChange(of: st.cur) { _ in place = wxPlace(st.boat) }
        .task(id: place) { if let p = place { await w.load(p.lat, p.lon); await w.loadTide() } }
    }

    @ViewBuilder private var content: some View {
        let hours = w.hours()
        if place == nil {
            Text(I18n.t("날씨를 볼 위치를 아직 선택하지 않았습니다.") + "\n" + I18n.t("배를 등록하지 않아도 날씨와 물때는 볼 수 있습니다.")).foregroundStyle(.secondary)
        } else if hours.isEmpty {
            Text(I18n.t(w.err ? "날씨 정보를 불러오지 못했습니다" : "날씨 정보를 불러오는 중입니다…"))
        } else {
            let spot = w.nearestSpot(place!.lat, place!.lon)
            let tp = spot.map { Wx.tidePts($0.0) } ?? []
            let nowIdx = max(0, (hours.lastIndex { $0.0 <= Date().timeIntervalSince1970 * 1000 } ?? 0))
            let i = min(max(0, sel == 0 ? nowIdx : sel), hours.count - 1)
            let (ts, n) = hours[i]
            let cal = { () -> Calendar in var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: w.offset)!; return c }()
            let d = Date(timeIntervalSince1970: ts / 1000)
            let comp = cal.dateComponents([.month, .day, .hour, .weekday], from: d)
            HStack {
                Button("◀") { sel = max(0, i - 1) }.buttonStyle(.bordered)
                VStack(alignment: .leading, spacing: 2) {
                    let tv = Wx.tideAt(ts, tp)
                    Text("\(comp.month!)/\(comp.day!)(\(I18n.t(WD[(comp.weekday! + 5) % 7]))) \(String(format: "%02d", comp.hour!))" + I18n.t("시")
                         + (tv.map { " · " + I18n.t("조위") + " \(Int(($0 * 100).rounded()))cm" } ?? "")).bold()
                    Text([n.wind.map { I18n.t("바람") + " \(Int($0.rounded()))kt" + (n.dir.map { " " + dirName($0) } ?? "") },
                          n.gust.map { I18n.t("돌풍") + " \(Int($0.rounded()))" }, n.wave.map { I18n.t("파고") + String(format: " %.1fm", $0) },
                          n.temp.map { "\(Int($0.rounded()))°" }].compactMap { $0 }.joined(separator: " · ")).font(.footnote)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button("▶") { sel = min(hours.count - 1, i + 1) }.buttonStyle(.bordered)
            }.padding(12).background(RoundedRectangle(cornerRadius: 12).fill(Sem.cur.card))
            if st.boat != nil, let spec = st.boat?.o["spec"] as? [String: Any] {
                let warns = Wx.warnings(spec, n)
                let bad = warns.contains { $0.high }
                VStack(alignment: .leading) {
                    Text(I18n.t(bad ? "출항하지 마세요" : warns.isEmpty ? "출항해도 좋습니다" : "조심하세요")).bold()
                        .foregroundStyle(bad ? Sem.cur.red : warns.isEmpty ? Sem.cur.green : Sem.cur.amber)
                    ForEach(Array(warns.enumerated()), id: \.offset) { _, x in Text(I18n.t(x.text)).font(.footnote) }
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 12).fill(Sem.cur.card))
            }
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) { ForEach(["시각","바람","풍속 kt","돌풍","파고 m","기온","비 mm","조위 cm"], id: \.self) { cell(I18n.t($0), bold: true) } }.frame(width: 58)
                ScrollViewReader { pr in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 0) {
                            ForEach(Array(hours.enumerated()), id: \.offset) { k, x in
                                let h = x.1
                                VStack(spacing: 0) {
                                    cell(String(format: "%02d", cal.component(.hour, from: Date(timeIntervalSince1970: x.0 / 1000))))
                                    Text("➤").rotationEffect(.degrees((h.dir ?? 0) + 90)).foregroundStyle(windColor(h.wind ?? 0)).frame(height: 28).opacity(h.dir == nil ? 0 : 1)
                                    cell(h.wind.map { "\(Int($0.rounded()))" } ?? "—", h.wind.map { windColor($0) })
                                    cell(h.gust.map { "\(Int($0.rounded()))" } ?? "—")
                                    cell(h.wave.map { String(format: "%.1f", $0) } ?? "—", h.wave.map { waveColor($0) })
                                    cell(h.temp.map { "\(Int($0.rounded()))°" } ?? "—")
                                    cell((h.rain ?? 0) > 0 ? String(format: "%.1f", h.rain!) : "·")
                                    cell(Wx.tideAt(x.0, tp).map { "\(Int(($0 * 100).rounded()))" } ?? "—")
                                }
                                .frame(width: 54)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(k == i ? Color.primary : Color.clear))
                                .onTapGesture { sel = k }
                                .id(k)
                            }
                        }
                    }.onAppear { pr.scrollTo(nowIdx, anchor: .leading) }
                }
            }
            if let spot {
                VStack(alignment: .leading, spacing: 4) {
                    Text(I18n.t("물때") + " · " + Val.str(spot.0["name"]) + " (\(Int(spot.1.rounded()))km)").bold()
                    let now = Date().timeIntervalSince1970 * 1000
                    let f = { () -> DateFormatter in let f = DateFormatter(); f.dateFormat = "M/d HH:mm"; f.timeZone = TimeZone(secondsFromGMT: 9 * 3600); return f }()
                    ForEach(Array(tp.filter { $0.t >= now - 3 * 3600_000 }.prefix(8).enumerated()), id: \.offset) { _, p in
                        Text(f.string(from: Date(timeIntervalSince1970: p.t / 1000)) + "  " + I18n.t(p.hi ? "만조" : "간조") + "  \(Int((p.v * 100).rounded()))cm")
                    }
                    if let s = w.tide?["source"] as? String { Text(s).font(.caption2).foregroundStyle(.secondary) }
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 12).fill(Sem.cur.card))
            }
            Text("Open-Meteo").font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func cell(_ s: String, _ c: Color? = nil, bold: Bool = false) -> some View {
        Text(s).font(.system(size: 13, weight: bold ? .bold : .regular)).foregroundStyle(c ?? .primary).lineLimit(1).frame(height: 28)
    }
}
