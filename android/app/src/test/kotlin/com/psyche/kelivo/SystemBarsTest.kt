package com.psyche.kelivo

import android.app.Activity
import android.graphics.Color
import android.os.Build
import android.view.View
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsControllerCompat
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28, 29, 35], manifest = Config.NONE)
@Suppress("DEPRECATION")
class SystemBarsTest {
    @Test fun immersiveReadingAllowsTransientBarsAndRestoresNormalNavigation() {
        val host = Robolectric.buildActivity(Activity::class.java).setup()
        val window = host.get().window
        applyEdgeToEdgeSystemBars(window)
        val controller = WindowCompat.getInsetsController(window, window.decorView)
        val hiddenFlags = View.SYSTEM_UI_FLAG_FULLSCREEN or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION

        setImmersiveSystemBars(window, true)
        if (Build.VERSION.SDK_INT >= 30) {
            assertEquals(WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE, controller.systemBarsBehavior)
        } else {
            assertEquals(hiddenFlags, window.decorView.systemUiVisibility and hiddenFlags)
            assertTrue(window.decorView.systemUiVisibility and View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY != 0)
        }

        setImmersiveSystemBars(window, false)
        if (Build.VERSION.SDK_INT >= 30) {
            assertEquals(WindowInsetsControllerCompat.BEHAVIOR_DEFAULT, controller.systemBarsBehavior)
        } else {
            assertEquals(0, window.decorView.systemUiVisibility and (hiddenFlags or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY))
            assertTrue(window.decorView.systemUiVisibility and View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION != 0)
        }
        host.pause().stop().destroy()
    }

    @Test fun aNewWindowAndAResumedWindowBothDrawBehindTransparentBars() {
        val host = Robolectric.buildActivity(Activity::class.java).setup()
        val window = host.get().window
        repeat(2) {
            window.navigationBarColor = Color.WHITE
            window.navigationBarDividerColor = Color.GRAY
            window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
            if (Build.VERSION.SDK_INT >= 29) window.isNavigationBarContrastEnforced = true

            applyEdgeToEdgeSystemBars(window)

            assertEquals(Color.TRANSPARENT, window.navigationBarColor)
            assertEquals(Color.TRANSPARENT, window.navigationBarDividerColor)
            if (Build.VERSION.SDK_INT >= 29) assertFalse(window.isNavigationBarContrastEnforced)
            if (Build.VERSION.SDK_INT < 35) {
                val flags = window.decorView.systemUiVisibility
                assertTrue(flags and View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION != 0)
                assertTrue(flags and View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR != 0)
            }
            host.pause().stop().start().resume()
        }
        host.pause().stop().destroy()
    }
}
