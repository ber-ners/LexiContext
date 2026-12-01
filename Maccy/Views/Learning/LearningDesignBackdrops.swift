import SwiftUI

/// 旧版名称保留兼容；现在只渲染纯色品牌画布，不再叠加极光或渐变。
struct AuroraPinkGlassBackground: View {
  var body: some View {
    LearningTheme.brandCharcoal
  }
}

/// 统一画布背景：浅色纯白，深色深灰。
struct LearningCanvasBackdrop: View {
  let style: LearningVisualStyle

  var body: some View {
    LearningTheme.detailCanvasBackground(for: style)
  }
}

// MARK: - Native Surface Modifiers

struct ArcGlassCardModifier: ViewModifier {
  @Environment(\.learningVisualStyle) private var visualStyle
  var cornerRadius: CGFloat = LearningTheme.cardCornerRadius
  var padding: CGFloat = LearningTheme.cardPadding
  var isHovered: Bool = false

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    content
      .padding(padding)
      .background(shape.fill(LearningTheme.surfaceCardFill(for: visualStyle)))
      .overlay(
        shape.strokeBorder(
          LearningTheme.surfaceCardBorder(for: visualStyle, isHovered: isHovered),
          lineWidth: LearningTheme.hairlineWidth
        )
      )
  }
}

struct NativeSurfaceCardModifier: ViewModifier {
  @Environment(\.learningVisualStyle) private var visualStyle
  var cornerRadius: CGFloat = LearningTheme.cardCornerRadius
  var padding: CGFloat = LearningTheme.cardPadding
  var useMaterial: Bool = false

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    content
      .padding(padding)
      .background(shape.fill(LearningTheme.surfaceCardFill(for: visualStyle)))
      .overlay(
        shape.strokeBorder(
          LearningTheme.surfaceCardBorder(for: visualStyle),
          lineWidth: LearningTheme.hairlineWidth
        )
      )
  }
}

extension View {
  /// 兼容旧调用点的卡片容器；使用纯色表面与轻边框。
  func arcGlassCard(
    cornerRadius: CGFloat = LearningTheme.cardCornerRadius,
    padding: CGFloat = LearningTheme.cardPadding,
    isHovered: Bool = false
  ) -> some View {
    modifier(
      ArcGlassCardModifier(
        cornerRadius: cornerRadius,
        padding: padding,
        isHovered: isHovered
      )
    )
  }

  /// 原生卡片表面；保留 useMaterial 参数以兼容现有调用。
  func nativeSurfaceCard(
    cornerRadius: CGFloat = LearningTheme.cardCornerRadius,
    padding: CGFloat = LearningTheme.cardPadding,
    useMaterial: Bool = false
  ) -> some View {
    modifier(
      NativeSurfaceCardModifier(
        cornerRadius: cornerRadius,
        padding: padding,
        useMaterial: useMaterial
      )
    )
  }
}
