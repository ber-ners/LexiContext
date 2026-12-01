import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

// MARK: - Streamlined Left List Row (2-Line Compact Layout)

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
    if count >= 5 { return "整句 · 暂无释义" }
    if count >= 2 { return "短语 · 暂无释义" }
    return "暂无释义"
  }

  var body: some View {
    let rowShape = RoundedRectangle(cornerRadius: 10, style: .continuous)
    let selectedFill = LearningTheme.selectedListRowFill(for: visualStyle)
    let selectedBorder = LearningTheme.selectedListRowBorder(for: visualStyle)

    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .top, spacing: 6) {
        Text(vocabulary.displayWord)
          .font(.system(size: 13.5, weight: .semibold))
          .foregroundStyle(isSelected ? LearningTheme.brandWhite : LearningTheme.primaryText.opacity(0.95))
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)

        if vocabulary.isMastered {
          Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 10.5))
            .foregroundStyle(isSelected ? LearningTheme.accent : LearningTheme.sectionAccent(for: visualStyle))
            .padding(.top, 2)
            .accessibilityLabel("已掌握")
        } else if vocabulary.aiEnrichedAt != nil && trimmedMeaning != nil {
          Image(systemName: "sparkles")
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(isSelected ? LearningTheme.brandWhite.opacity(0.88) : LearningTheme.sectionAccent(for: visualStyle))
            .padding(.top, 2)
            .accessibilityLabel("DeepSeek AI 释义")
        }

        Spacer(minLength: 4)

        HStack(spacing: 4) {
          if trimmedMeaning == nil {
            Circle()
              .fill(isSelected ? LearningTheme.brandWhite.opacity(0.75) : LearningTheme.amber.opacity(0.85))
              .frame(width: 5, height: 5)
              .accessibilityLabel("待补充释义")
          }

          Text(trailingMeta)
            .font(.caption2.monospacedDigit())
            .foregroundStyle(isSelected ? LearningTheme.brandCharcoal.opacity(0.66) : LearningTheme.secondaryText)
            .lineLimit(1)
            .fixedSize()
        }
        .padding(.top, 2)
      }

      if let meaning = trimmedMeaning {
        Text(meaning.replacingOccurrences(of: "\n", with: " "))
          .font(.caption)
          .foregroundStyle(isSelected ? LearningTheme.brandCharcoal.opacity(0.76) : LearningTheme.secondaryText)
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)
      } else {
        Text(missingMeaningPlaceholder)
          .font(.caption)
          .foregroundStyle(isSelected ? LearningTheme.brandCharcoal.opacity(0.62) : LearningTheme.tertiaryText)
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
            ? LearningTheme.brandWhite.opacity(0.05)
            : LearningTheme.brandPink
        )
        .opacity(isHovered && !isSelected ? 1 : 0)

        rowShape.fill(selectedFill)
          .overlay { rowShape.strokeBorder(selectedBorder, lineWidth: 1.25) }
          .scaleEffect(isSelected || reduceMotion ? 1 : 0.975)
          .opacity(isSelected ? 1 : 0)
      }
    }
    .contentShape(rowShape)
    .animation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion), value: isSelected)
    .onHover { hovering in
      isHovered = hovering
    }
  }
}

