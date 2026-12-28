import SwiftUI

/// True or False: a card to swipe right (true) or left (false).
struct TrueFalseGame: View {
    @EnvironmentObject private var content: ContentStore
    let onFinish: (Int, Int) -> Void

    struct Card: Identifiable {
        let id = UUID()
        let fact: Fact
        let artwork: Artwork
    }

    @State private var deck: [Card] = []
    @State private var index = 0
    @State private var drag: CGSize = .zero
    @State private var answer: Bool?
    @State private var score = 0
    @State private var armed = false
    @State private var short = false

    private var card: Card? { deck.indices.contains(index) ? deck[index] : nil }
    private var isCorrect: Bool { answer != nil && answer == card?.fact.isTrue }

    var body: some View {
        VStack(spacing: 14) {
            if let card {
                HStack {
                    TagPill(text: L("Card %@ of %@", "\(index + 1)", "\(deck.count)"))
                    Spacer()
                    Text(score == 1 ? L("1 point") : L("%@ points", "\(score)"))
                        .font(.figtree(14, .semibold)).foregroundStyle(Palette.muted)
                        .contentTransition(.numericText())
                }

                ZStack {
                    if deck.indices.contains(index + 1) {
                        RoundedRectangle(cornerRadius: 24).fill(Palette.line)
                            .scaleEffect(0.94).offset(y: 14)
                    }
                    cardView(card)
                        .languageDirection()
                        .offset(x: drag.width, y: drag.height * 0.2)
                        .rotationEffect(.degrees(Double(drag.width) / 18))
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    guard answer == nil else { return }
                                    drag = value.translation
                                    // Haptic tick when the card crosses the answer threshold.
                                    let nowArmed = abs(value.translation.width) > 90
                                    if nowArmed != armed {
                                        armed = nowArmed
                                        Haptics.selection()
                                    }
                                }
                                .onEnded { value in
                                    guard answer == nil else { return }
                                    if value.translation.width > 90 {
                                        respond(true)
                                    } else if value.translation.width < -90 {
                                        respond(false)
                                    } else {
                                        withAnimation(.bouncy) { drag = .zero }
                                    }
                                }
                        )
                        .id(card.id)
                        .transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity), removal: .opacity))
                }
                .frame(maxHeight: short ? .infinity : 430)
                .physicalDirection()

                Spacer(minLength: 0)

                if answer == nil {
                    HStack(spacing: 12) {
                        Button(L("False")) { respond(false) }
                            .buttonStyle(PillButtonStyle(fill: Palette.redSoft, lip: Color(light: 0xF2C9C5, dark: 0x5A2420), foreground: Color(light: 0x8C1D18, dark: 0xFFB4AB)))
                        Button(L("True")) { respond(true) }
                            .buttonStyle(PillButtonStyle(fill: Palette.greenSoft, lip: Color(light: 0xBFE6CD, dark: 0x1E4A32), foreground: Color(light: 0x00663B, dark: 0x7FDCAA)))
                    }
                    // Same sides as the swipe: right for true.
                    .physicalDirection()
                    .transition(.opacity)
                } else {
                    Button(index >= deck.count - 1 ? L("See my score") : L("Next")) { advance() }
                        .buttonStyle(.primary)
                        .transition(.opacity.combined(with: .offset(y: 16)))
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .shortScreen($short)
        .onAppear {
            if deck.isEmpty {
                deck = content.allFacts.shuffled().prefix(8).map { Card(fact: $0.fact, artwork: $0.artwork) }
            }
        }
    }

    private func cardView(_ card: Card) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ArtImage(name: card.artwork.image)
                .frame(height: short ? 110 : 200)
                .overlay(alignment: .topLeading) { stamp(L("True"), Palette.green).opacity(stampOpacity(true)).padding(14) }
                .overlay(alignment: .topTrailing) { stamp(L("False"), Palette.red).opacity(stampOpacity(false)).padding(14) }
            // Too long for the card (large text): it scrolls inside, and the picture still swipes.
            ViewThatFits(in: .vertical) {
                cardText(card)
                ScrollView { cardText(card) }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .background(Palette.card)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.08), radius: 14, y: 6)
    }

    private func cardText(_ card: Card) -> some View {
            VStack(alignment: .leading, spacing: 10) {
                Text(card.artwork.title).font(.figtree(13, .semibold)).foregroundStyle(Palette.blueText)
                Text(card.fact.text)
                    .font(.figtree(20, .semibold)).foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if answer != nil {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isCorrect ? L("Good eye!") : (card.fact.isTrue ? L("Not quite. It was true.") : L("Not quite. It was false.")))
                            .font(.bodyStrong).foregroundStyle(isCorrect ? Color(light: 0x00663B, dark: 0x7FDCAA) : Color(light: 0x8C1D18, dark: 0xFFB4AB))
                        Text(card.fact.explanation).font(.aSmall).foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(isCorrect ? Palette.greenSoft : Palette.redSoft))
                    .transition(.opacity.combined(with: .offset(y: 10)))
                } else {
                    Text(L("Swipe right for true, left for false."))
                        .font(.aCaption).foregroundStyle(Palette.muted)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stamp(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.figtree(20, .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12).fill(color))
    }

    private func stampOpacity(_ forTrue: Bool) -> Double {
        guard answer == nil else { return 0 }
        let amount = Double(drag.width) / 90
        return min(1, max(0, forTrue ? amount : -amount))
    }

    private func respond(_ value: Bool) {
        guard let card, answer == nil else { return }
        armed = false
        withAnimation(.bouncy) {
            answer = value
            drag = .zero
        }
        if value == card.fact.isTrue {
            score += 1
            Haptics.success()
        } else {
            Haptics.error()
        }
    }

    private func advance() {
        if index >= deck.count - 1 {
            onFinish(score, deck.count)
        } else {
            Haptics.tap()
            withAnimation(.gentle) {
                answer = nil
                index += 1
            }
        }
    }
}
