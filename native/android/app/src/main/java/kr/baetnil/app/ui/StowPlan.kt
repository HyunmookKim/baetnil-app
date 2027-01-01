package kr.baetnil.app.ui

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.util.Base64
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import kotlinx.coroutines.launch
import kr.baetnil.app.I18n
import kotlinx.serialization.json.*
import kr.baetnil.app.BuildConfig
import kr.baetnil.app.data.*
import kr.baetnil.app.Auth
import kr.baetnil.app.data.Json
import kr.baetnil.app.t
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLDecoder
import java.security.MessageDigest

// ★ 적재 배치도 — 옛 앱 적재표 「도면」 보기 (#mapWrap · #map · #fp · #shLayer · .box · .mark · .mapzoom · #hint · #fpNone · #dgPick)
//   · 도면 그림은 옛 앱 dgimgs 'plan' 기록 그대로 읽는다: url · img · ref 'seed' · 'seed:<선종>' · 'lib:<번호>' · small(작은 사본)
//   · 도면이 없고 칸이 전부 퍼스트45 기본 칸이면 퍼스트45 도면 (옛 앱 seedDgIfNeeded)
//   · 그림 밝기를 재서 흰색 화면에서는 밝은 선 그림을, 노을·검정에서는 짙은 선 그림을 뒤집는다 (옛 앱 5.31 dgToneOf)
//   · 칸 색: 선 모양 = 칸 종류(실선 바닥 · 점선 벽면·선반), 테두리 색 = 층, 채움 = 물건 유무, 흰 테두리 = 고른 칸
//   · 확대 1~6배, 두 손가락 · [+][−][⤢]. 확대 전에는 끌면 화면이 넘어간다. 6 넘게 끌면 누른 것이 아니다.

// ── 앱에 든 기본 도면 (빌드 때 ci/dg-extract.js 가 옛 앱에서 그대로 뽑은 것)
object Dg {
    val KEYS = listOf("first45", "sail", "power", "fishing")
    private var data: JsonObject? = null
    fun data(c: Context): JsonObject = data ?: runCatching {
        Json.parse(c.assets.open("i18n/dg.json").bufferedReader().use { it.readText() }).jsonObject
    }.getOrDefault(JsonObject(emptyMap())).also { data = it }
    fun seedIds(c: Context): Set<String> =
        (data(c)["seedLockers"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content }?.toSet() ?: emptySet()
    fun entry(c: Context, k: String): JsonObject? = data(c)[k] as? JsonObject
    // 옛 앱 LOCKER_SEED 통째 (복원 때 칸 정보 없는 예전 백업이 쓴다)
    fun lockerSeed(c: Context): List<JsonObject> = (data(c)["lockerSeed"] as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()
}

// 옛 앱 typeBase — 어선(fishery)은 낚시·유어선 그림을 쓴다
fun typeBase(t: String?) = if (t == "fishery") "fishing" else (t ?: "")

// ── 그림 한 장 (사진·PNG 같은 비트맵 또는 기본 도면 SVG)
class SvgEl(val path: android.graphics.Path, val stroke: Int, val width: Float, val dash: FloatArray?, val roundJoin: Boolean, val roundCap: Boolean)
class SvgDoc(val vw: Float, val vh: Float, val els: List<SvgEl>)

sealed class Pic {
    abstract val w: Float
    abstract val h: Float
    // photo = 옛 앱 #map img[src^=data:image/png|jpeg|https] — 그림자 · 불투명도 .94
    class Bmp(val img: ImageBitmap, val photo: Boolean, val tone: String) : Pic() {
        override val w get() = img.width.toFloat()
        override val h get() = img.height.toFloat()
    }
    class Vec(val doc: SvgDoc) : Pic() {
        override val w get() = doc.vw
        override val h get() = doc.vh
    }
}

object PicLoad {
    private val mem = android.util.LruCache<String, Pic>(6)

    // 옛 앱 SVG 는 <path d=…> · <circle> 뿐이다 (fill="none" · stroke · stroke-width · stroke-linejoin · stroke-linecap · stroke-dasharray)
    fun svg(src: String): SvgDoc? = runCatching {
        val vb = Regex("viewBox=\"([^\"]+)\"").find(src)?.groupValues?.get(1)?.trim()?.split(Regex("[ ,]+"))?.map { it.toFloat() }
        val vw = vb?.getOrNull(2) ?: 400f; val vh = vb?.getOrNull(3) ?: 1000f
        val els = ArrayList<SvgEl>()
        Regex("<(path|circle)\\b([^>]*)/?>").findAll(src).forEach { m ->
            val a = HashMap<String, String>()
            Regex("([\\w-]+)=\"([^\"]*)\"").findAll(m.groupValues[2]).forEach { a[it.groupValues[1]] = it.groupValues[2] }
            val stroke = a["stroke"]?.let { col(it) } ?: return@forEach
            val p = if (m.groupValues[1] == "circle") android.graphics.Path().apply {
                addCircle(a["cx"]!!.toFloat(), a["cy"]!!.toFloat(), a["r"]!!.toFloat(), android.graphics.Path.Direction.CW)
            } else pathD(a["d"] ?: return@forEach)
            val dash = a["stroke-dasharray"]?.trim()?.split(Regex("[ ,]+"))?.mapNotNull { it.toFloatOrNull() }?.takeIf { it.isNotEmpty() }
                ?.let { if (it.size % 2 == 1) (it + it) else it }?.toFloatArray()
            els += SvgEl(p, stroke, a["stroke-width"]?.toFloatOrNull() ?: 1f, dash, a["stroke-linejoin"] == "round", a["stroke-linecap"] == "round")
        }
        SvgDoc(vw, vh, els)
    }.getOrNull()

    private fun col(s: String): Int? {
        val h = s.trim().removePrefix("#")
        if (!s.trim().startsWith("#")) return null
        val full = if (h.length == 3) h.map { "$it$it" }.joinToString("") else h
        return full.toLongOrNull(16)?.toInt()?.or(0xFF000000.toInt())
    }

    // SVG 경로 — M L H V C S Q T Z (큰 글자 = 절대, 작은 글자 = 상대)
    private fun pathD(d: String): android.graphics.Path {
        val p = android.graphics.Path()
        val tok = Regex("[MmLlHhVvCcSsQqTtZz]|-?\\d*\\.?\\d+(?:[eE][-+]?\\d+)?").findAll(d).map { it.value }.toList()
        var i = 0; var cmd = 'M'; var x = 0f; var y = 0f; var sx = 0f; var sy = 0f; var cx2 = 0f; var cy2 = 0f
        fun num() = tok[i++].toFloat()
        while (i < tok.size) {
            val tk = tok[i]
            if (tk.length == 1 && tk[0].isLetter()) { cmd = tk[0]; i++; if (cmd == 'Z' || cmd == 'z') { p.close(); x = sx; y = sy; continue } }
            val rel = cmd.isLowerCase()
            val ox = if (rel) x else 0f; val oy = if (rel) y else 0f
            when (cmd.uppercaseChar()) {
                'M' -> { x = ox + num(); y = oy + num(); p.moveTo(x, y); sx = x; sy = y; cmd = if (rel) 'l' else 'L'; cx2 = x; cy2 = y }
                'L' -> { x = ox + num(); y = oy + num(); p.lineTo(x, y); cx2 = x; cy2 = y }
                'H' -> { x = ox + num(); p.lineTo(x, y); cx2 = x; cy2 = y }
                'V' -> { y = oy + num(); p.lineTo(x, y); cx2 = x; cy2 = y }
                'C' -> { val a1 = ox + num(); val b1 = oy + num(); val a2 = ox + num(); val b2 = oy + num(); x = ox + num(); y = oy + num()
                    p.cubicTo(a1, b1, a2, b2, x, y); cx2 = a2; cy2 = b2 }
                'S' -> { val a1 = 2 * x - cx2; val b1 = 2 * y - cy2; val a2 = ox + num(); val b2 = oy + num(); x = ox + num(); y = oy + num()
                    p.cubicTo(a1, b1, a2, b2, x, y); cx2 = a2; cy2 = b2 }
                'Q' -> { val a1 = ox + num(); val b1 = oy + num(); x = ox + num(); y = oy + num(); p.quadTo(a1, b1, x, y); cx2 = a1; cy2 = b1 }
                'T' -> { val a1 = 2 * x - cx2; val b1 = 2 * y - cy2; x = ox + num(); y = oy + num(); p.quadTo(a1, b1, x, y); cx2 = a1; cy2 = b1 }
                else -> i++
            }
        }
        return p
    }

    // 옛 앱 dgToneOf — 120 폭으로 줄여 재서, 투명한 곳이 15% 넘으면 선 그림(밝으면 line · 짙으면 dark), 아니면 solid
    private fun tone(b: android.graphics.Bitmap): String = runCatching {
        val W = 120; val H = maxOf(1, Math.round(120f * b.height / maxOf(1, b.width)))
        val s = android.graphics.Bitmap.createScaledBitmap(b, W, H, true)
        val px = IntArray(W * H); s.getPixels(px, 0, W, 0, 0, W, H)
        var clear = 0; var ink = 0.0; var lum = 0.0
        for (c in px) {
            val a = c ushr 24
            if (a < 24) { clear++; continue }
            ink += a; lum += (0.2126 * ((c shr 16) and 255) + 0.7152 * ((c shr 8) and 255) + 0.0722 * (c and 255)) * a
        }
        if (clear > px.size * 0.15 && ink > 0) (if (lum / ink >= 128) "line" else "dark") else "solid"
    }.getOrDefault("solid")

    private fun bitmap(bytes: ByteArray, photo: Boolean): Pic? {
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, o)
        var smp = 1; while (maxOf(o.outWidth, o.outHeight) / smp > 2400) smp *= 2
        val b = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = smp }) ?: return null
        return Pic.Bmp(b.asImageBitmap(), photo, tone(b))
    }

    private fun sha(s: String) = MessageDigest.getInstance("SHA-1").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }

    // 남의 주소 그림은 기기에 한 장 남겨 둔다 — 배 위에는 인터넷이 없다 (옛 앱 dgCache)
    private fun fetch(c: Context, url: String): ByteArray? {
        val f = File(File(c.cacheDir, "dg").apply { mkdirs() }, sha(url))
        if (f.exists() && f.length() > 0) return f.readBytes()
        return runCatching {
            val k = URL(url).openConnection() as HttpURLConnection
            k.connectTimeout = 15000; k.readTimeout = 30000
            k.setRequestProperty("User-Agent", "Baetnil/" + BuildConfig.VERSION_NAME + " (Android; +https://baetnil.com)")
            if (k.responseCode != 200) null else k.inputStream.use { it.readBytes() }.also { f.writeBytes(it) }
        }.getOrNull()
    }

    // 주소 하나(https · data:) → 그림
    suspend fun load(c: Context, src: String): Pic? = withContext(Dispatchers.IO) {
        mem.get(src)?.let { return@withContext it }
        val p: Pic? = runCatching {
            when {
                src.startsWith("data:image/svg") -> {
                    val body = src.substringAfter(",")
                    svg(if (src.substringBefore(",").contains(";base64")) String(Base64.decode(body, Base64.DEFAULT)) else URLDecoder.decode(body, "UTF-8"))?.let { Pic.Vec(it) }
                }
                src.startsWith("data:") -> bitmap(Base64.decode(src.substringAfter(","), Base64.DEFAULT),
                    src.startsWith("data:image/png") || src.startsWith("data:image/jpeg"))
                src.startsWith("http") -> fetch(c, src)?.let { bitmap(it, src.startsWith("https")) }
                else -> null
            }
        }.getOrNull()
        if (p != null) mem.put(src, p)
        p
    }

    // 기본 도면 하나 — side 면 측면도 (옛 dgSeedUrl(kind, key): kind==='side' ? side : plan)
    suspend fun seed(c: Context, key: String, side: Boolean = false): Pic? {
        val e = Dg.entry(c, key) ?: return null
        val f = if (side) "side" else "plan"
        e.s(f)?.let { return load(c, it) }
        val s = e.s(f + "Svg") ?: return null
        mem.get("seed:$f:$key")?.let { return it }
        return withContext(Dispatchers.Default) { svg(s)?.let { Pic.Vec(it) } }?.also { mem.put("seed:$f:$key", it) }
    }

    // 옛 dgCacheSet — 앱 창고에 올린 도면을 기기에 복사해 둔다 (오프라인에서도 보이게)
    fun libSet(c: Context, id: String, url: String) {
        if (id.isEmpty() || url.isEmpty()) return
        runCatching { File(File(c.filesDir, "dglib").apply { mkdirs() }, sha(id)).writeText(url) }
    }

    // 공개 도면 그림 — dglibimg/<번호>.img. 한 번 받으면 기기에 남긴다 (옛 앱 dgCacheGet/Set)
    suspend fun libSrc(c: Context, id: String): String? {
        val f = File(File(c.filesDir, "dglib").apply { mkdirs() }, sha(id))
        if (f.exists() && f.length() > 0) return f.readText()
        if (Auth.user() == null) return null
        return runCatching {
            val d = com.google.firebase.firestore.FirebaseFirestore.getInstance().collection("dglibimg").document(id).get().await()
            (d.getString("img") ?: "").takeIf { it.isNotEmpty() }?.also { f.writeText(it) }
        }.getOrNull()
    }

    // 옛 앱 dgFromArr + dgShowSrc + dgFallback — 이 배 도면 기록(평면도 · 측면도 · 더 넣은 도면) → 그림
    //   기본 도면 ref 는 그 기록의 자리(id)를 따른다 — 측면도면 측면도 그림 (옛 dgSeedUrl(d.id, …))
    suspend fun plan(c: Context, rec: JsonObject): Pic? {
        val small = rec.s("small")
        val side = rec.s("id") == "side"
        val main: Pic? = when {
            !rec.s("url").isNullOrEmpty() -> load(c, rec.s("url")!!)
            !rec.s("img").isNullOrEmpty() -> load(c, rec.s("img")!!)
            rec.s("ref") == "seed" -> seed(c, "first45", side)
            rec.s("ref")?.startsWith("seed:") == true -> seed(c, rec.s("ref")!!.removePrefix("seed:"), side)
            rec.s("ref")?.startsWith("lib:") == true -> libSrc(c, rec.s("ref")!!.removePrefix("lib:").trim())?.let { load(c, it) }
            else -> null
        }
        return main ?: small?.takeIf { it.isNotEmpty() }?.let { load(c, it) }
    }
}

