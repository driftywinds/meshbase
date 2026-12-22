package com.dw.meshbase

import android.app.Activity
import android.app.KeyguardManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var fieldResumed = false

    override fun onResume() {
        fieldResumed = true
        super.onResume()
    }

    override fun onPause() {
        // Release immediately even when Flutter is suspended or a platform
        // message from the previous frame is still in flight.
        fieldResumed = false
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        super.onPause()
    }

    private var notificationChannel: MethodChannel? = null
    private var launchCommand: Map<String,String>? = null
    private fun captureCommand(intent: Intent?) {
        if (intent == null) return
        when (intent.action) {
            "com.dw.meshbase.connect" -> launchCommand = mapOf("page" to "connect")
            "com.dw.meshbase.search" -> launchCommand = mapOf("page" to "search")
            "com.dw.meshbase.outbox" -> launchCommand = mapOf("page" to "outbox")
            Intent.ACTION_VIEW -> {
                val data = intent.data ?: return
                if (data.scheme != "meshbase" || data.host != "profile") return
                val link = data.toString()
                if (link.length > 1024) return
                launchCommand = mapOf("profile" to link)
            }
            Intent.ACTION_SEND -> {
                if (intent.type != "text/plain") return
                val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return
                if (text.isBlank() || text.length > 16384 || text.contains('\u0000')) return
                launchCommand = mapOf("share" to text)
            }
        }
    }

    private var pendingThreadKey: String? = null
    private var pendingAuth: MethodChannel.Result? = null

    private val documentSave = DocumentSave(this)

    companion object {
        private const val AUTH_REQUEST = 9001
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A notification can cold-start the app; keep its thread key until
        // Dart asks for it (before the first frame it has no navigator).
        if (savedInstanceState == null) captureCommand(intent)
        pendingThreadKey = intent?.getStringExtra("threadKey")
    }

    private fun openPage(address: String): Boolean = try {
        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(address)))
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        documentSave.register(flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.dw.meshbase/manual"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> {
                    val path = call.arguments as? String
                    if (path == null || !Regex("/([a-z-]+/[a-z-]+/)?").matches(path)) {
                        result.success(false)
                    } else {
                        result.success(openPage("https://meshbase.drifty.win" + path))
                    }
                }
                // Fixed address: the caller cannot choose where this goes.
                "openMapCopyright" ->
                    result.success(openPage("https://www.openstreetmap.org/copyright"))
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.dw.meshbase/field"
        ).setMethodCallHandler { call, result ->
            if (call.method != "keepScreenAwake") {
                result.notImplemented()
            } else {
                val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                if (fieldResumed && call.arguments == true) {
                    window.addFlags(flag)
                } else {
                    window.clearFlags(flag)
                }
                result.success(null)
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.dw.meshbase/link"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val intent = Intent(this, LinkService::class.java)
                    val name = call.argument<String>("name") ?: getString(R.string.link_default_radio_name)
                    intent.putExtra("name", name)
                    intent.putExtra(
                        "status",
                        call.argument<String>("status") ?: getString(R.string.link_connected, name)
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
                "systemAccent" -> result.success(
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S)
                        getColor(android.R.color.system_accent1_500) else null
                )
                "androidSdk" -> result.success(Build.VERSION.SDK_INT)
                else -> result.notImplemented()
            }
        }

        notificationChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.dw.meshbase/notify"
        ).apply {
            ReplyReceiver.channel = this
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "shareProfile" -> {
                        val link = call.argument<String>("link")
                        result.success(link != null && runCatching {
                            val send = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, link)
                            }
                            startActivity(Intent.createChooser(send, getString(R.string.share_tuning_profile)))
                            true
                        }.getOrDefault(false))
                    }
                    "sound" -> {
                        val key = call.argument<String>("threadKey")
                        result.success(key != null && runCatching {
                            MessageNotifications.configureSound(this@MainActivity, key)
                        }.getOrDefault(false))
                    }
                    "notify" -> {
                        val threadKey = call.argument<String>("threadKey")
                        if (threadKey == null) {
                            result.error("bad_args", "threadKey is required", null)
                            return@setMethodCallHandler
                        }
                        MessageNotifications.show(
                            this@MainActivity,
                            threadKey,
                            call.argument<String>("title") ?: getString(R.string.app_name),
                            call.argument<String>("body") ?: "",
                            call.argument<Boolean>("hidePreviews") ?: false,
                            call.argument<String>("replyIdentity")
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
                    "takeCommand" -> {
                        val command = launchCommand
                        launchCommand = null
                        result.success(command)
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

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.dw.meshbase/secure"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "protect" -> {
                    window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                "unprotect" -> {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                "authenticate" -> {
                    val keyguard = getSystemService(KeyguardManager::class.java)
                    if (keyguard == null || !keyguard.isDeviceSecure) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    if (pendingAuth != null) {
                        result.error("busy", getString(R.string.unlock_busy), null)
                        return@setMethodCallHandler
                    }
                    val reason = call.argument<String>("reason") ?: getString(R.string.unlock_prompt)
                    @Suppress("DEPRECATION")
                    val intent = keyguard.createConfirmDeviceCredentialIntent(
                        getString(R.string.app_name),
                        reason
                    )
                    if (intent == null) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    pendingAuth = result
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, AUTH_REQUEST)
                }
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        documentSave.handle(requestCode, resultCode, data)
        if (requestCode == AUTH_REQUEST) {
            val result = pendingAuth
            pendingAuth = null
            result?.success(resultCode == Activity.RESULT_OK)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureCommand(intent)
        if (launchCommand != null) {
            notificationChannel?.invokeMethod("commandReady", null)
            return
        }
        val threadKey = intent.getStringExtra("threadKey") ?: return
        pendingThreadKey = threadKey
        notificationChannel?.invokeMethod(
            "notificationTap",
            mapOf("threadKey" to threadKey)
        )
    }

    override fun onDestroy() {
        documentSave.dispose()
        // The BLE link lives in this activity's Flutter engine. When the
        // activity is finished (Back, swipe from recents), that engine goes
        // away; do not leave a foreground service claiming "Connected".
        if (isFinishing) {
            stopService(Intent(this, LinkService::class.java))
        }
        if (ReplyReceiver.channel === notificationChannel) ReplyReceiver.channel = null
        super.onDestroy()
    }
}
