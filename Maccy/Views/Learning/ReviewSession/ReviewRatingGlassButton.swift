import Defaults
import SwiftUI

// MARK: - Tactile Frosted Glass FSRS Rating Button

struct ReviewRatingGlassButton: View {
  let rating: FSRSRating
  let intervalText: String
  let tint: Color
  let action: () -> Void

  @Environment(\.colorScheme) var colorScheme
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State var isHovered = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: LearningTheme.cardCornerRadius, style: .continuous)
    Button(action: action) {
      VStack(spacing: 3) {
        HStack(spacing: 5) {
          KeycapBadge("\(rating.rawValue)")
          Text(rating.title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(colorScheme == .dark ? tint.opacity(0.95) : .primary)
        }
        Text(intervalText)
          .font(.caption2.monospacedDigit())
          .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity)
      .padding(.vertical, 8)
      .background {
        // 静态磨砂近似：评分按钮在切卡时批量出现，实时 material + 动画投影会造成离屏合成抖动。
        ZStack {
          shape.fill(Color.white.opacity(colorScheme == .dark ? 0.08 : 0.16))
          shape.fill(tint.opacity(isHovered ? (colorScheme == .dark ? 0.26 : 0.22) : (colorScheme == .dark ? 0.16 : 0.14)))
        }
      }
      .overlay(
        shape.strokeBorder(
          tint.opacity(isHovered ? 0.52 : 0.30),
          lineWidth: LearningTheme.hairlineWidth
        )
      )
      .shadow(
        color: LearningTheme.cardShadowColor(for: colorScheme),
        radius: 2,
        x: 0,
        y: 1
      )
      .offset(y: isHovered ? -1 : 0)
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .onHover { hovering in
      withAnimation(LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion)) {
        isHovered = hovering
      }
    }
  }
}

#if DEBUG
#Preview(NSLocalizedString("Original Sentence Review", comment: "")) {
  LearningRepository.shared.seedPreviewDataIfNeeded()
  return ReviewSessionView()
    .frame(width: 780, height: 620)
}
#endif
