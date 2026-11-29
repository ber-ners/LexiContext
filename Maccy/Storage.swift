import CryptoKit
import Defaults
import Foundation
import IOKit
import Observation
import OSLog
import Security
import SQLite3
import SwiftData

private let storageLogger = Logger(
  subsystem: Bundle.main.bundleIdentifier ?? "com.lexicontext.app",
  category: "Storage"
)

// MARK: - Phase 3: Keychain API Key Storage

/// API Key 持久化抽象协议，便于测试注入内存实现。
protocol APIKeyStoring: Sendable {
  func readKey() -> String?
  func saveKey(_ key: String) throws
  func deleteKey() throws
}

enum KeychainAPIKeyStoreError: LocalizedError {
  case osStatus(OSStatus)

  var errorDescription: String? {
    switch self {
    case .osStatus(let status):
      return "Keychain operation failed with status \(status)"
    }
  }
}

/// 基于 macOS 钥匙串（`kSecClassGenericPassword`）的安全存储实现。
struct KeychainAPIKeyStore: APIKeyStoring {
  private static let interactionLock = NSLock()

  let service: String
  let account: String

  init(
    service: String = Bundle.main.bundleIdentifier ?? "com.lexicontext.app",
    account: String = "deepseek_api_key"
  ) {
    self.service = service
    self.account = account
  }

  func readKey() -> String? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne
    ]
    var item: CFTypeRef?
    let status = Self.withoutUserInteraction {
      SecItemCopyMatching(query as CFDictionary, &item)
    }
    guard status == errSecSuccess, let data = item as? Data else {
      return nil
    }
    let decoded = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    return decoded?.isEmpty == true ? nil : decoded
  }

  func saveKey(_ key: String) throws {
    let data = Data(key.utf8)
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account
    ]
    let updateAttributes: [String: Any] = [
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    ]

    let status = Self.withoutUserInteraction {
      let updateStatus = SecItemUpdate(query as CFDictionary, updateAttributes as CFDictionary)
      guard updateStatus == errSecItemNotFound else { return updateStatus }

      var addQuery = query
      addQuery[kSecValueData as String] = data
      addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      return SecItemAdd(addQuery as CFDictionary, nil)
    }
    guard status == errSecSuccess else {
      throw KeychainAPIKeyStoreError.osStatus(status)
    }
  }

  func deleteKey() throws {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account
    ]
    let status = Self.withoutUserInteraction {
      SecItemDelete(query as CFDictionary)
    }
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw KeychainAPIKeyStoreError.osStatus(status)
    }
  }

  private static func withoutUserInteraction(_ operation: () -> OSStatus) -> OSStatus {
    // Existing credentials live in the file-based keychain. Its interaction setting is process-wide.
    interactionLock.lock()
    defer { interactionLock.unlock() }

    var previousSetting: DarwinBoolean = false
    let readStatus = SecKeychainGetUserInteractionAllowed(&previousSetting)
    guard readStatus == errSecSuccess else { return readStatus }

    let disableStatus = SecKeychainSetUserInteractionAllowed(false)
    guard disableStatus == errSecSuccess else { return disableStatus }
    defer { SecKeychainSetUserInteractionAllowed(previousSetting.boolValue) }

    return operation()
  }
}

/// 供单元测试与预览使用的内存 API Key 存储实现。
final class InMemoryAPIKeyStore: APIKeyStoring, @unchecked Sendable {
  private let lock = NSLock()
  private var storedValue: String?

  init(initialKey: String? = nil) {
    self.storedValue = initialKey
  }

  func readKey() -> String? {
    lock.lock()
    defer { lock.unlock() }
    return storedValue
  }

  func saveKey(_ key: String) throws {
    lock.lock()
    defer { lock.unlock() }
    storedValue = key
  }

  func deleteKey() throws {
    lock.lock()
    defer { lock.unlock() }
    storedValue = nil
  }
}

/// DeepSeek API Key 管理器：使用 macOS 钥匙串安全持久化，并在首次启动时自动迁移旧版加密文件或明文 UserDefaults。
@MainActor
@Observable
final class DeepSeekAPIKeyStore {
  static let shared = DeepSeekAPIKeyStore()

  private let store: any APIKeyStoring
  private var cachedKey: String

  var apiKey: String {
    get { cachedKey }
    set {
      guard newValue != cachedKey else { return }
      cachedKey = newValue
      persistKey(newValue)
    }
  }

