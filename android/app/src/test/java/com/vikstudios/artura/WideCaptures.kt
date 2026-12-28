package com.vikstudios.artura

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.unit.dp
import androidx.test.core.app.ApplicationProvider
import com.github.takahirom.roborazzi.captureRoboImage
import com.vikstudios.artura.app.AppGraph
import com.vikstudios.artura.app.CoverHost
import com.vikstudios.artura.app.CoverLayer
import com.vikstudios.artura.app.LocalContent
import com.vikstudios.artura.app.LocalCoverHost
import com.vikstudios.artura.app.LocalPro
import com.vikstudios.artura.app.LocalUser
import com.vikstudios.artura.core.AType
import com.vikstudios.artura.core.Palette
import com.vikstudios.artura.games.GameHost
import com.vikstudios.artura.games.GameKind
import com.vikstudios.artura.learn.LessonPaywall
import com.vikstudios.artura.learn.LessonView
import com.vikstudios.artura.learn.QuizView
import com.vikstudios.artura.onboarding.AccountScreen
import com.vikstudios.artura.onboarding.OnboardingFlow
import com.vikstudios.artura.onboarding.PaywallScreen
import com.vikstudios.artura.review.ReviewDeck
import com.vikstudios.artura.review.ReviewSessionView
import com.vikstudios.artura.services.Analytics
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Captures on a tablet: headers from edge to edge, the rest in a column (android/captures/wide_*.png). */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w800dp-h1280dp-hdpi")
class WideCaptures {
    @get:Rule val rule = createComposeRule()

    private fun capture(name: String, content: @Composable () -> Unit) {
        AppGraph.init(ApplicationProvider.getApplicationContext())
        Analytics.disabled = true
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
                    CompositionLocalProvider(LocalTextStyle provides AType.body.copy(color = Palette.ink)) {
                        content()
                        CoverLayer(host)
                    }
                }
            }
        }
        rule.mainClock.advanceTimeBy(6000)
        rule.onRoot().captureRoboImage("../captures/wide_$name$captureSuffix.png")
    }

    /** The column of MainActivity. */
    @Composable private fun Onboarding(content: @Composable () -> Unit) =
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) { Box(Modifier.widthIn(max = 520.dp).fillMaxSize()) { content() } }

    private val painting get() = AppGraph.run { init(ApplicationProvider.getApplicationContext()); content.artwork("nuit")!! }

    @Test fun hello() = capture("hello") { Onboarding { OnboardingFlow() } }
    @Test fun account() = capture("account") { Onboarding { AccountScreen({}, {}) } }
    @Test fun lesson() = painting.let { capture("lesson") { LessonView(it, onBack = {}, onFinish = {}) } }
    @Test fun paywall() = capture("paywall") { PaywallScreen {} }
    @Test fun lessonPaywall() = capture("paywall_lesson") {
        LessonPaywall(AppGraph.content.artwork("nuit")!!, "The quiz is part of Artura Pro",
            "Test what you just read about The Starry Night, and remember it for good.", "Not now", 0, {}, {})
    }
    @Test fun quiz() = painting.let { capture("quiz") { QuizView(it, onBack = {}, onFinish = {}) } }
    @Test fun session() = painting.let {
        val all = AppGraph.content.artworks
        capture("session") { ReviewSessionView(ReviewDeck.daily(listOf(it), all)) {} }
    }
    @Test fun game() = capture("game") { GameHost(GameKind.TrueFalse) {} }
}
