package com.psyche.kelivo.input

import android.content.Context
import android.graphics.Matrix
import android.text.Editable
import android.text.Selection
import android.view.View
import android.view.ViewTreeObserver
import android.view.inputmethod.BaseInputConnection
import android.view.inputmethod.CursorAnchorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputConnectionWrapper
import android.view.inputmethod.InputMethodManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.function.BooleanSupplier

/** A single Android IME serves the focused editor in this engine. */
internal class CursorAnchorPlugin(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "kelivo/cursor_anchor")
    private var active: Connection? = null
    private var request = 0L

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "update") {
                val accepted = call.argument<Number>("request")?.toLong() == request &&
                    active?.publish(call.argument("marker"), call.argument("selection")) == true
                result.success(accepted)
            } else {
                result.notImplemented()
            }
        }
    }

    fun wrap(target: InputConnection, session: Any, host: View, flutterView: View,
             editable: Editable, current: BooleanSupplier): InputConnection =
        Connection(target, session, host, flutterView, editable, current)

    fun detach(host: View) {
        if (active?.host === host) stop()
    }

    private fun stop() {
        val previous = active ?: return
        previous.setMonitoring(false)
        active = null
        notify(previous.session, 0)
    }

    private fun notify(session: Any, mode: Int) {
        channel.invokeMethod("request", mapOf("session" to session, "request" to ++request, "mode" to mode))
    }

    private inner class Connection(
        target: InputConnection, val session: Any, val host: View, val flutterView: View,
        val editable: Editable, val current: BooleanSupplier,
    ) : InputConnectionWrapper(target, false), ViewTreeObserver.OnPreDrawListener {
        private var closed = false
        private var monitor = false
        private val origin = IntArray(2)
        private var density = 0f

        fun setMonitoring(enabled: Boolean) {
            if (monitor == enabled) return
            monitor = enabled
            if (enabled) {
                updateScreenTransform()
                flutterView.viewTreeObserver.addOnPreDrawListener(this)
            } else {
                flutterView.viewTreeObserver.removeOnPreDrawListener(this)
            }
        }

        private fun updateScreenTransform(): Boolean {
            val x = origin[0]
            val y = origin[1]
            val previousDensity = density
            flutterView.getLocationOnScreen(origin)
            density = flutterView.resources.displayMetrics.density
            return origin[0] != x || origin[1] != y || density != previousDensity
        }

        override fun onPreDraw(): Boolean {
            // Moving a freeform window can change screen coordinates without
            // moving any Flutter widget or producing a new Flutter frame.
            if (active === this && updateScreenTransform()) {
                notify(session, InputConnection.CURSOR_UPDATE_MONITOR)
            }
            return true
        }

        override fun requestCursorUpdates(mode: Int, filter: Int) = requestCursorUpdates(mode or filter)

        override fun requestCursorUpdates(mode: Int): Boolean {
            if (closed || !current.asBoolean || !host.hasFocus()) return false
            val updates = mode and (InputConnection.CURSOR_UPDATE_IMMEDIATE or InputConnection.CURSOR_UPDATE_MONITOR)
            val filters = mode xor updates
            val known = InputConnection.CURSOR_UPDATE_FILTER_INSERTION_MARKER or
                InputConnection.CURSOR_UPDATE_FILTER_EDITOR_BOUNDS or InputConnection.CURSOR_UPDATE_FILTER_CHARACTER_BOUNDS or
                InputConnection.CURSOR_UPDATE_FILTER_VISIBLE_LINE_BOUNDS or InputConnection.CURSOR_UPDATE_FILTER_TEXT_APPEARANCE
            if (filters and known.inv() != 0 ||
                (filters != 0 && filters and InputConnection.CURSOR_UPDATE_FILTER_INSERTION_MARKER == 0)) return false
            if (updates == 0) {
                if (active === this) stop()
                return true
            }
            if (active !== this) stop()
            active = this
            setMonitoring(updates and InputConnection.CURSOR_UPDATE_MONITOR != 0)
            notify(session, updates)
            return true
        }

        fun publish(marker: List<Number>?, selection: List<Int>?): Boolean {
            if (!current.asBoolean || !host.hasFocus() || !flutterView.isAttachedToWindow) {
                stop()
                return false
            }
            val base = Selection.getSelectionStart(editable)
            val extent = Selection.getSelectionEnd(editable)
            if (selection == null || selection[0] != base || selection[1] != extent) return false
            val builder = CursorAnchorInfo.Builder().setSelectionRange(base, extent)
            val start = BaseInputConnection.getComposingSpanStart(editable)
            val end = BaseInputConnection.getComposingSpanEnd(editable)
            if (start >= 0 && end > start) builder.setComposingText(start, editable.subSequence(start, end))
            if (marker != null) {
                // Flutter supplies logical pixels relative to the FlutterView, not the 1x1 IME host.
                updateScreenTransform()
                val matrix = Matrix().apply {
                    setScale(density, density)
                    postTranslate(origin[0].toFloat(), origin[1].toFloat())
                }
                builder.setMatrix(matrix)
                builder.setInsertionMarkerLocation(marker[0].toFloat(), marker[1].toFloat(),
                    Float.NaN, marker[2].toFloat(), marker[3].toInt())
            }
            val imm = host.context.getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
            imm.updateCursorAnchorInfo(host, builder.build())
            if (!monitor) active = null
            return true
        }

        override fun closeConnection() {
            closed = true
            if (active === this) stop()
            super.closeConnection()
        }
    }
}
