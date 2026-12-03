import CryptoKit
import Foundation

// MARK: - Semantic Version

/// 轻量语义化版本：支持 `v0.2.1`、`0.3.0`、`1.2` 及 `-beta.1` 预发布后缀。
nonisolated public struct SemanticVersion: Sendable, Equatable, Comparable {
  public let major: Int
  public let minor: Int
  public let patch: Int
  public let prerelease: String?

  public init(major: Int, minor: Int = 0, patch: Int = 0, prerelease: String? = nil) {
    self.major = max(0, major)
    self.minor = max(0, minor)
    self.patch = max(0, patch)
    let trimmed = prerelease?.trimmingCharacters(in: .whitespacesAndNewlines)
    self.prerelease = (trimmed?.isEmpty == false) ? trimmed : nil
  }

  public var displayString: String {
    let base = "\(major).\(minor).\(patch)"
    return prerelease.map { "\(base)-\($0)" } ?? base
  }

  public static func parse(_ raw: String) -> SemanticVersion? {
    var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return nil }
    if text.hasPrefix("v") || text.hasPrefix("V") {
      text.removeFirst()
    }
    // 构建元数据（+build）不参与版本先后比较。
    if let plus = text.firstIndex(of: "+") {
      text = String(text[..<plus])
    }
    var prerelease: String? = nil
    if let dash = text.firstIndex(of: "-") {
      prerelease = String(text[text.index(after: dash)...])
      text = String(text[..<dash])
    }
    let parts = text.split(separator: ".", omittingEmptySubsequences: false)
    guard (1...3).contains(parts.count) else { return nil }
    let numbers = parts.compactMap { Int($0) }
    guard numbers.count == parts.count, numbers.allSatisfy({ $0 >= 0 }) else { return nil }
    return SemanticVersion(
      major: numbers[0],
      minor: numbers.count > 1 ? numbers[1] : 0,
      patch: numbers.count > 2 ? numbers[2] : 0,
      prerelease: prerelease
    )
  }

  public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
    let left = (lhs.major, lhs.minor, lhs.patch)
    let right = (rhs.major, rhs.minor, rhs.patch)
    if left != right { return left < right }
    switch (lhs.prerelease, rhs.prerelease) {
    case (nil, nil):
      return false
    case (nil, .some):
      return false // 正式版高于同版本号的预发布版
    case (.some, nil):
      return true
    case let (.some(a), .some(b)):
      return a.compare(b, options: .numeric) == .orderedAscending
    }
  }
}

// MARK: - GitHub Release Model

nonisolated public struct AppReleaseAsset: Sendable, Equatable {
  public let name: String
  public let downloadURL: URL
  public let sizeBytes: Int64?
  public let mediaType: String?

  public init(name: String, downloadURL: URL, sizeBytes: Int64? = nil, mediaType: String? = nil) {
    self.name = name
    self.downloadURL = downloadURL
    self.sizeBytes = sizeBytes
    self.mediaType = mediaType
  }
}

nonisolated public struct AppRelease: Sendable, Equatable {
  public let tagName: String
  public let version: SemanticVersion?
  public let notes: String?
  public let htmlURL: URL?
  public let publishedAt: Date?
  public let assets: [AppReleaseAsset]

  public init(
    tagName: String,
    version: SemanticVersion? = nil,
    notes: String? = nil,
    htmlURL: URL? = nil,
    publishedAt: Date? = nil,
    assets: [AppReleaseAsset] = []
  ) {
    self.tagName = tagName
    self.version = version ?? SemanticVersion.parse(tagName)
    self.notes = notes
    self.htmlURL = htmlURL
    self.publishedAt = publishedAt
    self.assets = assets
  }

  /// 发布页附带校验清单时的资源（大小写不敏感）。
  public var checksumsAsset: AppReleaseAsset? {
    assets.first { $0.name.lowercased().hasSuffix("sha256sums.txt") }
  }

  /// 可供下载的安装包，优先 .dmg，其次 .zip。
  public var preferredInstallerAsset: AppReleaseAsset? {
    let installers = assets.filter {
      let lower = $0.name.lowercased()
      return lower.hasSuffix(".dmg") || lower.hasSuffix(".zip")
    }
    return installers.first { $0.name.lowercased().hasSuffix(".dmg") } ?? installers.first
  }
}

