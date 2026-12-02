import Foundation

/// Holds the selected day and the month on display.
/// The selected day is always kept inside the displayed month.
@MainActor
final class CalendarModel: ObservableObject {
    let calendar = Calendar.autoupdatingCurrent

    @Published private(set) var today: Date
    @Published private(set) var selected: Date
    @Published private(set) var month: Date   // first day of the displayed month

    init() {
        let t = Calendar.autoupdatingCurrent.startOfDay(for: Date())
        today = t
        selected = t
        month = Calendar.autoupdatingCurrent.dateInterval(of: .month, for: t)!.start
    }

    // MARK: Grid

    /// Whole weeks covering the displayed month: the first row holds the 1st,
    /// the last row holds the last day. Days outside the month fill the gaps.
    var weeks: [[Date]] {
        let lead = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        let gridStart = calendar.date(byAdding: .day, value: -lead, to: month)!
        let daysInMonth = calendar.range(of: .day, in: .month, for: month)!.count
        let rows = (lead + daysInMonth + 6) / 7
        return (0..<rows).map { row in
            (0..<7).map { col in
                calendar.date(byAdding: .day, value: row * 7 + col, to: gridStart)!
            }
        }
    }

    /// Two-letter weekday headings, starting on the locale's first weekday.
    var weekdaySymbols: [String] {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return (0..<7).map { String(symbols[(first + $0) % 7].prefix(2)) }
    }

    func isInDisplayedMonth(_ date: Date) -> Bool {
        calendar.isDate(date, equalTo: month, toGranularity: .month)
    }

    func dayNumber(_ date: Date) -> Int {
        calendar.component(.day, from: date)
    }

    // MARK: Navigation

    func select(_ date: Date) {
        selected = calendar.startOfDay(for: date)
        let newMonth = calendar.dateInterval(of: .month, for: selected)!.start
        if newMonth != month { month = newMonth }
    }

    func moveDays(_ n: Int) {
        select(calendar.date(byAdding: .day, value: n, to: selected)!)
    }

    /// Moves by whole months; the day is clamped (31 Jan + 1 month = 28/29 Feb).
    func moveMonths(_ n: Int) {
        select(calendar.date(byAdding: .month, value: n, to: selected)!)
    }

    func goToToday() {
        refreshToday()
        select(today)
    }

    func refreshToday() {
        let t = calendar.startOfDay(for: Date())
        if t != today { today = t }
    }

    // MARK: Descriptions

    /// "Today", "Tomorrow", "In 16 days", "3 days ago"…
    var relativeDescription: String {
        let days = calendar.dateComponents([.day], from: today, to: selected).day ?? 0
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        case let d where d > 0: return "In \(d) days"
        default: return "\(-days) days ago"
        }
    }

    var weekNumber: Int {
        calendar.component(.weekOfYear, from: selected)
    }
}
