import Foundation

enum DaySchedule {
    /// Works whether or not the night crosses midnight.
    static func isNight(_ time: DayTime, dayStarts: DayTime, nightStarts: DayTime) -> Bool {
        let t = time.minutes, day = dayStarts.minutes, night = nightStarts.minutes
        if day == night { return false }
        return day < night ? (t < day || t >= night) : (t >= night && t < day)
    }
}
