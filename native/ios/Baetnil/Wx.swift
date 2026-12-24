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
    @Published var loading = false                      // 옛 WX_BG — 뒤에서 새 예보를 받는 중
    // 옛 wxPtKey — 받아 둔 날씨가 이 자리 것인가 (소수 둘째 자리까지 같으면 같은 자리)
    static func isFor(_ o: [String: Any]?, _ lat: Double, _ lon: Double) -> Bool {
        guard let wl = (o?["lat"] as? NSNumber)?.doubleValue, let wo = (o?["lon"] as? NSNumber)?.doubleValue else { return false }
        return (wl * 100).rounded() == (lat * 100).rounded() && (wo * 100).rounded() == (lon * 100).rounded()
    }
    // 옛 wxAgeText — 받은 지 몇 시간인지 (한 시간이 안 됐으면 nil)
    static func ageH(_ o: [String: Any]?) -> Int? {
        guard let at = (o?["at"] as? NSNumber)?.doubleValue else { return nil }
        let h = Int((Date().timeIntervalSince1970 * 1000 - at) / 3600e3)
        return h < 1 ? nil : h
    }
    private let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]

    private init() {
        if let d = try? Data(contentsOf: dir.appendingPathComponent("wx.json")) { wx = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] }
        if let d = try? Data(contentsOf: dir.appendingPathComponent("tide.json")) { tide = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] }
    }

    nonisolated private static func get(_ u: String) async -> Data? {
        if u.hasPrefix(DataFetch.SITE) { return await DataFetch.data(u).1 }      // 옛 5.69 dataFetch — 늦으면 깃허브 원본에서도
        // 옛 wxGetJson — 예보 서버가 한참 대답이 없다가 몇 분 뒤 오는 일이 있다. 실패하면 **한 번 더** 묻는다.
        //   400번대(429 너무 많이 물음 제외)는 다시 물어도 같으니 안 묻는다.
        guard let url = URL(string: u) else { return nil }
        for _ in 0..<2 {
            guard let (d, r) = try? await URLSession.shared.data(from: url) else { continue }
            let code = (r as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(code) { return d }
            if (400..<500).contains(code) && code != 429 { return nil }
        }
        return nil
    }
    // 옛 wxCacheUsable — 담아 둔 예보는 그 예보가 다룬 시각이 남아 있는 동안 쓴다 (껍데기는 안 쓴다)
    nonisolated private static func usable(_ o: [String: Any]?) -> Bool {
        guard let w = o?["w"] as? [String: Any], let times = (w["hourly"] as? [String: Any])?["time"] as? [String], let first = times.first else { return false }
        let off = (w["utc_offset_seconds"] as? NSNumber)?.intValue ?? 0
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd'T'HH:mm"; f.timeZone = TimeZone(secondsFromGMT: off)
        guard let t0 = f.date(from: first) else { return false }
        return Date() < t0.addingTimeInterval(Double(times.count - 1) * 3600)
    }

    // 옛 ensureWx — 들고 있는 것이 이 자리 것이고 한 시간 안이면 다시 안 부른다(WX_FRESH_MS).
    //   ★ 5.58 — 예보를 못 받아 물결만 들고 있으면 15초에 한 번까지 다시 묻는다. 「다시 시도」 는 언제나 묻는다(force).
    private var tryAt: Double = 0
    func load(_ lat: Double, _ lon: Double, force: Bool = false) async {
        let now = Date().timeIntervalSince1970 * 1000
        if !force && Wx.isFor(wx, lat, lon) {
            let real = wx?["w"] is [String: Any]
            let at = (wx?["at"] as? NSNumber)?.doubleValue ?? 0
            if real && now - at < 3_600_000 { return }
            if !real && now - tryAt < 15_000 { return }
        }
        tryAt = now
        await load1(lat, lon)
    }
    private func load1(_ lat: Double, _ lon: Double) async {
        loading = true
        defer { loading = false }
        let ll = String(format: "latitude=%.4f&longitude=%.4f", lat, lon)
        let base = "https://api.open-meteo.com/v1/forecast?\(ll)&hourly=temperature_2m,apparent_temperature,precipitation,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,visibility&daily=sunrise,sunset&timezone=auto&forecast_days=5&wind_speed_unit=kn"
        let mar = "https://marine-api.open-meteo.com/v1/marine?\(ll)&hourly=wave_height,wave_period,wave_direction,sea_level_height_msl&timezone=auto&forecast_days=5"
        async let a = Wx.get(base); async let b = Wx.get(mar)
        let (da, db) = await (a, b)
        let ja = da.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        let jb = db.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        // 옛 wxStubFromMarine — 예보는 못 받았어도 물결을 받았으면 물결·물때는 보여 준다 (시간 축이 없으면 못 받은 것이다)
        let bTimes = ((jb?["hourly"] as? [String: Any])?["time"] as? [Any])?.count ?? 0
        if ja == nil && bTimes == 0 { err = true; return }
        // ★ 5.58 — 예보를 못 받았다. 보여 주던(담아 둔) 진짜 예보가 이 자리 것이고 아직 쓸 수 있으면 그대로 둔다(껍데기로 바꾸지 않는다)
        if ja == nil && Wx.isFor(wx, lat, lon) && Wx.usable(wx) { err = false; return }
        err = false
        var jm: [String: Any]? = jb
        // ★ 옛 wxFetch — 그 자리에 물결 칸이 비어 오면 둘레에서 가장 가까운 바다 칸을 쓴다 (옛 wxMarineNear)
        if !Wx.hasWave(jm) {
            if let near = await Wx.marineNear(lat, lon) { jm = near }
        }
        // ★ 5.10 — 22km 안에 바다 칸이 없었다 = 뭍·강 안쪽. 화면에서 까닭을 밝힐 때 쓴다
        if !Wx.hasWave(jm) {
            var m0: [String: Any] = jm ?? ["hourly": [String: Any]()]
            m0["_noSea"] = true
            jm = m0
        }
        let wv: Any = ja ?? NSNull()
        let mv: Any = jm ?? NSNull()
        let o: [String: Any] = ["w": wv, "m": mv, "lat": lat, "lon": lon, "at": Date().timeIntervalSince1970 * 1000]
        wx = o
        if ja != nil, let d = try? JSONSerialization.data(withJSONObject: o) { try? d.write(to: dir.appendingPathComponent("wx.json")) }      // ★ 5.58 — 껍데기는 안 담는다
    }

    // ★ 옛 WX_RING_R · wxRingPts · wxHasWave · wxMarineNear — 도(°) 대략 4·9·14·22km 둘레, 30° 마다
    nonisolated private static let RING_R: [Double] = [0.04, 0.08, 0.13, 0.20]
    nonisolated private static func r4(_ v: Double) -> Double { (v * 1e4).rounded() / 1e4 }
    nonisolated private static func jsN(_ d: Double) -> String { d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(d) }
    nonisolated private static func ringPts(_ lat: Double, _ lon: Double) -> [(Double, Double)] {
        var out: [(Double, Double)] = []
        let kx: Double = max(0.2, cos(lat * Double.pi / 180))
        for r in RING_R {
            var a = 0
            while a < 360 {
                let rad: Double = Double(a) * Double.pi / 180
                let la: Double = r4(lat + r * cos(rad))
                let lo: Double = r4(lon + r * sin(rad) / kx)
                out.append((la, lo))
                a += 30
            }
        }
        return out
    }
    nonisolated static func hasWave(_ m: [String: Any]?) -> Bool {
        guard let h = m?["hourly"] as? [String: Any] else { return false }
        let a: [Any] = (h["wave_height"] as? [Any]) ?? []
        let b: [Any] = (h["wave_period"] as? [Any]) ?? []
        return a.contains { !($0 is NSNull) } || b.contains { !($0 is NSNull) }
    }
    // ★ 5.10 — 첫 번째가 아니라 가장 가까운 값을 쓴다. 거리는 Open-Meteo 가 실제로 쓴 칸으로 잰다
    private static func marineNear(_ lat: Double, _ lon: Double) async -> [String: Any]? {
        let pts = ringPts(lat, lon)
        let las: String = pts.map { jsN($0.0) }.joined(separator: ",")
        let los: String = pts.map { jsN($0.1) }.joined(separator: ",")
        var u: String = "https://marine-api.open-meteo.com/v1/marine?latitude=" + las
        u += "&longitude=" + los
        u += "&hourly=wave_height,wave_period,wave_direction,sea_level_height_msl&timezone=auto&forecast_days=5"
        guard let d = await get(u), let j = try? JSONSerialization.jsonObject(with: d) else { return nil }
        let arr: [Any] = (j as? [Any]) ?? [j]
        var best: [String: Any]? = nil
        var bd: Double = 1e9
        for (i, e) in arr.enumerated() {
            guard var o = e as? [String: Any], hasWave(o) else { continue }
            var la: Double? = (o["latitude"] as? NSNumber)?.doubleValue
            var lo: Double? = (o["longitude"] as? NSNumber)?.doubleValue
            if la == nil && i < pts.count { la = pts[i].0 }
            if lo == nil && i < pts.count { lo = pts[i].1 }
            guard let la, let lo else { continue }
            let dist: Double = hav(lat, lon, la, lo)
            if dist < bd {
                bd = dist
                let nr: [String: Any] = ["lat": la, "lon": lo, "km": Int(dist.rounded())]
                o["_near"] = nr
                best = o
            }
        }
        return best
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

    // ★★★ 옛 5.69 wxNeedKR — 한국 물때(tide.json 압축 421KB)는 **한국 바다일 때만** 받는다.
    //   보는 지점이 한국 상자 안이거나, 배가 한국 해역에 있을 때. 지점도 배 자리도 모르면 예전처럼 받는다.
    static func needKr(_ lat: Double?, _ lon: Double?, _ boat: J?) -> Bool {
        if let lat, let lon, Berth.countryAt(lat, lon) == "kr" { return true }
        if !News.boatRegion(boat).isEmpty { return true }
        let known = boat?.n("lat") != nil && boat?.n("lon") != nil
        return lat == nil && !known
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
    // ★ 옛 omTidePts(5.0 · 5.10) — 관측소도 손입력도 조화상수도 없는 바다의 참고용 물때 (Open-Meteo 해수면의 만조 · 간조)
    //   · 한 시간 간격이라 꼭짓점을 포물선으로 그 사이에서 잡는다
    //   · 보정(cal)이 있으면 시각을 옮기고 조차를 맞추고 그 점의 기준면으로, 없으면 이 며칠 중 가장 낮은 물을 0 으로
    //   · 5cm 도 안 움직이면 물때라고 말하지 않는다 (OM_TIDE_MIN_RANGE)
    nonisolated static let OM_TIDE_MIN_RANGE = 0.05
    func omTidePts(_ lat: Double, _ lon: Double, _ cal: HcJs.Cal?) -> [TP]? {
        guard let o = wx else { return nil }
        // 지금 받아 둔 날씨가 이 자리 것일 때만
        if let wl = (o["lat"] as? NSNumber)?.doubleValue, let wo = (o["lon"] as? NSNumber)?.doubleValue,
           abs(wl - lat) > 0.05 || abs(wo - lon) > 0.05 { return nil }
        guard let m = o["m"] as? [String: Any], let h = m["hourly"] as? [String: Any],
              let raw = h["sea_level_height_msl"] as? [Any], let tt = h["time"] as? [String] else { return nil }
        let v: [Double?] = raw.map { ($0 as? NSNumber)?.doubleValue }
        if v.count < 12 || tt.count < v.count { return nil }
        let off = (m["utc_offset_seconds"] as? NSNumber)?.intValue ?? 0
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd'T'HH:mm"; f.timeZone = TimeZone(secondsFromGMT: off)
        var ex: [TP] = []
        for i in 1..<(v.count - 1) {
            guard let a = v[i - 1], let b = v[i], let c = v[i + 1], let d0 = f.date(from: tt[i]) else { continue }
            let hi = b > a && b >= c, lo = b < a && b <= c
            if !hi && !lo { continue }
            let den = a - 2 * b + c
            let d = den == 0 ? 0 : 0.5 * (a - c) / den
            ex.append(TP(t: d0.timeIntervalSince1970 * 1000 + d * 3600e3, v: b - 0.25 * (a - c) * d, hi: hi))
        }
        if ex.count < 3 { return nil }
        if let cal {
            let vs = v.compactMap { $0 }
            let mean = vs.reduce(0, +) / Double(max(1, vs.count))
            let out = ex.map { TP(t: $0.t + cal.lagMs, v: cal.k * ($0.v - mean) + cal.hcMean, hi: $0.hi) }
            let lo2 = out.map(\.v).min() ?? 0, hi2 = out.map(\.v).max() ?? 0
            return hi2 - lo2 < Wx.OM_TIDE_MIN_RANGE ? nil : out
        }
        let low = ex.map(\.v).min() ?? 0, high = ex.map(\.v).max() ?? 0
        if high - low < Wx.OM_TIDE_MIN_RANGE { return nil }
        return ex.map { TP(t: $0.t, v: $0.v - low, hi: $0.hi) }
    }
    // ★ 옛 tideAllSpots — 물때 지점을 찾는 곳은 여기 하나다. 두 곳에서 모으면 한 곳은 반드시 나라 것을 빠뜨린다.
    //   한 통에 담아 두면 한국에서는 한국 지점이, 일본에서는 일본 지점이 저절로 이긴다.
    func nearestSpot(_ lat: Double, _ lon: Double) -> ([String: Any], Double)? {
        var all: [Any] = (tide?["spots"] as? [Any]) ?? []
        for p in tidePack.values { all += (p["spots"] as? [Any]) ?? [] }
        return all.compactMap { $0 as? [String: Any] }
            .map { ($0, Wx.hav(lat, lon, ($0["lat"] as? NSNumber)?.doubleValue ?? 0, ($0["lon"] as? NSNumber)?.doubleValue ?? 0)) }
            .min { $0.1 < $1.1 }
    }
    // ══ 옛 tidePackLoadLocal · tidePackGet · tidePackSync — 나라 물때(일본 気象庁 tide-jp.json, 325KB).
    //   물때는 「거기 갔을 때」 보는 것이라, 물때만 「지금 그 나라에 있거나 그 말을 쓸 때」 받는다.
    private static let TIDE_FILE: [String: String] = ["jp": "tide-jp.json"]
    @Published var tidePack: [String: [String: Any]] = [:]
    private var tidePackTried: Set<String> = []
    private func tidePackLoadLocal() {
        for k in Wx.TIDE_FILE.keys where tidePack[k] == nil {
            let f = dir.appendingPathComponent("bt_tidepack_\(k).json")
            if let d = try? Data(contentsOf: f), let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], j["spots"] is [Any] { tidePack[k] = j }
        }
    }
    func tidePackSync(_ lat: Double?, _ lon: Double?) async {
        tidePackLoadLocal()
        let lang = I18n.lang()
        for pk in Berth.PACKS {
            guard let file = Wx.TIDE_FILE[pk.k] else { continue }
            var inIt = pk.lang == lang
            if let lat, let lon, pk.boxes.contains(where: { lat >= $0[0] && lat <= $0[2] && lon >= $0[1] && lon <= $0[3] }) { inIt = true }
            if !inIt || tidePackTried.contains(pk.k) { continue }
            tidePackTried.insert(pk.k)
            guard let d = await Wx.get(News.DATA_BASE + file), let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
                  let spots = j["spots"] as? [Any], !spots.isEmpty else { continue }
            let o: [String: Any] = ["spots": spots, "source": (j["source"] as? String) ?? ""]
            tidePack[pk.k] = o
            if let od = try? JSONSerialization.data(withJSONObject: o) { try? od.write(to: dir.appendingPathComponent("bt_tidepack_\(pk.k).json")) }
        }
    }
    // 옛 tideSpotFrom — 그 지점이 어느 자료에서 왔나 (화면에 출처를 적어야 한다 — 政府標準利用規約)
    func tideSpotFrom(_ sp: [String: Any]?) -> String {
        guard let sp else { return "" }
        let id = Val.str(sp["id"])
        for p in tidePack.values where ((p["spots"] as? [Any]) ?? []).contains(where: { Val.str(($0 as? [String: Any])?["id"]) == id }) {
            return (p["source"] as? String) ?? ""
        }
        return (tide?["source"] as? String) ?? ""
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
    struct Warn { let text: String; let high: Bool; var key: String = ""; var value: Double = 0; var limit: Double = 0 }
    // 옛 boatSpec — 넣어 둔 기준 (없거나 0 이하면 0 — 판단하지 않는다)
    nonisolated static func lim(_ spec: [String: Any]?, _ key: String) -> Double {
        let raw = spec?[key]
        var v: Double? = nil
        if let n = raw as? NSNumber { v = n.doubleValue } else if let s = raw as? String { v = Double(s) }
        guard let x = v, x.isFinite, x > 0 else { return 0 }
        return x
    }
    static func warnings(_ spec: [String: Any]?, _ n: Now, _ cur: Double? = nil) -> [Warn] {
        var out: [Warn] = []
        func chk(_ key: String, _ v: Double?, _ over: Bool, _ text: String, _ high: Bool) {
            // ★ Release 빌드(Swift 6)는 「??」 뒤 클로저가 spec 을 잡는 것을 데이터 경합으로 막는다 → 클로저 없이 푼다
            let raw = spec?[key]
            var limv: Double? = nil
            if let n = raw as? NSNumber { limv = n.doubleValue } else if let s = raw as? String { limv = Double(s) }
            guard let lim = limv, lim > 0, let v, v.isFinite else { return }
            if over ? v > lim : v < lim { out.append(Warn(text: text, high: high, key: key, value: v, limit: lim)) }
        }
        chk("maxWind", n.wind, true, "풍속이 설정한 한계를 넘었습니다", true)
        chk("maxGust", n.gust, true, "돌풍이 설정한 한계를 넘었습니다", true)
        chk("maxWave", n.wave, true, "파고가 설정한 한계를 넘었습니다", true)
        chk("maxPeriod", n.period, false, "파주기가 짧아 배가 심하게 흔들립니다", false)
        chk("minVis", n.vis, false, "시정이 설정한 기준보다 나쁩니다", false)
        chk("maxCurrent", cur, true, "조류가 설정한 한계를 넘었습니다", false)     // 옛 krCurrentKt — 10km 안 조류예보 (Cur)
        return out
    }

    // ★★★ 옛 wxMissing — 기준은 넣어 두셨는데 값이 안 들어온 칸. 값이 없을 때 조용히 넘어가면
    //   카드에 「정해 둔 기준 안에 있습니다」 가 그대로 뜬다. 자료가 없으면 없다고 말한다.
    struct Miss { let key: String; let label: String; let why: String }
    static let LIMIT_KEYS: [String] = ["maxWind", "maxGust", "maxWave", "maxPeriod", "minVis", "maxCurrent"]
    static let LIMIT_LABEL: [String: String] = ["maxWind": "출항 한계 풍속", "maxGust": "한계 돌풍", "maxWave": "출항 한계 파고",
                                                "maxPeriod": "주의 파주기", "minVis": "최소 시정", "maxCurrent": "한계 조류"]
    private static func nowVal(_ n: Now, _ k: String) -> Double? {
        switch k {
        case "maxWind": return n.wind
        case "maxGust": return n.gust
        case "maxWave": return n.wave
        case "maxPeriod": return n.period
        case "minVis": return n.vis
        default: return nil
        }
    }
    static func missing(_ spec: [String: Any]?, _ n: Now, _ cur: Double? = nil, _ curNear: Bool = false) -> [Miss] {
        var out: [Miss] = []
        for k in LIMIT_KEYS {
            if lim(spec, k) <= 0 { continue }
            let x: Double? = k == "maxCurrent" ? cur : nowVal(n, k)
            if let x, x.isFinite { continue }
            out.append(Miss(key: k, label: LIMIT_LABEL[k] ?? k, why: missWhy(k, curNear)))
        }
        return out
    }
    // ★★★ 옛 wxMissWhy (5.10) — 왜 없는지 하나씩 밝힌다. 자료를 지어내지는 않는다
    static func missWhy(_ key: String, _ curNear: Bool = false) -> String {
        let m = Wx.shared.wx?["m"] as? [String: Any]
        if key == "maxCurrent" { return curNear ? "이 시각의 조류 예보가 아직 없습니다" : "10km 안에 조류예보 지점이 없어 조류를 알 수 없습니다" }
        if key == "maxWave" || key == "maxPeriod" {
            if (m?["_noSea"] as? Bool) == true { return "바다에서 떨어진 위치(육지·강 안쪽)라 파도 예보가 없습니다" }
            return "이 시각의 파도 예보가 없습니다"
        }
        if key == "minVis" { return "이 시각의 시정 예보가 없습니다" }
        return "이 시각의 예보가 없습니다"
    }
    // 파도 값을 둘레의 바다 칸에서 가져왔으면 그 거리 (옛 wxData.m._near.km)
    static func nearKm() -> Int? {
        let m = Wx.shared.wx?["m"] as? [String: Any]
        guard let nr = m?["_near"] as? [String: Any], let k = (nr["km"] as? NSNumber)?.intValue, k > 0 else { return nil }
        return k
    }
    // 옛 reefStage — 세일 배만. 1단 리프 풍속이 없으면 말하지 않는다
    static func reef(_ type: String, _ spec: [String: Any]?, _ wind: Double?) -> Int? {
        if type != "sail" { return nil }
        let r1 = lim(spec, "reef1"), r2 = lim(spec, "reef2"), r3 = lim(spec, "reef3")
        guard r1 > 0, let w = wind, w.isFinite else { return nil }
        if r3 > 0 && w >= r3 { return 3 }
        if r2 > 0 && w >= r2 { return 2 }
        if w >= r1 { return 1 }
        return 0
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
