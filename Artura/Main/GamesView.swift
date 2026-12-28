import SwiftUI

enum GameKind: String, Identifiable, CaseIterable {
    case zoom, chronology, palette, trueFalse, training
    var id: String { rawValue }

    /// The four games shown in the list (practice has its own button).
    static let listed: [GameKind] = [.zoom, .chronology, .palette, .trueFalse]

    var title: String {
        switch self {
        case .zoom: return L("Mystery Zoom")
        case .chronology: return L("Timeline")
        case .palette: return L("Palette")
        case .trueFalse: return L("True or False")
        case .training: return L("Practice")
        }
    }

    var subtitle: String {
        switch self {
        case .zoom: return L("Guess the artwork from a detail · 1 min")
        case .chronology: return L("Put 4 artworks in date order · 2 min")
        case .palette: return L("Match the painting's colors · 1 min")
        case .trueFalse: return L("Studio stories · 1 min")
        case .training: return L("All four question types, mixed")
        }
    }

    var image: String {
        switch self {
        case .zoom: return "ill_zoom"
        case .chronology: return "ill_chrono"
        case .palette: return "ill_palette"
        case .trueFalse: return "ill_vraifaux"
        case .training: return "ill_hero"
        }
    }
}

struct GamesView: View {
    @EnvironmentObject private var user: UserStore
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var game: GameKind? = AppDebug.string("openGame").flatMap(GameKind.init)

    /// The daily challenge rotates through the four games.
    private var daily: GameKind {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return GameKind.listed[day % GameKind.listed.count]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ZStack(alignment: .topLeading) {
                    ArtImage(name: "ill_musee", anchor: UnitPoint(x: 0.5, y: 0.1))
                        .frame(height: sizeClass == .regular ? 230 : 160)
                        .clipShape(ArcHeaderShape())
                    // White pill over the illustration in both appearances, so the text stays dark.
                    Text(L("Games"))
                        .font(.figtree(22, .semibold))
                        .foregroundStyle(Color(hex: 0x2D2C2B))
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(Capsule().fill(.white))
                        .padding(.leading, 16)
                        .padding(.top, 60)
                        .pageColumn()
                }

                VStack(alignment: .leading, spacing: 12) {
                    weekCard
                    VStack(spacing: 6) {
                        TrainingButton { game = .training }
                    }
                    .padding(.vertical, 4)
                    Text(L("Or pick a game")).font(.aHeading).foregroundStyle(Palette.ink)
                    ForEach(Array(GameKind.listed.enumerated()), id: \.element.id) { i, kind in
                        gameRow(kind).appearUp(0.06 * Double(i + 1))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, -20)
                .padding(.bottom, 24)
                .pageColumn()
            }
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(edges: .top)
        .proLocked(title: L("Games are part of Artura Pro"),
                   message: { days in
                       days.map { L("To unlock the games, activate Artura Pro. You can try it free for %@ days!", "\($0)") }
                           ?? L("To unlock the games, activate Artura Pro.")
                   })
        .fullScreenCover(item: $game) { kind in
            GameHost(kind: kind)
        }
    }

    private var weekCard: some View {
        VStack(spacing: 10) {
            HStack {
                Text(user.streak == 0 ? L("Start your streak") : L("%@-day streak", "\(user.streak)"))
                    .font(.figtree(15, .semibold)).foregroundStyle(Palette.ink)
                Spacer()
                Text(user.playedToday ? L("Done for today") : L("Play today to keep it"))
                    .font(.aCaption).foregroundStyle(Palette.muted)
            }
            HStack(spacing: 6) {
                ForEach(user.week) { day in
                    VStack(spacing: 4) {
                        ZStack {
                            Circle().fill(day.played ? Palette.yellow : Palette.bg)
                            if day.played {
                                // Dark check on the yellow in both appearances.
                                Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color(hex: 0x2D2C2B))
                            }
                        }
                        .frame(width: 32, height: 32)
                        .overlay(Circle().stroke(day.isToday && !day.played ? Palette.blue : .clear, lineWidth: 2))
                        Text(day.label)
                            .font(.figtree(12, day.isToday ? .bold : .regular))
                            .foregroundStyle(day.isToday ? Palette.ink : Palette.muted)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Palette.card))
    }

    private func gameRow(_ kind: GameKind) -> some View {
        Button {
            game = kind
        } label: {
            HStack(spacing: 14) {
                ArtImage(name: kind.image).frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 3) {
                    if kind == daily { TagPill(text: L("Daily challenge")) }
                    Text(kind.title).font(.aCardTitle).foregroundStyle(Palette.ink)
                    Text(kind.subtitle).font(.aCaption).foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(Palette.ink)
                    .padding(.trailing, 14)
            }
            .background(Palette.card)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.pressable)
    }
}

/// Shared wrapper for the games: top bar, the game itself, end screen.
struct GameHost: View {
    @EnvironmentObject private var user: UserStore
    @Environment(\.dismiss) private var dismiss
    let kind: GameKind

