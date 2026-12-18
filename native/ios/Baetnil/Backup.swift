import Foundation
import GRDB
import UIKit

// ★ 옛 앱 파일로 저장 · 파일에서 불러오기 그대로 (BT_DIR · BT_SPOTS · saveHere · backupData · restoreData). 안드로이드 Backup.kt 와 같다.
//   · 파일 모양은 옛 앱과 똑같다 — 옛 앱에서 저장한 파일을 새 앱이 읽고, 새 앱에서 저장한 파일을 옛 앱이 읽는다.
//   · 백업은 「어디에 둘까」를 묻지 않는다 (옛 4.128). 늘 같은 자리(문서/Baetnil/backup)에 말없이 넣는다.
//   · ★ 옛 5.19 — 아이폰은 「문서」 폴더가 사람 눈에 안 보인다. 파일 앱 공개(UIFileSharingEnabled · LSSupportsOpeningDocumentsInPlace)가
//     있어야 「파일 앱 › 나의 iPhone › 뱃일」 에 보인다 (project.yml). 폴더 이름 「뱃일」 은 앱 이름(CFBundleDisplayName) 그대로다.
@MainActor
enum Backup {
    static let DIR = "Baetnil"
    struct Res { let place: String; let why: String }
    struct Bad: Error { let m: String }

