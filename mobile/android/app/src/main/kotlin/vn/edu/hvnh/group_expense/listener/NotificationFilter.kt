package vn.edu.hvnh.group_expense.listener

/**
 * Bước 2–4 của chuỗi lọc (spec Mục 3.2). Không đụng lớp Android nào để test chạy trên JVM thường.
 * Lời hứa ở màn công bố dựa vào hàm này: chỉ thông báo mang mã tham chiếu mới được giữ lại.
 */
object NotificationFilter {
    /** Y hệt `backend/src/modules/payments/reference-code.ts` — Crockford base32, bỏ I, L, O, U. */
    val REFERENCE_CODE = Regex("""\bBTL[0-9A-HJKMNP-TV-Z]{6}\b""")

    /** Ngân hàng hay rút gọn EXTRA_TEXT, mã tham chiếu nằm ở đuôi nên ưu tiên BIG_TEXT. */
    fun pickText(bigText: CharSequence?, text: CharSequence?): String? =
        (bigText?.takeIf { it.isNotBlank() } ?: text?.takeIf { it.isNotBlank() })?.toString()

    /** Bước 3 (whitelist — tạm bỏ qua khi admin hứng mẫu) và bước 4 (mã tham chiếu — không bao giờ bỏ). */
    fun shouldKeep(pkg: String, text: String, whitelist: Set<String>, sampling: Boolean): Boolean =
        (pkg in whitelist || sampling) && REFERENCE_CODE.containsMatchIn(text)

    fun refCodeOf(text: String): String? = REFERENCE_CODE.find(text)?.value
}
