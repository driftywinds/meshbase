package com.dw.meshbase

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings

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
        hidePreviews: Boolean = false,
        replyIdentity: String? = null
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
        val manager = context.getSystemService(NotificationManager::class.java)
        val custom = conversationId(threadKey)
        val channelId = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.getNotificationChannel(custom) != null) custom else CHANNEL_ID
        val publicBuilder = newBuilder(context, channelId)
        val builder = newBuilder(context, channelId)
        val publicTitle = context.getString(R.string.notification_new_message)
        val shownTitle = if (hidePreviews) publicTitle else title
        val shownBody = if (hidePreviews) context.getString(R.string.notification_preview_hidden) else body
        val publicVersion = publicBuilder
            .setContentTitle(publicTitle)
            .setContentText(context.getString(R.string.notification_public_body))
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
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !hidePreviews && replyIdentity != null) {
                    val reply = Intent(context, ReplyReceiver::class.java).apply {
                        putExtra("threadKey", threadKey)
                        putExtra("replyIdentity", replyIdentity)
                        data = Uri.parse("meshbase://reply/${Uri.encode(threadKey)}")
                    }
                    val mutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
                    val send = PendingIntent.getBroadcast(context, ID_BASE, reply,
                        PendingIntent.FLAG_CANCEL_CURRENT or PendingIntent.FLAG_ONE_SHOT or mutable)
                    val input = RemoteInput.Builder("reply")
                        .setLabel(context.getString(R.string.notification_reply_hint))
                        .build()
                    val label = context.getString(R.string.notification_reply)
                    addAction(Notification.Action.Builder(R.drawable.ic_stat_message, label, send)
                        .addRemoteInput(input).apply {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) setAuthenticationRequired(true)
                        }.build())
                }
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                    @Suppress("DEPRECATION")
                    setPriority(Notification.PRIORITY_HIGH)
                }
            }
            .build()

        context.getSystemService(NotificationManager::class.java)
            .notify(threadKey, ID_BASE, notification)
    }

    private fun conversationId(key: String) = "meshbase_conversation_" +
        java.util.UUID.nameUUIDFromBytes(key.toByteArray()).toString()

    fun configureSound(context: Context, key: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val id = conversationId(key)
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(
            id,
            context.getString(R.string.conversation_channel_name, id.takeLast(6)),
            NotificationManager.IMPORTANCE_HIGH
        ))
        context.startActivity(Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).apply {
            putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            putExtra(Settings.EXTRA_CHANNEL_ID, id)
        })
        return true
    }

    private fun newBuilder(context: Context, channelId: String): Notification.Builder =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channelId)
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
            context.getString(R.string.messages_channel_name),
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = context.getString(R.string.messages_channel_description)
            setShowBadge(true)
        }
        context.getSystemService(NotificationManager::class.java)
            .createNotificationChannel(channel)
    }
}
