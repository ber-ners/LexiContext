import Foundation

nonisolated public struct LexiconEntry: Sendable, Identifiable, Hashable, Codable {
  public let id: Int64
  public let sourceId: UUID
  public let word: String
  public let normalizedWord: String
  public let lemma: String?
  public let phonetic: String?
  public let pos: String?
  public let meaning: String?
  public let tags: [String]
  public let example: String?

  public init(
    id: Int64 = 0,
    sourceId: UUID,
    word: String,
    normalizedWord: String,
    lemma: String? = nil,
    phonetic: String? = nil,
    pos: String? = nil,
    meaning: String? = nil,
    tags: [String] = [],
    example: String? = nil
  ) {
    self.id = id
    self.sourceId = sourceId
    self.word = word
    self.normalizedWord = normalizedWord
    self.lemma = lemma
    self.phonetic = phonetic
    self.pos = pos
    self.meaning = meaning
    self.tags = tags
    self.example = example
  }
}

nonisolated public struct LexiconSourceDescriptor: Sendable, Hashable {
  public let id: UUID
  public let name: String
  public let priority: Int
  public let isEnabled: Bool

  public init(id: UUID, name: String, priority: Int, isEnabled: Bool) {
    self.id = id
    self.name = name
    self.priority = priority
    self.isEnabled = isEnabled
  }
}

nonisolated public enum LexiconMatchStrategy: String, Sendable, Equatable {
  case exactSurface
  case exactLemma
  case inflectionFallback
}

nonisolated public struct LexiconMatchResult: Sendable, Equatable {
  public let entry: LexiconEntry
  public let sourceName: String
  public let strategy: LexiconMatchStrategy

  public init(entry: LexiconEntry, sourceName: String, strategy: LexiconMatchStrategy) {
    self.entry = entry
    self.sourceName = sourceName
    self.strategy = strategy
  }
}