// MARK: - Release Parsing

nonisolated public enum ReleaseParser {
  public static func parse(_ data: Data) throws -> AppRelease {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let payload: GitHubReleasePayload
    do {
      payload = try decoder.decode(GitHubReleasePayload.self, from: data)
    } catch {
      throw AppUpdateError.invalidReleasePayload(error.localizedDescription)
    }
    guard !payload.tagName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw AppUpdateError.missingTagName
    }
    let assets = payload.assets.compactMap { item -> AppReleaseAsset? in
      guard !item.name.isEmpty, let urlString = item.browserDownloadURL,
            let url = URL(string: urlString) else { return nil }
      return AppReleaseAsset(
        name: item.name,
        downloadURL: url,
        sizeBytes: item.size,
        mediaType: item.contentType
      )
    }
    let trimmedNotes = payload.body?.trimmingCharacters(in: .whitespacesAndNewlines)
    return AppRelease(
      tagName: payload.tagName,
      version: SemanticVersion.parse(payload.tagName),
      notes: (trimmedNotes?.isEmpty == false) ? trimmedNotes : nil,
      htmlURL: payload.htmlURL.flatMap(URL.init(string:)),
      publishedAt: payload.publishedAt,
      assets: assets
    )
  }
}

nonisolated private struct GitHubReleasePayload: Decodable {
  let tagName: String
  let body: String?
  let htmlURL: String?
  let publishedAt: Date?
  let assets: [GitHubAssetPayload]

  enum CodingKeys: String, CodingKey {
    case tagName = "tag_name"
    case body
    case htmlURL = "html_url"
    case publishedAt = "published_at"
    case assets
  }
}

nonisolated private struct GitHubAssetPayload: Decodable {
  let name: String
  let browserDownloadURL: String?
  let size: Int64?
  let contentType: String?

  enum CodingKeys: String, CodingKey {
    case name
    case browserDownloadURL = "browser_download_url"
    case size
    case contentType = "content_type"
  }
}

// MARK: - SHA-256 Verification

nonisolated public enum ChecksumVerifier {
  /// 返回 64 位小写十六进制摘要。
  public static func sha256Hex(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }

  public static func isValidSHA256Hex(_ value: String) -> Bool {
    guard value.count == 64 else { return false }
    return value.utf8.allSatisfy { byte in
      (byte >= 48 && byte <= 57) || (byte >= 97 && byte <= 102) || (byte >= 65 && byte <= 70)
    }
  }

  public static func verify(_ data: Data, matches expected: String) -> Bool {
    guard isValidSHA256Hex(expected) else { return false }
    return sha256Hex(data) == expected.lowercased()
  }
}

/// 解析 GNU 风格 `SHA256SUMS.txt`：`<64 位十六进制>  <文件名>`（`*` 二进制标记也可）。
nonisolated public struct SHA256ChecksumManifest: Sendable, Equatable {
  public let entries: [String: String]

  public init(entries: [String: String] = [:]) {
    self.entries = entries
  }

  public func digest(for fileName: String) -> String? {
    if let exact = entries[fileName] { return exact }
    return entries.first(where: { $0.key.caseInsensitiveCompare(fileName) == .orderedSame })?.value
  }

  public static func parse(_ text: String) -> SHA256ChecksumManifest {
    var result: [String: String] = [:]
    for rawLine in text.split(whereSeparator: \.isNewline) {
      let line = String(rawLine).trimmingCharacters(in: .whitespaces)
      guard !line.isEmpty, !line.hasPrefix("#") else { continue }
      let pieces = line.split(
        maxSplits: 1,
        omittingEmptySubsequences: false,
        whereSeparator: \.isWhitespace
      )
      guard pieces.count == 2 else { continue }
      let digest = String(pieces[0]).trimmingCharacters(in: .whitespaces)
      guard ChecksumVerifier.isValidSHA256Hex(digest) else { continue }
      var fileName = String(pieces[1]).trimmingCharacters(in: .whitespaces)
      if fileName.hasPrefix("*") { fileName.removeFirst() }
      fileName = fileName.trimmingCharacters(in: .whitespaces)
      guard !fileName.isEmpty else { continue }
      let normalizedDigest = digest.lowercased()
      result[fileName] = normalizedDigest
      if let base = fileName.split(separator: "/").last, String(base) != fileName {
        result[String(base)] = normalizedDigest
      }
    }
    return SHA256ChecksumManifest(entries: result)
  }
}

