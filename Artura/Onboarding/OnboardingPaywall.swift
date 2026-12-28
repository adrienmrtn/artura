import SwiftUI
import StoreKit

// End of the onboarding: the surprise, the gift (free trial), "no commitment",
// how the trial works, then the last-minute offer when leaving.

enum Legal {
    /// Artura's own pages, on the site of Vik Studios (the ones the store listings point to).
    static let terms = URL(string: "https://vikstudios.com/artura/terms")
    static let privacy = URL(string: "https://vikstudios.com/artura")
}

/// Terms, privacy policy and, on the paywalls, the button that restores the purchases.
struct LegalLinks: View {
    var onRestore: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            if let terms = Legal.terms {
                Link(L("Terms"), destination: terms).frame(maxWidth: .infinity)
            }
            if let privacy = Legal.privacy {
                Link(L("Privacy Policy"), destination: privacy).frame(maxWidth: .infinity)
            }
            if let onRestore {
                Button(L("Restore Purchase"), action: onRestore).frame(maxWidth: .infinity)
            }
        }
        .font(.figtree(13))
        .foregroundStyle(Palette.muted)
        .tint(Palette.muted)
        .multilineTextAlignment(.center)
        .frame(minHeight: 40)
    }
}

private func dayCountWord(_ days: Int) -> String {
    switch days {
    // L: number word starting the sentence "%@ days, everything unlocked."
    case 3: return L("Three")
    case 7: return L("Seven")
    case 14: return L("Fourteen")
    default: return "\(days)"
    }
}

// MARK: - Isometric drawing (gift box)

/// Projects a point (x, y, z) of a unit cube onto the screen, in isometric view.
/// The corner closest to the viewer, (1, 1, 0), lands at the bottom center of the frame.
private struct Iso {
    let rect: CGRect
    var unit: CGFloat { rect.width / 1.732 }

    func point(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CGPoint {
        CGPoint(x: rect.midX + (x - y) * 0.866 * unit,
                y: rect.maxY - unit + (x + y) * 0.5 * unit - z * unit)
    }
}

/// A flat face defined by its corners in cube space.
private struct IsoFace: Shape {
    let corners: [[CGFloat]]

    func path(in rect: CGRect) -> Path {
        let iso = Iso(rect: rect)
        var p = Path()
        for (i, c) in corners.enumerated() {
            let point = iso.point(c[0], c[1], c[2])
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
        return p
    }
}

/// The ribbon bow, sitting at the center of the lid.
private struct IsoBow: Shape {
    let height: CGFloat

    func path(in rect: CGRect) -> Path {
        let c = Iso(rect: rect).point(0.5, 0.5, height)
        var p = Path()
        // Two loops
        p.move(to: c)
        p.addCurve(to: c, control1: CGPoint(x: c.x - 58, y: c.y - 44), control2: CGPoint(x: c.x - 64, y: c.y + 4))
        p.move(to: c)
        p.addCurve(to: c, control1: CGPoint(x: c.x + 58, y: c.y - 44), control2: CGPoint(x: c.x + 64, y: c.y + 4))
        // Two tails
        p.move(to: c)
        p.addLine(to: CGPoint(x: c.x - 20, y: c.y + 26))
        p.addLine(to: CGPoint(x: c.x - 6, y: c.y + 20))
        p.closeSubpath()
        p.move(to: c)
        p.addLine(to: CGPoint(x: c.x + 20, y: c.y + 26))
        p.addLine(to: CGPoint(x: c.x + 6, y: c.y + 20))
        p.closeSubpath()
        p.addEllipse(in: CGRect(x: c.x - 9, y: c.y - 8, width: 18, height: 16))
        return p
    }
}

/// Gift box in isometric view. Closed, it waits; opened, the lid lifts and light pours out.
struct GiftBox: View {
    let opened: Bool

    private let h: CGFloat = 0.82
    private let t: CGFloat = 0.2
    private let m: CGFloat = 0.07

    private static let outline = Color(hex: 0x0A1830)
    private static let ribbon = Palette.yellow
    private static let ribbonShade = Color(hex: 0xD98E00)

    var body: some View {
        ZStack {
            // Ground shadow
            IsoFace(corners: [[-0.14, -0.14, 0], [1.14, -0.14, 0], [1.14, 1.14, 0], [-0.14, 1.14, 0]])
                .fill(Palette.blueDark.opacity(0.16))
                .blur(radius: 10)

            // The body of the box
            face([[0, 0, h], [1, 0, h], [1, 1, h], [0, 1, h]], Self.outline)
            face([[0, 1, 0], [1, 1, 0], [1, 1, h], [0, 1, h]], Palette.blue)
            face([[1, 1, 0], [1, 0, 0], [1, 0, h], [1, 1, h]], Color(hex: 0x132744))
            face([[0.4, 1, 0], [0.6, 1, 0], [0.6, 1, h], [0.4, 1, h]], Self.ribbon)
            face([[1, 0.6, 0], [1, 0.4, 0], [1, 0.4, h], [1, 0.6, h]], Self.ribbonShade)

            // The light coming out of the box
            Ellipse()
                .fill(RadialGradient(colors: [Color(hex: 0xFFE9B0), Palette.yellow.opacity(0.55), Palette.yellow.opacity(0)],
                                     center: .center, startRadius: 2, endRadius: 78))
                .frame(width: 160, height: 120)
                .offset(y: -48)
                .opacity(opened ? 1 : 0)

            // The lid
            lid
                .offset(x: opened ? 8 : 0, y: opened ? -86 : 0)
                .rotationEffect(.degrees(opened ? -11 : 0))
        }
        .frame(width: 190, height: 200)
        .accessibilityHidden(true)
    }

