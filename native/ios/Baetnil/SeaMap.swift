import SwiftUI
import UIKit
import ImageIO

// ★ 지도 — 옛 앱 MERC · fitView · mapInit · mapPaint · mapBind 를 그대로 옮긴 것 (안드로이드 SeaMap.kt 와 같다).
//   바탕은 오픈스트리트맵 타일, 그 위에 오픈시맵 바다 표지(없는 칸은 숨김). 배율은 3~17 정수.
//   끌어서 이동 · 두 손가락 확대 · 조금만 움직이면 「누름」 · 오른쪽 위 + − ◎ ⤢ · 왼쪽 아래 출처.
//   항적 지도(track)에서만 선을 긋는다(옛 앱 4.99). 기록이 끊긴 데(brk)는 선을 끊고 점선으로 잇는다(4.116 · 4.120).
//   이름표는 핀 옆 여섯 자리를 차례로 시도하고, 다 겹치면 안 그린다(4.102).
//   좌표 단위는 옛 앱 CSS px = 여기 pt. 색은 옛 앱에 적힌 그대로 OldColor 를 거친다(세 테마).
enum Merc {
    private static func n(_ z: Int) -> Double { pow(2.0, Double(z)) * 256 }
    static func x(_ lon: Double, _ z: Int) -> Double { (lon + 180) / 360 * n(z) }
    static func y(_ lat: Double, _ z: Int) -> Double {
        let r = max(-85.0, min(85.0, lat)) * .pi / 180
        return (1 - log(tan(r) + 1 / cos(r)) / .pi) / 2 * n(z)
    }
    static func lon(_ x: Double, _ z: Int) -> Double { x / n(z) * 360 - 180 }
    static func lat(_ y: Double, _ z: Int) -> Double {
        let m = Double.pi - 2 * .pi * y / n(z)
        return 180 / .pi * atan(0.5 * (exp(m) - exp(-m)))
    }
}

struct LL: Equatable, Sendable { let lat: Double; let lon: Double }
// 지도에 찍는 점 — 옛 앱 {lat, lon, label, time, key} · 선의 점은 brk(여기서 끊김)
struct MPt: Equatable {
    let lat: Double, lon: Double
    var label: String? = nil, time: String? = nil, key: String = "", brk: Bool = false
}
struct MView { let z: Int; let cx: Double; let cy: Double }

// 옛 앱 +x.toFixed(5)
func fix5(_ v: Double) -> Double { (v * 1e5).rounded() / 1e5 }

// 옛 앱 fitView — 30% 여백(최소 0.003°), 17 부터 내려가며 다 들어오는 배율. 점이 없으면 여수 12.
func fitView(_ pts: [LL], _ W: Double, _ H: Double) -> MView {
    if pts.isEmpty { return MView(z: 12, cx: Merc.x(127.752, 12), cy: Merc.y(34.747, 12)) }
    var minLat = pts.map(\.lat).min()!, maxLat = pts.map(\.lat).max()!
    var minLon = pts.map(\.lon).min()!, maxLon = pts.map(\.lon).max()!
    let padLat = max((maxLat - minLat) * 0.3, 0.003), padLon = max((maxLon - minLon) * 0.3, 0.003)
    minLat -= padLat; maxLat += padLat; minLon -= padLon; maxLon += padLon
    var z = 17
    while z > 3 && (abs(Merc.x(maxLon, z) - Merc.x(minLon, z)) > W || abs(Merc.y(minLat, z) - Merc.y(maxLat, z)) > H) { z -= 1 }
    return MView(z: z, cx: (Merc.x(minLon, z) + Merc.x(maxLon, z)) / 2, cy: (Merc.y(minLat, z) + Merc.y(maxLat, z)) / 2)
}

// 지도 하나의 상태 — 밖에서 옮기고(go) 맞추고(fit) 고른 자리를 둔다
@MainActor
final class SeaMapState: ObservableObject {
    @Published var z = 12
    @Published var cx = Merc.x(127.752, 12)
    @Published var cy = Merc.y(34.747, 12)
    @Published var pick: LL? = nil
    @Published var me: LL? = nil
    @Published var hot: String? = nil
    var w = 0.0, h = 0.0
    @Published var sized = false
    // 두 손가락 중 — 정수 배율 사이를 늘려 보여 준다
    @Published var show: CGFloat = 1
    @Published var pivot: CGPoint = .zero
    var fitPts: () -> [LL] = { [] }
    // 크기를 알기 전에 맞추라고 하면 크기를 안 뒤에 한다
    var pending: (() -> Void)? = nil

