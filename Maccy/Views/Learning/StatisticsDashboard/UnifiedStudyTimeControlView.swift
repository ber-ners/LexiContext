import Charts
import Defaults
import SwiftUI

struct UnifiedStudyTimeControlView: View {
  static let sessionTimeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "M/d HH:mm"
    return formatter
  }()

  @Environment(\.learningVisualStyle) var visualStyle
  @Environment(\.colorScheme) var colorScheme
  @State var studyTracker = StudyTimeTracker.shared
  @Default(.autoTrackInAppStudyTime) var autoTrackInAppStudyTime

  @State var showTimePanelPopover: Bool = false
  @State var manualLogMinutes: Int = 20
  @State var manualLogDate: Date = .now

  var elevatedCardBackground: Color {
    visualStyle.isGlassAmbient
      ? LearningTheme.surfaceCardFill(for: visualStyle)
      : LearningTheme.glassCardFill(for: colorScheme)
  }

  var body: some View {
    Group {
      if studyTracker.isRunning {
        HStack(spacing: 7) {
          Circle()
            .fill(studyTracker.isFocusPaused ? LearningTheme.amber : LearningTheme.accent)
            .frame(width: 7, height: 7)

          Text(studyTracker.formattedElapsed)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(LearningTheme.primaryText)

          Button {
            if studyTracker.isFocusPaused {
              studyTracker.resumeFocusTimer()
            } else {
              studyTracker.pauseFocusTimer()
            }
          } label: {
            Image(systemName: studyTracker.isFocusPaused ? "play.fill" : "pause.fill")
              .font(.system(size: 9.5, weight: .semibold))
              .foregroundStyle(LearningTheme.primaryText)
              .frame(width: 20, height: 20)
              .background(LearningTheme.primaryText.opacity(0.08), in: Circle())
          }
          .buttonStyle(.plain)

          Button {
            _ = studyTracker.stopAndSaveFocusTimer()
          } label: {
            Text("保存")
              .font(.caption.weight(.medium))
              .foregroundStyle(.white)
              .padding(.horizontal, 8)
              .padding(.vertical, 3)
              .background(LearningTheme.accent, in: Capsule())
          }
          .buttonStyle(.plain)

          Button {
            studyTracker.discardFocusTimer()
          } label: {
            Image(systemName: "xmark")
              .font(.system(size: 9.5, weight: .semibold))
              .foregroundStyle(LearningTheme.secondaryText)
          }
          .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4.5)
        .background(LearningTheme.accent.opacity(0.11), in: Capsule())
        .overlay(
          Capsule()
            .strokeBorder(LearningTheme.accent.opacity(0.30), lineWidth: 0.75)
        )
      } else {
        let isActiveNow = studyTracker.isAutoTrackingActive || studyTracker.isSilentReadingActive
        let dotColor: Color = {
          if isActiveNow { return LearningTheme.accent }
          if studyTracker.isAutoPausedForIdle { return LearningTheme.amber }
          return LearningTheme.secondaryText.opacity(0.45)
        }()

        Button {
          manualLogDate = .now
          showTimePanelPopover.toggle()
        } label: {
          HStack(spacing: 6) {
            Circle()
              .fill(dotColor)
              .frame(width: 7, height: 7)

            Text("计时与记录")
              .font(.caption.weight(.semibold))
              .foregroundStyle(LearningTheme.primaryText)

            Image(systemName: "chevron.down")
              .font(.system(size: 8.5, weight: .semibold))
              .foregroundStyle(LearningTheme.secondaryText)
          }
          .padding(.horizontal, 11)
          .padding(.vertical, 5.5)
          .background(
            isActiveNow ? LearningTheme.accent.opacity(0.10) : elevatedCardBackground,
            in: Capsule()
          )
          .overlay(
            Capsule()
              .strokeBorder(
                isActiveNow ? LearningTheme.accent.opacity(0.28) : LearningTheme.hairlineBorder,
                lineWidth: 0.75
              )
          )
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showTimePanelPopover, arrowEdge: .bottom) {
          unifiedTimePanelPopover
        }
      }
    }
    .fixedSize()
  }

  var unifiedTimePanelPopover: some View {
    let recent = studyTracker.recentSessions(limit: 12)

    return VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 8) {
        Button {
          showTimePanelPopover = false
          studyTracker.startFocusTimer()
        } label: {
          HStack(spacing: 5) {
            Image(systemName: "play.fill")
              .font(.system(size: 10))
            Text("开始专注计时")
              .font(.caption.weight(.semibold))
          }
          .foregroundStyle(.white)
          .padding(.horizontal, 10)
          .padding(.vertical, 5.5)
          .background(LearningTheme.accent, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)

        Spacer()

        Toggle("自动记录", isOn: $autoTrackInAppStudyTime)
          .toggleStyle(.switch)
          .controlSize(.mini)
          .font(.caption)
      }

      Divider().opacity(0.55)

      VStack(alignment: .leading, spacing: 8) {
        Text("补录时长")
          .font(.caption.weight(.semibold))
          .foregroundStyle(LearningTheme.secondaryText)

        HStack(spacing: 6) {
          ForEach([10, 15, 30, 60], id: \.self) { mins in
            let isSelected = manualLogMinutes == mins
            Button {
              manualLogMinutes = mins
            } label: {
              Text("\(mins) 分")
                .font(.caption.weight(isSelected ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(isSelected ? .white : LearningTheme.primaryText)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                  isSelected ? LearningTheme.slate : LearningTheme.primaryText.opacity(0.06),
                  in: Capsule()
                )
            }
            .buttonStyle(.plain)
          }

          Spacer()

          Stepper("", value: $manualLogMinutes, in: 1...300, step: 5)
            .labelsHidden()
            .controlSize(.small)
        }

        HStack(spacing: 8) {
          DatePicker(
            "",
            selection: $manualLogDate,
            in: ...Date.now,
            displayedComponents: .date
          )
          .labelsHidden()
          .controlSize(.small)

          Spacer()

          Button("添加 \(manualLogMinutes) 分钟") {
            studyTracker.logManualSession(minutes: manualLogMinutes, on: manualLogDate)
          }
          .buttonStyle(.borderedProminent)
          .controlSize(.small)
        }
      }

      Divider().opacity(0.55)

      VStack(alignment: .leading, spacing: 6) {
        Text("近期记录")
          .font(.caption.weight(.semibold))
          .foregroundStyle(LearningTheme.secondaryText)

        if recent.isEmpty {
          Text("暂无时长记录")
            .font(.caption2)
            .foregroundStyle(LearningTheme.tertiaryText)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 10)
        } else {
          ScrollView {
            VStack(spacing: 5) {
              ForEach(recent) { session in
                HStack(spacing: 8) {
                  Text(Self.sessionTimeFormatter.string(from: session.startedAt ?? session.date))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(LearningTheme.secondaryText)
                    .frame(width: 72, alignment: .leading)

                  Text(StudySessionKind.parse(session.kind).displayName)
                    .font(.caption2)
                    .foregroundStyle(LearningTheme.primaryText)
                    .lineLimit(1)

                  Spacer(minLength: 4)

                  Text(StatisticsDashboardView.formatDurationText(seconds: session.durationSeconds))
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(LearningTheme.primaryText)

                  Button {
                    studyTracker.deleteSession(id: session.id)
                  } label: {
                    Image(systemName: "trash")
                      .font(.system(size: 10))
                      .foregroundStyle(LearningTheme.secondaryText)
                  }
                  .buttonStyle(.plain)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(LearningTheme.primaryText.opacity(0.035), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
              }
            }
          }
          .frame(maxHeight: 150)
          .scrollIndicators(.hidden)
        }
      }
    }
    .padding(14)
    .frame(width: 300)
  }
}

