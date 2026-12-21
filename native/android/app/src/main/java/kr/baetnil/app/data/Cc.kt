package kr.baetnil.app.data

import kotlinx.serialization.json.*
import kr.baetnil.app.I18n

// ★ 나라 목록 — 옛 앱 CC_ALL · CC_NAME_SRC · ccLang · ccName · ccValid · ccOptions 그대로
//   (ci/cc-extract.js 가 빌드 때 옛 앱에서 글자 그대로 뽑은 assets/i18n/cc.json)
object Cc {
    private val data: Pair<List<String>, Map<String, List<String>>> by lazy {
        runCatching {
            val o = Json.parse(I18n.app().assets.open("i18n/cc.json").bufferedReader().use { it.readText() }).jsonObject
            val all = (o["all"] as JsonArray).map { (it as JsonPrimitive).content }
            val names = (o["names"] as JsonObject).mapValues { (_, v) -> (v as JsonArray).map { (it as JsonPrimitive).content } }
            all to names
        }.getOrDefault(emptyList<String>() to emptyMap())
    }
    val all: List<String> get() = data.first
    // 옛 ccLang — 그 말의 이름표가 없으면 영어
    private fun lang(): String = I18n.lang().let { if (data.second.containsKey(it)) it else "en" }
    fun name(cc: String?): String {
        val k = (cc ?: "").lowercase(); if (k.isEmpty()) return ""
        val i = all.indexOf(k)
        return data.second[lang()]?.getOrNull(i) ?: k.uppercase()
    }
    fun valid(cc: String?): Boolean = all.contains((cc ?: "").lowercase())
    // 옛 ccOptions — 내 나라 · 한국 · 일본 · 러시아를 앞에, 나머지는 지금 말의 가나다(ABC) 순
    fun options(me: String): List<Pair<String, String>> {
        val top = listOf(me, "kr", "jp", "ru").filter { it.isNotEmpty() }.distinct()
        val loc = java.util.Locale.forLanguageTag(lang())
        val col = java.text.Collator.getInstance(loc)
        val rest = all.filter { it !in top }.sortedWith { a, b -> col.compare(name(a), name(b)) }
        return (top + rest).map { it to name(it) }
    }
}
