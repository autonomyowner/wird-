import SwiftUI

/// Dibaw's four tiles, used as the clock: each quarter of a session fills one tile.
struct Tiles: View {
    var progress: Double
    var size: CGFloat
    private let colors = [Theme.lime, Theme.green, Theme.green, Theme.lime]

    var body: some View {
        let gap = size * 0.13, side = (size - gap) / 2
        VStack(spacing: gap) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<2, id: \.self) { col in tile(row * 2 + col, side) }
                }
            }
        }
        .frame(width: size, height: size)
    }

    private func tile(_ i: Int, _ side: CGFloat) -> some View {
        let fill = min(1, max(0, progress * 4 - Double(i)))
        let shape = RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
        return shape.fill(Theme.emptyTile)
            .overlay(alignment: .bottom) { Rectangle().fill(colors[i]).frame(height: side * fill) }
            .clipShape(shape)
            .frame(width: side, height: side)
    }
}

/// Lets the borderless window be dragged by its header and timer card.
struct DragHandle: NSViewRepresentable {
    final class Handle: NSView {
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ view: Handle, context: Context) {}
}

struct RootView: View {
    static let size = CGSize(width: 364, height: 690)
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 12) {
            Header()
            TimerCard()
            DhikrCard()
            TaskSection()
            YearStrip()
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 14)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Theme.background.onTapGesture { NSApp.keyWindow?.makeFirstResponder(nil) })
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Theme.hairline))
        .foregroundStyle(Theme.ink)
    }
}

// MARK: - Header

struct Header: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Wird").font(.system(size: 19, weight: .bold))
                Text(store.today.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
            Spacer()
            Button { ui.setLook(scheme == .dark ? .light : .dark) } label: {
                icon(scheme == .dark ? "sun.max" : "moon", on: false)
            }
            .buttonStyle(PressStyle())
            .help(scheme == .dark ? "Switch to light mode" : "Switch to dark mode")
            .accessibilityLabel(scheme == .dark ? "Switch to light mode" : "Switch to dark mode")

            Button { store.update { $0.pinned.toggle() } } label: {
                icon(store.saved.pinned ? "pin.fill" : "pin", on: store.saved.pinned)
            }
            .buttonStyle(PressStyle())
            .help(store.saved.pinned ? "Stop keeping on top" : "Keep on top of other windows")
            .accessibilityLabel("Keep on top")

            Menu {
                Picker("Dhikr reminder", selection: Binding(get: { store.saved.reminderMinutes }, set: { ui.setReminder($0) })) {
                    Text("Every 30 minutes").tag(30)
                    Text("Every hour").tag(60)
                    Text("Every 2 hours").tag(120)
                    Text("Off").tag(0)
                }
                Picker("Appearance", selection: Binding(get: { store.look }, set: { ui.setLook($0) })) {
                    ForEach(Look.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Button("Show a dhikr now") { ui.showDhikr() }
                Toggle("Sound when a session ends", isOn: Binding(get: { store.saved.sound }, set: { v in store.update { $0.sound = v } }))
                Divider()
                Button("Hide window") { ui.hide() }
                Button("Quit Wird") { NSApp.terminate(nil) }
            } label: { icon("ellipsis", on: false) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Settings")
        }
        .padding(.leading, 6).padding(.top, 2)
        .background(DragHandle())
    }

    private func icon(_ name: String, on: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(on ? Theme.onLime : Theme.muted)
            .frame(width: 32, height: 32)
            .background(Circle().fill(on ? Theme.lime : Theme.secondary))
            .contentShape(Circle())
    }
}

// MARK: - Timer

struct TimerCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var timer: FocusTimer

    var body: some View {
        VStack(spacing: 16) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Format.clock(timer.display))
                        .font(.system(size: timer.display >= 3600 ? 44 : 56, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: !timer.isOpen))
                        .animation(Theme.snappy, value: Int(timer.display))
                    Text(caption)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.mutedOnMesh)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Button { withAnimation(Theme.spring) { timer.toggle() } } label: {
                    Tiles(progress: timer.progress, size: 76)
                        .opacity(timer.phase == .paused ? 0.55 : 1)
                }
                .buttonStyle(PressStyle(scale: 0.9))
                .help(timer.phase == .running ? "Pause" : "Start")
                .accessibilityLabel(timer.phase == .running ? "Pause" : "Start")
            }
            controls
        }
        .padding(18)
        .background(DragHandle())
        .background(MeshBackground())
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var caption: String {
        if let t = store.task(timer.taskID) { return t.title }
        switch timer.phase {
        case .idle: return timer.preset == 0 ? "Open timer" : "Ready when you are"
        case .running: return "Focusing"
        case .paused: return "Paused"
        }
    }

    @ViewBuilder private var controls: some View {
        HStack(spacing: 8) {
            if timer.phase == .idle {
                PresetPicker()
                Spacer(minLength: 0)
                Button { withAnimation(Theme.spring) { timer.start() } } label: { Text("Start").limePill() }
                    .buttonStyle(PressStyle())
            } else {
                Button { withAnimation(Theme.spring) { timer.finish() } } label: {
                    Text("Finish")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 18).frame(height: 34)
                        .background(Capsule().fill(Theme.glass))
                }
                .buttonStyle(PressStyle())
                Spacer(minLength: 0)
                Button { withAnimation(Theme.spring) { timer.toggle() } } label: {
                    Text(timer.phase == .running ? "Pause" : "Resume").limePill()
                }
                .buttonStyle(PressStyle())
            }
        }
        .transition(.opacity)
    }
}

