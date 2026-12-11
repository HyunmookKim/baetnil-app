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
}