    private var lid: some View {
        let top = h + t
        return ZStack {
            face([[-m, 1 + m, h], [1 + m, 1 + m, h], [1 + m, 1 + m, top], [-m, 1 + m, top]], Color(hex: 0x27487A))
            face([[1 + m, 1 + m, h], [1 + m, -m, h], [1 + m, -m, top], [1 + m, 1 + m, top]], Color(hex: 0x1A3560))
            face([[-m, -m, top], [1 + m, -m, top], [1 + m, 1 + m, top], [-m, 1 + m, top]], Color(hex: 0x2F5591))
            face([[0.4, 1 + m, h], [0.6, 1 + m, h], [0.6, 1 + m, top], [0.4, 1 + m, top]], Self.ribbon)
            face([[1 + m, 0.6, h], [1 + m, 0.4, h], [1 + m, 0.4, top], [1 + m, 0.6, top]], Self.ribbonShade)
            face([[-m, 0.4, top], [1 + m, 0.4, top], [1 + m, 0.6, top], [-m, 0.6, top]], Self.ribbon)
            face([[0.4, -m, top], [0.6, -m, top], [0.6, 1 + m, top], [0.4, 1 + m, top]], Self.ribbon)
            IsoBow(height: top)
                .fill(Color(hex: 0xFFCB52))
                .overlay(IsoBow(height: top).stroke(Self.outline, style: StrokeStyle(lineWidth: 2, lineJoin: .round)))
        }
    }

    private func face(_ corners: [[CGFloat]], _ color: Color) -> some View {
        IsoFace(corners: corners)
            .fill(color)
            .overlay(IsoFace(corners: corners).stroke(Self.outline, style: StrokeStyle(lineWidth: 2, lineJoin: .round)))
    }
}

// MARK: - 1 · The surprise, then the gift opening

struct GiftScreen: View {
    let offer: TrialOffer
    let onNext: () -> Void

    @State private var opened = OnboardingDebug.flag("onbGiftOpen")
    @State private var short = false
    @State private var wobble = false
    @State private var twinkle = false

    var body: some View {
        ZStack {
            RaysBackground()
                .bleeds()
                .opacity(opened ? 1 : 0)

            VStack(spacing: 0) {
                if short {
                    FitScroll(alignment: .center) {
                        VStack(spacing: 0) {
                            head
                            box
                        }
                    }
                } else {
                    head
                    Spacer(minLength: 20)
                    box
                    Spacer(minLength: 20)
                }

                Button(opened ? L("Claim my gift") : L("Open my surprise")) {
                    if opened { onNext() } else { open() }
                }
                .buttonStyle(.primary)

                Text(L("No commitment. Cancel anytime."))
                    .font(.aSmall)
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 36)
                    .opacity(opened ? 1 : 0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .shortScreen($short)
        .background(Palette.bg)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) { wobble = true }
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { twinkle = true }
        }
    }

    private var head: some View {
        Group {
            if opened {
                VStack(spacing: 12) {
                    Text(L("Before you start, all of Artura is on us."))
                        .font(.figtree(32, .bold))
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(L("%@ days, everything unlocked. You'll see, it changes everything.", dayCountWord(offer.trialDays)))
                        .font(.figtree(17))
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .padding(.top, 36)
                .transition(.opacity.combined(with: .offset(y: 14)))
            } else {
                MascotBubble(mascotSize: 118) {
                    VStack(spacing: 6) {
                        Text(L("And the best for last…"))
                            .font(.aTitleSmall)
                            .foregroundStyle(Palette.ink)
                        Text(L("I have a surprise for you."))
                            .font(.figtree(17))
                            .foregroundStyle(Palette.muted)
                    }
                }
                .padding(.top, 8)
                .transition(.opacity.combined(with: .offset(y: -14)))
            }
        }
        .enter()
    }

    private var box: some View {
        ZStack {
            GiftBox(opened: opened)
                .rotationEffect(.degrees(opened ? 0 : (wobble ? 2.2 : -2.2)), anchor: .bottom)
            sparkle(size: 22, x: -112, y: -70, delay: 0.25)
            sparkle(size: 16, x: 104, y: -96, delay: 0.4)
            sparkle(size: 14, x: 118, y: 6, delay: 0.55)
            sparkle(size: 12, x: -96, y: 30, delay: 0.7)
        }
        // Smaller on a short screen, and clear of the text above once the lid is in the air.
        .scaleEffect(short ? 0.8 : 1)
        .frame(height: short ? 160 : nil)
        .padding(.top, short ? 84 : 60)
        .enter(2)
    }

    private func sparkle(size: CGFloat, x: CGFloat, y: CGFloat, delay: Double) -> some View {
        Sparkle()
            .fill(Palette.yellow)
            .frame(width: size, height: size)
            .scaleEffect(opened ? (twinkle ? 1.15 : 0.8) : 0.1)
            .opacity(opened ? 1 : 0)
            .offset(x: x, y: y)
            .animation(.settle.delay(delay), value: opened)
    }

    private func open() {
        Haptics.heavy()
        withAnimation(.settle) { opened = true }
        for i in 1...3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14 * Double(i)) { Haptics.rigid() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { Haptics.success() }
    }
}

// MARK: - 2 · No commitment

/// Pie slice, for the dial.
private struct PieSlice: Shape {
    let start: Angle
    let end: Angle

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.move(to: center)
        p.addArc(center: center, radius: min(rect.width, rect.height) / 2, startAngle: start, endAngle: end, clockwise: false)
        p.closeSubpath()
        return p
    }
}

/// Trial watch: one slice per day, the last one in green. The hand stops the day before the end.
struct TrialClock: View {
    let days: Int
    @State private var run = false

    private var slice: Double { 360 / Double(max(1, days)) }
    private static let outline = Color(hex: 0x0A1830)

    var body: some View {
        ZStack {
            // Ring and crown
            Circle().stroke(Palette.yellow, lineWidth: 7).frame(width: 34, height: 34).offset(y: -122)
            RoundedRectangle(cornerRadius: 5)
                .fill(Palette.yellow)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Self.outline, lineWidth: 2))
                .frame(width: 30, height: 22)
                .offset(y: -100)

