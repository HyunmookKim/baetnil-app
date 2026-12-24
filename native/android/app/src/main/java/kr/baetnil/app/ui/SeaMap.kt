package kr.baetnil.app.ui

import android.content.Context
import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kr.baetnil.app.BuildConfig
import kr.baetnil.app.data.Store
import kr.baetnil.app.t
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import kotlin.math.*

// ★ 지도 — 옛 앱 MERC · fitView · mapInit · mapPaint · mapBind 를 그대로 옮긴 것.
//   바탕은 오픈스트리트맵 타일, 그 위에 오픈시맵 바다 표지(없는 칸은 숨김). 배율은 3~17 정수.
//   끌어서 이동 · 두 손가락 확대 · 6px 안쪽으로 움직이면 「누름」 · 오른쪽 위 + − ◎ ⤢ · 왼쪽 아래 출처.
//   항적 지도(track)에서만 선을 긋는다(옛 앱 4.99). 기록이 끊긴 데(brk)는 선을 끊고 점선으로 잇는다(4.116 · 4.120).
//   이름표는 핀 옆 여섯 자리를 차례로 시도하고, 다 겹치면 안 그린다(4.102).
//   좌표 단위는 옛 앱 CSS px = 여기 dp. 색은 옛 앱에 적힌 그대로 OldColor 를 거친다(세 테마).
object Merc {
    private fun n(z: Int) = 2.0.pow(z) * 256
    fun x(lon: Double, z: Int) = (lon + 180) / 360 * n(z)
    fun y(lat: Double, z: Int): Double {
        val r = max(-85.0, min(85.0, lat)) * PI / 180
        return (1 - ln(tan(r) + 1 / cos(r)) / PI) / 2 * n(z)
    }
    fun lon(x: Double, z: Int) = x / n(z) * 360 - 180
    fun lat(y: Double, z: Int): Double {
        val m = PI - 2 * PI * y / n(z)
        return 180 / PI * atan(0.5 * (exp(m) - exp(-m)))
    }
}

data class LL(val lat: Double, val lon: Double)
// 지도에 찍는 점 — 옛 앱 {lat, lon, label, time, key} · 선의 점은 brk(여기서 끊김)
data class MPt(val lat: Double, val lon: Double, val label: String? = null, val time: String? = null, val key: String = "", val brk: Boolean = false)
data class MView(val z: Int, val cx: Double, val cy: Double)

// 옛 앱 +x.toFixed(5)
fun fix5(v: Double) = Math.round(v * 1e5) / 1e5

// 옛 앱 fitView — 30% 여백(최소 0.003°), 17 부터 내려가며 다 들어오는 배율. 점이 없으면 여수 12.
fun fitView(pts: List<LL>, W: Double, H: Double): MView {
    if (pts.isEmpty()) return MView(12, Merc.x(127.752, 12), Merc.y(34.747, 12))
    var minLat = pts.minOf { it.lat }; var maxLat = pts.maxOf { it.lat }
    var minLon = pts.minOf { it.lon }; var maxLon = pts.maxOf { it.lon }
    val padLat = max((maxLat - minLat) * 0.3, 0.003); val padLon = max((maxLon - minLon) * 0.3, 0.003)
    minLat -= padLat; maxLat += padLat; minLon -= padLon; maxLon += padLon
    var z = 17
    while (z > 3 && (abs(Merc.x(maxLon, z) - Merc.x(minLon, z)) > W || abs(Merc.y(minLat, z) - Merc.y(maxLat, z)) > H)) z--
    return MView(z, (Merc.x(minLon, z) + Merc.x(maxLon, z)) / 2, (Merc.y(minLat, z) + Merc.y(maxLat, z)) / 2)
}

// 지도 하나의 상태 — 밖에서 옮기고(go) 맞추고(fit) 고른 자리를 둔다
@Stable
class SeaMapState {
    var z by mutableIntStateOf(12)
    var cx by mutableDoubleStateOf(Merc.x(127.752, 12))
    var cy by mutableDoubleStateOf(Merc.y(34.747, 12))
    var pick by mutableStateOf<LL?>(null)
    var me by mutableStateOf<LL?>(null)
    var hot by mutableStateOf<String?>(null)
    var w = 0.0; var h = 0.0
    var sized by mutableStateOf(false)
    // 두 손가락 중 — 정수 배율 사이를 늘려 보여 준다
    internal var show by mutableFloatStateOf(1f)
    internal var pivot by mutableStateOf(Offset.Zero)
    internal var fitPts: () -> List<LL> = { emptyList() }
    // 크기를 알기 전에 맞추라고 하면 크기를 안 뒤에 한다
    internal var pending: (() -> Unit)? = null

