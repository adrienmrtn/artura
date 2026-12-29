import Foundation
import StoreKit

/// Apple's anonymous ad counter (SKAdNetwork): lets Meta know that a campaign brought an install, then a free trial,
/// also when the person refused to be followed (`MetaBridge.requestTracking`). It never says who the person is.
///
/// Only Apple is told here. The trial itself reaches Meta from RevenueCat's servers: don't log it with Meta's SDK too,
/// or it would count twice. The values must be the ones set for the app at Meta (Events Manager, SKAdNetwork).
enum AdCounter {
    private static let installKey = "artura.adCounter.install"
    private static let trialKey = "artura.adCounter.trial"
    /// Set by Meta's SDK, which counted the installs itself up to version 2.7.2.
    private static let metaInstallKey = "com.facebook.sdk:FBSDKIsSkAdNetworkInstallReported"

    /// At Meta: "Start trial" = 62, coarse value "low". 63 and "high" stay free for a paid subscription.
    private static let trialValue = 62

    /// The first launch: from here, Apple can link the install to an ad. Once per install.
    static func countInstall() {
        let defaults = UserDefaults.standard
        // An app updated from an older version is already counted: starting again at 0 would erase its value.
        guard MetaBridge.isEnabled, !defaults.bool(forKey: installKey), !defaults.bool(forKey: metaInstallKey) else { return }
        defaults.set(true, forKey: installKey)
        SKAdNetwork.updatePostbackConversionValue(0) { _ in }
    }

    /// A free trial has just started, after a verified purchase. Once per install.
    static func countTrial() {
        let defaults = UserDefaults.standard
        guard MetaBridge.isEnabled, !defaults.bool(forKey: trialKey) else { return }
        defaults.set(true, forKey: trialKey)
        // The window stays open (`lockWindow: false`), so that a higher value can still follow.
        SKAdNetwork.updatePostbackConversionValue(trialValue, coarseValue: .low, lockWindow: false) { _ in }
    }
}

extension Transaction {
    /// This purchase started with a free trial.
    var startsFreeTrial: Bool {
        if #available(iOS 17.2, *) { return offer?.paymentMode == .freeTrial }
        // iOS 17.0 and 17.1: every introductory offer of Artura is a free trial.
        return offerType == .introductory
    }
}
