package kr.baetnil.app.data

import kr.baetnil.app.I18n
import kr.baetnil.app.t

// ★ 이름은 뜻이 아니라 소리다 — 옛 앱 koSyl · romanKo · kanaKo · cyrKo · nameSound · nameFor 를 한 줄도 안 바꾸고 옮긴 것 (옛 앱 4.100)
//   · 한국어로 보면 한글 그대로. 다른 말로 보면 그 나라 글자로 소리를 적는다.
//   · 영어: 문화체육관광부 고시 「국어의 로마자 표기법」(전사법) · 일본어: 가타카나 · 러시아어: 콘체비치
//   · 기계 번역은 안 쓴다. 소리 바뀜(자음접변)은 koSyl 한 곳에서만 한다.
object Names {
    private val RM_ON = listOf("g","kk","n","d","tt","r","m","b","pp","s","ss","","j","jj","ch","k","t","p","h")
    private val RM_VW = listOf("a","ae","ya","yae","eo","e","yeo","ye","o","wa","wae","oe","yo","u","wo","we","wi","yu","eu","ui","i")
    private val RM_END = listOf("","k","k","k","n","n","n","t","l","k","m","p","l","l","l","l","m","p","p","t","t","ng","t","t","k","t","p","t")
    private val RM_LNK = listOf(listOf("",""),listOf("","g"),listOf("","kk"),listOf("k","s"),listOf("","n"),listOf("n","j"),listOf("n",""),listOf("","d"),listOf("","r"),
        listOf("l","g"),listOf("l","m"),listOf("l","b"),listOf("l","s"),listOf("l","t"),listOf("l","p"),listOf("l",""),listOf("","m"),
        listOf("","b"),listOf("p","s"),listOf("","s"),listOf("","ss"),listOf("ng",""),listOf("","j"),listOf("","ch"),listOf("","k"),
        listOf("","t"),listOf("","p"),listOf("",""))
    private val RM_K = listOf(1,2,3,9,24); private val RM_T = listOf(7,19,20,22,23,25,27); private val RM_P = listOf(11,14,17,18,26)

    class Syl(val raw: String?, var o: Int = 0, val v: Int = 0, var f: Int = 0) { var link: List<String>? = null; var ll = false; var moved: String? = null }

    fun koSyl(str: String?): List<Syl> {
        val syl = ArrayList<Syl>()
        (str ?: "").codePoints().forEach { cp ->
            val c = cp - 0xAC00
            if (c < 0 || c > 11171) syl.add(Syl(String(Character.toChars(cp))))
            else syl.add(Syl(null, c / 588, (c % 588) / 28, c % 28))
        }
        for (i in 0 until syl.size - 1) {
            val a = syl[i]; val b = syl[i + 1]
            if (a.raw != null || b.raw != null) continue
            if (b.o == 11) { if (a.f != 0) a.link = RM_LNK[a.f]; continue }        // 이어 적기
            if (a.f == 8 && b.o == 2) { b.o = 5; b.ll = true; continue }           // ㄹ + ㄴ → ㄹㄹ
            if (a.f == 4 && b.o == 5) { a.f = 8; b.ll = true; continue }           // ㄴ + ㄹ → ㄹㄹ
            if (a.f == 8 && b.o == 5) { b.ll = true; continue }                    // ㄹ + ㄹ
            if (b.o == 5) {
                if (a.f in RM_K) { a.f = 21; b.o = 2; continue }
                if (a.f in RM_P) { a.f = 16; b.o = 2; continue }
                if (a.f == 21 || a.f == 16) { b.o = 2; continue }
            }
            if (b.o == 2 || b.o == 6) {
                if (a.f in RM_K) { a.f = 21; continue }
                if (a.f in RM_T) { a.f = 4; continue }
                if (a.f in RM_P) { a.f = 16; continue }
            }
        }
        return syl
    }
    fun hasHangul(s: String?) = Regex("[가-힣]").containsMatchIn(s ?: "")

    fun romanKo(str: String?): String {
        val syl = koSyl(str); val out = StringBuilder()
        for (i in syl.indices) {
            val a = syl[i]
            if (a.raw != null) { out.append(a.raw); continue }
            out.append(a.moved ?: (if (a.ll) "l" else RM_ON[a.o])).append(RM_VW[a.v])
            val lk = a.link
            if (lk != null) { out.append(lk[0]); syl[i + 1].moved = lk[1] } else out.append(RM_END[a.f])
        }
        val s = out.toString()
        return if (s.isNotEmpty()) s.substring(0, 1).uppercase() + s.substring(1) else ""
    }

