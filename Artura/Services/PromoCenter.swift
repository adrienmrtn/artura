import Foundation
import StoreKit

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
}

/// An offer on screen.
struct PromoPresentation: Identifiable {
    let campaign: PromoCampaign
    let trigger: PromoTrigger
    let product: Product
    var id: String { campaign.id }
}

/// Reads the campaigns at launch and shows the right one at the right moment (see `PromoTrigger`).
/// The offer itself is drawn by `PromoOfferScreen`, presented from `RootView`.
@MainActor
final class PromoCenter: ObservableObject {
    static let shared = PromoCenter()

    /// The offer to show now (nil: none).
    @Published var presented: PromoPresentation?

    private var campaigns: [PromoCampaign] = PromoCenter.savedCampaigns
    private var products: [String: Product] = [:]
    private weak var pro: ProStore?
    /// Paintings seen in the Today feed since the app was opened.
    private var feedCards = 0
    private var pending: Task<Void, Never>?

    private static let campaignsKey = "promo.campaigns"
    private static let showsKey = "promo.shows"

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

    /// A painting of the Today feed came up.
    func feedCardViewed() {
        feedCards += 1
        fire(.feedScroll)
    }

    /// Shows the offer of this moment, if there is one for this visitor. Returns true if it will appear.
    @discardableResult
    func fire(_ trigger: PromoTrigger, delay: Double? = nil) -> Bool {
        guard presented == nil, pending == nil, let found = eligible(for: trigger) else { return false }
        let (campaign, product) = found
        let wait = delay ?? (trigger == .appOpen ? Double(campaign.openDelaySeconds) : 0.4)
        pending = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            self.pending = nil
            // Subscribed in the meantime, or another screen took the place: nothing.
            guard self.pro?.isPro == false, self.presented == nil else { return }
            self.recordShow(campaign.id)
            Analytics.track("promo_viewed", ["campaign": campaign.id, "trigger": trigger.rawValue, "product": product.id])
            self.presented = PromoPresentation(campaign: campaign, trigger: trigger, product: product)
        }
        return true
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
    func simulate() async {
        let campaign = campaigns.first ?? PromoCampaign(
            id: "xmas_2026", startsAt: nil, endsAt: nil, priority: 0, platforms: ["ios"],
            iosProductId: "Artura_yearly_1499_notrial", triggers: [], scrollCards: 5, openDelaySeconds: 20,
            rolloutPercent: 100, languages: nil, countries: nil, offerings: nil, minAppVersion: nil,
            maxShows: 1, hoursBetweenShows: 24)
        guard let productId = campaign.iosProductId else { return }
        var product = products[productId]
        if product == nil, let found = try? await Product.products(for: [productId]).first {
            products[productId] = found
            product = found
        }
        guard let product else { return }
        pending?.cancel()
        pending = nil
        presented = PromoPresentation(campaign: campaign, trigger: .test, product: product)
    }

    /// Forgets that the offers were shown on this phone (test builds).
    func resetShows() {
        UserDefaults.standard.removeObject(forKey: Self.showsKey)
        feedCards = 0
    }

    // MARK: Who sees it

    private func eligible(for trigger: PromoTrigger) -> (PromoCampaign, Product)? {
        guard let pro, !pro.isPro else { return nil }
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
