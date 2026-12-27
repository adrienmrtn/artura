import SwiftUI
import UIKit

/// The lesson asked for from the widget (`WidgetLink`). It waits until the app can show it: after the launch
/// screen, the onboarding, the catalog. It then opens above whatever is on screen, which is found again on closing.
@MainActor
final class LessonLink: ObservableObject {
    static let shared = LessonLink()

    /// Id of the artwork to open.
    @Published private(set) var requested: String?
    private var opening: Task<Void, Never>?

    private init() {
        // Debug captures: `-openArtwork perle`, as if the widget had been tapped.
        requested = AppDebug.string("openArtwork")
    }

    func request(_ id: String) {
        Analytics.track("widget_opened", ["artwork": id])
        requested = id
    }

    /// Opens the lesson asked for, if there is one. `screen` gives the lesson the environment of the app.
    func open<Screen: View>(from content: ContentStore, screen: @escaping (Artwork) -> Screen) {
        guard let id = requested, let artwork = content.artwork(id) else { return }
        requested = nil
        opening?.cancel()
        // Already reading it: the lesson stays where it was.
        guard !OpenLesson.contains(id) else { return }
        opening = Task {
            // UIKit refuses to present over a screen that is still sliding.
            for _ in 0..<20 {
                if let top = Self.topController, !top.isBeingPresented, !top.isBeingDismissed {
                    let host = UIHostingController(rootView: screen(artwork))
                    host.modalPresentationStyle = .fullScreen
                    top.present(host, animated: true)
                    return
                }
                try? await Task.sleep(nanoseconds: 250_000_000)
                if Task.isCancelled { return }
            }
        }
    }

    private static var topController: UIViewController? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        var top = (windows.first(where: \.isKeyWindow) ?? windows.first)?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}

/// Held by each lesson on screen, to know which ones are open.
@MainActor
final class OpenLesson: ObservableObject {
    private static let all = NSHashTable<OpenLesson>.weakObjects()
    private let id: String

    init(_ id: String) {
        self.id = id
        Self.all.add(self)
    }

    static func contains(_ id: String) -> Bool { all.allObjects.contains { $0.id == id } }
}
