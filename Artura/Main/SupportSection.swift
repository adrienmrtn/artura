import StoreKit
import SwiftUI

/// Profile rows added under the settings: library, widget, reminder time, language, and ways to support the app.
struct SupportSection: View {
    @Environment(\.requestReview) private var requestReview
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var user: UserStore
    @EnvironmentObject private var pro: ProStore
    @State private var showPaywall = false
    @State private var showLibrary = false
    @State private var showSignIn = false
    @State private var showAccountMenu = false
    @State private var confirmDelete = false
    @State private var accountError: String?
    @State private var showWidget = AppDebug.string("profileSheet") == "widget"
    /// Test builds: why "Simulate the offer" opened nothing.
    @State private var promoTestError: String?

    private var shareText: String {
        var text = L("I'm learning art with Artura: one masterpiece a day, and the story behind it.")
        if let url = AppLinks.appStore { text += " \(url.absoluteString)" }
        return text
    }

    /// The reminder time as a date, for the time picker.
    private var reminderTime: Binding<Date> {
        Binding(
            get: {
                let minutes = user.profile.reminderMinutes
                return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                let minutes = (parts.hour ?? 8) * 60 + (parts.minute ?? 30)
                user.profile.reminderMinutes = minutes
                if user.profile.reminderOn { Reminder.scheduleDaily(atMinutes: minutes) }
            }
        )
    }

    private func mail(subject: String) -> URL? {
        let encoded = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "mailto:\(AppLinks.supportEmail)?subject=\(encoded)")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Settings")).font(.aHeading).foregroundStyle(Palette.ink).padding(.top, 4)