  var hasConfiguredKey: Bool {
    !cachedKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  private convenience init() {
    let service = Bundle.main.bundleIdentifier ?? "com.lexicontext.app"
    let appSupportDir = URL.applicationSupportDirectory.appending(path: "LexiContext", directoryHint: .isDirectory)
    let legacyFileURL = appSupportDir.appending(path: ".deepseek_api_key")

    #if DEBUG
    if AppDelegate.isTesting || Storage.isPreview {
      self.init(
        store: InMemoryAPIKeyStore(),
        legacyEncryptedFileURL: nil,
        legacyService: service,
        legacyUserDefaultsReader: { "" },
        legacyUserDefaultsClearer: {}
      )
      return
    }
    #endif

    self.init(
      store: KeychainAPIKeyStore(service: service, account: "deepseek_api_key"),
      legacyEncryptedFileURL: legacyFileURL,
      legacyService: service,
      legacyUserDefaultsReader: { Defaults[.deepSeekAPIKey] },
      legacyUserDefaultsClearer: { Defaults[.deepSeekAPIKey] = "" }
    )
  }

  init(
    store: any APIKeyStoring,
    legacyEncryptedFileURL: URL? = nil,
    legacyService: String = Bundle.main.bundleIdentifier ?? "com.lexicontext.app",
    legacyUserDefaultsReader: (() -> String)? = nil,
    legacyUserDefaultsClearer: (() -> Void)? = nil
  ) {
    self.store = store
    self.cachedKey = ""

    // 1. 优先从 Keychain 读取
    if let keychainKey = store.readKey()?.trimmingCharacters(in: .whitespacesAndNewlines),
       !keychainKey.isEmpty {
      self.cachedKey = keychainKey
      if let reader = legacyUserDefaultsReader, !reader().isEmpty {
        legacyUserDefaultsClearer?()
      }
      if let legacyURL = legacyEncryptedFileURL, FileManager.default.fileExists(atPath: legacyURL.path) {
        try? FileManager.default.removeItem(at: legacyURL)
      }
      return
    }

    // 2. 迁移旧版 ~/.deepseek_api_key 混淆文件：先解密写入 Keychain，确认写入成功后再删除旧文件
    if let legacyURL = legacyEncryptedFileURL,
       let migratedFromFile = Self.readLegacyObfuscatedKey(from: legacyURL, service: legacyService),
       !migratedFromFile.isEmpty {
      self.cachedKey = migratedFromFile
      do {
        try store.saveKey(migratedFromFile)
        if store.readKey() == migratedFromFile {
          try? FileManager.default.removeItem(at: legacyURL)
          if let reader = legacyUserDefaultsReader, !reader().isEmpty {
            legacyUserDefaultsClearer?()
          }
          storageLogger.info("Migrated DeepSeek API key from legacy file to Keychain.")
        }
      } catch {
        storageLogger.error("Failed to migrate legacy API key file to Keychain: \(error.localizedDescription, privacy: .public)")
      }
      return
    }

    // 3. 兼容旧版 UserDefaults 明文迁移并清除
    if let reader = legacyUserDefaultsReader {
      let legacy = reader().trimmingCharacters(in: .whitespacesAndNewlines)
      if !legacy.isEmpty {
        self.cachedKey = legacy
        do {
          try store.saveKey(legacy)
          if store.readKey() == legacy {
            legacyUserDefaultsClearer?()
          }
        } catch {
          storageLogger.error("Failed to migrate UserDefaults API key to Keychain: \(error.localizedDescription, privacy: .public)")
        }
      }
    }
  }

  private func persistKey(_ value: String) {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    do {
      if trimmed.isEmpty {
        try store.deleteKey()
      } else {
        try store.saveKey(trimmed)
      }
    } catch {
      storageLogger.error("Failed to persist DeepSeek API key in Keychain: \(error.localizedDescription, privacy: .public)")
    }
  }

  /// 仅供旧版文件迁移与迁移测试使用的遗留 AES-GCM 解密器。
  static func readLegacyObfuscatedKey(from url: URL, service: String) -> String? {
    guard let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
    do {
      let key = deriveLegacyDeviceKey(service: service)
      let box = try AES.GCM.SealedBox(combined: data)
      let decrypted = try AES.GCM.open(box, using: key)
      return String(data: decrypted, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    } catch {
      storageLogger.error("Failed to decrypt legacy DeepSeek API key file: \(error.localizedDescription, privacy: .public)")
      return nil
    }
  }

  /// 仅供单元测试构造旧版 `.deepseek_api_key` 迁移样本使用。
  static func writeLegacyObfuscatedKey(_ plainKey: String, to url: URL, service: String) throws {
    let dir = url.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let key = deriveLegacyDeviceKey(service: service)
    let sealed = try AES.GCM.seal(Data(plainKey.utf8), using: key)
    guard let combined = sealed.combined else { return }
    try combined.write(to: url, options: [.atomic])
  }

  private static func deriveLegacyDeviceKey(service: String) -> SymmetricKey {
    let hardwareUUID = platformUUID() ?? NSUserName()
    let material = "LexiContext.APIKey.v1|\(service)|\(hardwareUUID)"
    let digest = SHA256.hash(data: Data(material.utf8))
    return SymmetricKey(data: digest)
  }

  private static func platformUUID() -> String? {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
    guard service != 0 else { return nil }
    defer { IOObjectRelease(service) }
    guard let uuid = IORegistryEntryCreateCFProperty(
      service,
      kIOPlatformUUIDKey as CFString,
      kCFAllocatorDefault,
      0
    )?.takeRetainedValue() as? String else {
      return nil
    }
    return uuid
  }
}

// MARK: - Phase 2: Versioned SwiftData Storage & Safe Recovery

enum DatabaseOpenErrorCategory: Equatable, Sendable {
  case migrationOrSchemaIncompatible
  case corruptedFile
  case transientIO
}

struct DatabaseBackupInfo: Identifiable, Hashable, Sendable {
  let url: URL
  let fileName: String
  let createdAt: Date
  let sizeBytes: Int64

  var id: String { url.path }

  var formattedSize: String {
    ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
  }
}

@MainActor
final class Storage {
  static let shared = Storage()
  nonisolated static var isPreview: Bool {
    ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
  }

  static let pendingRestoreMarkerFileName = ".pending_restore_backup"
  static let maxCorruptedBackupsToKeep = 3

  let container: ModelContainer
  var context: ModelContext { container.mainContext }
  let lexiconStore: LexiconStore

  let dataDirectoryURL: URL
  let learningDatabaseURL: URL
  let lexiconDatabaseURL: URL
  let databaseRecoveryWarning: String?
  let isUsingInMemoryFallback: Bool

  var size: String {
    let total = Self.sqliteBundleSize(at: learningDatabaseURL) + Self.sqliteBundleSize(at: lexiconDatabaseURL)
    guard total > 0 else { return "0 KB" }
    return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
  }

  private convenience init() {
    let directory = URL.applicationSupportDirectory.appending(path: "LexiContext", directoryHint: .isDirectory)
    #if DEBUG
    self.init(directory: directory, inMemory: AppDelegate.isTesting || Self.isPreview)
    #else
    self.init(directory: directory)
    #endif
  }

  init(
    directory: URL,
    inMemory: Bool = false,
    schema: Schema = Schema(versionedSchema: LearningSchemaV1.self),
    migrationPlan: (any SchemaMigrationPlan.Type)? = LearningMigrationPlan.self
  ) {
    self.dataDirectoryURL = directory
    let learningURL = directory.appending(path: "Learning.sqlite")
    let lexiconURL = directory.appending(path: "Lexicon.sqlite")
    self.learningDatabaseURL = learningURL
    self.lexiconDatabaseURL = lexiconURL

    if inMemory {
      (container, lexiconStore) = Self.makeInMemoryStores(schema: schema)
      databaseRecoveryWarning = nil
      isUsingInMemoryFallback = false
      return
    }

    var didOpenLearningContainer = false
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      Self.applyPendingRestoreIfNeeded(in: directory, learningURL: learningURL)

      let config = ModelConfiguration(schema: schema, url: learningURL)
      let persistentContainer: ModelContainer
      if let migrationPlan {
        persistentContainer = try ModelContainer(
          for: schema,
          migrationPlan: migrationPlan,
          configurations: [config]
        )
      } else {
        persistentContainer = try ModelContainer(for: schema, configurations: [config])
      }
      didOpenLearningContainer = true
      let persistentLexicon = try LexiconStore(databaseURL: lexiconURL)
      container = persistentContainer
      lexiconStore = persistentLexicon
      databaseRecoveryWarning = nil
      isUsingInMemoryFallback = false
    } catch {
      if didOpenLearningContainer {
        storageLogger.error("Failed to open Lexicon.sqlite at \(lexiconURL.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
        (container, lexiconStore) = Self.makeInMemoryStores(schema: schema)
        databaseRecoveryWarning = "词库索引无法打开，原文件已保留在 \(lexiconURL.path)。当前已切换为临时内存模式。"
        isUsingInMemoryFallback = true
        return
      }
      let category = Self.classifyDatabaseOpenError(error, databaseURL: learningURL)
      switch category {
      case .migrationOrSchemaIncompatible:
        storageLogger.fault(
          "Database schema/migration incompatibility at \(learningURL.path, privacy: .public): \(error.localizedDescription, privacy: .public)"
        )
        // 严禁移动、重命名或删除原库，切至内存只读/临时模式并明确告知路径
        (container, lexiconStore) = Self.makeInMemoryStores(schema: schema)
        databaseRecoveryWarning = "数据库版本不兼容，原数据已保留在 \(learningURL.path)。当前已切换为内存模式，本次更改不会保存。"
        isUsingInMemoryFallback = true

      case .corruptedFile:
        storageLogger.fault(
          "Corrupted SQLite database detected at \(learningURL.path, privacy: .public): \(error.localizedDescription, privacy: .public)"
        )
        // 复制备份（不移动原文件引用语义），保留最近 3 份，再重建空库
        let backupURL = Self.copyCorruptedSQLiteBundle(
          at: learningURL,
          keepLatest: Self.maxCorruptedBackupsToKeep
        )
        Self.removeSQLiteBundleFiles(at: learningURL)
        do {
          let config = ModelConfiguration(schema: schema, url: learningURL)
          let rebuiltContainer: ModelContainer
          if let migrationPlan {
            rebuiltContainer = try ModelContainer(
              for: schema,
              migrationPlan: migrationPlan,
              configurations: [config]
            )
          } else {
            rebuiltContainer = try ModelContainer(for: schema, configurations: [config])
          }
          let persistentLexicon = try LexiconStore(databaseURL: lexiconURL)
          container = rebuiltContainer
          lexiconStore = persistentLexicon
          let backupHint = backupURL.map { "原文件已复制备份至 \($0.lastPathComponent)" } ?? "已尝试备份原文件"
          databaseRecoveryWarning = "检测到本地学习库文件损坏，已重建空库（\(backupHint)）。可在「设置 → 复习与数据」中查看或恢复备份。"
          isUsingInMemoryFallback = false
        } catch {
          storageLogger.fault("Failed to rebuild Learning.sqlite after corruption: \(error.localizedDescription, privacy: .public)")
          (container, lexiconStore) = Self.makeInMemoryStores(schema: schema)
          databaseRecoveryWarning = "本地学习库损坏且重建失败，已切换为临时内存模式。原文件备份保留在 \(directory.path)。"
          isUsingInMemoryFallback = true
        }

      case .transientIO:
        storageLogger.error("Failed to open LexiContext databases: \(error.localizedDescription, privacy: .public)")
        (container, lexiconStore) = Self.makeInMemoryStores(schema: schema)
        databaseRecoveryWarning = "暂时无法打开本地数据库，原数据已保留在 \(learningURL.path)。本次更改不会保存，请退出后重新打开 LexiContext。"
        isUsingInMemoryFallback = true
      }
    }
  }

  // MARK: - Backup Listing & Scheduled Restore

  func listCorruptedBackups() -> [DatabaseBackupInfo] {
    Self.listBackups(in: dataDirectoryURL)
  }

  static func listBackups(in directory: URL) -> [DatabaseBackupInfo] {
    guard let entries = try? FileManager.default.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: [.contentModificationDateKey, .creationDateKey, .fileSizeKey],
      options: [.skipsHiddenFiles]
    ) else {
      return []
    }

    return entries
      .filter { url in
        let name = url.lastPathComponent
        let isBackupBase = name.hasPrefix("Learning.sqlite.corrupted-") || name.hasPrefix("Learning.sqlite.pre-restore-")
        let isSidecar = name.hasSuffix("-wal") || name.hasSuffix("-shm")
        return isBackupBase && !isSidecar
      }
      .map { url in
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .creationDateKey])
        let date = values?.contentModificationDate ?? values?.creationDate ?? .distantPast
        let size = sqliteBundleSize(at: url)
        return DatabaseBackupInfo(url: url, fileName: url.lastPathComponent, createdAt: date, sizeBytes: size)
      }
      .sorted { $0.createdAt > $1.createdAt }
  }

  var pendingRestoreBackupName: String? {
    let markerURL = dataDirectoryURL.appending(path: Self.pendingRestoreMarkerFileName)
    guard let raw = try? String(contentsOf: markerURL, encoding: .utf8) else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  func scheduleRestoreFromBackup(_ backupURL: URL) throws {
    guard FileManager.default.fileExists(atPath: backupURL.path) else {
      throw CocoaError(.fileNoSuchFile)
    }
    let markerURL = dataDirectoryURL.appending(path: Self.pendingRestoreMarkerFileName)
    try backupURL.lastPathComponent.write(to: markerURL, atomically: true, encoding: .utf8)
  }

  func cancelScheduledRestore() {
    let markerURL = dataDirectoryURL.appending(path: Self.pendingRestoreMarkerFileName)
    try? FileManager.default.removeItem(at: markerURL)
  }

  /// 下次启动打开数据库前执行挂起的恢复：先自动备份当前库，再复制目标备份覆盖当前库。
  static func applyPendingRestoreIfNeeded(in directory: URL, learningURL: URL) {
    let markerURL = directory.appending(path: pendingRestoreMarkerFileName)
    guard let rawName = try? String(contentsOf: markerURL, encoding: .utf8) else { return }
    let backupName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
    defer { try? FileManager.default.removeItem(at: markerURL) }
    guard !backupName.isEmpty else { return }

    let backupURL = directory.appending(path: backupName)
    guard FileManager.default.fileExists(atPath: backupURL.path) else {
      storageLogger.error("Scheduled restore backup not found: \(backupURL.path, privacy: .public)")
      return
    }

    // 替换前自动备份当前库
    if FileManager.default.fileExists(atPath: learningURL.path) {
      let timestamp = backupTimestampString()
      let preRestoreURL = directory.appending(path: "Learning.sqlite.pre-restore-\(timestamp)")
      copySQLiteBundle(from: learningURL, to: preRestoreURL)
    }

    removeSQLiteBundleFiles(at: learningURL)
    copySQLiteBundle(from: backupURL, to: learningURL)
    storageLogger.info("Restored Learning.sqlite from backup \(backupName, privacy: .public).")
  }

  // MARK: - Error Classification & Corruption Backup Helpers

  static func classifyDatabaseOpenError(_ error: Error, databaseURL: URL) -> DatabaseOpenErrorCategory {
    let nsError = error as NSError
    let combinedMessage = describeErrorChain(nsError).lowercased()

    // 1. 优先识别 CoreData / SwiftData 迁移或 Schema 不兼容错误
    let migrationErrorCodes: Set<Int> = [
      134020, 134100, 134110, 134120, 134130, 134140, 134150, 134160, 134170, 134180, 134190
    ]
    if containsErrorCode(nsError, in: migrationErrorCodes)
      || combinedMessage.contains("migration")
      || combinedMessage.contains("incompatible")
      || combinedMessage.contains("model configuration")
      || combinedMessage.contains("version hash")
      || combinedMessage.contains("schema") {
      return .migrationOrSchemaIncompatible
    }

    // 2. 识别真正的 SQLite 文件损坏
    if combinedMessage.contains("malformed")
      || combinedMessage.contains("corrupt")
      || combinedMessage.contains("not a database")
      || combinedMessage.contains("file is encrypted")
      || isSQLiteFileCorrupted(at: databaseURL) {
      return .corruptedFile
    }

    return .transientIO
  }

  /// 用原生 SQLite 只读方式执行 `PRAGMA quick_check`，判断文件是否真正损坏。
  static func isSQLiteFileCorrupted(at url: URL) -> Bool {
    guard FileManager.default.fileExists(atPath: url.path) else { return false }
    let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    guard fileSize > 0 else { return false }

    var db: OpaquePointer?
    let openStatus = sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil)
    defer {
      if let db { sqlite3_close(db) }
    }
    if openStatus == SQLITE_CORRUPT || openStatus == SQLITE_NOTADB {
      return true
    }
    guard openStatus == SQLITE_OK, let db else {
      return false
    }

    var stmt: OpaquePointer?
    let prepStatus = sqlite3_prepare_v2(db, "PRAGMA quick_check(1);", -1, &stmt, nil)
    defer {
      if let stmt { sqlite3_finalize(stmt) }
    }
    if prepStatus == SQLITE_CORRUPT || prepStatus == SQLITE_NOTADB {
      return true
    }
    guard prepStatus == SQLITE_OK, let stmt else {
      return false
    }
    let stepStatus = sqlite3_step(stmt)
    if stepStatus == SQLITE_CORRUPT || stepStatus == SQLITE_NOTADB {
      return true
    }
    if stepStatus == SQLITE_ROW, let cStr = sqlite3_column_text(stmt, 0) {
      let result = String(cString: cStr).lowercased()
      return result != "ok"
    }
    return false
  }

  /// 复制（而非移动）损坏的 SQLite 文件组，并仅保留最近 `keepLatest` 份 `.corrupted-*` 备份。
  @discardableResult
  static func copyCorruptedSQLiteBundle(at baseURL: URL, keepLatest: Int = 3) -> URL? {
    guard FileManager.default.fileExists(atPath: baseURL.path) else { return nil }
    let directory = baseURL.deletingLastPathComponent()
    let timestamp = backupTimestampString()
    let backupURL = directory.appending(path: "\(baseURL.lastPathComponent).corrupted-\(timestamp)")
    copySQLiteBundle(from: baseURL, to: backupURL)
    pruneCorruptedBackups(in: directory, baseFileName: baseURL.lastPathComponent, keepLatest: keepLatest)
    return FileManager.default.fileExists(atPath: backupURL.path) ? backupURL : nil
  }

  private static func pruneCorruptedBackups(in directory: URL, baseFileName: String, keepLatest: Int) {
    let prefix = "\(baseFileName).corrupted-"
    guard let entries = try? FileManager.default.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: [.contentModificationDateKey, .creationDateKey],
      options: [.skipsHiddenFiles]
    ) else { return }

    let corruptedBases = entries
      .filter { url in
        let name = url.lastPathComponent
        return name.hasPrefix(prefix) && !name.hasSuffix("-wal") && !name.hasSuffix("-shm")
      }
      .sorted { lhs, rhs in
        let lDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        let rDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        if lDate != rDate {
          return lDate > rDate
        }
        return lhs.lastPathComponent > rhs.lastPathComponent
      }

    if corruptedBases.count > keepLatest {
      for oldBackup in corruptedBases.dropFirst(keepLatest) {
        removeSQLiteBundleFiles(at: oldBackup)
      }
    }
  }

  private static func copySQLiteBundle(from sourceBaseURL: URL, to destBaseURL: URL) {
    let fm = FileManager.default
    let now = Date.now
    let suffixes = ["", "-wal", "-shm"]
    for suffix in suffixes {
      let src = URL(fileURLWithPath: sourceBaseURL.path + suffix)
      let dst = URL(fileURLWithPath: destBaseURL.path + suffix)
      guard fm.fileExists(atPath: src.path) else { continue }
      try? fm.removeItem(at: dst)
      try? fm.copyItem(at: src, to: dst)
      try? fm.setAttributes([.modificationDate: now], ofItemAtPath: dst.path)
    }
  }

  private static func removeSQLiteBundleFiles(at baseURL: URL) {
    let fm = FileManager.default
    for suffix in ["", "-wal", "-shm"] {
      let target = URL(fileURLWithPath: baseURL.path + suffix)
      if fm.fileExists(atPath: target.path) {
        try? fm.removeItem(at: target)
      }
    }
  }

  private static func backupTimestampString() -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
    return formatter.string(from: .now)
  }

  private static func describeErrorChain(_ error: NSError) -> String {
    var parts = [error.domain, "\(error.code)", error.localizedDescription]
    if let reason = error.localizedFailureReason { parts.append(reason) }
    if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
      parts.append(describeErrorChain(underlying))
    }
    return parts.joined(separator: " | ")
  }

  private static func containsErrorCode(_ error: NSError, in codes: Set<Int>) -> Bool {
    if codes.contains(error.code) { return true }
    if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
      return containsErrorCode(underlying, in: codes)
    }
    return false
  }

  private static func makeInMemoryStores(schema: Schema) -> (ModelContainer, LexiconStore) {
    do {
      let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
      let container = try ModelContainer(for: schema, configurations: [config])
      return (container, try LexiconStore(inMemory: true))
    } catch {
      fatalError("Cannot initialize temporary LexiContext databases: \(error.localizedDescription)")
    }
  }

  private static func sqliteBundleSize(at baseURL: URL) -> Int64 {
    let urls = [
      baseURL,
      URL(fileURLWithPath: baseURL.path + "-wal"),
      URL(fileURLWithPath: baseURL.path + "-shm")
    ]
    return urls.reduce(Int64(0)) { partial, url in
      let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
      return partial + Int64(size)
    }
  }
}
