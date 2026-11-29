import Defaults
import Foundation
import SwiftData

/// 词汇与语境捕获领域仓库：管理生词增删改、按日查询、捕获入库、批量短语拆词、重新匹配与去重合并。
@MainActor
final class VocabularyRepository {
  private let context: ModelContext
  private let lexiconStore: LexiconStore
  private let enabledLexiconDescriptorsProvider: () -> [LexiconSourceDescriptor]
  private let save: () -> Void
  var onAutoAIEnrichmentNeeded: ((Vocabulary) -> Void)?

  init(
    context: ModelContext,
    lexiconStore: LexiconStore,
    enabledLexiconDescriptorsProvider: @escaping () -> [LexiconSourceDescriptor],
    save: @escaping () -> Void
  ) {
    self.context = context
    self.lexiconStore = lexiconStore
    self.enabledLexiconDescriptorsProvider = enabledLexiconDescriptorsProvider
    self.save = save
  }

  func fetchAllVocabularies() -> [Vocabulary] {
    let descriptor = FetchDescriptor<Vocabulary>(
      sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
    )
    return (try? context.fetch(descriptor)) ?? []
  }

  func fetchRecentCaptures(limit: Int = 15) -> [Capture] {
    var descriptor = FetchDescriptor<Capture>(
      sortBy: [SortDescriptor(\.capturedAt, order: .reverse)]
    )
    descriptor.fetchLimit = limit
    return (try? context.fetch(descriptor)) ?? []
  }

  func findVocabulary(byKey key: String) -> Vocabulary? {
    let normalized = key.lowercased()
    let descriptor = FetchDescriptor<Vocabulary>(
      predicate: #Predicate { $0.word == normalized }
    )
    return try? context.fetch(descriptor).first
  }

  func captureDays(for vocabulary: Vocabulary, calendar: Calendar = .current) -> [Date] {
    if vocabulary.captures.isEmpty {
      return [calendar.startOfDay(for: vocabulary.createdAt)]
    }
    var seen = Set<Date>()
    var days: [Date] = []
    for capture in vocabulary.captures {
      let day = calendar.startOfDay(for: capture.capturedAt)
      if seen.insert(day).inserted {
        days.append(day)
      }
    }
    return days.sorted(by: >)
  }

  func isVocabulary(_ vocabulary: Vocabulary, activeOn day: Date, calendar: Calendar = .current) -> Bool {
    if vocabulary.captures.isEmpty {
      return calendar.isDate(vocabulary.createdAt, inSameDayAs: day)
    }
    return vocabulary.captures.contains { calendar.isDate($0.capturedAt, inSameDayAs: day) }
  }

  func latestActivityDate(for vocabulary: Vocabulary, on day: Date? = nil, calendar: Calendar = .current) -> Date {
    if let day {
      if let sameDayLatest = vocabulary.captures
        .filter({ calendar.isDate($0.capturedAt, inSameDayAs: day) })
        .map(\.capturedAt)
        .max() {
        return sameDayLatest
      }
      return vocabulary.createdAt
    }
    return vocabulary.captures.map(\.capturedAt).max() ?? vocabulary.updatedAt
  }

  func activeVocabularyDays(from vocabs: [Vocabulary]? = nil, calendar: Calendar = .current) -> [ActiveVocabularyDay] {
    let source = vocabs ?? fetchAllVocabularies()
    var vocabIdsByDay: [Date: Set<UUID>] = [:]
    var unmatchedIdsByDay: [Date: Set<UUID>] = [:]
    for vocab in source {
      let isUnmatched = vocab.resolvedMatchStatus == .unmatched
      for day in captureDays(for: vocab, calendar: calendar) {
        vocabIdsByDay[day, default: []].insert(vocab.id)
        if isUnmatched {
          unmatchedIdsByDay[day, default: []].insert(vocab.id)
        }
      }
    }
    return vocabIdsByDay
      .map {
        ActiveVocabularyDay(
          date: $0.key,
          count: $0.value.count,
          unmatchedCount: unmatchedIdsByDay[$0.key]?.count ?? 0
        )
      }
      .sorted { $0.date > $1.date }
  }

  func mostRecentActiveDay(
    excluding excludedDay: Date? = nil,
    from vocabs: [Vocabulary]? = nil,
    calendar: Calendar = .current
  ) -> ActiveVocabularyDay? {
    let days = activeVocabularyDays(from: vocabs, calendar: calendar)
    guard let excludedDay else { return days.first }
    return days.first { !calendar.isDate($0.date, inSameDayAs: excludedDay) }
  }