            VStack(spacing: 0) {
                Button {
                    Haptics.tap()
                    showLibrary = true
                } label: {
                    row("books.vertical.fill", L("My library"), detail: L("Favorites, saved and history"))
                }
                .buttonStyle(.pressable)
                Divider()
                Button {
                    Haptics.tap()
                    // The widget is part of Artura Pro.
                    if pro.isPro { showWidget = true } else { showPaywall = true }
                } label: {
                    row("square.grid.2x2.fill", L("Widget"), detail: L("The artwork of the day on your Home Screen"),
                        trailing: pro.isPro ? "chevron.right" : "lock.fill")
                }
                .buttonStyle(.pressable)
                Divider()
                DatePicker(selection: reminderTime, displayedComponents: .hourAndMinute) {
                    rowLabel("bell.fill", L("Reminder time"),
                             detail: user.profile.reminderOn ? L("Every day") : L("Reminder is off"))
                }
                .tint(Palette.blue)
                .frame(minHeight: 56)
                Divider()
                Button {
                    Haptics.tap()
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    row("globe", L("Language"), detail: AppLanguage.locale.localizedString(forIdentifier: AppLanguage.code)?.capitalized(with: AppLanguage.locale) ?? "English", trailing: "arrow.up.right")
                }
                .buttonStyle(.pressable)
                Divider()
                Button {
                    Haptics.tap()
                    if user.accountProvider == nil { showSignIn = true } else { showAccountMenu = true }
                } label: {
                    row("person.crop.circle.fill", user.accountProvider == nil ? L("Sign in") : L("Account"),
                        detail: accountDetail)
                }
                .buttonStyle(.pressable)
            }
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Palette.card))

            Text(L("Support Artura")).font(.aHeading).foregroundStyle(Palette.ink).padding(.top, 4)

            VStack(spacing: 0) {
                ShareLink(item: shareText) {
                    row("square.and.arrow.up", L("Share Artura"), detail: L("Learn art with your friends"))
                }
                .buttonStyle(.pressable)
                Divider()
                Button {
                    Haptics.tap()
                    Analytics.track("gift_opened")
                    openURL(AppLinks.gift)
                } label: {
                    row("gift.fill", L("Give Artura"), detail: L("A year of Artura Pro, as a gift"), trailing: "arrow.up.right")
                }
                .buttonStyle(.pressable)
                Divider()
                Button {
                    Haptics.tap()
                    requestReview()
                } label: {
                    row("star.fill", L("Rate the app"), detail: L("It really helps"))
                }
                .buttonStyle(.pressable)
                if !AppLinks.supportEmail.isEmpty {
                    Divider()
                    Button {
                        Haptics.tap()
                        if let url = mail(subject: L("A feature idea for Artura")) { openURL(url) }
                    } label: {
                        row("lightbulb.fill", L("Request a feature"), detail: L("Tell us what you'd like to see"))
                    }
                    .buttonStyle(.pressable)
                    Divider()
                    Button {
                        Haptics.tap()
                        if let url = mail(subject: L("Artura support")) { openURL(url) }
                    } label: {
                        row("envelope.fill", L("Support"), detail: AppLinks.supportEmail)
                    }
                    .buttonStyle(.pressable)
                }
                Divider()
                Button {
                    Haptics.tap()
                    Analytics.track("ambassador_opened")
                    openURL(AppLinks.ambassador)
                } label: {
                    row("megaphone.fill", L("Become an ambassador"), detail: L("Help us spread the word"), trailing: "arrow.up.right")
                }
                .buttonStyle(.pressable)
                Divider()
                Button {
                    Haptics.tap()
                    Analytics.track("other_apps_opened")
                    openURL(AppLinks.otherApps)
                } label: {
                    row("sparkles", L("Discover our other apps"), detail: L("Made by the same team"), trailing: "arrow.up.right")
                }
                .buttonStyle(.pressable)
            }
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Palette.card))

            LegalLinks()

            // Test builds only (Xcode, TestFlight): opens the special offer whatever the rules say.
            if PromoCenter.isTestBuild {
                Text("Tests").font(.aHeading).foregroundStyle(Palette.ink).padding(.top, 4)
                VStack(spacing: 0) {
                    Button {
                        Haptics.tap()
                        Task {
                            if !(await PromoCenter.shared.simulate()) {
                                promoTestError = "L'App Store n'a pas donné le produit de l'offre. Vérifie qu'il est dans Artura.storekit (simulateur) ou dans App Store Connect."
                            }
                        }
                    } label: {
                        row("gift.fill", "Simuler l'offre de Noël", detail: "Visible seulement en Xcode et TestFlight")
                    }
                    .buttonStyle(.pressable)
                    Divider()
                    Button {
                        Haptics.tap()
                        PromoCenter.shared.resetShows()
                    } label: {
                        row("arrow.counterclockwise", "Remettre l'offre à zéro", detail: "Elle peut réapparaître comme pour un nouveau visiteur")
                    }
                    .buttonStyle(.pressable)
                }
                .padding(.horizontal, 16)
                .background(RoundedRectangle(cornerRadius: 16).fill(Palette.card))
            }
        }
        .fullScreenCover(isPresented: $showPaywall) {
            PaywallScreen(onClose: { showPaywall = false })
        }
        .alert("Offre introuvable", isPresented: Binding(get: { promoTestError != nil }, set: { if !$0 { promoTestError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(promoTestError ?? "")
        }
        .sheet(isPresented: $showWidget) {
            WidgetGuideView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showLibrary) {
            LibraryView(tab: .favorites)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSignIn) {
            SignInSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .confirmationDialog(L("Account"), isPresented: $showAccountMenu, titleVisibility: .visible) {
            Button(L("Sign out")) {
                Task { await user.signOut() }
            }
            Button(L("Delete my account"), role: .destructive) { confirmDelete = true }
            Button(L("Cancel"), role: .cancel) {}
        }
        .alert(L("Delete your account?"), isPresented: $confirmDelete) {
            Button(L("Delete"), role: .destructive) {
                Task {
                    do {
                        try await user.deleteAccount()
                    } catch {
                        accountError = L("Couldn't delete the account. Check your connection and try again.")
                    }
                }
            }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("Your progress saved online will be deleted. It stays on this phone."))
        }
        .alert(accountError ?? "", isPresented: Binding(get: { accountError != nil },
                                                         set: { if !$0 { accountError = nil } })) {
            Button(L("OK"), role: .cancel) {}
        }
    }

    private var accountDetail: String {
        switch user.accountProvider {
        case "apple": return L("Signed in with Apple")
        case "google": return L("Signed in with Google")
        case "email": return SupabaseAuth.email ?? L("Signed in with email")
        default: return L("Save your progress online")
        }
    }

    private func rowLabel(_ symbol: String, _ title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.blue)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Palette.mist))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.figtree(15, .semibold)).foregroundStyle(Palette.ink)
                Text(detail).font(.aCaption).foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }

    private func row(_ symbol: String, _ title: String, detail: String, trailing: String = "chevron.right") -> some View {
        HStack(spacing: 12) {
            rowLabel(symbol, title, detail: detail)
            Spacer()
            Image(systemName: trailing)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Palette.muted)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

/// Sign in from the profile, for those who skipped it in the onboarding.
struct SignInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                Text(L("Save your progress"))
                    .font(.figtree(24, .semibold))
                    .foregroundStyle(Palette.ink)
                Text(L("Your streak, lessons and collection come back on any iPhone."))
                    .font(.aBody)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(.aCaption)
                    .foregroundStyle(Palette.red)
                    .multilineTextAlignment(.center)
            }
            SignInButtons(message: $message) { dismiss() }
            EmailAuthLink(style: .small, mode: .create) { dismiss() }
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.bg)
    }
}
