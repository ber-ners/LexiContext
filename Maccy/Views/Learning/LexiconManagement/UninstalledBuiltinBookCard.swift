import Defaults
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 未安装的内置词库分段占位卡片（与已安装书卡统一悬停动效）

struct UninstalledBuiltinBookCard: View {
  let info: BuiltinLexiconInfo
  let isLoading: Bool
  let isDisabled: Bool
  let onInstall: () -> Void

  @Environment(\.colorScheme) var colorScheme
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State var isHovered = false

  var headerWatermark: String {
    SplitBookTheme.watermark(for: info.slug) ?? String(info.shortBadge.prefix(2)).uppercased()
  }

  var secondarySubtitle: String {
    info.name
      .replacingOccurrences(of: " (\(info.shortBadge))", with: "")
      .replacingOccurrences(of: "（\(info.shortBadge)）", with: "")
      .trimmingCharacters(in: .whitespaces)
  }

  var body: some View {
    VStack(spacing: 0) {
      ZStack {
        LearningTheme.primaryText.opacity(colorScheme == .dark ? 0.06 : 0.04)

        Text(headerWatermark)
          .font(.system(size: 76, weight: .bold, design: .rounded))
          .foregroundStyle(LearningTheme.primaryText.opacity(0.06))
          .lineLimit(1)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
          .offset(x: 6, y: 18)

        VStack {
          HStack {
            Text("未安装")
              .font(.caption2.weight(.medium))
              .foregroundStyle(LearningTheme.secondaryText)
              .padding(.horizontal, 7)
              .padding(.vertical, 2.5)
              .background(LearningTheme.glassControlFill(for: colorScheme), in: Capsule())
            Spacer()
          }
          .padding(10)
          Spacer()
        }
      }
      .frame(height: 112)
      .clipped()

      VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 2) {
          Text(info.shortBadge)
            .font(LearningFont.metricMedium)
            .foregroundStyle(LearningTheme.secondaryText)
            .lineLimit(1)
          Text(secondarySubtitle)
            .font(.caption)
            .foregroundStyle(LearningTheme.tertiaryText)
            .lineLimit(1)
        }

        Spacer(minLength: 10)

        HStack(alignment: .center) {
          Text("约 \(info.approximateWordCount.formatted()) 词")
            .font(.caption.monospacedDigit())
            .foregroundStyle(LearningTheme.tertiaryText)
          Spacer()
          if isLoading {
            ProgressView()
              .controlSize(.small)
          } else {
            Button(action: onInstall) {
              Image(systemName: "arrow.down.circle")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(LearningTheme.accent)
                .frame(width: 26, height: 26)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
            .help("安装「\(info.shortBadge)」")
            .accessibilityLabel("安装「\(info.shortBadge)」")
          }
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 12)
      .frame(height: 98, alignment: .leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background {
        ZStack {
          Rectangle().fill(.ultraThinMaterial)
          Rectangle().fill(LearningTheme.glassCardFill(for: colorScheme).opacity(0.75))
        }
      }
    }
    .clipShape(splitBookCardShape)
    .overlay(
      splitBookCardShape
        .strokeBorder(
          isHovered ? LearningTheme.accent.opacity(0.55) : LearningTheme.primaryText.opacity(0.14),
          style: StrokeStyle(lineWidth: LearningTheme.hairlineWidth, dash: [5, 4])
        )
    )
    .offset(y: isHovered ? -2 : 0)
    .animation(LearningMotion.resolve(LearningMotion.smooth, reduceMotion: reduceMotion), value: isHovered)
    .onHover { hovering in
      isHovered = hovering
    }
  }
}