  func recordCapturedCandidate(
    _ candidate: FilteredCaptureCandidate,
    matchResult: LexiconMatchResult?,
    deferSave: Bool = false
  ) -> CaptureOutcome {
    let canonicalKey = (matchResult?.entry.normalizedWord ?? candidate.lemma ?? candidate.normalizedWord).lowercased()

    if let existing = findVocabulary(byKey: canonicalKey) {
      let normalizedSentence = candidate.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines)
      let duplicateSentence = normalizedSentence != nil && existing.captures.contains {
        $0.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(normalizedSentence!) == .orderedSame
      }

      existing.encounterCount += 1
      existing.updatedAt = candidate.capturedAt

      if existing.resolvedMatchStatus == .unmatched, let matchResult {
        applyLexiconMatch(matchResult, to: existing, status: .matched)
      }

      if !duplicateSentence {
        let capture = Capture(
          surfaceForm: candidate.surfaceForm,
          rawText: candidate.surfaceForm,
          contextSentence: candidate.contextSentence,
          contextStatus: candidate.contextStatus,
          captureMode: candidate.captureMode,
          sourceAppBundleId: candidate.sourceAppBundleId,
          sourceAppName: candidate.sourceAppName,
          sourceWindowTitle: candidate.sourceWindowTitle,
          capturedAt: candidate.capturedAt,
          vocabulary: existing
        )
        context.insert(capture)
        existing.captures.append(capture)
        if candidate.contextSentence != nil {
          let currentPrimaryIsPlan = existing.primaryCapture?.resolvedCaptureMode == .lexiconPlan
          if existing.primaryCaptureId == nil || currentPrimaryIsPlan {
            existing.primaryCaptureId = capture.id
          }
        }
      }

      if !deferSave { save() }
      return .appendedContext(word: existing.displayWord, matchedLexicon: existing.matchedLexiconName)
    }

    let displayWord = matchResult?.entry.word ?? candidate.lemma ?? candidate.surfaceForm
    let vocab = Vocabulary(
      word: canonicalKey,
      displayWord: displayWord,
      phonetic: matchResult?.entry.phonetic,
      partOfSpeech: matchResult?.entry.pos ?? candidate.inferredPartOfSpeech,
      meaning: matchResult?.entry.meaning,
      lexiconTags: matchResult?.entry.tags ?? [],
      matchStatus: matchResult != nil ? .matched : .unmatched,
      matchedLexiconName: matchResult?.sourceName,
      encounterCount: 1,
      createdAt: candidate.capturedAt,
      updatedAt: candidate.capturedAt,
      dueAt: candidate.capturedAt
    )

    let capture = Capture(
      surfaceForm: candidate.surfaceForm,
      rawText: candidate.surfaceForm,
      contextSentence: candidate.contextSentence,
      contextStatus: candidate.contextStatus,
      captureMode: candidate.captureMode,
      sourceAppBundleId: candidate.sourceAppBundleId,
      sourceAppName: candidate.sourceAppName,
      sourceWindowTitle: candidate.sourceWindowTitle,
      capturedAt: candidate.capturedAt,
      vocabulary: vocab
    )

    vocab.primaryCaptureId = candidate.contextSentence != nil ? capture.id : nil
    context.insert(vocab)
    context.insert(capture)
    vocab.captures.append(capture)
    if !deferSave { save() }

    if matchResult == nil {
      onAutoAIEnrichmentNeeded?(vocab)
    }

