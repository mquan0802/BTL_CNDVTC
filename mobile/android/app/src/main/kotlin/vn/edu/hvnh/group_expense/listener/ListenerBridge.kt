package vn.edu.hvnh.group_expense.listener

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Cầu Dart ↔ Kotlin (spec Mục 3.0). Dart chỉ cài đặt và đọc để hiển thị — đường gửi có đúng một
 * bản, trong ListenerEngine. Việc đụng kho chạy trên luồng của listener để không bao giờ song song
 * với một lượt xả hàng đợi; kết quả trả về trên luồng chính như MethodChannel yêu cầu.
 */
class ListenerBridge(private val context: Context) : MethodChannel.MethodCallHandler {
    private val main = Handler(Looper.getMainLooper())
    private val store: SharedPrefsListenerStore get() = ListenerRuntime.store(context)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            // ACTION_NOTIFICATION_LISTENER_SETTINGS có từ API 22, minSdk là 24.
            "openPermissionSettings" -> open(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS), result)
            "openAppSettings" -> open(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null)),
                result,
            )
            in BACKGROUND_METHODS -> ListenerRuntime.executor.execute {
                val outcome = runCatching { work(call) }
                main.post { outcome.fold({ result.success(it) }, { result.error("LISTENER", it.message, null) }) }
            }
            else -> result.notImplemented()
        }
    }

    private fun open(intent: Intent, result: MethodChannel.Result) {
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        result.success(null)
    }

    private fun work(call: MethodCall): Any? = when (call.method) {
        "status" -> {
            val queue = store.queue()
            mapOf(
                "permissionGranted" to isPermissionGranted(context),
                "deviceId" to store.config()?.deviceId,
                "lastBankSeenAt" to store.lastBankSeenAt(),
                "pendingCount" to queue.count { !it.needsAttention },
                "attentionCount" to queue.count { it.needsAttention },
                "needsReRegister" to (store.reRegisterReason() != null),
                "reRegisterReason" to store.reRegisterReason(),
                "linkedUserIds" to store.linkedUserIds().toList(),
                "clockSkew" to store.clockSkew(),
                "channels" to store.channels().toList(),
                "samplingUntil" to store.samplingUntil(),
                "manufacturer" to Build.MANUFACTURER,
                "model" to Build.MODEL,
            )
        }
        "saveRegistration" -> {
            store.saveConfig(ListenerConfig(call.arg("baseUrl"), call.arg("deviceId"), call.arg("deviceSecret")))
            null
        }
        "clearRegistration" -> {
            store.clearConfig()
            null
        }
        "setWhitelist" -> {
            store.setWhitelist(call.arg<List<String>>("channels").toSet(), call.arg<List<String>>("packages").toSet())
            // Không có (server cũ chưa có endpoint, hoặc hỏi lỗi) thì giữ danh sách đã lưu.
            call.argument<List<String>>("refCodePrefixes")?.let { store.setRefCodePrefixes(it.toSet()) }
            null
        }
        "flush" -> {
            ListenerRuntime.engine(context).flush(force = call.argument<Boolean>("force") ?: false)
            null
        }
        "signLink" -> {
            // Bằng chứng "yêu cầu gắn tài khoản xuất phát từ máy giữ secret" (Mục 12.2) — ký trên
            // "link:<userId>" để chữ ký không dùng lại được cho tài khoản khác.
            val config = store.config() ?: throw IllegalStateException("Máy chưa đăng ký thiết bị")
            val userId = call.arg<String>("userId")
            val timestamp = (System.currentTimeMillis() + store.clockOffsetMs()) / 1000
            mapOf(
                "deviceId" to config.deviceId,
                "timestamp" to timestamp.toString(),
                "signature" to EventSigner.sign(config.deviceSecret, timestamp, "link:$userId"),
            )
        }
        "setLinkedUsers" -> {
            store.setLinkedUserIds(call.arg<List<String>>("userIds").toSet())
            null
        }
        "readLog" -> store.log().map {
            mapOf("at" to it.at, "pkg" to it.pkg, "refCode" to it.refCode, "result" to it.result, "userIds" to it.userIds)
        }
        "readPending" -> store.queue().map {
            mapOf(
                "fingerprint" to it.fingerprint,
                "pkg" to it.pkg,
                "postedAt" to it.postedAt,
                "attempts" to it.attempts,
                "needsAttention" to it.needsAttention,
                "refCode" to NotificationFilter.refCodeOf(it.rawText, store.refCodePrefixes()),
            )
        }
        "dropPending" -> {
            store.dropPending(call.arg("fingerprint"))
            null
        }
        "startSampling" -> {
            store.setSamplingUntil(System.currentTimeMillis() + call.arg<Int>("minutes") * 60_000L)
            null
        }
        "readSamples" -> store.samples().map { mapOf("at" to it.at, "pkg" to it.pkg, "text" to it.text) }
        "clearSamples" -> {
            store.clearSamples()
            null
        }
        else -> throw IllegalStateException("Không có method ${call.method}")
    }

    private fun <T> MethodCall.arg(name: String): T =
        argument<T>(name) ?: throw IllegalArgumentException("Thiếu tham số $name")

    companion object {
        const val CHANNEL = "vn.edu.hvnh.group_expense/bank_listener"

        private val BACKGROUND_METHODS = setOf(
            "status", "saveRegistration", "clearRegistration", "setWhitelist", "flush", "signLink", "setLinkedUsers",
            "readLog", "readPending", "dropPending", "startSampling", "readSamples", "clearSamples",
        )

        /**
         * Quyền THẬT, hỏi lại mỗi lần (spec Mục 9.5) — đọc thẳng danh sách listener đang bật trong
         * Settings.Secure, chính nguồn mà `NotificationManagerCompat.getEnabledListenerPackages` đọc.
         * Không dùng `NotificationManager.isNotificationListenerAccessGranted` vì nó cần API 27 (minSdk 24).
         */
        fun isPermissionGranted(context: Context): Boolean {
            val enabled = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners")
                ?: return false
            val me = ComponentName(context, BankNotificationListener::class.java)
            return enabled.split(':').any { ComponentName.unflattenFromString(it) == me }
        }
    }
}
