package kr.baetnil.app.data

import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.functions.FirebaseFunctions
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import kr.baetnil.app.Auth
import kr.baetnil.app.I18n
import kr.baetnil.app.t

/*
 * ★ 남의 말로 쓴 글 옮겨 보기 (옛 앱 TR_ON · TR_GOT · TR_BUSY · TR_SKIP · trKey · trSameLang · trMine · trDrop · trView
 *   · trCmt · trPick · trIn · trBlocks · trBar · trGo · trOff · trAuto · trPump · trListAuto · trRow · trLangChanged · window.__tr.get
 *   · TR_WORD · trChunks · trSend · trWord · trWordsAuto · window.__tr.text)
 *   화면 글자(I18N)와는 다른 일이다. 사람이 쓴 글(게시판 · 배 소개 · 기록)을 보는 사람 말로 옮긴다.
 *   ★ 내 말이 아닌 글은 알아서 옮겨서 보여 준다(4.70). 단추는 「원문 보기」 하나 — 누른 글은 다시 안 옮긴다.
 *   ★ 옮긴 것은 서버(함수 tr)가 글 밑 …/tr/{말} 에 담아 둔다. 담긴 것을 먼저 읽으므로 같은 글은 한 번만 값이 든다.
 *   ★ 원문을 지우지 않는다 — 기계가 옮긴 것이라 틀릴 수 있다.
 */
object Tr {
    private val on = HashMap<String, Boolean>()
    private val got = HashMap<String, JsonObject>()
    private val busy = HashMap<String, Boolean>()
    private val skip = HashMap<String, Boolean>()
    private const val PAR = 3
    private const val LIST_MAX = 15
    private class Job(val coll: String, val id: String, val key: String)
    private val q = ArrayList<Job>()
    private var run = 0
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    /** 옮긴 것이 바뀌면 화면이 다시 그린다 (옛 앱 trRepaint) */
    val ver = MutableStateFlow(0)
    private fun bump() { ver.value = ver.value + 1 }

    fun key(coll: String, id: String) = "$coll:$id"
    private fun lang() = I18n.lang()

