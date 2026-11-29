import Defaults
import Foundation
import SwiftData

/// 词库源领域仓库：管理本地词库源的注册、启停、排序、删除与内置 ECDICT 词库安装。
@MainActor
final class LexiconSourceRepository {
  private let context: ModelContext
  private let lexiconStore: LexiconStore
  private let save: () -> Void
  private let saveSilently: () -> Void
  private var builtinLexiconUpdates: Set<UUID> = []

  init(
    context: ModelContext,
    lexiconStore: LexiconStore,
    save: @escaping () -> Void,
    saveSilently: @escaping () -> Void
  ) {
    self.context = context
    self.lexiconStore = lexiconStore
    self.save = save
    self.saveSilently = saveSilently
  }

  func fetchLexiconSources() -> [LexiconSource] {
    let descriptor = FetchDescriptor<LexiconSource>(
      sortBy: [SortDescriptor(\.priority, order: .forward), SortDescriptor(\.importedAt, order: .reverse)]
    )
    return (try? context.fetch(descriptor)) ?? []
  }

  func enabledLexiconDescriptors() -> [LexiconSourceDescriptor] {
    fetchLexiconSources().map {
      LexiconSourceDescriptor(id: $0.id, name: $0.name, priority: $0.priority, isEnabled: $0.isEnabled)
    }
  }

  func registerLexiconSource(
    id: UUID,
    name: String,
    format: LexiconFormat,
    entryCount: Int
  ) -> LexiconSource {
    let existing = fetchLexiconSources()
    let nextPriority = (existing.map(\.priority).max() ?? -1) + 1
    let source = LexiconSource(
      id: id,
      name: name,
      format: format,
      priority: nextPriority,
      isEnabled: true,
      entryCount: entryCount,
      importedAt: .now
    )
    context.insert(source)
    save()
    return source
  }

  func toggleLexiconSource(_ source: LexiconSource) {
    source.isEnabled.toggle()
    save()
  }

  func moveLexiconPriority(_ source: LexiconSource, delta: Int) {
    var sources = fetchLexiconSources()
    guard let idx = sources.firstIndex(where: { $0.id == source.id }) else { return }
    let targetIdx = idx + delta
    guard targetIdx >= 0, targetIdx < sources.count else { return }
    sources.swapAt(idx, targetIdx)
    for (index, item) in sources.enumerated() {
      item.priority = index
    }
    save()
  }

  func reorderLexiconSources(_ orderedSources: [LexiconSource], notify: Bool = true) {
    var didChange = false
    for (index, item) in orderedSources.enumerated() where item.priority != index {
      item.priority = index
      didChange = true
    }
    guard didChange || notify else { return }
    if notify {
      save()
    } else {
      saveSilently()
    }
  }

  func deleteLexiconSource(_ source: LexiconSource) async {
    let sourceId = source.id
    if Defaults[.activeWordbookId] == sourceId.uuidString {
      Defaults[.activeWordbookId] = nil
      Defaults[.cachedDailyWordbookPlan] = nil
    }
    let store = lexiconStore
    try? await store.deleteEntries(forSourceId: sourceId)
    context.delete(source)
    save()
    Task.detached(priority: .utility) {
      try? await store.reclaimDiskSpace()
    }
  }

  func installedBuiltinLexiconSource(_ info: BuiltinLexiconInfo) -> LexiconSource? {
    fetchLexiconSources().first { $0.id == info.id }
  }

  func builtinLexiconCoverage(
    for info: BuiltinLexiconInfo,
    vocabularies: [Vocabulary]
  ) -> (collected: Int, mastered: Int) {
    let targetTag = info.tag.lowercased()
    let matched = vocabularies.filter { vocab in
      vocab.matchedLexiconName == info.name ||
        vocab.lexiconTags.contains { $0.lowercased() == targetTag }
    }
    let mastered = matched.filter(\.isMastered).count
    return (matched.count, mastered)
  }

  func enableBuiltinLexicon(
    _ info: BuiltinLexiconInfo,
    in bundle: Bundle = .main,
    forceReindex: Bool = false,
    rematchUnmatched: () async -> Int,
    onProgress: (@Sendable (LexiconImportProgress) -> Void)? = nil
  ) async throws -> (importedCount: Int, rematchedCount: Int) {
    guard builtinLexiconUpdates.insert(info.id).inserted else {
      throw LexiconImportError.builtinUpdateInProgress
    }
    defer { builtinLexiconUpdates.remove(info.id) }

    let store = lexiconStore
    let existing = installedBuiltinLexiconSource(info)
    if let existing, !forceReindex, existing.resolvedFormat == .ecdictCSV {
      let existingCount = try await store.entryCount(forSourceId: info.id)
      if existingCount == info.approximateWordCount {
        if !existing.isEnabled {
          existing.isEnabled = true
          save()
        }
        let rematched = await rematchUnmatched()
        return (existingCount, rematched)
      }
    }

    guard let url = BuiltinLexiconCatalog.bundleURL(for: info, in: bundle) else {
      throw LexiconImportError.fileUnreadable("\(info.resourceName).\(info.resourceExtension)")
    }

    let stagingStore = try LexiconStore(inMemory: true)
    let importer = LexiconImporter(store: stagingStore, batchSize: 5_000)
    let summary = try await importer.importFile(
      at: url,
      sourceId: info.id,
      formatOverride: .ecdictCSV,
      onProgress: onProgress
    )
    let entries = try await stagingStore.fetchEntries(forSourceId: info.id)
    guard entries.count == info.approximateWordCount else {
      throw LexiconImportError.unexpectedBuiltinEntryCount(expected: info.approximateWordCount, actual: entries.count)
    }
    try Task.checkCancellation()
    try await store.replaceEntries(forSourceId: info.id, with: entries)

    if let existing {
      existing.resolvedFormat = summary.detectedFormat
      existing.entryCount = summary.importedCount
      existing.importedAt = .now
      existing.isEnabled = true
      if Defaults[.activeWordbookId] == info.id.uuidString {
        Defaults[.cachedDailyWordbookPlan] = nil
      }
      save()
    } else {
      _ = registerLexiconSource(
        id: info.id,
        name: info.name,
        format: summary.detectedFormat,
        entryCount: summary.importedCount
      )
    }
    let rematched = await rematchUnmatched()
    return (summary.importedCount, rematched)
  }

  func removeBuiltinLexicon(_ info: BuiltinLexiconInfo) async {
    guard let source = installedBuiltinLexiconSource(info) else { return }
    await deleteLexiconSource(source)
  }
}