    private static func sid(_ v: Any?) -> String? { (v == nil || v is NSNull) ? nil : Val.str(v) }
    private static func arr(_ v: Any?) -> [[String: Any]]? { (v as? [Any])?.compactMap { $0 as? [String: Any] } }
    private static func now() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    // ── 옛 saveHere — 문서 자리에서부터 내려가 본다. 맨 끝(앱 내)은 앱 제 집이라 어디서든 써진다.
    static func saveHere(_ sub: String, _ name: String, _ text: String) -> Res {
        let fm = FileManager.default
        var last = ""
        if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
            do {
                let d = docs.appendingPathComponent(DIR).appendingPathComponent(sub)
                try fm.createDirectory(at: d, withIntermediateDirectories: true)
                try text.write(to: d.appendingPathComponent(name), atomically: true, encoding: .utf8)
                let pad = UIDevice.current.userInterfaceIdiom == .pad
                return Res(place: [I18n.t("파일 앱"), pad ? I18n.t("나의 iPad") : I18n.t("나의 iPhone"), "뱃일", DIR, sub].joined(separator: " › "), why: "")
            } catch { last = error.localizedDescription }
        }
        if let sup = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            do {
                let d = sup.appendingPathComponent(DIR).appendingPathComponent(sub)
                try fm.createDirectory(at: d, withIntermediateDirectories: true)
                try text.write(to: d.appendingPathComponent(name), atomically: true, encoding: .utf8)
                return Res(place: I18n.t("앱 내") + "/" + DIR + "/" + sub, why: "")
            } catch { last = error.localizedDescription }
        }
        return Res(place: "", why: String((last.isEmpty ? "no place" : last).prefix(140)))
    }

    // ── 옛 backupData — 지금 배의 기록을 파일 하나로. (배를 지우기 전에는 그 배를 넣어 부른다)
    static func build(_ boatId: String?) -> (String, String) {
        let st = Store.shared
        let b = boatId ?? st.cur
        let boats: [Any] = ((try? st.db.q.read { d in try BoatRow.fetchAll(d) }) ?? []).map { JSONText.obj($0.json) }
        var data: [String: Any] = ["app": "baetnil", "date": ISO8601DateFormatter.ms.string(from: Date()), "boat": NSNull(), "boats": boats]
        if let bid = b, let bo = st.boatDoc(bid) { data["boat"] = bo.o }
        for k in ["items", "trash", "maint", "repair", "voyage", "fuel", "runs", "contacts", "vdocs", "checkt", "mrtrash",
                  "lockers", "shapes", "posts", "reviews", "scheds", "dgimgs"] {
            data[k] = b.map { st.allRecs($0, k).map { $0.o } } ?? []
        }
        // ★ 5.6 — 날씨·물때 지점도 함께 담는다
        data["spots"] = Spots.shared.list()
        data["wxcur"] = NSNull()
        if let wc = Spots.shared.cur() { data["wxcur"] = wc }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd"
        // ★ 한글 파일 이름은 메일로 보내거나 다른 기기로 옮길 때 깨진다
        return ("baetnil-backup-" + f.string(from: Date()) + ".json", JSONText.str(data))
    }

    // ── 옛 restoreData — 읽기 (묻기 전)
    struct Plan { let data: [String: Any]; let valid: [[String: Any]]; let useLockers: [[String: Any]]?; let msg: String }

    static func read(_ text: String, curItems: Int, curLockers: [[String: Any]]) throws -> Plan {
        guard let root = try? JSONSerialization.jsonObject(with: Data(text.utf8)) else { throw Bad(m: I18n.t("지원되지 않는 파일 형식")) }
        let data = root as? [String: Any] ?? [:]
        var src: Any? = data["items"]
        if root is [Any] { src = root }
        guard let list = arr(src) else { throw Bad(m: I18n.t("지원되지 않는 파일 형식")) }
        // 칸을 먼저 되살린다. 칸 없이 물품만 넣으면 전부 갈 곳을 잃는다.
        let bk = arr(data["lockers"])
        let restored: [[String: Any]]? = (bk?.isEmpty == false) ? bk : (curLockers.isEmpty ? nil : curLockers)
        let valid = list.filter { !(sid($0["lockerId"]) ?? "").isEmpty && !(sid($0["name"]) ?? "").isEmpty }
        // 예전 백업에는 칸 정보가 없다. 옛 기본 71칸과 맞아떨어지면 그것을 쓴다.
        var use = restored
        if use == nil {
            let seed = Dg.lockerSeed()
            let ids = Set(seed.compactMap { sid($0["id"]) })
            if valid.contains(where: { ids.contains(sid($0["lockerId"]) ?? "") }) { use = seed }
        }
        let lids = use.map { Set($0.compactMap { sid($0["id"]) }) }
        let stray = lids.map { l in valid.filter { !l.contains(sid($0["lockerId"]) ?? "") }.count } ?? valid.count
        var msg = I18n.tsub("파일에서 {n}개 물품을 불러옵니다. 현재 목록({cur}개)은 교체됩니다.", ["n": valid.count, "cur": curItems])
        if let u = use { msg += "\n" + I18n.tsub("수납칸 {n}개도 함께 복원합니다.", ["n": u.count]) }
        if let sh = arr(data["shapes"]), !sh.isEmpty { msg += "\n" + I18n.tsub("도면에 그린 도형 {n}개도 함께 복원합니다.", ["n": sh.count]) }
        if stray > 0 { msg += "\n\n" + I18n.tsub("이 중 {n}개는 해당하는 수납칸이 없습니다. 삭제하지 않고 그대로 두니, 도면을 만든 뒤 옮겨 주세요.", ["n": stray]) }
        msg += "\n" + I18n.t("계속할까요?")
        return Plan(data: data, valid: valid, useLockers: use, msg: msg)
    }

    // 한 칸을 통째로 갈아 끼운다 — 없어진 줄은 지운 것으로(서버에서도 지운다), 들어온 줄은 고친 것으로(서버로 올린다)
    private static func replace(_ boat: String, _ coll: String, _ list: [[String: Any]]) {
        let ms = now()
        var ids0 = Set<String>()
        var rows0: [Rec] = []
        for o in list {
            guard let id = sid(o["id"]) else { continue }
            ids0.insert(id)
            rows0.append(Rec(boatId: boat, coll: coll, id: id, json: JSONText.str(o.merging(["_m": ms]) { _, x in x }), updatedAt: ms, dirty: true, deleted: false))
        }
        let ids = ids0, rows = rows0
        try? Store.shared.db.q.write { d in
            for var r in try Rec.filter(Column("boatId") == boat && Column("coll") == coll).fetchAll(d) where !ids.contains(r.id) && !r.deleted {
                r.deleted = true; r.dirty = true; r.updatedAt = ms; try r.save(d)
            }
            for r in rows { try r.save(d) }
        }
    }

    /// 옛 restoreData — 물어본 뒤 갈아 끼운다. 끝난 뒤 알릴 글을 돌려준다.
    static func apply(_ p: Plan) -> String {
        let st = Store.shared
        guard let b = st.cur else { return "" }
        let d = p.data
        if let l = p.useLockers { replace(b, "lockers", l) }
        // 사용자가 그린 도형 · 게시판. 비어 있으면 지금 것을 건드리지 않는다 — 빈 배열로 덮어쓰면 사라진다.
        if let x = arr(d["shapes"]), !x.isEmpty { replace(b, "shapes", x) }
        if let x = arr(d["posts"]), !x.isEmpty { replace(b, "posts", x) }
        // 도면 이미지: 백업에 있으면 그것을, 없으면 비운다 (칸이 기본 71칸이면 기본 도면이 저절로 나온다 — 옛 seedDgIfNeeded)
        replace(b, "dgimgs", arr(d["dgimgs"]) ?? [])
        let ids = Set(p.valid.compactMap { sid($0["id"]) })
        let items: [[String: Any]] = p.valid.map { OldData.migrateItem($0) }.map { i in
            var o = i
            if sid(i["id"]) == nil { o["id"] = Store.newId() }
            if let pid = sid(i["parentId"]), ids.contains(pid) { o["parentId"] = i["parentId"] } else { o["parentId"] = NSNull() }
            return o
        }
        replace(b, "items", items)
        if let x = arr(d["trash"]) { replace(b, "trash", x.map { OldData.migrateItem($0) }) }
        if let x = arr(d["maint"]), !x.isEmpty { replace(b, "maint", x) }
        for k in ["repair", "voyage", "fuel"] { if let x = arr(d[k]) { replace(b, k, x) } }
        // 빈 runs 가 기존 엔진 기록을 지우지 않도록 (First45 백업은 runs 를 빈 배열로 내보내는 경우가 있다)
        if let x = arr(d["runs"]), !x.isEmpty { replace(b, "runs", x) }
        for k in ["contacts", "vdocs"] { if let x = arr(d[k]) { replace(b, k, x) } }
        if let x = arr(d["checkt"]), !x.isEmpty { replace(b, "checkt", x) }
        for k in ["mrtrash", "reviews", "scheds"] { if let x = arr(d[k]) { replace(b, k, x) } }
        // ★ 5.6 — 날씨·물때 지점. 빈 배열로 덮어쓰지 않는다 — 옛 백업에는 이 칸이 아예 없다.
        if let x = arr(d["spots"]), !x.isEmpty { Spots.shared.restore(x, d["wxcur"] as? [String: Any]) }
        st.kick(); Pub.refresh()
        st.objectWillChange.send()
        // 옛 strayItems — 칸을 잃었거나 부모 상자가 없어진 물품
        let lids = Set(st.allRecs(b, "lockers").compactMap { sid($0.o["id"]) })
        let itemsNow = st.allRecs(b, "items")
        let live = itemsNow.filter { ($0.o["gone"] as? Bool) != true }
        let alive = Set(live.compactMap { sid($0.o["id"]) })
        let left = live.filter { i in
            let l = sid(i.o["lockerId"]) ?? ""
            if l.isEmpty || !lids.contains(l) { return true }
            if let pid = sid(i.o["parentId"]), !alive.contains(pid) { return true }
            return false
        }.count
        let trashN = st.allRecs(b, "trash").count
        return I18n.tsub("복원 완료: {n}개 물품", ["n": itemsNow.count])
            + (trashN > 0 ? I18n.tsub(" (휴지통 {n}개)", ["n": trashN]) : "")
            + (left > 0 ? "\n\n" + I18n.tsub("수납칸이 지정되지 않은 물품이 {n}개 있습니다. 목록에는 표시되며, 도면을 만든 후 옮길 수 있습니다.", ["n": left]) : "")
    }
}

