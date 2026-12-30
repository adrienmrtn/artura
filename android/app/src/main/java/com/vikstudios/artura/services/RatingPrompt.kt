package com.vikstudios.artura.services

import com.vikstudios.artura.core.findActivity
import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import com.google.android.play.core.review.ReviewManagerFactory

/**
 * Google Play rating prompt during the first lesson read in the app, at the last "Continue" but one.
 * Asked once ever. The onboarding's guided tour is not concerned (it asks on its own screen).
 */
object RatingPrompt {
    private const val PREFS = "rating_prompt"
    private const val ASKED = "lesson_asked"

    private fun prefs(context: Context) = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** The last "Continue" but one: a single block is still hidden. */
    fun isMoment(revealed: Int, total: Int): Boolean = revealed >= total - 1

    /** True once ever: at the last "Continue" but one of the first lesson read that far. Marks the prompt as asked. */
    fun shouldAsk(context: Context, revealed: Int, total: Int): Boolean {
        val p = prefs(context)
        if (!isMoment(revealed, total) || p.getBoolean(ASKED, false)) return false
        p.edit().putBoolean(ASKED, true).apply()
        return true
    }

    /** Shows the Play in-app review (Google decides whether it actually appears). Never throws. */
    fun request(context: Context) {
        val activity = context.findActivity() ?: return
        runCatching {
            val manager = ReviewManagerFactory.create(activity)
            manager.requestReviewFlow().addOnCompleteListener { request ->
                if (request.isSuccessful && !activity.isFinishing) manager.launchReviewFlow(activity, request.result)
            }
        }
    }
}
