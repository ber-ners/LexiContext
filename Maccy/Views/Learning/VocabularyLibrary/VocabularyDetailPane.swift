import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

struct VocabularyDetailPane: View {
  @Bindable var vocabulary: Vocabulary
  let highlightedDay: Date?
  let collectedVocabByNormalizedWord: [String: UUID]
  let onSelectVocabulary: (UUID) -> Void
  let onRequestManualBind: () -> Void
  let onRequestExtractWords: () -> Void
  let onDelete: () -> Void

  @Environment(\.learningVisualStyle) var visualStyle
  @Environment(\.colorScheme) var colorScheme
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State var apiKeyStore = DeepSeekAPIKeyStore.shared
  @State var integratedTab: IntegratedReadingDetailTab = .words
  @Namespace var integratedTabNamespace
  @Default(.autoEnrichUnmatchedWithAI) var autoEnrichUnmatchedWithAI
  @State var repository = LearningRepository.shared
  @State var speech = SpeechSynthesizerService.shared

  // 释义：阅读态与编辑态分离
  @State var isEditingMeaning: Bool = false
  @State var meaningDraft: String = ""
  @FocusState var isMeaningFieldFocused: Bool

  // 个人笔记：按需展开
  @State var isEditingNote: Bool = false
  @State var noteDraft: String = ""
  @FocusState var isNoteFieldFocused: Bool

  // 原句语境：按需展开补充框
  @State var showAddSentenceField: Bool = false
  @State var newSentenceText: String = ""
  @FocusState var isNewSentenceFocused: Bool

  // 静默防抖保存
  @State var syncedVocabularyId: UUID?
  @State var saveDebounceTask: Task<Void, Never>?
  @State var referenceLoadTask: Task<Void, Never>?
  @State var aiEnrichTask: Task<Void, Never>?
  @State var copiedFeedback: Bool = false

  // 自动匹配候选（未匹配词条 Top 3）、短语内联拆解、词库例句、关联词对照、系统词典详释
  @State var matchCandidates: [(entry: LexiconEntry, sourceName: String)] = []
  @State var phraseBreakdowns: [PhraseWordBreakdownItem] = []
  @State var isLoadingCandidates: Bool = false
  @State var lexiconReferences: [LexiconReferenceItem] = []
  @State var relatedWords: [RelatedWordItem] = []
  @State var systemDictionaryText: String? = nil
  @State var cachedDictLines: [String] = []
  @State var cachedCollocations: [String] = []
  @State var cachedExtractableWords: [String] = []
  @State var isSystemDictionaryExpanded: Bool = false
  @State var addedExampleSentences: Set<String> = []

  // DeepSeek AI 释义增强与系统离线翻译状态
  @State var isEnrichingWithAI: Bool = false
  @State var aiEnrichError: String? = nil
  @State var offlineTranslationResult: String? = nil
  @State var offlineTranslationError: String? = nil
  @State var isTranslatingOffline: Bool = false
  @State var isAutoOfflineTranslation: Bool = false
  @State var offlineTranslationTriggerId: UUID? = nil

  // 学习档案与记忆数据（默认折叠）
  @State var isArchiveExpanded: Bool = false

  // 预编译正则表达式（避免在 body 或后台解析循环中反复编译）
  nonisolated static let collocationBracketRegex = try? NSRegularExpression(pattern: "[‹<]([^›>]{2,80})[›>]", options: [])
  nonisolated static let pipePrefixRegex = try? NSRegularExpression(pattern: "^[^|\\n]{1,40}\\s*\\|[^|]+\\|\\s*", options: [])
  nonisolated static let breakCircleRegex = try? NSRegularExpression(pattern: "(?<!\\n)([①②③④⑤⑥⑦⑧⑨⑩])", options: [])
  nonisolated static let breakBulletRegex = try? NSRegularExpression(pattern: "(?<!\\n)([▸▶•])", options: [])
  nonisolated static let breakSectionRegex = try? NSRegularExpression(pattern: "(?<!\\n)\\b(DERIVATIVES|ORIGIN|PHRASES)\\b", options: [])
  nonisolated static let pinyinRegex = try? NSRegularExpression(
    pattern: "\\s+(?:[a-zA-Z]*[āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜ][a-zA-Z']*\\s*)+(?:(?:de|le|zhe|ma|ne|ba|de)\\b\\s*)?",
    options: []
  )