// ── 화면 쪽

// 옛 saveHereTell
@MainActor func tellSaved(_ r: Backup.Res, _ name: String) {
    if !r.why.isEmpty { Say.tell(I18n.t("파일로 저장하지 못했습니다.") + "\n\n" + r.why, kind: "bad"); return }
    if !r.place.isEmpty { Say.tell(I18n.tsub("{p}에 저장했습니다.", ["p": r.place + (r.place.contains(" › ") ? " › " : "/") + name]), kind: "good") }
    else { Say.tell(I18n.t("파일로 저장했습니다."), kind: "good") }
}

// 옛 backupData — boatId 를 주면 그 배를 (배 지우기 전)
@MainActor func backupData(_ boatId: String? = nil) {
    let (name, text) = Backup.build(boatId)
    tellSaved(Backup.saveHere("backup", name, text), name)
}

// 옛 restoreData — 고른 파일을 읽고 「현재 목록 N개는 교체됩니다」 를 물은 뒤 갈아 끼운다
@MainActor func restoreFrom(_ u: URL) async {
    let open = u.startAccessingSecurityScopedResource()
    let text = try? String(contentsOf: u, encoding: .utf8)
    if open { u.stopAccessingSecurityScopedResource() }
    guard let text else { Say.tell(I18n.t("파일을 읽지 못했습니다. "), kind: "bad"); return }
    do {
        let st = Store.shared
        let b = st.cur
        let p = try Backup.read(text, curItems: b.map { st.allRecs($0, "items").count } ?? 0,
                                curLockers: b.map { st.allRecs($0, "lockers").map { $0.o } } ?? [])
        if !(await Say.ask(p.msg, ok: I18n.t("복원하기"))) { return }
        let done = Backup.apply(p)
        if !done.isEmpty { Say.tell(done, big: true) }
    } catch let e as Backup.Bad {
        Say.tell(I18n.t("파일을 읽지 못했습니다. ") + e.m, kind: "bad")
    } catch {
        Say.tell(I18n.t("파일을 읽지 못했습니다. ") + error.localizedDescription, kind: "bad")
    }
}