struct PresetPicker: View {
    @EnvironmentObject var timer: FocusTimer
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach([15, 25, 45, 0], id: \.self) { m in
                Button { withAnimation(Theme.spring) { timer.setPreset(m) } } label: {
                    Group { if m == 0 { Image(systemName: "infinity") } else { Text("\(m)") } }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(timer.preset == m ? Theme.ink : Theme.mutedOnMesh)
                        .frame(width: 40, height: 28)
                        .background {
                            if timer.preset == m {
                                Capsule().fill(Theme.thumb).shadow(color: Theme.shadow.opacity(0.12), radius: 3, y: 1)
                                    .matchedGeometryEffect(id: "thumb", in: ns)
                            }
                        }
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(m == 0 ? "Open timer" : "\(m) minutes")
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.track))
    }
}

// MARK: - Dhikr

struct DhikrText: View {
    let dhikr: Dhikr
    var size: CGFloat = 19
    var body: some View {
        Text(dhikr.text)
            .font(.system(size: size, weight: .medium))
            .lineSpacing(5)
            .multilineTextAlignment(.leading)
            .minimumScaleFactor(0.7)
            .environment(\.locale, Locale(identifier: "ar"))
    }
}

struct DhikrCounter: View {
    @EnvironmentObject var model: DhikrModel
    var body: some View {
        ZStack {
            Circle().fill(Theme.lime.opacity(model.count == 0 ? 0.28 : 1))
            if let t = model.current.target {
                Circle().inset(by: 1.5).trim(from: 0, to: Double(model.count) / Double(t))
                    .stroke(Theme.ringOnLime, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            if model.count == 0 {
                Image(systemName: "hand.tap.fill").font(.system(size: 16)).foregroundStyle(Theme.leaf)
                    .transition(.scale.combined(with: .opacity))
            } else {
                Text(Format.arabicDigits(model.count))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.onLime)
                    .contentTransition(.numericText())
            }
        }
        .frame(width: 42, height: 42)
    }
}

struct DhikrCard: View {
    @EnvironmentObject var model: DhikrModel

    var body: some View {
        Button { withAnimation(Theme.spring) { model.say() } } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    DhikrText(dhikr: model.current).frame(maxHeight: 62, alignment: .leading)
                    Text(sourceLine).font(.system(size: 11)).foregroundStyle(Theme.muted)
                }
                .id(model.current.text)
                .transition(.push(from: .bottom).combined(with: .opacity))
                Spacer(minLength: 0)
                DhikrCounter()
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity).frame(height: 104)
            .cardSurface(20)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .environment(\.layoutDirection, .rightToLeft)
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .contextMenu { Button("Next dhikr") { withAnimation(Theme.spring) { model.next() } } }
        .help("Click to count. Right-click for the next one.")
    }

    private var sourceLine: String {
        model.current.target.map { "\(model.current.source) · \(Format.arabicDigits($0)) مرة" } ?? model.current.source
    }
}

