import SwiftUI

// MARK: - E-mail and password

/// Sign in, or create an account, with an e-mail and a password (Supabase Auth, no confirmation e-mail).
/// Used by the account screen of the onboarding and by the profile, next to Apple and Google.
/// "Forgot password?" sends an e-mail whose link opens artura-app.com/reset/ to choose a new one.
struct EmailAuthSheet: View {
    enum Mode { case signIn, create }

    @EnvironmentObject private var user: UserStore
    @Environment(\.dismiss) private var dismiss

    @State var mode: Mode
    /// Called once signed in, after the sheet is closed.
    let onDone: () -> Void

    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var message: String?
    /// The reset e-mail was sent: the message is good news, not an error.
    @State private var notice: String?
    @FocusState private var field: Field?
    /// Height of the form, so the sheet is just as tall as what it shows.
    @State private var contentHeight: CGFloat = 460

    private enum Field { case email, password }

    /// Supabase's minimum length.
    private static let minimumPassword = 6

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    private var emailLooksValid: Bool {
        let parts = trimmedEmail.split(separator: "@")
        return parts.count == 2 && parts[1].contains(".") && !trimmedEmail.contains(" ")
    }
    private var canSubmit: Bool { emailLooksValid && password.count >= Self.minimumPassword && !busy }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    Text(mode == .create ? L("Create your account") : L("Sign in with email"))
                        .font(.figtree(24, .semibold))
                        .foregroundStyle(Palette.ink)
                    Text(mode == .create
                         ? L("Your streak, lessons and collection stay safe, on any phone.")
                         : L("Use the email and password of your Artura account."))
                        .font(.aBody)
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .padding(.bottom, 4)

                input {
                    TextField(L("Email"), text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($field, equals: .email)
                        .onSubmit { field = .password }
                }

                VStack(alignment: .leading, spacing: 6) {
                    input {
                        SecureField(L("Password"), text: $password)
                            .textContentType(mode == .create ? .newPassword : .password)
                            .submitLabel(.go)
                            .focused($field, equals: .password)
                            .onSubmit(submit)
                    }
                    if mode == .create {
                        Text(L("At least 6 characters"))
                            .font(.aCaption)
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 6)
                    }
                }

                if let message {
                    Text(message)
                        .font(.aCaption)
                        .foregroundStyle(Palette.red)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let notice {
                    Text(notice)
                        .font(.aCaption)
                        .foregroundStyle(Palette.green)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button(action: submit) {
                    if busy {
                        ProgressView().tint(.white)
                    } else {
                        Text(mode == .create ? L("Create my account") : L("Sign in"))
                    }
                }
                .buttonStyle(.primary)
                .disabled(!canSubmit)
                .opacity(canSubmit || busy ? 1 : 0.5)
                .padding(.top, 4)

                if mode == .signIn {
                    Button(L("Forgot password?"), action: forgotPassword)
                        .font(.figtree(15, .semibold))
                        .foregroundStyle(Palette.blueText)
                        .disabled(busy)
                }

                Button {
                    withAnimation(.snappy) {
                        mode = mode == .create ? .signIn : .create
                        message = nil
                        notice = nil
                    }
                } label: {
                    Text(mode == .create ? L("I already have an account") : L("New to Artura? Create an account"))
                        .font(.figtree(15, .semibold))
                        .foregroundStyle(Palette.blueText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.pressable)
                .disabled(busy)
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 24)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents([.height(contentHeight)])
        .background(Palette.bg)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { field = .email }
        }
    }

    private func input<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .font(.figtree(17, .medium))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 18)
            .frame(height: 56)
            .background(RoundedRectangle(cornerRadius: 16).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.lip, lineWidth: 1))
    }

    private func submit() {
        guard canSubmit else {
            if !emailLooksValid {
                message = L("Enter a valid email address.")
            } else if password.count < Self.minimumPassword {
                message = L("The password needs at least 6 characters.")
            }
            Haptics.warning()
            return
        }
        message = nil
        notice = nil
        busy = true
        field = nil
        let create = mode == .create
        Task {
            do {
                try await user.connectEmail(trimmedEmail, password: password, create: create)
                busy = false
                Haptics.success()
                dismiss()
                // Once the sheet is gone (the profile's sheet closes in turn).
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onDone() }
            } catch {
                busy = false
                Haptics.warning()
                message = explain(error, create: create)
            }
        }
    }

    private func forgotPassword() {
        message = nil
        notice = nil
        guard emailLooksValid else {
            message = L("Enter your email address above, then tap Forgot password.")
            field = .email
            Haptics.warning()
            return
        }
        busy = true
        Task {
            do {
                try await SupabaseAuth.sendPasswordReset(email: trimmedEmail)
                notice = L("Check your inbox: we've sent you a link to choose a new password.")
                Haptics.success()
            } catch {
                message = explain(error, create: false)
                Haptics.warning()
            }
            busy = false
        }
    }

    private func explain(_ error: Error, create: Bool) -> String {
        switch SupabaseAuth.emailProblem(error) {
        case .wrongPassword: return L("Wrong email or password.")
        case .alreadyRegistered: return L("This email already has an account. Sign in instead.")
        case .weakPassword: return L("Choose a stronger password (at least 6 characters).")
        case .invalidEmail: return L("Enter a valid email address.")
        case .tooManyAttempts: return L("Too many attempts. Please wait a minute and try again.")
        case .confirm: return L("Your account is created. Confirm your email with the link we sent you, then sign in.")
        case .network: return L("No connection. Check your internet and try again.")
        case .other: return create ? L("Couldn't create the account. Please try again.")
                                   : L("Couldn't sign in. Please try again.")
        }
    }
}

/// Opens the e-mail sheet: a small link under Apple and Google when creating an account,
/// a full button when the visitor comes to sign in.
struct EmailAuthLink: View {
    enum Style { case small, large }

    let style: Style
    let mode: EmailAuthSheet.Mode
    let onDone: () -> Void

    @State private var showSheet = false

    var body: some View {
        Button { showSheet = true } label: {
            switch style {
            case .small:
                Text(L("or continue with email"))
                    .font(.figtree(14, .medium))
                    .foregroundStyle(Palette.muted)
                    .underline()
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
            case .large:
                HStack(spacing: 10) {
                    Image(systemName: "envelope.fill")
                        .font(.system(size: 17, weight: .semibold))
                    Text(L("Sign in with email"))
                        .font(.system(size: 20, weight: .medium))
                }
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Capsule().fill(Palette.bg))
                .overlay(Capsule().stroke(Palette.lip, lineWidth: 1.5))
            }
        }
        .buttonStyle(.pressable)
        .sheet(isPresented: $showSheet) {
            // The sheet sets its own height, from its content.
            EmailAuthSheet(mode: mode, onDone: onDone)
                .presentationDragIndicator(.visible)
        }
    }
}
