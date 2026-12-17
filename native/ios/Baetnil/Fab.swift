import SwiftUI

// ── 옛 앱 .fab · paintFab · fabTap · fabRun — 오른쪽 아래 떠 있는 「+」 단추 하나
//   · 할 일이 하나면 누르는 대로 바로 한다. 둘 이상이면 펼쳐서(뒤 바탕 #000a) 고르게 한다.
//   · 펼친 줄은 위로 쌓이므로 거꾸로 그린다 — 첫째 할 일이 단추에 제일 가깝게 (엄지가 먼저 닿는 자리)
//   · 「이 화면에서 새로 쓰는 것」은 화면이 .fabActs([...]) 로 알린다. Shell 이 탭줄 바로 위에 그린다 (옛 fabActs — 문 하나)
//   · 보기 전용(잠금)이면 화면이 빈 목록을 알린다 — 옛 fabActs 의 if(!unlocked) return []
//   · 앞에 뜬 창(시트 · 전체 화면)에서는 알림이 올라오지 않으니 단추도 없다 — 옛 fabBlocked
struct FabAct {
    let label: String
    let run: @MainActor () -> Void
}

struct FabKey: PreferenceKey {
    static var defaultValue: [FabAct] { [] }
    static func reduce(value: inout [FabAct], nextValue: () -> [FabAct]) {
        let n = nextValue()
        if !n.isEmpty { value = n }
    }
}

extension View {
    func fabActs(_ acts: [FabAct]) -> some View { preference(key: FabKey.self, value: acts) }
}

struct OldFab: View {
    let acts: [FabAct]
    @State private var open = false

    var body: some View {
        let s = Sem.cur
        let wide = open && acts.count > 1
        // .fab{background:var(--ac);color:var(--acd)} — 노을 #08131F · 검정 #010101 · 밝은 #EDF1F6
        let onAc = s.dark ? (s.bg == Sem.black.bg ? Color(hex: 0x010101) : Color(hex: 0x08131F)) : Color(hex: 0xEDF1F6)
        ZStack(alignment: .bottomTrailing) {
            if wide {
                // .fabscrim{background:#000a}
                Color.black.opacity(0.667).contentShape(Rectangle()).onTapGesture { open = false }
                // .fabwrap{bottom: 16 + 56 + 12; gap:10px} · .fabitem{height:44px;padding:0 18px;border-radius:22px;font-size:14px;font-weight:700}
                VStack(alignment: .trailing, spacing: 10) {
                    ForEach(Array(acts.enumerated().reversed()), id: \.offset) { _, a in
                        Button { open = false; a.run() } label: {
                            Text(I18n.t(a.label)).font(.system(size: 14, weight: .bold)).lineLimit(1)
                                .foregroundStyle(s.text)
                                .padding(.horizontal, 18).frame(height: 44)
                                .background(Capsule().fill(MiniStyle.sf2(s)))
                                .overlay(Capsule().stroke(s.line, lineWidth: 1))
                                .shadow(color: .black.opacity(0.47), radius: 6, y: 4)
                        }.buttonStyle(.plain)
                    }
                }.padding(.trailing, 16).padding(.bottom, 84)
            }
            if !acts.isEmpty {
                // .fab{width:56px;height:56px;border-radius:28px;font-size:30px;font-weight:300;box-shadow:0 6px 18px #0009}
                // .fab.open i{transform:rotate(45deg)} — 펼치면 + 가 × 로 돈다
                Button { if acts.count == 1 { acts[0].run() } else { open.toggle() } } label: {
                    Text("+").font(.system(size: 30, weight: .light))
                        .rotationEffect(.degrees(wide ? 45 : 0))
                        .foregroundStyle(onAc)
                        .frame(width: 56, height: 56)
                        .background(Circle().fill(s.accent))
                        .shadow(color: .black.opacity(0.6), radius: 9, y: 6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(I18n.t(acts.count == 1 ? acts[0].label : "새로 쓰기"))
                .padding(16)
                .animation(.easeOut(duration: 0.16), value: wide)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .onChange(of: acts.map(\.label)) { _ in open = false }     // 화면이 바뀌면 접는다
    }
}