    @State private var result: (score: Int, total: Int)?
    private var trainingDone: Bool { kind == .training && user.trainingFinished }
    @State private var round = 0

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            if let result {
                ResultView(
                    title: trainingDone ? L("You've finished today's practice!")
                        : (result.score == result.total ? L("Perfect score!") : (result.score * 2 >= result.total ? L("Nicely done") : L("Try again?"))),
                    detail: trainingDone ? L("%@ of %@ · come back tomorrow for 30 new questions", "\(result.score)", "\(result.total)")
                        : L("%@ of %@", "\(result.score)", "\(result.total)"),
                    celebrate: trainingDone || result.score * 2 >= result.total,
                    onReplay: kind == .training ? nil : {
                        Haptics.tap()
                        withAnimation(.gentle) {
                            self.result = nil
                            round += 1
                        }
                    },
                    onDone: { dismiss() }
                )
                .transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Palette.ink)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(Palette.card))
                        }
                        .buttonStyle(.pressable)
                        .accessibilityLabel(L("Quit the game"))
                        Spacer()
                        Text(kind.title).font(.figtree(17, .semibold)).foregroundStyle(Palette.ink)
                        Spacer()
                        Color.clear.frame(width: 44, height: 44)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    Group {
                        switch kind {
                        case .zoom: ZoomGame(onFinish: finish)
                        case .chronology: ChronologyGame(onFinish: finish)
                        case .palette: PaletteGame(onFinish: finish)
                        case .trueFalse: TrueFalseGame(onFinish: finish)
                        case .training: TrainingGame(onFinish: finish)
                        }
                    }
                    .id(round)
                }
                .pageColumn()
                .transition(.opacity)
            }
        }
        .edgeToEdge()
        .onAppear { Haptics.soft() }
    }

    private func finish(_ score: Int, _ total: Int) {
        Haptics.press()
        user.recordGame(won: score * 2 >= total)
        withAnimation(.gentle) { result = (score, total) }
    }
}

/// "Practice" button with today's counter; dimmed once the 30 questions are done.
struct TrainingButton: View {
    @EnvironmentObject private var user: UserStore
    let action: () -> Void

    private var caption: String {
        let goal = UserStore.trainingDailyGoal
        if user.trainingFinished { return L("You've finished today's practice. Come back tomorrow!") }
        if user.trainingDoneToday == 0 { return L("%@ questions a day, all four games mixed.", "\(goal)") }
        return L("%@ of %@ today · %@ to go", "\(user.trainingDoneToday)", "\(goal)", "\(user.trainingRemaining)")
    }

    var body: some View {
        VStack(spacing: 6) {
            Button(user.trainingFinished ? L("Practice done") : (user.trainingDoneToday == 0 ? L("Practice") : L("Resume practice"))) {
                action()
            }
            .buttonStyle(.primary)
            .disabled(user.trainingFinished)
            .opacity(user.trainingFinished ? 0.4 : 1)
            ProgressTrack(value: Double(user.trainingDoneToday) / Double(UserStore.trainingDailyGoal))
            Text(caption)
                .font(.aCaption).foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
        }
    }
}
