import Defaults
import SwiftUI

enum ReviewQueueScope {
  case dailyCapture
  case wordbook
}

enum ReviewQueueItem: Identifiable {
  case vocabulary(Vocabulary)
  case wordbook(PlannedWordbookItem)

  var id: String {
    switch self {
    case .vocabulary(let vocab):
      return "vocab:\(vocab.id.uuidString)"
    case .wordbook(let item):
      return "plan:\(item.entry.normalizedWord)"
    }
  }

  var normalizedWord: String {
    switch self {
    case .vocabulary(let vocab):
      return vocab.word
    case .wordbook(let item):
      return item.entry.normalizedWord.lowercased()
    }
  }

  var displayWord: String {
    switch self {
    case .vocabulary(let vocab):
      return vocab.displayWord
    case .wordbook(let item):
      return item.entry.word
    }
  }

  var partOfSpeech: String? {
    switch self {
    case .vocabulary(let vocab):
      return vocab.partOfSpeech
    case .wordbook(let item):
      return item.entry.pos
    }
  }

  var phonetic: String? {
    switch self {
    case .vocabulary(let vocab):
      return vocab.phonetic
    case .wordbook(let item):
      return item.entry.phonetic
    }
  }

  var meaning: String? {
    switch self {
    case .vocabulary(let vocab):
      return vocab.meaning
    case .wordbook(let item):
      return item.entry.meaning
    }
  }

  var lexiconName: String? {
    switch self {
    case .vocabulary(let vocab):
      return vocab.matchedLexiconName
    case .wordbook(let item):
      return item.sourceName
    }
  }

  var sentenceText: String? {
    switch self {
    case .vocabulary(let vocab):
      return vocab.primaryCapture?.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines)
    case .wordbook(let item):
      return item.practiceExample?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
  }

  var sentenceLabel: String {
    switch self {
    case .vocabulary(let vocab):
      guard let capture = vocab.primaryCapture else { return NSLocalizedString("Example Sentence", comment: "") }
      if capture.resolvedCaptureMode == .lexiconPlan { return NSLocalizedString("Study Example", comment: "") }
      if capture.resolvedCaptureMode == .manualInput && capture.resolvedContextStatus != .manualAdded {
        return NSLocalizedString("Collect Example", comment: "")
      }
      return NSLocalizedString("Collect Original Sentence", comment: "")
    case .wordbook(let item):
      if item.personalizedExample != nil { return NSLocalizedString("AI Practice Sentence", comment: "") }
      if item.copiedSentence != nil { return NSLocalizedString("Original Sentences Captured Yesterday", comment: "") }
      return item.hasOriginalEntry ? NSLocalizedString("Wordbook Original Example", comment: "") : NSLocalizedString("Study Example", comment: "")
    }
  }

  var surfaceForm: String? {
    switch self {
    case .vocabulary(let vocab):
      return vocab.primaryCapture?.surfaceForm
    case .wordbook(let item):
      return item.entry.word
    }
  }

  var cardState: FSRSCardState {
    switch self {
    case .vocabulary(let vocab):
      return FSRSCardState(
        state: vocab.resolvedFSRSState,
        stability: vocab.stability,
        difficulty: vocab.difficulty,
        elapsedDays: vocab.elapsedDays,
        scheduledDays: vocab.scheduledDays,
        reps: vocab.reps,
        lapses: vocab.lapses,
        lastReviewAt: vocab.lastReviewAt,
        dueAt: vocab.dueAt
      )
    case .wordbook:
      return FSRSCardState()
    }
  }
}

/// 原句主动回忆 + 每日词书 FSRS 复习视图（方案 1 Arc 液态玻璃统一版）。
