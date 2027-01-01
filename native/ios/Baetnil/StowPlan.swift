import SwiftUI
import UIKit
import ImageIO
import CoreImage
import CryptoKit
import FirebaseFirestore

// ★ 적재 배치도 — 옛 앱 적재표 「도면」 보기 (#mapWrap · #map · #fp · #shLayer · .box · .mark · .mapzoom · #hint · #fpNone · #dgPick)
//   안드로이드 StowPlan.kt 와 같다.
//   · 도면 그림은 옛 앱 dgimgs 'plan' 기록 그대로 읽는다: url · img · ref 'seed' · 'seed:<선종>' · 'lib:<번호>' · small(작은 사본)
//   · 도면이 없고 칸이 전부 퍼스트45 기본 칸이면 퍼스트45 도면 (옛 앱 seedDgIfNeeded)
//   · 그림 밝기를 재서 흰색 화면에서는 밝은 선 그림을, 노을·검정에서는 짙은 선 그림을 뒤집는다 (옛 앱 5.31 dgToneOf)
//   · 칸 색: 선 모양 = 칸 종류(실선 바닥 · 점선 벽면·선반), 테두리 색 = 층, 채움 = 물건 유무, 흰 테두리 = 고른 칸
//   · 확대 1~6배, 두 손가락 · [+][−][⤢]. 확대 전에는 끌면 화면이 넘어간다. 조금만 움직이면 누른 것이다.

// ── 앱에 든 기본 도면 (빌드 때 ci/dg-extract.js 가 옛 앱에서 그대로 뽑은 것)
enum Dg {
    static let KEYS = ["first45", "sail", "power", "fishing"]
    nonisolated(unsafe) private static var cache: [String: Any]? = nil
    private static let lock = NSLock()
    static func data() -> [String: Any] {
        lock.lock(); defer { lock.unlock() }
        if let c = cache { return c }
        var d: [String: Any] = [:]
        if let u = Bundle.main.url(forResource: "dg", withExtension: "json", subdirectory: "i18n"),
           let raw = try? Data(contentsOf: u), let o = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] { d = o }
        cache = d
        return d
    }
    static func seedIds() -> Set<String> { Set((data()["seedLockers"] as? [Any] ?? []).map { Val.str($0) }) }
    static func entry(_ k: String) -> [String: Any]? { data()[k] as? [String: Any] }
    // 옛 앱 LOCKER_SEED 통째 (복원 때 칸 정보 없는 예전 백업이 쓴다)
    static func lockerSeed() -> [[String: Any]] { (data()["lockerSeed"] as? [Any] ?? []).compactMap { $0 as? [String: Any] } }
}

// 옛 앱 typeBase — 어선(fishery)은 낚시·유어선 그림을 쓴다
func typeBase(_ t: String?) -> String { t == "fishery" ? "fishing" : (t ?? "") }

// ── 그림 한 장 (사진·PNG 같은 비트맵 또는 기본 도면 SVG)
struct SvgEl { let path: CGPath; let stroke: Int; let width: CGFloat; let dash: [CGFloat]?; let roundJoin: Bool; let roundCap: Bool }
struct SvgDoc { let vw: CGFloat; let vh: CGFloat; let els: [SvgEl] }

enum Pic: @unchecked Sendable {
    // photo = 옛 앱 #map img[src^=data:image/png|jpeg|https] — 그림자 · 불투명도 .94 · inv = 뒤집은 그림(선 그림만)
    case bmp(img: CGImage, inv: CGImage?, photo: Bool, tone: String)
    case vec(SvgDoc)
    var w: CGFloat { switch self { case .bmp(let i, _, _, _): return CGFloat(i.width); case .vec(let d): return d.vw } }
    var h: CGFloat { switch self { case .bmp(let i, _, _, _): return CGFloat(i.height); case .vec(let d): return d.vh } }
    var photo: Bool { if case .bmp(_, _, let p, _) = self { return p }; return false }
}

private final class PicBox { let p: Pic; init(_ p: Pic) { self.p = p } }

enum PicLoad {
    nonisolated(unsafe) private static let mem: NSCache<NSString, PicBox> = { let c = NSCache<NSString, PicBox>(); c.countLimit = 6; return c }()

