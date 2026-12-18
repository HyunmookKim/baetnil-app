import Foundation
import SwiftUI
import GRDB
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore

// ★ 앱 전체가 보는 한 곳 — 안드로이드 Store.kt 와 같은 일. 화면은 언제나 폰 DB 를 본다(관찰). 서버 맞추기는 뒤에서.

// 기록 한 장 — 서버 문서 그대로의 사전
struct J: Identifiable, @unchecked Sendable {
    let o: [String: Any]
    var id: String { Val.str(o["id"]) }
    func s(_ k: String) -> String? { o[k].map { Val.str($0) }.flatMap { $0.isEmpty && !(o[k] is String) ? nil : $0 } }
    func n(_ k: String) -> Double? { (o[k] as? NSNumber).map { $0.doubleValue } ?? (o[k] as? String).flatMap(Double.init) }
    func b(_ k: String) -> Bool { (o[k] as? Bool) ?? false }
    func arr(_ k: String) -> [Any] { o[k] as? [Any] ?? [] }
    func with(_ m: [String: Any]) -> J { J(o: o.merging(m) { _, x in x }) }
}

enum Val {
    // 옛 앱 String(x) 와 같게 — 정수 숫자는 소수점 없이
    static func str(_ v: Any?) -> String {
        guard let v else { return "" }
        if v is NSNull { return "" }
        if let s = v as? String { return s }
        if let n = v as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue ? "true" : "false" }
            let d = n.doubleValue
            return d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(d)
        }
        return "\(v)"
    }
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()
    let db = LocalDb.shared
    // 옛 앱 BOAT_FIELDS — 배 문서에 올리는 칸
    nonisolated static let BOAT_FIELDS = ["name","type","port","maker","model","year","lat","lon","code","phone","trkHide",
        "cinfo","spec","members","memberNames","ranks","roster","openJoin","pub","intro","createdAt","tideStyle","fuelSet"]
    // 옛 앱 BOAT_TYPES
    nonisolated static let BOAT_TYPES: [(String, String)] = [("sail","세일링 요트"),("power","모터보트·요트"),("fishing","낚시·유어선"),("fishery","어선"),("other","기타")]

    @Published var boats: [J] = [] { didSet { llSync() } }
    @Published var cur: String? = UserDefaults.standard.string(forKey: "bt_curboat") { didSet { llSync() } }
    @Published var status = ""
    @Published var locked = UserDefaults.standard.bool(forKey: "bt_locked")
    @Published var theme = UserDefaults.standard.string(forKey: "bt_theme") ?? "sunset"   // 옛 앱 bt_theme — sunset · light · black
    @Published var size = UserDefaults.standard.string(forKey: "bt_fs") ?? "normal"      // 옛 앱 bt_fs — normal · big · bigger
    private var boatObs: AnyDatabaseCancellable?

    var boat: J? { boats.first { $0.id == cur } ?? boats.first }

    private init() {
        boatObs = ValueObservation.tracking { d in try BoatRow.order(Column("updatedAt").desc).fetchAll(d) }
            .start(in: db.q, scheduling: .immediate, onError: { _ in }, onChange: { [weak self] rows in
                MainActor.assumeIsolated {
                    self?.boats = rows.map { J(o: JSONText.obj($0.json)) }
                    if self?.cur == nil, let f = rows.first { self?.pick(f.id) }
                }
            })
        kick()
    }

    func pick(_ id: String) {
        // ★ 항적은 지금 배의 항해에만 적힌다 — 배를 바꾸기 전에 멈춰야 점이 남는다 (옛 앱 switchBoat)
        if let c = cur, c != id { Trk.boatPicking(id) }
        cur = id; UserDefaults.standard.set(id, forKey: "bt_curboat"); kick() }
    func setLocked(_ v: Bool) { locked = v; UserDefaults.standard.set(v, forKey: "bt_locked") }

    private var uid: String? { FirebaseApp.app() != nil ? FirebaseAuth.Auth.auth().currentUser?.uid : nil }

    // 고치기·넣기 — 사람이 고친 때(_m)를 찍는다(옛 stampEdits)
    func put(_ coll: String, _ o: J) {
        guard let b = boat?.id else { return }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let json = JSONText.str(o.o.merging(["_m": now]) { _, x in x }), id = o.id
        Task.detached { [db] in
            try? await db.q.write { d in try Rec(boatId: b, coll: coll, id: id, json: json, updatedAt: now, dirty: true, deleted: false).save(d) }
            await MainActor.run { Store.shared.kick(); Pub.refresh() }
        }
    }

    // ★ 항적 엔진(Trk)이 쓰는 문 — 지금 고른 배가 아니라 기록 중인 그 배(boat)에 읽고 쓴다 (안드로이드 Store.getRec · putRec)
    func getRec(_ boat: String, _ coll: String, _ id: String) -> J? {
        guard let r = try? db.q.read({ d in try Rec.filter(Column("boatId") == boat && Column("coll") == coll && Column("id") == id).fetchOne(d) }),
              !r.deleted else { return nil }
        return J(o: JSONText.obj(r.json))
    }
    // push 가 거짓이면 기기에만 (옛 saveLocal) — 다음 맞추기 때 함께 올라간다
    func putRec(_ boat: String, _ coll: String, _ o: J, push: Bool) {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let json = JSONText.str(o.o.merging(["_m": now]) { _, x in x }), id = o.id
        try? db.q.write { d in try Rec(boatId: boat, coll: coll, id: id, json: json, updatedAt: now, dirty: true, deleted: false).save(d) }
        if push { kick(); Pub.refresh() }
    }

    // 합쳐진 물품 — 휴지통으로 가지 않고 사라진다 (옛 doMerge · 안드로이드 Store.dropItems)
    func dropItems(_ ids: [String]) {
        guard let b = boat?.id else { return }
        let now = Int64(Date().timeIntervalSince1970 * 1000), set = Set(ids)
        Task.detached { [db] in
            try? await db.q.write { d in
                for var r in try Rec.filter(Column("boatId") == b && Column("coll") == "items").fetchAll(d) where set.contains(r.id) {
                    r.deleted = true; r.dirty = true; r.updatedAt = now; try r.save(d)
                }
            }
            await MainActor.run { Store.shared.kick(); Pub.refresh() }
        }
    }
    // 되돌리기가 쓰는 — 지금 이 물품 (그새 바뀐 수량 · 사진은 그대로 두고 자리만 되돌린다)
    func itemNow(_ id: String) -> J? { boat.flatMap { getRec($0.id, "items", id) } }

    // 물품 지우기 — 옛 앱 deleteItem: 상자면 속까지, 휴지통(trash)에 _delAt 을 붙여 옮긴다
    func deleteItems(_ ids: [String], all: [J]) {
        guard let b = boat?.id else { return }
        var dead = Set(ids)
        for x in all where x.s("parentId").map({ ids.contains($0) }) == true { dead.insert(x.id) }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let moved = all.filter { dead.contains($0.id) }.map { ($0.id, JSONText.str($0.o.merging(["_delAt": now]) { _, x in x })) }
        Task.detached { [db] in
            try? await db.q.write { d in
                for (id, json) in moved {
                    try Rec(boatId: b, coll: "trash", id: id, json: json, updatedAt: now, dirty: true, deleted: false).save(d)
                    if var r = try Rec.filter(Column("boatId") == b && Column("coll") == "items" && Column("id") == id).fetchOne(d) {
                        r.deleted = true; r.updatedAt = now; try r.save(d)
                    }
                }
            }
            await MainActor.run { Store.shared.kick(); Pub.refresh() }
        }
    }

    // 다른 기록 지우기 — 옛 앱 mrTrash: {id: '<kind>_<id>', kind, data, delAt}
    func deleteRec(_ coll: String, _ kind: String, _ o: J) {
        guard let b = boat?.id else { return }
        let id = o.id, now = Int64(Date().timeIntervalSince1970 * 1000)
        let tj = JSONText.str(["id": "\(kind)_\(id)", "kind": kind, "data": o.o, "delAt": ISO8601DateFormatter.ms.string(from: Date())])
        Task.detached { [db] in
            try? await db.q.write { d in
                try Rec(boatId: b, coll: "mrtrash", id: "\(kind)_\(id)", json: tj, updatedAt: now, dirty: true, deleted: false).save(d)
                if var r = try Rec.filter(Column("boatId") == b && Column("coll") == coll && Column("id") == id).fetchOne(d) {
                    r.deleted = true; r.updatedAt = now; try r.save(d)
                }
            }
            await MainActor.run { Store.shared.kick(); Pub.refresh() }
        }
    }

    // 옛 앱 boatCc — ① 사람이 처음 설정에서 고른 나라(bt_cc)가 제일 앞이다
    //   (자리로만 정하면 일본에 놀러 갔을 때 긴급 연락처·법 안내가 저절로 바뀐다 — 사장님: 「사용자가 혼란이 올 수도 있으니까」)
    //   ② 안 골랐으면 배가 매인 자리(홈포트 lat · lon)로 짐작한다 (옛 앱 countryOf({lat, lon}))
    //   ③ 그래도 모르면 '' — 짐작하지 않는다
    var cc: String { Store.ccFor(boat?.n("lat"), boat?.n("lon")) }
    nonisolated static func ccFor(_ la: Double?, _ lo: Double?) -> String {
        if let v = UserDefaults.standard.string(forKey: "bt_cc"), Berth.COUNTRIES.contains(where: { $0.k == v }) { return v }
        if la != nil, lo != nil { let k = Berth.countryAt(la, lo); if !k.isEmpty { return k } }
        return ""
    }
    // 화면 밖(값 단위 · 리뷰 단위)에서 쓰는 지금 배의 자리 — 배 목록이나 고른 배가 바뀔 때마다 맞춘다
    nonisolated(unsafe) static var boatLL: (Double?, Double?) = (nil, nil)
    nonisolated static func ccNow() -> String { ccFor(boatLL.0, boatLL.1) }
    private func llSync() { Store.boatLL = (boat?.n("lat"), boat?.n("lon")) }
    // 옛 setCc — 「선택 안 함」('') 이면 지운다 (그때는 배가 매인 자리로 짐작한다)
    func setCc(_ v: String) {
        if !v.isEmpty && !Berth.COUNTRIES.contains(where: { $0.k == v }) { return }
        if v.isEmpty { UserDefaults.standard.removeObject(forKey: "bt_cc") } else { UserDefaults.standard.set(v, forKey: "bt_cc") }
        objectWillChange.send()
    }
    func setLook(_ k: String, _ v: String) {
        if k == "theme" { theme = v; UserDefaults.standard.set(v, forKey: "bt_theme") }
        if k == "size" { size = v; UserDefaults.standard.set(v, forKey: "bt_fs") }
    }

    // ── 휴지통 (옛 앱 restoreItem · mrRestore · purgeItem · mrPurge · purgeAll)
    nonisolated static let KIND_COLL = ["maint": "maint", "gear": "maint", "mlog": "maint", "review": "reviews", "sched": "scheds",
        "repair": "repair", "voyage": "voyage", "fuel": "fuel", "run": "runs", "contact": "contacts", "vdoc": "vdocs", "check": "checkt"]
    // 완전삭제는 줄을 없애지 않고 표만 남긴다 (옛 goneStub — 꺼져 있던 기기가 되살리지 못하게)
    nonisolated static func goneStub(_ x: J) -> [String: Any] {
        var o: [String: Any] = ["id": x.o["id"] ?? NSNull(), "gone": true, "goneAt": ISO8601DateFormatter.ms.string(from: Date())]
        if let k = x.o["kind"] { o["kind"] = k }
        if let d = x.o["data"] as? [String: Any], let i = d["id"] { o["data"] = ["id": i] }
        return o
    }
    func restoreItem(_ t: J, trash: [J], items: [J]) {
        guard let b = boat?.id, !t.b("gone") else { return }
        let set = [t] + (t.b("box") ? trash.filter { $0.s("parentId") == t.id } : [])
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let rows: [(String, String)] = set.map { x in
            var o = x.o; o.removeValue(forKey: "_delAt")
            if x.id == t.id, let p = x.s("parentId"), !items.contains(where: { $0.id == p }), !trash.contains(where: { $0.id == p }) { o["parentId"] = NSNull() }
            return (x.id, JSONText.str(o))
        }
        Task.detached { [db] in
            try? await db.q.write { d in
                for (id, json) in rows {
                    try Rec(boatId: b, coll: "items", id: id, json: json, updatedAt: now, dirty: true, deleted: false).save(d)
                    if var r = try Rec.filter(Column("boatId") == b && Column("coll") == "trash" && Column("id") == id).fetchOne(d) {
                        r.deleted = true; r.updatedAt = now; try r.save(d)
                    }
                }
            }
            await MainActor.run { Store.shared.kick(); Pub.refresh() }
        }
    }
    func mrRestore(_ e: J) {
        guard let b = boat?.id, !e.b("gone"), let d0 = e.o["data"] as? [String: Any], let coll = Store.KIND_COLL[e.s("kind") ?? ""] else { return }
        let now = Int64(Date().timeIntervalSince1970 * 1000), id = Val.str(d0["id"]), json = JSONText.str(d0), eid = e.id
        Task.detached { [db] in
            try? await db.q.write { d in
                try Rec(boatId: b, coll: coll, id: id, json: json, updatedAt: now, dirty: true, deleted: false).save(d)
                if var r = try Rec.filter(Column("boatId") == b && Column("coll") == "mrtrash" && Column("id") == eid).fetchOne(d) {
                    r.deleted = true; r.updatedAt = now; try r.save(d)
                }
            }
            await MainActor.run { Store.shared.kick(); Pub.refresh() }
        }
    }
    func purge(_ coll: String, _ xs: [J]) {
        guard let b = boat?.id else { return }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let rows = xs.map { ($0.id, JSONText.str(Store.goneStub($0))) }
        Task.detached { [db] in
            try? await db.q.write { d in
                for (id, json) in rows { try Rec(boatId: b, coll: coll, id: id, json: json, updatedAt: now, dirty: true, deleted: false).save(d) }
            }
            await MainActor.run { Store.shared.kick() }
        }
    }

    // 새 배 (옛 앱 createBoat — 기본 등급·연료 설정·공개 기본값 그대로)
    func createBoat(name: String, type: String, port: String, lat: Double? = nil, lon: Double? = nil, maker: String = "", model: String = "", year: Int? = nil) {
        let id = Store.newId()
        let ranks = Seeds.ranks()
        let owner = ranks.values.compactMap { $0 as? [String: Any] }.first { ($0["owner"] as? Bool) == true }?["id"] as? String ?? ""
        var nb: [String: Any] = ["id": id, "name": name, "type": type, "port": port, "maker": maker, "model": model, "year": year.map { $0 as Any } ?? NSNull(),
            "lat": lat.map { $0 as Any } ?? NSNull(), "lon": lon.map { $0 as Any } ?? NSNull(), "code": Store.boatCode(name), "createdAt": ISO8601DateFormatter.ms.string(from: Date()),
            "fuelSet": ["how": "gauge"], "ranks": ranks,
            // 옛 앱 applyWxLimits — 선종으로 날씨 한계값을 채워 둔다
            "spec": Wx.suggest(type, nil),
            "pub": ["spec": true, "intro": true, "board": true, "voyage": true, "maint": true, "gear": true, "review": true]]
        if FirebaseApp.app() != nil, let me = FirebaseAuth.Auth.auth().currentUser {
            nb["members"] = [me.uid: owner]; nb["memberNames"] = [me.uid: me.displayName ?? me.email ?? "이름 미등록"]
        } else { nb["members"] = [String: Any]() }
        let json = JSONText.str(nb), now = Int64(Date().timeIntervalSince1970 * 1000)
        // 옛 앱 createBoat — 새 배는 선종 정기점검 · 연락처 · 출항 전 점검표를 깔고 시작한다 (손 안 댄 기본 항목이라 _m 없음)
        let cc = Store.ccFor(lat, lon)     // 옛 앱 createBoat — 새 배가 지금 배가 된 뒤 boatCc() 를 본다
        let rows: [(String, String, String)] = Seeds.maint(type).map { ("maint", Val.str($0["id"]), JSONText.str($0)) }
            + Seeds.contacts(cc).map { ("contacts", Val.str($0["id"]), JSONText.str($0)) }
            + Seeds.checks(cc).map { ("checkt", Val.str($0["id"]), JSONText.str($0)) }
        try? db.q.write { d in
            try BoatRow(id: id, json: json, updatedAt: now, dirty: true).save(d)
            for (c, rid, rj) in rows { try Rec(boatId: id, coll: c, id: rid, json: rj, updatedAt: now, dirty: true, deleted: false).save(d) }
        }
        pick(id)
    }

    // ── 배 지우기 (옛 doDelBoat) — 확인은 화면이 받는다
    func delBoat(_ id: String) async {
        // ★ 지금 배를 지우는데 그 배 항해를 기록 중이면 먼저 멈춘다 (4.139)
        if Trk.now?.boat == id { await Trk.stop() }
        await BoatDel.local(id)
        await BoatDel.cloud(id)
        if cur == id {
            let next = boats.first { $0.id != id }?.id
            cur = next
            if let next { UserDefaults.standard.set(next, forKey: "bt_curboat") } else { UserDefaults.standard.removeObject(forKey: "bt_curboat") }
            Trk.boatChanged()
        }
        kick()
    }

    // 배 정보 고치기 — 옛 앱 saveBoat (배 문서 통째로 다시 쓴다)
    func saveBoat(_ o: J) {
        let id = o.id
        if id.isEmpty { return }
        let json = JSONText.str(o.o), now = Int64(Date().timeIntervalSince1970 * 1000)
        try? db.q.write { d in try BoatRow(id: id, json: json, updatedAt: now, dirty: true).save(d) }
        kick(); Pub.refresh()
    }

    // ── 배 공개(Pub)가 쓰는 읽기 — 지운 것은 빼고
    func boatDoc(_ id: String) -> J? {
        guard let r = try? db.q.read({ d in try BoatRow.filter(Column("id") == id).fetchOne(d) }) else { return nil }
        return J(o: JSONText.obj(r.json))
    }
    func boatCount() -> Int { (try? db.q.read { d in try BoatRow.fetchCount(d) }) ?? 0 }
    func allRecs(_ boat: String, _ coll: String) -> [J] {
        let rows = (try? db.q.read { d in try Rec.filter(Column("boatId") == boat && Column("coll") == coll && Column("deleted") == false).fetchAll(d) }) ?? []
        return rows.map { J(o: JSONText.obj($0.json)) }
    }

    // ── 서버 맞추기 (뒤에서, 한 번씩 차례로)
    private var running = false
    private var again = false      // 도는 사이에 또 불렸다(배를 바꿨거나 또 고쳤다) — 끝나면 한 번 더
    func kick() {
        guard let me = uid else { return }
        if running { again = true; return }
        claimSolo(me)
        running = true; again = false; status = "연결 중…"
        let cur = self.cur
        Task.detached { [db] in
            let ok = await Store.refresh(db: db, me: me, cur: cur)
            await MainActor.run {
                let s = Store.shared
                s.running = false; s.status = ok ? "" : "오프라인"
                // 배 사진을 폰에 챙겨 두고, 옛 사진이 아직 기록 안에 있으면 조금씩 창고로 옮긴다 (옛 앱 — 기다리지 않는다)
                if ok, let b = s.boat?.id { Photos.afterSync(b) }
                if s.again { s.kick() }
            }
        }
    }

    // ⓪ 로그인 전에 만든 배는 주인이 없다. 처음 로그인한 사람을 선주로 잡는다 (옛 앱 onAuth — 등급이 없으면 기본 등급을 깐다)
    private func claimSolo(_ me: String) {
        let nm = MyName.get()
        var put: [(String, String)] = []
        for b in boats where (b.o["members"] as? [String: Any] ?? [:]).isEmpty {
            var o = b.o
            let rk = (o["ranks"] as? [String: Any]).flatMap { $0.isEmpty ? nil : $0 } ?? Seeds.ranks()
            guard let own = rk.values.compactMap({ $0 as? [String: Any] }).first(where: { ($0["owner"] as? Bool) == true })?["id"] as? String else { continue }
            o["ranks"] = rk; o["members"] = [me: own]
            var names = o["memberNames"] as? [String: Any] ?? [:]; names[me] = nm; o["memberNames"] = names
            put.append((b.id, JSONText.str(o)))
        }
        if put.isEmpty { return }
        let rows = put
        try? db.q.write { d in
            for (id, j) in rows {
                guard var r = try BoatRow.fetchOne(d, key: id) else { continue }
                r.json = j; r.dirty = true; try r.save(d)
            }
        }
    }

    nonisolated private static func refresh(db: LocalDb, me: String, cur: String?) async -> Bool {
        let cloud = Cloud()
        // 옛 retryBoatDels — 전에 지우다 만 배부터 (클라우드에 주인 없는 배 문서가 남지 않게)
        await BoatDel.retry()
        do {
            // ① 내 배 목록 (옛 mergeCloudBoats — 구성원은 합친다, 연료 설정은 나중에 고친 쪽)
            let list = try await cloud.myBoats(uid: me).map { JSONText.str($0) }
            try await db.q.write { d in
                for cj in list {
                    let cb = JSONText.obj(cj); let id = Val.str(cb["id"])
                    guard let old = try BoatRow.fetchOne(d, key: id) else {
                        try BoatRow(id: id, json: cj, updatedAt: Int64(Date().timeIntervalSince1970 * 1000), dirty: false).save(d); continue
                    }
                    var o = JSONText.obj(old.json)
                    for k in BOAT_FIELDS where k != "members" && k != "memberNames" {
                        if k == "fuelSet" {
                            let lt = ((o[k] as? [String: Any])?["_at"] as? NSNumber)?.doubleValue ?? 0
                            let ct = ((cb[k] as? [String: Any])?["_at"] as? NSNumber)?.doubleValue ?? 0
                            if cb[k] is [String: Any], !(o[k] is [String: Any]) || ct >= lt { o[k] = cb[k] }
                            continue
                        }
                        if let v = cb[k], !(v is NSNull), !old.dirty { o[k] = v }
                    }
                    o["members"] = ((cb["members"] as? [String: Any]) ?? [:]).merging((o["members"] as? [String: Any]) ?? [:]) { _, x in x }
                    o["memberNames"] = ((cb["memberNames"] as? [String: Any]) ?? [:]).merging((o["memberNames"] as? [String: Any]) ?? [:]) { _, x in x }
                    var nr = old; nr.json = JSONText.str(o); try nr.save(d)
                }
            }
            // ② 폰에서 고친 배 올리기 (옛 __saveBoat — BOAT_FIELDS 만, merge)
            let dirty = try await db.q.read { d in try BoatRow.filter(Column("dirty") == true).fetchAll(d) }
            for b in dirty {
                let o = JSONText.obj(b.json)
                var body: [String: Any] = [:]
                for k in BOAT_FIELDS { body[k] = o[k] ?? NSNull() }
                do {
                    try await Firestore.firestore().collection("boats").document(b.id).setData(body, merge: true)
                    try await db.q.write { d in var r = b; r.dirty = false; try r.save(d) }
                    await BoatIdx.put(o)      // 운영자 목록 한 줄 (옛 __saveBoat → __boatIndex.put) — 안 돼도 배 저장은 된 것이다
                } catch {}
            }
            // 옛 ensureBoatIndex — 켤 때 한 번, 내가 선주인 배
            let allB = try await db.q.read { d in try BoatRow.fetchAll(d) }.map { JSONText.obj($0.json) }
            await BoatIdx.ensure(allB)
            // ③ 지금 배 기록 받기 → 올리기
            let id = try await db.q.read { d in try cur ?? BoatRow.fetchOne(d)?.id }
            if let id { try await Sync(db: db, cloud: cloud).boat(id) }
            return true
        } catch { return false }
    }

    // 옛 앱 newId
    private static var seq = 0
    static func newId() -> String { seq += 1; return String(Int64(Date().timeIntervalSince1970 * 1000)) + "-" + String(seq, radix: 36) }
    // 옛 앱 물품 id 는 숫자(Date.now())
    private static var lastNum: Int64 = 0
    static func newNumId() -> Int64 { var n = Int64(Date().timeIntervalSince1970 * 1000); if n <= lastNum { n = lastNum + 1 }; lastNum = n; return n }
    // 옛 앱 makeBoatCode
    static func boatCode(_ name: String) -> String {
        let ab = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        var t = String(name.filter { $0.isASCII && $0.isLetter }.prefix(3)).uppercased()
        while t.count < 3 { t += "X" }
        return t + "-" + String((0..<6).map { _ in ab.randomElement()! })
    }
}

extension ISO8601DateFormatter {
    // 옛 앱 toISOString 꼴 "2026-12-11T21:00:00.123Z"
    nonisolated(unsafe) static let ms: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
}

// 지금 배의 한 칸을 지켜보는 것 (화면마다 하나)
@MainActor
final class RecList: ObservableObject {
    @Published var rows: [J] = []
    private var obs: AnyDatabaseCancellable?
    private var key = ""
    func watch(_ boatId: String?, _ coll: String) {
        let k = (boatId ?? "") + "/" + coll
        guard k != key else { return }
        key = k; obs = nil
        guard let boatId else { rows = []; return }
        obs = ValueObservation.tracking { d in
            try Rec.filter(Column("boatId") == boatId && Column("coll") == coll && Column("deleted") == false)
                .order(Column("updatedAt").desc).fetchAll(d)
        }.start(in: LocalDb.shared.q, scheduling: .immediate, onError: { _ in }, onChange: { [weak self] rs in
            MainActor.assumeIsolated { self?.rows = rs.map { J(o: JSONText.obj($0.json)) } }
        })
    }
}
