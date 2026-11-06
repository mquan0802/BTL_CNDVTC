package vn.edu.hvnh.group_expense.listener

import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONObject

// ponytail: HttpURLConnection trần, không thêm OkHttp hay Retrofit.
// Một POST, một header map, không interceptor, không chuyển đổi JSON.
// Nếu sau này Kotlin phải gọi nhiều endpoint thì mới tính tới thư viện.
object HttpEventTransport : EventTransport {
    override fun post(url: String, headers: Map<String, String>, body: String): TransportResult = try {
        val conn = URL(url).openConnection() as HttpURLConnection
        try {
            conn.requestMethod = "POST"
            conn.connectTimeout = 15_000
            // Server gói miễn phí có thể đang ngủ; lần gọi đầu chờ dậy lâu hơn bình thường.
            conn.readTimeout = 60_000
            conn.doOutput = true
            headers.forEach { (name, value) -> conn.setRequestProperty(name, value) }
            conn.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
            val status = conn.responseCode
            val text = (if (status < 400) conn.inputStream else conn.errorStream)
                ?.bufferedReader()?.use { it.readText() }
                .orEmpty()
            // Thành công: {"data":{"outcome":…,"userIds":[…]}} (TransformInterceptor). Lỗi: {"errorCode":…,"details":{"userIds":[…]}}.
            val json = runCatching { JSONObject(text) }.getOrNull()
            val userIds = (json?.optJSONObject("data") ?: json?.optJSONObject("details"))?.optJSONArray("userIds")
            TransportResult(
                status,
                errorCode = json?.optString("errorCode")?.takeIf { it.isNotEmpty() },
                outcome = json?.optJSONObject("data")?.optString("outcome")?.takeIf { it.isNotEmpty() },
                // Header `Date` (0 = không có) — để tự bù giờ lệch khi bị STALE_TIMESTAMP (Mục 12.3).
                serverTimeMs = conn.date.takeIf { it > 0 },
                userIds = userIds?.let { arr -> (0 until arr.length()).map { arr.getString(it) } }.orEmpty(),
            )
        } finally {
            conn.disconnect()
        }
    } catch (e: IOException) {
        TransportResult(TransportResult.NETWORK_ERROR)
    }
}
