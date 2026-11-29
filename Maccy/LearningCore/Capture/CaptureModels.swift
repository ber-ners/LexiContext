import Foundation

nonisolated public struct RawCaptureEvent: Sendable, Equatable {
  public let rawText: String
  public let contextSentence: String?
  public let contextStatus: ContextStatus
  public let captureMode: CaptureMode
  public let sourceAppBundleId: String?
  public let sourceAppName: String?
  public let sourceWindowTitle: String?
  public let capturedAt: Date

  public init(
    rawText: String,
    contextSentence: String? = nil,
    contextStatus: ContextStatus,
    captureMode: CaptureMode,
    sourceAppBundleId: String? = nil,
    sourceAppName: String? = nil,
    sourceWindowTitle: String? = nil,
    capturedAt: Date = .now
  ) {
    self.rawText = rawText
    self.contextSentence = contextSentence
    self.contextStatus = contextStatus
    self.captureMode = captureMode
    self.sourceAppBundleId = sourceAppBundleId
    self.sourceAppName = sourceAppName
    self.sourceWindowTitle = sourceWindowTitle
    self.capturedAt = capturedAt
  }
}

nonisolated public enum CaptureTextKind: String, Sendable, Equatable {
  case word
  case phrase
  case sentence
}

nonisolated public struct CaptureFilterConfig: Sendable, Equatable {
  public var maxLength: Int
  public var maxSentenceLength: Int
  public var filterCodeTokens: Bool
  public var allowWholeSentenceCapture: Bool
  public var customIgnoreRegexPatterns: [String]
  public var deduplicationWindowSeconds: TimeInterval

  public init(
    maxLength: Int = 300,
    maxSentenceLength: Int = 400,
    filterCodeTokens: Bool = true,
    allowWholeSentenceCapture: Bool = true,
    customIgnoreRegexPatterns: [String] = [],
    deduplicationWindowSeconds: TimeInterval = 60
  ) {
    self.maxLength = maxLength
    self.maxSentenceLength = maxSentenceLength
    self.filterCodeTokens = filterCodeTokens
    self.allowWholeSentenceCapture = allowWholeSentenceCapture
    self.customIgnoreRegexPatterns = customIgnoreRegexPatterns
    self.deduplicationWindowSeconds = deduplicationWindowSeconds
  }
}

nonisolated public enum CaptureSkipReason: String, Sendable, Equatable {
  case emptyOrTooShort
  case tooLong
  case urlOrEmailOrPath
  case numericOrPunctuation
  case uuidOrHex
  case codeToken
  case customRegexMatched
  case nonEnglish
  case wholeSentenceIgnored
  case duplicateWithinWindow
  case notInLexiconPolicy
  case queueFull
}

nonisolated public struct FilteredCaptureCandidate: Sendable, Equatable {
  public let surfaceForm: String
  public let normalizedWord: String
  public let lemma: String?
  public let inferredPartOfSpeech: String?
  public let textKind: CaptureTextKind
  public let contextSentence: String?
  public let contextStatus: ContextStatus
  public let captureMode: CaptureMode
  public let sourceAppBundleId: String?
  public let sourceAppName: String?
  public let sourceWindowTitle: String?
  public let capturedAt: Date

  public init(
    surfaceForm: String,
    normalizedWord: String,
    lemma: String?,
    inferredPartOfSpeech: String?,
    textKind: CaptureTextKind,
    contextSentence: String?,
    contextStatus: ContextStatus,
    captureMode: CaptureMode,
    sourceAppBundleId: String? = nil,
    sourceAppName: String? = nil,
    sourceWindowTitle: String? = nil,
    capturedAt: Date = .now
  ) {
    self.surfaceForm = surfaceForm
    self.normalizedWord = normalizedWord
    self.lemma = lemma
    self.inferredPartOfSpeech = inferredPartOfSpeech
    self.textKind = textKind
    self.contextSentence = contextSentence
    self.contextStatus = contextStatus
    self.captureMode = captureMode
    self.sourceAppBundleId = sourceAppBundleId
    self.sourceAppName = sourceAppName
    self.sourceWindowTitle = sourceWindowTitle
    self.capturedAt = capturedAt
  }
}

nonisolated public enum CaptureFilterResult: Sendable, Equatable {
  case accepted(FilteredCaptureCandidate)
  case skipped(CaptureSkipReason)
}

nonisolated public enum CaptureOutcome: Sendable, Equatable {
  case created(word: String, matchedLexicon: String?)
  case appendedContext(word: String, matchedLexicon: String?)
  case deduplicated(word: String)
  case queued
  case skipped(CaptureSkipReason)
}
