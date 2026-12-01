import AppKit
import ObjectiveC.runtime
import SwiftUI

// MARK: - Unified Motion System

/// LexiContext 统一动效规范（全局收口曲线与时长，并支持系统「减弱动态效果」）。
enum LearningMotion {
  /// 所有悬停态（边框提亮、行高亮、图标显露）。
  static let hover: Animation = .easeOut(duration: 0.12)

  /// 轻快弹性交互（侧边栏选中囊、液态分段滑块、胶囊切换、面板展开收起）。
  static let snappy: Animation = .spring(duration: 0.24, bounce: 0.08)

  /// 顺滑阻尼过渡（卡片上浮、闪卡翻面与切题、进度条与进度环推进）。
  static let smooth: Animation = .spring(duration: 0.30, bounce: 0.05)

  /// 主模块切换与页面级淡入。
  static let page: Animation = .easeInOut(duration: 0.18)

  /// 结合系统无障碍设置返回最终动画；开启「减弱动态效果」时自动退化或关闭。
  static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
    reduceMotion ? nil : animation
  }
}

// MARK: - Unified Typography Scale

/// 全站语义字阶，逐步替代零散的 `.font(.system(size: ...))`。
enum LearningFont {
  static let sectionTitle: Font = .system(size: 14, weight: .semibold)
  static let wordDisplay: Font = .system(size: 32, weight: .bold, design: .rounded)
  static let metricLarge: Font = .system(size: 22, weight: .bold, design: .rounded)
  static let metricMedium: Font = .system(size: 18, weight: .bold, design: .rounded)
  static let body: Font = .body
  static let callout: Font = .callout
  static let caption: Font = .caption
  static let micro: Font = .system(size: 10, weight: .medium)
}

// MARK: - Visual Style System (Light / Dark)

/// SPAN 的两种显示模式。旧版持久化值继续兼容，但不再提供独立的玻璃主题。
nonisolated enum LearningVisualStyle: String, CaseIterable, Identifiable, Codable, Sendable {
  case darkPink = "obsidianJade"
  case auroraPinkGlass = "auroraPinkGlass"
  case integratedReading = "integratedReading"

  var id: String { rawValue }

  static let availableModes: [LearningVisualStyle] = [.integratedReading, .darkPink]

  var displayName: String {
    isDarkCanvas ? "深色模式" : "浅色模式"
  }

  var systemImage: String {
    isDarkCanvas ? "moon.fill" : "sun.max.fill"
  }

  var preferredColorScheme: ColorScheme {
    isDarkCanvas ? .dark : .light
  }

  var isDarkCanvas: Bool {
    self == .darkPink || self == .auroraPinkGlass
  }

  /// 旧版玻璃主题现统一映射为纯色深色主题。
  var isGlassAmbient: Bool { false }
}

private struct LearningVisualStyleKey: EnvironmentKey {
  static let defaultValue: LearningVisualStyle = .darkPink
}

extension EnvironmentValues {
  var learningVisualStyle: LearningVisualStyle {
    get { self[LearningVisualStyleKey.self] }
    set { self[LearningVisualStyleKey.self] = newValue }
  }
}

// MARK: - Unified Visual Tokens (Dual Style: 黑粉工作台 & 精读一体工作台)

/// LexiContext 统一视觉规范（支持「黑粉工作台」与「精读一体工作台」双风格切换）。
// MARK: - SPAN Brand Design Tokens

/// SPAN 品牌颜色与语义 Token。所有界面颜色只由三种基础色及其透明度派生。
enum LearningTheme {
  // MARK: Brand Palette

  static let brandPink = Color(red: 1.0, green: 247.0 / 255.0, blue: 250.0 / 255.0)
  static let brandWhite = Color.white
  static let brandCharcoal = Color(red: 51.0 / 255.0, green: 51.0 / 255.0, blue: 51.0 / 255.0)

  private nonisolated static let charcoalNSColor = NSColor(
    srgbRed: 51.0 / 255.0, green: 51.0 / 255.0, blue: 51.0 / 255.0, alpha: 1
  )

  private nonisolated static let whiteNSColor = NSColor.white