  var calendar: Calendar { Calendar.current }

  var wordCount: Int {
    vocabulary.displayWord.split(whereSeparator: \.isWhitespace).count
  }

  var isSentence: Bool {
    wordCount >= 5
  }

  var isMultiWord: Bool {
    wordCount >= 2
  }

  var extractableWords: [String] {
    cachedExtractableWords
  }

  func existingVocabId(for item: PhraseWordBreakdownItem) -> UUID? {
    collectedVocabByNormalizedWord[item.displayWord.lowercased()]
      ?? collectedVocabByNormalizedWord[item.surfaceWord.lowercased()]
  }

  /// 去重后的附加标签（忽略连字符与空格差异，避免 `大学英语六级 (CET-6)` 与 `CET6` 等重复展示）。
  var deduplicatedTags: [String] {
    let normalize: (String) -> String = { text in
      text.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
    }
    let sourceNorm = normalize(vocabulary.matchedLexiconName ?? "")
    var seen = Set<String>()
    return vocabulary.lexiconTags.filter { tag in
      let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { return false }
      let tagNorm = normalize(trimmed)
      guard !tagNorm.isEmpty else { return false }
      if !sourceNorm.isEmpty && (sourceNorm.contains(tagNorm) || tagNorm.contains(sourceNorm)) {
        return false
      }
      return seen.insert(tagNorm).inserted
    }
  }

  /// 排序后的捕获记录：若当前正在按天浏览，优先把「所选日期」的原句排在最前面。
  var sortedCaptures: [Capture] {
    vocabulary.captures.sorted { lhs, rhs in
      if let day = highlightedDay {
        let lMatch = calendar.isDate(lhs.capturedAt, inSameDayAs: day)
        let rMatch = calendar.isDate(rhs.capturedAt, inSameDayAs: day)
        if lMatch != rMatch { return lMatch }
      }
      return lhs.capturedAt > rhs.capturedAt
    }
  }

  var lexiconExamples: [(sourceName: String, sentence: String)] {
    var seen = Set<String>()
    var list: [(String, String)] = []
    for ref in lexiconReferences {
      guard let ex = ref.entry.example?.trimmingCharacters(in: .whitespacesAndNewlines), !ex.isEmpty else { continue }
      let key = ex.lowercased()
      if seen.insert(key).inserted {
        list.append((ref.sourceName, ex))
      }
    }
    return list
  }

  /// 离线高频搭配：优先从系统词典 `‹...›` 典型搭配词中构造真实词块，并补充用户原句 / 词库例句中的邻接短语。
  var collocationPhrases: [String] {
    var seen = Set<String>()
    var phrases: [String] = []
    let headword = vocabulary.displayWord.trimmingCharacters(in: .whitespacesAndNewlines)
    let posHint = (vocabulary.partOfSpeech ?? "").lowercased()

    // 1. 从系统词典 `‹argument, speech, humour›` 提取真实搭配对象
    if let dictText = systemDictionaryText, !dictText.isEmpty {
      let extracted = Self.extractDictionaryCollocations(
        from: dictText,
        headword: headword,
        posHint: posHint
      )
      for phrase in extracted {
        let key = phrase.lowercased()
        if seen.insert(key).inserted {
          phrases.append(phrase)
          if phrases.count >= 8 { return phrases }
        }
      }
    }

    // 2. 从原句语境与词库例句中提取包含目标词的 2–3 词自然搭配短语
    let sentences: [String] = sortedCaptures.compactMap(\.contextSentence) + lexiconExamples.map(\.sentence)
    for sentence in sentences {
      let chunkList = Self.extractContextChunks(from: sentence, targetWord: headword)
      for chunk in chunkList {
        let key = chunk.lowercased()
        if seen.insert(key).inserted {
          phrases.append(chunk)
          if phrases.count >= 8 { return phrases }
        }
      }
    }

    return phrases
  }