    private static func groups(_ pat: String, _ s: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pat) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { i in m.range(at: i).location == NSNotFound ? "" : ns.substring(with: m.range(at: i)) }
        }
    }
    private static func nums(_ s: String) -> [CGFloat] {
        s.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0).map { CGFloat($0) } }
    }

    // 옛 앱 SVG 는 <path d=…> · <circle> 뿐이다 (fill="none" · stroke · stroke-width · stroke-linejoin · stroke-linecap · stroke-dasharray)
    static func svg(_ src: String) -> SvgDoc? {
        let vb = groups("viewBox=\"([^\"]+)\"", src).first.map { nums($0[1]) }
        let vw = (vb?.count ?? 0) > 2 ? vb![2] : 400, vh = (vb?.count ?? 0) > 3 ? vb![3] : 1000
        var els: [SvgEl] = []
        for m in groups("<(path|circle)\\b([^>]*)/?>", src) {
            var a: [String: String] = [:]
            for g in groups("([\\w-]+)=\"([^\"]*)\"", m[2]) { a[g[1]] = g[2] }
            guard let st = a["stroke"], let stroke = col(st) else { continue }
            let p: CGPath
            if m[1] == "circle" {
                guard let cx = Double(a["cx"] ?? ""), let cy = Double(a["cy"] ?? ""), let r = Double(a["r"] ?? "") else { continue }
                p = CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r), transform: nil)
            } else {
                guard let d = a["d"] else { continue }
                p = pathD(d)
            }
            var dash: [CGFloat]? = nil
            if let ds = a["stroke-dasharray"] {
                let v = nums(ds)
                if !v.isEmpty { dash = v.count % 2 == 1 ? v + v : v }
            }
            els.append(SvgEl(path: p, stroke: stroke, width: CGFloat(Double(a["stroke-width"] ?? "") ?? 1), dash: dash,
                             roundJoin: a["stroke-linejoin"] == "round", roundCap: a["stroke-linecap"] == "round"))
        }
        return SvgDoc(vw: vw, vh: vh, els: els)
    }

    private static func col(_ s: String) -> Int? {
        let t = s.trimmingCharacters(in: .whitespaces)
        if !t.hasPrefix("#") { return nil }
        let h = String(t.dropFirst())
        let full = h.count == 3 ? h.map { "\($0)\($0)" }.joined() : h
        guard let v = Int(full, radix: 16) else { return nil }
        return v | 0xFF000000
    }

    // SVG 경로 — M L H V C S Q T Z (큰 글자 = 절대, 작은 글자 = 상대)
    private static func pathD(_ d: String) -> CGPath {
        let p = CGMutablePath()
        let tok = groups("[MmLlHhVvCcSsQqTtZz]|-?\\d*\\.?\\d+(?:[eE][-+]?\\d+)?", d).map { $0[0] }
        var i = 0, cmd: Character = "M"
        var x: CGFloat = 0, y: CGFloat = 0, sx: CGFloat = 0, sy: CGFloat = 0, cx2: CGFloat = 0, cy2: CGFloat = 0
        func num() -> CGFloat { let v = i < tok.count ? CGFloat(Double(tok[i]) ?? 0) : 0; i += 1; return v }
        while i < tok.count {
            let tk = tok[i]
            if tk.count == 1, let ch = tk.first, ch.isLetter {
                cmd = ch; i += 1
                if cmd == "Z" || cmd == "z" { p.closeSubpath(); x = sx; y = sy; continue }
            }
            let rel = cmd.isLowercase
            let ox = rel ? x : 0, oy = rel ? y : 0
            switch Character(cmd.uppercased()) {
            case "M": x = ox + num(); y = oy + num(); p.move(to: CGPoint(x: x, y: y)); sx = x; sy = y; cmd = rel ? "l" : "L"; cx2 = x; cy2 = y
            case "L": x = ox + num(); y = oy + num(); p.addLine(to: CGPoint(x: x, y: y)); cx2 = x; cy2 = y
            case "H": x = ox + num(); p.addLine(to: CGPoint(x: x, y: y)); cx2 = x; cy2 = y
            case "V": y = oy + num(); p.addLine(to: CGPoint(x: x, y: y)); cx2 = x; cy2 = y
            case "C":
                let a1 = ox + num(), b1 = oy + num(), a2 = ox + num(), b2 = oy + num(); x = ox + num(); y = oy + num()
                p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a1, y: b1), control2: CGPoint(x: a2, y: b2)); cx2 = a2; cy2 = b2
            case "S":
                let a1 = 2 * x - cx2, b1 = 2 * y - cy2, a2 = ox + num(), b2 = oy + num(); x = ox + num(); y = oy + num()
                p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a1, y: b1), control2: CGPoint(x: a2, y: b2)); cx2 = a2; cy2 = b2
            case "Q":
                let a1 = ox + num(), b1 = oy + num(); x = ox + num(); y = oy + num()
                p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: a1, y: b1)); cx2 = a1; cy2 = b1
            case "T":
                let a1 = 2 * x - cx2, b1 = 2 * y - cy2; x = ox + num(); y = oy + num()
                p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: a1, y: b1)); cx2 = a1; cy2 = b1
            default: i += 1
            }
        }
        return p
    }

    // 옛 앱 dgToneOf — 120 폭으로 줄여 재서, 투명한 곳이 15% 넘으면 선 그림(밝으면 line · 짙으면 dark), 아니면 solid
    private static func tone(_ b: CGImage) -> String {
        let W = 120, H = max(1, Int((120.0 * Double(b.height) / Double(max(1, b.width))).rounded()))
        var px = [UInt8](repeating: 0, count: W * H * 4)
        let ok: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(b, in: CGRect(x: 0, y: 0, width: W, height: H))
            return true
        }
        if !ok { return "solid" }
        var clear = 0, ink = 0.0, lum = 0.0
        for k in 0..<(W * H) {
            let a = Double(px[k * 4 + 3])
            if a < 24 { clear += 1; continue }
            ink += a
            lum += (0.2126 * Double(px[k * 4]) + 0.7152 * Double(px[k * 4 + 1]) + 0.0722 * Double(px[k * 4 + 2])) * 255
        }
        return Double(clear) > Double(W * H) * 0.15 && ink > 0 ? (lum / ink >= 128 ? "line" : "dark") : "solid"
    }

    // 옛 앱 CSS — invert(1) hue-rotate(180deg) 를 합친 것: 결과 = 255 − H·색
    private static func invert(_ img: CGImage) -> CGImage? {
        let ci = CIImage(cgImage: img)
        guard let f = CIFilter(name: "CIColorMatrix") else { return nil }
        f.setValue(ci, forKey: kCIInputImageKey)
        f.setValue(CIVector(x: 0.574, y: -1.43, z: -0.144, w: 0), forKey: "inputRVector")
        f.setValue(CIVector(x: -0.426, y: -0.43, z: -0.144, w: 0), forKey: "inputGVector")
        f.setValue(CIVector(x: -0.426, y: -1.43, z: 0.856, w: 0), forKey: "inputBVector")
        f.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        f.setValue(CIVector(x: 1, y: 1, z: 1, w: 0), forKey: "inputBiasVector")
        guard let out = f.outputImage else { return nil }
        let cx = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
        return cx.createCGImage(out, from: ci.extent)
    }

    private static func bitmap(_ bytes: Data, _ photo: Bool) -> Pic? {
        guard let src = CGImageSourceCreateWithData(bytes as CFData, nil) else { return nil }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        let w = (props?[kCGImagePropertyPixelWidth] as? Int) ?? 0, h = (props?[kCGImagePropertyPixelHeight] as? Int) ?? 0
        var smp = 1
        while max(w, h) / smp > 2400 { smp *= 2 }
        let img: CGImage?
        if smp > 1 {
            let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: max(w, h) / smp]
            img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
        } else { img = CGImageSourceCreateImageAtIndex(src, 0, nil) }
        guard let b = img else { return nil }
        let t = tone(b)
        return .bmp(img: b, inv: t == "solid" ? nil : invert(b), photo: photo, tone: t)
    }

    private static func sha(_ s: String) -> String { Insecure.SHA1.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }

    // 남의 주소 그림은 기기에 한 장 남겨 둔다 — 배 위에는 인터넷이 없다 (옛 앱 dgCache)
    private static func fetch(_ url: String) async -> Data? {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("dg")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = dir.appendingPathComponent(sha(url))
        if let d = try? Data(contentsOf: f), !d.isEmpty { return d }
        guard let u = URL(string: url) else { return nil }
        var req = URLRequest(url: u, timeoutInterval: 30)
        req.setValue(Tiles.ua, forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        try? data.write(to: f)
        return data
    }

    // 주소 하나(https · data:) → 그림
    static func load(_ src: String) async -> Pic? {
        if let p = mem.object(forKey: src as NSString) { return p.p }
        var p: Pic? = nil
        if src.hasPrefix("data:image/svg") {
            let head = src.components(separatedBy: ",").first ?? "", body = String(src.drop(while: { $0 != "," }).dropFirst())
            let text = head.contains(";base64") ? Data(base64Encoded: body, options: .ignoreUnknownCharacters).flatMap { String(data: $0, encoding: .utf8) }
                                                : body.removingPercentEncoding
            p = text.flatMap { svg($0) }.map { .vec($0) }
        } else if src.hasPrefix("data:") {
            let body = String(src.drop(while: { $0 != "," }).dropFirst())
            if let d = Data(base64Encoded: body, options: .ignoreUnknownCharacters) {
                p = bitmap(d, src.hasPrefix("data:image/png") || src.hasPrefix("data:image/jpeg"))
            }
        } else if src.hasPrefix("http") {
            if let d = await fetch(src) { p = bitmap(d, src.hasPrefix("https")) }
        }
        if let p { mem.setObject(PicBox(p), forKey: src as NSString) }
        return p
    }

    // 기본 도면 하나 — side 면 측면도 (옛 dgSeedUrl(kind, key): kind==='side' ? side : plan)
    static func seed(_ key: String, side: Bool = false) async -> Pic? {
        guard let e = Dg.entry(key) else { return nil }
        let f = side ? "side" : "plan"
        if let plan = e[f] as? String, !plan.isEmpty { return await load(plan) }
        guard let s = e[f + "Svg"] as? String else { return nil }
        let mk = "seed:" + f + ":" + key
        if let p = mem.object(forKey: mk as NSString) { return p.p }
        guard let d = svg(s) else { return nil }
        let p = Pic.vec(d)
        mem.setObject(PicBox(p), forKey: mk as NSString)
        return p
    }

    // 옛 dgCacheSet — 앱 창고에 올린 도면을 기기에 복사해 둔다 (오프라인에서도 보이게)
    static func libSet(_ id: String, _ url: String) {
        if id.isEmpty || url.isEmpty { return }
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("dglib")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? url.write(to: dir.appendingPathComponent(sha(id)), atomically: true, encoding: .utf8)
    }

    // 공개 도면 그림 — dglibimg/<번호>.img. 한 번 받으면 기기에 남긴다 (옛 앱 dgCacheGet/Set)
    static func libSrc(_ id: String) async -> String? {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("dglib")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = dir.appendingPathComponent(sha(id))
        if let s = try? String(contentsOf: f, encoding: .utf8), !s.isEmpty { return s }
        let signed = await MainActor.run { Login.user != nil }
        if !signed { return nil }
        guard let d = try? await Firestore.firestore().collection("dglibimg").document(id).getDocument(),
              let img = d.data()?["img"] as? String, !img.isEmpty else { return nil }
        try? img.write(to: f, atomically: true, encoding: .utf8)
        return img
    }

    // 옛 앱 dgFromArr + dgShowSrc + dgFallback — 이 배 도면 기록(평면도 · 측면도 · 더 넣은 도면) → 그림
    //   기본 도면 ref 는 그 기록의 자리(id)를 따른다 — 측면도면 측면도 그림 (옛 dgSeedUrl(d.id, …))
    static func plan(_ rec: J) async -> Pic? {
        let small = rec.s("small"), ref = rec.s("ref") ?? ""
        let side = rec.id == "side"
        var main: Pic? = nil
        if let u = rec.s("url"), !u.isEmpty { main = await load(u) }
        else if let i = rec.s("img"), !i.isEmpty { main = await load(i) }
        else if ref == "seed" { main = await seed("first45", side: side) }
        else if ref.hasPrefix("seed:") { main = await seed(String(ref.dropFirst(5)), side: side) }
        else if ref.hasPrefix("lib:") { if let s = await libSrc(String(ref.dropFirst(4)).trimmingCharacters(in: .whitespaces)) { main = await load(s) } }
        if let main { return main }
        if let s = small, !s.isEmpty { return await load(s) }
        return nil
    }
}

private func flips(_ tone: String, _ look: String) -> Bool { (tone == "line" && look == "light") || (tone == "dark" && look != "light") }

private func invertHue(_ c: Int) -> Int {
    let r = Double((c >> 16) & 255), g = Double((c >> 8) & 255), b = Double(c & 255)
    func ch(_ a: Double, _ bb: Double, _ cc: Double) -> Int { Int(min(255, max(0, 255 - (a * r + bb * g + cc * b)))) }
    return (c & 0xFF000000) | (ch(-0.574, 1.43, 0.144) << 16) | (ch(0.426, 0.43, 0.144) << 8) | ch(0.426, 1.43, -0.856)
}
private func argb(_ c: Int) -> Color {
    Color(.sRGB, red: Double((c >> 16) & 255) / 255, green: Double((c >> 8) & 255) / 255, blue: Double(c & 255) / 255, opacity: Double((c >> 24) & 255) / 255)
}

// 그림을 상자에 맞춰 그린다 (contain). 적재표 도면은 폭에 꽉 맞춘다 — 상자 비율이 그림 비율과 같다.
struct PicView: View {
    let pic: Pic
    var alpha: Double = 1
    @ObservedObject private var store = Store.shared
    var body: some View {
        let look = store.theme
        Canvas { g, size in
            let k = min(size.width / pic.w, size.height / pic.h)
            let dw = pic.w * k, dh = pic.h * k
            let ox = (size.width - dw) / 2, oy = (size.height - dh) / 2
            var c = g
            c.opacity = alpha
            switch pic {
            case .bmp(let img, let inv, _, let tone):
                let use = flips(tone, look) ? (inv ?? img) : img
                c.draw(Image(decorative: use, scale: 1), in: CGRect(x: ox, y: oy, width: dw, height: dh))
            case .vec(let doc):
                c.translateBy(x: ox, y: oy); c.scaleBy(x: k, y: k)
                let flip = look == "light"          // 기본 도면은 투명 바탕 + 밝은 선 = line
                for e in doc.els {
                    c.stroke(Path(e.path), with: .color(argb(flip ? invertHue(e.stroke) : e.stroke)),
                             style: StrokeStyle(lineWidth: e.width, lineCap: e.roundCap ? .round : .butt, lineJoin: e.roundJoin ? .round : .miter, dash: e.dash ?? []))
                }
            }
        }
    }
}

// 옛 앱 SHAPE_STYLES — 벽 · 칸막이 · 점선 · 주의 · 표시
struct ShSt { let color: Int; let w: CGFloat; let dash: [CGFloat]? }
let SH_STYLES: [String: ShSt] = [
    "wall": ShSt(color: 0xDFE8F2, w: 2.4, dash: nil), "part": ShSt(color: 0x9FB3C8, w: 1.6, dash: nil),
    "dash": ShSt(color: 0x8FA3B8, w: 1.4, dash: [5, 4]), "warn": ShSt(color: 0xE0A94A, w: 2.0, dash: nil), "note": ShSt(color: 0x4AD9FF, w: 1.8, dash: nil)]

