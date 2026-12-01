import Charts
import Defaults
import SwiftUI

struct ActivityCalendarLayout: Layout {
  let weekCount: Int

  let weekdayWidth: CGFloat = 26
  let weekdayGap: CGFloat = 9
  let monthHeight: CGFloat = 18
  let dayGap: CGFloat = 4

  var gridInset: CGFloat { weekdayWidth + weekdayGap }

  func cellSize(for width: CGFloat) -> CGFloat {
    let columnCount = max(1, weekCount)
    let gaps = CGFloat(columnCount - 1) * dayGap
    return min(24, max(0, (width - gridInset - gaps) / CGFloat(columnCount)))
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let idealWidth = gridInset + CGFloat(max(1, weekCount)) * 18 + CGFloat(max(0, weekCount - 1)) * dayGap
    let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? idealWidth
    return CGSize(width: width, height: monthHeight + 7 * cellSize(for: width) + 6 * dayGap)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let cell = cellSize(for: bounds.width)
    let rowStep = cell + dayGap
    let columnStep = max(rowStep, (bounds.width - gridInset - cell) / CGFloat(max(1, weekCount - 1)))

    for subview in subviews {
      switch subview[ActivityCalendarPosition.self] {
      case .weekday(let row):
        subview.place(
          at: CGPoint(x: bounds.minX, y: bounds.minY + monthHeight + CGFloat(row) * rowStep),
          anchor: .topLeading,
          proposal: ProposedViewSize(width: weekdayWidth, height: cell)
        )
      case .month(let column):
        subview.place(
          at: CGPoint(x: bounds.minX + gridInset + CGFloat(column) * columnStep, y: bounds.minY),
          anchor: .topLeading,
          proposal: .unspecified
        )
      case .day(let column, let row):
        subview.place(
          at: CGPoint(
            x: bounds.minX + gridInset + CGFloat(column) * columnStep,
            y: bounds.minY + monthHeight + CGFloat(row) * rowStep
          ),
          anchor: .topLeading,
          proposal: ProposedViewSize(width: cell, height: cell)
        )
      }
    }
  }
}

/// 独立更新学习时长单元格，避免整个统计页与 Swift Charts 每秒重建。
struct StudyDurationCell: View {
  let label: String
  let baseSeconds: Int
  var liveSince: Date? = nil
  var includesLiveTime = true
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State var studyTracker = StudyTimeTracker.shared

  var body: some View {
    let liveSeconds = if includesLiveTime {
      liveSince.map { studyTracker.liveUnsavedSeconds(since: $0) } ?? studyTracker.liveUnsavedSeconds
    } else {
      0
    }
    let total = baseSeconds + liveSeconds
    VStack(alignment: .leading, spacing: 4) {
      Text(label)
        .font(.caption)
        .foregroundStyle(LearningTheme.secondaryText)
      Text(StatisticsDashboardView.formatDurationText(seconds: total))
        .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
        .foregroundStyle(LearningTheme.primaryText)
        .contentTransition(.numericText())
        .animation(LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion), value: total)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
    .padding(.horizontal, 14)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// 记录「来源与词库」切日方向（非响应式引用，保证旧视图离场时也能读到最新反向/正向）。
final class SourceTransitionDirectionRef {
  var direction: Int = 0
}

struct DirectionalSlideTransition: Transition {
  let distance: CGFloat
  let reduceMotion: Bool
  let directionProvider: @MainActor () -> Int

  func body(content: Content, phase: TransitionPhase) -> some View {
    let dir = reduceMotion ? 0 : MainActor.assumeIsolated { directionProvider() }
    let sign: CGFloat = switch phase {
    case .willAppear: dir < 0 ? -1 : (dir > 0 ? 1 : 0)
    case .identity: 0
    case .didDisappear: dir < 0 ? 1 : (dir > 0 ? -1 : 0)
    }
    content
      .offset(x: sign * distance)
      .opacity(phase.isIdentity ? 1 : 0)
  }
}

struct SourceContentHeightKey: PreferenceKey {
  static let defaultValue: [Date: CGFloat] = [:]

  static func reduce(value: inout [Date: CGFloat], nextValue: () -> [Date: CGFloat]) {
    value.merge(nextValue(), uniquingKeysWith: { _, new in new })
  }
}

struct DayChevronButton: View {
  let systemImage: String
  let accessibilityLabel: String
  let isEnabled: Bool
  let action: () -> Void

  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State var isHovered = false

  var body: some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.system(size: 10, weight: .semibold))
        .frame(width: 22, height: 22)
        .background(
          LearningTheme.primaryText.opacity(isEnabled && isHovered ? 0.10 : 0.05),
          in: RoundedRectangle(cornerRadius: 5, style: .continuous)
        )
        .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
    .buttonStyle(DayChevronPressStyle(isEnabled: isEnabled, reduceMotion: reduceMotion))
    .foregroundStyle(isEnabled ? (isHovered ? LearningTheme.primaryText : LearningTheme.secondaryText) : LearningTheme.quaternaryText)
    .disabled(!isEnabled)
    .accessibilityLabel(accessibilityLabel)
    .onHover { hovering in
      withAnimation(LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion)) {
        isHovered = hovering
      }
    }
    .animation(LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion), value: isEnabled)
  }
}

struct DayChevronPressStyle: ButtonStyle {
  let isEnabled: Bool
  let reduceMotion: Bool

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(!reduceMotion && isEnabled && configuration.isPressed ? 0.92 : 1.0)
      .animation(LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion), value: configuration.isPressed)
  }
}

#if DEBUG
#Preview("学习统计中心") {
  LearningRepository.shared.seedPreviewDataIfNeeded()
  return StatisticsDashboardView()
    .frame(width: 960, height: 720)
}
#endif
