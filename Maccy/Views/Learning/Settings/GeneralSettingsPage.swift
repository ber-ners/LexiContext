import AppKit
import Defaults
import KeyboardShortcuts
import LaunchAtLogin
import SwiftUI

/// 设置页面 1：通用（外观与界面、全局快捷键、系统集成、通知与反馈）。
struct GeneralSettingsPage: View {
  @Environment(\.learningVisualStyle) private var currentStyle
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @Default(.learningVisualStyle) private var visualStyle
  @Default(.learningLayoutDensity) private var layoutDensity
  @Default(.silentNotificationsEnabled) private var silentNotificationsEnabled
  @Default(.captureSoundEnabled) private var captureSoundEnabled

  @State private var isAccessibilityTrusted = Accessibility.isTrusted
  @State private var permissionCheckFeedback: String? = nil
  @State private var shortcutConflictMessage: String? = nil

  var body: some View {
    SettingsPageScrollContainer {
      appearanceSection
      shortcutsSection
      systemIntegrationSection
      notificationsSection
      updateSection
    }
    .onAppear {
      isAccessibilityTrusted = Accessibility.isTrusted
      refreshShortcutConflict()
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      isAccessibilityTrusted = Accessibility.isTrusted
    }
  }

  // MARK: - A. 外观与界面

