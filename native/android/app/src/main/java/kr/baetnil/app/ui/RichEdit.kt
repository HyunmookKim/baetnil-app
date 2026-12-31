package kr.baetnil.app.ui

import androidx.compose.ui.draw.alpha
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.text.Editable
import android.text.Layout
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.TextWatcher
import android.text.style.LeadingMarginSpan
import android.text.style.StrikethroughSpan
import android.text.style.StyleSpan
import android.text.style.UnderlineSpan
import android.util.TypedValue
import android.view.KeyEvent
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import kotlinx.coroutines.launch
import kotlinx.serialization.json.*
import kr.baetnil.app.I18n
import kr.baetnil.app.data.Photos
import kr.baetnil.app.data.Store
import kr.baetnil.app.data.Txt
import kr.baetnil.app.data.s
import kr.baetnil.app.t

/*
 * ★ 글 편집기 (옛 앱 Quill 편집기 — RICH_TOOLS · richCmd · richHead · richList · richTable · richPickPhoto · richDelImg
 *   · richInsert · blocksToDelta · deltaToBlocks · qlWrap · TBL_BTNS · tblDo · TBL_MAX_COL · TBL_MAX_ROW)
 *   줄마다 서식(보통 · 소제목 · 글머리표 · 번호 목록)이 있고, 글자에는 굵게 · 기울임 · 밑줄 · 취소선만 건다.
 *   사진과 표는 줄 하나를 통째로 차지한다. 저장하는 모양은 옛 앱과 똑같은 덩이(text h:1 · head · list · photo · table)다.
 */

private const val TBL_MAX_COL = 12
private const val TBL_MAX_ROW = 60

// 내 서식만 센다 — 입력기가 붙이는 밑줄(조합 중 표시)과 섞이지 않게 따로 이름을 둔다
private class RbB : StyleSpan(Typeface.BOLD)
private class RbI : StyleSpan(Typeface.ITALIC)
private class RbU : UnderlineSpan()
private class RbS : StrikethroughSpan()
private fun spanOf(tag: String): Any = when (tag) { "b" -> RbB(); "i" -> RbI(); "u" -> RbU(); else -> RbS() }
private fun clsOf(tag: String): Class<*> = when (tag) { "b" -> RbB::class.java; "i" -> RbI::class.java; "u" -> RbU::class.java; else -> RbS::class.java }
private val TAGS = listOf("b", "i", "u", "s")
private const val FL = Spanned.SPAN_EXCLUSIVE_INCLUSIVE

// 목록 줄 앞 표시 (• 또는 1.)
private class Mark(val ord: Boolean, val n: Int, val gap: Int, val col: Int) : LeadingMarginSpan {
    override fun getLeadingMargin(first: Boolean) = gap
    override fun drawLeadingMargin(c: Canvas, p: Paint, x: Int, dir: Int, top: Int, baseline: Int, bottom: Int, text: CharSequence, start: Int, end: Int, first: Boolean, layout: Layout?) {
        if (!first || (text as? Spanned)?.getSpanStart(this) != start) return
        val old = p.color
        p.color = col
        c.drawText(if (ord) "$n." else "•", (x + dir * 6).toFloat(), baseline.toFloat(), p)
        p.color = old
    }
}

/** 편집기의 줄 하나 */
sealed class RRow { val key: Long = nextKey() }
class TRow(fmt: String, var ed: Editable) : RRow() {
    var fmt by mutableStateOf(fmt)          // p 보통 · head 소제목 · bul 글머리표 · num 번호 목록
    var et: EditText? = null
    var want: Int? by mutableStateOf(null)  // 이 자리로 커서를 옮겨 달라
    val pending = HashMap<String, Boolean>()   // 커서만 있을 때 누른 서식 — 다음에 치는 글자에 건다
    fun text(): Editable = et?.text ?: ed
}
class PRow(val v: String) : RRow()
class TbRow(head: Boolean, rows: List<List<String>>) : RRow() {
    var head by mutableStateOf(head)
    val cells = mutableStateListOf<androidx.compose.runtime.snapshots.SnapshotStateList<String>>().apply { rows.forEach { add(it.toMutableStateList()) } }
    var at by mutableStateOf(-1 to 0)       // 커서가 든 칸 (줄, 칸)
}
private var keySeq = 0L
private fun nextKey(): Long { keySeq += 1; return keySeq }

