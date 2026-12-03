package com.psyche.kelivo

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.nio.ByteBuffer

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], manifest = Config.NONE)
class SafeLaunchShortcutTest {
    private class Messenger : BinaryMessenger {
        val sent = mutableListOf<String>()
        private lateinit var handler: BinaryMessenger.BinaryMessageHandler
        private val codec = StandardMethodCodec.INSTANCE

        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {
            assertEquals("app.safe_launch", channel)
            this.handler = requireNotNull(handler)
        }

        override fun send(channel: String, message: ByteBuffer?) = send(channel, message, null)
        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {
            sent += codec.decodeMethodCall(requireNotNull(message).apply { flip() }).method
        }

        fun call(method: String, argument: Any? = null): Any? {
            var result: Any? = null
            handler.onMessage(codec.encodeMethodCall(MethodCall(method, argument)).apply { flip() }) {
                result = codec.decodeEnvelope(requireNotNull(it).apply { flip() })
            }
            return result
        }
    }

    @Test fun coldShortcutArrivesBeforeEngineAndWarmShortcutUsesSameChannelWithoutAnActivity() {
        val shortcut = SafeLaunchShortcut()
        shortcut.request()
        val messenger = Messenger()
        shortcut.configure(messenger)
        shortcut.request()
        assertEquals(true, messenger.call("takeInitial"))
        assertEquals(false, messenger.call("takeInitial"))
        assertTrue(messenger.sent.isEmpty())
        shortcut.request()
        assertEquals(listOf("show"), messenger.sent)
    }

    @Test fun ordinaryStartupAndBackOutsideRecoveryPassThrough() {
        val shortcut = SafeLaunchShortcut()
        val messenger = Messenger()
        shortcut.configure(messenger)
        assertEquals(false, messenger.call("takeInitial"))
        assertFalse(shortcut.handleBack())
        messenger.call("setRecoveryBack", true)
        assertTrue(shortcut.handleBack())
        messenger.call("setRecoveryBack", false)
        assertFalse(shortcut.handleBack())
        assertEquals(listOf("back"), messenger.sent)
    }

    @Test fun draftInputWaitsForTheNewComposerAcrossColdStartupAndRepeatedShortcuts() {
        val shortcut = SafeLaunchShortcut()
        val messenger = Messenger()
        assertFalse(shortcut.deferText("ordinary"))
        shortcut.request()
        assertTrue(shortcut.deferText("first "))
        shortcut.configure(messenger)
        assertEquals(true, messenger.call("takeInitial"))
        shortcut.request()
        assertTrue(shortcut.deferShare("new-file"))
        assertTrue(shortcut.deferText("second"))
        assertEquals(
            mapOf("text" to "first second", "shareIds" to listOf("new-file")),
            messenger.call("takeDraftInput"),
        )
        assertNull(messenger.call("takeDraftInput"))
        assertFalse(shortcut.deferShare("later"))
        assertFalse(shortcut.deferText("later"))
    }
}
