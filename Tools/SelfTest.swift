import SwiftUI
import WidgetKit

/// Compiled only into the test build (-DSELFTEST). Drives the real app and writes screenshots to WIRD_SHOTS.
@MainActor
enum SelfTest {
    static var failures = 0
    static func check(_ ok: Bool, _ what: String) { print(ok ? "PASS" : "FAIL", what); if !ok { failures += 1 } }
    static func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }

    static func shot(_ w: NSWindow?, _ name: String) {
        guard let v = w?.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return check(false, "shot \(name)") }
        v.cacheDisplay(in: v.bounds, to: rep)
        let dir = ProcessInfo.processInfo.environment["WIRD_SHOTS"]!
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
        let cap = Process()
        cap.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        cap.arguments = ["-x", "-o", "-l\(w!.windowNumber)", "\(dir)/\(name)-screen.png"]
        cap.standardError = FileHandle.nullDevice
        try? cap.run()
    }

    static func scroll(_ s: SwipeController, _ steps: [(CGFloat, CGFloat)], end: Bool = true) -> Int {
        var used = 0
        for (i, d) in (steps + (end ? [(0, 0)] : [])).enumerated() {
            let c = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(d.1), wheel2: Int32(d.0), wheel3: 0)!
            c.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            c.setIntegerValueField(.scrollWheelEventScrollPhase, value: i == 0 ? 1 : (end && i == steps.count ? 4 : 2))
            if s.scroll(NSEvent(cgEvent: c)!) == nil { used += 1 }
        }
        return used
    }

    static func testTimes(_ app: AppDelegate, _ first: UUID) async {
        let store = app.store, timer = app.timer
        let old = #"{"tasks":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","title":"old","seconds":5,"createdAt":0}],"days":{},"reminderMinutes":60,"sound":true,"pinned":false,"preset":25}"#
        check((try? JSONDecoder().decode(Saved.self, from: Data(old.utf8)))?.tasks.first?.title == "old", "lists from the first version still open")

        let cal = Store.calendar
        func at(_ d: Int, _ h: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))! }
        check(TaskTime.next(at(1, 15, 30), now: at(30, 9, 0)) == at(30, 15, 30), "a later time means today")
        check(TaskTime.next(at(1, 8, 0), now: at(30, 9, 0)) == at(31, 8, 0), "a time that has passed means tomorrow")

        store.add("Write the hotel proposal", time: TaskTime(planned: 45))
        store.add("موعد مع الزبون", time: TaskTime(planned: 60, due: Date().addingTimeInterval(7200)))
        let arabic = store.visible[0].id, plan = store.visible[1].id
        timer.start(task: plan)
        check(timer.length == 2700, "a planned task sets the timer")
        timer.tick(now: Date().addingTimeInterval(600))
        timer.finish()
        timer.start(task: plan)
        check(abs(timer.length - 2100) < 2, "coming back only runs what is left")
        app.ui.setTime(plan, TaskTime(planned: 60))
        check(abs(timer.length - 3000) < 2, "changing the plan updates the running timer")
        timer.start(task: first)
        check(timer.length == 1500 && timer.elapsed < 1, "a task without a plan goes back to the preset")
        timer.finish()

        store.setTime(first, TaskTime(due: Date().addingTimeInterval(-60)))
        await wait(0.6)
        shot(app.window, "10-times")
        app.popup.dismiss()
        await wait(0.6)
        app.chores()
        await wait(0.9)
        check(app.popup.state.shown && app.popup.state.task?.id == first, "a due task pops up")
        shot(app.popup.window, "11-reminder")
        check(store.dueTask() == nil, "it only reminds once")
        app.popup.onTask(.later, first)
        check(store.dueTask() == nil && store.dueTask(now: Date().addingTimeInterval(601))?.id == first, "in 10 min asks again")
        app.popup.dismiss()
        await wait(0.6)
        app.chores(now: Date().addingTimeInterval(601))
        app.popup.onTask(.start, first)
        check(timer.phase == .running && timer.taskID == first, "Start on the reminder starts the task")
        timer.finish()
        app.popup.onTask(.done, first)
        check(store.task(first)?.doneAt != nil && store.dueTask(now: .distantFuture)?.id == arabic, "finished tasks stop reminding")

        let w = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.appearance = NSAppearance(named: .aqua)
        let host = NSHostingView(rootView: TimeEditor(time: .constant(TaskTime(planned: 45, due: Date().addingTimeInterval(3600)))))
        w.setContentSize(host.fittingSize)
        w.contentView = host
        w.orderFront(nil)
        await wait(0.4)
        shot(w, "12-editor")
        w.close()
        app.popup.dismiss()
    }

    /// Brightness of one spot in the window, from 0 to 1.
    static func brightness(_ w: NSWindow, _ x: CGFloat, _ y: CGFloat) -> CGFloat {
        guard let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return -1 }
        v.cacheDisplay(in: v.bounds, to: rep)
        let s = CGFloat(rep.pixelsWide) / v.bounds.width
        return rep.colorAt(x: Int(x * s), y: Int(y * s))?.usingColorSpace(.sRGB)?.brightnessComponent ?? -1
    }

    static func testDark(_ app: AppDelegate) async {
        let store = app.store, w = app.window!
        check(store.look == .light && brightness(w, 6, 345) > 0.9, "opens in light mode by default")
        app.ui.setLook(.dark)
        await wait(0.6)
        check(brightness(w, 6, 345) < 0.1, "dark mode turns the window dark")
        check(Store().look == .dark, "dark mode is remembered")
        let id = store.visible[0].id
        app.timer.start(task: id)
        app.timer.tick(now: Date().addingTimeInterval(16 * 60))
        app.dhikr.say()
        await wait(0.6)
        shot(w, "20-dark")
        app.timer.finish()
        app.ui.focusRequest += 1
        await wait(0.6)
        shot(w, "21-dark-adding")
        w.makeFirstResponder(nil)
        store.delete(id)
        await wait(0.6)
        shot(w, "22-dark-undo")
        store.undoDelete()
        app.popup.show()
        await wait(0.8)
        shot(app.popup.window, "23-dark-popup")
        app.popup.show(task: store.visible[0])
        await wait(0.8)
        shot(app.popup.window, "24-dark-reminder")
        app.popup.dismiss()
        let e = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        e.isReleasedWhenClosed = false
        e.appearance = Look.dark.appearance
        let host = NSHostingView(rootView: TimeEditor(time: .constant(TaskTime(planned: 45, due: Date().addingTimeInterval(3600)))))
        e.setContentSize(host.fittingSize)
        e.contentView = host
        e.orderFront(nil)
        await wait(0.4)
        shot(e, "25-dark-editor")
        e.close()
        app.ui.setLook(.light)
        await wait(0.6)
        check(brightness(w, 6, 345) > 0.9, "light mode comes back")
    }

    static func widget(_ entry: WirdEntry, _ family: WidgetFamily, dhikr: Bool = false, _ name: String) async {
        let size = family == .systemSmall ? CGSize(width: 164, height: 164) : family == .systemMedium ? CGSize(width: 344, height: 164) : CGSize(width: 344, height: 344)
        let view = Group {
            if dhikr { DhikrWidgetView(entry: entry, family: family) } else { TasksWidgetView(entry: entry, family: family) }
        }
        .padding(16).frame(width: size.width, height: size.height)
        .background(WidgetBackdrop(look: entry.saved.theme))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.isOpaque = false
        w.backgroundColor = .clear
        w.appearance = NSAppearance(named: .aqua)
        w.contentView = NSHostingView(rootView: view)
        w.orderFront(nil)
        await wait(0.25)
        shot(w, name)
        w.close()
    }

    static func testWidgets(_ app: AppDelegate) async {
        let store = app.store, timer = app.timer
        for t in store.visible { store.delete(t.id) }
        for t in ["Post on Instagram", "Gym", "مراجعة موقع الفندق"] { store.add(t) }
        store.add("Call the travel agency", time: TaskTime(planned: 45, due: Date().addingTimeInterval(5400)))
        let id = store.visible[0].id
        check(WidgetBridge.snapshot().open.count == 4, "widget reads the same tasks as the app")
        await widget(WirdEntry(date: Date(), saved: WidgetBridge.snapshot()), .systemSmall, "30-w-small-idle")

        timer.start(task: id)
        timer.tick(now: Date().addingTimeInterval(16 * 60))
        timer.pause(); timer.start()
        let running = WidgetBridge.snapshot()
        check(abs((running.session?.progress(at: Date()) ?? 0) - 16.0 / 45) < 0.01, "widget knows how far the session is")
        check(abs((running.session?.end.timeIntervalSinceNow ?? 0) - 29 * 60) < 2, "widget counts down to the right moment")
        for (f, n) in [(WidgetFamily.systemSmall, "small"), (.systemMedium, "medium"), (.systemLarge, "large")] {
            await widget(WirdEntry(date: Date(), saved: running), f, "31-w-\(n)")
        }
        var dark = running; dark.look = "dark"
        await widget(WirdEntry(date: Date(), saved: dark), .systemMedium, "32-w-medium-dark")
        await widget(WirdEntry(date: Date(), saved: dark), .systemLarge, "32-w-large-dark")
        await widget(WirdEntry(date: Date(), saved: running), .systemSmall, dhikr: true, "33-w-dhikr-small")
        await widget(WirdEntry(date: Date(), saved: dark), .systemMedium, dhikr: true, "33-w-dhikr-medium-dark")

        let before = store.todayLog
        _ = try? await CompleteTask(id).perform()
        _ = try? await CountDhikr().perform()
        check(!WidgetBridge.snapshot().open.contains { $0.id == id }, "a ticked task leaves the widget at once")
        await wait(0.5)
        app.takeWidgetActions()
        check(store.task(id)?.doneAt != nil && store.todayLog.done == before.done + 1, "the app records a task ticked on the widget")
        check(store.todayLog.dhikr == before.dhikr + 1, "the app records dhikr counted on the widget")
        check(WidgetBridge.pending().isEmpty && WidgetBridge.snapshot().log(Date()).dhikr == store.todayLog.dhikr, "nothing is counted twice")
        timer.finish()
        check(WidgetBridge.snapshot().session == nil, "the widget clears when a session ends")
        let link = URL(string: "wird://start?task=\(store.visible[0].id.uuidString)")!
        app.application(NSApp, open: [link])
        check(timer.phase == .running && timer.taskID == store.visible[0].id, "play on the widget starts the task")
        timer.finish()
        let hour = Date(timeIntervalSinceReferenceDate: 820_000_800)
        check(Dhikr.hourly(hour) == Dhikr.hourly(hour.addingTimeInterval(3500)) && Dhikr.hourly(hour) != Dhikr.hourly(hour.addingTimeInterval(3600)), "the dhikr changes once an hour")
    }

    /// Presses and releases the mouse at a point measured from the window's top left, as a person would.
    private static var clicks = 0
    static func click(_ w: NSWindow, _ x: CGFloat, _ y: CGFloat, text: Bool = false) async {
        let p = NSPoint(x: x, y: w.contentView!.bounds.height - y)
        clicks += 1
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                               windowNumber: w.windowNumber, context: nil, eventNumber: clicks, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)!
        }
        // A text box waits inside the press until it sees the release, so queue that first.
        if text { NSApp.postEvent(event(.leftMouseUp), atStart: false) }
        w.sendEvent(event(.leftMouseDown))
        await wait(0.06)
        if !text { w.sendEvent(event(.leftMouseUp)) }
        await wait(0.3)
    }

    /// Clicks every fixed control with the mouse, in both themes.
    /// Like check, but gives a busy Mac up to two seconds to catch up.
    static func expect(_ ok: @autoclosure () -> Bool, _ what: String) async {
        let start = Date()
        while !ok(), Date().timeIntervalSince(start) < 2 { await wait(0.05) }
        let late = Date().timeIntervalSince(start)
        check(ok(), what + (late > 0.1 ? String(format: " (took %.1fs more)", late) : ""))
    }

    static func testClicks(_ app: AppDelegate) async {
        let w = app.window!, store = app.store, timer = app.timer
        for (look, other) in [(Look.light, Look.dark), (.dark, .light)] {
            let name = "[\(look.rawValue)]"
            check(store.look == look, "\(name) theme is on")
            await click(w, 332, 33)
            await expect(app.ui.settingsOpen, "\(name) three dots open settings")
            await wait(0.3)
            shot(w, "40-settings-\(look.rawValue)")
            await click(w, 242, 187)
            await expect(store.saved.reminderMinutes == 120, "\(name) dhikr reminder can be changed")
            await click(w, 182, 187)
            await click(w, 270, 259)
            await expect(store.saved.plainDigits == true && store.saved.number(25000) == "25,000", "\(name) numbers can be 123")
            await click(w, 150, 259)
            await expect(store.saved.plainDigits == false && store.saved.number(25000) == "٢٥٬٠٠٠", "\(name) numbers can be ١٢٣")
            let sound = store.saved.sound
            await click(w, 310, 302)
            await expect(store.saved.sound != sound, "\(name) sound switch works")
            await click(w, 40, 600)
            await expect(!app.ui.settingsOpen, "\(name) clicking outside closes settings")
            await click(w, 292, 33)
            await expect(store.saved.pinned, "\(name) pin works")
            await click(w, 292, 33)
            await click(w, 57, 199)
            await expect(store.saved.preset == 15, "\(name) 15 minutes works")
            await click(w, 97, 199)
            await click(w, 295, 199)
            await expect(timer.phase == .running, "\(name) Start works")
            await click(w, 332, 33)
            await wait(2.5)
            app.chores()
            await wait(0.3)
            await expect(app.ui.settingsOpen, "\(name) settings stay open while the timer runs")
            await click(w, 40, 600)
            await click(w, 292, 124)
            await expect(timer.phase == .paused, "\(name) tapping the tiles pauses")
            await click(w, 70, 199)
            await expect(timer.phase == .idle, "\(name) Finish works")
            let said = store.todayLog.dhikr
            await click(w, 200, 298)
            await expect(store.todayLog.dhikr == said + 1, "\(name) dhikr card counts")
            let top = w.frame.maxY
            await click(w, 60, 665)
            await wait(0.5)
            await expect(app.ui.historyOpen && w.frame.height > RootView.size.height, "\(name) 2027 opens the history")
            shot(w, "41-history-\(look.rawValue)")
            await click(w, 60, 665)
            await wait(0.6)
            await expect(!app.ui.historyOpen && w.frame.height == RootView.size.height && abs(w.frame.maxY - top) < 1, "\(name) 2027 closes it and the window goes back")
            await click(w, 120, 620, text: true)
            await expect(app.ui.composing, "\(name) add box opens the tawakkul card")
            await click(w, 200, 557)
            await expect(store.todayLog.dhikr == said + 2, "\(name) tawakkul card counts")
            await click(w, 180, 470)
            await expect(!app.ui.composing, "\(name) clicking away closes it")
            await click(w, 332, 33)
            await wait(0.3)
            await click(w, 200, 362)
            await expect(app.counter.window?.isVisible == true && !app.ui.settingsOpen, "\(name) settings show the floating counter")
            if let c = app.counter.window {
                check(c.level > .normal && !c.isKeyWindow, "\(name) the counter floats without taking focus")
                let n = store.todayLog.dhikr
                for _ in 0..<5 { await click(c, 60, 28) }
                await click(c, 150, 28)
                await expect(store.todayLog.dhikr == n + 6, "\(name) clicking anywhere on the counter counts")
                shot(c, "42-counter-\(look.rawValue)")
                store.update { $0.days[Day.key(Date())]?.dhikr = 25000; $0.plainDigits = true }
                await wait(0.4)
                shot(c, "43-counter-big-\(look.rawValue)")
                store.update { $0.days[Day.key(Date())]?.dhikr = n + 6; $0.plainDigits = false }
                store.refreshCounter(now: fridayMorning)
                check(store.counterDhikr == salawat, "\(name) the counter shows salawat on Friday")
                await wait(0.5)
                shot(c, "44-counter-friday-\(look.rawValue)")
                store.refreshCounter(now: fridayMorning.addingTimeInterval(86400))
                check(store.counterDhikr == istighfar, "\(name) the counter goes back to istighfar")
                store.refreshCounter()
                check(Store().saved.counter == true && Store().todayLog.dhikr == n + 6, "\(name) the counter and its count are remembered")
                app.ui.toggleCounter()
                await expect(!c.isVisible, "\(name) the counter can be hidden")
            }
            store.add("Click me")
            await wait(0.5)
            await click(w, 321, 415)
            await expect(timer.phase == .running && timer.taskID == store.visible[0].id, "\(name) play on a task works")
            timer.finish()
            await click(w, 42, 415)
            await expect(store.openCount == 0, "\(name) checkbox works")
            store.update { $0.tasks = [] }
            await wait(0.3)
            await click(w, 252, 33)
            await expect(store.look == other, "\(name) theme button switches")
            await wait(0.3)
        }
    }

    private static let fridayMorning = Day.calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 10))!

    static func testFriday() {
        // Expected sunsets, as minutes after midnight on the clock there.
        let sunsets: [(String, Int, Int, Int, Int)] = [("Africa/Algiers", 2026, 12, 31, 17 * 60 + 40), ("Asia/Riyadh", 2027, 6, 21, 18 * 60 + 45),
                                                       ("Europe/London", 2027, 6, 21, 21 * 60 + 21), ("America/New_York", 2026, 12, 31, 16 * 60 + 39)]
        for (id, y, mo, d, expected) in sunsets {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: id)!
            let day = cal.date(from: DateComponents(year: y, month: mo, day: d, hour: 1))!
            let t = cal.dateComponents([.day, .hour, .minute], from: Friday.maghrib(on: day, zone: cal.timeZone))
            check(t.day == d && abs(t.hour! * 60 + t.minute! - expected) <= 3, "maghrib in \(id) is \(t.hour!):\(t.minute!)")
        }
        let zone = TimeZone(identifier: "Africa/Algiers")!
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Bool {
            Friday.contains(cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))!, zone: zone)
        }
        // 31 December 2026 is a Thursday, and day 32 is Friday 1 January.
        check(!at(30, 20) && !at(31, 12) && !at(31, 17, 30) && at(31, 17, 50), "Friday starts at maghrib on Thursday")
        check(at(31, 23, 59) && at(32, 0) && at(32, 13) && at(32, 17, 30) && !at(32, 17, 50) && !at(33, 12), "Friday ends at its own maghrib")
    }

    static func testHistory(_ app: AppDelegate) async {
        let store = app.store, w = app.window!, kept = store.saved.days, cal = Day.calendar
        func day(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
        let now = day(2026, 12, 30) // a Wednesday
        let days = ["2026-12-30": DayLog(dhikr: 25000), "2026-12-29": DayLog(dhikr: 100), "2026-12-01": DayLog(dhikr: 30), "2026-11-30": DayLog(dhikr: 10), "2026-01-02": DayLog(dhikr: 5)]
        let g = HistoryGrid(days: days, today: now, weeks: 17, page: 0, firstWeekday: 1)
        let last = g.columns.last!
        check(g.columns.count == 17 && last[3].isToday && last[3].count == 25000 && last[3].level == 4 && last[2].count == 100, "history puts today in the last week")
        check(last[4].isFuture && !last[2].isFuture, "days to come are left out")
        check(g.hasEarlier && !HistoryGrid(days: days, today: now, weeks: 17, page: 3, firstWeekday: 1).hasEarlier, "history goes back only as far as there is dhikr")
        let older = HistoryGrid(days: days, today: now, weeks: 17, page: 1, firstWeekday: 1)
        check(cal.dateComponents([.day], from: older.columns.last![6].date, to: g.columns[0][0].date).day == 1, "pages follow on without a gap")
        check([0, 5, 10, 30, 100, 25000].map { HistoryGrid.level($0, in: [5, 10, 30, 100, 25000]) } == [0, 1, 2, 3, 4, 4], "more dhikr means a stronger colour")

        store.update { s in
            s.days = [:]
            for i in 0..<150 where i % 9 != 4 {
                s.days[Day.key(cal.date(byAdding: .day, value: -i, to: Date())!)] = DayLog(dhikr: i == 0 ? 25000 : (i * 7919) % 3000 + 20)
            }
        }
        app.ui.toggleHistory()
        await wait(0.8)
        shot(w, "50-history")
        store.update { $0.plainDigits = true }
        app.ui.setLook(.dark)
        await wait(0.6)
        shot(w, "51-history-dark")
        app.ui.setLook(.light)
        app.ui.toggleHistory()
        store.update { $0.days = kept }
        await wait(0.6)
    }

    static func run(_ app: AppDelegate) {
        setvbuf(stdout, nil, _IOLBF, 0)
        Task { @MainActor in
            // Real clicks need the window to themselves, so they run as their own part.
            if ProcessInfo.processInfo.environment["WIRD_PART"] == "clicks" {
                await testClicks(app)
                print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
                fflush(stdout)
                exit(failures == 0 ? 0 : 1)
            }
            app.window.ignoresMouseEvents = true // the real pointer must not steer the test
            app.store.update { $0.sound = false }
            let store = app.store, swipe = app.swipe, timer = app.timer
            await wait(0.7)
            shot(app.window, "1-empty")
            check(!app.ui.composing, "tawakkul stays hidden when the app opens")
            for _ in 0..<5000 where app.dhikr.current != tawakkul { app.dhikr.next() }
            app.ui.focusRequest += 1
            await wait(0.6)
            check(app.dhikr.current != tawakkul, "the main card never repeats the tawakkul card")
            check(app.ui.composing, "tawakkul shows when a task is about to be added")
            let editor = app.window.firstResponder as? NSTextView
            editor?.insertText("Typed task", replacementRange: NSRange(location: NSNotFound, length: 0))
            await wait(0.3)
            shot(app.window, "13-tawakkul")
            editor?.insertNewline(nil)
            await wait(0.6)
            check(store.visible.first?.title == "Typed task" && !app.ui.composing, "Return adds the task and clears the card")
            (app.window.firstResponder as? NSTextView)?.insertText("Next", replacementRange: NSRange(location: NSNotFound, length: 0))
            await wait(0.4)
            check(app.ui.composing, "tawakkul comes back for the next task")
            (app.window.firstResponder as? NSTextView)?.selectAll(nil)
            (app.window.firstResponder as? NSTextView)?.deleteBackward(nil)
            app.window.makeFirstResponder(nil)
            await wait(0.4)
            check(!app.ui.composing, "tawakkul leaves when you stop adding")
            store.update { $0.tasks = [] }
            for t in ["Post on Instagram", "Gym, 45 minutes", "مراجعة موقع الفندق", "Call the travel agency"] { store.add(t) }
            store.add("   ")
            check(store.visible.count == 4, "adds tasks and ignores blank ones")
            await wait(0.6)
            shot(app.window, "2-tasks")
            let l = swipe.listFrame, top = CGPoint(x: l.midX, y: l.minY + 26)
            check(swipe.row(at: top) == store.visible[0].id, "finds the row under the pointer")
            check(swipe.row(at: CGPoint(x: l.midX, y: l.minY - 60)) == nil, "ignores swipes outside the list")

            let first = store.visible[0].id, second = store.visible[1].id
            swipe.locate = { _ in first }
            check(scroll(swipe, [(0, -5), (0, -20)]) == 0 && swipe.offset == 0, "vertical scroll is left alone")
            check(scroll(swipe, [(-4, 0), (-30, 1), (-40, 0)]) == 4, "horizontal swipe is captured")
            await wait(0.6)
            check(swipe.offset(for: first) == SwipeController.openOffset, "short swipe parks open on Delete")
            shot(app.window, "3-swipe-open")
            swipe.close()
            await wait(0.5)

            _ = scroll(swipe, [(-4, 0), (-100, 0), (-100, 0)], end: false)
            await wait(0.4)
            check(swipe.willDelete, "long swipe arms delete")
            shot(app.window, "4-swipe-armed")
            swipe.end()
            await wait(0.6)
            check(store.task(first) == nil && store.visible.count == 3, "long swipe deletes")
            check(swipe.row(at: top) == store.visible[0].id, "next row is found after a delete, pointer still")
            shot(app.window, "5-undo")
            store.undoDelete()
            check(store.visible.first?.id == first, "undo puts it back in place")

            swipe.locate = { _ in second }
            _ = scroll(swipe, [(5, 0), (60, 0), (60, 0)])
            await wait(0.5)
            check(store.task(second)?.doneAt != nil && store.todayLog.done == 1, "right swipe completes")
            check(store.visible.last?.id == second, "finished task moves to the bottom")

            timer.setPreset(25)
            timer.start(task: first)
            timer.tick(now: Date().addingTimeInterval(16 * 60))
            await wait(0.6)
            timer.pause()
            check(timer.phase == .paused && abs(timer.elapsed - 960) < 2, "timer pauses at 16 minutes")
            check(abs((store.task(first)?.seconds ?? 0) - 960) < 2, "time is logged to the task")
            timer.toggle()
            await wait(0.4)
            shot(app.window, "6-running")
            timer.tick(now: Date().addingTimeInterval(3600))
            check(timer.phase == .idle && store.todayLog.sessions == 1, "session completes")
            check(abs(store.todayLog.focus - 1500) < 2, "never logs more than the session length")
            await wait(0.9)
            shot(app.popup.window, "7-popup-session")
            app.popup.show()
            await wait(0.9)
            shot(app.popup.window, "8-popup-dhikr")
            if let w = app.popup.window, let a = NSScreen.main?.visibleFrame { check(w.frame.maxX <= a.maxX + 30 && w.frame.minY > a.minY, "popup is on screen") }
            app.popup.window?.ignoresMouseEvents = true
            let before = store.todayLog.dhikr
            app.dhikr.say()
            check(app.dhikr.count == 1 && store.todayLog.dhikr == before + 1, "dhikr counts")
            app.popup.dismiss()

            await testTimes(app, first)
            store.save()
            let again = Store()
            check(again.saved.tasks == store.saved.tasks && again.saved.days == store.saved.days, "everything survives a restart")
            check(Dhikr.pool(hour: 7).contains { $0.when == .morning } && !Dhikr.pool(hour: 7).contains { $0.when == .evening }
                  && !Dhikr.pool(hour: 13).contains { $0.when != .any }, "morning and evening adhkar stay in their time")
            testFriday()
            await testDark(app)
            await testWidgets(app)
            await testHistory(app)
            for d in adhkar {
                let h = NSHostingView(rootView: DhikrText(dhikr: d, size: 19 * 0.7).frame(width: 240)).fittingSize.height
                check(h <= 62, "fits the card (\(Int(h))pt): \(d.source)")
            }
            let longest = DhikrModel.pool().max { $0.text.count < $1.text.count }!
            for _ in 0..<5000 where app.dhikr.current != longest { app.dhikr.next() }
            await wait(0.8)
            shot(app.window, "9-longest-dhikr")
            print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
            fflush(stdout)
            exit(failures == 0 ? 0 : 1)
        }
    }
}