nonisolated public enum AssetVerification: Sendable, Equatable {
  case verified(digest: String)
  case checksumUnavailable
  case mismatch(expected: String, actual: String)

  /// 有校验清单则强制比对；没有清单时返回 `.checksumUnavailable`，由 UI 提示用户去 Release 页核验。
  public static func verify(
    assetName: String,
    data: Data,
    manifest: SHA256ChecksumManifest?
  ) -> AssetVerification {
    guard let expected = manifest?.digest(for: assetName) else { return .checksumUnavailable }
    let actual = ChecksumVerifier.sha256Hex(data)
    return actual == expected.lowercased()
      ? .verified(digest: actual)
      : .mismatch(expected: expected.lowercased(), actual: actual)
  }
}

// MARK: - Update Decision

nonisolated public enum UpdateAvailability: Sendable, Equatable {
  case updateAvailable(AppRelease)
  case upToDate
  case installedNewer

  /// 仅当线上版本严格高于当前版本时提示更新，避免重复提示当前或更旧版本。
  public static func evaluate(latest: AppRelease?, installed: SemanticVersion?) -> UpdateAvailability {
    guard let latest, let installed, let remote = latest.version else { return .upToDate }
    if remote > installed { return .updateAvailable(latest) }
    if remote < installed { return .installedNewer }
    return .upToDate
  }
}

// MARK: - Errors

nonisolated public enum AppUpdateError: Error, LocalizedError, Sendable {
  case invalidHTTPStatus(Int)
  case invalidReleasePayload(String)
  case missingTagName
  case noInstallerAsset
  case checksumMismatch(expected: String, actual: String)

  public var errorDescription: String? {
    switch self {
    case .invalidHTTPStatus(let code):
      return "网络请求失败（HTTP \(code)）。"
    case .invalidReleasePayload(let detail):
      return "Release 数据解析失败：\(detail)"
    case .missingTagName:
      return "Release 缺少 tag_name 字段。"
    case .noInstallerAsset:
      return "该 Release 未附带 .dmg 或 .zip 安装包。"
    case .checksumMismatch(let expected, let actual):
      return "SHA-256 校验失败：期望 \(expected)，实际 \(actual)。请勿安装该文件。"
    }
  }
}

// MARK: - Network Service

/// GitHub Releases API 与安装包下载。纯逻辑判断均在上文，便于单元测试脱离网络。
nonisolated public enum AppUpdateService {
  public static let latestReleaseURL = URL(
    string: "https://api.github.com/repos/ber-ners/LexiContext/releases/latest"
  )!

  public static func fetchLatestRelease(from url: URL = latestReleaseURL) async throws -> AppRelease {
    var request = URLRequest(url: url)
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    request.setValue("RiC-App", forHTTPHeaderField: "User-Agent")
    request.timeoutInterval = 20
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw AppUpdateError.invalidHTTPStatus(-1)
    }
    guard (200...299).contains(http.statusCode) else {
      throw AppUpdateError.invalidHTTPStatus(http.statusCode)
    }
    return try ReleaseParser.parse(data)
  }

  public static func download(_ asset: AppReleaseAsset) async throws -> Data {
    let (data, response) = try await URLSession.shared.data(from: asset.downloadURL)
    guard let http = response as? HTTPURLResponse else {
      throw AppUpdateError.invalidHTTPStatus(-1)
    }
    guard (200...299).contains(http.statusCode) else {
      throw AppUpdateError.invalidHTTPStatus(http.statusCode)
    }
    return data
  }

  public static func fetchChecksumManifest(for release: AppRelease) async throws -> SHA256ChecksumManifest? {
    guard let asset = release.checksumsAsset else { return nil }
    let data = try await download(asset)
    guard let text = String(data: data, encoding: .utf8) else {
      throw AppUpdateError.invalidReleasePayload("SHA256SUMS.txt 不是 UTF-8 文本")
    }
    return SHA256ChecksumManifest.parse(text)
  }
}
