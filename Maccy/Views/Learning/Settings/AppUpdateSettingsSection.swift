import AppKit
import SwiftUI

/// 设置页「版本与更新」区块的状态与动作：检查 GitHub Release、下载安装包并强制校验 SHA-256。
@MainActor
final class AppUpdateViewModel: ObservableObject {
  static let installedVersion: SemanticVersion = SemanticVersion.parse(
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
  ) ?? SemanticVersion(major: 0, minor: 0, patch: 0)

  @Published private(set) var statusMessage = "尚未检查更新。"
  @Published private(set) var isChecking = false
  @Published private(set) var isDownloading = false
  @Published private(set) var release: AppRelease?
  @Published private(set) var availability: UpdateAvailability = .upToDate
  @Published private(set) var verification: AssetVerification?
  @Published private(set) var downloadedFileURL: URL?

  func checkForUpdates() async {
    guard !isChecking else { return }
    isChecking = true
    defer { isChecking = false }
    statusMessage = "正在检查更新…"

    do {
      let latest = try await AppUpdateService.fetchLatestRelease()
      let decision = UpdateAvailability.evaluate(latest: latest, installed: Self.installedVersion)
      release = latest
      availability = decision
      verification = nil
      downloadedFileURL = nil

      switch decision {
      case .updateAvailable(let available):
        statusMessage = "发现新版本 \(available.version?.displayString ?? available.tagName)，当前版本 \(Self.installedVersion.displayString)。"
      case .upToDate:
        statusMessage = "当前已是最新版本 \(Self.installedVersion.displayString)。"
      case .installedNewer:
        statusMessage = "当前版本 \(Self.installedVersion.displayString) 高于线上版本 \(latest.version?.displayString ?? latest.tagName)。"
      }
    } catch {
      statusMessage = "检查更新失败：\(error.localizedDescription)"
    }
  }

  func downloadAndVerify() async {
    guard !isDownloading,
          case .updateAvailable(let availableRelease) = availability,
          let asset = availableRelease.preferredInstallerAsset else { return }
    isDownloading = true
    defer { isDownloading = false }
    statusMessage = "正在下载 \(asset.name) 并校验摘要…"

    do {
      let data = try await AppUpdateService.download(asset)
      let manifest = try await AppUpdateService.fetchChecksumManifest(for: availableRelease)
      let result = AssetVerification.verify(assetName: asset.name, data: data, manifest: manifest)
      verification = result

      switch result {
      case .verified(let digest):
        let saved = try saveToDownloads(data, name: asset.name)
        downloadedFileURL = saved
        statusMessage = "SHA-256 校验通过（\(digest.prefix(12))…），安装包已保存到下载文件夹：\(saved.lastPathComponent)。"
      case .mismatch(let expected, let actual):
        downloadedFileURL = nil
        statusMessage = "SHA-256 校验失败：期望 \(expected.prefix(12))…，实际 \(actual.prefix(12))…。请勿安装，前往 Release 页面重新获取。"
      case .checksumUnavailable:
        let saved = try saveToDownloads(data, name: asset.name)
        downloadedFileURL = saved
        statusMessage = "该 Release 未附带 SHA256SUMS.txt，无法自动校验。已保存到下载文件夹，请前往 Release 页面核对官方摘要后再安装。"
      }
    } catch {
      statusMessage = "下载或校验失败：\(error.localizedDescription)"
    }
  }

  func openReleasePage() {
    NSWorkspace.shared.open(release?.htmlURL ?? AppUpdateService.latestReleaseURL)
  }

  func revealDownloadedFile() {
    guard let downloadedFileURL else { return }
    NSWorkspace.shared.activateFileViewerSelecting([downloadedFileURL])
  }

  private func saveToDownloads(_ data: Data, name: String) throws -> URL {
    let fileManager = FileManager.default
    let directory = try fileManager.url(
      for: .downloadsDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: true
    )
    var destination = directory.appendingPathComponent(name)
    guard fileManager.fileExists(atPath: destination.path) else {
      try data.write(to: destination, options: .atomic)
      return destination
    }

    let stem = (name as NSString).deletingPathExtension
    let ext = (name as NSString).pathExtension
    var index = 2
    while fileManager.fileExists(atPath: destination.path) {
      let candidate = ext.isEmpty ? "\(stem) \(index)" : "\(stem) \(index).\(ext)"
      destination = directory.appendingPathComponent(candidate)
      index += 1
    }
    try data.write(to: destination, options: .atomic)
    return destination
  }
}

/// 设置页内的更新检查卡片，可直接嵌入 `SettingsSectionCard`。
struct AppUpdateSettingsSection: View {
  @StateObject private var model = AppUpdateViewModel()

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      SettingsRow(title: "当前版本", subtitle: "本机安装的 RiC 版本") {
        Text(AppUpdateViewModel.installedVersion.displayString)
          .font(.system(size: 13, weight: .semibold).monospacedDigit())
          .foregroundStyle(.primary)
      }

      if let release = model.release {
        SettingsRow(
          title: "最新版本",
          subtitle: release.tagName
        ) {
          Text(release.version?.displayString ?? "未知")
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .foregroundStyle(.primary)
        }

        if let notes = release.notes, !notes.isEmpty {
          VStack(alignment: .leading, spacing: 4) {
            Text("更新说明")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.secondary)
            Text(notes)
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
          Task { await model.checkForUpdates() }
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
        .disabled(model.isChecking || model.isDownloading)

        if case .updateAvailable = model.availability {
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
          .disabled(model.isChecking || model.isDownloading)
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
    switch model.verification {
    case .some(.verified): return "checkmark.shield.fill"
    case .some(.mismatch): return "exclamationmark.shield.fill"
    case .some(.checksumUnavailable), .none:
      switch model.availability {
      case .updateAvailable: return "arrow.down.circle.fill"
      case .installedNewer: return "info.circle.fill"
      case .upToDate: return "checkmark.circle.fill"
      }
    }
  }

  private var statusColor: Color {
    switch model.verification {
    case .some(.verified): return Color(red: 0.34, green: 0.72, blue: 0.52)
    case .some(.mismatch): return LearningTheme.coral
    case .some(.checksumUnavailable), .none:
      switch model.availability {
      case .updateAvailable: return LearningTheme.sectionAccent(for: visualStyle)
      case .installedNewer: return LearningTheme.amber
      case .upToDate: return .secondary
      }
    }
  }

  @Environment(\.learningVisualStyle) private var visualStyle
}
