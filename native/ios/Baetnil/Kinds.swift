import Foundation
import SwiftUI

// ★ 기록 갈래마다의 칸 — 안드로이드 Kinds.kt 와 같다. 옛 앱 기록 창의 칸 이름·차례·고를 것·빈 화면 글, 새 기록의 처음 모양 그대로.
@MainActor
enum Kinds {
    static let SYS: [(String, String)] = [("", "선택 안 함")] + ["선체·의장","추진","조타","연료","전기","항해장비","돛·삭구","갑판장비","계류·묘박","배관·위생","주거설비","안전장비"].map { ($0, $0) }
    static let PUB: [(String, String)] = [("com", "공개"), ("boat", "일부 공개"), ("none", "비공개")]
    // 옛 앱 pubLvSet — pubLv 를 바꾸면 pub 도 같이
    static let pubSet: (J, String, Any) -> J = { o, k, v in k == "pubLv" ? o.with(["pubLv": v, "pub": (v as? String) != "none"]) : o.with([k: v]) }
    nonisolated private static func t(_ s: String) -> String { I18n.t(s) }
    nonisolated private static func nz(_ s: String?) -> String? { (s ?? "").isEmpty ? nil : s }

    // 옛 앱 renderMLog — 제목이 없으면 정기점검 · 수리 · 장비 이름 · 둘째 줄은 날짜 · {n}단계 · 걸린 시간 · 비용 · 사진
    nonisolated static func mlogName(_ o: J) -> String { Gear.mlogTitle(Gear.snap, o) }
    nonisolated static func mlogSub(_ o: J) -> String { Gear.mlogSub(Gear.snap, o) }
    nonisolated static func mlogBadge(_ o: J, _ vr: Logic.VR) -> (String, String)? {
        let h = Gear.hardText(Int(o.n("hard") ?? 0))
        return h.isEmpty ? nil : (h, "none")
    }
    // ★ 옛 앱 howBlock — 비용 옆에 그 사람 나라의 화폐 단위 (적은 기록은 적을 때의 단위)
    nonisolated static func mlogFields(_ o: J) -> [F]? {
        let cur = Gear.hasCur(o) ? Gear.curOf(o) : Gear.curNow()
        let hard: [(String, String)] = [("0", "선택 안 함")] + (1...5).map { (String($0), Gear.hardText($0)) }
        return [F(key: "date", label: "날짜", type: .date),
                F(key: "title", label: "정비 내용", ph: "해수펌프 임펠러 교체"),
                F(key: "hard", label: "난이도", type: .select, opts: hard, int: true),
                F(key: "work", label: "소요 시간", type: .dur),
                F(key: "cost", label: "비용", unit: cur),
                F(key: "used", label: "부품·공구", ph: "임펠러 A-3 · 육각렌치 6mm"),
                F(key: "note", label: "메모", type: .multi)]
    }
    // 옛 앱 mrField — 돈을 처음 적을 때 그 사람 나라의 화폐 단위를 함께 담는다
    nonisolated static func mlogSet(_ o: J, _ k: String, _ v: Any) -> J {
        let blank = Val.str(v).trimmingCharacters(in: .whitespaces).isEmpty
        if k == "cost" && !Gear.hasCur(o) && !blank { return o.with([k: v, "cur": Gear.curNow()]) }
        return o.with([k: v])
    }
    // 옛 앱 mlogBody — 정비 내용 밑에 정기점검 · 수리 · 장비 줄과 「정비 절차」 머리, 부품·공구 밑에 단계들
    static func mlogAfter(_ f: F, _ o: J, _ edit: Bool, _ set: @escaping (J) -> Void) -> AnyView {
        // 옛 앱 — 정비 내용 밑에 공개 줄(howPubRow, 단계를 적었을 때만), 그 밑에 정기점검 · 수리 · 장비 줄
        if f.key == "title" { return AnyView(VStack(alignment: .leading, spacing: 8) { PubUi.howRow(o, edit, set); MlogLinks(o: o, edit: edit, set: set) }) }
        if f.key == "used" { return AnyView(HowBlock(o: o, edit: edit, set: set)) }
        return AnyView(EmptyView())
    }
    static let mlog = Kind(kind: "mlog", coll: "maint", title: "정비수첩", match: { $0.s("typ") == "log" },
        name: mlogName, sub: mlogSub,
        fields: [F(key: "date", label: "날짜", type: .date),
                 F(key: "title", label: "정비 내용", ph: "해수펌프 임펠러 교체"),
                 F(key: "hard", label: "난이도", type: .select, opts: [("0","선택 안 함"),("1","★☆☆☆☆"),("2","★★☆☆☆"),("3","★★★☆☆"),("4","★★★★☆"),("5","★★★★★")], int: true),
                 F(key: "work", label: "소요 시간", type: .dur),
                 F(key: "cost", label: "비용"),
                 F(key: "used", label: "부품·공구", ph: "임펠러 A-3 · 육각렌치 6mm"),
                 F(key: "note", label: "메모", type: .multi)],
        fresh: { J(o: ["id": Store.newId(), "typ": "log", "date": today(), "title": "", "gearId": "", "maintId": "", "repairId": "",
                       "how": [Any](), "hard": 0, "work": "", "cost": "", "used": "", "note": "", "photos": [Any](), "pub": false]) },
        order: { $0.sorted { ($0.s("date") ?? "") > ($1.s("date") ?? "") } },
        emptyTitle: "정비수첩", emptyLines: ["<b>작업 한 번에 한 건</b>입니다. 오늘 무엇을 어떻게 했는지 사진과 함께 기록합니다.",
            "다음에 같은 일을 할 때 그대로 보고 따라 하면 됩니다.", "정기점검·수리 화면의 「+ 정비수첩」을 누르면 그 항목과 연결된 채로 시작합니다."],
        addLabel: "+ 정비수첩",
        onSet: mlogSet,
        fieldsOf: mlogFields,
        after: mlogAfter,
        badge: mlogBadge,
        chip: { o, _ in Gear.mlogChips(Gear.snap, o) })   // 옛 renderMLog — .rvst 난이도 뒤 .chip 장비 · .chip 공개

