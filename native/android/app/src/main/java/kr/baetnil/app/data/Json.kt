package kr.baetnil.app.data

import kotlinx.serialization.json.*

// 서버 문서(파이어스토어 값) ↔ JSON 글자. 폰 DB 에는 서버 문서를 JSON 글자 그대로 담는다.
// ★ 옛 앱(웹)이 쓴 값과 똑같이 되돌려 써야 한다 — 숫자는 정수면 정수, 아니면 소수 그대로.
object Json {
    val fmt = kotlinx.serialization.json.Json { ignoreUnknownKeys = true }

    fun fromFs(v: Any?): JsonElement = when (v) {
        null -> JsonNull
        is String -> JsonPrimitive(v)
        is Boolean -> JsonPrimitive(v)
        is Long -> JsonPrimitive(v)
        is Int -> JsonPrimitive(v)
        is Double -> JsonPrimitive(v)
        is Float -> JsonPrimitive(v.toDouble())
        is Map<*, *> -> JsonObject(v.entries.associate { (k, x) -> k.toString() to fromFs(x) })
        is List<*> -> JsonArray(v.map { fromFs(it) })
        is com.google.firebase.Timestamp -> JsonPrimitive(java.time.Instant.ofEpochSecond(v.seconds, v.nanoseconds.toLong()).toString())
        else -> JsonPrimitive(v.toString())
    }

    fun toFs(e: JsonElement): Any? = when (e) {
        is JsonNull -> null
        is JsonPrimitive -> when {
            e.isString -> e.content
            e.booleanOrNull != null -> e.boolean
            e.longOrNull != null -> e.long
            else -> e.doubleOrNull
        }
        is JsonObject -> e.mapValues { toFs(it.value) }
        is JsonArray -> e.map { toFs(it) }
    }

    fun str(e: JsonElement): String = fmt.encodeToString(JsonElement.serializer(), e)
    fun parse(s: String): JsonElement = fmt.parseToJsonElement(s)
}
