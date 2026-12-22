import Foundation

struct PlannedReminder: Equatable, Sendable {
    let id: String
    /// No time zone on purpose: iOS then fires at this clock time wherever the phone is.
    let when: DateComponents
    let title: String
    let body: String
}

/// Decides which reminders should exist. One dated notification per practice day, so today's can be
/// dropped once the lesson is done. iOS allows 64 pending; reopening the app tops these up.
enum ReminderPlanner {
    static let horizon = 30
    static let prefix = "kalingo.daily."

    static func plan(_ settings: ReminderSettings, birdName: String, doneToday: Bool, at now: Moment) -> [PlannedReminder] {
        guard settings.enabled else { return [] }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = now.zone
        let clock = calendar.dateComponents([.hour, .minute], from: now.date)
        let passed = (clock.hour!, clock.minute!) >= (settings.hour, settings.minute)
        return (0..<horizon).compactMap { offset in
            let day = now.day + offset
            guard settings.days.contains(day.weekday), !(offset == 0 && (doneToday || passed)) else { return nil }
            var when = day.components
            when.hour = settings.hour
            when.minute = settings.minute
            let lines = messages(hour: settings.hour)
            return PlannedReminder(id: prefix + day.description, when: when,
                                   title: birdName.isEmpty ? "Kalingo" : birdName,
                                   body: lines[((day.number % lines.count) + lines.count) % lines.count])
        }
    }

    static func messages(hour: Int) -> [String] {
        ["I've got a new phrase for us today!",
         "Ready to learn a little Igbo together?",
         "Your next phrase is waiting.",
         "One little phrase and we're done for today.",
         "Guess what we're learning today?"]
            + (hour >= 19 ? ["Let's practice before bed!"] : [])
    }
}