  var uniqueSurfaceForms: [String] {
    var seen = Set<String>()
    var forms: [String] = []
    for capture in vocabulary.captures.sorted(by: { $0.capturedAt > $1.capturedAt }) {
      let form = capture.surfaceForm.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !form.isEmpty else { continue }
      if seen.insert(form.lowercased()).inserted {
        forms.append(form)
      }
    }
    return forms
  }

  var sourceAppBreakdown: [(name: String, count: Int)] {
    var counts: [String: Int] = [:]
    for capture in vocabulary.captures {
      let raw = capture.sourceAppName?.trimmingCharacters(in: .whitespacesAndNewlines)
      let name = (raw?.isEmpty == false) ? raw! : NSLocalizedString("Unknown Source", comment: "")
      counts[name, default: 0] += 1
    }
    return counts
      .map { ($0.key, $0.value) }
      .sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }
  }

  var hasExtractedWordsContent: Bool {
    !phraseBreakdowns.isEmpty || extractableWords.count >= 2
  }

  var availableIntegratedTabs: [IntegratedReadingDetailTab] {
    if hasExtractedWordsContent {
      return [.words, .examples, .archive]
    }
    return [.examples, .archive]
  }

  var resolvedIntegratedTab: IntegratedReadingDetailTab {
    let tabs = availableIntegratedTabs
    return tabs.contains(integratedTab) ? integratedTab : (tabs.first ?? .examples)
  }

  var body: some View {
    let collocations = cachedCollocations
    let dictLines = cachedDictLines

    ScrollView {
      if visualStyle.isDarkCanvas {
        obsidianCardsLayout(collocations: collocations, dictLines: dictLines)
      } else {
        integratedReadingLayout(collocations: collocations, dictLines: dictLines)
      }
    }
    .scrollIndicators(.hidden)
    .background {
      #if canImport(Translation)
      if #available(macOS 15.0, *) {
        Color.clear
          .modifier(
            OfflineTranslationBridgeModifier(
              text: vocabulary.displayWord,
              triggerId: offlineTranslationTriggerId,
              onTranslated: { translated in
                isTranslatingOffline = false
                offlineTranslationResult = translated
                offlineTranslationError = nil
                if isAutoOfflineTranslation,
                   vocabulary.resolvedMatchStatus == .unmatched,
                   (vocabulary.meaning?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) {
                  isAutoOfflineTranslation = false
                  repository.applyFallbackMeaning(translated, sourceName: NSLocalizedString("System Offline Translation", comment: ""), to: vocabulary)
                  meaningDraft = vocabulary.meaning ?? translated
                } else {
                  isAutoOfflineTranslation = false
                }
              },
              onFailed: { message in
                isTranslatingOffline = false
                let wasAuto = isAutoOfflineTranslation
                isAutoOfflineTranslation = false
                if !wasAuto {
                  offlineTranslationError = message
                }
              }
            )
          )
      }
      #endif
    }
    .onAppear {
      syncDraftsFromVocabulary()
      loadWordReferencesAndCandidates()
    }
    .onChange(of: vocabulary.matchStatus) { _, _ in
      loadWordReferencesAndCandidates()
    }
    .onChange(of: vocabulary.meaning) { _, newValue in
      if syncedVocabularyId == vocabulary.id && !isEditingMeaning && meaningDraft != (newValue ?? "") {
        meaningDraft = newValue ?? ""
      }
    }
    .onChange(of: isMeaningFieldFocused) { oldValue, newValue in
      if oldValue && !newValue {
        flushDraftsImmediately()
      }
    }
    .onChange(of: isNoteFieldFocused) { oldValue, newValue in
      if oldValue && !newValue {
        flushDraftsImmediately()
        if noteDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          isEditingNote = false
        }
      }
    }
    .onDisappear {
      referenceLoadTask?.cancel()
      referenceLoadTask = nil
      aiEnrichTask?.cancel()
      aiEnrichTask = nil
      flushDraftsImmediately()
    }
  }

}
