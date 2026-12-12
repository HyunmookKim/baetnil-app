import Foundation

// ★ 항적을 짧은 글자로 적기 — 옛 앱(index.html trkEnc · trkDec, 5.40)·안드로이드(Track.kt)와 한 글자도 같게.
//   서버에는 trkz = "z1,<개수>,<위경도>,<시각>,<정확도>,<속도>".
enum Track {
    struct Pt: Equatable, Sendable {
        var la: Double; var lo: Double; var t: String; var ac: Int? = nil; var sp: Double? = nil
    }

    private static func enc(_ v: Int64) -> String {
        var s2: Int64 = v < 0 ? (-v * 2 - 1) : v * 2
        var o = ""
        while s2 >= 32 { o.unicodeScalars.append(UnicodeScalar(UInt8((32 + (s2 % 32)) + 63))); s2 /= 32 }
        o.unicodeScalars.append(UnicodeScalar(UInt8(s2 + 63)))
        return o
    }

    private static func dec(_ str: Substring) -> [Int64]? {
        var out: [Int64] = []
        let u = Array(str.unicodeScalars)
        var i = 0
        while i < u.count {
            var r: Int64 = 0, m: Int64 = 1, b: Int64 = 0
            repeat {
                if i >= u.count { return nil }
                b = Int64(u[i].value) - 63; i += 1
                if b < 0 { return nil }
                r += (b % 32) * m; m *= 32
            } while b >= 32
            out.append(r % 2 == 1 ? -(r + 1) / 2 : r / 2)
        }
        return out
    }

    // 자바스크립트 toISOString 꼴 — 밀리초 세 자리, UTC
    static func iso(_ ms: Int64) -> String {
        let d = Date(timeIntervalSince1970: Double(ms) / 1000)
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        let p = c.dateComponents([.year, .month, .day, .hour, .minute, .second], from: d)
        let msPart = ((ms % 1000) + 1000) % 1000
        return String(format: "%04d-%02d-%02dT%02d:%02d:%02d.%03dZ", p.year!, p.month!, p.day!, p.hour!, p.minute!, p.second!, Int(msPart))
    }

    static func ms(_ iso: String) -> Int64? {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let f2 = ISO8601DateFormatter(); f2.formatOptions = [.withInternetDateTime]
        guard let d = f.date(from: iso) ?? f2.date(from: iso) else { return nil }
        return Int64((d.timeIntervalSince1970 * 1000).rounded())
    }

    static func decode(_ z: String?) -> [Pt]? {
        let f = (z ?? "").split(separator: ",", omittingEmptySubsequences: false)
        guard f.count == 6, f[0] == "z1", let n = Int(f[1]),
              let a = dec(f[2]), let t = dec(f[3]), let ac = dec(f[4]), let sp = dec(f[5]),
              a.count == n * 2, t.count == n, ac.count == n, sp.count == n else { return nil }
        var la: Int64 = 0, lo: Int64 = 0, tm: Int64 = 0
        return (0..<n).map { i in
            la += a[i * 2]; lo += a[i * 2 + 1]; tm += t[i]
            return Pt(la: Double(la) / 1e5, lo: Double(lo) / 1e5, t: iso(tm),
                      ac: ac[i] > 0 ? Int(ac[i] - 1) : nil,
                      sp: sp[i] > 0 ? Double(sp[i] - 1) / 10 : nil)
        }
    }

    static func encode(_ pts: [Pt]) -> String? {
        if pts.isEmpty { return nil }
        var la0: Int64 = 0, lo0: Int64 = 0, t0: Int64 = 0
        var a = "", t = "", ac = "", sp = ""
        for p in pts {
            let la = Int64((p.la * 1e5).rounded()), lo = Int64((p.lo * 1e5).rounded())
            guard let tm = ms(p.t), Double(la) / 1e5 == p.la, Double(lo) / 1e5 == p.lo, iso(tm) == p.t else { return nil }
            var a1: Int64 = 0, s1: Int64 = 0
            if let x = p.ac { if x < 0 { return nil }; a1 = Int64(x) + 1 }
            if let x = p.sp { let v = Int64((x * 10).rounded()); if Double(v) / 10 != x || v < 0 { return nil }; s1 = v + 1 }
            a += enc(la - la0) + enc(lo - lo0); t += enc(tm - t0); ac += enc(a1); sp += enc(s1)
            la0 = la; lo0 = lo; t0 = tm
        }
        let z = "z1,\(pts.count),\(a),\(t),\(ac),\(sp)"
        return decode(z) == pts ? z : nil
    }

    static func toJson(_ pts: [Pt]) -> [[String: Any]] {
        pts.map { p in
            var o: [String: Any] = ["la": p.la, "lo": p.lo, "t": p.t]
            if let x = p.ac { o["ac"] = x }; if let x = p.sp { o["sp"] = x }
            return o
        }
    }

