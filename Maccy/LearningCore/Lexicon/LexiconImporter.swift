import Foundation

nonisolated public struct LexiconColumnMapping: Sendable, Equatable, Codable {
  public var wordColumn: String
  public var phoneticColumn: String?
  public var posColumn: String?
  public var meaningColumn: String?
  public var fallbackMeaningColumn: String?
  public var tagsColumn: String?
  public var exampleColumn: String?

  public init(
    wordColumn: String = "word",
    phoneticColumn: String? = "phonetic",
    posColumn: String? = "pos",
    meaningColumn: String? = "translation",
    fallbackMeaningColumn: String? = "definition",
    tagsColumn: String? = "tag",
    exampleColumn: String? = "example"
  ) {
    self.wordColumn = wordColumn
    self.phoneticColumn = phoneticColumn
    self.posColumn = posColumn
    self.meaningColumn = meaningColumn
    self.fallbackMeaningColumn = fallbackMeaningColumn
    self.tagsColumn = tagsColumn
    self.exampleColumn = exampleColumn
  }

  public static let ecdict = LexiconColumnMapping(
    wordColumn: "word",
    phoneticColumn: "phonetic",
    posColumn: "pos",
    meaningColumn: "translation",
    fallbackMeaningColumn: "definition",
    tagsColumn: "tag",
    exampleColumn: nil
  )
}

nonisolated public struct LexiconImportProgress: Sendable, Equatable {
  public let processedRows: Int
  public let importedEntries: Int
  public let estimatedFraction: Double?

  public init(processedRows: Int, importedEntries: Int, estimatedFraction: Double? = nil) {
    self.processedRows = processedRows
    self.importedEntries = importedEntries
    self.estimatedFraction = estimatedFraction
  }
}

nonisolated public struct LexiconImportSummary: Sendable, Equatable {
  public let sourceId: UUID
  public let detectedFormat: LexiconFormat
  public let importedCount: Int
  public let skippedCount: Int

  public init(sourceId: UUID, detectedFormat: LexiconFormat, importedCount: Int, skippedCount: Int) {
    self.sourceId = sourceId
    self.detectedFormat = detectedFormat
    self.importedCount = importedCount
    self.skippedCount = skippedCount
  }
}

nonisolated public enum LexiconImportError: Error, LocalizedError, Sendable {
  case fileUnreadable(String)
  case invalidJSONStructure
  case missingWordColumn
  case builtinUpdateInProgress
  case unexpectedBuiltinEntryCount(expected: Int, actual: Int)

  public var errorDescription: String? {
    switch self {
    case .fileUnreadable(let path): return String(format: "Could not read the lexicon file: %@", String(describing: path))
    case .invalidJSONStructure: return NSLocalizedString("Unsupported JSON lexicon format (expected an array of objects or a dictionary of entries).", comment: "")
    case .missingWordColumn: return NSLocalizedString("The word column (word) was not found in the header.", comment: "")
    case .builtinUpdateInProgress: return NSLocalizedString("This built-in lexicon is being updated.", comment: "")
    case .unexpectedBuiltinEntryCount(let expected, let actual):
      return String(format: "Built-in lexicon should contain %@ words but %@ were read.", String(describing: expected), String(describing: actual))
    }
  }
}

