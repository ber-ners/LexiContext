import AppKit
import Defaults
import Foundation

extension AppUpdateCheckFrequency {
  var displayName: String {
    switch self {
    case .off: return "关闭（仅手动）"
    case .onLaunch: return "启动时"
    case .daily: return "每天"
    case .weekly: return "每周"
    }
  }
}

/// 检查状态与请求节奏的唯一持有者：AppDelegate 的启动检查和设置卡片共享同一份状态。
@MainActor
final class AppUpdateCoordinator: ObservableObject {
  static let shared = AppUpdateCoordinator()
  private init() {}

  enum State: Equatable {
    case idle
    case checking
    case upToDate
    case installedNewer
    case updateAvailable(UpdateTrust)
    case noDigest(UpdateTrust)
    case checkFailed(String)
    case rateLimited(until: Date)
    case downloading
    case downloadFailed(String)
    case verified(UpdateTrust)
    case shaMismatch(expected: String, actual: String)
    case installing
    case installFailed(String)
    case notWritable(String)
  }

  static let installedVersion: SemanticVersion = SemanticVersion.parse(
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
  ) ?? SemanticVersion(major: 0, minor: 0, patch: 0)

  @Published private(set) var state: State = .idle
  @Published private(set) var isChecking = false
  @Published private(set) var isDownloading = false
  @Published private(set) var isInstalling = false
  @Published private(set) var downloadedFileURL: URL?

  @Default(.updateCheckFrequency) private var checkFrequency

  private var checkTimer: Timer?
  private var didCheckThisLaunch = false
  private static let minimumAutomaticInterval: TimeInterval = 60 * 60

  var statusMessage: String {
    switch state {
    case .idle:
      return "尚未检查更新。"
    case .checking:
      return "正在检查更新…"
    case .upToDate:
      return "当前已是最新版本 \(Self.installedVersion.displayString)。"
    case .installedNewer:
      return "当前版本 \(Self.installedVersion.displayString) 高于线上版本。"
    case .updateAvailable(let trust):
      return "发现新版本 \(trust.tag)，当前版本 \(Self.installedVersion.displayString)。已获取 GitHub 校验摘要，可自动安装。"
    case .noDigest(let trust):
      return "发现新版本 \(trust.tag)，但 GitHub 未提供可信 digest，无法自动安装。请前往 Release 页面手动下载。"
    case .checkFailed(let message):
      return "检查更新失败：\(message)"
    case .rateLimited(let until):
      return "GitHub API 已被限流，请于 \(Self.timeFormatter.string(from: until)) 后重试；期间不会重复请求。"
    case .downloading:
      return "正在下载安装包并校验摘要…"
    case .downloadFailed(let message):
      return "下载失败：\(message)"
    case .verified(let trust):
      return "SHA-256 校验通过（\(trust.sha256?.prefix(12) ?? "")…），安装包已保存到下载文件夹。"
    case .shaMismatch(let expected, let actual):
      return "SHA-256 校验失败：期望 \(expected.prefix(12))…，实际 \(actual.prefix(12))…。已拒绝安装。"
    case .installing:
      return "正在安装更新并重启…"
    case .installFailed(let message):
      return "安装失败：\(message) 你可以打开下载页手动替换。"
    case .notWritable(let path):
      return "没有权限写入 \(path)，不会请求管理员密码。请打开下载页手动下载并替换。"
    }
  }