    return .created(word: vocab.displayWord, matchedLexicon: vocab.matchedLexiconName)
  }

  @discardableResult
  func addManualVocabulary(
    word: String,
    surfaceForm: String? = nil,
    contextSentence: String? = nil,
    matchResult: LexiconMatchResult? = nil,
    customMeaning: String? = nil,
    customNote: String? = nil,
    sourceAppName: String? = nil,
    sourceAppBundleId: String? = nil
  ) -> Vocabulary {
    let cleanedWord = LexiconImporter.normalizeKey(word)
    let canonicalKey = (matchResult?.entry.normalizedWord ?? cleanedWord).lowercased()
    let sentenceTrimmed = contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines)
    let validSentence = sentenceTrimmed?.isEmpty == false ? sentenceTrimmed : nil
    let resolvedAppName = (sourceAppName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
      ? sourceAppName!
      : "手动添加"

    if let existing = findVocabulary(byKey: canonicalKey) {
      existing.encounterCount += 1
      existing.updatedAt = .now
      if let customMeaning, !customMeaning.isEmpty { existing.meaning = customMeaning }
      if let customNote, !customNote.isEmpty { existing.customNote = customNote }
      if let matchResult {
        applyLexiconMatch(matchResult, to: existing, status: .manualMatched)
      }
      if let validSentence {
        let capture = Capture(
          surfaceForm: surfaceForm ?? word,
          rawText: word,
          contextSentence: validSentence,
          contextStatus: .manualAdded,
          captureMode: .manualInput,
          sourceAppBundleId: sourceAppBundleId,
          sourceAppName: resolvedAppName,
          capturedAt: .now,
          vocabulary: existing
        )
        context.insert(capture)
        existing.captures.append(capture)
        existing.primaryCaptureId = capture.id
      }
      save()
      return existing
    }

    let vocab = Vocabulary(
      word: canonicalKey,
      displayWord: matchResult?.entry.word ?? word.trimmingCharacters(in: .whitespacesAndNewlines),
      phonetic: matchResult?.entry.phonetic,
      partOfSpeech: matchResult?.entry.pos,
      meaning: customMeaning?.isEmpty == false ? customMeaning : matchResult?.entry.meaning,
      customNote: customNote?.isEmpty == false ? customNote : nil,
      lexiconTags: matchResult?.entry.tags ?? [],
      matchStatus: matchResult != nil ? .matched : .unmatched,
      matchedLexiconName: matchResult?.sourceName,
      encounterCount: 1,
      createdAt: .now,
      updatedAt: .now,
      dueAt: .now
    )

    let capture = Capture(
      surfaceForm: surfaceForm ?? word,
      rawText: word,
      contextSentence: validSentence ?? matchResult?.entry.example,
      contextStatus: validSentence != nil ? .manualAdded : (matchResult?.entry.example != nil ? .fullSentence : .wordOnly),
      captureMode: .manualInput,
      sourceAppBundleId: sourceAppBundleId,
      sourceAppName: resolvedAppName,
      capturedAt: .now,
      vocabulary: vocab
    )
    vocab.primaryCaptureId = capture.contextSentence != nil ? capture.id : nil

    context.insert(vocab)
    context.insert(capture)
    vocab.captures.append(capture)
    save()
    return vocab
  }

  func bindLexiconEntry(_ entry: LexiconEntry, sourceName: String, to vocabulary: Vocabulary) {
    vocabulary.phonetic = entry.phonetic ?? vocabulary.phonetic
    vocabulary.partOfSpeech = entry.pos ?? vocabulary.partOfSpeech
    vocabulary.meaning = entry.meaning ?? vocabulary.meaning
    vocabulary.lexiconTags = entry.tags
    vocabulary.matchedLexiconName = sourceName
    vocabulary.resolvedMatchStatus = .manualMatched
    vocabulary.updatedAt = .now
    save()
  }

  func applyFallbackMeaning(_ meaning: String, sourceName: String, to vocabulary: Vocabulary) {
    let trimmed = meaning.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    vocabulary.meaning = trimmed
    if vocabulary.resolvedMatchStatus == .unmatched {
      vocabulary.matchedLexiconName = sourceName
    }
    vocabulary.updatedAt = .now
    save()
  }

  func rematchAllUnmatchedVocabularies() async -> Int {
    let sources = enabledLexiconDescriptorsProvider()
    guard !sources.isEmpty else { return 0 }

    let matcher = LexiconMatcher(store: lexiconStore)
    let unmatched = fetchAllVocabularies().filter { $0.resolvedMatchStatus == .unmatched }
    var matchedCount = 0

    for vocab in unmatched {
      let sentence = vocab.primaryCapture?.contextSentence
      let surface = vocab.primaryCapture?.surfaceForm ?? vocab.displayWord
      guard let result = try? await matcher.match(
        surfaceForm: surface,
        lemma: vocab.word,
        contextSentence: sentence,
        sources: sources
      ) else {
        continue
      }

      let targetKey = result.entry.normalizedWord.lowercased()
      if targetKey != vocab.word,
         let existingTarget = findVocabulary(byKey: targetKey),
         existingTarget.id != vocab.id {
        mergeVocabulary(source: vocab, into: existingTarget, matchResult: result)
      } else {
        if targetKey != vocab.word {
          vocab.word = targetKey
          vocab.displayWord = result.entry.word
        }
        applyLexiconMatch(result, to: vocab, status: .matched)
      }
      matchedCount += 1
    }

    if matchedCount > 0 {
      save()
    }
    return matchedCount
  }

  func fetchUnmatchedMultiWordVocabularies(from source: [Vocabulary]? = nil) -> [Vocabulary] {
    let all = source ?? fetchAllVocabularies()
    return all.filter { vocab in
      vocab.resolvedMatchStatus == .unmatched &&
        CaptureFilterPipeline.extractContentEnglishWords(from: vocab.displayWord).count >= 2
    }
  }

  @discardableResult
  func batchExtractUnmatchedPhrases(
    vocabularies: [Vocabulary]? = nil,
    deleteOriginals: Bool = true,
    filterCodeTokens: Bool = Defaults[.filterCodeTokens]
  ) async -> LearningRepository.BatchPhraseExtractionResult {
    let targets = vocabularies ?? fetchUnmatchedMultiWordVocabularies()
    guard !targets.isEmpty else {
      return LearningRepository.BatchPhraseExtractionResult(
        processedPhraseCount: 0,
        extractedWordCount: 0,
        matchedWordCount: 0,
        deletedOriginalCount: 0,
        firstExtractedVocabularyId: nil
      )
    }

    let sources = enabledLexiconDescriptorsProvider()
    let matcher = LexiconMatcher(store: lexiconStore)

    var processedPhraseCount = 0
    var extractedKeys = Set<String>()
    var matchedKeys = Set<String>()
    var deletedOriginalCount = 0
    var firstExtractedId: UUID?

    for vocab in targets {
      let primaryCap = vocab.primaryCapture ?? vocab.captures.first
      let rawSentence = primaryCap?.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines)
      let resolvedSentence = (rawSentence?.isEmpty == false) ? rawSentence! : vocab.displayWord

      let syntheticCandidate = FilteredCaptureCandidate(
        surfaceForm: vocab.displayWord,
        normalizedWord: vocab.word,
        lemma: nil,
        inferredPartOfSpeech: vocab.partOfSpeech,
        textKind: .sentence,
        contextSentence: resolvedSentence,
        contextStatus: .fullSentence,
        captureMode: primaryCap?.resolvedCaptureMode ?? .passiveClipboard,
        sourceAppBundleId: primaryCap?.sourceAppBundleId,
        sourceAppName: primaryCap?.sourceAppName,
        sourceWindowTitle: primaryCap?.sourceWindowTitle,
        capturedAt: primaryCap?.capturedAt ?? vocab.createdAt
      )

      let extractedCandidates = CaptureFilterPipeline.extractVocabularyCandidates(
        from: syntheticCandidate,
        filterCodeTokens: filterCodeTokens
      )
      guard !extractedCandidates.isEmpty else { continue }

      var recordedInThisPhrase = 0
      for wordCandidate in extractedCandidates {
        let wordMatch = try? await matcher.match(
          surfaceForm: wordCandidate.surfaceForm,
          lemma: wordCandidate.lemma,
          contextSentence: wordCandidate.contextSentence,
          sources: sources
        )

        if Defaults[.capturePolicyMode] == .lexiconOnly && wordMatch == nil {
          continue
        }

        let canonicalKey = (wordMatch?.entry.normalizedWord ?? wordCandidate.lemma ?? wordCandidate.normalizedWord).lowercased()
        let outcome = recordCapturedCandidate(wordCandidate, matchResult: wordMatch)
        switch outcome {
        case .created, .appendedContext:
          recordedInThisPhrase += 1
          extractedKeys.insert(canonicalKey)
          if wordMatch != nil {
            matchedKeys.insert(canonicalKey)
          }
          if firstExtractedId == nil, let createdVocab = findVocabulary(byKey: canonicalKey) {
            firstExtractedId = createdVocab.id
          }
        case .deduplicated, .queued, .skipped:
          break
        }
      }

      if recordedInThisPhrase > 0 {
        processedPhraseCount += 1
        if deleteOriginals {
          context.delete(vocab)
          deletedOriginalCount += 1
        }
      }
    }

    if processedPhraseCount > 0 || deletedOriginalCount > 0 {
      save()
    }

    return LearningRepository.BatchPhraseExtractionResult(
      processedPhraseCount: processedPhraseCount,
      extractedWordCount: extractedKeys.count,
      matchedWordCount: matchedKeys.count,
      deletedOriginalCount: deletedOriginalCount,
      firstExtractedVocabularyId: firstExtractedId
    )
  }

  func mergeVocabulary(source: Vocabulary, into target: Vocabulary, matchResult: LexiconMatchResult? = nil) {
    target.encounterCount += source.encounterCount
    target.updatedAt = max(target.updatedAt, source.updatedAt)

    if let srcNote = source.customNote?.trimmingCharacters(in: .whitespacesAndNewlines), !srcNote.isEmpty {
      if let dstNote = target.customNote?.trimmingCharacters(in: .whitespacesAndNewlines), !dstNote.isEmpty {
        if !dstNote.contains(srcNote) {
          target.customNote = "\(dstNote)\n\(srcNote)"
        }
      } else {
        target.customNote = srcNote
      }
    }

    if let reviewedAt = source.lastReviewAt, target.lastReviewAt.map({ reviewedAt > $0 }) ?? true {
      target.resolvedFSRSState = source.resolvedFSRSState
      target.stability = source.stability
      target.difficulty = source.difficulty
      target.elapsedDays = source.elapsedDays
      target.scheduledDays = source.scheduledDays
      target.reps = source.reps
      target.lapses = source.lapses
      target.lastReviewAt = reviewedAt
      target.dueAt = source.dueAt
    }

    var captureIDsBySentence: [String: UUID] = [:]
    for capture in target.captures {
      if let sentence = capture.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
         !sentence.isEmpty {
        captureIDsBySentence[sentence] = capture.id
      }
    }

    var replacementCaptureIDs: [UUID: UUID] = [:]
    for capture in source.captures {
      if let sentence = capture.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
         !sentence.isEmpty {
        if let existingID = captureIDsBySentence[sentence] {
          replacementCaptureIDs[capture.id] = existingID
          context.delete(capture)
          continue
        }
        captureIDsBySentence[sentence] = capture.id
      }
      capture.vocabulary = target
      target.captures.append(capture)
      if target.primaryCaptureId == nil && capture.contextSentence != nil {
        target.primaryCaptureId = capture.id
      }
    }
    source.captures.removeAll()

    for log in source.reviewLogs {
      if let captureID = log.contextCaptureId, let replacementID = replacementCaptureIDs[captureID] {
        log.contextCaptureId = replacementID
      }
      log.vocabulary = target
      target.reviewLogs.append(log)
    }
    source.reviewLogs.removeAll()

    if target.resolvedMatchStatus == .unmatched, let matchResult {
      applyLexiconMatch(matchResult, to: target, status: .matched)
    }

    context.delete(source)
  }

  func addContextSentence(_ sentence: String, to vocabulary: Vocabulary) {
    let trimmed = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    let capture = Capture(
      surfaceForm: vocabulary.displayWord,
      rawText: vocabulary.displayWord,
      contextSentence: trimmed,
      contextStatus: .manualAdded,
      captureMode: .manualInput,
      sourceAppName: "手动补充",
      capturedAt: .now,
      vocabulary: vocabulary
    )
    context.insert(capture)
    vocabulary.captures.append(capture)
    vocabulary.primaryCaptureId = capture.id
    vocabulary.updatedAt = .now
    save()
  }

  func deleteVocabulary(_ vocabulary: Vocabulary) {
    context.delete(vocabulary)
    save()
  }

  func deleteCapture(_ capture: Capture, from vocabulary: Vocabulary) {
    let removedId = capture.id
    vocabulary.captures.removeAll { $0.id == removedId }
    context.delete(capture)

    if vocabulary.primaryCaptureId == removedId {
      let fallback = vocabulary.captures
        .filter { !($0.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }
        .sorted { $0.capturedAt > $1.capturedAt }
        .first
      vocabulary.primaryCaptureId = fallback?.id
    }

    vocabulary.updatedAt = .now
    save()
  }

  private func applyLexiconMatch(_ result: LexiconMatchResult, to vocabulary: Vocabulary, status: MatchStatus) {
    vocabulary.phonetic = result.entry.phonetic ?? vocabulary.phonetic
    vocabulary.partOfSpeech = result.entry.pos ?? vocabulary.partOfSpeech
    vocabulary.meaning = result.entry.meaning ?? vocabulary.meaning
    vocabulary.lexiconTags = result.entry.tags
    vocabulary.matchedLexiconName = result.sourceName
    vocabulary.resolvedMatchStatus = status
    vocabulary.updatedAt = .now
  }
}
