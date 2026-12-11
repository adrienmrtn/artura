import Foundation
import UIKit
import AppTrackingTransparency
import FacebookCore
import RevenueCat

/// Sends the key steps (onboarding finished, trial started, subscription) to Meta, so that ads can be
/// measured and aimed at people likely to start a trial.
/// Does nothing until the app's identifiers at Meta are filled in below.
enum MetaBridge {
    /// "App ID" of the Artura app at Meta (developers.facebook.com). Empty: Meta is off.
    private static let appID = "1144049328473361"
    /// "Client token" of the same app (Settings > Advanced > Security). Public, safe to ship.
    private static let clientToken = "e555156f783e45e8febcf52e5a6bb98a"

    static var isEnabled: Bool { !appID.isEmpty && !clientToken.isEmpty && !isDebugRun }

    /// Screenshots and runs launched with debug arguments stay out of Meta's statistics.
    private static var isDebugRun: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    private static var started = false

    /// Called once at launch.
    static func configure() {
        guard isEnabled, !started else { return }
        started = true
        Settings.shared.appID = appID
        Settings.shared.clientToken = clientToken
        Settings.shared.displayName = "Artura"
        // Installs and sessions are logged by the SDK. Trials and subscriptions are sent by hand (see `forward`):
        // keep "log in-app purchases automatically" off in the app's settings at Meta, or they count twice.
        Settings.shared.isAutoLogAppEventsEnabled = true
        ApplicationDelegate.shared.application(UIApplication.shared, didFinishLaunchingWithOptions: nil)
        linkRevenueCat()
    }

    /// Lets RevenueCat match its subscribers with Meta's events (renewals, trial conversions sent from its servers).
    private static func linkRevenueCat() {
        guard Purchases.isConfigured else { return }
        Purchases.shared.attribution.setFBAnonymousID(AppEvents.shared.anonymousID)
        Purchases.shared.attribution.collectDeviceIdentifiers()
    }

    /// Asks for the permission to follow the person across apps (Apple's dialog), once. Meta measures better with it,
    /// and still works without.
    static func requestTracking() {
        guard isEnabled, ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }
        ATTrackingManager.requestTrackingAuthorization { _ in
            DispatchQueue.main.async { linkRevenueCat() }
        }
    }

    /// Called for every event of `Analytics`: the few that matter for ads are passed on to Meta.
    static func forward(_ name: String, _ properties: [String: Any]) {
        guard isEnabled, started else { return }
        let product = (properties["product"] as? String) ?? ""
        DispatchQueue.main.async {
            switch name {
            case "onboarding_completed":
                AppEvents.shared.logEvent(.completedRegistration)
            case "purchase_started":
                AppEvents.shared.logEvent(.initiatedCheckout, parameters: [.contentID: product])
            case "purchase_succeeded":
                // The yearly plans start with a free trial; the monthly one is paid at once.
                let isMonthly = product.lowercased().contains("monthly")
                AppEvents.shared.logEvent(isMonthly ? .subscribe : .startTrial, parameters: [.contentID: product])
            default:
                break
            }
        }
    }
}
