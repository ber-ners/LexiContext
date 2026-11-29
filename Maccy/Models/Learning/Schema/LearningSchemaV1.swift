import Foundation
import SwiftData

/// LexiContext 学习业务库（Learning.sqlite）v1.0.0 冻结 Schema。
/// 后续新增字段或修改表结构时，请新建 `LearningSchemaV2` 并在 `LearningMigrationPlan` 中声明迁移阶段，
/// 严禁直接修改 V1 内已发布的持久化字段定义。
public enum LearningSchemaV1: VersionedSchema {
  public static let versionIdentifier = Schema.Version(1, 0, 0)

  public static var models: [any PersistentModel.Type] {
    [
      Vocabulary.self,
      Capture.self,
      ReviewLog.self,
      LexiconSource.self,
      StudySession.self
    ]
  }

  @Model
  public final class Vocabulary {
    @Attribute(.unique) public var id: UUID
    @Attribute(.unique) public var word: String
    public var displayWord: String
    public var phonetic: String?
    public var partOfSpeech: String?
    public var meaning: String?
    public var customNote: String?
    public var lexiconTags: [String]
    public var matchStatus: String
    public var matchedLexiconName: String?
    public var encounterCount: Int
    public var createdAt: Date
    public var updatedAt: Date

    // MARK: - FSRS Scheduling State
    public var fsrsState: Int
    public var stability: Double
    public var difficulty: Double
    public var elapsedDays: Int
    public var scheduledDays: Int
    public var reps: Int
    public var lapses: Int
    public var lastReviewAt: Date?
    public var dueAt: Date

    // MARK: - Optional Primary Context Pointer & AI Extension Metadata
    public var primaryCaptureId: UUID?
    public var aiEnrichedAt: Date?
    public var aiContextExplanation: String?
    public var aiMorphologyBreakdown: String?
    public var aiExtractedWordsJSON: String?

    @Relationship(deleteRule: .cascade, inverse: \Capture.vocabulary)
    public var captures: [Capture] = []

    @Relationship(deleteRule: .cascade, inverse: \ReviewLog.vocabulary)
    public var reviewLogs: [ReviewLog] = []

    public init(
      id: UUID = UUID(),
      word: String,
      displayWord: String? = nil,
      phonetic: String? = nil,
      partOfSpeech: String? = nil,
      meaning: String? = nil,
      customNote: String? = nil,
      lexiconTags: [String] = [],
      matchStatus: MatchStatus = .unmatched,
      matchedLexiconName: String? = nil,
      encounterCount: Int = 1,
      createdAt: Date = .now,
      updatedAt: Date = .now,
      fsrsState: FSRSState = .new,
      stability: Double = 0,
      difficulty: Double = 0,
      elapsedDays: Int = 0,
      scheduledDays: Int = 0,
      reps: Int = 0,
      lapses: Int = 0,
      lastReviewAt: Date? = nil,
      dueAt: Date = .now,
      primaryCaptureId: UUID? = nil
    ) {
      self.id = id
      self.word = word.lowercased()
      self.displayWord = displayWord ?? word
      self.phonetic = phonetic
      self.partOfSpeech = partOfSpeech
      self.meaning = meaning
      self.customNote = customNote
      self.lexiconTags = lexiconTags
      self.matchStatus = matchStatus.rawValue
      self.matchedLexiconName = matchedLexiconName
      self.encounterCount = encounterCount
      self.createdAt = createdAt
      self.updatedAt = updatedAt
      self.fsrsState = fsrsState.rawValue
      self.stability = stability
      self.difficulty = difficulty
      self.elapsedDays = elapsedDays
      self.scheduledDays = scheduledDays
      self.reps = reps
      self.lapses = lapses
      self.lastReviewAt = lastReviewAt
      self.dueAt = dueAt
      self.primaryCaptureId = primaryCaptureId
    }
  }