    // 저장된 점(JSON) → Pt. 위경도가 숫자가 아니면 뺀다 (안드로이드 Track.fromJson 과 같다)
    static func fromJson(_ a: [Any]) -> [Pt] {
        a.compactMap { e in
            guard let o = e as? [String: Any], let la = (o["la"] as? NSNumber)?.doubleValue, let lo = (o["lo"] as? NSNumber)?.doubleValue,
                  la.isFinite, lo.isFinite else { return nil }
            return Pt(la: la, lo: lo, t: (o["t"] as? String) ?? "", ac: (o["ac"] as? NSNumber).map { Int($0.doubleValue) }, sp: (o["sp"] as? NSNumber)?.doubleValue)
        }
    }

    // ★ 직선으로 간 구간은 가운데 점을 버려도 선 모양이 같다 — 옛 앱 trkSimplify 그대로 (미터로 바꿔서 잰다)
    static func simplify(_ pts: [Pt], _ tolM: Double) -> [Pt] {
        let a = pts.filter { $0.la.isFinite && $0.lo.isFinite }
        if a.count < 3 { return a }
        let k = cos(a[0].la * .pi / 180)
        func X(_ p: Pt) -> Double { p.lo * k * 111320 }; func Y(_ p: Pt) -> Double { p.la * 110540 }
        func far(_ p: Pt, _ u: Pt, _ v: Pt) -> Double {
            let x = X(p), y = Y(p), x1 = X(u), y1 = Y(u), x2 = X(v), y2 = Y(v)
            let dx = x2 - x1, dy = y2 - y1, L = dx * dx + dy * dy
            if L == 0 { return hypot(x - x1, y - y1) }
            var r = ((x - x1) * dx + (y - y1) * dy) / L
            r = r < 0 ? 0 : (r > 1 ? 1 : r)
            return hypot(x - (x1 + r * dx), y - (y1 + r * dy))
        }
        var keep = [Bool](repeating: false, count: a.count); keep[0] = true; keep[a.count - 1] = true
        var st: [(Int, Int)] = [(0, a.count - 1)]
        while let (i, j) = st.popLast() {
            var hit = -1, hd = tolM
            if j > i + 1 { for m in (i + 1)..<j { let d = far(a[m], a[i], a[j]); if d > hd { hd = d; hit = m } } }
            if hit > 0 { keep[hit] = true; st.append((i, hit)); st.append((hit, j)) }
        }
        return a.enumerated().filter { keep[$0.offset] }.map { $0.element }
    }

    // ★ 파이어스토어 문서 크기 (공식 「Storage size calculations」 그대로 — 옛 앱 fsSize · fsDocSize)
    static let FS_DOC_MAX = 1048576
    private static func fsStr(_ x: String) -> Int { x.utf8.count + 1 }
    private static func fsSize(_ v: Any?) -> Int {
        guard let v, !(v is NSNull) else { return 1 }
        if let s = v as? String { return fsStr(s) }
        if let n = v as? NSNumber { return CFGetTypeID(n) == CFBooleanGetTypeID() ? 1 : 8 }
        if let a = v as? [Any] { return a.reduce(0) { $0 + fsSize($1) } }
        if let o = v as? [String: Any] { return o.reduce(0) { $0 + fsStr($1.key) + fsSize($1.value) } }
        return 8
    }
    private static func fsDocSize(_ path: [String], _ body: [String: Any]) -> Int { 16 + path.reduce(0) { $0 + fsStr($1) } + fsSize(body) + 32 }

    /// ★★★ 5.40 — 클라우드로 올릴 항해 한 건 (기기 기록은 그대로 둔다) — 옛 앱 voyCloudBody 그대로.
    ///   ① 그대로 1MiB 안이면 그대로  ② 넘으면 항적을 짧은 글자(trkz)로  ③ 그래도 넘으면 클라우드 사본만 직선 간소화
    ///   (1m 부터 두 배씩, 들어갈 만큼만) · 줄였다는 표시 trkCut = 원래 점 수.
    static func cloudBody(_ v: [String: Any], _ path: [String], _ stamp: String) -> [String: Any] {
        guard let trk = v["trk"] as? [Any], trk.count >= 2 else { return v }
        func fits(_ b: [String: Any]) -> Bool { fsDocSize(path, b.merging(["_u": stamp]) { x, _ in x }) <= FS_DOC_MAX }
        var base = v; base.removeValue(forKey: "trkCut"); base.removeValue(forKey: "trkz")
        if fits(base) { return base }
        let pts = fromJson(trk)
        func pack(_ p: [Pt]) -> [String: Any] {
            var b = base; b.removeValue(forKey: "trk")
            if let zz = encode(p) { b["trkz"] = zz } else { b["trk"] = toJson(p) }
            return b
        }
        if let z = encode(pts) { var b = base; b.removeValue(forKey: "trk"); b["trkz"] = z; if fits(b) { return b } }
        var tol = 1.0
        while tol <= 65536 {
            var b = pack(simplify(pts, tol)); b["trkCut"] = trk.count
            if fits(b) { return b }
            tol *= 2
        }
        return base
    }
}
