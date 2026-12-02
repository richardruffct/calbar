import SwiftUI

private let cellWidth: CGFloat = 40
private let cellHeight: CGFloat = 34
private let horizontalPadding: CGFloat = 14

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

            weekdayRow
                .padding(.horizontal, horizontalPadding)

            grid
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

    private var monthHeader: some View {
        HStack(spacing: 4) {
            Text(model.month.formatted(.dateTime.month(.wide).year()))
                .font(.system(size: 15, weight: .semibold))
            Spacer()
            if model.selected != model.today {
                Button("Today", action: model.goToToday)
                    .buttonStyle(.borderless)
                    .font(.system(size: 12))
                    .padding(.trailing, 6)
                    .help("Go to today (T)")
            }
            Button { model.moveMonths(-1) } label: {
                Image(systemName: "chevron.up").frame(width: 24, height: 22)
            }
            .buttonStyle(.borderless)
            .help("Previous month (Page Up)")
            Button { model.moveMonths(1) } label: {
                Image(systemName: "chevron.down").frame(width: 24, height: 22)
            }
            .buttonStyle(.borderless)
            .help("Next month (Page Down)")
        }
    }

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(model.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: cellWidth, height: 22)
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

// MARK: - Day cell

private struct DayCell: View {
    let day: Int
    let inMonth: Bool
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
        return hovering ? Color.primary.opacity(0.08) : .clear
    }
}
