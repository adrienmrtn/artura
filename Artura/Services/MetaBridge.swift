import Foundation
import UIKit
import AppTrackingTransparency
import FacebookCore
import RevenueCat

/// Sends the install and the steps before a purchase (onboarding finished, checkout started) to Meta.
/// The purchases themselves (trial started, subscription, renewal) are sent by RevenueCat.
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
        Settings.shared.isAutoLogAppEventsEnabled = false
        // Apple's anonymous counter is filled by `AdCounter`: with Meta's SDK too, each would erase the other's value.
        Settings.shared.isSKAdNetworkReportEnabled = false
        // Trials, subscriptions and renewals reach Meta from RevenueCat's servers (its Meta integration), so
        // "log in-app events automatically" is off in the app's settings at Meta, or they would count twice.
        // With that setting off, the install and each launch are declared here.
        ApplicationDelegate.shared.application(UIApplication.shared, didFinishLaunchingWithOptions: nil)
        AppEvents.shared.activateApp()
        AdCounter.countInstall()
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
            default:
                break
            }
        }
    }
}
