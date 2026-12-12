import Foundation

// ★ 이름은 뜻이 아니라 소리다 — 옛 앱 koSyl · romanKo · kanaKo · cyrKo · nameSound · nameFor 를 한 줄도 안 바꾸고 옮긴 것 (옛 앱 4.100)
//   · 한국어로 보면 한글 그대로. 다른 말로 보면 그 나라 글자로 소리를 적는다.
//   · 영어: 문화체육관광부 고시 「국어의 로마자 표기법」(전사법) · 일본어: 가타카나 · 러시아어: 콘체비치
//   · 기계 번역은 안 쓴다. 소리 바뀜(자음접변)은 koSyl 한 곳에서만 한다. 안드로이드 Names.kt 와 같다.
enum Names {
    private static let RM_ON = ["g","kk","n","d","tt","r","m","b","pp","s","ss","","j","jj","ch","k","t","p","h"]
    private static let RM_VW = ["a","ae","ya","yae","eo","e","yeo","ye","o","wa","wae","oe","yo","u","wo","we","wi","yu","eu","ui","i"]
    private static let RM_END = ["","k","k","k","n","n","n","t","l","k","m","p","l","l","l","l","m","p","p","t","t","ng","t","t","k","t","p","t"]
    private static let RM_LNK: [[String]] = [["",""],["","g"],["","kk"],["k","s"],["","n"],["n","j"],["n",""],["","d"],["","r"],
        ["l","g"],["l","m"],["l","b"],["l","s"],["l","t"],["l","p"],["l",""],["","m"],
        ["","b"],["p","s"],["","s"],["","ss"],["ng",""],["","j"],["","ch"],["","k"],
        ["","t"],["","p"],["",""]]
    private static let RM_K = [1,2,3,9,24]
    private static let RM_T = [7,19,20,22,23,25,27]
    private static let RM_P = [11,14,17,18,26]

    final class Syl {
        let raw: String?
        var o: Int
        let v: Int
        var f: Int
        var link: [String]? = nil
        var ll = false
        var moved: String? = nil
        init(_ raw: String?, _ o: Int = 0, _ v: Int = 0, _ f: Int = 0) { self.raw = raw; self.o = o; self.v = v; self.f = f }
    }

    static func koSyl(_ str: String?) -> [Syl] {
        var syl: [Syl] = []
        for u in (str ?? "").unicodeScalars {
            let c = Int(u.value) - 0xAC00
            if c < 0 || c > 11171 { syl.append(Syl(String(u))) }
            else { syl.append(Syl(nil, c / 588, (c % 588) / 28, c % 28)) }
        }
        if syl.count < 2 { return syl }
        for i in 0..<(syl.count - 1) {
            let a = syl[i]
            let b = syl[i + 1]
            if a.raw != nil || b.raw != nil { continue }
            if b.o == 11 { if a.f != 0 { a.link = RM_LNK[a.f] }; continue }       // 이어 적기
            if a.f == 8 && b.o == 2 { b.o = 5; b.ll = true; continue }            // ㄹ + ㄴ → ㄹㄹ
            if a.f == 4 && b.o == 5 { a.f = 8; b.ll = true; continue }            // ㄴ + ㄹ → ㄹㄹ
            if a.f == 8 && b.o == 5 { b.ll = true; continue }                     // ㄹ + ㄹ
            if b.o == 5 {
                if RM_K.contains(a.f) { a.f = 21; b.o = 2; continue }
                if RM_P.contains(a.f) { a.f = 16; b.o = 2; continue }
                if a.f == 21 || a.f == 16 { b.o = 2; continue }
            }
            if b.o == 2 || b.o == 6 {
                if RM_K.contains(a.f) { a.f = 21; continue }
                if RM_T.contains(a.f) { a.f = 4; continue }
                if RM_P.contains(a.f) { a.f = 16; continue }
            }
        }
        return syl
    }
    static func hasHangul(_ s: String?) -> Bool { (s ?? "").unicodeScalars.contains { $0.value >= 0xAC00 && $0.value <= 0xD7A3 } }

    private static func cap(_ s: String) -> String { s.isEmpty ? "" : s.prefix(1).uppercased() + s.dropFirst() }

