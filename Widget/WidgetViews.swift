import SwiftUI
import WidgetKit
import AppIntents

struct WirdEntry: TimelineEntry {
    var date: Date
    var saved: Saved
    var dhikr: Dhikr { Dhikr.hourly(date) }
}

/// Fixed colours for one theme. Widgets are drawn ahead of time, so colours can't wait to see the window.
struct Palette {
    let scheme: ColorScheme
    func callAsFunction(_ c: Color) -> Color {
        var out = c
        NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
            if let n = NSColor(c).usingColorSpace(.sRGB) {
                out = Color(.sRGB, red: n.redComponent, green: n.greenComponent, blue: n.blueComponent, opacity: n.alphaComponent)
            }
        }
        return out
    }
}

/// Picks the theme: the one chosen in the app, or the Mac's own when set to match.
struct Themed<Content: View>: View {
    let look: Look
    @ViewBuilder var content: (Palette) -> Content
    @Environment(\.colorScheme) private var system
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        // When macOS fades widgets on the desktop it keeps only brightness, so light text reads best.
        let scheme: ColorScheme = mode != .fullColor ? .dark : look == .auto ? system : look == .dark ? .dark : .light
        let p = Palette(scheme: scheme)
        content(p).foregroundStyle(p(Theme.ink)).environment(\.colorScheme, scheme)
    }
}

// MARK: - Tasks

struct TasksWidgetView: View {
    let entry: WirdEntry
    let family: WidgetFamily

    var body: some View {
        Themed(look: entry.saved.theme) { p in
            switch family {
            case .systemSmall: small(p)
            case .systemLarge: large(p)
            default: medium(p)
            }
        }
    }

    private var session: Session? { entry.saved.session }
    private var progress: Double { session?.progress(at: entry.date) ?? 1 }
    private var sessionTask: TaskItem? { entry.saved.tasks.first { $0.id == session?.taskID } }
    private var count: String {
        let n = entry.saved.open.count
        return n == 0 ? "All done" : "\(n) to do"
    }

    private func tiles(_ p: Palette, _ size: CGFloat) -> some View {
        Tiles(progress: progress, size: size, empty: p(Theme.emptyTile)).widgetAccentable()
    }