// ── 도면 손가락 — 두 손가락 확대 · 확대했을 때만 끌기 · 누름 (확대 전에는 끌면 화면이 넘어간다)
struct PlanTouch: UIViewRepresentable {
    let canPan: () -> Bool
    let onPinch: (CGFloat, CGPoint) -> Void
    let onPan: (CGSize) -> Void
    let onTap: (CGPoint) -> Void
    // 정비 화면 「도면 그리기」 — 켜져 있으면 한 손가락 끌기는 그리기로 간다 (0 시작 · 1 움직임 · 2 끝 · 3 취소)
    var drawing: () -> Bool = { false }
    var onDraw: ((Int, CGPoint) -> Void)? = nil
    func makeCoordinator() -> Co { Co(self) }
    func makeUIView(context: Context) -> UIView {
        let v = UIView(); v.backgroundColor = .clear
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Co.pan(_:)))
        pan.maximumNumberOfTouches = 1; pan.delegate = context.coordinator
        let pin = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Co.pinch(_:)))
        pin.delegate = context.coordinator
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Co.tap(_:)))
        v.addGestureRecognizer(pan); v.addGestureRecognizer(pin); v.addGestureRecognizer(tap)
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.me = self }
    @MainActor final class Co: NSObject, UIGestureRecognizerDelegate {
        var me: PlanTouch
        init(_ me: PlanTouch) { self.me = me }
        @objc func pan(_ g: UIPanGestureRecognizer) {
            if me.drawing(), let d = me.onDraw {
                let q = g.location(in: g.view)
                switch g.state {
                case .began:
                    // 끌기는 조금 움직인 뒤에 시작된다 — 처음 누른 자리로 되돌려 준다
                    let t = g.translation(in: g.view)
                    d(0, CGPoint(x: q.x - t.x, y: q.y - t.y)); d(1, q)
                case .changed: d(1, q)
                case .ended: d(2, q)
                default: d(3, q)
                }
                return
            }
            let t = g.translation(in: g.view); g.setTranslation(.zero, in: g.view)
            me.onPan(CGSize(width: t.x, height: t.y))
        }
        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            if g.state == .changed { me.onPinch(g.scale, g.location(in: g.view)); g.scale = 1 }
        }
        @objc func tap(_ g: UITapGestureRecognizer) {
            // 그리는 중에 그냥 누르면 — 움직이지 않은 끌기와 같다 (도형이면 지울지 묻는다)
            if me.drawing(), let d = me.onDraw { let q = g.location(in: g.view); d(0, q); d(2, q); return }
            me.onTap(g.location(in: g.view))
        }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            if g is UIPanGestureRecognizer { return me.drawing() || me.canPan() }
            return true
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { g.view === o.view }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy o: UIGestureRecognizer) -> Bool {
            !(g is UITapGestureRecognizer) && o.view is UIScrollView
        }
    }
}

/**
 * 적재표 도면. 칸을 누르면 그 칸의 물품 창이 열린다.
 */
struct StowPlan: View {
    let lockers: [J]
    let items: [J]
    let locked: Bool
    @ObservedObject private var store = Store.shared
    @StateObject private var shapes = RecList()
    @StateObject private var dg = RecList()
    @State private var pic: Pic? = nil
    @State private var ready = false
    // 옛 selected — 열어 둔 칸. 목록의 [이동] · [+ 추가] 도 이 칸을 연다 (StowMv)
    @ObservedObject private var mv = StowMv.shared
    @State private var askBox: MvAsk? = nil
    // 옛 zflash — 확대한 칸을 잠깐 반짝인다
    @State private var flashId: String? = nil
    @State private var pick: String? = nil     // "builtin" · "lib"
    @State private var tell: String? = nil
    // 확대 상태 — 옛 앱 mapZ {s,x,y}, 원점은 도면 왼쪽 위
    @State private var s: CGFloat = 1
    @State private var tx: CGFloat = 0
    @State private var ty: CGFloat = 0
    @State private var availW: CGFloat = 0
    // 옛 lkEdit — 칸 그리기 (LkEditView.swift)
    @ObservedObject private var lk = LkEdit.shared
    @ObservedObject private var drw = MrDraw.shared
    @State private var lkDrag: LkDrag? = nil
    @State private var lkNew: LkBox? = nil          // 새 수납칸 자리 — 이름 · 구역을 묻는다
    @State private var lkMenuId: LkId? = nil        // 옛 lkMenu
    @State private var shMenuId: LkId? = nil        // 옛 shMenu

    // 이 배 평면도 그림을 고른다 — 기록이 없고 칸이 전부 기본 칸이면 퍼스트45 (옛 앱 seedDgIfNeeded)
    private var planKey: String {
        let rec = dg.rows.first { $0.id == "plan" }
        let hasSide = dg.rows.contains { $0.id == "side" }
        let ids = Dg.seedIds()
        let seeded = rec == nil && !hasSide && !lockers.isEmpty && lockers.allSatisfy { ids.contains($0.id) }
        return (rec.map { JSONText.str($0.o) } ?? "") + "|" + (seeded ? "seed" : "")
    }