  /// 随系统外观切换的文字颜色：浅色 #333333，深色 #FFFFFF。
  static let primaryText = Color(nsColor: NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      ? whiteNSColor
      : charcoalNSColor
  })

  static var secondaryText: Color { primaryText.opacity(0.66) }
  static var tertiaryText: Color { primaryText.opacity(0.44) }
  static var quaternaryText: Color { primaryText.opacity(0.30) }

  private static let darkCanvas = brandCharcoal
  private static let darkSidebar = brandCharcoal
  private static let darkList = brandCharcoal
  private static let darkCard = brandCharcoal
  private static let darkControl = brandWhite.opacity(0.055)
  private static let darkControlHover = brandWhite.opacity(0.09)

  // MARK: Radius & Spacing

  static let microCornerRadius: CGFloat = 4
  static let smallCornerRadius: CGFloat = 6
  static let itemCornerRadius: CGFloat = 8
  static let cardCornerRadius: CGFloat = 12
  static let bookCornerRadius: CGFloat = 14
  static let canvasCornerRadius: CGFloat = 16

  static let cardPadding: CGFloat = 14
  static let windowInsetPadding: CGFloat = 10
  static let thinBorderWidth: CGFloat = 0.75
  static let hairlineWidth: CGFloat = 1

  // MARK: Compatibility Semantic Aliases

  /// 保留旧调用点的语义名称，统一映射至 SPAN 品牌色。
  static let accent = brandPink
  static let darkAccent = brandPink
  static let deepJade = brandCharcoal
  static let slate = brandCharcoal
  static let softBlue = brandPink
  static let amber = brandPink
  static let coral = brandPink
  static let indigo = brandPink

  static func adaptiveSlate(for colorScheme: ColorScheme) -> Color {
    colorScheme == .dark ? brandWhite : brandCharcoal
  }

  static func fsrsRatingColor(_ rating: FSRSRating) -> Color {
    brandPink
  }

  // MARK: Window & Column Surfaces

  static func sidebarBackground(for style: LearningVisualStyle) -> Color {
    style.isDarkCanvas ? darkSidebar : brandWhite
  }

  static func sidebarSeparator(for style: LearningVisualStyle) -> Color {
    primaryText.opacity(0.12)
  }

  static func sidebarAccentBar(for style: LearningVisualStyle) -> Color {
    brandPink
  }

  static func sidebarSelectedFill(for style: LearningVisualStyle) -> Color {
    brandPink
  }

  static func sidebarSelectedForeground(for style: LearningVisualStyle) -> Color {
    brandCharcoal
  }

  static func sidebarFooterPillFill(for style: LearningVisualStyle) -> Color {
    primaryText.opacity(0.055)
  }

  static func listColumnBackground(for style: LearningVisualStyle) -> Color {
    style.isDarkCanvas ? darkList : brandWhite
  }

  static func detailCanvasBackground(for style: LearningVisualStyle) -> Color {
    style.isDarkCanvas ? darkCanvas : brandWhite
  }

  static func columnSeparatorColor(for style: LearningVisualStyle) -> Color {
    primaryText.opacity(0.12)
  }

  // MARK: Brand Emphasis & Selection

  static func sectionAccent(for style: LearningVisualStyle) -> Color {
    style.isDarkCanvas ? brandPink : brandCharcoal
  }

  static func accentBadgeFill(for style: LearningVisualStyle, isHovered: Bool = false) -> Color {
    brandPink
  }

  static func accentBadgeForeground(for style: LearningVisualStyle) -> Color {
    brandCharcoal
  }

  static func accentBadgeBorder(for style: LearningVisualStyle, isHovered: Bool = false) -> Color {
    brandCharcoal.opacity(isHovered ? 0.24 : 0.16)
  }

  static func selectedListRowFill(for style: LearningVisualStyle) -> Color {
    brandPink
  }

  static func selectedListRowBorder(for style: LearningVisualStyle) -> Color {
    brandCharcoal.opacity(0.16)
  }

  // MARK: Cards & Nested Surfaces

  static func surfaceCardFill(for style: LearningVisualStyle) -> Color {
    style.isDarkCanvas ? darkCard : brandWhite
  }

  static func surfaceCardBorder(for style: LearningVisualStyle, isHovered: Bool = false) -> Color {
    primaryText.opacity(isHovered ? 0.18 : 0.11)
  }

  /// 兼容旧接口；两端同色，不产生渐变效果。
  static func cardRimGradient(for style: LearningVisualStyle, isHovered: Bool = false) -> LinearGradient {
    let border = surfaceCardBorder(for: style, isHovered: isHovered)
    return LinearGradient(colors: [border, border], startPoint: .topLeading, endPoint: .bottomTrailing)
  }

  static func nestedSurfaceFill(for style: LearningVisualStyle, isHovered: Bool = false) -> Color {
    primaryText.opacity(isHovered ? 0.075 : 0.04)
  }

  static func nestedSurfaceBorder(for style: LearningVisualStyle) -> Color {
    primaryText.opacity(0.10)
  }

  // MARK: Controls & Focus

  static func controlSurfaceFill(for style: LearningVisualStyle, isHovered: Bool = false) -> Color {
    primaryText.opacity(isHovered ? 0.075 : 0.04)
  }

  static func controlSurfaceBorder(for style: LearningVisualStyle, isFocused: Bool = false) -> Color {
    isFocused ? brandPink : primaryText.opacity(0.13)
  }

  // MARK: Legacy-Compatible Dynamic Surface Tokens

  static var surfaceBackground: Color {
    Color(nsColor: NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        ? charcoalNSColor
        : whiteNSColor
    })
  }

  static var secondarySurfaceBackground: Color {
    primaryText.opacity(0.035)
  }

  static var hairlineBorder: Color {
    primaryText.opacity(0.08)
  }

  static var subtleBorder: Color {
    primaryText.opacity(0.14)
  }

  static var hoverFill: Color {
    brandPink.opacity(0.38)
  }

  static var selectedFill: Color {
    brandPink
  }

  static var mutedText: Color {
    secondaryText
  }

  // MARK: Compatibility Surface Helpers

  static func outerAmbientGradient(for colorScheme: ColorScheme) -> LinearGradient {
    let fill = colorScheme == .dark ? brandCharcoal : brandWhite
    return LinearGradient(colors: [fill, fill], startPoint: .topLeading, endPoint: .bottomTrailing)
  }

  static func insetCanvasFill(for colorScheme: ColorScheme) -> Color {
    colorScheme == .dark ? brandCharcoal : brandWhite
  }

  static func glassCardFill(for colorScheme: ColorScheme) -> Color {
    colorScheme == .dark ? brandCharcoal : brandWhite
  }

  static func glassControlFill(for colorScheme: ColorScheme, isHovered: Bool = false) -> Color {
    primaryText.opacity(isHovered ? 0.075 : 0.04)
  }

  static func specularRimGradient(for colorScheme: ColorScheme, isHovered: Bool = false) -> LinearGradient {
    let border = primaryText.opacity(isHovered ? 0.18 : 0.11)
    return LinearGradient(colors: [border, border], startPoint: .topLeading, endPoint: .bottomTrailing)
  }

  static func cardShadowColor(for colorScheme: ColorScheme, isHovered: Bool = false) -> Color {
    .clear
  }

  static func primaryCTAFill(for colorScheme: ColorScheme, isHovered: Bool = false) -> Color {
    brandPink
  }

  static func primaryCTAForeground(for colorScheme: ColorScheme) -> Color {
    brandCharcoal
  }

  /// 0...4 热力图强度仅通过品牌粉色透明度区分。
  static func heatmapColor(level: Int) -> Color {
    heatmapColor(level: level, colorScheme: .light)
  }

  static func heatmapColor(level: Int, colorScheme: ColorScheme) -> Color {
    switch level {
    case 0:
      return primaryText.opacity(0.055)
    case 1:
      return brandPink.opacity(0.28)
    case 2:
      return brandPink.opacity(0.48)
    case 3:
      return brandPink.opacity(0.72)
    default:
      return brandPink
    }
  }
}