// ── html ↔ 서식 든 글자
private fun esc(s: String) = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
private val ENT = mapOf("&lt;" to "<", "&gt;" to ">", "&quot;" to "\"", "&#39;" to "'", "&nbsp;" to " ", "&amp;" to "&")
private fun unent(s: String) = Regex("&(lt|gt|quot|amp|nbsp|#39);").replace(s) { ENT[it.value] ?: it.value }
/** <b><i><u><s><br> 만 든 글자 → 서식 든 글자 */
private fun fromHtml(html: String?): SpannableStringBuilder {
    val out = SpannableStringBuilder()
    val src = html ?: ""
    val open = HashMap<String, Int>()
    val map = mapOf("b" to "b", "strong" to "b", "i" to "i", "em" to "i", "u" to "u", "s" to "s", "strike" to "s", "del" to "s")
    var i = 0
    while (i < src.length) {
        val lt = src.indexOf('<', i)
        val txt = if (lt < 0) src.substring(i) else src.substring(i, lt)
        if (txt.isNotEmpty()) out.append(unent(txt))
        if (lt < 0) break
        val gt = src.indexOf('>', lt)
        if (gt < 0) { out.append(unent(src.substring(lt))); break }
        val tag = src.substring(lt + 1, gt).trim()
        val close = tag.startsWith("/")
        val name = tag.removePrefix("/").split(Regex("[\\s/]"))[0].lowercase()
        if (name == "br") out.append("\n")
        else map[name]?.let { k ->
            if (close) {
                val st = open.remove(k)
                if (st != null && st < out.length) out.setSpan(spanOf(k), st, out.length, FL)
            } else if (k !in open) open[k] = out.length
        }
        i = gt + 1
    }
    open.forEach { (k, st) -> if (st < out.length) out.setSpan(spanOf(k), st, out.length, FL) }
    return out
}
/** 옛 글 (서식이 없던 시절 — **굵게** 와 줄바꿈만) */
private fun fromOld(s: String?): SpannableStringBuilder {
    val out = SpannableStringBuilder(); val src = s ?: ""; var at = 0
    Regex("\\*\\*([^*\\n]+)\\*\\*").findAll(src).forEach { m ->
        out.append(src.substring(at, m.range.first))
        val st = out.length
        out.append(m.groupValues[1])
        out.setSpan(RbB(), st, out.length, FL)
        at = m.range.last + 1
    }
    out.append(src.substring(at))
    return out
}
private fun tagsAt(sp: Spanned, i: Int): List<String> = TAGS.filter { tg -> sp.getSpans(i, i + 1, clsOf(tg)).any { sp.getSpanStart(it) <= i && sp.getSpanEnd(it) > i } }
/** 줄 한 토막을 html 로 (옛 앱 qlWrap — 꼬리표는 b · i · u · s 만) */
private fun lineHtml(sp: Spanned, a: Int, b: Int): String {
    val sb = StringBuilder()
    var cur = emptyList<String>()
    fun closeAll() { cur.reversed().forEach { sb.append("</").append(it).append(">") } }
    for (i in a until b) {
        val tg = tagsAt(sp, i)
        if (tg != cur) { closeAll(); tg.forEach { sb.append("<").append(it).append(">") }; cur = tg }
        sb.append(esc(sp[i].toString()))
    }
    closeAll()
    return sb.toString()
}
private fun covered(sp: Spanned, s: Int, e: Int, tag: String): Boolean = (s until e).all { tag in tagsAt(sp, it) }
private fun setTag(ed: Editable, s: Int, e: Int, tag: String, on: Boolean) {
    if (s >= e) return
    ed.getSpans(s, e, clsOf(tag)).forEach { sp ->
        val st = ed.getSpanStart(sp); val en = ed.getSpanEnd(sp)
        if (en <= s || st >= e) return@forEach
        ed.removeSpan(sp)
        if (st < s) ed.setSpan(spanOf(tag), st, s, FL)
        if (en > e) ed.setSpan(spanOf(tag), e, en, FL)
    }
    if (on) ed.setSpan(spanOf(tag), s, e, FL)
}
private fun remark(ed: Editable, fmt: String, gap: Int, col: Int) {
    ed.getSpans(0, ed.length, Mark::class.java).forEach { ed.removeSpan(it) }
    if (fmt != "bul" && fmt != "num") return
    var st = 0; var n = 1
    while (st <= ed.length) {
        var en = ed.indexOf('\n', st)
        if (en < 0) en = ed.length
        ed.setSpan(Mark(fmt == "num", n, gap, col), st, en, Spanned.SPAN_INCLUSIVE_EXCLUSIVE)
        n += 1
        st = en + 1
    }
}
private fun sub(ed: CharSequence, a: Int, b: Int): SpannableStringBuilder {
    val o = SpannableStringBuilder(ed.subSequence(a, b))
    o.getSpans(0, o.length, Mark::class.java).forEach { o.removeSpan(it) }
    return o
}
private fun lineStarts(ed: CharSequence): List<Int> { val l = arrayListOf(0); ed.forEachIndexed { i, c -> if (c == '\n') l.add(i + 1) }; return l }

