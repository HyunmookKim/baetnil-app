import SwiftUI
import UIKit
import EventKit
import EventKitUI

// ★★ 달력 — 옛 앱 renderCal · calItems · calIcs · calPhone · calExport · calSwipeBind 를 그대로 옮긴 것 (안드로이드 Cal.kt 와 같다).
//   달력은 아무것도 저장하지 않는다. 거울이다 — 날짜가 붙은 기록(예정·항해일지·정기점검·정비수첩·수리·주유·일정·문서)을 읽어서 보여 주기만 한다.
//   줄을 누르면 그 기록 창으로 보낸다(calGo). 고른 날에서 새로 만드는 일은 원래 만드는 길이 한다(calAdd).
//   날짜 밑에는 물때 — 삼성 달력이 음력을 다는 자리다. 배에는 물때가 그 자리다.
enum Cal {
    // 갈래마다 색과 이름 — 옛 앱 CAL_KINDS (한 곳에서만 정한다)
    static let KINDS: [String: (Int, String)] = [
        "plan": (0x4C8FD0, "예정"), "voyage": (0x3A6A96, "항해일지"), "maint": (0xD9AE63, "정기점검"),
        "maintDone": (0x6E8F76, "지난 정비"), "mlog": (0x5FB894, "정비수첩"), "repair": (0xE4756A, "고장"),
        "repairDone": (0x5FB894, "수리일"), "vdoc": (0xC4574B, "문서"), "fuel": (0xA98BD6, "주유"), "sched": (0x8E9AAB, "일정")]
    struct Row: Hashable { let date: String; let kind: String; let id: String; let title: String; let time: String }

    nonisolated(unsafe) private static let ymdF: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"; return f }()
    static func ds(_ d: Date) -> String { ymdF.string(from: d) }
    static func date(_ s: String) -> Date? { ymdF.date(from: String(s.prefix(10))) }
    private static func ymd(_ y: Int, _ m: Int, _ d: Int) -> String { String(format: "%04d-%02d-%02d", y, m, d) }
    private static func days(_ y: Int, _ m: Int) -> Int {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        return c.range(of: .day, in: .month, for: c.date(from: DateComponents(year: y, month: m, day: 1))!)!.count
    }
    private static func isDay(_ s: String) -> Bool { s.range(of: "^\\d{4}-\\d{2}-\\d{2}$", options: .regularExpression) != nil }

    // 옛 앱 schedDates — 그 기간(양 끝 포함)에 걸리는 날짜들. 날짜는 글자로만 셈한다(시간대 때문에 하루가 밀리지 않게).
    //   매월 31일·매년 2월 29일처럼 그날이 없는 달(해)은 건너뛴다(구글 캘린더와 같다).
    static func schedDates(_ s: J, _ from: String?, _ to: String?) -> [String] {
        var out: [String] = []
        let d0 = String((s.s("date") ?? "").prefix(10))
        guard isDay(d0) else { return out }
        let rep = s.s("rep") ?? ""
        let lo = (from != nil && from! > d0) ? from! : d0
        let hi = to ?? d0
        if hi < lo { return out }
        if rep.isEmpty { if d0 >= lo && d0 <= hi { out.append(d0) }; return out }
        let Y = Int(d0.prefix(4))!, M = Int(d0.dropFirst(5).prefix(2))!, D = Int(d0.suffix(2))!
        switch rep {
        case "d", "w":
            let step = rep == "d" ? 1 : 7
            var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
            let t0 = c.date(from: DateComponents(year: Y, month: M, day: D))!
            let tl = c.date(from: DateComponents(year: Int(lo.prefix(4))!, month: Int(lo.dropFirst(5).prefix(2))!, day: Int(lo.suffix(2))!))!
            var k = max(0, Int(ceil(tl.timeIntervalSince(t0) / 86400 / Double(step))))
            for _ in 0..<400 {
                let x = c.dateComponents([.year, .month, .day], from: c.date(byAdding: .day, value: k * step, to: t0)!)
                let d = ymd(x.year!, x.month!, x.day!); k += 1
                if d > hi { break }; if d >= lo { out.append(d) }
            }
        case "m":
            var y = Int(lo.prefix(4))!, m = Int(lo.dropFirst(5).prefix(2))!
            for _ in 0..<400 {
                if D <= days(y, m) { let d = ymd(y, m, D); if d > hi { break }; if d >= lo { out.append(d) } }
                else if ymd(y, m, 1) > hi { break }
                m += 1; if m > 12 { m = 1; y += 1 }
            }
        case "y":
            for y in Int(lo.prefix(4))!...max(Int(lo.prefix(4))!, Int(hi.prefix(4))!) {
                if D > days(y, M) { continue }
                let d = ymd(y, M, D); if d >= lo && d <= hi { out.append(d) }
            }
        default: break
        }
        return out
    }

