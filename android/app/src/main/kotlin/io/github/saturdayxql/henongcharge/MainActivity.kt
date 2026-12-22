package io.github.saturdayxql.henongcharge

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var updates: AppUpdateBridge? = null
    private var settingsChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        updates = AppUpdateBridge(this, messenger)
        settingsChannel = MethodChannel(messenger, "henongcharge/app_settings").apply {
            setMethodCallHandler { call, result ->
                val preferences = getSharedPreferences("charge_ui", MODE_PRIVATE)
                when (call.method) {
                    "getAreas" -> result.success(preferences.getString("areas", null))
                    "saveAreas" -> {
                        val areas = call.arguments as? String
                        if (areas != null && preferences.edit().putString("areas", areas).commit()) {
                            result.success(null)
                        } else {
                            result.error("AREA_SAVE_FAILED", "无法保存区域设置", null)
                        }
                    }
                    "openProject" -> {
                        val project = Uri.parse("https://github.com/saturdayxql/hnd-charge-app")
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, project))
                            result.success(null)
                        } catch (_: ActivityNotFoundException) {
                            result.error("NO_BROWSER", "找不到可用的浏览器", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onDestroy() {
        settingsChannel?.setMethodCallHandler(null)
        settingsChannel = null
        updates?.close()
        updates = null
        super.onDestroy()
    }
}