// 옛 앱 CSS — img.dgline 은 흰색 화면에서, img.dgdark 는 노을·검정에서 invert(1) hue-rotate(180deg)
// 둘을 합친 행렬: 결과 = 255 − H·색  (H = hue-rotate(180°) 행렬)
private val INVERT_HUE = ColorMatrix(floatArrayOf(
    0.574f, -1.43f, -0.144f, 0f, 255f,
    -0.426f, -0.43f, -0.144f, 0f, 255f,
    -0.426f, -1.43f, 0.856f, 0f, 255f,
    0f, 0f, 0f, 1f, 0f))

private fun flips(tone: String, look: Look) = (tone == "line" && look == Look.Light) || (tone == "dark" && look != Look.Light)

private fun invertHue(c: Int): Int {
    val r = (c shr 16) and 255; val g = (c shr 8) and 255; val b = c and 255
    fun ch(a: Float, bb: Float, cc: Float) = (255f - (a * r + bb * g + cc * b)).coerceIn(0f, 255f).toInt()
    return (c and 0xFF000000.toInt()) or (ch(-0.574f, 1.43f, 0.144f) shl 16) or (ch(0.426f, 0.43f, 0.144f) shl 8) or ch(0.426f, 1.43f, -0.856f)
}

// 그림을 상자에 맞춰 그린다 (contain). 적재표 도면은 폭에 꽉 맞춘다 — 상자 비율이 그림 비율과 같다.
@Composable
fun PicView(pic: Pic, modifier: Modifier) {
    val look = lookOf(Store.theme.collectAsState().value)
    Canvas(modifier) { drawPic(pic, look) }
}

private fun DrawScope.drawPic(pic: Pic, look: Look, alpha: Float = 1f) {
    val k = minOf(size.width / pic.w, size.height / pic.h)
    val dw = pic.w * k; val dh = pic.h * k
    val ox = (size.width - dw) / 2; val oy = (size.height - dh) / 2
    when (pic) {
        is Pic.Bmp -> drawImage(pic.img, IntOffset0, IntSize(pic.img.width, pic.img.height),
            androidx.compose.ui.unit.IntOffset(ox.toInt(), oy.toInt()), IntSize(dw.toInt(), dh.toInt()), alpha = alpha,
            colorFilter = if (flips(pic.tone, look)) ColorFilter.colorMatrix(INVERT_HUE) else null)
        is Pic.Vec -> drawIntoCanvas { cv ->
            val nc = cv.nativeCanvas
            nc.save(); nc.translate(ox, oy); nc.scale(k, k)
            val flip = look == Look.Light          // 기본 도면은 투명 바탕 + 밝은 선 = line
            pic.doc.els.forEach { e ->
                val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    style = Paint.Style.STROKE; strokeWidth = e.width
                    color = if (flip) invertHue(e.stroke) else e.stroke
                    this.alpha = (alpha * 255).toInt()
                    strokeJoin = if (e.roundJoin) Paint.Join.ROUND else Paint.Join.MITER
                    strokeCap = if (e.roundCap) Paint.Cap.ROUND else Paint.Cap.BUTT
                    pathEffect = e.dash?.let { DashPathEffect(it, 0f) }
                }
                nc.drawPath(e.path, p)
            }
            nc.restore()
        }
    }
}
private val IntOffset0 = androidx.compose.ui.unit.IntOffset(0, 0)

// 옛 앱 SHAPE_STYLES — 벽 · 칸막이 · 점선 · 주의 · 표시
internal data class ShSt(val color: Int, val w: Float, val dash: FloatArray?)
internal val SH_STYLES = mapOf(
    "wall" to ShSt(0xDFE8F2, 2.4f, null), "part" to ShSt(0x9FB3C8, 1.6f, null),
    "dash" to ShSt(0x8FA3B8, 1.4f, floatArrayOf(5f, 4f)), "warn" to ShSt(0xE0A94A, 2.0f, null), "note" to ShSt(0x4AD9FF, 1.8f, null))

