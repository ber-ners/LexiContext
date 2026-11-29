import Defaults
import Foundation
import SwiftData

/// DeepSeek AI 语境释义与对话拆词领域服务。
@MainActor
final class AIEnrichmentService {
  private let context: ModelContext
  private let apiKeyStore: DeepSeekAPIKeyStore
  private let vocabularyRepository: VocabularyRepository
  private let save: () -> Void
  private var activeAIEnrichmentIds: Set<UUID> = []

  init(
    context: ModelContext,
    apiKeyStore: DeepSeekAPIKeyStore,
    vocabularyRepository: VocabularyRepository,
    save: @escaping () -> Void
  ) {
    self.context = context
    self.apiKeyStore = apiKeyStore
    self.vocabularyRepository = vocabularyRepository
    self.save = save
  }

  func applyAIEnrichment(_ result: EnrichedVocabularyResult, to vocabulary: Vocabulary) {
    let meaning = result.contextualMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !meaning.isEmpty else { return }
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
    save()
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
      let targetId = vocab.id
      guard activeAIEnrichmentIds.insert(targetId).inserted else { continue }
      attempted += 1
      do {
        _ = try await enrichVocabularyWithAI(vocab)
        succeeded += 1
        activeAIEnrichmentIds.remove(targetId)
      } catch {
        activeAIEnrichmentIds.remove(targetId)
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
    let config = DeepSeekEnrichmentConfiguration(
      apiKey: apiKeyStore.apiKey,
      baseURL: Defaults[.deepSeekBaseURL],
      model: Defaults[.deepSeekModel]
    )
    let provider = DeepSeekEnrichmentProvider(configuration: config)
    let word = vocabulary.displayWord
    let surface = vocabulary.primaryCapture?.surfaceForm ?? vocabulary.displayWord
    let sentence = vocabulary.primaryCapture?.contextSentence

    let result = try await provider.enrich(word: word, surfaceForm: surface, contextSentence: sentence)
    applyAIEnrichment(result, to: vocabulary)
    return result
  }

  func extractAndExplainDialogueWithAI(
    text: String,
    targetWords: [String] = []
  ) async throws -> DialogueWordExtractionResult {
    let config = DeepSeekEnrichmentConfiguration(
      apiKey: apiKeyStore.apiKey,
      baseURL: Defaults[.deepSeekBaseURL],
      model: Defaults[.deepSeekModel]
    )
    let provider = DeepSeekEnrichmentProvider(configuration: config)
    return try await provider.extractAndExplainWords(from: text, targetWords: targetWords)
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
    isAIExplanation: Bool = false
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
      sourceAppName: sourceAppName ?? "句子选词",
      sourceAppBundleId: sourceAppBundleId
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
      vocab.matchedLexiconName = (cleanedSource?.isEmpty == false) ? cleanedSource : "句子选词"
      didMutate = true
    }

    if didMutate {
      vocab.updatedAt = .now
      save()
    }
    return vocab
  }

  func scheduleAutoAIEnrichmentIfEnabled(for vocabulary: Vocabulary) {
    guard Defaults[.autoEnrichUnmatchedWithAI] else { return }
    guard apiKeyStore.hasConfiguredKey else { return }
    let hasMeaning = !(vocabulary.meaning?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    guard !hasMeaning, vocabulary.aiEnrichedAt == nil else { return }
    let targetId = vocabulary.id
    guard activeAIEnrichmentIds.insert(targetId).inserted else { return }

    Task { @MainActor in
      defer { activeAIEnrichmentIds.remove(targetId) }
      _ = try? await enrichVocabularyWithAI(vocabulary)
    }
  }
}
