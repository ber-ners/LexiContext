import Defaults
import Foundation
import SwiftData

/// DeepSeek AI 语境释义与对话拆词领域服务。
@MainActor
final class AIEnrichmentService {
  private static let maxConcurrentRequests = 6

  /// 单个词条的 AI 请求所有权：同一 ID 的批量、自动、侧栏/详情直呼共享一个任务，
  /// 并在提交前用请求快照复核当前记录，过期响应不会覆盖较新的编辑。
  private final class EnrichmentRequest {
    let task: Task<EnrichedVocabularyResult, Error>
    init(task: Task<EnrichedVocabularyResult, Error>) { self.task = task }
  }

  private struct InputSnapshot {
    let meaning: String?
    let aiEnrichedAt: Date?
    let matchStatus: String
    let matchedLexiconName: String?
    let updatedAt: Date

    init(_ vocabulary: Vocabulary) {
      meaning = vocabulary.meaning
      aiEnrichedAt = vocabulary.aiEnrichedAt
      matchStatus = vocabulary.matchStatus
      matchedLexiconName = vocabulary.matchedLexiconName
      updatedAt = vocabulary.updatedAt
    }

    func matches(_ vocabulary: Vocabulary) -> Bool {
      meaning == vocabulary.meaning &&
        aiEnrichedAt == vocabulary.aiEnrichedAt &&
        matchStatus == vocabulary.matchStatus &&
        matchedLexiconName == vocabulary.matchedLexiconName &&
        updatedAt == vocabulary.updatedAt
    }
  }

  private let context: ModelContext
  private let apiKeyStore: DeepSeekAPIKeyStore
  private let vocabularyRepository: VocabularyRepository
  private let save: () -> Bool
  private let providerFactory: @MainActor () -> any VocabularyEnrichmentProvider
  private var activeRequests: [UUID: EnrichmentRequest] = [:]

  init(
    context: ModelContext,
    apiKeyStore: DeepSeekAPIKeyStore,
    vocabularyRepository: VocabularyRepository,
    save: @escaping () -> Bool,
    providerFactory: (@MainActor () -> any VocabularyEnrichmentProvider)? = nil
  ) {
    self.context = context
    self.apiKeyStore = apiKeyStore
    self.vocabularyRepository = vocabularyRepository
    self.save = save
    if let providerFactory {
      self.providerFactory = providerFactory
    } else {
      self.providerFactory = {
        let config = DeepSeekEnrichmentConfiguration(
          apiKey: apiKeyStore.apiKey,
          baseURL: Defaults[.deepSeekBaseURL],
          model: Defaults[.deepSeekModel]
        )
        return DeepSeekEnrichmentProvider(configuration: config)
      }
    }
  }