    static func romanKo(_ str: String?) -> String {
        let syl = koSyl(str)
        var out = ""
        for i in syl.indices {
            let a = syl[i]
            if let r = a.raw { out += r; continue }
            out += (a.moved ?? (a.ll ? "l" : RM_ON[a.o])) + RM_VW[a.v]
            if let lk = a.link { out += lk[0]; syl[i + 1].moved = lk[1] } else { out += RM_END[a.f] }
        }
        return cap(out)
    }

    private static let KN_VP: [[String]] = [["","a"],["","e"],["y","a"],["y","e"],["","o"],["","e"],["y","o"],["y","e"],
        ["","o"],["w","a"],["w","e"],["w","e"],["y","o"],["","u"],["w","o"],["w","e"],
        ["w","i"],["y","u"],["","u"],["w","i"],["","i"]]
    private static let KN_C: [String: [[String]]] = [
        "g": [["カ","キ","ク","ケ","コ"], ["ガ","ギ","グ","ゲ","ゴ"]],
        "kk": [["ッカ","ッキ","ック","ッケ","ッコ"], ["ッカ","ッキ","ック","ッケ","ッコ"]],
        "n": [["ナ","ニ","ヌ","ネ","ノ"], ["ナ","ニ","ヌ","ネ","ノ"]],
        "d": [["タ","チ","トゥ","テ","ト"], ["ダ","ヂ","ドゥ","デ","ド"]],
        "tt": [["ッタ","ッチ","ットゥ","ッテ","ット"], ["ッタ","ッチ","ットゥ","ッテ","ット"]],
        "r": [["ラ","リ","ル","レ","ロ"], ["ラ","リ","ル","レ","ロ"]],
        "m": [["マ","ミ","ム","メ","モ"], ["マ","ミ","ム","メ","モ"]],
        "b": [["パ","ピ","プ","ペ","ポ"], ["バ","ビ","ブ","ベ","ボ"]],
        "pp": [["ッパ","ッピ","ップ","ッペ","ッポ"], ["ッパ","ッピ","ップ","ッペ","ッポ"]],
        "s": [["サ","シ","ス","セ","ソ"], ["サ","シ","ス","セ","ソ"]],
        "ss": [["ッサ","ッシ","ッス","ッセ","ッソ"], ["ッサ","ッシ","ッス","ッセ","ッソ"]],
        "": [["ア","イ","ウ","エ","オ"], ["ア","イ","ウ","エ","オ"]],
        "j": [["チャ","チ","チュ","チェ","チョ"], ["ジャ","ジ","ジュ","ジェ","ジョ"]],
        "jj": [["ッチャ","ッチ","ッチュ","ッチェ","ッチョ"], ["ッチャ","ッチ","ッチュ","ッチェ","ッチョ"]],
        "ch": [["チャ","チ","チュ","チェ","チョ"], ["チャ","チ","チュ","チェ","チョ"]],
        "k": [["カ","キ","ク","ケ","コ"], ["カ","キ","ク","ケ","コ"]],
        "t": [["タ","チ","トゥ","テ","ト"], ["タ","チ","トゥ","テ","ト"]],
        "p": [["パ","ピ","プ","ペ","ポ"], ["パ","ピ","プ","ペ","ポ"]],
        "h": [["ハ","ヒ","フ","ヘ","ホ"], ["ハ","ヒ","フ","ヘ","ホ"]]]
    private static let KN_BASE = ["a": 0, "i": 1, "u": 2, "e": 3, "o": 4]
    private static let KN_Y = ["a": "ャ", "u": "ュ", "o": "ョ", "e": "ェ", "i": ""]
    private static let KN_W = ["a": "ァ", "i": "ィ", "u": "ゥ", "e": "ェ", "o": "ォ"]
    private static let KN_PLAIN = ["a": "ヤ", "u": "ユ", "o": "ヨ", "e": "イェ", "i": "イ"]
    private static let KN_STAY = ["": "", "k": "ク", "l": "ル", "n": "ン", "ng": "ン", "p": "プ", "t": "ッ", "m": "ム"]
    private static let KN_END = ["","ク","ク","ク","ン","ン","ン","ッ","ル","ク","ム","プ","ル","ル","ル","ル","ム","プ","プ","ッ","ッ","ン","ッ","ッ","ク","ッ","プ","ッ"]

