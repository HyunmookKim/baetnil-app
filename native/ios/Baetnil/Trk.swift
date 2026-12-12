import Foundation
import UIKit
import CoreLocation

// ★★★ 항해 항적 기록 — 옛 앱 index.html 의 trk* (5.3 ~ 5.57) 를 한 줄씩 옮긴 것. 새 방법은 하나도 없다. (안드로이드 Trk.kt 와 같다)
//
//   · 점은 기록 장치(BaetnilTrackRec — 옛 BaetnilTrack.swift 그대로)가 화면과 상관없이 파일에 쌓는다.
//   · 앱은 깨어 있을 때 가져와서(drain) 옛 앱과 같은 거르개(지어낸 자리 · 지난 기록 찌꺼기 · 위성 아닌 점 · 50m 보다 흐린 점)를 걸고,
//     이미 담은 점과 합쳐 시각으로 세운 뒤 기록 간격(OsmAnd)을 건다 — trkBufDrain.
//   · 기록 중인 것은 기기에 200점씩 묶어 담는다(bt_trk · bt_trkp0 …) — 앱이 죽어도 이어 붙인다(trkResume).
//   · 쌓이는 동안 항해에 넣어 두고(기기에만), 멈출 때 한 번 올린다(trkStop).
//   · 화면을 끈 동안 점이 안 들어왔으면 재서 알린다(trkBgHide · trkBgShow).
//
//   옛 trkNow 의 칸 이름을 그대로 쓴다: vid · boat · from · pts · bufGot · bufAdd · often · mock · old · net · sat · blur ·
//   saved · nat · pad · padSaid · bufRun · bufBytes · relaunch · stills · bgAt · bgN · bgBad · bgSec · wait · got · drop

/// 화면을 고치라는 신호 (옛 trkLive — 숫자와 선만 제자리에서 고친다)
@MainActor
final class TrkTick: ObservableObject {
    static let shared = TrkTick()
    @Published var n = 0
}

/// 기기 위치 권한 — 옛 앱 부품(background-geolocation)이 addWatcher(requestPermissions: true) 에서 하던 그대로.
///   아직 안 물었으면 「항상」 으로 묻는다(아이폰은 먼저 「앱을 사용하는 동안」 을 보여 주고, 나중에 「항상」 으로 바꿀지 다시 묻는다).
@MainActor
final class TrkAuth: NSObject, CLLocationManagerDelegate {
    static let shared = TrkAuth()
    private var lm: CLLocationManager?
    private var wait: CheckedContinuation<CLAuthorizationStatus, Never>?
    func ask() async -> CLAuthorizationStatus {
        let st = CLLocationManager().authorizationStatus
        if st != .notDetermined || wait != nil { return st }
        return await withCheckedContinuation { c in
            wait = c
            let m = CLLocationManager(); m.delegate = self; lm = m
            m.requestAlwaysAuthorization()
        }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let st = manager.authorizationStatus
        MainActor.assumeIsolated {
            if st == .notDetermined { return }
            wait?.resume(returning: st); wait = nil
        }
    }
}

@MainActor
enum Trk {
    private static let KEY = "bt_trk"
    private static let CHUNK = 200
    private static func pkey(_ i: Int) -> String { KEY + "p" + String(i) }
    static let INT_KEY = "bt_trkint"
    static let INT_OPTS = [1, 2, 3, 5, 10, 15, 20, 30, 60, 90, 120, 180, 300]   // 초 — OsmAnd 「기록 간격」 값
    private static let OSM_MS: Int64 = 5000         // 기본 기록 간격 (OsmAnd 기본 5초)
    private static let OSM_ACC = 50.0               // OsmAnd: 정확도를 안 주거나 50m 보다 흐리면 안 남긴다
    private static let GPS_ACC = 30.0
    private static let FIRST_WAIT: Int64 = 90000
    private static let BEFORE_MS: Int64 = 60000     // 항해 시작보다 이만큼 넘게 앞선 점은 지난 기록의 찌꺼기 (5.34)
    static let QUIET_S = 300                        // 이만큼 안 들어오면 화면에 밝힌다
    private static let PAD_S: Int64 = 180
    private static let BG_MIN_S = 180               // 3분 — 이보다 짧게 껐다 켠 것은 판정하지 않는다
    private static let BG_SAID = "bt_trkbgsaid"
    private static let GUIDE_KEY = "bt_trkguide"

    private static var prefs: UserDefaults { UserDefaults.standard }

