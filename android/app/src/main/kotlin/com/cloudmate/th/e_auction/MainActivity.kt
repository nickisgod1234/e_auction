package com.cloudmate.th.e_auction

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity: local_auth (Face ID / ลายนิ้วมือ) ต้องใช้ FragmentActivity ในการเปิดหน้าสแกน
// FlutterFragmentActivity ก็เรียก configureFlutterEngine เหมือน FlutterActivity จึงลงทะเบียนช่องที่นี่ได้ตามเดิม
class MainActivity: FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // channel เดียวกับฝั่ง iOS ใช้เปิดหน้าตั้งค่าแจ้งเตือนของแอป (ข้อ N1)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "e_auction/push")
            .setMethodCallHandler { call, result ->
                if (call.method == "openNotificationSettings") {
                    if (openNotificationSettings()) {
                        result.success(null)
                    } else {
                        result.error("NO_SETTINGS", "เปิดหน้าตั้งค่าไม่ได้", null)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    /// เปิดหน้าตั้งค่าแจ้งเตือนของแอป (minSdk 30 มีหน้านี้เสมอ) ถ้าเครื่องบางยี่ห้อไม่มี ให้เปิดหน้าข้อมูลแอปแทน
    private fun openNotificationSettings(): Boolean {
        val notification = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        val appDetails = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
            .setData(Uri.fromParts("package", packageName, null))
        for (intent in listOf(notification, appDetails)) {
            try {
                startActivity(intent)
                return true
            } catch (e: ActivityNotFoundException) {
                // ลองตัวถัดไป
            }
        }
        return false
    }
}