/** 편집기 하나의 상태 */
class RichDoc(init: List<JsonObject>) {
    val rows = mutableStateListOf<RRow>()
    var focus by mutableStateOf<Long?>(null)
    var selPhoto by mutableStateOf<Long?>(null)
    var tblOn by mutableStateOf<Long?>(null)
    var status by mutableStateOf("")

    init { load(init) }

    // 옛 앱 blocksToDelta — 저장된 덩이를 편집기 줄로
    private fun rowsOf(blocks: List<JsonObject>): List<RRow> {
        val out = ArrayList<RRow>()
        blocks.forEach { x ->
            when (x.s("t")) {
                "photo" -> x.s("v")?.takeIf { it.isNotEmpty() }?.let { out.add(PRow(it)) }
                "table" -> { val tb = Rich.tblNorm(x); out.add(TbRow(tb.head, tb.rows.map { r -> r.map { Txt.richText(it) } })) }
                "head" -> out.add(TRow("head", fromHtml((x.s("v") ?: "").replace("<br>", " "))))
                "list" -> {
                    val items = ((x["items"] as? JsonArray) ?: JsonArray(emptyList())).map { (it as? JsonPrimitive)?.contentOrNull ?: "" }
                    val sb = SpannableStringBuilder()
                    items.forEachIndexed { i, h -> if (i > 0) sb.append("\n"); sb.append(fromHtml(h)) }
                    val ord = (x["ord"] as? JsonPrimitive)?.let { it.intOrNull == 1 || it.booleanOrNull == true } == true
                    out.add(TRow(if (ord) "num" else "bul", sb))
                }
                else -> {
                    val h = (x["h"] as? JsonPrimitive)?.let { it.booleanOrNull == true || (it.doubleOrNull ?: 0.0) != 0.0 } == true
                    out.add(TRow("p", if (h) fromHtml(x.s("v")) else fromOld(x.s("v"))))
                }
            }
        }
        return out
    }
    private fun load(blocks: List<JsonObject>) {
        rows.clear()
        rows.addAll(rowsOf(blocks))
        tidy(null, 0)
    }
    // 같은 서식 줄끼리 붙이고, 맨 끝에는 늘 글 줄 하나를 둔다 (Quill 도 끝줄이 늘 있다)
    private fun tidy(fRow: TRow?, fOff: Int): Pair<TRow?, Int> {
        var fr = fRow; var fo = fOff
        var i = 0
        while (i < rows.size - 1) {
            val a = rows[i]; val b = rows[i + 1]
            if (a is TRow && b is TRow && a.fmt == b.fmt && a.fmt != "head") {
                val at = a.text().length
                val m = sub(a.text(), 0, a.text().length)
                m.append("\n")
                m.append(sub(b.text(), 0, b.text().length))
                val n = TRow(a.fmt, m)
                if (fr === a) fr = n
                else if (fr === b) { fr = n; fo += at + 1 }
                rows[i] = n
                rows.removeAt(i + 1)
                continue
            }
            i += 1
        }
        if (rows.isEmpty() || rows.last() !is TRow) rows.add(TRow("p", SpannableStringBuilder()))
        fr?.let { it.want = fo.coerceIn(0, it.text().length); focus = it.key }
        return fr to fo
    }
    fun tidyUp() { tidy(null, 0) }
    fun cur(): TRow? = rows.firstOrNull { it.key == focus } as? TRow

