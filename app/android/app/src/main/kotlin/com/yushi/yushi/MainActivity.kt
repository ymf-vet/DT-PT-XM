package com.yushi.yushi

import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yushi/uninstall")
            .setMethodCallHandler { call, result ->
                if (call.method != "uninstall") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val pkg = call.argument<String>("package") ?: applicationContext.packageName
                try {
                    // 跳到系统卸载确认界面（ACTION_DELETE 各版本都可用）
                    val intent = Intent(Intent.ACTION_DELETE, Uri.parse("package:$pkg"))
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    result.success("opened")
                } catch (e: Exception) {
                    result.error("unavailable", e.message, null)
                }
            }
    }
}
