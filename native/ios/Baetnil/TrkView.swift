import Foundation

// ★ 항해 한 건을 지도에 올릴 때 쓰는 셈 — 옛 앱 trkRaw · trkPoints · trkGap · trkLine · trkGapList · trkGapText 를 그대로 (안드로이드 TrkView.kt 와 같다).
//   · 항적이 있으면 출발·도착 표시는 항적의 첫 점·끝 점에 둔다 (5.37, OsmAnd 방식). 없으면 사람이 찍은 위치(posOut · posIn).
//   · 선은 받은 점을 **그대로** 긋는다 — 그릴 때 거르지 않는다 (5.37).
//   · 앞 점과 6분 이상 벌어졌고 그 간격이 바로 앞 간격의 10배 이상이면 거기서 선을 끊는다 (OsmAnd SavingTrackHelper).
//   ★ 점에 적힌 시각(t)은 세계시(UTC)라 사람에게 보일 때는 폰 시각으로 바꾼다.
enum TrkView {
    static let SEG_MS: Int64 = 360_000   // TRK_OSM_SEG_MS
    static let SEG_X: Int64 = 10         // TRK_OSM_SEG_X

    struct Raw { let la: Double; let lo: Double; let t: String }
    struct Gap { let from: String; let to: String; let sec: Int64 }

    private static func ms(_ iso: String?) -> Int64? { iso.flatMap { Track.ms($0) } }
    private static func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue ?? (v as? String).flatMap(Double.init) }

    static func raw(_ it: J) -> [Raw] {
        it.arr("trk").compactMap { e in
            guard let o = e as? [String: Any], let la = num(o["la"]), let lo = num(o["lo"]), la.isFinite, lo.isFinite else { return nil }
            return Raw(la: la, lo: lo, t: Val.str(o["t"]))
        }
    }

    private static func pos(_ e: Any?) -> (Double, Double)? {
        guard let o = e as? [String: Any], let la = num(o["lat"]), let lo = num(o["lon"]) else { return nil }
        return (la, lo)
    }

    static func points(_ it: J) -> [MPt] {
        var out: [MPt] = []
        func push(_ p: (Double, Double)?, _ label: String, _ time: String?, _ key: String) {
            if let p { out.append(MPt(lat: p.0, lon: p.1, label: label, time: time ?? "", key: key)) }
        }
        let line = raw(it)
        push(line.count > 1 ? (line[0].la, line[0].lo) : pos(it.o["posOut"]), I18n.t("출발"), it.s("timeOut"), "wxOut")
        let logs = it.arr("logs").compactMap { $0 as? [String: Any] }.sorted { Val.str($0["time"]) < Val.str($1["time"]) }
        for g in logs {
            let k = Val.str(g["kind"])
            push(pos(g["pos"]), !k.isEmpty ? I18n.t(k) : I18n.t("기록@@점"), Val.str(g["time"]), "log:" + Val.str(g["id"]))
        }
        // 기록 중인 항해는 끝 점이 아직 도착이 아니다 — 새 앱은 아직 자동 기록을 안 하므로 늘 끝난 항적이다
        push(line.count > 1 ? (line[line.count - 1].la, line[line.count - 1].lo) : pos(it.o["posIn"]), I18n.t("도착"), it.s("timeIn"), "wxIn")
        return out
    }

    static func gap(_ a: Raw?, _ b: Raw?, _ pre: Raw?) -> Bool {
        guard let a, let b, let ta = ms(a.t), let tb = ms(b.t) else { return false }
        let dt = tb - ta
        if dt < SEG_MS { return false }
        guard let pre, let tp = ms(pre.t) else { return false }
        return dt >= SEG_X * (ta - tp)
    }

    static func line(_ it: J) -> [MPt]? {
        var out: [MPt] = []
        var prev: Raw? = nil, prev2: Raw? = nil
        for p in raw(it) {
            out.append(MPt(lat: p.la, lon: p.lo, brk: prev != nil ? gap(prev, p, prev2) : false))
            prev2 = prev; prev = p
        }
        return out.count > 1 ? out : nil
    }

    static func gaps(_ it: J) -> [Gap] {
        // 옛 앱은 거르지 않은 원래 배열(a[i-2])을 본다
        let a: [Raw?] = it.arr("trk").map { e in
            (e as? [String: Any]).map { o in Raw(la: num(o["la"]) ?? .nan, lo: num(o["lo"]) ?? .nan, t: Val.str(o["t"])) }
        }
        var out: [Gap] = []
        if a.count < 2 { return out }
        for i in 1..<a.count {
            if !gap(a[i - 1], a[i], i >= 2 ? a[i - 2] : nil) { continue }
            let t1 = ms(a[i - 1]!.t), t2 = ms(a[i]!.t)
            out.append(Gap(from: a[i - 1]!.t, to: a[i]!.t, sec: (t1 != nil && t2 != nil) ? Int64((Double(t2! - t1!) / 1000).rounded()) : 0))
        }
        return out
    }

    static func hm(_ iso: String) -> String {
        guard let m = ms(iso) else { return "" }
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: Double(m) / 1000))
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    // 「14:10 ~ 14:30 · 20분」 — tsub('{m}분')
    static func gapText(_ g: Gap) -> String {
        let m = max(Int64(1), Int64((Double(g.sec) / 60).rounded()))
        return hm(g.from) + " ~ " + hm(g.to) + " · " + I18n.tsub("{m}분", ["m": m])
    }

    static func has(_ it: J) -> Bool { !points(it).isEmpty || it.arr("trk").count > 1 }
}
