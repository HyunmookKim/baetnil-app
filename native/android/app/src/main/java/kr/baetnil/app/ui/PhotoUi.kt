package kr.baetnil.app.ui

import androidx.activity.compose.BackHandler
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kr.baetnil.app.I18n
import kr.baetnil.app.data.Photos
import kr.baetnil.app.data.Store
import kr.baetnil.app.t
import java.io.File

// ★ 사진 화면 — 옛 앱 사진 칸(.mrph 52 · .vph1 64 · .vphbig 꽉 차게 · .fp1) · 「촬영」「앨범」 · 사진 보기(#photoView)

/** 사진 한 장 — 폰에 있으면 폰에서, 없으면 받아서 그린다. 못 받으면 옛 앱처럼 「사진을 불러오지 못했습니다…」 */
@Composable
fun PhotoImg(src: String, modifier: Modifier, want: Int, crop: Boolean = true) {
    val look = lookOf(Store.theme.collectAsState().value)
    // 0 받는 중 · 1 받음 · 2 못 받음
    val res by produceState<Pair<Int, android.graphics.Bitmap?>>(0 to null, src, want) {
        val b = Photos.load(src, want); value = (if (b != null) 1 else 2) to b
    }
    val b = res.second
    if (b != null) Image(b.asImageBitmap(), null, modifier, contentScale = if (crop) ContentScale.Crop else ContentScale.FillWidth)
    else Box(modifier.then(if (crop) Modifier else Modifier.heightIn(min = 120.dp)).background(OldColor.of(0x0B1420, look)), contentAlignment = Alignment.Center) {
        if (res.first == 2) {
            if (want > 200) Text(t("사진을 불러오지 못했습니다. 인터넷 연결을 확인해 주세요"), Modifier.padding(10.dp), fontSize = 14.sp, color = OldColor.of(0x7C93A8, look))
            else Text("⚠", color = OldColor.of(0x7C93A8, look))
        }
    }
}

/** 「촬영」 · 「앨범」 — 고른 사진을 바이트로 넘긴다(여러 장). 사진기는 옛 앱처럼 앱 안 파일 자리(fileprovider)로 받는다 */
class Picker(val cam: () -> Unit, val album: () -> Unit, val paste: (List<Uri>) -> Unit = {})   // paste — 옛 onFormPaste 로 붙여넣은 사진

@Composable
fun rememberPicker(multiple: Boolean = true, onFiles: (List<ByteArray>) -> Unit): Picker {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var camFile by remember { mutableStateOf<File?>(null) }
    fun read(uris: List<Uri>) = scope.launch {
        val l = withContext(Dispatchers.IO) { uris.mapNotNull { u -> runCatching { ctx.contentResolver.openInputStream(u)?.use { it.readBytes() } }.getOrNull() } }
        if (l.size < uris.size) Say.tell(t("사진을 불러오지 못했습니다"), kind = "bad")
        if (l.isNotEmpty()) onFiles(l)
    }
    val cam = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        val f = camFile
        if (ok && f != null) scope.launch {
            val b = withContext(Dispatchers.IO) { runCatching { f.readBytes() }.getOrNull().also { f.delete() } }
            if (b == null || b.isEmpty()) Say.tell(t("사진을 불러오지 못했습니다"), kind = "bad") else onFiles(listOf(b))
        } else f?.delete()
    }
    val many = rememberLauncherForActivityResult(ActivityResultContracts.GetMultipleContents()) { l -> if (l.isNotEmpty()) read(l) }
    val one = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { u -> if (u != null) read(listOf(u)) }
    return remember(multiple) {
        Picker(cam = {
            runCatching {
                val f = File(File(ctx.cacheDir, "cam").apply { mkdirs() }, "p" + System.currentTimeMillis() + ".jpg")
                val u = FileProvider.getUriForFile(ctx, ctx.packageName + ".fileprovider", f)
                camFile = f
                cam.launch(u)
            }.onFailure { Say.tell(t("사진을 불러오지 못했습니다"), kind = "bad") }
        }, album = { if (multiple) many.launch("image/*") else one.launch("image/*") }, paste = { read(it) })
    }
}