    private func clamp(_ W: CGFloat, _ H: CGFloat) {
        let pw = W * s, ph = H * s
        tx = pw <= W ? (W - pw) / 2 : min(0, max(W - pw, tx))
        ty = ph <= H ? (H - ph) / 2 : min(0, max(H - ph, ty))
    }
    private func zoomAt(_ mul: CGFloat, _ cx: CGFloat, _ cy: CGFloat, _ W: CGFloat, _ H: CGFloat) {
        let ns = min(6, max(1, s * mul)); if ns == s { return }
        let k = ns / s; tx = cx - (cx - tx) * k; ty = cy - (cy - ty) * k; s = ns; clamp(W, H)
    }
    private func focusTo(_ f: MvFocus?, _ W: CGFloat, _ H: CGFloat) {
        guard let f, W > 0, H > 0, let l = lockers.first(where: { $0.id == f.lid }) else { return }
        let wP = CGFloat(max(2, l.n("w") ?? 0)), hP = CGFloat(max(2, l.n("h") ?? 0))
        s = max(1.4, min(6, min(50 / wP, 50 / hP)))
        let cx = CGFloat(l.n("x") ?? 0) + wP / 2, cy = CGFloat(l.n("y") ?? 0) + hP / 2
        tx = W / 2 - (cx / 100) * W * s; ty = H / 2 - (cy / 100) * H * s
        clamp(W, H)
        mv.focus = nil
        flashId = f.lid
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { if flashId == f.lid { flashId = nil } }
    }
    // 칸 그리기 기능 → 도면 고르기는 편집 중일 때만 (옛 앱 lkCanEdit)
    private func canEdit() -> Bool {
        if locked { tell = I18n.t("지금은 보기 전용(편집 잠금)입니다.\n\n오른쪽 위 [보기 전용]을 눌러\n[편집 중]으로 바꾸시면 됩니다."); return false }
        return true
    }
    // 옛 lkCanEdit — 열어만 주고 이번 동작은 하지 않는다 (잠금은 흔들리는 배에서 잘못 건드리는 것을 막는 장치다)
    private func lkCanEdit() -> Bool {
        if !canEdit() { return false }
        if lk.lkLocked {
            Task { if await Say.ask(I18n.t("수납칸이 잠겨 있습니다.\n\n지금 잠금을 해제할까요?\n해제한 후 다시 시도해 주세요.\n(도구 모음의 자물쇠로도 잠그거나 해제할 수 있습니다)"), ok: I18n.t("잠금 해제")) { LkEdit.shared.setLock(false) } }
            return false
        }
        return true
    }
    private func shCanEdit() -> Bool {
        if !canEdit() { return false }
        if drw.locked {
            Task { if await Say.ask(I18n.t("도면 도형이 잠겨 있습니다.\n\n지금 잠금을 해제할까요?\n해제한 뒤 다시 시도해 주세요.\n(도구 막대의 자물쇠 버튼으로도 잠그거나 해제할 수 있습니다)"), ok: I18n.t("잠금 해제")) { MrDraw.shared.setLock(false) } }
            return false
        }
        return true
    }
    private var planNow: [J] { shapes.rows.filter { !$0.b("gone") && $0.s("map") != "side" } }
    private var allSh: [J] { shapes.rows.filter { !$0.b("gone") } }
    // 옛 map pointerdown · pointermove · pointerup — 빈 곳을 끌면 새 수납칸(도형), 칸을 끌면 이동, 오른쪽 아래 모서리는 크기
    private func lkEv(_ ph: Int, _ q: CGPoint, _ ox: CGFloat, _ mw: CGFloat, _ mh: CGFloat) {
        if mw <= 0 || mh <= 0 { return }
        let x = Double((q.x - ox - tx) / s / mw * 100), y = Double((q.y - ty) / s / mh * 100)
        if ph == 1 { lkDrag?.px = x; lkDrag?.py = y; return }
        if ph == 2 { guard var d = lkDrag else { return }; lkDrag = nil; d.px = x; d.py = y; lkFinish(d); return }
        if ph != 0 { lkDrag = nil; return }
        lkDrag = lkStart(x, y, mw, mh)
    }
    private func lkStart(_ x: Double, _ y: Double, _ mw: CGFloat, _ mh: CGFloat) -> LkDrag {
        let tol = Double(8 / s / mw * 100)
        // 그려 둔 도형을 눌렀는가? (도형 도구일 때만)
        if lk.tool != "locker", let sh = planNow.reversed().first(where: { shHit($0, x, y, tol) }) {
            let b = MrDraw.box(sh)
            let near = x > b.0 + b.2 - 4 && y > b.1 + b.3 - 4
            return LkDrag(mode: near ? "shSize" : "shMove", id: sh.id, x0: x, y0: y, ox: 0, oy: 0, ow: sh.n("w") ?? 0, oh: sh.n("h") ?? 0, px: x, py: y)
        }
        // ★ 수납칸을 먼저 본다. 도구가 선 · 네모 · 세모여도 마찬가지다
        if let l = lockers.last(where: { l in let b = LkEdit.box(l); return x >= b[0] && x <= b[0] + b[2] && y >= b[1] && y <= b[1] + b[3] }) {
            let b = LkEdit.box(l)
            let cw = Double(22 / s / mw * 100), ch = Double(22 / s / mh * 100)
            let nc = x > b[0] + b[2] - cw && y > b[1] + b[3] - ch
            return LkDrag(mode: nc ? "size" : "move", id: l.id, x0: x, y0: y, ox: b[0], oy: b[1], ow: b[2], oh: b[3], px: x, py: y)
        }
        return LkDrag(mode: lk.tool != "locker" ? "shape" : "new", id: nil, x0: x, y0: y, ox: 0, oy: 0, ow: 0, oh: 0, px: x, py: y)
    }
    private func shHit(_ sh: J, _ x: Double, _ y: Double, _ tol: Double) -> Bool {
        if sh.s("t") == "line" {
            let ax = sh.n("x") ?? 0, ay = sh.n("y") ?? 0, dx = sh.n("w") ?? 0, dy = sh.n("h") ?? 0
            let l2 = dx * dx + dy * dy
            let u = l2 > 0 ? min(1, max(0, ((x - ax) * dx + (y - ay) * dy) / l2)) : 0
            return hypot(x - (ax + dx * u), y - (ay + dy * u)) <= tol
        }
        let b = MrDraw.box(sh)
        return x >= b.0 && x <= b.0 + b.2 && y >= b.1 && y <= b.1 + b.3
    }
    private func lkFinish(_ d: LkDrag) {
        let moved = abs(d.px - d.x0) > 0.7 || abs(d.py - d.y0) > 0.7
        switch d.mode {
        case "shMove", "shSize":
            guard let sh = planNow.first(where: { $0.id == d.id }) else { return }
            if !moved { shMenuId = LkId(id: sh.id); return }      // ★ 톡 누르면 고치는 창
            if !shCanEdit() { return }
            let nx: J? = d.mode == "shMove" ? MrDraw.moved(sh, d.px - d.x0, d.py - d.y0) : MrDraw.sized(sh, d.ow + (d.px - d.x0), d.oh + (d.py - d.y0))
            guard let nx else { return }
            lk.push(lockers, allSh); store.put("shapes", nx)
        case "shape": shapeAdd(d)
        case "move", "size": lockerMove(d, moved)
        default:
            let r = MrDraw.rect(d.x0, d.y0, d.px, d.py)
            if r.2 < 1 || r.3 < 1 { return }      // 너무 작으면 실수로 본다
            lkNew = LkBox(r: [r.0, r.1, r.2, r.3])
        }
    }
    // 옛 shAdd(lkTool, …, 'plan', shStyle) — 선은 한쪽만 길어도 된다. 네모 · 세모는 양쪽 다
    private func shapeAdd(_ d: LkDrag) {
        if !shCanEdit() { return }
        let w = d.px - d.x0, h = d.py - d.y0
        if lk.tool == "line" { if abs(w) < 1 && abs(h) < 1 { return } } else { if abs(w) < 1 || abs(h) < 1 { return } }
        lk.push(lockers, allSh)
        var sty: String = "wall"
        if SH_STYLES[drw.style] != nil { sty = drw.style }
        var o: [String: Any] = [:]
        o["id"] = MrDraw.newId(allSh); o["t"] = lk.tool; o["map"] = "plan"; o["s"] = sty
        o["x"] = LkEdit.r1(d.x0); o["y"] = LkEdit.r1(d.y0); o["w"] = LkEdit.r1(w); o["h"] = LkEdit.r1(h)
        store.put("shapes", J(o: o))
    }
    private func lockerMove(_ d: LkDrag, _ moved: Bool) {
        if !moved { lkMenuId = d.id.map { LkId(id: $0) }; return }      // 거의 안 움직였으면 누른 것 — 칸 메뉴
        if !lkCanEdit() { return }
        guard let l = lockers.first(where: { $0.id == d.id }) else { return }
        let fin: [Double]
        if d.mode == "move" {
            let r = LkEdit.snap([d.ox + (d.px - d.x0), d.oy + (d.py - d.y0), d.ow, d.oh], d.id, "move", lockers)
            fin = [r[0], r[1], d.ow, d.oh]
        } else {
            let r = LkEdit.snap([d.ox, d.oy, d.ow + (d.px - d.x0), d.oh + (d.py - d.y0)], d.id, "size", lockers)
            fin = [d.ox, d.oy, r[2], r[3]]
        }
        let lks = lockers, sh = allSh
        Task {
            if !(await LkEdit.overlapOk(fin, d.id, lks)) { return }
            LkEdit.shared.push(lks, sh); Store.shared.put("lockers", LkEdit.withBox(l, fin))
        }
    }
    // 끄는 중이면 그 도형 · 칸은 옮긴 · 늘린 모양으로 미리 보인다 (저장은 손을 뗄 때)
    private func lkShapes(_ plan: [J]) -> [J] {
        guard let d = lkDrag, d.mode == "shMove" || d.mode == "shSize" else { return plan }
        return plan.map { sh in
            if sh.id != d.id { return sh }
            if d.mode == "shMove" { return MrDraw.moved(sh, d.px - d.x0, d.py - d.y0) }
            return MrDraw.sized(sh, d.ow + (d.px - d.x0), d.oh + (d.py - d.y0)) ?? sh
        }
    }
    private func lkBoxes() -> [J] {
        guard let d = lkDrag, d.mode == "move" || d.mode == "size" else { return lockers }
        return lockers.map { l in
            if l.id != d.id { return l }
            if d.mode == "move" {
                let nx = min(max(0, d.ox + (d.px - d.x0)), 100 - d.ow), ny = min(max(0, d.oy + (d.py - d.y0)), 100 - d.oh)
                return LkEdit.withBox(l, [nx, ny, d.ow, d.oh])
            }
            let nw = min(max(1, d.ow + (d.px - d.x0)), 100 - d.ox), nh = min(max(1, d.oh + (d.py - d.y0)), 100 - d.oy)
            return LkEdit.withBox(l, [d.ox, d.oy, nw, nh])
        }
    }
    // 옛 #lkGhost — 새로 그리는 자리 (점선 테두리 · 옅은 바탕)
    private func lkGhost(_ g: GraphicsContext, _ size: CGSize, _ look: String) {
        guard let d = lkDrag, d.mode == "new" || d.mode == "shape" else { return }
        let r = MrDraw.rect(d.x0, d.y0, d.px, d.py)
        let kx = size.width / 100, ky = size.height / 100
        let rr = CGRect(x: CGFloat(r.0) * kx, y: CGFloat(r.1) * ky, width: CGFloat(r.2) * kx, height: CGFloat(r.3) * ky)
        let gc = OldColor.of(0x9CC6E8, look)      // 옛 마지막 #lkGhost{2px dashed #9CC6E8; 바탕 rgba(156,198,232,.14)}
        g.fill(Path(rr), with: .color(gc.opacity(0.14)))
        g.stroke(Path(rr), with: .color(gc), style: StrokeStyle(lineWidth: 2 / s, dash: [5 / s, 4 / s]))
    }
    // 옛 lkAdd — 가까운 칸 · 가장자리에 붙이고, 겹치면 묻는다
    private func lockerAdd(_ r0: [Double], _ v: [String: String]) {
        if !lkCanEdit() { return }
        let r = LkEdit.snap(r0, nil, "new", lockers)
        let lks = lockers, sh = allSh
        Task {
            if !(await LkEdit.overlapOk(r, nil, lks)) { return }
            LkEdit.shared.push(lks, sh)
            let zone: String = v["zone"] ?? ""
            let label: String = v["label"] ?? ""
            var o: [String: Any] = [:]
            o["id"] = LkEdit.newId(lks); o["zone"] = zone; o["label"] = label
            o["x"] = r[0]; o["y"] = r[1]; o["w"] = r[2]; o["h"] = r[3]
            Store.shared.put("lockers", J(o: o))
        }
    }
    // 옛 lkMenu 의 저장 — 이름 · 구역 · 모양 · 층 · 종류 · 크기
    private func lockerEdit(_ l: J, _ v: [String: String]) {
        if !lkCanEdit() { return }
        var m = l.o
        m["label"] = v["label"]; m["zone"] = v["zone"]; m["shape"] = v["shape"]
        if v["deck"] == "2" { m["deck2"] = true } else { m.removeValue(forKey: "deck2") }
        if v["kind"] == "wall" { m["wall"] = true } else { m.removeValue(forKey: "wall") }
        let k = Double(v["size"] ?? "1") ?? 1
        let lks = lockers, sh = allSh
        Task {
            var x = J(o: m)
            if k != 1 {
                if let r = LkEdit.scaled(l, k), await LkEdit.overlapOk(r, l.id, lks) { x = LkEdit.withBox(x, r) }
                else { Say.tell(I18n.t("크기를 바꾸지 못했습니다.\n\n옆 칸과 겹치거나 도면 밖으로 나갑니다."), kind: "bad") }
            }
            LkEdit.shared.push(lks, sh); Store.shared.put("lockers", x)
        }
    }
    // 옛 lkDelete — 안에 든 물품은 절대 지우지 않는다 (미배치로 남는다)
    private func lockerDel(_ l: J, _ n: Int) {
        if !lkCanEdit() { return }
        let nm = I18n.t(l.s("label") ?? "")
        var msg: String = I18n.tsub("'{name}' 칸을 지울까요?", ["name": nm])
        if n > 0 {
            msg += "\n\n" + I18n.tsub("안에 든 물품 {n}개는 지워지지 않고 '미배치'로 남습니다.", ["n": n])
            msg += "\n" + I18n.t("나중에 '이동'으로 다른 칸에 옮기시면 됩니다.")
        }
        let lks = lockers, sh = allSh
        Task {
            if !(await Say.ask(msg, ok: I18n.t("삭제"), warn: true)) { return }
            LkEdit.shared.push(lks, sh); Store.shared.purge("lockers", [l])
            if StowMv.shared.open == l.id { StowMv.shared.open = nil }
        }
    }

