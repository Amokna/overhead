import UIKit

/// Sets screen brightness for day and night, and gives back the old value on the way out.
@MainActor
final class BrightnessService {
    private let configuration: AppConfiguration
    private var original: CGFloat?
    private var applied: Bool?

    init(configuration: AppConfiguration) { self.configuration = configuration }

    func isNight(at date: Date) -> Bool {
        guard configuration.dimsAtNight else { return false }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return DaySchedule.isNight(DayTime(hour: parts.hour ?? 12, minute: parts.minute ?? 0), dayStarts: configuration.dayStartsAt, nightStarts: configuration.nightStartsAt)
    }

    /// Cheap to call every second: it only touches the screen when day turns to night or back.
    func apply(isNight: Bool) {
        guard configuration.dimsAtNight, applied != isNight else { return }
        if original == nil { original = UIScreen.main.brightness }
        UIScreen.main.brightness = CGFloat(isNight ? configuration.nightBrightness : configuration.dayBrightness)
        applied = isNight
    }

    func restore() {
        if let original { UIScreen.main.brightness = original }
        original = nil; applied = nil
    }
}
