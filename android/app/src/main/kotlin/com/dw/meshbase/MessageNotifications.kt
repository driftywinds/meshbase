package com.dw.meshbase

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build

/**
 * One notification per conversation. The radio keeps no history and the app
 * only knows a frame arrived; the notification therefore carries the thread
 * key, a title and the message text, nothing about delivery or identity.
 */
object MessageNotifications {
    private const val CHANNEL_ID = "meshbase_messages"
    private const val ID_BASE = 2000

    fun show(context: Context, threadKey: String, title: String, body: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ensureChannel(context)

        val launch = Intent(context, MainActivity::class.java).apply {
            putExtra("threadKey", threadKey)
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pending = PendingIntent.getActivity(
            context,
            idFor(threadKey),
            launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val notification = builder
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setSmallIcon(R.drawable.ic_stat_message)
            .setContentIntent(pending)
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setGroup("meshbase_messages")
            .setShowWhen(true)
            .setWhen(System.currentTimeMillis())
            .apply {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                    @Suppress("DEPRECATION")
                    setPriority(Notification.PRIORITY_HIGH)
                }
            }
            .build()

        context.getSystemService(NotificationManager::class.java)
            .notify(idFor(threadKey), notification)
    }

    fun cancel(context: Context, threadKey: String) {
        context.getSystemService(NotificationManager::class.java)
            .cancel(idFor(threadKey))
    }

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Messages",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Messages received through the MeshCore radio"
            setShowBadge(true)
        }
        context.getSystemService(NotificationManager::class.java)
            .createNotificationChannel(channel)
    }

    /** Stable per-thread id, kept away from the foreground-service id 1001. */
    private fun idFor(threadKey: String): Int =
        ID_BASE + (threadKey.hashCode() and 0x3FFFFF) % 100000
}
