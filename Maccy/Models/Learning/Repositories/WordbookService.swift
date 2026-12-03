import Defaults
import Foundation
import SwiftData

nonisolated private let wordbookFetchPageSize = 100
/// 语境精排的候选池上限：在数十万词条的词书里只做等距抽样，避免峰值内存随词库大小线性增长。
nonisolated private let wordbookCandidateSampleLimit = 20_000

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
  /// 每次生成计划时读取一次：未配置 API Key 时返回 nil，直接走本地规则排序。
  private let aiPlannerProviderFactory: @MainActor () -> (any DailyWordbookAIPlanningProvider)?

  /// 计划请求的完整身份。await 之后必须用同一把钥匙复核，否则设置页修改优先级后，
  /// 旧请求仍会把过期词表写回缓存并发布到界面。
  private struct WordbookPlanRequestKey: Hashable {
    let dayKey: String
    let sourceId: UUID
    let dailyLimit: Int
    let selectionMode: WordbookSelectionMode
    let prioritiesSignature: String
    let anchorSignature: String
  }

  private struct InFlightPlan {
    let token: UUID
    let task: Task<DailyWordbookGenerationResult?, Never>
  }

  private var inFlightPlans: [WordbookPlanRequestKey: InFlightPlan] = [:]

  private func currentPlanKey(now: Date, calendar: Calendar) -> WordbookPlanRequestKey? {
    guard let source = activeWordbookSource() else { return nil }
    let selectionMode = Defaults[.wordbookSelectionMode]
    let anchors = selectionMode == .wordbookOrder ? [] : fetchYesterdayAnchors(now: now, calendar: calendar)
    return WordbookPlanRequestKey(
      dayKey: DailyWordbookPlanner.dayKey(for: now, calendar: calendar),
      sourceId: source.id,
      dailyLimit: max(1, Defaults[.dailyWordbookWordLimit]),
      selectionMode: selectionMode,
      prioritiesSignature: WordSelectionPriority.signature(
        for: WordSelectionPriority.normalized(Defaults[.wordSelectionPriorities])
      ),
      anchorSignature: DailyWordbookPlanner.anchorSignature(for: anchors)
    )
  }

  init(
    context: ModelContext,
    lexiconStore: LexiconStore,
    lexiconSourceRepository: LexiconSourceRepository,
    vocabularyRepository: VocabularyRepository,
    dataVersionProvider: @escaping () -> Int,
    bumpDataVersion: @escaping () -> Void,
    save: @escaping () -> Void,
    aiPlannerProviderFactory: @escaping @MainActor () -> (any DailyWordbookAIPlanningProvider)? = { nil }
  ) {
    self.context = context
    self.lexiconStore = lexiconStore
    self.lexiconSourceRepository = lexiconSourceRepository
    self.vocabularyRepository = vocabularyRepository
    self.dataVersionProvider = dataVersionProvider
    self.bumpDataVersion = bumpDataVersion
    self.save = save
    self.aiPlannerProviderFactory = aiPlannerProviderFactory
  }

  func activeWordbookSource() -> LexiconSource? {
    guard let idString = Defaults[.activeWordbookId], let uuid = UUID(uuidString: idString) else {
      return nil
    }
    return lexiconSourceRepository.fetchLexiconSources().first { $0.id == uuid }
  }

  func setActiveWordbook(_ source: LexiconSource?) {
    let sourceId = source?.id.uuidString
    guard Defaults[.activeWordbookId] != sourceId else { return }
    Defaults[.activeWordbookId] = sourceId
    Defaults[.cachedDailyWordbookPlan] = nil
    save()
  }

  func updateDailyWordbookLimit(_ limit: Int) {
    let clamped = min(max(limit, 5), 200)
    guard Defaults[.dailyWordbookWordLimit] != clamped else { return }
    Defaults[.dailyWordbookWordLimit] = clamped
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
    var sentenceSourcesByKey: [String: [String]] = [:]
    var appsByKey: [String: [String]] = [:]
    var countsByKey: [String: Int] = [:]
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
      countsByKey[key, default: 0] += 1

      let appName = capture.sourceAppName?.trimmingCharacters(in: .whitespacesAndNewlines)
      if let appName, !appName.isEmpty, !appsByKey[key, default: []].contains(appName) {
        appsByKey[key, default: []].append(appName)
      }

      // Manual lookups without a user-supplied sentence can store a dictionary example.
      let hasUserSentence = capture.resolvedCaptureMode != .manualInput || capture.resolvedContextStatus == .manualAdded
      if hasUserSentence,
         let sentence = capture.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines),
         !sentence.isEmpty {
        var existing = sentencesByKey[key] ?? []
        if !existing.contains(sentence) {
          existing.append(sentence)
          sentencesByKey[key] = existing
          sentenceSourcesByKey[key, default: []].append(appName ?? NSLocalizedString("Clipboard", comment: ""))
        }
      }
    }

    return orderedKeys.map { key in
      WordbookAnchor(
        normalizedWord: key,
        displayWord: displayByKey[key] ?? key,
        contextSentences: sentencesByKey[key] ?? [],
        captureCount: countsByKey[key] ?? 1,
        sourceAppNames: appsByKey[key] ?? [],
        contextSentenceSources: sentenceSourcesByKey[key] ?? []
      )
    }
  }

  func loadTodayWordbookQueue(
    forceRefresh: Bool = false,
    now: Date = .now,
    calendar: Calendar = .current
  ) async -> LearningRepository.TodayWordbookQueueState? {
    guard !Task.isCancelled, let source = activeWordbookSource() else { return nil }
    guard Defaults[.learningSourceWordbookEnabled] else { return nil }
    let sourceId = source.id
    let sourceName = source.name
    let dailyLimit = max(1, Defaults[.dailyWordbookWordLimit])
    let selectionMode = Defaults[.wordbookSelectionMode]
    let priorities = WordSelectionPriority.normalized(Defaults[.wordSelectionPriorities])
    let prioritiesSignature = WordSelectionPriority.signature(for: priorities)
    let dayKey = DailyWordbookPlanner.dayKey(for: now, calendar: calendar)
    let anchors = selectionMode == .wordbookOrder ? [] : fetchYesterdayAnchors(now: now, calendar: calendar)
    let anchorSignature = DailyWordbookPlanner.anchorSignature(for: anchors)
    let yesterdayDate = DailyWordbookPlanner.dayKey(
      for: calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) ?? now,
      calendar: calendar
    )
    var learnedWords: Set<String> = []
    let currentDataVersion = dataVersionProvider()
    let plannedItems: [PlannedWordbookItem]
    let yesterdayTopicSummary: String?
    let cached = Defaults[.cachedDailyWordbookPlan]

    if !forceRefresh,
       let cached,
       cached.dayKey == dayKey,
       cached.sourceId == sourceId,
       cached.dailyLimit == dailyLimit,
       cached.selectionMode == selectionMode,
       cached.prioritiesSignature == prioritiesSignature,
       cached.anchorSignature == anchorSignature {
      // 缓存命中只需核对计划内的词条是否已收录，不再读取整张词汇表。
      learnedWords = vocabularyRepository.existingWordKeys(
        among: cached.items.map { $0.entry.normalizedWord.lowercased() }
      )
      plannedItems = cached.items
      yesterdayTopicSummary = cached.yesterdayTopicSummary
    } else {
      learnedWords = Set(vocabularyRepository.fetchAllVocabularies().map(\.word))
      // Keep today's completed cards when changing how the remaining cards are selected.
      let completedItems = cached.flatMap { snapshot in
        snapshot.dayKey == dayKey && snapshot.sourceId == sourceId
          ? snapshot.items.filter { learnedWords.contains($0.entry.normalizedWord.lowercased()) }
          : nil
      } ?? []
      let targetCount = max(0, dailyLimit - completedItems.count)
      let aiProvider = selectionMode == .contextWithAI && targetCount > 0 ? aiPlannerProviderFactory() : nil
      let requestKey = WordbookPlanRequestKey(
        dayKey: dayKey,
        sourceId: sourceId,
        dailyLimit: dailyLimit,
        selectionMode: selectionMode,
        prioritiesSignature: prioritiesSignature,
        anchorSignature: anchorSignature
      )
      let token = UUID()
      let store = lexiconStore
      let initialLearnedWords = learnedWords
      let planning: Task<DailyWordbookGenerationResult?, Never>
      if let inFlight = inFlightPlans[requestKey] {
        // 同一次计划请求只跑一次（相同 day/source/mode/limit/priorities/anchor）。
        planning = inFlight.task
      } else {
        planning = Task.detached(priority: .userInitiated) { () -> DailyWordbookGenerationResult? in
        guard targetCount > 0 else { return DailyWordbookGenerationResult(items: [], usedAI: false) }
        guard !Task.isCancelled else { return nil }
        let entries: [LexiconEntry]?
        if selectionMode == .wordbookOrder {
          // 顺序选词按 id 逐页读取，跳过已收录词条，凑够目标数量即停止。
          var paged: [LexiconEntry] = []
          var cursor: Int64 = 0
          while paged.count < targetCount, !Task.isCancelled {
            let page = (try? await store.fetchEntriesPage(
              afterID: cursor, sourceId: sourceId, limit: wordbookFetchPageSize
            )) ?? []
            guard !page.isEmpty else { break }
            paged.append(contentsOf: page.filter {
              !initialLearnedWords.contains($0.normalizedWord.lowercased())
            })
            cursor = page.last?.id ?? cursor
            if page.count < wordbookFetchPageSize { break }
          }
          entries = paged
        } else {
          // 语境精排只用评分列，入选后再 hydrate 例句与音标。
          let candidates = try? await store.fetchCandidates(
            forSourceId: sourceId,
            maxEntries: wordbookCandidateSampleLimit
          )
          entries = candidates?.map(\.asEntry)
        }
        guard !Task.isCancelled, let entries else { return nil }

        let recalled: [PlannedWordbookItem]
        if aiProvider != nil {
          recalled = DailyWordbookPlanner.recallCandidates(
            candidates: entries, sourceName: sourceName, anchors: anchors,
            excludingNormalizedWords: initialLearnedWords, targetCount: targetCount,
            priorities: priorities
          )
        } else {
          recalled = DailyWordbookPlanner.buildDailyPlan(
            candidates: entries, sourceName: sourceName, anchors: anchors,
            excludingNormalizedWords: initialLearnedWords, dailyLimit: targetCount,
            priorities: priorities
          )
        }
        guard !Task.isCancelled else { return nil }

        var finalItems = Array(recalled.prefix(targetCount))
        var usedAI = false
        var topicSummary: String? = nil
        if let aiProvider, !recalled.isEmpty {
          do {
            let aiPlan = try await aiProvider.planDailyWords(
              wordbookName: sourceName,
              yesterdayDate: yesterdayDate,
              anchors: anchors,
              candidates: recalled.map(\.entry),
              targetCount: targetCount
            )
            let reranked = DailyWordbookPlanner.applyAIPlan(
              aiPlan,
              to: recalled,
              targetCount: targetCount,
              sourceName: sourceName,
              anchors: anchors
            )
            if !reranked.isEmpty {
              finalItems = reranked
              usedAI = true
              let trimmedSummary = aiPlan.yesterdayTopicSummary?.trimmingCharacters(in: .whitespacesAndNewlines)
              topicSummary = (trimmedSummary?.isEmpty == false) ? trimmedSummary : nil
            }
          } catch {
            // 断网或返回异常时沿用本地选词。
          }
        }
        if selectionMode != .wordbookOrder, !finalItems.isEmpty {
          let hydrated = try? await store.fetchEntries(ids: finalItems.map(\.entry.id))
          let byID = Dictionary(
            (hydrated ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }
          )
          finalItems = finalItems.map { item in
            guard let full = byID[item.entry.id] else { return item }
            return PlannedWordbookItem(
              entry: full,
              sourceName: item.sourceName,
              reason: item.reason,
              reasonText: item.reasonText,
              copiedSentence: item.copiedSentence,
              personalizedExample: item.personalizedExample,
              hasOriginalEntry: item.hasOriginalEntry
            )
          }
        }
        await store.releaseMemory()
        return DailyWordbookGenerationResult(
          items: finalItems,
          usedAI: usedAI,
          yesterdayTopicSummary: topicSummary
        )
      }
        inFlightPlans[requestKey] = InFlightPlan(token: token, task: planning)
      }
      defer {
        if inFlightPlans[requestKey]?.token == token { inFlightPlans[requestKey] = nil }
      }
      let result = await withTaskCancellationHandler {
        await planning.value
      } onCancel: {
        planning.cancel()
      }

      // 用完整的请求身份复核；优先级等设置在 await 期间变化时丢弃旧结果，
      // 既不缓存也不发布过期队列。
      guard !Task.isCancelled, currentPlanKey(now: now, calendar: calendar) == requestKey,
            let result else { return nil }
      plannedItems = completedItems + result.items
      yesterdayTopicSummary = result.yesterdayTopicSummary
      Defaults[.cachedDailyWordbookPlan] = DailyWordbookPlanSnapshot(
          dayKey: dayKey,
          sourceId: sourceId,
          dailyLimit: dailyLimit,
          anchorSignature: anchorSignature,
          items: plannedItems,
          usedAI: result.usedAI,
          yesterdayTopicSummary: yesterdayTopicSummary,
          selectionMode: selectionMode,
          prioritiesSignature: prioritiesSignature
        )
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
      yesterdayAnchorCount: anchors.count,
      yesterdayTopicSummary: yesterdayTopicSummary
    )
  }

  @discardableResult
  func materializeWordbookItem(_ item: PlannedWordbookItem, at now: Date = .now, deferSave: Bool = false) -> Vocabulary {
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

    let trimmedExample = item.practiceExample?.trimmingCharacters(in: .whitespacesAndNewlines)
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
    if !deferSave { save() }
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
