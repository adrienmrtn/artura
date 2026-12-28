import SwiftUI

// MARK: - Buttons

/// Pill button with a bottom lip: it presses down on touch, with haptic feedback.
struct PillButtonStyle: ButtonStyle {
    var fill: Color = Palette.blue
    var lip: Color = Palette.blueDark
    var foreground: Color = .white
    var height: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.bodyStrong)
            .foregroundStyle(foreground)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .frame(minHeight: height)
            .background(Capsule().fill(fill))
            .offset(y: configuration.isPressed ? 3 : 0)
            .background(Capsule().fill(lip).offset(y: 3))
            .animation(.snappy, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.press() }
            }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var primary: PillButtonStyle { PillButtonStyle() }
    static var secondary: PillButtonStyle {
        PillButtonStyle(fill: Palette.card, lip: Palette.lip, foreground: Palette.ink)
    }
    static var dark: PillButtonStyle {
        // Ink turns light in dark mode: the text follows the background, the lip a mid grey.
        PillButtonStyle(fill: Palette.ink, lip: Color(light: 0x000000, dark: 0xBDB6B0), foreground: Palette.bg)
    }
}

/// Generic style: slight shrink on touch + haptic.
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.97
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.snappy, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.tap() }
            }
    }
}

extension ButtonStyle where Self == PressableStyle {
    static var pressable: PressableStyle { PressableStyle() }
}

struct TextLinkButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.figtree(15, .semibold))
                .foregroundStyle(Palette.blueText)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 48)
        }
        .buttonStyle(.pressable)
    }
}

// MARK: - Small elements

struct TagPill: View {
    let text: String
    var fill: Color = Palette.yellow
    /// Dark ink in both appearances: the default yellow fill does not change.
    var foreground: Color = Color(hex: 0x2D2C2B)
    var body: some View {
        Text(text)
            .font(.figtree(13, .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(fill))
    }
}

struct ProgressTrack: View {
    let value: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.line)
                Capsule().fill(Palette.blue)
                    .frame(width: max(8, geo.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: 8)
        .animation(.gentle, value: value)
    }
}

struct CheckBadge: View {
    var color: Color = Palette.blue
    var size: CGFloat = 28
    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: size * 0.5, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(color))
    }
}

struct StreakChip: View {
    let days: Int
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "flame.fill").foregroundStyle(Palette.orange)
            Text(days == 1 ? L("1 day") : L("%@ days", "\(days)"))
                .font(.figtree(14, .semibold))
                .foregroundStyle(Palette.ink)
                // One line, whatever the room left between the buttons.
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Capsule().fill(Palette.bg))
    }
}

// MARK: - Selectable cards

/// Selectable answer row (onboarding questions).
struct OptionRow: View {
    let title: String
    var subtitle: String? = nil
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.bodyStrong).foregroundStyle(Palette.ink)
                    if let subtitle {
                        Text(subtitle).font(.aCaption).foregroundStyle(Palette.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if selected {
                    CheckBadge().transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(selected ? Palette.mistLight : Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? Palette.blue : .clear, lineWidth: 2))
        }
        .buttonStyle(.pressable)
        .animation(.snappy, value: selected)
    }
}

// MARK: - Direction

extension View {
    /// For whatever is placed on a picture or follows a finger: in Arabic and Hebrew, SwiftUI would mirror the
    /// positions, offsets and zoom anchors, but not the picture itself. Left stays left here.
    func physicalDirection() -> some View { environment(\.layoutDirection, .leftToRight) }

    /// Back to the direction of the language, for the texts inside a `physicalDirection()` view.
    func languageDirection() -> some View {
        environment(\.layoutDirection, AppLanguage.isRightToLeft ? .rightToLeft : .leftToRight)
    }
}

// MARK: - Images

/// Artwork or illustration image, filled and cropped, with optional zoom on a point.
struct ArtImage: View {
    let name: String
    var zoom: CGFloat = 1
    var anchor: UnitPoint = .center

    var body: some View {
        GeometryReader { geo in
            picture(width: geo.size.width)
                .frame(width: geo.size.width, height: geo.size.height)
                .scaleEffect(zoom, anchor: anchor)
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
        }
        .physicalDirection()
    }

