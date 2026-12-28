import SwiftUI

// Small phones and large text: the pictures give their room to the text, what is still too tall scrolls,
// and the buttons stay in sight below it. On an ordinary phone nothing moves.

/// Content that fills the room above the buttons, and scrolls when it is taller than that.
struct FitScroll<Content: View>: View {
    var alignment: Alignment = .top
    /// Turning true brings the end of the content into view (an explanation that has just appeared).
    var showsEnd = false
    @ViewBuilder let content: Content
    @State private var room: CGFloat = 0

    private static var end: String { "fitScroll.end" }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                content
                    .frame(maxWidth: .infinity, minHeight: room, alignment: alignment)
                    .id(Self.end)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
            .onChange(of: showsEnd) { _, shows in
                guard shows else { return }
                // Once the content has grown.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    withAnimation(.easeInOut(duration: 0.3)) { reader.scrollTo(Self.end, anchor: .bottom) }
                }
            }
        }
    }
}

/// A text that keeps its natural height up to `maxHeight`, and scrolls beyond.
struct CappedScroll<Content: View>: View {
    let maxHeight: CGFloat
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 60

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(height, maxHeight))
    }
}

private struct ShortScreen: ViewModifier {
    @Environment(\.dynamicTypeSize) private var type
    @Binding var short: Bool

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: Bool.self) { $0.size.height < 700 } action: { small in
                low = small
                short = small || type >= .xxLarge
            }
            .onChange(of: type) { _, type in short = low || type >= .xxLarge }
    }

    @State private var low = false
}

extension View {
    /// For a whole screen: true when its pictures must be smaller (iPhone SE, or large text).
    func shortScreen(_ short: Binding<Bool>) -> some View { modifier(ShortScreen(short: short)) }
}