    var body: some View {
        let look = store.theme
        let plan = shapes.rows.filter { !$0.b("gone") && $0.s("map") != "side" }
        let drawn = !lockers.isEmpty || !plan.isEmpty
        var counts: [String: Int] = [:]
        for it in items { if let l = it.s("lockerId") { counts[l, default: 0] += 1 } }
        let key = planKey
        let openId = mv.open
        let mvFrom = mv.pick.flatMap { p in items.first { $0.id == p } }.flatMap { $0.s("parentId") == nil ? $0.s("lockerId") : nil }
        return VStack(spacing: 0) {
            // 옛 #mvBanner — 「<b>이름</b> — 넣을 칸을 도면에서 눌러 주세요」 [취소]
            if let pid = mv.pick {
                let it = items.first { $0.id == pid }
                HStack(spacing: 8) {
                    Group {
                        if let it {
                            let parts = I18n.t("<b>{name}</b> — 넣을 칸을 도면에서 눌러 주세요").components(separatedBy: "{name}")
                            let pre = (parts.first ?? "").replacingOccurrences(of: "<b>", with: "").replacingOccurrences(of: "</b>", with: "")
                            let post = (parts.count > 1 ? parts[1] : "").replacingOccurrences(of: "<b>", with: "").replacingOccurrences(of: "</b>", with: "")
                            Text(pre) + Text(mv.nameOf(it)).bold().foregroundColor(OldColor.of(0xD8F5E6, look)) + Text(post)
                        } else { Text(I18n.t("옮길 칸을 도면에서 눌러 주세요")) }
                    }
                    .font(.bt(size: 14)).foregroundStyle(OldColor.of(0x8FE0B4, look)).multilineTextAlignment(.center)
                    Button(I18n.t("취소")) { mv.cancel() }.buttonStyle(.mr)
                }
                .frame(maxWidth: .infinity).padding(.horizontal, 12).padding(.vertical, 11)
                .background(OldColor.of(0x122A1E, look), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(OldColor.of(0x2E6B4C, look), lineWidth: 1))
                .padding(.horizontal, 14).padding(.top, 10)
            }
            Color.clear.frame(height: 0).background(GeometryReader { g in
                Color.clear.onAppear { availW = g.size.width }.onChange(of: g.size.width) { availW = $0 }
            })
            if ready && pic == nil && !drawn {
                // 옛 앱 #fpNone — 이 배의 평면도가 아직 없습니다 + 고르는 길
                VStack(spacing: 0) {
                    Text(I18n.t("이 배의 평면도가 아직 없습니다.")).foregroundStyle(OldColor.of(0x8A97A8, look)).multilineTextAlignment(.center)
                    VStack(spacing: 8) {
                        if !locked {
                            Button { if canEdit() { pick = "builtin" } } label: { Text(I18n.t("기본 도면에서 선택")).frame(maxWidth: .infinity, minHeight: 46) }
                                .buttonStyle(.ok)
                        }
                        Button { if canEdit() { pick = "lib" } } label: { Text(I18n.t("공개 도면에서 선택")).frame(maxWidth: .infinity, minHeight: 46) }
                            .buttonStyle(.mr)
                    }.frame(maxWidth: 280).padding(.top, 14)
                }
                .frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.vertical, 60)
            } else {
                let cw = max(0, availW - 32)
                let mw = min(420, cw)
                let mh: CGFloat = pic.map { mw * ($0.h / max(1, $0.w)) } ?? 205
                let ox = (cw - mw) / 2
                ZStack(alignment: .topLeading) {
                    // 도면 (#map) — 확대는 왼쪽 위를 원점으로
                    ZStack(alignment: .topLeading) {
                        // 도면 그림 (#fp)
                        if let p = pic {
                            PicView(pic: p, alpha: p.photo ? 0.94 : 1)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .shadow(color: p.photo ? .black.opacity(0.6) : .clear, radius: p.photo ? 7.5 : 0, y: p.photo ? 4 : 0)
                        }
                        // 그려 둔 도형 (#shLayer) — 0~100 좌표, 선 굵기는 화면 px
                        Canvas { g, size in drawShapeList(g, size, lkShapes(plan), look, edit: lk.on && !locked); lkGhost(g, size, look) }
                        // 수납칸 (.box)
                        ForEach(lkBoxes()) { l in
                            LockerBox(l: l, n: counts[l.id] ?? 0, sel: openId == l.id, look: look, mw: mw, mh: mh,
                                      mv: mv.pick != nil, from: mv.pick != nil && mvFrom == l.id, flash: flashId == l.id,
                                      edit: lk.on && !locked, lkon: lkDrag.map { ($0.mode == "move" || $0.mode == "size") && $0.id == l.id } ?? false)
                        }
                        // 방위 표시 (.mark) — 도면이 없으면 숨긴다 (#map.nodg .mark)
                        if pic != nil { Marks(look: look, mw: mw, mh: mh) }
                    }
                    .frame(width: mw, height: mh, alignment: .topLeading)
                    .scaleEffect(s, anchor: .topLeading)
                    .offset(x: ox + tx, y: ty)
                    .allowsHitTesting(false)
                    PlanTouch(canPan: { s > 1 },
                              onPinch: { k, m in zoomAt(k, m.x - ox, m.y, mw, mh) },
                              onPan: { d in tx += d.width; ty += d.height; clamp(mw, mh) },
                              onTap: { q in
                                  // 누른 자리 → 도면 % 자리 → 위에 있는 칸부터
                                  if mw > 0 && mh > 0 {
                                      let px = Double((q.x - ox - tx) / s / mw * 100), py = Double((q.y - ty) / s / mh * 100)
                                      if let l = lockers.last(where: { l in
                                          let x = l.n("x") ?? 0, y = l.n("y") ?? 0
                                          return px >= x && px <= x + (l.n("w") ?? 0) && py >= y && py <= y + (l.n("h") ?? 0)
                                      }) {
                                          // 옛 mvHit — 도면에서 넣을 칸을 고르는 중이면 칸 차림을 열지 않고 옮긴다
                                          if mv.pick != nil { if let bx = mv.hit(l.id, items, lockers) { askBox = MvAsk(lid: l.id, boxes: bx) } }
                                          else { mv.open = l.id }
                                      }
                                  }
                              },
                              // ★ 칸 그리기 중 — 끌기 · 누르기는 그리기로 간다
                              drawing: { LkEdit.shared.on },
                              onDraw: { ph, q in lkEv(ph, q, ox, mw, mh) })
                        .frame(width: cw, height: mh)
                    // [+][−][⤢] — 옛 앱 .mapzoom 오른쪽 위 (42×42)
                    VStack(spacing: 5) {
                        ZoomBtn(label: "+", desc: I18n.t("확대"), look: look) { zoomAt(1.5, mw / 2, mh / 2, mw, mh) }
                        ZoomBtn(label: "−", desc: I18n.t("축소"), look: look) { zoomAt(1 / 1.5, mw / 2, mh / 2, mw, mh) }
                        if s > 1 { ZoomBtn(label: "⤢", desc: I18n.t("원래대로"), look: look) { s = 1; tx = 0; ty = 0 } }
                    }
                    .offset(x: 6)
                    .frame(width: cw, alignment: .topTrailing)
                }
                .frame(width: cw, height: mh, alignment: .topLeading)
                .modifier(ClipIf(on: s > 1))
                // 옛 mapFocusLocker — 칸이 화면 절반쯤 되게. 아주 작은 칸도 너무 크게 키우지 않는다
                .onChange(of: mv.focus) { f in focusTo(f, mw, mh) }
                .onAppear { focusTo(mv.focus, mw, mh) }
                .padding(.leading, 16).padding(.trailing, 16).padding(.top, 10).padding(.bottom, 16)
                // 옛 앱 #hint
                let base = OldColor.of(0x9DB3C6, look)
                VStack(spacing: 0) {
                    if lk.on { LkHint(look: look) } else {
                    (Text(I18n.t("칸 누르기") + " · ").foregroundColor(base)
                     + Text(I18n.t("청록색 칸 = 물품 있음")).foregroundColor(OldColor.of(0xA8ECD1, look)) + Text(" · ").foregroundColor(base)
                     + Text(I18n.t("점선=벽면·선반")).foregroundColor(OldColor.of(0xC6DEEE, look)) + Text(" · ").foregroundColor(base)
                     + Text(I18n.t("연보라=2층(갑판)")).foregroundColor(OldColor.of(0xDAD6F5, look)))
                        .font(.bt(size: 11)).lineSpacing(11 * 0.7).multilineTextAlignment(.center)
                    }
                    // 평면도 없이 칸만 그려 둔 배 — 도면 고르는 길을 한 줄로 남긴다 (옛 앱 fpNoneSync)
                    if ready && pic == nil {
                        HStack {
                            Text(I18n.t("평면도 없이 그리는 중입니다.")).font(.bt(size: 11)).foregroundStyle(base)
                            if !locked { Button(I18n.t("도면 선택")) { if canEdit() { pick = "builtin" } }.buttonStyle(.borderless) }
                        }.padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity).padding(.horizontal, 12).padding(.vertical, 8)
            }
        }
        .onAppear { shapes.watch(store.boat?.id, "shapes"); dg.watch(store.boat?.id, "dgimgs") }
        .onChange(of: store.cur) { _ in shapes.watch(store.boat?.id, "shapes"); dg.watch(store.boat?.id, "dgimgs") }
        .task(id: key) {
            ready = false
            let rec = dg.rows.first { $0.id == "plan" }
            let got: Pic?
            if let rec { got = await PicLoad.plan(rec) }
            else if key.hasSuffix("|seed") { got = await PicLoad.seed("first45") }
            else { got = nil }
            if Task.isCancelled { return }
            pic = got; ready = true
            s = 1; tx = 0; ty = 0
        }
        // ★ 옛 #panel 은 마지막 판에서 창이 아니라 「화면」 이다 (SCREEN_IDS · screenPush): 탭 내용 자리에 통째로 들어오고,
        //   머리줄 이름 = 열 때의 .pl 글(칸 이름, 상자로 바로 열면 「📦 상자」), 머리줄 ← 로 닫는다 (body.panelfull)
        .fullScreenCover(isPresented: Binding(get: { mv.open != nil && lockers.contains { $0.id == mv.open } }, set: { if !$0 { mv.open = nil; mv.inBox = nil } })) {
            if let l = lockers.first(where: { $0.id == mv.open }) {
                LockerScreen(l: l, items: items, lockers: lockers, locked: locked, inBox: mv.inBox) { mv.open = nil; mv.inBox = nil }
                    .modifier(LookRoot(theme: store.theme, size: store.size))
            }
        }
        .sheet(item: $lkNew) { b in
            LkFormSheet(edit: nil, n: 0, zones: LkEdit.zoneOrder(lockers), onDel: {}) { v in if let v { lockerAdd(b.r, v) } }
        }
        .sheet(item: $lkMenuId) { b in
            if let l = lockers.first(where: { $0.id == b.id }) {
                let n = items.filter { $0.s("lockerId") == l.id }.count
                LkFormSheet(edit: l, n: n, zones: LkEdit.zoneOrder(lockers), onDel: { lockerDel(l, n) }) { v in if let v { lockerEdit(l, v) } }
            }
        }
        .sheet(item: $shMenuId) { b in
            if let sh = planNow.first(where: { $0.id == b.id }) {
                ShFormSheet(sh: sh, onDel: { if shCanEdit() { lk.push(lockers, allSh); store.purge("shapes", [sh]) } }) { st in
                    if let st, st != sh.s("s"), shCanEdit() { lk.push(lockers, allSh); store.put("shapes", sh.with(["s": st])) }
                }
            }
        }
        .sheet(item: $askBox) { a in
            MvAskBox(ask: a, items: items, lockers: lockers) { askBox = nil }.modifier(LookRoot(theme: store.theme, size: store.size))
        }
        .fullScreenCover(isPresented: Binding(get: { pick != nil }, set: { if !$0 { pick = nil } })) {
            DgPick(kind: pick ?? "builtin") { pick = nil }.modifier(LookRoot(theme: store.theme, size: store.size))
        }
        .alert("", isPresented: Binding(get: { tell != nil }, set: { if !$0 { tell = nil } })) {
            Button(I18n.t("확인")) { tell = nil }
        } message: { Text(tell ?? "") }
    }
}


