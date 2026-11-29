import Foundation
import SQLite3

nonisolated private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

nonisolated public enum LexiconStoreError: Error, LocalizedError, Sendable {
  case cannotOpenDatabase(String)
  case prepareFailed(String)
  case executionFailed(String)

  public var errorDescription: String? {
    switch self {
    case .cannotOpenDatabase(let msg): return "无法打开词库数据库: \(msg)"
    case .prepareFailed(let msg): return "SQL 语句预编译失败: \(msg)"
    case .executionFailed(let msg): return "SQL 执行失败: \(msg)"
    }
  }
}

/// 独立原生 SQLite3 大词库索引引擎（支持 10 万～70 万词条，<1ms 单次查询）。
public actor LexiconStore {
  private final class SQLiteHandle: @unchecked Sendable {
    let pointer: OpaquePointer
    init(_ pointer: OpaquePointer) { self.pointer = pointer }
    deinit { sqlite3_close(pointer) }
  }

  private let handle: SQLiteHandle
  private var db: OpaquePointer { handle.pointer }
  public let databaseURL: URL

  public init(databaseURL: URL) throws {
    self.databaseURL = databaseURL
    let directory = databaseURL.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

    var raw: OpaquePointer?
    let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
    if sqlite3_open_v2(databaseURL.path, &raw, flags, nil) != SQLITE_OK {
      let message = raw.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
      if let raw { sqlite3_close(raw) }
      throw LexiconStoreError.cannotOpenDatabase(message)
    }
    guard let raw else {
      throw LexiconStoreError.cannotOpenDatabase("Null SQLite handle")
    }

    self.handle = SQLiteHandle(raw)
    try Self.configureAndMigrate(db: raw)
  }

  /// 内存数据库初始化（供单元测试使用）。
  public init(inMemory: Bool = true) throws {
    self.databaseURL = URL(fileURLWithPath: ":memory:")
    var raw: OpaquePointer?
    let path = inMemory ? ":memory:" : NSTemporaryDirectory() + "Lexicon-\(UUID().uuidString).sqlite"
    let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
    if sqlite3_open_v2(path, &raw, flags, nil) != SQLITE_OK {
      let message = raw.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
      if let raw { sqlite3_close(raw) }
      throw LexiconStoreError.cannotOpenDatabase(message)
    }
    guard let raw else {
      throw LexiconStoreError.cannotOpenDatabase("Null SQLite handle")
    }

    self.handle = SQLiteHandle(raw)
    try Self.configureAndMigrate(db: raw)
  }

  private static func configureAndMigrate(db: OpaquePointer?) throws {
    try executeStatic(db: db, sql: "PRAGMA busy_timeout = 5000;")
    try executeStatic(db: db, sql: "PRAGMA journal_mode = WAL;")
    try executeStatic(db: db, sql: "PRAGMA synchronous = NORMAL;")
    try executeStatic(db: db, sql: "PRAGMA temp_store = MEMORY;")

    let schemaSQL = """
    CREATE TABLE IF NOT EXISTS lexicon_entries (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      source_id TEXT NOT NULL,
      word TEXT NOT NULL,
      normalized_word TEXT NOT NULL,
      lemma TEXT,
      phonetic TEXT,
      pos TEXT,
      meaning TEXT,
      tags TEXT,
      example TEXT
    );
    CREATE INDEX IF NOT EXISTS idx_lexicon_norm ON lexicon_entries(normalized_word, source_id);
    CREATE INDEX IF NOT EXISTS idx_lexicon_source_norm ON lexicon_entries(source_id, normalized_word);
    CREATE INDEX IF NOT EXISTS idx_lexicon_lemma ON lexicon_entries(lemma, source_id);
    CREATE INDEX IF NOT EXISTS idx_lexicon_source ON lexicon_entries(source_id);
    """
    try executeStatic(db: db, sql: schemaSQL)
  }

  private static func executeStatic(db: OpaquePointer?, sql: String) throws {
    var errorMessage: UnsafeMutablePointer<CChar>?
    if sqlite3_exec(db, sql, nil, nil, &errorMessage) != SQLITE_OK {
      let message = errorMessage.map { String(cString: $0) } ?? "SQL execution error"
      sqlite3_free(errorMessage)
      throw LexiconStoreError.executionFailed(message)
    }
  }

  private func execute(_ sql: String) throws {
    try Self.executeStatic(db: db, sql: sql)
  }

  /// 批量事务写入（每批建议 5000 条，不阻塞主线程）。
  public func insertBatch(_ entries: [LexiconEntry]) throws {
    guard !entries.isEmpty else { return }
    try withTransaction { try insertEntries(entries) }
  }

  func replaceEntries(forSourceId sourceId: UUID, with entries: [LexiconEntry]) throws {
    try withTransaction {
      try deleteEntries(forSourceId: sourceId)
      try insertEntries(entries)
    }
  }

  private func withTransaction(_ operation: () throws -> Void) throws {
    try execute("BEGIN IMMEDIATE TRANSACTION;")
    do {
      try operation()
      try execute("COMMIT TRANSACTION;")
    } catch {
      try? execute("ROLLBACK TRANSACTION;")
      throw error
    }
  }

  private func insertEntries(_ entries: [LexiconEntry]) throws {
    let sql = """
    INSERT INTO lexicon_entries
      (source_id, word, normalized_word, lemma, phonetic, pos, meaning, tags, example)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
    """
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
      throw LexiconStoreError.prepareFailed(lastErrorMessage())
    }
    defer { sqlite3_finalize(stmt) }

    for entry in entries {
      sqlite3_reset(stmt)
      sqlite3_clear_bindings(stmt)

      bindText(stmt, index: 1, value: entry.sourceId.uuidString)
      bindText(stmt, index: 2, value: entry.word)
      bindText(stmt, index: 3, value: entry.normalizedWord)
      bindOptionalText(stmt, index: 4, value: entry.lemma)
      bindOptionalText(stmt, index: 5, value: entry.phonetic)
      bindOptionalText(stmt, index: 6, value: entry.pos)
      bindOptionalText(stmt, index: 7, value: entry.meaning)
      let tagsJoined = entry.tags.isEmpty ? nil : entry.tags.joined(separator: ",")
      bindOptionalText(stmt, index: 8, value: tagsJoined)
      bindOptionalText(stmt, index: 9, value: entry.example)

      guard sqlite3_step(stmt) == SQLITE_DONE else {
        throw LexiconStoreError.executionFailed(lastErrorMessage())
      }
    }
  }

  /// 删除指定词库的所有词条。
  public func deleteEntries(forSourceId sourceId: UUID) throws {
    let sql = "DELETE FROM lexicon_entries WHERE source_id = ?;"
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
      throw LexiconStoreError.prepareFailed(lastErrorMessage())
    }
    defer { sqlite3_finalize(stmt) }

    bindText(stmt, index: 1, value: sourceId.uuidString)
    guard sqlite3_step(stmt) == SQLITE_DONE else {
      throw LexiconStoreError.executionFailed(lastErrorMessage())
    }
  }

  /// 删除大词库后整理 WAL 并压缩磁盘空间。
  public func reclaimDiskSpace() throws {
    try execute("PRAGMA wal_checkpoint(TRUNCATE);")
    try execute("VACUUM;")
  }

  /// 统计指定词库或全局词条数。
  public func entryCount(forSourceId sourceId: UUID? = nil) throws -> Int {
    let sql: String
    if sourceId != nil {
      sql = "SELECT COUNT(*) FROM lexicon_entries WHERE source_id = ?;"
    } else {
      sql = "SELECT COUNT(*) FROM lexicon_entries;"
    }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
      throw LexiconStoreError.prepareFailed(lastErrorMessage())
    }
    defer { sqlite3_finalize(stmt) }

    if let sourceId {
      bindText(stmt, index: 1, value: sourceId.uuidString)
    }
    if sqlite3_step(stmt) == SQLITE_ROW {
      return Int(sqlite3_column_int64(stmt, 0))
    }
    return 0
  }

  /// 按 `normalized_word` 在指定词库内精确查询（O(log N) 索引查找）。
  public func findExact(normalizedWord: String, sourceId: UUID) throws -> LexiconEntry? {
    let sql = """
    SELECT id, source_id, word, normalized_word, lemma, phonetic, pos, meaning, tags, example
    FROM lexicon_entries
    WHERE normalized_word = ? AND source_id = ?
    LIMIT 1;
    """
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
      throw LexiconStoreError.prepareFailed(lastErrorMessage())
    }
    defer { sqlite3_finalize(stmt) }

    bindText(stmt, index: 1, value: normalizedWord.lowercased())
    bindText(stmt, index: 2, value: sourceId.uuidString)

    if sqlite3_step(stmt) == SQLITE_ROW {
      return readEntry(stmt)
    }
    return nil
  }

  /// 按 `lemma` 在指定词库内查询。
  public func findByLemma(_ lemma: String, sourceId: UUID) throws -> LexiconEntry? {
    let sql = """
    SELECT id, source_id, word, normalized_word, lemma, phonetic, pos, meaning, tags, example
    FROM lexicon_entries
    WHERE lemma = ? AND source_id = ?
    LIMIT 1;
    """
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
      throw LexiconStoreError.prepareFailed(lastErrorMessage())
    }
    defer { sqlite3_finalize(stmt) }

    bindText(stmt, index: 1, value: lemma.lowercased())
    bindText(stmt, index: 2, value: sourceId.uuidString)

    if sqlite3_step(stmt) == SQLITE_ROW {
      return readEntry(stmt)
    }
    return nil
  }

  /// 实时检索（支持精确匹配优先 + 走 B-tree 索引的范围前缀匹配 + lemma 匹配），供菜单栏与主窗口查词栏使用。
  public func search(prefixOrExact query: String, enabledSourceIds: [UUID], limit: Int = 20) throws -> [LexiconEntry] {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !trimmed.isEmpty, !enabledSourceIds.isEmpty, limit > 0 else { return [] }

    let upperBound = Self.prefixUpperBound(for: trimmed)
    let placeholders = Array(repeating: "?", count: enabledSourceIds.count).joined(separator: ", ")
    let sql = """
    SELECT id, source_id, word, normalized_word, lemma, phonetic, pos, meaning, tags, example
    FROM (
      SELECT id, source_id, word, normalized_word, lemma, phonetic, pos, meaning, tags, example
      FROM lexicon_entries
      WHERE source_id IN (\(placeholders))
        AND normalized_word >= ? AND normalized_word < ?
      UNION
      SELECT id, source_id, word, normalized_word, lemma, phonetic, pos, meaning, tags, example
      FROM lexicon_entries
      WHERE source_id IN (\(placeholders))
        AND lemma = ?
    )
    ORDER BY
      CASE
        WHEN normalized_word = ? THEN 0
        WHEN lemma = ? THEN 1
        ELSE 2
      END,
      LENGTH(normalized_word) ASC,
      normalized_word ASC
    LIMIT ?;
    """

    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
      throw LexiconStoreError.prepareFailed(lastErrorMessage())
    }
    defer { sqlite3_finalize(stmt) }

    var bindIndex: Int32 = 1
    for id in enabledSourceIds {
      bindText(stmt, index: bindIndex, value: id.uuidString)
      bindIndex += 1
    }
    bindText(stmt, index: bindIndex, value: trimmed); bindIndex += 1
    bindText(stmt, index: bindIndex, value: upperBound); bindIndex += 1
    for id in enabledSourceIds {
      bindText(stmt, index: bindIndex, value: id.uuidString)
      bindIndex += 1
    }
    bindText(stmt, index: bindIndex, value: trimmed); bindIndex += 1
    bindText(stmt, index: bindIndex, value: trimmed); bindIndex += 1
    bindText(stmt, index: bindIndex, value: trimmed); bindIndex += 1
    sqlite3_bind_int(stmt, bindIndex, Int32(limit))

    var results: [LexiconEntry] = []
    while sqlite3_step(stmt) == SQLITE_ROW {
      if let entry = readEntry(stmt) {
        results.append(entry)
      }
    }
    return results
  }

  /// 计算字典序前缀上界，使 SQLite 范围查询 `>= prefix AND < upperBound` 稳定命中 B-tree 索引。
  private static func prefixUpperBound(for prefix: String) -> String {
    var scalars = Array(prefix.unicodeScalars)
    while let last = scalars.popLast() {
      if last.value < 0x10FFFF, let next = UnicodeScalar(last.value + 1) {
        scalars.append(next)
        return String(String.UnicodeScalarView(scalars))
      }
    }
    return prefix + "\u{10FFFF}"
  }

  /// 按词书原序读取指定词库的全部词条（供每日词书选词引擎使用）。
  public func fetchEntries(forSourceId sourceId: UUID) throws -> [LexiconEntry] {
    let sql = """
    SELECT id, source_id, word, normalized_word, lemma, phonetic, pos, meaning, tags, example
    FROM lexicon_entries
    WHERE source_id = ?
    ORDER BY id ASC;
    """
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
      throw LexiconStoreError.prepareFailed(lastErrorMessage())
    }
    defer { sqlite3_finalize(stmt) }

    bindText(stmt, index: 1, value: sourceId.uuidString)

    var results: [LexiconEntry] = []
    while sqlite3_step(stmt) == SQLITE_ROW {
      if let entry = readEntry(stmt) {
        results.append(entry)
      }
    }
    return results
  }

  /// 读取指定词库的全部归一化词形集合（用于精确统计词书已背进度）。
  public func fetchNormalizedWords(forSourceId sourceId: UUID) throws -> Set<String> {
    let sql = "SELECT normalized_word FROM lexicon_entries WHERE source_id = ?;"
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
      throw LexiconStoreError.prepareFailed(lastErrorMessage())
    }
    defer { sqlite3_finalize(stmt) }

    bindText(stmt, index: 1, value: sourceId.uuidString)

    var words = Set<String>()
    while sqlite3_step(stmt) == SQLITE_ROW {
      if let word = readText(stmt, index: 0), !word.isEmpty {
        words.insert(word.lowercased())
      }
    }
    return words
  }

  // MARK: - Helpers

  private func bindText(_ stmt: OpaquePointer?, index: Int32, value: String) {
    sqlite3_bind_text(stmt, index, (value as NSString).utf8String, -1, sqliteTransient)
  }

  private func bindOptionalText(_ stmt: OpaquePointer?, index: Int32, value: String?) {
    if let value, !value.isEmpty {
      bindText(stmt, index: index, value: value)
    } else {
      sqlite3_bind_null(stmt, index)
    }
  }

  private func readText(_ stmt: OpaquePointer?, index: Int32) -> String? {
    guard let cString = sqlite3_column_text(stmt, index) else { return nil }
    return String(cString: cString)
  }

  private func readEntry(_ stmt: OpaquePointer?) -> LexiconEntry? {
    let id = sqlite3_column_int64(stmt, 0)
    guard let sourceIdString = readText(stmt, index: 1),
          let sourceId = UUID(uuidString: sourceIdString),
          let word = readText(stmt, index: 2),
          let normalizedWord = readText(stmt, index: 3) else {
      return nil
    }
    let lemma = readText(stmt, index: 4)
    let phonetic = readText(stmt, index: 5)
    let pos = readText(stmt, index: 6)
    let meaning = readText(stmt, index: 7)
    let tagsRaw = readText(stmt, index: 8)
    let tags = tagsRaw?
      .split(separator: ",")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty } ?? []
    let example = readText(stmt, index: 9)

    return LexiconEntry(
      id: id,
      sourceId: sourceId,
      word: word,
      normalizedWord: normalizedWord,
      lemma: lemma,
      phonetic: phonetic,
      pos: pos,
      meaning: meaning,
      tags: tags,
      example: example
    )
  }

  private func lastErrorMessage() -> String {
    String(cString: sqlite3_errmsg(db))
  }
}
