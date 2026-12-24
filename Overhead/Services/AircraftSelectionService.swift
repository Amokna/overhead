import Foundation

/// Picks the aircraft to feature, holds it for a while, then moves on fairly.
struct AircraftSelectionService {
    struct Candidate: Equatable {
        var hex: String
        var distanceKm: Double
        /// Degrees above the horizon, when altitude is known.
        var elevationAngle: Double?
        var isApproaching: Bool
        var altitudeFeet: Double?

        /// Lower is more relevant. Mostly distance in km, nudged by the other priorities.
        var score: Double {
            distanceKm - (elevationAngle ?? 0) / 90 * 1.5 - (isApproaching ? 0.5 : 0) + min(altitudeFeet ?? 20_000, 40_000) / 40_000 * 0.5
        }
    }

    var radiusKm: Double
    var duration: TimeInterval
    var cycles: Bool
    /// Aircraft this close in score to the best one take turns.
    static let similarScore = 3.0

    private(set) var selected: String?
    private var since = Date.distantPast
    private var lastShown: [String: Date] = [:]
    private var pinned: (hex: String, until: Date)?

    init(radiusKm: Double, duration: TimeInterval, cycles: Bool) {
        self.radiusKm = radiusKm; self.duration = duration; self.cycles = cycles
    }

    /// Someone tapped an aircraft on the map: show it for a while, wherever it is.
    mutating func pin(_ hex: String, until: Date) { pinned = (hex, until) }

    mutating func reset() { selected = nil; pinned = nil; lastShown = [:]; since = .distantPast }

    mutating func choose(from all: [Candidate], at now: Date) -> String? {
        if let pin = pinned {
            if now < pin.until, all.contains(where: { $0.hex == pin.hex }) { return pin.hex == selected ? pin.hex : show(pin.hex, now) }
            pinned = nil
            since = .distantPast
        }
        // The current aircraft gets a little extra room, so it can't flicker at the edge.
        let eligible = all.filter { $0.distanceKm <= ($0.hex == selected ? radiusKm * 1.1 : radiusKm) }.sorted { ($0.score, $0.hex) < ($1.score, $1.hex) }
        lastShown = lastShown.filter { now.timeIntervalSince($0.value) < 1_800 }
        guard let best = eligible.first else { selected = nil; return nil }
        guard let current = eligible.first(where: { $0.hex == selected }) else { return show(best.hex, now) }

        if now.timeIntervalSince(since) < duration {
            let muchCloser = best.hex != current.hex && best.distanceKm < current.distanceKm * 0.5 && current.distanceKm - best.distanceKm > 1.5
            // Not twice in a row for the same newcomer: two aircraft must not trade places.
            let isNew = lastShown[best.hex].map { now.timeIntervalSince($0) > duration * 2 } ?? true
            return muchCloser && isNew ? show(best.hex, now) : current.hex
        }
        guard cycles else { return show(best.hex, now) }
        let similar = eligible.filter { $0.score - best.score <= Self.similarScore }
        // Whoever has waited longest goes next; never-shown aircraft first, most relevant first.
        let next = similar.filter { $0.hex != current.hex }.min { (lastShown[$0.hex] ?? .distantPast) < (lastShown[$1.hex] ?? .distantPast) }
        return show(next?.hex ?? best.hex, now)
    }

    private mutating func show(_ hex: String, _ now: Date) -> String {
        if let selected { lastShown[selected] = now }
        selected = hex; since = now; lastShown[hex] = now
        return hex
    }
}

extension AircraftSelectionService.Candidate {
    init(_ plane: Aircraft, position: Coordinate, observer: ObserverLocation) {
        let here = Coordinate(latitude: observer.latitude, longitude: observer.longitude)
        let r = plane.report
        let distance = Geo.distanceKm(here, position)
        let feet = r.geometricAltitudeFeet ?? r.altitudeFeet
        let angle = feet.map { Geo.elevationAngle(distanceKm: distance, heightKm: max(0, $0 * Units.metresPerFoot - observer.elevationMetres) / 1000) }
        var approaching = false
        if let track = r.trackDegrees, (r.groundSpeedKnots ?? 0) > 20 {
            let off = abs((Geo.bearing(from: position, to: here) - track + 540).truncatingRemainder(dividingBy: 360) - 180)
            approaching = off < 60
        }
        self.init(hex: r.hex, distanceKm: distance, elevationAngle: angle, isApproaching: approaching, altitudeFeet: r.altitudeFeet)
    }
}