            Circle().fill(Palette.yellow).overlay(Circle().stroke(Self.outline, lineWidth: 2.5))
                .frame(width: 188, height: 188)
            Circle().fill(.white).frame(width: 152, height: 152)
            PieSlice(start: .degrees(270 - slice), end: .degrees(270))
                .fill(Palette.green)
                .frame(width: 152, height: 152)
            ForEach(0..<max(1, days), id: \.self) { i in
                Rectangle()
                    .fill(Self.outline)
                    .frame(width: 2, height: 76)
                    .offset(y: -38)
                    .rotationEffect(.degrees(Double(i) * slice))
            }
            Circle().stroke(Self.outline, lineWidth: 2.5).frame(width: 152, height: 152)

            // The hand stops at the start of the last day.
            Capsule()
                .fill(Self.outline)
                .frame(width: 6, height: 62)
                .offset(y: -27)
                .rotationEffect(.degrees(run ? 360 - slice * 0.84 : 0))
            Circle().fill(Palette.orange).overlay(Circle().stroke(Self.outline, lineWidth: 2))
                .frame(width: 16, height: 16)
        }
        .frame(width: 200, height: 260)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.8).delay(0.7)) { run = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { Haptics.rigid() }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 2 · A notification the day before the trial ends

/// Preview of the notification sent the day before the end.
struct TrialNotificationPreview: View {
    var large: Bool = false

    var body: some View {
        HStack(spacing: large ? 12 : 10) {
            Image("logo")
                .resizable()
                .scaledToFill()
                .frame(width: large ? 44 : 30, height: large ? 44 : 30)
                .clipShape(RoundedRectangle(cornerRadius: large ? 10 : 7))
            VStack(alignment: .leading, spacing: large ? 2 : 0) {
                Text(L("Your trial ends tomorrow"))
                    .font(.figtree(large ? 16 : 13, .bold))
                    .foregroundStyle(Palette.ink)
                Text(L("Come back to your artworks."))
                    .font(.figtree(large ? 14 : 12))
                    .foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
            if large {
                Text(L("now")).font(.figtree(12)).foregroundStyle(Palette.muted)
            }
        }
        .padding(large ? 14 : 8)
        .background(RoundedRectangle(cornerRadius: large ? 22 : 14, style: .continuous).fill(large ? Color(light: 0xFFFFFF, dark: 0x201E1C) : Palette.mistLight))
    }
}

struct TrialNotifScreen: View {
    let offer: TrialOffer
    /// True once the visitor has allowed the reminder.
    @Binding var reminder: Bool
    let onNext: () -> Void

    /// 0: nothing, 1: the bell, 2: the notification, 3: the texts, 4: the button.
    @State private var stage = 0
    @State private var short = false
    @State private var ring = false
    @State private var asking = false
    /// Words of the title already turned bold: they thicken one by one.
    @State private var bold = 0

    private static var words: [String] { L("We'll send you a notification 1 day before your free trial ends")
        .split(separator: " ").map(String.init) }

    /// The title, regular at first; each word turns bold in its turn.
    /// The title. Each word holds the room of its bold version from the start, so nothing moves:
    /// the bold version simply fades in over the regular one, word after word.
    private var boldingTitle: some View {
        CenteredWordFlow(spacing: 7, lineSpacing: 2) {
            ForEach(Array(Self.words.enumerated()), id: \.offset) { i, word in
                let on = i < bold
                ZStack {
                    Text(word).font(.figtree(28, .regular)).opacity(on ? 0 : 1)
                    Text(word).font(.figtree(28, .bold)).opacity(on ? 1 : 0)
                }
                // Always its natural width: a word is never cut short with "…".
                .fixedSize()
                .scaleEffect(on ? 1 : 0.97)
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if short {
                FitScroll(alignment: .center) { VStack(spacing: 0) { announcement } }
            } else {
                Spacer(minLength: 12)
                announcement
                Spacer(minLength: 16)
                Spacer(minLength: 0)
            }

            // The button only comes once the animation is over: no way to skip it.
            Button {
                allow()
            } label: {
                if asking { ProgressView().tint(.white) } else { Text(L("Continue")) }
            }
            .buttonStyle(.primary)
            .disabled(stage < 4 || asking)
            .opacity(stage >= 4 ? 1 : 0)
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .shortScreen($short)
        .background(Palette.bg)
        .onAppear(perform: play)
    }

    @ViewBuilder private var announcement: some View {
        ZStack {
            Circle().fill(Palette.mist).frame(width: 190, height: 190)
            Image(systemName: "bell.fill")
                .font(.system(size: 84, weight: .semibold))
                .foregroundStyle(Palette.blue)
                .rotationEffect(.degrees(ring ? 14 : -14), anchor: .top)
                .overlay(alignment: .topTrailing) {
                    Text("1")
                        .font(.figtree(18, .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Palette.orange))
                        .offset(x: 8, y: -4)
                        .scaleEffect(stage >= 2 ? 1 : 0.2)
                        .opacity(stage >= 2 ? 1 : 0)
                }
        }
        .scaleEffect(stage >= 1 ? 1 : 0.7)
        .opacity(stage >= 1 ? 1 : 0)
        .accessibilityHidden(true)

        TrialNotificationPreview(large: true)
            .shadow(color: Palette.blueDark.opacity(0.14), radius: 18, y: 8)
            .padding(.top, -26)
            .opacity(stage >= 2 ? 1 : 0)
            .offset(y: stage >= 2 ? 0 : -24)
            .accessibilityHidden(true)

        VStack(spacing: 12) {
            boldingTitle
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(Self.words.joined(separator: " "))
            Text(L("No bad surprises."))
                .font(.figtree(18))
                .foregroundStyle(Palette.muted)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 32)
        .opacity(stage >= 3 ? 1 : 0)
        .offset(y: stage >= 3 ? 0 : 14)
    }

    private func play() {
        withAnimation(.settle.delay(0.3)) { stage = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            withAnimation(.easeInOut(duration: 0.16).repeatCount(7, autoreverses: true)) { ring = true }
            Haptics.rigid()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) {
            withAnimation(.settle) { stage = 2 }
            Haptics.soft()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.7) {
            withAnimation(.settle) { stage = 3 }
        }
        // The words turn bold one after the other, each with a tap under the finger.
        let step = 0.16
        for i in 1...Self.words.count {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.3 + Double(i) * step) {
                withAnimation(.easeInOut(duration: 0.32)) { bold = i }
                Haptics.soft()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.3 + Double(Self.words.count) * step + 0.6) {
            withAnimation(.gentle) { stage = 4 }
        }
    }

    /// Moves on. No permission is asked and no notification is scheduled yet: to be set up before release.
    private func allow() {
        onNext()
    }
}

// MARK: - 3 · How your trial works (timeline)

struct TrialTimelineScreen: View {
    let offer: TrialOffer
    let onNext: () -> Void

    /// Timeline steps already revealed (0 to 3): they come in one by one, slowly.
    @State private var revealed = 0
    @State private var short = false
    @State private var grow = false
    @State private var done = false

    var body: some View {
        VStack(spacing: 0) {
            if short {
                FitScroll {
                    VStack(spacing: 16) {
                        head
                        timeline.enter(2)
                    }
                }
            } else {
                head
                Spacer(minLength: 20)
                timeline.enter(2)
                Spacer(minLength: 20)
                Spacer(minLength: 0)
            }

            // The button only comes once the timeline has unfolded: no way to skip it.
            Button(L("Continue")) { onNext() }
                .buttonStyle(.primary)
                .disabled(!done)
                .opacity(done ? 1 : 0)
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .shortScreen($short)
        .background(Palette.bg)
        .onAppear(perform: play)
    }

    private var head: some View {
        VStack(spacing: 10) {
            Text(L("How your free trial works"))
                .font(.figtree(30, .bold))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                CheckBadge(color: Palette.green, size: 22)
                Text(L("%@ today", offer.zeroPrice))
                    .font(.figtree(17, .bold))
                    .foregroundStyle(Palette.ink)
            }
        }
        .padding(.top, short ? 24 : 44)
        .enter()
    }

    /// The timeline unfolds slowly: the line goes down, each step appears when it reaches it.
    private func play() {
        withAnimation(.easeInOut(duration: 3.0).delay(0.7)) { grow = true }
        for i in 1...3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7 + Double(i - 1) * 1.2) {
                withAnimation(.easeOut(duration: 0.8)) { revealed = i }
                Haptics.soft()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7 + 2.4 + 1.2) {
            withAnimation(.gentle) { done = true }
        }
    }

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 22) {
            timelineRow(1, icon: "lock.open.fill", fill: Palette.blue, tint: .white,
                        title: L("Today"),
                        text: L("All of Artura unlocks, no limits."))
            VStack(alignment: .leading, spacing: 8) {
                timelineRow(2, icon: "bell.fill", fill: Palette.mist, tint: Palette.blue,
                            title: L("Day %@ · your reminder", "\(max(1, offer.trialDays - 1))"),
                            text: L("The day before it ends, we'll let you know."))
                TrialNotificationPreview()
                    .padding(.leading, 48)
                    .opacity(revealed >= 2 ? 1 : 0)
            }
            timelineRow(3, icon: "seal.fill", fill: Palette.bg, tint: Palette.orange,
                        title: L("Day %@ · Artura Pro", "\(offer.trialDays)"),
                        text: L("%@ per year. Cancel before then, in two taps.", offer.yearlyPrice))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topLeading) {
            // The line connecting the three steps.
            GeometryReader { geo in
                Capsule()
                    .fill(LinearGradient(colors: [Palette.blue, Palette.yellow, Palette.orange],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 3, height: grow ? max(0, geo.size.height - 80) : 0)
                    .offset(x: 18 + 16.5, y: 18 + 18)
            }
        }
    }

    private func timelineRow(_ step: Int, icon: String, fill: Color, tint: Color, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(Circle().fill(fill))
                .overlay(Circle().stroke(Palette.blue, lineWidth: 1.5))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.figtree(16, .bold))
                    .foregroundStyle(Palette.ink)
                Text(text)
                    .font(.figtree(14))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .opacity(revealed >= step ? 1 : 0)
        .offset(y: revealed >= step ? 0 : 8)
    }
}

// MARK: - 4 · The paywall

struct TrialScreen: View {
    @EnvironmentObject private var pro: ProStore
    @EnvironmentObject private var user: UserStore
    /// Nil until the App Store has given the plan: it is asked again, never replaced by an invented price.
    let offer: TrialOffer?
    /// The same subscription with a longer trial, offered when closing.
    let extendedOffer: TrialOffer?
    /// True if the visitor asked to be reminded the day before the trial ends.
    var reminder: Bool = false
    let onFinish: () -> Void

    @State private var canClose = false
    @State private var showExitOffer = OnboardingDebug.flag("onbExitOffer")
    @State private var exitOfferSeen = false
    @State private var showPlans = false
    @State private var short = false

    /// Delay before the close button appears, in seconds.
    private let closeDelay: Double = 6

    /// "Try 3 days for free," highlighted, then the price in plain words. Without a free trial, the price alone.
    private func offerLine(_ offer: TrialOffer) -> AttributedString {
        guard offer.trialDays > 0 else {
            var name = AttributedString(" Artura Pro ")
            name.foregroundColor = Palette.blue
            name.backgroundColor = Palette.mist
            var price = AttributedString("\n" + L("%@ per year", offer.yearlyPrice) + "\n" + L("that's %@ a month", offer.monthlyPrice))
            price.foregroundColor = Palette.ink
            return name + price
        }
        // L: highlighted first half of "Try 3 days for free, then $4.99 per month (billed yearly at $59.99)"
        var free = AttributedString(L(" Try %@ days for free, ", "\(offer.trialDays)"))
        free.foregroundColor = Palette.blue
        free.backgroundColor = Palette.mist
        // L: second half of the same sentence, after the highlighted "Try 3 days for free,"
        var rest = AttributedString(L(" then %@ per month (billed yearly at %@)", offer.monthlyPrice, offer.yearlyPrice))
        rest.foregroundColor = Palette.ink
        return free + rest
    }

    var body: some View {
        VStack(spacing: 0) {
            // The close button: discreet, no background, and only after a while.
            HStack {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.muted.opacity(0.7))
                        .frame(width: 44, height: 36)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(L("Close and continue for free"))
                .opacity(canClose ? 1 : 0)
                .disabled(!canClose)
                Spacer()
            }
            .padding(.leading, 8)

            FitScroll(alignment: .center) {
                VStack(spacing: 0) {
                    Spacer(minLength: 8)

                    ArtImage(name: "ill_premium", anchor: UnitPoint(x: 0.5, y: 0.4))
                        .frame(width: short ? 130 : 210, height: short ? 130 : 210)
                        .clipShape(RoundedRectangle(cornerRadius: short ? 24 : 36, style: .continuous))
                        .enter()

                    pitch
                        .padding(.horizontal, 28)
                        .padding(.top, short ? 20 : 32)
                        .enter(2)

                    Spacer(minLength: 12)
                    Spacer(minLength: 0)
                }
            }

            VStack(spacing: 6) {
                if let error = pro.lastError {
                    Text(error)
                        .font(.aCaption)
                        .foregroundStyle(Palette.red)
                        .multilineTextAlignment(.center)
                }
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield")
                    Text(L("Secured with App Store"))
                }
                .font(.figtree(14))
                .foregroundStyle(Palette.muted)
                .padding(.bottom, 8)
            }
            .padding(.horizontal, 24)

            // The action, on a pale blue band
            VStack(spacing: 0) {
                Button {
                    if let offer { buy(offer) } else { load() }
                } label: {
                    if pro.isPurchasing || (offer == nil && pro.isLoading) {
                        ProgressView().tint(.white)
                    } else if let offer {
                        VStack(spacing: 2) {
                            Text(offer.trialDays > 0 ? L("Start free trial") : L("Unlock Artura Pro")).font(.figtree(18, .bold))
                            Text(offer.trialDays > 0 ? L("2 taps to start, super easy to cancel") : L("No commitment. Cancel anytime."))
                                .font(.figtree(13))
                                .foregroundStyle(Color.white.opacity(0.85))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                    } else {
                        Text(L("Try again")).font(.figtree(18, .bold))
                    }
                }
                .buttonStyle(PillButtonStyle(height: 66))
                .disabled(pro.isPurchasing || (offer == nil && pro.isLoading))
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 17)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Palette.mist))
            .padding(.horizontal, 8)

            LegalLinks(onRestore: restore)
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .shortScreen($short)
        .background(Palette.bg)
        .onAppear { if offer == nil { load() } }
        .task {
            try? await Task.sleep(nanoseconds: UInt64(closeDelay * 1_000_000_000))
            withAnimation(.easeInOut(duration: 0.9)) { canClose = true }
        }
        .sheet(isPresented: $showPlans) {
            PaywallScreen(onClose: {
                showPlans = false
                if pro.isPro { onFinish() }
            }, firesPromo: false)
        }
        .sheet(isPresented: $showExitOffer) {
            if let offer, let extendedOffer {
                ExitOfferSheet(pro: pro, offer: extendedOffer, baseDays: offer.trialDays,
                               basePrice: offer.yearlyPrice, discount: discount(of: extendedOffer),
                               firstName: user.profile.firstName,
                               onAccept: { buy(extendedOffer) },
                               onDecline: {
                                   showExitOffer = false
                                   DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { leave() }
                               })
                .presentationDetents([.large])
                .presentationCornerRadius(34)
                // No swiping the offer away: the only way out is "No thanks".
                .interactiveDismissDisabled()
            }
        }
    }

    /// What the subscription is; or, without it, that it could not be loaded, and the way to the free app.
    @ViewBuilder
    private var pitch: some View {
        VStack(spacing: 18) {
            if let offer {
                Text(offerLine(offer))
                    .font(.figtree(24, .medium))
                    .lineSpacing(6)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(offer.trialDays > 0
                        ? L("Try %@ days for free, then %@ per month, billed yearly at %@", "\(offer.trialDays)", offer.monthlyPrice, offer.yearlyPrice)
                        : "Artura Pro, " + L("%@ per year", offer.yearlyPrice))
                Button(L("View other plans")) {
                    Haptics.tap()
                    showPlans = true
                }
                .font(.figtree(16, .semibold))
                .foregroundStyle(Palette.muted)
                .frame(minHeight: 44)
                .buttonStyle(.pressable)
            } else {
                Text("Artura Pro").font(.figtree(26, .bold)).foregroundStyle(Palette.ink)
                Text(pro.isLoading ? " " : L("Price unavailable")).font(.figtree(17)).foregroundStyle(Palette.muted)
                TextLinkButton(title: L("Close and continue for free"), action: leave)
            }
        }
    }

    // MARK: Actions

    private func load() {
        Task { await pro.loadProducts() }
    }

    private func close() {
        // One last offer before leaving, only once.
        if !presentExitOffer() { leave() }
    }

    /// Leaves the paywall without subscribing: a special offer (Christmas…) may follow, see `PromoCenter`.
    private func leave() {
        if !pro.isPro, !PromoCenter.shared.fire(.paywallExit, delay: 0.8) {
            // A few seconds after arriving in the app (`after_onboarding_delay_seconds`): the gift, then the offer.
            PromoCenter.shared.fire(.afterPaywall, fromOnboarding: true)
        }
        onFinish()
    }

    /// Shows the gift offer if it hasn't been shown yet. Returns false when there is nothing to show:
    /// the exit offer must give more free days or a lower price than the main offer.
    @discardableResult
    private func presentExitOffer() -> Bool {
        // A special offer that takes the place of the exit offer (see `PromoCenter`).
        if PromoCenter.shared.replacesExitOffer() { return false }
        guard let offer, let extendedOffer, !exitOfferSeen,
              extendedOffer.trialDays > offer.trialDays || discount(of: extendedOffer) > 0 else { return false }
        exitOfferSeen = true
        Haptics.press()
        Analytics.track("paywall_viewed", ["kind": "exit_offer", "product": extendedOffer.product?.id ?? "preview"])
        showExitOffer = true
        return true
    }

    /// How much cheaper the gift offer is than the regular yearly price, in percent (0 if it isn't).
    private func discount(of gift: TrialOffer) -> Int {
        guard let offer, offer.yearlyAmount > 0, gift.yearlyAmount < offer.yearlyAmount else { return 0 }
        let ratio = NSDecimalNumber(decimal: 1 - gift.yearlyAmount / offer.yearlyAmount).doubleValue
        return Int((ratio * 100).rounded())
    }

    private func buy(_ chosen: TrialOffer) {
        guard let product = chosen.product else {
            // Only the sample offer of the screenshots has no product.
            showExitOffer = false
            onFinish()
            return
        }
        Task {
            let ok = await pro.purchase(product)
            if ok {
                Haptics.success()
                showExitOffer = false
                onFinish()
            } else if pro.lastError == nil, !showExitOffer {
                // The App Store sheet was opened, then dismissed: this is the moment for the gift offer.
                try? await Task.sleep(nanoseconds: 450_000_000)
                if !presentExitOffer() { PromoCenter.shared.fire(.paywallExit) }
            }
        }
    }

    private func restore() {
        Task {
            await pro.restore()
            if pro.isPro {
                Haptics.success()
                onFinish()
            }
        }
    }
}