// 옛 앱 shSvg — 그려 둔 도형 (0~100 좌표, 선 굵기는 화면 px). 적재표 · 정비 도면이 같이 쓴다
// edit — 옛 #map.lkedit #shLayer line{stroke-width:3} (그리는 중에는 선이 굵어져 잡기 쉽다)
func drawShapeList(_ g: GraphicsContext, _ size: CGSize, _ plan: [J], _ look: String, edit: Bool = false) {
    let kx = size.width / 100, ky = size.height / 100
    for sh in plan {
        let st = SH_STYLES[sh.s("s") ?? ""] ?? SH_STYLES["wall"]!
        let x = CGFloat(sh.n("x") ?? 0), y = CGFloat(sh.n("y") ?? 0), w = CGFloat(sh.n("w") ?? 0), h = CGFloat(sh.n("h") ?? 0)
        let style = StrokeStyle(lineWidth: st.w, dash: st.dash ?? [])
        let col = OldColor.of(st.color, look), fill = OldColor.of(0xFFFFFF, 0.045, look)
        let r = CGRect(x: min(x, x + w) * kx, y: min(y, y + h) * ky, width: abs(w) * kx, height: abs(h) * ky)
        switch sh.s("t") {
        case "line":
            var p = Path(); p.move(to: CGPoint(x: x * kx, y: y * ky)); p.addLine(to: CGPoint(x: (x + w) * kx, y: (y + h) * ky))
            g.stroke(p, with: .color(col), style: edit ? StrokeStyle(lineWidth: 3, dash: st.dash ?? []) : style)
        case "rect":
            g.fill(Path(r), with: .color(fill)); g.stroke(Path(r), with: .color(col), style: style)
        case "tri":
            var p = Path(); p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath()
            g.fill(p, with: .color(fill)); g.stroke(p, with: .color(col), style: style)
        default: break
        }
    }
}

// 확대했을 때만 테두리 밖을 자른다 (옛 앱 #mapWrap overflow)
struct ClipIf: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { if on { content.clipped() } else { content } }
}

private func lkColors(_ deck2: Bool, _ wall: Bool, _ has: Bool, _ sel: Bool, _ look: String) -> (Color, Color, Color) {
    // 테두리 — .b-n/.b-w 하늘빛 .55 · .b-2 라벤더 .66 · .has → .b-n.has .62 · .b-2.has .72 · (.b-w.has 는 옛 앱 그대로 글자색을 물려받는다)
    let border: Color = has && deck2 ? OldColor.of(0xB2AAE2, 0.72, look) : has && !wall ? OldColor.of(0x96C4E8, 0.62, look)
        : has ? OldColor.of(0xD6E2EC, look) : deck2 ? OldColor.of(0xB2AAE2, 0.66, look) : OldColor.of(0x96C4E8, 0.55, look)
    let bg: Color = sel && has ? OldColor.of(0xA0F0D2, 0.30, look) : sel ? OldColor.of(0xFFFFFF, 0.16, look) : has ? OldColor.of(0x5AC4A4, 0.26, look) : .clear
    let label: Color = sel ? OldColor.of(0xFFFFFF, look) : has ? OldColor.of(0xB6EDD6, look) : deck2 ? OldColor.of(0xB9B4E4, look) : OldColor.of(0x9FC2DC, look)
    return (border, bg, label)
}

private struct LockerBox: View {
    let l: J, n: Int, sel: Bool, look: String, mw: CGFloat, mh: CGFloat
    var mv = false, from = false, flash = false
    // 옛 #map.lkedit .box — 점선 1px rgba(156,198,232,.55) 바깥 테두리 · 잡은 칸(.lkon) 2px #9CC6E8 ·
    //   오른쪽 아래 크기 손잡이(::after 16×16 · -6 · #9CC6E8 · 테두리 2px #071522 · 모서리 4, 칸 overflow 에 잘려 10×10 만 보인다)
    var edit = false, lkon = false
    @State private var flashOn = false
    var body: some View {
        let x = CGFloat(l.n("x") ?? 0), y = CGFloat(l.n("y") ?? 0), w = CGFloat(l.n("w") ?? 0), h = CGFloat(l.n("h") ?? 0)
        let shape = l.s("shape") == "circ" || l.s("shape") == "tri" ? l.s("shape")! : "rect"
        let wall = l.b("wall"), deck2 = l.b("deck2"), has = n > 0
        let cs = lkColors(deck2, wall, has, sel, look)
        let border = cs.0, bg = cs.1, label = cs.2
        let inset = OldColor.of(0x78E0BC, 0.55, look), white = OldColor.of(0xFFFFFF, look)
        let bw = mw * w / 100, bh = mh * h / 100
        ZStack {
            Canvas { g, size in
                func outline(_ inflate: CGFloat) -> Path {
                    let r = CGRect(x: -inflate, y: -inflate, width: size.width + 2 * inflate, height: size.height + 2 * inflate)
                    return shape == "circ" ? Path(ellipseIn: r) : Path(roundedRect: r, cornerRadius: max(0, 3 + inflate))
                }
                var c = g
                // 세모 칸은 옛 앱 clip-path 그대로 — 네모 칸을 세모로 잘라 낸다
                if shape == "tri" {
                    var t = Path(); t.move(to: CGPoint(x: size.width / 2, y: 0)); t.addLine(to: CGPoint(x: size.width, y: size.height))
                    t.addLine(to: CGPoint(x: 0, y: size.height)); t.closeSubpath()
                    c.clip(to: t)
                }
                let b: CGFloat = 1.6
                c.fill(outline(0), with: .color(bg))
                // 테두리 1.6px (벽면·선반은 점선)
                c.stroke(outline(-b / 2), with: .color(border), style: StrokeStyle(lineWidth: b, dash: wall ? [b * 3, b * 3] : []))
                if has { c.stroke(outline(-b - 0.5), with: .color(inset), lineWidth: 1) }
                if sel { c.stroke(outline(2), with: .color(white), lineWidth: 2) }   // 흰 테두리 2px · 1px 띄워서
                // 옛 #map.mvpick .box — 고를 수 있는 칸은 초록 점선, 지금 들어 있는 칸은 금빛 실선 + 옅은 금빛 바탕
                if mv && from { c.fill(outline(0), with: .color(OldColor.of(0xD9AE63, 0x22 / 255.0, look))); c.stroke(outline(-1), with: .color(OldColor.of(0xD9AE63, look)), lineWidth: 2) }
                else if mv { c.stroke(outline(-1), with: .color(OldColor.of(0x3E8F68, look)), style: StrokeStyle(lineWidth: 2, dash: [4, 3])) }
                // 옛 .zflash — 안쪽 흰 테두리
                if flash && flashOn { c.stroke(outline(-1.5), with: .color(white), lineWidth: 3) }
                if edit {
                    let hr = CGRect(x: size.width - 10, y: size.height - 10, width: 16, height: 16)
                    c.fill(Path(roundedRect: hr, cornerRadius: 4), with: .color(OldColor.of(0x9CC6E8, look)))
                    c.stroke(Path(roundedRect: hr.insetBy(dx: 1, dy: 1), cornerRadius: 3), with: .color(OldColor.of(0x071522, look)), lineWidth: 2)
                }
            }
            Text((l.s("label") ?? "") + (n > 0 ? " (\(n))" : "") + (mv && from ? " ←" : ""))
                .font(.bt(size: 6.4)).foregroundStyle(mv && from ? OldColor.of(0xD9AE63, look) : label).lineLimit(1).fixedSize()
                .shadow(color: .black, radius: 1.5, x: 0, y: 1)
                .padding(.top, shape == "tri" ? bh * 0.4 : 1).padding(.horizontal, 1).padding(.bottom, 1)
                .frame(width: bw, height: bh)
        }
        .frame(width: bw, height: bh)
        .clipped()
        .overlay {
            // outline 은 칸 바깥에 그린다 (세모 칸은 clip-path 에 같이 잘린다)
            if edit && shape != "tri" {
                let w0: CGFloat = lkon ? 2 : 1
                let col = lkon ? OldColor.of(0x9CC6E8, look) : OldColor.of(0x9CC6E8, 0.55, look)
                let st = StrokeStyle(lineWidth: w0, dash: lkon ? [] : [3, 3])
                if shape == "circ" { Ellipse().stroke(col, style: st).padding(-w0 / 2) }
                else { RoundedRectangle(cornerRadius: 3 + w0 / 2).stroke(col, style: st).padding(-w0 / 2) }
            }
        }
        .offset(x: mw * x / 100, y: mh * y / 100)
        .task(id: flash) {
            guard flash else { flashOn = false; return }
            for _ in 0..<3 { flashOn = true; try? await Task.sleep(nanoseconds: 350_000_000); flashOn = false; try? await Task.sleep(nanoseconds: 350_000_000) }
        }
    }
}