// 이 배 평면도 그림을 고른다 — 기록이 없고 칸이 전부 기본 칸이면 퍼스트45 (옛 앱 seedDgIfNeeded)
@Composable
fun rememberPlanPic(lockers: List<JsonObject>): Pair<Pic?, Boolean> {
    val c = LocalContext.current
    val dg by Store.recs("dgimgs").collectAsState(initial = emptyList())
    val rec = dg.firstOrNull { it.s("id") == "plan" }
    val hasSide = dg.any { it.s("id") == "side" }
    val seeded = rec == null && !hasSide && lockers.isNotEmpty() && Dg.seedIds(c).let { ids -> lockers.all { (it.s("id") ?: "") in ids } }
    val key = (rec?.let { Json.str(it) } ?: "") + "|" + seeded
    var pic by remember { mutableStateOf<Pic?>(null) }
    var done by remember { mutableStateOf(false) }
    LaunchedEffect(key) {
        done = false
        pic = when {
            rec != null -> PicLoad.plan(c, rec)
            seeded -> PicLoad.seed(c, "first45")
            else -> null
        }
        done = true
    }
    return pic to done
}

/**
 * 적재표 도면. 칸을 누르면 그 칸의 물품 창이 열린다.
 */
@Composable
fun StowPlan(lockers: List<JsonObject>, items: List<JsonObject>, locked: Boolean) {
    val look = lookOf(Store.theme.collectAsState().value)
    val dn = LocalDensity.current.density
    val shapes by Store.recs("shapes").collectAsState(initial = emptyList())
    val plan = shapes.filter { !it.b("gone") && it.s("map") != "side" }
    val (pic, ready) = rememberPlanPic(lockers)
    // 옛 lkEdit — 칸 그리기 (LkEdit.kt)
    val ctx = androidx.compose.ui.platform.LocalContext.current
    val lkOn by LkEdit.on.collectAsState()
    val lkTool by LkEdit.tool.collectAsState()
    val toolHint by LkEdit.toolHint.collectAsState()
    val shStyle by MrDraw.style.collectAsState()
    val lkLockS by LkEdit.lkLocked.collectAsState(); val lkLock = lkLockS ?: LkEdit.lockOf(ctx)
    val dgLockS by MrDraw.locked.collectAsState(); val dgLock = dgLockS ?: MrDraw.lockOf(ctx)
    var lkDrag by remember { mutableStateOf<LkDrag?>(null) }
    var lkNew by remember { mutableStateOf<DoubleArray?>(null) }      // 새 수납칸 자리 — 이름 · 구역을 묻는다
    var lkMenu by remember { mutableStateOf<String?>(null) }          // 옛 lkMenu
    var shMenu by remember { mutableStateOf<String?>(null) }          // 옛 shMenu
    val scope = rememberCoroutineScope()
    val drawn = lockers.isNotEmpty() || plan.isNotEmpty()
    // 옛 selected — 열어 둔 칸. 목록의 [이동] · [+ 추가] 도 이 칸을 연다 (StowMv)
    val openId by StowMv.open.collectAsState()
    val mvPick by StowMv.pick.collectAsState()
    var askBox by remember { mutableStateOf<Pair<String, List<JsonObject>>?>(null) }
    // 옛 zflash — 확대한 칸을 잠깐 반짝인다 (0.7초 × 3)
    var flashId by remember { mutableStateOf<String?>(null) }
    var pick by remember { mutableStateOf<String?>(null) }   // "builtin" · "lib"
    var tell by remember { mutableStateOf<String?>(null) }

    // 확대 상태 — 옛 앱 mapZ {s,x,y}, 원점은 도면 왼쪽 위
    var s by remember { mutableFloatStateOf(1f) }
    var tx by remember { mutableFloatStateOf(0f) }
    var ty by remember { mutableFloatStateOf(0f) }
    var mapPx by remember { mutableStateOf(IntSize.Zero) }
    fun clamp() {
        val W = mapPx.width.toFloat(); val H = mapPx.height.toFloat(); val pw = W * s; val ph = H * s
        tx = if (pw <= W) (W - pw) / 2 else tx.coerceIn(W - pw, 0f)
        ty = if (ph <= H) (H - ph) / 2 else ty.coerceIn(H - ph, 0f)
    }
    fun zoomAt(mul: Float, cx: Float, cy: Float) {
        val ns = (s * mul).coerceIn(1f, 6f); if (ns == s) return
        val k = ns / s; tx = cx - (cx - tx) * k; ty = cy - (cy - ty) * k; s = ns; clamp()
    }
    fun reset() { s = 1f; tx = 0f; ty = 0f }

    val counts = remember(items) { items.groupingBy { it.s("lockerId") }.eachCount() }
    // 칸 그리기 기능 → 도면 고르기는 편집 중일 때만 (옛 앱 lkCanEdit)
    fun canEdit(): Boolean {
        if (locked) { tell = t("지금은 보기 전용(편집 잠금)입니다.\n\n오른쪽 위 [보기 전용]을 눌러\n[편집 중]으로 바꾸시면 됩니다."); return false }
        return true
    }
    // 옛 lkCanEdit — 열어만 주고 이번 동작은 하지 않는다 (잠금은 흔들리는 배에서 잘못 건드리는 것을 막는 장치다)
    fun lkCanEdit(): Boolean {
        if (!canEdit()) return false
        if (lkLock) {
            scope.launch { if (Say.ask(t("수납칸이 잠겨 있습니다.\n\n지금 잠금을 해제할까요?\n해제한 후 다시 시도해 주세요.\n(도구 모음의 자물쇠로도 잠그거나 해제할 수 있습니다)"), ok = t("잠금 해제"))) LkEdit.setLock(ctx, false) }
            return false
        }
        return true
    }
    fun shCanEdit(): Boolean {
        if (!canEdit()) return false
        if (dgLock) {
            scope.launch { if (Say.ask(t("도면 도형이 잠겨 있습니다.\n\n지금 잠금을 해제할까요?\n해제한 뒤 다시 시도해 주세요.\n(도구 막대의 자물쇠 버튼으로도 잠그거나 해제할 수 있습니다)"), ok = t("잠금 해제"))) MrDraw.setLock(ctx, false) }
            return false
        }
        return true
    }
    val allSh = shapes.filter { !it.b("gone") }
    // 옛 pointerup — 끌기를 마친다
    fun lkFinish(d: LkDrag) {
        val moved = Math.abs(d.px - d.x0) > 0.7 || Math.abs(d.py - d.y0) > 0.7
        when (d.mode) {
            "shMove", "shSize" -> {
                val sh = plan.firstOrNull { it.s("id") == d.id } ?: return
                // ★ 톡 누르면 고치는 창 (색을 잘못 골랐으면 바꾼다)
                if (!moved) { shMenu = d.id; return }
                if (!shCanEdit()) return
                val nx = if (d.mode == "shMove") MrDraw.moved(sh, d.px - d.x0, d.py - d.y0) else MrDraw.sized(sh, d.ow + (d.px - d.x0), d.oh + (d.py - d.y0)) ?: return
                LkEdit.push(lockers, allSh); Store.put("shapes", nx)
            }
            "shape" -> {
                // 옛 shAdd(lkTool, …, 'plan', shStyle) — 선은 한쪽만 길어도 된다. 네모 · 세모는 양쪽 다
                if (!shCanEdit()) return
                val w = d.px - d.x0; val h = d.py - d.y0
                if (lkTool == "line") { if (Math.abs(w) < 1 && Math.abs(h) < 1) return } else { if (Math.abs(w) < 1 || Math.abs(h) < 1) return }
                LkEdit.push(lockers, allSh)
                Store.put("shapes", buildJsonObject { put("id", MrDraw.newId(allSh)); put("t", lkTool); put("map", "plan"); put("s", if (shStyle in SH_STYLES) shStyle else "wall")
                    put("x", LkEdit.r1(d.x0)); put("y", LkEdit.r1(d.y0)); put("w", LkEdit.r1(w)); put("h", LkEdit.r1(h)) })
            }
            "move", "size" -> {
                // 거의 안 움직였으면 끈 것이 아니라 누른 것 — 칸 메뉴를 연다
                if (!moved) { lkMenu = d.id; return }
                if (!lkCanEdit()) return
                val l = lockers.firstOrNull { it.s("id") == d.id } ?: return
                val r = if (d.mode == "move") LkEdit.snap(doubleArrayOf(d.ox + (d.px - d.x0), d.oy + (d.py - d.y0), d.ow, d.oh), d.id, "move", lockers)
                    else LkEdit.snap(doubleArrayOf(d.ox, d.oy, d.ow + (d.px - d.x0), d.oh + (d.py - d.y0)), d.id, "size", lockers)
                val fin = if (d.mode == "move") doubleArrayOf(r[0], r[1], d.ow, d.oh) else doubleArrayOf(d.ox, d.oy, r[2], r[3])
                scope.launch {
                    if (!LkEdit.overlapOk(fin, d.id, lockers)) return@launch
                    LkEdit.push(lockers, allSh); Store.put("lockers", LkEdit.withBox(l, fin))
                }
            }
            else -> {
                val r = MrDraw.rect(d.x0, d.y0, d.px, d.py)
                if (r[2] < 1 || r[3] < 1) return     // 너무 작으면 실수로 본다
                lkNew = doubleArrayOf(r[0], r[1], r[2], r[3])
            }
        }
    }

    Column(Modifier.fillMaxWidth()) {
        // 옛 #mvBanner — 「<b>이름</b> — 넣을 칸을 도면에서 눌러 주세요」 [취소]
        mvPick?.let { pid ->
            val it = items.firstOrNull { x -> x.s("id") == pid }
            Row(Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 10.dp)
                .background(OldColor.of(0x122A1E, look), RoundedCornerShape(12.dp)).border(1.dp, OldColor.of(0x2E6B4C, look), RoundedCornerShape(12.dp))
                .padding(horizontal = 12.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
                Text(if (it != null) Rich.safe(kr.baetnil.app.I18n.tsub("<b>{name}</b> — 넣을 칸을 도면에서 눌러 주세요",
                        mapOf("name" to rEsc(StowMv.nameOf(it)))), OldColor.of(0xD8F5E6, look))
                    else androidx.compose.ui.text.AnnotatedString(t("옮길 칸을 도면에서 눌러 주세요")),
                    Modifier.weight(1f, fill = false), color = OldColor.of(0x8FE0B4, look), fontSize = px(14f), textAlign = TextAlign.Center)
                PlainButton({ StowMv.cancel() }, Modifier.padding(start = 8.dp)) { Text(t("취소")) }
            }
        }
        if (ready && pic == null && !drawn) {
            // 옛 앱 #fpNone — 이 배의 평면도가 아직 없습니다 + 고르는 길
            Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 60.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(t("이 배의 평면도가 아직 없습니다."), color = OldColor.of(0x8A97A8, look), textAlign = TextAlign.Center)
                Column(Modifier.widthIn(max = 280.dp).padding(top = 14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (!locked) OkButton({ if (canEdit()) pick = "builtin" }, Modifier.fillMaxWidth().heightIn(min = 46.dp)) { Text(t("기본 도면에서 선택")) }
                    PlainButton({ if (canEdit()) pick = "lib" }, Modifier.fillMaxWidth().heightIn(min = 46.dp)) { Text(t("공개 도면에서 선택")) }
                }
            }
        } else {
            BoxWithConstraints(Modifier.fillMaxWidth().then(if (s > 1f) Modifier.clipToBounds() else Modifier)
                .padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 16.dp)) {
                // 옛 mapFocusLocker — 칸이 화면 절반쯤 되게. 아주 작은 칸도 너무 크게 키우지 않는다
                val focus by StowMv.focus.collectAsState()
                LaunchedEffect(focus, mapPx) {
                    val (fid, _) = focus ?: return@LaunchedEffect
                    val l = lockers.firstOrNull { it.s("id") == fid } ?: return@LaunchedEffect
                    val W = mapPx.width.toFloat(); val H = mapPx.height.toFloat()
                    if (W <= 0f || H <= 0f) return@LaunchedEffect
                    val wP = maxOf(2.0, l.n("w") ?: 0.0).toFloat(); val hP = maxOf(2.0, l.n("h") ?: 0.0).toFloat()
                    s = maxOf(1.4f, minOf(6f, minOf(50f / wP, 50f / hP)))
                    val cx = (l.n("x") ?: 0.0).toFloat() + wP / 2; val cy = (l.n("y") ?: 0.0).toFloat() + hP / 2
                    tx = W / 2 - (cx / 100) * W * s; ty = H / 2 - (cy / 100) * H * s
                    clamp()
                    StowMv.focus.value = null
                    flashId = fid; kotlinx.coroutines.delay(2400); if (flashId == fid) flashId = null
                }
                val mw: Dp = minOf(420.dp, maxWidth)
                val mh: Dp = pic?.let { mw * (it.h / it.w) } ?: 205.dp
                val ox = with(LocalDensity.current) { ((maxWidth - mw) / 2).toPx() }
                Box(Modifier.fillMaxWidth().height(mh)
                    .pointerInput(lockers, ox, lkOn, lkTool, plan) {
                        awaitEachGesture {
                            val down = awaitFirstDown(requireUnconsumed = false)
                            // ★ 칸 그리기 중 — 빈 곳을 끌면 새 수납칸(도형), 칸을 끌면 이동, 오른쪽 아래 모서리는 크기 (옛 map pointerdown)
                            if (lkOn) {
                                val W = mapPx.width.toFloat(); val H = mapPx.height.toFloat()
                                if (W <= 0 || H <= 0) return@awaitEachGesture
                                fun pct(o: Offset) = ((o.x - ox - tx) / s / W * 100).toDouble() to ((o.y - ty) / s / H * 100).toDouble()
                                val (x0, y0) = pct(down.position)
                                val tol = 8 * dn / s / W * 100
                                // 그려 둔 도형을 눌렀는가? (도형 도구일 때만)
                                val shHit = if (lkTool == "locker") null else plan.reversed().firstOrNull { sh ->
                                    if (sh.s("t") == "line") {
                                        val ax = sh.n("x") ?: 0.0; val ay = sh.n("y") ?: 0.0; val ddx = sh.n("w") ?: 0.0; val ddy = sh.n("h") ?: 0.0
                                        val l2 = ddx * ddx + ddy * ddy
                                        val u = if (l2 > 0) (((x0 - ax) * ddx + (y0 - ay) * ddy) / l2).coerceIn(0.0, 1.0) else 0.0
                                        Math.hypot(x0 - (ax + ddx * u), y0 - (ay + ddy * u)) <= tol
                                    } else { val b = MrDraw.box(sh); x0 >= b[0] && x0 <= b[0] + b[2] && y0 >= b[1] && y0 <= b[1] + b[3] }
                                }
                                // ★ 수납칸을 먼저 본다. 도구가 선 · 네모 · 세모여도 마찬가지다 (도형을 잡은 것이 아니면)
                                val lkHit = if (shHit != null) null else lockers.lastOrNull { l -> val b = LkEdit.box(l)
                                    x0 >= b[0] && x0 <= b[0] + b[2] && y0 >= b[1] && y0 <= b[1] + b[3] }
                                lkDrag = when {
                                    shHit != null -> { val b = MrDraw.box(shHit); val near = x0 > b[0] + b[2] - 4 && y0 > b[1] + b[3] - 4
                                        LkDrag(if (near) "shSize" else "shMove", shHit.s("id"), x0, y0, 0.0, 0.0, shHit.n("w") ?: 0.0, shHit.n("h") ?: 0.0, x0, y0) }
                                    lkHit != null -> { val b = LkEdit.box(lkHit)
                                        val cw = 22 * dn / s / W * 100; val ch = 22 * dn / s / H * 100
                                        val nc = x0 > b[0] + b[2] - cw && y0 > b[1] + b[3] - ch
                                        LkDrag(if (nc) "size" else "move", lkHit.s("id"), x0, y0, b[0], b[1], b[2], b[3], x0, y0) }
                                    lkTool != "locker" -> LkDrag("shape", null, x0, y0, 0.0, 0.0, 0.0, 0.0, x0, y0)
                                    else -> LkDrag("new", null, x0, y0, 0.0, 0.0, 0.0, 0.0, x0, y0)
                                }
                                down.consume()
                                var pinchL = false; var prevL = 0f
                                while (true) {
                                    val ev = awaitPointerEvent()
                                    val on = ev.changes.filter { it.pressed }
                                    if (on.isEmpty()) break
                                    if (on.size >= 2) {
                                        val a = on[0].position; val b = on[1].position
                                        val dd = (a - b).getDistance(); val m = (a + b) / 2f
                                        if (prevL > 0f && dd > 0f) zoomAt(dd / prevL, m.x - ox, m.y)
                                        prevL = dd; pinchL = true; lkDrag = null
                                        ev.changes.forEach { it.consume() }; continue
                                    }
                                    val (px1, py1) = pct(on[0].position)
                                    lkDrag = lkDrag?.copy(px = px1, py = py1)
                                    on[0].consume()
                                }
                                val dd = lkDrag; lkDrag = null
                                if (!pinchL && dd != null) lkFinish(dd)
                                return@awaitEachGesture
                            }
                            var moved = 0f; var pinched = false; var prevD = 0f
                            while (true) {
                                val ev = awaitPointerEvent()
                                val on = ev.changes.filter { it.pressed }
                                if (on.isEmpty()) break
                                if (on.size >= 2) {
                                    val a = on[0].position; val b = on[1].position
                                    val d = (a - b).getDistance(); val m = (a + b) / 2f
                                    if (prevD > 0f && d > 0f) zoomAt(d / prevD, m.x - ox, m.y)
                                    prevD = d; pinched = true
                                    ev.changes.forEach { it.consume() }
                                } else {
                                    prevD = 0f
                                    val ch = on[0]; val dl = ch.positionChange()
                                    moved += kotlin.math.abs(dl.x) + kotlin.math.abs(dl.y)
                                    if (s > 1f) { tx += dl.x; ty += dl.y; clamp(); ch.consume() }   // 확대 전에는 화면 넘김에 맡긴다
                                }
                            }
                            if (!pinched && moved < 6 * dn) {
                                // 누른 자리 → 도면 % 자리 → 위에 있는 칸부터
                                val W = mapPx.width.toFloat(); val H = mapPx.height.toFloat()
                                if (W > 0 && H > 0) {
                                    val px = (down.position.x - ox - tx) / s / W * 100; val py = (down.position.y - ty) / s / H * 100
                                    lockers.lastOrNull { l ->
                                        val x = l.n("x") ?: 0.0; val y = l.n("y") ?: 0.0
                                        px >= x && px <= x + (l.n("w") ?: 0.0) && py >= y && py <= y + (l.n("h") ?: 0.0)
                                    }?.let { l ->
                                        val lid = l.s("id") ?: return@let
                                        // 옛 mvHit — 도면에서 넣을 칸을 고르는 중이면 칸 차림을 열지 않고 옮긴다
                                        if (mvPick != null) StowMv.hit(lid, items, lockers)?.let { bx -> askBox = lid to bx }
                                        else StowMv.open.value = lid
                                    }
                                }
                            }
                        }
                    }) {
                    Box(Modifier.align(Alignment.TopCenter).size(mw, mh).onSizeChanged { mapPx = it; clamp() }
                        .graphicsLayer { transformOrigin = TransformOrigin(0f, 0f); scaleX = s; scaleY = s; translationX = tx; translationY = ty }) {
                        // 도면 그림 (#fp)
                        pic?.let { p ->
                            val photo = p is Pic.Bmp && p.photo
                            Box(Modifier.fillMaxSize().then(if (photo) Modifier.shadow(15.dp, RoundedCornerShape(12.dp), ambientColor = Color.Black, spotColor = Color.Black) else Modifier)
                                .clip(RoundedCornerShape(12.dp))) {
                                Canvas(Modifier.fillMaxSize()) { drawPic(p, look, if (photo) 0.94f else 1f) }
                            }
                        }
                        // 그려 둔 도형 (#shLayer) — 0~100 좌표, 선 굵기는 화면 px
                        // 끄는 중이면 그 도형 · 칸은 옮긴 · 늘린 모양으로 미리 보인다 (저장은 손을 뗄 때)
                        val dr = lkDrag
                        val shShown = if (dr == null || (dr.mode != "shMove" && dr.mode != "shSize")) plan else plan.map { sh ->
                            if (sh.s("id") != dr.id) sh else if (dr.mode == "shMove") MrDraw.moved(sh, dr.px - dr.x0, dr.py - dr.y0)
                            else MrDraw.sized(sh, dr.ow + (dr.px - dr.x0), dr.oh + (dr.py - dr.y0)) ?: sh }
                        val ghostC = OldColor.of(0x9CC6E8, look)      // 옛 마지막 #lkGhost{2px dashed #9CC6E8; 바탕 rgba(156,198,232,.14)}
                        Canvas(Modifier.fillMaxSize()) {
                            drawShapeList(shShown, look, dn, edit = lkOn && !locked)
                            // 옛 #lkGhost — 새로 그리는 자리 (점선 테두리 · 옅은 바탕)
                            if (dr != null && (dr.mode == "new" || dr.mode == "shape")) {
                                val r = MrDraw.rect(dr.x0, dr.y0, dr.px, dr.py)
                                val kx = size.width / 100f; val ky = size.height / 100f
                                val tl = Offset((r[0] * kx).toFloat(), (r[1] * ky).toFloat())
                                val sz = Size((r[2] * kx).toFloat(), (r[3] * ky).toFloat())
                                drawRect(ghostC.copy(alpha = 0.14f), tl, sz)
                                drawRect(ghostC, tl, sz, style = Stroke(2 * dn / s, pathEffect = PathEffect.dashPathEffect(floatArrayOf(5 * dn / s, 4 * dn / s))))
                            }
                        }
                        // 수납칸 (.box)
                        lockers.map { l ->
                            // 끄는 중인 칸은 화면만 먼저 움직인다 (옛 pointermove)
                            if (dr == null || dr.id != l.s("id") || (dr.mode != "move" && dr.mode != "size")) l
                            else if (dr.mode == "move") LkEdit.withBox(l, doubleArrayOf((dr.ox + (dr.px - dr.x0)).coerceIn(0.0, 100 - dr.ow), (dr.oy + (dr.py - dr.y0)).coerceIn(0.0, 100 - dr.oh), dr.ow, dr.oh))
                            else LkEdit.withBox(l, doubleArrayOf(dr.ox, dr.oy, (dr.ow + (dr.px - dr.x0)).coerceIn(1.0, 100 - dr.ox), (dr.oh + (dr.py - dr.y0)).coerceIn(1.0, 100 - dr.oy)))
                        }.forEach { l ->
                            val id = l.s("id") ?: return@forEach
                            val n = counts[id] ?: 0
                            LockerBox(l, n, openId == id, look, mw, mh,
                                mv = mvPick != null, from = mvPick != null && items.firstOrNull { it.s("id") == mvPick }?.s("lockerId") == id, flash = flashId == id,
                                edit = lkOn && !locked, lkon = lkDrag?.let { (it.mode == "move" || it.mode == "size") && it.id == id } ?: false)
                        }
                        // 방위 표시 (.mark) — 도면이 없으면 숨긴다 (#map.nodg .mark)
                        if (pic != null) Marks(look)
                    }
                }
                // [+][−][⤢] — 옛 앱 .mapzoom 오른쪽 위 10px (42×42)
                Column(Modifier.align(Alignment.TopEnd).offset(x = 6.dp, y = 0.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    ZoomBtn("+", t("확대"), look) { zoomAt(1.5f, mapPx.width / 2f, mapPx.height / 2f) }
                    ZoomBtn("−", t("축소"), look) { zoomAt(1 / 1.5f, mapPx.width / 2f, mapPx.height / 2f) }
                    if (s > 1f) ZoomBtn("⤢", t("원래대로"), look) { reset() }
                }
            }
            // 옛 앱 #hint
            val base = OldColor.of(0x9DB3C6, look)
            Column(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                if (lkOn) {
                    // 옛 setLkTool · toggleLkEdit 의 #hint
                    Text(Rich.safe(if (toolHint && lkLock && dgLock) t("수납칸과 도형이 모두 잠겨 있습니다 · 자물쇠를 눌러 잠금을 해제하세요")
                        else if (toolHint && lkTool == "locker") t("빈 곳을 끌어 수납칸 추가 · 칸을 끌어 이동 · 파란 모서리로 크기 조절 · 눌러서 이름 변경·삭제")
                        else if (!toolHint || lkTool == "locker") t("빈 곳을 끌면 <b>새 수납칸</b> · 수납칸을 끌면 <b>이동</b> · 파란 모서리는 <b>크기</b>") + "\n" +
                            t("<b>수납칸을 누르면</b> 이름 · 구역 · <b>모양(네모·동그라미·세모)</b> · 크기 · 삭제")
                        else t("빈 곳을 끌어 도형 추가 · 도형을 끌어 이동 · 오른쪽 아래 모서리로 크기 조절 · 눌러서 삭제")),
                        color = base, fontSize = px(11f), lineHeight = px(11f * 1.7f), textAlign = TextAlign.Center)
                } else Text(buildAnnotatedString {
                    append(t("칸 누르기")); append(" · ")
                    withStyle(SpanStyle(color = OldColor.of(0xA8ECD1, look))) { append(t("청록색 칸 = 물품 있음")) }; append(" · ")
                    withStyle(SpanStyle(color = OldColor.of(0xC6DEEE, look))) { append(t("점선=벽면·선반")) }; append(" · ")
                    withStyle(SpanStyle(color = OldColor.of(0xDAD6F5, look))) { append(t("연보라=2층(갑판)")) }
                }, color = base, fontSize = px(11f), lineHeight = px(11f * 1.7f), textAlign = TextAlign.Center)
                // 평면도 없이 칸만 그려 둔 배 — 도면 고르는 길을 한 줄로 남긴다 (옛 앱 fpNoneSync)
                if (ready && pic == null) Row(Modifier.padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(t("평면도 없이 그리는 중입니다."), color = base, fontSize = px(11f))
                    if (!locked) TextButton({ if (canEdit()) pick = "builtin" }) { Text(t("도면 선택")) }
                }
            }
        }
    }

    openId?.let { id -> lockers.firstOrNull { it.s("id") == id }?.let { l -> LockerPanel(l, items, lockers, locked) { StowMv.open.value = null; StowMv.inBox.value = null } }
        ?: run { StowMv.open.value = null } }
    askBox?.let { (lid, bx) -> MvAskBox(lid, bx, items, lockers) { askBox = null } }
    pick?.let { k -> DgPick(k) { pick = null } }
    // 옛 openForm 「새 수납칸」 → lkAdd (가까운 칸 · 가장자리에 붙이고, 겹치면 묻는다)
    lkNew?.let { r0 -> LkForm(null, 0, LkEdit.zoneOrder(lockers), {}) { v -> lkNew = null; if (v == null) return@LkForm
        if (!lkCanEdit()) return@LkForm
        val r = LkEdit.snap(r0, null, "new", lockers)
        scope.launch {
            if (!LkEdit.overlapOk(r, null, lockers)) return@launch
            LkEdit.push(lockers, allSh)
            Store.put("lockers", buildJsonObject { put("id", LkEdit.newId(lockers)); put("zone", v["zone"]); put("label", v["label"])
                put("x", r[0]); put("y", r[1]); put("w", r[2]); put("h", r[3]) })
        }
    } }
    // 옛 lkMenu — 이름 · 구역 · 모양 · 층 · 종류 · 크기 · 삭제
    lkMenu?.let { id -> lockers.firstOrNull { it.s("id") == id }?.let { l ->
        val n = counts[id] ?: 0
        LkForm(l, n, LkEdit.zoneOrder(lockers), onDel = {
            lkMenu = null
            if (!lkCanEdit()) return@LkForm
            scope.launch {
                val nm = t(l.s("label") ?: "")
                val msg = if (n > 0) I18n.tsub("'{name}' 칸을 지울까요?", mapOf("name" to nm)) + "\n\n" +
                    I18n.tsub("안에 든 물품 {n}개는 지워지지 않고 '미배치'로 남습니다.", mapOf("n" to n)) + "\n" + t("나중에 '이동'으로 다른 칸에 옮기시면 됩니다.")
                    else I18n.tsub("'{name}' 칸을 지울까요?", mapOf("name" to nm))
                if (!Say.ask(msg, ok = t("삭제"), warn = true)) return@launch
                LkEdit.push(lockers, allSh); Store.purge("lockers", listOf(l))
                if (StowMv.open.value == id) StowMv.open.value = null
            }
        }) { v -> lkMenu = null; if (v == null) return@LkForm
            if (!lkCanEdit()) return@LkForm
            scope.launch {
                var x = JsonObject(l + mapOf("label" to JsonPrimitive(v["label"]), "zone" to JsonPrimitive(v["zone"]), "shape" to JsonPrimitive(v["shape"])))
                x = JsonObject(if (v["deck"] == "2") x + ("deck2" to JsonPrimitive(true)) else x - "deck2")
                x = JsonObject(if (v["kind"] == "wall") x + ("wall" to JsonPrimitive(true)) else x - "wall")
                val k = v["size"]?.toDoubleOrNull() ?: 1.0
                if (k != 1.0) {
                    val r = LkEdit.scaled(l, k)
                    if (r == null || !LkEdit.overlapOk(r, id, lockers)) Say.tell(t("크기를 바꾸지 못했습니다.\n\n옆 칸과 겹치거나 도면 밖으로 나갑니다."), kind = "bad")
                    else x = LkEdit.withBox(x, r)
                }
                if (x != l) { LkEdit.push(lockers, allSh); Store.put("lockers", x) }
            }
        }
    } ?: run { lkMenu = null } }
    // 옛 shMenu — 모양을 바꾸거나 지운다
    shMenu?.let { id -> plan.firstOrNull { it.s("id") == id }?.let { sh ->
        ShForm(sh, onDel = { shMenu = null; if (shCanEdit()) { LkEdit.push(lockers, allSh); Store.purge("shapes", listOf(sh)) } }) { st ->
            shMenu = null
            if (st != null && st != sh.s("s") && shCanEdit()) { LkEdit.push(lockers, allSh); Store.put("shapes", JsonObject(sh + ("s" to JsonPrimitive(st)))) }
        }
    } ?: run { shMenu = null } }
    tell?.let { m -> AlertDialog({ tell = null }, confirmButton = { TextButton({ tell = null }) { Text(t("확인")) } }, text = { Text(m) }) }
}