    /// 옛 trkNow — 점(pts) 말고 나머지 칸은 옛 이름 그대로 m 에 둔다
    final class Now {
        var m: [String: Any]; var pts: [Track.Pt]
        init(_ m: [String: Any], _ pts: [Track.Pt]) { self.m = m; self.pts = pts }
        var vid: String { (m["vid"] as? String) ?? "" }
        var boat: String { (m["boat"] as? String) ?? "" }
        var from: String { (m["from"] as? String) ?? "" }
        func num(_ k: String) -> Double { let v = (m[k] as? NSNumber)?.doubleValue ?? 0; return v.isFinite ? v : 0 }
        func flag(_ k: String) -> Bool { (m[k] as? Bool) ?? ((m[k] as? NSNumber)?.boolValue ?? false) }
        func has(_ k: String) -> Bool { m[k] != nil }
        func set(_ k: String, _ v: Any?) { m[k] = v ?? NSNull() }
        func cnt(_ k: String) { set(k, Int64(num(k)) + 1) }
    }
    private(set) static var now: Now?
    static func live() { TrkTick.shared.n += 1 }

    private static func nowMs() -> Int64 { Int64((Date().timeIntervalSince1970 * 1000).rounded(.down)) }
    private static func parse(_ t: String) -> Int64 { Track.ms(t) ?? 0 }

    // ── 기록 간격 (설정 › 항적 › 기록 간격)
    static func intSec() -> Int {
        if let s = prefs.string(forKey: INT_KEY), let d = Double(s), INT_OPTS.contains(Int(d)) { return Int(d) }
        return Int(OSM_MS / 1000)
    }
    static func intMs() -> Int64 { Int64(intSec()) * 1000 }
    private static func numU(_ n: Int, _ u: String) -> String { String(n) + (I18n.lang() == "ru" || I18n.lang() == "en" ? " " : "") + u }
    static func intLabel(_ sec: Int) -> String { sec <= 90 ? numU(sec, I18n.t("초")) : numU(sec / 60, I18n.t("분")) }
    static func intPick(_ sec: Int) {
        if !INT_OPTS.contains(sec) { return }
        prefs.set(String(sec), forKey: INT_KEY)
        // 기록 중이면 화면 갱신 주기만 바꾼다 — 아이폰 기록 장치는 거리 5m 마다 받고, 간격은 엔진(drain)이 건다
        if liveTask != nil { liveDrainOff(); liveDrainOn() }
        live()
    }

    static func on() -> Bool { now != nil }
    static func isOn(_ vid: String?) -> Bool { vid != nil && now?.vid == vid }

    // ══ 옛 trkSatPt — 위성 점인지는 공급원으로 가른다
    private static func satPt(_ q: [String: Any], _ ac: Double) -> Bool {
        let pv = (q["pv"] as? String) ?? ""
        if pv == "gps" { return true }
        if pv == "network" || pv == "fused" || pv == "passive" { return false }
        if pv == "ios" { return true }
        let hasMove = (q["sp"] != nil && !(q["sp"] is NSNull)) || (q["br"] != nil && !(q["br"] is NSNull))
        return hasMove || (ac.isFinite && ac <= GPS_ACC)
    }
    private static func numOf(_ q: [String: Any], _ k: String) -> Double { (q[k] as? NSNumber)?.doubleValue ?? .nan }
    private static func fixed5(_ v: Double) -> Double { (v * 1e5).rounded(.toNearestOrAwayFromZero) / 1e5 }
    private static func jsRound(_ v: Double) -> Double { (v + 0.5).rounded(.down) }

