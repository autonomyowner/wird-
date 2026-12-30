import SwiftUI

@MainActor
final class FocusTimer: ObservableObject {
    enum Phase { case idle, running, paused }

    @Published private(set) var phase = Phase.idle
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var taskID: UUID?
    var onComplete: ((Int) -> Void)?

    private let store: Store
    private var ticker: Timer?
    private var last = Date()
    private var unlogged: Double = 0
    private var activity: NSObjectProtocol?
    /// Set when the running task has its own planned time, in place of the preset.
    @Published private var planned: Double?

    init(store: Store) { self.store = store }

    /// Length in minutes. Zero means an open stopwatch.
    var preset: Int { store.saved.preset }
    var length: Double { planned ?? Double(preset) * 60 }
    var isOpen: Bool { length == 0 }
    var display: Double { isOpen ? elapsed : (length - elapsed).rounded(.up) }

    /// How full the four tiles are. The open stopwatch fills one tile every 15 minutes.
    var progress: Double {
        if phase == .idle { return 1 }
        return isOpen ? (elapsed / 3600).truncatingRemainder(dividingBy: 1) : min(1, elapsed / length)
    }

    func setPreset(_ m: Int) { guard phase == .idle else { return }; store.update { $0.preset = m } }

    func toggle() { phase == .running ? pause() : start() }

    func start(task id: UUID? = nil) {
        if let id, id != taskID {
            if phase == .running { tick() }
            flush()
            let plan = remaining(id)
            // A planned task gets its own clock. Otherwise switching tasks keeps the current one going.
            if plan != nil || planned != nil { elapsed = 0 }
            planned = plan
            taskID = id
        }
        guard phase != .running else { return share() }
        phase = .running
        last = Date()
        // Keeps macOS from napping the app while a session runs; the Mac can still sleep.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Focus session")
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
        share()
    }

    /// Tells the widget what the clock is doing.
    private func share() {
        store.setSession(phase == .idle ? nil : Session(taskID: taskID, start: Date().addingTimeInterval(-elapsed), length: length,
                                                        pausedAt: phase == .paused ? elapsed : nil))
    }

    /// Seconds left of the task's planned time, or nil if it has none left or no plan.
    private func remaining(_ id: UUID) -> Double? {
        guard let t = store.task(id), let p = t.planned else { return nil }
        let left = Double(p) * 60 - t.seconds
        return left >= 1 ? left : nil
    }

    /// Applies a new planned time to the session that is already under way.
    func replan(_ id: UUID) {
        guard taskID == id, phase != .idle else { return }
        if phase == .running { tick() }
        flush()
        guard taskID == id, let left = remaining(id) else { return }
        planned = elapsed + left
        share()
    }

    func pause() {
        guard phase == .running else { return }
        tick()
        guard phase == .running else { return }
        halt()
        phase = .paused
        share()
    }

    func finish() {
        if phase == .running { tick() }
        guard phase != .idle else { return }
        reset()
    }

    /// Stops crediting a task that was completed or deleted, without stopping the clock.
    func release(_ id: UUID) { if taskID == id { flush(); taskID = nil; share() } }

    func tick(now: Date = Date()) {
        guard phase == .running else { return }
        var step = max(0, now.timeIntervalSince(last))
        last = now
        if !isOpen { step = min(step, length - elapsed) }
        elapsed += step
        unlogged += step
        if unlogged >= 1 { flush() }
        if !isOpen, elapsed >= length {
            let minutes = max(1, Int((length / 60).rounded()))
            reset()
            store.addSession()
            onComplete?(minutes)
        }
    }

    private func flush() {
        guard unlogged > 0 else { return }
        store.addFocus(unlogged, to: taskID)
        unlogged = 0
    }

    private func halt() {
        ticker?.invalidate(); ticker = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        flush()
        store.save()
    }

    private func reset() { halt(); phase = .idle; elapsed = 0; taskID = nil; planned = nil; share() }
}
