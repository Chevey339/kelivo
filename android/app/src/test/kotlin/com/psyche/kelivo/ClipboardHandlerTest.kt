package com.psyche.kelivo

import android.content.ClipDescription
import android.content.ClipboardManager
import android.os.Build
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24, 33, 36], manifest = Config.NONE)
class ClipboardHandlerTest {
    @Test fun copiesFullTextWithSensitiveFlagAndReportsSystemFeedback() {
        val app = RuntimeEnvironment.getApplication()
        val key = "sk-fake-1234"
        var feedback: Any? = null
        ClipboardHandler(app).onMethodCall(MethodCall("setSensitiveText", key), object : MethodChannel.Result {
            override fun success(result: Any?) { feedback = result }
            override fun error(code: String, message: String?, details: Any?) = error(code)
            override fun notImplemented() = error("Method not registered")
        })
        val clip = checkNotNull(app.getSystemService(ClipboardManager::class.java)?.primaryClip)
        assertEquals(key, clip.getItemAt(0).text.toString())
        assertTrue(clip.description.extras!!.getBoolean(ClipDescription.EXTRA_IS_SENSITIVE))
        assertEquals(Build.VERSION.SDK_INT >= 33, feedback)
    }
}
