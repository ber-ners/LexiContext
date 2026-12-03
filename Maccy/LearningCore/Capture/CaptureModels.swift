import Foundation

/// 从原始剪贴板数据里只解码有限前缀，避免整段超大文本进入内存。
nonisolated public enum CaptureTextBound: Sendable {
  /// 1500 字符覆盖当前最宽松的整句上限（额外 UTF-8 字节余量处理多字节字符）。
  public static let maxCharacters = 1500

  public static func decodedPrefix(
    from data: Data,
    maxCharacters: Int = maxCharacters
  ) -> String {
    let byteLimit = maxCharacters * 4 + 8
    var prefix = data.prefix(byteLimit)
    // 截断点可能落在 UTF-8 多字节序列中间，逐步退让直到可解码。
    while !prefix.isEmpty, String(data: prefix, encoding: .utf8) == nil {
      prefix = prefix.dropLast()
    }
    guard let text = String(data: prefix, encoding: .utf8) else { return "" }
    return String(text.prefix(maxCharacters))
  }

  public static func truncating(_ text: String, maxCharacters: Int = maxCharacters) -> String {
    text.count <= maxCharacters ? text : String(text.prefix(maxCharacters))
  }
}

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

/// 收录规则模式：控制捕获管线接受哪些粒度的英文文本。
nonisolated public enum CaptureIntakeMode: String, CaseIterable, Codable, Sendable, Identifiable {
  case smart
  case wordOnly
  case phraseOnly
  case sentenceOnly

  public var id: String { rawValue }

  public var displayName: String {
    switch self {
    case .smart: return NSLocalizedString("Smart Detection", comment: "")
    case .wordOnly: return NSLocalizedString("Word", comment: "")
    case .phraseOnly: return NSLocalizedString("Phrase", comment: "")
    case .sentenceOnly: return NSLocalizedString("Sentence", comment: "")
    }
  }

  public var summary: String {
    switch self {
    case .smart:
      return NSLocalizedString("Words are collected individually; phrases stay intact by default, and sentences keep their original context with optional word extraction. Duplicates are removed automatically.", comment: "")
    case .wordOnly:
      return NSLocalizedString("Collect only single English words; automatically skip phrases and full sentences.", comment: "")
    case .phraseOnly:
      return NSLocalizedString("Collect only English phrases of 2–4 words; skip single words and long sentences.", comment: "")
    case .sentenceOnly:
      return NSLocalizedString("Collect only complete English sentences (more than 4 words), preserving the full original context.", comment: "")
    }
  }
}

/// 用户自定义正则表达式过滤规则（支持独立启用/停用）。
nonisolated public struct CustomRegexFilterRule: Codable, Identifiable, Hashable, Sendable {
  public let id: UUID
  public var name: String
  public var pattern: String
  public var isEnabled: Bool

  public init(
    id: UUID = UUID(),
    name: String = "",
    pattern: String,
    isEnabled: Bool = true
  ) {
    self.id = id
    self.name = name
    self.pattern = pattern
    self.isEnabled = isEnabled
  }
}

nonisolated public struct CaptureFilterConfig: Sendable, Equatable {
  public var maxLength: Int
  public var maxSentenceLength: Int
  public var intakeMode: CaptureIntakeMode
  public var filterURLsAndEmails: Bool
  public var filterFilePaths: Bool
  public var filterTerminalCommands: Bool
  public var filterCodeTokens: Bool
  public var filterSensitiveInfo: Bool
  public var allowWholeSentenceCapture: Bool
  public var customIgnoreRegexPatterns: [String]
  public var deduplicationWindowSeconds: TimeInterval

  public init(
    maxLength: Int = 300,
    maxSentenceLength: Int = 400,
    intakeMode: CaptureIntakeMode = .smart,
    filterURLsAndEmails: Bool = true,
    filterFilePaths: Bool = true,
    filterTerminalCommands: Bool = true,
    filterCodeTokens: Bool = true,
    filterSensitiveInfo: Bool = true,
    allowWholeSentenceCapture: Bool = true,
    customIgnoreRegexPatterns: [String] = [],
    deduplicationWindowSeconds: TimeInterval = 60
  ) {
    self.maxLength = maxLength
    self.maxSentenceLength = maxSentenceLength
    self.intakeMode = intakeMode
    self.filterURLsAndEmails = filterURLsAndEmails
    self.filterFilePaths = filterFilePaths
    self.filterTerminalCommands = filterTerminalCommands
    self.filterCodeTokens = filterCodeTokens
    self.filterSensitiveInfo = filterSensitiveInfo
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
  case clipboardNoise
  case customRegexMatched
  case nonEnglish
  case wholeSentenceIgnored
  case intakeModeExcluded
  case duplicateWithinWindow
  case notInLexiconPolicy
  case queueFull
  case persistenceFailed
  case capturePaused

  public var localizedDescription: String {
    switch self {
    case .emptyOrTooShort: return NSLocalizedString("Text Is Empty or Too Short", comment: "")
    case .tooLong: return NSLocalizedString("Exceeds Maximum Length", comment: "")
    case .urlOrEmailOrPath: return NSLocalizedString("Matched URL, email or file path filter", comment: "")
    case .numericOrPunctuation: return NSLocalizedString("Numbers or Punctuation Only", comment: "")
    case .uuidOrHex: return NSLocalizedString("UUID or Hexadecimal Hash", comment: "")
    case .codeToken: return NSLocalizedString("Matched code snippet or identifier filter", comment: "")
    case .clipboardNoise: return NSLocalizedString("Matched terminal command, error log or sensitive data filter", comment: "")
    case .customRegexMatched: return NSLocalizedString("Matched custom regular expression rule", comment: "")
    case .nonEnglish: return NSLocalizedString("Non-English Text", comment: "")
    case .wholeSentenceIgnored: return NSLocalizedString("Keep Original Sentence Context Is Off", comment: "")
    case .intakeModeExcluded: return NSLocalizedString("Excluded by the current capture mode", comment: "")
    case .duplicateWithinWindow: return NSLocalizedString("Duplicate capture within 60 seconds ignored", comment: "")
    case .notInLexiconPolicy: return NSLocalizedString("No Match in Enabled Lexicons", comment: "")
    case .queueFull: return NSLocalizedString("Capture Queue Full", comment: "")
    case .persistenceFailed: return NSLocalizedString("Failed to Save Data", comment: "")
    case .capturePaused: return NSLocalizedString("Capture Paused", comment: "")
    }
  }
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