    // ══ ★★★ 5.4 — 쌓인 점을 시간순으로 끼워 넣는다 (옛 trkBufDrain 그대로)
    private static var draining = false
    @discardableResult static func drain() -> Int {
        guard let cur = now else { return 0 }
        if draining { return 0 }
        draining = true
        defer { draining = false }
        var n = 0
        let arr = TrkDev.drain().pts
        cur.set("bufGot", Int64(cur.num("bufGot")) + Int64(arr.count))
        if arr.isEmpty { return 0 }
        // ① 앱이 쓰는 모양으로 바꾸면서 같은 거르개를 건다
        var cand: [Track.Pt] = []
        let f0: Int64? = cur.from.isEmpty ? nil : parse(cur.from)
        for q in arr {
            let la = numOf(q, "la"), lo = numOf(q, "lo"), tq = numOf(q, "t")
            if !la.isFinite || !lo.isFinite || !tq.isFinite { continue }
            if numOf(q, "mk") == 1 { cur.cnt("mock"); continue }
            // ★ 5.34 — 이 항해를 시작하기 전에 찍힌 점은 받지 않는다 (시계 차이 1분은 봐준다)
            if let f0 = f0, Int64(tq) < f0 - BEFORE_MS { cur.cnt("old"); continue }
            let ac = numOf(q, "ac")
            if !satPt(q, ac) { cur.cnt("net"); continue }
            cur.cnt("sat")
            if !(ac.isFinite && ac >= 0 && ac <= OSM_ACC) { cur.cnt("blur"); continue }
            let spv = numOf(q, "sp")
            let sp: Double? = (spv.isFinite && spv >= 0) ? jsRound(spv * 10) / 10 : nil
            cand.append(Track.Pt(la: fixed5(la), lo: fixed5(lo), t: Track.iso(Int64(tq)), ac: Int(jsRound(ac)), sp: sp))
        }
        if cand.isEmpty { return 0 }
        let before = cur.pts.count
        // ② 이미 담은 점과 합쳐 시각으로 세운다
        let all = (cur.pts + cand).filter { $0.la.isFinite && $0.lo.isFinite && !$0.t.isEmpty }
            .enumerated().sorted { a, b in let x = parse(a.element.t), y = parse(b.element.t); return x != y ? x < y : a.offset < b.offset }.map { $0.element }
        // ③ 같은 시각은 하나만, 기록 간격(OsmAnd)을 건다 — 이미 남긴 점은 다시 거르지 않는다 · 「간격 이상」 이면 남긴다(>=)
        let kept0 = Set(cur.pts.map { $0.t })
        let gap = intMs()
        var out: [Track.Pt] = []
        var prevT: Int64 = -1
        for p in all {
            let tt = parse(p.t)
            if tt == prevT { continue }
            if !kept0.contains(p.t), let L = out.last, !(tt - parse(L.t) >= gap) { continue }
            out.append(p); prevT = tt
        }
        cur.pts = out   // ★ 5.40 — 줄이지 않는다
        n = max(0, out.count - before)
        cur.set("bufAdd", Int64(cur.num("bufAdd")) + Int64(n))
        cur.set("often", Int64(cur.num("often")) + Int64(max(0, cand.count - n)))
        bufMark(cur)
        keep()
        flush()
        live()
        return n
    }

    // 장치 쪽이 몇 점을 주었고 그중 몇 점을 담았는지 항해에 남긴다 (옛 trkBufMark)
    private static func bufMark(_ cur: Now) {
        guard let it = Store.shared.getRec(cur.boat, "voyage", cur.vid) else { return }
        Store.shared.putRec(cur.boat, "voyage", it.with(["trkSvc": ["got": Int64(cur.num("bufGot")), "add": Int64(cur.num("bufAdd"))]]), push: true)
    }

    // 장치가 지금 돌고 있나 · 몇 바이트 쌓였나 (옛 trkBufStat)
    @discardableResult static func bufStat() -> TrkDev.Status? {
        guard let cur = now else { return nil }
        let r = TrkDev.status()
        cur.set("bufRun", r.running); cur.set("bufBytes", r.bytes)
        if r.relaunch { cur.set("relaunch", true) }
        if r.pauses > 0 { cur.set("stills", r.pauses) }
        return r
    }

