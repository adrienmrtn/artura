import SwiftUI
import StoreKit
import UIKit

/// The Christmas offer: one yearly plan at a lower price, without free trial, shown once
/// (see `PromoCenter`). The close button appears after a few seconds, then "Are you sure?" once.
struct PromoOfferScreen: View {
    @EnvironmentObject private var pro: ProStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let offer: PromoPresentation
    let onClose: () -> Void

    @State private var canClose = false
    @State private var confirming = false
    @State private var shine = false
    @State private var short = false

    /// Delay before the close button appears, in seconds.
    private let closeDelay: Double = 5

    private var product: Product { offer.product }
    private var properties: Analytics.Properties {
        ["campaign": offer.campaign.id, "trigger": offer.trigger.rawValue, "product": product.id]
    }

    /// The visitor's regular yearly plan, struck through (nil when it isn't dearer).
    private var regular: Product? {
        guard let yearly = pro.yearly, yearly.id != product.id, yearly.price > product.price else { return nil }
        return yearly
    }

    private var discount: String? { offer.discount(from: regular) }

    var body: some View {
        ZStack {
            content
            if confirming {
                confirmation
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.gentle, value: confirming)
        // A white page in both appearances: the illustrations are drawn on white.
        .environment(\.colorScheme, .light)
        .task {
            try? await Task.sleep(nanoseconds: UInt64(closeDelay * 1_000_000_000))
            withAnimation(.easeInOut(duration: 0.6)) { canClose = true }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { shine = true }
        }
    }

    // MARK: The offer

    private var content: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    Haptics.tap()
                    Analytics.track("promo_close_tapped", properties)
                    if offer.trigger == .reopen {
                        // Reopened from the pill: the hour is running, no need to ask again.
                        Analytics.track("promo_dismissed", properties)
                        onClose()
                    } else {
                        confirming = true
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(L("Close"))
                .opacity(canClose ? 1 : 0)
                .disabled(!canClose)
                Spacer()
            }
            .padding(.leading, 6)

            if short {
                // Small phone or large text: a small tree, the offer scrolls, the button stays below.
                FitScroll { pitch }
                actions.padding(.top, 8)
            } else {
                pitch
                Spacer(minLength: 18)
                    .frame(maxHeight: 30)
                actions
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .shortScreen($short)
        .background(Color.white.ignoresSafeArea())
    }

    private var pitch: some View {
        VStack(spacing: 0) {
            Image("ill_xmas_tree")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: short ? 150 : 330, maxHeight: short ? 150 : 330)
                .padding(.top, -6)
                .layoutPriority(-1)
                .accessibilityHidden(true)

            Text(L("One-time Christmas offer").uppercased(with: AppLanguage.locale))
                .font(.figtree(12, .bold))
                .tracking(1.2)
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(Palette.red))
                .padding(.top, 10)

            title
                .font(.figtree(31, .bold))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .lineSpacing(1)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
                .padding(.top, 12)

            (Text(L("Just once, just for you.")).foregroundStyle(Palette.muted)
             + Text("\n")
             + Text(L("It will never come back.")).font(.figtree(16, .bold)).foregroundStyle(Palette.ink))
                .font(.figtree(16))
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)
                .padding(.top, 8)

