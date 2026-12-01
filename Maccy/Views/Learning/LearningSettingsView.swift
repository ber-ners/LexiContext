import AppKit
import Defaults
import KeyboardShortcuts
import LaunchAtLogin
import SwiftUI

private enum LearningSettingsTab: String, CaseIterable, Identifiable {
  case general = "通用与捕获"
  case ignore = "应用与正则过滤"
  case reviewAndStorage = "复习与数据"

  var id: String { rawValue }
}

/// 偏好设置整合视图（方案 1 Arc 液态玻璃统一版）：统一顶栏 + 液态分段切换 + 透明融入玻璃画布。
struct LearningSettingsView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @Default(.capturePolicyMode) private var capturePolicyMode
  @Default(.filterCodeTokens) private var filterCodeTokens
  @Default(.captureWholeSentenceOnTier2) private var captureWholeSentenceOnTier2
  @Default(.autoExtractWordsFromPhrases) private var autoExtractWordsFromPhrases
  @Default(.silentNotificationsEnabled) private var silentNotificationsEnabled
  @Default(.captureSoundEnabled) private var captureSoundEnabled
  @Default(.dailyNewWordLimit) private var dailyNewWordLimit
  @Default(.dailyReviewLimit) private var dailyReviewLimit
  @Default(.dailyWordbookWordLimit) private var dailyWordbookWordLimit
  @Default(.dailyStudyMinutesGoal) private var dailyStudyMinutesGoal
  @Default(.autoTrackInAppStudyTime) private var autoTrackInAppStudyTime
  @Default(.autoTrackCaptureReadingTime) private var autoTrackCaptureReadingTime
  @Default(.autoStudyIdleThresholdSeconds) private var autoStudyIdleThresholdSeconds
  @Default(.clipboardCheckInterval) private var clipboardCheckInterval
  @Default(.ignoreEvents) private var ignoreEvents
  @State private var apiKeyStore = DeepSeekAPIKeyStore.shared
  @Default(.deepSeekBaseURL) private var deepSeekBaseURL
  @Default(.deepSeekModel) private var deepSeekModel
  @Default(.autoEnrichUnmatchedWithAI) private var autoEnrichUnmatchedWithAI
  @Default(.learningVisualStyle) private var visualStyle

  @State private var selectedTab: LearningSettingsTab = .general
  @State private var isAccessibilityTrusted = Accessibility.isTrusted
  @State private var isTestingDeepSeek = false
  @State private var deepSeekTestStatus: (ok: Bool, message: String)? = nil
  @State private var availableBackups: [DatabaseBackupInfo] = []
  @State private var selectedBackupId: String? = nil
  @State private var pendingRestoreName: String? = Storage.shared.pendingRestoreBackupName
  @State private var backupActionStatus: (ok: Bool, message: String)? = nil
  @State private var showRestoreConfirmAlert = false

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      LearningSegmentedControl(
        options: LearningSettingsTab.allCases,
        selection: $selectedTab,
        title: \.rawValue
      )
      .frame(maxWidth: .infinity, alignment: .trailing)
      .padding(.horizontal, 24)
      .padding(.top, 20)

      Group {
        switch selectedTab {
        case .general:
          generalTab
            .transition(.opacity)
        case .ignore:
          CaptureFilterSettingsView()
            .transition(.opacity)
        case .reviewAndStorage:
          reviewAndStorageTab
            .transition(.opacity)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .animation(LearningMotion.resolve(LearningMotion.page, reduceMotion: reduceMotion), value: selectedTab)
    }
    .scrollIndicators(.hidden)
    .onAppear {
      isAccessibilityTrusted = Accessibility.isTrusted
      refreshBackups()
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      isAccessibilityTrusted = Accessibility.isTrusted
    }
    .alert("确认在下次启动时恢复备份？", isPresented: $showRestoreConfirmAlert) {
      Button("取消", role: .cancel) {}
      Button("确认恢复", role: .destructive) {
        confirmScheduledBackupRestore()
      }
    } message: {
      if let target = selectedBackup {
        Text("下次启动 LexiContext 时，会先自动备份当前学习库，再用「\(target.fileName)」替换当前数据库。")
      }
    }
  }

  private var selectedBackup: DatabaseBackupInfo? {
    guard let selectedBackupId else { return nil }
    return availableBackups.first { $0.id == selectedBackupId }
  }

  private func refreshBackups() {
    availableBackups = Storage.shared.listCorruptedBackups()
    pendingRestoreName = Storage.shared.pendingRestoreBackupName
    if let selectedBackupId, !availableBackups.contains(where: { $0.id == selectedBackupId }) {
      self.selectedBackupId = availableBackups.first?.id
    } else if selectedBackupId == nil {
      self.selectedBackupId = availableBackups.first?.id
    }
  }

  private func confirmScheduledBackupRestore() {
    guard let target = selectedBackup else { return }
    do {
      try Storage.shared.scheduleRestoreFromBackup(target.url)
      pendingRestoreName = Storage.shared.pendingRestoreBackupName
      backupActionStatus = (true, "已预约恢复「\(target.fileName)」，重启 LexiContext 后生效（替换前将自动备份当前库）。")
    } catch {
      backupActionStatus = (false, "预约恢复失败：\(error.localizedDescription)")
    }
  }

  private var generalTab: some View {
    Form {
      Section("界面风格") {
        HStack(spacing: 12) {
          ForEach(LearningVisualStyle.availableModes) { style in
            let isSelected = visualStyle == style
            let cardShape = RoundedRectangle(cornerRadius: 10, style: .continuous)
            Button {
              withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
                visualStyle = style
              }
            } label: {
              HStack(spacing: 6) {
                Image(systemName: style.systemImage)
                  .font(.system(size: 12, weight: .semibold))
                  .foregroundStyle(isSelected ? LearningTheme.sectionAccent(for: visualStyle) : LearningTheme.secondaryText)
                Text(style.displayName)
                  .font(.subheadline.weight(.semibold))
                  .foregroundStyle(LearningTheme.primaryText)
                Spacer(minLength: 4)
                if isSelected {
                  Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(LearningTheme.sectionAccent(for: visualStyle))
                }
              }
              .padding(12)
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(
                cardShape.fill(
                  isSelected
                    ? LearningTheme.accentBadgeFill(for: visualStyle)
                    : LearningTheme.nestedSurfaceFill(for: visualStyle)
                )
              )
              .overlay(
                cardShape.strokeBorder(
                  isSelected
                    ? LearningTheme.sectionAccent(for: visualStyle).opacity(0.65)
                    : LearningTheme.nestedSurfaceBorder(for: visualStyle),
                  lineWidth: isSelected ? 1.2 : 0.75
                )
              )
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.vertical, 4)
      }

      Section("全局快捷键") {
        LabeledContent("主动静默划词捕获") {
          KeyboardShortcuts.Recorder(for: .captureSelection)
            .frame(minWidth: 160, alignment: .trailing)
        }
        LabeledContent("打开主学习窗口") {
          KeyboardShortcuts.Recorder(for: .openLearningWindow)
            .frame(minWidth: 160, alignment: .trailing)
        }
      }

      Section("系统权限与开机启动") {
        HStack(spacing: 10) {
          Label(
            isAccessibilityTrusted ? "辅助功能权限已开启" : "尚未授予辅助功能权限",
            systemImage: isAccessibilityTrusted ? "checkmark.shield.fill" : "exclamationmark.shield.fill"
          )
          .foregroundStyle(isAccessibilityTrusted ? LearningTheme.accent : LearningTheme.amber)
          Spacer()
          Button("检查权限") {
            isAccessibilityTrusted = Accessibility.isTrusted
          }
          .buttonStyle(LearningGlassPillButtonStyle())
          if !isAccessibilityTrusted {
            Button("前往系统设置") {
              Accessibility.openSystemSettings()
            }
            .buttonStyle(LearningPrimaryCTAButtonStyle(cornerRadius: 8))
          }
        }

        LaunchAtLogin.Toggle("登录 macOS 时自动启动 LexiContext")
      }

      Section("捕获策略与过滤") {
        Toggle("暂停全部静默捕获", isOn: $ignoreEvents)

        Picker("生词收录模式", selection: $capturePolicyMode) {
          ForEach(CapturePolicyMode.allCases, id: \.self) { mode in
            Text(mode.displayName).tag(mode)
          }
        }

        Toggle("自动过滤代码片段与标识符（camelCase / snake_case / ::）", isOn: $filterCodeTokens)
        Toggle("Tier 2 仅拿到整句选区时保留原句（超过 4 个单词）", isOn: $captureWholeSentenceOnTier2)
        Toggle("复制短语/长句时自动拆词入库（关闭则保留整句，手动选词收录）", isOn: $autoExtractWordsFromPhrases)

        Slider(value: $clipboardCheckInterval, in: 0.2...2.0, step: 0.1) {
          Text("剪贴板轮询间隔：\(String(format: "%.1f 秒", clipboardCheckInterval))")
            .monospacedDigit()
        }
      }

      Section("未匹配释义与 DeepSeek AI 增强") {
        LabeledContent("DeepSeek API Key（macOS 钥匙串存储）") {
          SecureField("", text: $apiKeyStore.apiKey, prompt: Text("sk-..."))
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .frame(width: 280)
            .onChange(of: apiKeyStore.apiKey) { _, _ in
              deepSeekTestStatus = nil
            }
        }

        Picker("模型", selection: $deepSeekModel) {
          Text("deepseek-chat（推荐 · 快速低成本）").tag("deepseek-chat")
          Text("deepseek-reasoner（深度推理）").tag("deepseek-reasoner")
        }
        .onChange(of: deepSeekModel) { _, _ in
          deepSeekTestStatus = nil
        }

        LabeledContent("接口地址") {
          HStack(spacing: 8) {
            TextField("", text: $deepSeekBaseURL, prompt: Text("https://api.deepseek.com"))
              .labelsHidden()
              .textFieldStyle(.roundedBorder)
              .font(.system(.callout, design: .monospaced))
              .frame(width: 280)
              .onChange(of: deepSeekBaseURL) { _, _ in
                deepSeekTestStatus = nil
              }

            if deepSeekBaseURL.trimmingCharacters(in: .whitespacesAndNewlines) != "https://api.deepseek.com" {
              Button("恢复默认") {
                deepSeekBaseURL = "https://api.deepseek.com"
                deepSeekTestStatus = nil
              }
              .buttonStyle(.link)
              .font(.caption)
            }
          }
        }

        Toggle("未匹配本地词库时自动调用 DeepSeek 生成释义", isOn: $autoEnrichUnmatchedWithAI)
          .disabled(!apiKeyStore.hasConfiguredKey)

        HStack(spacing: 10) {
          Button {
            testDeepSeekConnection()
          } label: {
            if isTestingDeepSeek {
              HStack(spacing: 6) {
                ProgressView()
                  .controlSize(.small)
                Text("正在测试连接…")
              }
            } else {
              Text("测试 DeepSeek 连接")
            }
          }
          .buttonStyle(LearningGlassPillButtonStyle())
          .disabled(isTestingDeepSeek || !apiKeyStore.hasConfiguredKey)

          if let status = deepSeekTestStatus {
            Label(status.message, systemImage: status.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
              .font(.caption)
              .foregroundStyle(status.ok ? LearningTheme.accent : LearningTheme.coral)
              .lineLimit(3)
              .fixedSize(horizontal: false, vertical: true)
          } else {
            Text("本地兜底（系统词典 + 短语逐词拆解）无需网络与 Key。")
              .font(.caption)
              .foregroundStyle(LearningTheme.secondaryText)
          }
        }
      }

      Section("静默反馈") {
        Toggle("捕获成功时发送轻量系统通知", isOn: $silentNotificationsEnabled)
        Toggle("播放极轻提示音", isOn: $captureSoundEnabled)
          .disabled(!silentNotificationsEnabled)
      }
    }
    .formStyle(.grouped)
    .scrollContentBackground(.hidden)
    .scrollIndicators(.hidden)
  }

  private func testDeepSeekConnection() {
    let config = DeepSeekEnrichmentConfiguration(
      apiKey: apiKeyStore.apiKey,
      baseURL: deepSeekBaseURL,
      model: deepSeekModel
    )
    isTestingDeepSeek = true
    deepSeekTestStatus = nil
    Task {
      let provider = DeepSeekEnrichmentProvider(configuration: config)
      do {
        _ = try await provider.testConnection()
        await MainActor.run {
          isTestingDeepSeek = false
          deepSeekTestStatus = (true, "连接成功，DeepSeek 可用")
        }
      } catch {
        await MainActor.run {
          isTestingDeepSeek = false
          deepSeekTestStatus = (false, error.localizedDescription)
        }
      }
    }
  }

  private var reviewAndStorageTab: some View {
    Form {
      Section("每日 FSRS 复习上限") {
        Stepper(value: $dailyNewWordLimit, in: 5...200, step: 5) {
          HStack {
            Text("每日新词上限")
            Spacer()
            Text("\(dailyNewWordLimit) 词")
              .foregroundStyle(LearningTheme.secondaryText)
              .monospacedDigit()
          }
        }
        Stepper(value: $dailyReviewLimit, in: 20...500, step: 10) {
          HStack {
            Text("每日复习上限")
            Spacer()
            Text("\(dailyReviewLimit) 词")
              .foregroundStyle(LearningTheme.secondaryText)
              .monospacedDigit()
          }
        }
        Stepper(
          value: Binding(
            get: { dailyWordbookWordLimit },
            set: { LearningRepository.shared.updateDailyWordbookLimit($0) }
          ),
          in: 5...200,
          step: 5
        ) {
          HStack {
            Text("每日词书词量")
            Spacer()
            Text("\(dailyWordbookWordLimit) 词")
              .foregroundStyle(LearningTheme.secondaryText)
              .monospacedDigit()
          }
        }
        Stepper(value: $dailyStudyMinutesGoal, in: 5...180, step: 5) {
          HStack {
            Text("每日学习时长目标")
            Spacer()
            Text("\(dailyStudyMinutesGoal) 分钟")
              .foregroundStyle(LearningTheme.secondaryText)
              .monospacedDigit()
          }
        }
      }

      Section("后台自动计时（无需手动点击）") {
        Toggle("自动记录应用内活跃学习时长", isOn: $autoTrackInAppStudyTime)
        Toggle("外部划词阅读自动拼接学习时长", isOn: $autoTrackCaptureReadingTime)
        Picker("无操作自动暂停阈值", selection: $autoStudyIdleThresholdSeconds) {
          Text("60 秒").tag(60)
          Text("90 秒（推荐）").tag(90)
          Text("120 秒").tag(120)
          Text("180 秒").tag(180)
        }
        .disabled(!autoTrackInAppStudyTime)
      }

      Section("本地数据存储（纯离线单机）") {
        LabeledContent("学习业务库") {
          Text(Storage.shared.learningDatabaseURL.path)
            .font(.system(.caption, design: .monospaced))
            .foregroundStyle(LearningTheme.secondaryText)
            .lineLimit(1)
            .truncationMode(.middle)
            .textSelection(.enabled)
            .frame(maxWidth: 380, alignment: .trailing)
        }
        LabeledContent("词库 SQLite 索引") {
          Text(Storage.shared.lexiconDatabaseURL.path)
            .font(.system(.caption, design: .monospaced))
            .foregroundStyle(LearningTheme.secondaryText)
            .lineLimit(1)
            .truncationMode(.middle)
            .textSelection(.enabled)
            .frame(maxWidth: 380, alignment: .trailing)
        }
        LabeledContent("本地数据库占用") {
          Text(Storage.shared.size)
            .font(.callout.monospacedDigit())
            .foregroundStyle(LearningTheme.secondaryText)
        }

        HStack(spacing: 10) {
          Button("在 Finder 中显示数据目录") {
            NSWorkspace.shared.open(Storage.shared.dataDirectoryURL)
          }
          .buttonStyle(LearningGlassPillButtonStyle())

          Button("刷新备份列表") {
            refreshBackups()
          }
          .buttonStyle(LearningGlassPillButtonStyle())
        }

        if let pendingRestoreName {
          HStack(spacing: 8) {
            Label("已预约下次启动恢复：\(pendingRestoreName)", systemImage: "arrow.uturn.backward.circle.fill")
              .font(.caption)
              .foregroundStyle(LearningTheme.amber)
            Spacer()
            Button("取消预约") {
              Storage.shared.cancelScheduledRestore()
              self.pendingRestoreName = nil
              backupActionStatus = (true, "已取消备份恢复预约。")
            }
            .buttonStyle(.link)
            .font(.caption)
          }
        }

        if availableBackups.isEmpty {
          Text("暂无可恢复的损坏/历史备份（仅在检测到数据库损坏或执行恢复前自动生成）。")
            .font(.caption)
            .foregroundStyle(LearningTheme.secondaryText)
        } else {
          Picker("从备份恢复", selection: $selectedBackupId) {
            ForEach(availableBackups) { backup in
              Text("\(backup.fileName)（\(backup.formattedSize)）").tag(Optional(backup.id))
            }
          }

          HStack(spacing: 10) {
            Button("预约下次启动恢复所选备份") {
              showRestoreConfirmAlert = true
            }
            .buttonStyle(LearningGlassPillButtonStyle())
            .disabled(selectedBackup == nil)

            if let status = backupActionStatus {
              Label(status.message, systemImage: status.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(status.ok ? LearningTheme.accent : LearningTheme.coral)
                .lineLimit(2)
            }
          }
        }
      }
    }
    .formStyle(.grouped)
    .scrollContentBackground(.hidden)
    .scrollIndicators(.hidden)
  }
}

#Preview("偏好设置") {
  LearningSettingsView()
    .frame(width: 720, height: 560)
}