// MARK: - Tasks

struct TaskSection: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @EnvironmentObject var swipe: SwipeController

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Tasks").font(.system(size: 16, weight: .semibold))
                Spacer()
                Text(store.openCount == 0 ? "" : "\(store.openCount) to do")
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 4)

            ZStack(alignment: .bottom) {
                if store.visible.isEmpty {
                    Text("Nothing here yet.\nType a task below and press Return.")
                        .font(.system(size: 13)).foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center).lineSpacing(3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.opacity)
                }
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 8) {
                        ForEach(store.visible) { t in
                            TaskRow(task: t)
                                .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.96)),
                                                        removal: .opacity))
                        }
                    }
                    .padding(.top, 1).padding(.bottom, 16)
                }
                .mask {
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 18)
                    }
                }
                if store.removed != nil { UndoToast().padding(.bottom, 6).transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .frame(maxHeight: .infinity)
            .background(GeometryReader { g in
                Color.clear.onChange(of: g.frame(in: .global), initial: true) { _, f in swipe.listFrame = f }
            })
            if ui.composing { TawakkulCard().transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.96))) }
            AddBar()
        }
    }
}

struct UndoToast: View {
    @EnvironmentObject var store: Store
    var body: some View {
        HStack(spacing: 14) {
            Text("Task deleted").foregroundStyle(.white)
            Button("Undo") { withAnimation(Theme.spring) { store.undoDelete() } }
                .buttonStyle(PressStyle()).foregroundStyle(Theme.lime)
        }
        .font(.system(size: 13, weight: .semibold))
        .padding(.horizontal, 18).frame(height: 38)
        .background(Capsule(style: .circular).fill(Theme.toast))
        .overlay(Capsule(style: .circular).strokeBorder(Theme.hairline))
        .shadow(color: Theme.shadow.opacity(0.25), radius: 10, y: 4)
    }
}

struct TaskRow: View {
    let task: TaskItem
    @EnvironmentObject var store: Store
    @EnvironmentObject var timer: FocusTimer
    @EnvironmentObject var swipe: SwipeController
    @EnvironmentObject var ui: UIState
    @State private var hover = false
    @State private var dragging = false
    @State private var editingTime = false

    private var active: Bool { timer.taskID == task.id }
    private var done: Bool { task.doneAt != nil }

