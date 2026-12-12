package kr.baetnil.app

import android.content.Context
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.util.Locale

// ★ 화면 말 — 옛 앱 t() 와 같은 규칙. 사전은 옛 앱 I18N 을 빌드 때 그대로 뽑은 것(ci/i18n-extract.js). 자동 번역 없음.
//   · 「글자@@자리」 열쇠: 한국어는 @@ 앞 글자, 다른 말은 자리별 열쇠 → 없으면 앞 글자 열쇠 (옛 앱 5.45)
//   · 옮긴 말이 없으면 한국어 원문 그대로(빈 칸 금지)
//   · 말 고르기: 사람이 고른 것(bt_lang) → 폰 말(ko·en·ru·ja 중 앞의 것) → ko (옛 앱 langNow · langFromDevice)
object I18n {
    val LANGS = listOf("ko", "en", "ru", "ja")
    private var dicts = HashMap<String, Map<String, String>>()
    private lateinit var app: Context

    fun init(c: Context) { app = c.applicationContext }
    fun app(): Context = app

    fun lang(): String {
        val saved = app.getSharedPreferences("baetnil", Context.MODE_PRIVATE).getString("bt_lang", null)
        if (saved != null && saved in LANGS) return saved
        val dev = Locale.getDefault().language.lowercase().take(2)
        return if (dev in LANGS) dev else "ko"
    }

    fun setLang(v: String) {
        if (v in LANGS) app.getSharedPreferences("baetnil", Context.MODE_PRIVATE).edit().putString("bt_lang", v).apply()
        runCatching { kr.baetnil.app.data.Tr.langChanged() }      // 옛 앱 trLangChanged
    }

    private fun dict(l: String): Map<String, String> = dicts.getOrPut(l) {
        runCatching {
            val s = app.assets.open("i18n/$l.json").bufferedReader().use { it.readText() }
            kr.baetnil.app.data.Json.parse(s).jsonObject.mapValues { it.value.jsonPrimitive.content }
        }.getOrDefault(emptyMap())
    }

    fun t(k: String): String {
        val at = k.indexOf("@@"); val base = if (at >= 0) k.substring(0, at) else k
        val l = lang(); if (l == "ko") return base
        val d = dict(l); return d[k] ?: d[base] ?: base
    }

    // 이름·개수를 끼워 넣는 말 — tsub("{n}개를 삭제할까요?", mapOf("n" to 3))
    //   [[하나|둘|여럿]] 갈래는 옛 앱 tsub 처럼 먼저 고른다 — 갈래마다 바로 앞의 자리표 수를 따른다 (옛 앱 5.6)
    fun tsub(k: String, v: Map<String, Any?>): String {
        var out = t(k)
        if (out.contains("[[")) {
            val l = lang()
            val n0 = v["n"] ?: v.values.firstOrNull() ?: 0
            out = Regex("\\[\\[([^\\]]*)]]").replace(out) { m ->
                var use: Any? = n0; var best = -1
                for ((key, x) in v) {
                    val p = out.lastIndexOf("{$key}", m.range.first)
                    if (p > best && x?.toString()?.toDoubleOrNull()?.isFinite() == true) { best = p; use = x }
                }
                val parts = m.groupValues[1].split("|")
                parts[minOf(plForm(l, use), parts.size - 1)]
            }
        }
        return v.entries.fold(out) { s, (n, x) -> s.replace("{$n}", x?.toString() ?: "") }
    }

    // 옛 앱 plForm — CLDR: 러시아어 3갈래, 영어 2갈래, 한국어·일본어 1갈래. 소수는 영어·러시아어 둘째 꼴.
    fun plForm(l: String, n: Any?): Int {
        val d = Math.abs(n?.toString()?.toDoubleOrNull() ?: 0.0)
        if (d != Math.floor(d)) return if (l == "ru" || l == "en") 1 else 0
        val x = Math.floor(d).toLong()
        if (l == "ru") {
            val d10 = x % 10; val d100 = x % 100
            if (d10 == 1L && d100 != 11L) return 0
            if (d10 in 2..4 && (d100 < 12 || d100 > 14)) return 1
            return 2
        }
        if (l == "en") return if (x == 1L) 0 else 1
        return 0
    }
}

fun t(k: String) = I18n.t(k)