    // 굵게 · 기울임 · 밑줄 · 취소선 (옛 앱 richCmd — 다시 누르면 되돌린다)
    fun style(tag: String) {
        val r = cur() ?: return
        val et = r.et ?: return
        val s = minOf(et.selectionStart, et.selectionEnd); val e = maxOf(et.selectionStart, et.selectionEnd)
        if (s < 0) return
        val ed = et.text
        if (s == e) {
            val now = if (s > 0) tag in tagsAt(ed, s - 1) else false
            val want = !(r.pending[tag] ?: now)
            r.pending[tag] = want
            return
        }
        setTag(ed, s, e, tag, !covered(ed, s, e, tag))
    }
    // 커서가 있는 줄의 서식을 바꾼다 (옛 앱 richHead · richList — 줄 전체를 바꾼다, 다시 누르면 되돌린다)
    fun lineFmt(kind: String) {
        val r = cur() ?: return
        val et = r.et
        val ed = r.text()
        val pos = (et?.selectionStart ?: ed.length).coerceIn(0, ed.length)
        val target = if (r.fmt == kind) "p" else kind
        val ls = lineStarts(ed)
        val li = ls.indexOfLast { it <= pos }
        val ls0 = ls[li]
        val le = if (li + 1 < ls.size) ls[li + 1] - 1 else ed.length
        val idx = rows.indexOf(r)
        val parts = ArrayList<RRow>()
        if (ls0 > 0) parts.add(TRow(r.fmt, sub(ed, 0, ls0 - 1)))
        val mid = TRow(target, sub(ed, ls0, le))
        parts.add(mid)
        if (le < ed.length) parts.add(TRow(r.fmt, sub(ed, le + 1, ed.length)))
        rows.removeAt(idx)
        rows.addAll(idx, parts)
        tidy(mid, pos - ls0)
    }
    // 커서 자리에 덩이들을 꽂는다 (옛 앱 richInsert — 사진 단추 · 기록 넣기 · 표가 모두 이 길로 온다)
    fun insert(blocks: List<JsonObject>) {
        val add = rowsOf(blocks)
        if (add.isEmpty()) return
        val r = cur()
        selPhoto = null
        if (r == null) {
            val last = rows.lastOrNull()
            val at = if (last is TRow && last.text().isEmpty()) rows.size - 1 else rows.size
            rows.addAll(at, add)
            val tail = TRow("p", SpannableStringBuilder())
            rows.add(at + add.size, tail)
            tidy(tail, 0)
            return
        }
        val ed = r.text()
        val s = (r.et?.selectionStart ?: ed.length).coerceIn(0, ed.length)
        val e = (r.et?.selectionEnd ?: ed.length).coerceIn(s, ed.length)
        val idx = rows.indexOf(r)
        val parts = ArrayList<RRow>()
        if (s > 0) parts.add(TRow(r.fmt, sub(ed, 0, if (ed[s - 1] == '\n') s - 1 else s)))
        parts.addAll(add)
        val tail = TRow(r.fmt, sub(ed, if (e < ed.length && ed[e] == '\n') e + 1 else e, ed.length))
        parts.add(tail)
        rows.removeAt(idx)
        rows.addAll(idx, parts)
        tidy(tail, 0)
        if (add.lastOrNull() is TbRow) { val tb = add.last() as TbRow; tblOn = tb.key; tb.at = 0 to 0 }
    }
    fun table() = insert(listOf(buildJsonObject {
        put("t", "table"); put("head", 1)
        put("rows", JsonArray(List(3) { JsonArray(listOf(JsonPrimitive(""), JsonPrimitive(""))) }))
    }))
    fun delPhoto() {
        val k = selPhoto
        if (k == null) { Say.tell(t("삭제할 사진을 먼저 한 번 눌러 주세요.")); return }
        val i = rows.indexOfFirst { it.key == k }
        if (i >= 0) rows.removeAt(i)
        selPhoto = null
        tidy(null, 0)
    }
    // 소제목 줄에서 줄을 바꾸면 다음 줄은 보통 글이 된다
    fun headEnter(r: TRow) {
        val ed = r.text()
        val nl = ed.indexOf('\n')
        if (nl < 0) return
        val idx = rows.indexOf(r)
        if (idx < 0) return
        val a = TRow("head", sub(ed, 0, nl))
        val b = TRow("p", sub(ed, nl + 1, ed.length).also { x -> var j = 0; while (j < x.length) { if (x[j] == '\n') x.replace(j, j + 1, " ") else j += 1 } })
        rows.removeAt(idx)
        rows.addAll(idx, listOf(a, b))
        tidy(b, 0)
    }
    // 줄 맨 앞에서 지우기 — 사진 · 표는 글자 한 개처럼 지워지고, 목록 · 소제목은 먼저 서식이 풀린다
    fun backAtStart(r: TRow): Boolean {
        val idx = rows.indexOf(r)
        if (idx < 0) return false
        if (r.fmt != "p") { lineFmt(r.fmt); return true }
        if (idx == 0) return false
        val prev = rows[idx - 1]
        if (prev is TRow) {
            val pe = prev.text()
            val ed = r.text()
            val nl = ed.indexOf('\n').let { if (it < 0) ed.length else it }
            val m = sub(pe, 0, pe.length)
            val at = m.length
            m.append(sub(ed, 0, nl))
            val np = TRow(prev.fmt, m)
            rows[idx - 1] = np
            if (nl < ed.length) rows[idx] = TRow("p", sub(ed, nl + 1, ed.length)) else rows.removeAt(idx)
            tidy(np, at)
            return true
        }
        rows.removeAt(idx - 1)
        tidy(r, 0)
        return true
    }

