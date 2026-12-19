import Foundation
import CoreLocation
import SwiftUI

// ★ 날씨·물때 자료 — 안드로이드 Wx.kt 와 같다. 옛 앱 wxFetch · loadTide 와 같은 곳·같은 칸.
@MainActor
final class Wx: ObservableObject {
    static let shared = Wx()
    @Published var wx: [String: Any]? = nil
    @Published var tide: [String: Any]? = nil
    @Published var err = false
    private let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]

    private init() {
        if let d = try? Data(contentsOf: dir.appendingPathComponent("wx.json")) { wx = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] }
        if let d = try? Data(contentsOf: dir.appendingPathComponent("tide.json")) { tide = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] }
    }

    nonisolated private static func get(_ u: String) async -> Data? {
        guard let url = URL(string: u), let (d, r) = try? await URLSession.shared.data(from: url), (r as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return d
    }

    func load(_ lat: Double, _ lon: Double) async {
        let ll = String(format: "latitude=%.4f&longitude=%.4f", lat, lon)
        let base = "https://api.open-meteo.com/v1/forecast?\(ll)&hourly=temperature_2m,apparent_temperature,precipitation,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,visibility&daily=sunrise,sunset&timezone=auto&forecast_days=5&wind_speed_unit=kn"
        let mar = "https://marine-api.open-meteo.com/v1/marine?\(ll)&hourly=wave_height,wave_period,wave_direction,sea_level_height_msl&timezone=auto&forecast_days=5"
        async let a = Wx.get(base); async let b = Wx.get(mar)
        let (da, db) = await (a, b)
        let ja = da.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        let jb = db.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        if ja == nil && jb == nil { err = true; return }
        err = false
        let o: [String: Any] = ["w": ja ?? NSNull(), "m": jb ?? NSNull(), "lat": lat, "lon": lon, "at": Date().timeIntervalSince1970 * 1000]
        wx = o
        if let d = try? JSONSerialization.data(withJSONObject: o) { try? d.write(to: dir.appendingPathComponent("wx.json")) }
    }

    // 옛 wxAtPoint — 한 자리 예보를 따로 받는다(날씨 화면의 지점은 건드리지 않는다). 항해일지 출발 · 도착 날씨가 쓴다.
    //   받는 칸은 옛 wxFetch 와 같다. 보고 있는 날씨 지점과 같은 자리면 받아 둔 것을 쓴다. 한 번 받은 자리는 기억한다(옛 WX_PT). 안드로이드 Wx.atPoint 와 같다
    private var pt: [String: [String: Any]] = [:]
    func atPoint(_ lat: Double, _ lon: Double) async -> [String: Any]? {
        let k = String(format: "%.2f,%.2f", lat, lon)
        if let c = pt[k] { return c }
        if let o = wx, o["w"] is [String: Any],
           String(format: "%.2f,%.2f", (o["lat"] as? NSNumber)?.doubleValue ?? 999, (o["lon"] as? NSNumber)?.doubleValue ?? 999) == k { return o }
        let ll = String(format: "latitude=%.4f&longitude=%.4f", lat, lon)
        let base = "https://api.open-meteo.com/v1/forecast?\(ll)&hourly=temperature_2m,apparent_temperature,precipitation,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,visibility&daily=sunrise,sunset&timezone=auto&forecast_days=5&wind_speed_unit=kn"
        let mar = "https://marine-api.open-meteo.com/v1/marine?\(ll)&hourly=wave_height,wave_period,wave_direction,sea_level_height_msl&timezone=auto&forecast_days=5"
        async let a = Wx.get(base); async let b = Wx.get(mar)
        let (da, db) = await (a, b)
        let ja = da.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        let jb = db.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        if ja == nil && jb == nil { return nil }
        let o: [String: Any] = ["w": ja ?? NSNull(), "m": jb ?? NSNull()]
        if pt.count >= 20, let f = pt.keys.first { pt.removeValue(forKey: f) }
        pt[k] = o
        return o
    }
    // 옛 wxHourIndex — 지정 시각(ms)에 가장 가까운 예보 시간 (90분 넘게 벌어지면 쓰지 않는다)
    nonisolated static func hourIndex(_ part: [String: Any]?, _ ts: Double) -> Int {
        guard let h = part?["hourly"] as? [String: Any], let times = h["time"] as? [String] else { return -1 }
        let off = (part?["utc_offset_seconds"] as? NSNumber)?.intValue ?? 0
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd'T'HH:mm"; f.timeZone = TimeZone(secondsFromGMT: off)
        var best = -1; var bd = Double.infinity
        for (i, s) in times.enumerated() {
            guard let d = f.date(from: s) else { continue }
            let x = abs(d.timeIntervalSince1970 * 1000 - ts)
            if x < bd { bd = x; best = i }
        }
        return bd <= 90 * 60_000 ? best : -1
    }
    nonisolated static func hourVal(_ part: [String: Any]?, _ k: String, _ i: Int) -> Double? {
        guard let a = (part?["hourly"] as? [String: Any])?[k] as? [Any], i >= 0, i < a.count, let v = (a[i] as? NSNumber)?.doubleValue, v.isFinite else { return nil }
        return v
    }

    func loadTide() async {
        let f = dir.appendingPathComponent("tide.json")
        if tide != nil, let m = (try? FileManager.default.attributesOfItem(atPath: f.path))?[.modificationDate] as? Date, Date().timeIntervalSince(m) < 6 * 3600 { return }
        guard let d = await Wx.get("https://baetnil.com/app/tide.json"), let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return }
        tide = j; try? d.write(to: f)
    }

    struct Now { var wind, gust, dir, wave, period, vis, temp, rain: Double?; var code: Int? }
    var offset: Int { (((wx?["w"] as? [String: Any]) ?? (wx?["m"] as? [String: Any]))?["utc_offset_seconds"] as? NSNumber)?.intValue ?? 0 }
    func hours() -> [(Double, Now)] {
        guard let o = wx else { return [] }
        let w = o["w"] as? [String: Any], m = o["m"] as? [String: Any]
        let wh = w?["hourly"] as? [String: Any], mh = m?["hourly"] as? [String: Any]
        guard let times = (wh ?? mh)?["time"] as? [String] else { return [] }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd'T'HH:mm"; f.timeZone = TimeZone(secondsFromGMT: offset)
        func col(_ h: [String: Any]?, _ k: String) -> [Double?] { ((h?[k] as? [Any]) ?? []).map { ($0 as? NSNumber)?.doubleValue } }
        let ws = col(wh, "wind_speed_10m"), gs = col(wh, "wind_gusts_10m"), ds = col(wh, "wind_direction_10m"), vs = col(wh, "visibility")
        let ts = col(wh, "temperature_2m"), ps = col(wh, "precipitation"), cs = col(wh, "weather_code")
        let wv = col(mh, "wave_height"), wp = col(mh, "wave_period")
        let mt = mh?["time"] as? [String] ?? []
        func at(_ a: [Double?], _ i: Int) -> Double? { i >= 0 && i < a.count ? a[i] : nil }
        return times.enumerated().map { i, s in
            let mi = mt.firstIndex(of: s) ?? -1
            return ((f.date(from: s)?.timeIntervalSince1970 ?? 0) * 1000,
                    Now(wind: at(ws, i), gust: at(gs, i), dir: at(ds, i), wave: at(wv, mi), period: at(wp, mi), vis: at(vs, i).map { $0 / 1000 },
                        temp: at(ts, i), rain: at(ps, i), code: at(cs, i).map { Int($0) }))
        }
    }
    func now() -> Now? { let t = Date().timeIntervalSince1970 * 1000; let h = hours(); return h.last { $0.0 <= t }?.1 ?? h.first?.1 }

    struct TP { let t: Double; let v: Double; let hi: Bool }
    func nearestSpot(_ lat: Double, _ lon: Double) -> ([String: Any], Double)? {
        ((tide?["spots"] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }
            .map { ($0, Wx.hav(lat, lon, ($0["lat"] as? NSNumber)?.doubleValue ?? 0, ($0["lon"] as? NSNumber)?.doubleValue ?? 0)) }
            .min { $0.1 < $1.1 }
    }
    // 옛 앱 tidePtsOf — 시각은 +09:00 (지점 tz 가 있으면 그것)
    static func tidePts(_ sp: [String: Any]) -> [TP] {
        var tz = "+09:00"
        if let z = sp["tz"] as? String, z.range(of: "^[+-]\\d{2}:\\d{2}$", options: .regularExpression) != nil { tz = z }
        let sign = tz.hasPrefix("-") ? -1 : 1, parts = tz.dropFirst().split(separator: ":").compactMap { Int($0) }
        let secs = sign * ((parts.first ?? 9) * 3600 + (parts.count > 1 ? parts[1] : 0) * 60)
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"; f.timeZone = TimeZone(secondsFromGMT: secs)
        var out: [TP] = []
        for d0 in (sp["days"] as? [Any]) ?? [] {
            guard let d = d0 as? [String: Any], let day = d["d"] as? String else { continue }
            for (k, hi) in [("h", true), ("l", false)] {
                for r in (d[k] as? [Any]) ?? [] {
                    guard let x = r as? [String: Any], let tt = x["t"] as? String else { continue }
                    let p = tt.split(separator: ":").map { String($0) }
                    let hh = (p.first ?? "0").count == 1 ? "0" + (p.first ?? "0") : (p.first ?? "00")
                    let mm = p.count > 1 ? (p[1].count == 1 ? "0" + p[1] : p[1]) : "00"
                    if let dt = f.date(from: "\(day) \(hh):\(mm)") { out.append(TP(t: dt.timeIntervalSince1970 * 1000, v: ((x["v"] as? NSNumber)?.doubleValue ?? 0) / 100, hi: hi)) }
                }
            }
        }
        return out.sorted { $0.t < $1.t }
    }
    nonisolated static func hav(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
        let r = 6371.0, dLa = (c - a) * .pi / 180, dLo = (d - b) * .pi / 180
        let x = sin(dLa / 2) * sin(dLa / 2) + cos(a * .pi / 180) * cos(c * .pi / 180) * sin(dLo / 2) * sin(dLo / 2)
        return 2 * r * asin(sqrt(x))
    }
    // 옛 앱 tideAt
    static func tideAt(_ ts: Double, _ p: [TP]) -> Double? {
        guard p.count >= 2, ts >= p.first!.t, ts <= p.last!.t else { return nil }
        for i in 0..<(p.count - 1) where ts >= p[i].t && ts <= p[i + 1].t {
            let f = (ts - p[i].t) / (p[i + 1].t - p[i].t)
            return p[i].v + (p[i + 1].v - p[i].v) * (1 - cos(.pi * f)) / 2
        }
        return nil
    }
    // 옛 앱 wxWarnings
    struct Warn { let text: String; let high: Bool }
    static func warnings(_ spec: [String: Any]?, _ n: Now) -> [Warn] {
        var out: [Warn] = []
        func chk(_ key: String, _ v: Double?, _ over: Bool, _ text: String, _ high: Bool) {
            // ★ Release 빌드(Swift 6)는 「??」 뒤 클로저가 spec 을 잡는 것을 데이터 경합으로 막는다 → 클로저 없이 푼다
            let raw = spec?[key]
            var limv: Double? = nil
            if let n = raw as? NSNumber { limv = n.doubleValue } else if let s = raw as? String { limv = Double(s) }
            guard let lim = limv, lim > 0, let v else { return }
            if over ? v > lim : v < lim { out.append(Warn(text: text, high: high)) }
        }
        chk("maxWind", n.wind, true, "풍속이 설정한 한계를 넘었습니다", true)
        chk("maxGust", n.gust, true, "돌풍이 설정한 한계를 넘었습니다", true)
        chk("maxWave", n.wave, true, "파고가 설정한 한계를 넘었습니다", true)
        chk("maxPeriod", n.period, false, "파주기가 짧아 배가 심하게 흔들립니다", false)
        chk("minVis", n.vis, false, "시정이 설정한 기준보다 나쁩니다", false)
        return out
    }
    // 옛 앱 suggestWxLimits
    nonisolated static func suggest(_ type: String, _ loa: Double?) -> [String: Double] {
        let t = type == "fishery" ? "fishing" : type
        let L = (loa ?? 0) > 0 ? loa! : (t == "sail" ? 11 : t == "fishing" ? 9 : 8)
        let wind = max(12, min(35, 15 + (L - 6) * 1.35)), wave = max(0.5, min(3.5, 0.6 + (L - 6) * 0.16))
        func r1(_ v: Double) -> Double { v.rounded() }
        func r01(_ v: Double) -> Double { (v * 10).rounded() / 10 }
        var out: [String: Double] = ["maxWind": r1(wind), "maxGust": r1(wind * 1.3), "maxWave": r01(wave), "maxPeriod": 5, "minVis": 2,
                                     "maxCurrent": r01(max(1.5, min(4, L * 0.22)))]
        if t == "sail" { out["reef1"] = r1(wind * 0.55); out["reef2"] = r1(wind * 0.75); out["reef3"] = r1(wind * 0.95); out["jibDown"] = r1(wind * 0.8) }
        if t == "power" || t == "fishing" { out["maxWave"] = r01(wave * 0.85) }
        return out
    }
}