    private static func num(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(v) }
    private static func trimmed(_ s: String?) -> String? { let v = (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines); return v.isEmpty ? nil : v }

    // 옛 앱 mlogTitle — 안 적었으면 어느 항목/수리/장비 것인지로 세운다
    @MainActor static func mlogTitle(_ x: J, _ maint: [J], _ repair: [J]) -> String {
        if let v = trimmed(x.s("title")) { return v }
        if let id = trimmed(x.s("maintId")), let v = trimmed(maint.first { ($0.s("typ") ?? "").isEmpty && $0.id == id }?.s("name")) { return v }
        if let id = trimmed(x.s("repairId")), let v = trimmed(repair.first { $0.id == id }?.s("title")) { return v }
        if let id = trimmed(x.s("gearId")), let g = maint.first(where: { $0.s("typ") == "gear" && $0.id == id }), let v = trimmed(Kinds.gear.name(g)) { return v }
        return I18n.t("(제목 없음)")
    }

    // 옛 앱 calItems — 그 기간에 걸린 것을 다 모은다 (읽기만 한다)
    @MainActor static func items(_ from: String, _ to: String, boat: J?, voyage: [J], maint: [J], repair: [J], fuel: [J], scheds: [J], vdocs: [J]) -> [Row] {
        var out: [Row] = []
        func add(_ date: String?, _ kind: String, _ id: String, _ title: String, _ time: String? = nil) {
            let d = String((date ?? "").prefix(10))
            guard isDay(d), d >= from, d <= to else { return }
            let tm = (time ?? "").range(of: "^\\d{1,2}:\\d{2}$", options: .regularExpression) != nil ? time! : ""
            out.append(Row(date: d, kind: kind, id: id, title: title, time: tm))
        }
        // 예정 · 항해일지
        for v in voyage {
            let k = v.b("plan") ? "plan" : "voyage"
            add(v.s("date"), k, v.id, trimmed(v.s("title")) ?? I18n.t(KINDS[k]!.1), v.s("timeOut"))
        }
        // 정기점검 — 다음 할 날과 지난에 한 날들을 다 올린다
        for m in maint where (m.s("typ") ?? "").isEmpty {
            let nm = trimmed(m.s("name")) ?? I18n.t("정기점검")
            if let nd = Logic.mNext(m) { add(ds(nd), "maint", m.id, nm) }
            var done: [String] = []
            if let d = trimmed(m.s("lastDate")) { done.append(d) }
            for h in m.arr("history") { if let d = (h as? [String: Any]).flatMap({ trimmed(J(o: $0).s("date")) }), !done.contains(d) { done.append(d) } }
            for d in done { add(d, "maintDone", m.id, nm) }
        }
        // 정비수첩 — 한 날
        for g in maint where g.s("typ") == "log" { add(g.s("date"), "mlog", g.id, mlogTitle(g, maint, repair)) }
        // 수리 — 올린 날과 고친 날 둘 다
        for r in repair {
            let nm = trimmed(r.s("title")) ?? I18n.t("수리")
            if let d = trimmed(r.s("created")) { add(d, "repair", r.id, nm) }
            if let d = trimmed(r.s("doneDate")) { add(d, "repairDone", r.id, nm) }
        }
        // 주유 (잔량 확인 기록은 빼고 넣은 것만)
        for f in fuel where f.s("kind") != "level" {
            let L = f.n("liters")
            let nm = ((L ?? 0) > 0 ? num(L!) + "\u{00a0}L" : I18n.t("주유")) + (f.b("full") ? " · " + I18n.t("만탱크") : "")
            add(f.s("date"), "fuel", f.id, nm, f.s("time"))
        }
        // 일정 — 반복이면 그 기간에 걸리는 날마다. 등급의 「일정」 이 「없음」 이면 보이지 않는다
        if Perm.schedSee(boat) {
            for e in scheds {
                let nm = trimmed(e.s("title")) ?? I18n.t("일정")
                for d in schedDates(e, from, to) { add(d, "sched", e.id, nm, e.s("time")) }
            }
        }
        // 문서 만료일
        for d in vdocs { add(d.s("expiry"), "vdoc", d.id, trimmed(d.s("title")) ?? I18n.t("문서")) }
        return out.sorted { $0.date != $1.date ? $0.date < $1.date : $0.kind < $1.kind }
    }

