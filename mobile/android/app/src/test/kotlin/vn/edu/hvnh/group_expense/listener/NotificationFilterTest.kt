package vn.edu.hvnh.group_expense.listener

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NotificationFilterTest {
    private val banks = setOf("com.mbmobile")
    private val credit = "GD: +2,000VND ND: BTL7K3M4X"

    @Test
    fun `tin OTP không mang mã tham chiếu thì không lọt`() {
        assertFalse(NotificationFilter.shouldKeep("com.mbmobile", "Ma OTP cua quy khach la 123456", banks, sampling = false))
    }

    @Test
    fun `thông báo trừ tiền có mã vẫn lọt — hướng tiền do server quyết`() {
        assertTrue(NotificationFilter.shouldKeep("com.mbmobile", "GD: -2,000VND ND: BTL7K3M4X", banks, sampling = false))
    }

    @Test
    fun `gói ngoài whitelist bị loại, trừ khi đang hứng mẫu`() {
        assertFalse(NotificationFilter.shouldKeep("com.techcombank.bb.app", credit, banks, sampling = false))
        assertTrue(NotificationFilter.shouldKeep("com.techcombank.bb.app", credit, banks, sampling = true))
    }

    @Test
    fun `hứng mẫu vẫn bắt buộc có mã tham chiếu`() {
        assertFalse(NotificationFilter.shouldKeep("com.zing.zalo", "Luong thang 10 da ve", banks, sampling = true))
    }

    @Test
    fun `mã ngoài bảng chữ Crockford hoặc dính chữ khác thì không khớp`() {
        assertNull(NotificationFilter.refCodeOf("ND: BTLIIIIII"))
        assertNull(NotificationFilter.refCodeOf("ND: BTL7K3M4L"))
        assertNull(NotificationFilter.refCodeOf("ND: XBTL7K3M4X"))
        assertNull(NotificationFilter.refCodeOf("ND: BTL7K3M4XY"))
        assertEquals("BTL7K3M4X", NotificationFilter.refCodeOf("ND: BTL7K3M4X chuyen tien"))
    }

    @Test
    fun `máy đã học tiền tố mới từ server — nhận cả mã mới lẫn mã cũ`() {
        val prefixes = setOf("SPM", "BTL")
        assertTrue(NotificationFilter.shouldKeep("com.mbmobile", "GD: +2,000VND ND: SPM7K3M4X", banks, false, prefixes))
        assertEquals("BTL7K3M4X", NotificationFilter.refCodeOf("ND: BTL7K3M4X", prefixes))
        assertEquals("SPM7K3M4X", NotificationFilter.refCodeOf("ND: SPM7K3M4X", prefixes))
    }

    @Test
    fun `máy chưa học tiền tố mới thì mã mới bị loại — mặc định chỉ BTL`() {
        assertFalse(NotificationFilter.shouldKeep("com.mbmobile", "GD: +2,000VND ND: SPM7K3M4X", banks, sampling = false))
    }

    @Test
    fun `danh sách tiền tố rỗng không bao giờ thành "khớp mọi chuỗi 6 ký tự" — về mặc định BTL`() {
        assertNull(NotificationFilter.refCodeOf("ND: 7K3M4X", emptySet()))
        assertEquals("BTL7K3M4X", NotificationFilter.refCodeOf("ND: BTL7K3M4X", emptySet()))
    }

    @Test
    fun `ưu tiên BIG_TEXT, thiếu hoặc rỗng mới lấy TEXT`() {
        assertEquals("dai", NotificationFilter.pickText("dai", "ngan"))
        assertEquals("ngan", NotificationFilter.pickText(null, "ngan"))
        assertEquals("ngan", NotificationFilter.pickText("  ", "ngan"))
        assertNull(NotificationFilter.pickText(null, null))
    }
}