/** 고른 사진을 옛 앱 resizePhoto 로 줄인다 — 한 장씩 끝나는 대로 넘긴다. 못 연 사진은 그 자리에서 말한다 */
fun resizeEach(files: List<ByteArray>, done: (String) -> Unit) {
    files.forEach { b ->
        Photos.scope.launch {
            val url = Photos.resize(b)
            withContext(Dispatchers.Main) { if (url == null) Say.tell(t("사진을 불러오지 못했습니다"), kind = "bad") else done(url) }
        }
    }
}

/** 작은 사진 + ✕ (옛 .mrph img 52 · .vph1 64 · .fp1) */
@Composable
fun Thumb(src: String, size: Int, onOpen: () -> Unit, onDel: (() -> Unit)?) {
    val look = lookOf(Store.theme.collectAsState().value)
    Box {
        PhotoImg(src, Modifier.size(size.dp).clip(RoundedCornerShape(6.dp)).border(1.dp, OldColor.of(0x2A5A8A, look), RoundedCornerShape(6.dp))
            .clickable { onOpen() }, want = 240)
        if (onDel != null) Box(Modifier.align(Alignment.TopEnd).offset(7.dp, (-7).dp).size(24.dp).clip(CircleShape)
            .background(OldColor.of(0x3A1010, look)).border(1.dp, OldColor.of(0x7A3A3A, look), CircleShape).clickable { onDel() },
            contentAlignment = Alignment.Center) { Text("✕", fontSize = 12.sp, color = OldColor.of(0xE89090, look)) }
    }
}

/** 「촬영」 「앨범」 단추 한 줄 */
@Composable
fun PickBtns(p: Picker) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        PlainButton({ p.cam() }) { Text(t("촬영")) }
        PlainButton({ p.album() }) { Text(t("앨범")) }
    }
}

