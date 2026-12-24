import MapKit
import SwiftUI

/// The map with its scale bar and the "last data" warning.
struct RadarPanel: View {
    @ObservedObject var model: RadarViewModel
    @ObservedObject private var dataAge: Store<String?>
    @Environment(\.uiScale) private var k

    init(model: RadarViewModel) { self.model = model; dataAge = model.dataAge }

    var body: some View {
        GeometryReader { box in
            // Apple's logo and legal notice sit along the bottom of the map: nothing may cover them.
            ZStack(alignment: .topLeading) {
                RadarMapView(planes: model.radar, observer: model.observer, airports: model.metadata.nearbyAirports, configuration: model.configuration, tapped: model.show, pinched: model.zoom)
                scaleBar(pointsPerKm: FixedMapView.pointsPerKm(in: box.size, radiusKm: model.configuration.radarRadiusKm))
                    .padding(6)
                zoomButtons.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                if let age = dataAge.value {
                    Line("LAST DATA \(age) AGO", Theme.sizes.small, Theme.palette.warningText, height: 24)
                        .frame(maxWidth: .infinity)
                        .background(Color(hex: Theme.palette.warning))
                }
            }
        }
        .clipped()
    }

    /// In the corner, outside the rings and clear of Apple's logo.
    private var zoomButtons: some View {
        VStack(spacing: 0) {
            zoomButton("+", "Zoom in", closer: true)
            zoomButton("-", "Zoom out", closer: false)
        }
        .padding(2 * k)
    }

    private func zoomButton(_ sign: String, _ name: String, closer: Bool) -> some View {
        let isUsable = model.settings.zoomed(in: closer) != nil
        return Button { model.zoom(in: closer) } label: {
            Line(sign, Theme.sizes.medium, Theme.palette.primary, height: 32)
                .frame(width: 32 * k)
                .background(Color(hex: Theme.palette.secondaryBackground).opacity(0.85))
                .opacity(isUsable ? 1 : 0.35)
                .padding(2 * k)
                .padding(.leading, 8 * k) // easier to hit than it looks
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isUsable)
        .accessibilityLabel(name)
    }

    /// One ring's width: 5 km on a 25 km radar.
    private var scaleKm: CGFloat { CGFloat(max(1, (model.configuration.radarRadiusKm / 5).rounded())) }

    private func scaleBar(pointsPerKm: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Line("\(Int(scaleKm)) KM", Theme.sizes.tiny, Theme.palette.registration, height: 13)
            Color(hex: Theme.palette.registration).frame(width: pointsPerKm * scaleKm, height: 1)
        }
    }
}

/// A map that never moves: north up, fixed on the observer, sized to fit the outer ring.
final class FixedMapView: MKMapView {
    var observer = CLLocationCoordinate2D() { didSet { needsRegion = true; setNeedsLayout() } }
    var radiusKm = 25.0 { didSet { if radiusKm != oldValue { needsRegion = true; setNeedsLayout() } } }
    private var needsRegion = true
    private var fittedSize = CGSize.zero

    static func pointsPerKm(in size: CGSize, radiusKm: Double) -> CGFloat {
        max(0.1, (min(size.width, size.height) - 12) / CGFloat(radiusKm * 2))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 20, bounds.height > 20, needsRegion || bounds.size != fittedSize else { return }
        needsRegion = false
        fittedSize = bounds.size
        let metresPerPoint = 1000 / Double(Self.pointsPerKm(in: bounds.size, radiusKm: radiusKm))
        setRegion(MKCoordinateRegion(center: observer, latitudinalMeters: Double(bounds.height) * metresPerPoint, longitudinalMeters: Double(bounds.width) * metresPerPoint), animated: false)
    }
}

