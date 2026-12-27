import SwiftUI
import MapKit
import CoreLocation

/// A museum found by Apple Maps.
struct NearbyMuseum: Identifiable {
    let id: String
    let item: MKMapItem
    /// Straight-line distance from the person, in meters. Nil when their location is not known.
    let distance: CLLocationDistance?

    init(item: MKMapItem, from user: CLLocation?) {
        let coordinate = item.placemark.coordinate
        id = Self.id(of: item)
        self.item = item
        distance = user?.distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
    }

    var name: String { item.name ?? L("Museums") }
    var coordinate: CLLocationCoordinate2D { item.placemark.coordinate }

    /// "850 m", "2.4 km", "1.5 mi": in the app's language, with the units set on the phone.
    var distanceText: String? {
        guard let distance else { return nil }
        let formatter = MKDistanceFormatter()
        formatter.locale = AppLanguage.locale
        formatter.unitStyle = .abbreviated
        switch Locale.current.measurementSystem {
        case .us: formatter.units = .imperial
        case .uk: formatter.units = .imperialWithYards
        default: formatter.units = .metric
        }
        return formatter.string(fromDistance: distance)
    }

    static func id(of item: MKMapItem) -> String {
        let coordinate = item.placemark.coordinate
        return "\(item.name ?? "")|\(coordinate.latitude)|\(coordinate.longitude)"
    }
}

/// Finds the person, then the museums around them (or in the area shown on the map) with Apple Maps.
/// The location is only used for that search: it is neither stored nor sent to our statistics.
final class MuseumFinder: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum Phase {
        case loading, ready
        /// Location refused, or turned off on the phone.
        case denied
        /// Location allowed, but the phone could not find it.
        case noLocation
        /// Apple Maps did not answer.
        case failed
    }

    @Published private(set) var phase: Phase = .loading
    /// Nearest first.
    @Published private(set) var museums: [NearbyMuseum] = []
    @Published private(set) var isAuthorized = false
    /// True while the list is about the person's surroundings, false after a search elsewhere on the map.
    @Published private(set) var isAroundUser = true

    /// Called after a search around the person, with the part of the map to show.
    var onFound: ((MKCoordinateRegion) -> Void)?

    private let manager = CLLocationManager()
    private var userLocation: CLLocation?
    private var isLocating = false
    private var lastArea: MKCoordinateRegion?
    private var search: Task<Void, Never>?

    /// Asks for the location the first time.
    func start() {
        guard manager.delegate == nil else { return }
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.delegate = self
        // iOS only calls the delegate for the current status when the manager is created, before it is set here.
        updateAuthorization()
    }

    func stop() {
        search?.cancel()
    }

    func retry() {
        if !isAroundUser, let lastArea {
            searchArea(lastArea)
        } else if userLocation != nil {
            searchAroundUser()
        } else {
            locate()
        }
    }

    // MARK: Location

    private func locate() {
        phase = .loading
        guard !isLocating else { return }
        isLocating = true
        manager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        updateAuthorization()
    }

    private func updateAuthorization() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            isAuthorized = true
            if userLocation == nil { locate() }
        default:
            isAuthorized = false
            // A search made by hand on the map stays.
            if isAroundUser { phase = .denied }
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        isLocating = false
        guard let location = locations.last else { return }
        userLocation = location
        searchAroundUser()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        isLocating = false
        guard userLocation == nil, isAuthorized, isAroundUser else { return }
        phase = .noLocation
    }

    // MARK: Search

    /// Widens the search until there are a few museums: a couple of streets in a big city, a whole region in the countryside.
    private func searchAroundUser() {
        guard let user = userLocation else { return }
        isAroundUser = true
        run(sortedFrom: user) {
            var found: [MKMapItem] = []
            for radius in [2_000, 10_000, 50_000] as [CLLocationDistance] {
                found = try await Self.museums(around: user.coordinate, radius: radius)
                if found.count >= 5 { break }
            }
            return found
        } then: { [weak self] in
            guard let self else { return }
            onFound?(Self.region(around: user.coordinate, museums: museums))
        }
    }

    /// Museums in the part of the map on screen.
    func searchArea(_ region: MKCoordinateRegion) {
        isAroundUser = false
        lastArea = region
        let center = CLLocation(latitude: region.center.latitude, longitude: region.center.longitude)
        let edge = CLLocation(latitude: region.center.latitude + region.span.latitudeDelta / 2,
                              longitude: region.center.longitude + region.span.longitudeDelta / 2)
        run(sortedFrom: userLocation ?? center) {
            try await Self.museums(around: region.center, radius: max(500, center.distance(from: edge)))
        }
    }

    private func run(sortedFrom origin: CLLocation,
                     _ request: @escaping () async throws -> [MKMapItem],
                     then done: (() -> Void)? = nil) {
        search?.cancel()
        phase = .loading
        search = Task { @MainActor [weak self] in
            do {
                let items = try await request()
                guard let self, !Task.isCancelled else { return }
                var seen = Set<String>()
                museums = items
                    .filter { seen.insert(NearbyMuseum.id(of: $0)).inserted }
                    .sorted { Self.distance($0, origin) < Self.distance($1, origin) }
                    .map { NearbyMuseum(item: $0, from: self.userLocation) }
                phase = .ready
                done?()
            } catch {
                guard let self, !Task.isCancelled else { return }
                museums = []
                phase = .failed
            }
        }
    }

    private static func museums(around center: CLLocationCoordinate2D, radius: CLLocationDistance) async throws -> [MKMapItem] {
        let request = MKLocalPointsOfInterestRequest(center: center, radius: min(radius, MKLocalPointsOfInterestRequest.maxRadius))
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.museum])
        do {
            return try await MKLocalSearch(request: request).start().mapItems
        } catch let error as MKError where error.code == .placemarkNotFound {
            // Apple Maps reports "nothing here" as an error.
            return []
        }
    }

    private static func distance(_ item: MKMapItem, _ origin: CLLocation) -> CLLocationDistance {
        let coordinate = item.placemark.coordinate
        return origin.distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
    }

    /// The person and the nearest museums, with some room around.
    private static func region(around user: CLLocationCoordinate2D, museums: [NearbyMuseum]) -> MKCoordinateRegion {
        guard !museums.isEmpty else {
            return MKCoordinateRegion(center: user, latitudinalMeters: 10_000, longitudinalMeters: 10_000)
        }
        var rect = MKMapRect(origin: MKMapPoint(user), size: MKMapSize(width: 0, height: 0))
        for museum in museums.prefix(6) {
            rect = rect.union(MKMapRect(origin: MKMapPoint(museum.coordinate), size: MKMapSize(width: 0, height: 0)))
        }
        var region = MKCoordinateRegion(rect)
        region.span.latitudeDelta = max(0.012, region.span.latitudeDelta * 1.5)
        region.span.longitudeDelta = max(0.012, region.span.longitudeDelta * 1.5)
        return region
    }
}

