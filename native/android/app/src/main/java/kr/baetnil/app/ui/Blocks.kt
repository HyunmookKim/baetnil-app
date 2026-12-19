package kr.baetnil.app.ui

import androidx.compose.foundation.border
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.serialization.json.*
import kr.baetnil.app.data.Store
import kr.baetnil.app.data.s

// ★ 글 덩이 그리기 — 옛 앱 renderBlocks · richInl · richSafe · richInline · richListHtml · tblNorm · tblHtml 그대로.
//   덩이: text(h:1 이면 <b><i><u><s><br> 만 든 안전한 글자, 없으면 옛 글 — **굵게** 와 줄바꿈만) · head · list(ord · items) · table · photo
//   연재(뉴스 ▸ 연재)와 커뮤니티 글이 함께 쓴다 — 문 하나.
object Rich {
    private val ENT = mapOf("&lt;" to "<", "&gt;" to ">", "&quot;" to "\"", "&#39;" to "'", "&nbsp;" to " ", "&amp;" to "&")
    private fun unent(s: String): String = Regex("&(#\\d+|#x[0-9a-fA-F]+|lt|gt|quot|amp|nbsp|#39);").replace(s) { m ->
        val v = m.value
        ENT[v] ?: runCatching {
            val cp = if (v.startsWith("&#x")) v.substring(3, v.length - 1).toInt(16) else v.substring(2, v.length - 1).toInt()
            String(Character.toChars(cp))
        }.getOrDefault(v)
    }.replace(' ', ' ')

    /** 서식이 든 글자 (richSafe) — 허락한 꼬리표만 살리고 나머지는 알맹이 글자만 */
    //   ui = 앱이 쓴 사전 글자일 때만 — 꼬리표의 style="color:#…" 를 살린다 (옛 앱은 그런 글자를 innerHTML 로 넣었다.
    //   사람이 쓴 글은 옛 richClean 처럼 색을 버린다). 색은 고른 모양에 맞춰 바꿔 준다 (OldColor).
    fun safe(html: String?, bold: androidx.compose.ui.graphics.Color? = null, ui: ((Int) -> androidx.compose.ui.graphics.Color)? = null): AnnotatedString = buildAnnotatedString {
        val src = html ?: ""
        if (!src.contains('<')) { append(unent(src)); return@buildAnnotatedString }
        val stack = ArrayList<String>()
        val cols = ArrayList<androidx.compose.ui.graphics.Color?>()   // stack 과 같은 자리 — 그 꼬리표가 연 색
        var i = 0
        fun styleOf(tags: List<String>) = SpanStyle(
            fontWeight = if ("b" in tags) FontWeight.Bold else null,
            color = cols.lastOrNull { it != null } ?: if ("b" in tags && bold != null) bold else androidx.compose.ui.graphics.Color.Unspecified,
            fontStyle = if ("i" in tags) FontStyle.Italic else null,
            textDecoration = listOfNotNull(if ("u" in tags) TextDecoration.Underline else null, if ("s" in tags) TextDecoration.LineThrough else null)
                .let { if (it.isEmpty()) null else TextDecoration.combine(it) })
        val map = mapOf("b" to "b", "strong" to "b", "i" to "i", "em" to "i", "u" to "u", "s" to "s", "strike" to "s", "del" to "s")
        while (i < src.length) {
            val lt = src.indexOf('<', i)
            val txt = if (lt < 0) src.substring(i) else src.substring(i, lt)
            if (txt.isNotEmpty()) { val st = pushStyle(styleOf(stack)); append(unent(txt)); pop(st) }
            if (lt < 0) break
            val gt = src.indexOf('>', lt); if (gt < 0) { append(unent(src.substring(lt))); break }
            val tag = src.substring(lt + 1, gt).trim()
            val close = tag.startsWith("/")
            val name = tag.removePrefix("/").split(Regex("[\\s/]"))[0].lowercase()
            if (name == "br") append("\n")
            else map[name]?.let { k ->
                if (close) { val at = stack.lastIndexOf(k); if (at >= 0) { stack.removeAt(at); cols.removeAt(at) } }
                else {
                    stack.add(k)
                    cols.add(if (ui == null) null else Regex("color\\s*:\\s*#([0-9a-fA-F]{6})").find(tag)?.let { m -> ui(m.groupValues[1].toInt(16)) })
                }
            }
            i = gt + 1
        }
    }
    /** 옛 글자 한 덩이 (richInline) — **굵게** 와 줄바꿈만 */
    fun inline(s: String?, bold: androidx.compose.ui.graphics.Color? = null): AnnotatedString = buildAnnotatedString {
        val src = s ?: ""; var at = 0
        Regex("\\*\\*([^*\\n]+)\\*\\*").findAll(src).forEach { m ->
            append(src.substring(at, m.range.first))
            val st = pushStyle(SpanStyle(fontWeight = FontWeight.Bold, color = bold ?: androidx.compose.ui.graphics.Color.Unspecified)); append(m.groupValues[1]); pop(st)
            at = m.range.last + 1
        }
        append(src.substring(at))
    }
    fun inl(x: JsonObject, bold: androidx.compose.ui.graphics.Color? = null): AnnotatedString =
        if ((x["h"] as? JsonPrimitive)?.let { it.booleanOrNull == true || it.intOrNull == 1 || it.content == "1" } == true) safe(x.s("v"), bold) else inline(x.s("v"), bold)