  private func reFetchVocabulary(id: UUID) -> Vocabulary? {
    var descriptor = FetchDescriptor<Vocabulary>(predicate: #Predicate { $0.id == id })
    descriptor.fetchLimit = 1
    return try? context.fetch(descriptor).first
  }

  private func canStartRequest(for id: UUID) -> Bool {
    activeRequests[id] == nil && activeRequests.count < Self.maxConcurrentRequests
  }

  @discardableResult
  func applyAIEnrichment(_ result: EnrichedVocabularyResult, to vocabulary: Vocabulary) -> Bool {
    let meaning = result.contextualMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !meaning.isEmpty else { return true }
    vocabulary.meaning = meaning
    vocabulary.aiContextExplanation = meaning
    vocabulary.aiMorphologyBreakdown = result.morphologyBreakdown
    if !result.extractedWords.isEmpty {
      vocabulary.aiExtractedWords = result.extractedWords
    }
    vocabulary.aiEnrichedAt = result.generatedAt
    if vocabulary.resolvedMatchStatus == .unmatched {
      vocabulary.matchedLexiconName = result.providerName
    }

    let hasFullSentence = vocabulary.captures.contains {
      $0.resolvedContextStatus == .fullSentence &&
        !($0.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }
    if !hasFullSentence,
       let aiExample = result.supplementaryExamples.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
      let trimmedExample = aiExample.trimmingCharacters(in: .whitespacesAndNewlines)
      let duplicateExists = vocabulary.captures.contains {
        $0.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(trimmedExample) == .orderedSame
      }
      if !duplicateExists {
        let aiCapture = Capture(
          surfaceForm: vocabulary.displayWord,
          rawText: trimmedExample,
          contextSentence: trimmedExample,
          contextStatus: .fullSentence,
          captureMode: .manualInput,
          sourceAppName: result.providerName,
          capturedAt: result.generatedAt,
          vocabulary: vocabulary
        )
        context.insert(aiCapture)
        vocabulary.captures.append(aiCapture)
        vocabulary.primaryCaptureId = aiCapture.id
      }
    }

    vocabulary.updatedAt = .now
    return save()
  }

  func batchEnrichVocabulariesWithAI(_ vocabularies: [Vocabulary]) async -> LearningRepository.BatchAIEnrichmentResult {
    let targets = vocabularies.filter { vocab in
      let hasMeaning = !(vocab.meaning?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
      return !hasMeaning && vocab.aiEnrichedAt == nil
    }
    guard !targets.isEmpty else {
      return LearningRepository.BatchAIEnrichmentResult(attemptedCount: 0, succeededCount: 0, failedCount: 0, errorMessage: nil)
    }

    var attempted = 0
    var succeeded = 0
    var failed = 0
    var lastError: String?

    for vocab in targets {
      if Task.isCancelled { break }
      guard canStartRequest(for: vocab.id) else { continue }
      attempted += 1
      do {
        _ = try await enrichVocabularyWithAI(vocab)
        succeeded += 1
      } catch {
        failed += 1
        lastError = error.localizedDescription
        if let enrichError = error as? VocabularyEnrichmentError {
          switch enrichError {
          case .missingAPIKey, .invalidEndpoint, .notConfigured:
            return LearningRepository.BatchAIEnrichmentResult(
              attemptedCount: attempted,
              succeededCount: succeeded,
              failedCount: failed,
              errorMessage: lastError
            )
          case .httpError(let code, _) where code == 401 || code == 402:
            return LearningRepository.BatchAIEnrichmentResult(
              attemptedCount: attempted,
              succeededCount: succeeded,
              failedCount: failed,
              errorMessage: lastError
            )
          default:
            break
          }
        }
      }
    }

    return LearningRepository.BatchAIEnrichmentResult(
      attemptedCount: attempted,
      succeededCount: succeeded,
      failedCount: failed,
      errorMessage: lastError
    )
  }

  @discardableResult
  func enrichVocabularyWithAI(_ vocabulary: Vocabulary) async throws -> EnrichedVocabularyResult {
    if let active = activeRequests[vocabulary.id] {
      return try await awaitRequest(active)
    }
    let request = EnrichmentRequest(task: Task { @MainActor [weak self] in
      guard let self else { throw VocabularyEnrichmentError.providerUnavailable }
      return try await self.performEnrichment(for: vocabulary)
    })
    activeRequests[vocabulary.id] = request
    defer {
      if activeRequests[vocabulary.id] === request { activeRequests[vocabulary.id] = nil }
    }
    return try await awaitRequest(request)
  }

  private func awaitRequest(_ request: EnrichmentRequest) async throws -> EnrichedVocabularyResult {
    try await withTaskCancellationHandler {
      try await request.task.value
    } onCancel: {
      request.task.cancel()
    }
  }

  /// 所有入口共用的提交路径：响应回来后重新取记录、核对快照与取消状态，过期结果一律丢弃。
  private func performEnrichment(for vocabulary: Vocabulary) async throws -> EnrichedVocabularyResult {
    let vocabularyID = vocabulary.id
    let snapshot = InputSnapshot(vocabulary)
    let word = vocabulary.displayWord
    let surface = vocabulary.primaryCapture?.surfaceForm ?? vocabulary.displayWord
    let sentence = vocabulary.primaryCapture?.contextSentence

    let provider = providerFactory()
    let result = try await provider.enrich(word: word, surfaceForm: surface, contextSentence: sentence)

    guard !Task.isCancelled else { throw CancellationError() }
    guard let current = reFetchVocabulary(id: vocabularyID),
          current.modelContext != nil,
          snapshot.matches(current) else {
      throw VocabularyEnrichmentError.staleResult
    }
    guard applyAIEnrichment(result, to: current) else {
      throw CocoaError(.fileWriteUnknown)
    }
    return result
  }

  func extractAndExplainDialogueWithAI(
    text: String,
    targetWords: [String] = []
  ) async throws -> DialogueWordExtractionResult {
    try await providerFactory().extractAndExplainWords(from: text, targetWords: targetWords)
  }

  @discardableResult
  func saveExtractedWordWithExplanation(
    word: String,
    surfaceForm: String? = nil,
    contextSentence: String? = nil,
    matchResult: LexiconMatchResult? = nil,
    fallbackMeaning: String? = nil,
    fallbackPhonetic: String? = nil,
    fallbackPOS: String? = nil,
    fallbackNote: String? = nil,
    fallbackSourceName: String? = nil,
    sourceAppName: String? = nil,
    sourceAppBundleId: String? = nil,
    isAIExplanation: Bool = false,
    deferSave: Bool = false
  ) -> Vocabulary {
    let cleanedMeaning = fallbackMeaning?.trimmingCharacters(in: .whitespacesAndNewlines)
    let customMeaning = (matchResult == nil && cleanedMeaning?.isEmpty == false) ? cleanedMeaning : nil
    let vocab = vocabularyRepository.addManualVocabulary(
      word: word,
      surfaceForm: surfaceForm,
      contextSentence: contextSentence,
      matchResult: matchResult,
      customMeaning: customMeaning,
      customNote: fallbackNote,
      sourceAppName: sourceAppName ?? NSLocalizedString("Word Selection in Sentence", comment: ""),
      sourceAppBundleId: sourceAppBundleId,
      deferSave: true
    )

    var didMutate = false
    if (vocab.phonetic?.isEmpty ?? true), let p = fallbackPhonetic?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty {
      vocab.phonetic = p
      didMutate = true
    }
    if (vocab.partOfSpeech?.isEmpty ?? true), let pos = fallbackPOS?.trimmingCharacters(in: .whitespacesAndNewlines), !pos.isEmpty {
      vocab.partOfSpeech = pos
      didMutate = true
    }
    if isAIExplanation, matchResult == nil, let cleanedMeaning, !cleanedMeaning.isEmpty {
      vocab.aiContextExplanation = cleanedMeaning
      vocab.aiEnrichedAt = .now
      if vocab.matchedLexiconName == nil {
        vocab.matchedLexiconName = "DeepSeek AI"
      }
      didMutate = true
    } else if matchResult == nil,
              vocab.matchedLexiconName == nil,
              let cleanedMeaning, !cleanedMeaning.isEmpty {
      let cleanedSource = fallbackSourceName?.trimmingCharacters(in: .whitespacesAndNewlines)
      vocab.matchedLexiconName = (cleanedSource?.isEmpty == false) ? cleanedSource : NSLocalizedString("Word Selection in Sentence", comment: "")
      didMutate = true
    }

    if didMutate { vocab.updatedAt = .now }
    if !deferSave { _ = save() }
    return vocab
  }

  func scheduleAutoAIEnrichmentIfEnabled(for vocabulary: Vocabulary) {
    guard Defaults[.autoEnrichUnmatchedWithAI] else { return }
    guard apiKeyStore.hasConfiguredKey else { return }
    let hasMeaning = !(vocabulary.meaning?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    guard !hasMeaning, vocabulary.aiEnrichedAt == nil else { return }
    guard canStartRequest(for: vocabulary.id) else { return }

    Task { @MainActor [weak self] in
      guard let self else { return }
      _ = try? await self.enrichVocabularyWithAI(vocabulary)
    }
  }
}