    /// Counts by itself between redraws while a session is running.
    @ViewBuilder private func clock(_ size: CGFloat) -> some View {
        Group {
            if let s = session {
                if s.pausedAt != nil || (s.length > 0 && s.end <= entry.date) {
                    Text(Format.clock(s.length == 0 ? s.elapsed(at: entry.date) : max(0, s.length - s.elapsed(at: entry.date)).rounded(.up)))
                } else if s.length == 0 {
                    Text(s.start, style: .timer)
                } else {
                    Text(timerInterval: s.start...s.end, countsDown: true)
                }
            }
        }
        .font(.system(size: size, weight: .semibold, design: .rounded)).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.6)
        .multilineTextAlignment(.leading)
    }

    private var caption: String {
        if let t = sessionTask { return t.title }
        return session?.pausedAt != nil ? "Paused" : "Focusing"
    }

    private func small(_ p: Palette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                tiles(p, 44)
                Spacer()
                Text(count).font(.system(size: 12, weight: .medium)).foregroundStyle(p(Theme.mutedOnMesh))
            }
            Spacer(minLength: 6)
            if session != nil {
                clock(32)
                Text(caption).font(.system(size: 13, weight: .medium)).foregroundStyle(p(Theme.mutedOnMesh)).lineLimit(1)
            } else if let t = entry.saved.open.first {
                Text("Next").font(.system(size: 12)).foregroundStyle(p(Theme.mutedOnMesh))
                Text(t.title).font(.system(size: 16, weight: .semibold)).lineLimit(2)
            } else {
                Text("Add your first task").font(.system(size: 16, weight: .semibold))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(URL(string: entry.saved.open.isEmpty ? "wird://new" : "wird://open"))
    }

    private func medium(_ p: Palette) -> some View {
        HStack(spacing: 16) {
            Link(destination: URL(string: "wird://open")!) {
                VStack(alignment: .leading, spacing: 2) {
                    tiles(p, 48)
                    Spacer(minLength: 4)
                    if session != nil {
                        clock(24)
                        Text(caption).font(.system(size: 12, weight: .medium)).foregroundStyle(p(Theme.mutedOnMesh)).lineLimit(1)
                    } else {
                        Text(count).font(.system(size: 17, weight: .semibold))
                        Text("\(Format.duration(entry.saved.log(entry.date).focus)) today")
                            .font(.system(size: 12)).foregroundStyle(p(Theme.mutedOnMesh))
                    }
                }
                .frame(width: 92, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .topLeading)
            }
            list(p, 3)
        }
    }

    private func large(_ p: Palette) -> some View {
        VStack(spacing: 12) {
            Link(destination: URL(string: "wird://open")!) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        if session != nil {
                            clock(34)
                            Text(caption).font(.system(size: 13, weight: .medium)).foregroundStyle(p(Theme.mutedOnMesh)).lineLimit(1)
                        } else {
                            Text(count).font(.system(size: 26, weight: .semibold))
                            Text("\(Format.duration(entry.saved.log(entry.date).focus)) focused today")
                                .font(.system(size: 13)).foregroundStyle(p(Theme.mutedOnMesh))
                        }
                    }
                    Spacer()
                    tiles(p, 52)
                }
            }
            list(p, 5).frame(maxHeight: .infinity, alignment: .top)
            HStack(spacing: 12) {
                CountButton(p: p, saved: entry.saved, date: entry.date, size: 36)
                Text(entry.dhikr.text).font(.system(size: 15, weight: .medium)).lineLimit(2).minimumScaleFactor(0.7)
                    .multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    @ViewBuilder private func list(_ p: Palette, _ limit: Int) -> some View {
        let tasks = entry.saved.open.prefix(limit)
        if tasks.isEmpty {
            Link(destination: URL(string: "wird://new")!) {
                Text("Nothing to do.\nClick to add a task.")
                    .font(.system(size: 13)).foregroundStyle(p(Theme.mutedOnMesh)).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            VStack(spacing: 6) { ForEach(tasks) { row(p, $0) } }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func row(_ p: Palette, _ t: TaskItem) -> some View {
        let active = session?.taskID == t.id && session?.pausedAt == nil
        return HStack(spacing: 8) {
            Button(intent: CompleteTask(t.id)) {
                Circle().strokeBorder(p(Theme.ink).opacity(0.4), lineWidth: 1.5).frame(width: 20, height: 20).padding(4)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Complete \(t.title)")
            VStack(alignment: t.title.isArabic ? .trailing : .leading, spacing: 0) {
                Text(t.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                if let due = t.due {
                    Text(TaskTime.label(due, now: entry.date)).font(.system(size: 11)).lineLimit(1)
                        .foregroundStyle(p(due <= entry.date ? Theme.red : Theme.mutedOnMesh))
                }
            }
            .frame(maxWidth: .infinity, alignment: t.title.isArabic ? .trailing : .leading)
            Link(destination: URL(string: "wird://start?task=\(t.id.uuidString)")!) {
                Image(systemName: active ? "timer" : "play.fill").font(.system(size: 10, weight: .bold))
                    .foregroundStyle(active ? p(Theme.onLime) : p(Theme.leaf))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(active ? Theme.lime : p(Theme.glass)))
            }
            .accessibilityLabel("Start \(t.title)")
        }
        .padding(.leading, 6).padding(.trailing, 8)
        .frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(p(Theme.track)))
    }
}

// MARK: - Dhikr

struct CountButton: View {
    let p: Palette
    let saved: Saved
    let date: Date
    var size: CGFloat = 40
    private var count: Int { saved.log(date).dhikr }
    var body: some View {
        Button(intent: CountDhikr()) {
            Group {
                if count == 0 { Image(systemName: "hand.tap.fill").font(.system(size: size * 0.38)) }
                else { Text(saved.number(count)).lineLimit(1).font(.system(size: size * 0.4, weight: .semibold)).minimumScaleFactor(0.5).padding(3) }
            }
            .foregroundStyle(Theme.onLime)
            .frame(width: size, height: size)
            .background(Circle().fill(Theme.lime))
            .contentTransition(.numericText())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Count dhikr, \(count) today")
    }
}

struct DhikrWidgetView: View {
    let entry: WirdEntry
    let family: WidgetFamily

    var body: some View {
        Themed(look: entry.saved.theme) { p in
            VStack(alignment: .trailing, spacing: 6) {
                Text(entry.dhikr.text)
                    .font(.system(size: family == .systemSmall ? 18 : 23, weight: .medium))
                    .lineSpacing(4).minimumScaleFactor(0.55)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                HStack {
                    CountButton(p: p, saved: entry.saved, date: entry.date, size: family == .systemSmall ? 34 : 38)
                    Spacer()
                    Text(entry.dhikr.source).font(.system(size: 11)).foregroundStyle(p(Theme.mutedOnMesh))
                        .lineLimit(2).multilineTextAlignment(.trailing)
                }
            }
            .widgetURL(URL(string: "wird://open"))
        }
    }
}

struct WidgetBackdrop: View {
    let look: Look
    var body: some View { Themed(look: look) { _ in MeshBackground() } }
}
