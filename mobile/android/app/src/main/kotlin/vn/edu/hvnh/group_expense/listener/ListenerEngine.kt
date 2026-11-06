package vn.edu.hvnh.group_expense.listener

import kotlin.math.min

data class ListenerConfig(val baseUrl: String, val deviceId: String, val deviceSecret: String)

data class PendingEvent(
    val fingerprint: String,
    val pkg: String,
    val rawText: String,
    val postedAt: Long,
    val attempts: Int = 0,
    val needsAttention: Boolean = false,
    /** Không thử lại trước mốc này (giãn cách, spec Mục 12.5). 0 = gửi được ngay. */
    val nextAttemptAt: Long = 0,
)

/** `userIds` = người trả và người nhận của thanh toán mang mã này — app chỉ hiện dòng cho đúng họ (Mục 12.2). */
data class LogEntry(
    val at: Long,
    val pkg: String,
    val refCode: String?,
    val result: String,
    val userIds: List<String> = emptyList(),
)

data class CapturedSample(val at: Long, val pkg: String, val text: String)

/** `serverTimeMs` lấy từ header `Date` của phản hồi — dùng để tự bù giờ lệch (Mục 12.3). */
data class TransportResult(
    val status: Int,
    val errorCode: String? = null,
    val outcome: String? = null,
    val serverTimeMs: Long? = null,
    val userIds: List<String> = emptyList(),
) {
    companion object {
        const val NETWORK_ERROR = -1
    }
}

fun interface EventTransport {
    fun post(url: String, headers: Map<String, String>, body: String): TransportResult
}

/** Thứ engine cần từ kho. Tách interface để test engine trên JVM thường, không cần SharedPreferences. */
interface ListenerStore {
    fun config(): ListenerConfig?
    fun whitelist(): Set<String>

    /** Tiền tố mã tham chiếu server gửi xuống (Mục 3.2); rỗng = chưa hỏi được, bộ lọc dùng mặc định. */
    fun refCodePrefixes(): Set<String>
    fun samplingUntil(): Long
    fun queue(): List<PendingEvent>
    fun saveQueue(events: List<PendingEvent>)
    fun appendLog(entry: LogEntry)
    fun appendSample(sample: CapturedSample)
    fun markBankSeen(at: Long)

    /** errorCode của 401 danh tính gần nhất (BAD_SIGNATURE / UNKNOWN_DEVICE / DEVICE_REVOKED); null = ổn. */
    fun reRegisterReason(): String?
    fun setReRegisterReason(reason: String?)
    fun setClockSkew(value: Boolean)

    /** Giờ server − giờ máy, học từ header `Date` (Mục 12.3). Mọi chữ ký cộng thêm độ lệch này. */
    fun clockOffsetMs(): Long
    fun setClockOffsetMs(value: Long)
}

/**
 * Đường gửi DUY NHẤT của hệ thống (spec Mục 3.3 cách D, Mục 3.5, Mục 12). Chạy trên một luồng
 * (`ListenerRuntime.executor`) nên không cần khoá.
 *
 * ponytail: giãn cách theo cấp số nhân, trần 60 phút, nhưng KHÔNG có bộ lập lịch — giãn cách chỉ
 * quyết định "dịp xả hàng này có thử sự kiện đó không". Không bao giờ bỏ cuộc (sửa QĐ-K, Mục 12.5).
 */