// MARK: - 4 · "Wait…": the one-week pass

/// Museum ticket: a rounded rectangle with two notches, where the stub tears off.
private struct TicketShape: Shape {
    /// Position of the notches, as a fraction of the height.
    var notch: CGFloat = 0.72

    func path(in rect: CGRect) -> Path {
        let radius: CGFloat = 11
        let y = rect.minY + rect.height * notch
        return Path(roundedRect: rect, cornerRadius: 22, style: .continuous)
            .subtracting(Path(ellipseIn: CGRect(x: rect.minX - radius, y: y - radius, width: radius * 2, height: radius * 2)))
            .subtracting(Path(ellipseIn: CGRect(x: rect.maxX - radius, y: y - radius, width: radius * 2, height: radius * 2)))
    }
}

struct ExitOfferSheet: View {
    @ObservedObject var pro: ProStore
    let offer: TrialOffer
    /// Length of the base trial, struck through next to the new one.
    let baseDays: Int
    /// Regular yearly price, struck through next to the gift price.
    let basePrice: String
    /// Discount on the yearly price, in percent (0 = none).
    let discount: Int
    let firstName: String?
    let onAccept: () -> Void
    let onDecline: () -> Void

    @State private var filled = 0
    @State private var stamped = false
    /// "No thanks" appears after a few seconds.
    @State private var canDecline = false
    @State private var short = false
    private let declineDelay: Double = 3

