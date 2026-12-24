import MapKit
import UIKit

/// The still parts of the radar: map tint, distance rings, airports and the observer.
enum RadarOverlay {
    final class Marker: NSObject, MKAnnotation {
        enum Kind { case observer, airport, ringLabel }
        let kind: Kind
        let text: String
        let coordinate: CLLocationCoordinate2D
        /// Near the left edge the name goes on the right, so it isn't cut off.
        var isFarWest = false
        init(_ kind: Kind, _ text: String, _ coordinate: CLLocationCoordinate2D) { self.kind = kind; self.text = text; self.coordinate = coordinate }
    }

    static func overlays(around centre: CLLocationCoordinate2D, configuration c: AppConfiguration) -> (tint: MKOverlay?, rings: [MKOverlay]) {
        let here = Coordinate(latitude: centre.latitude, longitude: centre.longitude)
        var corners = [45.0, 135, 225, 315].map { Geo.destination(from: here, bearing: $0, distanceKm: c.radarRadiusKm * 4).location }
        let tint = c.mapTintStrength > 0 ? MKPolygon(coordinates: &corners, count: corners.count) : nil
        let rings = c.showsRadarRings ? distances(c).map { MKCircle(center: centre, radius: $0 * 1000) } : []
        return (tint, rings)
    }

    /// The even rings, plus one marking what counts as overhead.
    private static func distances(_ c: AppConfiguration) -> [Double] { Array(Set(c.ringDistancesKm + [c.overheadRadiusKm])).sorted() }

    static func markers(around centre: CLLocationCoordinate2D, airports: [Airport], configuration c: AppConfiguration) -> [Marker] {
        let here = Coordinate(latitude: centre.latitude, longitude: centre.longitude)
        var markers = [Marker(.observer, "", centre)]
        markers += airports.filter { Geo.distanceKm($0.coordinate, here) < c.radarRadiusKm }.map { airport in
            let marker = Marker(.airport, airport.code, airport.coordinate.location)
            marker.isFarWest = Geo.distanceKm(here, airport.coordinate) * sin(Geo.bearing(from: here, to: airport.coordinate).radians) < -c.radarRadiusKm * 0.6
            return marker
        }
        if c.showsRadarRings {
            // Every other ring, plus the overhead one when there is room for its number.
            let labelled = c.ringDistancesKm.enumerated().filter { $0.offset % 2 == 0 || $0.element == c.overheadRadiusKm }.map(\.element)
            markers += Set(labelled + (c.overheadRadiusKm >= c.radarRadiusKm * 0.1 ? [c.overheadRadiusKm] : [])).map { km in
                // The overhead ring is labelled to the east; aircraft names need the space above.
                Marker(.ringLabel, "\(Int(km))", Geo.destination(from: here, bearing: km == c.overheadRadiusKm ? 90 : 0, distanceKm: km - (km >= c.radarRadiusKm ? c.radarRadiusKm * 0.036 : 0)).location)
            }
        }
        return markers
    }

    static func renderer(for overlay: MKOverlay, configuration c: AppConfiguration) -> MKOverlayRenderer {
        switch overlay {
        case let tint as MKPolygon:
            let r = MKPolygonRenderer(polygon: tint)
            r.fillColor = UIColor(hex: c.palette.mapLand, alpha: CGFloat(c.mapTintStrength))
            return r
        case let ring as MKCircle:
            let isOverhead = abs(ring.radius - c.overheadRadiusKm * 1000) < 1
            let r = MKCircleRenderer(circle: ring)
            r.strokeColor = UIColor(hex: isOverhead ? c.palette.primary : c.palette.secondary, alpha: isOverhead ? 0.75 : 0.5)
            r.fillColor = nil
            r.lineWidth = 1
            r.lineDashPattern = isOverhead ? [4, 3] : [2, 4]
            return r
        case let trail as MKPolyline:
            let r = MKGradientPolylineRenderer(polyline: trail)
            let yellow = UIColor(hex: c.palette.primary)
            r.setColors([yellow.withAlphaComponent(0), yellow.withAlphaComponent(0.9)], locations: [0, 1])
            r.lineWidth = 2
            return r
        default:
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}

final class MarkerView: MKAnnotationView {
    static let identifier = "marker"

    func show(_ marker: RadarOverlay.Marker) {
        isEnabled = false
        displayPriority = .required
        zPriority = .min
        subviews.forEach { $0.removeFromSuperview() }
        let ink = UIColor(hex: Theme.palette.registration)
        switch marker.kind {
        case .observer:
            frame = CGRect(x: 0, y: 0, width: 13, height: 13)
            for bar in [CGRect(x: 0, y: 5.5, width: 13, height: 2), CGRect(x: 5.5, y: 0, width: 2, height: 13)] {
                let line = UIView(frame: bar); line.backgroundColor = ink; addSubview(line)
            }
        case .airport:
            frame = CGRect(x: 0, y: 0, width: 5, height: 5)
            let box = UIView(frame: bounds); box.layer.borderColor = ink.cgColor; box.layer.borderWidth = 1; addSubview(box)
            addText(marker.text, ink, right: marker.isFarWest ? 8 + CGFloat(DashboardLayout.width(of: marker.text, size: Theme.sizes.tiny)) + 4 : -3)
        case .ringLabel:
            frame = CGRect(x: 0, y: 0, width: 1, height: 1)
            addText(marker.text, UIColor(hex: Theme.palette.secondary), right: nil)
        }
    }

    private func addText(_ text: String, _ colour: UIColor, right: CGFloat?) {
        let label = UILabel()
        label.text = text; label.textColor = colour; label.textAlignment = .center
        label.font = Theme.uiFont(Theme.sizes.tiny)
        let width = CGFloat(DashboardLayout.width(of: text, size: Theme.sizes.tiny)) + 4
        label.frame = CGRect(x: right.map { $0 - width } ?? -width / 2, y: right == nil ? -7 : -8, width: width, height: 14)
        if right == nil { label.backgroundColor = UIColor(hex: Theme.palette.mapLand, alpha: 0.8) }
        addSubview(label)
    }
}

extension Coordinate {
    var location: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}
