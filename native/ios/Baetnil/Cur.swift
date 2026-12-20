import Foundation

// ★★★ 옛 5.10 — 조류 (해양수산부 국립해양조사원 조류예보 · 시계열) 그대로. 안드로이드 Cur.kt 와 같다.
//   깃허브 작업(current.yml)이 매일 받아 current.json 으로 둔다. 한 시간 간격 · 유속 cm/s · 유향 16방위.
//   공공누리 제1유형 — 출처를 화면에 적는다.
//   ★ 거리는 10km 까지만 쓴다. 조류는 물길 모양에 따라 몇 km 만 달라져도 세기·방향이 크게 바뀐다(좁은 수로 안과 밖).
@MainActor
final class Cur: ObservableObject {
    static let shared = Cur()
    static let NEAR_KM = 10.0
    @Published var data: [String: Any]? = nil
    private var loaded = false
    private let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("current.json")

    private init() {
        // 담아 둔 조류예보 (옛 idbGet('curcache'))
        if let d = try? Data(contentsOf: file) { data = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] }
    }

    nonisolated private static func fetch(_ u: String) async -> Data? {
        guard let url = URL(string: u), let (d, r) = try? await URLSession.shared.data(from: url), (r as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return d
    }

    // 옛 loadCur — 한국 바다(옛 wxNeedKR)일 때만 받는다. 못 받으면 담아 둔 것을 쓴다
    func load(_ lat: Double, _ lon: Double) async {
        if loaded || Berth.countryAt(lat, lon) != "kr" { return }
        loaded = true
        guard let d = await Cur.fetch(News.DATA_BASE + "current.json") else { return }
        guard let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], j["spots"] is [Any] else { return }
        data = j
        try? d.write(to: file)
    }

    // 옛 curNearAt — 가장 가까운 조류예보 지점 (10km 안)
    struct Near { let s: [String: Any]; let dist: Double }
    func nearAt(_ lat: Double?, _ lon: Double?) -> Near? {
        guard let spots = data?["spots"] as? [Any], let lat, let lon else { return nil }
        var best: [String: Any]? = nil
        var bd: Double = 1e9
        for e in spots {
            guard let s = e as? [String: Any] else { continue }
            guard let la = (s["la"] as? NSNumber)?.doubleValue, let lo = (s["lo"] as? NSNumber)?.doubleValue, la.isFinite, lo.isFinite else { continue }
            let d: Double = Wx.hav(lat, lon, la, lo)
            if d < bd { bd = d; best = s }
        }
        guard let b = best, bd <= Cur.NEAR_KM else { return nil }
        return Near(s: b, dist: bd)
    }

    // 16방위 → 흘러가는 쪽 각도(°)
    private static let DIR16 = ["북","북북동","북동","동북동","동","동남동","남동","남남동","남","남남서","남서","서남서","서","서북서","북서","북북서"]
    static func dirDeg(_ txt: String?) -> Double? {
        let k: String = (txt ?? "").trimmingCharacters(in: .whitespaces)
        guard let i = DIR16.firstIndex(of: k) else { return nil }
        return Double(i) * 22.5
    }

    // 옛 curAt — 그 시각의 조류 { kt, dir(°), txt }. 자료의 시각은 한국 시간(KST)이다 — 폰 시간대와 상관없이
    struct At { let kt: Double; let dir: Double?; let txt: String }
    static func at(_ ts: Double, _ near: Near?) -> At? {
        guard let near, ts > 0 else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 9 * 3600)!
        let c = cal.dateComponents([.year, .month, .day, .hour], from: Date(timeIntervalSince1970: ts / 1000))
        let day: String = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        let h: Int = c.hour ?? 0
        guard let row = (near.s["v"] as? [String: Any])?[day] as? [Any], h < row.count else { return nil }
        var v: Double? = (row[h] as? NSNumber)?.doubleValue
        if v == nil, let s = row[h] as? String { v = Double(s) }
        guard let x = v, x.isFinite else { return nil }
        var dtx: String? = nil
        if let dr = (near.s["dir"] as? [String: Any])?[day] as? [Any], h < dr.count { dtx = dr[h] as? String }
        return At(kt: x * 0.0194384, dir: dirDeg(dtx), txt: dtx ?? "")
    }
}
