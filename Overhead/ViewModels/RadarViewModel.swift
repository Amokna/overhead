import Combine
import SwiftUI
import UIKit

/// Holds one value and tells the screen only when it really changes.
/// Each part of the display watches its own store, so the clock never redraws the map.
@MainActor
final class Store<Value: Equatable>: ObservableObject {
    @Published private(set) var value: Value
    init(_ value: Value) { self.value = value }
    func set(_ next: Value) { if next != value { value = next } }
}

struct StatusBarContent: Equatable {
    var time = ""
    var link: LinkStatus = .connecting
    var index: Int?
    var total = 0
    var countdown = 0
    var updated = "--:--:--"
}

struct RadarPlane: Equatable {
    var hex: String
    var name: String
    var coordinate: Coordinate
    var track: Double
    var shape: AircraftShape
    var isSelected: Bool
    var isStale: Bool
    var trail: [Coordinate]
}

/// Pages that open on top of the display.
enum Page: Equatable {
    case help, settings, location, colours
    case aircraftType(code: String, name: String)
}

struct ClockContent: Equatable {
    var time = ""
    var date = ""
}

@MainActor
final class RadarViewModel: ObservableObject {
    @Published private(set) var configuration: AppConfiguration
    @Published private(set) var settings: UserSettings
    @Published var page: Page? { didSet { if page == nil { redrawIfRecoloured() } } }
    /// Changes when the display must be drawn again in new colours.
    @Published private(set) var drawing = 0
    private var drawnPalette: Palette
    private var drawnChristmas: Bool
    /// One line each about the last contact with the data services.
    @Published private(set) var positionStatus = "NOT USED YET"
    @Published private(set) var routeStatus = "NOT USED YET"
    let status = Store(StatusBarContent())
    let clock = Store(ClockContent())
    let panel = Store(PanelContent.connecting)
    let radar = Store<[RadarPlane]>([])
    /// "01:38" while data is late or missing, otherwise nil.
    let dataAge = Store<String?>(nil)
    @Published private(set) var observer: ObserverLocation
    @Published private(set) var isNight = false
    private(set) var metadata: MetadataService

    let provider: AircraftDataProvider
    let photos: PhotoStore
    private let routes: RouteLookupService
    private let brightness: BrightnessService
    private let music = ChristmasMusic()
    private var network: NetworkMonitor?
    private var tracker: AircraftTracker
    private var selection: AircraftSelectionService
    private var policy: RefreshPolicy
    private var answers: [String: RouteLookupService.Answer] = [:]
    /// Routes from the built-in list, shown until the online check is done.
    private var suggested: [String: [FlightRoute]] = [:]
    private var askingRoutes: Set<String> = []
    /// Asked at least once. Without an answer these show ROUTE UNKNOWN, not FINDING ROUTE.
    private var triedRoutes: Set<String> = []

    private var loop: Task<Void, Never>?
    private var isFetching = false
    private var generation = 0
    private var networkUp = true
    private var started = Date()
    private var lastSuccess: Date?
    private var nextFetch = Date.distantPast
    private var lastDelay: TimeInterval = 0
    private let timeFormat = RadarViewModel.format("HH:mm:ss")
    private let clockFormat = RadarViewModel.format("HH:mm")
    private let dateFormat = RadarViewModel.format("EEE d MMM yyyy")

    init() {
        let saved = UserSettings.load(), c = saved.applied()
        settings = saved
        configuration = c
        drawnPalette = c.palette
        Theme.palette = c.palette
        Theme.isChristmas = saved.theme == .christmas
        drawnChristmas = saved.theme == .christmas
        let client = URLSessionClient(timeout: c.requestTimeout)
        #if SIMULATION
        provider = SimulatedProvider()
        #else
        provider = AircraftAPIService(kind: c.dataProvider, client: client)
        #endif
        routes = RouteLookupService(client: client)
        photos = PhotoStore(client: client)
        brightness = BrightnessService(configuration: c)
        let interval = max(c.refreshInterval, provider.minimumInterval)
        // A slow provider must not make every aircraft look out of date.
        let stale = max(c.staleAfter, interval * 2)
        tracker = AircraftTracker(trailDuration: c.trailDuration, staleAfter: stale, removeAfter: max(c.removeAfter, stale * 1.5))
        selection = AircraftSelectionService(radiusKm: c.overheadRadiusKm, duration: c.selectionDuration, cycles: c.cyclesAutomatically)
        policy = RefreshPolicy(interval: interval, maximumBackoff: c.maximumBackoff)
        let location = ObserverLocation.load()
        observer = location
        metadata = MetadataService(bundle: .main, around: Coordinate(latitude: location.latitude, longitude: location.longitude))
        network = NetworkMonitor { [weak self] isUp in self?.networkChanged(isUp) }
    }

