import Foundation
import JavaScriptCore

/*
 * ★ 조화상수 물때 (옛 앱 5.2 · 5.10 — hcTidePts · hcVal · loadHcModel) — 안드로이드 HcJs.kt 와 같다
 *   관 물때표(한국 · 일본)가 없는 바다에서, 가까운 조위관측소(150km 안)의 분조별 진폭 · 위상으로 만조 · 간조를 셈한다.
 *   ★ 셈은 손으로 다시 쓰지 않는다 — ci/hc-extract.js 가 옛 index.html 의 계산기를 글자 그대로 떼어 낸 i18n/hc.js 를
 *     JavaScriptCore 에서 돌린다. 틀려도 티가 안 나는 셈이라 검증된 옛 코드를 그대로 쓴다.
 */
@MainActor final class HcJs: ObservableObject {
    static let shared = HcJs()
    struct Hc { let pts: [Wx.TP]; let name: String; let dist: Double; let hat: Double?; let model: Bool; let safe: Bool; let pad: Double }
    @Published var ver = 0               // 셈이 끝나면 화면이 다시 그린다
    private var ctx: JSContext? = nil
    private var booted = false
    private var modelTried = false
    private var got: [String: Hc?] = [:]
    // ★ 옛 omCalib — Open-Meteo 참고용 물때를 가까운 조화상수 점에 맞춘 보정 (시각 · 조차 · 기준면)
    struct Cal { let lagMs: Double; let lagMin: Int; let k: Double; let hcMean: Double; let ref: String; let refKm: Double; let model: Bool }
    private var cals: [String: Cal] = [:]
    func calOf(_ lat: Double, _ lon: Double) -> Cal? { cals[key(lat, lon)] }
    private var busy = false

    private func key(_ lat: Double, _ lon: Double) -> String {
        String(format: "%.3f,%.3f,%d", lat, lon, Int(Date().timeIntervalSince1970 / 86400))
    }
    /** 이미 셈해 둔 것 (없으면 nil — want 로 부탁한다) */
    func cached(_ lat: Double, _ lon: Double) -> Hc? { got[key(lat, lon)] ?? nil }
    func tried(_ lat: Double, _ lon: Double) -> Bool { got[key(lat, lon)] != nil }

