import Foundation

/*
 * ★ 9 — 할 일 배정 (옛 앱 taskItem · assignTask · taskOwnerName · openTasksOf · myTasks · taskCount 그대로)
 *   정기점검과 체크리스트 항목에 담당자(who)를 붙인다. 기한과 주기는 정기점검의 것을 그대로 쓴다.
 *   안드로이드 Tasks.kt 와 같다.
 */
struct TaskItem: Identifiable {
    let kind: String
    let id: String
    let who: String
    let name: String
    let grp: String
    let late: Bool
    let days: Int?
    let next: Date?
}

@MainActor
enum Tasks {
    private static func members(_ b: J?) -> [String: Any] { b?.o["members"] as? [String: Any] ?? [:] }

    // 이 배의 구성원에게만 맡길 수 있다 (옛 앱 assignTask) — 고친 기록을 돌려준다
    static func assign(_ b: J?, _ it: J, _ uid: String) -> J? {
        if !uid.isEmpty && members(b)[uid] == nil {
            Say.tell(t("이 배의 구성원에게만 맡길 수 있습니다"))
            return nil
        }
        return it.with(["who": uid])
    }
    static func ownerName(_ b: J?, _ uid: String?) -> String {
        guard let uid, !uid.isEmpty else { return "" }
        let n = Val.str((b?.o["memberNames"] as? [String: Any])?[uid])
        if !n.isEmpty { return n }
        return members(b)[uid] != nil ? t("이름 미등록") : t("나간 사람")
    }
    // 한 사람이 맡은 것들. 정기점검은 기한이 지났는지도 함께 준다. 아무도 안 맡은 것을 세려면 uid 를 빈 문자열로.
    static func openOf(_ uid: String, _ maint: [J], _ checkt: [J], _ vr: Logic.VR) -> [TaskItem] {
        var out: [TaskItem] = []
        for m in maint where (m.s("typ") ?? "").isEmpty && (m.s("who") ?? "") == uid {
            let st = Logic.mStatus(m, vr)
            out.append(TaskItem(kind: "maint", id: m.id, who: m.s("who") ?? "", name: m.s("name") ?? "", grp: m.s("grp") ?? "",
                                late: st.days != nil && st.days! < 0, days: st.days, next: st.next))
        }
        for c in checkt where c.s("typ") != "list" && (c.s("who") ?? "") == uid {
            out.append(TaskItem(kind: "check", id: c.id, who: c.s("who") ?? "", name: c.s("label") ?? "", grp: "", late: false, days: nil, next: nil))
        }
        // 기한 지난 것을 앞으로
        return out.enumerated().sorted { a, c in
            if a.element.late != c.element.late { return a.element.late }
            let x = a.element.days ?? 9999, y = c.element.days ?? 9999
            return x != y ? x < y : a.offset < c.offset
        }.map { $0.element }
    }
    static func mine(_ maint: [J], _ checkt: [J], _ vr: Logic.VR) -> [TaskItem] {
        let me = Me.uid()
        if me.isEmpty { return [] }
        return openOf(me, maint, checkt, vr)
    }
}
