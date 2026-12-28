import SwiftUI
import UserNotifications

@main
struct ArturaApp: App {
    @StateObject private var content = ContentStore()
    @StateObject private var user = UserStore()
    @StateObject private var pro = ProStore()
    /// Language of the interface: changing it (onboarding) redraws the app in the new language.
    @State private var language = AppLanguage.code
    /// Light by default; dark or the phone's setting can be chosen in the profile.
    @AppStorage(Appearance.key) private var appearance: Appearance = .light

    init() {
        FontRegistrar.registerAll()
        // Before the app has finished launching: iOS then gives it the reminder that opened it.
        UNUserNotificationCenter.current().delegate = ReminderTap.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(content)
                .environmentObject(user)
                .environmentObject(pro)
                .preferredColorScheme(appearance.colorScheme)
                .onAppear { appearance.apply() }
                .onChange(of: appearance) { _, chosen in chosen.apply() }
                .tint(Palette.blue)
                .onOpenURL { url in
                    if let id = WidgetLink.artwork(in: url) {
                        LessonLink.shared.request(id)
                    } else {
                        Task { await RevenueCatBridge.redeem(url) }
                    }
                }
                .environment(\.locale, Locale(identifier: language))
                .environment(\.layoutDirection, AppLanguage.isRightToLeft ? .rightToLeft : .leftToRight)
                .environment(\.appLanguage, language)
                .onReceive(NotificationCenter.default.publisher(for: .appLanguageChanged)) { _ in
                    // Language.swift is shared with the widget, which has no analytics: recorded here.
                    Analytics.track("language_changed", ["from": language, "to": AppLanguage.code])
                    language = AppLanguage.code
                    content.languageChanged()
                }
        }
    }
}

/// The current interface language, for views that must be rebuilt when it changes.
private struct AppLanguageKey: EnvironmentKey {
    static let defaultValue = AppLanguage.code
}

extension EnvironmentValues {
    var appLanguage: String {
        get { self[AppLanguageKey.self] }
        set { self[AppLanguageKey.self] = newValue }
    }
}

struct RootView: View {
    @EnvironmentObject private var user: UserStore
    @EnvironmentObject private var content: ContentStore
    @EnvironmentObject private var pro: ProStore
    @ObservedObject private var promo = PromoCenter.shared
    @ObservedObject private var link = LessonLink.shared
    @AppStorage(Appearance.key) private var appearance: Appearance = .light
    @Environment(\.appLanguage) private var language
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var side = SideInsets()
    @State private var screenWidth: CGFloat = 0
    private var wide: Bool { sizeClass == .regular }
    @State private var splash = !OnboardingDebug.flag("noSplash")

