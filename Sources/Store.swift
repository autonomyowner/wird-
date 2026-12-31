import SwiftUI
import WidgetKit

@MainActor
final class Store: ObservableObject {
    @Published private(set) var saved = Saved()
    @Published private(set) var today = Date()
    /// Changes at maghrib on Thursday and again at maghrib on Friday.
    @Published private(set) var counterDhikr = Friday.counterDhikr(at: Date())
    @Published private(set) var removed: (task: TaskItem, index: Int)?

    private let file: URL
    private var undoToken = 0
    nonisolated static let calendar = Day.calendar
    static func key(_ d: Date) -> String { Day.key(d) }

    init() {
        let fm = FileManager.default
        let dir = WidgetBridge.folder
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        file = WidgetBridge.dataFile
        guard let data = try? Data(contentsOf: file) else { return }
        do {
            saved = try JSONDecoder().decode(Saved.self, from: data)
            // Nothing is running yet, whatever the file says after a crash.
            saved.session = nil
        } catch {
            // Keep an unreadable file instead of overwriting the user's history.
            try? fm.moveItem(at: file, to: dir.appendingPathComponent("data-unreadable-\(Int(Date().timeIntervalSince1970)).json"))
        }
    }

    func save() {
        write()
        refreshWidgets()
    }

    private func write() {
        do { try JSONEncoder().encode(saved).write(to: file, options: .atomic) }
        catch { NSLog("Wird could not save: \(error)") }
    }

    private var shownInWidgets: Saved?

    /// Asks macOS to redraw the widgets, but only when something they show has changed.
    private func refreshWidgets() {
        var now = saved
        // Time ticks up constantly while a session runs, and the widget counts that by itself.
        if now.session != nil, now.session?.pausedAt == nil {
            for i in now.tasks.indices { now.tasks[i].seconds = 0 }
            for k in now.days.keys { now.days[k]?.focus = 0 }
        }
        guard now != shownInWidgets else { return }
        shownInWidgets = now
        if !WidgetBridge.isTest { WidgetCenter.shared.reloadAllTimelines() }
    }

    func setSession(_ s: Session?) { if saved.session != s { update { $0.session = s } } }

    func update(_ change: (inout Saved) -> Void) { change(&saved); save() }

    var look: Look { saved.theme }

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
                s.complete(id, at: Date())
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
    private var dhikrToken = 0
    /// Saves every count at once, but redraws the widgets only after a pause. macOS limits how often
    /// widgets may redraw, and counting fast would use that up.
    func addDhikr() {
        saved.countDhikr(at: Date())
        write()
        dhikrToken += 1
        let token = dhikrToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            if let self, self.dhikrToken == token { self.refreshWidgets() }
        }
    }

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

    func refreshCounter(now: Date = Date()) {
        let d = Friday.counterDhikr(at: now)
        if d != counterDhikr { withAnimation(Theme.spring) { counterDhikr = d } }
    }

    func refreshDay() {
        if !Self.calendar.isDate(today, inSameDayAs: Date()) { withAnimation(Theme.spring) { today = Date() } }
    }
}
