package vn.edu.hvnh.group_expense.listener

/**
 * Bước 2–4 của chuỗi lọc (spec Mục 3.2). Không đụng lớp Android nào để test chạy trên JVM thường.
 * Lời hứa ở màn công bố dựa vào hàm này: chỉ thông báo mang mã tham chiếu mới được giữ lại.
 */
object NotificationFilter {
    /** Máy chưa hỏi được server (vừa cài, đang ngoại tuyến) thì nhận tiền tố mặc định của hệ thống. */
    val DEFAULT_PREFIXES = setOf("BTL")

    /**
     * Mã = tiền tố + 6 ký tự Crockford base32 (bỏ I, L, O, U) — y hệt `backend/src/modules/payments/reference-code.ts`.
     * Tiền tố do server gửi xuống (GET /bank-rules/ref-code-prefixes), gồm cả tiền tố cũ để QR đã phát vẫn đối soát được.
     */
    fun referenceCodePattern(prefixes: Set<String>): Regex {
        // Rỗng thì `(?:)` sẽ khớp MỌI chuỗi 6 ký tự — không bao giờ để xảy ra.
        val effective = prefixes.ifEmpty { DEFAULT_PREFIXES }.sortedByDescending { it.length }
        return Regex("""\b(?:${effective.joinToString("|") { Regex.escape(it) }})[0-9A-HJKMNP-TV-Z]{6}\b""")
    }

    /** Ngân hàng hay rút gọn EXTRA_TEXT, mã tham chiếu nằm ở đuôi nên ưu tiên BIG_TEXT. */
    fun pickText(bigText: CharSequence?, text: CharSequence?): String? =
        (bigText?.takeIf { it.isNotBlank() } ?: text?.takeIf { it.isNotBlank() })?.toString()

    /** Bước 3 (whitelist — tạm bỏ qua khi admin hứng mẫu) và bước 4 (mã tham chiếu — không bao giờ bỏ). */
    fun shouldKeep(
        pkg: String,
        text: String,
        whitelist: Set<String>,
        sampling: Boolean,
        prefixes: Set<String> = DEFAULT_PREFIXES,
    ): Boolean = (pkg in whitelist || sampling) && referenceCodePattern(prefixes).containsMatchIn(text)

    fun refCodeOf(text: String, prefixes: Set<String> = DEFAULT_PREFIXES): String? =
        referenceCodePattern(prefixes).find(text)?.value
}