// 옛 앱 shSvg — 그려 둔 도형 (0~100 좌표, 선 굵기는 화면 px). 적재표 · 정비 도면이 같이 쓴다
// edit — 옛 #map.lkedit #shLayer line{stroke-width:3} (그리는 중에는 선이 굵어져 잡기 쉽다)
internal fun DrawScope.drawShapeList(plan: List<JsonObject>, look: Look, dn: Float, edit: Boolean = false) {
    val kx = size.width / 100f; val ky = size.height / 100f
    plan.forEach { sh ->
        val st = SH_STYLES[sh.s("s")] ?: SH_STYLES["wall"]!!
        val x = (sh.n("x") ?: 0.0).toFloat(); val y = (sh.n("y") ?: 0.0).toFloat()
        val w = (sh.n("w") ?: 0.0).toFloat(); val h = (sh.n("h") ?: 0.0).toFloat()
        val stroke = Stroke(st.w * dn, pathEffect = st.dash?.let { d -> PathEffect.dashPathEffect(floatArrayOf(d[0] * dn, d[1] * dn)) })
        val col = OldColor.of(st.color, look)
        val fill = OldColor.of(0xFFFFFF, 0.045, look)
        val ax = minOf(x, x + w) * kx; val ay = minOf(y, y + h) * ky
        val aw = kotlin.math.abs(w) * kx; val ah = kotlin.math.abs(h) * ky
        when (sh.s("t")) {
            "line" -> drawLine(col, Offset(x * kx, y * ky), Offset((x + w) * kx, (y + h) * ky), (if (edit) 3f else st.w) * dn,
                pathEffect = stroke.pathEffect)
            "rect" -> { drawRect(fill, Offset(ax, ay), Size(aw, ah)); drawRect(col, Offset(ax, ay), Size(aw, ah), style = stroke) }
            "tri" -> {
                val p = Path().apply { moveTo(ax + aw / 2, ay); lineTo(ax + aw, ay + ah); lineTo(ax, ay + ah); close() }
                drawPath(p, fill); drawPath(p, col, style = stroke)
            }
        }
    }
}

