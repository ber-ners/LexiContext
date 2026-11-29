import Defaults
import SwiftUI
import UniformTypeIdentifiers

extension LexiconManagementView {
  // MARK: - Actions

  func enableBuiltin(_ info: BuiltinLexiconInfo) {
    guard loadingBuiltinId == nil, !isImporting else { return }
    loadingBuiltinId = info.id
    errorBanner = nil
    statusBanner = nil
    Task { @MainActor in
      do {
        let result = try await repository.enableBuiltinLexicon(info)
        loadingBuiltinId = nil
        let rematchNote = result.rematchedCount > 0 ? "，并自动补全了 \(result.rematchedCount) 个已有生词" : ""
        statusBanner = "已安装并启用「\(info.name)」，共索引 \(result.importedCount.formatted()) 词\(rematchNote)。"
      } catch {
        loadingBuiltinId = nil
        errorBanner = error.localizedDescription
      }
    }
  }

  func deleteSource(_ source: LexiconSource) {
    let name = source.name
    let isBuiltin = BuiltinLexiconCatalog.info(for: source.id) != nil
    loadingBuiltinId = source.id
    errorBanner = nil
    statusBanner = nil
    Task { @MainActor in
      await repository.deleteLexiconSource(source)
      loadingBuiltinId = nil
      statusBanner = isBuiltin
        ? "已卸载内置词库「\(name)」，可随时重新安装。"
        : "已删除词库「\(name)」及其索引词条。"
    }
  }

  func chooseAndImportLexiconFile() {
    let panel = NSOpenPanel()
    panel.title = "选择本地词库文件（CSV / TSV / JSON / TXT）"
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    panel.allowedContentTypes = [.commaSeparatedText, .tabSeparatedText, .json, .plainText]

    guard panel.runModal() == .OK, let url = panel.url else { return }
    handleSelectedImportURL(url)
  }

  func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
    guard !isImporting,
          let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) })
    else {
      return false
    }

    provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
      let url: URL?
      if let data = item as? Data {
        url = URL(dataRepresentation: data, relativeTo: nil)
      } else if let directURL = item as? URL {
        url = directURL
      } else {
        url = nil
      }

      guard let fileURL = url else { return }
      Task { @MainActor in
        let ext = fileURL.pathExtension.lowercased()
        guard ["csv", "tsv", "json", "txt"].contains(ext) else {
          errorBanner = "不支持的文件格式「.\(ext)」，请导入 CSV、TSV、JSON 或 TXT 词库文件。"
          return
        }
        handleSelectedImportURL(fileURL)
      }
    }
    return true
  }

  func handleSelectedImportURL(_ url: URL) {
    errorBanner = nil
    statusBanner = nil

    let ext = url.pathExtension.lowercased()
    if ext == "csv" || ext == "tsv" {
      if let info = try? LexiconImporter.inspectHeaders(at: url), !info.isECDICT, !info.headers.isEmpty {
        pendingCustomImportURL = url
        pendingHeaders = info.headers
        showColumnMappingSheet = true
        return
      }
    }

    startImport(url: url, formatOverride: nil, columnMapping: nil)
  }

  func startImport(url: URL, formatOverride: LexiconFormat?, columnMapping: LexiconColumnMapping?) {
    isImporting = true
    importingFileName = url.lastPathComponent
    importProgress = LexiconImportProgress(processedRows: 0, importedEntries: 0, estimatedFraction: 0)
    errorBanner = nil
    statusBanner = nil

    let sourceId = UUID()
    let displayName = url.deletingPathExtension().lastPathComponent
    let store = Storage.shared.lexiconStore

    importTask = Task.detached(priority: .userInitiated) {
      let importer = LexiconImporter(store: store, batchSize: 5_000)
      do {
        let summary = try await importer.importFile(
          at: url,
          sourceId: sourceId,
          formatOverride: formatOverride,
          columnMapping: columnMapping
        ) { progress in
          Task { @MainActor in
            self.importProgress = progress
          }
        }

        await MainActor.run {
          _ = self.repository.registerLexiconSource(
            id: sourceId,
            name: displayName,
            format: summary.detectedFormat,
            entryCount: summary.importedCount
          )
          self.isImporting = false
          self.importingFileName = nil
          self.importProgress = nil
          self.statusBanner = "已成功导入「\(displayName)」，共索引 \(summary.importedCount.formatted()) 条词目。"
        }
      } catch is CancellationError {
        // 清理已提交的前序批次孤儿行，避免污染 Lexicon.sqlite
        try? await store.deleteEntries(forSourceId: sourceId)
        await MainActor.run {
          self.isImporting = false
          self.importingFileName = nil
          self.importProgress = nil
          self.statusBanner = "已取消导入「\(displayName)」，已自动清理未完成索引"
        }
      } catch {
        await MainActor.run {
          self.isImporting = false
          self.importingFileName = nil
          self.importProgress = nil
          self.errorBanner = error.localizedDescription
        }
      }
    }
  }

  func rematchAllUnmatched() {
    isRematching = true
    statusBanner = nil
    errorBanner = nil
    Task { @MainActor in
      let count = await repository.rematchAllUnmatchedVocabularies()
      isRematching = false
      statusBanner = count > 0
        ? "重新匹配完成：成功为 \(count) 个历史未匹配生词补全了词库释义。"
        : "重新匹配完成：暂无新的可匹配词条。"
    }
  }
}