    static let STATUS: [(String, String)] = [("open","고장"),("progress","진행중"),("done","완료")]
    // 옛 앱 openMR('repair') — 완료 날짜는 완료일 때만
    nonisolated static func repairFields(_ o: J) -> [F]? {
        var l = [F(key: "title", label: "내용", ph: "고장·수리 내용"),
                 F(key: "status", label: "상태", type: .select, opts: [("open","고장"),("progress","진행중"),("done","완료")], help: "status"),
                 F(key: "created", label: "발견", type: .date)]
        if o.s("status") == "done" { l.append(F(key: "doneDate", label: "완료", type: .date)) }
        l.append(F(key: "grp", label: "계통", type: .grp, opts: [("", "선택 안 함")]))
        l.append(F(key: "note", label: "메모", type: .multi))
        return l
    }
    // 옛 앱 — 계통 밑에 장비 줄 · 「이 수리의 정비수첩」 · 「+ 정비수첩에 수리 방법 기록」
    static func repairAfter(_ f: F, _ o: J, _ edit: Bool, _ set: @escaping (J) -> Void) -> AnyView {
        guard f.key == "grp" else { return AnyView(EmptyView()) }
        return AnyView(VStack(alignment: .leading, spacing: 10) {
            GearPickRow(o: o, edit: edit, set: set)
            MlogList(o: o, edit: edit, repair: true)
        })
    }
    static let repair = Kind(kind: "repair", coll: "repair", title: "수리목록",
        // 옛 renderRepairList 한 줄 — 제목(없으면 「(제목 없음)」) · 계통 칩 · 오른쪽 상태(고장 빨강 · 진행중 노랑 · 완료 초록)
        //   둘째 줄 — 발견 {date} · 완료 {date} · 핀 · 사진 n · 메모 앞 30자
        name: { nz($0.s("title")) ?? t("(제목 없음)") },
        sub: { o in
            let n = o.arr("photos").count
            return [I18n.tsub("발견 {date}", ["date": nz(o.s("created")) ?? "—"]),
                    nz(o.s("doneDate")).map { I18n.tsub("완료 {date}", ["date": $0]) },
                    o.o["pin"] is [String: Any] ? t("핀") : nil,
                    n > 0 ? I18n.tsub("사진 {n}", ["n": n]) : nil,
                    nz(o.s("note")).map { String($0.prefix(30)) }].compactMap { $0 }.joined(separator: " · ") },
        fields: [F(key: "title", label: "내용", ph: "고장·수리 내용"),
                 F(key: "status", label: "상태", type: .select, opts: STATUS, help: "status"),
                 F(key: "created", label: "발견", type: .date),
                 F(key: "doneDate", label: "완료", type: .date),
                 F(key: "grp", label: "계통", type: .grp, opts: [("", "선택 안 함")]),
                 F(key: "note", label: "메모", type: .multi)],
        fresh: { J(o: ["id": Store.newId(), "grp": "", "title": "", "status": "open", "note": "", "photos": [Any](), "pin": NSNull(), "created": today(), "doneDate": ""]) },
        order: { $0.sorted { a, b in let x = a.s("status") == "done", y = b.s("status") == "done"; return x != y ? !x : (a.s("created") ?? "") > (b.s("created") ?? "") } },
        // 옛 renderRepairList 빈 화면 — 「고장이나 손상을 …」 줄 밑에 굵은 「고장 → 진행 중 → 완료」 + 「순으로 …」
        emptyTitle: "수리목록", emptyLines: ["고장이나 손상을 발견했을 때 기록하는 곳입니다.", boldJoin("고장 → 진행 중 → 완료", "순으로 상태를 바꿔 가며 관리합니다."),
            "사진과 도면 위치를 함께 남겨 두면 나중에 같은 문제가 생겼을 때 참고가 됩니다."],
        addLabel: "+ 고장",
        // 옛 앱 mrStatus — 완료로 바꾸면 완료일을 오늘로, 아니면 비운다
        onSet: { o, k, v in k == "status" ? o.with(["status": v, "doneDate": (v as? String) == "done" ? today() : ""]) : o.with([k: v]) },
        fieldsOf: repairFields,
        after: repairAfter,
        badge: { o, _ in o.s("status") == "progress" ? (t("진행중"), "soon") : o.s("status") == "done" ? (t("완료"), "ok") : (t("고장"), "late") },
        chip: { o, _ in nz(o.s("grp")).map { [(t($0), "nchip")] } ?? [] })

    static let fuel = Kind(kind: "fuel", coll: "fuel", title: "연료 기록",
        name: { o in (o.s("kind") == "level" ? t("{d} 잔량 확인") : t("{d} 주유")).replacingOccurrences(of: "{d}", with: o.s("date") ?? "") },
        sub: { o in [o.s("time"), nz(o.s("liters")).map { $0 + " L" }, nz(o.s("cost")), o.b("full") ? t("만탱크") : nil].compactMap { $0 }.joined(separator: " · ") },
        fields: [F(key: "date", label: "날짜", type: .date),
                 F(key: "time", label: "시각", type: .time, hint: "주유한 시각입니다. 다르면 수정해 주세요"),
                 F(key: "liters", label: "주유량", type: .num, unit: "L"),
                 F(key: "full", label: "만탱크", type: .check, hint: "가득 주유했다면 켜 주세요. 연료 잔량 추정의 기준이 됩니다"),
                 F(key: "cost", label: "금액", type: .num),
                 F(key: "note", label: "메모", type: .multi)],
        fresh: { J(o: ["id": Store.newId(), "date": today(), "time": nowHM(), "liters": "", "cost": "", "full": false, "note": ""]) },
        order: { $0.sorted { (($0.s("date") ?? "") + ($0.s("time") ?? "")) > (($1.s("date") ?? "") + ($1.s("time") ?? "")) } },
        emptyLines: ["기록이 없습니다. 주유와 엔진 가동을 기록하면 소비량과 잔량이 계산됩니다."],
        addLabel: "+ 주유",
        // 옛 앱 fuelLevelField · fuelLevelGauge — 리터를 적으면 눈금을 지우고, 눈금을 누르면 리터를 채운다
        onSet: { o, k, v in
            let tank = Fuel.tankNow
            if o.s("kind") == "level" && k == "level" {
                let raw = Val.str(v).trimmingCharacters(in: .whitespaces)
                if raw.isEmpty { return o.with(["level": "", "gauge": ""]) }
                guard let n = Double(raw), n >= 0 else { Task { @MainActor in Say.tell(t("0 이상의 값을 입력해 주세요."), kind: "bad") }; return o }
                return o.with(["level": tank > 0 && n > tank ? tank : n, "gauge": ""])
            }
            if o.s("kind") == "level" && k == "gauge" {
                let g = Val.str(v)
                guard let fr = Fuel.GAUGE.first(where: { $0.0 == g })?.1, tank > 0 else { return o }
                return o.with(["gauge": g, "level": Int64(Logic.jsRound(tank * fr))])
            }
            // 옛 앱 mrField — 돈을 처음 적을 때 그 사람 나라의 화폐 단위를 함께 담는다
            if k == "cost" && !Gear.hasCur(o) && !Val.str(v).trimmingCharacters(in: .whitespaces).isEmpty { return o.with([k: v, "cur": Gear.curNow()]) }
            return o.with([k: v])
        },
        // ★ 옛 앱 5.24 — 잔량 확인 창: 날짜 · 시각 · 남은 양 · 연료 게이지(탱크 용량을 알 때)
        fieldsOf: { o in
            guard o.s("kind") == "level" else {
                // 옛 주유 창 — 금액 칸 뒤에 화폐 단위(curNow · 적은 기록은 적을 때의 단위)
                let cur = Gear.hasCur(o) ? Gear.curOf(o) : Gear.curNow()
                return [F(key: "date", label: "날짜", type: .date),
                        F(key: "time", label: "시각", type: .time, hint: "주유한 시각입니다. 다르면 수정해 주세요"),
                        F(key: "liters", label: "주유량", type: .num, unit: "L"),
                        F(key: "full", label: "만탱크", type: .check, hint: "가득 주유했다면 켜 주세요. 연료 잔량 추정의 기준이 됩니다"),
                        F(key: "cost", label: "금액", type: .num, unit: cur),
                        F(key: "note", label: "메모", type: .multi)]
            }
            var l = [F(key: "date", label: "날짜", type: .date),
                     F(key: "time", label: "시각", type: .time, hint: "확인한 시각입니다. 다르면 수정해 주세요"),
                     F(key: "level", label: "남은 양", type: .num, unit: "L")]
            if Fuel.tankNow > 0 || nz(o.s("gauge")) != nil {
                l.append(F(key: "gauge", label: "연료 게이지", type: .select, opts: [("", "—")] + Fuel.GAUGE.map { ($0.0, Fuel.gaugeShow($0.0)) }))
            }
            l.append(F(key: "note", label: "메모", type: .multi))
            return l
        })

