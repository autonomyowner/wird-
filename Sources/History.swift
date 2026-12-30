import SwiftUI

/// A square for every day, darker the more dhikr was said. Opens under the year strip.
struct HistoryCard: View {
    static let height: CGFloat = 212
    static let weeks = 17
    private static let cell: CGFloat = 13, gap: CGFloat = 3

    @EnvironmentObject var store: Store
    /// How many pages back in time, each one a full grid of weeks.
    @State private var page = 0
    @State private var picked: Date?
    @State private var hovered: Date?

    var body: some View {
        let grid = HistoryGrid(days: store.saved.days, today: store.today, weeks: Self.weeks, page: page)
        VStack(alignment: .leading, spacing: 10) {
            heading(grid)
            HStack(alignment: .bottom, spacing: 6) {
                weekdays(grid)
                VStack(alignment: .leading, spacing: 4) {
                    months(grid)
                    HStack(spacing: 0) {
                        ForEach(grid.columns, id: \.first?.date) { week in
                            VStack(spacing: 0) { ForEach(week, id: \.date) { square($0) } }
                        }
                    }
                    // Each square's click area includes the gap around it, so there are no dead spots.
                    .padding(-Self.gap / 2)
                }
            }
            footer
        }
        .padding(14)
        .frame(maxWidth: .infinity).frame(height: Self.height)
        .cardSurface(20)
    }

    private func heading(_ grid: HistoryGrid) -> some View {
        let day = hovered ?? picked ?? store.today
        return HStack(spacing: 6) {
            Text(store.saved.number(store.saved.log(day).dhikr)).font(.system(size: 16, weight: .semibold))
            Text("dhikr").font(.system(size: 13, weight: .medium))
            Text(Store.calendar.isDate(day, inSameDayAs: store.today) ? "today" : day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
                .font(.system(size: 12)).foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
            arrow("chevron.left", "Earlier", on: grid.hasEarlier) { page += 1 }
            arrow("chevron.right", "Later", on: page > 0) { page -= 1 }
        }
        .lineLimit(1)
        .frame(height: 22)
    }

    private func arrow(_ icon: String, _ name: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button { picked = nil; hovered = nil; act() } label: {
            Image(systemName: icon).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.muted)
                .frame(width: 22, height: 22).background(Circle().fill(Theme.secondary))
        }
        .buttonStyle(PressStyle(scale: 0.85))
        .disabled(!on).opacity(on ? 1 : 0.4)
        .help(name).accessibilityLabel(name)
    }

    private func weekdays(_ grid: HistoryGrid) -> some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            ForEach(0..<7, id: \.self) { i in
                Text(i % 2 == 1 ? grid.weekdayNames[i] : "").font(.system(size: 9)).foregroundStyle(Theme.muted)
                    .fixedSize().frame(height: Self.cell)
            }
        }
        .frame(width: 22, alignment: .leading)
        .accessibilityHidden(true)
    }

    private func months(_ grid: HistoryGrid) -> some View {
        HStack(spacing: Self.gap) {
            ForEach(Array(grid.monthNames.enumerated()), id: \.offset) { _, name in
                Text(name).font(.system(size: 9)).foregroundStyle(Theme.muted)
                    .fixedSize().frame(width: Self.cell, height: 11, alignment: .leading)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func square(_ day: HistoryGrid.Square) -> some View {
        let side = Self.cell + Self.gap
        if day.isFuture {
            Color.clear.frame(width: side, height: side)
        } else {
            let on = picked.map { $0 == day.date } ?? day.isToday
            Button { picked = day.date } label: {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous).fill(Theme.heat[day.level])
                    .overlay(RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .strokeBorder(Theme.ink.opacity(on ? 0.8 : hovered == day.date ? 0.4 : 0), lineWidth: 1.5))
                    .frame(width: Self.cell, height: Self.cell)
                    .frame(width: side, height: side)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { inside in
                if inside { hovered = day.date } else if hovered == day.date { hovered = nil }
            }
            .accessibilityLabel("\(day.count) dhikr, \(day.date.formatted(date: .long, time: .omitted))")
        }
    }

    private var footer: some View {
        HStack(spacing: 3) {
            Text(store.saved.number(store.saved.days.values.reduce(0) { $0 + $1.dhikr })).fontWeight(.semibold)
            Text("in total")
            Spacer(minLength: 0)
            Text("Less").padding(.trailing, 2)
            ForEach(Theme.heat.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(Theme.heat[i]).frame(width: 10, height: 10)
            }
            Text("More").padding(.leading, 2)
        }
        .font(.system(size: 11)).foregroundStyle(Theme.muted)
        .frame(height: 13)
    }
}

/// Lays saved days out in columns of one week each, ending with the current week on page 0.
struct HistoryGrid {
    struct Square { let date: Date, count: Int, level: Int, isToday: Bool, isFuture: Bool }
    let columns: [[Square]]
    /// One per column: the month's name where a new month begins, otherwise empty.
    let monthNames: [String]
    let weekdayNames: [String]
    let hasEarlier: Bool

    init(days: [String: DayLog], today: Date, weeks: Int, page: Int, firstWeekday: Int = Calendar.current.firstWeekday) {
        var cal = Day.calendar
        cal.locale = .current // first, because this resets the start of the week
        cal.firstWeekday = firstWeekday
        let now = cal.startOfDay(for: today)
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: now)!.start
        let start = cal.date(byAdding: .day, value: -7 * (weeks * (page + 1) - 1), to: thisWeek)!
        let counts = days.values.map(\.dhikr).filter { $0 > 0 }.sorted()

        let columns = (0..<weeks).map { w in
            (0..<7).map { d in
                let date = cal.date(byAdding: .day, value: w * 7 + d, to: start)!
                let n = days[Day.key(date)]?.dhikr ?? 0
                return Square(date: date, count: n, level: Self.level(n, in: counts), isToday: date == now, isFuture: date > now)
            }
        }
        self.columns = columns
        var names = columns.enumerated().map { i, week in
            let m = cal.component(.month, from: week[0].date)
            let changed = i == 0 || m != cal.component(.month, from: columns[i - 1][0].date)
            return changed ? week[0].date.formatted(.dateTime.month(.abbreviated)) : ""
        }
        // A month that ends right away would run into the next one's name.
        if names.dropFirst().prefix(2).contains(where: { !$0.isEmpty }) { names[0] = "" }
        monthNames = names
        let symbols = cal.shortWeekdaySymbols
        weekdayNames = (0..<7).map { symbols[(firstWeekday - 1 + $0) % 7] }
        // Keys are yyyy-MM-dd, so they sort by date.
        let first = Day.key(start)
        hasEarlier = days.contains { $0.key < first && $0.value.dhikr > 0 }
    }

    /// 0 for nothing, then 1 to 4 by how the day ranks among all days with dhikr. It adapts to you, so
    /// the colours mean something whether a usual day is 30 or 25,000.
    static func level(_ n: Int, in sorted: [Int]) -> Int {
        guard n > 0, !sorted.isEmpty else { return 0 }
        let rank = sorted.lastIndex { $0 <= n }.map { $0 + 1 } ?? 1
        return max(1, Int((Double(rank) / Double(sorted.count) * 4).rounded(.up)))
    }
}