    private val KN_VP = listOf(listOf("","a"),listOf("","e"),listOf("y","a"),listOf("y","e"),listOf("","o"),listOf("","e"),listOf("y","o"),listOf("y","e"),
        listOf("","o"),listOf("w","a"),listOf("w","e"),listOf("w","e"),listOf("y","o"),listOf("","u"),listOf("w","o"),listOf("w","e"),
        listOf("w","i"),listOf("y","u"),listOf("","u"),listOf("w","i"),listOf("","i"))
    private fun r(vararg a: String) = a.toList()
    private val KN_C = mapOf(
        "g" to listOf(r("カ","キ","ク","ケ","コ"), r("ガ","ギ","グ","ゲ","ゴ")),
        "kk" to listOf(r("ッカ","ッキ","ック","ッケ","ッコ"), r("ッカ","ッキ","ック","ッケ","ッコ")),
        "n" to listOf(r("ナ","ニ","ヌ","ネ","ノ"), r("ナ","ニ","ヌ","ネ","ノ")),
        "d" to listOf(r("タ","チ","トゥ","テ","ト"), r("ダ","ヂ","ドゥ","デ","ド")),
        "tt" to listOf(r("ッタ","ッチ","ットゥ","ッテ","ット"), r("ッタ","ッチ","ットゥ","ッテ","ット")),
        "r" to listOf(r("ラ","リ","ル","レ","ロ"), r("ラ","リ","ル","レ","ロ")),
        "m" to listOf(r("マ","ミ","ム","メ","モ"), r("マ","ミ","ム","メ","モ")),
        "b" to listOf(r("パ","ピ","プ","ペ","ポ"), r("バ","ビ","ブ","ベ","ボ")),
        "pp" to listOf(r("ッパ","ッピ","ップ","ッペ","ッポ"), r("ッパ","ッピ","ップ","ッペ","ッポ")),
        "s" to listOf(r("サ","シ","ス","セ","ソ"), r("サ","シ","ス","セ","ソ")),
        "ss" to listOf(r("ッサ","ッシ","ッス","ッセ","ッソ"), r("ッサ","ッシ","ッス","ッセ","ッソ")),
        "" to listOf(r("ア","イ","ウ","エ","オ"), r("ア","イ","ウ","エ","オ")),
        "j" to listOf(r("チャ","チ","チュ","チェ","チョ"), r("ジャ","ジ","ジュ","ジェ","ジョ")),
        "jj" to listOf(r("ッチャ","ッチ","ッチュ","ッチェ","ッチョ"), r("ッチャ","ッチ","ッチュ","ッチェ","ッチョ")),
        "ch" to listOf(r("チャ","チ","チュ","チェ","チョ"), r("チャ","チ","チュ","チェ","チョ")),
        "k" to listOf(r("カ","キ","ク","ケ","コ"), r("カ","キ","ク","ケ","コ")),
        "t" to listOf(r("タ","チ","トゥ","テ","ト"), r("タ","チ","トゥ","テ","ト")),
        "p" to listOf(r("パ","ピ","プ","ペ","ポ"), r("パ","ピ","プ","ペ","ポ")),
        "h" to listOf(r("ハ","ヒ","フ","ヘ","ホ"), r("ハ","ヒ","フ","ヘ","ホ")))
    private val KN_BASE = mapOf("a" to 0, "i" to 1, "u" to 2, "e" to 3, "o" to 4)
    private val KN_Y = mapOf("a" to "ャ", "u" to "ュ", "o" to "ョ", "e" to "ェ", "i" to "")
    private val KN_W = mapOf("a" to "ァ", "i" to "ィ", "u" to "ゥ", "e" to "ェ", "o" to "ォ")
    private val KN_PLAIN = mapOf("a" to "ヤ", "u" to "ユ", "o" to "ヨ", "e" to "イェ", "i" to "イ")
    private val KN_STAY = mapOf("" to "", "k" to "ク", "l" to "ル", "n" to "ン", "ng" to "ン", "p" to "プ", "t" to "ッ", "m" to "ム")
    private val KN_END = listOf("","ク","ク","ク","ン","ン","ン","ッ","ル","ク","ム","プ","ル","ル","ル","ル","ム","プ","プ","ッ","ッ","ン","ッ","ッ","ク","ッ","プ","ッ")

