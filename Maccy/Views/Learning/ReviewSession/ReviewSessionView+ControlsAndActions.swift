import Defaults
import SwiftUI

extension ReviewSessionView {
  // MARK: - Fixed-Height Bottom Action Bar

  func bottomActionBar(
    for item: ReviewQueueItem,
    previews: [FSRSRating: FSRSSchedulingResult]
  ) -> some View {
    VStack(spacing: 10) {
      if !isRevealed {
        HStack(spacing: 10) {
          Button {
            skipCurrentCard()
          } label: {
            HStack(spacing: 6) {
              Text("跳过")
              KeycapBadge("Tab")
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
          }
          .buttonStyle(LearningGlassPillButtonStyle())
          .keyboardShortcut(isNoteFocused ? nil : KeyboardShortcut(.tab, modifiers: []))

          Button {
            revealCard()
          } label: {
            HStack(spacing: 8) {
              Text("显示答案")
                .font(.subheadline.weight(.semibold))
              Text("Space")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(LearningTheme.brandWhite.opacity(colorScheme == .dark ? 0.16 : 0.20), in: Capsule())
            }
            .frame(minWidth: 196)
          }
          .buttonStyle(LearningPrimaryCTAButtonStyle(cornerRadius: 12))
          .keyboardShortcut(isNoteFocused ? nil : KeyboardShortcut(.space, modifiers: []))

          Button {
            markCurrentCardMastered(item: item)
          } label: {
            HStack(spacing: 6) {
              Image(systemName: "checkmark.seal")
              Text("已掌握")
              KeycapBadge("M")
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
          }
          .buttonStyle(LearningGlassPillButtonStyle(tint: LearningTheme.accent))
          .keyboardShortcut(isNoteFocused ? nil : KeyboardShortcut("m", modifiers: []))
        }
        .frame(height: 54, alignment: .center)
      } else {
        HStack(spacing: 10) {
          ForEach(FSRSRating.allCases, id: \.self) { rating in
            let intervalText = previews[rating]?.intervalDescription ?? ""
            ReviewRatingGlassButton(
              rating: rating,
              intervalText: intervalText,
              tint: LearningTheme.fsrsRatingColor(rating)
            ) {
              rateCurrentCard(item: item, rating: rating)
            }
            .keyboardShortcut(
              isNoteFocused
                ? nil
                : KeyboardShortcut(KeyEquivalent(Character("\(rating.rawValue)")), modifiers: [])
            )
          }
        }
        .frame(height: 56, alignment: .center)

        HStack(spacing: 12) {
          Button {
            skipCurrentCard()
          } label: {
            HStack(spacing: 4) {
              Text("跳过")
                .font(.caption)
              KeycapBadge("Tab")
            }
          }
          .buttonStyle(.plain)
          .foregroundStyle(LearningTheme.secondaryText)
          .keyboardShortcut(isNoteFocused ? nil : KeyboardShortcut(.tab, modifiers: []))

          Text("·")
            .foregroundStyle(LearningTheme.tertiaryText)

          Button {
            markCurrentCardMastered(item: item)
          } label: {
            HStack(spacing: 4) {
              Image(systemName: "checkmark.seal")
                .font(.caption)
              Text("标记已掌握")
                .font(.caption)
              KeycapBadge("M")
            }
          }
          .buttonStyle(.plain)
          .foregroundStyle(LearningTheme.secondaryText)
          .keyboardShortcut(isNoteFocused ? nil : KeyboardShortcut("m", modifiers: []))
        }
      }
    }
  }

  // MARK: - Completion State

  var completionStage: some View {
    let nextDueDescription = upcomingDueDescription()

    return VStack(spacing: 14) {
      Spacer()

      Image(systemName: "checkmark.seal.fill")
        .font(.system(size: 42))
        .foregroundStyle(LearningTheme.accent)

      Text("今日到期词汇已全部复习完成")
        .font(.title3.weight(.semibold))

      VStack(spacing: 4) {
        Text("本次共完成 \(sessionReviewedCount) 个词汇的主动回忆。")
          .font(.callout)
          .foregroundStyle(LearningTheme.secondaryText)

        Text(nextDueDescription)
          .font(.caption)
          .foregroundStyle(LearningTheme.tertiaryText)
      }
      .multilineTextAlignment(.center)

      HStack(spacing: 10) {
        Button {
          loadQueue(forceRefreshWordbook: true)
        } label: {
          Label("重新检查队列", systemImage: "arrow.clockwise")
            .font(.subheadline.weight(.semibold))
        }
        .buttonStyle(LearningPrimaryCTAButtonStyle())

        if let onNavigateToVocabulary {
          Button("返回词汇库") {
            onNavigateToVocabulary(nil)
          }
          .buttonStyle(LearningGlassPillButtonStyle())
        }
      }
      .padding(.top, 4)

      Spacer()
    }
    .padding(.horizontal, 24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  // MARK: - Actions & State Transitions

  func revealCard() {
    isNoteFocused = false
    withAnimation(LearningMotion.resolve(LearningMotion.smooth, reduceMotion: reduceMotion)) {
      isRevealed = true
    }
  }

  func skipCurrentCard() {
    flushNoteImmediately()
    speech.stop()
    isNoteFocused = false
    withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
      currentIndex += 1
      resetCardState()
    }
  }

  func markCurrentCardMastered(item: ReviewQueueItem) {
    flushNoteImmediately()
    speech.stop()
    isNoteFocused = false

    let targetVocab: Vocabulary
    switch item {
    case .vocabulary(let vocab):
      targetVocab = vocab
    case .wordbook(let planned):
      targetVocab = repository.materializeWordbookItem(planned)
      applyDraftNoteIfNeeded(to: targetVocab)
      wordbookCompletedInSession += 1
    }

    repository.markAsMastered(targetVocab)
    sessionReviewedCount += 1
    withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
      currentIndex += 1
      resetCardState()
    }
  }

  func rateCurrentCard(item: ReviewQueueItem, rating: FSRSRating) {
    flushNoteImmediately()
    speech.stop()
    isNoteFocused = false
    let durationMs = max(100, Int(Date.now.timeIntervalSince(cardStartTime) * 1000))

    let targetVocab: Vocabulary
    switch item {
    case .vocabulary(let vocab):
      targetVocab = vocab
    case .wordbook(let planned):
      targetVocab = repository.materializeWordbookItem(planned)
      applyDraftNoteIfNeeded(to: targetVocab)
      wordbookCompletedInSession += 1
    }

    repository.submitReview(
      vocabulary: targetVocab,
      rating: rating,
      reviewMode: .contextRecall,
      contextCaptureId: targetVocab.primaryCapture?.id,
      durationMs: durationMs
    )
    sessionReviewedCount += 1

    // 若评为「忘记」，本次会话末尾重插一次巩固
    if rating == .again {
      queue.append(.vocabulary(targetVocab))
    }

    withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
      currentIndex += 1
      resetCardState()
    }
  }

  func loadQueue(forceRefreshWordbook: Bool = false) {
    queueLoadTask?.cancel()
    flushNoteImmediately()
    speech.stop()

    let selectedScope = scope
    let newLimit = dailyNewLimit
    let reviewLimit = dailyReviewLimit
    let wordbookID = activeWordbookId
    let wordbookLimit = dailyWordbookWordLimit

    queueLoadTask = Task { @MainActor in
      let wbState = await repository.loadTodayWordbookQueue(forceRefresh: forceRefreshWordbook)
      guard !Task.isCancelled,
            scope == selectedScope, dailyNewLimit == newLimit, dailyReviewLimit == reviewLimit,
            activeWordbookId == wordbookID, dailyWordbookWordLimit == wordbookLimit else { return }

      let dueVocabs = repository.fetchDueReviewQueue(dailyNewLimit: newLimit, dailyReviewLimit: reviewLimit)
      var combined: [ReviewQueueItem] = []
      switch selectedScope {
      case .all:
        let dueKeys = Set(dueVocabs.map(\.word))
        combined.append(contentsOf: dueVocabs.map { .vocabulary($0) })
        if let wbState {
          let filteredBookItems = wbState.remainingItems.filter { !dueKeys.contains($0.entry.normalizedWord.lowercased()) }
          combined.append(contentsOf: filteredBookItems.map { .wordbook($0) })
        }
      case .dailyCapture:
        combined = dueVocabs.map { .vocabulary($0) }
      case .wordbook:
        combined = (wbState?.remainingItems ?? []).map { .wordbook($0) }
      }

      withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
        queueLoadTask = nil
        wordbookState = wbState
        wordbookCompletedInSession = 0
        queue = combined
        currentIndex = 0
        resetCardState()
      }
    }
  }