    private var extraDays: Int { max(0, offer.trialDays - baseDays) }
    /// The exit offer has no free trial: only the lower price.
    private var noTrial: Bool { offer.trialDays == 0 }

    private var title: String {
        if let firstName, !firstName.isEmpty { return L("Wait, %@…", firstName) }
        return L("Wait…")
    }

    var body: some View {
        VStack(spacing: 0) {
            FitScroll(alignment: .center) {
                VStack(spacing: 0) {
                    // The Mona Lisa holds the visitor back: she is the one offering the pass.
                    MascotBubble(mascotSize: short ? 64 : 100) {
                        VStack(spacing: 6) {
                            Text(title)
                                .font(.figtree(26, .bold))
                                .foregroundStyle(Palette.ink)
                            Text(noTrial
                                 ? L("Before you go: Artura Pro at %@%% off.", "\(discount)")
                                 : discount > 0
                                 ? L("Before you go: %@ days free and %@%% off, so you can at least try Artura.", "\(offer.trialDays)", "\(discount)")
                                 : L("Here are %@ extra days to explore all of Artura.", "\(extraDays)"))
                                .font(.figtree(16))
                                .foregroundStyle(Palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.top, 18)
                    .enter()

                    Spacer(minLength: 10)

                    ticket
                        .enter(2)

                    Spacer(minLength: 10)
                }
                .padding(.horizontal, 24)
            }

            VStack(spacing: 4) {
                if let error = pro.lastError {
                    Text(error).font(.aCaption).foregroundStyle(Palette.red)
                }
                Button {
                    onAccept()
                } label: {
                    if pro.isPurchasing {
                        ProgressView().tint(.white)
                    } else {
                        Text(noTrial ? L("Unlock Artura Pro") : L("Get my %@-day pass", "\(offer.trialDays)"))
                    }
                }
                .buttonStyle(.primary)
                .disabled(pro.isPurchasing)

                Button(L("No thanks")) {
                    Haptics.tap()
                    onDecline()
                }
                .font(.figtree(15, .medium))
                .foregroundStyle(Palette.muted)
                .underline()
                .frame(height: 44)
                .opacity(canDecline ? 1 : 0)
                .disabled(!canDecline)

                Text(noTrial
                     ? L("%@ per year", offer.yearlyPrice) + ". " + L("No commitment. Cancel anytime.")
                     : L("%@ today, then %@ per year after %@ days.", offer.zeroPrice, offer.yearlyPrice, "\(offer.trialDays)"))
                    .font(.aCaption)
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
        }
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .shortScreen($short)
        .background(Palette.bg.ignoresSafeArea())
        .task {
            try? await Task.sleep(nanoseconds: UInt64(declineDelay * 1_000_000_000))
            withAnimation(.easeInOut(duration: 0.6)) { canDecline = true }
        }
        .onAppear {
            Haptics.soft()
            if noTrial {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                    withAnimation(.settle) { stamped = true }
                    Haptics.heavy()
                }
                return
            }
            // The days fill in one by one: first the trial, then the free days.
            for i in 1...max(1, offer.trialDays) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8 + Double(i) * 0.14) {
                    withAnimation(.easeOut(duration: 0.25)) { filled = i }
                    if i > baseDays { Haptics.rigid() } else { Haptics.whisper() }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 + Double(offer.trialDays) * 0.14) {
                withAnimation(.settle) { stamped = true }
                Haptics.heavy()
            }
        }
    }

    /// The pass, drawn like a museum admission ticket.
    private var ticket: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L("ARTURA PRO · VISITOR PASS"))
                        .font(.figtree(11, .bold))
                        .tracking(2)
                        .foregroundStyle(Palette.muted)
                    Spacer(minLength: 0)
                }
                if noTrial {
                    // No free trial: the pass is the lower price.
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(L("%@ / year", offer.yearlyPrice))
                            .font(.figtree(30, .bold))
                            .foregroundStyle(Palette.ink)
                        Text(basePrice)
                            .font(.figtree(16, .medium))
                            .foregroundStyle(Palette.muted)
                            .strikethrough()
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(L("%@ days free", "\(offer.trialDays)"))
                            .font(.figtree(30, .bold))
                            .foregroundStyle(Palette.ink)
                        if extraDays > 0, baseDays > 0 {
                            Text(L("%@ days", "\(baseDays)"))
                                .font(.figtree(16, .medium))
                                .foregroundStyle(Palette.muted)
                                .strikethrough()
                        }
                    }
                    HStack(spacing: 5) {
                        ForEach(0..<max(1, offer.trialDays), id: \.self) { i in
                            RoundedRectangle(cornerRadius: 7)
                                .fill(i < filled ? (i < baseDays ? Palette.blue : Palette.green) : Palette.line)
                                .frame(height: 20)
                        }
                    }
                    if extraDays > 0, baseDays > 0 {
                        HStack {
                            Text(L("Days 1–%@: your trial", "\(baseDays)"))
                                .font(.figtree(13, .medium)).foregroundStyle(Palette.blue)
                            Spacer(minLength: 8)
                            Text(L("Days %@–%@: on us", "\(baseDays + 1)", "\(offer.trialDays)"))
                                .font(.figtree(13, .bold)).foregroundStyle(Palette.green)
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 14)

            // The tear line of the stub
            Line()
                .stroke(Palette.lip, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .frame(height: 1.5)
                .padding(.horizontal, 18)

            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    if discount > 0 && !noTrial {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(L("%@ / year", offer.yearlyPrice))
                                .font(.figtree(17, .bold)).foregroundStyle(Palette.ink)
                            Text(basePrice)
                                .font(.figtree(14, .medium)).foregroundStyle(Palette.muted)
                                .strikethrough()
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        Text(L("Full access, after your free trial"))
                            .font(.figtree(13)).foregroundStyle(Palette.muted)
                    } else {
                        Text(L("Full access"))
                            .font(.figtree(15, .bold)).foregroundStyle(Palette.ink)
                        Text(L("Lessons, games and movements"))
                            .font(.figtree(13)).foregroundStyle(Palette.muted)
                    }
                }
                Spacer(minLength: 8)
                // The "free" stamp
                Text(discount > 0 ? L("%@%% OFF", "\(discount)") : L("+ %@ DAYS FREE", "\(extraDays)"))
                    .font(.figtree(11, .bold))
                    .tracking(0.5)
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(Palette.green)
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.green, lineWidth: 2))
                    .rotationEffect(.degrees(-6))
                    .scaleEffect(stamped ? 1 : 1.6)
                    .opacity(stamped ? 1 : 0)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        // White ticket; in dark mode, the card grey so it stands out from the background.
        .background(TicketShape().fill(Color(light: 0xFFFFFF, dark: 0x201E1C)).shadow(color: Palette.blueDark.opacity(0.12), radius: 16, y: 8))
        .overlay(TicketShape().stroke(Palette.blue, lineWidth: 1.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(noTrial
            ? L("Visitor pass: %@ per year instead of %@", offer.yearlyPrice, basePrice)
            : baseDays == 0 && discount == 0
            ? L("%@ days free", "\(offer.trialDays)")
            : discount > 0 && (extraDays == 0 || baseDays == 0)
            ? L("Visitor pass: %@ days free, then %@ per year instead of %@", "\(offer.trialDays)", offer.yearlyPrice, basePrice)
            : discount > 0
            ? L("Visitor pass: %@ days free instead of %@, then %@ per year instead of %@", "\(offer.trialDays)", "\(baseDays)", offer.yearlyPrice, basePrice)
            : L("Visitor pass: %@ days free instead of %@", "\(offer.trialDays)", "\(baseDays)"))
    }
}

