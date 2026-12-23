import Foundation

// ★★★ 옛 5.69 dataFetch — 자료를 baetnil.com 이 늦게 주면 깃허브 원본에서도 받는다 (피클 점검 · 러시아에서 느림)
//   baetnil.com 은 Cloudflare 를 거친다. 러시아 통신사들이 Cloudflare 로 가는 연결을 약 16KB 뒤에 끊는다(Cloudflare 공식 블로그 2025-06-26).
//   같은 파일이 공개 저장소(HyunmookKim/baetnil, app/)에 그대로 있다 — raw.githubusercontent.com 은 Cloudflare 가 아니다.
//   ★ 먼저 baetnil.com 에 묻고, 5초 안에 다 못 받으면(또는 실패하면) 깃허브에도 묻는다. 먼저 다 온 것을 쓴다 (안드로이드 DataFetch.kt 와 같다).
enum DataFetch {
    nonisolated static let SITE = "https://baetnil.com/app/"
    nonisolated private static let MIRROR = "https://raw.githubusercontent.com/HyunmookKim/baetnil/main/app/"

    nonisolated private static func one(_ u: String, _ timeout: Double) async -> (Int, Data?) {
        guard let url = URL(string: u) else { return (-1, nil) }
        let rq = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        guard let (d, r) = try? await URLSession.shared.data(for: rq) else { return (-1, nil) }
        let code = (r as? HTTPURLResponse)?.statusCode ?? -1
        return (200...299).contains(code) ? (code, d) : (code, nil)
    }

    /// (응답 번호, 자료). 자료가 nil 이면 못 받은 것
    nonisolated static func data(_ u: String, timeout: Double = 30) async -> (Int, Data?) {
        guard u.hasPrefix(SITE) else { return await one(u, timeout) }
        // 깃허브 원본은 ?v= 를 안 받아도 된다 (5분 중간 저장). 원본 이름만 넘긴다
        let tail = String(u.dropFirst(SITE.count)).components(separatedBy: "?")[0]
        let mirror = MIRROR + tail
        var primFail: Int? = nil
        var mirrorFail = false
        let got: (Int, Data?)? = await withTaskGroup(of: (Bool, Int, Data?).self) { g in
            g.addTask { let r = await one(u, timeout); return (true, r.0, r.1) }
            g.addTask {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if Task.isCancelled { return (false, -2, nil) }
                let r = await one(mirror, timeout); return (false, r.0, r.1)
            }
            for await (isPrim, c, d) in g {
                if d != nil { g.cancelAll(); return (c, d) }
                if isPrim { primFail = c; g.cancelAll(); return nil }      // 먼저 쪽이 실패 — 기다리지 않고 바로 원본으로
                if c != -2 { mirrorFail = true }
            }
            return nil
        }
        if let got { return got }
        if primFail != nil && !mirrorFail {
            let m = await one(mirror, timeout)
            if m.1 != nil { return m }
        }
        return (primFail ?? -1, nil)
    }
}