    // 옛 앱 deltaToBlocks — 편집기 줄을 저장할 덩이로
    fun blocks(): List<JsonObject> {
        class L(val html: String, val attr: String, val img: String? = null, val tbl: TbRow? = null)
        val lines = ArrayList<L>()
        rows.forEach { r ->
            when (r) {
                is PRow -> lines.add(L("", "", img = r.v))
                is TbRow -> lines.add(L("", "", tbl = r))
                is TRow -> {
                    val ed = r.text()
                    val ls = lineStarts(ed)
                    ls.forEachIndexed { i, st -> val en = if (i + 1 < ls.size) ls[i + 1] - 1 else ed.length; lines.add(L(lineHtml(ed, st, en), r.fmt)) }
                }
            }
        }
        val out = ArrayList<JsonObject>()
        val buf = ArrayList<String>()
        fun flush() {
            val v = buf.joinToString("<br>").replace(Regex("^(<br>)+"), "").replace(Regex("(<br>)+$"), "")
            buf.clear()
            if (Txt.richText(v).trim().isNotEmpty()) out.add(buildJsonObject { put("t", "text"); put("h", 1); put("v", v) })
        }
        lines.forEach { l ->
            if (l.tbl != null) {
                flush()
                val tb = l.tbl
                out.add(buildJsonObject {
                    put("t", "table"); put("head", if (tb.head) 1 else 0)
                    put("rows", JsonArray(tb.cells.map { r -> JsonArray(r.map { c -> JsonPrimitive(if (c.trim().isNotEmpty()) esc(c) else "") }) }))
                })
                return@forEach
            }
            if (l.img != null) { flush(); out.add(buildJsonObject { put("t", "photo"); put("v", l.img) }); return@forEach }
            if (l.attr == "bul" || l.attr == "num") {
                flush()
                val ord = if (l.attr == "num") 1 else 0
                if (Txt.richText(l.html).trim().isEmpty()) return@forEach
                val last = out.lastOrNull()
                if (last != null && last.s("t") == "list" && (last["ord"] as? JsonPrimitive)?.intOrNull == ord)
                    out[out.size - 1] = JsonObject(last + ("items" to JsonArray((last["items"] as JsonArray) + JsonPrimitive(l.html))))
                else out.add(buildJsonObject { put("t", "list"); put("ord", ord); put("items", JsonArray(listOf(JsonPrimitive(l.html)))) })
                return@forEach
            }
            if (l.attr == "head") {
                flush()
                val v = l.html.replace("<br>", " ").replace(Regex("\\s+"), " ").trim()
                if (Txt.richText(v).trim().isNotEmpty()) out.add(buildJsonObject { put("t", "head"); put("h", 1); put("v", v) })
                return@forEach
            }
            buf.add(l.html)
        }
        flush()
        return out
    }
}

@Composable
fun rememberRichDoc(init: List<JsonObject>): RichDoc = remember { RichDoc(init) }

