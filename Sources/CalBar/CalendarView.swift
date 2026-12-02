import SwiftUI

private let cellWidth: CGFloat = 40
private let cellHeight: CGFloat = 34
private let horizontalPadding: CGFloat = 14
private let weekdayRowHeight: CGFloat = 22

struct CalendarView: View {
    @ObservedObject var model: CalendarModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ClockHeader(onDateTap: model.goToToday)
                .padding(.horizontal, horizontalPadding + 4)
                .padding(.top, 16)
                .padding(.bottom, 14)

            Divider()

            monthHeader
                .padding(.horizontal, horizontalPadding + 4)
                .padding(.top, 12)
                .padding(.bottom, 8)

            ZStack {
                if model.zoom == .days {
                    VStack(spacing: 0) {
                        weekdayRow
                        grid
                    }
                    .transition(zoomTransition)
                } else {
                    periodGrid
                        .id(model.zoom)
                        .transition(zoomTransition)
                }
            }
            // Keep the same height at every zoom level so the popup doesn't jump.
            .frame(height: weekdayRowHeight + CGFloat(model.gridRows) * cellHeight, alignment: .top)
            .clipped()
            .padding(.horizontal, horizontalPadding)
            .padding(.bottom, 12)

            Divider()

            footer
                .padding(.horizontal, horizontalPadding + 4)
                .padding(.vertical, 10)
        }
        .frame(width: cellWidth * 7 + horizontalPadding * 2)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Pieces

    private var zoomTransition: AnyTransition {
        .opacity.combined(with: .scale(scale: 0.9))
    }

    private var monthHeader: some View {
        HStack(spacing: 4) {
            TitleButton(title: model.title, enabled: model.zoom.out != nil) {
                withAnimation(.easeOut(duration: 0.15)) { model.zoomOut() }
            }
            Spacer()
            if model.selected != model.today || model.zoom != .days {
                Button("Today") {
                    withAnimation(.easeOut(duration: 0.15)) { model.goToToday() }
                }
                    .buttonStyle(.borderless)
                    .font(.system(size: 12))
                    .padding(.trailing, 6)
                    .help("Go to today (T)")
            }
            Button { model.move(pages: -1) } label: {
                Image(systemName: "chevron.up").frame(width: 24, height: 22)
            }
            .buttonStyle(.borderless)
            .help("Previous (Page Up)")
            Button { model.move(pages: 1) } label: {
                Image(systemName: "chevron.down").frame(width: 24, height: 22)
            }
            .buttonStyle(.borderless)
            .help("Next (Page Down)")
        }
    }

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            let weekend = model.weekendColumns
            ForEach(Array(model.weekdaySymbols.enumerated()), id: \.offset) { index, symbol in
                Text(symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(weekend[index] ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.secondary))
                    .frame(width: cellWidth, height: weekdayRowHeight)
            }
        }
    }

    /// Months of a year, years of a decade or decades of a century.
    private var periodGrid: some View {
        let columns = CalendarModel.periodColumns
        let cells = model.periodCells
        let rows = (cells.count + columns - 1) / columns
        let height = (weekdayRowHeight + CGFloat(model.gridRows) * cellHeight) / CGFloat(rows)
        return VStack(spacing: 0) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(cells[(row * columns)..<min((row + 1) * columns, cells.count)]) { cell in
                        PeriodCellView(cell: cell,
                                       width: cellWidth * 7 / CGFloat(columns),
                                       height: height) {
                            withAnimation(.easeOut(duration: 0.15)) { model.open(cell) }
                        }
                    }
                }
            }
        }
    }

    private var grid: some View {
        VStack(spacing: 0) {
            ForEach(model.weeks, id: \.first) { week in
                HStack(spacing: 0) {
                    ForEach(week, id: \.self) { date in
                        DayCell(
                            day: model.dayNumber(date),
                            inMonth: model.isInDisplayedMonth(date),
                            isWeekend: model.isWeekend(date),
                            isToday: date == model.today,
                            isSelected: date == model.selected
                        ) {
                            model.select(date)
                        }
                        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            Text(model.selected.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
                .font(.system(size: 12, weight: .medium))
            Spacer()
            Text("\(model.relativeDescription) · Week \(model.weekNumber)")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Clock

private struct ClockHeader: View {
    let onDateTap: () -> Void

    var body: some View {
        // Start the schedule on a whole second so the clock ticks in step.
        let start = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.down))
        TimelineView(.periodic(from: start, by: 1)) { context in
            VStack(alignment: .leading, spacing: 2) {
                Text(context.date.formatted(date: .omitted, time: .standard))
                    .font(.system(size: 38, weight: .light))
                    .monospacedDigit()
                Button(action: onDateTap) {
                    Text(context.date.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Go to today")
            }
        }
    }
}

// MARK: - Header title

/// The month/year title; clicking it zooms out a level.
private struct TitleButton: View {
    let title: String
    let enabled: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(hovering && enabled ? Color.primary.opacity(0.08) : .clear)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .padding(.leading, -6)
        .onHover { hovering = $0 }
        .help(enabled ? "Zoom out (Esc to go back)" : "")
    }
}

// MARK: - Period cell (month / year / decade)

private struct PeriodCellView: View {
    let cell: PeriodCell
    let width: CGFloat
    let height: CGFloat
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Text(cell.label)
            .font(.system(size: 14, weight: cell.isCurrent ? .semibold : .regular))
            .monospacedDigit()
            .foregroundStyle(cell.isCurrent ? Color.white
                             : cell.inRange ? Color.primary : Color.secondary.opacity(0.45))
            .frame(width: width - 6, height: height - 6)
            .background {
                RoundedRectangle(cornerRadius: 8)
                    .fill(cell.isCurrent ? Color.accentColor
                          : hovering ? Color.primary.opacity(0.08) : .clear)
            }
            .overlay {
                if cell.isSelected {
                    if cell.isCurrent {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5)
                            .padding(3)
                    } else {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.accentColor, lineWidth: 2)
                    }
                }
            }
            .frame(width: width, height: height)
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .onHover { hovering = $0 }
            .accessibilityLabel(cell.label)
            .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Day cell

private struct DayCell: View {
    let day: Int
    let inMonth: Bool
    let isWeekend: Bool
    let isToday: Bool
    let isSelected: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Text("\(day)")
            .font(.system(size: 14, weight: isToday ? .semibold : .regular))
            .monospacedDigit()
            .foregroundStyle(textColor)
            .frame(width: cellWidth - 4, height: cellHeight - 4)
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(fillColor)
            }
            .overlay {
                if isSelected {
                    if isToday {
                        // Selected and today: inner ring on the filled square.
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5)
                            .padding(3)
                    } else {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(Color.accentColor, lineWidth: 2)
                    }
                }
            }
            .frame(width: cellWidth, height: cellHeight)
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .onHover { hovering = $0 }
    }

    private var textColor: Color {
        if isToday { return .white }
        return inMonth ? .primary : Color.secondary.opacity(0.45)
    }

    private var fillColor: Color {
        if isToday { return .accentColor }
        if hovering { return Color.primary.opacity(0.08) }
        // Weekends get a faint wash, fainter still on spill-over days.
        if isWeekend { return Color.primary.opacity(inMonth ? 0.045 : 0.025) }
        return .clear
    }
}
