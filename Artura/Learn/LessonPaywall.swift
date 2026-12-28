import SwiftUI
import StoreKit

/// Paywall shown inside a lesson, built around the painting being read.
/// Used when a free reader reaches the quiz, or goes on with a second lesson in the same day.
struct LessonPaywall: View {
    @EnvironmentObject private var pro: ProStore
    let artwork: Artwork
    let title: String
    let subtitle: String
    /// Label of the way out ("Not now", "Leave this lesson"…).
    let closeTitle: String
    /// Seconds before the way out appears.
    var closeDelay: Double = 0
    /// Shows, under the subtitle, the time left before tomorrow's free lesson.
    var showsNextLessonTimer = false
    let onClose: () -> Void
    /// Called once the subscription is active.
    let onUnlocked: () -> Void

    @State private var canClose = false
    @State private var short = false

    private let benefits = [
        L("Every lesson, as many as you like each day"),
        L("The quiz at the end of each lesson"),
        L("All games and training"),
        L("The artwork of the day widget")
    ]

    /// Time left until midnight, when the next free lesson opens: "07:42:15".
    private func timeLeft(at now: Date) -> String {
        let calendar = Calendar.current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let seconds = max(0, Int(midnight.timeIntervalSince(now)))
        return String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }

    private var priceLine: String? {
        guard let yearly = pro.yearly else { return nil }
        if let days = pro.trialDays {
            return L("%@ days free, then %@ per year", "\(days)", yearly.displayPrice)
        }
        return L("%@ per year", yearly.displayPrice)
    }

    var body: some View {
        VStack(spacing: 0) {
            // The painting of the lesson, under the arc
            ArtImage(name: artwork.image, anchor: artwork.focusPoint)
                .frame(height: short ? 170 : showsNextLessonTimer ? 250 : 300)
                .clipShape(ArcHeaderShape())
                .overlay(alignment: .bottom) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(Circle().fill(Palette.blue))
                        .overlay(Circle().stroke(Palette.bg, lineWidth: 4))
                        .offset(y: -12)
                }
                .ignoresSafeArea(edges: .top)

            VStack(spacing: 0) {
                FitScroll {
                    VStack(spacing: 0) {
                        VStack(spacing: 10) {
                            Text(title)
                                .font(.figtree(28, .bold))
                                .foregroundStyle(Palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(subtitle)
                                .font(.aBody)
                                .foregroundStyle(Palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                            if showsNextLessonTimer {
                                TimelineView(.periodic(from: .now, by: 1)) { context in
                                    HStack(spacing: 6) {
                                        Image(systemName: "clock.fill").font(.system(size: 13, weight: .semibold))
                                        Text(L("Next free lesson in %@", timeLeft(at: context.date)))
                                            .font(.figtree(15, .semibold))
                                            .monospacedDigit()
                                    }
                                    .foregroundStyle(Palette.blueText)
                                    .padding(.horizontal, 14)
                                    .frame(height: 34)
                                    .background(Capsule().fill(Palette.mist))
                                }
                                .padding(.top, 4)
                            }
                        }
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .appearUp(0.05)

                        VStack(alignment: .leading, spacing: 10) {
                            Text(L("With Artura Pro, you also unlock:"))
                                .font(.figtree(15, .semibold)).foregroundStyle(Palette.ink)
                            ForEach(Array(benefits.enumerated()), id: \.offset) { i, benefit in
                                HStack(spacing: 10) {
                                    Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Palette.green)
                                    Text(benefit).font(.figtree(15)).foregroundStyle(Palette.ink)
                                }
                                .appearUp(0.1 + 0.06 * Double(i))
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Palette.card))
                        .padding(.horizontal, 24)
                        .padding(.top, 16)
                    }
                }
                .padding(.top, -24)

                VStack(spacing: 2) {
                    if let error = pro.lastError {
                        Text(error).font(.aCaption).foregroundStyle(Palette.red)
                            .multilineTextAlignment(.center)
                            .padding(.bottom, 4)
                    }
                    PlanButton(product: pro.yearly,
                               title: pro.trialDays == nil ? L("Unlock Artura Pro") : L("Start free trial"),
                               action: purchase)

                    Text(priceLine ?? (pro.isLoading ? " " : L("Price unavailable")))
                        .font(.figtree(14))
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)

                    TextLinkButton(title: closeTitle) {
                        Analytics.track("paywall_closed", ["kind": "lesson", "title": title, "artwork": artwork.id])
                        if !pro.isPro { PromoCenter.shared.fire(.afterPaywall, delay: 0.8) }
                        onClose()
                    }
                        .opacity(canClose ? 1 : 0)
                        .disabled(!canClose)
                    LegalLinks(onRestore: {
                        Task {
                            await pro.restore()
                            if pro.isPro {
                                Haptics.success()
                                onUnlocked()
                            }
                        }
                    })
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 4)
            }
            .pageColumn()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .shortScreen($short)
        .background(Palette.bg)
        .edgeToEdge()
        .task {
            if pro.products.isEmpty { await pro.loadProducts() }
        }
        .onAppear { Analytics.track("paywall_viewed", ["kind": "lesson", "title": title, "artwork": artwork.id]) }
        .task {
            if closeDelay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(closeDelay * 1_000_000_000))
            }
            withAnimation(.easeInOut(duration: 0.6)) { canClose = true }
        }
    }

    private func purchase() {
        guard let product = pro.yearly else { return }
        Task {
            if await pro.purchase(product) {
                Haptics.success()
                onUnlocked()
            }
        }
    }
}