    // ── 달력 파일 (.ics) — 규격을 한 줄이라도 어기면 구글·아이폰이 말없이 안 읽는다
    static func icsEsc(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ";", with: "\\;").replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\r\n", with: "\\n").replacingOccurrences(of: "\r", with: "\\n").replacingOccurrences(of: "\n", with: "\\n")
    }
    // 한 줄은 75 바이트를 넘으면 안 된다. 글자 가운데를 자르지 않는다(한글은 한 자 3바이트).
    static func icsFold(_ line: String) -> String {
        var out = "", cur = "", n = 0, first = true
        for ch in line.unicodeScalars {
            let w = String(ch).utf8.count
            if n + w > (first ? 75 : 74) { out += (out.isEmpty ? "" : "\r\n ") + cur; cur = ""; n = 0; first = false }
            cur.unicodeScalars.append(ch); n += w
        }
        return out + (out.isEmpty ? "" : "\r\n ") + cur
    }
    static func ics(_ rows: [Row], _ boatName: String) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let stamp = f.string(from: Date())
        func y(_ s: String) -> String { s.replacingOccurrences(of: "-", with: "") }
        func next(_ s: String) -> String { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
            let fx = DateFormatter(); fx.locale = Locale(identifier: "en_US_POSIX"); fx.timeZone = TimeZone(identifier: "UTC"); fx.dateFormat = "yyyy-MM-dd"
            return fx.date(from: s).flatMap { c.date(byAdding: .day, value: 1, to: $0) }.map { y(fx.string(from: $0)) } ?? y(s) }
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        var L = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//baetnil//" + ver + "//KO", "CALSCALE:GREGORIAN", "METHOD:PUBLISH",
                 "X-WR-CALNAME:" + icsEsc((boatName.isEmpty ? "" : boatName + " · ") + "뱃일")]
        for r in rows {
            L += ["BEGIN:VEVENT", "UID:" + r.kind + "-" + r.id + "-" + y(r.date) + "@baetnil.com", "DTSTAMP:" + stamp,
                  "DTSTART;VALUE=DATE:" + y(r.date), "DTEND;VALUE=DATE:" + next(r.date),
                  "SUMMARY:" + icsEsc("[" + I18n.t(KINDS[r.kind]!.1) + "] " + r.title), "END:VEVENT"]
        }
        L.append("END:VCALENDAR")
        return L.map(icsFold).joined(separator: "\r\n") + "\r\n"
    }
    static func rowName(_ r: Row) -> String { "[" + I18n.t(KINDS[r.kind]!.1) + "] " + r.title }

    @MainActor static func top() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let win = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var v = win?.rootViewController
        while let p = v?.presentedViewController, !p.isBeingDismissed { v = p }
        return v
    }
    // 옛 앱 saveFile — 잠깐 두는 자리에 쓴 다음 「어디에 넣을까」(공유 창)를 묻는다. 못 넣었으면 까닭을 돌려준다.
    @MainActor static func saveFile(_ name: String, _ text: String) -> String {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do { try text.write(to: u, atomically: true, encoding: .utf8) } catch { return String(error.localizedDescription.prefix(140)) }
        guard let vc = top() else { return I18n.t("파일로 저장하지 못했습니다.") }
        let a = UIActivityViewController(activityItems: [u], applicationActivities: nil)
        a.popoverPresentationController?.sourceView = vc.view
        a.popoverPresentationController?.sourceRect = CGRect(x: vc.view.bounds.midX, y: vc.view.bounds.midY, width: 1, height: 1)
        vc.present(a, animated: true)
        return ""
    }

    // ★★ 폰 달력에 바로 넣기 (옛 앱 4.108) — 문 하나에 세 길:
    //   ① 폰 달력 창(아이폰 17 부터는 권한을 안 묻는다 — 애플 WWDC23)  ② 구글 달력 「일정 만들기」  ③ 그 날짜짜리 달력 파일
    nonisolated(unsafe) private static var keep: EvDelegate?
    nonisolated(unsafe) private static let store = EKEventStore()
    @MainActor private static func show(_ r: Row) -> Bool {
        guard let a = date(r.date), let vc = top() else { return false }
        let start = Calendar.current.startOfDay(for: a)
        let ev = EKEvent(eventStore: store)
        ev.title = rowName(r); ev.isAllDay = true; ev.startDate = start; ev.endDate = start.addingTimeInterval(86400); ev.notes = "뱃일"
        let ed = EKEventEditViewController(); ed.eventStore = store; ed.event = ev
        let d = EvDelegate(); keep = d; ed.editViewDelegate = d
        vc.present(ed, animated: true); return true
    }
    @MainActor static func phone(_ r: Row, _ boatName: String) {
        if #available(iOS 17, *) {
            if show(r) { return }
            fallback(r, boatName)
        } else {
            // 아이폰 16 까지는 달력 창을 띄우려면 먼저 허락을 받아야 한다 (옛 앱 Info.plist 의 달력 안내 글)
            Task { @MainActor in
                let s = EKEventStore()
                let ok = (try? await s.requestAccess(to: .event)) ?? false
                if ok && show(r) { return }
                fallback(r, boatName)
            }
        }
    }
    @MainActor private static func fallback(_ r: Row, _ boatName: String) {
        // ② 구글 달력 「일정 만들기」 — 하루 종일 일정은 끝나는 날을 다음 날로 적는다
        var q = URLComponents(string: "https://calendar.google.com/calendar/render")!
        let d1 = r.date.replacingOccurrences(of: "-", with: "")
        let d2 = date(r.date).flatMap { Calendar.current.date(byAdding: .day, value: 1, to: $0) }.map { ds($0).replacingOccurrences(of: "-", with: "") } ?? d1
        q.queryItems = [URLQueryItem(name: "action", value: "TEMPLATE"), URLQueryItem(name: "text", value: rowName(r)),
                        URLQueryItem(name: "dates", value: d1 + "/" + d2), URLQueryItem(name: "details", value: "뱃일" + (boatName.isEmpty ? "" : " · " + boatName)),
                        URLQueryItem(name: "ctz", value: TimeZone.current.identifier)]
        if let u = q.url, UIApplication.shared.canOpenURL(u) { UIApplication.shared.open(u, options: [:], completionHandler: nil); return }
        // ③ 그 날짜짜리 달력 파일
        let why = saveFile("baetnil-" + r.date + ".ics", ics([r], boatName))
        if !why.isEmpty { Say.tell(I18n.t("파일로 저장하지 못했습니다.") + "\n\n" + why, kind: "bad") }
    }

    // ★ 요일·달 이름은 사전에 안 태운다 — 언어별로 곧장 적는다 (옛 앱 CAL_DOW · CAL_MON)
    private static let DOW = ["ko": ["일", "월", "화", "수", "목", "금", "토"], "en": ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"],
        "ru": ["Вс", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб"], "ja": ["日", "月", "火", "水", "木", "金", "土"]]
    private static let MON = ["en": ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"],
        "ru": ["Январь", "Февраль", "Март", "Апрель", "Май", "Июнь", "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"]]
    static func lang() -> String { let l = I18n.lang(); return DOW[l] != nil ? l : "ko" }
    // 한 주가 어느 요일에 시작하나 — 러시아어는 월요일부터 (옛 앱 4.117)
    static func weekStart() -> Int { lang() == "ru" ? 1 : 0 }
    static func dow() -> [String] { let a = DOW[lang()]!, w = weekStart(); return w > 0 ? Array(a[w...] + a[..<w]) : a }
    static func dowName(_ s: String) -> String {
        guard let d = date(s) else { return "" }
        return DOW[lang()]![Calendar(identifier: .gregorian).component(.weekday, from: d) - 1]
    }
    static func dowReal(_ col: Int) -> Int { (col + weekStart()) % 7 }
    static func title(_ y: Int, _ m: Int) -> String {
        let v = lang()
        if let mon = MON[v] { return mon[(m - 1 + 12) % 12] + " \(y)" }
        return v == "ja" ? "\(y)年\(m)月" : "\(y)년 \(m)월"
    }
    // 옛 앱 hm — 「9:5」 「9시 5」 도 09:05 로
    static func hm(_ v: String) -> String {
        let t = v.trimmingCharacters(in: .whitespaces)
        guard let r = t.range(of: "^(\\d{1,2})\\s*[:시]?\\s*(\\d{1,2})$", options: .regularExpression) else { return v }
        let s = String(t[r]); let digits = s.split(whereSeparator: { !$0.isNumber }).map(String.init)
        guard digits.count == 2, let h = Int(digits[0]), let m = Int(digits[1]) else { return v }
        return String(format: "%02d:%02d", min(23, h), min(59, m))
    }
}

final class EvDelegate: NSObject, EKEventEditViewDelegate {
    nonisolated func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
        MainActor.assumeIsolated { controller.dismiss(animated: true) }
    }
}