/// 增量 RFC-4180 CSV/TSV 流式状态机：按 UTF-8 字节块推进，不将整文件载入内存。
nonisolated private struct StreamingCSVParser {
  private let delimiterByte: UInt8
  private var inQuotes = false
  private var pendingQuoteInQuotes = false
  private var currentFieldBytes: [UInt8] = []
  private var currentRow: [String] = []
  private var fieldStarted = false

  init(delimiter: Character) {
    self.delimiterByte = delimiter.asciiValue ?? 44 // ','
    self.currentFieldBytes.reserveCapacity(128)
  }

  mutating func feed(_ data: Data, onRecord: ([String]) throws -> Void) rethrows {
    for byte in data {
      if pendingQuoteInQuotes {
        pendingQuoteInQuotes = false
        if byte == 0x22 { // escaped ""
          currentFieldBytes.append(0x22)
          continue
        } else {
          inQuotes = false
          // fall through to process `byte` outside quotes
        }
      }

      if inQuotes {
        if byte == 0x22 { // '"'
          pendingQuoteInQuotes = true
        } else {
          currentFieldBytes.append(byte)
        }
      } else {
        if byte == 0x22 && !fieldStarted {
          inQuotes = true
          fieldStarted = true
        } else if byte == delimiterByte {
          currentRow.append(decodeField())
          fieldStarted = false
        } else if byte == 0x0D { // '\r'
          // ignore CR; LF will terminate or next char
          continue
        } else if byte == 0x0A { // '\n'
          currentRow.append(decodeField())
          let record = currentRow
          currentRow.removeAll(keepingCapacity: true)
          fieldStarted = false
          try onRecord(record)
        } else {
          currentFieldBytes.append(byte)
          fieldStarted = true
        }
      }
    }
  }

  mutating func finish(onRecord: ([String]) throws -> Void) rethrows {
    if pendingQuoteInQuotes {
      pendingQuoteInQuotes = false
      inQuotes = false
    }
    if fieldStarted || !currentFieldBytes.isEmpty || !currentRow.isEmpty {
      currentRow.append(decodeField())
      let record = currentRow
      currentRow.removeAll(keepingCapacity: false)
      fieldStarted = false
      try onRecord(record)
    }
  }

  private mutating func decodeField() -> String {
    let str = String(decoding: currentFieldBytes, as: UTF8.self)
    currentFieldBytes.removeAll(keepingCapacity: true)
    return str
  }
}