    fun go(lat: Double, lon: Double, zz: Int? = null) {
        if (!lat.isFinite() || !lon.isFinite()) return
        if (zz != null) z = zz.coerceIn(3, 17)
        cx = Merc.x(lon, z); cy = Merc.y(lat, z)
    }
    fun fit() {
        if (!sized) { pending = { fit() }; return }
        val v = fitView(fitPts(), w, h); z = v.z; cx = v.cx; cy = v.cy
    }
    fun zoom(d: Int) {
        val nz = (z + d).coerceIn(3, 17)
        if (nz == z) return
        val k = 2.0.pow(nz - z); cx *= k; cy *= k; z = nz
    }
    // 옛 앱 setupUseGPS · portUseGPS — 고른 자리를 찍고 max(맞춤 배율, 최소)로 간다
    fun pickAt(p: LL, minZ: Int) {
        pick = p
        val v = fitView(listOf(p), 360.0, 300.0)
        z = max(v.z, minZ); cx = Merc.x(p.lon, z); cy = Merc.y(p.lat, z)
    }
}

// ── 타일 받기 — 메모리 · 기기 캐시(7일, 오픈스트리트맵 이용 규칙) · 한 번에 넷까지
object Tiles {
    private val mem = object : LruCache<String, ImageBitmap>(192) {}
    private val bad = HashSet<String>()      // 오픈시맵에 없는 칸 — 숨긴다(옛 앱 onerror)
    private val busy = HashSet<String>()
    private val gate = Semaphore(4)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    val tick = MutableStateFlow(0)
    private const val WEEK = 7L * 24 * 3600 * 1000
    private val ua = "Baetnil/" + BuildConfig.VERSION_NAME + " (Android; +https://baetnil.com)"