private fun lkColors(deck2: Boolean, wall: Boolean, has: Boolean, sel: Boolean, look: Look): Triple<Color, Color, Color> {
    // 테두리 — .b-n/.b-w 하늘빛 .55 · .b-2 라벤더 .66 · .has → .b-n.has .62 · .b-2.has .72 · (.b-w.has 는 옛 앱 그대로 글자색을 물려받는다)
    val border = when {
        has && deck2 -> OldColor.of(0xB2AAE2, 0.72, look)
        has && !wall -> OldColor.of(0x96C4E8, 0.62, look)
        has -> OldColor.of(0xD6E2EC, look)
        deck2 -> OldColor.of(0xB2AAE2, 0.66, look)
        else -> OldColor.of(0x96C4E8, 0.55, look)
    }
    val bg = when {
        sel && has -> OldColor.of(0xA0F0D2, 0.30, look)
        sel -> OldColor.of(0xFFFFFF, 0.16, look)
        has -> OldColor.of(0x5AC4A4, 0.26, look)
        else -> Color.Transparent
    }
    val label = when {
        sel -> OldColor.of(0xFFFFFF, look)
        has -> OldColor.of(0xB6EDD6, look)
        deck2 -> OldColor.of(0xB9B4E4, look)
        else -> OldColor.of(0x9FC2DC, look)
    }
    return Triple(border, bg, label)
}