struct RadarMapView: UIViewRepresentable {
    @ObservedObject var planes: Store<[RadarPlane]>
    let observer: ObserverLocation
    let airports: [Airport]
    let configuration: AppConfiguration
    let tapped: (String) -> Void
    let pinched: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(configuration: configuration, tapped: tapped, pinched: pinched) }

    func makeUIView(context: Context) -> FixedMapView {
        let map = FixedMapView()
        map.delegate = context.coordinator
        map.overrideUserInterfaceStyle = Colours.isLight(configuration.palette.background) ? .light : .dark
        map.mapType = .mutedStandard
        map.pointOfInterestFilter = .excludingAll
        map.showsBuildings = false
        map.showsTraffic = false
        map.showsCompass = false
        map.showsScale = false
        map.showsUserLocation = false
        // You stay in the middle: the map can be tapped and zoomed in steps, but not moved.
        map.isScrollEnabled = false
        map.isZoomEnabled = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:))))
        map.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch(_:))))
        map.register(AircraftAnnotationView.self, forAnnotationViewWithReuseIdentifier: AircraftAnnotationView.identifier)
        map.register(MarkerView.self, forAnnotationViewWithReuseIdentifier: MarkerView.identifier)
        return map
    }

    func updateUIView(_ map: FixedMapView, context: Context) {
        Theme.mapScale = context.environment.uiScale
        context.coordinator.place(observer, airports: airports, configuration: configuration, on: map)
        context.coordinator.update(planes.value, on: map)
    }

    static func dismantleUIView(_ map: FixedMapView, coordinator: Coordinator) {
        map.delegate = nil
        map.removeAnnotations(map.annotations)
        map.removeOverlays(map.overlays)
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        private var configuration: AppConfiguration
        private var drawn: [Double] = []
        private let tapped: (String) -> Void
        private let pinched: (Bool) -> Void
        private var observer: ObserverLocation?
        private var shown: [String: AircraftAnnotation] = [:]
        private var trail: MKPolyline?
        private var trailPoints: [Coordinate] = []

        init(configuration: AppConfiguration, tapped: @escaping (String) -> Void, pinched: @escaping (Bool) -> Void) {
            self.configuration = configuration; self.tapped = tapped; self.pinched = pinched
        }

        /// Every clear spread or squeeze of the fingers is one step.
        @objc func pinch(_ gesture: UIPinchGestureRecognizer) {
            guard gesture.state == .changed, gesture.scale > 1.4 || gesture.scale < 0.7 else { return }
            pinched(gesture.scale > 1)
            gesture.scale = 1
        }

        /// Picks the nearest aircraft within a fingertip of the tap.
        @objc func tap(_ gesture: UITapGestureRecognizer) {
            guard let map = gesture.view as? MKMapView else { return }
            let finger = gesture.location(in: map)
            let near = shown.values.map { plane -> (String, CGFloat) in
                let point = map.convert(plane.coordinate, toPointTo: map)
                return (plane.hex, hypot(point.x - finger.x, point.y - finger.y))
            }.filter { $0.1 < 30 }
            if let hit = near.min(by: { $0.1 < $1.1 }) { tapped(hit.0) }
        }

        /// Draws the still parts once, and again only if the location, ranges or rings change.
        func place(_ next: ObserverLocation, airports: [Airport], configuration c: AppConfiguration, on map: FixedMapView) {
            let look = [c.radarRadiusKm, c.overheadRadiusKm, c.showsRadarRings ? 1 : 0, Double(Theme.mapScale)]
            guard next != observer || look != drawn else { return }
            configuration = c
            drawn = look
            map.radiusKm = c.radarRadiusKm
            observer = next
            map.removeAnnotations(map.annotations)
            map.removeOverlays(map.overlays)
            shown = [:]; trail = nil; trailPoints = []
            let centre = CLLocationCoordinate2D(latitude: next.latitude, longitude: next.longitude)
            map.observer = centre
            let (tint, rings) = RadarOverlay.overlays(around: centre, configuration: configuration)
            if let tint { map.addOverlay(tint, level: .aboveRoads) }
            map.addOverlays(rings, level: .aboveLabels)
            map.addAnnotations(RadarOverlay.markers(around: centre, airports: airports, configuration: configuration))
        }

        /// Moves existing aircraft, and adds or removes only what changed.
        func update(_ planes: [RadarPlane], on map: FixedMapView) {
            let current = Set(planes.map(\.hex))
            let gone = shown.filter { !current.contains($0.key) }
            if !gone.isEmpty {
                map.removeAnnotations(Array(gone.values))
                gone.keys.forEach { shown[$0] = nil }
            }
            for plane in planes {
                if let annotation = shown[plane.hex] {
                    annotation.plane = plane
                    annotation.coordinate = plane.coordinate.location
                    if let view = map.view(for: annotation) as? AircraftAnnotationView { view.show(plane, labelOnLeft: isFarEast(plane)) }
                } else {
                    let annotation = AircraftAnnotation(plane)
                    shown[plane.hex] = annotation
                    map.addAnnotation(annotation)
                }
            }
            drawTrail(planes.first { $0.isSelected }?.trail ?? [], on: map)
        }

        private func drawTrail(_ points: [Coordinate], on map: MKMapView) {
            guard points != trailPoints else { return }
            trailPoints = points
            if let trail { map.removeOverlay(trail) }
            trail = nil
            guard points.count > 1 else { return }
            var locations = points.map(\.location)
            let line = MKPolyline(coordinates: &locations, count: locations.count)
            trail = line
            map.addOverlay(line, level: .aboveLabels)
        }

        /// Names go on the left near the right edge, so they are never cut off.
        private func isFarEast(_ plane: RadarPlane) -> Bool {
            guard let observer else { return false }
            let here = Coordinate(latitude: observer.latitude, longitude: observer.longitude)
            let east = Geo.distanceKm(here, plane.coordinate) * sin(Geo.bearing(from: here, to: plane.coordinate).radians)
            return east > configuration.radarRadiusKm * 0.35
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let aircraft = annotation as? AircraftAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: AircraftAnnotationView.identifier, for: aircraft)
                (view as? AircraftAnnotationView)?.show(aircraft.plane, labelOnLeft: isFarEast(aircraft.plane))
                return view
            }
            if let marker = annotation as? RadarOverlay.Marker {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: MarkerView.identifier, for: marker)
                (view as? MarkerView)?.show(marker)
                return view
            }
            return nil
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            RadarOverlay.renderer(for: overlay, configuration: configuration)
        }
    }
}
