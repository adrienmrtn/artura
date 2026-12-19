import SwiftUI

/// A special offer on screen (see `PromoCenter`): first a gift to tap a few times ("You have a gift!"),
/// over the app, dimmed. On the last tap it opens, confetti bursts and the offer slides up under the confetti.
/// Without gift (`gift_taps` = 0, or reopened from the pill), the offer slides up directly.
struct PromoFlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let offer: PromoPresentation
    let onClose: () -> Void

    @State private var showGift = false
    @State private var showOffer = false
    @State private var confetti: Date?
    @State private var giftCenter: CGPoint = .zero

    var body: some View {
        ZStack {
            Color.clear
            if showGift {
                PromoGiftView(taps: offer.giftTaps, center: $giftCenter, onOpen: opened)
                    .transition(.opacity)
            }
            if showOffer {
                PromoOfferScreen(offer: offer, onClose: onClose)
                    .transition(.move(edge: .bottom))
                    .zIndex(1)
            }
            if let confetti {
                ConfettiView(start: confetti, origin: giftCenter)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .zIndex(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            if offer.giftTaps > 0 {
                Analytics.track("promo_gift_viewed", offer.analytics)
                withAnimation(.easeOut(duration: 0.35)) { showGift = true }
            } else {
                presentOffer()
            }
        }
    }

    /// The last tap: confetti, and the offer comes up while it falls.
    private func opened() {
        Analytics.track("promo_gift_opened", offer.analytics)
        if !reduceMotion { confetti = .now }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { presentOffer() }
    }

    private func presentOffer() {
        Analytics.track("promo_viewed", offer.analytics)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) { showOffer = true }
        // Hidden under the offer: the gift can go.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { showGift = false }
    }
}

/// "You have a gift!": a gift to tap `taps` times. No close button: it opens, then the offer appears.
struct PromoGiftView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let taps: Int
    /// Where the gift is on screen, for the confetti.
    @Binding var center: CGPoint
    let onOpen: () -> Void

    @State private var done = 0
    @State private var bob = false

    private var open: Bool { done >= taps }
    private var remaining: Int { max(0, taps - done) }

    private var title: String {
        if open { return L("Merry Christmas!") }
        if done == 0 { return L("You have a gift!") }
        return remaining == 1 ? L("One more time!") : L("Again!")
    }

    private var subtitle: String {
        if open { return L("Your gift is opening…") }
        if done == 0 { return L("Tap it %@ times to open it.", "\(taps)") }
        return remaining == 1 ? L("It's almost open.") : L("It's moving… %@ more times.", "\(remaining)")
    }

    /// The warm light behind the gift grows with each tap.
    private var glow: Double {
        if open { return 0.6 }
        return [0.28, 0.36, 0.46][min(done, 2)]
    }

    var body: some View {
        ZStack {
            // The app stays visible behind, blurred and dimmed.
            Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark).ignoresSafeArea()
            Color(red: 0.078, green: 0.075, blue: 0.071).opacity(0.62).ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 20)
                Text(L("A gift for you").uppercased(with: AppLanguage.locale))
                    .font(.figtree(12, .bold))
                    .tracking(1.2)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color(red: 0.702, green: 0.149, blue: 0.118)))

                Text(title)
                    .font(.figtree(34, .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .contentTransition(.opacity)

                Text(subtitle)
                    .font(.figtree(17))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 32)
                    .padding(.top, 8)
                    .contentTransition(.opacity)

                gift
                    .padding(.top, 30)

                HStack(spacing: 10) {
                    ForEach(0..<taps, id: \.self) { index in
                        Circle()
                            .fill(index < done ? Color.white : Color.clear)
                            .overlay(Circle().strokeBorder(Color.white.opacity(index < done ? 0 : 0.6), lineWidth: 2))
                            .frame(width: 12, height: 12)
                    }
                }
                .padding(.top, 34)
                .accessibilityHidden(true)

                Spacer(minLength: 20)
                Spacer(minLength: 0)
            }
        }
        .environment(\.colorScheme, .dark)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { bob = true }
        }
    }

    private var gift: some View {
        Button(action: tap) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 1, green: 0.925, blue: 0.784).opacity(glow),
                                                  Color(red: 1, green: 0.925, blue: 0.784).opacity(0)],
                                         center: .center, startRadius: 0, endRadius: 102))
                    .frame(width: 300, height: 300)
                if open {
                    Image("ill_gift_open")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 370, height: 370)
                        .offset(y: -5)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                } else {
                    Image("ill_gift_closed")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 370, height: 370)
                        .offset(y: -5 + (bob && done == 0 ? -6 : 0))
                        .keyframeAnimator(initialValue: Shake(), trigger: done) { content, value in
                            content
                                .rotationEffect(.degrees(value.angle))
                                .scaleEffect(value.scale)
                        } keyframes: { _ in
                            let direction: Double = done.isMultiple(of: 2) ? 1 : -1
                            KeyframeTrack(\.angle) {
                                LinearKeyframe(0, duration: 0.01)
                                CubicKeyframe(-9 * direction, duration: 0.1)
                                CubicKeyframe(8 * direction, duration: 0.125)
                                CubicKeyframe(-4 * direction, duration: 0.125)
                                CubicKeyframe(0, duration: 0.15)
                            }
                            KeyframeTrack(\.scale) {
                                LinearKeyframe(1, duration: 0.01)
                                CubicKeyframe(1.07, duration: 0.1)
                                CubicKeyframe(1.07, duration: 0.25)
                                CubicKeyframe(1, duration: 0.15)
                            }
                        }
                }
            }
            .frame(width: 300, height: 300)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(open)
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .global)
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { center = $0 }
        .accessibilityLabel(L("Tap the gift"))
        .accessibilityHint(subtitle)
    }

    private func tap() {
        guard !open else { return }
        if done + 1 >= taps {
            Haptics.success()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { done += 1 }
            onOpen()
        } else {
            Haptics.press()
            if reduceMotion {
                done += 1
            } else {
                withAnimation(.easeOut(duration: 0.2)) { done += 1 }
            }
        }
    }

    private struct Shake {
        var angle: Double = 0
        var scale: Double = 1
    }
}