/// 支持 ECDICT CSV / 自定义 CSV & TSV / JSON / TXT 的后台分块流式批量词库导入器。
nonisolated public struct LexiconImporter: Sendable {
  public let store: LexiconStore
  public let batchSize: Int
  public let chunkSize: Int

  public init(store: LexiconStore, batchSize: Int = 5_000, chunkSize: Int = 131_072) {
    self.store = store
    self.batchSize = max(100, batchSize)
    self.chunkSize = max(8_192, chunkSize)
  }

  /// 仅读取文件前 8KB 检测首行表头（绝不将大词库整文件载入内存）。
  public static func inspectHeaders(at url: URL) throws -> (headers: [String], delimiter: Character, isECDICT: Bool) {
    let handle: FileHandle
    do {
      handle = try FileHandle(forReadingFrom: url)
    } catch {
      throw LexiconImportError.fileUnreadable(url.lastPathComponent)
    }
    defer { try? handle.close() }

    let headData = (try? handle.read(upToCount: 8_192)) ?? Data()
    let headString = String(decoding: headData, as: UTF8.self)
    let firstLine = headString.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
    let delimiter: Character = url.pathExtension.lowercased() == "tsv" || firstLine.contains("\t") ? "\t" : ","
    let headers = parseDelimitedLine(firstLine, delimiter: delimiter)
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{FEFF}", with: "") }
    let lowered = Set(headers.map { $0.lowercased() })
    let isECDICT = lowered.contains("word") && lowered.contains("translation") && lowered.contains("exchange")
    return (headers, delimiter, isECDICT)
  }

  /// 流式导入本地词库文件至 `LexiconStore`。
  public func importFile(
    at url: URL,
    sourceId: UUID? = nil,
    formatOverride: LexiconFormat? = nil,
    columnMapping: LexiconColumnMapping? = nil,
    onProgress: (@Sendable (LexiconImportProgress) -> Void)? = nil
  ) async throws -> LexiconImportSummary {
    let ext = url.pathExtension.lowercased()
    let format: LexiconFormat
    if let formatOverride {
      format = formatOverride
    } else if ext == "json" {
      format = .json
    } else if ext == "txt" {
      format = .txt
    } else {
      let info = try Self.inspectHeaders(at: url)
      format = info.isECDICT ? .ecdictCSV : .customCSV
    }

    // Each import owns its staging rows, even when callers use the same destination.
    let stagingId = UUID()
    do {
      let summary: LexiconImportSummary
      switch format {
      case .ecdictCSV:
        summary = try await importDelimitedStreaming(
          at: url,
          sourceId: stagingId,
          format: .ecdictCSV,
          mapping: columnMapping ?? .ecdict,
          onProgress: onProgress
        )
      case .customCSV:
        summary = try await importDelimitedStreaming(
          at: url,
          sourceId: stagingId,
          format: .customCSV,
          mapping: columnMapping,
          onProgress: onProgress
        )
      case .json:
        summary = try await importJSON(at: url, sourceId: stagingId, onProgress: onProgress)
      case .txt:
        summary = try await importTXTStreaming(at: url, sourceId: stagingId, onProgress: onProgress)
      }
      if let sourceId {
        try await store.publishImport(stagedAs: stagingId, to: sourceId)
      } else {
        // A fresh source will be made visible when its metadata is registered.
        try Task.checkCancellation()
      }
      return LexiconImportSummary(
        sourceId: sourceId ?? stagingId,
        detectedFormat: summary.detectedFormat,
        importedCount: summary.importedCount,
        skippedCount: summary.skippedCount
      )
    } catch {
      let importError = error
      try await store.deleteEntries(forSourceId: stagingId)
      throw importError
    }
  }

  // MARK: - Streaming Delimited (CSV / TSV / ECDICT)

  private func importDelimitedStreaming(
    at url: URL,
    sourceId: UUID,
    format: LexiconFormat,
    mapping: LexiconColumnMapping?,
    onProgress: (@Sendable (LexiconImportProgress) -> Void)?
  ) async throws -> LexiconImportSummary {
    let totalBytes = max(1, (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 1)
    let headerInfo = try Self.inspectHeaders(at: url)

    let handle: FileHandle
    do {
      handle = try FileHandle(forReadingFrom: url)
    } catch {
      throw LexiconImportError.fileUnreadable(url.lastPathComponent)
    }
    defer { try? handle.close() }

    var parser = StreamingCSVParser(delimiter: headerInfo.delimiter)
    var headerIndex: [String: Int]?
    var wordIdx = 0
    var phoneticIdx: Int?
    var posIdx: Int?
    var meaningIdx: Int?
    var fallbackMeaningIdx: Int?
    var tagsIdx: Int?
    var exampleIdx: Int?
    var exchangeIdx: Int?
    var collinsIdx: Int?
    var oxfordIdx: Int?

    var batch: [LexiconEntry] = []
    batch.reserveCapacity(batchSize)
    var pendingBatches: [[LexiconEntry]] = []
    var processedRows = 0
    var importedCount = 0
    var skippedCount = 0
    var bytesRead: Int64 = 0

    func processRecord(_ fields: [String]) throws {
      if headerIndex == nil {
        let headers = fields.map {
          $0.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .lowercased()
        }
        let map = Dictionary(uniqueKeysWithValues: headers.enumerated().map { ($0.element, $0.offset) })
        let resolvedMapping = mapping ?? autoMapping(from: map)
        guard let wIdx = map[resolvedMapping.wordColumn.lowercased()] else {
          throw LexiconImportError.missingWordColumn
        }
        headerIndex = map
        wordIdx = wIdx
        phoneticIdx = resolvedMapping.phoneticColumn.flatMap { map[$0.lowercased()] }
        posIdx = resolvedMapping.posColumn.flatMap { map[$0.lowercased()] }
        meaningIdx = resolvedMapping.meaningColumn.flatMap { map[$0.lowercased()] }
        fallbackMeaningIdx = resolvedMapping.fallbackMeaningColumn.flatMap { map[$0.lowercased()] }
        tagsIdx = resolvedMapping.tagsColumn.flatMap { map[$0.lowercased()] }
        exampleIdx = resolvedMapping.exampleColumn.flatMap { map[$0.lowercased()] }
        exchangeIdx = map["exchange"]
        collinsIdx = map["collins"]
        oxfordIdx = map["oxford"]
        return
      }

      processedRows += 1
      guard wordIdx < fields.count else {
        skippedCount += 1
        return
      }

      let rawWord = fields[wordIdx].trimmingCharacters(in: .whitespacesAndNewlines)
      let normalized = Self.normalizeKey(rawWord)
      guard !normalized.isEmpty else {
        skippedCount += 1
        return
      }

      let phonetic = value(at: phoneticIdx, in: fields)
      let pos = value(at: posIdx, in: fields)
      let primaryMeaning = value(at: meaningIdx, in: fields)?.replacingOccurrences(of: "\\n", with: "\n")
      let fallbackMeaning = value(at: fallbackMeaningIdx, in: fields)?.replacingOccurrences(of: "\\n", with: "\n")
      let meaning = Self.mergeMeaning(primary: primaryMeaning, fallback: fallbackMeaning)

      var tags = Self.parseTags(value(at: tagsIdx, in: fields))
      if let ox = value(at: oxfordIdx, in: fields), ox == "1" {
        tags.append("Oxford3000")
      }
      if let col = value(at: collinsIdx, in: fields), let stars = Int(col), stars > 0 {
        tags.append("Collins-\(stars)")
      }
      var seenTags = Set<String>()
      let uniqueTags = tags.filter { seenTags.insert($0).inserted }

      let example = value(at: exampleIdx, in: fields)
      let lemmaFromExchange = Self.extractLemmaFromECDICTExchange(value(at: exchangeIdx, in: fields))

      batch.append(LexiconEntry(
        sourceId: sourceId,
        word: rawWord,
        normalizedWord: normalized,
        lemma: lemmaFromExchange ?? normalized,
        phonetic: phonetic,
        pos: pos,
        meaning: meaning,
        tags: uniqueTags,
        example: example
      ))

      if batch.count >= batchSize {
        pendingBatches.append(batch)
        batch = []
        batch.reserveCapacity(batchSize)
      }
    }

    while true {
      try Task.checkCancellation()
      guard let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty else {
        break
      }
      bytesRead += Int64(chunk.count)
      try parser.feed(chunk, onRecord: processRecord)

      while !pendingBatches.isEmpty {
        try Task.checkCancellation()
        let nextBatch = pendingBatches.removeFirst()
        try await store.insertBatch(nextBatch)
        importedCount += nextBatch.count
        onProgress?(LexiconImportProgress(
          processedRows: processedRows,
          importedEntries: importedCount,
          estimatedFraction: min(0.99, Double(bytesRead) / Double(totalBytes))
        ))
      }
    }

    try parser.finish(onRecord: processRecord)
    if !batch.isEmpty {
      pendingBatches.append(batch)
      batch.removeAll()
    }
    while !pendingBatches.isEmpty {
      try Task.checkCancellation()
      let nextBatch = pendingBatches.removeFirst()
      try await store.insertBatch(nextBatch)
      importedCount += nextBatch.count
    }

    onProgress?(LexiconImportProgress(
      processedRows: processedRows,
      importedEntries: importedCount,
      estimatedFraction: 1.0
    ))

    return LexiconImportSummary(
      sourceId: sourceId,
      detectedFormat: format,
      importedCount: importedCount,
      skippedCount: skippedCount
    )
  }

  // MARK: - Streaming TXT

  private func importTXTStreaming(
    at url: URL,
    sourceId: UUID,
    onProgress: (@Sendable (LexiconImportProgress) -> Void)?
  ) async throws -> LexiconImportSummary {
    let totalBytes = max(1, (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 1)
    let handle: FileHandle
    do {
      handle = try FileHandle(forReadingFrom: url)
    } catch {
      throw LexiconImportError.fileUnreadable(url.lastPathComponent)
    }
    defer { try? handle.close() }

    var leftoverBytes = Data()
    var batch: [LexiconEntry] = []
    batch.reserveCapacity(batchSize)
    var processedRows = 0
    var importedCount = 0
    var skippedCount = 0
    var bytesRead: Int64 = 0

    func processLine(_ rawLine: String) {
      processedRows += 1
      let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
      if line.isEmpty || line.hasPrefix("#") {
        skippedCount += 1
        return
      }
      let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
      let rawWord = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
      let normalized = Self.normalizeKey(rawWord)
      guard !normalized.isEmpty else {
        skippedCount += 1
        return
      }
      let meaning = parts.count >= 2 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : nil
      let example = parts.count >= 3 ? String(parts[2]).trimmingCharacters(in: .whitespacesAndNewlines) : nil
      batch.append(LexiconEntry(
        sourceId: sourceId,
        word: rawWord,
        normalizedWord: normalized,
        lemma: normalized,
        meaning: meaning?.isEmpty == true ? nil : meaning,
        example: example?.isEmpty == true ? nil : example
      ))
    }

    while true {
      try Task.checkCancellation()
      guard let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty else {
        break
      }
      bytesRead += Int64(chunk.count)
      var buffer = leftoverBytes
      buffer.append(chunk)
      leftoverBytes.removeAll(keepingCapacity: true)

      var lineStart = buffer.startIndex
      while let nlIndex = buffer[lineStart...].firstIndex(of: 0x0A) {
        let lineData = buffer[lineStart..<nlIndex]
        processLine(String(decoding: lineData, as: UTF8.self))
        lineStart = buffer.index(after: nlIndex)

        if batch.count >= batchSize {
          try Task.checkCancellation()
          try await store.insertBatch(batch)
          importedCount += batch.count
          batch.removeAll(keepingCapacity: true)
          onProgress?(LexiconImportProgress(
            processedRows: processedRows,
            importedEntries: importedCount,
            estimatedFraction: min(0.99, Double(bytesRead) / Double(totalBytes))
          ))
        }
      }

      if lineStart < buffer.endIndex {
        leftoverBytes = Data(buffer[lineStart..<buffer.endIndex])
      }
    }

    if !leftoverBytes.isEmpty {
      processLine(String(decoding: leftoverBytes, as: UTF8.self))
    }

    if !batch.isEmpty {
      try Task.checkCancellation()
      try await store.insertBatch(batch)
      importedCount += batch.count
    }

    onProgress?(LexiconImportProgress(
      processedRows: processedRows,
      importedEntries: importedCount,
      estimatedFraction: 1.0
    ))

    return LexiconImportSummary(
      sourceId: sourceId,
      detectedFormat: .txt,
      importedCount: importedCount,
      skippedCount: skippedCount
    )
  }

  // MARK: - JSON

  private func importJSON(
    at url: URL,
    sourceId: UUID,
    onProgress: (@Sendable (LexiconImportProgress) -> Void)?
  ) async throws -> LexiconImportSummary {
    let data: Data
    do {
      data = try Data(contentsOf: url)
    } catch {
      throw LexiconImportError.fileUnreadable(url.lastPathComponent)
    }

    let rawObject = try JSONSerialization.jsonObject(with: data, options: [])
    var parsedEntries: [LexiconEntry] = []
    var skippedCount = 0

    if let array = rawObject as? [[String: Any]] {
      parsedEntries.reserveCapacity(array.count)
      for item in array {
        try Task.checkCancellation()
        if let entry = Self.entryFromJSONDictionary(item, explicitWord: nil, sourceId: sourceId) {
          parsedEntries.append(entry)
        } else {
          skippedCount += 1
        }
      }
    } else if let dictionary = rawObject as? [String: Any] {
      parsedEntries.reserveCapacity(dictionary.count)
      for (key, value) in dictionary {
        try Task.checkCancellation()
        if let dict = value as? [String: Any],
           let entry = Self.entryFromJSONDictionary(dict, explicitWord: key, sourceId: sourceId) {
          parsedEntries.append(entry)
        } else if let meaning = value as? String {
          let normalized = Self.normalizeKey(key)
          guard !normalized.isEmpty else {
            skippedCount += 1
            continue
          }
          parsedEntries.append(LexiconEntry(
            sourceId: sourceId,
            word: key,
            normalizedWord: normalized,
            lemma: normalized,
            meaning: meaning.trimmingCharacters(in: .whitespacesAndNewlines)
          ))
        } else {
          skippedCount += 1
        }
      }
    } else {
      throw LexiconImportError.invalidJSONStructure
    }

    var importedCount = 0
    let total = max(1, parsedEntries.count)
    var offset = 0
    while offset < parsedEntries.count {
      try Task.checkCancellation()
      let end = min(offset + batchSize, parsedEntries.count)
      let slice = Array(parsedEntries[offset..<end])
      try await store.insertBatch(slice)
      importedCount += slice.count
      offset = end
      onProgress?(LexiconImportProgress(
        processedRows: offset,
        importedEntries: importedCount,
        estimatedFraction: Double(offset) / Double(total)
      ))
    }

    return LexiconImportSummary(
      sourceId: sourceId,
      detectedFormat: .json,
      importedCount: importedCount,
      skippedCount: skippedCount
    )
  }

  private static func entryFromJSONDictionary(
    _ dict: [String: Any],
    explicitWord: String?,
    sourceId: UUID
  ) -> LexiconEntry? {
    let rawWord = explicitWord
      ?? (dict["word"] as? String)
      ?? (dict["headword"] as? String)
      ?? (dict["term"] as? String)
    guard let rawWord else { return nil }
    let trimmedWord = rawWord.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalized = normalizeKey(trimmedWord)
    guard !normalized.isEmpty else { return nil }

    let phonetic = (dict["phonetic"] as? String) ?? (dict["ipa"] as? String) ?? (dict["pronunciation"] as? String)
    let pos = (dict["pos"] as? String) ?? (dict["partOfSpeech"] as? String)
    let meaning = (dict["meaning"] as? String)
      ?? (dict["translation"] as? String)
      ?? (dict["definition"] as? String)
      ?? (dict["def"] as? String)
    let example = (dict["example"] as? String) ?? (dict["sentence"] as? String)
    let lemma = (dict["lemma"] as? String).map(normalizeKey) ?? normalized

    var tags: [String] = []
    if let arrayTags = dict["tags"] as? [String] {
      tags = arrayTags
    } else if let strTags = (dict["tags"] as? String) ?? (dict["tag"] as? String) {
      tags = parseTags(strTags)
    }

    return LexiconEntry(
      sourceId: sourceId,
      word: trimmedWord,
      normalizedWord: normalized,
      lemma: lemma.isEmpty ? normalized : lemma,
      phonetic: phonetic?.trimmingCharacters(in: .whitespacesAndNewlines),
      pos: pos?.trimmingCharacters(in: .whitespacesAndNewlines),
      meaning: meaning?.trimmingCharacters(in: .whitespacesAndNewlines),
      tags: tags,
      example: example?.trimmingCharacters(in: .whitespacesAndNewlines)
    )
  }

  // MARK: - Helpers

  private func autoMapping(from headerIndex: [String: Int]) -> LexiconColumnMapping {
    let wordCol = ["word", "headword", "term", "vocabulary"].first { headerIndex[$0] != nil } ?? "word"
    let phoneticCol = ["phonetic", "ipa", "pronunciation"].first { headerIndex[$0] != nil }
    let posCol = ["pos", "part_of_speech", "partofspeech"].first { headerIndex[$0] != nil }
    let meaningCol = ["translation", "meaning", "chinese", "definition", "def"].first { headerIndex[$0] != nil }
    let fallbackCol = (meaningCol == "translation" && headerIndex["definition"] != nil) ? "definition" : nil
    let tagsCol = ["tag", "tags", "category", "level"].first { headerIndex[$0] != nil }
    let exampleCol = ["example", "sentence", "context"].first { headerIndex[$0] != nil }

    return LexiconColumnMapping(
      wordColumn: wordCol,
      phoneticColumn: phoneticCol,
      posColumn: posCol,
      meaningColumn: meaningCol,
      fallbackMeaningColumn: fallbackCol,
      tagsColumn: tagsCol,
      exampleColumn: exampleCol
    )
  }

  private func value(at index: Int?, in fields: [String]) -> String? {
    guard let index, index >= 0, index < fields.count else { return nil }
    let trimmed = fields[index].trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  public static func normalizeKey(_ word: String) -> String {
    let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
    let stripped = trimmed.trimmingCharacters(in: CharacterSet.punctuationCharacters.subtracting(CharacterSet(charactersIn: "-'")))
    return stripped.lowercased()
  }

  private static func mergeMeaning(primary: String?, fallback: String?) -> String? {
    switch (primary, fallback) {
    case let (p?, f?) where !p.isEmpty && !f.isEmpty && p != f:
      return "\(p)\n\(f)"
    case let (p?, _) where !p.isEmpty:
      return p
    case let (_, f?) where !f.isEmpty:
      return f
    default:
      return nil
    }
  }

  private static func parseTags(_ raw: String?) -> [String] {
    guard let raw, !raw.isEmpty else { return [] }
    return raw
      .split(whereSeparator: { $0 == " " || $0 == "," || $0 == ";" || $0 == "|" })
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
  }

  public static func extractLemmaFromECDICTExchange(_ exchange: String?) -> String? {
    guard let exchange, !exchange.isEmpty else { return nil }
    for part in exchange.split(separator: "/") {
      if part.hasPrefix("0:") {
        let base = String(part.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = normalizeKey(base)
        if !normalized.isEmpty {
          return normalized
        }
      }
    }
    return nil
  }

  public static func parseDelimitedLine(_ line: String, delimiter: Character) -> [String] {
    var parser = StreamingCSVParser(delimiter: delimiter)
    var first: [String] = []
    var captured = false
    parser.feed(Data(line.utf8)) { row in
      if !captured {
        first = row
        captured = true
      }
    }
    if !captured {
      parser.finish { row in
        if !captured {
          first = row
          captured = true
        }
      }
    }
    return first
  }
}
