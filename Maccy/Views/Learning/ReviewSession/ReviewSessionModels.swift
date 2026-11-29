import Defaults
import SwiftUI

enum ReviewQueueScope: String, CaseIterable, Identifiable {
  case all = "全部"
  case dailyCapture = "日常"
  case wordbook = "词书"

  var id: String { rawValue }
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
      return item.entry.example?.trimmingCharacters(in: .whitespacesAndNewlines)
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
