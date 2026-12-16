package com.dw.meshbase

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build

/**
 * One notification per conversation. The radio keeps no history and the app
 * only knows a frame arrived; the notification therefore carries the thread
 * key, a title and the message text, nothing about delivery or identity.
 */
object MessageNotifications {
    private const val CHANNEL_ID = "meshbase_messages"
    private const val ID_BASE = 2000

    fun show(
        context: Context,
        threadKey: String,
        title: String,
        body: String,
        hidePreviews: Boolean = false
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ensureChannel(context)

        val launch = Intent(context, MainActivity::class.java).apply {
            putExtra("threadKey", threadKey)
            data = Uri.parse("meshbase://thread/${Uri.encode(threadKey)}")
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pending = PendingIntent.getActivity(
            context,
            ID_BASE,
            launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // Use separate builders: Notification.Builder reuses its Notification
        // instance, so building the public version and the private version from
        // the same builder makes publicVersion point at itself. Android then
        // recurses in Notification.cloneInto until StackOverflowError.
        val publicBuilder = newBuilder(context)
        val builder = newBuilder(context)
        val shownTitle = if (hidePreviews) "New message" else title
        val shownBody = if (hidePreviews) "Message preview hidden." else body
        val publicVersion = publicBuilder
            .setContentTitle("New message")
            .setContentText("Open Meshbase to read it.")
            .setSmallIcon(R.drawable.ic_stat_message)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .build()
        val notification = builder
            .setContentTitle(shownTitle)
            .setContentText(shownBody)
            .setStyle(Notification.BigTextStyle().bigText(shownBody))
            .setSmallIcon(R.drawable.ic_stat_message)
            .setContentIntent(pending)
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setGroup("meshbase_messages")
            .setShowWhen(true)
            .setWhen(System.currentTimeMillis())
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion)
            .apply {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                    @Suppress("DEPRECATION")
                    setPriority(Notification.PRIORITY_HIGH)
                }
            }
            .build()

        context.getSystemService(NotificationManager::class.java)
            .notify(threadKey, ID_BASE, notification)
    }

    private fun newBuilder(context: Context): Notification.Builder =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }

    fun cancel(context: Context, threadKey: String) {
        context.getSystemService(NotificationManager::class.java)
            .cancel(threadKey, ID_BASE)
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
}
