package com.psyche.kelivo.input

import android.app.Activity
import android.text.Selection
import android.view.View
import android.view.inputmethod.BaseInputConnection
import android.view.inputmethod.CursorAnchorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputMethodManager
import android.widget.FrameLayout
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadows.ShadowInputMethodManager
import java.nio.ByteBuffer

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "xxhdpi", shadows = [CursorAnchorPluginTest.RecordingIme::class])
class CursorAnchorPluginTest {
    @Implements(InputMethodManager::class)
    class RecordingIme : ShadowInputMethodManager() {
        companion object { val updates = mutableListOf<Pair<View, CursorAnchorInfo>>() }
        @Implementation fun updateCursorAnchorInfo(view: View, info: CursorAnchorInfo) {
            updates.add(view to info)
        }
    }

    private class Messenger : BinaryMessenger {
        lateinit var receiver: BinaryMessenger.BinaryMessageHandler
        lateinit var request: Map<*, *>
        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {
            receiver = handler!!
        }
        override fun send(channel: String, message: ByteBuffer?) = send(channel, message, null)
        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {
            message!!.flip()
            request = StandardMethodCodec.INSTANCE.decodeMethodCall(message).arguments as Map<*, *>
        }
        fun report(token: Any?, marker: List<Number>? = listOf(3.0, 6.0, 16.0, 1), selection: Int = 2) {
            val data = StandardMethodCodec.INSTANCE.encodeMethodCall(
                MethodCall("update", mapOf("request" to token, "marker" to marker, "selection" to listOf(selection, selection))))
            data.flip()
            receiver.onMessage(data) {}
        }
    }

    @Test fun reportsTheFlutterScreenPositionForTheServedHostAndRetiresSubscriptions() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val root = FrameLayout(activity)
        val rendered = View(activity)
        val host = View(activity).apply { isFocusableInTouchMode = true }
        root.addView(rendered, FrameLayout.LayoutParams(300, 200).apply { leftMargin = 31; topMargin = 53 })
        root.addView(host, FrameLayout.LayoutParams(1, 1))
        activity.setContentView(root)
        root.measure(View.MeasureSpec.makeMeasureSpec(400, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(400, View.MeasureSpec.EXACTLY))
        root.layout(0, 0, 400, 400)
        assertTrue(host.requestFocus())
        val messenger = Messenger()
        val plugin = CursorAnchorPlugin(messenger)
        val delegate = BaseInputConnection(host, true)
        delegate.commitText("ABC", 1)
        delegate.setComposingRegion(1, 3)
        Selection.setSelection(delegate.editable, 2)
        val connection = plugin.wrap(delegate, 15L, host, rendered, requireNotNull(delegate.editable)) { true }
        RecordingIme.updates.clear()
        assertTrue(connection.requestCursorUpdates(InputConnection.CURSOR_UPDATE_IMMEDIATE,
            InputConnection.CURSOR_UPDATE_FILTER_INSERTION_MARKER))
        val first = messenger.request["request"]
        messenger.report(first, selection = 1)
        assertTrue(RecordingIme.updates.isEmpty())
        messenger.report(first)
        messenger.report(first)
        val (served, info) = RecordingIme.updates.single()
        assertSame(host, served)
        assertEquals(2, info.selectionStart)
        assertEquals("BC", info.composingText.toString())
        val origin = IntArray(2).also { rendered.getLocationOnScreen(it) }
        val density = rendered.resources.displayMetrics.density
        val location = floatArrayOf(info.insertionMarkerHorizontal, info.insertionMarkerBottom)
        info.matrix.mapPoints(location)
        assertArrayEquals(floatArrayOf(origin[0] + 3 * density, origin[1] + 16 * density), location, 0.01f)

        assertTrue(connection.requestCursorUpdates(InputConnection.CURSOR_UPDATE_MONITOR))
        val monitor = messenger.request["request"]
        messenger.report(first)
        messenger.report(monitor)
        rendered.translationX = 25f
        rendered.viewTreeObserver.dispatchOnPreDraw()
        val moved = messenger.request["request"]
        assertNotEquals(monitor, moved)
        messenger.report(moved)
        val newLocation = floatArrayOf(3f, 16f)
        RecordingIme.updates.last().second.matrix.mapPoints(newLocation)
        assertEquals(location[0] + 25f, newLocation[0], 0.01f)
        messenger.report(moved, null)
        assertEquals(4, RecordingIme.updates.size)
        assertTrue(RecordingIme.updates.last().second.insertionMarkerHorizontal.isNaN())
        assertTrue(connection.requestCursorUpdates(0))
        messenger.report(monitor)
        assertFalse(connection.requestCursorUpdates(1 shl 19))
        assertTrue(connection.requestCursorUpdates(InputConnection.CURSOR_UPDATE_MONITOR))
        val closed = messenger.request["request"]
        connection.closeConnection()
        messenger.report(closed)
        assertFalse(connection.requestCursorUpdates(InputConnection.CURSOR_UPDATE_IMMEDIATE))
        assertEquals(4, RecordingIme.updates.size)
    }
}
