package com.dw.meshbase

import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var notificationChannel: MethodChannel? = null
    private var pendingThreadKey: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A notification can cold-start the app; keep its thread key until
        // Dart asks for it (before the first frame it has no navigator).
        pendingThreadKey = intent?.getStringExtra("threadKey")
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.dw.meshbase/link"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val intent = Intent(this, LinkService::class.java)
                    val name = call.argument<String>("name") ?: "radio"
                    intent.putExtra("name", name)
                    intent.putExtra(
                        "status",
                        call.argument<String>("status") ?: "Connected to $name"
                    )
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                    result.success(null)
                }
                "stop" -> {
                    stopService(Intent(this, LinkService::class.java))
                    result.success(null)
                }
                "androidSdk" -> result.success(Build.VERSION.SDK_INT)
                else -> result.notImplemented()
            }
        }

        notificationChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.dw.meshbase/notify"
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "notify" -> {
                        val threadKey = call.argument<String>("threadKey")
                        if (threadKey == null) {
                            result.error("bad_args", "threadKey is required", null)
                            return@setMethodCallHandler
                        }
                        MessageNotifications.show(
                            this@MainActivity,
                            threadKey,
                            call.argument<String>("title") ?: "Meshbase",
                            call.argument<String>("body") ?: ""
                        )
                        result.success(null)
                    }
                    "cancel" -> {
                        val threadKey = call.argument<String>("threadKey")
                        if (threadKey == null) {
                            result.error("bad_args", "threadKey is required", null)
                            return@setMethodCallHandler
                        }
                        MessageNotifications.cancel(this@MainActivity, threadKey)
                        result.success(null)
                    }
                    "getLaunchThread" -> {
                        val key = pendingThreadKey
                        pendingThreadKey = null
                        result.success(key)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val threadKey = intent.getStringExtra("threadKey") ?: return
        pendingThreadKey = threadKey
        notificationChannel?.invokeMethod(
            "notificationTap",
            mapOf("threadKey" to threadKey)
        )
    }

    override fun onDestroy() {
        // The BLE link lives in this activity's Flutter engine. When the
        // activity is finished (Back, swipe from recents), that engine goes
        // away; do not leave a foreground service claiming "Connected".
        if (isFinishing) {
            stopService(Intent(this, LinkService::class.java))
        }
        super.onDestroy()
    }
}
