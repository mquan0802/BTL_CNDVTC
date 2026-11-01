package vn.edu.hvnh.group_expense.listener

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/** Một luồng duy nhất cho mọi việc của listener — engine và kho không bao giờ chạy song song nên không cần khoá. */
object ListenerRuntime {
    val executor: ExecutorService = Executors.newSingleThreadExecutor()

    @Volatile
    private var store: SharedPrefsListenerStore? = null

    fun store(context: Context): SharedPrefsListenerStore =
        store ?: synchronized(this) {
            store ?: SharedPrefsListenerStore(context.applicationContext).also { store = it }
        }

    fun engine(context: Context) = ListenerEngine(store(context), HttpEventTransport)
}

/**
 * Spec Mục 3.1–3.3. Chạy cả khi engine Dart đã chết: Android tự dựng lại tiến trình để giao thông
 * báo cho listener, và Kotlin tự ký, tự gửi.
 */
class BankNotificationListener : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification) = handle(sbn)

    override fun onListenerConnected() {
        // Lưới an toàn (spec Mục 3.3): mỗi lần được bind — tiến trình khởi động lại, ROM thả tiến
        // trình ra sau khi dọn nền — quét lại mọi thông báo còn hiện để không lỡ cái đến lúc mất bind.
        // ponytail: quét toàn bộ activeNotifications mỗi lần bind, không nhớ "đã quét tới đâu".
        // Danh sách thông báo đang hiện hiếm khi quá vài chục cái, bộ lọc mã tham chiếu loại gần hết
        // ngay dòng đầu, và cái đã gửi rồi thì server trả DUPLICATE.
        val active = runCatching { activeNotifications }.getOrNull() ?: return
        active.forEach(::handle)
    }

    private fun handle(sbn: StatusBarNotification) {
        val notification = sbn.notification
        // Bước 1: thông báo thường trú và thông báo gộp nhóm không mang nội dung giao dịch.
        if (sbn.isOngoing || (notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
        // Bước 2.
        val text = NotificationFilter.pickText(
            notification.extras.getCharSequence(Notification.EXTRA_BIG_TEXT),
            notification.extras.getCharSequence(Notification.EXTRA_TEXT),
        ) ?: return
        val pkg = sbn.packageName
        val postedAt = sbn.postTime
        val app = applicationContext
        // Bước 3–4 và việc gửi chạy trong engine, trên luồng riêng — không chặn luồng chính.
        ListenerRuntime.executor.execute { ListenerRuntime.engine(app).onNotification(pkg, text, postedAt) }
    }
}