    // 이 글이 지금 쓰는 말과 같은 말인가 — 글자를 세어서 가린다
    fun sameLang(text: String?, lang: String): Boolean {
        val x = (text ?: "").take(400)
        val han = x.count { it in '가'..'힣' }
        val cyr = x.count { it in 'А'..'я' || it == 'Ё' || it == 'ё' }
        val lat = x.count { it in 'A'..'Z' || it in 'a'..'z' }
        val kana = x.count { it in '぀'..'ヿ' }
        val cjk = x.count { it in '一'..'鿿' }
        val top = maxOf(han, cyr, lat, kana + cjk)
        if (top < 2) return true
        return when (lang) {
            "ko" -> han == top
            "ru" -> cyr == top
            "en" -> lat == top
            "ja" -> han == 0 && (kana > 0 || (cjk > 0 && cjk == top))
            else -> true
        }
    }
    // 「이 글은 내 말로 쓰였나」 — 판단하는 곳을 하나로 둔다
    fun mine(src: String?, cmt: String?): Boolean {
        val c = (cmt ?: "").trim()
        return sameLang(src, lang()) && (c.isEmpty() || sameLang(c, lang()))
    }
    // 댓글이 달리거나 지워지면 옮겨 둔 것을 버린다
    fun drop(coll: String, id: String) {
        val k = key(coll, id)
        got.keys.filter { it.startsWith("$k:") }.forEach { got.remove(it) }
        bump()
    }
    // 지금 이 글을 옮겨서 보고 있나 (아니면 null — 원문 그대로다)
    fun view(coll: String, id: String): JsonObject? {
        if (on[key(coll, id)] != true) return null
        return got[key(coll, id) + ":" + lang()]
    }
    private fun str(e: JsonElement?): String? = (e as? JsonPrimitive)?.contentOrNull
    fun cmt(tv: JsonObject?, id: String, orig: String?): String {
        val v = str((tv?.get("c") as? JsonObject)?.get(id))
        return if (v.isNullOrEmpty()) (orig ?: "") else v
    }
    fun pick(tv: JsonObject?, field: String, orig: String?): String {
        val v = str(tv?.get(field))
        return if (v.isNullOrEmpty()) (orig ?: "") else v
    }
    fun row(coll: String, id: String, field: String, orig: String?) = pick(view(coll, id), field, orig)
    // 배 문서 「안의」 기록 (서버가 배 하나를 통째로 옮겨 out.L = { mlog:{ id:{title,h0,…} } } 로 준다)
    fun inArr(arr: String, id: String, field: String, orig: String?, boatId: String): String {
        val tv = view("boatPublic", boatId)
        val v = str((((tv?.get("L") as? JsonObject)?.get(arr) as? JsonObject)?.get(id) as? JsonObject)?.get(field))
        return if (v.isNullOrEmpty()) (orig ?: "") else v
    }
    // 옮겨 온 글자를 덩이에 도로 끼운다 — 사진은 건드리지 않는다
    fun blocks(blocks: List<JsonObject>, text: String?): List<JsonObject> {
        val src = text ?: ""
        if (src.isBlank()) return blocks
        val parts = src.split(Regex("\\n{2,}"))
        val need = blocks.count { it.s("t") != "photo" && it.s("t") != "video" }
        if (parts.size != need) {
            val flat = arrayListOf(buildJsonObject { put("t", "text"); put("v", src) })
            blocks.forEach { if (it.s("t") == "photo" || it.s("t") == "video") flat.add(it) }
            return flat
        }
        var i = 0
        val out = ArrayList<JsonObject>()
        blocks.forEach { b ->
            if (b.s("t") == "photo" || b.s("t") == "video") { out.add(b); return@forEach }
            val v = parts.getOrNull(i) ?: ""
            i += 1
            when (b.s("t")) {
                "list" -> {
                    val items = v.split("\n").map { it.replace(Regex("^·\\s*"), "") }.filter { it.isNotBlank() }
                    out.add(buildJsonObject { put("t", "list"); b["ord"]?.let { put("ord", it) }; put("items", JsonArray((if (items.isEmpty()) listOf(v) else items).map { JsonPrimitive(it) })) })
                }
                "table" -> out.add(tblFromText(v, b))
                else -> out.add(buildJsonObject { put("t", if (b.s("t") == "head") "head" else "text"); put("v", v) })
            }
        }
        while (i < parts.size) { if (parts[i].isNotBlank()) out.add(buildJsonObject { put("t", "text"); put("v", parts[i]) }); i += 1 }
        return out
    }
    // 글자 → 표 (옛 앱 tblFromText). 칸 수는 원래 표를 따른다
    private fun tblFromText(v: String, like: JsonObject): JsonObject {
        val l = kr.baetnil.app.ui.Rich.tblNorm(like)
        val w = l.rows.firstOrNull()?.size?.takeIf { it > 0 } ?: 2
        val esc = { z: String -> z.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;") }
        val rows = v.split("\n").filter { it.trim().isNotEmpty() }.map { ln ->
            val c = ln.split("|").map { esc(it.trim()) }.take(12).toMutableList()
            while (c.size < w) c.add("")
            c
        }
        val use = if (rows.isEmpty()) l.rows else rows
        return buildJsonObject {
            put("t", "table")
            put("head", if (l.head) 1 else 0)
            put("rows", JsonArray(use.map { r -> JsonArray(r.map { JsonPrimitive(it) }) }))
        }
    }

    // 함수를 부르기 전에 먼저 글 밑을 들여다본다 (옛 앱 window.__tr.get)
    //   ★ 2026-12-17 사장님 지적 — 일본어로 바꿨는데 남의 배 항해일지 · 정비수첩 제목이 한국어로 남았다.
    //     서버 함수 tr 은 배 하나에 한 번 부를 때 LIST_TOTAL(12000자)까지만 옮기고 「못 옮긴 칸은 다음에 다시 온다」 고 되어 있다.
    //     그런데 앱은 담아 둔 것(…/tr/{말})이 있으면 그것만 읽고 함수를 다시 안 불렀다 → 처음에 못 옮긴 기록은 영영 원문.
    //     그래서 배 문서를 알면, 담아 둔 것에 빠진 칸이 있을 때 함수를 부른다(서버 listNeed 와 같은 셈).
    //     서버는 빠진 칸만 옮기고 나머지는 담아 둔 것 그대로 주므로 값이 두 번 들지 않는다.
    //   ★ 옛 5.67 — only 면 담아 둔 것만 읽는다 — 로그인 안 한 사람도 남이 옮겨 둔 것은 본다(읽기는 규칙에서 누구나). 함수는 안 부른다
    suspend fun get(coll: String, id: String, lang: String, only: Boolean = false): JsonObject? {
        val doc = docs[key(coll, id)]
        var kept0: JsonObject? = null
        runCatching {
            val d = FirebaseFirestore.getInstance().collection(coll).document(id).collection("tr").document(lang).get().await()
            if (d.exists()) {
                val kept = Json.fromFs(d.data) as? JsonObject
                kept0 = kept
                if (!only && (doc == null || coll != "boatPublic" || missing(doc, kept) == 0)) return kept
            }
        }
        if (only) return kept0
        return callTr(coll, id, lang)
    }
    private suspend fun callTr(coll: String, id: String, lang: String): JsonObject? {
        val r = FirebaseFunctions.getInstance("asia-northeast3").getHttpsCallable("tr")
            .call(mapOf("coll" to coll, "id" to id, "lang" to lang)).await()
        return Json.fromFs(r.getData()) as? JsonObject
    }
    // 배 문서 (목록에서 넘겨받는다) — 담아 둔 번역에 빠진 칸을 세는 데만 쓴다
    private val docs = HashMap<String, JsonObject>()
    fun keepDoc(coll: String, id: String, doc: JsonObject?) { if (doc != null) docs[key(coll, id)] = doc }
    // 서버 함수 tr 의 OK.boatPublic 과 같은 칸 — 글자가 있는데 담아 둔 번역에 없는 칸 수 (서버 listNeed 와 같은 셈)
    private val LIST_F = mapOf("mlog" to listOf("title", "note", "used"),
        "voyage" to listOf("title", "note", "from", "to"),
        "review" to listOf("title", "text", "bad", "note", "used"))
    fun missing(doc: JsonObject, kept: JsonObject?): Int {
        var n = 0
        listOf("name", "port").forEach { f -> if (str(kept?.get(f)) == null && (doc.s(f) ?: "").isNotBlank()) n++ }
        val L = kept?.get("L") as? JsonObject
        LIST_F.forEach { (arr, fs) ->
            doc.arr(arr).forEach { re ->
                val r = re as? JsonObject ?: return@forEach
                val rid = r.s("id")?.takeIf { it.isNotEmpty() } ?: return@forEach
                val cur = (L?.get(arr) as? JsonObject)?.get(rid) as? JsonObject
                fs.forEach { f -> if (str(cur?.get(f)) == null && (r.s(f) ?: "").isNotBlank()) n++ }
                if (arr == "mlog") r.arr("how").forEachIndexed { i, h ->
                    if (str(cur?.get("h$i")) == null && ((h as? JsonObject)?.s("v") ?: "").isNotBlank()) n++
                }
            }
        }
        return n
    }

    // 글 위에 붙는 한 줄이 무엇을 보일지 (옛 앱 trBar) — "on" 원문 보기 · "busy" 번역하는 중 · "go" 번역 보기 · "" 아무것도
    fun bar(coll: String, id: String, src: String?, cmt: String? = null): String {
        val k = key(coll, id)
        if (on[k] == true) return "on"
        if (busy[k] == true) return "busy"
        val kept = skip[k] == true && got[k + ":" + lang()] != null
        val c = (cmt ?: "").trim()
        // ★ 옛 5.67 — 로그인 안 했어도 남이 옮겨 둔 것은 읽어 보여 준다 (함수는 안 부른다). 단추는 안 낸다
        if (!kept && Auth.user() == null) {
            if (skip[k] != true && !mine(src, c)) scope.launch { auto(coll, id, src, c) }
            return ""
        }
        if (mine(src, c)) return ""
        // 그리는 도중에 상태를 바꾸지 않는다 — 그린 뒤에 줄을 세운다
        if (skip[k] != true) {
            scope.launch { auto(coll, id, src, c) }
            return ""
        }
        return "go"
    }
    fun go(coll: String, id: String) {
        val k = key(coll, id)
        val lg = lang()
        if (got["$k:$lg"] != null) {
            on[k] = true
            bump()
            return
        }
        if (busy[k] == true) return
        busy[k] = true
        bump()
        scope.launch {
            try {
                val g = get(coll, id, lg) ?: throw Exception(t("번역할 내용이 없습니다"))
                got["$k:$lg"] = g
                on[k] = true
            } catch (e: Exception) {
                kr.baetnil.app.ui.Say.tell(t("번역하지 못했습니다") + "\n\n" + t(e.message ?: e.toString()), kind = "bad")
            }
            busy[k] = false
            bump()
        }
    }
    fun off(coll: String, id: String) {
        on[key(coll, id)] = false
        skip[key(coll, id)] = true      // 원어로 보겠다고 했으면 다시 자동으로 옮기지 않는다
        bump()
    }
    fun auto(coll: String, id: String, src: String?, cmt: String? = null, doc: JsonObject? = null) {
        keepDoc(coll, id, doc)
        // ★ 옛 5.67 — 로그인 안 했어도 남이 옮겨 둔 것은 읽는다 (pump 가 함수는 안 부른다)
        val k = key(coll, id)
        val lg = lang()
        if (skip[k] == true || on[k] == true || busy[k] == true) return
        if (got["$k:$lg"] != null) {
            on[k] = true
            bump()
            return
        }
        if (mine(src, cmt)) return
        if (q.any { it.key == k }) return
        q.add(Job(coll, id, k))
        pump()
    }
    private fun pump() {
        while (run < PAR && q.isNotEmpty()) {
            val job = q.removeAt(0)
            run += 1
            scope.launch {
                val lg = lang()
                busy[job.key] = true
                try {
                    val login = Auth.user() != null
                    var g = get(job.coll, job.id, lg, only = !login)
                    if (g != null) { got[job.key + ":" + lg] = g; on[job.key] = true }
                    // ★ 한 번에 12000자까지만 옮기므로 기록이 많은 배는 여러 번 불러야 다 옮겨진다.
                    //   빠진 칸이 줄어드는 동안만 다시 부른다 (안 줄면 오늘 한도를 다 썼거나 옮길 수 없는 칸 — 맴돌지 않는다)
                    val doc = docs[job.key]
                    if (login && job.coll == "boatPublic" && doc != null && g != null) {
                        var left = missing(doc, g)
                        var round = 0
                        while (left > 0 && round < 4) {
                            round++
                            bump()
                            val g2 = callTr(job.coll, job.id, lg) ?: break
                            val left2 = missing(doc, g2)
                            got[job.key + ":" + lg] = g2
                            g = g2
                            if (left2 >= left) break
                            left = left2
                        }
                    }
                } catch (_: Exception) { }      // 조용히 넘어간다 — 못 옮겼다고 화면을 막지 않는다
                busy[job.key] = false
                run -= 1
                bump()
                pump()
            }
        }
    }
    // 목록도 옮긴다 (4.79) — 눈에 들어오는 앞쪽 몇 줄만
    fun listAuto(coll: String, rows: List<JsonObject>, srcOf: (JsonObject) -> String) { scope.launch { listAutoNow(coll, rows, srcOf) } }
    private fun listAutoNow(coll: String, rows: List<JsonObject>, srcOf: (JsonObject) -> String) {
        rows.take(LIST_MAX).forEach { r ->
            val id = r.s("id") ?: return@forEach
            val k = key(coll, id)
            if (skip[k] == true) return@forEach
            if (got[k + ":" + lang()] != null) {
                if (on[k] != true) {
                    on[k] = true
                    bump()
                }
                return@forEach
            }
            val src = runCatching { srcOf(r) }.getOrDefault("")
            if (src.isBlank()) return@forEach
            auto(coll, id, src, doc = r)
        }
    }
    // 배 소개를 글자로 (옛 앱 introText) — 사진 · 영상은 뺀다
    fun introText(intro: List<JsonObject>): String = intro.filter { it.s("t") != "photo" && it.s("t") != "video" }.joinToString(" ") { p ->
        when (p.s("t")) {
            "table" -> Txt.tblText(p).replace("\n", " ")
            "list" -> p.arr("items").joinToString(" ") { Txt.richText((it as? JsonPrimitive)?.contentOrNull) }
            else -> {
                val v = p["v"]
                val hv = p["h"] as? JsonPrimitive
                val h = hv != null && (hv.booleanOrNull == true || (hv.doubleOrNull ?: 0.0) != 0.0 || (hv.isString && hv.content.isNotEmpty() && hv.content != "0" && hv.content != "false"))
                val raw = if (v == null || v is JsonNull) "" else ((v as? JsonPrimitive)?.contentOrNull ?: v.toString())
                if (h) Txt.richText(raw) else raw
            }
        }
    }
    // 배 하나를 어느 말로 썼는지 가릴 글 (옛 앱 pubBoatText) — 소개 + 기록 제목 앞 다섯 개씩
    fun pubBoatText(x: JsonObject?): String {
        if (x == null) return ""
        val bits = arrayListOf(introText(x.arr("intro").mapNotNull { it as? JsonObject }))
        listOf("mlog", "voyage", "review").forEach { k ->
            x.arr(k).take(5).forEach { r -> (r as? JsonObject)?.s("title")?.takeIf { it.isNotEmpty() }?.let { bits.add(it) } }
        }
        return bits.filter { it.isNotEmpty() }.joinToString(" ").take(400)
    }
    // 말을 바꾸면 옮겨 둔 것을 다시 고른다
    fun langChanged() {
        on.keys.toList().forEach { k -> if (got[k + ":" + lang()] == null) on[k] = false }
        q.clear()
        bump()
    }

    // ══ 문서가 없고 글자만 있는 것 (옛 앱 TR_WORD · trChunks · trSend · trWord · trWordsAuto · window.__tr.text)
    //   앱에 든 정박지 · 나라 꾸러미 · 뉴스 · 이름표처럼 파이어스토어에 문서가 없는 글자는 함수 trText 가 해시로 한 번만 옮기고 담아 둔다.
    //   ★ 서버가 정한 한도다(TXT_N · TXT_TOTAL). 넘기면 통째로 거절당한다.
    private const val TR_SEND_N = 60          // 한 번에 몇 도막까지
    private const val TR_SEND_CHARS = 6000    // 한 번에 몇 글자까지
    private const val TR_WORD_MAX = 120       // 한 화면에서 모을 도막 수 (나눠서 여러 번 보낸다)
    private val wordGot = HashMap<String, HashMap<String, String>>()     // '말' → { 원문: 옮긴 글 }
    private var wordBusy = false
    // 한도에 맞게 나눈다 (옛 앱 trChunks)
    private fun chunks(words: List<String>): List<List<String>> {
        val out = ArrayList<List<String>>()
        var cur = ArrayList<String>()
        var n = 0
        words.forEach { k ->
            if (cur.size >= TR_SEND_N || n + k.length > TR_SEND_CHARS) {
                if (cur.isNotEmpty()) out.add(cur)
                cur = ArrayList()
                n = 0
            }
            cur.add(k)
            n += k.length
        }
        if (cur.isNotEmpty()) out.add(cur)
        return out
    }
    // 한 묶음을 보내 담아 둔다. 옮긴 것이 하나라도 있으면 true. ★ 실패한 것은 못 박지 않는다 — 다음에 다시 온다 (옛 앱 trSend)
    private suspend fun send(part: List<String>, lang: String, got: HashMap<String, String>): Boolean = try {
        val r = FirebaseFunctions.getInstance("asia-northeast3").getHttpsCallable("trText")
            .call(mapOf("texts" to part, "lang" to lang)).await()
        val arr = ((Json.fromFs(r.getData()) as? JsonObject)?.get("out") as? JsonArray) ?: JsonArray(emptyList())
        var n = 0
        part.forEachIndexed { i, k ->
            val v = (arr.getOrNull(i) as? JsonPrimitive)?.contentOrNull ?: return@forEachIndexed
            got[k] = v
            if (v != k) n++
        }
        n > 0
    } catch (_: Exception) {
        false       // 오늘치를 다 썼거나 서버가 거절했다. 조용히 넘어가되 못 박지는 않는다
    }
    // 글자 하나를 낸다 — 옮긴 것이 있으면 그것을, 없으면 원문을 (옛 앱 trWord)
    fun word(v: String?): String {
        val k = v ?: ""
        return wordGot[lang()]?.get(k)?.takeIf { it.isNotEmpty() } ?: k
    }
    // 글자 여럿을 한 번에 옮긴다. 사람이 누르지 않는다 — 그리면 알아서 간다 (옛 앱 trWordsAuto)
    //   ★ 하나라도 옮겼을 때만 다시 그린다(ver). 아무것도 못 옮겼는데 다시 그리면 같은 화면을 또 그리면서 또 부른다.
    fun wordsAuto(words: List<String>) {
        if (wordBusy || Auth.user() == null) return
        val lang = lang()
        val got = wordGot.getOrPut(lang) { HashMap() }
        val want = ArrayList<String>()
        words.forEach { v ->
            if (want.size >= TR_WORD_MAX) return@forEach
            val k = v.trim()
            if (k.isEmpty() || got.containsKey(k)) return@forEach          // 이미 봤다 (옮겼거나 옮길 필요가 없었다)
            if (sameLang(k, lang)) {                                        // 내 말이면 그대로 둔다
                got[k] = k
                return@forEach
            }
            if (k !in want) want.add(k)
        }
        if (want.isEmpty()) return
        wordBusy = true
        scope.launch {
            var ok = false
            try {
                for (part in chunks(want)) if (send(part, lang, got)) ok = true
            } finally {
                wordBusy = false
            }
            if (ok) bump()
        }
    }

    // ══ 뉴스 (옛 앱 TR_NEWS · trNewsOn · newsShow · newsNeedTr · newsTrBar · newsTrOff · newsTrBack · newsTrAuto)
    //   ★ 4.81 — 보이는 글자는 누르지 않아도 제 말로 나온다. 남는 단추는 「원문 보기」 하나, 누른 뒤 돌아갈 「번역 보기」.
    private const val NEWS_TR_MAX = 40        // 기사 수 (제목+요약이므로 도막은 그 두 배)
    private val newsGot = HashMap<String, HashMap<String, String>>()     // '말' → { 원문: 옮긴 글 }
    var newsOn = false          // 지금 옮겨서 보고 있나 (옛 trNewsOn)
    private var newsSkip = false   // 「원문 보기」 를 누른 사람에게는 다시 안 옮긴다 (그 화면에 있는 동안)
    private var newsBusy = false
    fun newsGotNow(): Map<String, String> = newsGot[lang()] ?: emptyMap()
    // 화면에 낼 글자 — 옮겨서 보기를 켰고 옮긴 것이 있으면 그것을 쓴다
    fun newsShow(v: String?): String {
        val k = v ?: ""
        val g = newsGot[lang()]
        return if (newsOn && g != null && !g[k].isNullOrEmpty()) g[k]!! else k
    }
    private fun newsNeed(rows: List<JsonObject>) = rows.any { !sameLang(News.title(it) + " " + News.sum(it), lang()) }
    // 줄 모양: "" (아무것도) · "busy" · "back"(번역 보기) · "on"(자동 번역된 글입니다 · 원문 보기)
    fun newsBar(rows: List<JsonObject>): String {
        if (rows.isEmpty()) return ""
        if (newsBusy) return "busy"
        val got = newsGot[lang()] ?: emptyMap()
        if (!newsOn) {
            if (!newsSkip || !newsNeed(rows)) return ""
            // 옮겨 둔 것이 없으면 새로 옮겨야 한다 — 로그인 · 인터넷이 없으면 단추를 내지 않는다 (trBar 와 같다)
            if (got.isEmpty() && (Auth.user() == null || !Photos.online())) return ""
            return "back"
        }
        if (!newsNeed(rows)) return ""            // 원래 내 말이면 아무 말도 안 낸다
        // ★ 실제로 바뀐 글자가 하나라도 있어야 「옮겼다」 고 말한다 (2026-08-31)
        val changed = rows.any { n -> listOf(News.title(n), News.sum(n)).any { v -> val k = v.trim(); k.isNotEmpty() && !got[k].isNullOrEmpty() && got[k] != k } }
        return if (changed) "on" else ""
    }
    fun newsOff() { newsOn = false; newsSkip = true; bump() }
    // 「번역 보기」 — 옮겨 둔 것이 있으면 그것을 바로 쓴다(값이 다시 들지 않는다). 없는 것은 newsAuto 가 옮긴다
    fun newsBack(rows: List<JsonObject>) {
        newsSkip = false
        val got = newsGot[lang()] ?: emptyMap()
        if (got.any { !it.value.isNullOrEmpty() && it.value != it.key }) newsOn = true
        bump()
        newsAuto(rows)
    }
    // 갈래를 옮기면 원어부터 보여 준다 (옛 setNewsSub)
    fun newsReset() { newsOn = false; bump() }
    // 목록을 그릴 때 저절로 부른다. 사람이 누를 것이 없다 (옛 newsTrAuto)
    fun newsAuto(rows: List<JsonObject>) {
        if (newsSkip || newsBusy) return
        val lang = lang()
        if (Auth.user() == null || !Photos.online()) return
        val got = newsGot.getOrPut(lang) { HashMap() }
        // 같은 글자는 한 번만 보낸다 — 값이 그만큼 덜 든다
        val want = ArrayList<String>()
        rows.take(NEWS_TR_MAX).forEach { n -> listOf(News.title(n), News.sum(n)).forEach { v0 ->
            val v = v0.trim()
            if (v.isEmpty() || got.containsKey(v)) return@forEach
            if (sameLang(v, lang)) { got[v] = v; return@forEach }
            if (v !in want) want.add(v)
        } }
        // ★ 옮길 것이 없다 = 이미 다 내 말이거나 이미 다 옮겼다. 그때만 「옮겼다」 고 한다
        if (want.isEmpty()) {
            val already = rows.any { n -> val a = News.title(n).trim(); a.isNotEmpty() && !got[a].isNullOrEmpty() && got[a] != a }
            if (already && !newsOn) { newsOn = true; bump() }
            return
        }
        newsBusy = true; bump()
        scope.launch {
            var ok = false
            try { for (part in chunks(want)) if (send(part, lang, got)) ok = true } finally { newsBusy = false }
            // ★★★ 못 옮겼으면 「자동 번역된 글입니다」 라고 하지 않는다 — 못 옮겼는데 옮겼다고 띄우는 것이 제일 나쁘다
            if (ok) newsOn = true
            bump()
        }
    }
}
