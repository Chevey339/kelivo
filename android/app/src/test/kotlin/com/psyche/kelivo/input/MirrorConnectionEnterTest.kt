package com.psyche.kelivo.input

import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import io.flutter.plugin.common.BinaryMessenger
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.nio.ByteBuffer

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [30], manifest = Config.NONE)
class MirrorConnectionEnterTest {
    @Test fun returnKeyAndImeActionFollowTheActiveEditorConfiguration() {
        val context = RuntimeEnvironment.getApplication()
        val messenger = object : BinaryMessenger {
            override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {}
            override fun send(channel: String, message: ByteBuffer?) {}
            override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {}
        }
        val plugin = NativeMessageInputPlugin(context, messenger, CursorAnchorPlugin(messenger))
        val document = MirrorConnection(View(context), "draft", "ab", 1, 1) {}
        val actions = mutableListOf<Int>()
        document.interactionSink = java.util.function.Consumer { actions.add(it["action"] as Int) }
        fun configure(action: String) {
            plugin.configure(document, mapOf(
                "inputAction" to "TextInputAction.$action",
                "inputType" to mapOf("name" to "TextInputType.multiline"),
                "textCapitalization" to "TextCapitalization.none",
            ))
        }
        fun pressEnter() {
            for (action in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) {
                assertTrue(document.sendKeyEvent(KeyEvent(action, KeyEvent.KEYCODE_ENTER)))
            }
        }

        configure("newline")
        pressEnter()
        assertEquals("a\nb", document.editable.toString())
        assertTrue(actions.isEmpty())

        configure("send")
        pressEnter()
        assertTrue(document.performEditorAction(EditorInfo.IME_ACTION_SEND))
        assertEquals(listOf(EditorInfo.IME_ACTION_SEND, EditorInfo.IME_ACTION_SEND), actions)
        assertEquals("a\nb", document.editable.toString())

        configure("newline")
        // An IME can still deliver the previous action after the setting changes.
        assertTrue(document.performEditorAction(EditorInfo.IME_ACTION_SEND))
        assertEquals("a\n\nb", document.editable.toString())
        assertEquals(2, actions.size)
    }
}
