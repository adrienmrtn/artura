import Foundation
import ImageIO
import UniformTypeIdentifiers
import WidgetKit

/// Prepares the widget from the app: the artworks of the coming days, with their pictures, in the folder
/// shared with the extension (`WidgetShare`). The widget then follows the feed, even offline.
@MainActor
enum WidgetFeed {
    /// Days prepared in advance: how long the widget follows the feed without the app being opened.
    static let daysAhead = 14
    /// Longest side of the pictures, in pixels. iOS refuses a widget whose pictures are too large.
    private nonisolated static let pictureSize = 720

    private static var running: Task<Void, Never>?

    /// `days`: the artwork of each date, in the app's language. Called each time the app is opened: the
    /// widget is always redrawn, even when nothing changed, in case iOS left it on an old artwork.
    static func update(_ days: [(day: Date, artwork: Artwork)]) {
        guard WidgetShare.folder != nil, !days.isEmpty else { return }
        let previous = running
        previous?.cancel()
        running = Task.detached(priority: .utility) {
            // One at a time: two updates never write the folder together.
            await previous?.value
            guard !Task.isCancelled else { return }
            await write(days)
        }
    }

    private nonisolated static func write(_ days: [(day: Date, artwork: Artwork)]) async {
        var prepared: [String: DailyArtwork] = [:]
        for (day, art) in days {
            prepared[DailyRule.key(day)] = DailyArtwork(id: art.id, title: art.title, artist: art.artist,
                                                        yearLabel: art.yearLabel,
                                                        // The bundled pictures are in the widget too.
                                                        image: art.isRemote ? art.id : art.image,
                                                        teaser: art.teaser)
        }

        // Today's picture first, so that the widget is never redrawn without it when it can be had.
        let remote = days.map(\.artwork).filter(\.isRemote)
        if let today = remote.first { await savePicture(of: today) }
        guard !Task.isCancelled else { return }
        WidgetShare.save(prepared)
        WidgetCenter.shared.reloadAllTimelines()

        var added = false
        for art in remote.dropFirst() {
            guard !Task.isCancelled else { return }
            if await savePicture(of: art) { added = true }
        }
        guard !Task.isCancelled else { return }
        if added { WidgetCenter.shared.reloadAllTimelines() }
        removePictures(except: Set(remote.map(\.id)))
    }

    /// Downloads and reduces a picture, unless it is already there. True if it was added.
    @discardableResult
    private nonisolated static func savePicture(of artwork: Artwork) async -> Bool {
        guard let file = WidgetShare.pictureURL(artwork.id), !FileManager.default.fileExists(atPath: file.path),
              let address = URL(string: artwork.image),
              let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: address, timeoutInterval: 15)),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let reduced = reduce(data) else { return false }
        return (try? reduced.write(to: file, options: .atomic)) != nil
    }

    private nonisolated static func reduce(_ data: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pictureSize
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }

    /// The pictures of past days are not needed any more.
    private nonisolated static func removePictures(except kept: Set<String>) {
        guard let folder = WidgetShare.folder,
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        for file in files where file.pathExtension == "jpg" && !kept.contains(file.deletingPathExtension().lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }
}