// 옛 앱 .mark — ▲ 선수 · 선미 ▼ · 좌현 · 우현 · ── 2층 (갑판) ──
private struct Marks: View {
    let look: String, mw: CGFloat, mh: CGFloat
    var body: some View {
        let c = OldColor.of(0x4A8AB5, look)
        ZStack(alignment: .topLeading) {
            Text(I18n.t("▲ 선수")).font(.bt(size: 9)).foregroundStyle(c).fixedSize()
                .frame(width: mw, alignment: .center).offset(y: -2)
            Text(I18n.t("선미 ▼")).font(.bt(size: 9)).foregroundStyle(c).fixedSize()
                .frame(width: mw, height: mh, alignment: .bottom).offset(y: 15)
            Text(I18n.t("좌현")).font(.bt(size: 9)).foregroundStyle(c).fixedSize()
                .rotationEffect(.degrees(-90)).offset(x: -5, y: mh * 0.48)
            Text(I18n.t("우현")).font(.bt(size: 9)).foregroundStyle(c).fixedSize()
                .rotationEffect(.degrees(90)).frame(width: mw, alignment: .trailing).offset(x: 5, y: mh * 0.48)
            Text(I18n.t("── 2층 (갑판) ──")).font(.bt(size: 8)).kerning(2).foregroundStyle(OldColor.of(0x6A4A9A, look)).fixedSize()
                .frame(width: mw, alignment: .center).offset(y: mh * 0.82)
        }
        .frame(width: mw, height: mh, alignment: .topLeading)
    }
}

private struct ZoomBtn: View {
    let label: String, desc: String, look: String, act: () -> Void
    var body: some View {
        Button(action: act) {
            Text(label).font(.bt(size: 17, weight: .bold)).foregroundStyle(OldColor.of(0xD6E2EC, look))
                .frame(width: 42, height: 42)
                .background(OldColor.of(0x081521, 0.82, look), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(OldColor.of(0x1B2E3E, look), lineWidth: 1))
        }.buttonStyle(.plain).accessibilityLabel(desc)
    }
}

// ── 칸 물품 창 — 옛 앱 openLocker · renderPanelItems · openBox
// 옛 screenPush — 머리줄 이름은 화면이 뜰 때 한 번 정한다(그 뒤 상자로 들어가도 그대로). 머리줄 ← 는 닫기
struct LockerScreen: View {
    let l: J, items: [J], lockers: [J], locked: Bool
    let onClose: () -> Void
    @State private var title: String
    init(l: J, items: [J], lockers: [J], locked: Bool, inBox: String?, onClose: @escaping () -> Void) {
        self.l = l; self.items = items; self.lockers = lockers; self.locked = locked; self.onClose = onClose
        let bx = inBox.flatMap { b in items.first { $0.id == b } }
        _title = State(initialValue: bx != nil ? "📦 " + (bx!.s("name") ?? "") : I18n.t(l.s("label") ?? ""))
    }
    var body: some View {
        NavigationStack {
            LockerPanel(l: l, items: items, lockers: lockers, locked: locked, onClose: onClose)
                .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button { onClose() } label: { Image(systemName: "chevron.left") }.accessibilityLabel(I18n.t("뒤로"))
                    }
                }
        }
    }
}

struct LockerPanel: View {
    let l: J, items: [J], lockers: [J], locked: Bool
    let onClose: () -> Void
    @ObservedObject private var store = Store.shared
    @ObservedObject private var mv = StowMv.shared
    @State private var open: String? = nil
    @State private var edit: J? = nil
    @State private var isNew = false
    @State private var freshId: Int64 = 0      // 새 물품 칸 — 넣을 때마다 새 번호 (처음 번호는 onAppear 에서)

    var body: some View {
        let inBox = mv.inBox
        let look = store.theme
        let box = inBox.flatMap { b in items.first { $0.id == b } }
        let list = sortItems(box != nil ? items.filter { $0.s("parentId") == inBox } : items.filter { $0.s("lockerId") == l.id && $0.s("parentId") == nil }, mv.sort)   // 옛 renderPanelItems — 지금 고른 줄 세우기
        let zl = I18n.t(l.s("zone") ?? "") + " · " + I18n.t(l.s("label") ?? "")
        let stray = items.filter { x in guard let k = x.s("lockerId") else { return true }; return !lockers.contains { $0.id == k } }.count
        VStack(alignment: .leading, spacing: 0) {
            // 옛 #panel .ph — [←](상자 안일 때만) · .pz(10.5px 600 .12em #9DB3C6) · .x(20px #B8CADA, 44×44) · 아래 선 .06
            //   화면으로 열리면(body.panelfull) .pl 은 머리줄 이름으로 올라가 여기서는 감추고, 위 여백은 0
            HStack(spacing: 10) {
                if box != nil {
                    Button { mv.inBox = nil; open = nil } label: {
                        Text("←").font(.bt(size: 20)).foregroundStyle(OldColor.of(0xB8CADA, look)).padding(.horizontal, 9).padding(.vertical, 3)
                    }.buttonStyle(.plain)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(box != nil ? zl : I18n.t(l.s("zone") ?? "") + " · " + I18n.t(l.b("deck2") ? "2층" : "1층"))
                        .font(.bt(size: 10.5, weight: .semibold)).tracking(1.26).foregroundStyle(OldColor.of(0x9DB3C6, look))
                }
                Spacer()
                Button(action: onClose) {
                    Text("×").font(.bt(size: 20)).foregroundStyle(OldColor.of(0xB8CADA, look)).frame(minWidth: 44, minHeight: 44)
                }.buttonStyle(.plain)
            }.padding(.bottom, 12)
            Rectangle().fill(OldColor.of(0xFFFFFF, 0.06, look)).frame(height: 1)
            if mv.pickOn { Text(I18n.tsub("{n}개 선택", ["n": mv.pickSet.count])).bold().padding(.vertical, 6) }
            List {
                // ★ 옛 #panel .pform — 아무것도 안 고칠 때는 목록 맨 위 제자리 (잠금 · 고르기 때는 감춘다)
                if !locked && !mv.pickOn && edit == nil {
                    PForm(e: fresh(box), all: items, isNew: true, incard: false) { freshId = Store.newNumId() }
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                }
                if list.isEmpty {
                    Text(I18n.t("등록된 물품 없음")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x2A4A6A, look))
                        .frame(maxWidth: .infinity).padding(.top, 14).listRowBackground(Color.clear)
                }
                ForEach(list) { it in
                    // ★ 옛 pformPlace — 고치는 중이면 물품 칸이 그 물품 카드 안으로 옮겨 간다 (.pform.incard · .it.editing)
                    let ed = !locked && edit?.id == it.id
                    ItemRow(it: it, child: false, opened: open == it.id, locked: locked, items: items, lockers: lockers,
                            onTap: { if it.b("box") && box == nil { mv.inBox = it.id; open = nil } else { open = open == it.id ? nil : it.id } },
                            onEdit: { isNew = false; edit = it },
                            editing: ed, edForm: ed ? AnyView(PForm(e: it, all: items, isNew: false, incard: true) { edit = nil }) : nil)
                        .listRowBackground(Color.clear)
                }
                // 옛 bindHold 둘째 갈래 — 빈 곳에서 길게 누르면 고르기 모드 (애플 햅틱 가벼운 충돌 한 번)
                Color.clear.frame(height: 160).contentShape(Rectangle())
                    .onLongPressGesture(minimumDuration: 0.5) {
                        if mv.pickOn || locked { return }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        mv.pickStart(nil)
                    }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }.listStyle(.plain)
            PickBar(items: items, lockers: lockers, locked: locked)
            Text(I18n.tsub("전체 {a}개 물품 · {b}개 수납칸", ["a": items.count, "b": lockers.count])
                 + (stray > 0 ? " · " + I18n.tsub("미배치 {n}개", ["n": stray]) : "")
                 // 옛 #pf — 「저장: 대용량 / 기본(5MB 제한)」. 앱은 늘 기기 데이터베이스에 담으니 대용량이다
                 + " · " + I18n.tsub("저장: {how}", ["how": I18n.t("대용량")]))
                .font(.bt(size: 11)).foregroundStyle(OldColor.of(0x93AABD, look))
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 8)
                .overlay(alignment: .top) { Rectangle().fill(OldColor.of(0x1E3A5A, look)).frame(height: 1) }   // 옛 .pf{안 8 14 · 윗줄 #1e3a5a · 11px #93AABD}
        }
        .padding(.horizontal, 20).padding(.top, 14)   // 옛 #panel 안 여백 14px 20px
        .onChange(of: items.map(\.id)) { ids in if let b = mv.inBox, !ids.contains(b) { mv.inBox = nil } }
        .onAppear { if freshId == 0 { freshId = Store.newNumId() }; takeReq() }
        .onChange(of: mv.editReq) { _ in takeReq() }
    }
    // 옛 startEdit — 목록 화면에서 [수정] 으로 열린 칸 창이면 그 물품 카드 안에서 바로 고친다
    private func takeReq() {
        guard let id = mv.editReq else { return }
        if let it = items.first(where: { $0.id == id }) { isNew = false; edit = it; open = id }
        mv.editReq = nil
    }
    // 새 물품 칸의 바탕 — 넣을 때마다 새 번호 (freshId)
    private func fresh(_ box: J?) -> J {
        J(o: ["id": freshId, "lockerId": l.o["id"] ?? NSNull(), "locker": l.o["label"] ?? NSNull(), "zone": l.o["zone"] ?? NSNull(),
                     "name": "", "qty": "1", "unit": "", "note": "", "min": NSNull(), "gearId": "", "photos": [Any](), "box": false,
                     "parentId": box?.o["id"] ?? NSNull()])
    }
}

