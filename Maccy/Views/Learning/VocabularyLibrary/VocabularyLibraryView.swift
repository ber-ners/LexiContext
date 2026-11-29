import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

struct VocabularyLibraryView: View {
  @Binding var selectedVocabularyId: UUID?
  @Binding var requestedDate: Date?

  @Environment(\.learningVisualStyle) var visualStyle
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State var apiKeyStore = DeepSeekAPIKeyStore.shared
  @State var repository = LearningRepository.shared
  @State var speech = SpeechSynthesizerService.shared
  @Default(.autoExtractWordsFromPhrases) var autoExtractWordsFromPhrases

  // 日期范围（默认今天）
  @State var dateScope: VocabularyDateScope = .day(Calendar.current.startOfDay(for: .now))
  @State var showDatePickerPopover: Bool = false

  // 左栏唯一搜索框 + 状态筛选 + 排序
  @State var searchText: String = ""
  @State var selectedFilter: VocabularyFilter = .all
  @State var sortOption: VocabularySortOption = .recent

  // 独立查词收录弹窗、对话拆词精讲弹窗、手动绑定词库弹窗、单条拆词弹窗 & 批量整理未匹配短语弹窗
  @State var showQuickCaptureSheet: Bool = false
  @State var showDialogueExtractorSheet: Bool = false
  @State var dialogueExtractorInitialText: String = ""
  @State var showBatchExtractSheet: Bool = false
  @State var bindingTargetVocabulary: Vocabulary?
  @State var extractTargetVocabulary: Vocabulary?

  // 批量 AI 补全状态
  @State var isBatchEnrichingAI: Bool = false
  @State var batchAIStatusMessage: String? = nil
  @State var batchAITask: Task<Void, Never>? = nil

  init(
    selectedVocabularyId: Binding<UUID?> = .constant(nil),
    requestedDate: Binding<Date?> = .constant(nil)
  ) {
    self._selectedVocabularyId = selectedVocabularyId
    self._requestedDate = requestedDate
  }

  var calendar: Calendar { Calendar.current }

  var todayStart: Date {
    calendar.startOfDay(for: .now)
  }

  @State var cachedVocabularies: [Vocabulary] = []
  @State var cachedActiveDays: [ActiveVocabularyDay] = []
  @State var cachedAllUnmatchedPhrases: [Vocabulary] = []
  @State var cachedCollectedVocabMap: [String: UUID] = [:]
  @State var cachedScopedVocabularies: [Vocabulary] = []
  @State var cachedFilterCounts: [VocabularyFilter: Int] = [:]
  @State var cachedFilteredVocabularies: [Vocabulary] = []
  @State var cachedDayGroups: [VocabularyDayGroup] = []
  @State var cachedScopedUnmatchedPhrases: [Vocabulary] = []
  @State var cachedScopedMissingMeaningVocabs: [Vocabulary] = []
  @State var cachedTrailingMetaByVocabId: [UUID: String] = [:]
  @State var searchDebounceTask: Task<Void, Never>? = nil

