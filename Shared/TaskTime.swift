import SwiftUI

/// When to do a task and how long to give it. Either part can be left out.
struct TaskTime: Equatable {
    var planned: Int?
    var due: Date?
    var isEmpty: Bool { planned == nil && due == nil }

    /// The next time the clock shows this hour and minute: later today, or tomorrow if it has passed.
    static func next(_ time: Date, now: Date = Date()) -> Date {
        let c = Day.calendar.dateComponents([.hour, .minute], from: time)
        return Day.calendar.nextDate(after: now, matching: DateComponents(hour: c.hour, minute: c.minute, second: 0),
                                       matchingPolicy: .nextTime) ?? time
    }

    static func label(_ due: Date, now: Date = Date()) -> String {
        let clock = due.formatted(date: .omitted, time: .shortened)
        let cal = Day.calendar
        if due <= now { return "Late, \(clock)" }
        if cal.isDate(due, inSameDayAs: now) { return clock }
        if let t = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(due, inSameDayAs: t) { return "Tomorrow, \(clock)" }
        return due.formatted(.dateTime.day().month(.abbreviated)) + ", \(clock)"
    }
}
