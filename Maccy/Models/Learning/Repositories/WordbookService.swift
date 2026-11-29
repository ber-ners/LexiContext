import Defaults
import Foundation
import SwiftData

/// 每日词书计划领域服务：基于昨日捕获锚点生成每日背诵清单并懒实例化新词。
@MainActor
final class WordbookService {
  private let context: ModelContext
  private let lexiconStore: LexiconStore
  private let lexiconSourceRepository: LexiconSourceRepository
  private let vocabularyRepository: VocabularyRepository
  private let dataVersionProvider: () -> Int
  private let bumpDataVersion: () -> Void
  private let save: () -> Void
  private var wordbookPlanRequestID: UUID?

  init(
    context: ModelContext,
    lexiconStore: LexiconStore,
    lexiconSourceRepository: LexiconSourceRepository,
    vocabularyRepository: VocabularyRepository,
    dataVersionProvider: @escaping () -> Int,
    bumpDataVersion: @escaping () -> Void,
    save: @escaping () -> Void
  ) {
    self.context = context
    self.lexiconStore = lexiconStore
    self.lexiconSourceRepository = lexiconSourceRepository
    self.vocabularyRepository = vocabularyRepository
    self.dataVersionProvider = dataVersionProvider
    self.bumpDataVersion = bumpDataVersion
    self.save = save
  }

  func activeWordbookSource() -> LexiconSource? {
    guard let idString = Defaults[.activeWordbookId], let uuid = UUID(uuidString: idString) else {
      return nil
    }
    return lexiconSourceRepository.fetchLexiconSources().first { $0.id == uuid }
  }

  func setActiveWordbook(_ source: LexiconSource?) {
    if let source {
      if !source.isEnabled {
        source.isEnabled = true
      }
      Defaults[.activeWordbookId] = source.id.uuidString
    } else {
      Defaults[.activeWordbookId] = nil
    }
    Defaults[.cachedDailyWordbookPlan] = nil
    save()
  }

  func updateDailyWordbookLimit(_ limit: Int) {
    let clamped = min(max(limit, 5), 200)
    guard Defaults[.dailyWordbookWordLimit] != clamped else { return }
    Defaults[.dailyWordbookWordLimit] = clamped
    Defaults[.cachedDailyWordbookPlan] = nil
    bumpDataVersion()
  }

  func fetchYesterdayAnchors(now: Date = .now, calendar: Calendar = .current) -> [WordbookAnchor] {
    let todayStart = calendar.startOfDay(for: now)
    guard let yesterdayStart = calendar.date(byAdding: .day, value: -1, to: todayStart) else {
      return []
    }
    let captures = (try? context.fetch(FetchDescriptor<Capture>(
      sortBy: [SortDescriptor(\.capturedAt, order: .reverse)]
    ))) ?? []

    var sentencesByKey: [String: [String]] = [:]
    var displayByKey: [String: String] = [:]
    var orderedKeys: [String] = []

    for capture in captures {
      guard capture.capturedAt >= yesterdayStart && capture.capturedAt < todayStart else { continue }
      guard capture.resolvedCaptureMode != .lexiconPlan else { continue }

      let rawKey = capture.vocabulary?.word ?? LexiconImporter.normalizeKey(capture.surfaceForm)
      let key = rawKey.lowercased()
      guard !key.isEmpty else { continue }

      if displayByKey[key] == nil {
        displayByKey[key] = capture.vocabulary?.displayWord ?? capture.surfaceForm
        orderedKeys.append(key)
      }
      if let sentence = capture.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines),
         !sentence.isEmpty {
        var existing = sentencesByKey[key] ?? []
        if !existing.contains(sentence) {
          existing.append(sentence)
          sentencesByKey[key] = existing
        }
      }
    }