/** 기록 창 사진 줄 — 옛 앱 정비·장비·정비수첩·리뷰·수리·문서의 「사진」 줄 (메모 밑). 52 · ✕ · 사진 없음 · 촬영/앨범 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun MrPhotoRow(list: List<String>, edit: Boolean, onFiles: (List<ByteArray>) -> Unit, onDel: (Int) -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    var view by remember { mutableStateOf<Int?>(null) }
    val pk = rememberPicker(true, onFiles)
    Row(verticalAlignment = Alignment.Top) {
        Text(t("사진"), Modifier.width(80.dp).padding(top = 6.dp), fontSize = 10.5.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
            letterSpacing = (0.12 * 10.5).sp, color = OldColor.of(0x8398AC, look))   // 옛 .mrlbl
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (list.isEmpty()) Text(t("사진 없음"), fontSize = 11.sp, color = OldColor.of(0x7C93A8, look), modifier = Modifier.padding(top = 8.dp))   // 옛 .mrnone2
            else FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                list.forEachIndexed { i, p -> Thumb(p, 52, { view = i }, if (edit) ({ onDel(i) }) else null) }
            }
            if (edit) PickBtns(pk)
        }
    }
    view?.let { PhotoViewer(list, it) { view = null } }
}

/** 항해일지 사진 자리 — 옛 앱 vphBox. 고칠 때 64 · ✕, 볼 때는 꽉 차게. 비었으면 단추만 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun VoyPhotoBox(list: List<String>, edit: Boolean, onFiles: (List<ByteArray>) -> Unit, onDel: (Int) -> Unit) {
    var view by remember { mutableStateOf<Int?>(null) }
    val pk = rememberPicker(true, onFiles)
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (list.isNotEmpty()) {
            if (edit) FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                list.forEachIndexed { i, p -> Thumb(p, 64, { view = i }, { onDel(i) }) }
            } else list.forEachIndexed { i, p ->
                PhotoImg(p, Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).clickable { view = i }, want = 1600, crop = false)
            }
        }
        if (edit) PickBtns(pk)
    }
    view?.let { PhotoViewer(list, it) { view = null } }
}

/** 사진 보기 — 옛 앱 #photoView: 어두운 바탕 · ‹ › · × · 「i / n」 · 「{n}배」 · 두 손가락 · 두 번 톡(2.5배) · 끌기 · 1~6배 · 움직였으면 바탕을 눌러도 안 닫힌다 */
@Composable
fun PhotoViewer(list: List<String>, start: Int, onClose: () -> Unit) {
    BackHandler { onClose() } // 옛 앱 navNativeBack — 뒤로 가기는 이 화면만 닫음
    if (list.isEmpty()) { onClose(); return }
    var idx by remember { mutableIntStateOf(start.coerceIn(0, list.size - 1)) }
    var s by remember { mutableFloatStateOf(1f) }
    var off by remember { mutableStateOf(Offset.Zero) }
    var moved by remember { mutableFloatStateOf(0f) }
    var box by remember { mutableStateOf(IntSize.Zero) }
    fun reset() { s = 1f; off = Offset.Zero }
    // 사진이 화면 밖으로 달아나지 않게 붙잡는다 (옛 pvClamp)
    fun clamp() {
        val mx = box.width * (s - 1f) / 2f; val my = box.height * (s - 1f) / 2f
        off = Offset(off.x.coerceIn(-mx, mx), off.y.coerceIn(-my, my))
    }
    fun zoomAt(mul: Float, c: Offset) {
        val want = (s * mul).coerceIn(1f, 6f); val k = want / s
        val ctr = Offset(box.width / 2f, box.height / 2f)
        off = (c - ctr) - ((c - ctr) - off) * k
        s = want; clamp()
    }
    val one = list.size < 2 || s > 1.02f
    Dialog(onClose, DialogProperties(usePlatformDefaultWidth = false)) {
        Box(Modifier.fillMaxSize().background(Color(0xEE000000))
            .pointerInput(Unit) { detectTapGestures { if (moved > 8f) moved = 0f else onClose() } }) {
            Box(Modifier.fillMaxSize().padding(horizontal = 24.dp, vertical = 40.dp).onSizeChanged { box = it }
                .pointerInput(idx) {
                    detectTransformGestures { c, pan, zoom, _ ->
                        moved += pan.getDistance() + if (zoom != 1f) 20f else 0f
                        if (zoom != 1f) zoomAt(zoom, c)
                        if (s > 1.02f) { off += pan; clamp() }
                    }
                }
                .pointerInput(idx) {
                    detectTapGestures(onDoubleTap = { p -> if (s > 1.02f) reset() else zoomAt(2.5f, p) }, onTap = { })
                }, contentAlignment = Alignment.Center) {
                PhotoImg(list[idx], Modifier.fillMaxWidth().clip(RoundedCornerShape(6.dp))
                    .graphicsLayer { scaleX = s; scaleY = s; translationX = off.x; translationY = off.y }, want = 1600, crop = false)
            }
            if (!one) {
                VBtn("‹", Modifier.align(Alignment.CenterStart).padding(start = 8.dp)) { idx = (idx - 1 + list.size) % list.size; reset() }
                VBtn("›", Modifier.align(Alignment.CenterEnd).padding(end = 8.dp)) { idx = (idx + 1) % list.size; reset() }
            }
            Box(Modifier.align(Alignment.TopEnd).statusBarsPadding().padding(14.dp).size(44.dp).clip(CircleShape)
                .background(Color(0x14FFFFFF)).border(1.dp, Color(0x30FFFFFF), CircleShape).clickable { onClose() },
                contentAlignment = Alignment.Center) { Text("×", color = Color.White, fontSize = 22.sp) }
            if (s > 1.02f) Text(I18n.tsub("{n}배", mapOf("n" to kr.baetnil.app.data.Logic.n1(s.toDouble()))), Modifier.align(Alignment.TopStart).statusBarsPadding()
                .padding(14.dp).background(Color(0x99000000), RoundedCornerShape(12.dp)).padding(horizontal = 10.dp, vertical = 4.dp), color = Color(0xFFDFE9F2), fontSize = 13.sp, fontWeight = FontWeight.Bold)   // 옛 #pvZoom{13px · 700 · #0009 · 모서리 12}
            Text("${idx + 1} / ${list.size}", Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 18.dp)
                .background(Color(0x88000000), RoundedCornerShape(12.dp)).padding(horizontal = 12.dp, vertical = 3.dp),
                color = Color(0xFFCCCCCC), fontSize = 13.sp)   // 옛 #pvCnt{13px · #ccc · #0008 · 모서리 12}
        }
    }
}

