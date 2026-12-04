import Foundation

/// 导出器的纯输入模型：由 App 层把 SwiftData `Vocabulary` 转换为该结构后交给 LearningCore 序列化。
nonisolated public struct ExportableVocabulary: Sendable, Equatable, Identifiable {
  public let id: UUID
  public let word: String
  public let displayWord: String
  public let phonetic: String?
  public let partOfSpeech: String?
  public let meaning: String?
  public let contextSentence: String?
  public let sourceAppName: String?
  public let lexiconName: String?
  public let tags: [String]
  public let fsrsState: String
  public let stability: Double
  public let reps: Int
  public let lapses: Int
  public let dueAt: Date?
  public let createdAt: Date
  public let mnemonicNote: String?

  public init(
    id: UUID = UUID(),
    word: String,
    displayWord: String? = nil,
    phonetic: String? = nil,
    partOfSpeech: String? = nil,
    meaning: String? = nil,
    contextSentence: String? = nil,
    sourceAppName: String? = nil,
    lexiconName: String? = nil,
    tags: [String] = [],
    fsrsState: String = "新词",
    stability: Double = 0,
    reps: Int = 0,
    lapses: Int = 0,
    dueAt: Date? = nil,
    createdAt: Date = .now,
    mnemonicNote: String? = nil
  ) {
    self.id = id
    self.word = word
    self.displayWord = displayWord ?? word
    self.phonetic = phonetic
    self.partOfSpeech = partOfSpeech
    self.meaning = meaning
    self.contextSentence = contextSentence
    self.sourceAppName = sourceAppName
    self.lexiconName = lexiconName
    self.tags = tags
    self.fsrsState = fsrsState
    self.stability = stability
    self.reps = reps
    self.lapses = lapses
    self.dueAt = dueAt
    self.createdAt = createdAt
    self.mnemonicNote = mnemonicNote
  }
}

// MARK: - Anki Compatible TSV

/// 生成 Anki「制表符分隔文本」导入格式：第一行为字段名，其余每行一条笔记。
nonisolated public enum AnkiTSVExporter {
  public static let header = [
    "Word",
    "Phonetic",
    "Meaning",
    "Context",
    "Source",
    "Lexicon",
    "Tags",
    "FSRS State",
    "Reps",
    "Lapses",
    "Due",
    "Mnemonic"
  ]

  public static func export(_ items: [ExportableVocabulary]) -> String {
    let iso = ISO8601DateFormatter()
    var lines = [header.joined(separator: "\t")]
    for item in items {
      let fields = [
        escape(item.displayWord),
        escape(item.phonetic),
        escape(item.meaning),
        escape(item.contextSentence),
        escape(item.sourceAppName),
        escape(item.lexiconName),
        sanitizedTags(item.tags).joined(separator: " "),
        escape(item.fsrsState),
        "\(max(0, item.reps))",
        "\(max(0, item.lapses))",
        item.dueAt.map { iso.string(from: $0) } ?? "",
        escape(item.mnemonicNote)
      ]
      lines.append(fields.joined(separator: "\t"))
    }
    return lines.joined(separator: "\n")
  }

  /// 把字段内换行转换为 Anki 可识别的 `<br>`，制表符转换为 HTML 实体，避免破坏 TSV 列边界。
  /// 用户文本中的 HTML 特殊字符先转义，避免注入 Anki 卡片模板。
  public static func escape(_ value: String?) -> String {
    guard let value else { return "" }
    let normalized = value
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")
    var escaped = normalized
      .replacingOccurrences(of: "&", with: "&amp;")
      .replacingOccurrences(of: "<", with: "&lt;")
      .replacingOccurrences(of: ">", with: "&gt;")
    escaped = escaped.replacingOccurrences(of: "\n", with: "<br>")
    escaped = escaped.replacingOccurrences(of: "\t", with: "&#9;")
    return escaped
  }

  // 批量导出会为每条词条处理多个标签，空白正则只编译一次。
  private static let whitespaceRunRegex = RegexCache.shared.regex(for: #"\s+"#)

  /// Anki 标签不允许空白，也不允许 `:` `,` `[` `]` `{` `}` `"` `'` 等字符。
  public static func sanitizeTag(_ tag: String) -> String? {
    let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    let underscored = whitespaceRunRegex?.stringByReplacingMatches(
      in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed), withTemplate: "_"
    ) ?? trimmed
    let removedReserved = underscored.replacingOccurrences(of: ":", with: "_")
    let cleaned = removedReserved.filter { !",[]{}\"'".contains($0) }
    return cleaned.isEmpty ? nil : cleaned
  }

  public static func sanitizedTags(_ tags: [String]) -> [String] {
    tags.compactMap(sanitizeTag)
  }
}

