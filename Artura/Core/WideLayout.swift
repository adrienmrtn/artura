import SwiftUI

// Wide screens: iPad and the open iPhone Duo. Headers cross the whole screen, texts and buttons stay in a
// readable column in the middle. Everything follows the size class: the Duo is an iPhone, with an iPad's room.
// Its clock and camera take a strip on one side, closed or open: the colors go under it, never the content.

/// What the system keeps for itself on each side of the screen.
struct SideInsets: Equatable, Sendable {
    var leading: CGFloat = 0
    var trailing: CGFloat = 0
}

private struct SideInsetsKey: EnvironmentKey {
    static let defaultValue = SideInsets()
}

private struct BleedWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    /// Set by `edgeToEdge()`, read by `pageColumn()`.
    var sideInsets: SideInsets {
        get { self[SideInsetsKey.self] }
        set { self[SideInsetsKey.self] = newValue }
    }

    /// Width of the screen for what must leave the column of the onboarding (`bleeds()`). Nil on a phone.
    var bleedWidth: CGFloat? {
        get { self[BleedWidthKey.self] }
        set { self[BleedWidthKey.self] = newValue }
    }
}

private struct EdgeToEdge: ViewModifier {
    @State private var side = SideInsets()

    func body(content: Content) -> some View {
        content
            .environment(\.sideInsets, side)
            .ignoresSafeArea(.container, edges: .horizontal)
            // The place given, whatever the content takes: measured on a content too wide, the sides would read
            // zero, the content would fit again, the sides would come back… without end.
            .frame(minWidth: 0, maxWidth: .infinity)
            .background { SideReader { insets, _ in side = insets } }
    }
}

/// Reports the insets of the place where it is put, and the width of the screen.
struct SideReader: View {
    private struct Reading: Equatable, Sendable {
        var side: SideInsets
        var width: CGFloat
    }

    let onChange: (SideInsets, CGFloat) -> Void

    var body: some View {
        Color.clear.onGeometryChange(for: Reading.self) { proxy in
            let insets = proxy.safeAreaInsets
            return Reading(side: SideInsets(leading: insets.leading, trailing: insets.trailing),
                           width: proxy.size.width + insets.leading + insets.trailing)
        } action: { reading in
            onChange(reading.side, reading.width)
        }
    }
}

private struct PageColumn: ViewModifier {
    @Environment(\.sideInsets) private var side
    @Environment(\.horizontalSizeClass) private var sizeClass
    let maxWidth: CGFloat

    func body(content: Content) -> some View {
        // Wide: the same margin on both sides, so the column is in the middle of the screen.
        let wide = sizeClass == .regular
        let both = max(side.leading, side.trailing)
        content
            .frame(maxWidth: maxWidth, alignment: .leading)
            .padding(.leading, wide ? both : side.leading)
            .padding(.trailing, wide ? both : side.trailing)
            .frame(maxWidth: .infinity)
    }
}

private struct Bleeds: ViewModifier {
    @Environment(\.bleedWidth) private var width

    func body(content: Content) -> some View {
        // Wider than its place, without making the column wider.
        content.frame(width: width).frame(minWidth: 0, maxWidth: .infinity)
    }
}

private struct InsideSides: ViewModifier {
    @Environment(\.sideInsets) private var side

    func body(content: Content) -> some View {
        content
            .padding(.leading, side.leading)
            .padding(.trailing, side.trailing)
    }
}

extension View {
    /// For a whole screen: it goes from one edge to the other, and its `pageColumn()` parts keep clear of the sides.
    func edgeToEdge() -> some View { modifier(EdgeToEdge()) }

    /// Keeps the content in a readable column, in the middle of a wide screen. Changes nothing on a phone.
    func pageColumn(_ maxWidth: CGFloat = 640) -> some View { modifier(PageColumn(maxWidth: maxWidth)) }

    /// Full width in an `edgeToEdge()` screen, but not under the clock.
    func insideSides() -> some View { modifier(InsideSides()) }

    /// Crosses the whole screen from inside the onboarding column.
    func bleeds() -> some View { modifier(Bleeds()) }
}

/// The whole painting, never cropped, at most `maxHeight` tall. For wide screens, where a full-width frame
/// of a phone's height would only show a strip of it.
struct WholePainting: View {
    let artwork: Artwork
    let maxHeight: CGFloat
    @State private var ratio: CGFloat?

    var body: some View {
        let shape = ratio ?? 4 / 3
        ArtImage(name: artwork.image)
            .aspectRatio(shape, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .zoomable(artwork)
            .frame(maxWidth: maxHeight * shape)
            .frame(maxWidth: .infinity)
            .task(id: artwork.image) {
                let picture: UIImage?
                if artwork.image.hasPrefix("http") {
                    picture = await ImageStore.shared.load(artwork.image)
                } else {
                    picture = UIImage(named: artwork.image)
                }
                if let size = picture?.size, size.width > 0, size.height > 0 { ratio = size.width / size.height }
            }
    }
}