  func resetCardState() {
    isRevealed = false
    cardStartTime = .now
    isNoteFocused = false
    if let item = currentItem {
      syncNoteDraft(for: item)
    } else {
      noteDraft = ""
      syncedNoteItemId = nil
      showNoteEditor = false
    }
  }

  func autoSpeakWordIfEnabled(for item: ReviewQueueItem) {
    guard autoSpeakOnCard else { return }
    let token = wordSpeechToken(for: item)
    speech.speak(
      item.displayWord,
      language: speech.preferredAccent.rawValue,
      rate: SpeechSynthesizerService.normalRate,
      token: token
    )
  }

  func wordSpeechToken(for item: ReviewQueueItem) -> String {
    "review:word:\(item.id)"
  }

  func sentenceSpeechToken(for item: ReviewQueueItem) -> String {
    "review:sentence:\(item.id)"
  }

  func upcomingDueDescription() -> String {
    let now = Date.now
    let upcoming = repository.fetchAllVocabularies()
      .filter { $0.dueAt > now }
      .sorted { $0.dueAt < $1.dueAt }
      .first

    guard let nextDue = upcoming?.dueAt else {
      return "可在词库管理中指定每日背诵词书，或在日常阅读中划词按 ⌘⇧L 积累原句。"
    }

    let calendar = Calendar.current
    if calendar.isDateInToday(nextDue) {
      return "预计下次复习：今天 \(nextDue.formatted(date: .omitted, time: .shortened))"
    } else if calendar.isDateInTomorrow(nextDue) {
      return "预计下次复习：明天 \(nextDue.formatted(date: .omitted, time: .shortened))"
    } else {
      return "预计下次复习：\(nextDue.formatted(date: .abbreviated, time: .shortened))"
    }
  }

