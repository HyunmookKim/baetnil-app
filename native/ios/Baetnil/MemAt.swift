import Foundation

/*
 * ★★★ 웹 5.74 memStamp · memMerge · memGone — 내보낸 사람 · 삭제한 등급이 되살아나던 것 (안드로이드 MemAt.kt 와 같다)
 *   (사장님: 「내보내기 했는데 왜 다시 회원으로 들어와 있지?」)
 *   클라우드에는 「합쳐서 저장」(merge) 으로 올라간다. 지도(map)에서 빠진 칸은 그 방식으로는 지워지지 않는다 —
 *   그래서 내보낸 사람이 서버 명단에 남고, 받아올 때마다 다시 회원이 됐다.
 *   ★ 그래서 누가 언제 바뀌었는지를 memAt 에 적는다. 양수 = 내보냈다(등급은 삭제했다), 음수 = 넣었다 · 등급을 바꿨다.
 *     숫자는 그 일이 있었던 때라, 두 기기의 명단이 다르면 나중 것이 맞다.
 */
enum MemAt {
    // 옛 Number(x) || 0
    static func num(_ v: Any?) -> Int64 {
        if let n = v as? NSNumber { return n.int64Value }
        if let s = v as? String, let d = Double(s) { return Int64(d) }
        return 0
    }
    // 옛 JS 참 · 거짓 — 빈 글자 · null 은 없는 것
    private static func truthy(_ v: Any?) -> Any? {
        guard let v, !(v is NSNull) else { return nil }
        if let s = v as? String, s.isEmpty { return nil }
        return v
    }
    // 옛 memStamp(b, id, gone)
    static func stamp(_ b: [String: Any], _ id: String, _ gone: Bool, now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> [String: Any] {
        var at = b["memAt"] as? [String: Any] ?? [:]
        let n = max(now, abs(num(at[id])) + 1)
        at[id] = NSNumber(value: gone ? n : -n)
        var o = b; o["memAt"] = at
        return o
    }
    static func stamp(_ b: J, _ id: String, _ gone: Bool) -> J { J(o: stamp(b.o, id, gone)) }
    // 옛 memMerge(b, cb) — 이 기기의 명단(b)을 클라우드 명단(cb)과 맞춘 새 문서
    static func merge(_ b: [String: Any], _ cb: [String: Any]?) -> [String: Any] {
        guard let cb else { return b }
        let la = b["memAt"] as? [String: Any] ?? [:], ca = cb["memAt"] as? [String: Any] ?? [:]
        var at: [String: Int64] = [:]
        for k in Set(la.keys).union(ca.keys) { let l = num(la[k]), c = num(ca[k]); at[k] = abs(l) > abs(c) ? l : c }
        let lm = b["members"] as? [String: Any] ?? [:], cm = cb["members"] as? [String: Any] ?? [:]
        var mem: [String: Any] = [:]
        for u in Set(cm.keys).union(lm.keys) {
            if (at[u] ?? 0) > 0 { continue }                               // 내보낸 사람
            let mine = abs(num(la[u])) > abs(num(ca[u]))
            if let v = mine ? (truthy(lm[u]) ?? truthy(cm[u])) : (truthy(cm[u]) ?? truthy(lm[u])) { mem[u] = v }
        }
        var nm = (cb["memberNames"] as? [String: Any] ?? [:]).merging(b["memberNames"] as? [String: Any] ?? [:]) { _, x in x }
        for k in Array(nm.keys) where (at[k] ?? 0) > 0 { nm.removeValue(forKey: k) }
        var o = b
        o["members"] = mem; o["memberNames"] = nm
        if !at.isEmpty { o["memAt"] = at.mapValues { NSNumber(value: $0) } }
        if let r = b["ranks"] as? [String: Any] { o["ranks"] = r.filter { (at[$0.key] ?? 0) <= 0 } }
        return o
    }
    // 옛 memGone(b, cb) — 클라우드에서 정말 지울 칸들. 내게 그 권한이 있을 때만 — 없으면 서버가 저장을 통째로 거절한다
    static func gone(_ b: [String: Any]?, _ cb: [String: Any]?) -> [String: [String]] {
        guard let b, let cb else { return ["members": [], "memberNames": [], "ranks": []] }
        let at = b["memAt"] as? [String: Any] ?? [:]
        func g(_ m: Any?, _ ok: Bool) -> [String] { ok ? (m as? [String: Any] ?? [:]).keys.filter { num(at[$0]) > 0 } : [] }
        let mOk = Perm.can(J(o: b), "members", "write"), rOk = Perm.can(J(o: b), "ranks", "write")
        return ["members": g(cb["members"], mOk), "memberNames": g(cb["memberNames"], mOk), "ranks": g(cb["ranks"], rOk)]
    }
}
