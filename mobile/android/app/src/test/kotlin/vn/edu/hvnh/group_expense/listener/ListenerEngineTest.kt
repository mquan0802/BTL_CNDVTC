package vn.edu.hvnh.group_expense.listener

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class ListenerEngineTest {
    private class MemoryStore : ListenerStore {
        var currentConfig: ListenerConfig? = ListenerConfig("https://api.test/api/v1/", "dev-1", "secret-1")
        var packages = setOf("com.mbmobile")
        var prefixes = NotificationFilter.DEFAULT_PREFIXES
        var sampling = 0L
        var pending = listOf<PendingEvent>()
        val log = mutableListOf<LogEntry>()
        val samples = mutableListOf<CapturedSample>()
        var bankSeenAt: Long? = null
        var reason: String? = null
        var skew = false
        var offset = 0L

        override fun config() = currentConfig
        override fun whitelist() = packages
        override fun refCodePrefixes() = prefixes
        override fun samplingUntil() = sampling
        override fun queue() = pending
        override fun saveQueue(events: List<PendingEvent>) { pending = events }
        override fun appendLog(entry: LogEntry) { log += entry }
        override fun appendSample(sample: CapturedSample) { samples += sample }
        override fun markBankSeen(at: Long) { bankSeenAt = at }
        override fun reRegisterReason() = reason
        override fun setReRegisterReason(reason: String?) { this.reason = reason }
        override fun setClockSkew(value: Boolean) { skew = value }
        override fun clockOffsetMs() = offset
        override fun setClockOffsetMs(value: Long) { offset = value }
    }

    /** Trả lần lượt các kết quả cho trước; hết thì trả 200 COMPLETED. */
    private class ScriptedTransport(vararg results: TransportResult) : EventTransport {
        private val results = ArrayDeque(results.toList())
        val calls = mutableListOf<Triple<String, Map<String, String>, String>>()

        override fun post(url: String, headers: Map<String, String>, body: String): TransportResult {
            calls += Triple(url, headers, body)
            return results.removeFirstOrNull() ?: TransportResult(200, outcome = "COMPLETED")
        }
    }

    private val start = 1_760_600_000_000L
    private var clock = start
    private val text = "GD: +2,000VND ND: BTL7K3M4X"
    private val networkError = TransportResult(TransportResult.NETWORK_ERROR)
    private lateinit var store: MemoryStore

    private fun engine(transport: EventTransport) = ListenerEngine(store, transport) { clock }

    @Before
    fun setUp() {
        store = MemoryStore()
        clock = start
    }

    @Test
    fun `gửi ngay sự kiện hợp lệ, đúng URL, header và chữ ký`() {
        val transport = ScriptedTransport(TransportResult(200, outcome = "COMPLETED"))

        engine(transport).onNotification("com.mbmobile", text, start)

        val (url, headers, body) = transport.calls.single()
        assertEquals("https://api.test/api/v1/payments/bank-notifications", url)
        assertEquals(EventSigner.body("com.mbmobile", text, start), body)
        assertEquals("application/json", headers["Content-Type"])
        assertEquals("dev-1", headers["X-Device-Id"])
        assertEquals("1760600000", headers["X-Timestamp"])
        assertEquals(EventSigner.sign("secret-1", 1_760_600_000L, body), headers["X-Signature"])
        assertTrue(store.pending.isEmpty())
        assertEquals(LogEntry(start, "com.mbmobile", "BTL7K3M4X", "COMPLETED"), store.log.single())
    }

    @Test
    fun `tiền tố học từ server — mã mới được gửi và ghi đúng vào nhật ký`() {
        store.prefixes = setOf("SPM", "BTL")
        val transport = ScriptedTransport(TransportResult(200, outcome = "COMPLETED"))

        engine(transport).onNotification("com.mbmobile", "GD: +2,000VND ND: SPM7K3M4X", start)

        assertEquals(1, transport.calls.size)
        assertEquals("SPM7K3M4X", store.log.single().refCode)
    }

    @Test
    fun `nhật ký giữ userIds server trả về — cả khi thành công lẫn khi bị từ chối`() {
        val transport = ScriptedTransport(
            TransportResult(200, outcome = "COMPLETED", userIds = listOf("u-tra", "u-nhan")),
            TransportResult(409, errorCode = "NOT_OWNER", userIds = listOf("u-tra", "u-nhan")),
        )

        engine(transport).onNotification("com.mbmobile", text, start)
        engine(transport).onNotification("com.mbmobile", "GD: -2,000VND ND: BTL7K3M4X", start + 1)

        assertEquals(listOf(listOf("u-tra", "u-nhan"), listOf("u-tra", "u-nhan")), store.log.map { it.userIds })
    }

    @Test
    fun `gói ngoài whitelist bị bỏ qua hoàn toàn`() {
        val transport = ScriptedTransport()

        engine(transport).onNotification("com.zing.zalo", text, start)

        assertTrue(transport.calls.isEmpty())
        assertTrue(store.pending.isEmpty())
        assertNull(store.bankSeenAt)
    }

    @Test
    fun `thông báo ngân hàng không mang mã vẫn đánh dấu đã từng thấy, nhưng không gửi`() {
        val transport = ScriptedTransport()

        engine(transport).onNotification("com.mbmobile", "So du TK 0123: 5,230,000VND", start)

        assertEquals(start, store.bankSeenAt)
        assertTrue(transport.calls.isEmpty())
    }

    @Test
    fun `hứng mẫu giữ nguyên văn thông báo gói lạ nhưng không gửi đi`() {
        store.sampling = start + 60_000
        val transport = ScriptedTransport()

        engine(transport).onNotification("com.techcombank.bb.app", text, start)

        assertEquals(text, store.samples.single().text)
        assertTrue(transport.calls.isEmpty())
        assertTrue(store.pending.isEmpty())
    }

    @Test
    fun `cùng một thông báo tới hai lần khi mất mạng chỉ giữ một bản, lần hai chưa tới giờ thử lại`() {
        val transport = ScriptedTransport(networkError, networkError)
        val e = engine(transport)

        e.onNotification("com.mbmobile", text, start)
        e.onNotification("com.mbmobile", text, start)

        assertEquals(1, store.pending.single().attempts)
        assertEquals(1, transport.calls.size)
    }

    @Test
    fun `hỏng xong thì chờ giãn cách — chưa tới giờ không gửi, tới giờ thì gửi, force bỏ qua giờ chờ`() {
        val transport = ScriptedTransport(networkError, networkError)
        val e = engine(transport)
        e.onNotification("com.mbmobile", text, start)
        assertEquals(start + 60_000, store.pending.single().nextAttemptAt)

        clock = start + 30_000
        e.flush()
        assertEquals(1, transport.calls.size)

        e.flush(force = true)
        assertEquals(2, transport.calls.size)

        clock += ListenerEngine.backoffMs(2)
        e.flush()
        assertEquals(3, transport.calls.size)
        assertTrue(store.pending.isEmpty())
    }

    @Test
    fun `giãn cách 1, 2, 4 phút… nhân đôi, trần 60 phút`() {
        assertEquals(60_000L, ListenerEngine.backoffMs(1))
        assertEquals(120_000L, ListenerEngine.backoffMs(2))
        assertEquals(240_000L, ListenerEngine.backoffMs(3))
        assertEquals(1_920_000L, ListenerEngine.backoffMs(6))
        assertEquals(3_600_000L, ListenerEngine.backoffMs(7))
        assertEquals(3_600_000L, ListenerEngine.backoffMs(500))
    }

    @Test
    fun `đủ 10 lần thì nhắc một lần nhưng KHÔNG bỏ cuộc — server sống lại là gửi được`() {
        val transport = ScriptedTransport(*Array(10) { networkError })
        val e = engine(transport)

        e.onNotification("com.mbmobile", text, start)
        repeat(9) {
            clock += 3_600_000
            e.flush()
        }
        assertTrue(store.pending.single().needsAttention)
        assertEquals(10, store.pending.single().attempts)
        assertEquals(listOf("STILL_RETRYING"), store.log.map { it.result })

        clock += 3_600_000
        e.flush()
        assertEquals(11, transport.calls.size)
        assertTrue(store.pending.isEmpty())
        assertEquals("COMPLETED", store.log.last().result)
    }

    @Test
    fun `sự kiện cần chú ý xếp cuối lượt, không chặn sự kiện mới`() {
        store.pending = listOf(
            PendingEvent("fp-old", "com.mbmobile", "GD: +5,000VND ND: BTL8K3M4X", start, attempts = 12, needsAttention = true),
            PendingEvent("fp-new", "com.mbmobile", text, start),
        )
        val transport = ScriptedTransport(TransportResult(200, outcome = "COMPLETED"), networkError)

        engine(transport).flush()

        assertEquals(EventSigner.body("com.mbmobile", text, start), transport.calls.first().third)
        assertEquals(listOf("fp-old"), store.pending.map { it.fingerprint })
    }

    @Test
    fun `mã từ chối cuối cùng thì xoá khỏi hàng đợi và ghi lý do`() {
        for ((status, code) in listOf(400 to "BAD_REQUEST", 404 to "UNKNOWN_REF_CODE", 409 to "NOT_OWNER", 422 to "PARSE_FAILED")) {
            store = MemoryStore()

            engine(ScriptedTransport(TransportResult(status, errorCode = code))).onNotification("com.mbmobile", text, start)

            assertTrue(store.pending.isEmpty())
            assertEquals(code, store.log.single().result)
        }
    }

    @Test
    fun `401 danh tính thì giữ sự kiện, nhớ đúng lý do, ngừng gửi tới khi khôi phục`() {
        for (code in listOf("BAD_SIGNATURE", "UNKNOWN_DEVICE", "DEVICE_REVOKED")) {
            store = MemoryStore()
            val transport = ScriptedTransport(TransportResult(401, errorCode = code))
            val e = engine(transport)

            e.onNotification("com.mbmobile", text, start)
            e.flush(force = true)

            assertEquals(code, store.reason)
            assertEquals(1, store.pending.size)
            assertEquals(1, transport.calls.size)
        }
    }

    @Test
    fun `401 STALE có header Date thì bù giờ theo server, ký lại và gửi lại ngay`() {
        val serverTime = start + 7_200_000 // giờ máy chậm 2 tiếng
        val transport = ScriptedTransport(
            TransportResult(401, errorCode = "STALE_TIMESTAMP", serverTimeMs = serverTime),
            TransportResult(200, outcome = "COMPLETED"),
        )

        engine(transport).onNotification("com.mbmobile", text, start)

        assertEquals(7_200_000L, store.offset)
        val (_, retryHeaders, body) = transport.calls[1]
        assertEquals((serverTime / 1000).toString(), retryHeaders["X-Timestamp"])
        assertEquals(EventSigner.sign("secret-1", serverTime / 1000, body), retryHeaders["X-Signature"])
        assertTrue(store.pending.isEmpty())
        assertFalse(store.skew)
    }

    @Test
    fun `401 STALE không có header Date thì giữ sự kiện và báo lệch giờ`() {
        engine(ScriptedTransport(TransportResult(401, errorCode = "STALE_TIMESTAMP"))).onNotification("com.mbmobile", text, start)

        assertTrue(store.skew)
        assertNull(store.reason)
        assertEquals(1, store.pending.size)
    }

    @Test
    fun `chưa đăng ký thiết bị thì chỉ xếp hàng, không gửi`() {
        store.currentConfig = null
        val transport = ScriptedTransport()

        engine(transport).onNotification("com.mbmobile", text, start)

        assertEquals(1, store.pending.size)
        assertTrue(transport.calls.isEmpty())
    }

    @Test
    fun `lỗi mạng ở sự kiện đầu thì dừng cả lượt`() {
        store.pending = listOf(
            PendingEvent("fp-a", "com.mbmobile", text, start),
            PendingEvent("fp-b", "com.mbmobile", "GD: +5,000VND ND: BTL8K3M4X", start),
        )
        val transport = ScriptedTransport(networkError)

        engine(transport).flush()

        assertEquals(1, transport.calls.size)
        assertEquals(2, store.pending.size)
    }

    @Test
    fun `DUPLICATE không ghi nhật ký, gửi được thì xoá cờ lệch giờ`() {
        store.skew = true

        engine(ScriptedTransport(TransportResult(200, outcome = "DUPLICATE"))).onNotification("com.mbmobile", text, start)

        assertTrue(store.log.isEmpty())
        assertFalse(store.skew)
        assertTrue(store.pending.isEmpty())
    }
}