    fun kanaKo(str: String?): String {
        val syl = koSyl(str); val out = StringBuilder(); var first = true
        for (i in syl.indices) {
            val a = syl[i]
            if (a.raw != null) { out.append(a.raw); if (a.raw.isNotBlank()) first = false; continue }
            val on = a.moved ?: (if (a.ll) "r" else RM_ON[a.o])
            val row = KN_C[on] ?: KN_C[""]!!
            val set = row[if (first) 0 else 1]
            val gl = KN_VP[a.v][0]; val base = KN_VP[a.v][1]
            if (gl == "y") out.append(if (on == "") KN_PLAIN[base] else set[1] + (KN_Y[base] ?: ""))
            else if (gl == "w") out.append(if (on == "") (if (base == "a") "ワ" else "ウ" + (KN_W[base] ?: "")) else set[2] + (KN_W[base] ?: ""))
            else out.append(set[KN_BASE[base]!!])
            val lk = a.link
            if (lk != null) { syl[i + 1].moved = lk[1]; out.append(KN_STAY[lk[0]] ?: "") } else out.append(KN_END[a.f])
            first = false
        }
        return out.toString()
    }

    private val CY_ON_A = listOf("к","кк","н","т","тт","р","м","п","пп","с","сс","","ч","чч","чх","кх","тх","пх","х")
    private val CY_ON_M = listOf("г","кк","н","д","тт","р","м","б","пп","с","сс","","дж","чч","чх","кх","тх","пх","х")
    private val CY_V = listOf("а","э","я","е","о","е","ё","е","о","ва","вэ","ве","ё","у","во","ве","ви","ю","ы","ый","и")
    private val CY_STAY = mapOf("" to "", "k" to "к", "l" to "ль", "n" to "н", "ng" to "нъ", "p" to "п", "t" to "т", "m" to "м")
    private val CY_END = listOf("","к","к","к","н","н","н","т","ль","к","м","п","ль","ль","ль","ль","м","п","п","т","т","н","т","т","к","т","п","т")

    fun cyrKo(str: String?): String {
        val syl = koSyl(str); val out = StringBuilder(); var first = true
        for (i in syl.indices) {
            val a = syl[i]; val b = syl.getOrNull(i + 1)
            if (a.raw != null) { out.append(a.raw); if (a.raw.isNotBlank()) first = false; continue }
            if (a.ll) out.append("л").append(CY_V[a.v])          // ㄹㄹ 은 лл (신라 → Силла)
            else {
                val idx = RM_ON.indexOf(a.moved ?: RM_ON[a.o])
                out.append((if (first) CY_ON_A else CY_ON_M)[if (idx < 0) 11 else idx]).append(CY_V[a.v])
            }
            val lk = a.link
            if (lk != null) { syl[i + 1].moved = lk[1]; out.append(CY_STAY[lk[0]] ?: "") }
            else if (b != null && b.raw == null && b.ll && a.f == 8) out.append("л")
            else out.append(CY_END[a.f])
            first = false
        }
        val s = out.toString()
        return if (s.isNotEmpty()) s.substring(0, 1).uppercase() + s.substring(1) else ""
    }

    // 이름 뒤에 붙는 보통명사만 사전을 지나게 한다 (옛 앱 NAME_WORD)
    private val NAME_WORD = listOf("요트계류시설","요트계류장","계류시설","요트마리나","어촌마리나역","요트경기장","해양아카데미","수상레포츠타운",
        "레포츠타운","레포츠센터","요트학교","마리나호텔","마리나","리조트","항만구역")

    fun nameSound(w: String, lang: String) = when (lang) { "ja" -> kanaKo(w); "ru" -> cyrKo(w); else -> romanKo(w) }

    /** 보는 사람 말로 낼 이름 — 고르는 곳은 여기 하나다 */
    fun nameFor(v: String?): String {
        val k = v ?: ""
        if (k.isEmpty()) return ""
        val lang = I18n.lang()
        if (lang == "ko") return k
        return k.split(Regex("\\s+")).map { w ->
            if (!hasHangul(w)) w else if (w in NAME_WORD) t(w) else nameSound(w, lang).ifEmpty { w }
        }.filter { it.isNotEmpty() }.joinToString(if (lang == "ja") "" else " ")
    }
}
