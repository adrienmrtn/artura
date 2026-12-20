import Foundation
import StoreKit
import SwiftUI
import UIKit

/// A special offer (the Christmas offer…), as stored in the Supabase table `promo_campaigns`.
/// The table says who sees it and when; this file applies it on the phone. See the migration
/// `supabase/migrations/20261219120000_promo_campaigns.sql` for what each column means.
struct PromoCampaign: Codable, Equatable, Sendable {
    let id: String
    let startsAt: Date?
    let endsAt: Date?
    let priority: Int
    let platforms: [String]
    let iosProductId: String?
    let triggers: [String]
    let scrollCards: Int
    let openDelaySeconds: Int
    let rolloutPercent: Int
    let languages: [String]?
    let countries: [String]?
    let offerings: [String]?
    let minAppVersion: String?
    let maxShows: Int
    let hoursBetweenShows: Int
    /// After closing, the offer stays open this many minutes (a pill in the app reopens it). nil: none (a one-time offer: closed means gone).
    var reopenMinutes: Int? = nil
    /// Taps on a gift before the offer opens ("You have a gift!"). nil: 3. 0: no gift, the offer opens directly.
    var giftTaps: Int? = nil
    /// Seconds in the app before the gift appears, once the onboarding paywall is closed. nil: 5.
    var afterOnboardingDelaySeconds: Int? = nil
}

/// The moments when an offer can appear.
enum PromoTrigger: String {
    /// Instead of the exit offer, when closing the onboarding paywall.
    case paywallExit = "paywall_exit"
    /// Right after closing a paywall without subscribing.
    case afterPaywall = "after_paywall"
    /// After a few paintings in the Today feed.
    case feedScroll = "feed_scroll"
    /// A few seconds after opening the app.
    case appOpen = "app_open"
    /// Opened from the Tests section of the profile, in a test build.
    case test = "test"
    /// Reopened from the pill, during the hour that follows closing it.
    case reopen = "reopen"
}

/// An offer on screen.
struct PromoPresentation: Identifiable {
    let campaign: PromoCampaign
    let trigger: PromoTrigger
    let product: Product
    var id: String { campaign.id }

    /// Taps on the gift before the offer (0: the offer opens directly). Never when reopened from the pill.
    var giftTaps: Int { trigger == .reopen ? 0 : max(0, campaign.giftTaps ?? 3) }

    var analytics: Analytics.Properties {
        ["campaign": campaign.id, "trigger": trigger.rawValue, "product": product.id]
    }

    /// "−50 %": how much cheaper than the visitor's regular yearly plan (nil when it isn't).
    func discount(from regular: Product?) -> String? {
        guard let regular, regular.id != product.id, regular.price > product.price else { return nil }
        let ratio = NSDecimalNumber(decimal: 1 - product.price / regular.price).doubleValue
        let percent = (ratio * 100).rounded() / 100
        return "−" + percent.formatted(.percent.precision(.fractionLength(0)).locale(AppLanguage.locale))
    }
}

/// An offer closed a moment ago, still open until `until`.
struct PromoReminder {
    let offer: PromoPresentation
    let until: Date
}

/// Reads the campaigns at launch and shows the right one at the right moment (see `PromoTrigger`).
/// The offer itself is drawn by `PromoOfferScreen`, presented from `RootView`.
@MainActor
final class PromoCenter: ObservableObject {
    static let shared = PromoCenter()

    /// The offer to show now (nil: none).
    @Published var presented: PromoPresentation?
    /// The offer closed less than an hour ago (`reopen_minutes`): a pill in the app reopens it.
    @Published private(set) var reminder: PromoReminder?

    private var campaigns: [PromoCampaign] = PromoCenter.savedCampaigns
    private var products: [String: Product] = [:]
    private weak var pro: ProStore?
    /// Paintings seen in the Today feed since the app was opened.
    private var feedCards = 0
    /// The main app is on screen (not the onboarding): an "app_open" offer can start counting.
    private var inApp = false
    private var pending: Task<Void, Never>?

