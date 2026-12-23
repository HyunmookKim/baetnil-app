package kr.baetnil.app.data

import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit

// ★★★ 옛 5.69 dataFetch — 자료를 baetnil.com 이 늦게 주면 깃허브 원본에서도 받는다 (피클 점검 · 러시아에서 느림)
//   baetnil.com 은 Cloudflare 를 거친다. 러시아 통신사들이 Cloudflare 로 가는 연결을 약 16KB 뒤에 끊는다(Cloudflare 공식 블로그 2025-06-26).
//   같은 파일이 공개 저장소(HyunmookKim/baetnil, app/)에 그대로 있다 — raw.githubusercontent.com 은 Cloudflare 가 아니다.
//   ★ 먼저 baetnil.com 에 묻고, 5초 안에 다 못 받으면(또는 실패하면) 깃허브에도 묻는다. 먼저 다 온 것을 쓴다.
//     처음부터 두 곳에 다 묻지 않는 것은 한국 사용자의 데이터를 아끼려고. 둘 다 안 되면 원래 주소의 실패를 돌려준다.
//   부르는 쪽은 이미 IO 실에 있다 — 여기서 기다린다(블록).
object DataFetch {
    const val SITE = "https://baetnil.com/app/"
    private const val MIRROR = "https://raw.githubusercontent.com/HyunmookKim/baetnil/main/app/"
    private const val HEDGE_MS = 5000L
    private val pool = Executors.newCachedThreadPool { r -> Thread(r, "datafetch").apply { isDaemon = true } }

    private fun one(u: String, readMs: Int): Pair<Int, String?> = runCatching {
        val c = URL(u).openConnection() as HttpURLConnection
        c.connectTimeout = 15000; c.readTimeout = readMs; c.useCaches = false
        val code = c.responseCode
        if (code !in 200..299) code to null else code to c.inputStream.bufferedReader().use { it.readText() }
    }.getOrElse { -1 to null }

    /** (응답 번호, 글). 글이 null 이면 못 받은 것 */
    fun text(u: String, readMs: Int = 30000): Pair<Int, String?> {
        if (!u.startsWith(SITE)) return one(u, readMs)
        // 깃허브 원본은 ?v= 를 안 받아도 된다 (5분 중간 저장). 원본 이름만 넘긴다
        val mirror = MIRROR + u.removePrefix(SITE).substringBefore('?')
        val q = LinkedBlockingQueue<Pair<Boolean, Pair<Int, String?>>>()
        pool.execute { q.put(true to one(u, readMs)) }
        val first = q.poll(HEDGE_MS, TimeUnit.MILLISECONDS)
        if (first != null && first.second.second != null) return first.second
        pool.execute { q.put(false to one(mirror, readMs)) }
        var prim = first?.second
        var pending = if (first == null) 2 else 1
        while (pending > 0) {
            val x = q.take(); pending--
            if (x.second.second != null) return x.second
            if (x.first) prim = x.second
        }
        return prim ?: (-1 to null)
    }
}