            price
                .padding(.top, 18)
        }
    }

    /// "Merry Christmas from [logo] Artura": the logo sits in the sentence, wherever the language puts the name.
    private var title: Text {
        let format = AppLanguage.bundle.localizedString(forKey: "Merry Christmas from %@", value: "Merry Christmas from %@", table: nil)
        let marker = format.contains("%1$@") ? "%1$@" : "%@"
        let parts = format.components(separatedBy: marker)
        let name = Text(Image(uiImage: Self.logo)).baselineOffset(-6) + Text("\u{2009}Artura")
        guard parts.count == 2 else { return Text(format.replacingOccurrences(of: marker, with: "Artura")) }
        return Text(parts[0]) + name + Text(parts[1])
    }

    private var price: some View {
        VStack(spacing: 2) {
            if let regular, let discount {
                HStack(spacing: 8) {
                    Text(regular.displayPrice)
                        .font(.figtree(18, .semibold))
                        .strikethrough()
                        .foregroundStyle(Palette.muted)
                    Text(discount)
                        .font(.figtree(13, .bold))
                        .foregroundStyle(Palette.red)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Palette.redSoft))
                }
                .accessibilityElement(children: .combine)
            }
            Text(L("%@ / year", product.displayPrice))
                .font(.figtree(44, .bold))
                .tracking(-1)
                .foregroundStyle(Palette.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(.horizontal, 20)
            Text(L("that's %@ a month", (product.price / 12).formatted(product.priceFormatStyle)))
                .font(.figtree(15, .medium))
                .foregroundStyle(Palette.muted)
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            if let error = pro.lastError {
                Text(error)
                    .font(.aCaption)
                    .foregroundStyle(Palette.red)
                    .multilineTextAlignment(.center)
            }
            Button(action: buy) {
                if pro.isPurchasing {
                    ProgressView().tint(.white)
                } else {
                    Text(L("Get it now")).font(.figtree(19, .bold))
                }
            }
            .buttonStyle(ShineButtonStyle(shine: shine, animated: !reduceMotion))
            .disabled(pro.isPurchasing)

            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield")
                Text(L("Secured with App Store"))
            }
            .font(.figtree(14, .medium))
            .foregroundStyle(Palette.muted)

            HStack(spacing: 0) {
                if let terms = Legal.terms {
                    Link(L("Terms"), destination: terms).frame(maxWidth: .infinity)
                }
                Button(L("Restore Purchase"), action: restore).frame(maxWidth: .infinity)
                if let privacy = Legal.privacy {
                    Link(L("Privacy Policy"), destination: privacy).frame(maxWidth: .infinity)
                }
            }
            .font(.figtree(13))
            .underline()
            .foregroundStyle(Palette.muted)
            .tint(Palette.muted)
            .multilineTextAlignment(.center)
            .frame(minHeight: 40)
        }
        .padding(.horizontal, 22)
    }

    // MARK: "Are you sure?"

    /// With the hour that follows closing (the default), the text says so; without it, the price is gone at once.
    private var confirmationText: String {
        let hourKey = "If you close, you have one hour left to get **%@ / year**. After that, it's gone for good."
        // Until this sentence is translated in a language, that language keeps the previous one.
        let translated = AppLanguage.code == "en"
            || AppLanguage.bundle.localizedString(forKey: hourKey, value: nil, table: nil) != hourKey
        if (offer.campaign.reopenMinutes ?? 0) == 60, translated {
            return L(hourKey, product.displayPrice)
        }
        return L("This is the last time you'll see this price. If you close, **%@ / year** is gone for good.", product.displayPrice)
    }

    private var confirmation: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                Image("ill_xmas_goodbye")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 140, height: 140)
                    .accessibilityHidden(true)
                Text(L("Are you sure?"))
                    .font(.figtree(24, .bold))
                    .foregroundStyle(Palette.ink)
                    .padding(.top, 6)
                Text(Self.markdown(confirmationText))
                    .font(.figtree(15))
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                Button {
                    Haptics.tap()
                    Analytics.track("promo_kept", properties)
                    confirming = false
                } label: {
                    Text(L("Keep my gift")).font(.figtree(17, .bold))
                }
                .buttonStyle(PillButtonStyle(height: 54))
                .padding(.top, 20)
                Button {
                    Analytics.track("promo_dismissed", properties)
                    PromoCenter.shared.offerDismissed(offer)
                    onClose()
                } label: {
                    Text(L("No thanks, I'll let the offer go"))
                        .font(.figtree(14, .medium))
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.pressable)
                .padding(.top, 6)
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 12)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.white))
            .padding(.horizontal, 24)
        }
    }

    // MARK: Actions

    private func buy() {
        Analytics.track("promo_purchase_started", properties)
        Task {
            if await pro.purchase(product) {
                Analytics.track("promo_purchased", properties)
                PromoCenter.shared.endReminder()
                Haptics.success()
                onClose()
            }
        }
    }

    private func restore() {
        Task {
            await pro.restore()
            if pro.isPro {
                Haptics.success()
                PromoCenter.shared.endReminder()
                onClose()
            }
        }
    }

    // MARK: Helpers

    private static func markdown(_ text: String) -> AttributedString {
        var result = (try? AttributedString(markdown: text)) ?? AttributedString(text)
        for run in result.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            result[run.range].foregroundColor = Palette.ink
        }
        return result
    }

    /// The app icon at the size of the title's letters, with rounded corners.
    private static let logo: UIImage = {
        let side: CGFloat = 30
        guard let source = UIImage(named: "logo") else { return UIImage() }
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
            UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: side, height: side), cornerRadius: 8).addClip()
            source.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
        }
    }()
}

/// The blue pill of the offer, which glows and is crossed by a sheen, to draw the eye.
private struct ShineButtonStyle: ButtonStyle {
    let shine: Bool
    let animated: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(Capsule().fill(Palette.blue))
            .overlay {
                if animated {
                    TimelineView(.animation) { context in
                        GeometryReader { geo in
                            let period = 2.6
                            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
                            let progress = min(t / 0.55, 1)
                            LinearGradient(colors: [.white.opacity(0), .white.opacity(0.55), .white.opacity(0)],
                                           startPoint: .leading, endPoint: .trailing)
                                .frame(width: geo.size.width * 0.45)
                                .rotationEffect(.degrees(18))
                                .offset(x: -geo.size.width * 0.6 + progress * geo.size.width * 1.9)
                        }
                    }
                    .clipShape(Capsule())
                    .allowsHitTesting(false)
                }
            }
            .shadow(color: Palette.blue.opacity(shine ? 0.45 : 0.25), radius: shine ? 14 : 9, y: 8)
            .scaleEffect(configuration.isPressed ? 0.97 : (shine ? 1.025 : 1))
            .animation(.snappy, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.press() }
            }
    }
}

/// The pill shown in the app during the hour after closing the offer: "🎁 −50 % · 59:12". Tapping reopens it.
struct PromoReminderPill: View {
    @EnvironmentObject private var pro: ProStore
    @ObservedObject private var promo = PromoCenter.shared

    var body: some View {
        if let reminder = promo.reminder, !pro.isPro {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = Int(reminder.until.timeIntervalSince(context.date).rounded(.up))
                if left > 0 {
                    Button {
                        Haptics.tap()
                        promo.reopen()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "gift.fill").font(.system(size: 15, weight: .bold))
                            if let discount = reminder.offer.discount(from: pro.yearly) {
                                Text(discount).font(.figtree(15, .bold))
                                Text("·").font(.figtree(15, .bold)).opacity(0.7)
                            }
                            Text(Self.clock(left))
                                .font(.figtree(15, .bold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(Capsule().fill(Palette.red))
                        .shadow(color: Palette.red.opacity(0.35), radius: 10, y: 4)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(L("One-time Christmas offer") + ", " + Self.clock(left))
                    .transition(.scale.combined(with: .opacity))
                }
            }
        }
    }

    /// "59:12", or "1:02:05" over an hour.
    private static func clock(_ seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}