@Composable
private fun VBtn(txt: String, m: Modifier, on: () -> Unit) {
    Box(m.size(48.dp).clip(CircleShape).background(Color(0x14FFFFFF)).border(1.dp, Color(0x30FFFFFF), CircleShape).clickable { on() },
        contentAlignment = Alignment.Center) { Text(txt, color = Color.White, fontSize = 26.sp) }
}

/** 옛 openForm 의 photos 칸 (renderFormPhotos · formPhotoPick) — 64×64 썸네일(모서리 8 · 테두리 #2a5a8a),
 *  왼쪽 아래 번호(.fphotn #1e4060 · #c8dff0 11px), 오른쪽 위 ✕(.fphotox 20 · #a33), 없으면 「아직 사진이 없습니다」(.fhint),
 *  그 밑 칩 [+ 사진 추가](.fchip #12283e · 테두리 #24486c · #9ed0f5 12px · 모서리 14). 칩을 누르면 촬영 · 앨범. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun FormPhotos(list: List<String>, pk: Picker, canAdd: Boolean = true, onDel: (Int) -> Unit) {
    val look = lookOf(Store.theme.collectAsState().value)
    var view by remember { mutableStateOf<Int?>(null) }
    var menu by remember { mutableStateOf(false) }
    view?.let { PhotoViewer(list, it) { view = null } }
    Column {
        if (list.isEmpty()) Text(t("아직 사진이 없습니다"), fontSize = 12.sp, color = OldColor.of(0x8AA0B4, look), modifier = Modifier.padding(top = 7.dp))
        else FlowRow {
            list.forEachIndexed { i, p ->
                Box(Modifier.padding(top = 4.dp, end = 6.dp, start = 4.dp, bottom = 4.dp)) {
                    PhotoImg(p, Modifier.size(64.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, OldColor.of(0x2A5A8A, look), RoundedCornerShape(8.dp))
                        .clickable { view = i }, want = 128)
                    Box(Modifier.align(Alignment.BottomStart).offset((-4).dp, 4.dp).heightIn(min = 18.dp).widthIn(min = 18.dp)
                        .clip(RoundedCornerShape(9.dp)).background(OldColor.of(0x1E4060, look)).padding(horizontal = 4.dp), contentAlignment = Alignment.Center) {
                        Text((i + 1).toString(), fontSize = 11.sp, color = OldColor.of(0xC8DFF0, look))
                    }
                    Box(Modifier.align(Alignment.TopEnd).offset(6.dp, (-6).dp).size(20.dp).clip(CircleShape).background(Color(0xFFAA3333))
                        .clickable { onDel(i) }, contentAlignment = Alignment.Center) {
                        Text("✕", fontSize = 12.sp, color = Color.White)
                    }
                }
            }
        }
        if (canAdd) Box(Modifier.padding(top = 7.dp)) {
            Box(Modifier.clip(RoundedCornerShape(14.dp)).background(OldColor.of(0x12283E, look)).border(1.dp, OldColor.of(0x24486C, look), RoundedCornerShape(14.dp))
                .clickable { menu = true }.padding(horizontal = 11.dp, vertical = 5.dp)) {
                Text(t("+ 사진 추가"), fontSize = 12.sp, color = OldColor.of(0x9ED0F5, look))
            }
            DropdownMenu(menu, { menu = false }) {
                DropdownMenuItem({ Text(t("촬영")) }, { menu = false; pk.cam() })
                DropdownMenuItem({ Text(t("앨범")) }, { menu = false; pk.album() })
            }
        }
    }
}
