import SwiftUI

/// When to do a task and how long to give it. Either part can be left out.
struct TaskTime: Equatable {
    var planned: Int?
    var due: Date?
    var isEmpty: Bool { planned == nil && due == nil }

    /// The next time the clock shows this hour and minute: later today, or tomorrow if it has passed.
    static func next(_ time: Date, now: Date = Date()) -> Date {
        let c = Store.calendar.dateComponents([.hour, .minute], from: time)
        return Store.calendar.nextDate(after: now, matching: DateComponents(hour: c.hour, minute: c.minute, second: 0),
                                       matchingPolicy: .nextTime) ?? time
    }

    static func label(_ due: Date, now: Date = Date()) -> String {
        let clock = due.formatted(date: .omitted, time: .shortened)
        let cal = Store.calendar
        if due <= now { return "Late, \(clock)" }
        if cal.isDate(due, inSameDayAs: now) { return clock }
        if let t = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(due, inSameDayAs: t) { return "Tomorrow, \(clock)" }
        return due.formatted(.dateTime.day().month(.abbreviated)) + ", \(clock)"
    }
}

/// The small sheet behind every clock button.
struct TimeEditor: View {
    @Binding var time: TaskTime

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("How long").font(.system(size: 13, weight: .semibold))
                Spacer()
                step("minus", "5 minutes less", enabled: (time.planned ?? 0) > 5) { time.planned = max(5, (time.planned ?? 0) - 5) }
                Text(time.planned.map { Format.duration(Double($0) * 60) } ?? "Not set")
                    .font(.system(size: 13, weight: .medium)).monospacedDigit()
                    .foregroundStyle(time.planned == nil ? Theme.muted : Theme.ink)
                    .contentTransition(.numericText())
                    .frame(width: 58)
                step("plus", "5 minutes more", enabled: (time.planned ?? 0) < 480) { time.planned = min(480, (time.planned ?? 0) + 5) }
            }
            HStack(spacing: 6) {
                ForEach([15, 25, 45, 60], id: \.self) { m in
                    let on = time.planned == m
                    Button { withAnimation(Theme.spring) { time.planned = on ? nil : m } } label: {
                        Text(Format.duration(Double(m) * 60))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(on ? Theme.onLime : Theme.muted)
                            .frame(maxWidth: .infinity).frame(height: 32)
                            .background(Capsule().fill(on ? Theme.lime : Theme.secondary))
                    }
                    .buttonStyle(PressStyle())
                }
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)
            Toggle(isOn: Binding(get: { time.due != nil }, set: { on in
                withAnimation(Theme.spring) { time.due = on ? TaskTime.next(Self.suggestion()) : nil }
            })) {
                Text("Remind me").font(.system(size: 13, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(SoftSwitch())
            if let due = time.due {
                HStack {
                    Text(Store.calendar.isDateInToday(due) ? "Today at" : Store.calendar.isDateInTomorrow(due) ? "Tomorrow at" : "At")
                        .font(.system(size: 13)).foregroundStyle(Theme.muted)
                    Spacer()
                    DatePicker("", selection: Binding(get: { due }, set: { time.due = TaskTime.next($0) }), displayedComponents: .hourAndMinute)
                        .labelsHidden().datePickerStyle(.stepperField).font(.system(size: 12)).fixedSize()
                }
                .transition(.opacity)
            }
        }
        .padding(16)
        .frame(width: 272)
        .foregroundStyle(Theme.ink)
        .background(Theme.card)
        .environment(\.colorScheme, .light)
    }

    /// The next half hour that is at least 15 minutes away.
    private static func suggestion() -> Date {
        let t = Date().timeIntervalSinceReferenceDate + 15 * 60
        return Date(timeIntervalSinceReferenceDate: (t / 1800).rounded(.up) * 1800)
    }

    private func step(_ icon: String, _ label: String, enabled: Bool, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(Theme.snappy) { act() } } label: {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.leaf)
                .frame(width: 26, height: 26).background(Circle().fill(Theme.secondary))
        }
        .buttonStyle(PressStyle(scale: 0.85))
        .disabled(!enabled).opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }
}

/// An iOS-style switch that keeps its colour whether or not the window is active.
struct SoftSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack {
                configuration.label
                Capsule().fill(configuration.isOn ? Theme.green : Theme.ink.opacity(0.15))
                    .frame(width: 44, height: 26)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(.white).padding(2.5).shadow(color: Theme.ink.opacity(0.2), radius: 2, y: 1)
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(Theme.spring, value: configuration.isOn)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// The reminder that slides in when a task is due.
struct TaskReminder: View {
    let task: TaskItem
    var start: () -> Void
    var later: () -> Void
    var done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title).font(.system(size: 17, weight: .semibold)).lineLimit(3)
                    .multilineTextAlignment(task.title.isArabic ? .trailing : .leading)
                    .frame(maxWidth: .infinity, alignment: task.title.isArabic ? .trailing : .leading)
                Text(detail).font(.system(size: 13)).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: task.title.isArabic ? .trailing : .leading)
            }
            HStack(spacing: 8) {
                quiet("In 10 min", later)
                quiet("Done", done)
                Spacer(minLength: 0)
                Button(action: start) { Text("Start").limePill() }.buttonStyle(PressStyle())
            }
        }
    }

    private var detail: String {
        let clock = task.due?.formatted(date: .omitted, time: .shortened) ?? ""
        return task.planned.map { "\(clock), for \(Format.duration(Double($0) * 60))" } ?? clock
    }

    private func quiet(_ t: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).frame(height: 34)
                .background(Capsule().fill(.white.opacity(0.7)))
        }
        .buttonStyle(PressStyle())
    }
}