    func go(_ lat: Double, _ lon: Double, _ zz: Int? = nil) {
        if !lat.isFinite || !lon.isFinite { return }
        if let zz { z = min(17, max(3, zz)) }
        cx = Merc.x(lon, z); cy = Merc.y(lat, z)
    }
    func fit() {
        if !sized { pending = { [weak self] in self?.fit() }; return }
        let v = fitView(fitPts(), w, h); z = v.z; cx = v.cx; cy = v.cy
    }
    func zoom(_ d: Int) {
        let nz = min(17, max(3, z + d))
        if nz == z { return }
        let k = pow(2.0, Double(nz - z)); cx *= k; cy *= k; z = nz
    }
    // 옛 앱 setupUseGPS · portUseGPS — 고른 자리를 찍고 max(맞춤 배율, 최소)로 간다
    func pickAt(_ p: LL, _ minZ: Int) {
        pick = p
        let v = fitView([p], 360, 300)
        z = max(v.z, minZ); cx = Merc.x(p.lon, z); cy = Merc.y(p.lat, z)
    }
    func sizeIs(_ s: CGSize) {
        w = Double(s.width); h = Double(s.height)
        if !sized && s.width > 0 { sized = true; let p = pending; pending = nil; p?() }
    }
}

// ── 타일 받기 — 메모리 · 기기 캐시(7일, 오픈스트리트맵 이용 규칙) · 한 번에 넷까지
struct TileImg: @unchecked Sendable { let cg: CGImage }