    // ★★★ 옛 5.69 tileOsm · tileFresh — 오픈스트리트맵 타일 이용 규칙: 기기에 둔 타일은 서버가 준 기한(Cache-Control max-age ·
    //   Expires)까지만, 못 읽으면 7일까지만 쓴다. 기한 지난 것은 인터넷이 없어도 꺼내지 않고 지운다 (오프라인 사용 금지).
    //   오픈시맵(바다 표지) 타일은 이 규칙 밖이라 예전대로 둔다.
    private fun isOsm(url: String) = Regex("//tile\\.openstreetmap\\.org/").containsMatchIn(url)
    private fun untilOf(cn: HttpURLConnection): Long {
        val now = System.currentTimeMillis()
        val ma = Regex("max-age=(\\d+)").find(cn.getHeaderField("Cache-Control") ?: "")?.groupValues?.get(1)?.toLongOrNull()
        val d = cn.getHeaderFieldDate("Date", 0L)
        if (ma != null && d > 0) return d + ma * 1000
        val ex = cn.getHeaderFieldDate("Expires", 0L)
        return if (ex > 0) ex else now + WEEK
    }
    private fun fresh(f: File, osm: Boolean): Boolean {
        if (!f.exists()) return false
        if (!osm) return System.currentTimeMillis() - f.lastModified() < WEEK
        val u = runCatching { File(f.path + ".at").readText().trim().toLong() }.getOrNull() ?: (f.lastModified() + WEEK)
        return System.currentTimeMillis() < u
    }
    // 옛 trimTiles — 타일에도 끝이 있어야 한다 (옛 TILE_KEEP 3000장 — 한 장 20KB 남짓, 60MB 쯤). 넘으면 오래된 것부터 지운다.
    //   ★ 5.69 — 기한 지난 오픈스트리트맵 타일도 지운다
    private const val TILE_KEEP = 3000
    private val trimming = java.util.concurrent.atomic.AtomicBoolean(false)
    private fun trim(dir: File) {
        if (!trimming.compareAndSet(false, true)) return
        try {
            val ks = (dir.listFiles { x -> x.name.endsWith(".png") } ?: emptyArray()).sortedBy { it.lastModified() }
            if (ks.size > TILE_KEEP) for (k in ks.take(ks.size - TILE_KEEP)) { k.delete(); File(k.path + ".at").delete() }
            for (k in dir.listFiles { x -> x.name.endsWith(".png") } ?: emptyArray()) {
                if (!File(k.path + ".at").exists()) continue      // 기한 표가 붙은 것이 오픈스트리트맵 타일이다
                if (!fresh(k, true)) { k.delete(); File(k.path + ".at").delete() }
            }
        } catch (_: Throwable) {} finally { trimming.set(false) }
    }
    fun get(url: String): ImageBitmap? = mem.get(url)
    fun isBad(url: String) = synchronized(bad) { url in bad }
    fun want(c: Context, url: String) {
        if (mem.get(url) != null) return
        synchronized(busy) { if (url in busy || url in bad) return; busy.add(url) }
        val dir = File(c.cacheDir, "tiles").apply { mkdirs() }
        val f = File(dir, url.hashCode().toUInt().toString(16) + "_" + url.length + ".png")
        val osm = isOsm(url)
        scope.launch {
            try {
                var bmp: ImageBitmap? = null
                // ★ 5.69 — 기한 지난 오픈스트리트맵 타일은 지운다
                if (osm && f.exists() && !fresh(f, true)) { f.delete(); File(f.path + ".at").delete() }
                if (fresh(f, osm))
                    bmp = runCatching { BitmapFactory.decodeFile(f.path)?.asImageBitmap() }.getOrNull()
                if (bmp == null) gate.withPermit {
                    val cn = URL(url).openConnection() as HttpURLConnection
                    cn.connectTimeout = 15000; cn.readTimeout = 20000
                    cn.setRequestProperty("User-Agent", ua)
                    try {
                        if (cn.responseCode == 200) {
                            val bytes = cn.inputStream.use { it.readBytes() }
                            bmp = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap()
                            if (bmp != null) { runCatching { f.writeBytes(bytes); if (osm) File(f.path + ".at").writeText(untilOf(cn).toString()) }; trim(dir) }
                        } else if (cn.responseCode == 404) synchronized(bad) { bad.add(url) }
                    } finally { cn.disconnect() }
                }
                // 인터넷이 없으면 오래된 사본이라도 보여 준다 (배 위)
                if (bmp == null && f.exists() && (!osm || fresh(f, true))) bmp = runCatching { BitmapFactory.decodeFile(f.path)?.asImageBitmap() }.getOrNull()
                if (bmp != null) { mem.put(url, bmp); tick.value++ }
            } catch (_: Throwable) {
                if (f.exists() && (!osm || fresh(f, true))) runCatching { BitmapFactory.decodeFile(f.path)?.asImageBitmap() }.getOrNull()?.let { mem.put(url, it); tick.value++ }
            } finally { synchronized(busy) { busy.remove(url) } }
        }
    }
    fun osm(z: Int, x: Int, y: Int) = "https://tile.openstreetmap.org/$z/$x/$y.png"
    fun sea(z: Int, x: Int, y: Int) = "https://tiles.openseamap.org/seamark/$z/$x/$y.png"
}

// 옛 앱 글자폭 — 한글·한자·가나·전각은 11, 그 밖은 6
private fun glyphW(s: String): Int {
    var w = 0; var i = 0
    while (i < s.length) {
        val c = s.codePointAt(i); i += Character.charCount(c)
        w += if ((c in 0x1100..0x115F) || (c in 0x2E80..0xA4CF) || (c in 0xAC00..0xD7A3) || (c in 0xF900..0xFAFF) ||
            (c in 0xFE30..0xFE6F) || (c in 0xFF00..0xFF60) || (c in 0xFFE0..0xFFE6)) 11 else 6
    }
    return w
}

// 겹침층에 그릴 것 — 그리기 전에 자리를 다 잡아 둔다 (누름 판정도 이것을 본다)
private class Lbl(val x: Float, val y: Float, val text: String)
private class Flag(val px: Float, val bottom: Float, val text: String, val key: String, val on: Boolean)
private class Dot(val x: Float, val y: Float, val rgb: Int)
private class Overlay(val dots: List<Dot>, val lbls: List<Lbl>, val flags: List<Flag>, val hidden: Int)

