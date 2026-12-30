import SwiftUI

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

    static func run(_ app: AppDelegate) {
        Task { @MainActor in
            app.window.ignoresMouseEvents = true // the real pointer must not steer the test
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
            check(DhikrModel.pool(hour: 7).contains { $0.when == .morning } && !DhikrModel.pool(hour: 7).contains { $0.when == .evening }
                  && !DhikrModel.pool(hour: 13).contains { $0.when != .any }, "morning and evening adhkar stay in their time")
            await testDark(app)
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