    private func boot() -> Bool {
        if booted { return ctx != nil }
        booted = true
        guard let u = Bundle.main.url(forResource: "hc", withExtension: "js", subdirectory: "i18n") ?? Bundle.main.url(forResource: "hc", withExtension: "js"),
              let js = try? String(contentsOf: u, encoding: .utf8), let c = JSContext() else { return false }
        c.evaluateScript(js)
        if c.exception != nil { return false }
        ctx = c
        return true
    }
    // 옛 loadHcModel — 위성 조석 모형 점은 커서(수 MB) 앱에 안 넣고 받아서 기기에 둔다. 한 번 받으면 바다에서도 된다
    private func model() async {
        if modelTried { return }
        modelTried = true
        let f = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("hc-eot20.txt")
        var b64: String? = nil
        if let u = URL(string: "https://baetnil.com/app/hc-eot20.txt"),
           let res = try? await URLSession.shared.data(from: u), (res.1 as? HTTPURLResponse)?.statusCode == 200,
           let s = String(data: res.0, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
            b64 = s
            try? FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? s.write(to: f, atomically: true, encoding: .utf8)
        } else if let s = try? String(contentsOf: f, encoding: .utf8), !s.isEmpty { b64 = s }
        guard let b64, let c = ctx else { return }
        c.objectForKeyedSubscript("btHcModel")?.call(withArguments: [b64])
    }
    // 옛 omCalib — 가장 가까운 조화상수 점(500km 안)의 Open-Meteo 해수면을 받아, 옛 셈 그대로 맞춰 본다 (btCalFit)
    private func calib(_ lat: Double, _ lon: Double) async -> Cal? {
        guard let c = ctx, let ns = c.objectForKeyedSubscript("btCalNear")?.call(withArguments: [lat, lon])?.toString(),
              let near = (try? JSONSerialization.jsonObject(with: Data(ns.utf8))) as? [String: Any],
              let nl = (near["lat"] as? NSNumber)?.doubleValue, let no = (near["lon"] as? NSNumber)?.doubleValue else { return nil }
        let u = "https://marine-api.open-meteo.com/v1/marine?latitude=" + String(format: "%.4f", nl) + "&longitude=" + String(format: "%.4f", no)
            + "&hourly=sea_level_height_msl&timezone=GMT&forecast_days=5"
        guard let url = URL(string: u), let res = try? await URLSession.shared.data(from: url), (res.1 as? HTTPURLResponse)?.statusCode == 200,
              let j = (try? JSONSerialization.jsonObject(with: res.0)) as? [String: Any], let h = j["hourly"] as? [String: Any],
              let tt = h["time"] as? [String], let vs = h["sea_level_height_msl"] as? [Any] else { return nil }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd'T'HH:mm"; f.timeZone = TimeZone(secondsFromGMT: 0)
        let ts: [Double] = tt.map { (f.date(from: $0)?.timeIntervalSince1970 ?? 0) * 1000 }
        guard let tJ = try? JSONSerialization.data(withJSONObject: ts), let vJ = try? JSONSerialization.data(withJSONObject: vs) else { return nil }
        let args: [Any] = [lat, lon, String(decoding: tJ, as: UTF8.self), String(decoding: vJ, as: UTF8.self)]
        guard let r = c.objectForKeyedSubscript("btCalFit")?.call(withArguments: args)?.toString(),
              let o = (try? JSONSerialization.jsonObject(with: Data(r.utf8))) as? [String: Any], (o["ok"] as? Bool) == true,
              let lag = (o["lagMs"] as? NSNumber)?.doubleValue, let k = (o["k"] as? NSNumber)?.doubleValue,
              let hm = (o["hcMean"] as? NSNumber)?.doubleValue else { return nil }
        return Cal(lagMs: lag, lagMin: (o["lagMin"] as? NSNumber)?.intValue ?? 0, k: k, hcMean: hm, ref: Val.str(o["ref"]),
                   refKm: (o["refKm"] as? NSNumber)?.doubleValue ?? 0, model: (o["model"] as? Bool) ?? false)
    }
    /** 그 자리의 조화상수 물때를 셈해 둔다 (옛 hcTidePts). 끝나면 ver 가 바뀐다 */
    func want(_ lat: Double, _ lon: Double) async {
        let k = key(lat, lon)
        if got[k] != nil || busy { return }
        busy = true
        defer { busy = false }
        if !boot() { got[k] = .some(nil); ver += 1; return }
        await model()
        var h: Hc? = nil
        if let s = ctx?.objectForKeyedSubscript("btHc")?.call(withArguments: [lat, lon])?.toString(),
           let o = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any] {
            let pts: [Wx.TP] = ((o["pts"] as? [[String: Any]]) ?? []).compactMap { p in
                guard let t = (p["t"] as? NSNumber)?.doubleValue, let v = (p["v"] as? NSNumber)?.doubleValue else { return nil }
                return Wx.TP(t: t, v: v, hi: (p["hi"] as? Bool) ?? false)
            }
            let sp = o["spot"] as? [String: Any]
            h = Hc(pts: pts, name: Val.str(sp?["name"]), dist: (sp?["dist"] as? NSNumber)?.doubleValue ?? 0,
                   hat: (o["hat"] as? NSNumber)?.doubleValue, model: (o["model"] as? Bool) ?? false,
                   safe: (o["safe"] as? Bool) ?? false, pad: (o["pad"] as? NSNumber)?.doubleValue ?? 0)
        }
        // 조화상수 물때가 없으면 참고용 물때로 내려간다 — 그 보정을 미리 재 둔다 (옛 renderWeather 의 omCalib)
        if h == nil, let c = await calib(lat, lon) { cals[k] = c }
        got[k] = .some(h)
        ver += 1
    }
}
