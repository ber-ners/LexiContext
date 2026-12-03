import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

// MARK: - Date Picker Popover

struct VocabularyDatePickerPopover: View {
  let selectedDay: Date
  let activeDays: [ActiveVocabularyDay]
  let onSelectDay: (Date) -> Void

  @Environment(\.learningVisualStyle) var visualStyle
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State var displayedMonth: Date
  @State var hoveredDay: Date? = nil

  let weekdaySymbols = [NSLocalizedString("d", comment: ""), NSLocalizedString("Mon", comment: ""), NSLocalizedString("Tue", comment: ""), NSLocalizedString("Wed", comment: ""), NSLocalizedString("Thu", comment: ""), NSLocalizedString("Fri", comment: ""), NSLocalizedString("Sat", comment: "")]
  let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

  init(
    selectedDay: Date,
    activeDays: [ActiveVocabularyDay],
    onSelectDay: @escaping (Date) -> Void
  ) {
    self.selectedDay = selectedDay
    self.activeDays = activeDays
    self.onSelectDay = onSelectDay
    let cal = Calendar.current
    let comps = cal.dateComponents([.year, .month], from: selectedDay)
    self._displayedMonth = State(initialValue: cal.date(from: comps) ?? selectedDay)
  }

  var calendar: Calendar { Calendar.current }

  var todayStart: Date {
    calendar.startOfDay(for: .now)
  }

  var infoByDay: [Date: ActiveVocabularyDay] {
    Dictionary(uniqueKeysWithValues: activeDays.map { (calendar.startOfDay(for: $0.date), $0) })
  }

