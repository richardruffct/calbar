import Foundation

/// How far the calendar is zoomed out.
enum Zoom: Int, Comparable {
    case days, months, years, decades

    static func < (a: Zoom, b: Zoom) -> Bool { a.rawValue < b.rawValue }

    var out: Zoom? { Zoom(rawValue: rawValue + 1) }
    var `in`: Zoom? { Zoom(rawValue: rawValue - 1) }

    /// Months covered by one cell at this zoom level.
    var monthsPerCell: Int {
        switch self {
        case .days: return 0
        case .months: return 1
        case .years: return 12
        case .decades: return 120
        }
    }
}

/// One cell of the month / year / decade grids.
struct PeriodCell: Identifiable {
    let date: Date        // a day inside the period, used when zooming in
    let label: String
    let inRange: Bool     // false for the greyed spill-over cells
    let isCurrent: Bool   // contains today
    let isSelected: Bool
    var id: String { label }
}

/// Holds the selected day, the month on display and the zoom level.
/// The selected day is always kept inside the displayed month.
@MainActor
final class CalendarModel: ObservableObject {
    let calendar = Calendar.autoupdatingCurrent

    @Published private(set) var today: Date
    @Published private(set) var selected: Date
    @Published private(set) var month: Date   // first day of the displayed month
    @Published private(set) var zoom: Zoom = .days {
        didSet { if zoom == .days { syncGridRows() } }
    }

    /// Rows the day grid takes up. Only updated at day level, so the popup
    /// keeps its size while zoomed out.
    @Published private(set) var gridRows = 5

    /// The day of the month the user last picked, so moving through short
    /// months (31 Jan → Feb → Mar) comes back to the 31st rather than the 28th.
    private var preferredDay: Int

    init() {
        let cal = Calendar.autoupdatingCurrent
        let t = cal.startOfDay(for: Date())
        today = t
        selected = t
        month = cal.dateInterval(of: .month, for: t)!.start
        preferredDay = cal.component(.day, from: t)
        syncGridRows()
    }

    private func syncGridRows() {
        let rows = weeks.count
        if rows != gridRows { gridRows = rows }
    }

    // MARK: Day grid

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

    /// Which grid columns fall on the weekend, as the locale defines it.
    var weekendColumns: [Bool] {
        weeks[0].map(calendar.isDateInWeekend)
    }

    func isWeekend(_ date: Date) -> Bool {
        calendar.isDateInWeekend(date)
    }

    func isInDisplayedMonth(_ date: Date) -> Bool {
        calendar.isDate(date, equalTo: month, toGranularity: .month)
    }

    func dayNumber(_ date: Date) -> Int {
        calendar.component(.day, from: date)
    }

    // MARK: Month / year / decade grids (4 columns × 3 rows)

    static let periodColumns = 4

    var periodCells: [PeriodCell] {
        let year = calendar.component(.year, from: selected)
        let todayYear = calendar.component(.year, from: today)
        let selectedMonth = calendar.component(.month, from: selected)
        let todayMonth = calendar.component(.month, from: today)

        switch zoom {
        case .days:
            return []
        case .months:
            let names = calendar.shortStandaloneMonthSymbols
            return (1...12).map { m in
                PeriodCell(date: date(year: year, month: m),
                           label: names[m - 1],
                           inRange: true,
                           isCurrent: year == todayYear && m == todayMonth,
                           isSelected: m == selectedMonth)
            }
        case .years:
            let decade = year - year.mod(10)
            return (decade - 1 ... decade + 10).map { y in
                PeriodCell(date: date(year: y, month: selectedMonth),
                           label: String(y),
                           inRange: y >= decade && y < decade + 10,
                           isCurrent: y == todayYear,
                           isSelected: y == year)
            }
        case .decades:
            let century = year - year.mod(100)
            return stride(from: century - 10, through: century + 100, by: 10).map { d in
                PeriodCell(date: date(year: d + year.mod(10), month: selectedMonth),
                           label: "\(d)s",
                           inRange: d >= century && d < century + 100,
                           isCurrent: todayYear - todayYear.mod(10) == d,
                           isSelected: year - year.mod(10) == d)
            }
        }
    }

    /// Header text for the current zoom level.
    var title: String {
        let year = calendar.component(.year, from: selected)
        switch zoom {
        case .days:    return month.formatted(.dateTime.month(.wide).year())
        case .months:  return String(year)
        case .years:   let d = year - year.mod(10);  return "\(d) – \(d + 9)"
        case .decades: let c = year - year.mod(100); return "\(c) – \(c + 99)"
        }
    }

    // MARK: Zoom

    func zoomOut() {
        if let z = zoom.out { zoom = z }
    }

    /// Zooms in one level, onto the currently selected period.
    func zoomIn() {
        if let z = zoom.in { zoom = z }
    }

    func goToZoom(_ z: Zoom) {
        zoom = z
    }

    /// Clicking a period cell: select it and zoom in onto it.
    func open(_ cell: PeriodCell) {
        moveTo(monthContaining: cell.date)
        zoomIn()
    }

    // MARK: Navigation

    /// Selects a specific day (clicks and day-level arrow keys).
    func select(_ date: Date) {
        setSelected(date)
        preferredDay = calendar.component(.day, from: selected)
    }

    func moveDays(_ n: Int) {
        select(calendar.date(byAdding: .day, value: n, to: selected)!)
    }

    /// Moves by whole months, keeping the preferred day where the month allows.
    func moveMonths(_ n: Int) {
        let target = calendar.date(byAdding: .month, value: n,
                                   to: calendar.dateInterval(of: .month, for: selected)!.start)!
        moveTo(monthContaining: target)
    }

    /// Moves by `n` cells at the current zoom level.
    func move(cells n: Int) {
        switch zoom {
        case .days: moveDays(n)
        default:    moveMonths(n * zoom.monthsPerCell)
        }
    }

    /// Moves by `n` rows at the current zoom level.
    func move(rows n: Int) {
        move(cells: n * (zoom == .days ? 7 : Self.periodColumns))
    }

    /// Moves by one page (what the chevrons show) at the current zoom level.
    func move(pages n: Int) {
        switch zoom {
        case .days:    moveMonths(n)
        case .months:  moveMonths(n * 12)
        case .years:   moveMonths(n * 120)
        case .decades: moveMonths(n * 1200)
        }
    }

    func goToToday() {
        refreshToday()
        select(today)
        zoom = .days
    }

    func refreshToday() {
        let t = calendar.startOfDay(for: Date())
        if t != today { today = t }
    }

    private func moveTo(monthContaining date: Date) {
        let start = calendar.dateInterval(of: .month, for: date)!.start
        let days = calendar.range(of: .day, in: .month, for: start)!.count
        setSelected(calendar.date(byAdding: .day, value: min(preferredDay, days) - 1, to: start)!)
    }

    private func setSelected(_ date: Date) {
        selected = calendar.startOfDay(for: date)
        let newMonth = calendar.dateInterval(of: .month, for: selected)!.start
        if newMonth != month { month = newMonth }
        if zoom == .days { syncGridRows() }
    }

    private func date(year: Int, month: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: 1))!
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

private extension Int {
    /// Mathematical modulo (never negative).
    func mod(_ n: Int) -> Int { ((self % n) + n) % n }
}