    var body: some View {
        ZStack {
            app
            if splash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .onAppear {
            Analytics.track("app_opened", [
                "onboarded": user.profile.onboarded,
                "streak": user.streak,
                "lessons_completed": user.profile.completedLessons.count
            ])
        }
        .onChange(of: scenePhase) { _, phase in
            // Whatever is waiting leaves before the app is suspended.
            if phase == .background { Analytics.flush() }
            if phase == .active {
                Analytics.flush()
                // A new day, perhaps: the feed and the widget show its artwork.
                content.becameActive()
                Reminder.restore(on: user.profile.reminderOn, minutes: user.profile.reminderMinutes)
                // Progress saved from another phone comes back here too.
                Task { await user.refreshFromAccount() }
                // The App Store was out of reach: the prices are asked again.
                if pro.products.isEmpty { Task { await pro.loadProducts() } }
            }
        }
        .task {
            // Wait for the logo animation to play, then the app fades in.
            if OnboardingDebug.flag("holdSplash") { return }
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            withAnimation(.easeInOut(duration: 0.45)) { splash = false }
        }
        // The widget or a reminder was tapped: its lesson, as soon as the app can show it.
        .onAppear(perform: openLinkedLesson)
        .onChange(of: link.requested) { _, _ in openLinkedLesson() }
        .onChange(of: splash) { _, _ in openLinkedLesson() }
        .onChange(of: user.profile.onboarded) { _, _ in openLinkedLesson() }
        .onChange(of: content.artworks.count) { _, _ in openLinkedLesson() }
        .task {
            // Special offers (Christmas…), from the Supabase table promo_campaigns.
            await PromoCenter.shared.load(pro: pro)
        }
        .fullScreenCover(item: $promo.presented) { offer in
            PromoFlowView(offer: offer, onClose: { promo.presented = nil })
                .environmentObject(pro)
                // See-through: the gift appears over the app, dimmed.
                .presentationBackground(.clear)
        }
    }

    private func openLinkedLesson() {
        guard link.requested != nil, !splash, user.profile.onboarded else { return }
        // Once the main app has appeared and loaded the saved catalog.
        DispatchQueue.main.async {
            link.open(from: content) { artwork in
                CourseFlow(artwork: artwork, alwaysFree: true)
                    .environmentObject(content)
                    .environmentObject(user)
                    .environmentObject(pro)
                    .preferredColorScheme(appearance.colorScheme)
                    .tint(Palette.blue)
                    .environment(\.locale, Locale(identifier: language))
                    .environment(\.layoutDirection, AppLanguage.isRightToLeft ? .rightToLeft : .leftToRight)
                    .environment(\.appLanguage, language)
            }
        }
    }

    private var app: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            if let type = AppDebug.string("studio"), let art = content.artwork("nuit"),
               let block = art.lesson.first(where: { $0.type == type }) {
                // Debug captures: a painting full screen (`-studio tour -studioStep 2`).
                PaintingStudio(artwork: art, block: block) {}
            } else if user.profile.onboarded {
                MainTabView()
                    .id(language)
                    .transition(.opacity.combined(with: .scale(scale: 1.03)))
            } else {
                // On a wide screen, the onboarding keeps a phone width, centered. The rest uses the whole screen.
                OnboardingFlow()
                    .environment(\.bleedWidth, wide ? screenWidth : nil)
                    .frame(maxWidth: wide ? 520 : .infinity)
                    .padding(.leading, wide ? max(0, side.trailing - side.leading) : 0)
                    .padding(.trailing, wide ? max(0, side.leading - side.trailing) : 0)
                    .transition(.opacity)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity)
        .background(Palette.bg.ignoresSafeArea())
        .background { SideReader { side = $0; screenWidth = $1 } }
        .animation(.gentle, value: user.profile.onboarded)
    }
}

// MARK: - Animated launch screen

struct SplashView: View {
    @State private var logoIn = false
    @State private var halo = false
    @State private var letters = 0
    @State private var mottoIn = false

    private let name = Array("Artura")

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            VStack(spacing: 22) {
                ZStack {
                    // Halo that expands once behind the logo.
                    RoundedRectangle(cornerRadius: 34)
                        .stroke(Palette.yellow.opacity(0.7), lineWidth: 3)
                        .frame(width: 128, height: 128)
                        .scaleEffect(halo ? 1.45 : 1)
                        .opacity(halo ? 0 : (logoIn ? 1 : 0))
                    Image("logo")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 128, height: 128)
                        .clipShape(RoundedRectangle(cornerRadius: 30))
                        .shadow(color: .black.opacity(0.16), radius: 18, y: 10)
                        .scaleEffect(logoIn ? 1 : 0.72)
                        .opacity(logoIn ? 1 : 0)
                }

                VStack(spacing: 8) {
                    HStack(spacing: 0) {
                        ForEach(Array(name.enumerated()), id: \.offset) { i, letter in
                            Text(String(letter))
                                .font(.figtree(46, .bold))
                                .foregroundStyle(Palette.ink)
                                .opacity(i < letters ? 1 : 0)
                                .offset(y: i < letters ? 0 : 12)
                        }
                    }
                    Text(L("Your daily dose of art, in your pocket"))
                        .font(.figtree(16, .medium))
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center)
                        .opacity(mottoIn ? 1 : 0)
                        .offset(y: mottoIn ? 0 : 8)
                }
            }
            .padding(.horizontal, 32)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Artura. Your daily dose of art, in your pocket."))
        .onAppear(perform: play)
    }

    private func play() {
        withAnimation(.easeOut(duration: 0.55)) { logoIn = true }
        withAnimation(.easeOut(duration: 0.9).delay(0.5)) { halo = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { Haptics.soft() }
        for i in 1...name.count {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55 + Double(i) * 0.07) {
                withAnimation(.easeOut(duration: 0.3)) { letters = i }
            }
        }
        withAnimation(.easeOut(duration: 0.5).delay(1.25)) { mottoIn = true }
    }
}