    // ══ 기기에 담기 — 200점씩 묶음 (옛 trkKeep · trkLoad · trkChunkRead, 5.14)
    private struct Kept { var n = 0; var head = ""; var last = ""; var chunks = 0 }
    private static var kept = Kept()
    private static func keepMeta(_ cur: Now, _ pn: Int) {
        var m = cur.m; m["v"] = 2; m["pn"] = pn; m["np"] = cur.pts.count
        prefs.set(JSONText.str(m), forKey: KEY)
    }
    static func keep() {
        guard let cur = now else {
            prefs.removeObject(forKey: KEY)
            for i in 0..<(max(kept.chunks, 1) + 2) { prefs.removeObject(forKey: pkey(i)) }
            kept = Kept(); return
        }
        let pts = cur.pts
        let pn = (pts.count + CHUNK - 1) / CHUNK
        // 뒤에 붙기만 했나 — 앞은 그대로이고, 전에 적은 마지막 점도 제자리에 있다
        let onlyAdded = kept.n > 0 && pts.count >= kept.n && (pts.first?.t ?? "") == kept.head && pts[kept.n - 1].t == kept.last
        let from = onlyAdded ? (kept.n - 1) / CHUNK : 0
        if from < pn {
            for i in from..<pn {
                let part = Array(pts[(i * CHUNK)..<min((i + 1) * CHUNK, pts.count)])
                prefs.set(Track.encode(part) ?? arrStr(Track.toJson(part)), forKey: pkey(i))
            }
        }
        keepMeta(cur, pn)
        if pn < kept.chunks { for i in pn..<kept.chunks { prefs.removeObject(forKey: pkey(i)) } }
        kept = Kept(n: pts.count, head: pts.first?.t ?? "", last: pts.last?.t ?? "", chunks: pn)
    }
    private static func arrStr(_ a: [Any]) -> String {
        (try? JSONSerialization.data(withJSONObject: a)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }
    private static func chunkRead(_ v: String?) -> [Track.Pt] {
        let x = v ?? ""
        if x.hasPrefix("z1,") { return Track.decode(x) ?? [] }
        let a = (try? JSONSerialization.jsonObject(with: Data((x.isEmpty ? "[]" : x).utf8))) as? [Any] ?? []
        return Track.fromJson(a)
    }
    @discardableResult private static func load() -> Now? {
        if let raw = prefs.string(forKey: KEY), !raw.isEmpty {
            var m = JSONText.obj(raw)
            if m.isEmpty { now = nil }
            else if (m["v"] as? NSNumber)?.intValue == 2 {
                var pts: [Track.Pt] = []
                let pn = (m["pn"] as? NSNumber)?.intValue ?? 0
                for i in 0..<max(pn, 0) { pts += chunkRead(prefs.string(forKey: pkey(i))) }
                m["v"] = nil; m["pn"] = nil; m["np"] = nil
                kept = Kept(n: pts.count, head: pts.first?.t ?? "", last: pts.last?.t ?? "", chunks: (pts.count + CHUNK - 1) / CHUNK)
                now = Now(m, pts)
            } else {
                kept = Kept()
                let pts = Track.fromJson((m["pts"] as? [Any]) ?? []); m["pts"] = nil
                now = Now(m, pts)
            }
        } else { now = nil }
        // ★ 4.117 — 앱을 다시 열었는데 아직 기록 중이면 지켜보기도 다시 켠다
        if now != nil { watchStart() }
        return now
    }

    // ★ 멈추기 전까지 폰 하나에만 있으면 폰을 잃을 때 항해가 없어진다 — 쌓이는 동안 기기에 넣어 둔다 (옛 trkFlush · saveLocal)
    //   클라우드로는 여기서 안 올린다. 점마다 올리면 배터리를 더 먹는다.
    @discardableResult private static func flush() -> Bool {
        guard let cur = now, let it = Store.shared.getRec(cur.boat, "voyage", cur.vid) else { return false }
        let pts = cur.pts   // ★ 5.37 — OsmAnd 처럼 줄이지 않는다
        if pts.count < 2 { return false }
        cur.set("saved", cur.pts.count)
        keep()
        Store.shared.putRec(cur.boat, "voyage", it.with(["trk": Track.toJson(pts)]), push: false)
        return true
    }

    /// 옛 trkRaw — 기록 중이면 아직 저장 안 된 점까지 그린다
    static func withLive(_ o: J) -> J {
        guard let cur = now, cur.vid == o.id, !cur.pts.isEmpty else { return o }
        return o.with(["trk": Track.toJson(cur.pts)])
    }

    // ══ 1분마다 스스로 들여다본다 (옛 trkWatchStart — 점이 안 들어오면 「안 들어옴」 을 알릴 길이 없다)
    private static var watchTask: Task<Void, Never>?
    private static func watchStart() {
        if watchTask != nil { return }
        watchTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                if Task.isCancelled { break }
                if now == nil { watchStop(); break }
                drain(); padCheck()
                bufStat()
                live()
            }
        }
    }
    private static func watchStop() { watchTask?.cancel(); watchTask = nil }

    // 위성 점이 하나도 없으면 한 번 알린다 (옛 trkPadCheck — 아이패드 몫)
    @discardableResult private static func padCheck() -> Bool {
        guard let cur = now else { return false }
        if !cur.flag("pad") || cur.flag("padSaid") { return false }
        if cur.num("sat") > 0 { return false }
        if !(cur.num("bufGot") > 0) { return false }
        if (nowMs() - parse(cur.from)) / 1000 < PAD_S { return false }
        cur.set("padSaid", true); keep()
        Say.tell(I18n.t("이 기기에서 위성 위치(GPS)가 잡히지 않습니다. 와이파이 전용 아이패드처럼 GPS 장치가 없는 기기는 항적을 기록할 수 없습니다."), big: true)
        return true
    }

    // ★ 5.38 — 화면이 보이는 동안만 기록 간격(짧으면 5초)마다 가져와 그린다 (옛 trkLiveDrainOn)
    static var visible = true
    private static var liveTask: Task<Void, Never>?
    private static func liveDrainOn() {
        if liveTask != nil { return }
        liveTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(max(OSM_MS, intMs())) * 1_000_000)
                if Task.isCancelled { break }
                if now == nil { liveDrainOff(); break }
                if visible { drain() }
            }
        }
    }
    private static func liveDrainOff() { liveTask?.cancel(); liveTask = nil }

    // ══ 글 (옛 trkQuietFor · trkCountText)
    static func quietFor() -> Int {
        guard let cur = now else { return 0 }
        let last: Int64
        if let p = cur.pts.last { last = parse(p.t) } else if !cur.from.isEmpty { last = parse(cur.from) } else { return 0 }
        return max(0, Int((Double(nowMs() - last) / 1000).rounded()))
    }
    private static func firstWait(_ fromMs: Int64) -> Bool { nowMs() - fromMs < FIRST_WAIT }   // ac 는 NaN — 옛 trkFirstWait(NaN, …)
    static func countText() -> String {
        guard let cur = now else { return "" }
        if cur.pts.isEmpty && cur.num("wait") > 0 && firstWait(parse(cur.from)) {
            return I18n.t("GPS 신호를 찾고 있습니다. 위치가 정확해지면 첫 점을 기록합니다.")
        }
        var s = I18n.tsub("{n}개 지점", ["n": String(cur.pts.count)])
        let back = Int64(cur.num("bufAdd"))
        if back > 0 { s += " · " + I18n.tsub("화면이 꺼진 동안 {n}개 기록", ["n": String(back)]) }
        if cur.has("bufRun") && !cur.flag("bufRun") { s += " · " + I18n.t("백그라운드 기록이 꺼져 있습니다") }
        let q = quietFor()
        if q < QUIET_S { return s }
        return s + " · " + I18n.tsub("{n}분째 위치를 받지 못하고 있습니다", ["n": q / 60])
    }

    // 기록 장치가 「위성 위치를 받을 수 없다」 고 하면 그 까닭을 사람 말로 바꾼다 (옛 trkNoSatWhy 아이폰). '' 는 문제없음.
    private static func noSatWhy(_ r: TrkDev.Start?) -> String {
        switch r?.why ?? "" {
        case "no-gps": return "이 기기에는 위성 위치(GPS) 장치가 없어 항적을 기록할 수 없습니다."
        case "gps-off": return "휴대폰 위치 설정에서 GPS가 꺼져 있어 항적을 기록할 수 없습니다. 위치 설정에서 GPS를 켜 주세요."
        case "coarse": return "「정확한 위치」가 꺼져 있어 항적을 기록할 수 없습니다. 설정 › 뱃일 › 위치에서 「정확한 위치」를 켜 주세요."
        default: return ""
        }
    }

    // ══ 붙이기 (옛 trkAttach — 위치 권한을 받고 기록 장치를 켜고, 먼저 한 번 비워 온다)
    private static var attachWhy = ""
    private static var attachQuiet = false   // 이미 물어본 것(위치 권한 없음) — 더 말하지 않는다
    private static func attach() async -> Bool {
        guard let cur = now else { return false }
        // 옛 부품 addWatcher(requestPermissions: true) — 안내(trkGuide) 뒤에 묻는다
        let st = await TrkAuth.shared.ask()
        if st != .authorizedAlways && st != .authorizedWhenInUse { attachQuiet = true; await noAuth(); return false }
        let r = TrkDev.start()
        let why = noSatWhy(r)
        if !why.isEmpty { attachWhy = why; TrkDev.stop(); return false }
        cur.set("nat", r.started)   // 우리 기록 장치가 돌고 있다 → 항적은 그쪽 점으로만
        cur.set("pad", r.pad)       // 아이패드 — 위성 장치가 있는지 알 길이 없다 (padCheck)
        if cur.flag("nat") { liveDrainOn() }
        drain()
        keep()
        return cur.flag("nat")
    }
    // 위치를 아예 안 주셨을 때 (옛 trkErr NOT_AUTHORIZED) — 묻고 설정을 연다. 기록은 켜지 않는다.
    private static func noAuth() async {
        if await Say.ask(I18n.t("위치 정보를 가져오지 못해 항적을 기록할 수 없습니다.\n\n휴대폰의 위치 기능이 켜져 있는지, 뱃일에 위치를 허용하셨는지 확인해 주세요.\n\n설정을 여시겠습니까?"), ok: I18n.t("설정 열기")) {
            TrkDev.openSettings()
        }
    }

    // 켜기 전에 하는 말 — 이 기기에서 한 번 (옛 trkGuide · trkGuideText 아이폰)
    private static func guideText() -> String {
        I18n.t("항적을 기록하려면 두 가지가 필요합니다.") + "\n\n" +
        I18n.t("1. 곧 위치 권한을 묻는 창이 뜹니다. 「앱을 사용하는 동안 허용」을 누르십시오.") + "\n" +
        I18n.t("2. 잠시 뒤 아이폰이 「항상 허용으로 바꿀까요?」라고 다시 물어봅니다. 그때 「항상 허용」을 누르셔야 화면을 꺼도 기록됩니다.")
    }
    private static func guide() async -> Bool {
        if prefs.string(forKey: GUIDE_KEY) == "done" { return true }
        if !(await Say.ask(guideText() + "\n\n" + I18n.t("시작할까요?"), ok: I18n.t("기록 시작"))) { return false }
        prefs.set("done", forKey: GUIDE_KEY)
        return true
    }

    /// ★ 켠다 — 왜 안 켜졌는지를 돌려준다. '' 면 잘 켜진 것 (옛 trkStart 그대로).
    ///   옛 앱의 「웹에서는…」 · 「이 버전에는 항적 기능이 없습니다…」 는 새 앱에 해당하지 않아 뺐다.
    ///   아이폰은 알림 허락을 묻지 않는다 (옛 앱도 아이폰에서는 알림 거절을 말하지 않았다).
    static func start(_ vid: String) async -> String {
        if !(await Loc.may(false)) { return "항적을 기록하려면 로그인하고 위치 정보 이용에 동의해 주세요." }
        if !(await guide()) { return "" }               // 사람이 그만두겠다고 한 것 — 말 안 한다
        if now?.vid == vid { return "" }
        if now != nil { await stop() }
        let boat = Store.shared.boat?.id ?? ""
        // ★★★ 5.57 — 이 항해에 이미 찍힌 점이 있으면(도착을 되돌려 「다시 시작」 한 때) 그 뒤에 이어 붙인다
        let before = Store.shared.getRec(boat, "voyage", vid).map { Track.fromJson($0.arr("trk")) } ?? []
        now = Now(["vid": vid, "boat": boat, "from": Track.iso(nowMs()), "id": NSNull()], before)
        keep()
        attachWhy = ""; attachQuiet = false
        let ok = await attach()
        if !ok {
            now = nil; keep(); live()
            if attachQuiet { return "" }
            return attachWhy.isEmpty ? "위치를 받지 못했습니다. 휴대폰의 위치 서비스가 켜져 있는지 확인해 주세요." : attachWhy
        }
        watchStart()                                   // ★ 4.117 — 위치가 끊기면 화면에 밝힌다
        Store.shared.status = I18n.t("항적 기록을 시작했습니다")
        live()
        return ""
    }

    /// 켜고, 안 되면 왜 안 되는지 말한다 — 부르는 자리는 전부 이것을 쓴다 (옛 trkStartSay)
    static func startSay(_ vid: String, quiet: Bool = false) {
        Task { @MainActor in
            let why = await start(vid)
            if !why.isEmpty && !quiet { Say.tell(I18n.t(why)) }
            live()
        }
    }
    /// 사람이 손으로 멈춘다 (옛 trkStopSay)
    static func stopSay() { Task { @MainActor in await stop(); live() } }

    /// 멈춘다 (옛 trkStop) — ★★★ 5.3 비우는 것이 먼저다. 남긴 점을 그대로 항해에 저장하고(OsmAnd), 받은·버린 점 수를 남긴다.
    @discardableResult static func stop() async -> [Track.Pt]? {
        drain()
        TrkDev.stop()
        let cur = now
        watchStop()
        liveDrainOff()
        now = nil; keep(); live()
        guard let cur = cur else { return nil }
        let pts = cur.pts.filter { $0.la.isFinite && $0.lo.isFinite }
        if pts.count >= 2, let it = Store.shared.getRec(cur.boat, "voyage", cur.vid) {
            var st: [String: Any] = ["got": Int64(cur.num("got")), "kept": cur.pts.count, "drop": Int64(cur.num("drop")),
                                     "mock": Int64(cur.num("mock")), "saved": pts.count]
            for k in ["blur", "often", "net"] where cur.num(k) > 0 { st[k] = Int64(cur.num(k)) }
            if cur.num("old") > 0 { st["old"] = Int64(cur.num("old")) }
            if cur.flag("relaunch") { st["relaunch"] = true }
            if cur.num("stills") > 0 { st["stills"] = Int64(cur.num("stills")) }
            // ★ 클라우드로는 여기서 한 번만 올린다
            Store.shared.putRec(cur.boat, "voyage", it.with(["trk": Track.toJson(pts), "trkStat": st, "trkRule": "osmand"]), push: true)
        }
        // ★ 확인자료에는 「켠 시각 ~ 끈 시각 ~ 점 몇 개」 한 줄만 남긴다 (옛 lgTrack)
        Loc.lgTrack(cur.from, Track.iso(nowMs()), cur.pts.count)
        // ★ 기록하는 동안 미뤄 둔 공개 사본을 여기서 한 번 (옛 앱 trkStop → pubRefresh)
        Pub.refresh()
        return pts
    }

    // ★★★ 4.139 — 지우기 전에 부른다. 먼저 멈춰야 여태 모은 점이 그 항해에 저장되고 휴지통 사본에도 들어간다 (옛 trkStopFor)
    @discardableResult static func stopFor(_ vid: String) async -> Bool {
        if now?.vid != vid { return false }
        await stop()
        Say.snack(I18n.t("항적 기록을 중지했습니다"))
        return true
    }
    // 이미 없어진 뒤에 거는 그물 (옛 trkDropIfGone) — 다른 배로 바꿨거나 기록 중이던 항해가 없다
    @discardableResult static func dropIfGone() async -> Bool {
        guard let cur = now else { return false }
        let otherBoat = !cur.boat.isEmpty && cur.boat != (Store.shared.cur ?? "")
        let gone = Store.shared.getRec(cur.boat, "voyage", cur.vid) == nil
        if !otherBoat && !gone { return false }
        await stop()
        Say.snack(I18n.t("기록 중이던 항해를 찾을 수 없어 항적 기록을 중지했습니다"), "bad")
        return true
    }
    /// 배를 바꾸기 전 (옛 switchBoat — 항적은 지금 배의 항해에만 적힌다. 바꾸기 전에 멈춰야 점이 남는다)
    static func beforeSwitch() async {
        if now == nil { return }
        await stop()
        Say.snack(I18n.t("배를 변경하여 항적 기록을 중지했습니다"), "bad")
    }
    /// Store.pick — 다른 배로 바꾸기 직전
    static func boatPicking(_ id: String) {
        guard let n = now, n.boat != id else { return }
        Task { @MainActor in await beforeSwitch() }
    }
    /// 로그아웃 · 다른 사람 로그인 — 옛 앱 setCurBoat 끝의 그물 (trkDropIfGone)
    static func boatChanged() { Task { @MainActor in await dropIfGone() } }

    /// 앱을 켰을 때 — 기록 중이던 것이 있으면 이어 붙인다 (옛 trkResume)
    static func resume() {
        Task { @MainActor in
            load(); live()
            if now == nil {
                // ★★★ 5.34 — 앱 쪽에 기록 중인 항해가 없는데 장치만 돌고 있으면 끈다
                if TrkDev.status().running { TrkDev.stop(); _ = TrkDev.drain() }
                return
            }
            // 앱이 꺼져 있는 사이에 그 항해가 없어졌을 수 있다 — 그러면 되살리지 않는다
            if await dropIfGone() { return }
            now?.set("id", nil)
            _ = await attach()
            live()
        }
    }

    // ══ ★★★ 4.124 — 화면을 끈 동안 정말로 위치가 들어왔는가를 앱이 스스로 잰다 (옛 trkBgHide · trkBgShow)
    static func appHidden() {
        visible = false
        guard let cur = now else { return }
        cur.set("bgAt", nowMs()); cur.set("bgN", cur.pts.count); keep()
    }
    static func appVisible() {
        visible = true
        // ★★★ 5.3 — 얼었다 깬 그 순간에 쌓인 점을 곧바로 가져온다
        drain()
        bufStat()
        bgShow()
        live()
    }
    private static func bgShow() {
        guard let cur = now, cur.num("bgAt") > 0 else { return }
        let sec = Int((Double(nowMs()) - cur.num("bgAt")) / 1000)
        let got = cur.pts.count - Int(cur.num("bgN"))
        cur.set("bgAt", 0); cur.set("bgN", 0)
        if sec >= BG_MIN_S && got <= 0 {
            cur.set("bgBad", Int64(cur.num("bgBad")) + 1)
            cur.set("bgSec", Int64(cur.num("bgSec")) + Int64(sec))
            bgMark(cur, Int64(cur.num("bgBad")), Int64(cur.num("bgSec")))
            Task { @MainActor in await bgSay(sec) }
        }
        keep()
    }
    // 항해 기록에 남긴다 — 나중에 「이 항해는 왜 끊겼나」 를 되짚을 수 있어야 한다
    private static func bgMark(_ cur: Now, _ n: Int64, _ sec: Int64) {
        guard let it = Store.shared.getRec(cur.boat, "voyage", cur.vid) else { return }
        Store.shared.putRec(cur.boat, "voyage", it.with(["trkBg": ["n": n, "sec": sec]]), push: true)
        live()
    }
    // 한 번만 말한다 — 자리(항해일지 화면)에는 늘 남는다
    private static func bgSay(_ sec: Int) async {
        if prefs.string(forKey: BG_SAID) == "done" { return }
        prefs.set("done", forKey: BG_SAID)
        let min = max(1, Int((Double(sec) / 60).rounded()))
        let yes = await Say.ask(I18n.tsub("화면이 꺼져 있던 {m}분 동안 위치 정보가 한 번도 수신되지 않았습니다.", ["m": min]) + "\n\n" +
            I18n.t("이 휴대폰이 뱃일을 절전 상태로 전환하고 있습니다. 이대로 두면 화면을 끌 때마다 항적이 끊깁니다."), ok: I18n.t("해결 방법 보기"))
        if yes { await wakeHelp() }
    }
    // 폰이 앱을 재우지 않게 하는 법 (옛 trkWakeHelpText 아이폰 · trkWakeHelp)
    private static func wakeHelpText() -> String {
        I18n.t("1. 설정 › 뱃일 › 위치 → 「항상」을 선택해 주세요.") + "\n" +
        I18n.t("2. 설정 › 뱃일 › 백그라운드 앱 새로 고침 → 켜 주세요.") + "\n" +
        I18n.t("3. 저전력 모드가 켜져 있으면 항해 중에는 꺼 주세요.")
    }
    static func wakeHelp() async {
        if !(await Say.ask(I18n.t("항적이 끊기지 않게 하려면") + "\n\n" + wakeHelpText(), ok: I18n.t("설정 열기"), no: I18n.t("닫기"))) { return }
        TrkDev.openSettings()
    }
    static func wakeHelpSay() { Task { @MainActor in await wakeHelp() } }

    // ══ 도착 (옛 voyInAt · trkAfterIn · trkCutAfterIn · voyArrived) — 도착을 어떤 길로 찍든 여기로 모인다
    private static func hm(_ s: String) -> (Int, Int)? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard let r = t.range(of: "^(\\d{1,2}):(\\d{2})", options: .regularExpression) else { return nil }
        let p = t[r].split(separator: ":")
        guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]) else { return nil }
        return (h, m)
    }
    private static func dayMs(_ d: String, _ t: (Int, Int), plusDay: Bool) -> Int64? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = .current; f.dateFormat = "yyyy-MM-dd"
        guard var day = f.date(from: String(d.prefix(10))) else { return nil }
        if plusDay { day = Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day }
        guard let at = Calendar.current.date(bySettingHour: t.0, minute: t.1, second: 0, of: day) else { return nil }
        return Int64((at.timeIntervalSince1970 * 1000).rounded())
    }
    // 옛 voyInMs — 도착 날짜(dateIn)가 있으면 그 날짜, 없으면 출발 날짜. 도착이 출발보다 이르면 자정을 넘긴 것이다.
    private static func inAt(_ o: J) -> Int64? {
        guard let d = o.s("date"), !d.trimmingCharacters(in: .whitespaces).isEmpty,
              let tin = hm(o.s("timeIn") ?? "") else { return nil }
        if let dIn = o.s("dateIn"), !dIn.trimmingCharacters(in: .whitespaces).isEmpty { return dayMs(dIn, tin, plusDay: false) }
        var next = false
        if let tout = hm(o.s("timeOut") ?? "") { next = tin.0 * 60 + tin.1 < tout.0 * 60 + tout.1 }
        return dayMs(d, tin, plusDay: next)
    }
    private static func cutAfterIn(_ o: J) -> (J, Int) {
        guard let at = inAt(o) else { return (o, 0) }
        let ok = at + 5 * 60000   // ★ 도착을 찍는 데 몇 분 걸릴 수 있다 — 5분은 봐 준다
        let all = o.arr("trk")
        let keepA = all.filter { e in
            guard let t2 = ((e as? [String: Any])?["t"] as? String).flatMap({ Track.ms($0) }) else { return true }
            return !(t2 > ok)
        }
        let n = all.count - keepA.count
        if n == 0 { return (o, 0) }
        return (o.with(["trk": keepA]), n)
    }

    /// 항해일지 [저장] — 기록 창이 들고 있던 것으로 덮을 때 항적 칸은 기기에 있는 최신 것을 지킨다.
    /// 도착 시각을 적었으면 그것이 도착이다 — 항적을 멈추고 도착 뒤 점을 잘라낸다 (옛 voyTime → voyArrived).
    static func saveVoyage(_ o0: J) {
        Task { @MainActor in
            guard let boat = Store.shared.boat?.id else { return }
            let id = o0.id
            if id.isEmpty { return }
            var o = o0
            let arrived = !(o.s("timeIn") ?? "").trimmingCharacters(in: .whitespaces).isEmpty
            if arrived && now?.vid == id { await stop() }
            if let db = Store.shared.getRec(boat, "voyage", id) {
                var m = o.o
                for k in ["trk", "trkSvc", "trkBg", "trkStat", "trkRule"] { if let v = db.o[k] { m[k] = v } }
                o = J(o: m)
            }
            var cut = 0
            if arrived { let (x, n) = cutAfterIn(o); o = x; cut = n }
            Store.shared.putRec(boat, "voyage", o, push: true)
            if cut > 0 { Say.tell(I18n.tsub("도착 후에 기록된 점 {n}개를 제외했습니다.", ["n": cut]), kind: "good") }
            live()
        }
    }
    /// 항해일지 [+] — 「지금 나간다」 는 뜻이다. 만들어 바로 저장하고 항적을 켠다 (옛 addVoyage)
    static func addVoyage(_ v: J) {
        guard let boat = Store.shared.boat?.id else { return }
        Store.shared.putRec(boat, "voyage", v, push: true)
        let id = v.id
        if !id.isEmpty { startSay(id) }
    }
    /// 항해를 지우기 전 (옛 mrDel → trkStopFor)
    static func beforeDelete(_ vid: String, then: @escaping @MainActor () -> Void) {
        Task { @MainActor in await stopFor(vid); then() }
    }
}
