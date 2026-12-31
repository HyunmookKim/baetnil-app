import SwiftUI

// ★ 약관 및 정책 — 옛 앱 openLegal 그대로 (이용약관 · 개인정보처리방침 · 위치정보 이용약관, 위치정보 동의 · 철회).
//   글은 ci/legal-extract.js 가 빌드 때 옛 앱 LEGAL_DOCS 를 legalText 로 말마다 다 채워 뽑은 i18n/legal.json (손으로 옮겨 적지 않는다).
//   ★ 법이 「앱 안에서 언제든 볼 수 있게」 하라는 것이다. 첫 화면 · 설정 › 앱 › 약관 · 개인정보 두 곳에서 연다. 안드로이드 Legal.kt 와 같다.
enum LegalDocs {
    nonisolated(unsafe) private static let raw: [String: Any] = {
        guard let u = Bundle.main.url(forResource: "legal", withExtension: "json", subdirectory: "i18n"),
              let d = try? Data(contentsOf: u), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return o
    }()
    static var keys: [String] { raw["keys"] as? [String] ?? [] }
    /// 옛 앱 legalSet — 고른 말의 판, 없으면 한국어(정본)
    static func doc(_ k: String, _ lang: String) -> (title: String, body: String) {
        let d = ((raw[lang] as? [String: Any])?[k] as? [String: Any]) ?? ((raw["ko"] as? [String: Any])?[k] as? [String: Any]) ?? [:]
        return (d["title"] as? String ?? "", d["body"] as? String ?? "")
    }
    /// 옛 앱 .replace(/\*\*([^*\n]+)\*\*/g, '<b>$1</b>') — 본문의 **굵게**
    static func bold(_ s: String) -> AttributedString {
        var out = AttributedString()
        var rest = Substring(s)
        while let a = rest.range(of: "**") {
            let after = rest[a.upperBound...]
            guard let b = after.range(of: "**") else { break }
            let inner = after[..<b.lowerBound]
            if inner.isEmpty || inner.contains("*") || inner.contains("\n") {
                out += AttributedString(String(rest[..<a.upperBound])); rest = after; continue
            }
            out += AttributedString(String(rest[..<a.lowerBound]))
            var bd = AttributedString(String(inner)); bd.font = .bt(size: 14.5, weight: .bold)
            out += bd
            rest = after[b.upperBound...]
        }
        out += AttributedString(String(rest))
        return out
    }
}

struct LegalView: View {
    @State private var key: String
    @State private var on = Loc.ok()
    private let lang = I18n.lang()
    init(_ start: String = "terms") { _key = State(initialValue: LegalDocs.keys.contains(start) ? start : "terms") }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // 옛 .subrow(사이 8 · 안 12 20 0) .tab — .subrow button 15px 450(고른 것 550) · 글 var(--tm), 고른 것 var(--th) · 바탕은 .tab
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(LegalDocs.keys, id: \.self) { k in
                            Button(LegalDocs.doc(k, lang).title) { key = k }
                                .buttonStyle(OldTab(on: k == key, look: Store.shared.theme, size: 15, fg: 0x8AA0B4, onFg: 0xF1F7FC))
                        }
                    }.padding(.horizontal, 20).padding(.top, 12)
                }
                // 옛 .postbody{#dfe8f2 · 14.5px} + 줄 1.65 · padding 12
                Text(LegalDocs.bold(LegalDocs.doc(key, lang).body))
                    .font(.bt(size: 14.5)).lineSpacing(14.5 * 0.65 - 3).foregroundStyle(OldColor.of(0xDFE8F2, Store.shared.theme))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    .textSelection(.enabled)
                if key == "location" {
                    // 옛 앱 .lgnote — 지금 동의 상태와 동의 · 철회 단추 (법 제24조 제1항 제1호)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(Login.user == nil ? I18n.t("현재 위치는 로그인하신 분만 사용할 수 있습니다.")
                             : on ? I18n.t("지금은 위치정보 수집에 동의하신 상태입니다.")
                             : I18n.t("현재 동의하지 않으신 상태이므로 위치정보를 수집하지 않습니다."))
                        if on {
                            Button { Task { await toggle() } } label: { Text(I18n.t("위치정보 수집 동의 철회")).frame(maxWidth: .infinity) }.buttonStyle(.warn)
                        } else {
                            Button { Task { await toggle() } } label: { Text(I18n.t("위치정보 수집에 동의하기")).frame(maxWidth: .infinity) }.buttonStyle(.ok)
                        }
                    }
                    // 옛 .lgnote{margin 10 12; padding 11 12; 테두리 var(--bd); 모서리 10; 바탕 var(--sf); 14px; 줄 1.65}
                    .font(.bt(size: 14)).foregroundStyle(Sem.cur.text)
                    .padding(.horizontal, 12).padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Sem.cur.card))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Sem.cur.line, lineWidth: 1))
                    .padding(.horizontal, 12).padding(.vertical, 10)
                }
                Spacer().frame(height: 24)
            }.padding(.horizontal, 20).padding(.top, 14)   // 옛 #mrPanel.full 안 여백 14px 20px
        }
        .navigationTitle(I18n.t("약관 및 정책"))
        .navigationBarTitleDisplayMode(.inline)
    }

    // 옛 lgToggleConsent
    private func toggle() async {
        if Loc.ok() {
            guard await Say.ask(I18n.t("위치정보 수집 동의를 철회할까요?\n\n철회하면 「지금 여기」, 현재 위치 날씨 등의 기능을 사용할 수 없습니다.\n이미 저장된 좌표는 그대로 남습니다. 항해 기록에서 따로 삭제하실 수 있습니다."),
                                ok: I18n.t("철회"), warn: true) else { return }
            Loc.set(false)
        } else {
            if Login.user == nil { Say.tell(I18n.t("현재 위치는 로그인하신 분만 사용할 수 있습니다.")); return }
            Loc.set(true)
        }
        on = Loc.ok()
    }
}
