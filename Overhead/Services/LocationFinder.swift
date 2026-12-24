import Combine
import CoreLocation
import Foundation

/// Finds the observer's position once, from the phone or from a typed place name.
@MainActor
final class LocationFinder: NSObject, ObservableObject {
    enum State: Equatable { case idle, working, failed(String), found(String) }
    @Published private(set) var state = State.idle

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var completion: ((Coordinate, Double?) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func usePhone(_ done: @escaping (Coordinate, Double?) -> Void) {
        completion = done
        state = .working
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: state = .failed("ALLOW LOCATION IN SETTINGS > PRIVACY, OR TYPE IT")
        default: manager.requestLocation()
        }
    }

    func search(_ text: String, _ done: @escaping (Coordinate, Double?) -> Void) {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { state = .failed("TYPE A PLACE FIRST"); return }
        if let typed = ObserverLocation.coordinates(in: query) {
            state = .found("LOCATION SAVED")
            done(typed, nil)
            return
        }
        state = .working
        geocoder.cancelGeocode()
        geocoder.geocodeAddressString(query) { [weak self] places, _ in
            let place = places?.first, position = place?.location?.coordinate
            let name = [place?.locality ?? place?.name, place?.administrativeArea].compactMap { $0 }.joined(separator: ", ").uppercased()
            Task { @MainActor in
                guard let position else { self?.state = .failed("PLACE NOT FOUND. TRY ADDING THE CITY"); return }
                self?.state = .found("SAVED: " + name)
                done(Coordinate(latitude: position.latitude, longitude: position.longitude), nil)
            }
        }
    }

    private func finish(_ position: Coordinate, elevation: Double?) {
        guard let completion else { return }
        self.completion = nil
        state = .found("LOCATION SAVED")
        completion(position, elevation)
    }
}

extension LocationFinder: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard completion != nil, state == .working else { return }
            switch status {
            case .authorizedWhenInUse, .authorizedAlways: self.manager.requestLocation()
            case .denied, .restricted: state = .failed("ALLOW LOCATION IN SETTINGS > PRIVACY, OR TYPE IT")
            default: break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let position = Coordinate(latitude: last.coordinate.latitude, longitude: last.coordinate.longitude)
        let elevation = last.verticalAccuracy > 0 ? last.altitude : nil
        Task { @MainActor in finish(position, elevation: elevation) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in if state == .working { state = .failed("COULDN'T FIND THE PHONE. TYPE THE PLACE") } }
    }
}
