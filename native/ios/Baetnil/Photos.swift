import Foundation
import UIKit
import ImageIO
import Network
import CryptoKit
import GRDB
import FirebaseCore
import FirebaseAuth
import FirebaseStorage

/// ★ 사진 — 옛 앱 사진 길 그대로 (안드로이드 Photos.kt 와 같다)
///   resizePhoto · makeThumb · smallInline · __photos.put/del · toStored · storePhotos · photoBudget · storeShortMsg ·
///   photoUrlsOf · dropPhotos · keepBoatPhotos · trimBoatPhotos · fixOldPhotos
///   · 긴 변 1600 · 600KB 목표, 1100KB 를 넘으면 폭을 20%씩 900 까지. 크기는 옛 앱처럼 「data:image/jpeg;base64,…」 글자 길이로 잰다.
///   · 창고 photos/{내 계정}/{시각36진+난수}.jpg · 1년 캐시 · 한 장 40초가 끝.
///   · 못 올리면 기록 안에 작은 사진(1280 · 180KB · 품질 0.35 까지 · 640 까지).
///   · 한 기록 사진 글자 합 700KB 를 넘으면 뒤엣것부터 빼고 몇 장인지 말한다.
///   · 내 배 사진은 폰에 챙겨 둔다 — 중요한 것부터, 폰 여유의 4분의 1 / 620KB (400~4000장), 한 번에 40장, 못 받은 것은 하루 쉰다.
///   · 기록 안에 글자로 든 옛 사진은 켤 때마다 6장씩 창고로.
enum Photos {
    static let MAX_PX = 1600, MAX_KB = 600; static let Q_MIN = 0.6
    static let SMALL_PX = 1280, SMALL_KB = 180; static let SMALL_Q = 0.35; static let SMALL_MIN = 640
    static let HARD_KB = 1100, STORE_MIN = 900, BUDGET_KB = 700
    static let THUMB_PX = 240, THUMB_KB = 26
    static let NET_PHOTO = 40.0
    static let VPH_MAX = 12                         // 항해일지 한 자리에 넣을 수 있는 사진 수
    static let KEEP_MIN = 400, KEEP_TOP = 4000, ONE_KB = 620, KEEP_PER_RUN = 40
    static let KEEP_FAIL_MS: Double = 24 * 3600_000; static let KEEP_FAIL_KEY = "bt_keepfail"
    static let OLDFIX_PER_RUN = 6
    private static let PFX = "data:image/jpeg;base64,"

    struct Err: LocalizedError { let msg: String; var errorDescription: String? { msg } }

    // ── 글자 사진(data:) ↔ 바이트
    static func dataUrl(_ d: Data) -> String { PFX + d.base64EncodedString() }
    private static func dataLen(_ n: Int) -> Int { PFX.count + (n + 2) / 3 * 4 }
    static func isInline(_ v: String?) -> Bool { v?.hasPrefix("data:") ?? false }
    static func isUrl(_ v: String?) -> Bool { guard let v = v?.lowercased() else { return false }; return v.hasPrefix("http:") || v.hasPrefix("https:") }
    static func bytesOf(_ src: String) -> Data? {
        guard let i = src.firstIndex(of: ",") else { return nil }
        return Data(base64Encoded: String(src[src.index(after: i)...]), options: .ignoreUnknownCharacters)
    }

