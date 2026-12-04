import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

// MARK: - Streamlined Left List Row (2-Line Compact Layout)

/// 行内悬停与选中共用一条动画曲线，避免两套 timing 互相打断。
private struct VocabularyRowVisualState: Hashable {
  let selected: Bool
  let hovered: Bool
}

struct VocabularyRowView: View {
  let vocabulary: Vocabulary
  let trailingMeta: String
  let isSelected: Bool

  @Environment(\.learningVisualStyle) var visualStyle
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State var isHovered: Bool = false

  var trimmedMeaning: String? {
    let text = vocabulary.meaning?.trimmingCharacters(in: .whitespacesAndNewlines)
    return (text?.isEmpty == false) ? text : nil
  }

  var missingMeaningPlaceholder: String {
    let count = vocabulary.displayWord.split(whereSeparator: \.isWhitespace).count
    if count >= 5 { return NSLocalizedString("Full sentence · No definition yet", comment: "") }
    if count >= 2 { return NSLocalizedString("Phrase · No definition yet", comment: "") }
    return NSLocalizedString("No definition yet", comment: "")
  }

  var body: some View {
    let rowShape = RoundedRectangle(cornerRadius: 10, style: .continuous)
    let selectedFill = LearningTheme.selectedListRowFill(for: visualStyle)
    let selectedBorder = LearningTheme.selectedListRowBorder(for: visualStyle)

    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .top, spacing: 6) {
        Text(vocabulary.displayWord)
          .font(.system(size: 13.5, weight: .semibold))
          .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.95))
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)

        if vocabulary.isMastered {
          Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 10.5))
            .foregroundStyle(isSelected ? LearningTheme.accent : LearningTheme.sectionAccent(for: visualStyle))
            .padding(.top, 2)
            .accessibilityLabel("Mastered")
        } else if vocabulary.aiEnrichedAt != nil && trimmedMeaning != nil {
          Image(systemName: "sparkles")
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(isSelected ? Color.white.opacity(0.88) : LearningTheme.sectionAccent(for: visualStyle))
            .padding(.top, 2)
            .accessibilityLabel("DeepSeek AI Definition")
        }

        Spacer(minLength: 4)

        HStack(spacing: 4) {
          if trimmedMeaning == nil {
            Circle()
              .fill(isSelected ? Color.white.opacity(0.75) : LearningTheme.amber.opacity(0.85))
              .frame(width: 5, height: 5)
              .accessibilityLabel("Definition Needed")
          }

          Text(trailingMeta)
            .font(.caption2.monospacedDigit())
            .foregroundStyle(isSelected ? Color.white.opacity(0.72) : Color.primary.opacity(0.46))
            .lineLimit(1)
            .fixedSize()
        }
        .padding(.top, 2)
      }

      if let meaning = trimmedMeaning {
        Text(meaning.replacingOccurrences(of: "\n", with: " "))
          .font(.caption)
          .foregroundStyle(isSelected ? Color.white.opacity(0.84) : Color.primary.opacity(0.65))
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)
      } else {
        Text(missingMeaningPlaceholder)
          .font(.caption)
          .foregroundStyle(isSelected ? Color.white.opacity(0.68) : Color.primary.opacity(0.42))
          .lineLimit(1)
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background {
      ZStack {
        rowShape.fill(
          visualStyle.isDarkCanvas
            ? Color.white.opacity(0.05)
            : Color(red: 0.945, green: 0.957, blue: 0.976)
        )
        .opacity(isHovered && !isSelected ? 1 : 0)

        rowShape.fill(selectedFill)
          .overlay { rowShape.strokeBorder(selectedBorder, lineWidth: 1.25) }
          .scaleEffect(isSelected || reduceMotion ? 1 : 0.975)
          .opacity(isSelected ? 1 : 0)
      }
    }
    .contentShape(rowShape)
    .animation(
      LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion),
      value: VocabularyRowVisualState(selected: isSelected, hovered: isHovered)
    )
    .onHover { hovering in
      isHovered = hovering
    }
  }
}