    // MARK: Life cycle

    func activate() {
        UIApplication.shared.isIdleTimerDisabled = true
        guard loop == nil else { return }
        if lastSuccess == nil { started = Date() }
        nextFetch = .distantPast
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                // Wake just after each whole second, so the clock steps evenly.
                let fraction = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1)
                try? await Task.sleep(nanoseconds: UInt64((1.02 - fraction) * 1_000_000_000))
            }
        }
    }

    func deactivate(inBackground: Bool) {
        brightness.restore()
        guard inBackground else { return }
        music.update(isWanted: false)
        UIApplication.shared.isIdleTimerDisabled = false
        loop?.cancel()
        loop = nil
    }

    /// Applies a change from the settings screen straight away.
    func change(_ edit: (inout UserSettings) -> Void) {
        var next = settings
        edit(&next)
        guard next != settings else { return }
        settings = next
        next.save()
        let old = configuration, c = next.applied()
        configuration = c
        Theme.palette = c.palette
        Theme.isChristmas = next.theme == .christmas
        music.update(isWanted: next.wantsMusic)
        if page == nil { redrawIfRecoloured() }
        selection.duration = c.selectionDuration
        selection.cycles = c.cyclesAutomatically
        selection.radiusKm = c.overheadRadiusKm
        policy.interval = max(c.refreshInterval, provider.minimumInterval)
        tracker.staleAfter = max(c.staleAfter, policy.interval * 2)
        tracker.removeAfter = max(c.removeAfter, tracker.staleAfter * 1.5)
        // A wider radar needs more aircraft; a small pause keeps repeated taps from flooding the service.
        if c.retrievalRadiusKm > old.retrievalRadiusKm { hurry() }
        nextFetch = min(nextFetch, Date().addingTimeInterval(policy.interval))
        render(Date())
    }

    /// While a colour is being picked the display behind is left alone; it is redrawn on closing.
    private func redrawIfRecoloured() {
        guard drawnPalette != configuration.palette || drawnChristmas != (settings.theme == .christmas) else { return }
        drawnPalette = configuration.palette
        drawnChristmas = settings.theme == .christmas
        drawing += 1
    }

    /// One step closer or farther, from the buttons or a pinch.
    func zoom(in closer: Bool) {
        if let distance = settings.zoomed(in: closer) { change { $0.radarRadiusKm = distance } }
    }

    /// Someone tapped an aircraft on the map.
    func show(_ hex: String) {
        let now = Date()
        selection.pin(hex, until: now.addingTimeInterval(max(60, configuration.selectionDuration)))
        render(now)
    }

    /// Saves a new position. Without a height, the nearest airport's is close enough.
    func move(to position: Coordinate, elevation: Double?) {
        let airport = metadata.moved(to: position).nearestAirport(to: position)?.elevationFeet
        move(to: ObserverLocation(latitude: position.latitude, longitude: position.longitude, elevationMetres: elevation ?? airport.map { $0 * Units.metresPerFoot } ?? 0))
    }

    private func hurry() {
        generation += 1
        isFetching = false
        nextFetch = Date().addingTimeInterval(3)
        lastDelay = 3
    }

    func move(to location: ObserverLocation) {
        location.save()
        observer = location
        metadata = metadata.moved(to: here)
        tracker = AircraftTracker(trailDuration: tracker.trailDuration, staleAfter: tracker.staleAfter, removeAfter: tracker.removeAfter)
        selection.reset()
        generation += 1
        isFetching = false
        lastSuccess = nil
        started = Date()
        // Never faster than the provider allows, even when the location is changed repeatedly.
        nextFetch = Date().addingTimeInterval(2)
        lastDelay = 2
    }

    private func networkChanged(_ isUp: Bool) {
        if isUp && !networkUp { nextFetch = min(nextFetch, Date().addingTimeInterval(2)) }
        networkUp = isUp
    }

    // MARK: Once a second

    private func tick() {
        let now = Date()
        // If the phone's clock is corrected backwards, don't wait for a time far in the future.
        if nextFetch.timeIntervalSince(now) > lastDelay + 5 { nextFetch = now }
        if now >= nextFetch, !isFetching { fetch() }
        let night = brightness.isNight(at: now)
        if night != isNight { isNight = night }
        if UIApplication.shared.applicationState == .active { brightness.apply(isNight: night) }
        music.update(isWanted: settings.wantsMusic)
        render(now)
    }

    private func fetch() {
        isFetching = true
        let current = generation, centre = here, radius = configuration.retrievalRadiusKm
        Task {
            var delay: TimeInterval
            do {
                let reports = try await provider.aircraft(near: centre, radiusKm: radius)
                guard current == generation else { return }
                lastSuccess = Date()
                networkUp = true
                note("OK", on: \.positionStatus)
                tracker.update(with: reports, nearestAirport: metadata.nearestAirport)
                let flying = Set(tracker.aircraft.values.compactMap(\.report.callsign))
                answers = answers.filter { flying.contains($0.key) }
                triedRoutes.formIntersection(flying)
                suggested = suggested.filter { flying.contains($0.key) }
                delay = policy.succeeded() * thermalFactor
            } catch {
                guard current == generation else { return }
                delay = policy.failed(error)
                note((error as? FetchError)?.explanation ?? "FAILED", on: \.positionStatus)
            }
            lastDelay = delay
            nextFetch = Date().addingTimeInterval(delay)
            isFetching = false
            render(Date())
        }
    }

    private func note(_ text: String, on path: ReferenceWritableKeyPath<RadarViewModel, String>) {
        if self[keyPath: path] != text { self[keyPath: path] = text }
    }

    /// A hot phone does less work until it cools down.
    private var thermalFactor: Double {
        switch ProcessInfo.processInfo.thermalState {
        case .serious: return 2
        case .critical: return 4
        default: return 1
        }
    }

    // MARK: Working out what to show

    private var here: Coordinate { Coordinate(latitude: observer.latitude, longitude: observer.longitude) }

    private func render(_ now: Date) {
        tracker.expire(at: now)
        var link = LinkStatus.evaluate(now: now, lastSuccess: lastSuccess, started: started, interval: policy.interval * thermalFactor, networkUp: networkUp, offlineAfter: configuration.removeAfter)
        #if SIMULATION
        link = .simulated
        #endif

        struct Placed { var plane: Aircraft; var position: Coordinate; var distance: Double; var stale: Bool }
        let placed: [Placed] = tracker.aircraft.values.compactMap { plane in
            if plane.report.isOnGround && !configuration.showsGroundedAircraft { return nil }
            let position = AircraftInterpolator.position(of: plane.report, at: now, limit: configuration.extrapolationLimit)
            return Placed(plane: plane, position: position, distance: Geo.distanceKm(here, position), stale: tracker.isStale(plane, at: now))
        }.sorted { $0.distance < $1.distance }

        // While data is flowing, choose afresh. When it stops, hold what was there until it expires.
        let feedIsLate = link == .delayed || link == .offline
        var selected = selection.selected
        if !feedIsLate {
            let candidates = placed.filter { !$0.stale }.map { AircraftSelectionService.Candidate($0.plane, position: $0.position, observer: observer) }
            selected = selection.choose(from: candidates, at: now)
        }
        let featured = placed.first { $0.plane.id == selected }
        lookUpRoutes(for: ([featured].compactMap { $0 } + placed.filter { $0.distance <= configuration.overheadRadiusKm }.prefix(3)).map(\.plane))

        let inRange = placed.filter { $0.distance <= configuration.radarRadiusKm && !$0.stale }
        if let featured {
            panel.set(.aircraft(PanelFormatter.panel(
                for: featured.plane, metadata: metadata.metadata(for: featured.plane.report),
                route: featured.plane.report.callsign.map { answers[$0] ?? suggested[$0].map { .found([$0]) } ?? .notListed } ?? .notListed,
                isRoutePending: featured.plane.report.callsign.map { answers[$0] == nil && suggested[$0] == nil && !triedRoutes.contains($0) && RouteLookupService.hasPublishedRoute($0) } ?? false,
                position: featured.position, observer: here, isMetric: configuration.isMetric)))
        } else if link == .offline {
            panel.set(.noData)
        } else if link == .connecting {
            panel.set(.connecting)
        } else {
            panel.set(.idle(IdlePanel(aircraftInRange: inRange.count, closest: inRange.first { !$0.plane.report.isOnGround }.map { PanelFormatter.kilometres($0.distance) })))
        }

        let showsTrail = configuration.showsTrails && thermalFactor == 1
        radar.set(placed.filter { $0.distance <= configuration.retrievalRadiusKm }.prefix(configuration.maximumAircraftDisplayed).map {
            let isSelected = $0.plane.id == selected
            return RadarPlane(hex: $0.plane.id, name: $0.plane.displayName, coordinate: $0.position, track: $0.plane.report.trackDegrees ?? 0,
                              shape: metadata.metadata(for: $0.plane.report).shape, isSelected: isSelected, isStale: $0.stale || link == .offline,
                              trail: isSelected && showsTrail ? $0.plane.trail.map(\.coordinate) : [])
        })
        status.set(StatusBarContent(
            time: timeFormat.string(from: now), link: link,
            index: inRange.firstIndex { $0.plane.id == selected }.map { $0 + 1 }, total: inRange.count,
            countdown: max(0, Int(nextFetch.timeIntervalSince(now).rounded(.up))),
            updated: lastSuccess.map(timeFormat.string) ?? "--:--:--"))
        clock.set(ClockContent(time: clockFormat.string(from: now), date: dateLine(now)))
        dataAge.set(feedIsLate ? lastSuccess.map { PanelFormatter.age(now.timeIntervalSince($0)) } : nil)
    }

    private func lookUpRoutes(for planes: [Aircraft]) {
        for callsign in Set(planes.compactMap(\.report.callsign)) where answers[callsign] == nil && !askingRoutes.contains(callsign) && RouteLookupService.hasPublishedRoute(callsign) {
            #if SIMULATION
            answers[callsign] = SimulatedProvider.route(for: callsign)
            #else
            askingRoutes.insert(callsign)
            let builtIn = metadata.builtInRoute(for: callsign)
            if let builtIn, !triedRoutes.contains(callsign) { suggested[callsign] = builtIn }
            Task {
                let answer = await routes.route(for: callsign)
                askingRoutes.remove(callsign)
                triedRoutes.insert(callsign)
                note(await routes.status, on: \.routeStatus)
                // Online answers first, the built-in list last. Without a connection the list is enough.
                switch answer {
                case .found(let sources)?: answers[callsign] = .found(sources + [builtIn].compactMap { $0 })
                case .notListed?: answers[callsign] = builtIn.map { .found([$0]) } ?? .notListed
                case nil: break
                }
            }
            #endif
        }
    }

    private func dateLine(_ now: Date) -> String {
        let date = dateFormat.string(from: now).uppercased()
        guard settings.theme == .christmas, let left = ChristmasCountdown.text(for: now) else { return date }
        return date.split(separator: " ").prefix(3).joined(separator: " ") + " · " + left
    }

    /// Snow is for a cool phone with nothing on top of the display.
    var isSnowing: Bool { settings.theme == .christmas && settings.showsSnow && page == nil }

    private static func format(_ pattern: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = pattern
        return f
    }
}
