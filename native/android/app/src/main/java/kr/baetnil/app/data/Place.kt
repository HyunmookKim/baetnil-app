package kr.baetnil.app.data

import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.t

// ★★★ 옛 5.69 — 지역은 나라를 먼저 고르고, 그 나라 안의 지역을 고른다 (사장님 2026-12-18
//   「이거 지역 한국바께 없는건 또 머냐」 · 「지역은 나라먼저 정하고 그다음 지역이 나오게해야지」)
//   옛 ccRegions · regionLabel · placeCcOfRegion · placeCc · placeText · placeDefaultCc · placeDefaultRegion ·
//   placeCcsIn · placeRegionsIn · placeMatch · placeClean 그대로. 러시아 연방 주체(RU_SUBJ)와 일본 현(JP_PREF 차례)은
//   ci/cc-extract.js 가 옛 앱에서 글자 그대로 뽑은 assets/i18n/cc.json 에 있다.
object Place {
    private val extra: Pair<List<JsonObject>, List<String>> by lazy {
        runCatching {
            val o = Json.parse(I18n.app().assets.open("i18n/cc.json").bufferedReader().use { it.readText() }).jsonObject
            (o["ru"] as JsonArray).map { it.jsonObject } to (o["jp"] as JsonArray).map { (it as JsonPrimitive).content }
        }.getOrDefault(emptyList<JsonObject>() to emptyList())
    }
    private fun lang(): String = I18n.lang().let { if (it in listOf("ko", "en", "ja", "ru")) it else "en" }

    fun regions(cc: String?): List<Pair<String, String>> = when ((cc ?: "").lowercase()) {
        "kr" -> Talk.REGIONS.filter { it != "그 밖" }.map { it to t(it) }
        "jp" -> extra.second.map { it to t(it) }
        "ru" -> {
            val l = lang(); val col = java.text.Collator.getInstance(java.util.Locale.forLanguageTag(l))
            extra.first.map { (it.s("c") ?: "") to (it.s(l) ?: it.s("en") ?: "") }.sortedWith { a, b -> col.compare(a.second, b.second) }
        }
        else -> emptyList()
    }
    fun ccOfRegion(r: String?): String {
        val v = r ?: ""
        if (v.isEmpty() || v == "그 밖") return ""
        if (v in Talk.REGIONS) return "kr"
        val jp = Seeds.table("JP_PREF")
        if (jp.containsKey(v) || jp.values.any { (it as? JsonPrimitive)?.contentOrNull == v }) return "jp"
        if (v.startsWith("RU-")) return "ru"
        return ""
    }
    fun label(cc: String?, r: String?): String {
        val v = r ?: ""
        if (v.isEmpty() || v == "그 밖") return ""
        val k = (cc ?: "").lowercase().ifEmpty { ccOfRegion(v) }
        regions(k).firstOrNull { it.first == v }?.let { return it.second }
        return Berth.regionName(v)
    }
    fun cc(x: JsonObject?): String {
        if (x == null) return ""
        val c = (x.s("cc") ?: "").lowercase()
        if (Cc.valid(c)) return c
        return ccOfRegion(x.s("region"))
    }
    fun text(x: JsonObject?): String { val c = cc(x); return label(c, x?.s("region")).ifEmpty { if (c.isNotEmpty()) Cc.name(c) else "" } }
    // 옛 placeDefaultCc — 지난번에 고른 나라 → 배의 나라 → 말의 나라
    fun defaultCc(): String {
        PStore.get("bt_talkcc")?.takeIf { Cc.valid(it) }?.let { return it }
        Store.cc().takeIf { Cc.valid(it) }?.let { return it }
        val g = mapOf("ko" to "kr", "ja" to "jp", "ru" to "ru")[I18n.lang()] ?: ""
        return if (Cc.valid(g)) g else ""
    }
    fun defaultRegion(cc: String, boat: JsonObject?): String {
        val last = PStore.get("bt_talkreg") ?: ""
        if (last.isNotEmpty() && regions(cc).any { it.first == last }) return last
        if (cc == "kr") News.boatRegion(boat).takeIf { it.isNotEmpty() }?.let { return it }
        return ""
    }
    fun ccsIn(rows: List<JsonObject>): List<String> {
        val seen = rows.map { cc(it) }.filter { it.isNotEmpty() }.distinct()
        val order = Cc.options(Store.cc()).map { it.first }
        return seen.sortedBy { order.indexOf(it) }
    }
    fun regionsIn(rows: List<JsonObject>, cc: String): List<Pair<String, String>> {
        val seen = rows.filter { cc(it) == cc }.mapNotNull { it.s("region")?.ifEmpty { null } }.toSet()
        return regions(cc).filter { it.first in seen }
    }
    fun match(x: JsonObject, cc: String, rg: String): Boolean {
        if (cc.isNotEmpty() && cc(x) != cc) return false
        if (rg.isNotEmpty() && (x.s("region") ?: "") != rg) return false
        return true
    }
    fun clean(cc: String?, rg: String?): Pair<String, String> {
        val c = if (Cc.valid(cc)) cc!!.lowercase() else ""
        val r = if (c.isNotEmpty() && regions(c).any { it.first == rg }) rg ?: "" else ""
        return c to r
    }
}
