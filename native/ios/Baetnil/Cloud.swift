import Foundation
import FirebaseFirestore

// ★ 서버(파이어스토어)와 주고받기 — 옛 앱(index.html cloud api, 5.44)·안드로이드(Cloud.kt)와 같은 방식·같은 자료 모양.
//   받기: 칸마다 지난번 자국(_u) 뒤에 바뀐 것만 + 서버 개수. 처음이면 통째로. 권한 없는 칸은 그 칸만 건너뛴다.
//   올리기: 내용 그대로 + _u(올린 시각). 칸마다 따로, 200개씩.
final class Cloud: @unchecked Sendable {
    static let colls = ["items","trash","maint","repair","voyage","fuel","runs","contacts",
                        "vdocs","checkt","mrtrash","lockers","shapes","posts","dgimgs","reviews","scheds"]

    struct Pulled { var mode: String; var rows: [(String, [String: Any])]?; var n: Int64; var u: String }

    private let db: Firestore
    init(db: Firestore = Firestore.firestore()) { self.db = db }

    private func rowOf(_ m: [String: Any]) -> ([String: Any], String) {
        var o = m
        let u = (o.removeValue(forKey: "_u") as? String) ?? ""
        if let z = o["trkz"] as? String, let pts = Track.decode(z) { o["trk"] = Track.toJson(pts); o.removeValue(forKey: "trkz") }
        return (o, u)
    }

    func myBoats(uid: String) async throws -> [[String: Any]] {
        let snap = try await db.collection("boats").whereField(FieldPath(["members", uid]), isGreaterThan: "").getDocuments()
        return snap.documents.map { d in var o = d.data(); o["id"] = d.documentID; return o }
    }

    // ★ 웹 5.74 __boatLeft — 서버 명단에 정말 내가 없는가 (내보내진 배 가리기 — dropLeftBoats)
    //   배 문서를 바로 읽어 보고 거절당했는지로 가리면 안 된다 — 「손님」 등급은 회원이어도 그 읽기가 거절된다.
    //   「내가 회원인 배」 를 서버에 물어, 이 기기에 담아 둔 답(fromCache)이 아니라 서버의 답일 때만 믿는다. 못 물으면 false
    func boatLeft(uid: String, id: String) async -> Bool {
        guard let snap = try? await db.collection("boats").whereField(FieldPath(["members", uid]), isGreaterThan: "").getDocuments(source: .server) else { return false }
        if snap.metadata.isFromCache { return false }
        return !snap.documents.contains { $0.documentID == id }
    }

    private func full(_ boatId: String, _ coll: String) async throws -> Pulled {
        let snap = try await db.collection("boats").document(boatId).collection(coll).getDocuments()
        var u = ""
        let rows = snap.documents.map { d -> (String, [String: Any]) in let (o, du) = rowOf(d.data()); if du > u { u = du }; return (d.documentID, o) }
        return Pulled(mode: "full", rows: rows, n: Int64(snap.count), u: u)
    }

    private func diff(_ boatId: String, _ coll: String, _ base: SyncState) async throws -> Pulled {
        let c = db.collection("boats").document(boatId).collection(coll)
        guard let cnt = try? await c.count.getAggregation(source: .server) else { return try await full(boatId, coll) }
        let snap = try await c.whereField("_u", isGreaterThan: base.u).getDocuments()
        var u = base.u
        let rows = snap.documents.map { d -> (String, [String: Any]) in let (o, du) = rowOf(d.data()); if du > u { u = du }; return (d.documentID, o) }
        return Pulled(mode: "diff", rows: rows, n: cnt.count.int64Value, u: u)
    }

    func pull(_ boatId: String, base: [String: SyncState]) async throws -> [String: Pulled] {
        var out: [String: Pulled] = [:]
        for coll in Cloud.colls {
            do {
                if let b = base[coll] { out[coll] = try await diff(boatId, coll, b) }
                else { out[coll] = try await full(boatId, coll) }
            }
            catch let e as NSError where e.domain == FirestoreErrorDomain && e.code == FirestoreErrorCode.permissionDenied.rawValue {
                out[coll] = Pulled(mode: "skip", rows: nil, n: 0, u: "")
            }
        }
        return out
    }

    func pullColl(_ boatId: String, _ coll: String) async throws -> Pulled { try await full(boatId, coll) }

    // ★ 옛 cloud.pull 의 seeded — 이 배의 meta/info 문서가 있으면 「클라우드에 이 배의 자료가 있다」 (옛 meta.exists())
    func seeded(_ boatId: String) async throws -> Bool {
        do { return try await db.collection("boats").document(boatId).collection("meta").document("info").getDocument().exists }
        // 읽을 권한이 없으면 모른다 — 「없다」 로 치지 않는다 (모르는 것을 비었다고 하면 사람이 덮어쓴다)
        catch let e as NSError where e.domain == FirestoreErrorDomain && e.code == FirestoreErrorCode.permissionDenied.rawValue { return true }
    }
    // ★ 옛 cloud.push 의 meta — '배 정보' 쓰기 권한이 있을 때만 (크루원에게는 없다). 개수 네 가지와 올린 시각
    func pushMeta(_ boatId: String, _ ic: Int, _ tc: Int, _ mc: Int, _ rc: Int) async throws {
        let body: [String: Any] = ["updatedAt": ISO8601DateFormatter.ms.string(from: Date()), "itemCount": ic, "trashCount": tc,
                                   "maintCount": mc, "repairCount": rc]
        try await db.collection("boats").document(boatId).collection("meta").document("info").setData(body)
    }

    func push(_ boatId: String, sets: [String: [String: [String: Any]]], dels: [String: [String]]) async -> (Set<String>, [String: String]) {
        let stamp = Track.iso(Int64((Date().timeIntervalSince1970 * 1000).rounded(.down)))
        var ok = Set<String>(); var failed: [String: String] = [:]
        for coll in Set(sets.keys).union(dels.keys) {
            var ops: [(String, String, [String: Any]?)] = []
            sets[coll]?.forEach { ops.append(("set", $0.key, $0.value)) }
            dels[coll]?.forEach { ops.append(("del", $0, nil)) }
            do {
                var off = 0
                while off < ops.count {
                    let b = db.batch()
                    for (op, id, body) in ops[off..<min(off + 200, ops.count)] {
                        let r = db.collection("boats").document(boatId).collection(coll).document(id)
                        if op == "set" {
                            // ★ 5.40 — 항해 문서는 1MiB 안에 맞춘다 (옛 앱 voyCloudBody). 넘으면 같이 실린 항해까지 통째로 못 올라간다.
                            var m = coll == "voyage" ? Track.cloudBody(body ?? [:], ["boats", boatId, "voyage", id], stamp) : (body ?? [:])
                            m["_u"] = stamp; b.setData(m, forDocument: r)
                        } else { b.deleteDocument(r) }
                    }
                    try await b.commit()
                    off += 200
                }
                ok.insert(coll)
            } catch {
                // 권한 없는 칸은 따로 센다 (옛 앱 skipped — 「동기화됨 (권한 없는 것 제외)」)
                let e = error as NSError
                failed[coll] = (e.domain == FirestoreErrorDomain && e.code == FirestoreErrorCode.permissionDenied.rawValue ? "permission-denied — " : "") + error.localizedDescription
            }
        }
        return (ok, failed)
    }
}
