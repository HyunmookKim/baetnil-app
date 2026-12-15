import Foundation
import FirebaseFirestore

/*
 * ★ 8d — 내 이름 · 회원 소개(프로필) · 남의 배 게시물의 댓글·추천 (옛 앱 www/index.html 그대로 옮김)
 *   MYNAME_KEY · myNameKey · myNameSet · myName · myNameSave (17191~17255)
 *   PROF_LEVELS · profMine · profCache · PROF_BOAT_MAX · profBlank · profLvOne · profHas · profLvWho · profSave · profLoad (17274~17457)
 *   window.__profile (53744) · BP_COLL · bpKey · bpCmts · bpMeta · bpN · loadBpMeta · loadBpCmts · window.__bp (40661~40695 · 53372)
 *   안드로이드 data/Prof.kt 와 같다.
 */

// ── 내 이름 (옛 앱 myNameKey · myNameSet · myName · myNameSave)
// ★ 4.137 — 이름은 기기가 아니라 계정에 붙는다. 로그인 안 했을 때만 옛 칸(bt_myname)을 쓴다.
@MainActor
final class MyName: ObservableObject {
    static let shared = MyName()
    static let KEY = "bt_myname"
    @Published private(set) var ver = 0
    static func key() -> String {
        let u = Me.uid()
        return u.isEmpty ? KEY : KEY + "_" + u
    }
    static func set() -> String { (UserDefaults.standard.string(forKey: key()) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    static func get() -> String {
        let mine = set()
        if !mine.isEmpty { return mine }
        let u = Login.user
        let n = (u?.displayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { return n }
        let em = u?.email ?? ""
        // ★ 애플 가림 메일(@privaterelay.appleid.com)은 이름으로 쓰지 않는다 — 뜻이 없는 글자다
        if !em.isEmpty && !em.contains("@privaterelay.appleid.com") {
            return String(em.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        }
        return I18n.t("이름 미등록")
    }
    nonisolated private static func fsMark(_ uid: String, _ name: String, _ ts: String) async throws {
        try await Firestore.firestore().collection("users").document(uid).setData(["uid": uid, "name": name, "ts": ts], merge: true)
    }
    // 이름을 바꾸면 내가 든 배의 명부에도 그대로 반영한다 — 두 곳에 따로 적으면 갈라진다
    static func save(_ v: String?) async {
        let nn = String((v ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
        if nn.isEmpty {
            UserDefaults.standard.removeObject(forKey: key())
        } else {
            UserDefaults.standard.set(nn, forKey: key())
        }
        shared.ver += 1
        let uid = Me.uid()
        if uid.isEmpty { return }
        let use = get()
        for b in Store.shared.boats {
            guard let mem = b.o["members"] as? [String: Any], mem[uid] != nil else { continue }
            var names = (b.o["memberNames"] as? [String: Any]) ?? [:]
            if Val.str(names[uid]) == use { continue }
            names[uid] = use
            Store.shared.saveBoat(b.with(["memberNames": names]))
        }
        // 옛 앱 window.__people.mark({ name }) — 명부(users)에도 이름을 남긴다. 이메일은 담지 않는다
        try? await fsMark(uid, use, News.isoNow())
    }
}

// ── 회원 소개 (옛 앱 PROF_LEVELS · profBlank · profLvOne · profHas · profLvWho · window.__profile)
struct ProfLv: Sendable {
    let k: String
    let name: String
    let sub: String
}

@MainActor
final class Prof: ObservableObject {
    static let shared = Prof()
    static let LEVELS = [
        ProfLv(k: "com", name: "공개", sub: "로그인한 회원은 누구나 볼 수 있습니다."),
        ProfLv(k: "boat", name: "같이 타는 사람만", sub: "선택한 배의 구성원만 볼 수 있습니다."),
        ProfLv(k: "none", name: "비공개", sub: "아무도 볼 수 없습니다. 외부로 전송되지 않습니다.")
    ]
    static let BOAT_MAX = 3          // 규칙이 배 문서를 읽어 확인한다. get() 은 한 번에 열 번까지.
    @Published var mine: J? = nil    // 내 소개 (받아 둔 것)
    private var cache: [String: J?] = [:]  // uid → 받아 둔 남의 소개 (한 번 받으면 다시 안 받는다)
    static func blank() -> J { J(o: ["intro": "", "seas": "", "want": "", "lv": "none", "boats": [Any]()]) }
    static func lvOne(_ k: String?) -> ProfLv { LEVELS.first { $0.k == k } ?? LEVELS[2] }
    // 소개에 적은 것이 하나라도 있나 — 빈 소개를 공개해도 보여 줄 것이 없다
    static func has(_ p: J?) -> Bool {
        guard let p else { return false }
        return ["intro", "seas", "want"].contains { !(p.s($0) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
    static func lvWho(_ p: J?) -> String {
        switch (p ?? blank()).s("lv") {
        case "com": return I18n.t("소개·자주 타는 바다·가고 싶은 곳은 로그인한 회원 누구나 볼 수 있습니다.")
        case "boat": return I18n.t("소개·자주 타는 바다·가고 싶은 곳은 선택한 배의 구성원만 볼 수 있습니다.")
        default: return I18n.t("소개·자주 타는 바다·가고 싶은 곳은 아무도 볼 수 없습니다.")
        }
    }
    nonisolated private static func fsOne(_ uid: String) async throws -> String? {
        let d = try await Firestore.firestore().collection("profiles").document(uid).getDocument()
        if !d.exists { return nil }
        return JSONText.str(Talk.plain(d.data() ?? [:]) as? [String: Any] ?? [:])
    }
    nonisolated private static func fsPut(_ uid: String, _ txt: String) async throws {
        try await Firestore.firestore().collection("profiles").document(uid).setData(JSONText.obj(txt))
    }
    static func one(_ uid: String) async throws -> J? {
        guard let s = try await fsOne(uid) else { return nil }
        var o = JSONText.obj(s)
        o["uid"] = uid
        return J(o: o)
    }
    static func save(_ o: J) async throws {
        let uid = Me.uid()
        if uid.isEmpty { throw NSError(domain: "prof", code: 1, userInfo: [NSLocalizedDescriptionKey: I18n.t("로그인이 필요합니다")]) }
        let body = o.with(["uid": uid, "ts": News.isoNow()])
        try await fsPut(uid, JSONText.str(body.o))
        shared.mine = o
        shared.cache[uid] = nil
    }
    // 내 소개를 받아 둔다 (로그인할 때 한 번 — 옛 앱 profLoad)
    static func load() async {
        let uid = Me.uid()
        if uid.isEmpty {
            shared.mine = nil
            return
        }
        do {
            shared.mine = try await one(uid) ?? blank()
        } catch {
            shared.mine = nil
        }
    }
    // 남의 소개 — 못 받으면 예외를 그대로 낸다 (옛 앱 「소개를 불러오지 못했습니다」)
    static func of(_ uid: String) async throws -> J? {
        if uid == Me.uid(), let m = shared.mine { return m }
        if let c = shared.cache[uid] { return c }
        let p = try await one(uid)
        shared.cache[uid] = .some(p)
        return p
    }
    static func drop() {
        shared.mine = nil
        shared.cache = [:]
    }
}

// ── 남의 배 게시물의 댓글·추천 (옛 앱 BP_COLL · bpKey · bpMeta · bpN · loadBpMeta · loadBpCmts · window.__bp)
//   항해일지 · 정비수첩 · 리뷰는 배 문서 안의 배열이라, 기록 하나마다 작은 문서(bpMeta/{배}_{기록})를 둔다.
@MainActor
final class Bp: ObservableObject {
    static let shared = Bp()
    nonisolated static let COLL = "bpMeta"
    @Published var meta: [String: J] = [:]
    @Published var cmts: [String: [J]] = [:]
    // 열쇠를 만드는 곳은 여기 하나다. 두 곳에서 만들면 댓글이 딴 자리에 붙는다.
    static func key(_ boatId: String?, _ recId: String?) -> String { (boatId ?? "") + "_" + (recId ?? "") }
    static func n(_ key: String, _ k: String) -> Int { Int(Pub.num(shared.meta[key]?.o[k]) ?? 0) }
    static func setN(_ key: String, _ k: String, _ v: Int) {
        let o = shared.meta[key] ?? J(o: ["id": key])
        shared.meta[key] = o.with([k: max(0, v)])
    }
    nonisolated private static func fsMany(_ ids: [String]) async throws -> String {
        let snap = try await Firestore.firestore().collection(COLL).whereField(FieldPath.documentID(), in: ids).getDocuments()
        let rows: [[String: Any]] = snap.documents.map { d in
            var o = Talk.plain(d.data()) as? [String: Any] ?? [:]
            o["id"] = d.documentID
            return o
        }
        return JSONText.str(["rows": rows])
    }
    // 이 배 기록들의 숫자를 한 번에 받는다 — 기록마다 부르면 부르는 횟수가 기록 수만큼 는다
    static func loadMeta(_ x: J) async {
        let boatId = x.id
        if boatId.isEmpty { return }
        var ids: [String] = []
        for k in ["voyage", "mlog", "review"] {
            for r in (x.o[k] as? [Any]) ?? [] {
                if let m = r as? [String: Any] {
                    let rid = Val.str(m["id"])
                    if !rid.isEmpty { ids.append(key(boatId, rid)) }
                }
            }
        }
        if ids.isEmpty { return }
        var out: [String: J] = [:]
        var i = 0
        while i < ids.count {
            let part = Array(ids[i..<min(i + 30, ids.count)])
            i += 30
            guard let s = try? await fsMany(part) else { continue }
            for r in (JSONText.obj(s)["rows"] as? [Any]) ?? [] {
                if let m = r as? [String: Any] { out[Val.str(m["id"])] = J(o: m) }
            }
        }
        for (k, v) in out { shared.meta[k] = v }
    }
    static func loadCmts(_ boatId: String, _ recId: String) async {
        let k = key(boatId, recId)
        let l: [J]
        do {
            l = try await Cmt.list(COLL, k)
        } catch {
            l = shared.cmts[k] ?? []
        }
        shared.cmts[k] = l
    }
    static func addLocal(_ k: String, _ c: J) {
        shared.cmts[k] = (shared.cmts[k] ?? []) + [c]
        setN(k, "cmtN", n(k, "cmtN") + 1)
    }
    static func delLocal(_ k: String, _ cid: String) {
        shared.cmts[k] = (shared.cmts[k] ?? []).filter { $0.id != cid }
        setN(k, "cmtN", n(k, "cmtN") - 1)
    }
}
