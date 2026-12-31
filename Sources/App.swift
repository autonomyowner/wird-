import SwiftUI
import Combine
import Carbon.HIToolbox

/// Actions the views need from the app itself.
@MainActor
final class UIState: ObservableObject {
    @Published var focusRequest = 0
    @Published var settingsOpen = false
    /// True while a new task is being written, which is when the tawakkul card shows.
    @Published var composing = false
    @Published var historyOpen = false
    /// How much taller the window is while the history is open.
    @Published var extraHeight: CGFloat = 0
    var toggleHistory: () -> Void = {}
    var toggleCounter: () -> Void = {}
    var hide: () -> Void = {}
    var stopTyping: () -> Void = {}
    var showDhikr: () -> Void = {}
    var setLook: (Look) -> Void = { _ in }
    var setReminder: (Int) -> Void = { _ in }
    var complete: (UUID) -> Void = { _ in }
    var setTime: (UUID, TaskTime) -> Void = { _, _ in }
}

/// Buttons react to the first click even when another app is in front. Normally macOS spends that click
/// on waking the window, which feels like the button is broken.
final class MiniHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class MiniWindow: NSPanel {
    var onCancel: () -> Void = {}
    /// Told where each press lands, measured from the top left.
    var onPress: (CGPoint) -> Void = { _ in }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel() }

    // The task list is a system scroll view that ignores MiniHost's setting, so a click that arrives
    // while another app is in front is treated as if this window were already active.
    private var clicking = false
    override var isKeyWindow: Bool { clicking || super.isKeyWindow }
    override func sendEvent(_ event: NSEvent) {
        clicking = event.type == .leftMouseDown
        if clicking, let h = contentView?.bounds.height { onPress(CGPoint(x: event.locationInWindow.x, y: h - event.locationInWindow.y)) }
        super.sendEvent(event)
        clicking = false
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store()
    let ui = UIState()
    let swipe = SwipeController()
    lazy var timer = FocusTimer(store: store)
    lazy var dhikr = DhikrModel(store: store)
    lazy var popup = PopupController(model: dhikr, store: store)

    lazy var counter = CounterController(store: store)

    private(set) var window: MiniWindow!
    private var status: NSStatusItem!
    private var subs = Set<AnyCancellable>()
    private var nextDhikr = Date()
    private var hotKey: EventHotKeyRef?

    func applicationDidFinishLaunching(_ note: Notification) {
        wire()
        buildWindow()
        buildStatusItem()
        buildMenu()
        registerHotKey()

        let chores = Timer(timeInterval: 5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.chores() } }
        RunLoop.main.add(chores, forMode: .common)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.timer.pause() }
        }
        takeWidgetActions()
        WidgetBridge.listen { [weak self] in self?.takeWidgetActions() }
        show()
        counter.refresh()
        #if SELFTEST
        SelfTest.run(self)
        #endif
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { show(); return false }
    func applicationWillTerminate(_ note: Notification) { timer.finish(); store.save() }

    /// Links from the widgets: wird://open, wird://new and wird://start?task=<id>.
    func application(_ app: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "wird" {
            switch url.host {
            case "new": newTask()
            case "start":
                show()
                let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "task" }?.value
                if let task = store.task(id.flatMap(UUID.init)), task.doneAt == nil {
                    withAnimation(Theme.spring) { timer.start(task: task.id) }
                }
            default: show()
            }
        }
    }

    /// Carries out what was tapped on a widget, including while the app was closed.
    func takeWidgetActions() {
        for (file, action) in WidgetBridge.pending() {
            if action.kind == .complete, let id = action.task { timer.release(id) }
            withAnimation(Theme.spring) { store.update { $0.apply(action) } }
            try? FileManager.default.removeItem(at: file)
        }
    }

    // MARK: Wiring

    private func wire() {
        swipe.onDelete = { [unowned self] id in
            timer.release(id)
            withAnimation(Theme.spring) { store.delete(id) }
        }
        let complete: (UUID) -> Void = { [unowned self] id in
            timer.release(id)
            withAnimation(Theme.spring) { store.toggle(id) }
        }
        swipe.onComplete = complete
        swipe.isLive = { [unowned self] id in store.task(id) != nil }
        ui.complete = complete
        ui.setTime = { [unowned self] id, time in store.setTime(id, time); timer.replan(id) }
        popup.onTask = { [unowned self] action, id in
            guard let task = store.task(id) else { return }
            switch action {
            case .start: withAnimation(Theme.spring) { timer.start(task: id) }
            case .later: store.setTime(id, TaskTime(planned: task.planned, due: Date().addingTimeInterval(600)))
            case .done: if task.doneAt == nil { complete(id) }
            }
        }
        ui.stopTyping = { [unowned self] in window.makeFirstResponder(nil) }
        ui.hide = { [unowned self] in hide() }
        popup.look = { [unowned self] in store.look }
        ui.setLook = { [unowned self] look in
            // Cross-fade, so the whole window changes softly instead of flashing.
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.35
            window.contentView?.layer?.add(fade, forKey: "look")
            store.update { $0.look = look.rawValue }
            window.appearance = look.appearance
            popup.window?.appearance = look.appearance
            counter.window?.appearance = look.appearance
        }
        ui.toggleHistory = { [unowned self] in toggleHistory() }
        ui.toggleCounter = { [unowned self] in
            store.update { $0.counter = $0.counter != true }
            counter.refresh()
        }
        ui.showDhikr = { [unowned self] in popup.show() }
        ui.setReminder = { [unowned self] m in store.update { $0.reminderMinutes = m }; scheduleDhikr() }
        timer.onComplete = { [unowned self] minutes in
            if store.saved.sound { NSSound(named: "Glass")?.play() }
            popup.show(title: "\(minutes) minutes done. Take a breath.")
            scheduleDhikr()
        }
        scheduleDhikr()

        NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
            // Local monitors always run on the main thread.
            nonisolated(unsafe) let event = e
            let keep = MainActor.assumeIsolated { self?.route(event) ?? true }
            return keep ? e : nil
        }
        timer.objectWillChange.merge(with: store.objectWillChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.refreshChrome() }
            .store(in: &subs)
    }

    /// Returns false when a swipe used the event up.
    private func route(_ e: NSEvent) -> Bool {
        if e.window === window { return swipe.scroll(e) != nil }
        if let w = popup.window, e.window === w {
            if e.scrollingDeltaX > 12, popup.state.shown { popup.dismiss() }
            return false
        }
        return true
    }

    private func scheduleDhikr() { nextDhikr = Date().addingTimeInterval(Double(store.saved.reminderMinutes) * 60) }

    func chores(now: Date = Date()) {
        store.refreshDay()
        store.refreshCounter(now: now)
        takeWidgetActions()
        if timer.phase == .running { store.save() }
        // One card at a time: anything else that's due waits for the next round.
        guard !popup.state.shown else { return }
        if let task = store.dueTask(now: now) {
            store.markReminded(task.id)
            if store.saved.sound { NSSound(named: "Ping")?.play() }
            popup.show(task: task)
        } else if store.saved.reminderMinutes > 0, now >= nextDhikr {
            popup.show()
            scheduleDhikr()
        }
    }

    // MARK: Window

    private func buildWindow() {
        window = MiniWindow(contentRect: NSRect(origin: .zero, size: RootView.size), styleMask: [.borderless],
                            backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isFloatingPanel = false
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.title = "Wird"
        window.appearance = store.look.appearance
        // Empty space in the list can't take a tap itself, so watch for it here to put the tawakkul card away.
        window.onPress = { [weak self] p in
            guard let self, ui.composing, !ui.settingsOpen, swipe.listFrame.contains(p), swipe.row(at: p) == nil else { return }
            ui.stopTyping()
        }
        window.onCancel = { [weak self] in
            guard let self else { return }
            if ui.settingsOpen { withAnimation(Theme.spring) { self.ui.settingsOpen = false } } else { hide() }
        }
        let host = MiniHost(rootView: RootView()
            .environmentObject(store).environmentObject(timer).environmentObject(dhikr)
            .environmentObject(swipe).environmentObject(ui))
        host.sizingOptions = [] // toggleHistory sets the window's height
        window.contentView = host
        window.center()
        #if SELFTEST // out of sight, and out of reach of the real mouse
        window.setFrameOrigin(NSPoint(x: -4000, y: 100))
        #else
        window.setFrameAutosaveName("WirdMain")
        // The saved frame is taller if the app quit with the history open.
        setHeight(RootView.size.height)
        #endif
    }

    /// Resizes from the bottom, so the top stays where it is.
    private func setHeight(_ h: CGFloat) {
        let f = window.frame
        if f.height != h { window.setFrame(NSRect(x: f.minX, y: f.maxY - h, width: f.width, height: h), display: true) }
    }

    /// How far the window moved up to fit the history on screen, and where that left it.
    private var lift: (by: CGFloat, y: CGFloat)?

    private var historyMoving = false

    private func toggleHistory() {
        guard !historyMoving else { return }
        historyMoving = true
        let motion = Animation.smooth(duration: 0.32)
        var slide: CGFloat = 0
        if ui.historyOpen {
            withAnimation(motion) { ui.historyOpen = false; ui.extraHeight = 0 }
            // Go back down, unless the window has been dragged somewhere else since.
            if let lift, abs(window.frame.minY - lift.y) < 1 { slide = -lift.by }
            lift = nil
        } else {
            let area = (window.screen ?? NSScreen.main)?.visibleFrame
            // On a short screen the task list gives up the rest of the room.
            let extra = min(HistoryCard.height + 12, max(0, (area?.height ?? .infinity) - RootView.size.height - 8))
            setHeight(RootView.size.height + extra)
            withAnimation(motion) { ui.historyOpen = true; ui.extraHeight = extra }
            if let area, window.frame.minY < area.minY + 4 {
                slide = area.minY + 4 - window.frame.minY
                lift = (slide, area.minY + 4)
            }
        }
        // Resizing while the window still slides would leave it in the wrong place, so wait for both to end.
        let ends = DispatchGroup()
        ends.enter()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { ends.leave() }
        if slide != 0 {
            ends.enter()
            NSAnimationContext.runAnimationGroup({ c in
                c.duration = 0.32
                c.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                window.animator().setFrame(window.frame.offsetBy(dx: 0, dy: slide), display: true)
            }, completionHandler: { ends.leave() })
        }
        ends.notify(queue: .main) { [self] in
            if !ui.historyOpen { setHeight(RootView.size.height) }
            window.invalidateShadow()
            historyMoving = false
        }
    }

    func show(under button: NSView? = nil) {
        if let button, let bar = button.window, let area = bar.screen?.visibleFrame {
            let f = bar.convertToScreen(button.convert(button.bounds, to: nil))
            let x = min(max(f.midX - RootView.size.width / 2, area.minX + 8), area.maxX - RootView.size.width - 8)
            window.setFrameOrigin(NSPoint(x: x, y: max(area.minY + 4, area.maxY - window.frame.height - 6)))
        }
        let end = window.frame, opening = !window.isVisible
        if opening {
            window.alphaValue = 0
            window.setFrameOrigin(NSPoint(x: end.minX, y: end.minY + 12))
        }
        #if !SELFTEST // tests must not take focus from whatever you are doing
        NSApp.activate(ignoringOtherApps: true)
        #endif
        window.makeKeyAndOrderFront(nil)
        // Opening the app is not the same as starting a task, so leave the text box alone.
        if opening { window.makeFirstResponder(nil) }
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.28
            c.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
            window.animator().alphaValue = 1
            window.animator().setFrame(end, display: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [self] in window.invalidateShadow() }
    }

    func hide() {
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = 0.16
            window.animator().alphaValue = 0
        }, completionHandler: { MainActor.assumeIsolated { self.window.orderOut(nil); self.window.alphaValue = 1 } })
    }

    // MARK: Menu bar

    private func buildStatusItem() {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            for (x, y) in [(1.0, 1.0), (8.75, 1.0), (1.0, 8.75), (8.75, 8.75)] {
                NSBezierPath(roundedRect: NSRect(x: x, y: y, width: 6.25, height: 6.25), xRadius: 1.8, yRadius: 1.8).fill()
            }
            return true
        }
        image.isTemplate = true
        status.button?.image = image
        status.button?.imagePosition = .imageLeading
        status.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        status.button?.toolTip = "Wird"
        status.button?.target = self
        status.button?.action = #selector(statusClicked)
        refreshChrome()
    }

    @objc private func statusClicked() {
        if window.isVisible, window.isKeyWindow { hide() } else { show(under: status.button) }
    }

    private func refreshChrome() {
        window?.level = store.saved.pinned ? .floating : .normal
        let title = timer.phase == .idle ? "" : " " + Format.clock(timer.display)
        if status?.button?.title != title { status?.button?.title = title }
    }

    // MARK: Keyboard

    private func buildMenu() {
        let main = NSMenu()
        func menu(_ title: String, _ items: [NSMenuItem]) {
            let holder = NSMenuItem(), m = NSMenu(title: title)
            items.forEach(m.addItem)
            holder.submenu = m
            main.addItem(holder)
        }
        func item(_ t: String, _ a: Selector?, _ k: String, target: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k)
            i.target = target
            return i
        }
        menu("Wird", [item("Hide Window", #selector(hideWindow), "w", target: self),
                      item("Quit Wird", #selector(NSApplication.terminate(_:)), "q")])
        menu("Edit", [item("Undo", Selector(("undo:")), "z"), item("Cut", #selector(NSText.cut(_:)), "x"),
                      item("Copy", #selector(NSText.copy(_:)), "c"), item("Paste", #selector(NSText.paste(_:)), "v"),
                      item("Select All", #selector(NSText.selectAll(_:)), "a")])
        menu("Focus", [item("New Task", #selector(newTask), "n", target: self),
                       item("Start or Pause Timer", #selector(toggleTimer), "\r", target: self)])
        NSApp.mainMenu = main
    }

    @objc private func hideWindow() { hide() }
    @objc private func newTask() { show(); ui.focusRequest += 1 }
    @objc private func toggleTimer() { withAnimation(Theme.spring) { timer.toggle() } }

    /// Control-Option-T opens the app from anywhere, ready for a new task.
    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, ctx in
            let me = Unmanaged<AppDelegate>.fromOpaque(ctx!).takeUnretainedValue()
            MainActor.assumeIsolated { if me.window.isVisible, me.window.isKeyWindow { me.hide() } else { me.newTask() } }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        RegisterEventHotKey(UInt32(kVK_ANSI_T), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x57495244, id: 1),
                            GetApplicationEventTarget(), 0, &hotKey)
    }
}