// 옛 앱 RICH_TOOLS — 워드패드에 있는 것을 그대로 둔다
@Composable
private fun Tb(face: @Composable () -> Unit, red: Boolean = false, tbl: Boolean = false, onClick: () -> Unit) {
    // 옛 .rtool .rtb — 바탕 · 테두리 없음(투명 1px) · 모서리 8 · var(--tx) 14px 700 · 안쪽 8×12 · 높이 38↑ · 누르는 동안 var(--acs)
    //   .rtb.red — 글 · 테두리 var(--red)
    //   tbl — 옛 .qltblbar .rtb(표 도구줄): 바탕 var(--sf2) · 테두리 var(--bd) · 글 var(--th) 12px · 안쪽 6×10 · 높이 34↑, .warn 은 빨강
    val look = lookOf(Store.theme.collectAsState().value)
    val sh = androidx.compose.foundation.shape.RoundedCornerShape(8.dp)
    val src = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
    val down by src.collectIsPressedAsState()
    val fg = if (red) LocalSem.current.red else OldColor.of(if (tbl) 0xF1F7FC else 0xD6E2EC, look)
    val bg = if (down) OldColor.of(0x16344C, look) else if (tbl) OldColor.of(0x132633, look) else androidx.compose.ui.graphics.Color.Transparent
    val bd = if (red) fg else if (tbl) OldColor.of(0x1B2E3E, look) else androidx.compose.ui.graphics.Color.Transparent
    Box(Modifier.heightIn(min = if (tbl) 34.dp else 38.dp).clip(sh).background(bg).border(1.dp, bd, sh)
        .clickable(src, null, onClick = onClick).padding(horizontal = if (tbl) 10.dp else 12.dp, vertical = if (tbl) 6.dp else 8.dp), contentAlignment = Alignment.Center) {
        CompositionLocalProvider(LocalContentColor provides fg) {
            ProvideTextStyle(androidx.compose.ui.text.TextStyle(fontSize = if (tbl) 12.sp else 14.sp, fontWeight = if (tbl) FontWeight.Normal else FontWeight.Bold)) { face() }
        }
    }
}

/** 글 편집기 (옛 앱 openForm 의 type:'rich' 칸) — 도구줄은 글 칸 위에 붙인다 */
@Composable
fun RichEdit(doc: RichDoc, placeholder: String, isError: Boolean = false, extra: (@Composable () -> Unit)? = null) {
    val scope = rememberCoroutineScope()
    var photoMenu by remember { mutableStateOf(false) }
    val picker = rememberPicker(true) { files ->
        doc.status = t("사진 업로드 중…")
        scope.launch {
            val urls = files.mapNotNull { Photos.resize(it) }
            if (urls.size < files.size) Say.tell(t("사진을 불러오지 못했습니다"), kind = "bad")
            doc.insert(urls.map { u -> buildJsonObject { put("t", "photo"); put("v", u) } })
            doc.status = ""
        }
    }
    val sem = LocalSem.current
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        // 옛 .rtool — 바탕 var(--sf2) · 테두리 var(--bd) · 위 모서리 10 · 안쪽 6×7 · 사이 4
        val rLook = lookOf(Store.theme.collectAsState().value)
        val rSh = androidx.compose.foundation.shape.RoundedCornerShape(topStart = 10.dp, topEnd = 10.dp)
        Row(Modifier.fillMaxWidth().clip(rSh).background(OldColor.of(0x132633, rLook)).border(1.dp, OldColor.of(0x1B2E3E, rLook), rSh)
            .horizontalScroll(rememberScrollState()).padding(horizontal = 7.dp, vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            Tb({ Text(t("가"), fontWeight = FontWeight.Bold) }) { doc.style("b") }
            Tb({ Text(t("가"), fontStyle = FontStyle.Italic) }) { doc.style("i") }
            Tb({ Text(t("가"), textDecoration = TextDecoration.Underline) }) { doc.style("u") }
            Tb({ Text(t("가"), textDecoration = TextDecoration.LineThrough) }) { doc.style("s") }
            Spacer(Modifier.width(6.dp))
            Tb({ Text(t("소제목")) }) { doc.lineFmt("head") }
            Tb({ Text("•") }) { doc.lineFmt("bul") }
            Tb({ Text("1.") }) { doc.lineFmt("num") }
            Spacer(Modifier.width(6.dp))
            Tb({ Text(t("표")) }) { doc.table() }
            Spacer(Modifier.width(6.dp))
            Box {
                Tb({ Text(t("사진")) }) { photoMenu = true }
                DropdownMenu(photoMenu, { photoMenu = false }) {
                    DropdownMenuItem(text = { Text(t("촬영")) }, onClick = { photoMenu = false; picker.cam() })
                    DropdownMenuItem(text = { Text(t("앨범")) }, onClick = { photoMenu = false; picker.album() })
                }
            }
            if (doc.selPhoto != null) Tb({ Text(t("사진 삭제")) }, red = true) { doc.delPhoto() }
            extra?.invoke()
        }
        // 옛 .rich — 글자 var(--tx) · .ql-blank:before 같은 색 .45 · 목록 점·번호도 글자 색 (Quill 기본)
        val txtCol = MaterialTheme.colorScheme.onSurface.toArgb()
        val hintCol = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.45f).toArgb()
        val muted = MaterialTheme.colorScheme.onSurface.toArgb()
        val line = if (isError) sem.red else sem.line
        Column(Modifier.fillMaxWidth().border(1.dp, line, MaterialTheme.shapes.small).padding(10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            val empty = doc.rows.size == 1 && (doc.rows[0] as? TRow)?.text()?.isEmpty() == true
            doc.rows.forEachIndexed { i, r ->
                key(r.key) {
                    when (r) {
                        is TRow -> RichLine(doc, r, if (empty && i == 0) placeholder else "", txtCol, hintCol, muted)
                        is PRow -> PhotoImg(r.v, Modifier.fillMaxWidth().heightIn(max = 320.dp)
                            .border(if (doc.selPhoto == r.key) 3.dp else 0.dp, if (doc.selPhoto == r.key) MaterialTheme.colorScheme.primary else androidx.compose.ui.graphics.Color.Transparent)
                            .clickable { doc.selPhoto = r.key; doc.tblOn = null }, 1200, crop = false)
                        is TbRow -> TableEdit(doc, r)
                    }
                }
            }
        }
        // 옛 .rst{12px · .8 · 위 6 · #7ab5d8} — 사진 올리는 중 같은 알림
        val rlk = lookOf(Store.theme.collectAsState().value)
        if (doc.status.isNotEmpty()) Text(doc.status, Modifier.padding(top = 6.dp).alpha(0.8f), fontSize = 12.sp, color = OldColor.of(0x7AB5D8, rlk))
        // 옛 .fhint(12px · var(--tm) · 위 7) — 두 줄
        Text(t("자유롭게 작성하세요. 사진이 포함된 글을 복사해 붙여넣으면 사진도 그 위치에 들어갑니다.") + "\n" + t("사진은 글자처럼 백스페이스로 삭제할 수 있습니다."),
            Modifier.padding(top = 7.dp), fontSize = 12.sp, color = OldColor.of(0x6E8497, rlk))
    }
}

