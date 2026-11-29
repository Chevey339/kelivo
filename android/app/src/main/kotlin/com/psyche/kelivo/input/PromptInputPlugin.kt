package com.psyche.kelivo.input

import android.app.Activity
import android.content.Context
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputConnectionWrapper
import android.view.inputmethod.InputMethodManager
import android.widget.FrameLayout
import io.flutter.embedding.android.FlutterView
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Ordinary edits stay on the embedding's own InputConnectionAdaptor. */
internal class PromptInputPlugin(
    private val activity: Activity,
    messenger: BinaryMessenger,
    private val flutterView: () -> FlutterView?,
) {
    private val channel = MethodChannel(messenger, "kelivo/prompt_input")
    private val imm = activity.getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
    private var session: Long? = null
    private val host = object : View(activity) {
        init {
            isFocusable = true
            isFocusableInTouchMode = true
            importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        }
        override fun onCheckIsTextEditor() = session != null
        override fun checkInputConnectionProxy(view: View?) = session != null && view === flutterView()
        override fun dispatchKeyEvent(event: KeyEvent): Boolean =
            if (session != null) flutterView()?.dispatchKeyEvent(event) ?: super.dispatchKeyEvent(event)
            else super.dispatchKeyEvent(event)

        override fun onCreateInputConnection(info: EditorInfo): InputConnection? {
            val owner = session ?: return null
            val delegate = flutterView()?.onCreateInputConnection(info) ?: return null
            return PromptClipboardConnection(delegate, { session == owner }) { action ->
                channel.invokeMethod("action", mapOf("session" to owner, "action" to action))
            }
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            val id = (call.arguments as Number).toLong()
            when (call.method) {
                "show" -> {
                    if (flutterView()?.isAttachedToWindow != true) {
                        result.success(false)
                    } else {
                        if (host.parent == null) activity.addContentView(host, FrameLayout.LayoutParams(1, 1))
                        val restart = session != id || !host.hasFocus()
                        session = id
                        if (host.requestFocus()) {
                            if (restart) imm.restartInput(host)
                            imm.showSoftInput(host, InputMethodManager.SHOW_IMPLICIT)
                            result.success(true)
                        } else {
                            session = null
                            result.success(false)
                        }
                    }
                }
                "close" -> { if (session == id) release(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    private fun release() {
        session = null
        if (host.hasFocus()) {
            val view = flutterView()
            if (view != null) {
                view.requestFocus()
                imm.restartInput(view)
            } else {
                host.clearFocus()
            }
        }
    }

    fun dispose() {
        release()
        channel.setMethodCallHandler(null)
        (host.parent as? ViewGroup)?.removeView(host)
    }
}

internal class PromptClipboardConnection(
    target: InputConnection,
    private val current: () -> Boolean,
    private val dispatch: (String) -> Unit,
) : InputConnectionWrapper(target, false) {
    private var closed = false
    private var batchDepth = 0
    private var localSelectionInBatch = false

    override fun beginBatchEdit(): Boolean {
        batchDepth++
        return super.beginBatchEdit()
    }

    override fun endBatchEdit(): Boolean {
        if (batchDepth > 0 && --batchDepth == 0) localSelectionInBatch = false
        return super.endBatchEdit()
    }

    override fun setSelection(start: Int, end: Int): Boolean {
        val accepted = super.setSelection(start, end)
        if (accepted && batchDepth > 0) {
            // The embedding only publishes the new range after endBatchEdit.
            localSelectionInBatch = true
            if (!closed && current()) dispatch("localSelection")
        }
        return accepted
    }

    override fun closeConnection() {
        if (closed) return
        closed = true
        super.closeConnection()
    }

    override fun performContextMenuAction(id: Int): Boolean {
        if (closed || !current()) return false
        val action = when (id) {
            android.R.id.selectAll -> "selectAll"
            android.R.id.copy -> "copy"
            android.R.id.cut -> "cut"
            android.R.id.paste, android.R.id.pasteAsPlainText -> "paste"
            else -> return super.performContextMenuAction(id)
        }
        // An IME may select all and immediately commit replacement text in the
        // same native batch. Select the visible window synchronously as well.
        if (id == android.R.id.selectAll) {
            localSelectionInBatch = false
            super.performContextMenuAction(id)
        } else if (localSelectionInBatch) {
            return super.performContextMenuAction(id)
        }
        dispatch(action)
        return true
    }
}