@MainActor private let KIND_OF: [String: Kind] = ["plan": Kinds.voyage, "voyage": Kinds.voyage, "maint": Kinds.maint, "maintDone": Kinds.maint,
    "mlog": Kinds.mlog, "repair": Kinds.repair, "repairDone": Kinds.repair, "vdoc": Kinds.vdoc, "fuel": Kinds.fuel, "sched": Kinds.sched]

struct CalOpen: Identifiable { let id = UUID(); let k: Kind; let o: J; let isNew: Bool }

struct CalView: View {
    @ObservedObject private var st = Store.shared
    @StateObject private var voyage = RecList()
    @StateObject private var maint = RecList()
    @StateObject private var repair = RecList()
    @StateObject private var fuel = RecList()
    @StateObject private var scheds = RecList()
    @StateObject private var vdocs = RecList()
    @State private var ym = String(today().prefix(7))
    @State private var sel = ""
    @State private var open: CalOpen?
    @State private var t0 = Date.distantPast

    private func watch() {
        let b = st.boat?.id
        voyage.watch(b, "voyage"); maint.watch(b, "maint"); repair.watch(b, "repair"); fuel.watch(b, "fuel"); scheds.watch(b, "scheds"); vdocs.watch(b, "vdocs")
    }
    private var Y: Int { Int(ym.prefix(4)) ?? 2026 }
    private var M: Int { Int(ym.suffix(2)) ?? 1 }
    private func move(_ n: Int) {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        let d = c.date(byAdding: .month, value: n, to: c.date(from: DateComponents(year: Y, month: M, day: 1))!)!
        let x = c.dateComponents([.year, .month], from: d)
        ym = String(format: "%04d-%02d", x.year!, x.month!); sel = ""
    }
    // 옛 앱 needPerm — 이 배에서 쓸 권한이 없으면 큰 창으로 알린다
    private func need(_ key: String) -> Bool {
        if Perm.ok(st.boat, key) { return false }
        Say.tell(I18n.tsub("이 배에서 {what}을(를) 작성할 권한이 없습니다.", ["what": I18n.t(Perm.NAME[key] ?? key)]) + "\n\n" +
                 I18n.t("작성해도 이 기기에만 저장되고 다른 사람에게는 보이지 않습니다.") + "\n" + I18n.t("선주에게 등급을 올려 달라고 요청하세요. 「등급 설정」에서 변경할 수 있습니다."),
                 big: true, kind: "bad")
        return true
    }
    // 옛 앱 calAdd — 그 날짜로 새 기록. 만드는 모양은 원래 것(Kinds.fresh · addPlan)을 쓴다
    private func add(_ kind: String) {
        if st.locked { return }
        let d = sel.isEmpty ? today() : sel
        switch kind {
        // 옛 앱 addPlan — 예정은 시각·위치·날씨를 비워 둔다
        case "plan": if need("voyage") { return }; open = CalOpen(k: Kinds.voyage, o: Kinds.voyage.fresh().with(["plan": true, "date": d, "timeOut": ""]), isNew: true)
        case "mlog": if need("maint") { return }; open = CalOpen(k: Kinds.mlog, o: Kinds.mlog.fresh().with(["date": d]), isNew: true)
        case "repair": if need("maint") { return }; open = CalOpen(k: Kinds.repair, o: Kinds.repair.fresh().with(["created": d]), isNew: true)
        case "sched": if need("sched") { return }; open = CalOpen(k: Kinds.sched, o: Kinds.sched.fresh().with(["date": d]), isNew: true)
        default: break
        }
    }
    // 옛 앱 calGo — 줄을 누르면 그 기록 창으로 (달력은 기록을 품지 않는다)
    private func go(_ r: Cal.Row) {
        guard let k = KIND_OF[r.kind] else { return }
        let by: [String: [J]] = ["voyage": voyage.rows, "maint": maint.rows, "repair": repair.rows, "fuel": fuel.rows, "scheds": scheds.rows, "vdocs": vdocs.rows]
        let all = by[k.coll] ?? []
        if let o = all.first(where: { $0.id == r.id }) { open = CalOpen(k: k, o: o, isNew: false) }
    }