    // 표를 반듯하게 (tblNorm) — 클라우드에서 온 표는 {w, cells} 로 눕혀서 온다
    data class Tbl(val head: Boolean, val rows: List<List<String>>)
    fun tblNorm(x: JsonObject): Tbl {
        var rows: MutableList<List<String>> = ((x["rows"] as? JsonArray) ?: JsonArray(emptyList())).take(60).map { r ->
            ((r as? JsonArray)?.toList() ?: listOf(r)).take(12).map { c -> (c as? JsonPrimitive)?.contentOrNull ?: "" }
        }.toMutableList()
        val cells = x["cells"] as? JsonArray
        if (rows.isEmpty() && cells != null) {
            val w = maxOf(1, minOf(12, (x["w"] as? JsonPrimitive)?.doubleOrNull?.toInt() ?: 1))
            var i = 0
            while (i < cells.size && rows.size < 60) { rows.add(cells.subList(i, minOf(cells.size, i + w)).map { (it as? JsonPrimitive)?.contentOrNull ?: "" }); i += w }
        }
        val w = rows.maxOfOrNull { it.size } ?: 0
        rows = rows.map { r -> r + List(w - r.size) { "" } }.toMutableList()
        if (rows.isEmpty()) rows = mutableListOf(listOf("", ""), listOf("", ""))
        val h = (x["head"] as? JsonPrimitive)?.let { it.booleanOrNull == true || (it.doubleOrNull ?: 0.0) != 0.0 } == true
        return Tbl(h, rows)
    }
}

/** 덩이들을 차례대로 그린다 (renderBlocks). 사진을 누르면 그 글의 사진만 모아 크게 본다. */
@Composable
fun Blocks(blocks: List<JsonObject>) {
    val look = lookOf(Store.theme.collectAsState().value)
    val th = OldColor.of(0xF1F7FC, look); val body = OldColor.of(0xDFE8F2, look); val bd = OldColor.of(0x1B2E3E, look); val sf2 = OldColor.of(0x0E1B26, look)
    val photos = remember(blocks) { blocks.filter { it.s("t") == "photo" }.mapNotNull { it.s("v") } }
    var view by remember { mutableStateOf<Int?>(null) }
    val uri = androidx.compose.ui.platform.LocalUriHandler.current
    var np = 0
    Column {
        blocks.forEach { x ->
            when (x.s("t")) {
                "photo" -> {
                    val k = np++
                    PhotoImg(x.s("v") ?: "", Modifier.fillMaxWidth().padding(vertical = 10.dp).clip(RoundedCornerShape(10.dp)).clickable { view = k }, 1200, crop = false)
                }
                "head" -> Text(Rich.inl(x, th), Modifier.padding(start = 14.dp, end = 14.dp, top = 18.dp, bottom = 2.dp), fontSize = 16.5.sp, fontWeight = FontWeight.Bold, lineHeight = 24.sp, color = th)
                "table" -> {
                    val T = Rich.tblNorm(x)
                    Box(Modifier.padding(14.dp).horizontalScroll(rememberScrollState())) {
                        Column(Modifier.border(1.dp, bd, RoundedCornerShape(6.dp))) {
                            T.rows.forEachIndexed { ri, r ->
                                val hd = T.head && ri == 0
                                Row(Modifier.height(IntrinsicSize.Min).then(if (hd) Modifier.background(sf2) else Modifier)) {
                                    r.forEachIndexed { ci, c ->
                                        Box(Modifier.fillMaxHeight().then(if (ci > 0) Modifier.border(0.5.dp, bd) else Modifier).padding(horizontal = 10.dp, vertical = 7.dp).widthIn(min = 60.dp, max = 260.dp)) {
                                            Text(Rich.safe(c, th), fontSize = 14.sp, fontWeight = if (hd) FontWeight.ExtraBold else null, color = if (hd) th else body)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                "list" -> Column(Modifier.padding(horizontal = 14.dp, vertical = 8.dp)) {
                    val ord = (x["ord"] as? JsonPrimitive)?.let { it.booleanOrNull == true || (it.doubleOrNull ?: 0.0) != 0.0 } == true
                    ((x["items"] as? JsonArray) ?: JsonArray(emptyList())).forEachIndexed { i, it ->
                        Row(Modifier.padding(vertical = 3.dp)) {
                            Text(if (ord) "${i + 1}." else "•", Modifier.width(26.dp), fontSize = 14.5.sp, color = body)
                            Text(Rich.safe((it as? JsonPrimitive)?.contentOrNull, th), fontSize = 14.5.sp, lineHeight = 24.sp, color = body)
                        }
                    }
                }
                // 옛 introInner — 유튜브 줄은 눌러서 여는 단추 하나 (앱 안에 띄우지 않는다)
                "video" -> androidx.compose.material3.OutlinedButton({ runCatching { uri.openUri(x.s("v") ?: "") } }, Modifier.padding(vertical = 6.dp)) {
                    Text(kr.baetnil.app.t("유튜브 열기"))
                }
                else -> Text(Rich.inl(x, th), Modifier.padding(14.dp), fontSize = 14.5.sp, lineHeight = 24.6.sp, color = body)
            }
        }
    }
    view?.let { i -> PhotoViewer(photos, i) { view = null } }
}