@Composable
// edit · lkon — 옛 #map.lkedit .box: 점선 1px rgba(156,198,232,.55) 바깥 테두리 · 잡은 칸(.lkon) 2px #9CC6E8 ·
//   오른쪽 아래 크기 손잡이(::after 16×16 · -6 · #9CC6E8 · 테두리 2px #071522 · 모서리 4, 칸 overflow 에 잘려 10×10 만 보인다)
private fun LockerBox(l: JsonObject, n: Int, sel: Boolean, look: Look, mw: Dp, mh: Dp, mv: Boolean = false, from: Boolean = false, flash: Boolean = false,
                      edit: Boolean = false, lkon: Boolean = false) {
    val x = (l.n("x") ?: 0.0).toFloat(); val y = (l.n("y") ?: 0.0).toFloat()
    val w = (l.n("w") ?: 0.0).toFloat(); val h = (l.n("h") ?: 0.0).toFloat()
    val shape = l.s("shape").let { if (it == "circ" || it == "tri") it else "rect" }
    val wall = l.b("wall"); val deck2 = l.b("deck2"); val has = n > 0
    val (border, bg, label) = lkColors(deck2, wall, has, sel, look)
    val inset = OldColor.of(0x78E0BC, 0.55, look)
    val white = OldColor.of(0xFFFFFF, look)
    val gold = OldColor.of(0xD9AE63, look); val goldBg = OldColor.of(0xD9AE63, 0x22 / 255.0, look); val green = OldColor.of(0x3E8F68, look)
    var flashOn by remember { mutableStateOf(false) }
    LaunchedEffect(flash) { if (flash) repeat(3) { flashOn = true; kotlinx.coroutines.delay(350); flashOn = false; kotlinx.coroutines.delay(350) } else flashOn = false }
    val dn = LocalDensity.current.density
    Box(Modifier.offset(mw * (x / 100f), mh * (y / 100f)).size(mw * (w / 100f), mh * (h / 100f))
        .drawBehind {
            val bw = 1.6f * dn
            val tri = Path().apply { moveTo(size.width / 2, 0f); lineTo(size.width, size.height); lineTo(0f, size.height); close() }
            fun outline(inflate: Float): Path = Path().apply {
                val r = Rect(-inflate, -inflate, size.width + inflate, size.height + inflate)
                if (shape == "circ") addOval(r) else addRoundRect(androidx.compose.ui.geometry.RoundRect(r, CornerRadius(3 * dn + inflate)))
            }
            val body: DrawScope.() -> Unit = {
                drawPath(outline(0f), bg)
                // 테두리 1.6px (벽면·선반은 점선)
                drawPath(outline(-bw / 2), border, style = Stroke(bw, pathEffect = if (wall) PathEffect.dashPathEffect(floatArrayOf(bw * 3, bw * 3)) else null))
                if (has) drawPath(outline(-bw - 0.5f * dn), inset, style = Stroke(1f * dn))
                if (sel) drawPath(outline(1f * dn + dn), white, style = Stroke(2f * dn))   // 흰 테두리 2px · 1px 띄워서
                // 옛 #map.mvpick .box — 고를 수 있는 칸은 초록 점선, 지금 들어 있는 칸은 금빛 실선 + 옅은 금빛 바탕
                if (mv && from) { drawPath(outline(0f), goldBg); drawPath(outline(-dn), gold, style = Stroke(2f * dn)) }
                else if (mv) drawPath(outline(-dn), green, style = Stroke(2f * dn, pathEffect = PathEffect.dashPathEffect(floatArrayOf(4 * dn, 3 * dn))))
                // 옛 .zflash — 안쪽 흰 테두리
                if (flash && flashOn) drawPath(outline(-1.5f * dn), white, style = Stroke(3f * dn))
                if (edit) clipRect {
                    val tl = Offset(size.width - 10 * dn, size.height - 10 * dn); val hs = Size(16 * dn, 16 * dn)
                    drawRoundRect(OldColor.of(0x9CC6E8, look), tl, hs, CornerRadius(4 * dn))
                    drawRoundRect(OldColor.of(0x071522, look), Offset(tl.x + dn, tl.y + dn), Size(14 * dn, 14 * dn), CornerRadius(3 * dn), style = Stroke(2f * dn))
                }
            }
            // 세모 칸은 옛 앱 clip-path 그대로 — 네모 칸을 세모로 잘라 낸다
            if (shape == "tri") clipPath(tri) { body() } else body()
            // outline 은 칸 바깥에 그린다 (세모 칸은 clip-path 에 같이 잘린다)
            if (edit && shape != "tri") {
                val w0 = (if (lkon) 2f else 1f) * dn
                drawPath(outline(w0 / 2), if (lkon) OldColor.of(0x9CC6E8, look) else OldColor.of(0x9CC6E8, 0.55, look),
                    style = Stroke(w0, pathEffect = if (lkon) null else PathEffect.dashPathEffect(floatArrayOf(3 * dn, 3 * dn))))
            }
        }
        .clipToBounds(), contentAlignment = Alignment.Center) {
        Text(l.s("label").orEmpty() + (if (n > 0) " ($n)" else "") + (if (mv && from) " ←" else ""), color = if (mv && from) gold else label, maxLines = 1, softWrap = false, overflow = TextOverflow.Clip,
            style = TextStyle(fontSize = px(6.4f), lineHeight = px(6.4f), textAlign = TextAlign.Center,
                shadow = Shadow(Color.Black, Offset(0f, 1f * dn), 3f * dn)),
            modifier = Modifier.padding(start = 1.dp, end = 1.dp, top = if (shape == "tri") mh * (h / 100f) * 0.4f else 1.dp, bottom = 1.dp))
    }
}

