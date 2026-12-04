import AppKit
import Defaults
import SwiftUI

/// 设置页「版本与更新」区块：复用共享协调器的状态，保持原有卡片风格。
struct AppUpdateSettingsSection: View {
  @ObservedObject private var model = AppUpdateCoordinator.shared
  @Default(.updateCheckFrequency) private var frequency

  private var trust: UpdateTrust? {
    switch model.state {
    case .updateAvailable(let trust), .noDigest(let trust), .verified(let trust):
      return trust
    default:
      return nil
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      SettingsRow(title: "当前版本") {
        Text(AppUpdateCoordinator.installedVersion.displayString)
          .font(.system(size: 13, weight: .semibold).monospacedDigit())
          .foregroundStyle(.primary)
      }

      SettingsRow(title: "自动检查") {
        Picker("", selection: $frequency) {
          ForEach(AppUpdateCheckFrequency.allCases, id: \.self) { option in
            Text(option.displayName).tag(option)
          }
        }
        .pickerStyle(.menu)
        .frame(maxWidth: 150)
        .onChange(of: frequency) { _, _ in
          model.scheduleAutomaticCheck()
        }
      }

      if let trust {
        SettingsRow(title: "最新版本") {
          Text(trust.tag)
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .foregroundStyle(.primary)
        }

        let displayNotes = ReleaseNotesFormatter.plainText(from: trust.notes)
        if !displayNotes.isEmpty {
          VStack(alignment: .leading, spacing: 4) {
            Text("更新说明")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.secondary)
            Text(displayNotes)
              .font(.caption)
              .foregroundStyle(.primary)
              .fixedSize(horizontal: false, vertical: true)
              .textSelection(.enabled)
          }
          .padding(.vertical, 4)
        }
      }

      SettingsRowDivider()

      HStack(spacing: 8) {
        Button {
          Task { await model.checkForUpdates(manual: true) }
        } label: {
          if model.isChecking {
            HStack(spacing: 6) {
              ProgressView().controlSize(.small)
              Text("正在检查…")
            }
          } else {
            Label("检查更新", systemImage: "arrow.triangle.2.circlepath")
          }
        }
        .buttonStyle(LearningPrimaryCTAButtonStyle(cornerRadius: 8))
        .disabled(model.isChecking || model.isDownloading || model.isInstalling)

        if case .updateAvailable = model.state {
          Button {
            Task { await model.installUpdate() }
          } label: {
            if model.isInstalling {
              HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("安装中…")
              }
            } else {
              Label("自动安装", systemImage: "arrow.down.circle.fill")
            }
          }
          .buttonStyle(LearningPrimaryCTAButtonStyle(cornerRadius: 8))
          .disabled(model.isChecking || model.isDownloading || model.isInstalling)

          Button {
            Task { await model.downloadAndVerify() }
          } label: {
            if model.isDownloading {
              HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("下载校验中…")
              }
            } else {
              Label("下载并校验", systemImage: "square.and.arrow.down.on.square")
            }
          }
          .buttonStyle(LearningGlassPillButtonStyle())
          .disabled(model.isChecking || model.isDownloading || model.isInstalling)
        }

        Button("打开 Release 页面") {
          model.openReleasePage()
        }
        .buttonStyle(LearningGlassPillButtonStyle())

        Spacer(minLength: 0)
      }
      .padding(.vertical, 4)

      if let url = model.downloadedFileURL {
        HStack(spacing: 8) {
          Label(url.lastPathComponent, systemImage: "doc.zipper")
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
          Spacer(minLength: 4)
          Button("在 Finder 中定位") {
            model.revealDownloadedFile()
          }
          .buttonStyle(.link)
          .font(.caption)
        }
      }

      Label(model.statusMessage, systemImage: statusIcon)
        .font(.caption)
        .foregroundStyle(statusColor)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private var statusIcon: String {
    switch model.state {
    case .verified: return "checkmark.shield.fill"
    case .shaMismatch: return "exclamationmark.shield.fill"
    case .checkFailed, .downloadFailed, .installFailed, .notWritable, .rateLimited:
      return "exclamationmark.triangle.fill"
    case .updateAvailable, .noDigest, .downloading, .installing:
      return "arrow.down.circle.fill"
    case .upToDate: return "checkmark.circle.fill"
    case .installedNewer: return "info.circle.fill"
    case .idle, .checking: return "clock.circle"
    }
  }

  private var statusColor: Color {
    switch model.state {
    case .verified: return Color(red: 0.34, green: 0.72, blue: 0.52)
    case .shaMismatch, .checkFailed, .downloadFailed, .installFailed, .notWritable, .rateLimited:
      return LearningTheme.coral
    case .installedNewer: return LearningTheme.amber
    case .updateAvailable, .noDigest, .downloading, .installing:
      return LearningTheme.sectionAccent(for: visualStyle)
    case .idle, .checking, .upToDate: return .secondary
    }
  }

  @Environment(\.learningVisualStyle) private var visualStyle
}