  private var appearanceSection: some View {
    SettingsSectionCard(
      NSLocalizedString("Appearance & Interface", comment: "")
    ) {
      VStack(alignment: .leading, spacing: 10) {
        Text("Appearance Theme")
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(.primary)

        HStack(spacing: 10) {
          ForEach(LearningVisualStyle.allCases) { style in
            themeCard(for: style)
          }
        }
      }
      .padding(.vertical, 8)

      SettingsRowDivider()

      SettingsRow(
        title: NSLocalizedString("Interface Layout", comment: "")
      ) {
        Picker("Interface Layout", selection: $layoutDensity) {
          ForEach(LearningLayoutDensity.allCases) { density in
            Text(density.displayName).tag(density)
          }
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .frame(width: 184)
      }
    }
  }

  private func themeCard(for style: LearningVisualStyle) -> some View {
    let isSelected = visualStyle == style
    let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
    let accent = LearningTheme.sectionAccent(for: currentStyle)

    return Button {
      withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
        visualStyle = style
      }
    } label: {
      themeSwatch(for: style)
        .frame(height: 46)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(Color.white.opacity(style.isDarkCanvas ? 0.12 : 0.18), lineWidth: 0.75)
        )
        .overlay(alignment: .topTrailing) {
          if isSelected {
            Image(systemName: "checkmark.circle.fill")
              .font(.system(size: 13))
              .foregroundStyle(accent)
              .shadow(radius: 1)
              .padding(5)
          }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
          shape.fill(
            isSelected
              ? LearningTheme.accentBadgeFill(for: currentStyle)
              : LearningTheme.nestedSurfaceFill(for: currentStyle)
          )
        )
        .overlay(
          shape.strokeBorder(
            isSelected
              ? accent.opacity(0.65)
              : LearningTheme.nestedSurfaceBorder(for: currentStyle),
            lineWidth: isSelected ? 1.25 : 0.75
          )
        )
        .contentShape(shape)
    }
    .buttonStyle(.plain)
    .help(style.displayName)
    .accessibilityLabel(style.displayName)
  }

  @ViewBuilder
  private func themeSwatch(for style: LearningVisualStyle) -> some View {
    switch style {
    case .darkPink:
      HStack(spacing: 0) {
        Color(white: 35.0 / 255).frame(width: 26)
        ZStack(alignment: .bottomTrailing) {
          Color(white: 24.0 / 255)
          Circle()
            .fill(LearningTheme.darkAccent.opacity(0.85))
            .frame(width: 10, height: 10)
            .padding(6)
        }
      }
    case .auroraPinkGlass:
      ZStack(alignment: .bottomTrailing) {
        LinearGradient(
          colors: [
            Color(red: 0.16, green: 0.13, blue: 0.19),
            Color(red: 0.28, green: 0.17, blue: 0.25),
            Color(red: 0.12, green: 0.11, blue: 0.15)
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
        RoundedRectangle(cornerRadius: 4, style: .continuous)
          .fill(Color.white.opacity(0.14))
          .frame(width: 34, height: 14)
          .padding(6)
      }
    case .integratedReading:
      HStack(spacing: 0) {
        Color(red: 0.96, green: 0.97, blue: 0.98).frame(width: 26)
        ZStack(alignment: .bottomTrailing) {
          Color.white
          Circle()
            .fill(LearningTheme.deepJade.opacity(0.88))
            .frame(width: 10, height: 10)
            .padding(6)
        }
      }
    }
  }

  // MARK: - B. 全局快捷键

  private var shortcutsSection: some View {
    SettingsSectionCard(
      NSLocalizedString("Global Shortcut", comment: "")
    ) {
      SettingsRow(
        title: NSLocalizedString("Quiet Selection Capture", comment: "")
      ) {
        KeyboardShortcuts.Recorder(for: .captureSelection) { _ in
          refreshShortcutConflict()
        }
        .frame(minWidth: 164, alignment: .trailing)
      }

      SettingsRowDivider()

      SettingsRow(
        title: NSLocalizedString("Open Main Learning Window", comment: "")
      ) {
        KeyboardShortcuts.Recorder(for: .openLearningWindow) { _ in
          refreshShortcutConflict()
        }
        .frame(minWidth: 164, alignment: .trailing)
      }

      if let shortcutConflictMessage {
        LearningBanner(kind: .warning, message: shortcutConflictMessage)
          .padding(.top, 6)
          .padding(.bottom, 4)
      }
    }
  }

  private func refreshShortcutConflict() {
    let capture = KeyboardShortcuts.getShortcut(for: .captureSelection)
    let openWindow = KeyboardShortcuts.getShortcut(for: .openLearningWindow)
    if let capture, let openWindow, capture == openWindow {
      shortcutConflictMessage = NSLocalizedString("“Quiet Selection Capture” and “Open Main Learning Window” use the same shortcut. Change one of them to avoid a conflict.", comment: "")
    } else {
      shortcutConflictMessage = nil
    }
  }

  // MARK: - C. 系统集成

  private var systemIntegrationSection: some View {
    SettingsSectionCard(
      NSLocalizedString("System Integration", comment: "")
    ) {
      SettingsRow(
        title: NSLocalizedString("macOS Accessibility Permission", comment: "")
      ) {
        HStack(spacing: 8) {
          SettingsStatusPill(
            text: isAccessibilityTrusted ? NSLocalizedString("Authorized", comment: "") : NSLocalizedString("Not Authorized", comment: ""),
            tone: isAccessibilityTrusted ? .positive : .warning,
            systemImage: isAccessibilityTrusted ? "checkmark.shield.fill" : "exclamationmark.shield.fill"
          )

          Button("Check Permission") {
            let trusted = Accessibility.isTrusted
            isAccessibilityTrusted = trusted
            permissionCheckFeedback = trusted
              ? NSLocalizedString("Check passed: Accessibility permission is active.", comment: "")
              : NSLocalizedString("Permission still not detected. Enable it in System Settings and check again.", comment: "")
          }
          .buttonStyle(LearningGlassPillButtonStyle())

          if !isAccessibilityTrusted {
            Button("Open System Settings") {
              Accessibility.openSystemSettings()
            }
            .buttonStyle(LearningPrimaryCTAButtonStyle(cornerRadius: 8))
          }
        }
      }

      if let permissionCheckFeedback {
        Text(permissionCheckFeedback)
          .font(.caption)
          .foregroundStyle(isAccessibilityTrusted ? Color(red: 0.34, green: 0.72, blue: 0.52) : LearningTheme.amber)
          .padding(.bottom, 6)
      }

      SettingsRowDivider()

      SettingsRow(
        title: NSLocalizedString("Launch at Login", comment: "")
      ) {
        LaunchAtLogin.Toggle("")
          .labelsHidden()
          .toggleStyle(.switch)
          .controlSize(.small)
      }
    }
  }

  // MARK: - D. 通知与反馈

  private var notificationsSection: some View {
    SettingsSectionCard(
      NSLocalizedString("Notifications & Feedback", comment: "")
    ) {
      SettingsToggleRow(
        title: NSLocalizedString("Capture Success Notifications", comment: ""),
        isOn: $silentNotificationsEnabled
      )

      SettingsRowDivider()

      SettingsToggleRow(
        title: NSLocalizedString("Capture Sound", comment: ""),
        isOn: $captureSoundEnabled,
        isDisabled: !silentNotificationsEnabled
      )
    }
  }

  // MARK: - E. 版本与更新

  private var updateSection: some View {
    SettingsSectionCard("版本与更新") {
      AppUpdateSettingsSection()
    }
  }
}
