package com.psyche.kelivo

import android.app.Activity
import android.os.Build
import android.view.WindowInsets
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Lives with the shared engine, including when its activity is detached. */
class SafeLaunchShortcut {
    private lateinit var channel: MethodChannel
    private var pending = false
    private var ready = false
    private var recoveryBack = false
    private var activity: Activity? = null
    private var unregisterBack: (() -> Unit)? = null

    fun request() {
        if (ready) channel.invokeMethod("show", null) else pending = true
    }

    fun configure(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "app.safe_launch")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "takeInitial" -> {
                    ready = true
                    setRecoveryBack(false)
                    result.success(pending)
                    pending = false
                }
                "setRecoveryBack" -> {
                    setRecoveryBack(call.arguments == true)
                    result.success(null)
                }
                "background" -> {
                    activity?.moveTaskToBack(true)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun attach(activity: Activity) {
        this.activity = activity
        updateBackCallback()
    }

    fun detach(activity: Activity) {
        if (this.activity !== activity) return
        this.activity = null
        updateBackCallback()
    }

    private fun setRecoveryBack(enabled: Boolean) {
        if (recoveryBack == enabled) return
        recoveryBack = enabled
        updateBackCallback()
    }

    fun handleBack(): Boolean {
        if (!recoveryBack) return false
        channel.invokeMethod("back", null)
        return true
    }

    private fun updateBackCallback() {
        unregisterBack?.invoke()
        unregisterBack = null
        val host = activity ?: return
        if (!recoveryBack || Build.VERSION.SDK_INT < 33) return
        // Only while the recovery navigator covers the ordinary navigator.
        val dispatcher = host.onBackInvokedDispatcher
        val callback = OnBackInvokedCallback {
            val target = host.window
            if (target.decorView.rootWindowInsets?.isVisible(WindowInsets.Type.ime()) == true) {
                target.insetsController?.hide(WindowInsets.Type.ime())
            } else {
                handleBack()
            }
        }
        dispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_OVERLAY, callback)
        unregisterBack = { dispatcher.unregisterOnBackInvokedCallback(callback) }
    }
}
