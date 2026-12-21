package com.dw.meshbase

import android.app.Activity
import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** One user-chosen document at a time. No storage permission or retained URI. */
class DocumentSave(private val activity: Activity) {
    private class Request(val bytes: ByteArray, val result: MethodChannel.Result)

    private var pending: Request? = null
    private var writing = false
    private val main = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "com.dw.meshbase/document").setMethodCallHandler { call, result ->
            if (call.method != "save") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (pending != null) {
                result.error("busy", activity.getString(R.string.document_busy), null)
                return@setMethodCallHandler
            }
            val bytes = call.argument<ByteArray>("bytes")
            val mime = call.argument<String>("mime")
            val name = call.argument<String>("name")
            if (bytes == null || mime.isNullOrBlank() || name.isNullOrBlank()) {
                result.error("invalid", activity.getString(R.string.document_invalid), null)
                return@setMethodCallHandler
            }
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = mime
                putExtra(Intent.EXTRA_TITLE, name)
            }
            pending = Request(bytes, result)
            try {
                @Suppress("DEPRECATION")
                activity.startActivityForResult(intent, SAVE_REQUEST)
            } catch (_: Exception) {
                finish(false)
            }
        }
    }

    fun handle(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE_REQUEST || writing) return
        val request = pending ?: return
        if (resultCode == Activity.RESULT_CANCELED) {
            pending = null
            request.result.success(false)
            return
        }
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || uri.scheme != "content") {
            finish(false)
            return
        }
        writing = true
        val resolver = activity.applicationContext.contentResolver
        Thread {
            val success = try {
                val stream = checkNotNull(resolver.openOutputStream(uri, "wt"))
                stream.use { it.write(request.bytes) }
                true
            } catch (_: Exception) {
                false
            }
            main.post {
                if (pending === request) finish(success)
            }
        }.start()
    }

    fun dispose() = finish(false)

    private fun finish(success: Boolean) {
        val request = pending ?: return
        pending = null
        writing = false
        if (success) request.result.success(true)
        else request.result.error("write_failed", activity.getString(R.string.document_write_failed), null)
    }

    companion object {
        private const val SAVE_REQUEST = 9002
    }
}
