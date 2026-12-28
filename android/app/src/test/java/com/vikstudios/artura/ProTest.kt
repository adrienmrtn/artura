package com.vikstudios.artura

import android.app.Activity
import android.content.ContextWrapper
import android.view.ContextThemeWrapper
import com.android.billingclient.api.BillingClient.BillingResponseCode
import com.android.billingclient.api.Purchase
import com.vikstudios.artura.core.findActivity
import com.vikstudios.artura.data.Profile
import com.vikstudios.artura.data.mergeProgress
import com.vikstudios.artura.services.ProStore
import com.vikstudios.artura.services.TrialOffer
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import java.io.IOException

/** What must never be lost or invented: the subscription, the free trial, the progress saved online. */
@RunWith(RobolectricTestRunner::class)
class ProTest {
    private fun purchase(state: Int) = Purchase("""{"productIds":["artura_yearly"],"purchaseToken":"t","purchaseState":$state}""", "")
    private fun plan(trial: Int?) = ProStore.Product("artura_yearly", null, "", "$29.99", 29_990_000, "USD", trial)

    @Test fun anErrorSaysNothingAboutTheSubscription() {
        assertNull(ProStore.activePurchases(BillingResponseCode.SERVICE_DISCONNECTED, emptyList()))
        assertNull(ProStore.activePurchases(BillingResponseCode.NETWORK_ERROR, emptyList()))
        assertEquals(0, ProStore.activePurchases(BillingResponseCode.OK, emptyList())?.size)
        // 0: bought; 4: pending in Google Play's own numbering.
        assertEquals(1, ProStore.activePurchases(BillingResponseCode.OK, listOf(purchase(0), purchase(4)))?.size)
    }

    @Test fun aPlanWithoutTrialPromisesNone() {
        assertNull(TrialOffer.of(plan(null)))
        assertEquals(0, TrialOffer.of(plan(null), allowNoTrial = true)?.trialDays)
        assertEquals(3, TrialOffer.of(plan(3))?.trialDays)
        assertNull(TrialOffer.of(null, allowNoTrial = true))
    }

    /** In a sheet or a dialog, the context wraps the Activity: the buy button did nothing. */
    @Test fun theActivityIsFoundBehindItsWrappers() {
        val activity = Robolectric.buildActivity(Activity::class.java).get()
        assertSame(activity, ContextWrapper(ContextThemeWrapper(activity, 0)).findActivity())
        assertNull(activity.applicationContext.findActivity())
    }

    private val saved = Profile(onboarded = true, completedLessons = listOf("perle"))

    /** What is kept on the phone, then what is sent online, for an answer of the server. */
    private fun merge(local: Profile, pull: () -> Profile?): Pair<Profile, List<Profile>> = runBlocking {
        var phone = local
        val sent = mutableListOf<Profile>()
        mergeProgress(pull = { pull() }, pulled = {}, local = { phone }, keep = { phone = it }, push = { sent += it })
        phone to sent
    }

    @Test fun aFailedReadSendsNothing() {
        assertEquals(Profile() to emptyList<Profile>(), merge(Profile()) { throw IOException("HTTP 503") })
    }

    @Test fun theSavedProgressComesBack() {
        val (phone, sent) = merge(Profile()) { saved }
        assertEquals(listOf("perle"), phone.completedLessons)
        // What is sent back never loses it.
        assertEquals(sent.map { listOf("perle") }, sent.map { it.completedLessons })
        // Nothing saved yet: this phone's progress is.
        assertEquals(saved to listOf(saved), merge(saved) { null })
    }
}