/// Map of the museums around the person, with the list below: name, distance, directions in Apple Maps.
struct MuseumMapView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @StateObject private var finder = MuseumFinder()
    @State private var camera: MapCameraPosition = .automatic
    @State private var selection: String?
    /// Part of the map on screen, and what it was at the last search: when they differ, the area can be searched.
    @State private var visible: MKCoordinateRegion?
    @State private var searched: MKCoordinateRegion?

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                map
                panel
                    .frame(height: geo.size.height * 0.44)
            }
        }
        .background(Palette.bg)
        .onAppear {
            finder.onFound = { region in
                // The next stop of the map is where this search was made.
                searched = nil
                withAnimation(.gentle) { camera = .region(region) }
            }
            finder.start()
            Analytics.track("museum_map_opened")
        }
        .onDisappear { finder.stop() }
    }

    // MARK: Map

    private var map: some View {
        Map(position: $camera, selection: $selection) {
            UserAnnotation()
            ForEach(finder.museums) { museum in
                Marker(museum.name, systemImage: "building.columns.fill", coordinate: museum.coordinate)
                    .tint(Palette.blue)
                    .tag(museum.id)
            }
        }
        // Only our museums: Apple's own pins would show them twice.
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls {
            if finder.isAuthorized { MapUserLocationButton() }
            MapCompass()
        }
        // The panel's rounded top overlaps the map: keeps Apple's logo and legal link above it.
        .safeAreaPadding(.bottom, 20)
        .onMapCameraChange(frequency: .onEnd) { context in
            visible = context.region
            if searched == nil { searched = context.region }
        }
        .onChange(of: selection) { _, id in
            if id != nil { Haptics.selection() }
        }
        .overlay(alignment: .topLeading) {
            Button {
                Haptics.tap()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Palette.bg))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(L("Close"))
            .padding(.leading, 16)
            .padding(.top, 8)
        }
        .overlay(alignment: .bottom) {
            if canSearchArea, let visible {
                Button {
                    Haptics.tap()
                    selection = nil
                    searched = visible
                    finder.searchArea(visible)
                } label: {
                    Label(L("Search this area"), systemImage: "magnifyingglass")
                        .font(.figtree(14, .semibold))
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .background(Capsule().fill(Palette.bg))
                        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
                }
                .buttonStyle(.pressable)
                .padding(.bottom, 28)
                .transition(.opacity)
            }
        }
        .animation(.snappy, value: canSearchArea)
    }

    /// The map was moved or zoomed enough since the last search.
    private var canSearchArea: Bool {
        guard let visible, let searched, finder.phase != .loading else { return false }
        let moved = abs(visible.center.latitude - searched.center.latitude) > searched.span.latitudeDelta * 0.3
            || abs(visible.center.longitude - searched.center.longitude) > searched.span.longitudeDelta * 0.3
        let zoom = visible.span.latitudeDelta / max(searched.span.latitudeDelta, 0.000_001)
        return moved || zoom > 1.6 || zoom < 0.6
    }

    // MARK: List

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(finder.isAroundUser ? L("Museums near you") : L("Museums"))
                .font(.aHeading).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 24)
                .padding(.top, 20)
            switch finder.phase {
            case .loading:
                message(L("Looking for museums…"), loading: true)
            case .denied:
                message(L("Turn on location in Settings to see the museums near you, or move the map to search elsewhere."),
                        button: L("Open Settings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            case .noLocation:
                message(L("Your location could not be found. Try again, or move the map to search elsewhere."),
                        button: L("Try again")) { finder.retry() }
            case .failed:
                message(L("The museums could not be loaded. Check your connection and try again."),
                        button: L("Try again")) { finder.retry() }
            case .ready where finder.museums.isEmpty:
                message(L("No museum found here. Move the map to search elsewhere."))
            case .ready:
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24)
                .fill(Palette.bg)
                .padding(.top, -16)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(finder.museums) { museum in
                        MuseumRow(museum: museum, selected: selection == museum.id) {
                            selection = museum.id
                            withAnimation(.gentle) {
                                camera = .region(MKCoordinateRegion(center: museum.coordinate,
                                                                    latitudinalMeters: 1_200, longitudinalMeters: 1_200))
                            }
                        }
                        .id(museum.id)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 2)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .onChange(of: selection) { _, id in
                guard let id else { return }
                withAnimation(.gentle) { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    private func message(_ text: String, loading: Bool = false, button: String? = nil, action: @escaping () -> Void = {}) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                if loading { ProgressView().tint(Palette.blue) }
                Text(text)
                    .font(.aBody).foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let button {
                    Button(button) {
                        Haptics.tap()
                        action()
                    }
                    .buttonStyle(.primary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }
}

private struct MuseumRow: View {
    let museum: NearbyMuseum
    let selected: Bool
    /// The row was tapped: show the museum on the map.
    let onSelect: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onSelect) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(museum.name)
                        .font(.bodyStrong).foregroundStyle(Palette.ink)
                        .lineLimit(2)
                    if let distance = museum.distanceText {
                        Text(distance).font(.aCaption).foregroundStyle(Palette.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityAddTraits(selected ? .isSelected : [])

            Button {
                Haptics.tap()
                // Neither the museum nor the place: it would tell where the person is.
                Analytics.track("museum_directions")
                museum.item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
            } label: {
                Text(L("Directions"))
                    .font(.figtree(14, .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Capsule().fill(Palette.blue))
            }
            .buttonStyle(.pressable)
            .accessibilityLabel("\(L("Directions")), \(museum.name)")
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 16).fill(selected ? Palette.mistLight : Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? Palette.blue : .clear, lineWidth: 2))
        .animation(.snappy, value: selected)
    }
}
