package vn.edu.hvnh.group_expense.listener

import java.security.MessageDigest
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * Định dạng byte phải khớp tuyệt đối với server (spec Mục 2.2, backend `listener-signature.ts`):
 * chữ ký = hex(HMAC-SHA256(khoá = byte UTF-8 của chuỗi hex deviceSecret, "<X-Timestamp>.<thân thô>")).
 */
object EventSigner {
    /** Cùng công thức server tự tính làm khoá chống trùng: sha256("pkg|rawText|postedAt"). */
    fun fingerprint(pkg: String, rawText: String, postedAt: Long): String =
        hex(MessageDigest.getInstance("SHA-256").digest("$pkg|$rawText|$postedAt".toByteArray(Charsets.UTF_8)))

    fun sign(deviceSecret: String, timestamp: Long, body: String): String {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(deviceSecret.toByteArray(Charsets.UTF_8), "HmacSHA256"))
        return hex(mac.doFinal("$timestamp.$body".toByteArray(Charsets.UTF_8)))
    }

    /**
     * Thân gửi đi — đúng ba trường server nhận (DTO chặn trường lạ). Tự ghép thay vì dùng org.json vì
     * org.json của Android chỉ là stub trong unit test JVM, và ta cần chuỗi cố định để ký.
     */
    fun body(pkg: String, rawText: String, postedAt: Long): String =
        """{"pkg":${jsonString(pkg)},"rawText":${jsonString(rawText)},"postedAt":$postedAt}"""

    internal fun jsonString(s: String): String = buildString {
        append('"')
        for (c in s) {
            when {
                c == '"' -> append("\\\"")
                c == '\\' -> append("\\\\")
                c == '\n' -> append("\\n")
                c == '\r' -> append("\\r")
                c == '\t' -> append("\\t")
                c < ' ' -> append("\\u%04x".format(c.code))
                else -> append(c)
            }
        }
        append('"')
    }

    private fun hex(bytes: ByteArray) = bytes.joinToString("") { "%02x".format(it) }
}
