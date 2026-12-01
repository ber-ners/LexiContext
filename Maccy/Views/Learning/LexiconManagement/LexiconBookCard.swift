import Defaults
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 液态玻璃分段卡片书主题

struct SplitBookTheme {
  let top: Color
  let bottom: Color

  static func watermark(for builtinSlug: String?) -> String? {
    switch builtinSlug {
    case "cet4": return "04"
    case "cet6": return "06"
    case "ky": return "KY"
    case "ielts": return "IE"
    case "toefl": return "TF"
    case "gre": return "GR"
    case "oxford3000": return "OX"
    case "collins": return "C★"
    case "freq10k": return "10K"
    case "medical": return "MD"
    case "cs": return "CS"
    case "gk": return "GK"
    case "zk": return "ZK"
    default: return nil
    }
  }

  static func theme(for sourceId: UUID, builtinSlug: String?, colorScheme: ColorScheme) -> SplitBookTheme {
    let tint = LearningTheme.brandPink
    return SplitBookTheme(top: tint, bottom: tint)
  }
}

let splitBookCardShape = RoundedRectangle(cornerRadius: LearningTheme.bookCornerRadius, style: .continuous)

// MARK: - 已安装词库分段卡片书

struct LexiconBookCard: View {
  let index: Int
  let totalCount: Int
  let source: LexiconSource
  let builtinInfo: BuiltinLexiconInfo?
  let isDailyWordbook: Bool
  let isBusy: Bool
  let onToggle: () -> Void
  let onToggleDailyWordbook: () -> Void
  let onMovePrevious: () -> Void
  let onMoveNext: () -> Void
  let onRequestDelete: () -> Void
  let onUpdateBuiltin: () -> Void

  @Environment(\.colorScheme) var colorScheme
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State var isHovered = false

  var theme: SplitBookTheme {
    SplitBookTheme.theme(for: source.id, builtinSlug: builtinInfo?.slug, colorScheme: colorScheme)
  }

  var headerWatermark: String {
    if let watermark = SplitBookTheme.watermark(for: builtinInfo?.slug) {
      return watermark
    }
    let letters = source.name.filter { $0.isLetter || $0.isNumber }.prefix(2)
    if !letters.isEmpty { return String(letters).uppercased() }
    return String(source.resolvedFormat.displayName.prefix(2)).uppercased()
  }

  var primaryTitle: String {
    builtinInfo?.shortBadge ?? source.name
  }

  var secondarySubtitle: String? {
    guard let badge = builtinInfo?.shortBadge else { return nil }
    let cleaned = source.name
      .replacingOccurrences(of: " (\(badge))", with: "")
      .replacingOccurrences(of: "（\(badge)）", with: "")
      .trimmingCharacters(in: .whitespaces)
    return cleaned.isEmpty ? nil : cleaned
  }

