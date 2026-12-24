import MapKit
import UIKit

final class AircraftAnnotation: NSObject, MKAnnotation {
    let hex: String
    @objc dynamic var coordinate: CLLocationCoordinate2D
    var plane: RadarPlane

    init(_ plane: RadarPlane) {
        hex = plane.hex
        coordinate = CLLocationCoordinate2D(latitude: plane.coordinate.latitude, longitude: plane.coordinate.longitude)
        self.plane = plane
    }
}

/// A silhouette that points where the aircraft is going. Yellow with a ring when selected.
final class AircraftAnnotationView: MKAnnotationView {
    static let identifier = "aircraft"
    private let icon = CAShapeLayer()
    private let ring = CAShapeLayer()
    private let label = UILabel()
    private let nose = CAShapeLayer()
    private struct Look: Equatable { var track: Int; var shape: AircraftShape; var isSelected: Bool; var isStale: Bool; var name: String; var labelOnLeft: Bool; var scale: CGFloat; var isChristmas: Bool }
    private var look: Look?

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        isEnabled = false
        displayPriority = .required
        ring.fillColor = nil
        nose.path = UIBezierPath(ovalIn: CGRect(x: -2.4, y: -12, width: 4.8, height: 4.8)).cgPath
        nose.fillColor = UIColor(hex: 0xFF2D2D).cgColor
        layer.addSublayer(ring)
        layer.addSublayer(icon)
        icon.addSublayer(nose)
        label.textColor = UIColor(hex: Theme.palette.primary)
        label.backgroundColor = UIColor(hex: Theme.palette.background)
        label.textAlignment = .center
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override func prepareForReuse() {
        super.prepareForReuse()
        look = nil
    }

    func show(_ plane: RadarPlane, labelOnLeft: Bool) {
        let next = Look(track: Int(plane.track.rounded()), shape: plane.shape, isSelected: plane.isSelected, isStale: plane.isStale, name: plane.name, labelOnLeft: labelOnLeft, scale: Theme.mapScale, isChristmas: Theme.isChristmas)
        guard next != look else { return }
        look = next
        let k = Theme.mapScale, side = 30 * k, middle = center
        bounds = CGRect(x: 0, y: 0, width: side, height: side)
        center = middle
        let colour = UIColor(hex: plane.isSelected ? Theme.palette.primary : Theme.palette.aircraftType)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.path = UIBezierPath(ovalIn: bounds.insetBy(dx: k, dy: k)).cgPath
        ring.strokeColor = UIColor(hex: Theme.palette.primary).cgColor
        ring.lineWidth = k
        icon.position = CGPoint(x: side / 2, y: side / 2)
        icon.lineWidth = 0.8
        icon.path = Silhouette.path(for: plane.shape)
        // Rudolph leads the way.
        nose.isHidden = !(Theme.isChristmas && plane.isSelected)
        // Outline only: this position is old and is not being updated.
        icon.fillColor = plane.isStale ? UIColor.clear.cgColor : colour.cgColor
        icon.strokeColor = plane.isStale ? colour.cgColor : UIColor(hex: Theme.palette.background).cgColor
        icon.setAffineTransform(CGAffineTransform(rotationAngle: CGFloat(plane.track.radians)).scaledBy(x: k, y: k))
        ring.isHidden = !plane.isSelected
        CATransaction.commit()
        label.isHidden = !plane.isSelected
        if plane.isSelected {
            label.text = plane.name
            label.font = Theme.uiFont(Theme.sizes.tiny * Double(k))
            let width = CGFloat(DashboardLayout.width(of: plane.name, size: Theme.sizes.tiny)) * k + 6
            label.frame = CGRect(x: labelOnLeft ? -width - 2 : side + 2, y: 8 * k, width: width, height: 14 * k)
        }
        zPriority = plane.isSelected ? .max : .defaultUnselected
    }
}

/// Aircraft outlines facing north, centred on zero. Only the right half is listed; the left is a mirror.
enum Silhouette {
    static func path(for shape: AircraftShape) -> CGPath { cache[shape] ?? cache[.generic]! }

    private static let cache: [AircraftShape: CGPath] = [
        .airliner: mirrored([(0, -10), (1.3, -8.5), (1.5, -7), (1.5, -2.5), (10, 3), (10, 5), (1.5, 2.5), (1.5, 6.5), (4, 8.5), (4, 10), (0, 9)]),
        .cargo: mirrored([(0, -10), (1.9, -8.7), (2.2, -7), (2.2, -3), (10, 2), (10, 5), (2.2, 3), (2.2, 6), (5, 8.5), (5, 10.5), (0, 9.5)]),
        .regional: mirrored([(0, -9), (1, -8), (1.2, -6.5), (1.2, -1.5), (8, 2), (8, 3.8), (1.2, 2), (1.2, 6.5), (4, 6.5), (4, 8.5), (0, 8.5)]),
        .light: mirrored([(0, -7), (1.3, -5), (1.3, -3.5), (9, -3.5), (9, -0.8), (1.3, 0), (0.8, 5), (3.5, 5), (3.5, 7), (0, 7)]),
        .generic: mirrored([(0, -9), (7, 8), (0, 4)]),
        .helicopter: helicopter
    ]

    private static func mirrored(_ half: [(Double, Double)]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: half.map { CGPoint(x: $0.0, y: $0.1) } + half.reversed().map { CGPoint(x: -$0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }

    private static let helicopter: CGPath = {
        let path = CGMutablePath()
        path.addPath(mirrored([(0, -5), (2.2, -3), (2.2, 1), (0.9, 3), (0.9, 8), (3, 8), (3, 9.5), (0, 9.5)]))
        for angle in [45.0, 135.0] { // rotor blades
            path.addRect(CGRect(x: -10, y: -0.6, width: 20, height: 1.2), transform: CGAffineTransform(translationX: 0, y: -1).rotated(by: CGFloat(angle.radians)))
        }
        return path
    }()
}
