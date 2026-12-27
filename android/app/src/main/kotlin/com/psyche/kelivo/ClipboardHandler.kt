package com.psyche.kelivo

import android.app.Application
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.os.Build
import android.os.PersistableBundle
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

internal class ClipboardHandler(private val app: Application) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "setSensitiveText") {
            result.notImplemented()
            return
        }
        try {
            val clipboard = checkNotNull(app.getSystemService(ClipboardManager::class.java))
            val clip = ClipData.newPlainText("", call.arguments as String)
            clip.description.extras = PersistableBundle().apply {
                putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
            }
            clipboard.setPrimaryClip(clip)
        } catch (_: RuntimeException) {
            result.error("clipboard", "Could not copy text", null)
            return
        }
        // Android 13 and later show their own redacted copy confirmation.
        result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
    }
}