// MARK: - Ambient Aurora Backdrop (Legacy Compatibility)

/// 粉雾玻璃极光弥散画布背景：深炭灰石板底色叠加柔雾樱粉与淡紫冷雾径向光晕，供半透明磨砂玻璃卡片柔光透色。

extension NSScrollView {
  @MainActor
  private static var activeTileGuards = Set<ObjectIdentifier>()

  @MainActor
  private static let installNoScrollbarsOnce: Void = {
    let originalSelector = #selector(NSScrollView.tile)
    let swizzledSelector = #selector(NSScrollView.lexi_tileWithoutScrollbars)
    guard
      let originalMethod = class_getInstanceMethod(NSScrollView.self, originalSelector),
      let swizzledMethod = class_getInstanceMethod(NSScrollView.self, swizzledSelector)
    else { return }
    method_exchangeImplementations(originalMethod, swizzledMethod)
  }()

  /// 全局隐藏所有 `NSScrollView`（含 SwiftUI `List` / `ScrollView` / `Form` / `TextEditor`）的滚动条与预留轨道宽度，同时保留滚轮与触控板滚动。
  @MainActor
  static func suppressAllScrollbarsGlobally() {
    _ = installNoScrollbarsOnce
  }

  @objc private func lexi_tileWithoutScrollbars() {
    let id = ObjectIdentifier(self)
    guard !Self.activeTileGuards.contains(id) else {
      lexi_tileWithoutScrollbars()
      return
    }
    Self.activeTileGuards.insert(id)
    defer { Self.activeTileGuards.remove(id) }

    if hasVerticalScroller {
      hasVerticalScroller = false
    }
    if hasHorizontalScroller {
      hasHorizontalScroller = false
    }
    lexi_tileWithoutScrollbars()
    if hasVerticalScroller {
      hasVerticalScroller = false
    }
    if hasHorizontalScroller {
      hasHorizontalScroller = false
    }
  }
}