// 옛 앱 .mark — ▲ 선수 · 선미 ▼ · 좌현 · 우현 · ── 2층 (갑판) ──
@Composable
private fun BoxScope.Marks(look: Look) {
    val c = OldColor.of(0x4A8AB5, look)
    val st = TextStyle(fontSize = px(9f), color = c)
    Text(t("▲ 선수"), Modifier.align(Alignment.TopCenter).offset(y = (-2).dp), style = st)
    Text(t("선미 ▼"), Modifier.align(Alignment.BottomCenter).offset(y = 15.dp), style = st)
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val top = maxHeight * 0.48f
        Text(t("좌현"), Modifier.offset(x = (-5).dp, y = top).graphicsLayer { rotationZ = -90f }, style = st)
        Text(t("우현"), Modifier.align(Alignment.TopEnd).offset(x = 5.dp, y = top).graphicsLayer { rotationZ = 90f }, style = st)
        Text(t("── 2층 (갑판) ──"), Modifier.align(Alignment.TopCenter).offset(y = maxHeight * 0.82f),
            style = TextStyle(fontSize = px(8f), color = OldColor.of(0x6A4A9A, look), letterSpacing = px(2f)))
    }
}

@Composable
private fun ZoomBtn(label: String, desc: String, look: Look, onClick: () -> Unit) {
    Box(Modifier.size(42.dp).clip(RoundedCornerShape(9.dp)).background(OldColor.of(0x081521, 0.82, look))
        .border(1.dp, OldColor.of(0x1B2E3E, look), RoundedCornerShape(9.dp)).clickable(onClickLabel = desc) { onClick() },
        contentAlignment = Alignment.Center) {
        Text(label, color = OldColor.of(0xD6E2EC, look), fontSize = px(17f), fontWeight = FontWeight.Bold)
    }
}

// ── 칸 물품 창 — 옛 앱 openLocker · renderPanelItems · openBox
@Composable
internal fun LockerPanel(l: JsonObject, items: List<JsonObject>, lockers: List<JsonObject>, locked: Boolean, onClose: () -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    val lid = l.s("id")
    val inBox by StowMv.inBox.collectAsState()
    val pickOn by StowMv.pickOn.collectAsState()
    val pickSet by StowMv.pickSet.collectAsState()
    var open by remember { mutableStateOf<String?>(null) }
    var edit by remember { mutableStateOf<JsonObject?>(null) }
    var freshId by remember { mutableStateOf(Store.newNumId()) }      // 새 물품 칸 — 넣을 때마다 새 번호
    // 옛 startEdit — 목록 화면에서 [수정] 으로 열린 칸 창이면 그 물품 카드 안에서 바로 고친다
    val editReq by StowMv.editReq.collectAsState()
    LaunchedEffect(editReq, items) {
        val id = editReq ?: return@LaunchedEffect
        items.firstOrNull { it.s("id") == id }?.let { edit = it; open = id }
        StowMv.editReq.value = null
    }
    val box = inBox?.let { b -> items.firstOrNull { it.s("id") == b } }
    if (inBox != null && box == null) StowMv.inBox.value = null
    val sortMode by StowMv.sort.collectAsState()      // 옛 renderPanelItems — sortItems(currentList()) 는 지금 고른 줄 세우기를 쓴다
    val list = sortItems(if (box != null) items.filter { it.s("parentId") == inBox } else items.filter { it.s("lockerId") == lid && it.s("parentId") == null }, sortMode)
    val zl = t(l.s("zone") ?: "") + " · " + t(l.s("label") ?: "")
    val stray = items.count { val k = it.s("lockerId"); k == null || lockers.none { x -> x.s("id") == k } }
    fun path(it: JsonObject): String {
        var p = zl
        it.s("parentId")?.let { pid -> items.firstOrNull { x -> x.s("id") == pid }?.let { b -> p += " › 📦 " + (b.s("name") ?: "") } }
        return p
    }
    // ★ 옛 #panel 은 마지막 판에서 창이 아니라 「화면」 이다 (SCREEN_IDS · screenPush): 머리줄 이름 = 열 때의 .pl 글
    //   (칸 이름, 상자로 바로 열면 「📦 상자」 — 그 뒤 상자로 들어가도 그대로), 머리줄 ← 로 닫는다 (body.panelfull)
    val title = remember { if (box != null) "📦 " + (box.s("name") ?: "") else t(l.s("label") ?: "") }
    FullPane(title, onClose) {
            Column(Modifier.fillMaxSize().padding(start = 20.dp, end = 20.dp, top = 14.dp)) {   // 옛 #panel 안 여백 14px 20px
                // 옛 #panel .ph — [←](상자 안일 때만) · .pz(10.5px 600 .12em #9DB3C6) · .x(20px #B8CADA, 44×44) · 아래 선 .06
                //   화면으로 열리면(body.panelfull) .pl 은 머리줄 이름으로 올라가 여기서는 감추고, 위 여백은 0
                Row(Modifier.padding(bottom = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (box != null) Box(Modifier.clickable { StowMv.inBox.value = null; open = null }.padding(horizontal = 9.dp, vertical = 3.dp)) {
                        Text("←", fontSize = px(20f), color = OldColor.of(0xB8CADA, look))
                    }
                    Column(Modifier.weight(1f)) {
                        Text(if (box != null) zl else t(l.s("zone") ?: "") + " · " + t(if (l.b("deck2")) "2층" else "1층"),
                            color = OldColor.of(0x9DB3C6, look), fontSize = px(10.5f), fontWeight = FontWeight.SemiBold, letterSpacing = 0.12.em)
                    }
                    Box(Modifier.sizeIn(minWidth = 44.dp, minHeight = 44.dp).clickable(onClick = onClose), contentAlignment = Alignment.Center) {
                        Text("×", fontSize = px(20f), color = OldColor.of(0xB8CADA, look))
                    }
                }
                HorizontalDivider(color = OldColor.of(0xFFFFFF, 0.06, look))
                if (pickOn) Text(kr.baetnil.app.I18n.tsub("{n}개 선택", mapOf("n" to pickSet.size)), Modifier.padding(vertical = 6.dp), fontWeight = FontWeight.Bold)
                LazyColumn(Modifier.weight(1f)) {
                    // ★ 옛 #panel .pform — 아무것도 안 고칠 때는 목록 맨 위 제자리 (잠금 · 고르기 때는 감춘다)
                    if (!locked && !pickOn && edit == null) item(key = "pform") {
                        val fresh = remember(freshId, inBox) { buildJsonObject {
                            put("id", freshId); put("lockerId", l["id"]!!); put("locker", l["label"] ?: JsonNull); put("zone", l["zone"] ?: JsonNull)
                            put("name", ""); put("qty", "1"); put("unit", ""); put("note", ""); put("min", JsonNull); put("gearId", "")
                            put("photos", JsonArray(emptyList())); put("box", false); put("parentId", inBox?.let { b -> box?.get("id") } ?: JsonNull)
                        } }
                        PForm(fresh, items, isNew = true, incard = false) { freshId = Store.newNumId() }
                    }
                    if (list.isEmpty()) item {
                        Text(t("등록된 물품 없음"), Modifier.fillMaxWidth().padding(top = 14.dp), color = OldColor.of(0x2A4A6A, look),
                            fontSize = px(12f), textAlign = TextAlign.Center)
                    }
                    items(list, key = { it.s("id")!! }) { it ->
                        val tap = if (it.b("box") && box == null) ({ StowMv.inBox.value = it.s("id"); open = null }) else ({ open = if (open == it.s("id")) null else it.s("id") })
                        // ★ 옛 pformPlace — 고치는 중이면 물품 칸이 그 물품 카드 안으로 옮겨 간다 (.pform.incard · .it.editing)
                        val ed = !locked && edit?.s("id") == it.s("id")
                        ItemRow(it, false, open == it.s("id"), locked, items, lockers, tap, { edit = it },
                            editing = ed, edForm = if (ed) ({ PForm(it, items, isNew = false, incard = true) { edit = null } }) else null)
                    }
                    // 옛 bindHold 둘째 갈래 — 빈 곳에서 길게 누르면 고르기 모드 (짧은 진동 한 번). 손가락이 움직이면 넘기기다
                    item {
                        val hap = androidx.compose.ui.platform.LocalHapticFeedback.current
                        androidx.compose.foundation.layout.Box(Modifier.fillMaxWidth().heightIn(min = 160.dp).pointerInput(pickOn, locked) {
                            detectTapGestures(onLongPress = {
                                if (!pickOn && !locked) { hap.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress); StowMv.pickStart(null) }
                            })
                        })
                    }
                }
                PickBar(items, lockers, locked)
                Text(kr.baetnil.app.I18n.tsub("전체 {a}개 물품 · {b}개 수납칸", mapOf("a" to items.size, "b" to lockers.size)) +
                    (if (stray > 0) " · " + kr.baetnil.app.I18n.tsub("미배치 {n}개", mapOf("n" to stray)) else "") +
                    // 옛 #pf — 「저장: 대용량 / 기본(5MB 제한)」. 앱은 늘 기기 데이터베이스에 담으니 대용량이다
                    " · " + kr.baetnil.app.I18n.tsub("저장: {how}", mapOf("how" to t("대용량"))),
                    Modifier.fillMaxWidth().drawBehind { drawLine(OldColor.of(0x1E3A5A, look), androidx.compose.ui.geometry.Offset(0f, 0.5f), androidx.compose.ui.geometry.Offset(size.width, 0.5f), 1.dp.toPx()) }
                        .padding(horizontal = 14.dp, vertical = 8.dp), fontSize = px(11f), color = OldColor.of(0x93AABD, look))   // 옛 .pf{안 8 14 · 윗줄 #1e3a5a · 11px #93AABD}
            }
    }
}