  static let monthTitleFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = NSLocalizedString("MMM yyyy", comment: "")
    return formatter
  }()

  var monthTitle: String {
    Self.monthTitleFormatter.string(from: displayedMonth)
  }

  var canGoNextMonth: Bool {
    guard let nextMonth = calendar.date(byAdding: .month, value: 1, to: displayedMonth) else {
      return false
    }
    return nextMonth <= todayStart
  }

  /// 当前展示月份的所有自然日（1...28/30/31），供顶部柱状图与底部网格共享联动。
  var monthDays: [Date] {
    guard let range = calendar.range(of: .day, in: .month, for: displayedMonth),
          let firstOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: displayedMonth)) else {
      return []
    }
    return range.compactMap { day in
      calendar.date(byAdding: .day, value: day - 1, to: firstOfMonth).map { calendar.startOfDay(for: $0) }
    }
  }

  var monthGridCells: [Date?] {
    guard let first = monthDays.first else { return [] }
    let firstWeekday = calendar.component(.weekday, from: first) // 1 = Sunday
    let leadingEmpty = max(0, firstWeekday - 1)
    return Array(repeating: nil, count: leadingEmpty) + monthDays.map(Optional.some)
  }

  var body: some View {
    let accent = LearningTheme.sectionAccent(for: visualStyle)
    let selectedBadgeForeground = LearningTheme.detailCanvasBackground(for: visualStyle)
    let unmatchedTint = visualStyle.isDarkCanvas
      ? LearningTheme.amber
      : Color(red: 0.55, green: 0.32, blue: 0.10)
    let dayMap = infoByDay
    let daysInMonth = monthDays
    let maxMonthCount = max(1, daysInMonth.map { dayMap[$0]?.count ?? 0 }.max() ?? 1)
    let monthTotalWords = daysInMonth.reduce(0) { $0 + (dayMap[$1]?.count ?? 0) }
    let monthActiveDaysCount = daysInMonth.filter { (dayMap[$0]?.count ?? 0) > 0 }.count

    // 当前聚焦日期（悬停优先，其次选中日），用于顶部柱状图实时联动读数
    let focusedDay: Date? = hoveredDay ?? (daysInMonth.contains(where: { calendar.isDate($0, inSameDayAs: selectedDay) }) ? selectedDay : nil)

    VStack(alignment: .leading, spacing: 12) {
      // 1. 顶部：月度迷你柱状图（与下方日历双向悬停 / 点击联动）
      VStack(alignment: .leading, spacing: 6) {
        HStack(alignment: .firstTextBaseline) {
          Spacer()

          if let focus = focusedDay {
            let info = dayMap[focus]
            let count = info?.count ?? 0
            let unmatched = info?.unmatchedCount ?? 0
            HStack(spacing: 5) {
              Text(VocabularyLibraryView.shortDayTitle(for: focus, calendar: calendar))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.primary)
              Text(String(format: "%@ words", String(describing: count)))
                .font(.caption2.weight(.medium).monospacedDigit())
                .foregroundStyle(count > 0 ? accent : .secondary)
              if unmatched > 0 {
                Text(String(format: "· %@ unmatched", String(describing: unmatched)))
                  .font(.caption2.monospacedDigit())
                  .foregroundStyle(unmatchedTint)
              }
            }
          } else {
            Text(String(format: "%@ words total · %@ days with records", String(describing: monthTotalWords), String(describing: monthActiveDaysCount)))
              .font(.caption2.monospacedDigit())
              .foregroundStyle(.tertiary)
          }
        }

        // 柱状图主体
        HStack(alignment: .bottom, spacing: 2.5) {
          ForEach(daysInMonth, id: \.self) { day in
            let info = dayMap[day]
            let count = info?.count ?? 0
            let isSelected = calendar.isDate(day, inSameDayAs: selectedDay)
            let isHovered = hoveredDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false
            let isFuture = day > todayStart
            let ratio = count > 0 ? CGFloat(count) / CGFloat(maxMonthCount) : 0
            let barHeight: CGFloat = count > 0 ? max(10, 38 * ratio) : 4
            let showBadge = (isHovered || isSelected) && count > 0

            Button {
              guard !isFuture else { return }
              onSelectDay(day)
            } label: {
              VStack(spacing: 2) {
                if showBadge {
                  Text("\(count)")
                    .font(.system(size: 8.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(isSelected ? accent : .primary)
                    .lineLimit(1)
                    .fixedSize()
                } else {
                  Color.clear.frame(height: 11)
                }

                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                  .fill(
                    isSelected
                      ? accent
                      : (isHovered
                          ? accent.opacity(0.8)
                          : (count > 0
                              ? accent.opacity(0.30)
                              : (isFuture ? Color.primary.opacity(0.035) : Color.primary.opacity(0.09))))
                  )
                  .frame(maxWidth: .infinity)
                  .frame(height: barHeight)
              }
              .frame(height: 54, alignment: .bottom)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isFuture)
            .onHover { hovering in
              withAnimation(LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion)) {
                if hovering {
                  hoveredDay = day
                } else if hoveredDay.map({ calendar.isDate($0, inSameDayAs: day) }) == true {
                  hoveredDay = nil
                }
              }
            }
            .accessibilityLabel(
              count > 0
                ? String(format: "%@ · %@ words", String(describing: VocabularyLibraryView.shortDayTitle(for: day, calendar: calendar)), String(describing: count))
                : VocabularyLibraryView.shortDayTitle(for: day, calendar: calendar)
            )
          }
        }

        // X 轴关键日期刻度
        HStack {
          Text("1d")
          Spacer()
          Text("10d")
          Spacer()
          Text("20d")
          Spacer()
          Text(String(format: "%@d", String(describing: daysInMonth.count)))
        }
        .font(.system(size: 9.5).monospacedDigit())
        .foregroundStyle(.tertiary)
      }

      Divider()
        .opacity(0.55)

      // 2. 中部：月份导航 + 7 列词数徽章日历网格（与上方柱状图双向联动）
      VStack(spacing: 8) {
        HStack(spacing: 6) {
          Text(monthTitle)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.primary)

          Spacer()

          Button {
            if let prev = calendar.date(byAdding: .month, value: -1, to: displayedMonth) {
              hoveredDay = nil
              displayedMonth = prev
            }
          } label: {
            Image(systemName: "chevron.left")
              .font(.system(size: 10.5, weight: .semibold))
              .frame(width: 24, height: 24)
              .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
          }
          .buttonStyle(.plain)
          .foregroundStyle(.secondary)
          .accessibilityLabel("Previous Month")

          Button {
            guard canGoNextMonth,
                  let next = calendar.date(byAdding: .month, value: 1, to: displayedMonth) else { return }
            hoveredDay = nil
            displayedMonth = next
          } label: {
            Image(systemName: "chevron.right")
              .font(.system(size: 10.5, weight: .semibold))
              .frame(width: 24, height: 24)
              .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
          }
          .buttonStyle(.plain)
          .foregroundStyle(canGoNextMonth ? .secondary : .quaternary)
          .disabled(!canGoNextMonth)
          .accessibilityLabel("Next Month")
        }

        LazyVGrid(columns: columns, spacing: 2) {
          ForEach(weekdaySymbols, id: \.self) { symbol in
            Text(symbol)
              .font(.system(size: 10.5, weight: .medium))
              .foregroundStyle(.tertiary)
              .frame(maxWidth: .infinity)
          }
        }

        LazyVGrid(columns: columns, spacing: 5) {
          ForEach(Array(monthGridCells.enumerated()), id: \.offset) { _, day in
            if let day {
              let dayNum = calendar.component(.day, from: day)
              let info = dayMap[day]
              let wordCount = info?.count ?? 0
              let unmatchedCount = info?.unmatchedCount ?? 0
              let isSelected = calendar.isDate(day, inSameDayAs: selectedDay)
              let isToday = calendar.isDateInToday(day)
              let isFuture = day > todayStart
              let isHovered = hoveredDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false

              Button {
                guard !isFuture else { return }
                onSelectDay(day)
              } label: {
                ZStack(alignment: .topTrailing) {
                  VStack(spacing: 3) {
                    Text("\(dayNum)")
                      .font(.system(size: 12, weight: isSelected || isToday ? .semibold : .regular).monospacedDigit())
                      .foregroundStyle(
                        isFuture
                          ? Color.primary.opacity(0.22)
                          : (isSelected || isToday ? accent : .primary)
                      )

                    if wordCount > 0 {
                      Text(String(format: "%@ words", String(describing: wordCount)))
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .foregroundStyle(isSelected ? selectedBadgeForeground : accent)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(
                          isSelected ? accent : accent.opacity(0.14),
                          in: Capsule()
                        )
                        .lineLimit(1)
                    } else {
                      Color.clear.frame(height: 13)
                    }
                  }
                  .frame(maxWidth: .infinity)
                  .frame(height: 40)
                  .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                      .fill(
                        isSelected
                          ? accent.opacity(0.11)
                          : (isHovered && !isFuture
                              ? accent.opacity(0.07)
                              : (wordCount > 0 ? Color.primary.opacity(0.025) : Color.clear))
                      )
                  )
                  .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                      .strokeBorder(
                        isSelected
                          ? accent
                          : (isHovered && !isFuture
                              ? accent.opacity(0.48)
                              : (isToday ? accent.opacity(0.35) : Color.clear)),
                        lineWidth: isSelected ? 1.4 : 1
                      )
                  )

                  // 未匹配提醒橙点
                  if unmatchedCount > 0 && !isFuture {
                    Circle()
                      .fill(unmatchedTint)
                      .frame(width: 5, height: 5)
                      .padding(4)
                  }
                }
              }
              .buttonStyle(.plain)
              .disabled(isFuture)
              .onHover { hovering in
                withAnimation(LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion)) {
                  if hovering {
                    hoveredDay = day
                  } else if hoveredDay.map({ calendar.isDate($0, inSameDayAs: day) }) == true {
                    hoveredDay = nil
                  }
                }
              }
              .accessibilityLabel(
                wordCount > 0
                  ? String(format: "%@ · %@ words", String(describing: VocabularyLibraryView.shortDayTitle(for: day, calendar: calendar)), String(describing: wordCount))
                    + (unmatchedCount > 0 ? String(format: "(%@ unmatched)", String(describing: unmatchedCount)) : "")
                  : VocabularyLibraryView.shortDayTitle(for: day, calendar: calendar)
              )
            } else {
              Color.clear
                .frame(height: 40)
            }
          }
        }
      }

    }
    .padding(14)
    .frame(width: 344)
    .onChange(of: selectedDay) { _, newDay in
      let comps = calendar.dateComponents([.year, .month], from: newDay)
      if let targetMonth = calendar.date(from: comps),
         !calendar.isDate(targetMonth, equalTo: displayedMonth, toGranularity: .month) {
        displayedMonth = targetMonth
      }
    }
  }
}