    /// Bundled asset, or picture of the online catalog (a lighter file for small frames).
    @ViewBuilder
    private func picture(width: CGFloat) -> some View {
        if name.hasPrefix("http") {
            if width <= 140, name.hasSuffix("/large.jpg") {
                RemoteImage(url: String(name.dropLast("large.jpg".count)) + "thumb.jpg")
            } else if name.hasSuffix("/large.jpg") {
                RemoteImage(url: name, placeholder: String(name.dropLast("large.jpg".count)) + "thumb.jpg")
            } else {
                RemoteImage(url: name)
            }
        } else {
            Image(name)
                .resizable()
                .scaledToFill()
        }
    }
}

// MARK: - Sky header (app screens)

struct SkyHeader<Content: View>: View {
    var height: CGFloat = 196
    @ViewBuilder var content: () -> Content
    @State private var drift = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Palette.sky
            GeometryReader { geo in
                // Wider than a phone: the clouds on the right stay at the edge.
                let more = max(0, geo.size.width - 440)
                ZStack(alignment: .topLeading) {
                    Capsule().fill(Palette.skyLight).frame(width: 70, height: 26)
                        .offset(x: (drift ? 258 : 244) + more * 0.8, y: 52)
                    Circle().fill(Palette.cloud).frame(width: 120, height: 120).offset(x: -30, y: height - 64)
                    Circle().fill(Palette.cloud).frame(width: 110, height: 110).offset(x: 290 + more, y: height - 58)
                    Circle().fill(Palette.cloud).frame(width: 90, height: 90).offset(x: 350 + more, y: height - 76)
                }
            }
            ZStack(alignment: .topLeading) { content() }.pageColumn()
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipShape(ArcHeaderShape())
        .onAppear {
            withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) { drift = true }
        }
    }
}

// MARK: - Staggered appearance

struct AppearUp: ViewModifier {
    let delay: Double
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 6)
            .onAppear {
                withAnimation(.easeOut(duration: 0.2).delay(delay * 0.5)) { shown = true }
            }
    }
}

extension View {
    /// Fades the view in from below, with a delay (for staggered reveals).
    func appearUp(_ delay: Double = 0) -> some View {
        modifier(AppearUp(delay: delay))
    }
}

// MARK: - Artura Pro lock

/// Blurs a screen reserved for Artura Pro and puts a padlock card over it, with the way to the paywall.
/// Does nothing for subscribers.
private struct ProLock: ViewModifier {
    @EnvironmentObject private var pro: ProStore
    let title: String
    /// The text under the title, given the length of the free trial in days.
    let message: (Int?) -> String
    @State private var showPaywall = false

    func body(content: Content) -> some View {
        if pro.isPro {
            content
        } else {
            content
                .blur(radius: 9)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .overlay {
                    VStack(spacing: 12) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 60, height: 60)
                            .background(Circle().fill(Palette.blue))
                        Text(title)
                            .font(.figtree(22, .bold))
                            .foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(message(pro.trialDays))
                            .font(.figtree(15))
                            .foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(L("You also unlock every lesson, the quizzes and the artwork of the day widget."))
                            .font(.figtree(14))
                            .foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(pro.trialLabel) {
                            Haptics.tap()
                            showPaywall = true
                        }
                        .buttonStyle(.primary)
                        .padding(.top, 4)
                    }
                    .multilineTextAlignment(.center)
                    .padding(22)
                    .background(RoundedRectangle(cornerRadius: 24).fill(Palette.bg))
                    .shadow(color: .black.opacity(0.12), radius: 24, y: 8)
                    .padding(.horizontal, 28)
                    .pageColumn(480)
                }
                .onAppear { Analytics.track("pro_lock_viewed", ["title": title]) }
                .fullScreenCover(isPresented: $showPaywall) {
                    PaywallScreen(onClose: { showPaywall = false })
                }
        }
    }
}

extension View {
    /// Reserves this screen for Artura Pro: blurred, with a padlock card, for everyone else.
    /// `message` gets the length of the free trial in days, nil when there is none to promise.
    func proLocked(title: String, message: @escaping (Int?) -> String) -> some View {
        modifier(ProLock(title: title, message: message))
    }
}
