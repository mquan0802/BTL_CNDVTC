package vn.edu.hvnh.group_expense.listener

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Vector cố định — cùng giá trị với backend `listener-signature.spec.ts` (masterKey
 * `test-master-key-0123456789abcdef0123`, deviceId `11111111-1111-4111-8111-111111111111`).
 * Hai phía lệch một byte là mọi sự kiện thật bị 401 BAD_SIGNATURE.
 */
class EventSignerTest {
    private val secret = "73928d31c21a4ec3b8a67eb708103c2c04265652097be3a8d575e3db42be43b1"
    private val rawText = "GD: +2,000VND ND: BTL7K3M4X"
    private val body = """{"pkg":"com.mbmobile","rawText":"GD: +2,000VND ND: BTL7K3M4X","postedAt":1760600000000}"""

    @Test
    fun `thân JSON đúng ba trường, đúng thứ tự, không khoảng trắng`() {
        assertEquals(body, EventSigner.body("com.mbmobile", rawText, 1760600000000L))
    }

    @Test
    fun `chữ ký khớp server`() {
        assertEquals(
            "3c01d9785db7d53b20dcdc7e315c4684ba5370f76936d43450dbbd1421f52cf6",
            EventSigner.sign(secret, 1760600000L, body),
        )
    }

    @Test
    fun `fingerprint khớp khoá chống trùng server tự tính`() {
        assertEquals(
            "393dc66b8a08cd1caf79c1007f910bad6b1d3ba35c4ec832e8140fe69ca6495f",
            EventSigner.fingerprint("com.mbmobile", rawText, 1760600000000L),
        )
    }

    @Test
    fun `escape đúng ký tự đặc biệt trong rawText`() {
        assertEquals("\"a\\\"b\\\\c\\nd\\u0001\"", EventSigner.jsonString("a\"b\\c\nd\u0001"))
    }
}