    return orderedKeys.map { key in
      WordbookAnchor(
        normalizedWord: key,
        displayWord: displayByKey[key] ?? key,
        contextSentences: sentencesByKey[key] ?? []
      )
    }
  }

  func loadTodayWordbookQueue(forceRefresh: Bool = false, now: Date = .now) async -> LearningRepository.TodayWordbookQueueState? {
    guard !Task.isCancelled, let source = activeWordbookSource() else { return nil }
    let sourceId = source.id
    let sourceName = source.name
    let dailyLimit = max(1, Defaults[.dailyWordbookWordLimit])
    let dayKey = DailyWordbookPlanner.dayKey(for: now)
    let anchors = fetchYesterdayAnchors(now: now)
    let anchorSignature = DailyWordbookPlanner.anchorSignature(for: anchors)
    var learnedWords = Set(vocabularyRepository.fetchAllVocabularies().map(\.word))
    let currentDataVersion = dataVersionProvider()
    let plannedItems: [PlannedWordbookItem]

    if !forceRefresh,
       let cached = Defaults[.cachedDailyWordbookPlan],
       cached.dayKey == dayKey,
       cached.sourceId == sourceId,
       cached.dailyLimit == dailyLimit,
       cached.anchorSignature == anchorSignature {
      plannedItems = cached.items
    } else {
      let requestID = UUID()
      wordbookPlanRequestID = requestID
      let store = lexiconStore
      let initialLearnedWords = learnedWords
      let planning = Task.detached(priority: .userInitiated) { () -> [PlannedWordbookItem]? in
        guard !Task.isCancelled,
              let entries = try? await store.fetchEntries(forSourceId: sourceId),
              !Task.isCancelled else { return nil }
        return DailyWordbookPlanner.buildDailyPlan(
          candidates: entries,
          sourceName: sourceName,
          anchors: anchors,
          excludingNormalizedWords: initialLearnedWords,
          dailyLimit: dailyLimit
        )
      }
      let result = await withTaskCancellationHandler {
        await planning.value
      } onCancel: {
        planning.cancel()
      }

      guard !Task.isCancelled, activeWordbookSource()?.id == sourceId,
            max(1, Defaults[.dailyWordbookWordLimit]) == dailyLimit,
            let result else { return nil }
      plannedItems = result
      if wordbookPlanRequestID == requestID {
        Defaults[.cachedDailyWordbookPlan] = DailyWordbookPlanSnapshot(
          dayKey: dayKey,
          sourceId: sourceId,
          dailyLimit: dailyLimit,
          anchorSignature: anchorSignature,
          items: plannedItems
        )
      }
      if dataVersionProvider() != currentDataVersion {
        learnedWords = Set(vocabularyRepository.fetchAllVocabularies().map(\.word))
      }
    }

    let remainingItems = plannedItems.filter { !learnedWords.contains($0.entry.normalizedWord.lowercased()) }
    return LearningRepository.TodayWordbookQueueState(
      sourceName: sourceName,
      plannedTotal: plannedItems.count,
      completedToday: plannedItems.count - remainingItems.count,
      remainingItems: remainingItems,
      yesterdayAnchorCount: anchors.count
    )
  }

  @discardableResult
  func materializeWordbookItem(_ item: PlannedWordbookItem, at now: Date = .now) -> Vocabulary {
    let key = item.entry.normalizedWord.lowercased()
    if let existing = vocabularyRepository.findVocabulary(byKey: key) {
      return existing
    }

    let vocab = Vocabulary(
      word: key,
      displayWord: item.entry.word,
      phonetic: item.entry.phonetic,
      partOfSpeech: item.entry.pos,
      meaning: item.entry.meaning,
      lexiconTags: item.entry.tags,
      matchStatus: .matched,
      matchedLexiconName: item.sourceName,
      encounterCount: 1,
      createdAt: now,
      updatedAt: now,
      dueAt: now
    )

    let trimmedExample = item.entry.example?.trimmingCharacters(in: .whitespacesAndNewlines)
    let validExample = (trimmedExample?.isEmpty == false) ? trimmedExample : nil
    let capture = Capture(
      surfaceForm: item.entry.word,
      rawText: item.entry.word,
      contextSentence: validExample,
      contextStatus: validExample != nil ? .fullSentence : .wordOnly,
      captureMode: .lexiconPlan,
      sourceAppName: item.sourceName,
      capturedAt: now,
      vocabulary: vocab
    )
    vocab.primaryCaptureId = validExample != nil ? capture.id : nil

    context.insert(vocab)
    context.insert(capture)
    vocab.captures.append(capture)
    save()
    return vocab
  }

  func wordbookProgress(for sourceId: UUID) async -> LearningRepository.WordbookProgress {
    let vocabs = vocabularyRepository.fetchAllVocabularies()
    let learnedWords = Set(vocabs.map(\.word))
    let masteredWords = Set(vocabs.filter(\.isMastered).map(\.word))
    let store = lexiconStore

    return await Task.detached(priority: .utility) {
      let bookWords = (try? await store.fetchNormalizedWords(forSourceId: sourceId)) ?? []
      let learned = bookWords.intersection(learnedWords).count
      let mastered = bookWords.intersection(masteredWords).count
      return LearningRepository.WordbookProgress(learned: learned, mastered: mastered, total: bookWords.count)
    }.value
  }
}