// ── 도면 고르기 — 옛 앱 #dgPick (기본 도면 · 공개 도면)
private class DgCard(val key: String, val name: String, val sub: String, val mine: Boolean, val libId: String?)

@Composable
internal fun DgPick(kind: String, map: String = "plan", onClose: () -> Unit) {
    val c = LocalContext.current
    val look = lookOf(Store.theme.collectAsState().value)
    val boat by Store.boat.collectAsState(initial = null)
    val my = typeBase(boat?.s("type"))
    var cards by remember { mutableStateOf<List<DgCard>?>(null) }
    var err by remember { mutableStateOf<String?>(null) }
    val pics = remember { mutableStateMapOf<String, Pic>() }
    val lib = kind == "lib"
    LaunchedEffect(kind) {
        if (!lib) {
            // 옛 dgPickBuiltin — 그 자리(평면도·측면도) 그림이 있는 기본 도면만
            val f = if (map == "side") "side" else "plan"
            cards = Dg.KEYS.filter { k -> Dg.entry(c, k)?.let { e -> e.s(f) != null || e.s(f + "Svg") != null } == true }.map { k ->
                val e = Dg.entry(c, k)!!; val ty = e.s("type") ?: ""
                DgCard(k, e.s("name") ?: "", if (ty == my) t("내 배 선종") else t(Store.BOAT_TYPES[ty] ?: ""), ty == my, null)
            }.sortedByDescending { it.mine }
            cards!!.forEach { d -> PicLoad.seed(c, d.key, map == "side")?.let { pics[d.key] = it } }
        } else {
            if (Auth.user() == null) { err = t("공개 도면을 보려면 로그인이 필요합니다.\n계정 화면에서 로그인해 주세요."); return@LaunchedEffect }
            val got = runCatching {
                com.google.firebase.firestore.FirebaseFirestore.getInstance().collection("dglib")
                    .whereEqualTo("kind", map).whereEqualTo("pub", true).get().await().documents
                    .map { it.data ?: emptyMap() }.sortedByDescending { (it["ts"] as? String) ?: "" }
            }
            got.exceptionOrNull()?.let { e -> err = t("공개 도면 목록을 불러오지 못했습니다: ") + (e.message ?: e.toString()); return@LaunchedEffect }
            cards = got.getOrNull()!!.map { d ->
                val id = d["id"]?.toString() ?: ""
                DgCard(id, (d["name"] ?: d["title"])?.toString()?.ifBlank { null } ?: t("이름 없음"),
                    listOfNotNull(d["maker"]?.toString()?.ifBlank { null }, d["model"]?.toString()?.ifBlank { null }).joinToString(" "), false, id)
            }
            // 그림은 무거우니 화면을 먼저 띄우고 하나씩 받아온다
            cards!!.forEach { d -> PicLoad.libSrc(c, d.key)?.let { src -> PicLoad.load(c, src)?.let { pics[d.key] = it } } }
        }
    }
    fun choose(d: DgCard) {
        if (d.libId != null && pics[d.key] == null) { err = t("이 도면의 이미지가 없습니다"); return }
        val ref = when { d.libId != null -> "lib:" + d.libId; d.key == "first45" -> "seed"; else -> "seed:" + d.key }
        // 옛 앱 dgArr 모양 그대로 — { id, ref } (더 넣은 도면은 이름도 — 없으면 다음에 켤 때 이름을 잃는다)
        val name = if (map != "plan" && map != "side") DgSt.names[map] else null
        Store.put("dgimgs", buildJsonObject { put("id", map); put("ref", ref); name?.let { put("name", it) } })
        onClose()
    }
    Dialog(onClose, DialogProperties(usePlatformDefaultWidth = false)) {
        Column(Modifier.fillMaxSize().background(OldColor.of(0x050A10, look))) {
            Row(Modifier.fillMaxWidth().drawBehind { drawLine(OldColor.of(0x1E3A5A, look), Offset(0f, size.height), Offset(size.width, size.height), 1f * density) }
                .padding(horizontal = 16.dp, vertical = 13.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(t(if (map == "side") (if (lib) "공개 측면도 선택" else "기본 측면도 선택") else (if (lib) "공개 평면도 선택" else "기본 평면도 선택")), Modifier.weight(1f), color = OldColor.of(0xC8DFF0, look),
                    fontSize = px(15f), fontWeight = FontWeight.Bold)
                TextButton(onClose) { Text("×", fontSize = px(20f)) }
            }
            Text(t(if (lib) "다른 사용자가 공개한 도면입니다 · 칸은 포함되지 않습니다" else "선택한 뒤 \"칸 그리기\"로 내 배에 맞게 칸을 그리시면 됩니다"),
                Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp), color = OldColor.of(0x8A97A8, look), fontSize = px(12.5f))
            err?.let { Text(it, Modifier.padding(16.dp), color = OldColor.of(0xE4756A, look)) }
            val list = cards
            if (list != null && list.isEmpty()) Text(t("보여드릴 도면이 없습니다"), Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 40.dp),
                color = OldColor.of(0x8A97A8, look), fontSize = px(13.5f), textAlign = TextAlign.Center)
            if (list != null) LazyVerticalGrid(GridCells.Adaptive(190.dp), Modifier.weight(1f), contentPadding = PaddingValues(12.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                itemsIndexed(list) { _, d ->
                    Column(Modifier.clip(RoundedCornerShape(12.dp)).background(OldColor.of(0x0A1828, look))
                        .border(1.dp, OldColor.of(0x22496F, look), RoundedCornerShape(12.dp)).clickable { choose(d) }) {
                        Box(Modifier.fillMaxWidth().height(250.dp).background(OldColor.of(0x060C12, look)).padding(6.dp), contentAlignment = Alignment.Center) {
                            val p = pics[d.key]
                            if (p != null) PicView(p, Modifier.fillMaxSize())
                            else Text(t("불러오는 중…"), color = OldColor.of(0x5D7488, look), fontSize = px(12f))
                        }
                        Text(t(d.name), Modifier.padding(horizontal = 11.dp, vertical = 9.dp), color = OldColor.of(0xDFE8F2, look),
                            fontSize = px(13.5f), fontWeight = FontWeight.SemiBold, lineHeight = px(13.5f * 1.35f))
                        if (d.sub.isNotEmpty()) Text(t(d.sub), Modifier.padding(start = 11.dp, end = 11.dp, bottom = 10.dp),
                            color = OldColor.of(if (d.mine) 0x7AEFAA else 0x8A97A8, look), fontSize = px(11.5f))
                    }
                }
            }
        }
    }
}

private fun rEsc(x: String) = x.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