@MainActor
final class Tiles: ObservableObject {
    static let shared = Tiles()
    @Published private(set) var tick = 0
    private var mem: [String: CGImage] = [:]
    private var order: [String] = []         // 오래 안 쓴 것부터 버린다 (192장)
    private var bad = Set<String>()          // 오픈시맵에 없는 칸 — 숨긴다(옛 앱 onerror)
    private var busy = Set<String>()
    private var queue: [String] = []
    private var running = 0
    nonisolated static let WEEK: TimeInterval = 7 * 24 * 3600
    nonisolated static let ua = "Baetnil/" + ((Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "") + " (iOS; +https://baetnil.com)"

    func get(_ url: String) -> CGImage? { mem[url] }
    func isBad(_ url: String) -> Bool { bad.contains(url) }
    func want(_ url: String) {
        if mem[url] != nil || busy.contains(url) || bad.contains(url) { return }
        busy.insert(url); queue.append(url); pump()
    }
    private func pump() {
        while running < 4 && !queue.isEmpty {
            let url = queue.removeFirst(); running += 1
            Task.detached {
                let r = await Tiles.load(url)
                await MainActor.run { Tiles.shared.done(url, r.0, r.1) }
            }
        }
    }
    private func done(_ url: String, _ im: TileImg?, _ missing: Bool) {
        running -= 1; busy.remove(url)
        if missing { bad.insert(url) }
        if let im {
            mem[url] = im.cg; order.removeAll { $0 == url }; order.append(url)
            while order.count > 192 { mem.removeValue(forKey: order.removeFirst()) }
            tick += 1
        }
        pump()
    }
    nonisolated private static func file(_ url: String) -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("tiles")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var h: UInt32 = 2166136261
        for b in url.utf8 { h = (h ^ UInt32(b)) &* 16777619 }
        return dir.appendingPathComponent(String(h, radix: 16) + "_" + String(url.utf8.count) + ".png")
    }
    nonisolated private static func decode(_ d: Data?) -> TileImg? {
        guard let d, let src = CGImageSourceCreateWithData(d as CFData, nil), let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        return TileImg(cg: cg)
    }
    // ★★★ 옛 5.69 tileOsm · tileFresh — 오픈스트리트맵 타일 이용 규칙: 기기에 둔 타일은 서버가 준 기한(Cache-Control max-age ·
    //   Expires)까지만, 못 읽으면 7일까지만 쓴다. 기한 지난 것은 인터넷이 없어도 꺼내지 않고 지운다 (오프라인 사용 금지).
    //   오픈시맵(바다 표지) 타일은 이 규칙 밖이라 예전대로 둔다.
    nonisolated private static func isOsm(_ url: String) -> Bool { url.contains("//tile.openstreetmap.org/") }
    nonisolated private static func untilOf(_ r: HTTPURLResponse?) -> Date {
        let cc = r?.value(forHTTPHeaderField: "Cache-Control") ?? ""
        let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX"); df.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        if let m = cc.range(of: "max-age=[0-9]+", options: .regularExpression), let sec = Double(cc[m].dropFirst(8)),
           let d = df.date(from: r?.value(forHTTPHeaderField: "Date") ?? "") { return d.addingTimeInterval(sec) }
        if let ex = df.date(from: r?.value(forHTTPHeaderField: "Expires") ?? "") { return ex }
        return Date().addingTimeInterval(WEEK)
    }
    nonisolated private static func fresh(_ f: URL, _ osm: Bool) -> Bool {
        guard let at = (try? FileManager.default.attributesOfItem(atPath: f.path))?[.modificationDate] as? Date else { return false }
        if !osm { return Date().timeIntervalSince(at) < WEEK }
        let side = f.appendingPathExtension("at")
        let u = (try? String(contentsOf: side, encoding: .utf8)).flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            .map { Date(timeIntervalSince1970: $0 / 1000) } ?? at.addingTimeInterval(WEEK)
        return Date() < u
    }
    // 옛 trimTiles — 타일에도 끝이 있어야 한다 (옛 TILE_KEEP 3000장 — 한 장 20KB 남짓, 60MB 쯤). 넘으면 오래된 것부터 지운다.
    //   ★ 5.69 — 기한 지난 오픈스트리트맵 타일도 지운다
    nonisolated private static let TILE_KEEP = 3000
    nonisolated private static let trimLock = NSLock()
    nonisolated(unsafe) private static var trimming = false
    nonisolated private static func trim(_ dir: URL) {
        trimLock.lock(); if trimming { trimLock.unlock(); return }; trimming = true; trimLock.unlock()
        defer { trimLock.lock(); trimming = false; trimLock.unlock() }
        let fm = FileManager.default
        func pngs() -> [URL] {
            ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []).filter { $0.pathExtension == "png" }
        }
        func mt(_ u: URL) -> Date { ((try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate) ?? .distantPast }
        let ks = pngs().sorted { mt($0) < mt($1) }
        if ks.count > TILE_KEEP { for k in ks.prefix(ks.count - TILE_KEEP) { try? fm.removeItem(at: k); try? fm.removeItem(at: k.appendingPathExtension("at")) } }
        for k in pngs() {
            if !fm.fileExists(atPath: k.appendingPathExtension("at").path) { continue }      // 기한 표가 붙은 것이 오픈스트리트맵 타일이다
            if !fresh(k, true) { try? fm.removeItem(at: k); try? fm.removeItem(at: k.appendingPathExtension("at")) }
        }
    }
    nonisolated static func load(_ url: String) async -> (TileImg?, Bool) {
        let f = file(url)
        let osm = isOsm(url)
        // ★ 5.69 — 기한 지난 오픈스트리트맵 타일은 지운다
        if osm && FileManager.default.fileExists(atPath: f.path) && !fresh(f, true) {
            try? FileManager.default.removeItem(at: f); try? FileManager.default.removeItem(at: f.appendingPathExtension("at"))
        }
        if fresh(f, osm), let im = decode(try? Data(contentsOf: f)) { return (im, false) }
        if let u = URL(string: url) {
            var req = URLRequest(url: u, timeoutInterval: 20)
            req.setValue(ua, forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await URLSession.shared.data(for: req) {
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if code == 200, let im = decode(data) {
                    try? data.write(to: f)
                    if osm { try? String(Int64(untilOf(resp as? HTTPURLResponse).timeIntervalSince1970 * 1000)).write(to: f.appendingPathExtension("at"), atomically: true, encoding: .utf8) }
                    trim(f.deletingLastPathComponent())
                    return (im, false)
                }
                if code == 404 { return (nil, true) }
            }
        }
        // 인터넷이 없으면 오래된 사본이라도 보여 준다 (배 위) — 오픈스트리트맵 타일은 기한 안의 것만
        if osm && !fresh(f, true) { return (nil, false) }
        return (decode(try? Data(contentsOf: f)), false)
    }
    nonisolated static func osm(_ z: Int, _ x: Int, _ y: Int) -> String { "https://tile.openstreetmap.org/\(z)/\(x)/\(y).png" }
    nonisolated static func sea(_ z: Int, _ x: Int, _ y: Int) -> String { "https://tiles.openseamap.org/seamark/\(z)/\(x)/\(y).png" }
}

// 옛 앱 글자폭 — 한글·한자·가나·전각은 11, 그 밖은 6
func glyphW(_ s: String) -> Int {
    var w = 0
    for u in s.unicodeScalars {
        let c = Int(u.value)
        w += ((0x1100...0x115F).contains(c) || (0x2E80...0xA4CF).contains(c) || (0xAC00...0xD7A3).contains(c) || (0xF900...0xFAFF).contains(c) ||
              (0xFE30...0xFE6F).contains(c) || (0xFF00...0xFF60).contains(c) || (0xFFE0...0xFFE6).contains(c)) ? 11 : 6
    }
    return w
}

// 겹침층에 그릴 것 — 그리기 전에 자리를 다 잡아 둔다 (누름 판정도 이것을 본다)
private struct Lbl { let x: Double; let y: Double; let text: String }
private struct Flag { let px: Double; let bottom: Double; let text: String; let key: String; let on: Bool }
private struct Dot { let x: Double; let y: Double; let rgb: Int }
private struct Overlay { let dots: [Dot]; let lbls: [Lbl]; let flags: [Flag]; let hidden: Int }

private func labOf(_ p: MPt) -> String {
    [p.time, p.label].compactMap { v in (v ?? "").trimmingCharacters(in: .whitespaces).isEmpty ? nil : v }.joined(separator: " ")
}

private func layout(_ pts: [MPt], _ sx: (MPt) -> Double, _ sy: (MPt) -> Double, _ hot: String?) -> Overlay {
    // 같은 자리(12px 안) 이름표는 한 줄로 합친다 (4.99)
    var merged: [Int: String?] = [:]
    struct P { let i: Int; let x: Double; let y: Double; let lab: String }
    let flat: [P] = pts.enumerated().compactMap { i, p in
        let lab = labOf(p)
        let flag = p.key.hasPrefix("log:") || p.key.hasPrefix("spot:")
        return flag || lab.isEmpty ? nil : P(i: i, x: sx(p), y: sy(p), lab: lab)
    }
    for o in flat {
        if merged[o.i] != nil { continue }
        let same = flat.filter { q in q.i != o.i && merged[q.i] == nil && abs(q.x - o.x) < 12 && abs(q.y - o.y) < 12 }
        merged[o.i] = .some(([o.lab] + same.map(\.lab)).joined(separator: " · "))
        for s in same { merged[s.i] = .some(nil) }
    }
    struct B { let x: Double; let y: Double; let w: Double; let h: Double }
    var placed: [B] = []
    var hidden = 0
    func hits(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Bool {
        placed.contains { b in !(x + w < b.x || b.x + b.w < x || y + h < b.y || b.y + b.h < y) }
    }
    func block(_ x: Double, _ y: Double, _ w: Double, _ h: Double) { placed.append(B(x: x, y: y, w: w, h: h)) }
    func seat(_ px: Double, _ py: Double, _ text: String, _ d: Double) -> CGPoint? {
        let w = Double(glyphW(text)) + 10, h = 16.0
        let cands = [CGPoint(x: px + d, y: py - 12), CGPoint(x: px + d, y: py + 2), CGPoint(x: px - d - w, y: py - 12),
                     CGPoint(x: px - d - w, y: py + 2), CGPoint(x: px - w / 2, y: py - 22), CGPoint(x: px - w / 2, y: py + 12)]
        for c in cands where !hits(c.x, c.y, w, h) { placed.append(B(x: c.x, y: c.y, w: w, h: h)); return c }
        hidden += 1; return nil
    }
    var dots: [Dot] = [], lbls: [Lbl] = [], flags: [Flag] = []
    for (i, p) in pts.enumerated() {
        let c = i == 0 ? 0x4ADE80 : i == pts.count - 1 ? 0xFF5A3C : 0xFFD24A
        let x = sx(p), y = sy(p)
        if p.key.hasPrefix("log:") {
            var lab = labOf(p); if lab.isEmpty { lab = I18n.t("기록@@점") }
            let s = seat(x, y - 22, lab, 4)
            block(x - 7, y - 7, 14, 14)
            if let s { flags.append(Flag(px: x, bottom: s.y + 30, text: lab, key: p.key, on: hot == p.key)) }
            dots.append(Dot(x: x, y: y, rgb: c)); continue
        }
        dots.append(Dot(x: x, y: y, rgb: c))
        let lab: String? = merged.keys.contains(i) ? merged[i]! : labOf(p)
        block(x - 7, y - 7, 14, 14)
        if let lab, !lab.isEmpty, let s = seat(x, y, lab, 9) { lbls.append(Lbl(x: s.x, y: s.y, text: lab)) }
    }
    return Overlay(dots: dots, lbls: lbls, flags: flags, hidden: hidden)
}

// 옛 앱 확대 단추 꼴 — 44×44 · 둥글기 10 · 테두리 #2A3B4C · 바탕 rgba(11,16,23,.82) · 글 #DFE6EE 18px
private struct CtlBtn: View {
    let label: String, desc: String, look: String, act: () -> Void
    var body: some View {
        Button(action: act) {
            Text(label).font(.system(size: 18)).foregroundStyle(OldColor.of(0xDFE6EE, look))
                .frame(width: 44, height: 44)
                .background(OldColor.of(0x0B1017, 0.82, look), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(OldColor.of(0x2A3B4C, look), lineWidth: 1))
        }.buttonStyle(.plain).accessibilityLabel(desc)
    }
}

// ── 손가락 — 끌기 · 두 손가락 확대 · 누름. 바깥 스크롤보다 지도가 먼저 손가락을 받는다.
private struct MapTouch: UIViewRepresentable {
    let st: SeaMapState
    let onTap: (CGPoint) -> Void
    func makeCoordinator() -> Co { Co(st, onTap) }
    func makeUIView(context: Context) -> UIView {
        let v = UIView(); v.backgroundColor = .clear
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Co.pan(_:)))
        pan.maximumNumberOfTouches = 1; pan.delegate = context.coordinator
        let pin = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Co.pinch(_:)))
        pin.delegate = context.coordinator
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Co.tap(_:)))
        tap.delegate = context.coordinator
        v.addGestureRecognizer(pan); v.addGestureRecognizer(pin); v.addGestureRecognizer(tap)
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.st = st; context.coordinator.onTap = onTap }

    @MainActor final class Co: NSObject, UIGestureRecognizerDelegate {
        var st: SeaMapState
        var onTap: (CGPoint) -> Void
        private var pinching = false
        private var z0 = 12
        private var mid = CGPoint.zero
        init(_ st: SeaMapState, _ onTap: @escaping (CGPoint) -> Void) { self.st = st; self.onTap = onTap }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            let t = g.translation(in: g.view); g.setTranslation(.zero, in: g.view)
            if pinching { return }
            st.cx -= Double(t.x); st.cy -= Double(t.y)
        }
        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            switch g.state {
            case .began:
                pinching = true; z0 = st.z; mid = g.location(in: g.view)
            case .changed:
                guard g.scale > 0 else { return }
                let want = Double(z0) + log2(Double(g.scale))
                let zc = min(17.0, max(3.0, want))
                let z2 = Int(zc.rounded())
                if z2 != st.z {
                    // 손가락 가운데를 붙잡고 배율을 바꾼다
                    let k = pow(2.0, Double(z2 - st.z)), p = mid
                    let gx = st.cx - st.w / 2 + Double(p.x), gy = st.cy - st.h / 2 + Double(p.y)
                    st.cx = gx * k - Double(p.x) + st.w / 2; st.cy = gy * k - Double(p.y) + st.h / 2; st.z = z2
                }
                st.show = CGFloat(pow(2.0, zc - Double(st.z))); st.pivot = mid
            default:
                st.show = 1; pinching = false
            }
        }
        @objc func tap(_ g: UITapGestureRecognizer) { onTap(g.location(in: g.view)) }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool {
            g.view === o.view
        }
        // 바깥 스크롤은 지도가 손가락을 놓은 뒤에만 움직인다
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy o: UIGestureRecognizer) -> Bool {
            !(g is UITapGestureRecognizer) && o.view is UIScrollView
        }
    }
}