// ── 도면 고르기 — 옛 앱 #dgPick (기본 도면 · 공개 도면)
private struct DgCard: Identifiable { let key: String; let name: String; let sub: String; let mine: Bool; let libId: String?; var id: String { key } }
private struct Docs: @unchecked Sendable { let v: [[String: Any]] }

struct DgPick: View {
    let kind: String
    var map: String = "plan"
    let onClose: () -> Void
    @ObservedObject private var store = Store.shared
    @State private var cards: [DgCard]? = nil
    @State private var err: String? = nil
    @State private var pics: [String: Pic] = [:]
    private var lib: Bool { kind == "lib" }

    private static func libList(_ map: String) async throws -> Docs {
        let q = try await Firestore.firestore().collection("dglib").whereField("kind", isEqualTo: map).whereField("pub", isEqualTo: true).getDocuments()
        return Docs(v: q.documents.map { $0.data() })
    }

    var body: some View {
        let look = store.theme
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(I18n.t(map == "side" ? (lib ? "공개 측면도 선택" : "기본 측면도 선택") : (lib ? "공개 평면도 선택" : "기본 평면도 선택"))).font(.bt(size: 15, weight: .bold)).foregroundStyle(OldColor.of(0xC8DFF0, look))
                Spacer()
                Button(action: onClose) { Text("×").font(.bt(size: 20)) }
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            .overlay(alignment: .bottom) { Rectangle().fill(OldColor.of(0x1E3A5A, look)).frame(height: 1) }
            Text(I18n.t(lib ? "다른 사용자가 공개한 도면입니다 · 칸은 포함되지 않습니다" : "선택한 뒤 \"칸 그리기\"로 내 배에 맞게 칸을 그리시면 됩니다"))
                .font(.bt(size: 12.5)).foregroundStyle(OldColor.of(0x8A97A8, look)).padding(.horizontal, 16).padding(.top, 8)
            if let e = err { Text(e).foregroundStyle(OldColor.of(0xE4756A, look)).padding(16) }
            if let list = cards, list.isEmpty {
                Text(I18n.t("보여드릴 도면이 없습니다")).font(.bt(size: 13.5)).foregroundStyle(OldColor.of(0x8A97A8, look))
                    .frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.vertical, 40)
            }
            if let list = cards {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 12)], spacing: 12) {
                        ForEach(list) { d in
                            Button { choose(d) } label: {
                                VStack(alignment: .leading, spacing: 0) {
                                    ZStack {
                                        OldColor.of(0x060C12, look)
                                        if let p = pics[d.key] { PicView(pic: p).padding(6) }
                                        else { Text(I18n.t("불러오는 중…")).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x5D7488, look)) }
                                    }.frame(height: 250)
                                    Text(I18n.t(d.name)).font(.bt(size: 13.5, weight: .semibold)).foregroundStyle(OldColor.of(0xDFE8F2, look))
                                        .multilineTextAlignment(.leading).padding(.horizontal, 11).padding(.vertical, 9)
                                    if !d.sub.isEmpty {
                                        Text(I18n.t(d.sub)).font(.bt(size: 11.5)).foregroundStyle(OldColor.of(d.mine ? 0x7AEFAA : 0x8A97A8, look))
                                            .padding(.horizontal, 11).padding(.bottom, 10)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(OldColor.of(0x0A1828, look))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(OldColor.of(0x22496F, look), lineWidth: 1))
                            }.buttonStyle(.plain)
                        }
                    }.padding(12)
                }
            }
            Spacer(minLength: 0)
        }
        .background(OldColor.of(0x050A10, look).ignoresSafeArea())
        .task { await loadCards() }
    }

    private func loadCards() async {
        let my = typeBase(store.boat?.s("type"))
        if !lib {
            // 옛 dgPickBuiltin — 그 자리(평면도·측면도) 그림이 있는 기본 도면만
            let f = map == "side" ? "side" : "plan"
            let list = Dg.KEYS.compactMap { k -> DgCard? in
                guard let e = Dg.entry(k), e[f] != nil || e[f + "Svg"] != nil else { return nil }
                let ty = Val.str(e["type"])
                return DgCard(key: k, name: Val.str(e["name"]), sub: ty == my ? I18n.t("내 배 선종") : I18n.t(Store.BOAT_TYPES.first { $0.0 == ty }?.1 ?? ""),
                              mine: ty == my, libId: nil)
            }
            let sorted = list.filter { $0.mine } + list.filter { !$0.mine }
            cards = sorted
            for d in sorted { if let p = await PicLoad.seed(d.key, side: map == "side") { pics[d.key] = p } }
        } else {
            if Login.user == nil { err = I18n.t("공개 도면을 보려면 로그인이 필요합니다.\n계정 화면에서 로그인해 주세요."); return }
            let docs: [[String: Any]]
            do { docs = try await DgPick.libList(map).v.sorted { Val.str($0["ts"]) > Val.str($1["ts"]) } }
            catch { err = I18n.t("공개 도면 목록을 불러오지 못했습니다: ") + error.localizedDescription; return }
            let list = docs.map { d -> DgCard in
                let id = Val.str(d["id"])
                let nm = Val.str(d["name"] ?? d["title"]).trimmingCharacters(in: .whitespaces)
                let sub = [Val.str(d["maker"]), Val.str(d["model"])].filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: " ")
                return DgCard(key: id, name: nm.isEmpty ? I18n.t("이름 없음") : Val.str(d["name"] ?? d["title"]), sub: sub, mine: false, libId: id)
            }
            cards = list
            // 그림은 무거우니 화면을 먼저 띄우고 하나씩 받아온다
            for d in list { if let src = await PicLoad.libSrc(d.key), let p = await PicLoad.load(src) { pics[d.key] = p } }
        }
    }

    private func choose(_ d: DgCard) {
        if d.libId != nil && pics[d.key] == nil { err = I18n.t("이 도면의 이미지가 없습니다"); return }
        let ref = d.libId != nil ? "lib:" + d.libId! : d.key == "first45" ? "seed" : "seed:" + d.key
        // 옛 앱 dgArr 모양 그대로 — { id, ref } (더 넣은 도면은 이름도 — 없으면 다음에 켤 때 이름을 잃는다)
        var o: [String: Any] = ["id": map, "ref": ref]
        if map != "plan" && map != "side", let nm = DgSt.names[map] { o["name"] = nm }
        Store.shared.put("dgimgs", J(o: o))
        onClose()
    }
}

// ===== 공개 도면 라이브러리 (옛 window.__dglib · dgCanPublish · dgLibId · dgLibRec · dgStore) =====
// 사용자가 올린 도면을 다른 사람도 쓸 수 있게 공개한다.
// 공개되는 것은 도면 그림과 배 종류뿐이다 — 물품·정비·항해 기록은 절대 올리지 않는다.
@MainActor enum DgLib {
    static func can() -> Bool { Login.user != nil }
    private static func newId() -> String {
        "dg" + String(Int64(Date().timeIntervalSince1970 * 1000), radix: 36) + String(String(Int.random(in: 0..<1_679_616), radix: 36).suffix(4))
    }
    // 도면을 앱 창고에 올린다. ★ 목록(dglib)을 먼저 만든다 — 그림이 먼저면 규칙이 '누구 것인지' 알 수가 없다.
    //   공개 목록에 올라가는 정보. 배 이름은 넣지 않는다 (남에게 알릴 이유가 없다).
    static func store(_ k: String, _ url: String, _ title: String, _ pub: Bool, _ b: J?) async throws -> String {
        guard let u = Login.user else { throw NSError(domain: "dglib", code: 1, userInfo: [NSLocalizedDescriptionKey: "login"]) }
        let id = newId()
        let rec: [String: Any] = ["id": id, "kind": k, "title": title.trimmingCharacters(in: .whitespaces),
                                  "maker": b?.s("maker") ?? "", "model": b?.s("model") ?? "",
                                  "owner": u.uid, "ownerName": u.displayName ?? "",
                                  "ts": ISO8601DateFormatter().string(from: Date()), "pub": pub]
        try await fsSet("dglib", id, JSONText.str(rec), false)
        try await fsSet("dglibimg", id, JSONText.str(["img": url]), false)
        PicLoad.libSet(id, url)        // 오프라인에서도 보이게 기기에 복사해 둔다
        return id
    }
    static func setPublic(_ id: String, _ on: Bool) async throws {
        try await fsSet("dglib", id, JSONText.str(["pub": on]), true)
    }
    // 글자로 넘긴다 — 사전([String: Any])은 액터를 건너 보낼 수 없다 (Admin.fsSet 와 같은 방법)
    nonisolated private static func fsSet(_ coll: String, _ id: String, _ txt: String, _ merge: Bool) async throws {
        try await Firestore.firestore().collection(coll).document(id).setData(JSONText.obj(txt), merge: merge)
    }
}

struct LkBox: Identifiable { let r: [Double]; let id = UUID() }
struct LkId: Identifiable { let id: String }
