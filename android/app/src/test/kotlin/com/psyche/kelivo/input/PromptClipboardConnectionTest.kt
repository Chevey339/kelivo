package com.psyche.kelivo.input

import android.text.Selection
import android.view.View
import android.view.inputmethod.BaseInputConnection
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [30], manifest = Config.NONE)
class PromptClipboardConnectionTest {
    @Test fun clipboardUsesTheNativeRangeDuringAnUnpublishedSelectionBatch() {
        var copied = ""
        val target = object : BaseInputConnection(View(RuntimeEnvironment.getApplication()), true) {
            override fun performContextMenuAction(id: Int): Boolean {
                copied = getSelectedText(0).toString()
                if (id == android.R.id.cut) commitText("", 1)
                return true
            }
        }
        target.commitText("abcde", 1)
        val actions = mutableListOf<String>()
        val input = PromptClipboardConnection(target, { true }, actions::add)
        input.beginBatchEdit()
        input.setSelection(1, 4)
        assertTrue(input.performContextMenuAction(android.R.id.cut))
        input.endBatchEdit()
        assertEquals("bcd", copied)
        assertEquals("ae", target.editable.toString())
        assertEquals(listOf("localSelection"), actions)
        assertTrue(input.performContextMenuAction(android.R.id.paste))
        assertEquals("paste", actions.last())
    }

    @Test fun imeCommandsUseTheDocumentAndSelectTheNativeWindowBeforeABatchedReplacement() {
        val target = object : BaseInputConnection(View(RuntimeEnvironment.getApplication()), true) {
            override fun performContextMenuAction(id: Int): Boolean {
                assertEquals(android.R.id.selectAll, id)
                val text = editable!!
                Selection.setSelection(text, 0, text.length)
                return true
            }
        }
        target.commitText("visible window", 1)
        var current = true
        val actions = mutableListOf<String>()
        val input = PromptClipboardConnection(target, { current }, actions::add)
        input.beginBatchEdit()
        assertTrue(input.performContextMenuAction(android.R.id.selectAll))
        assertEquals(0, Selection.getSelectionStart(target.editable))
        assertTrue(input.commitText("replacement", 1))
        input.endBatchEdit()
        assertEquals("replacement", target.editable.toString())
        for (id in listOf(android.R.id.copy, android.R.id.cut, android.R.id.paste, android.R.id.pasteAsPlainText)) {
            assertTrue(input.performContextMenuAction(id))
        }
        assertEquals(listOf("selectAll", "copy", "cut", "paste", "paste"), actions)
        current = false
        assertFalse(input.performContextMenuAction(android.R.id.selectAll))
        current = true
        input.closeConnection()
        assertFalse(input.performContextMenuAction(android.R.id.cut))
        assertEquals(5, actions.size)
    }
}