    var body: some View {
        let x = swipe.offset(for: task.id)
        ZStack {
            if x < 0 { deleteAction(x) }
            if x > 0 { completeAction(x) }
            content.offset(x: x)
        }
        .frame(height: 52)
        .background(GeometryReader { g in
            Color.clear.onChange(of: g.frame(in: .global), initial: true) { _, f in
                swipe.frames[task.id] = f
                swipe.rowWidth = f.width
            }
        })
        .onDisappear { swipe.frames[task.id] = nil }
        .onHover { hover = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Delete") { swipe.delete(task.id) }
    }

    private var content: some View {
        HStack(spacing: 12) {
            Button { ui.complete(task.id) } label: {
                ZStack {
                    Circle().strokeBorder(done ? .clear : Theme.ink.opacity(0.25), lineWidth: 1.6)
                    Circle().fill(Theme.lime).scaleEffect(done ? 1 : 0.01)
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.onLime).scaleEffect(done ? 1 : 0.01)
                }
                .frame(width: 24, height: 24)
                .padding(4)
            }
            .buttonStyle(PressStyle(scale: 0.8))
            .accessibilityLabel(done ? "Mark as not done" : "Mark as done")

            VStack(alignment: task.title.isArabic ? .trailing : .leading, spacing: 1) {
                Text(task.title)
                    .font(.system(size: 14, weight: .medium))
                    .strikethrough(done, color: Theme.muted)
                    .foregroundStyle(done ? Theme.muted : Theme.ink)
                    .lineLimit(showsDue ? 1 : 2)
                    .multilineTextAlignment(task.title.isArabic ? .trailing : .leading)
                if showsDue, let due = task.due {
                    TimelineView(.everyMinute) { now in
                        Text(TaskTime.label(due, now: now.date)).font(.system(size: 12))
                            .foregroundStyle(due <= now.date ? Theme.red : Theme.muted)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: task.title.isArabic ? .trailing : .leading)

            timeButton
            if !done {
                Button { withAnimation(Theme.spring) { active ? timer.toggle() : timer.start(task: task.id) } } label: {
                    Image(systemName: active && timer.phase == .running ? "pause.fill" : "play.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(active ? Theme.onLime : Theme.leaf)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(active ? Theme.lime : (hover ? Theme.lime.opacity(0.4) : Theme.secondary)))
                }
                .buttonStyle(PressStyle(scale: 0.85))
                .help("Time this task")
                .accessibilityLabel(active && timer.phase == .running ? "Pause" : "Time this task")
            }
        }
        .padding(.leading, 10).padding(.trailing, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .cardSurface(16)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 6)
                .onChanged { g in
                    if !dragging {
                        guard abs(g.translation.width) > abs(g.translation.height) else { return }
                        dragging = true
                        swipe.begin(task.id)
                    }
                    swipe.move(g.translation.width)
                }
                .onEnded { _ in if dragging { dragging = false; swipe.end() } }
        )
        .onTapGesture { if swipe.offset(for: task.id) != 0 { swipe.close() } }
    }

    private var showsDue: Bool { task.due != nil && !done }

    /// Time spent and planned, or a plain clock when neither is set. Click to change it.
    @ViewBuilder private var timeButton: some View {
        let spent = task.seconds >= 60 ? Format.duration(task.seconds) : nil
        let plan = task.planned.map { Format.duration(Double($0) * 60) }
        if done {
            if let spent { Text(spent).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.muted) }
        } else {
            Button { editingTime = true } label: {
                Group {
                    if spent == nil, plan == nil {
                        Image(systemName: task.due == nil ? "clock" : "clock.fill").font(.system(size: 14, weight: .medium))
                    } else {
                        Text([spent, plan].compactMap { $0 }.joined(separator: " / "))
                            .font(.system(size: 12, weight: .medium)).monospacedDigit().fixedSize()
                    }
                }
                .foregroundStyle(active ? Theme.leaf : Theme.muted)
                .frame(minWidth: 24, minHeight: 30)
            }
            .buttonStyle(PressStyle(scale: 0.9))
            .help("Set a time")
            .accessibilityLabel("Set a time")
            .popover(isPresented: $editingTime, arrowEdge: .bottom) {
                TimeEditor(time: Binding(get: { store.task(task.id)?.time ?? TaskTime() }, set: { ui.setTime(task.id, $0) }))
            }
        }
    }

    private func deleteAction(_ x: CGFloat) -> some View {
        HStack {
            Spacer(minLength: 0)
            Button { swipe.delete(task.id) } label: {
                Image(systemName: "trash.fill")
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    .scaleEffect(swipe.willDelete ? 1.25 : min(1, -x / 60))
                    .frame(width: max(0, -x - 8), height: 52, alignment: swipe.willDelete ? .leading : .center)
                    .padding(.leading, swipe.willDelete ? 20 : 0)
                    .frame(width: max(0, -x - 8), alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.red))
                    .clipped()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete task")
        }
    }

    private func completeAction(_ x: CGFloat) -> some View {
        HStack {
            Image(systemName: done ? "arrow.uturn.backward" : "checkmark")
                .font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.onLime)
                .scaleEffect(swipe.willComplete ? 1.25 : min(1, x / 70))
                .frame(width: max(0, x - 8), height: 52)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.lime.opacity(swipe.willComplete ? 1 : 0.45)))
            Spacer(minLength: 0)
        }
    }
}

