package com.vikstudios.artura

import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performClick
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
import com.vikstudios.artura.core.AppLanguage
import com.vikstudios.artura.core.Palette
import com.vikstudios.artura.main.PromoOfferScreen
import com.vikstudios.artura.games.GameHost
import com.vikstudios.artura.games.GameKind
import com.vikstudios.artura.learn.LessonPaywall
import com.vikstudios.artura.learn.QuizView
import com.vikstudios.artura.onboarding.AccountScreen
import com.vikstudios.artura.onboarding.DailyScreen
import com.vikstudios.artura.onboarding.ExitOfferSheet
import com.vikstudios.artura.onboarding.PaywallScreen
import com.vikstudios.artura.onboarding.GiftScreen
import com.vikstudios.artura.onboarding.TrialNotifScreen
import com.vikstudios.artura.onboarding.TrialScreen
import com.vikstudios.artura.onboarding.TrialTimelineScreen
import com.vikstudios.artura.services.Analytics
import com.vikstudios.artura.services.ProStore
import com.vikstudios.artura.services.PromoCampaign
import com.vikstudios.artura.services.PromoPresentation
import com.vikstudios.artura.services.PromoTrigger
import com.vikstudios.artura.services.TrialOffer
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/** The smallest phones, with ordinary and large text: the buttons must always be in sight (android/captures/small_*.png). */
@RunWith(ParameterizedRobolectricTestRunner::class)
@Config(qualifiers = "w360dp-h640dp-xhdpi")
class SmallCaptures(private val scale: Float) {
    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun scales() = listOf(arrayOf<Any>(1f), arrayOf<Any>(1.3f), arrayOf<Any>(2f))
    }

    @get:Rule val rule = createComposeRule()

    private fun plan(id: String, price: Long, trial: Int?) = ProStore.Product(id, null, "", "$" + "%.2f".format(price / 1e6), price, "USD", trial)
    private fun plans(trial: Int?) = listOf(plan("artura_yearly", 29_990_000, trial), plan("artura_monthly", 4_990_000, null), plan("artura_yearly_gift", 17_990_000, trial?.let { 7 }))

    @After fun clean() { AppGraph.pro.products = emptyList() }

    /** `tap`: texts tapped one after the other. `sees`: buttons that must be in sight at the end. */
    private fun capture(name: String, products: List<ProStore.Product> = plans(3), tap: List<String> = emptyList(), sees: List<String> = emptyList(), content: @Composable () -> Unit) {
        RuntimeEnvironment.setFontScale(scale)
        AppGraph.init(ApplicationProvider.getApplicationContext())
        AppLanguage.set("en")
        Analytics.disabled = true
        AppGraph.pro.products = products
        rule.mainClock.autoAdvance = false
        rule.setContent {
            val host = remember { CoverHost() }
            CompositionLocalProvider(
                LocalContent provides AppGraph.content, LocalUser provides AppGraph.user,
                LocalPro provides AppGraph.pro, LocalCoverHost provides host,
            ) {
                MaterialTheme(colorScheme = captureColorScheme()) {
                    CompositionLocalProvider(LocalTextStyle provides AType.body.copy(color = Palette.ink)) {
                        content()
                        CoverLayer(host)
                    }
                }
            }
        }
        rule.mainClock.advanceTimeBy(7000)
        tap.forEach { text ->
            rule.onAllNodesWithText(text).onLast().performClick()
            rule.mainClock.advanceTimeBy(1500)
        }
        rule.onAllNodes(isRoot()).onLast().captureRoboImage("../captures/small_${name}_$scale$captureSuffix.png")
        sees.forEach { rule.onAllNodesWithText(it).onLast().assertIsDisplayed() }
    }

    private val painting get() = AppGraph.run { init(ApplicationProvider.getApplicationContext()); content.artwork("nuit")!! }

    @Test fun trial() = capture("trial", sees = listOf("Start free trial", "Terms", "Privacy Policy")) { TrialScreen(TrialOffer.of(AppGraph.pro.yearly), null, false) {} }
    @Test fun noTrial() = capture("notrial", plans(null), sees = listOf("Unlock Artura Pro")) {
        TrialScreen(TrialOffer.of(AppGraph.pro.yearly, allowNoTrial = true), null, false) {}
    }
    @Test fun noPlan() = capture("noplan", emptyList()) { TrialScreen(null, null, false) {} }
    @Test fun exit() = capture("exit", sees = listOf("Get my 7-day pass", "No thanks")) {
        ExitOfferSheet(AppGraph.pro, TrialOffer.of(AppGraph.pro.yearlyExtended)!!, 3, "$29.99", 40, "Max", {}, {})
    }
    @Test fun daily() = capture("daily", sees = listOf("Continue")) { DailyScreen {} }
    @Test fun account() = capture("account", sees = listOf("Continue without an account")) { AccountScreen({}, {}) }
    @Test fun gift() = capture("gift", sees = listOf("Open my surprise")) { GiftScreen(TrialOffer.of(AppGraph.pro.yearly)!!) {} }
    @Test fun giftOpen() = capture("giftopen", tap = listOf("Open my surprise"), sees = listOf("Claim my gift")) { GiftScreen(TrialOffer.of(AppGraph.pro.yearly)!!) {} }
    @Test fun notif() = capture("notif", sees = listOf("Continue")) { TrialNotifScreen(TrialOffer.of(AppGraph.pro.yearly)!!, false, {}) {} }
    @Test fun timeline() = capture("timeline", sees = listOf("Continue")) { TrialTimelineScreen(TrialOffer.of(AppGraph.pro.yearly)!!) {} }
    @Test fun paywall() = capture("plans", sees = listOf("Start free trial", "Not now")) { PaywallScreen {} }
    @Test fun lessonPaywall() = painting.let { capture("quizwall", sees = listOf("Start free trial", "Leave this lesson")) {
        LessonPaywall(it, "The quiz is part of Artura Pro", "Test what you just read about The Starry Night, and remember it for good.",
            "Leave this lesson", 0, {}, {}, showsNextLessonTimer = true)
    } }
    @Test fun promo() = capture("promo", sees = listOf("Get it now")) {
        PromoOfferScreen(PromoPresentation(PromoCampaign("test", giftTaps = 0), PromoTrigger.Test, AppGraph.pro.yearlyExtended!!)) {}
    }
    @Test fun quiz() = painting.let { capture("quiz", tap = listOf(it.quiz[0].options[0]), sees = listOf("Next question")) { QuizView(it, onBack = {}, onFinish = {}) } }
    @Test fun trueFalse() = capture("truefalse", tap = listOf("True"), sees = listOf("Next")) { GameHost(GameKind.TrueFalse) {} }
    @Test fun trueFalseAsked() = capture("truefalse_asked", sees = listOf("True", "False")) { GameHost(GameKind.TrueFalse) {} }
    @Test fun chronology() = capture("chronology", sees = listOf("Check the order")) { GameHost(GameKind.Chronology) {} }
    @Test fun zoom() = capture("zoom") { GameHost(GameKind.Zoom) {} }
    @Test fun palette() = capture("palette") { GameHost(GameKind.Palette) {} }
    @Test fun training() = capture("training") { GameHost(GameKind.Training) {} }
}