    static func kanaKo(_ str: String?) -> String {
        let syl = koSyl(str)
        var out = ""
        var first = true
        for i in syl.indices {
            let a = syl[i]
            if let r = a.raw { out += r; if !r.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { first = false }; continue }
            let on = a.moved ?? (a.ll ? "r" : RM_ON[a.o])
            let row = KN_C[on] ?? KN_C[""]!
            let set = row[first ? 0 : 1]
            let gl = KN_VP[a.v][0]
            let base = KN_VP[a.v][1]
            if gl == "y" { out += on == "" ? (KN_PLAIN[base] ?? "") : set[1] + (KN_Y[base] ?? "") }
            else if gl == "w" { out += on == "" ? (base == "a" ? "ワ" : "ウ" + (KN_W[base] ?? "")) : set[2] + (KN_W[base] ?? "") }
            else { out += set[KN_BASE[base] ?? 0] }
            if let lk = a.link { syl[i + 1].moved = lk[1]; out += KN_STAY[lk[0]] ?? "" } else { out += KN_END[a.f] }
            first = false
        }
        return out
    }

    private static let CY_ON_A = ["к","кк","н","т","тт","р","м","п","пп","с","сс","","ч","чч","чх","кх","тх","пх","х"]
    private static let CY_ON_M = ["г","кк","н","д","тт","р","м","б","пп","с","сс","","дж","чч","чх","кх","тх","пх","х"]
    private static let CY_V = ["а","э","я","е","о","е","ё","е","о","ва","вэ","ве","ё","у","во","ве","ви","ю","ы","ый","и"]
    private static let CY_STAY = ["": "", "k": "к", "l": "ль", "n": "н", "ng": "нъ", "p": "п", "t": "т", "m": "м"]
    private static let CY_END = ["","к","к","к","н","н","н","т","ль","к","м","п","ль","ль","ль","ль","м","п","п","т","т","н","т","т","к","т","п","т"]

    static func cyrKo(_ str: String?) -> String {
        let syl = koSyl(str)
        var out = ""
        var first = true
        for i in syl.indices {
            let a = syl[i]
            let b: Syl? = i + 1 < syl.count ? syl[i + 1] : nil
            if let r = a.raw { out += r; if !r.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { first = false }; continue }
            if a.ll { out += "л" + CY_V[a.v] }          // ㄹㄹ 은 лл (신라 → Силла)
            else {
                let idx = RM_ON.firstIndex(of: a.moved ?? RM_ON[a.o]) ?? 11
                out += (first ? CY_ON_A : CY_ON_M)[idx] + CY_V[a.v]
            }
            if let lk = a.link { syl[i + 1].moved = lk[1]; out += CY_STAY[lk[0]] ?? "" }
            else if let b, b.raw == nil, b.ll, a.f == 8 { out += "л" }
            else { out += CY_END[a.f] }
            first = false
        }
        return cap(out)
    }

    // 이름 뒤에 붙는 보통명사만 사전을 지나게 한다 (옛 앱 NAME_WORD)
    private static let NAME_WORD = ["요트계류시설","요트계류장","계류시설","요트마리나","어촌마리나역","요트경기장","해양아카데미","수상레포츠타운",
        "레포츠타운","레포츠센터","요트학교","마리나호텔","마리나","리조트","항만구역"]

    static func nameSound(_ w: String, _ lang: String) -> String {
        switch lang { case "ja": return kanaKo(w); case "ru": return cyrKo(w); default: return romanKo(w) }
    }

    /// 보는 사람 말로 낼 이름 — 고르는 곳은 여기 하나다
    static func nameFor(_ v: String?) -> String {
        let k = v ?? ""
        if k.isEmpty { return "" }
        let lang = I18n.lang()
        if lang == "ko" { return k }
        let parts: [String] = k.split(whereSeparator: { $0.isWhitespace }).map { sub in
            let w = String(sub)
            if !hasHangul(w) { return w }
            if NAME_WORD.contains(w) { return I18n.t(w) }
            let s = nameSound(w, lang)
            return s.isEmpty ? w : s
        }
        return parts.filter { !$0.isEmpty }.joined(separator: lang == "ja" ? "" : " ")
    }
}