/// Horizontal line, for the dashes.
private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

/// The button that buys a plan. While the App Store has not given it, it loads it, then offers to try again.
struct PlanButton: View {
    @EnvironmentObject private var pro: ProStore
    let product: Product?
    let title: String
    let action: () -> Void

    var body: some View {
        let waiting = pro.isPurchasing || (product == nil && pro.isLoading)
        Button {
            if product == nil { Task { await pro.loadProducts() } } else { action() }
        } label: {
            if waiting {
                ProgressView().tint(.white)
            } else {
                Text(product == nil ? L("Try again") : title)
            }
        }
        .buttonStyle(.primary)
        .disabled(waiting)
    }
}

// MARK: - Profile paywall (yearly or monthly choice)

struct PaywallScreen: View {
    @EnvironmentObject private var pro: ProStore
    let onClose: () -> Void
    /// Closing without subscribing may bring a special offer (see `PromoCenter`); not from inside the onboarding.
    var firesPromo: Bool = true
    @State private var yearlySelected = true
    @State private var short = false

    private let benefits = [
        L("Every lesson, as many as you like each day"),
        L("The quiz at the end of each lesson"),
        L("All games and training"),
        L("The artwork of the day widget")
    ]

    private var selectedProduct: Product? { yearlySelected ? pro.yearly : pro.monthly }