  @Model
  public final class Capture {
    @Attribute(.unique) public var id: UUID
    public var surfaceForm: String
    public var rawText: String
    public var contextSentence: String?
    public var contextStatus: String
    public var captureMode: String
    public var sourceAppBundleId: String?
    public var sourceAppName: String?
    public var sourceWindowTitle: String?
    public var capturedAt: Date
    public var vocabulary: Vocabulary?

    public init(
      id: UUID = UUID(),
      surfaceForm: String,
      rawText: String,
      contextSentence: String? = nil,
      contextStatus: ContextStatus = .wordOnly,
      captureMode: CaptureMode = .passiveClipboard,
      sourceAppBundleId: String? = nil,
      sourceAppName: String? = nil,
      sourceWindowTitle: String? = nil,
      capturedAt: Date = .now,
      vocabulary: Vocabulary? = nil
    ) {
      self.id = id
      self.surfaceForm = surfaceForm
      self.rawText = rawText
      self.contextSentence = contextSentence
      self.contextStatus = contextStatus.rawValue
      self.captureMode = captureMode.rawValue
      self.sourceAppBundleId = sourceAppBundleId
      self.sourceAppName = sourceAppName
      self.sourceWindowTitle = sourceWindowTitle
      self.capturedAt = capturedAt
      self.vocabulary = vocabulary
    }
  }

  @Model
  public final class ReviewLog {
    @Attribute(.unique) public var id: UUID
    public var reviewedAt: Date
    public var rating: Int
    public var reviewMode: String
    public var contextCaptureId: UUID?
    public var stabilityBefore: Double
    public var stabilityAfter: Double
    public var difficultyBefore: Double
    public var difficultyAfter: Double
    public var scheduledDays: Int
    public var durationMs: Int
    public var vocabulary: Vocabulary?

    public init(
      id: UUID = UUID(),
      reviewedAt: Date = .now,
      rating: FSRSRating,
      reviewMode: ReviewMode,
      contextCaptureId: UUID? = nil,
      stabilityBefore: Double,
      stabilityAfter: Double,
      difficultyBefore: Double,
      difficultyAfter: Double,
      scheduledDays: Int,
      durationMs: Int,
      vocabulary: Vocabulary? = nil
    ) {
      self.id = id
      self.reviewedAt = reviewedAt
      self.rating = rating.rawValue
      self.reviewMode = reviewMode.rawValue
      self.contextCaptureId = contextCaptureId
      self.stabilityBefore = stabilityBefore
      self.stabilityAfter = stabilityAfter
      self.difficultyBefore = difficultyBefore
      self.difficultyAfter = difficultyAfter
      self.scheduledDays = scheduledDays
      self.durationMs = durationMs
      self.vocabulary = vocabulary
    }
  }

  @Model
  public final class LexiconSource {
    @Attribute(.unique) public var id: UUID
    public var name: String
    public var format: String
    public var priority: Int
    public var isEnabled: Bool
    public var entryCount: Int
    public var importedAt: Date

    public init(
      id: UUID = UUID(),
      name: String,
      format: LexiconFormat,
      priority: Int = 0,
      isEnabled: Bool = true,
      entryCount: Int = 0,
      importedAt: Date = .now
    ) {
      self.id = id
      self.name = name
      self.format = format.rawValue
      self.priority = priority
      self.isEnabled = isEnabled
      self.entryCount = entryCount
      self.importedAt = importedAt
    }
  }

  @Model
  public final class StudySession {
    @Attribute(.unique) public var id: UUID
    public var startedAt: Date
    public var endedAt: Date
    public var durationSeconds: Int
    public var kind: String
    public var sourceSection: String?
    public var sourceAppName: String?
    public var createdAt: Date

    public init(
      id: UUID = UUID(),
      startedAt: Date,
      endedAt: Date,
      durationSeconds: Int,
      kind: String,
      sourceSection: String? = nil,
      sourceAppName: String? = nil,
      createdAt: Date = .now
    ) {
      self.id = id
      self.startedAt = startedAt
      self.endedAt = endedAt
      self.durationSeconds = durationSeconds
      self.kind = kind
      self.sourceSection = sourceSection
      self.sourceAppName = sourceAppName
      self.createdAt = createdAt
    }
  }
}