  // MARK: - Inline Note Debounced Save

  func syncNoteDraft(for item: ReviewQueueItem) {
    noteSaveTask?.cancel()
    noteSaveTask = nil
    syncedNoteItemId = item.id
    switch item {
    case .vocabulary(let vocab):
      noteDraft = vocab.customNote ?? ""
    case .wordbook:
      noteDraft = ""
    }
    showNoteEditor = false
  }

  func scheduleNoteDebouncedSave(for item: ReviewQueueItem) {
    guard syncedNoteItemId == item.id, case .vocabulary(let vocab) = item else { return }
    noteSaveTask?.cancel()
    noteSaveTask = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(400))
      guard !Task.isCancelled else { return }
      applyDraftNoteIfNeeded(to: vocab)
      noteSaveTask = nil
    }
  }

  func flushNoteImmediately() {
    noteSaveTask?.cancel()
    noteSaveTask = nil
    guard let item = currentItem, syncedNoteItemId == item.id, case .vocabulary(let vocab) = item else { return }
    applyDraftNoteIfNeeded(to: vocab)
  }

  func applyDraftNoteIfNeeded(to vocab: Vocabulary) {
    let normalized = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : noteDraft
    guard vocab.customNote != normalized else { return }
    vocab.customNote = normalized
    vocab.updatedAt = .now
    repository.saveContextSilently()
  }
}

