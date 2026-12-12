// 뱃일 — 아이폰 항적 쌓아 두기. 옛 앱 ios/App/App/BaetnilTrack.swift 의 BaetnilTrackRec 를 그대로 옮긴 것.
//   (캐퍼시터 플러그인 껍데기만 빼고, start · stop · drain · status 는 같은 일을 같은 모양으로 한다 — 안드로이드 TrkDev.kt 와 같은 문)
//
// ★ 쌓는 꼴도 안드로이드와 같다 — 한 줄에 점 하나, JSON
//   {"t":밀리초,"la":위도,"lo":경도,"ac":정확도,"sp":속도,"br":방향,"pv":"ios"}
//   (속도·방향은 음수면 모르는 것이라 안 적는다.)
//
// ★★★ 5.34 — 아이폰이 앱을 꺼도 기록이 다시 살아나게 (옛 머리말 그대로)
//   ① 기록 중인지를 폰에 적어 둔다(UserDefaults bt_trk_on). 입항하면 지운다.
//   ② 기록 중에는 큰 위치 변화 알림도 같이 켜고, iOS 17 부터는 백그라운드 위치 세션도 쥔다.
//   ③ 앱이 켜질 때(뒤에서 다시 켜진 것 포함) 가장 먼저 resumeIfNeeded() 를 부른다.
//   ★ 큰 위치 변화 알림이 주는 점은 기지국·와이파이 위치라 속도가 없고 흐리다 → 엔진 쪽 satPt 가 버린다(항적에 안 들어감).

import Foundation
import UIKit
import CoreLocation

enum TrkDev {
    struct Start { var started: Bool; var why: String?; var pad: Bool = false }
    struct Status { var running: Bool; var bytes: Int; var relaunch: Bool; var still: Bool; var pauses: Int }

    /// 기록을 켠다 (옛 BaetnilTrack.start)
    @MainActor static func start() -> Start {
        let st = CLLocationManager().authorizationStatus
        if st != .authorizedAlways && st != .authorizedWhenInUse {
            // ★ 권한이 없으면 켜지 않는다. 권한은 앱의 다른 자리에서 이미 받는다.
            return Start(started: false, why: "no-permission")
        }
        // ★★★ 5.32 — 「정확한 위치」 가 꺼져 있으면(iOS 14 부터) 위성 위치를 못 받는다.
        if CLLocationManager().accuracyAuthorization == .reducedAccuracy { return Start(started: false, why: "coarse") }
        // ★ 5.32 — 아이패드는 위성 장치가 있는지 알 수 없다. 아이패드인지만 알려 주고, 엔진이 실제로 위성 점이 들어오는지 본다.
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        BaetnilTrackRec.shared.begin()
        return Start(started: true, why: nil, pad: pad)
    }
    @MainActor static func stop() { BaetnilTrackRec.shared.end() }
    @MainActor static func drain() -> (pts: [[String: Any]], bad: Int) { BaetnilTrackRec.shared.drain() }
    @MainActor static func status() -> Status { BaetnilTrackRec.shared.status() }
    /// 앱 설정 화면 (옛 앱 BackgroundGeolocation.openSettings)
    @MainActor static func openSettings() {
        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u, options: [:], completionHandler: nil) }
    }
}

@MainActor
final class BaetnilTrackRec: NSObject, CLLocationManagerDelegate {
    static let shared = BaetnilTrackRec()
    nonisolated static let FILE = "baetnil_track.jsonl"
    nonisolated static let MAX_BYTES = 4 * 1024 * 1024        // 넘으면 앞 절반을 버린다 (안드로이드와 같다)
    static let ON_KEY = "bt_trk_on"               // 기록 중이면 true — 앱이 꺼졌다 켜져도 이어 붙이려고
    private var lm: CLLocationManager?
    private var running = false
    private var relaunched = false                // 앱이 꺼졌다 켜지며 스스로 이어 붙였나
    private var bgSession: AnyObject?             // iOS 17 CLBackgroundActivitySession
    private var liveTask: Task<Void, Never>?      // ★ 5.38 — iOS 17 CLLocationUpdate.liveUpdates 를 도는 Task
    private var stillNow = false                  // ★ 5.38 — 애플이 「멈춰 있음」 으로 위치를 쉬고 있나
    private var stills = 0                        //   몇 번 쉬었나
    nonisolated private let q = DispatchQueue(label: "kr.baetnil.track.file")