private class REdit(c: Context) : EditText(c) {
    var onSel: ((Int, Int) -> Unit)? = null
    override fun onSelectionChanged(selStart: Int, selEnd: Int) { super.onSelectionChanged(selStart, selEnd); onSel?.invoke(selStart, selEnd) }
}

@Composable
private fun RichLine(doc: RichDoc, r: TRow, hint: String, txtCol: Int, hintCol: Int, muted: Int) {
    val fmt = r.fmt
    val want = r.want
    AndroidView(modifier = Modifier.fillMaxWidth(), factory = { ctx ->
        REdit(ctx).apply {
            background = null
            setPadding(0, 0, 0, 0)
            setTextColor(txtCol)
            setHintTextColor(hintCol)
            setText(r.ed, android.widget.TextView.BufferType.EDITABLE)
            r.ed = text
            r.et = this
            var insAt = -1; var insN = 0
            addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
                override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) { insAt = start; insN = count }
                override fun afterTextChanged(s: Editable) {
                    if (insN > 0 && r.pending.isNotEmpty()) {
                        val a = insAt; val b = (insAt + insN).coerceAtMost(s.length)
                        r.pending.forEach { (tg, on) -> setTag(s, a, b, tg, on) }
                    }
                    insN = 0
                    if (r.fmt == "bul" || r.fmt == "num") remark(s, r.fmt, (28 * resources.displayMetrics.density).toInt(), muted)
                    if (r.fmt == "head" && s.indexOf('\n') >= 0) post { doc.headEnter(r) }
                }
            })
            onSel = { _, _ -> if (insN == 0) r.pending.clear() }
            setOnFocusChangeListener { _, f -> if (f) { doc.focus = r.key; doc.selPhoto = null; doc.tblOn = null } }
            setOnKeyListener { _, code, ev ->
                if (code == KeyEvent.KEYCODE_DEL && ev.action == KeyEvent.ACTION_DOWN && selectionStart == 0 && selectionEnd == 0) doc.backAtStart(r) else false
            }
        }
    }, update = { et ->
        et.hint = hint
        et.setTextSize(TypedValue.COMPLEX_UNIT_SP, if (fmt == "head") 18f else 16f)
        et.setTypeface(null, if (fmt == "head") Typeface.BOLD else Typeface.NORMAL)
        remark(et.text, fmt, (28 * et.resources.displayMetrics.density).toInt(), muted)
        if (want != null) {
            r.want = null
            et.post {
                et.requestFocus()
                et.setSelection(want.coerceIn(0, et.text.length))
                (et.context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager)?.showSoftInput(et, 0)
            }
        }
    })
}