    private func close() {
        if firesPromo, !pro.isPro { PromoCenter.shared.fire(.afterPaywall, delay: 0.8) }
        onClose()
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                ArtImage(name: "ill_premium", anchor: UnitPoint(x: 0.5, y: 0.4))
                    .frame(height: short ? 110 : 240)
                    .clipShape(ArcHeaderShape())
                    .ignoresSafeArea(edges: .top)
                Button(action: close) {
                    // White button over the illustration in both appearances, so the icon stays dark.
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color(hex: 0x2D2C2B))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(.white))
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(L("Close and continue for free"))
                .padding(.trailing, 16)
                .padding(.top, 8)
                .insideSides()
            }

            VStack(spacing: 0) {
                FitScroll {
                    VStack(spacing: 14) {
                        Text(pro.trialDays.map { L("Start your %@ days of Artura Pro", "\($0)") } ?? L("Unlock Artura Pro"))
                            .font(.aTitleSmall).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)

                        VStack(alignment: .leading, spacing: 9) {
                            ForEach(Array(benefits.enumerated()), id: \.offset) { i, benefit in
                                HStack(spacing: 10) {
                                    Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Palette.green)
                                    Text(benefit).font(.figtree(15)).foregroundStyle(Palette.ink)
                                }
                                .appearUp(0.06 * Double(i))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)

                        planRow(title: L("Yearly"), price: pro.yearly.map { L("%@ per year", $0.displayPrice) }, badge: pro.trialDays.map { L("%@ days free", "\($0)") }, selected: yearlySelected) {
                            yearlySelected = true
                        }
                        planRow(title: L("Monthly"), price: pro.monthly.map { L("%@ per month", $0.displayPrice) }, badge: nil, selected: !yearlySelected) {
                            yearlySelected = false
                        }
                        if let error = pro.lastError {
                            Text(error).font(.aCaption).foregroundStyle(Palette.red)
                        }
                    }
                    .padding(.horizontal, 24)
                }
                .padding(.top, -20)

                VStack(spacing: 2) {
                    PlanButton(product: selectedProduct,
                               // The monthly plan has no free trial.
                               title: pro.trialDays(of: selectedProduct) == nil ? L("Continue") : L("Start free trial"),
                               action: purchase)

                    TextLinkButton(title: L("Not now"), action: close)
                    LegalLinks(onRestore: {
                        Task {
                            await pro.restore()
                            if pro.isPro {
                                Haptics.success()
                                onClose()
                            }
                        }
                    })
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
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
        .onAppear { Analytics.track("paywall_viewed", ["kind": "plans"]) }
    }

    private func planRow(title: String, price: String?, badge: String?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            withAnimation(.snappy) { action() }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    if let badge { TagPill(text: badge) }
                    Text(title).font(.bodyStrong).foregroundStyle(Palette.ink)
                }
                Spacer(minLength: 8)
                Text(price ?? (pro.isLoading ? "…" : L("Price unavailable"))).font(.figtree(15, .semibold)).foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.trailing)
                if selected { CheckBadge().transition(.scale) }
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: badge == nil ? 60 : 72)
            .background(RoundedRectangle(cornerRadius: 16).fill(selected ? Palette.mistLight : Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? Palette.blue : .clear, lineWidth: 2))
        }
        .buttonStyle(.pressable)
    }

    private func purchase() {
        guard let product = selectedProduct else { return }
        Task {
            let ok = await pro.purchase(product)
            if ok {
                Haptics.success()
                onClose()
            }
        }
    }
}