    nonisolated private func fileURL() -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(BaetnilTrackRec.FILE)
    }

    private func authOK() -> Bool {
        let m = CLLocationManager()
        let st = m.authorizationStatus
        if st != .authorizedAlways && st != .authorizedWhenInUse { return false }
        if m.accuracyAuthorization == .reducedAccuracy { return false }
        return true
    }

    /// 앱이 켜질 때 부른다 (메인 스레드). 기록 중이던 것이 있으면 곧바로 다시 켠다.
    func resumeIfNeeded() {
        guard UserDefaults.standard.bool(forKey: BaetnilTrackRec.ON_KEY) else { return }
        guard authOK() else { return }            // 그사이 권한을 끈 것 — 화면이 뜨면 거기서 까닭을 말한다
        relaunched = true
        begin()
    }

    // ★★★ 5.38 — 위치 받는 방식 (옛 앱 그대로)
    //   ① 정확도: 배터리일 때 Best, 충전 중일 때 BestForNavigation  ② 5m 움직일 때마다
    //   ④ iOS 17+ 는 CLLocationUpdate.liveUpdates (멈추면 저절로 쉬고 움직이면 다시 받는다) + CLBackgroundActivitySession
    //   ⑤ 앱이 꺼지면 다시 켜지는 장치(큰 위치 변화 알림 · 백그라운드 세션)
    @objc private func powerChanged() { tuneAccuracy() }
    private func tuneAccuracy() {
        guard let m = lm else { return }
        let st = UIDevice.current.batteryState
        let plugged = (st == .charging || st == .full)
        m.desiredAccuracy = plugged ? kCLLocationAccuracyBestForNavigation : kCLLocationAccuracyBest
    }

    /// 켠다 (메인 스레드). 여러 번 불러도 한 벌만 돈다.
    func begin() {
        UserDefaults.standard.set(true, forKey: BaetnilTrackRec.ON_KEY)
        if lm == nil {
            let m = CLLocationManager()
            m.delegate = self
            m.desiredAccuracy = kCLLocationAccuracyBest
            m.distanceFilter = 5                        // 5m 움직일 때마다
            m.activityType = .otherNavigation           // 배 — 도로에 붙이지 않는다
            m.pausesLocationUpdatesAutomatically = false // ★ 멈춰 있어도 끄지 않는다 (정박 중에도)
            m.allowsBackgroundLocationUpdates = true     // ★ UIBackgroundModes 에 location 이 있어야 한다
            m.showsBackgroundLocationIndicator = true    // 기록 중임을 사람에게 보여 준다
            lm = m
            UIDevice.current.isBatteryMonitoringEnabled = true
            NotificationCenter.default.addObserver(self, selector: #selector(powerChanged),
                                                   name: UIDevice.batteryStateDidChangeNotification, object: nil)
        }
        tuneAccuracy()
        if #available(iOS 17.0, *) {
            // ★ 꺼졌다 다시 켜졌을 때도 다시 만든다 — 애플: 새 세션이 아니라 이어 받는 것이다
            if bgSession == nil { bgSession = CLBackgroundActivitySession() }
            liveStart()
        } else {
            lm?.startUpdatingLocation()
        }
        if CLLocationManager.significantLocationChangeMonitoringAvailable() {
            lm?.startMonitoringSignificantLocationChanges()   // ★ 앱이 꺼져도 다시 켜 주는 문
        }
        running = true
    }

    /// ★ 5.38 — iOS 17+ : 애플의 새 위치 받기. 멈추면 저절로 쉬고 움직이면 다시 받는다.
    @available(iOS 17.0, *)
    private func liveStart() {
        if liveTask != nil { return }
        liveTask = Task { [weak self] in
            do {
                for try await u in CLLocationUpdate.liveUpdates(.otherNavigation) {
                    guard let self = self else { break }
                    if Task.isCancelled { break }
                    let st = u.isStationary
                    if st && !self.stillNow { self.stills += 1 }
                    self.stillNow = st
                    if let l = u.location { self.write([l]) }
                }
            } catch {
                // 잠깐 못 받는 것은 흔하다. 예전 방식으로 이어 받는다(기록이 끊기지 않게).
                guard let self = self, self.running else { return }
                self.liveTask = nil
                self.lm?.startUpdatingLocation()
            }
        }
    }

    @available(iOS 17.0, *)
    private func liveStop() {
        liveTask?.cancel()
        liveTask = nil
    }

    /// 끈다 (메인 스레드)
    func end() {
        UserDefaults.standard.set(false, forKey: BaetnilTrackRec.ON_KEY)
        if #available(iOS 17.0, *) { liveStop() }
        stillNow = false
        stills = 0
        lm?.stopUpdatingLocation()
        lm?.stopMonitoringSignificantLocationChanges()
        if #available(iOS 17.0, *) {
            (bgSession as? CLBackgroundActivitySession)?.invalidate()
        }
        bgSession = nil
        running = false
        relaunched = false
    }

    /// 쌓인 점을 통째로 가져가고 파일을 비운다
    func drain() -> ([[String: Any]], Int) {
        q.sync { () -> ([[String: Any]], Int) in
            var pts: [[String: Any]] = []
            var bad = 0
            let u = self.fileURL()
            if let s = try? String(contentsOf: u, encoding: .utf8) {
                for line in s.split(separator: "\n") {
                    let t = line.trimmingCharacters(in: .whitespaces)
                    if t.count < 2 { continue }
                    if let d = t.data(using: .utf8),
                       let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                        pts.append(o)
                    } else { bad += 1 }             // ★ 한 줄이 깨져도 나머지는 살린다
                }
                try? FileManager.default.removeItem(at: u)
            }
            return (pts, bad)
        }
    }

    /// 지금 돌고 있나 · 몇 바이트 쌓였나 · 앱이 꺼졌다 다시 켜져 스스로 이어 붙인 적이 있나
    func status() -> TrkDev.Status {
        let n = q.sync { () -> Int in
            let u = self.fileURL()
            return (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? NSNumber)?.intValue ?? 0
        }
        return TrkDev.Status(running: running, bytes: n, relaunch: relaunched, still: stillNow, pauses: stills)
    }

    // ── 점이 올 때마다 파일 끝에 한 줄씩 붙인다 (화면이 멈춰 있어도 여기는 돈다)
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // 위치 관리자는 메인 스레드에서 만들었다 — 알림도 메인 스레드로 온다
        MainActor.assumeIsolated { write(locations) }
    }

    /// 점을 파일 끝에 한 줄씩 붙인다 (두 받는 길이 같은 문을 쓴다)
    func write(_ locations: [CLLocation]) {
        var buf = ""
        for l in locations {
            var s = "{\"t\":\(Int64(l.timestamp.timeIntervalSince1970 * 1000))"
            s += ",\"la\":\(l.coordinate.latitude),\"lo\":\(l.coordinate.longitude)"
            if l.horizontalAccuracy >= 0 { s += ",\"ac\":\(l.horizontalAccuracy)" }
            if l.speed >= 0 { s += ",\"sp\":\(l.speed)" }
            if l.course >= 0 { s += ",\"br\":\(l.course)" }
            // ★ 5.10 — 거짓 위치 표시. 안드로이드(isMock → "mk":1)와 같게 맞춘다.
            if #available(iOS 15.0, *), let si = l.sourceInformation, si.isSimulatedBySoftware { s += ",\"mk\":1" }
            s += ",\"pv\":\"ios\"}\n"
            buf += s
        }
        let b = buf
        q.async { self.append(b) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // 잠깐 못 받는 것은 흔하다(터널·실내). 그대로 두면 다시 온다.
    }

    nonisolated private func append(_ s: String) {
        let u = fileURL()
        guard let d = s.data(using: .utf8) else { return }
        if FileManager.default.fileExists(atPath: u.path) {
            if let h = try? FileHandle(forWritingTo: u) {
                h.seekToEndOfFile(); h.write(d); try? h.close()
            }
            trimIfBig(u)
        } else {
            try? d.write(to: u)
        }
    }

    nonisolated private func trimIfBig(_ u: URL) {
        guard let n = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? NSNumber)?.intValue,
              n > BaetnilTrackRec.MAX_BYTES,
              let all = try? Data(contentsOf: u) else { return }
        let half = all.count / 2
        var cut = half
        while cut < all.count && all[cut] != 0x0A { cut += 1 }   // 줄 경계에서 자른다
        if cut + 1 < all.count { try? all.subdata(in: (cut + 1)..<all.count).write(to: u) }
    }
}
