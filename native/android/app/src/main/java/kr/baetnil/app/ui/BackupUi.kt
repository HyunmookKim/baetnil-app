package kr.baetnil.app.ui

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kr.baetnil.app.I18n
import kr.baetnil.app.data.Backup
import kr.baetnil.app.data.Store
import kr.baetnil.app.t

// ★ 옛 앱 「파일로 저장」 · 「파일에서 불러오기」 화면 쪽 (saveHereTell · backupData · drawerRestore · restoreData)

// 옛 saveHereTell
fun tellSaved(r: Backup.Res, name: String) {
    if (r.why.isNotEmpty()) { Say.tell(t("파일로 저장하지 못했습니다.") + "\n\n" + r.why, kind = "bad"); return }
    if (r.where.isNotEmpty()) Say.tell(I18n.tsub("{p}에 저장했습니다.", mapOf("p" to r.where + (if (r.where.contains(" › ")) " › " else "/") + name)), kind = "good")
    else Say.tell(t("파일로 저장했습니다."), kind = "good")
}

// 옛 backupData — 늘 같은 자리(문서/Baetnil/backup)에 말없이 넣고 어디인지 알린다. boatId 를 주면 그 배를 (배 지우기 전)
suspend fun backupData(boatId: String? = null) {
    val (name, text) = Backup.build(boatId)
    tellSaved(Backup.saveHere(I18n.app(), "backup", name, "application/json", text), name)
}

// 옛 drawerRestore — 설정 안 일이라 보기 전용과 상관없이 바로 파일을 고른다. 고른 뒤 「현재 목록 N개는 교체됩니다」 를 따로 묻는다.
@Composable
fun rememberRestore(): () -> Unit {
    val scope = rememberCoroutineScope()
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { u -> if (u != null) scope.launch { restoreFrom(u) } }
    return { pick.launch(arrayOf("application/json", "text/plain", "application/octet-stream", "*/*")) }
}

// 옛 restoreData
suspend fun restoreFrom(u: Uri) {
    try {
        val c = I18n.app()
        val text = withContext(Dispatchers.IO) {
            (c.contentResolver.openInputStream(u) ?: throw IllegalStateException("open")).use { it.readBytes().decodeToString() }
        }
        val b = Store.cur.value
        val curItems = if (b == null) 0 else Store.db.recs().count(b, "items").toInt()
        val curLockers = if (b == null) emptyList() else Store.allRecs(b, "lockers")
        val p = Backup.read(c, text, curItems, curLockers)
        if (!Say.ask(p.msg, ok = t("복원하기"))) return
        val done = Backup.apply(p)
        if (done.isNotEmpty()) Say.tell(done, big = true)
    } catch (e: Throwable) {
        Say.tell(t("파일을 읽지 못했습니다. ") + (e.message ?: ""), kind = "bad")
    }
}