/// Words laid out on centered lines, wrapping like text. Each word keeps its own size,
/// so a word can change style without the lines reflowing.
struct CenteredWordFlow: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 2

    private func lines(_ subviews: Subviews, width: CGFloat) -> [[(index: Int, size: CGSize)]] {
        var result: [[(index: Int, size: CGSize)]] = [[]]
        var x: CGFloat = 0
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                result.append([])
                x = 0
            }
            result[result.count - 1].append((i, size))
            x += size.width + spacing
        }
        return result
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = lines(subviews, width: width)
        let height = rows.reduce(0) { $0 + ($1.map(\.size.height).max() ?? 0) } + lineSpacing * CGFloat(max(0, rows.count - 1))
        let widest = rows.map { row in row.reduce(0) { $0 + $1.size.width } + spacing * CGFloat(max(0, row.count - 1)) }.max() ?? 0
        return CGSize(width: proposal.width ?? widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in lines(subviews, width: bounds.width) {
            let rowWidth = row.reduce(0) { $0 + $1.size.width } + spacing * CGFloat(max(0, row.count - 1))
            let rowHeight = row.map(\.size.height).max() ?? 0
            var x = bounds.minX + (bounds.width - rowWidth) / 2
            for item in row {
                subviews[item.index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += rowHeight + lineSpacing
        }
    }
}