    private static let campaignsKey = "promo.campaigns"
    private static let showsKey = "promo.shows"
    private static let reopenKey = "promo.reopenUntil"

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let precise = ISO8601DateFormatter()
            precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = precise.date(from: text) ?? ISO8601DateFormatter().date(from: text) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: text))
        }
        return decoder
    }()

    /// The campaigns read last time: an offer can still appear when the network is slow at launch.
    private static var savedCampaigns: [PromoCampaign] {
        guard let data = UserDefaults.standard.data(forKey: campaignsKey) else { return [] }
        return (try? JSONDecoder().decode([PromoCampaign].self, from: data)) ?? []
    }

    // MARK: Loading

    /// Called once at launch.
    func load(pro: ProStore) async {
        self.pro = pro
        if let fresh = await fetch() {
            campaigns = fresh
            if let data = try? JSONEncoder().encode(fresh) { UserDefaults.standard.set(data, forKey: Self.campaignsKey) }
        }
        let ids = Set(campaigns.compactMap(\.iosProductId))
        guard !ids.isEmpty, let found = try? await Product.products(for: ids) else { return }
        products = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        restoreReminder()
        // An "app_open" offer starts counting once everything is ready.
        fire(.appOpen)
    }

    private func fetch() async -> [PromoCampaign]? {
        let query = "select=*&enabled=eq.true&order=priority.desc"
        guard let url = URL(string: "\(RemoteCatalog.base)/rest/v1/promo_campaigns?\(query)") else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue(RemoteCatalog.publicKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(RemoteCatalog.publicKey)", forHTTPHeaderField: "Authorization")
        guard let result = try? await URLSession.shared.data(for: request),
              let http = result.1 as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
        return try? Self.decoder.decode([PromoCampaign].self, from: result.0)
    }

    // MARK: Moments

    /// The main app appeared (after the splash, or at the end of the onboarding).
    func enteredApp() {
        guard !inApp else { return }
        inApp = true
        fire(.appOpen)
    }

    /// A painting of the Today feed came up.
    func feedCardViewed() {
        feedCards += 1
        fire(.feedScroll)
    }

    /// Shows the offer of this moment, if there is one for this visitor. Returns true if it will appear.
    /// `fromOnboarding`: the onboarding paywall was just closed, the offer waits `after_onboarding_delay_seconds` in the app.
    @discardableResult
    func fire(_ trigger: PromoTrigger, delay: Double? = nil, fromOnboarding: Bool = false) -> Bool {
        guard presented == nil, pending == nil, let found = eligible(for: trigger) else { return false }
        let (campaign, product) = found
        let wait = delay ?? (fromOnboarding ? Double(campaign.afterOnboardingDelaySeconds ?? 5)
                             : trigger == .appOpen ? Double(campaign.openDelaySeconds) : 0.4)
        pending = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            // A lesson, a paywall, a sheet… is open: SwiftUI can't show a second cover over it
            // (the gift would be lost). It waits until the person is back in the app.
            while Self.somethingPresented {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                if !Self.somethingPresented {
                    // Let the closing screen finish sliding away.
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                    if Task.isCancelled { return }
                }
            }
            self.pending = nil
            // Subscribed in the meantime, or another screen took the place: nothing.
            guard self.pro?.isPro == false, self.presented == nil else { return }
            self.recordShow(campaign.id)
            // "promo_viewed" is sent when the offer itself appears, after the gift (PromoFlowView).
            self.show(PromoPresentation(campaign: campaign, trigger: trigger, product: product))
        }
        return true
    }

    /// A screen is presented over the app (lesson, paywall, sheet…).
    private static var somethingPresented: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.isKeyWindow && $0.rootViewController?.presentedViewController != nil }
    }

    /// Without the cover's own slide: the gift fades in over the app, the offer slides up itself (`PromoFlowView`).
    private func show(_ offer: PromoPresentation) {
        // SwiftUI's, not StoreKit's purchase transaction.
        var transaction = SwiftUI.Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { presented = offer }
    }

    // MARK: The hour after closing

    /// "No thanks" on the offer: it stays open for `reopen_minutes` (none by default: a one-time offer), behind a pill.
    func offerDismissed(_ offer: PromoPresentation) {
        // Reopened from the pill: the hour is already running.
        guard offer.trigger != .reopen else { return }
        let minutes = offer.campaign.reopenMinutes ?? 0
        guard minutes > 0 else { return }
        let until = Date().addingTimeInterval(Double(minutes) * 60)
        var all = UserDefaults.standard.dictionary(forKey: Self.reopenKey) as? [String: Double] ?? [:]
        all[offer.campaign.id] = until.timeIntervalSince1970
        UserDefaults.standard.set(all, forKey: Self.reopenKey)
        reminder = PromoReminder(offer: offer, until: until)
    }

    /// The pill was tapped: the offer again, while the hour lasts.
    func reopen() {
        guard let reminder, presented == nil else { return }
        guard reminder.until > Date() else { self.reminder = nil; return }
        let offer = PromoPresentation(campaign: reminder.offer.campaign, trigger: .reopen, product: reminder.offer.product)
        Analytics.track("promo_reopened", offer.analytics)
        show(offer)
    }

    /// Bought, or the hour is over: no more pill.
    func endReminder() {
        if let id = reminder?.offer.campaign.id {
            var all = UserDefaults.standard.dictionary(forKey: Self.reopenKey) as? [String: Double] ?? [:]
            all[id] = nil
            UserDefaults.standard.set(all, forKey: Self.reopenKey)
        }
        reminder = nil
    }

    /// At launch: an offer closed less than an hour ago keeps its pill.
    private func restoreReminder() {
        let all = UserDefaults.standard.dictionary(forKey: Self.reopenKey) as? [String: Double] ?? [:]
        let now = Date()
        for (id, time) in all where time > now.timeIntervalSince1970 {
            guard let campaign = campaigns.first(where: { $0.id == id }),
                  campaign.endsAt.map({ now < $0 }) ?? true,
                  let productId = campaign.iosProductId, let product = products[productId] else { continue }
            reminder = PromoReminder(offer: PromoPresentation(campaign: campaign, trigger: .reopen, product: product),
                                     until: Date(timeIntervalSince1970: time))
            return
        }
    }

    /// True if the onboarding paywall should leave its exit offer to a campaign.
    func replacesExitOffer() -> Bool { eligible(for: .paywallExit) != nil }

    // MARK: Test builds

    /// Xcode and TestFlight builds (not the App Store): the profile shows a Tests section.
    static var isTestBuild: Bool {
        #if DEBUG
        return true
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }

    /// Opens the first campaign's offer now, whatever its rules (dates, groups, shows, subscription).
    /// Without any campaign (network), the Christmas offer.
    /// Returns false when the App Store didn't give the product.
    @discardableResult
    func simulate() async -> Bool {
        let campaign = campaigns.first ?? PromoCampaign(
            id: "xmas_2026", startsAt: nil, endsAt: nil, priority: 0, platforms: ["ios"],
            iosProductId: "Artura_yearly_1499_notrial", triggers: [], scrollCards: 5, openDelaySeconds: 20,
            rolloutPercent: 100, languages: nil, countries: nil, offerings: nil, minAppVersion: nil,
            maxShows: 1, hoursBetweenShows: 24)
        guard let productId = campaign.iosProductId else { return false }
        var product = products[productId]
        if product == nil, let found = try? await Product.products(for: [productId]).first {
            products[productId] = found
            product = found
        }
        guard let product else { return false }
        pending?.cancel()
        pending = nil
        show(PromoPresentation(campaign: campaign, trigger: .test, product: product))
        return true
    }

    /// Forgets that the offers were shown on this phone (test builds).
    func resetShows() {
        UserDefaults.standard.removeObject(forKey: Self.showsKey)
        UserDefaults.standard.removeObject(forKey: Self.reopenKey)
        reminder = nil
        feedCards = 0
    }

    // MARK: Who sees it

    private func eligible(for trigger: PromoTrigger) -> (PromoCampaign, Product)? {
        guard let pro, !pro.isPro else { return nil }
        // Never during the onboarding: the seconds count from the arrival in the app.
        if trigger == .appOpen, !inApp { return nil }
        let now = Date()
        for campaign in campaigns.sorted(by: { $0.priority > $1.priority }) {
            guard campaign.triggers.contains(trigger.rawValue),
                  campaign.platforms.contains("ios"),
                  let productId = campaign.iosProductId, let product = products[productId] else { continue }
            if let start = campaign.startsAt, now < start { continue }
            if let end = campaign.endsAt, now >= end { continue }
            if trigger == .feedScroll, feedCards < campaign.scrollCards { continue }
            if let languages = campaign.languages, !languages.isEmpty,
               !languages.contains(where: { AppLanguage.code.lowercased().hasPrefix($0.lowercased()) }) { continue }
            if let countries = campaign.countries, !countries.isEmpty {
                let country = Locale.current.region?.identifier.uppercased() ?? ""
                if !countries.map({ $0.uppercased() }).contains(country) { continue }
            }
            if let offerings = campaign.offerings, !offerings.isEmpty, !offerings.contains(pro.plans.offering) { continue }
            if let minimum = campaign.minAppVersion, Self.version(Self.appVersion, isBelow: minimum) { continue }
            if Self.bucket(campaign.id) >= campaign.rolloutPercent { continue }
            let shows = Self.shows(campaign.id)
            if shows.count >= campaign.maxShows { continue }
            if let last = shows.max(), now.timeIntervalSince(last) < Double(campaign.hoursBetweenShows) * 3600 { continue }
            return (campaign, product)
        }
        return nil
    }

    /// 0–99, the same for this device and campaign at every launch (and the same formula as on Android).
    static func bucket(_ campaignId: String) -> Int {
        var hash: UInt32 = 2_166_136_261
        for byte in "\(campaignId):\(Analytics.deviceId.uppercased())".utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16_777_619
        }
        return Int(hash % 100)
    }

    private static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"

    private static func version(_ version: String, isBelow minimum: String) -> Bool {
        let a = version.split(separator: ".").map { Int($0) ?? 0 }
        let b = minimum.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    private static func shows(_ campaignId: String) -> [Date] {
        let all = UserDefaults.standard.dictionary(forKey: showsKey) as? [String: [Double]] ?? [:]
        return (all[campaignId] ?? []).map { Date(timeIntervalSince1970: $0) }
    }

    private func recordShow(_ campaignId: String) {
        var all = UserDefaults.standard.dictionary(forKey: Self.showsKey) as? [String: [Double]] ?? [:]
        all[campaignId, default: []].append(Date().timeIntervalSince1970)
        UserDefaults.standard.set(all, forKey: Self.showsKey)
    }
}