/**
 * 지도 한 장. pts = 이름표 점, line = 항적 선(있으면), track = 선을 긋는 지도인가,
 * pickMode = 누르면 자리를 고르는 지도(onPick), onFlag = 깃발을 눌렀다.
 */
struct SeaMap: View {
    @ObservedObject var st: SeaMapState
    var pts: [MPt] = []
    var line: [MPt]? = nil
    var track = false
    var pickMode = false
    var onPick: (LL) -> Void = { _ in }
    var onFlag: (String) -> Void = { _ in }
    var onHidden: (Int) -> Void = { _ in }
    var onTap: ((CGPoint) -> Void)? = nil   // 보는 지도를 눌렀다 — 화면 좌표. 옛 mapS.mode === 'view' 갈래 (항적 선 짚기)
    @ObservedObject private var store = Store.shared
    @ObservedObject private var tiles = Tiles.shared
    @StateObject private var gate = FixGate("지도에서 현재 위치 보기")
    @State private var err: String? = nil

    var body: some View {
        let look = store.theme
        let allPts = pts, allLine = line
        st.fitPts = { ((allLine?.isEmpty == false) ? allPts + allLine! : allPts).map { LL(lat: $0.lat, lon: $0.lon) } }
        return GeometryReader { geo in
            let W = Double(geo.size.width), H = Double(geo.size.height)
            let z = st.z, left = st.cx - W / 2, top = st.cy - H / 2
            let sx = { (p: MPt) -> Double in Merc.x(p.lon, z) - left }
            let sy = { (p: MPt) -> Double in Merc.y(p.lat, z) - top }
            let ov = layout(pts, sx, sy, st.hot)
            // 타일 범위 — 화면 밖으로 한 칸 더 (옛 앱)
            let n = 1 << z
            let t0x = Int(floor(left / 256)) - 1, t1x = Int(floor((left + W) / 256)) + 1
            let t0y = Int(floor(top / 256)) - 1, t1y = Int(floor((top + H) / 256)) + 1
            let LINE: [MPt] = !track ? [] : (line != nil && line!.count > 1) ? line! : pts
            let imgs = tileSnap(z, n, t0x, t1x, t0y, t1y)
            let s = st.show, pv = st.pivot, me = st.me, pick = st.pick
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    var g = ctx
                    g.translateBy(x: pv.x, y: pv.y); g.scaleBy(x: s, y: s); g.translateBy(x: -pv.x, y: -pv.y)
                    // 타일 — 없으면 한 단계 위 타일을 잘라 늘려 깐다(옛 앱 「옛 타일을 뒤에 남겨 둔다」)
                    for ty in t0y...t1y where ty >= 0 && ty < n {
                        for tx in t0x...t1x {
                            let wx = ((tx % n) + n) % n
                            let r = CGRect(x: (Double(tx * 256) - left).rounded(), y: (Double(ty * 256) - top).rounded(), width: 256, height: 256)
                            if let base = imgs.osm[TilePos(x: wx, y: ty)] { g.draw(Image(decorative: base, scale: 1), in: r) }
                            else if let up = imgs.up[TilePos(x: wx, y: ty)] { g.draw(Image(decorative: up, scale: 1), in: r) }
                            if let sea = imgs.sea[TilePos(x: wx, y: ty)] { g.draw(Image(decorative: sea, scale: 1), in: r) }
                        }
                    }
                    // 항적 선 — 끊긴 데는 점선 두 겹, 이은 선은 흰 밑줄 + 주황
                    if LINE.count > 1 {
                        var solid = Path(), gaps = Path()
                        for (i, p) in LINE.enumerated() {
                            let pt = CGPoint(x: sx(p), y: sy(p))
                            if i > 0 && !p.brk { solid.addLine(to: pt) } else { solid.move(to: pt) }
                            if i > 0 && p.brk { gaps.move(to: CGPoint(x: sx(LINE[i - 1]), y: sy(LINE[i - 1]))); gaps.addLine(to: pt) }
                        }
                        if LINE.dropFirst().contains(where: { $0.brk }) {
                            g.stroke(gaps, with: .color(OldColor.of(0xFFFFFF, look).opacity(0.28)), style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [10, 8]))
                            g.stroke(gaps, with: .color(OldColor.of(0xFF5A3C, look).opacity(0.95)), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [10, 8]))
                        }
                        g.stroke(solid, with: .color(OldColor.of(0xFFFFFF, look).opacity(0.5)), style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
                        g.stroke(solid, with: .color(OldColor.of(0xFF5A3C, look)), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    }
                    // 점 — 12px · 테두리 2px #0e1620
                    for d in ov.dots {
                        g.fill(Path(ellipseIn: CGRect(x: d.x - 6, y: d.y - 6, width: 12, height: 12)), with: .color(OldColor.of(0x0E1620, look)))
                        g.fill(Path(ellipseIn: CGRect(x: d.x - 4, y: d.y - 4, width: 8, height: 8)), with: .color(OldColor.of(d.rgb, look)))
                    }
                    // 이름표 — 11px 흰 글 · 검은 번짐
                    var tg = g
                    tg.addFilter(.shadow(color: OldColor.of(0x000000, look), radius: 3))
                    for l in ov.lbls {
                        tg.draw(Text(l.text).font(.system(size: 11)).foregroundColor(OldColor.of(0xFFFFFF, look)),
                                at: CGPoint(x: l.x, y: l.y), anchor: .topLeading)
                    }
                    // 깃발 — 노란 딱지(고른 것은 하늘색) · 막대 2×11
                    for f in ov.flags {
                        let bg = OldColor.of(f.on ? 0x9CC6E8 : 0xFFD24A, look)
                        let tx = g.resolve(Text(f.text).font(.system(size: 11, weight: .bold)).foregroundColor(OldColor.of(0x0B1017, look)))
                        let ts = tx.measure(in: CGSize(width: 1000, height: 100))
                        let bw = ts.width + 14, bh = ts.height + 4
                        let bx = f.px - bw / 2, by = f.bottom - 11 - bh
                        g.fill(Path(CGRect(x: f.px - 1, y: f.bottom - 11, width: 2, height: 11)), with: .color(bg))
                        g.fill(Path(roundedRect: CGRect(x: bx, y: by + 2, width: bw, height: bh), cornerRadius: 6), with: .color(OldColor.of(0x000000, 0.45, look)))
                        g.fill(Path(roundedRect: CGRect(x: bx, y: by, width: bw, height: bh), cornerRadius: 6), with: .color(bg))
                        g.draw(tx, at: CGPoint(x: bx + 7, y: by + 2), anchor: .topLeading)
                    }
                    // 지금 있는 자리 — 14px #4EA8F5 · 흰 테두리 2 · 번짐 6
                    if let m = me {
                        let o = CGPoint(x: Merc.x(m.lon, z) - left, y: Merc.y(m.lat, z) - top)
                        g.fill(Path(ellipseIn: CGRect(x: o.x - 13, y: o.y - 13, width: 26, height: 26)), with: .color(OldColor.of(0x4EA8F5, 0.25, look)))
                        g.fill(Path(ellipseIn: CGRect(x: o.x - 7, y: o.y - 7, width: 14, height: 14)), with: .color(OldColor.of(0xFFFFFF, look)))
                        g.fill(Path(ellipseIn: CGRect(x: o.x - 5, y: o.y - 5, width: 10, height: 10)), with: .color(OldColor.of(0x4EA8F5, look)))
                    }
                    // 고른 자리 핀 — 28×36, 아래 가운데가 그 자리
                    if let p = pick { drawPin(&g, CGPoint(x: Merc.x(p.lon, z) - left, y: Merc.y(p.lat, z) - top), look) }
                }
                MapTouch(st: st) { q in tapAt(q, ov) }
                // 오른쪽 위 단추 넷 — + − ◎ ⤢
                VStack(spacing: 6) {
                    CtlBtn(label: "+", desc: I18n.t("확대"), look: look) { st.zoom(1) }
                    CtlBtn(label: "−", desc: I18n.t("축소"), look: look) { st.zoom(-1) }
                    CtlBtn(label: "◎", desc: I18n.t("현재 위치"), look: look) {
                        gate.fix(false, 15000) { ll in
                            if let ll { st.me = ll; st.go(ll.lat, ll.lon, max(st.z, 13)) } else { err = I18n.t("위치를 확인하지 못했습니다.") }
                        }
                    }
                    CtlBtn(label: "⤢", desc: I18n.t("전체 보기"), look: look) { st.fit() }
                }
                .padding(.top, 8).padding(.trailing, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                // 고른 자리로 돌아가는 띠 — ⚓ 이름 (고르는 지도에서는 숨긴다)
                if !pickMode, let h = st.hot, let hp = pts.first(where: { $0.key == h && !($0.label ?? "").trimmingCharacters(in: .whitespaces).isEmpty }) {
                    Button { st.go(hp.lat, hp.lon, max(st.z, 13)) } label: {
                        Text("⚓ " + (hp.label ?? "")).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(OldColor.of(0xDFE6EE, look))
                            .lineLimit(1).truncationMode(.tail)
                            .padding(.horizontal, 13).padding(.vertical, 8)
                            .frame(minHeight: 38, alignment: .leading)
                            .background(OldColor.of(0x0B1017, 0.88, look), in: RoundedRectangle(cornerRadius: 9))
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(OldColor.of(0x2A3B4C, look), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: max(60, W - 70), alignment: .leading)
                    .padding(.leading, 8).padding(.bottom, 26)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
                // 출처 — 왼쪽 아래
                Text("© OpenSeaMap · © OpenStreetMap").font(.system(size: 11)).foregroundStyle(OldColor.of(0x9BB0C4, look))
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(OldColor.of(0xFFFFFF, 0.6, look), in: RoundedRectangle(cornerRadius: 4))
                    .padding(.leading, 6).padding(.bottom, 4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .allowsHitTesting(false)
                // 옛 앱 tell(…, bad) — 지도 위 가운데에 잠깐
                if let e = err {
                    Text(e).font(.system(size: 13.5)).foregroundStyle(OldColor.of(0xE4756A, look))
                        .padding(.horizontal, 13).padding(.vertical, 8)
                        .background(OldColor.of(0x0B1017, 0.88, look), in: RoundedRectangle(cornerRadius: 9))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(false)
                        .task(id: e) { try? await Task.sleep(nanoseconds: 2_600_000_000); if err == e { err = nil } }
                }
            }
            .onAppear { st.sizeIs(geo.size) }
            .onChange(of: geo.size) { st.sizeIs($0) }
            .task(id: "\(z)/\(t0x)/\(t1x)/\(t0y)/\(t1y)/\(st.sized)") {
                guard st.sized else { return }
                for ty in t0y...t1y where ty >= 0 && ty < n {
                    for tx in t0x...t1x { let wx = ((tx % n) + n) % n; tiles.want(Tiles.osm(z, wx, ty)); tiles.want(Tiles.sea(z, wx, ty)) }
                }
            }
            .onChange(of: ov.hidden) { onHidden($0) }
        }
        .background(OldColor.of(0x0E1620, look))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .loginAsk(gate)
    }

    // 누름 — 깃발이면 깃발, 고르는 지도면 그 자리
    private func tapAt(_ q: CGPoint, _ ov: Overlay) {
        if let f = ov.flags.first(where: { fl in
            let w = Double(glyphW(fl.text)) + 14
            return Double(q.x) >= fl.px - w / 2 && Double(q.x) <= fl.px + w / 2 && Double(q.y) >= fl.bottom - 30 && Double(q.y) <= fl.bottom
        }) { st.hot = f.key; onFlag(f.key); return }
        if pickMode {
            let gx = st.cx - st.w / 2 + Double(q.x), gy = st.cy - st.h / 2 + Double(q.y)
            let here = LL(lat: fix5(Merc.lat(gy, st.z)), lon: fix5(Merc.lon(gx, st.z)))
            st.pick = here; onPick(here)
        } else { onTap?(q) }
    }

    private struct TilePos: Hashable { let x: Int; let y: Int }
    private struct Snap { var osm: [TilePos: CGImage] = [:]; var up: [TilePos: CGImage] = [:]; var sea: [TilePos: CGImage] = [:] }
    // 그릴 타일을 미리 모아 둔다 — 위 단계 타일은 4분의 1만 잘라 쓴다
    private func tileSnap(_ z: Int, _ n: Int, _ t0x: Int, _ t1x: Int, _ t0y: Int, _ t1y: Int) -> Snap {
        var s = Snap()
        for ty in t0y...t1y where ty >= 0 && ty < n {
            for tx in t0x...t1x {
                let wx = ((tx % n) + n) % n, k = TilePos(x: wx, y: ty)
                if let b = tiles.get(Tiles.osm(z, wx, ty)) { s.osm[k] = b }
                else if z > 3, let up = tiles.get(Tiles.osm(z - 1, wx / 2, ty / 2)) {
                    let hw = up.width / 2, hh = up.height / 2
                    if let c = up.cropping(to: CGRect(x: (wx % 2) * hw, y: (ty % 2) * hh, width: hw, height: hh)) { s.up[k] = c }
                }
                let sea = Tiles.sea(z, wx, ty)
                if !tiles.isBad(sea), let im = tiles.get(sea) { s.sea[k] = im }
            }
        }
        return s
    }
}

// 핀 — 옛 앱 SVG 「M13 34C13 34 25 19.5 25 12A12 12 0 1 0 1 12c0 7.5 12 22 12 22z」 (26×34 → 28×36)
private func drawPin(_ g: inout GraphicsContext, _ at: CGPoint, _ look: String) {
    let kx = 28.0 / 26.0, ky = 36.0 / 34.0, c = 12 * 0.5523
    var p = Path()
    p.move(to: CGPoint(x: 13, y: 34))
    p.addCurve(to: CGPoint(x: 25, y: 12), control1: CGPoint(x: 13, y: 34), control2: CGPoint(x: 25, y: 19.5))
    // 반지름 12 의 위쪽 반원(25,12 → 1,12)
    p.addCurve(to: CGPoint(x: 13, y: 0), control1: CGPoint(x: 25, y: 12 - c), control2: CGPoint(x: 13 + c, y: 0))
    p.addCurve(to: CGPoint(x: 1, y: 12), control1: CGPoint(x: 13 - c, y: 0), control2: CGPoint(x: 1, y: 12 - c))
    p.addCurve(to: CGPoint(x: 13, y: 34), control1: CGPoint(x: 1, y: 19.5), control2: CGPoint(x: 13, y: 34))
    p.closeSubpath()
    let t = CGAffineTransform(translationX: at.x - 14, y: at.y - 36).scaledBy(x: kx, y: ky)
    let pin = p.applying(t)
    // drop-shadow(0 3px 4px)
    g.fill(pin.applying(CGAffineTransform(translationX: 0, y: 3)), with: .color(OldColor.of(0x000000, 0.45, look).opacity(0.6)))
    g.fill(pin, with: .color(OldColor.of(0xFF5A3C, look)))
    g.stroke(pin, with: .color(OldColor.of(0xFFFFFF, look)), lineWidth: 2.2 * (kx + ky) / 2)
}
