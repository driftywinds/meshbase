package com.dw.meshbase

import android.app.KeyguardManager
import android.app.RemoteInput
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import io.flutter.plugin.common.MethodChannel

// Only the explicit, app-private notification action reaches this receiver.
// A stale notification cannot start a new engine or send to a different radio.
class ReplyReceiver : BroadcastReceiver() {
    companion object {
        var channel: MethodChannel? = null
    }

    override fun onReceive(context: Context, intent: Intent) {
        val key = intent.getStringExtra("threadKey") ?: return
        val identity = intent.getStringExtra("replyIdentity") ?: return
        val text = RemoteInput.getResultsFromIntent(intent)?.getCharSequence("reply")?.toString() ?: return
        fun failed() = MessageNotifications.show(
            context, key,
            context.getString(R.string.notification_reply_failed),
            context.getString(R.string.notification_reply_failed_body)
        )
        val bridge = channel
        if (bridge == null || context.getSystemService(KeyguardManager::class.java).isDeviceLocked) {
            failed()
            return
        }
        val pending = goAsync()
        bridge.invokeMethod("reply", mapOf("threadKey" to key, "identity" to identity, "text" to text),
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    try {
                        if (result == true) MessageNotifications.cancel(context, key) else failed()
                    } finally {
                        pending.finish()
                    }
                }
                override fun error(code: String, message: String?, details: Any?) = success(false)
                override fun notImplemented() = success(false)
            })
    }
}
