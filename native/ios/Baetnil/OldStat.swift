import SwiftUI

// ── 옛 앱 .statrow · .stat — 계기 숫자 (안드로이드 OldStat.kt 와 같다)
//   요트 계기판처럼 크고 가늘게, 상자 없이 가는 선으로만 나눈다.
//   .stat b{31px; weight 250} · b.sl{24px} · b small{.48em} · span{9.5px; weight 600; var(--td); letter-spacing .16em}
//   .stat.tapstat b — 밑줄(#2a5a8a) · pickstat ▾ · i.mine 「직접 입력」(#E8B33C) · .statsub
struct OldStatCell {
    let big: String; let label: String
    var dur = false; var sl = false; var tap = false; var caret = false; var mine = false; var sub = ""
    var onTap: (() -> Void)? = nil
}

// 옛 statDur — 숫자 뒤에 붙은 단위(시간 · 분 · h …)는 작게
func statDurText(_ s: String, _ size: CGFloat) -> Text {
    guard let re = try? NSRegularExpression(pattern: "(\\d+(?:\\.\\d+)?)\\s*([^\\d\\s.][^\\d\\s]*)") else { return Text(s) }
    let ns = s as NSString
    var out = Text("")
    var last = 0
    for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
        out = out + Text(ns.substring(with: NSRange(location: last, length: m.range.location - last)))
        out = out + Text(ns.substring(with: m.range(at: 1)))
        out = out + Text("\u{200A}" + ns.substring(with: m.range(at: 2)) + "\u{2009}").font(.system(size: size * 0.48, weight: .medium))
        last = m.range.location + m.range.length
    }
    return out + Text(ns.substring(from: last))
}

struct OldStatRow: View {
    let cells: [OldStatCell]
    @ObservedObject private var st = Store.shared
    var body: some View {
        let look = st.theme
        let bd = OldColor.of(0xFFFFFF, 0.055, look)     // 옛 마지막 규칙 .statrow · .stat+.stat::before — rgba(255,255,255,.055)
        let th = OldColor.of(0xF1F7FC, look), td = OldColor.of(0x6B8298, look)
        let ul = OldColor.of(0x2A5A8A, look), yel = OldColor.of(0xE8B33C, look)
        HStack(spacing: 0) {
            ForEach(Array(cells.enumerated()), id: \.offset) { i, c in
                let size: CGFloat = c.sl ? 24 : 31
                VStack(spacing: 0) {
                    (c.dur ? statDurText(c.big, size) : Text(c.big))
                        .font(.system(size: size, weight: .light)).foregroundStyle(th).kerning(-0.03 * size)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .overlay(alignment: .bottom) { if c.tap { Rectangle().fill(ul).frame(height: 1).offset(y: 4) } }
                    (Text(c.label) + (c.caret ? Text(" ▾").foregroundColor(td.opacity(0.7)) : Text("")))
                        .font(.system(size: 9.5, weight: .semibold)).kerning(0.16 * 9.5).foregroundStyle(td)
                        .multilineTextAlignment(.center).lineLimit(c.caret ? 1 : 2).padding(.top, 7)
                    if c.mine { Text(I18n.t("직접 입력")).font(.system(size: 10.5)).foregroundStyle(yel).padding(.top, 2) }
                    if !c.sub.isEmpty {
                        Text(c.sub).font(.system(size: 10, weight: .semibold)).kerning(0.04 * 10).foregroundStyle(td.opacity(0.8))
                            .lineLimit(1).padding(.top, 3)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 4).padding(.top, 16).padding(.bottom, 15)
                .overlay(alignment: .leading) { if i > 0 { Rectangle().fill(bd).frame(width: 1).padding(.vertical, 16) } }
                .contentShape(Rectangle())
                .onTapGesture { c.onTap?() }
            }
        }
        .overlay(alignment: .top) { Rectangle().fill(bd).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(bd).frame(height: 1) }
        .padding(.top, 16).padding(.bottom, 6)
    }
}