  private static let timeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.timeStyle = .short
    return formatter
  }()

  // MARK: - Scheduling

  /// 启动或用户修改频率时调用。冷却期内不排队请求，自动检查始终避开 GitHub 限流窗口。
  func scheduleAutomaticCheck() {
    checkTimer?.invalidate()
    checkTimer = nil
    guard checkFrequency != .off else { return }

    let now = Date()
    if let cooldown = Defaults[.updateCheckCooldownUntil], cooldown > now {
      schedule(at: cooldown)
      return
    }
    if checkFrequency == .onLaunch, didCheckThisLaunch { return }

    let baseInterval: TimeInterval
    switch checkFrequency {
    case .daily: baseInterval = 24 * 60 * 60
    case .weekly: baseInterval = 7 * 24 * 60 * 60
    case .onLaunch, .off: baseInterval = Self.minimumAutomaticInterval
    }
    let last = Defaults[.lastUpdateCheckDate] ?? .distantPast
    let earliest = max(last.addingTimeInterval(max(baseInterval, Self.minimumAutomaticInterval)),
                       now.addingTimeInterval(2.5))
    schedule(at: earliest)
  }

  private func schedule(at date: Date) {
    checkTimer = Timer.scheduledTimer(
      withTimeInterval: max(0, date.timeIntervalSinceNow), repeats: false
    ) { [weak self] _ in
      Task { @MainActor in
        await self?.checkForUpdates(manual: false)
        self?.scheduleAutomaticCheck()
      }
    }
  }

  // MARK: - Actions

  func checkForUpdates(manual: Bool) async {
    guard !isChecking else { return }
    if !manual, let cooldown = Defaults[.updateCheckCooldownUntil], cooldown > Date() { return }
    isChecking = true
    state = .checking
    defer { isChecking = false }

    do {
      let release = try await AppUpdateService.fetchLatestRelease()
      Defaults[.lastUpdateCheckDate] = Date()
      Defaults[.updateCheckCooldownUntil] = nil
      didCheckThisLaunch = true

      guard let trust = UpdateTrustResolver.resolve(release: release) else {
        state = .checkFailed("Release 信息无效或 tag 不安全")
        return
      }
      switch UpdateAvailability.evaluate(latest: release, installed: Self.installedVersion) {
      case .updateAvailable:
        state = trust.canAutoInstall ? .updateAvailable(trust) : .noDigest(trust)
      case .upToDate:
        state = .upToDate
      case .installedNewer:
        state = .installedNewer
      }
    } catch AppUpdateError.rateLimited(let resetDate) {
      let until = resetDate ?? Date().addingTimeInterval(60 * 60)
      Defaults[.updateCheckCooldownUntil] = until
      state = .rateLimited(until: until)
      scheduleAutomaticCheck()
    } catch {
      state = .checkFailed(error.localizedDescription)
    }
  }

  /// 手动下载并校验到「下载」文件夹，不替换正在运行的应用。
  func downloadAndVerify() async {
    guard !isDownloading,
          case .updateAvailable(let trust) = state,
          trust.canAutoInstall else { return }
    isDownloading = true
    state = .downloading
    defer { isDownloading = false }

    do {
      let downloaded = try await AppUpdateService.downloadInstaller(from: trust.downloadURL!)
      defer { try? FileManager.default.removeItem(at: downloaded) }
      let data = try Data(contentsOf: downloaded, options: .mappedIfSafe)
      guard let expected = trust.sha256 else { return }
      guard ChecksumVerifier.verify(data, matches: expected) else {
        state = .shaMismatch(
          expected: expected,
          actual: ChecksumVerifier.sha256Hex(data)
        )
        return
      }
      downloadedFileURL = try saveToDownloads(data, name: trust.assetName ?? "RiC-update.zip")
      state = .verified(trust)
    } catch {
      state = .downloadFailed(error.localizedDescription)
    }
  }

  func installUpdate() async {
    guard !isInstalling,
          case .updateAvailable(let trust) = state,
          trust.canAutoInstall else { return }
    isInstalling = true
    state = .installing
    defer { isInstalling = false }

    do {
      try await AppUpdateInstaller.install(
        downloadURL: trust.downloadURL!,
        expectedSHA256: trust.sha256!,
        assetName: trust.assetName!
      )
    } catch AppUpdateInstallError.notWritable(let path) {
      state = .notWritable(path)
    } catch {
      state = .installFailed(error.localizedDescription)
    }
  }

  func openReleasePage() {
    switch state {
    case .updateAvailable(let trust), .noDigest(let trust):
      NSWorkspace.shared.open(trust.pageURL)
    default:
      NSWorkspace.shared.open(UpdateTrustResolver.releasesPageURL)
    }
  }

  func revealDownloadedFile() {
    guard let downloadedFileURL else { return }
    NSWorkspace.shared.activateFileViewerSelecting([downloadedFileURL])
  }

  private func saveToDownloads(_ data: Data, name: String) throws -> URL {
    let fileManager = FileManager.default
    let directory = try fileManager.url(
      for: .downloadsDirectory, in: .userDomainMask, appropriateFor: nil, create: true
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
      destination = directory.appendingPathComponent(
        ext.isEmpty ? "\(stem) \(index)" : "\(stem) \(index).\(ext)"
      )
      index += 1
    }
    try data.write(to: destination, options: .atomic)
    return destination
  }
}
