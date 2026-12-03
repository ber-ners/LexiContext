import SwiftUI

enum SettingsV2Tab: String, CaseIterable, Identifiable {
  case general = "通用"
  case capture = "捕获"
  case learning = "学习"
  case reviewAndData = "复习与数据"

  var id: String { rawValue }
  var localizedTitle: String { NSLocalizedString(rawValue, comment: "") }

  var subtitle: String {
    switch self {
    case .general: return NSLocalizedString("Appearance, global shortcuts, macOS permissions and notification feedback", comment: "")
    case .capture: return NSLocalizedString("Capture mode, smart collection rules, app allow/block lists and content filtering", comment: "")
    case .learning: return NSLocalizedString("Study sources, today's new-word plan, word selection priority and definition services", comment: "")
    case .reviewAndData: return NSLocalizedString("FSRS review scheduling, in-app study timer, local backups and data export", comment: "")
    }
  }
}

/// 设置系统 V2 主容器：采用顶部四页独立 Tab 导航与统一克制的深色粉雾玻璃设计语言。
struct LearningSettingsView: View {
  var onStartWordbook: (() -> Void)? = nil
  var onStartReview: (() -> Void)? = nil
  var dailyReviewPlan: DailyReviewPlan? = nil
  var onRefreshDailyReview: (() -> Void)? = nil

  @Environment(\.learningVisualStyle) private var visualStyle
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var selectedTab: SettingsV2Tab = .general

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      headerBar

      Rectangle()
        .fill(LearningTheme.columnSeparatorColor(for: visualStyle))
        .frame(height: 0.75)

      Group {
        switch selectedTab {
        case .general:
          GeneralSettingsPage()
            .transition(.opacity)
        case .capture:
          CaptureSettingsPage()
            .transition(.opacity)
        case .learning:
          LearningSettingsPage(
            onStartWordbook: onStartWordbook,
            dailyReviewPlan: dailyReviewPlan
          )
          .transition(.opacity)
        case .reviewAndData:
          ReviewDataSettingsPage(
            onStartReview: onStartReview,
            dailyReviewPlan: dailyReviewPlan,
            onRefreshDailyReview: onRefreshDailyReview
          )
          .transition(.opacity)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .animation(LearningMotion.resolve(LearningMotion.page, reduceMotion: reduceMotion), value: selectedTab)
    }
    .onAppear {
      SettingsMigrationV2.migrateIfNeeded()
      onRefreshDailyReview?()
    }
    .onChange(of: selectedTab) { _, newTab in
      if newTab == .learning || newTab == .reviewAndData {
        onRefreshDailyReview?()
      }
    }
  }

  private var headerBar: some View {
    HStack(alignment: .center, spacing: 16) {
      VStack(alignment: .leading, spacing: 2) {
        Text(String(format: "Preferences · %@", selectedTab.localizedTitle))
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(.primary)
        Text(selectedTab.subtitle)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      Spacer(minLength: 12)

      LearningSegmentedControl(
        options: SettingsV2Tab.allCases,
        selection: $selectedTab,
        title: \.localizedTitle
      )
    }
    .padding(.horizontal, 24)
    .padding(.top, 18)
    .padding(.bottom, 14)
  }
}

#Preview(NSLocalizedString("Settings System V2", comment: "")) {
  LearningSettingsView()
    .frame(width: 820, height: 640)
}
