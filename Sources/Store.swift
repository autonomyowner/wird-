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

struct Saved: Codable {
    var tasks: [TaskItem] = []
    var days: [String: DayLog] = [:]
    var reminderMinutes = 60
    var sound = true
    var pinned = false
    var preset = 25
    // Optional, so files saved before it existed still open.
    var look: String?
}

@MainActor
final class Store: ObservableObject {
    @Published private(set) var saved = Saved()
    @Published private(set) var today = Date()
    @Published private(set) var removed: (task: TaskItem, index: Int)?

    private let file: URL
    private var undoToken = 0
    nonisolated static let calendar = Calendar(identifier: .gregorian)
    private static let keyFormat: DateFormatter = {
        let f = DateFormatter()
        f.calendar = calendar
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static func key(_ d: Date) -> String { keyFormat.string(from: d) }

    init() {
        let fm = FileManager.default
        let dir = ProcessInfo.processInfo.environment["WIRD_DATA_DIR"].map { URL(fileURLWithPath: $0) }
            ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Wird")
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        file = dir.appendingPathComponent("data.json")
        guard let data = try? Data(contentsOf: file) else { return }
        do {
            saved = try JSONDecoder().decode(Saved.self, from: data)
        } catch {
            // Keep an unreadable file instead of overwriting the user's history.
            try? fm.moveItem(at: file, to: dir.appendingPathComponent("data-unreadable-\(Int(Date().timeIntervalSince1970)).json"))
        }
    }

    func save() {
        do { try JSONEncoder().encode(saved).write(to: file, options: .atomic) }
        catch { NSLog("Wird could not save: \(error)") }
    }

    func update(_ change: (inout Saved) -> Void) { change(&saved); save() }

    var look: Look { saved.look.flatMap(Look.init) ?? .light }

    // MARK: Tasks

    /// Open tasks first, then whatever was finished today. Older finished tasks stay on file but leave the list.
    var visible: [TaskItem] {
        saved.tasks.filter { $0.doneAt == nil }
            + saved.tasks.filter { t in t.doneAt.map { Self.calendar.isDate($0, inSameDayAs: today) } ?? false }
    }
    var openCount: Int { saved.tasks.filter { $0.doneAt == nil }.count }
    func task(_ id: UUID?) -> TaskItem? { saved.tasks.first { $0.id == id } }

    func add(_ title: String, time: TaskTime = TaskTime()) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        update { $0.tasks.insert(TaskItem(title: t, planned: time.planned, due: time.due), at: 0) }
    }

    func setTime(_ id: UUID, _ time: TaskTime) {
        guard let i = saved.tasks.firstIndex(where: { $0.id == id }) else { return }
        update { s in
            if s.tasks[i].due != time.due { s.tasks[i].reminded = nil }
            s.tasks[i].planned = time.planned
            s.tasks[i].due = time.due
        }
    }

    /// The earliest open task whose reminder is due and hasn't been shown.
    func dueTask(now: Date = Date()) -> TaskItem? {
        saved.tasks.filter { t in t.doneAt == nil && t.reminded != true && (t.due.map { $0 <= now } ?? false) }
            .min { $0.due! < $1.due! }
    }
    func markReminded(_ id: UUID) {
        guard let i = saved.tasks.firstIndex(where: { $0.id == id }) else { return }
        update { $0.tasks[i].reminded = true }
    }

    func toggle(_ id: UUID) {
        guard let i = saved.tasks.firstIndex(where: { $0.id == id }) else { return }
        update { s in
            if let when = s.tasks[i].doneAt {
                s.tasks[i].doneAt = nil
                let k = Self.key(when)
                let count = s.days[k]?.done ?? 0
                s.days[k]?.done = max(0, count - 1)
            } else {
                s.tasks[i].doneAt = Date()
                s.days[Self.key(Date()), default: DayLog()].done += 1
            }
        }
    }

    func delete(_ id: UUID) {
        guard let i = saved.tasks.firstIndex(where: { $0.id == id }) else { return }
        removed = (saved.tasks[i], i)
        update { $0.tasks.remove(at: i) }
        undoToken += 1
        let token = undoToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, self.undoToken == token else { return }
            withAnimation(Theme.spring) { self.removed = nil }
        }
    }

    func undoDelete() {
        guard let r = removed else { return }
        update { $0.tasks.insert(r.task, at: min(r.index, $0.tasks.count)) }
        removed = nil
    }

    // MARK: Progress

    func addFocus(_ seconds: Double, to id: UUID?) {
        saved.days[Self.key(Date()), default: DayLog()].focus += seconds
        if let i = saved.tasks.firstIndex(where: { $0.id == id }) { saved.tasks[i].seconds += seconds }
    }
    func addSession() { update { $0.days[Self.key(Date()), default: DayLog()].sessions += 1 } }
    func addDhikr() { update { $0.days[Self.key(Date()), default: DayLog()].dhikr += 1 } }

    var todayLog: DayLog { saved.days[Self.key(today)] ?? DayLog() }
    var year: Int { max(2027, Self.calendar.component(.year, from: today)) }

    /// Days until the tracked year starts, or nil once it is under way.
    var daysUntilYear: Int? {
        let start = Self.calendar.date(from: DateComponents(year: year, month: 1, day: 1))!
        let n = Self.calendar.dateComponents([.day], from: Self.calendar.startOfDay(for: today), to: start).day ?? 0
        return n > 0 ? n : nil
    }
    var months: [Double] {
        (1...12).map { m in
            let prefix = String(format: "%04d-%02d-", year, m)
            return saved.days.filter { $0.key.hasPrefix(prefix) }.reduce(0) { $0 + $1.value.focus }
        }
    }
    var yearDone: Int { saved.days.filter { $0.key.hasPrefix("\(year)-") }.reduce(0) { $0 + $1.value.done } }

    func refreshDay() {
        if !Self.calendar.isDate(today, inSameDayAs: Date()) { withAnimation(Theme.spring) { today = Date() } }
    }
}
