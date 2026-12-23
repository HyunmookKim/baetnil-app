package kr.baetnil.app.data

import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.json.*
import kr.baetnil.app.t

/*
 * ★ 중고 장터 — 옛 앱 MARKET_CATS · MARKET_STATES · MARKET_HIDE_AT · catName · stateName · canDelItem · canEditItem ·
 *   marketFirstNotice · priceText · itemMatch · window.__market 그대로 (index.html 39686~40000 · 53810).
 *   ★ 여기는 돈이 오간다. 사기가 가장 많이 생기는 자리다.
 *     고지 · 안전거래 안내 · 신고와 자동 숨김을 기능보다 먼저 챙긴다 (옛 앱 머리말).
 */
object Market {
    data class C(val v: String, val name: String, val sub: String = "")
    val CATS = listOf(
        C("boat", "배", "요트·보트·낚싯배"),
        C("engine", "엔진·추진", "선외기·선내기·프로펠러"),
        C("sail", "세일·로프", "돛·시트·러닝리깅"),
        C("elec", "전자장비", "플로터·레이더·오토파일럿·무전기"),
        C("safety", "안전장비", "구명조끼·구명뗏목·소화기"),
        C("fish", "낚시장비", "릴·로드·전동릴"),
        C("etc", "그 밖", "계류·정비 용품 등"))
    val STATES = listOf(C("sale", "판매중"), C("hold", "예약중"), C("done", "판매완료"))
    const val HIDE_AT = 3      // 신고가 이만큼 쌓이면 목록에서 내린다

    fun catName(v: String?): String = t(CATS.firstOrNull { it.v == v }?.name ?: "그 밖")
    fun stateName(v: String?): String = t(STATES.firstOrNull { it.v == v }?.name ?: "판매중")
    fun canDel(m: JsonObject?): Boolean {
        if (m == null) return false
        val me = Me.uid()
        if (me.isNotEmpty() && m.s("by") == me) return true
        return News.isAdmin("postDel")
    }
    fun canEdit(m: JsonObject?): Boolean = canDel(m)
    fun isHidden(m: JsonObject): Boolean = (m["hidden"] as? JsonPrimitive)?.booleanOrNull == true
    private fun flag(m: JsonObject, k: String): Boolean = Pub.truthy(m[k])

    // 처음 들어올 때 한 번은 눈으로 읽게 한다 (옛 앱 marketFirstNotice)
    fun firstNotice() {
        if (PStore.get("bt_market_ok") == "y") return
        kr.baetnil.app.ui.Say.tell(t("중고 장터를 여시기 전에 알려 드립니다.\n\n")
            + t("뱃일은 거래의 당사자가 아닙니다. 자리를 빌려줄 뿐이고,\n")
            + t("물건과 거래에 대한 책임은 판매자와 구매자에게 있습니다.\n\n")
            + t("물건을 보기 전에 돈부터 보내지 마세요.\n")
            + t("배·엔진은 직접 가서 시운전까지 보고 판단하세요.\n\n")
            + t("이상한 글은 신고해 주세요. 신고가 쌓이면 자동으로 내려갑니다."), big = true)
        PStore.set("bt_market_ok", "y")
    }
    // 가격을 사람이 읽게 (옛 앱 priceText) — ★ 4.102 「원」 을 못 박지 않는다. 올린 사람 나라의 단위를 쓴다
    fun priceText(m: JsonObject?): String {
        if (m == null) return ""
        if (flag(m, "free")) return t("무료 나눔")
        if (flag(m, "offer")) return t("가격 제안")
        val n = (m["price"] as? JsonPrimitive)?.let { it.doubleOrNull ?: it.content.toDoubleOrNull() } ?: return ""
        if (n.isNaN() || n.isInfinite() || n <= 0) return ""
        val nf = java.text.NumberFormat.getInstance()
        nf.maximumFractionDigits = 3
        return nf.format(n) + Gear.curOf(m)
    }
    // 목록에서 바로 거르는 말 (옛 앱 itemMatch)
    fun match(m: JsonObject, q: String?): Boolean {
        val t0 = (q ?: "").trim().lowercase()
        if (t0.isEmpty()) return true
        return listOf(m.s("title"), m.s("note"), catName(m.s("cat")), m.s("region"), Place.text(m)).any { (it ?: "").lowercase().contains(t0) }
    }

    // ── 문 (옛 앱 window.__market)
    suspend fun list(more: Boolean): Pages.Page = Pages.list("market", "ts", more)
    // 받아 둔 것 + 이어 받기 (옛 앱 marketMore · listMore)
    suspend fun more() {
        try {
            val r = list(true)
            Lists.set("market", Lists.rows("market") + r.rows, r.done)
        } catch (e: Exception) {
            kr.baetnil.app.ui.Say.tell(t("더 불러오지 못했습니다.\n\n") + (e.message ?: e.toString()), kind = "bad")
        }
    }
    // ★ 물건 이름·올린 사람으로 찾기 (글판·정박지와 같은 길)
    suspend fun find(grams: List<String>, n: Int = 60): List<JsonObject> {
        if (grams.isEmpty()) return emptyList()
        val snap = FirebaseFirestore.getInstance().collection("market").whereArrayContainsAny("kw", grams.take(10)).limit(n.toLong()).get().await()
        return Pages.e2eHide(snap.documents.map { Pages.docOf(it) })
    }
    @Suppress("UNCHECKED_CAST")
    suspend fun put(body0: JsonObject): String {
        val body = Pages.e2eMark(body0)
        FirebaseFirestore.getInstance().collection("market").document(body.s("id") ?: "").set(Json.toFs(body) as Map<String, Any?>).await()
        Lists.drop("market")
        return body.s("id") ?: ""
    }
    @Suppress("UNCHECKED_CAST")
    suspend fun edit(id: String, patch: JsonObject) {
        FirebaseFirestore.getInstance().collection("market").document(id).set(Json.toFs(patch) as Map<String, Any?>, SetOptions.merge()).await()
        Lists.drop("market")
    }
    suspend fun del(id: String) {
        FirebaseFirestore.getInstance().collection("market").document(id).delete().await()
        Lists.drop("market")
    }
    // 새 물건의 번호 (옛 앱 'mk' + 시간 36진 + 덤 4자)
    fun newId(): String = "mk" + System.currentTimeMillis().toString(36) + (1..4).map { "abcdefghijklmnopqrstuvwxyz0123456789".random() }.joinToString("")
}