    var body: some View {
        let look = st.theme
        let sem = Sem.cur
        let th = OldColor.of(0xF1F7FC, look), acs = OldColor.of(0x16344C, look), bd2 = OldColor.of(0x132433, look), sf2 = OldColor.of(0x132633, look)
        let sf = OldColor.of(0x0E1D2B, look), bd = OldColor.of(0x1B2E3E, look)
        let sun = OldColor.of(0xE4756A, look), sat = OldColor.of(0x7FB3E0, look)
        let last = Calendar(identifier: .gregorian).range(of: .day, in: .month, for: Cal.date(ym + "-01") ?? Date())?.count ?? 30
        let wd = Calendar(identifier: .gregorian).component(.weekday, from: Cal.date(ym + "-01") ?? Date()) - 1
        let lead = (wd - Cal.weekStart() + 7) % 7   // 월요일부터인 말에서는 시작 칸이 그만큼 당겨진다
        let rows = Cal.items(ym + "-01", ym + String(format: "-%02d", last), boat: st.boat, voyage: voyage.rows, maint: maint.rows,
                             repair: repair.rows, fuel: fuel.rows, scheds: scheds.rows, vdocs: vdocs.rows)
        let byDay = Dictionary(grouping: rows, by: \.date)
        let td = today()
        let style = Moon.tideStyle(st.boat)
        let boatName = st.boat?.s("name") ?? ""
        let cells: [Int] = Array(repeating: 0, count: lead) + Array(1...last)
        let padded = cells + Array(repeating: 0, count: (7 - cells.count % 7) % 7)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // 머리 — 달 넘기기 · 오늘
                HStack(spacing: 0) {
                    Button { move(-1) } label: { Text("‹").font(.system(size: 26)).foregroundStyle(sem.text).frame(width: 44, height: 44) }
                    Text(Cal.title(Y, M)).font(.system(size: 19, weight: .heavy)).foregroundStyle(th).lineLimit(1)
                    Button { move(1) } label: { Text("›").font(.system(size: 26)).foregroundStyle(sem.text).frame(width: 44, height: 44) }
                    Spacer()
                    Button(I18n.t("오늘")) { ym = String(td.prefix(7)); sel = td }.buttonStyle(.bordered)
                }.padding(.leading, 6).padding(.trailing, 14).padding(.top, 6)
                // ★ 옆으로 밀어 달 넘기기 (옛 앱 4.107) — 왼쪽으로 밀면 다음 달, 오른쪽으로 밀면 지난 달.
                //   세로로 더 많이 움직였거나 느리게 끈 것(0.7초 넘게)은 넘기지 않는다.
                VStack(spacing: 1) {
                    HStack(spacing: 1) {
                        ForEach(Array(Cal.dow().enumerated()), id: \.offset) { i, n in
                            let w = Cal.dowReal(i)
                            Text(n).font(.system(size: 11, weight: .bold)).foregroundStyle(w == 0 ? sun : w == 6 ? sat : sem.muted)
                                .frame(maxWidth: .infinity).padding(.vertical, 5).background(sem.bg)
                        }
                    }
                    ForEach(0..<(padded.count / 7), id: \.self) { wk in
                        HStack(spacing: 1) {
                            ForEach(0..<7, id: \.self) { col in
                                let d = padded[wk * 7 + col]
                                if d == 0 { Rectangle().fill(bd2.opacity(0.35)).frame(maxWidth: .infinity, minHeight: 82, maxHeight: .infinity) }
                                else {
                                    let ds = ym + String(format: "-%02d", d)
                                    let w = Cal.dowReal(col)
                                    let its = byDay[ds] ?? []
                                    VStack(spacing: 0) {
                                        if ds == td {
                                            Text("\(d)").font(.system(size: 13, weight: .bold)).foregroundStyle(sem.bg).frame(width: 21, height: 21).background(Circle().fill(th))
                                        } else {
                                            Text("\(d)").font(.system(size: 13, weight: .bold)).foregroundStyle(w == 0 ? sun : w == 6 ? sat : sem.text).frame(maxWidth: .infinity)
                                        }
                                        Text(Moon.tideName(ds, style)).font(.system(size: 9)).foregroundStyle(OldColor.of(0x6E8497, look)).lineLimit(1)
                                            .frame(maxWidth: .infinity, minHeight: 12)
                                        ForEach(Array(its.prefix(2).enumerated()), id: \.offset) { _, r in
                                            HStack(spacing: 0) {
                                                Rectangle().fill(OldColor.of(Cal.KINDS[r.kind]!.0, look)).frame(width: 3)
                                                Text(r.title).font(.system(size: 9.5)).foregroundStyle(sem.text).lineLimit(1).padding(.horizontal, 3).padding(.vertical, 1)
                                                Spacer(minLength: 0)
                                            }.background(sf2).clipShape(RoundedRectangle(cornerRadius: 2)).padding(.horizontal, 1).padding(.top, 1.5)
                                        }
                                        if its.count > 2 {
                                            Text(I18n.tsub("{n}건 더", ["n": its.count - 2])).font(.system(size: 9)).foregroundStyle(sem.muted)
                                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).padding(.vertical, 1)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 2).padding(.top, 3).padding(.bottom, 4)
                                    .frame(maxWidth: .infinity, minHeight: 82, maxHeight: .infinity, alignment: .top)
                                    .background(ds == sel ? acs : sem.bg)
                                    .contentShape(Rectangle())
                                    .onTapGesture { sel = (sel == ds) ? "" : ds }
                                }
                            }
                        }.fixedSize(horizontal: false, vertical: true)
                    }
                }
                .background(bd2)
                .simultaneousGesture(DragGesture(minimumDistance: 10)
                    .onChanged { v in if v.translation == .zero || t0.timeIntervalSinceNow < -5 { t0 = Date() } }
                    .onEnded { v in
                        let dx = v.translation.width, dy = v.translation.height
                        let ms = -t0.timeIntervalSinceNow * 1000; t0 = .distantPast
                        if abs(dx) < 55 || abs(dx) < abs(dy) * 1.6 || ms > 700 { return }
                        move(dx < 0 ? 1 : -1)
                    })
                // ★ 내보내기는 표 아래 제 줄에 둔다 (머리줄에 두면 좁은 화면에서 달 이름 위로 겹친다)
                HStack(spacing: 9) {
                    Button(I18n.t("달력 파일 내보내기")) {
                        let err = Cal.saveFile("baetnil-\(ym).ics", Cal.ics(rows, boatName))
                        if !err.isEmpty { Say.tell(I18n.t("파일로 저장하지 못했습니다.") + "\n\n" + err, kind: "bad") }
                        else { Say.tell(I18n.t("구글 · 아이폰 캘린더에 추가할 수 있습니다"), kind: "good") }
                    }.buttonStyle(.bordered)
                    Text(I18n.t("구글 · 아이폰 캘린더에 추가할 수 있습니다")).font(.system(size: 11)).foregroundStyle(sem.muted)
                }.padding(.horizontal, 14).padding(.top, 12)
                // 고른 날 — 그 날 것을 다 펼치고, 새로 만드는 길을 둔다
                if !sel.isEmpty {
                    let its = byDay[sel] ?? []
                    let nm = Moon.tideName(sel, style), mark = Moon.tideMark(sel, style), sd = Cal.dowName(sel)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 7) {
                            Text(sel + (sd.isEmpty ? "" : " (\(sd))")).font(.system(size: 16, weight: .heavy)).foregroundStyle(th)
                            if !nm.isEmpty { Text(nm).font(.system(size: 12)).padding(.horizontal, 8).padding(.vertical, 2).overlay(Capsule().stroke(bd)) }
                            if !mark.isEmpty { Text(mark).font(.system(size: 12)).foregroundStyle(th).padding(.horizontal, 8).padding(.vertical, 2).background(Capsule().fill(acs)) }
                        }.padding(.bottom, 8)
                        if its.isEmpty { Text(I18n.t("이 날짜에 추가")).font(.system(size: 13)).foregroundStyle(sem.muted).padding(.vertical, 8).padding(.horizontal, 2) }
                        ForEach(Array(its.enumerated()), id: \.offset) { _, r in
                            Rectangle().fill(bd2).frame(height: 1)
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 2).fill(OldColor.of(Cal.KINDS[r.kind]!.0, look)).frame(width: 3, height: 17)
                                Text(I18n.t(Cal.KINDS[r.kind]!.1)).font(.system(size: 11)).foregroundStyle(sem.muted).frame(minWidth: 52, alignment: .leading)
                                if !r.time.isEmpty { Text(Cal.hm(r.time)).font(.system(size: 12).monospacedDigit()).foregroundStyle(th) }
                                Text(r.title).font(.system(size: 14)).foregroundStyle(sem.text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                Button { Cal.phone(r, boatName) } label: {
                                    Text(I18n.t("달력에 추가")).font(.system(size: 11)).foregroundStyle(sem.muted).padding(.horizontal, 9).padding(.vertical, 4)
                                        .frame(minHeight: 30).overlay(RoundedRectangle(cornerRadius: 12).stroke(bd))
                                }.buttonStyle(.borderless)
                            }
                            .padding(.vertical, 9).padding(.horizontal, 2).contentShape(Rectangle())
                            .onTapGesture { go(r) }
                        }
                        if !st.locked {
                            HStack(spacing: 7) {
                                ForEach([("plan", "+ 예정"), ("mlog", "+ 정비수첩"), ("repair", "+ 고장"), ("sched", "+ 일정")], id: \.0) { k, l in
                                    Button(I18n.t(l)) { add(k) }.buttonStyle(.bordered)
                                }
                            }.padding(.top, 10)
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 15).fill(sf))
                    .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 20)
                } else if rows.isEmpty {
                    Text(I18n.t("이 달에는 아무것도 없습니다")).font(.system(size: 13)).foregroundStyle(sem.muted).padding(16)
                }
            }
        }
        .onAppear { watch() }
        .onChange(of: st.cur) { _ in watch() }
        .sheet(item: $open) { o in RecEditView(k: o.k, start: o.o, isNew: o.isNew, locked: st.locked) { open = nil } }
    }
}
