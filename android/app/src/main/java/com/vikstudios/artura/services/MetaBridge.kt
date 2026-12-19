package com.vikstudios.artura.services

import android.app.Application
import android.os.Bundle
import com.facebook.FacebookSdk
import com.facebook.appevents.AppEventsConstants
import com.facebook.appevents.AppEventsLogger
import com.revenuecat.purchases.Purchases
import com.vikstudios.artura.BuildConfig

/**
 * Sends the install and the steps before a purchase (onboarding finished, checkout started) to Meta.
 * The purchases themselves (subscription, renewal) are sent by RevenueCat from its servers.
 * Same events as the iOS app (MetaBridge.swift).
 */
object MetaBridge {
    /** "App ID" of the Artura app at Meta (developers.facebook.com). Empty: Meta is off. */
    private const val APP_ID = "1144049328473361"
    /** "Client token" of the same app (Settings > Advanced > Security). Public, safe to ship. */
    private const val CLIENT_TOKEN = "e555156f783e45e8febcf52e5a6bb98a"

    /** Debug builds and the screenshot tests (Robolectric) stay out of Meta's statistics. */
    private val isEnabled: Boolean
        get() = APP_ID.isNotEmpty() && CLIENT_TOKEN.isNotEmpty() && !BuildConfig.DEBUG &&
            android.os.Build.FINGERPRINT != "robolectric"

    @Volatile private var logger: AppEventsLogger? = null

    /** Called once at launch, after RevenueCat is configured. */
    fun configure(app: Application) {
        if (!isEnabled || logger != null) return
        // Meta only measures ads: if it can't start, the app goes on without it.
        runCatching {
            FacebookSdk.setApplicationId(APP_ID)
            FacebookSdk.setClientToken(CLIENT_TOKEN)
            @Suppress("DEPRECATION")
            FacebookSdk.sdkInitialize(app)
            // Subscriptions and renewals reach Meta from RevenueCat's servers (its Meta integration), so
            // "log in-app events automatically" is off, or they would count twice.
            // With it off, the install and each launch are declared here.
            FacebookSdk.setAutoLogAppEventsEnabled(false)
            FacebookSdk.setAdvertiserIDCollectionEnabled(true)
            AppEventsLogger.activateApp(app)
            logger = AppEventsLogger.newLogger(app)
            linkRevenueCat(app)
        }
    }

    /** Lets RevenueCat match its subscribers with Meta's events (renewals sent from its servers). */
    private fun linkRevenueCat(app: Application) {
        if (!Purchases.isConfigured) return
        runCatching {
            Purchases.sharedInstance.setFBAnonymousID(AppEventsLogger.getAnonymousAppDeviceGUID(app))
            Purchases.sharedInstance.collectDeviceIdentifiers()
        }
    }

    /** Called for every event of [Analytics]: the few that matter for ads are passed on to Meta. */
    fun forward(name: String, properties: Map<String, Any?>) {
        val logger = logger ?: return
        runCatching {
            when (name) {
                "onboarding_completed" ->
                    logger.logEvent(AppEventsConstants.EVENT_NAME_COMPLETED_REGISTRATION)
                "purchase_started" ->
                    logger.logEvent(
                        AppEventsConstants.EVENT_NAME_INITIATED_CHECKOUT,
                        Bundle().apply {
                            putString(AppEventsConstants.EVENT_PARAM_CONTENT_ID, properties["product"]?.toString() ?: "")
                        },
                    )
            }
        }
    }
}