  static let shortTimeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.timeStyle = .short
    formatter.dateStyle = .none
    return formatter
  }()

  func reloadVocabularies() {
    let all = repository.fetchAllVocabularies()
    cachedVocabularies = all
    cachedActiveDays = repository.activeVocabularyDays(from: all, calendar: calendar)
    cachedAllUnmatchedPhrases = repository.fetchUnmatchedMultiWordVocabularies(from: all)
    cachedCollectedVocabMap = Dictionary(
      all.map { ($0.word.lowercased(), $0.id) },
      uniquingKeysWith: { first, _ in first }
    )
    recomputeScopedAndFiltered()
  }

  func recomputeScopedAndFiltered() {
    let scoped = scopedVocabularies(from: cachedVocabularies)
    cachedScopedVocabularies = scoped

    let scopedIdSet = Set(scoped.map(\.id))
    cachedScopedUnmatchedPhrases = cachedAllUnmatchedPhrases.filter { scopedIdSet.contains($0.id) }

    let now = Date.now
    var matchedCount = 0
    var unmatchedCount = 0
    var dueCount = 0
    var masteredCount = 0
    var missingMeaning: [Vocabulary] = []

    for vocab in scoped {
      if vocab.resolvedMatchStatus == .unmatched {
        unmatchedCount += 1
      } else {
        matchedCount += 1
      }
      if vocab.dueAt <= now { dueCount += 1 }
      if vocab.isMastered { masteredCount += 1 }
      let hasMeaning = !(vocab.meaning?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
      if !hasMeaning && vocab.aiEnrichedAt == nil {
        missingMeaning.append(vocab)
      }
    }

    cachedFilterCounts = [
      .all: scoped.count,
      .matched: matchedCount,
      .unmatched: unmatchedCount,
      .due: dueCount,
      .mastered: masteredCount
    ]
    cachedScopedMissingMeaningVocabs = missingMeaning
    recomputeFilteredAndSorted(from: scoped, now: now)
  }

  func recomputeFilteredAndSorted(from scopedOverride: [Vocabulary]? = nil, now: Date = .now) {
    let scoped = scopedOverride ?? cachedScopedVocabularies
    let activeDay = dateScope.selectedDay
    let (sorted, activityDates) = filteredAndSortedVocabularies(from: scoped, activeDay: activeDay, now: now)
    cachedFilteredVocabularies = sorted

    let showDayGroups = dateScope.isAll && sortOption == .recent
    if showDayGroups {
      cachedDayGroups = groupedByDay(sorted, activityDates: activityDates)
    } else {
      cachedDayGroups = []
    }

    var trailingMeta: [UUID: String] = Dictionary(minimumCapacity: sorted.count)
    if activeDay != nil || showDayGroups {
      for vocab in sorted {
        let date = activityDates[vocab.id] ?? repository.latestActivityDate(for: vocab, on: activeDay, calendar: calendar)
        trailingMeta[vocab.id] = Self.shortTimeFormatter.string(from: date)
      }
    } else {
      for vocab in sorted {
        trailingMeta[vocab.id] = "\(vocab.encounterCount)次"
      }
    }
    cachedTrailingMetaByVocabId = trailingMeta
  }

  func scheduleSearchRecompute() {
    searchDebounceTask?.cancel()
    if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      searchDebounceTask = nil
      recomputeFilteredAndSorted()
      return
    }
    searchDebounceTask = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(120))
      guard !Task.isCancelled else { return }
      recomputeFilteredAndSorted()
      searchDebounceTask = nil
    }
  }

  func scopedVocabularies(from all: [Vocabulary]) -> [Vocabulary] {
    switch dateScope {
    case .all:
      return all
    case .day(let day):
      return all.filter { repository.isVocabulary($0, activeOn: day, calendar: calendar) }
    }
  }

  func filteredAndSortedVocabularies(
    from scoped: [Vocabulary],
    activeDay: Date?,
    now: Date
  ) -> (sorted: [Vocabulary], activityDates: [UUID: Date]) {
    let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let filtered = scoped.filter { vocab in
      let matchesFilter: Bool
      switch selectedFilter {
      case .all: matchesFilter = true
      case .matched: matchesFilter = vocab.resolvedMatchStatus != .unmatched
      case .unmatched: matchesFilter = vocab.resolvedMatchStatus == .unmatched
      case .due: matchesFilter = vocab.dueAt <= now
      case .mastered: matchesFilter = vocab.isMastered
      }
      guard matchesFilter else { return false }
      guard !q.isEmpty else { return true }
      return vocab.word.contains(q)
        || vocab.displayWord.lowercased().contains(q)
        || (vocab.meaning?.lowercased().contains(q) ?? false)
        || vocab.captures.contains { ($0.contextSentence?.lowercased().contains(q) ?? false) }
    }

    // Schwartzian transform: 预先计算每个词条的最近活动时间，避免在 O(N log N) 比较器中重复遍历 captures
    var activityDates: [UUID: Date] = [:]
    if sortOption == .recent || activeDay != nil {
      activityDates.reserveCapacity(filtered.count)
      for vocab in filtered {
        activityDates[vocab.id] = repository.latestActivityDate(for: vocab, on: activeDay, calendar: calendar)
      }
    }

    let sorted: [Vocabulary]
    switch sortOption {
    case .recent:
      sorted = filtered.sorted { lhs, rhs in
        let lDate = activityDates[lhs.id] ?? lhs.updatedAt
        let rDate = activityDates[rhs.id] ?? rhs.updatedAt
        if lDate != rDate { return lDate > rDate }
        return lhs.displayWord.localizedCaseInsensitiveCompare(rhs.displayWord) == .orderedAscending
      }
    case .encounters:
      sorted = filtered.sorted { lhs, rhs in
        if lhs.encounterCount != rhs.encounterCount { return lhs.encounterCount > rhs.encounterCount }
        return lhs.updatedAt > rhs.updatedAt
      }
    case .dueDate:
      sorted = filtered.sorted { lhs, rhs in
        if lhs.dueAt != rhs.dueAt { return lhs.dueAt < rhs.dueAt }
        return lhs.displayWord.localizedCaseInsensitiveCompare(rhs.displayWord) == .orderedAscending
      }
    case .alphabetical:
      sorted = filtered.sorted {
        $0.displayWord.localizedCaseInsensitiveCompare($1.displayWord) == .orderedAscending
      }
    }
    return (sorted, activityDates)
  }

  func groupedByDay(_ vocabs: [Vocabulary], activityDates: [UUID: Date]) -> [VocabularyDayGroup] {
    var grouped: [Date: [Vocabulary]] = [:]
    for vocab in vocabs {
      let latest = activityDates[vocab.id] ?? repository.latestActivityDate(for: vocab, on: nil, calendar: calendar)
      let day = calendar.startOfDay(for: latest)
      grouped[day, default: []].append(vocab)
    }
    return grouped.keys.sorted(by: >).map { day in
      let items = (grouped[day] ?? []).sorted {
        (activityDates[$0.id] ?? $0.updatedAt) > (activityDates[$1.id] ?? $1.updatedAt)
      }
      return VocabularyDayGroup(
        day: day,
        title: Self.daySectionTitle(for: day, calendar: calendar),
        items: items
      )
    }
  }

  func resolveSelectedVocabulary(
    filtered: [Vocabulary],
    all: [Vocabulary]
  ) -> Vocabulary? {
    if let id = selectedVocabularyId {
      if let inFiltered = filtered.first(where: { $0.id == id }) {
        return inFiltered
      }
      if let inAll = all.first(where: { $0.id == id }) {
        return inAll
      }
    }
    return filtered.first
  }

  var body: some View {
    let allSnapshot = cachedVocabularies
    let scopedSnapshot = cachedScopedVocabularies
    let filtered = cachedFilteredVocabularies
    let activeDays = cachedActiveDays
    let selectedVocab = resolveSelectedVocabulary(filtered: filtered, all: allSnapshot)
    let allUnmatchedPhrases = cachedAllUnmatchedPhrases
    let scopedUnmatchedPhrases = cachedScopedUnmatchedPhrases
    let scopedMissingMeaningVocabs = cachedScopedMissingMeaningVocabs
    let hasConfiguredAI = apiKeyStore.hasConfiguredKey
    let collectedVocabMap = cachedCollectedVocabMap

    VStack(spacing: 0) {
      VocabularySplitContainer {
        leftListColumn(
          allSnapshot: allSnapshot,
          scopedSnapshot: scopedSnapshot,
          filtered: filtered,
          activeDays: activeDays,
          displayedVocabularyId: selectedVocab?.id,
          scopedUnmatchedPhraseCount: scopedUnmatchedPhrases.count,
          scopedMissingMeaningVocabs: scopedMissingMeaningVocabs,
          hasConfiguredAI: hasConfiguredAI
        )
        .background {
          if visualStyle.isGlassAmbient {
            ZStack {
              Rectangle().fill(.ultraThinMaterial)
              LearningTheme.listColumnBackground(for: visualStyle)
            }
          } else {
            LearningTheme.listColumnBackground(for: visualStyle)
          }
        }
      } right: {
        ZStack {
          rightDetailStage(selectedVocab: selectedVocab, collectedVocabMap: collectedVocabMap)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .background(visualStyle.isGlassAmbient ? Color.clear : LearningTheme.detailCanvasBackground(for: visualStyle))
        .animation(LearningMotion.resolve(LearningMotion.page, reduceMotion: reduceMotion), value: selectedVocab?.id)
      }
    }
    // 快捷键朗读：⌘R 朗读当前选中单词，⌘⇧R 朗读主例句（与原句复习页保持一致）
    .background {
      if let vocab = selectedVocab {
        Group {
          Button("") {
            let token = "word:\(vocab.id.uuidString):\(speech.preferredAccent.rawValue)"
            speech.toggleSpeak(vocab.displayWord, accent: speech.preferredAccent, rate: SpeechSynthesizerService.normalRate, token: token)
          }
          .keyboardShortcut("r", modifiers: .command)

          if let sentence = vocab.primaryCapture?.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines),
             !sentence.isEmpty {
            Button("") {
              let capId = vocab.primaryCapture?.id.uuidString ?? "primary"
              let token = "sentence:\(capId):normal"
              speech.toggleSpeak(sentence, accent: speech.preferredAccent, rate: SpeechSynthesizerService.normalRate, token: token)
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
          }
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
      }
    }
    .toolbar {
      if isBatchEnrichingAI {
        ToolbarItem(placement: .automatic) {
          Button {
            batchAITask?.cancel()
            batchAITask = nil
            isBatchEnrichingAI = false
          } label: {
            HStack(spacing: 5) {
              ProgressView()
                .controlSize(.small)
              Text("停止 AI 补全")
            }
          }
        }
      } else if hasConfiguredAI && !scopedMissingMeaningVocabs.isEmpty {
        ToolbarItem(placement: .automatic) {
          Button {
            startBatchAIEnrichment(for: scopedMissingMeaningVocabs)
          } label: {
            Label("AI 补全 (\(scopedMissingMeaningVocabs.count))", systemImage: "sparkles")
          }
        }
      }
      if autoExtractWordsFromPhrases && !allUnmatchedPhrases.isEmpty {
        ToolbarItem(placement: .automatic) {
          Button {
            showBatchExtractSheet = true
          } label: {
            Label("整理短语", systemImage: "wand.and.stars")
          }
        }
      }
      ToolbarItem(placement: .automatic) {
        Button {
          dialogueExtractorInitialText = ""
          showDialogueExtractorSheet = true
        } label: {
          Label("对话拆词", systemImage: "text.word.spacing")
        }
      }
      ToolbarItem(placement: .primaryAction) {
        Button {
          showQuickCaptureSheet = true
        } label: {
          Image(systemName: "plus")
        }
        .keyboardShortcut("n", modifiers: .command)
        .accessibilityLabel("收录单词")
      }
    }
    .sheet(isPresented: $showQuickCaptureSheet) {
      QuickCaptureWordSheet(
        onAdded: { addedVocab in
          dateScope = .day(todayStart)
          selectedFilter = .all
          searchText = ""
          selectedVocabularyId = addedVocab.id
        },
        onSwitchToDialogueExtractor: { text in
          dialogueExtractorInitialText = text
          showDialogueExtractorSheet = true
        }
      )
      .background(LearningCanvasBackdrop(style: visualStyle))
      .environment(\.learningVisualStyle, visualStyle)
      .preferredColorScheme(visualStyle.preferredColorScheme)
    }
    .sheet(isPresented: $showDialogueExtractorSheet) {
      DialogueWordExtractorSheet(initialText: dialogueExtractorInitialText) { firstVocabId in
        dateScope = .day(todayStart)
        selectedFilter = .all
        searchText = ""
        if let firstVocabId {
          selectedVocabularyId = firstVocabId
        }
      }
      .background(LearningCanvasBackdrop(style: visualStyle))
      .environment(\.learningVisualStyle, visualStyle)
      .preferredColorScheme(visualStyle.preferredColorScheme)
    }
    .sheet(isPresented: $showBatchExtractSheet) {
      BatchExtractPhrasesSheet(
        scopedPhrases: scopedUnmatchedPhrases,
        allPhrases: allUnmatchedPhrases,
        scopedLabel: dateScope.isAll ? "全部" : Self.shortDayTitle(for: dateScope.selectedDay ?? todayStart, calendar: calendar)
      ) { result in
        if let firstId = result.firstExtractedVocabularyId {
          selectedVocabularyId = firstId
        } else if result.deletedOriginalCount > 0 {
          selectedVocabularyId = nil
        }
      }
      .background(LearningCanvasBackdrop(style: visualStyle))
      .environment(\.learningVisualStyle, visualStyle)
      .preferredColorScheme(visualStyle.preferredColorScheme)
    }
    .sheet(item: $bindingTargetVocabulary) { vocab in
      ManualLexiconBindSheet(vocabulary: vocab)
        .background(LearningCanvasBackdrop(style: visualStyle))
        .environment(\.learningVisualStyle, visualStyle)
        .preferredColorScheme(visualStyle.preferredColorScheme)
    }
    .sheet(item: $extractTargetVocabulary) { vocab in
      ExtractWordsFromPhraseSheet(vocabulary: vocab) { firstAddedId, deletedOriginal in
        if deletedOriginal && selectedVocabularyId == vocab.id {
          selectedVocabularyId = firstAddedId
        } else if let firstAddedId {
          selectedVocabularyId = firstAddedId
        }
      }
      .background(LearningCanvasBackdrop(style: visualStyle))
      .environment(\.learningVisualStyle, visualStyle)
      .preferredColorScheme(visualStyle.preferredColorScheme)
    }
    .onAppear {
      reloadVocabularies()
      applyRequestedDateIfNeeded(requestedDate)
      syncDateScopeForExternalSelectionIfNeeded(vocabId: selectedVocabularyId, all: cachedVocabularies)
    }
    .onChange(of: repository.dataVersion) {
      reloadVocabularies()
    }
    .onChange(of: dateScope) { _, _ in
      recomputeScopedAndFiltered()
    }
    .onChange(of: selectedFilter) { _, _ in
      recomputeFilteredAndSorted()
    }
    .onChange(of: sortOption) { _, _ in
      recomputeFilteredAndSorted()
    }
    .onChange(of: searchText) { _, _ in
      scheduleSearchRecompute()
    }
    .onChange(of: requestedDate) { _, newDate in
      applyRequestedDateIfNeeded(newDate)
    }
    .onChange(of: selectedVocabularyId) { _, newId in
      syncDateScopeForExternalSelectionIfNeeded(vocabId: newId, all: cachedVocabularies)
    }
    .onDisappear {
      searchDebounceTask?.cancel()
      searchDebounceTask = nil
      batchAITask?.cancel()
      batchAITask = nil
    }
  }

  func startBatchAIEnrichment(for targets: [Vocabulary]) {
    guard !isBatchEnrichingAI, !targets.isEmpty else { return }
    batchAITask?.cancel()
    isBatchEnrichingAI = true
    batchAIStatusMessage = "正在通过 DeepSeek 补全 \(targets.count) 条释义…"

    batchAITask = Task {
      let result = await repository.batchEnrichVocabulariesWithAI(targets)
      await MainActor.run {
        isBatchEnrichingAI = false
        if Task.isCancelled {
          batchAIStatusMessage = nil
        } else if let err = result.errorMessage, result.succeededCount == 0 {
          batchAIStatusMessage = err
        } else if result.failedCount > 0 {
          batchAIStatusMessage = "已补全 \(result.succeededCount) 条，\(result.failedCount) 条失败"
        } else if result.succeededCount > 0 {
          batchAIStatusMessage = "已为 \(result.succeededCount) 条词条补全 AI 释义与例句"
        } else {
          batchAIStatusMessage = nil
        }
      }
    }
  }

}