class ListenerEngine(
    private val store: ListenerStore,
    private val transport: EventTransport,
    private val now: () -> Long = System::currentTimeMillis,
) {
    fun onNotification(pkg: String, text: String, postedAt: Long) {
        val whitelist = store.whitelist()
        val whitelisted = pkg in whitelist
        // Spec Mục 9.5: mốc "máy này từng thấy thông báo ngân hàng" — tính cả thông báo không mang mã.
        if (whitelisted) store.markBankSeen(now())
        val sampling = store.samplingUntil() > now()
        if (!NotificationFilter.shouldKeep(pkg, text, whitelist, sampling, store.refCodePrefixes())) return
        if (sampling) store.appendSample(CapturedSample(now(), pkg, text))
        // Hứng mẫu chỉ để admin chép nguyên văn; gói ngoài whitelist không bao giờ được gửi đi.
        if (!whitelisted) return
        val fingerprint = EventSigner.fingerprint(pkg, text, postedAt)
        val queue = store.queue()
        // Khoá là fingerprint: thông báo bị quét lại lúc bind không sinh bản ghi thứ hai.
        if (queue.none { it.fingerprint == fingerprint }) {
            store.saveQueue(queue + PendingEvent(fingerprint, pkg, text, postedAt))
        }
        flush()
    }

    /** `force` = nút "Gửi lại ngay": bỏ qua giờ chờ giãn cách. */
    fun flush(force: Boolean = false) {
        val config = store.config() ?: return
        // Chờ Dart khôi phục danh tính (cấp lại khoá / đăng ký mới) — gửi tiếp chỉ thêm 401.
        if (store.reRegisterReason() != null) return
        val url = config.baseUrl.trimEnd('/') + "/payments/bank-notifications"
        val startedAt = now()
        var queue = store.queue()
        // Sự kiện hỏng kinh niên xếp cuối để không chặn sự kiện mới (sortedBy giữ nguyên thứ tự còn lại).
        val due = queue.filter { force || it.nextAttemptAt <= startedAt }.sortedBy { it.needsAttention }
        for (event in due) {
            var result = send(config, url, event)
            if (result.status == 401 && result.errorCode == "STALE_TIMESTAMP" && result.serverTimeMs != null) {
                // Mục 12.3: học giờ server rồi ký lại ngay một lần — lớp 2 vẫn so theo giờ server.
                store.setClockOffsetMs(result.serverTimeMs - now())
                result = send(config, url, event)
            }
            if (result.status in 200..299) {
                queue = queue - event
                store.setClockSkew(false)
                if (result.outcome != "DUPLICATE") log(event, result.outcome ?: "OK", result.userIds)
                continue
            }
            if (result.status in FINAL_REJECTIONS) {
                // 404/409: server đã có đường lui (Mục 6). 422: server giữ bản ghi cho admin (Mục 10.2).
                queue = queue - event
                log(event, result.errorCode ?: "HTTP_${result.status}", result.userIds)
                continue
            }
            if (result.status == 401) {
                // Giữ sự kiện. Giờ lệch mà không bù được thì báo người dùng; còn lại là danh tính —
                // ghi lý do để Dart biết tự khôi phục hay phải chờ người bấm (Mục 12.4).
                if (result.errorCode == "STALE_TIMESTAMP") {
                    store.setClockSkew(true)
                } else {
                    store.setReRegisterReason(result.errorCode ?: "BAD_SIGNATURE")
                }
                break
            }
            // 5xx hoặc mất mạng: giữ lại, hẹn giờ thử sau. Dừng cả lượt — sự kiện sau cũng sẽ hỏng y vậy.
            val attempts = event.attempts + 1
            val updated = event.copy(
                attempts = attempts,
                needsAttention = attempts >= MAX_ATTEMPTS,
                nextAttemptAt = now() + backoffMs(attempts),
            )
            queue = queue.map { if (it.fingerprint == event.fingerprint) updated else it }
            if (attempts == MAX_ATTEMPTS) log(event, "STILL_RETRYING")
            break
        }
        store.saveQueue(queue)
    }

    private fun send(config: ListenerConfig, url: String, event: PendingEvent): TransportResult {
        val body = EventSigner.body(event.pkg, event.rawText, event.postedAt)
        // Ký bằng giờ của CHÍNH lần gửi này (đã bù lệch): sự kiện nằm hàng đợi lâu cũng không thành STALE.
        val timestamp = (now() + store.clockOffsetMs()) / 1000
        return transport.post(
            url,
            mapOf(
                "Content-Type" to "application/json",
                "X-Device-Id" to config.deviceId,
                "X-Timestamp" to timestamp.toString(),
                "X-Signature" to EventSigner.sign(config.deviceSecret, timestamp, body),
            ),
            body,
        )
    }

    private fun log(event: PendingEvent, result: String, userIds: List<String> = emptyList()) =
        store.appendLog(
            LogEntry(now(), event.pkg, NotificationFilter.refCodeOf(event.rawText, store.refCodePrefixes()), result, userIds),
        )

    companion object {
        /** Mốc NHẮC người dùng (QĐ-K sửa ở Mục 12.5) — không phải mốc bỏ cuộc. */
        const val MAX_ATTEMPTS = 10
        private const val BASE_BACKOFF_MS = 60_000L
        private const val MAX_BACKOFF_MS = 3_600_000L
        private val FINAL_REJECTIONS = setOf(400, 404, 409, 422)

        /** 1, 2, 4, 8… phút sau lần hỏng thứ `attempts`, trần 60 phút. */
        fun backoffMs(attempts: Int): Long =
            min(BASE_BACKOFF_MS shl (attempts - 1).coerceIn(0, 6), MAX_BACKOFF_MS)
    }
}