// 날씨를 볼 자리 — 옛 앱 wxCur: 보던 곳(bt_wxcur, 계정 칸) → 지점 목록 첫 것 → 없음 (Spots.swift).
//   배를 열 때 그 배 홈포트로 날씨 지점을 맞추는 일(syncPortSpot)은 Shell 이 한다(옛 앱 — 켤 때 · 배를 바꿀 때 · 배를 고칠 때).
struct WxPlace: Equatable { let id: String; let name: String; let lat: Double; let lon: Double }
@MainActor func wxPlace(_ boat: J?) -> WxPlace? {
    guard let o = Spots.shared.cur(), let la = (o["lat"] as? NSNumber)?.doubleValue, let lo = (o["lon"] as? NSNumber)?.doubleValue else { return nil }
    return WxPlace(id: Val.str(o["id"]), name: Val.str(o["name"]), lat: la, lon: lo)
}

// 「현재 위치」 한 번 받기
@MainActor
final class OneFix: NSObject, CLLocationManagerDelegate {
    static let shared = OneFix()
    private let m = CLLocationManager()
    private var done: ((CLLocationCoordinate2D?) -> Void)?
    func get(_ cb: @escaping (CLLocationCoordinate2D?) -> Void) {
        done = cb; m.delegate = self; m.desiredAccuracy = kCLLocationAccuracyHundredMeters
        if m.authorizationStatus == .notDetermined { m.requestWhenInUseAuthorization() } else { m.requestLocation() }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let st = manager.authorizationStatus
        MainActor.assumeIsolated {
            switch st {
            case .authorizedWhenInUse, .authorizedAlways: m.requestLocation()
            case .denied, .restricted: done?(nil); done = nil
            default: break
            }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        MainActor.assumeIsolated { done?(l.last?.coordinate); done = nil }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { done?(nil); done = nil }
    }
}

private let DIRS = ["북","북북동","북동","동북동","동","동남동","남동","남남동","남","남남서","남서","서남서","서","서북서","북서","북북서"]
func dirName(_ d: Double) -> String { I18n.t(DIRS[Int((d.truncatingRemainder(dividingBy: 360) / 22.5).rounded()) % 16]) }
func windColor(_ kt: Double) -> Color { Color(hex: kt < 8 ? 0x5FB894 : kt < 14 ? 0x9CC08A : kt < 20 ? 0xD9AE63 : kt < 27 ? 0xDE9068 : 0xE4756A) }
func waveColor(_ m: Double) -> Color { Color(hex: m < 0.5 ? 0x5FB894 : m < 1.0 ? 0x9CC08A : m < 1.5 ? 0xD9AE63 : m < 2.5 ? 0xDE9068 : 0xE4756A) }
extension Color { init(hex: Int) { self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255) } }
