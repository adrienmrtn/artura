package com.vikstudios.artura

import android.content.Context
import android.content.Intent
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.test.core.app.ApplicationProvider
import com.github.takahirom.roborazzi.captureRoboImage
import com.vikstudios.artura.app.AppGraph
import com.vikstudios.artura.app.CoverHost
import com.vikstudios.artura.app.CoverLayer
import com.vikstudios.artura.app.LocalContent
import com.vikstudios.artura.app.LocalCoverHost
import com.vikstudios.artura.app.LocalPro
import com.vikstudios.artura.app.LocalUser
import com.vikstudios.artura.main.GamesView
import com.vikstudios.artura.main.LessonLink
import com.vikstudios.artura.main.LinkedLesson
import com.vikstudios.artura.services.Analytics
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** A tap on the widget opens the lesson of its artwork. */
@RunWith(RobolectricTestRunner::class)
class LessonLinkTest {
    @get:Rule val rule = createComposeRule()
    private val context: Context get() = ApplicationProvider.getApplicationContext()

    @Before fun start() {
        AppGraph.init(context)
        Analytics.disabled = true
        LessonLink.requested = null
        LessonLink.open.clear()
    }

    @After fun finish() { LessonLink.requested = null }

    @Test fun theIntentCarriesTheArtwork() {
        val tap = LessonLink.intent(context, "ruisdael-the-windmill-at-wijk-bij-duurstede")
        LessonLink.read(tap)
        assertEquals("ruisdael-the-windmill-at-wijk-bij-duurstede", LessonLink.requested)

        // An old tap, coming back from the recent apps, and the other ways to open the app.
        LessonLink.requested = null
        LessonLink.read(Intent(tap).addFlags(Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY))
        LessonLink.read(Intent(Intent.ACTION_MAIN))
        LessonLink.read(Intent(Intent.ACTION_VIEW, android.net.Uri.parse("rc-b8304c47be://redeem?token=x")))
        assertNull(LessonLink.requested)
    }

    @Test fun theLessonOpensOnceTheAppIsReady() {
        var ready by mutableStateOf(false)
        rule.mainClock.autoAdvance = false
        rule.setContent {
            val host = remember { CoverHost() }
            CompositionLocalProvider(
                LocalContent provides AppGraph.content,
                LocalUser provides AppGraph.user,
                LocalPro provides AppGraph.pro,
                LocalCoverHost provides host,
            ) {
                MaterialTheme(colorScheme = captureColorScheme()) {
                    GamesView()
                    LinkedLesson(ready)
                    CoverLayer(host)
                }
            }
        }
        fun after(change: () -> Unit) {
            rule.runOnUiThread { change(); Snapshot.sendApplyNotifications() }
            // Each step starts the next one: the request, the cover, its content.
            repeat(4) { rule.waitForIdle(); rule.mainClock.advanceTimeBy(500) }
        }
        after { LessonLink.requested = "perle" }
        assertEquals(emptyList<String>(), LessonLink.open.toList())
        after { ready = true }
        assertEquals(listOf("perle"), LessonLink.open.toList())
        rule.onRoot().captureRoboImage("../captures/main_widget_lesson$captureSuffix.png")
        // The same artwork again: the lesson being read stays. Another one: it takes its place.
        after { LessonLink.requested = "perle" }
        assertEquals(listOf("perle"), LessonLink.open.toList())
        after { LessonLink.requested = "nuit" }
        assertEquals(listOf("nuit"), LessonLink.open.toList())
        assertNull(LessonLink.requested)
    }
}
