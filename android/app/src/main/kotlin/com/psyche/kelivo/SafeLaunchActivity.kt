package com.psyche.kelivo

import android.app.Activity
import android.app.ActivityManager
import android.content.ComponentName
import android.content.Intent
import android.os.Bundle

/** A static shortcut gets NEW_TASK | CLEAR_TASK. Keep those flags off the chat task. */
class SafeLaunchActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val app = application as KelivoApplication
        app.backgroundRuntime.discardPendingConversation()
        app.safeLaunch.request()
        val main = ComponentName(this, MainActivity::class.java)
        val tasks = getSystemService(ACTIVITY_SERVICE) as ActivityManager
        // Relaunching the singleTask MainActivity would close a picker above it.
        val resumed = try {
            tasks.appTasks.firstOrNull { it.taskInfo.baseIntent.component == main }
                ?.apply { moveToFront() }
        } catch (_: IllegalArgumentException) {
            // The user or system may have removed the task between lookup and use.
            null
        }
        if (resumed == null) {
            startActivity(Intent.makeMainActivity(main).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
        finish()
    }
}
