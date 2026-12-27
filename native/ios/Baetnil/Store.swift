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
    // 옛 lastPushErr — 머리줄 글자를 누르면 보여 줄 까닭 (옛 syncTap). 없으면 누르면 그냥 다시 맞춘다
    var lastErr: String? = nil
    @Published var locked = UserDefaults.standard.bool(forKey: "bt_locked")
    @Published var theme = UserDefaults.standard.string(forKey: "bt_theme") ?? "sunset"   // 옛 앱 bt_theme — sunset · light · black
    @Published var size = UserDefaults.standard.string(forKey: "bt_fs") ?? "big"      // 옛 앱 bt_fs — normal · big · bigger (옛 처음 값은 big)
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
    // ★★★ 옛 toggleLock 4.100 — 보기 전용으로 바꾸면 하던 수정이 다 취소된다 (이동 · 합침 · 고르기가 켜진 채 남으면 도면을 누를 때 엉뚱하게 옮겨진다).
    //   편집으로 풀면 옛 cloudSeedCheck — 클라우드가 비었는지 다시 본다 (서버 맞추기가 묻는다)
    func setLocked(_ v: Bool) {
        locked = v; UserDefaults.standard.set(v, forKey: "bt_locked")
        if v { let m = StowMv.shared; m.pick = nil; m.moveId = nil; m.mergeId = nil; m.pickOn = false; m.pickSet = [] }
        else { kick() }
    }

    private var uid: String? { FirebaseApp.app() != nil ? FirebaseAuth.Auth.auth().currentUser?.uid : nil }

    // 고치기·넣기 — 사람이 고친 때(_m)를 찍는다(옛 stampEdits)
    func put(_ coll: String, _ o: J) {
        guard let b = boat?.id else { return }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let json = JSONText.str(o.o.merging(["_m": now]) { _, x in x }), id = o.id
        Task.detached { [db] in
            do { try await db.q.write { d in try Rec(boatId: b, coll: coll, id: id, json: json, updatedAt: now, dirty: true, deleted: false).save(d) } }
            catch {
                // ★ 옛 saveLocal — 물품을 기기에 못 넣었으면(저장 공간 부족 등) 말한다. 조용히 넘어가면 넣은 줄 안다
                if coll == "items" { await MainActor.run { Say.tell(I18n.t("저장하지 못했습니다. 기기 저장 공간이 부족할 수 있습니다. 파일로 저장한 뒤 다시 시도해 주세요."), big: true) } }
                return
            }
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
        // 옛 deleteItem — 옮기던 것 · 합치던 것이 지워지면 그 일도 끝낸다
        let mv = StowMv.shared
        if let m = mv.moveId, dead.contains(m) { mv.moveId = nil; mv.pick = nil }
        if let m = mv.mergeId, dead.contains(m) { mv.mergeId = nil }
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
        if let v = UserDefaults.standard.string(forKey: "bt_cc"), Berth.COUNTRIES.contains(where: { $0.k == v }) || Cc.valid(v) { return v }
        if la != nil, lo != nil { let k = Berth.countryAt(la, lo); if !k.isEmpty { return k } }
        return ""
    }
    // 화면 밖(값 단위 · 리뷰 단위)에서 쓰는 지금 배의 자리 — 배 목록이나 고른 배가 바뀔 때마다 맞춘다
    nonisolated(unsafe) static var boatLL: (Double?, Double?) = (nil, nil)
    nonisolated static func ccNow() -> String { ccFor(boatLL.0, boatLL.1) }
    private func llSync() { Store.boatLL = (boat?.n("lat"), boat?.n("lon")) }
    // 옛 setCc — 「선택 안 함」('') 이면 지운다 (그때는 배가 매인 자리로 짐작한다)
    func setCc(_ v: String) {
        // ★ 옛 ccValid — 한국 · 일본 · 러시아 말고 다른 나라도 고를 수 있다 (옛 CC_ALL, Cc.swift)
        if !v.isEmpty && !Berth.COUNTRIES.contains(where: { $0.k == v }) && !Cc.valid(v) { return }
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

    // 옛 saveBoatCloud(b, true) — 기기에 두고, 바로 클라우드에 올려 본다. 올라갔는지를 돌려준다
    //   (옛 approveJoin — 안 올라갔는데 「받았습니다」 라고 하면 다음 받아오기에서 사라진다)
    func saveBoatNow(_ o: J) async -> Bool {
        let id = o.id
        if id.isEmpty { return false }
        let json = JSONText.str(o.o), now = Int64(Date().timeIntervalSince1970 * 1000)
        // ★ async 함수 안이라 GRDB 의 async 판이 골라진다 — await 가 있어야 한다 (17346d1 빌드 실패)
        try? await db.q.write { d in try BoatRow(id: id, json: json, updatedAt: now, dirty: true).save(d) }
        Pub.refresh()
        guard uid != nil else { return false }
        let up = try? await Store.upBoat(id, json)
        let ok = up != nil
        if let up { try? await db.q.write { d in try BoatRow(id: id, json: up, updatedAt: now, dirty: false).save(d) } }
        kick()
        return ok
    }
    // 배 문서 한 장을 올린다 (옛 __saveBoat — BOAT_FIELDS 만, merge). 글자로 받아 안에서 푼다
    nonisolated private static func putBoatDoc(_ id: String, _ json: String) async -> Bool {
        (try? await upBoat(id, json)) != nil
    }
    // ★ 웹 5.74 __saveBoat — 지금 클라우드의 명단을 보고 맞춘 뒤 올린다. 읽고 쓰는 사이에 다른 저장이 끼면 처음부터 다시 한다(runTransaction).
    //   따로 읽고 따로 쓰면, 느린 인터넷에서 먼저 출발한 저장이 내보낸 뒤에 도착해 그 사람을 되살린다.
    //   내보낸 사람 · 삭제한 등급은 클라우드에서 정말 지운다(memGone — 권한이 있을 때만). 맞춘 배 문서(글자)를 돌려준다 — 기기에도 그것을 둔다
    nonisolated private static func boatBody(_ o: [String: Any], _ cb: [String: Any]?) -> [String: Any] {
        var body: [String: Any] = [:]
        for k in BOAT_FIELDS { body[k] = o[k] ?? NSNull() }
        if let at = o["memAt"] as? [String: Any], !at.isEmpty { body["memAt"] = at }
        for (k, ids) in MemAt.gone(o, cb) where !ids.isEmpty {
            var m = body[k] as? [String: Any] ?? [:]
            for i in ids { m[i] = FieldValue.delete() }
            body[k] = m
        }
        return body
    }
    nonisolated static func upBoat(_ id: String, _ json: String) async throws -> String {
        let fs = Firestore.firestore()
        let ref = fs.collection("boats").document(id)
        do {
            // ★ 안에서는 글자(id · json)만 붙잡는다 — 바깥 것을 붙잡으면 Swift 6 가 Sendable 로 막을 수 있다
            let r = try await fs.runTransaction({ (tx: FirebaseFirestore.Transaction, errp: NSErrorPointer) -> Any? in
                let tref = Firestore.firestore().collection("boats").document(id)
                let snap: DocumentSnapshot
                do { snap = try tx.getDocument(tref) } catch let e as NSError { errp?.pointee = e; return nil }
                let o = JSONText.obj(json)
                let cb: [String: Any]? = snap.exists ? snap.data() : nil
                let m = cb != nil ? MemAt.merge(o, cb) : o
                tx.setData(boatBody(m, cb), forDocument: tref, merge: true)
                return JSONText.str(m)
            })
            return (r as? String) ?? json
        } catch {
            // 아직 없는 배(처음 올리는 배)는 규칙이 읽기를 거절한다 — 그대로 새로 올린다. 그 밖(인터넷)은 못 올린 것이다.
            //   ★ 새 배는 만든 사람이 선주다. 선주가 아닌데 거절당했으면 볼 권한이 없는 것이라 쓰지 않는다
            let ne = error as NSError
            let me = FirebaseApp.app() != nil ? Auth.auth().currentUser?.uid : nil
            guard ne.domain == FirestoreErrorDomain, ne.code == FirestoreErrorCode.permissionDenied.rawValue,
                  BoatDrop.ownedBy(JSONText.obj(json), me) else { throw error }
            try await ref.setData(boatBody(JSONText.obj(json), nil), merge: true)
            return json
        }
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
    private var whenDone: [@MainActor (Bool) -> Void] = []      // 손으로 누른 올리기 · 가져오기 — 다 돌고 나서 결과를 말한다
    // 옛 migrateRanks — 등급 체계로 바뀌었다. 옛 3역할(owner/admin/viewer)로 저장된 배도 앱을 열 때 등급으로 옮겨 준다 — 기존 사용자가 잠기면 안 된다.
    //   (옛 앱: 켤 때 모든 배 · 클라우드에서 받은 배마다)
    static func migrateRanks(_ o0: [String: Any]) -> [String: Any]? {
        var o = o0
        var changed = false
        var ranks = (o["ranks"] as? [String: Any]) ?? [:]
        if ranks.isEmpty { ranks = Seeds.ranks(); changed = true }
        func pos(_ x: [String: Any]) -> Double { (x["pos"] as? NSNumber)?.doubleValue ?? 0 }
        let ls = ranks.values.compactMap { $0 as? [String: Any] }.sorted { pos($0) < pos($1) }
        let own = ls.first { ($0["owner"] as? Bool) == true }
        let adm = ls.first { pos($0) == 1 } ?? own
        let view = ls.last
        let map: [String: [String: Any]?] = ["owner": own, "admin": adm, "viewer": view]
        var mem = (o["members"] as? [String: Any]) ?? [:]
        for (uid, v) in mem {
            let s = v as? String
            var to: String?
            if let s, let r = map[s] ?? nil { to = Val.str(r["id"]) }        // 옛 역할 이름 → 등급 id
            else if let s, ranks[s] is [String: Any] { to = s }
            else { to = view.map { Val.str($0["id"]) } }                       // 모르는 값이면 맨 아래로
            if let to, !to.isEmpty, to != s { mem[uid] = to; changed = true }
        }
        if !changed { return nil }
        o["ranks"] = ranks; o["members"] = mem
        return o
    }
    private func migrateRanksAll() {
        let rows = (try? db.q.read { d in try BoatRow.fetchAll(d) }) ?? []
        var put: [(String, String)] = []
        for r in rows { if let nb = Store.migrateRanks(JSONText.obj(r.json)) { put.append((r.id, JSONText.str(nb))) } }
        if put.isEmpty { return }
        let all = put
        try? db.q.write { d in
            for (id, j) in all { guard var r = try BoatRow.fetchOne(d, key: id) else { continue }; r.json = j; try r.save(d) }
        }
    }
    // 옛 dropDues — 이미 적어 둔 회비 금액을 지운다. 화면에서 감추기만 하면 값은 그대로 남는다. 열 때 한 번 훑어서 지운다.
    //   ★ 사람이 고치는 일이 아니라 뒷정리다 — 보기 전용 잠금과 상관없다. 클라우드에는 회비를 쓸 수 있는 사람만 올린다.
    static func dropDues(_ o0: [String: Any]) -> [String: Any]? {
        guard var ro = o0["roster"] as? [String: Any] else { return nil }
        var hit = false
        for (uid, v) in ro {
            guard var r = v as? [String: Any] else { continue }
            if let a = r["duesAmount"], !(a is NSNull), Store.truthy(a) { r["duesAmount"] = 0; hit = true }
            if let ps = r["pays"] as? [Any] {
                r["pays"] = ps.map { p -> Any in
                    guard var po = p as? [String: Any], let a = po["amount"], !(a is NSNull) else { return p }
                    po.removeValue(forKey: "amount"); hit = true; return po
                }
            }
            ro[uid] = r
        }
        if !hit { return nil }
        var o = o0; o["roster"] = ro
        return o
    }
    private static func truthy(_ a: Any) -> Bool {
        if let s = a as? String { return !s.isEmpty }
        if let n = a as? NSNumber { return n.doubleValue != 0 }
        return true
    }
    // 옛 normTime · migrateVoyage — 출발·도착 칸에 시각만 적은 옛 항해는 그 시각을 출항·입항 시각 칸으로 옮긴다 (안드로이드 Store.migrateVoyage 와 같다).
    //   이미 시각이 있으면 건드리지 않는다. 열 때 한 번, 잠금과 상관없이 저장한다 (형식 변환).
    static func normTime(_ v: String?) -> String? {
        let t = (v ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        func grp(_ pat: String) -> [String]? {
            guard let re = try? NSRegularExpression(pattern: pat),
                  let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
            return (1..<m.numberOfRanges).map { i in Range(m.range(at: i), in: t).map { String(t[$0]) } ?? "" }
        }
        if let g = grp("^(\\d{1,2})\\s*[:시]\\s*(\\d{2})") {
            let h = Int(g[0]) ?? 99, mi = Int(g[1]) ?? 99
            return (h < 24 && mi < 60) ? String(format: "%02d", h) + ":" + g[1] : nil
        }
        if let g = grp("^(\\d{3,4})$") {
            let n = String(repeating: "0", count: 4 - g[0].count) + g[0]
            let h = Int(n.prefix(2)) ?? 99, mi = Int(n.suffix(2)) ?? 99
            return (h < 24 && mi < 60) ? String(n.prefix(2)) + ":" + String(n.suffix(2)) : nil
        }
        return nil
    }
    static func migrateVoyage(_ o0: [String: Any]) -> [String: Any]? {
        var o = o0; var moved = false
        if !(o["logs"] is [Any]) { o["logs"] = [Any](); moved = true }
        for (pk, tk) in [("from", "timeOut"), ("to", "timeIn")] {
            if !Val.str(o0[tk]).isEmpty { continue }
            guard let t = normTime(Val.str(o0[pk])) else { continue }
            o[tk] = t; o[pk] = ""; moved = true
        }
        return moved ? o : nil
    }
    private var voyMigrated = false
    private func migrateVoyageAll() {
        if voyMigrated { return }; voyMigrated = true
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        try? db.q.write { d in
            for var r in try Rec.filter(Column("coll") == "voyage" && Column("deleted") == false).fetchAll(d) {
                guard let n = Store.migrateVoyage(JSONText.obj(r.json)) else { continue }
                r.json = JSONText.str(n); r.updatedAt = now; r.dirty = true; try r.save(d)
            }
        }
    }
    private var duesDone = false
    private func dropDuesAll() {
        if duesDone { return }; duesDone = true
        let rows = (try? db.q.read { d in try BoatRow.fetchAll(d) }) ?? []
        var put: [(String, String, Bool)] = []
        for r in rows {
            guard let nb = Store.dropDues(JSONText.obj(r.json)) else { continue }
            put.append((r.id, JSONText.str(nb), r.dirty || Perm.can(J(o: nb), "dues", "write")))
        }
        if put.isEmpty { return }
        let all = put
        try? db.q.write { d in
            for (id, j, dirty) in all { guard var r = try BoatRow.fetchOne(d, key: id) else { continue }; r.json = j; r.dirty = dirty; try r.save(d) }
        }
    }
    // 옛 fixOldLikes — 내가 올린 옛 글에 반응 숫자 자리를 채운다.
    //   ★ 이것이 없으면 '도움이 된 순' 으로 줄 세울 때 그 칸이 없는 글이 통째로 빠진다.
    static func fixOldLikes() async -> Int {
        guard FirebaseApp.app() != nil, let me2 = FirebaseAuth.Auth.auth().currentUser?.uid else { return 0 }
        var n = 0
        for name in ["talk", "spots", "market"] {
            for o in Lists.rows(name) {
                if Val.str(o.o["by"]) != me2 { continue }
                if o.o["likeN"] is NSNumber { continue }
                let id = Val.str(o.o["id"]); if id.isEmpty { continue }
                do {
                    switch name {
                    case "talk": try await Talk.edit(id, ["likeN": 0])
                    case "spots": try await Berth.edit(id, ["likeN": 0])
                    default: try await Market.edit(id, ["likeN": 0])
                    }
                    n += 1
                } catch {}
            }
        }
        return n
    }
    func kick() {
        migrateRanksAll()
        dropDuesAll()
        migrateVoyageAll()
        // 옛 앱 — 로그인 안 한 상태의 말은 「오프라인 · 로컬」 이다 (옛 onAuth 4.132)
        // ★ 옛 5.72 setSync — 로그인 안 한 사람에게 인터넷이 멀쩡한데 「오프라인」 이라고 하면 고장처럼 보인다 → 「로그인」 (누르면 계정 화면)
        // ★ 옛 5.24 — 혼자 쓰는 배(동기화하지 않는다)는 받아올 것이 없으니 여기서 채운다 (fuelMarkAt → voyHoursFill)
        if uid == nil, let b = cur { Task { @MainActor in _ = await Store.shared.fuelMarkAt(b); _ = Store.shared.voyHoursFill(b) } }
        guard let me = uid else { status = Photos.isOnline ? "로그인" : "오프라인 · 로컬"; lastErr = nil; return }
        if running { again = true; return }
        // ★★★ 옛 4.137 — 들어올 때 앞사람 배를 내린다. 반드시 받아오기 · 올리기보다 **먼저**
        if authUid != me { authUid = me; unstashBoats(me); dropOtherBoats(me) }
        claimSolo(me)
        running = true; again = false; status = "연결 중…"
        let cur = self.cur
        Task.detached { [db] in
            let out = await Store.refresh(db: db, me: me, cur: cur)
            await MainActor.run {
                let s = Store.shared
                s.running = false
                s.dropBoatsDone(out.dropped)   // 웹 5.74 dropLeftBoats — 지금 배였으면 다른 배로
                s.migrateRanksAll()      // 옛 mergeCloudBoats — 받은 배마다 migrateRanks
                // ★ 옛 __initCloud — 받기가 안 되면 까닭을 정확히 말한다(옛 cloudErrText · cloudErrHelp).
                //   「오프라인」 한 마디로 뭉개면 사람이 엉뚱한 곳을 고친다(옛 앱: 한도 초과를 오프라인이라 띄웠던 일).
                if !out.ok, let e = out.err { s.status = Store.cloudErrText(e); s.lastErr = I18n.t(Store.cloudErrHelp(e)) }
                else { s.status = out.status; s.lastErr = out.err.map { Store.errLine($0) }; s.syncTell(out) }
                // 배 사진을 폰에 챙겨 두고, 옛 사진이 아직 기록 안에 있으면 조금씩 창고로 옮긴다 (옛 앱 — 기다리지 않는다)
                if out.ok, let b = s.boat?.id { Photos.afterSync(b) }
                // 옛 __initCloud 끝 — 내가 쓴 옛 글에 반응 숫자 자리를 채운다 ('도움이 된 순' 에서 빠지지 않게), 6초 뒤
                if out.ok { Task { @MainActor in try? await Task.sleep(nanoseconds: 6_000_000_000); _ = await Store.fixOldLikes() } }
                if s.again { s.kick(); return }
                let fs = s.whenDone; s.whenDone = []
                for f in fs { f(out.ok) }
            }
        }
    }

    // ★ 옛 syncUp · syncDown — 「동기화」 한 단어로는 올리는 건지 받는 건지 알 수 없다. 둘로 나눈다.
    // 손으로 올리기 (실패하면 이유를 그대로 보여준다). 설정에서 누른 것이라 보기 전용이어도 올린다(옛 5.18 pushFree).
    func syncUp() {
        guard uid != nil else { Say.tell(I18n.t("로그인한 상태에서만 클라우드를 사용합니다")); return }
        // 받아오기가 아직 안 끝났으면 지금은 못 나간다 — 올렸다고 하면 거짓말이다 (끝나면 한 번 더 돈다)
        if running { again = true; Say.tell(I18n.t("클라우드에서 내려받는 중입니다. 끝나면 이어서 업로드합니다.")); return }
        lastErr = nil
        seedForce = true
        whenDone.append { _ in
            if let e = Store.shared.lastErr { Say.tell(Store.upFail(e), big: true) }
            else { Say.tell(I18n.t("이 기기의 기록을 클라우드에 올렸습니다."), kind: "good") }
        }
        kick()
    }
    private static func upFail(_ e: String) -> String {
        var m: String = I18n.t("올리지 못했습니다.\n\n")
        m += e
        m += I18n.t("\n\n같은 문제가 계속되면 고객센터로 문의해 주세요.")
        return m
    }
    // 손으로 받아오기 — 이 기기 기록이 클라우드 것으로 바뀐다. 먼저 알린다.
    func syncDown() async {
        guard uid != nil else { Say.tell(I18n.t("로그인한 상태에서만 클라우드를 사용합니다")); return }
        var m: String = I18n.t("클라우드에서 가져옵니다.\n\n")
        m += I18n.t("이 기기에만 있고 아직 올리지 않은 기록은\n클라우드의 기록으로 덮어쓰일 수 있습니다.\n\n")
        m += I18n.t("계속할까요?")
        if !(await Say.ask(m, ok: I18n.t("가져오기"), warn: true)) { return }
        // ★ 손으로 누른 것은 '전부 다시' 라는 뜻이다. 지난 셈을 버리고 통째로 받는다 (옛 clearSyncBase — 지금 배만).
        //   무언가 어긋났을 때 사람이 스스로 바로잡을 수 있는 유일한 길이다.
        while running { try? await Task.sleep(nanoseconds: 200_000_000) }
        if let id = cur {
            try? await db.q.write { d in try d.execute(sql: "DELETE FROM syncstate WHERE boatId = ?", arguments: [id]) }
        }
        whenDone.append { ok in
            let s = Store.shared
            // ★ 큰 창 — 다시 로그인하거나 한도가 풀릴 때까지 기다려야 한다. 읽고 넘어갈 말이 아니다.
            if !ok, let e = s.lastErr { Say.tell(e, big: true) }
            else { Say.tell(I18n.t("클라우드에서 가져왔습니다."), kind: "good") }
        }
        kick()
        if running { status = "불러오는 중…" }
    }

    // 옛 syncTap — 동기화 글자를 누르면 실패 이유를 보여주고 다시 시도한다
    func syncTap() {
        guard let e = lastErr else { kick(); return }
        Task { if await Say.ask(I18n.t("클라우드에 올리지 못했습니다.\n\n") + e + I18n.t("\n\n다시 시도할까요?"), ok: I18n.t("다시 시도")) { kick() } }
    }

    // 옛 cloudErrText · cloudErrHelp 그대로 — 파이어베이스 오류 번호를 옛 앱의 code(resource-exhausted …) 꼴로 맞춰 본다
    nonisolated static func fsCode(_ e: Error) -> String {
        let n = e as NSError
        guard n.domain == FirestoreErrorDomain else { return "" }
        switch n.code {
        case FirestoreErrorCode.resourceExhausted.rawValue: return "resource-exhausted"
        case FirestoreErrorCode.permissionDenied.rawValue: return "permission-denied"
        case FirestoreErrorCode.unauthenticated.rawValue: return "unauthenticated"
        case FirestoreErrorCode.unavailable.rawValue: return "unavailable"
        default: return ""
        }
    }
    static func cloudErrText(_ e: Error) -> String {
        let c = (fsCode(e) + " " + e.localizedDescription).lowercased()
        if c.contains("resource-exhausted") || c.contains("429") { return "오늘 클라우드 한도 초과 · 눌러서 확인" }
        if c.contains("permission-denied") { return "권한이 없습니다 · 눌러서 확인" }
        if c.contains("unauthenticated") { return "로그아웃됨 · 눌러서 확인" }
        return "오프라인 · 로컬"
    }
    static func cloudErrHelp(_ e: Error) -> String {
        let c = (fsCode(e) + " " + e.localizedDescription).lowercased()
        if c.contains("resource-exhausted") || c.contains("429") {
            return "오늘의 클라우드 사용량을 모두 사용했습니다.\n\n· 기기에 저장된 기록은 그대로 있으며, 앱의 모든 기능을 계속 사용할 수 있습니다.\n· 다른 기기와의 동기화만 잠시 중지됩니다.\n· 매일 한 번(한국 시간 오후 4시쯤) 자동으로 초기화됩니다.\n\n이 문제가 반복되면 운영자에게 알려 주세요. 고객센터에서 보낼 수 있습니다."
        }
        if c.contains("permission-denied") { return "이 배의 자료를 볼 권한이 없습니다.\n\n선주에게 등급 확인을 요청해 주세요." }
        if c.contains("unauthenticated") { return "로그아웃되었습니다.\n\n메뉴 › 로그인에서 다시 로그인해 주세요." }
        return "인터넷에 연결하지 못했습니다.\n\n기기에 있는 기록으로 계속 사용하실 수 있습니다."
    }
    // 옛 lastPushErr = (e.code ? e.code + ' — ' : '') + e.message
    static func errLine(_ e: Error) -> String {
        if let b = e as? Sync.Blocked {
            return I18n.tsub("차단된 자료: {what} — {why}", ["what": b.colls.map { I18n.t(Sync.COLL_NAME[$0] ?? $0) }.joined(separator: ", "), "why": b.why])
        }
        let c = fsCode(e)
        return (c.isEmpty ? "" : c + " — ") + e.localizedDescription
    }
    struct SyncOut: Sendable {
        var ok = true; var status = "동기화됨"; var err: (any Error)? = nil
        // 옛 pushNow · saveBoatCloud 가 한 번은 크게 하던 말의 재료 — 배 정보 못 올림 · 기록 못 올림(남은 건수) · 권한 없어 못 올린 자료
        var boatFail = false; var pushFail = false; var unsent = 0; var skipped: [String] = []
        var dropped: [String] = []        // 웹 5.74 dropLeftBoats — 나를 내보내 내린 배
    }
    // ══ 옛 FORMAT_FIXERS · runFormatFixers (안드로이드 Store.runFormatFixers 와 같다)
    //   받아온 뒤에 이 차례로만 돈다: ckRepair → itemRepair → fuelMarkAt → voyHoursFill
    //   (5.24 — 옛 「지금 잔량」 의 때를 먼저 박고, 그 뒤에 빈 엔진 시간을 채운다). 고친 줄은 dirty 로 찍혀 같은 동기화에 올라간다.
    @discardableResult static func runFormatFixers(_ boat: String) async -> Bool {
        let s = Store.shared
        var fixed = false
        if s.seedLockersIfNeeded(boat) { fixed = true }
        if s.ckRepair(boat) { fixed = true }
        if s.itemRepair(boat) { fixed = true }
        if await s.fuelMarkAt(boat) { fixed = true }
        if s.voyHoursFill(boat) { fixed = true }
        return fixed
    }
    private func liveRows(_ boat: String, _ coll: String) -> [Rec] {
        (try? db.q.read { d in try Rec.filter(Column("boatId") == boat && Column("coll") == coll && Column("deleted") == false).fetchAll(d) }) ?? []
    }
    private func fixPut(_ r: Rec, _ o: [String: Any]) {
        var n = r; n.json = JSONText.str(o); n.updatedAt = Int64(Date().timeIntervalSince1970 * 1000); n.dirty = true
        let row = n
        try? db.q.write { d in try row.save(d) }
    }
    // 옛 seedLockersIfNeeded — 칸이 없는데 물품은 있는 배는, 예전에 71칸이 코드에 박혀 있던 시절의 기록이다.
    //   그 물품들이 갈 곳을 잃지 않도록 예전 칸을 그대로 되살린다. 물품이 하나도 없는 새 배에는 넣지 않는다 — 남의 배 도면이 되기 때문이다.
    private func seedLockersIfNeeded(_ boat: String) -> Bool {
        if !liveRows(boat, "lockers").isEmpty { return false }
        var used = Set<String>()
        for r in liveRows(boat, "items") + liveRows(boat, "trash") { let l = Val.str(JSONText.obj(r.json)["lockerId"]); if !l.isEmpty { used.insert(l) } }
        if used.isEmpty { return false }
        let seed = Dg.lockerSeed()
        if !seed.contains(where: { used.contains(Val.str($0["id"])) }) { return false }   // 옛 71칸과 무관한 기록이면 건드리지 않는다
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let rows = seed.compactMap { l -> Rec? in
            let id = Val.str(l["id"]); return id.isEmpty ? nil : Rec(boatId: boat, coll: "lockers", id: id, json: JSONText.str(l), updatedAt: now, dirty: true, deleted: false)
        }
        try? db.q.write { d in for r in rows { try r.save(d) } }
        return true
    }
    // 옛 ensureCheckLists — 목록이 하나도 없는 예전 형식을 새 형식으로 옮긴다 (점검표 화면을 그릴 때 · 잠금과 무관하게 저장).
    //   쓰던 항목은 그대로 '출항 전'에 들어가고, 나머지 목록만 새로 붙는다. 목록이 이미 있으면 제자리 고치기(ckRepair)만.
    func ensureCheckLists() {
        guard let boat = self.boat?.id ?? cur else { return }
        let rows = liveRows(boat, "checkt").map { ($0, JSONText.obj($0.json)) }
        if rows.contains(where: { ($0.1["typ"] as? String) == "list" }) { _ = ckRepair(boat); return }
        let def = Seeds.checks(cc)
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        var put: [Rec] = []
        if !rows.isEmpty {
            let have = Set(rows.map { $0.0.id })
            for (r, o) in rows where Val.str(o["list"]).isEmpty {
                var n = r; var x = o; x["list"] = "kl1"; n.json = JSONText.str(x); n.updatedAt = now; n.dirty = true; put.append(n)
            }
            for d in def {
                let id = Val.str(d["id"]); if id.isEmpty { continue }
                if (d["typ"] as? String) != "list" && Val.str(d["list"]) == "kl1" { continue }    // 기본 항목은 넣지 않는다 (쓰던 것이 이미 있다)
                if have.contains(id) { continue }
                put.append(Rec(boatId: boat, coll: "checkt", id: id, json: JSONText.str(d), updatedAt: now, dirty: true, deleted: false))
            }
        } else {
            for d in def { let id = Val.str(d["id"]); if !id.isEmpty { put.append(Rec(boatId: boat, coll: "checkt", id: id, json: JSONText.str(d), updatedAt: now, dirty: true, deleted: false)) } }
        }
        if put.isEmpty { return }
        let all = put
        try? db.q.write { d in for r in all { try r.save(d) } }
    }
    // 옛 normalizeMaint · GRP_MAP — 계통이 비어 있는 옛 정기점검 줄에 계통을 채운다 (정기점검 목록을 그릴 때)
    private static let GRP_MAP: [String: String] = ["m01": "엔진", "m02": "엔진", "m03": "엔진", "m04": "엔진", "m06": "엔진", "m07": "엔진",
        "m10": "전기", "m05": "선체·수중", "m08": "선체·수중", "m09": "선체·수중", "m13": "선체·수중", "m15": "선체·수중",
        "m11": "리깅·세일", "m12": "리깅·세일", "m14": "안전장비"]
    func normalizeMaint() {
        guard let boat = self.boat?.id ?? cur else { return }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        var put: [Rec] = []
        for r in liveRows(boat, "maint") {
            var o = JSONText.obj(r.json)
            if !Val.str(o["typ"]).isEmpty || !Val.str(o["grp"]).isEmpty { continue }
            let id = Val.str(o["id"]).isEmpty ? r.id : Val.str(o["id"])
            o["grp"] = Store.GRP_MAP[id] ?? "기타"
            var n = r; n.json = JSONText.str(o); n.updatedAt = now; n.dirty = true; put.append(n)
        }
        if put.isEmpty { return }
        let all = put
        try? db.q.write { d in for x in all { try x.save(d) } }
    }
    // 옛 ckRepair — 제자리를 잃은 기본 항목을 원래 목록으로 되돌린다 (기본 항목만 제자리를 안다: CK_HOME)
    private func ckRepair(_ boat: String) -> Bool {
        let rows = liveRows(boat, "checkt").map { ($0, JSONText.obj($0.json)) }
        let ids = Set(rows.filter { ($0.1["typ"] as? String) == "list" }.map { Val.str($0.1["id"] ?? $0.0.id) })
        if ids.isEmpty { return false }
        var home: [String: String] = [:]; var cur: String?
        for r in Seeds.checkAll() {
            if (r["typ"] as? String) == "list" { cur = Val.str(r["id"]); continue }
            let k = Val.str(r["id"]); if k.isEmpty { continue }
            home[k] = (r["list"] as? String) ?? cur ?? ""
        }
        var fixed = false
        for (r, c) in rows where (c["typ"] as? String) != "list" {
            let now = Val.str(c["list"])
            if !now.isEmpty && ids.contains(now) { continue }            // 제자리에 있다
            guard let h = home[Val.str(c["id"] ?? r.id)], ids.contains(h), now != h else { continue }
            var o = c; o["list"] = h; fixPut(r, o); fixed = true
        }
        return fixed
    }
    // 옛 itemRepair — 부모 상자가 없어진 아이는 윗줄로 올린다
    private func itemRepair(_ boat: String) -> Bool {
        let rows = liveRows(boat, "items").map { ($0, JSONText.obj($0.json)) }.filter { ($0.1["gone"] as? Bool) != true }
        let alive = Set(rows.map { Val.str($0.1["id"] ?? $0.0.id) })
        var fixed = false
        for (r, i) in rows {
            let p = Val.str(i["parentId"])
            if !p.isEmpty && !alive.contains(p) { var o = i; o["parentId"] = NSNull(); fixPut(r, o); fixed = true }
        }
        return fixed
    }
    // 옛 fuelMarkAt — 옛 「지금 잔량」 에 되살린 때(at)를 박는다 — 한 번만. 배 설정(boat.fuelSet)에 산다
    private func fuelMarkAt(_ boat: String) async -> Bool {
        if locked { return false }
        guard let b = boatDoc(boat), Perm.can(b, "fuel", "write") else { return false }
        var fs = Fuel.set(b).o
        guard var m = fs["mark"] as? [String: Any] else { return false }
        if let a = Logic.pf(J(o: m), "at"), a.isFinite { return false }
        guard let mk = Fuel.markRaw(b) else { return false }
        let uses = Fuel.uses(allRecs(boat, "voyage"), allRecs(boat, "runs"), Date().timeIntervalSince1970 * 1000)
        guard let at = Fuel.legacyAt(mk, uses, allRecs(boat, "fuel")) else { return false }
        m["at"] = at; fs["mark"] = m
        var o = b.o; o["fuelSet"] = fs
        _ = await saveBoatNow(J(o: o))
        return true
    }
    // ★★★ 옛 5.24 voyHoursFill — 엔진 시간이 빈 지난 항해를 출발·도착 시각으로 채운다 (사장님 결정, 2026-09-30)
    private func voyHoursFill(_ boat: String) -> Bool {
        if locked { return false }
        guard Perm.can(boatDoc(boat), "voyage", "write") else { return false }
        func blank(_ v: Any?) -> Bool { v == nil || v is NSNull || Val.str(v).trimmingCharacters(in: .whitespaces).isEmpty }
        var n = 0
        for r in liveRows(boat, "voyage") {
            var v = JSONText.obj(r.json)
            if (v["seed"] as? Bool) == true || Pub.truthy(v["plan"]) { continue }
            if !blank(v["hours"]) || !blank(v["engineH"]) { continue }
            if blank(v["timeOut"]) || blank(v["timeIn"]) { continue }
            let di = Val.str(v["dateIn"]).trimmingCharacters(in: .whitespaces)
            let dayIn = di.range(of: "^[0-9]{4}-[0-9]{2}-[0-9]{2}$", options: .regularExpression) != nil
            if !dayIn && Store.trkSpanH(v) > 20 { continue }
            guard let sh = Leg.sailHours(J(o: v)), let eh = Leg.engineHours(J(o: v)) else { continue }
            v["hours"] = sh; v["engineH"] = eh
            fixPut(r, v); n += 1
        }
        if n > 0 {
            let msg = I18n.tsub("엔진 시간이 입력되지 않은 항해 {n}개를 출발·도착 시각으로 채웠습니다.", ["n": n])
            Task { @MainActor in try? await Task.sleep(nanoseconds: 800_000_000); Say.tell(msg, kind: "good") }
        }
        return n > 0
    }
    // 옛 voyTrkSpanH — 항적 첫 점과 끝 점 사이 시간
    private static func trkSpanH(_ v: [String: Any]) -> Double {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let g = ISO8601DateFormatter()
        let ts = ((v["trk"] as? [Any]) ?? []).compactMap { p -> Double? in
            guard let s = (p as? [String: Any])?["t"] as? String, let d = f.date(from: s) ?? g.date(from: s) else { return nil }
            return d.timeIntervalSince1970 * 1000
        }
        guard ts.count >= 2, let a = ts.max(), let b = ts.min() else { return 0 }
        return (a - b) / 3_600_000
    }
    // ── 옛 cloudSeedAsked · seedAskMark · cloudSeedCheck (안드로이드 Store.seedCheck 와 같다)
    //   표는 올리기가 성공한 뒤에만 찍는다 (옛 2.5 — 확인을 누르기 전에 찍어서 올리기가 실패해도 다시 안 물었다)
    var seedForce = false                  // 옛 syncUp(pushFree) — 설정에서 손으로 누른 「클라우드에 올리기」 는 묻지 않고 다 올린다
    private var seedAll: String?           // 이번에 「올리기」 를 고른 배 — 올리기가 되면 표를 찍는다
    private var seedNo: [String: Int64] = [:]   // 「닫기」 를 고른 배 → 그때 시각. 옛 앱처럼 그 뒤에 고친 것이 생기면 올린다
    static func metaOk(_ id: String) -> Bool { Perm.can(Store.shared.boatDoc(id), "boat", "write") }
    static func seedDone(_ id: String) {
        let s = Store.shared
        if s.seedAll == id { s.seedAll = nil; UserDefaults.standard.set(id, forKey: "bt_seedask") }
    }
    // 돌려주는 값: 지금 올려도 되는가
    static func seedCheck(_ sy: Sync, _ id: String) async -> Bool {
        let s = Store.shared
        if s.seedForce { s.seedForce = false; await sy.markAll(id); return true }
        if s.locked { return true }      // 옛 — 보기 전용이면 묻지 않는다 (옛 cloudSeedCheck: unlocked)
        if let at = s.seedNo[id] {
            let n = (try? await LocalDb.shared.q.read { d in
                try Rec.filter(Column("boatId") == id && (Column("dirty") == true || Column("deleted") == true) && Column("updatedAt") > at).fetchCount(d) }) ?? 0
            return n > 0
        }
        if UserDefaults.standard.string(forKey: "bt_seedask") == id { return true }
        let n = await sy.seedCount(id)
        if n == 0 { return true }
        var m: String = I18n.t("클라우드에 이 배의 자료가 없습니다.") + "\n\n"
        m += I18n.tsub("이 기기의 기록 {n}건을 올릴까요?", ["n": n]) + "\n"
        m += I18n.t("올린 후에는 다시 묻지 않습니다. 메뉴 › 설정 › 클라우드에 올리기 에서 언제든 올릴 수 있습니다.")
        let ok = await Say.ask(m, ok: I18n.t("올리기@@클라우드"))
        if !ok { s.seedNo[id] = Int64(Date().timeIntervalSince1970 * 1000); return false }
        s.seedNo[id] = nil; await sy.markAll(id); s.seedAll = id
        return true
    }
    private var pushErrShown = false      // 옛 pushErrShown — 올리기 실패는 한 번만 크게 말한다
    private var permSkipShown = false     // 옛 permSkipShown — 권한 없어 못 올린 것도 한 번만
    private var boatErrShown = false      // 옛 saveBoatCloud 의 알림 — 켤 때마다 한 번만
    private func syncTell(_ out: SyncOut) {
        if out.boatFail && !boatErrShown {
            boatErrShown = true
            Say.tell(I18n.t("배 정보를 클라우드에 올리지 못했습니다.\n\n") + I18n.t("이 기기에는 저장되어 있으며, 인터넷에 연결되면 다시 올립니다.\n")
                     + I18n.t("다른 기기에서는 아직 안 보일 수 있습니다."), big: true)
        }
        if out.pushFail && !pushErrShown, let e = lastErr {
            pushErrShown = true
            let more = out.unsent > 0 ? "\n" + I18n.tsub("아직 올리지 못한 기록 {n}건은 다음에 인터넷에 연결되면 자동으로 올라갑니다.", ["n": out.unsent]) : ""
            let head = I18n.t("클라우드에 올리지 못했습니다.\n\n") + e
            Say.tell(head + I18n.t("\n\n같은 문제가 계속되면 고객센터로 문의해 주세요.\n") + I18n.t("기록은 이 기기에 그대로 저장되어 있습니다.") + more, big: true)
        }
        if !out.skipped.isEmpty && !out.pushFail && !permSkipShown {
            permSkipShown = true
            let what = out.skipped.map { I18n.t(Sync.COLL_NAME[$0] ?? $0) }.joined(separator: ", ")
            let a = I18n.tsub("{what}은(는) 이 배에서 작성 권한이 없어 업로드하지 못했습니다.", ["what": what])
            Say.tell(a + "\n\n" + I18n.t("입력하신 내용은 이 기기에 그대로 남아 있습니다.") + "\n" + I18n.t("선주가 등급을 올려 주면 그때 업로드됩니다."), big: true, kind: "bad")
        }
    }

    // ══ 옛 4.132 dropGuestBoats · 4.137 dropOtherBoats · stashBoat · unstashBoats — 뜻은 BoatDrop, 여기서는 GRDB 를 끼우고 뒤처리만
    private var authUid: String?      // 이번에 켠 뒤 본 계정 (옛 onAuth 가 한 번씩 부르던 자리)
    func signedOut(_ was: String?) { authUid = nil; dropGuestBoats(was) }
    private func dropBoatsDone(_ gone: [String]) {
        if gone.isEmpty { return }
        let rows = (try? db.q.read { d in try BoatRow.fetchAll(d) }) ?? []
        if let c = cur, gone.contains(c) {
            cur = rows.first?.id
            if let f = cur { UserDefaults.standard.set(f, forKey: "bt_curboat") } else { UserDefaults.standard.removeObject(forKey: "bt_curboat") }
        }
        // 다시 로그인하면 처음부터 받아오게 한다 (옛 clearSyncBase)
        try? db.q.write { d in try d.execute(sql: "DELETE FROM syncstate") }
    }
    @discardableResult func dropGuestBoats(_ uid: String?) -> Int { let g = BoatDrop.dropGuest(BoatDropLocal(db), uid); dropBoatsDone(g); return g.count }
    @discardableResult private func dropOtherBoats(_ uid: String) -> Int { let g = BoatDrop.dropOther(BoatDropLocal(db), uid); dropBoatsDone(g); return g.count }
    @discardableResult private func unstashBoats(_ uid: String) -> Int { BoatDrop.unstash(BoatDropLocal(db), uid) }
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

    nonisolated private static func refresh(db: LocalDb, me: String, cur: String?) async -> SyncOut {
        let cloud = Cloud()
        var out = SyncOut()
        // 옛 retryBoatDels — 전에 지우다 만 배부터 (클라우드에 주인 없는 배 문서가 남지 않게)
        await BoatDel.retry()
        do {
            // ① 내 배 목록 (옛 mergeCloudBoats — 구성원은 합친다, 연료 설정은 나중에 고친 쪽)
            //    목록을 못 받으면 「배 목록을 받지 못함 · 눌러서 확인」, 나머지는 계속한다
            // ★ let 으로 받는다 — var 를 db.q.write 안에서 쓰면 Swift 6 가 막는다 (dafe6ca 빌드 실패: captured var 'list')
            let list: [String]
            var listOk = true
            do { list = try await cloud.myBoats(uid: me).map { JSONText.str($0) } }
            catch { out.status = "배 목록을 받지 못함 · 눌러서 확인"; out.err = error; list = []; listOk = false }
            // ★ 웹 5.74 dropLeftBoats — 나를 내보낸 배는 이 기기에서도 내린다 (목록을 제대로 받았을 때만). 뒤처리(지금 배 바꾸기)는 끝나고 메인에서
            if listOk {
                let ids = Set(list.map { Val.str(JSONText.obj($0)["id"]) })
                out.dropped = await BoatDrop.dropLeft(BoatDropLocal(db), me, ids) { id in await cloud.boatLeft(uid: me, id: id) }
            }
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
                    // ★ 웹 5.74 — 그냥 합치면 내보낸 사람이 되살아난다. memMerge 가 나중에 바꾼 쪽을 따른다
                    o = MemAt.merge(o, cb)
                    var nr = old; nr.json = JSONText.str(o); try nr.save(d)
                }
            }
            // ② 폰에서 고친 배 올리기 (옛 __saveBoat — BOAT_FIELDS 만, merge)
            let dirty = try await db.q.read { d in try BoatRow.filter(Column("dirty") == true).fetchAll(d) }
            for b in dirty {
                let o = JSONText.obj(b.json)
                do {
                    let up = try await Store.upBoat(b.id, b.json)
                    try await db.q.write { d in var r = b; r.json = up; r.dirty = false; try r.save(d) }
                    await BoatIdx.put(o)      // 운영자 목록 한 줄 (옛 __saveBoat → __boatIndex.put) — 안 돼도 배 저장은 된 것이다
                } catch { out.status = "배 정보 올리지 못함 · 눌러서 확인"; out.err = error; out.boatFail = true }   // 옛 saveBoat — 기기에는 저장, 다음에 다시 올린다
            }
            // 옛 ensureBoatIndex — 켤 때 한 번, 내가 선주인 배
            let allB = try await db.q.read { d in try BoatRow.fetchAll(d) }.map { JSONText.obj($0.json) }
            await BoatIdx.ensure(allB)
            // ③ 지금 배 기록 받기 → 올리기
            let id = try await db.q.read { d in try cur ?? BoatRow.fetchOne(d)?.id }
            //    받기가 안 되면 아래 catch(옛 cloudErrText)로, 올리기가 안 되면 옛 pushNow 처럼 「동기화 실패 · 눌러서 확인」
            if let id {
                let sy = Sync(db: db, cloud: cloud)
                let seeded = try await sy.pull(id)
                await sy.gonePrune(id)   // 옛 gonePrune — 반 년 지난 완전삭제 표를 걷어낸다 (받은 뒤 · 올리기 전)
                await Store.runFormatFixers(id)   // 옛 runFormatFixers — 받아온 뒤 고치는 문 (고친 줄은 아래 push 가 올림)
                // ★ 옛 pushNow 의 meta: canPush('meta') — '배 정보' 쓰기 권한
                let metaOk = await Store.metaOk(id)
                // ★ 옛 cloudSeedCheck — 클라우드가 비었으면(meta/info 없음) 이 기기 것을 올릴지 먼저 묻는다
                var go = true
                if !seeded { go = await Store.seedCheck(sy, id) }
                if !seeded && !go { out.status = "클라우드 비어있음" }     // 옛 cloudPull — setSync('클라우드 비어있음')
                if go { do {
                    let skipped = try await sy.push(id, meta: metaOk)
                    if !seeded { await Store.seedDone(id) }
                    if out.err == nil, !skipped.isEmpty { out.status = "동기화됨 (권한 없는 것 제외)"; out.skipped = Array(skipped).sorted() }
                } catch {
                    out.status = "동기화 실패 · 눌러서 확인"; out.err = error; out.pushFail = true
                    let left = (try? await db.q.read { d in try Rec.filter(Column("boatId") == id && Column("dirty") == true).fetchCount(d) }) ?? 0
                    out.unsent = left
                } }
            }
            return out
        } catch { return SyncOut(ok: false, status: "", err: error) }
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