// MARK: - Markdown Review Notes

nonisolated public enum MarkdownGrouping: String, Sendable, CaseIterable {
  case date
  case lexicon

  public var displayName: String {
    switch self {
    case .date: return "按收录日期"
    case .lexicon: return "按词库"
    }
  }
}

nonisolated public enum MarkdownExporter {
  public static func export(
    _ items: [ExportableVocabulary],
    grouping: MarkdownGrouping,
    calendar: Calendar = .current,
    title: String = "RiC 复习笔记"
  ) -> String {
    var lines = ["# \(title)", "", "共 \(items.count) 条词条", ""]

    switch grouping {
    case .date:
      let grouped = Dictionary(grouping: items) { dayKey($0.createdAt, calendar: calendar) }
      for key in grouped.keys.sorted(by: >) {
        lines.append("## \(key)")
        lines.append("")
        for item in sorted(grouped[key] ?? []) {
          lines.append(contentsOf: render(item))
        }
      }
    case .lexicon:
      let grouped = Dictionary(grouping: items) { item in
        let name = item.lexiconName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (name?.isEmpty == false) ? name! : "未分类"
      }
      for key in grouped.keys.sorted(by: { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }) {
        lines.append("## \(key)")
        lines.append("")
        for item in sorted(grouped[key] ?? []) {
          lines.append(contentsOf: render(item))
        }
      }
    }

    return lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
  }

  private static func sorted(_ items: [ExportableVocabulary]) -> [ExportableVocabulary] {
    items.sorted {
      let order = $0.displayWord.localizedCaseInsensitiveCompare($1.displayWord)
      if order != .orderedSame { return order == .orderedAscending }
      return $0.createdAt > $1.createdAt
    }
  }

  private static func dayKey(_ date: Date, calendar: Calendar) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = calendar.timeZone
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: date)
  }

  private static func render(_ item: ExportableVocabulary) -> [String] {
    var lines: [String] = []
    let phonetic = item.phonetic?.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
    let heading = phonetic.map { "\(item.displayWord) /\($0)/" } ?? item.displayWord
    lines.append("### \(heading)")
    lines.append("")

    if let pos = item.partOfSpeech, !pos.isEmpty {
      lines.append("- **词性**：\(inline(pos))")
    }
    if let meaning = item.meaning, !meaning.isEmpty {
      lines.append("- **释义**：\(inline(meaning))")
    }
    if let context = item.contextSentence, !context.isEmpty {
      lines.append("- **原句**：\(inline(context))")
    }
    if let source = item.sourceAppName, !source.isEmpty {
      lines.append("- **来源**：\(inline(source))")
    }
    if let lexicon = item.lexiconName, !lexicon.isEmpty {
      lines.append("- **词库**：\(inline(lexicon))")
    }
    if !item.tags.isEmpty {
      lines.append("- **标签**：\(item.tags.joined(separator: ", "))")
    }
    lines.append(
      "- **FSRS**：\(item.fsrsState) · 复习 \(max(0, item.reps)) 次 · 遗忘 \(max(0, item.lapses)) 次"
        + " · 稳定度 \(String(format: "%.1f", item.stability))"
    )
    if let note = item.mnemonicNote, !note.isEmpty {
      lines.append("- **助记**：\(inline(note))")
    }
    lines.append("")
    return lines
  }

  private static func inline(_ text: String) -> String {
    text
      .replacingOccurrences(of: "\r\n", with: " ")
      .replacingOccurrences(of: "\n", with: " ")
      .replacingOccurrences(of: "\r", with: " ")
      .replacingOccurrences(of: "\t", with: " ")
      .trimmingCharacters(in: .whitespaces)
  }
}