// ── 편집기 안의 표 — 칸을 누르면 그 자리에서 고친다 (옛 앱 4.118 · TBL_BTNS · tblDo)
@Composable
private fun TableEdit(doc: RichDoc, tb: TbRow) {
    val sem = LocalSem.current
    val scope = rememberCoroutineScope()
    Column(Modifier.fillMaxWidth().border(1.dp, if (doc.tblOn == tb.key) MaterialTheme.colorScheme.primary else sem.line), verticalArrangement = Arrangement.spacedBy(0.dp)) {
        Column(Modifier.horizontalScroll(rememberScrollState())) {
            tb.cells.forEachIndexed { ri, row ->
                Row {
                    row.forEachIndexed { ci, c ->
                        val hd = tb.head && ri == 0
                        OutlinedTextField(c, { v -> row[ci] = v }, Modifier.width(120.dp).onFocusIn { doc.tblOn = tb.key; doc.focus = null; doc.selPhoto = null; tb.at = ri to ci },
                            textStyle = LocalTextStyle.current.copy(fontSize = 16.sp, fontWeight = if (hd) FontWeight.Bold else FontWeight.Normal), singleLine = false, shape = OldFieldShape, colors = oldFieldColors())
                    }
                }
            }
        }
        if (doc.tblOn == tb.key) Row(Modifier.horizontalScroll(rememberScrollState()).padding(6.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            listOf("row+" to "+ 줄", "col+" to "+ 칸", "row-" to "행 삭제", "col-" to "칸 삭제", "head" to "머리글 행", "kill" to "표 삭제").forEach { (k, name) ->
                Tb({ Text(t(name)) }, red = k == "kill", tbl = true) {
                    val n = tb.cells.size; val w = tb.cells.firstOrNull()?.size ?: 0
                    val (r0, c0) = if (tb.at.first in 0 until n) tb.at else (n - 1) to 0
                    when (k) {
                        "row+" -> if (n >= TBL_MAX_ROW) Say.tell(I18n.tsub("줄은 {n}개까지 넣을 수 있습니다.", mapOf("n" to TBL_MAX_ROW)))
                                  else { tb.cells.add(minOf(n, r0 + 1), MutableList(w) { "" }.toMutableStateList()); tb.at = minOf(n, r0 + 1) to minOf(c0, w - 1) }
                        "col+" -> if (w >= TBL_MAX_COL) Say.tell(I18n.tsub("칸은 {n}개까지 넣을 수 있습니다.", mapOf("n" to TBL_MAX_COL)))
                                  else { val at = minOf(w, c0 + 1); tb.cells.forEach { it.add(at, "") }; tb.at = r0 to at }
                        "row-" -> if (n <= 1) Say.tell(t("줄이 하나뿐이라 지울 수 없습니다."))
                                  else { val at = minOf(r0, n - 1); tb.cells.removeAt(at); tb.at = minOf(at, tb.cells.size - 1) to c0 }
                        "col-" -> if (w <= 1) Say.tell(t("칸이 하나뿐이라 지울 수 없습니다."))
                                  else { val at = minOf(c0, w - 1); tb.cells.forEach { if (at < it.size) it.removeAt(at) }; tb.at = r0 to minOf(at, w - 2) }
                        "head" -> tb.head = !tb.head
                        "kill" -> scope.launch {
                            if (Say.ask(t("이 표를 지울까요?"), ok = t("삭제"), warn = true)) {
                                val i = doc.rows.indexOfFirst { it.key == tb.key }
                                if (i >= 0) doc.rows.removeAt(i)
                                doc.tblOn = null
                                doc.tidyUp()
                            }
                        }
                    }
                }
            }
        }
    }
}

private fun Modifier.onFocusIn(f: () -> Unit): Modifier = this.onFocusChanged { if (it.isFocused) f() }
