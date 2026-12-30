import SwiftUI

struct TaskItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var seconds: Double = 0
    var createdAt = Date()
    var doneAt: Date?
    // Optional, so lists saved before these existed still open.
    var planned: Int?
    var due: Date?
    var reminded: Bool?

    var time: TaskTime { TaskTime(planned: planned, due: due) }
}

struct DayLog: Codable, Equatable {
    var focus: Double = 0
    var done = 0
    var dhikr = 0
    var sessions = 0
}

struct Saved: Codable, Equatable {
    var tasks: [TaskItem] = []
    var days: [String: DayLog] = [:]
    var reminderMinutes = 60
    var sound = true
    var pinned = false
    var preset = 25
    // Optional, so files saved before it existed still open.
    var look: String?
    /// Show dhikr counts as 123 instead of ١٢٣.
    var plainDigits: Bool?
    /// True while the floating counter is on.
    var counter: Bool?
    /// The session under way, so the widget can show the same clock. Cleared when the app quits.
    var session: Session?
}

/// A focus session, written so the time can be worked out at any moment without the app.
struct Session: Codable, Equatable {
    var taskID: UUID?
    /// When it would have started had it never been paused.
    var start: Date
    /// Zero means an open stopwatch.
    var length: Double
    var pausedAt: Double?

    func elapsed(at now: Date) -> Double { pausedAt ?? max(0, now.timeIntervalSince(start)) }
    func progress(at now: Date) -> Double {
        length == 0 ? (elapsed(at: now) / 3600).truncatingRemainder(dividingBy: 1) : min(1, elapsed(at: now) / length)
    }
    var end: Date { start.addingTimeInterval(length) }
}

enum Day {
    static let calendar = Calendar(identifier: .gregorian)
    private static let format: DateFormatter = {
        let f = DateFormatter()
        f.calendar = calendar
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static func key(_ d: Date) -> String { format.string(from: d) }
}

extension Saved {
    var theme: Look { look.flatMap(Look.init) ?? .light }
    /// A dhikr count in the digits chosen in settings.
    func number(_ n: Int) -> String { Format.number(n, arabic: plainDigits != true) }
    var open: [TaskItem] { tasks.filter { $0.doneAt == nil } }
    func log(_ d: Date) -> DayLog { days[Day.key(d)] ?? DayLog() }

    mutating func complete(_ id: UUID, at now: Date) {
        guard let i = tasks.firstIndex(where: { $0.id == id }), tasks[i].doneAt == nil else { return }
        tasks[i].doneAt = now
        days[Day.key(now), default: DayLog()].done += 1
    }
    mutating func countDhikr(at now: Date) { days[Day.key(now), default: DayLog()].dhikr += 1 }
    mutating func apply(_ a: WidgetAction) {
        switch a.kind {
        case .complete: if let id = a.task { complete(id, at: a.date) }
        case .dhikr: countDhikr(at: a.date)
        }
    }
}
