import SwiftUI

/// Reads a lesson block by block: each tap on "Continue" reveals the next block
/// and scrolls it to the center of the screen.
struct LessonView: View {
    let artwork: Artwork
    var pill: String = L("Lesson")
    /// Blocks to read. The whole lesson by default; onboarding passes an excerpt.
    var blocks: [LessonBlock]? = nil
    var finishTitle: String = L("Take the quiz")
    /// When set, a "Skip" button replaces the counter in the top right.
    var onSkip: (() -> Void)? = nil
    /// Number of "Continue" taps allowed before `onBlocked` is called instead (nil: no limit).
    var freeTaps: Int? = nil
    var onBlocked: (() -> Void)? = nil
    /// Called after each "Continue" that reveals a block, with the blocks shown and their total.
    var onContinue: ((Int, Int) -> Void)? = nil
    let onBack: () -> Void
    let onFinish: () -> Void

    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Height of the part that scrolls.
    @State private var readingHeight: CGFloat = 0
    @State private var revealed = 0
    @State private var taps = 0
    /// Interactive block opened full screen on the painting.
    @State private var studio: Int?

    private var lesson: [LessonBlock] { blocks ?? artwork.lesson }
    private var total: Int { lesson.count }
    private var isDone: Bool { revealed >= total }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    onBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.pressable)
                .padding(.leading, -12)
                .accessibilityLabel(L("Back"))
                ProgressTrack(value: Double(revealed + 1) / Double(total + 1))
                if let onSkip {
                    Button(L("Skip")) {
                        Haptics.tap()
                        onSkip()
                    }
                    .font(.figtree(15, .semibold))
                    .foregroundStyle(Palette.muted)
                    .frame(height: 44)
                    .buttonStyle(.pressable)
                } else {
                    Text("\(revealed + 1) / \(total + 1)")
                        .font(.figtree(14, .medium))
                        .foregroundStyle(Palette.muted)
                }
            }
            .padding(.horizontal, 24)
            .pageColumn()

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            TagPill(text: pill)
                            Text(artwork.title).font(.figtree(28, .semibold)).foregroundStyle(Palette.ink)
                            Text("\(artwork.meta) · \(artwork.museum)").font(.aSmall).foregroundStyle(Palette.muted)
                        }
                        if sizeClass == .regular {
                            WholePainting(artwork: artwork, maxHeight: min(560, max(270, readingHeight * 0.62)))
                        } else {
                            ArtImage(name: artwork.image)
                                .frame(height: 270)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                                .zoomable(artwork)
                        }
                        if let credit = artwork.credit {
                            Text(credit).font(.figtree(11)).foregroundStyle(Palette.muted)
                        }

                        ForEach(Array(lesson.prefix(revealed).enumerated()), id: \.offset) { index, block in
                            Group {
                                if block.isInteractive {
                                    interactiveCard(block, index: index)
                                } else {
                                    blockView(block)
                                }
                            }
                                .id(index)
                                .transition(.opacity)
                        }
                        // Bottom margin: lets the last block scroll up to the center of the screen.
                        Color.clear.frame(height: 340)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 4)
                    .pageColumn()
                }
                .scrollIndicators(.hidden)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { readingHeight = $0 }
                .onChange(of: revealed) { _, newValue in
                    guard newValue > 0 else { return }
                    // The block just revealed moves to the center right away.
                    withAnimation(.easeOut(duration: 0.22)) {
                        proxy.scrollTo(newValue - 1, anchor: .center)
                    }
                }
            }

            Button(isDone ? finishTitle : L("Continue")) {
                if isDone {
                    Haptics.success()
                    trackLesson("lesson_finished", block: total)
                    onFinish()
                } else {
                    taps += 1
                    if let freeTaps, taps > freeTaps {
                        trackLesson("lesson_blocked", block: revealed)
                        // The lesson stops here for a free reader.
                        Haptics.press()
                        onBlocked?()
                        return
                    }
                    Haptics.soft()
                    let index = revealed
                    withAnimation(.easeOut(duration: 0.15)) { revealed += 1 }
                    // An interactive block opens on the painting right away.
                    if lesson.indices.contains(index), lesson[index].isInteractive {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { open(index) }
                    }
                    onContinue?(index + 1, total)
                }
            }
            .buttonStyle(.primary)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .pageColumn()
        }
        .padding(.top, 8)
        .background(Palette.bg)
        .onAppear { trackLesson("lesson_opened", block: 0) }
        .onChange(of: revealed) { _, shown in trackLesson("lesson_progress", block: shown) }
        .onDisappear { trackLesson("lesson_closed", block: revealed) }
        .overlay {
            if let studio, lesson.indices.contains(studio) {
                PaintingStudio(artwork: artwork, block: lesson[studio]) {
                    withAnimation(.easeInOut(duration: 0.3)) { self.studio = nil }
                }
                .id(studio)
                .insideSides()
                .background(Color(hex: 0x0E0D0C).ignoresSafeArea())
                .transition(.opacity)
            }
        }
    }

    /// Records where the reader is in the lesson (blocks read and percentage).
    private func trackLesson(_ name: String, block: Int) {
        let percent = total > 0 ? Int((Double(block) / Double(total) * 100).rounded()) : 100
        let properties: [String: Any] = [
            "artwork": artwork.id, "context": pill, "block": block, "blocks": total, "percent": percent
        ]
        Analytics.track(name, properties)
    }

    private func open(_ index: Int) {
        Haptics.press()
        withAnimation(.easeInOut(duration: 0.3)) { studio = index }
    }

    /// Within the lesson, an interactive block leaves a card you can reopen.
    private func interactiveCard(_ block: LessonBlock, index: Int) -> some View {
        Button {
            open(index)
        } label: {
            HStack(spacing: 14) {
                ArtImage(name: artwork.image, zoom: 1.6, anchor: artwork.focusPoint)
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        Image(systemName: block.interactiveIcon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Palette.blue))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(block.interactiveTitle).font(.aCardTitle).foregroundStyle(.white)
                    Text(L("Tap to reopen the painting")).font(.aCaption).foregroundStyle(Color.white.opacity(0.75))
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            }
            .padding(10)
            .padding(.trailing, 6)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(hex: 0x1B1917)))
        }
        .buttonStyle(.pressable)
    }

    @ViewBuilder
    private func blockView(_ block: LessonBlock) -> some View {
        switch block.type {
        case "image":
            VStack(alignment: .leading, spacing: 6) {
                ArtImage(name: artwork.image, zoom: block.zoom ?? 2, anchor: block.unitAnchor)
                    .frame(height: sizeClass == .regular ? 340 : 220)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .zoomable(artwork)
                if let caption = block.caption {
                    Text(caption).font(.aCaption).foregroundStyle(Palette.muted)
                }
            }
        case "key":
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Key takeaway")).font(.figtree(12, .semibold)).foregroundStyle(Palette.blueText)
                Text(block.text ?? "").font(.bodyStrong).foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Palette.mist))
        case "fact":
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "lightbulb.fill").font(.figtree(12, .semibold))
                    Text(L("Did you know?")).font(.figtree(12, .semibold))
                }
                .foregroundStyle(Palette.ink)
                Text(block.text ?? "").font(.figtree(16)).foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Palette.yellow.opacity(0.28)))
        default:
            Text(block.text ?? "")
                .font(.figtree(17))
                .lineSpacing(5)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