/// A reminder to put your trust in Allah before starting something new. Tap it once you've said it.
struct TawakkulCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var model: DhikrModel
    @State private var said = false

    var body: some View {
        Button {
            guard !said else { return }
            store.addDhikr()
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            withAnimation(Theme.spring) { said = true }
        } label: {
            HStack(spacing: 12) {
                DhikrText(dhikr: tawakkul, size: 17).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: said ? "checkmark" : "hand.tap.fill")
                    .font(.system(size: 14, weight: .bold)).foregroundStyle(said ? Theme.onLime : Theme.leaf)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(said ? Theme.lime : Theme.glass))
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(MeshBackground())
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .environment(\.layoutDirection, .rightToLeft)
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .help("Tap once you've said it")
        // Don't show the same words twice on one screen.
        .onAppear { if model.current == tawakkul { withAnimation(Theme.spring) { model.next() } } }
    }
}

struct AddBar: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    @State private var text = ""
    @State private var time = TaskTime()
    @State private var editingTime = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("", text: $text, prompt: Text("Add a task").foregroundStyle(Theme.muted))
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .focused($focused)
                .onSubmit(add)
                .onExitCommand { focused = false }
            Button { editingTime = true } label: {
                Image(systemName: time.isEmpty ? "clock" : "clock.fill").font(.system(size: 15, weight: .medium))
                    .foregroundStyle(time.isEmpty ? Theme.muted : Theme.leaf)
                    .frame(width: 30, height: 32)
            }
            .buttonStyle(PressStyle(scale: 0.9))
            .help("Set a time for the new task")
            .accessibilityLabel("Set a time for the new task")
            .popover(isPresented: $editingTime, arrowEdge: .top) { TimeEditor(time: $time) }
            Button(action: add) {
                Image(systemName: "plus").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.onLime)
                    .frame(width: 32, height: 32).background(Circle().fill(Theme.lime))
            }
            .buttonStyle(PressStyle(scale: 0.85))
            .accessibilityLabel("Add task")
        }
        .padding(.leading, 16).padding(.trailing, 6)
        .frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 22, style: .circular).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .circular).strokeBorder(focused ? Theme.leaf.opacity(0.5) : Theme.hairline, lineWidth: focused ? 1.5 : 1))
        .animation(Theme.snappy, value: focused)
        .onChange(of: ui.focusRequest) { focused = true }
        .onChange(of: focused) { compose(focused) }
        // After Return the card steps aside to show the new task, then comes back with the next one.
        .onChange(of: text) { if focused, !text.isEmpty { compose(true) } }
    }

    private func compose(_ on: Bool) {
        if ui.composing != on { withAnimation(Theme.spring) { ui.composing = on } }
    }

    private func add() {
        // Keep the chosen time if Return was pressed before a title was typed.
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { focused = true; return }
        withAnimation(Theme.spring) { store.add(text, time: time) }
        text = ""
        time = TaskTime()
        compose(false)
        focused = true
    }
}

// MARK: - Year

struct YearStrip: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let months = store.months, top = max(months.max() ?? 0, 3600)
        HStack(alignment: .center, spacing: 10) {
            Text(String(store.year)).font(.system(size: 13, weight: .semibold))
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<12, id: \.self) { i in
                    Capsule().fill(months[i] > 0 ? Theme.green : Theme.ink.opacity(0.12))
                        .frame(width: 6, height: 6 + 10 * months[i] / top)
                }
            }
            .frame(height: 16, alignment: months.contains { $0 > 0 } ? .bottom : .center)
            .help("Focus hours for each month of \(String(store.year))")
            .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text(summary).font(.system(size: 12)).foregroundStyle(Theme.muted).lineLimit(1)
        }
        .padding(.horizontal, 4)
        .frame(height: 22)
    }

    private var summary: String {
        if let d = store.daysUntilYear {
            let start = d == 1 ? "Starts tomorrow" : "Starts in \(d) days"
            // Before the year begins, today's focus time is the only number worth showing.
            return store.todayLog.focus >= 60 ? "\(Format.duration(store.todayLog.focus)) today" : start
        }
        return "\(Format.duration(store.months.reduce(0, +))) · \(store.yearDone) done"
    }
}