private fun layout(pts: List<MPt>, sx: (MPt) -> Float, sy: (MPt) -> Float, hot: String?): Overlay {
    // 같은 자리(12px 안) 이름표는 한 줄로 합친다 (4.99)
    val merged = HashMap<Int, String?>()
    run {
        data class P(val i: Int, val x: Float, val y: Float, val lab: String)
        val flat = pts.mapIndexedNotNull { i, p ->
            val lab = listOfNotNull(p.time?.ifBlank { null }, p.label?.ifBlank { null }).joinToString(" ")
            val flag = p.key.startsWith("log:") || p.key.startsWith("spot:")
            if (flag || lab.isEmpty()) null else P(i, sx(p), sy(p), lab)
        }
        flat.forEach { o ->
            if (merged.containsKey(o.i)) return@forEach
            val same = flat.filter { q -> q.i != o.i && !merged.containsKey(q.i) && abs(q.x - o.x) < 12 && abs(q.y - o.y) < 12 }
            merged[o.i] = (listOf(o.lab) + same.map { it.lab }).joinToString(" · ")
            same.forEach { merged[it.i] = null }
        }
    }
    data class B(val x: Float, val y: Float, val w: Float, val h: Float)
    val placed = ArrayList<B>()
    var hidden = 0
    fun hits(x: Float, y: Float, w: Float, h: Float) = placed.any { b -> !(x + w < b.x || b.x + b.w < x || y + h < b.y || b.y + b.h < y) }
    fun block(x: Float, y: Float, w: Float, h: Float) { placed.add(B(x, y, w, h)) }
    fun seat(px: Float, py: Float, text: String, side: Float): Offset? {
        val w = glyphW(text) + 10f; val h = 16f; val d = side
        val cands = listOf(Offset(px + d, py - 12), Offset(px + d, py + 2), Offset(px - d - w, py - 12),
            Offset(px - d - w, py + 2), Offset(px - w / 2, py - 22), Offset(px - w / 2, py + 12))
        for (c in cands) if (!hits(c.x, c.y, w, h)) { placed.add(B(c.x, c.y, w, h)); return c }
        hidden++; return null
    }
    val dots = ArrayList<Dot>(); val lbls = ArrayList<Lbl>(); val flags = ArrayList<Flag>()
    pts.forEachIndexed { i, p ->
        val c = if (i == 0) 0x4ADE80 else if (i == pts.size - 1) 0xFF5A3C else 0xFFD24A
        val x = sx(p); val y = sy(p)
        if (p.key.startsWith("log:")) {
            val lab = listOfNotNull(p.time?.ifBlank { null }, p.label?.ifBlank { null }).joinToString(" ").ifEmpty { t("기록@@점") }
            val s = seat(x, y - 22, lab, 4f)
            block(x - 7, y - 7, 14f, 14f)
            if (s != null) flags.add(Flag(x, s.y + 30, lab, p.key, hot == p.key))
            dots.add(Dot(x, y, c)); return@forEachIndexed
        }
        dots.add(Dot(x, y, c))
        val lab = if (merged.containsKey(i)) merged[i] else listOfNotNull(p.time?.ifBlank { null }, p.label?.ifBlank { null }).joinToString(" ")
        block(x - 7, y - 7, 14f, 14f)
        if (!lab.isNullOrEmpty()) seat(x, y, lab, 9f)?.let { lbls.add(Lbl(it.x, it.y, lab)) }
    }
    return Overlay(dots, lbls, flags, hidden)
}

// 옛 앱 확대 단추 꼴 — 44×44 · 둥글기 10 · 테두리 #2A3B4C · 바탕 rgba(11,16,23,.82) · 글 #DFE6EE 18px
@Composable
private fun CtlBtn(label: String, desc: String, look: Look, onClick: () -> Unit) {
    val d = LocalDensity.current
    Box(Modifier.size(44.dp).clip(RoundedCornerShape(10.dp)).background(OldColor.of(0x0B1017, 0.82, look))
        .border(1.dp, OldColor.of(0x2A3B4C, look), RoundedCornerShape(10.dp)).clickable(onClickLabel = desc) { onClick() },
        contentAlignment = Alignment.Center) {
        Text(label, color = OldColor.of(0xDFE6EE, look), fontSize = with(d) { 18.dp.toSp() })
    }
}