    // 사진을 연다 — 사진기 방향대로 세우고(브라우저 img 가 하던 것), 긴 변이 want 를 넘지 않게
    private static func decode(_ d: Data, _ want: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(d as CFData, nil) else { return nil }
        let opt: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                    kCGImageSourceThumbnailMaxPixelSize: want, kCGImageSourceShouldCacheImmediately: true]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opt as CFDictionary)
    }
    private static func scaled(_ img: CGImage, _ px: Int) -> CGImage {
        let sc = min(1.0, Double(px) / Double(max(img.width, img.height)))
        let w = max(1, Int((Double(img.width) * sc).rounded())), h = max(1, Int((Double(img.height) * sc).rounded()))
        if w == img.width && h == img.height { return img }
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        let out = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { _ in
            UIImage(cgImage: img).draw(in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return out.cgImage ?? img
    }
    private static func jpeg(_ img: CGImage, _ q: Double) -> Data { UIImage(cgImage: img).jpegData(compressionQuality: q) ?? Data() }

    // 옛 앱 resizePhoto — kb 를 주면 hardkb 도 그 값
    static func resize(_ bytes: Data, px: Int = MAX_PX, kb: Int? = nil, qmin: Double? = nil, minpx: Int? = nil, hardkb: Int? = nil) -> String? {
        let maxKb = kb ?? MAX_KB, qMin = qmin ?? Q_MIN, minPx = minpx ?? STORE_MIN
        let hard = hardkb ?? (kb != nil ? maxKb : HARD_KB)
        guard let src = decode(bytes, px) else { return nil }
        var p = px; var out = Data()
        while true {
            let c = scaled(src, p)
            var q = 0.85
            out = jpeg(c, q)
            while dataLen(out.count) > maxKb * 1024 && q > qMin { q -= 0.05; out = jpeg(c, q) }
            if dataLen(out.count) <= hard * 1024 { break }
            if minPx == 0 || p <= minPx { break }
            p = max(minPx, Int((Double(p) * 0.8).rounded()))
        }
        return out.isEmpty ? nil : dataUrl(out)
    }
    static func resize(_ src: String, px: Int, kb: Int?, qmin: Double?, minpx: Int?) -> String? {
        bytesOf(src).flatMap { resize($0, px: px, kb: kb, qmin: qmin, minpx: minpx) }
    }
    // 옛 앱 smallInline — 창고에 못 올렸을 때 문서에 넣을 작은 사진
    static func smallInline(_ src: String) -> String { resize(src, px: SMALL_PX, kb: SMALL_KB, qmin: SMALL_Q, minpx: SMALL_MIN) ?? src }
    // 옛 앱 makeThumb
    static func thumb(_ src: String) -> String? {
        guard let d = bytesOf(src), let b = decode(d, THUMB_PX) else { return nil }
        let c = scaled(b, THUMB_PX)
        var q = 0.7, out = jpeg(c, q)
        while dataLen(out.count) > THUMB_KB * 1024 && q > 0.3 { q -= 0.1; out = jpeg(c, q) }
        return dataUrl(out)
    }
    // 옛 앱 photoBudget
    static func budget(_ list: [String], kb: Int = BUDGET_KB) -> (ok: Bool, kept: [String], dropped: Int) {
        let cap = kb * 1024; var kept: [String] = []; var used = 0
        for p in list { let n = p.utf16.count; if used + n <= cap { kept.append(p); used += n } }
        return (kept.count == list.count, kept, list.count - kept.count)
    }

    // ── 창고 (옛 window.__photos)
    private static var uid: String? { FirebaseApp.app() != nil ? Auth.auth().currentUser?.uid : nil }
    static var canStore: Bool { uid != nil }
    private static func timeout<T: Sendable>(_ op: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { g in
            g.addTask { try await op() }
            g.addTask { try await Task.sleep(nanoseconds: UInt64(NET_PHOTO * 1e9)); throw Err(msg: I18n.t("인터넷 연결이 느려 완료하지 못했습니다. 연결을 확인한 뒤 다시 시도해 주세요.")) }
            let r = try await g.next()!; g.cancelAll(); return r
        }
    }
    static func put(_ dataUrl: String) async throws -> String {
        guard let u = uid else { throw Err(msg: I18n.t("로그인해야 사진을 올릴 수 있습니다")) }
        guard let bytes = bytesOf(dataUrl) else { throw Err(msg: I18n.t("사진을 불러오지 못했습니다")) }
        let ab = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        let name = String(Int64(Date().timeIntervalSince1970 * 1000), radix: 36) + String((0..<6).map { _ in ab.randomElement()! }) + ".jpg"
        let path = "photos/\(u)/\(name)"
        return try await timeout {
            let r = Storage.storage().reference().child(path)
            let meta = StorageMetadata(); meta.cacheControl = "public, max-age=31536000, immutable"; meta.contentType = "image/jpeg"
            _ = try await r.putDataAsync(bytes, metadata: meta)
            return try await r.downloadURL().absoluteString
        }
    }
    // 지우기는 되면 좋고 안 되면 그만이다
    static func del(_ url: String) async { guard FirebaseApp.app() != nil else { return }; _ = try? await timeout { try await Storage.storage().reference(forURL: url).delete(); return true } }

    // 옛 앱 toStored · storePhotos
    struct Stored: Sendable {
        let photos: [String]; let thumbs: [String]; let ok: Bool; let dropped: Int; var map: [String: String] = [:]
        // 옛 앱 storePhotos().fix — 글 안에 섞인 사진 자리를 새 주소로 바꾼다
        func fix(_ blocks: [J]) -> [J] {
            blocks.map { x in
                guard x.s("t") == "photo" else { return x }
                let v = x.s("v") ?? ""
                return x.with(["v": map[v] ?? v])
            }
        }
    }
    static func store(_ list: [String]) async -> Stored {
        let src = list.filter { !$0.isEmpty }
        var uniq: [String] = []; for p in src where !uniq.contains(p) { uniq.append(p) }
        var map: [String: String] = [:], tmap: [String: String] = [:]
        for p in uniq {
            if isUrl(p) { map[p] = p; tmap[p] = ""; continue }
            var url: String? = nil, turl = ""
            do {
                let th = thumb(p)
                let u0 = try await put(p); url = u0; prime(u0, p)
                if let th { turl = try await put(th); prime(turl, th) }
            } catch { url = nil }
            map[p] = url ?? smallInline(p); tmap[p] = turl
        }
        let photos = src.map { map[$0] ?? $0 }
        let bud = budget(photos)
        return Stored(photos: bud.kept, thumbs: Array(src.map { tmap[$0] ?? "" }.prefix(bud.kept.count)), ok: bud.ok, dropped: bud.dropped, map: map)
    }
    // 옛 앱 storeShortMsg
    static func shortMsg(_ n: Int, _ where_: String) -> String {
        I18n.tsub("사진 {n}장은 추가하지 못했습니다.", ["n": n]) + "\n\n"
        + I18n.tsub("{where}에 넣을 수 있는 용량을 넘었습니다.", ["where": I18n.t(where_)]) + "\n"
        + I18n.t("인터넷이 연결되어 있으면 사진은 클라우드에 업로드되어 저장 공간을 거의 차지하지 않습니다.") + "\n"
        + I18n.t("지금은 클라우드에 업로드하지 못해 글 안에 저장했습니다.")
    }

    // ── 항해일지 사진 자리 (옛 앱 vphAt · vphSet): out · in · all · log:<id>
    static func strs(_ a: Any?) -> [String] { (a as? [Any])?.compactMap { $0 as? String } ?? [] }
    static func slotGet(_ o: J, _ slot: String) -> [String] {
        switch slot {
        case "out": return strs(o.o["phOut"])
        case "in": return strs(o.o["phIn"])
        case "all": return strs(o.o["photos"])
        default:
            guard slot.hasPrefix("log:") else { return [] }
            let id = String(slot.dropFirst(4))
            return o.arr("logs").compactMap { $0 as? [String: Any] }.first { Val.str($0["id"]) == id }.map { strs($0["photos"]) } ?? []
        }
    }
    static func slotSet(_ o: J, _ slot: String, _ l: [String]) -> J {
        switch slot {
        case "out": return o.with(["phOut": l])
        case "in": return o.with(["phIn": l])
        case "all": return o.with(["photos": l])
        default:
            guard slot.hasPrefix("log:") else { return o }
            let id = String(slot.dropFirst(4))
            return o.with(["logs": o.arr("logs").map { g -> Any in
                guard var m = g as? [String: Any], Val.str(m["id"]) == id else { return g }
                m["photos"] = l; return m }])
        }
    }
    // 옛 앱 voyPhotoUrls
    static func voyUrls(_ v: J) -> [String] {
        strs(v.o["photos"]) + strs(v.o["phOut"]) + strs(v.o["phIn"]) + v.arr("logs").flatMap { strs(($0 as? [String: Any])?["photos"]) }
    }
    // 옛 앱 photoUrlsOf
    static func urlsOf(_ o: J?) -> [String] {
        guard let o else { return [] }
        var out: [String] = []
        func add(_ a: Any?) { for x in strs(a) where isUrl(x) && !out.contains(x) { out.append(x) } }
        add(o.o["photos"]); add(o.o["thumbs"]); add(o.o["phOut"]); add(o.o["phIn"])
        for g in o.arr("logs") { add((g as? [String: Any])?["photos"]) }
        for x in o.arr("blocks") { if let m = x as? [String: Any], Val.str(m["t"]) == "photo", let v = m["v"] as? String, isUrl(v), !out.contains(v) { out.append(v) } }
        return out
    }
    // 옛 앱 dropPhotos — 창고에서 치우고 폰 사본도 버린다
    static func drop(_ urls: [String]) {
        let list = urls.filter { isUrl($0) }; if list.isEmpty { return }
        Task.detached { for u in list { await del(u); try? FileManager.default.removeItem(at: keepFile(u)); mem.removeObject(forKey: u as NSString) } }
    }
    // 옛 dropMinePhotos — 배 · 계정을 지울 때는 다 지울 때까지 기다린다 (그 뒤 계정이 없어지면 못 지운다)
    static func dropWait(_ urls: [String]) async {
        var seen = Set<String>()
        for u in urls where isUrl(u) && seen.insert(u).inserted {
            await del(u); try? FileManager.default.removeItem(at: keepFile(u)); mem.removeObject(forKey: u as NSString)
        }
    }
    // 옛 wipeLocal — 이 기기에 챙겨 둔 사진도 지운다
    static func wipeKept() {
        try? FileManager.default.removeItem(at: keepDir()); mem.removeAllObjects()
    }

    // ── 폰에 챙겨 둔 사진 (옛 앱 PHOTO_CACHE)
    private static func keepDir() -> URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    private static func sha(_ s: String) -> String { Insecure.SHA1.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }
    private static func keepFile(_ url: String) -> URL { keepDir().appendingPathComponent(sha(url)) }
    // 옛 앱 primePhoto — 내가 올린 사진은 올리는 그 순간 폰에 넣어 둔다
    private static func prime(_ url: String, _ dataUrl: String) { if let d = bytesOf(dataUrl) { try? d.write(to: keepFile(url)) } }
    private static func fetch(_ url: String) async -> Data? {
        guard let u = URL(string: url) else { return nil }
        var rq = URLRequest(url: u); rq.timeoutInterval = NET_PHOTO
        guard let (d, r) = try? await URLSession.shared.data(for: rq), let h = r as? HTTPURLResponse, (200..<300).contains(h.statusCode) else { return nil }
        return d
    }
    nonisolated(unsafe) private static let mem: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.totalCostLimit = 64 << 20; return c }()
    // 화면에 그릴 사진 — 폰에 있으면 폰에서, 없으면 받아서 폰에 남긴다
    static func load(_ src: String, _ want: Int) async -> UIImage? {
        let key = "\(want)|" + (isInline(src) ? sha(src) : src)
        if let m = mem.object(forKey: key as NSString) { return m }
        var bytes: Data? = nil
        if isInline(src) { bytes = bytesOf(src) }
        else if isUrl(src) {
            let f = keepFile(src)
            if let d = try? Data(contentsOf: f) { bytes = d }
            else if let d = await fetch(src) { try? d.write(to: f); keepFailNote(src, false); bytes = d }
        }
        guard let b = bytes, let cg = decode(b, want) else { return nil }
        let img = UIImage(cgImage: cg)
        mem.setObject(img, forKey: key as NSString, cost: cg.width * cg.height * 4)
        return img
    }

    // ── 내 배 사진 챙겨 두기 (옛 앱 keepBoatPhotos · photoKeepN · trimBoatPhotos · keepPhoto · keepFail*)
    private static func keepFailGet() -> [String: Double] {
        (JSONText.obj(UserDefaults.standard.string(forKey: KEEP_FAIL_KEY) ?? "{}")).compactMapValues { ($0 as? NSNumber)?.doubleValue }
    }
    private static func keepFailed(_ url: String) -> Bool {
        let at = keepFailGet()[url] ?? 0; return at > 0 && Date().timeIntervalSince1970 * 1000 - at < KEEP_FAIL_MS
    }
    nonisolated(unsafe) private static let failLock = NSLock()
    private static func keepFailNote(_ url: String, _ bad: Bool) {
        failLock.lock(); defer { failLock.unlock() }
        var m = keepFailGet(); let now = Date().timeIntervalSince1970 * 1000
        if bad { m[url] = now } else { m.removeValue(forKey: url) }
        m = m.filter { now - $0.value <= KEEP_FAIL_MS }
        UserDefaults.standard.set(JSONText.str(m), forKey: KEEP_FAIL_KEY)
    }
    // 인터넷이 있나 (옛 navigator.onLine)
    nonisolated(unsafe) private static var online = true
    nonisolated(unsafe) private static let mon: NWPathMonitor = { let m = NWPathMonitor(); m.pathUpdateHandler = { p in Photos.online = p.status == .satisfied }; m.start(queue: DispatchQueue(label: "bt.net")); return m }()
    static func start() { _ = mon }
    // 계정 삭제가 쓴다 (옛 doWipe 의 navigator.onLine)
    static var isOnline: Bool { _ = mon; return online }
    // 폰 여유의 4분의 1까지만
    private static func keepN() -> Int {
        let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let free = v?.volumeAvailableCapacityForImportantUsage, free > 0 else { return KEEP_MIN }
        return max(KEEP_MIN, min(KEEP_TOP, Int(free / 4 / Int64(ONE_KB * 1024))))
    }
    static func freeBytes() -> Int64 {
        (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? 0
    }
    private static func rows(_ boat: String, _ coll: String) -> [J] {
        ((try? LocalDb.shared.q.read { d in try Rec.filter(Column("boatId") == boat && Column("coll") == coll && Column("deleted") == false).fetchAll(d) }) ?? [])
            .map { J(o: JSONText.obj($0.json)) }
    }
    // 배에서 봐야 하는 사진 — 없으면 곤란한 순서 (장비 → 정기점검 → 수리 → 적재표 → 서류 → 배 게시판 → 항해일지)
    private static func boatUrls(_ boat: String) -> [String] {
        var out: [String] = []; var seen = Set<String>()
        func add(_ l: [String]) { for u in l where isUrl(u) && !seen.contains(u) { seen.insert(u); out.append(u) } }
        let maint = rows(boat, "maint")
        maint.filter { $0.s("typ") == "gear" }.forEach { add(strs($0.o["photos"])) }
        maint.filter { $0.s("typ") != "gear" }.forEach { add(strs($0.o["photos"])) }
        for c in ["repair", "items", "vdocs", "posts"] { rows(boat, c).forEach { add(strs($0.o["photos"])) } }
        rows(boat, "voyage").forEach { add(voyUrls($0)) }
        return out
    }
    private static func keepPhoto(_ url: String) async -> Bool {
        let f = keepFile(url)
        if FileManager.default.fileExists(atPath: f.path) { return false }
        if keepFailed(url) { return false }
        guard let d = await fetch(url) else { keepFailNote(url, true); return false }
        try? d.write(to: f); keepFailNote(url, false)
        return true
    }
    @MainActor private static var keepBusy = false
    @MainActor static func keepBoat(_ boat: String) async -> Int {
        if keepBusy || !online { return 0 }
        keepBusy = true; defer { keepBusy = false }
        return await Task.detached { () -> Int in
            var got = 0
            let order = boatUrls(boat), n = keepN()
            for u in order.prefix(n) { if await keepPhoto(u) { got += 1 }; if got >= KEEP_PER_RUN { break } }
            // 덜 중요한 것부터 버린다 — 남길 것 밖은 지운다
            let keep = Set(order.prefix(n).map { sha($0) })
            for f in (try? FileManager.default.contentsOfDirectory(at: keepDir(), includingPropertiesForKeys: nil)) ?? [] where !keep.contains(f.lastPathComponent) {
                try? FileManager.default.removeItem(at: f)
            }
            return got
        }.value
    }
    // 이 기기에 저장한 사진 — 장수 · 크기
    static func keptStat() -> (Int, Int64) {
        let fs = (try? FileManager.default.contentsOfDirectory(at: keepDir(), includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return (fs.count, fs.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) })
    }

    // ── 옛 사진을 조금씩 창고로 (옛 앱 fixOldPhotos) — 한 번에 6장, 못 올리면 그 기록은 이번엔 그만
    @MainActor private static var oldFixBusy = false
    @MainActor static func fixOld(_ boat: String) async -> Int {
        if oldFixBusy || !canStore || !online { return 0 }
        oldFixBusy = true; defer { oldFixBusy = false }
        var moved = 0
        outer: for coll in ["items", "maint", "repair", "voyage", "vdocs"] {
            for o in rows(boat, coll) {
                if moved >= OLDFIX_PER_RUN { break outer }
                var ph = strs(o.o["photos"]); if !ph.contains(where: { isInline($0) }) { continue }
                var changed = false
                for i in ph.indices {
                    if moved >= OLDFIX_PER_RUN { break }
                    if !isInline(ph[i]) { continue }
                    let one = ph[i]
                    let u = await Task.detached { await store([one]).photos.first }.value
                    if let u, !isInline(u) { ph[i] = u; moved += 1; changed = true } else { break }
                }
                if changed { Store.shared.putRec(boat, coll, o.with(["photos": ph]), push: true) }
            }
        }
        return moved
    }

    // 옛 oldPhotoCount — 옛 사진(글 안에 든 사진)이 몇 장 남아 있나. ★ 4.137 사람이 볼 것이 아니라 고객센터 문의에 붙는다(「옛사진 n」).
    //   「사진이 안 보인다」 는 문의가 왔을 때 옮기다 만 것인지 바로 안다. 동기화 뒤 옮기기를 마치고 센다.
    @MainActor static var oldN = 0
    @MainActor static func countOld(_ boat: String) {
        var n = 0
        for coll in ["items", "maint", "repair", "voyage", "vdocs", "posts"] {
            for o in rows(boat, coll) { n += strs(o.o["photos"]).filter { isInline($0) }.count }
        }
        if let b = Store.shared.boats.first(where: { $0.id == boat }) {
            for x in (b.o["intro"] as? [Any] ?? []) {
                if let xo = x as? [String: Any], (xo["t"] as? String) == "photo", isInline(xo["v"] as? String) { n += 1 }
            }
        }
        oldN = n
    }
    // 동기화 뒤 — 사진 챙기기 1.5초 뒤, 옛 사진 옮기기 4초 뒤 (옛 앱 그대로, 기다리지 않는다)
    @MainActor static func afterSync(_ boat: String) {
        Task { try? await Task.sleep(nanoseconds: 1_500_000_000); _ = await keepBoat(boat) }
        Task { try? await Task.sleep(nanoseconds: 4_000_000_000); _ = await fixOld(boat); countOld(boat) }
    }
}
