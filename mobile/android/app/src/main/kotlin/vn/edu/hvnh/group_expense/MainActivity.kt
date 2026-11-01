package vn.edu.hvnh.group_expense

import android.content.ComponentName
import android.service.notification.NotificationListenerService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import vn.edu.hvnh.group_expense.listener.BankNotificationListener
import vn.edu.hvnh.group_expense.listener.ListenerBridge

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ListenerBridge.CHANNEL)
            .setMethodCallHandler(ListenerBridge(applicationContext))
        // Bẫy spec Mục 3.4: Android huỷ bind listener mỗi lần cài đè APK (kể cả `flutter run`).
        // Không xin bind lại thì listener chết im lặng từ lần cài thứ hai. requestRebind có từ API 24.
        if (ListenerBridge.isPermissionGranted(this)) {
            NotificationListenerService.requestRebind(ComponentName(this, BankNotificationListener::class.java))
        }
    }
}