/// Confetti bursting from `origin`, then falling, for about 3 seconds.
struct ConfettiView: View {
    let start: Date
    let origin: CGPoint

    @State private var pieces: [Piece] = (0..<70).map { _ in Piece.random() }

    var body: some View {
        TimelineView(.animation) { context in
            Canvas { canvas, size in
                let t = context.date.timeIntervalSince(start)
                guard t < 3.2 else { return }
                let from = origin == .zero ? CGPoint(x: size.width / 2, y: size.height / 2) : origin
                // Air slows the burst, then gravity takes over.
                let spread = (1 - exp(-2 * t)) / 2
                for piece in pieces {
                    let x = from.x + piece.vx * spread + sin(t * 6 + piece.phase) * 8
                    let y = from.y + piece.vy * spread + 240 * t * t
                    var layer = canvas
                    layer.opacity = max(0, min(1, (3.2 - t) / 0.9))
                    layer.translateBy(x: x, y: y)
                    layer.rotate(by: .degrees(piece.spin * t))
                    let rect = CGRect(x: -piece.width / 2, y: -piece.height / 2, width: piece.width, height: piece.height)
                    let path = piece.round ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 1.5)
                    layer.fill(path, with: .color(piece.color))
                }
            }
        }
    }

    struct Piece {
        let vx: Double
        let vy: Double
        let spin: Double
        let phase: Double
        let width: Double
        let height: Double
        let round: Bool
        let color: Color

        static let colors: [Color] = [0xB3261E, 0xFFD27A, 0xFFFFFF, 0x0061EF, 0xF28B82, 0x7CC4A4, 0xFFB4A2].map { hex in
            Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
        }

        static func random() -> Piece {
            let round = Int.random(in: 0..<4) == 0
            return Piece(vx: .random(in: -420...420), vy: .random(in: -900 ... -250),
                         spin: .random(in: 200...720) * (Bool.random() ? 1 : -1), phase: .random(in: 0...6.28),
                         width: round ? 7 : 6, height: round ? 7 : 12, round: round,
                         color: colors.randomElement() ?? .white)
        }
    }
}
