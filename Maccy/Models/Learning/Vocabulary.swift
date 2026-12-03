import Foundation
import SwiftData

public typealias Vocabulary = LearningSchemaV1.Vocabulary

extension Vocabulary {
  public var resolvedMatchStatus: MatchStatus {
    get { MatchStatus(rawValue: matchStatus) ?? .unmatched }
    set { matchStatus = newValue.rawValue }
  }

  public var resolvedFSRSState: FSRSState {
    get { FSRSState(rawValue: fsrsState) ?? .new }
    set { fsrsState = newValue.rawValue }
  }

  public var isMastered: Bool {
    stability >= 21.0
  }

  public var aiExtractedWords: [ExtractedWordExplanation] {
    get {
      guard let json = aiExtractedWordsJSON,
            let data = json.data(using: .utf8),
            let decoded = try? JSONDecoder().decode([ExtractedWordExplanation].self, from: data) else {
        return []
      }
      return decoded
    }
    set {
      if newValue.isEmpty {
        aiExtractedWordsJSON = nil
      } else if let data = try? JSONEncoder().encode(newValue),
                let json = String(data: data, encoding: .utf8) {
        aiExtractedWordsJSON = json
      }
    }
  }

  public var primaryCapture: Capture? {
    if let primaryCaptureId, let matched = captures.first(where: { $0.id == primaryCaptureId }) {
      return matched
    }
    if let withSentence = captures
      .filter({ ($0.contextSentence?.isEmpty == false) })
      .sorted(by: { $0.capturedAt > $1.capturedAt })
      .first {
      return withSentence
    }
    return captures.sorted(by: { $0.capturedAt > $1.capturedAt }).first
  }

  /// 转换为 LearningCore 导出器的纯输入模型（不包含 SwiftData 对象）。
  public var exportableRecord: ExportableVocabulary {
    let primary = primaryCapture
    let noteParts = [customNote, aiContextExplanation].compactMap { text -> String? in
      let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
      return (trimmed?.isEmpty == false) ? trimmed : nil
    }
    return ExportableVocabulary(
      word: word,
      displayWord: displayWord,
      phonetic: phonetic,
      partOfSpeech: partOfSpeech,
      meaning: meaning,
      contextSentence: primary?.contextSentence,
      sourceAppName: primary?.sourceAppName,
      lexiconName: matchedLexiconName,
      tags: lexiconTags,
      fsrsState: resolvedFSRSState.displayName,
      stability: stability,
      reps: reps,
      lapses: lapses,
      dueAt: dueAt,
      createdAt: createdAt,
      mnemonicNote: noteParts.isEmpty ? nil : noteParts.joined(separator: "\n")
    )
  }
}
