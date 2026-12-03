import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

extension VocabularyLibraryView {
  // MARK: - Right Detail Stage

  @ViewBuilder
  func rightDetailStage(selectedVocab: Vocabulary?, collectedVocabMap: [String: UUID]) -> some View {
    if let vocab = selectedVocab {
      VocabularyDetailPane(
        vocabulary: vocab,
        highlightedDay: dateScope.selectedDay,
        collectedVocabByNormalizedWord: collectedVocabMap,
        onSelectVocabulary: { targetId in
          selectedVocabularyId = targetId
        },
        onRequestManualBind: { bindingTargetVocabulary = vocab },
        onRequestExtractWords: { extractTargetVocabulary = vocab },
        onDelete: {
          selectedVocabularyId = nil
          repository.deleteVocabulary(vocab)
        }
      )
      .id(vocab.id)
      .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 6)), removal: .identity))
    } else {
      ContentUnavailableView(
        NSLocalizedString("Select a word to see its definition and original sentence", comment: ""),
        systemImage: "text.book.closed",
        description: Text("Click an entry on the left to read its definition, hear US/UK pronunciation, or press ⌘N to quickly collect a new word.")
      )
    }
  }

  // MARK: - External Selection Sync

  func applyRequestedDateIfNeeded(_ date: Date?) {
    guard let date else { return }
    dateScope = .day(calendar.startOfDay(for: date))
    selectedFilter = .all
    searchText = ""
    selectedVocabularyId = nil
    requestedDate = nil
  }

  func syncDateScopeForExternalSelectionIfNeeded(vocabId: UUID?, all: [Vocabulary]) {
    guard let vocabId,
          let target = all.first(where: { $0.id == vocabId }) else {
      return
    }
    if case .day(let selectedDay) = dateScope,
       !repository.isVocabulary(target, activeOn: selectedDay, calendar: calendar) {
      let latestDate = repository.latestActivityDate(for: target, on: nil, calendar: calendar)
      dateScope = .day(calendar.startOfDay(for: latestDate))
    }
    if selectedFilter != .all {
      let now = Date.now
      let scoped = scopedVocabularies(from: all)
      let currentFiltered = filteredAndSortedVocabularies(from: scoped, activeDay: dateScope.selectedDay, now: now).sorted
      if !currentFiltered.contains(where: { $0.id == vocabId }) {
        selectedFilter = .all
        searchText = ""
      }
    }
  }

  // MARK: - Date Formatting Helpers

  static let sameYearDayFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = NSLocalizedString("MMM d", comment: "")
    return formatter
  }()

  static let otherYearDayFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = NSLocalizedString("MMM d, yyyy", comment: "")
    return formatter
  }()

  static let daySectionFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "yyyy-MM-dd · E"
    return formatter
  }()

  static func shortDayTitle(for day: Date, calendar: Calendar = .current) -> String {
    if calendar.isDateInToday(day) { return NSLocalizedString("Today", comment: "") }
    if calendar.isDateInYesterday(day) { return NSLocalizedString("Yesterday", comment: "") }
    let sameYear = calendar.component(.year, from: day) == calendar.component(.year, from: .now)
    return (sameYear ? sameYearDayFormatter : otherYearDayFormatter).string(from: day)
  }

  static func daySectionTitle(for day: Date, calendar: Calendar = .current) -> String {
    if calendar.isDateInToday(day) { return NSLocalizedString("Today", comment: "") }
    if calendar.isDateInYesterday(day) { return NSLocalizedString("Yesterday", comment: "") }
    return daySectionFormatter.string(from: day)
  }
}

