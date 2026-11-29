import Foundation

nonisolated public enum ContextStatus: String, Codable, Sendable, CaseIterable {
  case fullSentence
  case wordOnly
  case manualAdded
  case unavailable
}

nonisolated public enum CaptureMode: String, Codable, Sendable, CaseIterable {
  case passiveClipboard
  case hotkeyAX
  case hotkeyFallbackCopy
  case manualInput
  case lexiconPlan
}

nonisolated public enum MatchStatus: String, Codable, Sendable, CaseIterable {
  case matched
  case manualMatched
  case unmatched
}

nonisolated public enum LexiconFormat: String, Codable, Sendable, CaseIterable {
  case ecdictCSV
  case customCSV
  case json
  case txt

  public var displayName: String {
    switch self {
    case .ecdictCSV: return "ECDICT CSV"
    case .customCSV: return "CSV / TSV"
    case .json: return "JSON"
    case .txt: return "TXT 词表"
    }
  }
}

nonisolated public enum FSRSState: Int, Codable, Sendable, CaseIterable {
  case new = 0
  case learning = 1
  case review = 2
  case relearning = 3

  public var displayName: String {
    switch self {
    case .new: return "新词"
    case .learning: return "学习中"
    case .review: return "复习中"
    case .relearning: return "重学中"
    }
  }
}

nonisolated public enum FSRSRating: Int, Codable, Sendable, CaseIterable {
  case again = 1
  case hard = 2
  case good = 3
  case easy = 4

  public var title: String {
    switch self {
    case .again: return "忘记"
    case .hard: return "困难"
    case .good: return "记得"
    case .easy: return "简单"
    }
  }

  public var shortcutKey: String {
    "\(rawValue)"
  }
}

nonisolated public enum ReviewMode: String, Codable, Sendable, CaseIterable {
  case contextRecall
  case clozeTyping

  public var displayName: String {
    switch self {
    case .contextRecall: return "语境回忆"
    case .clozeTyping: return "原句拼写"
    }
  }
}

nonisolated public enum CapturePolicyMode: String, Codable, Sendable, CaseIterable {
  case allEnglishWords
  case lexiconOnly

  public var displayName: String {
    switch self {
    case .allEnglishWords: return "收录全部英文生词（命中词库自动补全）"
    case .lexiconOnly: return "仅收录已导入词库中包含的词汇"
    }
  }
}