  var body: some View {
    VStack(spacing: 0) {
      // 上半部分：半透明柔和渐变玻璃书封 + 隐约书脊高光 + 裁切大字水印
      ZStack {
        LearningTheme.brandPink

        // 左侧轻微书脊折光
        HStack {
          LearningTheme.brandPink.opacity(0.0)
          .frame(width: 14)
          Spacer()
        }
        .allowsHitTesting(false)

        // 裁切大字水印
        Text(headerWatermark)
          .font(.system(size: 76, weight: .bold, design: .rounded))
          .foregroundStyle(LearningTheme.brandCharcoal.opacity(0.22))
          .lineLimit(1)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
          .offset(x: 6, y: 18)
          .allowsHitTesting(false)

        // 顶部轻操作条：左侧序号，右侧悬停显露排序与删除
        VStack {
          HStack(spacing: 4) {
            if isDailyWordbook {
              Text("每日在背")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(LearningTheme.accent.opacity(0.9), in: Capsule())
            } else {
              Text("#\(index + 1)")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white.opacity(0.95))
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(LearningTheme.brandCharcoal.opacity(0.16), in: Capsule())
            }

            Spacer()

            if isHovered {
              HStack(spacing: 2) {
                if totalCount > 1 {
                  Button(action: onMovePrevious) {
                    Image(systemName: "chevron.left")
                      .font(.system(size: 10, weight: .semibold))
                      .foregroundStyle(.white)
                      .frame(width: 20, height: 20)
                  }
                  .buttonStyle(.plain)
                  .disabled(index == 0 || isBusy)
                  .opacity(index == 0 ? 0.35 : 1)
                  .accessibilityLabel("提高匹配优先级")

                  Button(action: onMoveNext) {
                    Image(systemName: "chevron.right")
                      .font(.system(size: 10, weight: .semibold))
                      .foregroundStyle(.white)
                      .frame(width: 20, height: 20)
                  }
                  .buttonStyle(.plain)
                  .disabled(index == totalCount - 1 || isBusy)
                  .opacity(index == totalCount - 1 ? 0.35 : 1)
                  .accessibilityLabel("降低匹配优先级")
                }

                Button(role: .destructive, action: onRequestDelete) {
                  Image(systemName: "trash")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .accessibilityLabel(builtinInfo != nil ? "卸载内置词库" : "删除词库")
              }
              .padding(.horizontal, 4)
              .padding(.vertical, 2)
              .background(LearningTheme.brandCharcoal.opacity(0.20), in: Capsule())
              .transition(.opacity)
            }
          }
          .padding(10)

          Spacer()
        }
      }
      .frame(height: 112)
      .clipped()
      .saturation(source.isEnabled ? 1.0 : 0.15)
      .opacity(source.isEnabled ? 1.0 : 0.72)

      // 下半部分：液态磨砂卡片区（标题 + 词数 + 内嵌开关）
      VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 2) {
          Text(primaryTitle)
            .font(LearningFont.metricMedium)
            .foregroundStyle(source.isEnabled ? LearningTheme.primaryText : LearningTheme.secondaryText)
            .lineLimit(1)

          if let secondarySubtitle {
            Text(secondarySubtitle)
              .font(.caption)
              .foregroundStyle(LearningTheme.secondaryText)
              .lineLimit(1)
          }

          if builtinInfo != nil && source.resolvedFormat != .ecdictCSV {
            Button("更新为 ECDICT 词库", action: onUpdateBuiltin)
              .buttonStyle(.link)
              .font(.caption)
              .disabled(isBusy)
          }
        }

        Spacer(minLength: 10)

        HStack(alignment: .center, spacing: 6) {
          Button(action: onToggleDailyWordbook) {
            Text(isDailyWordbook ? "取消背诵" : "每日背诵")
              .font(.caption2.weight(.medium))
          }
          .buttonStyle(LearningGlassPillButtonStyle(tint: isDailyWordbook ? LearningTheme.accent : nil))
          .disabled(isBusy)

          Spacer(minLength: 4)

          Text("\(source.entryCount.formatted())")
            .font(.caption2.monospacedDigit())
            .foregroundStyle(LearningTheme.tertiaryText)

          Toggle("", isOn: Binding(
            get: { source.isEnabled },
            set: { newValue in
              if newValue != source.isEnabled {
                onToggle()
              }
            }
          ))
          .labelsHidden()
          .toggleStyle(.switch)
          .controlSize(.mini)
          .tint(LearningTheme.accent)
          .disabled(isBusy)
          .accessibilityLabel("启用词库")
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 12)
      .frame(height: 98, alignment: .leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background {
        ZStack {
          Rectangle().fill(.regularMaterial)
          Rectangle().fill(LearningTheme.glassCardFill(for: colorScheme))
        }
      }
    }
    .clipShape(splitBookCardShape)
    .overlay(
      splitBookCardShape
        .strokeBorder(
          isDailyWordbook
            ? AnyShapeStyle(LearningTheme.accent.opacity(0.65))
            : AnyShapeStyle(LearningTheme.specularRimGradient(for: colorScheme, isHovered: isHovered)),
          lineWidth: isDailyWordbook ? 1.2 : LearningTheme.hairlineWidth
        )
    )
    .shadow(
      color: LearningTheme.cardShadowColor(for: colorScheme, isHovered: isHovered),
      radius: isHovered ? 12 : 6,
      x: 0,
      y: isHovered ? 5 : 2
    )
    .offset(y: isHovered ? -2 : 0)
    .animation(LearningMotion.resolve(LearningMotion.smooth, reduceMotion: reduceMotion), value: isHovered)
    .onHover { hovering in
      isHovered = hovering
    }
  }
}