    // 옛 앱 runSync — 끈 시각이 있으면 가동시간을 셈해 넣는다 (돌고 있으면 그대로)
    nonisolated static func runSync(_ o: J) -> J {
        if Logic.runOn(o) { return o }
        guard let m = Logic.runMins(o) else { return o }
        return o.with(["hours": (m / 60 * 100).rounded() / 100])
    }
    nonisolated private static func nextDay(_ d: String?) -> String? {
        guard let x = Logic.day(d ?? ""), let n = Calendar.current.date(byAdding: .day, value: 1, to: x) else { return nil }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: n)
    }
    // 옛 앱 runTimeSet · runEndAt — 시각 칸을 고치면 다시 셈한다. 돌고 있을 때 정지 시각을 넣으면 그 시각으로 끝낸다
    nonisolated static func runSet(_ o: J, _ k: String, _ v: Any) -> J {
        let sv = Val.str(v)
        if k == "endTime" && Logic.runOn(o) {
            // 칸에 한 자씩 들어온다 — 「HH:MM」 이 다 들어왔을 때만 끝낸다
            if !Logic.isHM(sv.trimmingCharacters(in: .whitespaces)) { return o.with([k: v]) }
            let end = Logic.hm(sv)
            let a = Logic.runAt(o.s("date"), o.s("time")), b = Logic.runAt(o.s("date"), end)
            let d0 = nz(o.s("date")) ?? today()
            let ed = (a != nil && b != nil && b! < a!) ? (nextDay(o.s("date")) ?? d0) : d0
            let x = runSync(o.with(["on": false, "endTime": end, "endDate": ed]))
            if let m = Logic.runMins(x) {
                let msg = I18n.tsub("엔진을 껐습니다. 가동 시간 {v}", ["v": Logic.durText(m / 60)])
                Task { @MainActor in Say.tell(msg, kind: "good") }
            }
            return x
        }
        if k == "endDate" { let d = o.s("date") ?? ""; if sv.isEmpty || (!d.isEmpty && sv < d) { return o } }
        if !["date", "time", "endTime", "endDate"].contains(k) { return o.with([k: v]) }
        var x = o.with([k: v])
        let ed = x.s("endDate") ?? ""
        if k == "date" && !ed.isEmpty && !sv.isEmpty && ed < sv { x = x.with(["endDate": sv]) }
        return runSync(x)
    }
    // 옛 앱 runResume — 잘못 껐을 때 다시 켜기 (식이 길면 컴파일러가 못 풀어서 따로 뺐다)
    static func runActs(_ o: J) -> [(String, @MainActor (J) -> J)] {
        let on = Logic.runOn(o)
        let ended = nz(o.s("endTime")) != nil
        let hrs = nz(o.s("hours")) != nil
        if on || ended || hrs { return [] }
        let resume: @MainActor (J) -> J = { x in x.with(["on": true, "endDate": "", "endTime": "", "hours": ""]) }
        return [("아직 가동 중입니다", resume)]
    }
    nonisolated static func runSub(_ o: J) -> String {
        let a: String = (o.s("time") ?? "") + "–" + (o.s("endTime") ?? "")
        var l: [String] = [a]
        if let h = Logic.pf(o, "hours") { l.append(Logic.durText(h)) }
        if let p = o.s("purpose") { l.append(t(p)) }
        return l.joined(separator: " · ")
    }
    // ★ 옛 앱 openMR('run') — 돌고 있으면 날짜 · 시동 · 정지 · 목적, 껐으면 날짜 · 가동시간 · 시동 · 정지 · 종료일 · 목적
    nonisolated static func runFields(_ o: J) -> [F]? {
        if Logic.runOn(o) { return nil }
        var l: [F] = [F(key: "date", label: "날짜", type: .date),
                      F(key: "hours", label: "가동시간", type: .dur),
                      F(key: "time", label: "시동 시각", type: .time),
                      F(key: "endTime", label: "정지 시각", type: .time, hint: "입력하면 가동 시간이 자동으로 계산됩니다")]
        if nz(o.s("endTime")) != nil { l.append(F(key: "endDate", label: "종료일", type: .date)) }
        l.append(F(key: "purpose", label: "목적", type: .select, opts: RUN_P))
        l.append(F(key: "note", label: "메모", type: .multi))
        return l
    }
    static func runTop(_ o: J, _ set: @escaping (J) -> Void) -> AnyView { AnyView(RunOnBox(o: o, set: set)) }
    nonisolated static let RUN_P: [(String, String)] = ["항해","충전","시운전","배 이동","기타"].map { ($0, $0) }
    nonisolated static let RUN_MAXH = 72
    static let run = Kind(kind: "run", coll: "runs", title: "엔진 가동",
        name: { o in t("{d} 엔진가동").replacingOccurrences(of: "{d}", with: o.s("date") ?? "") },
        sub: runSub,
        fields: [F(key: "date", label: "날짜", type: .date),
                 F(key: "time", label: "시동 시각", type: .time),
                 F(key: "endTime", label: "정지 시각", type: .time, hint: "입력하면 가동 시간이 자동으로 계산됩니다"),
                 F(key: "purpose", label: "목적", type: .select, opts: RUN_P),
                 F(key: "note", label: "메모", type: .multi)],
        fresh: { J(o: ["id": Store.newId(), "date": today(), "time": nowHM(), "endDate": "", "endTime": "", "on": true, "hours": "", "purpose": "충전", "note": ""]) },
        order: { $0.sorted { (($0.s("date") ?? "") + ($0.s("time") ?? "")) > (($1.s("date") ?? "") + ($1.s("time") ?? "")) } },
        addLabel: "+ 엔진가동",
        onSet: { o, k, v in runSet(o, k, v) },
        acts: runActs,
        // ★ 옛 앱 openMR('run') — 돌고 있으면 날짜 · 시동 · 정지 · 목적, 껐으면 날짜 · 가동시간 · 시동 · 정지 · 종료일 · 목적
        fieldsOf: runFields,
        top: runTop)

    // 옛 앱 gearName — 이름이 비면 종류 → 모델 → 제조사
    nonisolated static func gearName(_ o: J) -> String { Gear.name(o) }
    // ★ 옛 앱 gearRows · renderGear — 교체된 장비는 목록에 안 나온다(교체 이력에서 연다). 줄에는 gearSub · 딸린 수 · 상태
    nonisolated static func gearMatch(_ o: J) -> Bool { o.s("typ") == "gear" && !Gear.isRetired(o) }
    nonisolated static func gearSub(_ o: J) -> String { Gear.listSub(Gear.snap, o) }
    nonisolated static func gearBadge(_ o: J, _ vr: Logic.VR) -> (String, String)? {
        let s = Gear.state(Gear.snap, o.s("id") ?? "", vr)
        return s.label.isEmpty ? nil : (s.label, s.k)
    }
    // 계통 차례 → 가나다
    nonisolated static func gearOrder(_ l: [J]) -> [J] {
        func rank(_ g: J) -> Int { Gear.SYS.firstIndex(of: Gear.sysOf(g)) ?? 99 }
        return l.sorted { a, b in
            let ra = rank(a), rb = rank(b)
            if ra != rb { return ra < rb }
            return Gear.ko(Gear.label(a), Gear.label(b)) == .orderedAscending
        }
    }
    // 옛 앱 gearSetSys — 계통을 바꾸면 안 맞는 종류(우리 목록에 있던 것)는 비운다
    nonisolated static func gearSet(_ o: J, _ k: String, _ v: Any) -> J { k == "sys" ? Gear.setSys(o, Val.str(v)) : o.with([k: v]) }
    // 옛 앱 gearBody — 이름 밑 「상태」, 종류·제조사는 고르거나 직접 입력, 설명서 밑에 이어진 기록들
    static func gearAfter(_ f: F, _ o: J, _ edit: Bool, _ set: @escaping (J) -> Void) -> AnyView {
        switch f.key {
        case "name": return AnyView(GearStateRow(o: o, edit: edit))
        case "kind":
            if !edit { return AnyView(EmptyView()) }
            return AnyView(SuggestMenu(list: Gear.KINDS[Gear.sysOf(o)] ?? [], tr: true) { v in set(o.with(["kind": v])) })
        case "maker":
            if !edit { return AnyView(EmptyView()) }
            return AnyView(SuggestMenu(list: Gear.MAKERS, tr: false) { v in set(o.with(["maker": v])) })
        case "manual": return AnyView(GearLinks(o: o, edit: edit))
        default: return AnyView(EmptyView())
        }
    }
    static func gearFoot(_ o: J, _ edit: Bool, _ set: @escaping (J) -> Void) -> AnyView { AnyView(GearActs(o: o, edit: edit, set: set)) }
    static let gear = Kind(kind: "gear", coll: "maint", title: "장비", match: gearMatch,
        name: gearName,
        sub: gearSub,
        fields: [F(key: "name", label: "이름", ph: "입력하지 않으면 종류나 모델명이 대신 표시됩니다"),
                 F(key: "sys", label: "계통", type: .select, opts: SYS),
                 F(key: "kind", label: "종류", ph: "계통을 먼저 선택하면 목록이 표시됩니다"),
                 F(key: "maker", label: "제조사", ph: "선택하거나 직접 입력하세요"),
                 F(key: "model", label: "모델", ph: "4JH4E, ST60, 40ST …"),
                 F(key: "sn", label: "일련번호", ph: "부품 주문 시 필요합니다"),
                 F(key: "since", label: "설치일", type: .date),
                 F(key: "manual", label: "설명서", ph: "설명서 PDF 링크 (있으면)"),
                 F(key: "note", label: "메모", type: .multi)],
        fresh: { J(o: ["id": Store.newId(), "typ": "gear", "name": "", "sys": "", "kind": "", "maker": "", "model": "", "sn": "", "since": "",
                       "note": "", "photos": [Any](), "pin": NSNull(), "manual": ""]) },
        order: gearOrder,
        emptyTitle: "장비", emptyLines: ["배에 <b>설치된 장비</b>(엔진, 윈치, 플로터, 빌지펌프 등)를 기록하는 곳입니다.",
            "제조사와 모델, 일련번호를 한 번 입력해 두면 부품을 살 때나 수리를 맡길 때 다시 찾지 않아도 됩니다.",
            "장비마다 정비·수리 기록이 연결되고, 도면에 위치를 표시할 수 있습니다."],
        addLabel: "+ 장비",
        onSet: gearSet,
        after: gearAfter,
        badge: gearBadge,
        // 옛 renderGear — 이름 옆 .chip 종류 (이름과 같으면 안 단다)
        chip: { o, _ in nz(o.s("kind")).flatMap { $0 == Gear.label(o) ? nil : [(t($0), "")] } ?? [] },
        foot: gearFoot)

    nonisolated static let UNIT = ["d": "일", "w": "주", "m": "개월"]
    nonisolated private static func hrsOn(_ o: J) -> Bool { (Logic.pf(o, "hrs") ?? 0) > 0 }
    nonisolated private static func num(_ d: Double) -> String { d == d.rounded() ? String(Int64(d)) : String(d) }
    nonisolated private static func ymd(_ d: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: d) }
    // 옛 앱 renderMaintList 의 둘째 줄 — 주기 · 마지막 · 다음
    nonisolated static func maintSub(_ o: J) -> String {
        let cyc: String
        if Logic.mHasMonths(o) { cyc = I18n.tsub("주기 {n}{u}", ["n": Logic.pi(o, "months") ?? 0, "u": t(UNIT[nz(o.s("unit")) ?? "m"] ?? "개월")]) }
        else if hrsOn(o) { cyc = t("주기") + " " + I18n.tsub("엔진 {n}시간", ["n": num(Logic.pf(o, "hrs")!)]) }
        else { cyc = t("주기") + " —" }
        let ph = Photos.slotGet(o, "all").count
        // 옛 renderMaintList 둘째 줄 — 주기 · 마지막 · 다음 · 핀 · 사진 (계통은 묶음 머리에 있어 안 적는다, 이어진 장비는 subB 가 앞에 붙인다)
        return [cyc,
                I18n.tsub("마지막 {d}", ["d": nz(o.s("lastDate")) ?? "—"]),
                Logic.mNext(o).map { I18n.tsub("다음 {d}", ["d": ymd($0)]) },
                o.o["pin"] is [String: Any] ? t("핀") : nil,
                ph > 0 ? I18n.tsub("사진 {n}", ["n": ph]) : nil].compactMap { $0 }.joined(separator: " · ")
    }
    static func maintAfter(_ f: F, _ o: J, _ edit: Bool, _ set: @escaping (J) -> Void) -> AnyView {
        let pickAt = Logic.mHasMonths(o) ? "soonDays" : "lastDate"
        let last = f.key == "lastDate", pick = f.key == pickAt
        if !last && !pick { return AnyView(EmptyView()) }
        return AnyView(VStack(alignment: .leading, spacing: 9) {   // 옛 .mrrow margin 9 0
            if last { MaintLast(o: o, edit: edit, set: set) }   // 옛 mLastRow — 「마지막」 칸째로 (날짜 · 가동시간 · 상태) + 「다음」
            if pick {
                GearPickRow(o: o, edit: edit, set: set)
                // 옛 앱 — 장비 줄 밑에 「담당」 줄 (pickAssignee), 그 밑에 이 항목 알림 (maintNotiRow)
                TaskRow(o: o, set: set)
                MaintNotiRow(o: o, locked: !edit, set: set)
            }
        })
    }
    static func maintFoot(_ o: J, _ edit: Bool, _ set: @escaping (J) -> Void) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 10) {
            MaintFoot(o: o)
            MlogList(o: o, edit: edit, repair: false)
        })
    }
    static let maint = Kind(kind: "maint", coll: "maint", title: "정기점검", match: { ($0.s("typ") ?? "").isEmpty },
        name: { $0.s("name") ?? "" },
        sub: maintSub,
        subB: { o, _ in (Gear.gearOf(GearHub.shared.db, o.s("gearId")).map { Gear.label($0) + " · " } ?? "") + maintSub(o) },
        fields: [F(key: "name", label: "이름", ph: "점검 항목 이름"),
                 F(key: "grp", label: "계통", type: .grp),
                 F(key: "months", label: "주기", type: .num, int: true, help: "cycle"),
                 F(key: "unit", label: "단위", type: .select, opts: [("d","일"),("w","주"),("m","개월")]),
                 F(key: "hrs", label: "엔진", type: .num, unit: "시간"),
                 F(key: "lastDate", label: "마지막", type: .date),
                 F(key: "soonDays", label: "임박", type: .num, unit: "일 전부터", int: true),
                 F(key: "note", label: "메모", type: .multi)],
        fresh: { J(o: ["id": Store.newId(), "grp": "기타", "name": "", "months": 12, "unit": "m", "lastDate": "", "note": "", "photos": [Any](),
                       "pin": NSNull(), "history": [Any](), "seed": false]) },
        order: { $0.sorted { (($0.s("grp") ?? ""), ($0.s("name") ?? "")) < (($1.s("grp") ?? ""), ($1.s("name") ?? "")) } },
        // 옛 renderMaintList 빈 화면 (emptybox)
        emptyTitle: "정기점검", emptyLines: ["엔진오일, 아연 아노드처럼 <b>주기가 정해진 정비</b>를 등록해 두는 곳입니다.",
            "마지막 점검일을 입력하면 다음 예정일과 남은 기간을 알려 드립니다.", "기한이 지나면 빨간색, 30일 이내면 노란색으로 표시됩니다."],
        addLabel: "+ 정기점검",
        // 옛 앱 mrComplete — 지난 날짜를 이력에 남기고 오늘로
        acts: { _ in [("완료 처리", { o in
            var hist: [Any] = []
            if let d = nz(o.s("lastDate")) { var h: [String: Any] = ["date": d]; if let x = Logic.pf(o, "lastH") { h["h"] = x }; hist.append(h) }
            hist += o.arr("history")
            // ★ 그때의 엔진 시간을 찍어 둔다 (4.93·4.121) · 다음 주기는 누른 때부터 센다 (5.29 lastAt)
            let done = o.with(["history": Array(hist.prefix(20)), "lastDate": today(), "seed": false,
                           "lastH": Logic.engineHours(VRHub.shared.vr).total, "lastAt": Int64(Date().timeIntervalSince1970 * 1000)])
            Rate.soon()   // ★ 옛 5.46 — 정비를 끝낸 때
            return done
        })] },
        // ★ 옛 앱 mCycleRow · mSoonRow — 안내 줄은 달력·엔진 칸 상태에 따라, 「임박」 은 달력 주기가 있을 때만
        fieldsOf: { o in
            let hint = hrsOn(o) && !Logic.mHasMonths(o) ? "" : hrsOn(o) ? "달력과 엔진 시간 중 먼저 돌아오는 기한을 알려 드립니다."
                : "엔진 시간 기준으로 하는 작업이면 「엔진」 칸에 시간을 입력하세요. 비워 두면 달력으로만 계산합니다."
            var l = [F(key: "name", label: "이름", ph: "점검 항목 이름"),
                     F(key: "grp", label: "계통", type: .grp),
                     F(key: "months", label: "주기", type: .num, int: true, help: "cycle"),
                     F(key: "unit", label: "단위", type: .select, opts: [("d","일"),("w","주"),("m","개월")]),
                     F(key: "hrs", label: "엔진", type: .num, unit: "시간", hint: hint),
                     F(key: "lastDate", label: "마지막", type: .date)]
            if Logic.mHasMonths(o) { l.append(F(key: "soonDays", label: "임박", type: .num, unit: "일 전부터", int: true)) }
            l.append(F(key: "note", label: "메모", type: .multi))
            return l
        },
        // ★ 옛 앱 mLastRow — 마지막 날짜 밑에 「그 뒤 가동시간」 · 상태, 그리고 「다음」 줄 (계산해서 보여만 준다)
        // 옛 앱 — 임박 줄 밑에 장비 줄 (gearPickRow)
        after: maintAfter,
        badge: { o, vr in let s = Logic.mStatus(o, vr); return (s.text, s.k) },
        // 옛 앱 renderMaintList — 담당자가 있으면 이름 칩 (whochip), 알림을 껐거나 미뤘으면 그 칩
        chip: { o, b in
            var out: [(String, String)] = []
            if let w = o.s("who"), !w.isEmpty { out.append((Tasks.ownerName(b, w), "")) }
            if !Noti.itemOn(o) { out.append((I18n.t("알림 꺼짐"), "mute")) }
            else if Noti.snoozed(o) { out.append((I18n.t("미룸"), "mute")) }
            return out
        },
        actAsk: { o, label in label == "완료 처리" ? I18n.tsub("\"{name}\"을(를) 오늘({d}) 완료 처리할까요?", ["name": o.s("name") ?? "", "d": today()]) : nil },
        // 옛 앱 — 이력 밑에 「이 항목의 정비수첩」 · 「+ 정비수첩에 작업 방법 기록」
        foot: maintFoot)

    static let review = Kind(kind: "review", coll: "reviews", title: "제품 리뷰",
        name: { o in nz([o.s("maker"), o.s("model")].compactMap { $0 }.joined(separator: " ").trimmingCharacters(in: .whitespaces)) ?? (o.s("kind").map { t($0) } ?? t("(제품 없음)")) },
        sub: { o in String(repeating: "★", count: Int(o.n("stars") ?? 0)) + (o.s("date").map { "  " + $0 } ?? "") },
        // 옛 renderReviews — 줄 밑에 후기 앞부분 · 사용 기간 · 재구매 · 가격 · 사진 수
        subB: { o, b in RvDoor.sub(o, b) },
        fields: [F(key: "sys", label: "계통", type: .select, opts: SYS),
                 F(key: "kind", label: "종류", ph: "계통을 먼저 선택하면 목록이 표시됩니다"),
                 F(key: "maker", label: "제조사"),
                 F(key: "model", label: "모델", ph: "Jabsco 22405, Racor 500FG …", hint: "모델은 입력하지 않아도 됩니다. 종류와 계통으로 검색할 수 있습니다."),
                 F(key: "stars", label: "별점", type: .stars),
                 F(key: "again", label: "재구매 의사", type: .yesNo, opts: [("true","재구매 의사 있음"),("false","재구매 의사 없음")]),
                 F(key: "used", label: "사용 기간", type: .select, opts: [("","선택 안 함"),("new","설치한 지 얼마 안 됨"),("y1","1년 미만"),("y3","1~3년"),("y3up","3년 이상")]),
                 F(key: "text", label: "사용 후기", type: .multi, ph: "설치는 쉬웠는지, 소리는 어떤지, 얼마나 가는지"),
                 F(key: "bad", label: "아쉬운 점", type: .multi, ph: "여기가 비어 있으면 광고 글처럼 보입니다"),
                 F(key: "price", label: "구입 가격", type: .num),
                 F(key: "cur", label: "단위", type: .select, opts: ["원","엔","₽","달러","유로"].map { ($0, $0) }),
                 F(key: "pubPrice", label: "가격 공개", type: .check, hint: "리뷰는 공개됩니다. 구입 가격만 따로 설정할 수 있으며, 기본값은 나만 보기입니다."),
                 F(key: "bought", label: "구입일", type: .date),
                 F(key: "note", label: "메모", type: .multi)],
        fresh: { J(o: ["id": Store.newId(), "typ": "", "sys": "", "kind": "", "maker": "", "model": "", "stars": 0, "again": NSNull(), "used": "",
                       "price": "", "cur": "원", "bought": "", "text": "", "bad": "", "note": "", "photos": [Any](), "gearId": "", "itemId": "",
                       "pubPrice": false, "date": today()]) },
        order: { RvDoor.order($0) },
        emptyTitle: "리뷰", emptyLines: ["배에서 <b>사용해 본 제품</b>(임펠러, 필터, 로프, 도료 등)의 성능과 내구성을 기록하는 곳입니다.",
            "제조사와 모델을 입력하면 그 제품으로 검색할 수 있습니다.", "장비를 열고 「+ 제품 리뷰」를 누르면 제조사·모델이 자동으로 입력됩니다."],
        addLabel: "+ 제품 리뷰", onSet: pubSet,
        fieldsOf: boatRvFields,
        // 옛 앱 rvBody — 맨 위에 공개 줄 (pubLvRow 'review')
        top: reviewTop,
        // 이름 옆 — 별점 · 배 리뷰 표시 · 장비 이름 (옛 renderReviews)
        chip: { o, b in RvDoor.chips(o, b) },
        // 옛 rvFullBar — 「얼마나 채웠나」 띠. 야단치지 않는다 — 무엇을 더 쓰면 좋은지만 말한다
        foot: reviewFoot)

    static func reviewFoot(_ o: J, _ edit: Bool, _ set: @escaping (J) -> Void) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 6) {
            RvMates(o: o)
            // 옛 .rvbar — 위 2 · 아래 10 · 안 9 12 · 모서리 11 · 바탕 rgba(255,255,255,.045) · 12px var(--tm) · 줄 1.6 · b 는 var(--th) 600
            let full = rvFullLine(o)
            let cut = full.range(of: " · ")
            let lk = Store.shared.theme
            (Text(cut.map { String(full[..<$0.lowerBound]) } ?? full).fontWeight(.semibold).foregroundColor(OldColor.of(0xF1F7FC, lk))
             + Text(cut.map { String(full[$0.lowerBound...]) } ?? ""))
                .font(.bt(size: 12)).lineSpacing(3).foregroundStyle(Sem.cur.muted)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 11).fill(OldColor.of(0xFFFFFF, 0.045, lk)))
                .padding(.top, 2).padding(.bottom, 10)
        })
    }
    // 옛 rvFull — 별점 · 얼마나 써 봤나 · 써 보니(20자 이상) · 아쉬운 점 · 사진, 0~5
    static func rvFullLine(_ o: J) -> String {
        let isB = o.s("typ") == "boat"
        var miss: [String] = []
        if (o.n("stars") ?? 0) < 1 { miss.append(t("별점")) }
        if (o.s("used") ?? "").isEmpty { miss.append(t(isB ? "승선 기간" : "사용 기간")) }
        let txt: String = (o.s("text") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if txt.count < 20 { miss.append(t(isB ? "승선 후기" : "사용 후기")) }
        let bad: String = (o.s("bad") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if bad.isEmpty { miss.append(t("아쉬운 점")) }
        if ((o.o["photos"] as? [Any]) ?? []).isEmpty { miss.append(t("사진")) }
        var s: String = I18n.tsub("완성도 {n}/5", ["n": 5 - miss.count])
        s += " · "
        if miss.isEmpty { s += t("모두 입력하셨습니다.") }
        else { s += I18n.tsub("추가하면 좋은 항목: {what}", ["what": miss.joined(separator: " · ")]) }
        return s
    }

    // ★ 옛 rvBody 의 isB — 배 리뷰는 계통 · 종류 대신 「이 배 자체에 대한 리뷰」, 연식 · 승선 기간 · 승선 후기 · 구입 가격(배)
    nonisolated static func boatRvFields(_ o: J) -> [F]? {
        if o.s("typ") != "boat" { return nil }
        let used: [(String, String)] = [("","선택 안 함"),("new","구입한 지 얼마 안 됨"),("y1","1년 미만"),("y3","1~3년"),("y3up","3년 이상")]
        let curs: [(String, String)] = ["원","엔","₽","달러","유로"].map { ($0, $0) }
        var out: [F] = []
        out.append(F(key: "maker", label: "제조사", hint: "이 배 자체에 대한 리뷰입니다. 배를 사려는 사람이 제일 먼저 찾는 글입니다."))
        out.append(F(key: "model", label: "모델", ph: "First 45f5, Sun Odyssey 449 …"))
        out.append(F(key: "year", label: "연식", type: .num, int: true))
        out.append(F(key: "stars", label: "별점", type: .stars))
        out.append(F(key: "again", label: "재구매 의사", type: .yesNo, opts: [("true","재구매 의사 있음"),("false","재구매 의사 없음")]))
        out.append(F(key: "used", label: "승선 기간", type: .select, opts: used))
        out.append(F(key: "text", label: "승선 후기", type: .multi, ph: "바다에서 어떤지, 살림은 어떤지, 관리는 어떤지"))
        out.append(F(key: "bad", label: "아쉬운 점", type: .multi, ph: "여기가 비어 있으면 광고 글처럼 보입니다"))
        out.append(F(key: "price", label: "구입 가격(배)", type: .num))
        out.append(F(key: "cur", label: "단위", type: .select, opts: curs))
        out.append(F(key: "pubPrice", label: "가격 공개", type: .check, hint: "배 리뷰는 공개됩니다. 구입 가격만 따로 설정할 수 있으며, 기본값은 나만 보기입니다."))
        out.append(F(key: "bought", label: "구입일", type: .date))
        out.append(F(key: "note", label: "메모", type: .multi))
        return out
    }

    static func reviewTop(_ o: J, _ set: @escaping (J) -> Void) -> AnyView {
        AnyView(PubLvTop(ty: "review", o: o, gateKey: "review", note: "입력하신 메모도 함께 공개됩니다. 구입 가격은 따로 켜야 공개됩니다.", set: set))
    }
    static func voyAfter(_ f: F, _ o: J, _ edit: Bool, _ set: @escaping (J) -> Void) -> AnyView {
        if f.key == "title" { return PubUi.lvRow("voyage", o, "voyage", "", edit, set) }
        if f.key == "kind" {
            // 옛 앱 tripKindRow — 골라 쓰거나 직접 쓰기 (TRIP_KINDS)
            // ★ 한국 수상레저안전법 이야기다 — 일본·러시아에서 타는 사람에게는 없는 제도라 안 띄운다 (옛 앱 boatCc() === 'kr')
            let warn = (Pub.tripFar(o.o) || o.s("kind") == "원거리 항해") && Store.shared.cc == "kr"
            return AnyView(VStack(alignment: .leading, spacing: 0) {
                if edit { SuggestMenu(list: Pub.TRIP_KINDS, tr: true) { v in set(o.with(["kind": v])) } }
                if warn {
                    Text(I18n.tsub("출발항에서 {n}해리를 넘습니다. 원거리 수상레저활동 신고 대상입니다 (해양경찰서).", ["n": String(Pub.TRIP_FAR_NM)]))
                        .font(.bt(size: 13)).foregroundStyle(Sem.cur.amber).padding(.bottom, 8)
                }
                PubUi.posRow(o, edit, set)
            })
        }
        return AnyView(EmptyView())
    }
    // ★★★ 옛 앱 voyName — 항해 한 건을 뭐라고 부를 것인가, 문 하나 (4.115)
    //   한쪽만 적으셨으면 화살표를 안 그린다. 「부산 →」 은 어디로 갔는지 안 알려 준다.
    nonisolated static func voyName(_ o: J) -> String {
        let ws = CharacterSet.whitespacesAndNewlines
        let ti = (o.s("title") ?? "").trimmingCharacters(in: ws)
        if !ti.isEmpty { return ti }
        let a = (o.s("from") ?? "").trimmingCharacters(in: ws), b = (o.s("to") ?? "").trimmingCharacters(in: ws)
        if !a.isEmpty && !b.isEmpty { return a + " → " + b }
        if !a.isEmpty { return I18n.tsub("{p} 출발", ["p": a]) }
        if !b.isEmpty { return I18n.tsub("{p} 도착", ["p": b]) }
        let out = (o.s("timeOut") ?? "").trimmingCharacters(in: ws), inn = (o.s("timeIn") ?? "").trimmingCharacters(in: ws)
        if !out.isEmpty && !inn.isEmpty && out != inn { return out + " → " + inn }
        if !out.isEmpty { return out + " " + I18n.t("출항") }
        return I18n.t("제목 없는 항해")
    }
    // 옛 renderVoyage row — 딱지: 예정 · 같이 타기 n자리 · 공개 단계 (★ 4.70 — 딱지가 없는 줄이 「공개」인지 「아직 안 정함」인지 알 수 없다. 둘 다 적는다)
    static func voyChips(_ o: J, _ b: J?) -> [(String, String)] {
        var l: [(String, String)] = []
        if Ride.isPlan(o) { l.append((I18n.t("예정"), "pre")) }     // 옛 renderVoyage — 「예정」 은 제목 앞
        if o.b("rideOn") {
            let n = max(1, Int(o.n("rideN") ?? 1))
            l.append((I18n.t("같이 타기") + " " + I18n.tsub("{n}자리", ["n": n]), "good"))
        }
        if Pub.pubOn(b, "voyage") { let k = Pub.voyLv(o.o); l.append((I18n.t(Pub.pubLvOne(k).name), k == "com" ? "good" : "")) }
        return l
    }
    // 목록에는 제목과 날짜만 (낚시배는 잡은 수)
    static func voySub(_ o: J, _ b: J?) -> String {
        let n = Fish.isFishing(b) ? Fish.count(o) : 0
        let d = (o.s("date") ?? "").isEmpty ? "—" : (o.s("date") ?? "")
        if n <= 0 { return d }
        return d + " · " + I18n.t("{n}마리").replacingOccurrences(of: "{n}", with: String(n))
    }
    static let voyage = Kind(kind: "voyage", coll: "voyage", title: "항해일지",
        name: voyName,
        subB: { o, b in voySub(o, b) },
        fields: [F(key: "title", label: "제목", ph: "입력하지 않으면 「출발 → 도착」이 대신 들어갑니다", cells: 60),
                 F(key: "date", label: "날짜", type: .date),
                 F(key: "kind", label: "종류", ph: "선택하거나 직접 입력하세요"),
                 F(key: "crew", label: "동승자"),
                 F(key: "from", label: "출발", ph: "지명"),
                 F(key: "timeOut", label: "출발", type: .time),
                 F(key: "to", label: "도착", ph: "지명"),
                 F(key: "timeIn", label: "도착", type: .time),
                 F(key: "nm", label: "거리", type: .num, unit: "NM"),
                 F(key: "hours", label: "항해 시간", type: .dur),
                 F(key: "engineH", label: "엔진 시간", type: .dur),
                 F(key: "note", label: "메모", type: .multi)],
        fresh: { J(o: ["id": Store.newId(), "date": today(), "title": "", "pub": true, "from": "", "to": "", "nm": "", "hours": "", "engineH": "",
                       "crew": "", "timeOut": nowHM(), "timeIn": "", "logs": [Any](), "weather": "", "note": "", "photos": [Any](),
                       "wxOut": NSNull(), "wxIn": NSNull(), "posOut": NSNull(), "posIn": NSNull()]) },
        order: { $0.sorted { VoyPer.key($0) > VoyPer.key($1) } },     // 옛 voyNewFirst
        emptyLines: ["기록된 항해가 없습니다. 오른쪽 아래 [+]를 눌러 시작해 보세요."],
        addLabel: "+", onSet: pubSet,
        // ★ 옛 앱 — 예정 항해에는 「나간 뒤」 칸(도착·거리·시간·항적)을 안 보여 준다. 시각은 날짜 바로 밑 (4.132)
        fieldsOf: { o in
            if (o.o["plan"] as? Bool) != true {
                // 옛 voyBody 끝 — 옛 기록에 날씨 글이 있으면 「날씨(이전 기록)」 칸 (메모 앞)
                guard nz(o.s("weather")) != nil else { return nil }
                var l = [F(key: "title", label: "제목", ph: "입력하지 않으면 「출발 → 도착」이 대신 들어갑니다", cells: 60),
                         F(key: "date", label: "날짜", type: .date),
                         F(key: "kind", label: "종류", ph: "선택하거나 직접 입력하세요"),
                         F(key: "crew", label: "동승자"),
                         F(key: "from", label: "출발", ph: "지명"),
                         F(key: "timeOut", label: "출발", type: .time),
                         F(key: "to", label: "도착", ph: "지명"),
                         F(key: "timeIn", label: "도착", type: .time),
                         F(key: "nm", label: "거리", type: .num, unit: "NM"),
                         F(key: "hours", label: "항해 시간", type: .dur),
                         F(key: "engineH", label: "엔진 시간", type: .dur)]
                l.append(F(key: "weather", label: "날씨(이전 기록)"))
                l.append(F(key: "note", label: "메모", type: .multi))
                return l
            }
            return [F(key: "title", label: "제목", ph: "입력하지 않으면 「출발 → 도착」이 대신 들어갑니다", cells: 60),
                    F(key: "date", label: "날짜", type: .date),
                    F(key: "timeOut", label: "출항 시각", type: .time),
                    F(key: "kind", label: "종류", ph: "선택하거나 직접 입력하세요"),
                    F(key: "crew", label: "동승자"),
                    F(key: "from", label: "출발지"),
                    F(key: "to", label: "도착지(예정)")] },
        // 옛 앱 voyBody — 제목 밑에 공개 줄(pubLvRow 'voyage'), 종류 밑에 위치 공개 줄(posLvRow)
        after: voyAfter,
        chip: { o, b in voyChips(o, b) })

    static let contact = Kind(kind: "contact", coll: "contacts", title: "연락처",
        // 옛 renderContacts — 둘째 줄은 전화 · 없으면 메일 · 없으면 사이트, 메모가 있으면 앞 30자
        name: { $0.s("name") ?? "" }, sub: { o in (nz(o.s("phone")) ?? nz(o.s("email")) ?? nz(o.s("site")) ?? "") + (nz(o.s("note")).map { " · " + String($0.prefix(30)) } ?? "") },
        fields: [F(key: "name", label: "이름"), F(key: "phone", label: "전화"), F(key: "email", label: "메일"), F(key: "site", label: "사이트"), F(key: "note", label: "메모", type: .multi)],
        fresh: { J(o: ["id": Store.newId(), "name": "", "phone": "", "email": "", "site": "", "note": ""]) },
        // 옛 renderContacts — 이름 가나다순
        order: { $0.sorted { ($0.s("name") ?? "").compare($1.s("name") ?? "", locale: Locale(identifier: "ko")) == .orderedAscending } },
        emptyLines: ["마리나 · VTS · 해경 · 보험 · 부품상 번호를 저장해 두세요"],     // 옛 renderContacts 빈 줄
        addLabel: "+ 연락처",
        after: { f, o, _, _ in f.key == "site" ? AnyView(ContactLinks(o: o)) : AnyView(EmptyView()) },
        rowEnd: { o in AnyView(ContactRowBtns(o: o)) })

    static let vdoc = Kind(kind: "vdoc", coll: "vdocs", title: "문서",
        name: { $0.s("title") ?? "" },
        // 옛 renderContacts 문서 줄 — 종류가 있으면 「종류 · 만료일」, 없으면 메모 앞 50자
        sub: { o in nz(o.s("dkind")).map { t($0) + (nz(o.s("expiry")).map { " · " + $0 } ?? "") } ?? String((o.s("note") ?? "").prefix(50)) },
        fields: [F(key: "title", label: "제목"),
                 F(key: "dkind", label: "종류", type: .select, opts: [("", "선택 안 함")] + ["선박검사증서","보험증권","조종면허","무선국 허가증","등록필증","안전장비 유효기간","기타"].map { ($0, $0) }),
                 F(key: "expiry", label: "만료일", type: .date), F(key: "note", label: "메모", type: .multi)],
        fresh: { J(o: ["id": Store.newId(), "title": "", "note": "", "photos": [Any]()]) },
        // 옛 renderContacts 문서 — 제목 가나다순
        order: { $0.sorted { ($0.s("title") ?? "").compare($1.s("title") ?? "", locale: Locale(identifier: "ko")) == .orderedAscending } },
        emptyLines: ["보험증서 · 선박검사증 · 면허 사진을 보관할 수 있습니다. 인터넷이 없어도 볼 수 있습니다."],
        addLabel: "+ 문서",
        fieldsOf: { Vdoc.fields($0) },
        after: Vdoc.after,
        // 이름 옆 — 기한 지남(빨강) · 임박(노랑) · 사진 수 (옛 renderContacts 문서 줄)
        chip: { o, _ in
            var out: [(String, String)] = []
            if let d = Logic.vdocDue(o) {
                if d.k == "late" { out.append((I18n.tsub("{n}일 지남", ["n": -d.days]), "dlate")) }
                else if d.k == "soon" { out.append((I18n.tsub("{n}일 남음", ["n": d.days]), "dsoon")) }
            }
            let n = o.arr("photos").count
            if n > 0 { out.append((t("사진") + " " + String(n), "nchip")) }
            return out
        })

    static let sched = Kind(kind: "sched", coll: "scheds", title: "일정",
        name: { $0.s("title") ?? "" }, sub: { o in [o.s("date"), nz(o.s("time"))].compactMap { $0 }.joined(separator: " ") },
        fields: [F(key: "title", label: "제목"), F(key: "date", label: "날짜", type: .date), F(key: "time", label: "시각", type: .time),
                 F(key: "rep", label: "반복", type: .select, opts: [("","반복 안 함"),("d","매일"),("w","매주"),("m","매월"),("y","매년")]),
                 F(key: "note", label: "메모", type: .multi)],
        fresh: { J(o: ["id": Store.newId(), "title": "", "date": today(), "time": "", "rep": "", "note": ""]) },
        order: { $0.sorted { (($0.s("date") ?? "") + ($0.s("time") ?? "")) < (($1.s("date") ?? "") + ($1.s("time") ?? "")) } },
        addLabel: "+ 일정")
}

// 옛 rvBody — 같은 제품(제조사 · 모델) 리뷰가 몇 건 더 있나 (옛 rvForProd — 제품 리뷰끼리)
private struct RvMates: View {
    let o: J
    @ObservedObject private var st = Store.shared
    @StateObject private var all = RecList()
    private func line(_ key: String) -> String {
        let isB = o.s("typ") == "boat"
        let n: Int = all.rows.filter { $0.s("typ") != "boat" && $0.id != o.id && Pub.prodKey($0.s("maker"), $0.s("model")) == key }.count
        if n > 0 { return I18n.tsub(isB ? "이 배 리뷰가 {n}건 더 있습니다." : "이 제품 리뷰가 {n}건 더 있습니다.", ["n": n]) }
        return I18n.t(isB ? "이 배의 첫 리뷰입니다." : "이 제품의 첫 리뷰입니다.")
    }
    var body: some View {
        let key = Pub.prodKey(o.s("maker"), o.s("model"))
        Group {
            if !key.isEmpty { Text(line(key)).font(.bt(size: 12)).foregroundStyle(OldColor.of(0x7B8794, st.theme)).padding(.leading, 74).padding(.bottom, 8) }   // 옛 .mrm · padding 0 0 8 74 · #7b8794
        }
        .onAppear { all.watch(st.boat?.id, "reviews") }
    }
}