// px 로 적힌 옛 앱 글자 크기 — 앱의 글자 크기 설정과 상관없이 옛 앱과 같은 크기
@Composable
fun px(v: Float): TextUnit = with(LocalDensity.current) { v.dp.toSp() }

/**
 * 지도 한 장. pts = 이름표 점, line = 항적 선(있으면), track = 선을 긋는 지도인가,
 * pickMode = 누르면 자리를 고르는 지도(onPick), onFlag = 깃발을 눌렀다.
 */
@Composable
fun SeaMap(
    st: SeaMapState, modifier: Modifier, pts: List<MPt> = emptyList(), line: List<MPt>? = null, track: Boolean = false,
    pickMode: Boolean = false, onPick: (LL) -> Unit = {}, onFlag: (String) -> Unit = {}, onHidden: (Int) -> Unit = {},
    onTap: ((Offset) -> Unit)? = null,   // 보는 지도를 눌렀다 — 화면 좌표(dp). 옛 mapS.mode === 'view' 갈래 (항적 선 짚기)
) {
    val c = LocalContext.current
    val look = lookOf(Store.theme.collectAsState().value)
    val dn = LocalDensity.current.density
    val tick by Tiles.tick.collectAsState()
    val meas = rememberTextMeasurer()
    var err by remember { mutableStateOf<String?>(null) }
    val fix = rememberFix("지도에서 현재 위치 보기")
    st.fitPts = { (if (!line.isNullOrEmpty()) pts + line else pts).map { LL(it.lat, it.lon) } }

    Box(modifier.clip(RoundedCornerShape(10.dp)).background(OldColor.of(0x0E1620, look))
        .onSizeChanged { s: IntSize ->
            st.w = s.width / dn.toDouble(); st.h = s.height / dn.toDouble()
            if (!st.sized && s.width > 0) { st.sized = true; val p = st.pending; st.pending = null; p?.invoke() }
        }) {
        val W = st.w.toFloat(); val H = st.h.toFloat()
        val z = st.z; val left = st.cx - W / 2; val top = st.cy - H / 2
        val sx = { p: MPt -> (Merc.x(p.lon, z) - left).toFloat() }
        val sy = { p: MPt -> (Merc.y(p.lat, z) - top).toFloat() }
        val ov = remember(pts, z, st.cx, st.cy, W, H, st.hot) { layout(pts, sx, sy, st.hot) }
        LaunchedEffect(ov.hidden) { onHidden(ov.hidden) }

        // 타일 범위 — 화면 밖으로 한 칸 더 (옛 앱)
        val n = 1 shl z
        val t0x = floor(left / 256).toInt() - 1; val t1x = floor((left + W) / 256).toInt() + 1
        val t0y = floor(top / 256).toInt() - 1; val t1y = floor((top + H) / 256).toInt() + 1
        LaunchedEffect(z, t0x, t1x, t0y, t1y, st.sized) {
            if (!st.sized) return@LaunchedEffect
            for (ty in t0y..t1y) { if (ty < 0 || ty >= n) continue
                for (tx in t0x..t1x) { val wx = ((tx % n) + n) % n; Tiles.want(c, Tiles.osm(z, wx, ty)); Tiles.want(c, Tiles.sea(z, wx, ty)) } }
        }
        val ovNow by rememberUpdatedState(ov)
        val pickNow by rememberUpdatedState(onPick)
        val flagNow by rememberUpdatedState(onFlag)
        val tapNow by rememberUpdatedState(onTap)
        val LINE: List<MPt> = if (!track) emptyList() else if (line != null && line.size > 1) line else pts

        Canvas(Modifier.fillMaxSize().pointerInput(pickMode) {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false)
                var moved = 0f; var last = down.position; var multi = false
                var pinch: Triple<Float, Int, Offset>? = null   // 처음 거리 · 처음 배율 · 가운데
                while (true) {
                    val ev = awaitPointerEvent()
                    val on = ev.changes.filter { it.pressed }
                    if (on.isEmpty()) break
                    if (on.size >= 2) {
                        multi = true
                        val a = on[0].position; val b = on[1].position
                        val d = (a - b).getDistance(); val mid = Offset((a.x + b.x) / 2 / dn, (a.y + b.y) / 2 / dn)
                        if (pinch == null) pinch = Triple(d, st.z, mid)
                        else if (d > 0) {
                            val want = pinch.second + ln(d / pinch.first) / ln(2f)
                            val zc = want.toDouble().coerceIn(3.0, 17.0)
                            val z2 = Math.round(zc).toInt()
                            if (z2 != st.z) {
                                // 손가락 가운데를 붙잡고 배율을 바꾼다
                                val k = 2.0.pow(z2 - st.z); val p = pinch.third
                                val gx = st.cx - st.w / 2 + p.x; val gy = st.cy - st.h / 2 + p.y
                                st.cx = gx * k - p.x + st.w / 2; st.cy = gy * k - p.y + st.h / 2; st.z = z2
                            }
                            st.show = 2.0.pow(zc - st.z).toFloat(); st.pivot = pinch.third
                        }
                        ev.changes.forEach { it.consume() }
                    } else if (pinch == null) {
                        val ch = on[0]; val dd = (ch.position - ch.previousPosition) / dn
                        moved += abs(dd.x) + abs(dd.y)
                        st.cx -= dd.x; st.cy -= dd.y; last = ch.position
                        ch.consume()
                    } else ev.changes.forEach { it.consume() }
                }
                if (pinch != null) { st.show = 1f; return@awaitEachGesture }
                if (multi || moved >= 6) return@awaitEachGesture
                // 누름 — 깃발이면 깃발, 고르는 지도면 그 자리
                val q = last / dn
                val f = ovNow.flags.firstOrNull { fl ->
                    val w = glyphW(fl.text) + 14f
                    q.x >= fl.px - w / 2 && q.x <= fl.px + w / 2 && q.y >= fl.bottom - 30 && q.y <= fl.bottom
                }
                if (f != null) { st.hot = f.key; flagNow(f.key); return@awaitEachGesture }
                if (pickMode) {
                    val gx = st.cx - st.w / 2 + q.x; val gy = st.cy - st.h / 2 + q.y
                    val here = LL(fix5(Merc.lat(gy, st.z)), fix5(Merc.lon(gx, st.z)))
                    st.pick = here; pickNow(here)
                } else tapNow?.invoke(q)
            }
        }) {
            tick.hashCode()
            val s = st.show; val pv = st.pivot * dn
            withTransform({ scale(s, s, pv) }) {
                // 타일 — 없으면 한 단계 위 타일을 잘라 늘려 깐다(옛 앱 「옛 타일을 뒤에 남겨 둔다」)
                for (ty in t0y..t1y) { if (ty < 0 || ty >= n) continue
                    for (tx in t0x..t1x) {
                        val wx = ((tx % n) + n) % n
                        val dx = ((tx * 256 - left) * dn).toFloat(); val dy = ((ty * 256 - top) * dn).toFloat()
                        val sz = (256 * dn).roundToInt()
                        val base = Tiles.get(Tiles.osm(z, wx, ty))
                        if (base != null) drawImage(base, dstOffset = IntOffset(dx.roundToInt(), dy.roundToInt()), dstSize = IntSize(sz, sz))
                        else if (z > 3) Tiles.get(Tiles.osm(z - 1, wx / 2, ty / 2))?.let { up ->
                            drawImage(up, srcOffset = IntOffset((wx % 2) * 128, (ty % 2) * 128), srcSize = IntSize(128, 128),
                                dstOffset = IntOffset(dx.roundToInt(), dy.roundToInt()), dstSize = IntSize(sz, sz))
                        }
                        val sea = Tiles.sea(z, wx, ty)
                        if (!Tiles.isBad(sea)) Tiles.get(sea)?.let { drawImage(it, dstOffset = IntOffset(dx.roundToInt(), dy.roundToInt()), dstSize = IntSize(sz, sz)) }
                    }
                }
                // 항적 선 — 끊긴 데는 점선 두 겹, 이은 선은 흰 밑줄 + 주황
                if (LINE.size > 1) {
                    val solid = Path(); val gaps = Path()
                    LINE.forEachIndexed { i, p ->
                        val x = sx(p) * dn; val y = sy(p) * dn
                        if (i > 0 && !p.brk) solid.lineTo(x, y) else solid.moveTo(x, y)
                        if (i > 0 && p.brk) { gaps.moveTo(sx(LINE[i - 1]) * dn, sy(LINE[i - 1]) * dn); gaps.lineTo(x, y) }
                    }
                    if (LINE.drop(1).any { it.brk }) {
                        val dash = PathEffect.dashPathEffect(floatArrayOf(10 * dn, 8 * dn))
                        drawPath(gaps, OldColor.of(0xFFFFFF, look), alpha = 0.28f, style = Stroke(5 * dn, cap = StrokeCap.Round, pathEffect = dash))
                        drawPath(gaps, OldColor.of(0xFF5A3C, look), alpha = 0.95f, style = Stroke(3 * dn, cap = StrokeCap.Round, pathEffect = dash))
                    }
                    drawPath(solid, OldColor.of(0xFFFFFF, look), alpha = 0.5f, style = Stroke(5.5f * dn, cap = StrokeCap.Round, join = StrokeJoin.Round))
                    drawPath(solid, OldColor.of(0xFF5A3C, look), style = Stroke(3 * dn, cap = StrokeCap.Round, join = StrokeJoin.Round))
                }
                // 점 — 12px · 테두리 2px #0e1620
                ov.dots.forEach { d ->
                    drawCircle(OldColor.of(0x0E1620, look), 6 * dn, Offset(d.x * dn, d.y * dn))
                    drawCircle(OldColor.of(d.rgb, look), 4 * dn, Offset(d.x * dn, d.y * dn))
                }
                // 이름표 — 11px 흰 글 · 검은 번짐
                val ls = TextStyle(color = OldColor.of(0xFFFFFF, look), fontSize = 11.dp.toSp(),
                    shadow = Shadow(OldColor.of(0x000000, look), Offset.Zero, 3 * dn))
                ov.lbls.forEach { l -> drawText(meas, l.text, Offset(l.x * dn, l.y * dn), ls, maxLines = 1, softWrap = false) }
                // 깃발 — 노란 딱지(고른 것은 하늘색) · 막대 2×11
                ov.flags.forEach { f ->
                    val bg = OldColor.of(if (f.on) 0x9CC6E8 else 0xFFD24A, look)
                    val r = meas.measure(f.text, TextStyle(fontSize = 11.dp.toSp(), fontWeight = FontWeight.Bold), maxLines = 1)
                    val bw = r.size.width + 14 * dn; val bh = r.size.height + 4 * dn
                    val bx = f.px * dn - bw / 2; val by = f.bottom * dn - 11 * dn - bh
                    drawRect(bg, Offset(f.px * dn - 1 * dn, f.bottom * dn - 11 * dn), Size(2 * dn, 11 * dn))
                    drawRoundRect(OldColor.of(0x000000, 0.45, look), Offset(bx, by + 2 * dn), Size(bw, bh), CornerRadius(6 * dn))
                    drawRoundRect(bg, Offset(bx, by), Size(bw, bh), CornerRadius(6 * dn))
                    drawText(meas, f.text, Offset(bx + 7 * dn, by + 2 * dn),
                        TextStyle(color = OldColor.of(0x0B1017, look), fontSize = 11.dp.toSp(), fontWeight = FontWeight.Bold), maxLines = 1)
                }
                // 지금 있는 자리 — 14px #4EA8F5 · 흰 테두리 2 · 번짐 6
                st.me?.let { m ->
                    val o = Offset((Merc.x(m.lon, z) - left).toFloat() * dn, (Merc.y(m.lat, z) - top).toFloat() * dn)
                    drawCircle(OldColor.of(0x4EA8F5, 0.25, look), 13 * dn, o)
                    drawCircle(OldColor.of(0xFFFFFF, look), 7 * dn, o)
                    drawCircle(OldColor.of(0x4EA8F5, look), 5 * dn, o)
                }
                // 고른 자리 핀 — 28×36, 아래 가운데가 그 자리
                st.pick?.let { p -> drawPin(Offset((Merc.x(p.lon, z) - left).toFloat() * dn, (Merc.y(p.lat, z) - top).toFloat() * dn), dn, look) }
            }
        }
        // 오른쪽 위 단추 넷 — + − ◎ ⤢
        Column(Modifier.align(Alignment.TopEnd).padding(top = 8.dp, end = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            CtlBtn("+", t("확대"), look) { st.zoom(1) }
            CtlBtn("−", t("축소"), look) { st.zoom(-1) }
            CtlBtn("◎", t("현재 위치"), look) {
                fix(false, 15000L) { ll ->
                    if (ll == null) err = t("위치를 확인하지 못했습니다.")
                    else { st.me = ll; st.go(ll.lat, ll.lon, max(st.z, 13)) }
                }
            }
            CtlBtn("⤢", t("전체 보기"), look) { st.fit() }
        }
        // 고른 자리로 돌아가는 띠 — ⚓ 이름 (고르는 지도에서는 숨긴다)
        val hp = st.hot?.let { h -> pts.firstOrNull { it.key == h && !it.label.isNullOrBlank() } }
        if (hp != null && !pickMode) {
            Box(Modifier.align(Alignment.BottomStart).padding(start = 8.dp, bottom = 26.dp).widthIn(max = (W - 70).coerceAtLeast(60f).dp)
                .heightIn(min = 38.dp).clip(RoundedCornerShape(9.dp)).background(OldColor.of(0x0B1017, 0.88, look))
                .border(1.dp, OldColor.of(0x2A3B4C, look), RoundedCornerShape(9.dp)).clickable { st.go(hp.lat, hp.lon, max(st.z, 13)) }
                .padding(horizontal = 13.dp, vertical = 8.dp), contentAlignment = Alignment.CenterStart) {
                Text("⚓ " + hp.label, color = OldColor.of(0xDFE6EE, look), fontSize = px(13.5f), fontWeight = FontWeight.SemiBold,
                    maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        // 출처 — 왼쪽 아래
        Text("© OpenSeaMap · © OpenStreetMap", Modifier.align(Alignment.BottomStart).padding(start = 6.dp, bottom = 4.dp)
            .clip(RoundedCornerShape(4.dp)).background(OldColor.of(0xFFFFFF, 0.6, look)).padding(horizontal = 5.dp, vertical = 1.dp),
            color = OldColor.of(0x9BB0C4, look), fontSize = px(11f))
        // 옛 앱 tell(…, bad) — 지도 위 가운데에 잠깐
        err?.let { e ->
            LaunchedEffect(e) { kotlinx.coroutines.delay(2600); err = null }
            Text(e, Modifier.align(Alignment.Center).clip(RoundedCornerShape(9.dp)).background(OldColor.of(0x0B1017, 0.88, look))
                .padding(horizontal = 13.dp, vertical = 8.dp), color = OldColor.of(0xE4756A, look), fontSize = px(13.5f))
        }
    }
}

// 핀 — 옛 앱 SVG 「M13 34C13 34 25 19.5 25 12A12 12 0 1 0 1 12c0 7.5 12 22 12 22z」 (26×34 → 28×36)
private fun DrawScope.drawPin(at: Offset, dn: Float, look: Look) {
    val kx = 28f / 26f * dn; val ky = 36f / 34f * dn
    val ox = at.x - 14 * dn; val oy = at.y - 36 * dn
    fun P(x: Float, y: Float) = Offset(ox + x * kx, oy + y * ky)
    val p = Path().apply {
        P(13f, 34f).let { moveTo(it.x, it.y) }
        val a = P(13f, 34f); val b = P(25f, 19.5f); val e = P(25f, 12f); cubicTo(a.x, a.y, b.x, b.y, e.x, e.y)
        // 반지름 12 의 위쪽 반원(25,12 → 1,12)
        val tl = P(1f, 0f); val br = P(25f, 24f)
        arcTo(Rect(tl, br), 0f, -180f, false)
        val c1 = P(1f, 19.5f); val c2 = P(13f, 34f); val e2 = P(13f, 34f); cubicTo(c1.x, c1.y, c2.x, c2.y, e2.x, e2.y)
        close()
    }
    translate(0f, 3 * dn) { drawPath(p, OldColor.of(0x000000, 0.45, look), alpha = 0.6f) }   // drop-shadow(0 3px 4px)
    drawPath(p, OldColor.of(0xFF5A3C, look))
    drawPath(p, OldColor.of(0xFFFFFF, look), style = Stroke(2.2f * (kx + ky) / 2))
}

