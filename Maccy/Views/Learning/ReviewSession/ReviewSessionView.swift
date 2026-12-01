import Defaults
import SwiftUI

struct ReviewSessionView: View {
  var onNavigateToVocabulary: ((UUID?) -> Void)? = nil

  @Environment(\.colorScheme) var colorScheme
  @Environment(\.accessibilityReduceMotion) var reduceMotion

  @State var repository = LearningRepository.shared
  @State var speech = SpeechSynthesizerService.shared
  @Default(.dailyNewWordLimit) var dailyNewLimit
  @Default(.dailyReviewLimit) var dailyReviewLimit
  @Default(.activeWordbookId) var activeWordbookId
  @Default(.dailyWordbookWordLimit) var dailyWordbookWordLimit
  @Default(.autoSpeakOnReviewCard) var autoSpeakOnCard

  @State var scope: ReviewQueueScope = .all
  @State var queue: [ReviewQueueItem] = []
  @State var queueLoadTask: Task<Void, Never>?
  @State var currentIndex: Int = 0
  @State var isRevealed: Bool = false
  @State var cardStartTime: Date = .now
  @State var sessionReviewedCount: Int = 0
  @State var wordbookState: LearningRepository.TodayWordbookQueueState? = nil
  @State var wordbookCompletedInSession: Int = 0

  // 内联个人笔记编辑与防抖落盘
  @State var showNoteEditor: Bool = false
  @State var noteDraft: String = ""
  @State var syncedNoteItemId: String?
  @State var noteSaveTask: Task<Void, Never>?
  @FocusState var isNoteFocused: Bool

  let scheduler = FSRSScheduler()
  let cardMaxWidth: CGFloat = 700
  let bottomBarHeight: CGFloat = 96

  var hasActiveWordbook: Bool {
    activeWordbookId != nil && repository.activeWordbookSource() != nil
  }

  var currentItem: ReviewQueueItem? {
    guard currentIndex >= 0, currentIndex < queue.count else { return nil }
    return queue[currentIndex]
  }

  var progressFraction: Double {
    guard !queue.isEmpty else { return 0 }
    return min(1.0, Double(currentIndex) / Double(queue.count))
  }

  var progressLabel: String {
    var parts: [String] = []
    if queueLoadTask != nil {
      return "正在加载复习队列"
    }
    if currentItem != nil {
      parts.append("第 \(min(currentIndex + 1, queue.count)) / \(queue.count) 词")
    } else {
      parts.append("今日队列已清零")
    }
    if let wb = wordbookState, wb.plannedTotal > 0 {
      let done = min(wb.plannedTotal, wb.completedToday + wordbookCompletedInSession)
      parts.append("词书 \(done)/\(wb.plannedTotal)")
    }
    parts.append("本次已完成 \(sessionReviewedCount)")
    return parts.joined(separator: " · ")
  }

  var body: some View {
    VStack(spacing: 0) {
      topControlBar

      if queueLoadTask != nil {
        ProgressView("正在加载复习队列")
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if let item = currentItem {
        reviewStage(for: item)
          .id("\(currentIndex)-\(item.id)")
          .transition(.opacity.combined(with: .scale(scale: 0.985)))
      } else {
        completionStage
          .transition(.opacity)
      }
    }
    .onAppear {
      loadQueue()
    }
    .onDisappear {
      queueLoadTask?.cancel()
      queueLoadTask = nil
      flushNoteImmediately()
      speech.stop()
    }
    .onChange(of: scope) { _, _ in
      loadQueue()
    }
    .onChange(of: activeWordbookId) { _, _ in
      if !hasActiveWordbook && scope == .wordbook {
        scope = .all
      }
      loadQueue()
    }
    .onChange(of: dailyWordbookWordLimit) { _, _ in
      loadQueue()
    }
    .onChange(of: dailyNewLimit) { _, _ in
      loadQueue()
    }
    .onChange(of: dailyReviewLimit) { _, _ in
      loadQueue()
    }
    .onChange(of: isNoteFocused) { oldValue, newValue in
      if oldValue && !newValue {
        flushNoteImmediately()
      }
    }
  }

  // MARK: - Top Control Bar & Hairline Progress

  var topControlBar: some View {
    VStack(spacing: 12) {
      HStack(spacing: 12) {
        Text(progressLabel)
          .font(.caption.monospacedDigit())
          .foregroundStyle(LearningTheme.secondaryText)
          .lineLimit(1)

        Spacer(minLength: 8)

        HStack(spacing: 8) {
          if hasActiveWordbook {
            LearningSegmentedControl(
              options: ReviewQueueScope.allCases,
              selection: $scope,
              title: \.rawValue
            )
          }

          HStack(spacing: 6) {
            Text("自动朗读")
              .font(.caption.weight(.medium))
              .foregroundStyle(LearningTheme.secondaryText)
            Toggle("自动朗读", isOn: $autoSpeakOnCard)
              .labelsHidden()
              .toggleStyle(.switch)
              .controlSize(.mini)
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 4.5)
          .background(
            Capsule()
              .fill(LearningTheme.glassControlFill(for: colorScheme))
          )
          .overlay(
            Capsule()
              .strokeBorder(
                LearningTheme.specularRimGradient(for: colorScheme),
                lineWidth: LearningTheme.thinBorderWidth
              )
          )

          Button {
            flushNoteImmediately()
            speech.stop()
            loadQueue(forceRefreshWordbook: true)
          } label: {
            Label("刷新队列", systemImage: "arrow.clockwise")
          }
          .buttonStyle(LearningGlassPillButtonStyle())
        }
      }

      HairlineProgressBar(
        progress: progressFraction,
        tint: LearningTheme.accent,
        height: 4
      )
    }
    .padding(.horizontal, 24)
    .padding(.top, 20)
    .padding(.bottom, 10)
  }

  // MARK: - Focused Flashcard Stage

  func reviewStage(for item: ReviewQueueItem) -> some View {
    let sentenceText = item.sentenceText
    let hasSentence = !(sentenceText?.isEmpty ?? true)
    let previews = scheduler.previewAllRatings(for: item.cardState)

    return GeometryReader { proxy in
      let stagePaddingV: CGFloat = 14
      let cardBottomSpacing: CGFloat = 18
      let cardInnerPadding: CGFloat = 24
      let maxCardHeight = max(220, proxy.size.height - bottomBarHeight - cardBottomSpacing - stagePaddingV * 2)
      let maxInnerHeight = max(140, maxCardHeight - cardInnerPadding * 2)

      VStack(spacing: 0) {
        Spacer(minLength: stagePaddingV)

        VStack(spacing: cardBottomSpacing) {
          flashcardSurface(
            for: item,
            sentenceText: sentenceText,
            hasSentence: hasSentence,
            innerPadding: cardInnerPadding,
            maxInnerHeight: maxInnerHeight
          )
          .frame(maxWidth: cardMaxWidth)

          bottomActionBar(
            for: item,
            previews: previews
          )
          .frame(maxWidth: cardMaxWidth)
          .frame(height: bottomBarHeight, alignment: .top)
        }
        .padding(.horizontal, 24)

        Spacer(minLength: stagePaddingV)
      }
      .frame(width: proxy.size.width, height: proxy.size.height)
    }
    .onAppear {
      syncNoteDraft(for: item)
      autoSpeakWordIfEnabled(for: item)
    }
  }

  func flashcardSurface(
    for item: ReviewQueueItem,
    sentenceText: String?,
    hasSentence: Bool,
    innerPadding: CGFloat,
    maxInnerHeight: CGFloat
  ) -> some View {
    let content = cardBodyContent(
      for: item,
      sentenceText: sentenceText,
      hasSentence: hasSentence
    )

    return ViewThatFits(in: .vertical) {
      content
        .frame(minHeight: min(196, maxInnerHeight), alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)

      ScrollView(.vertical, showsIndicators: false) {
        content
          .frame(maxWidth: .infinity, alignment: .topLeading)
      }
      .scrollIndicators(.hidden)
      .frame(height: maxInnerHeight)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .frame(maxHeight: maxInnerHeight)
    .arcGlassCard(cornerRadius: LearningTheme.bookCornerRadius, padding: innerPadding)
  }

  func cardBodyContent(
    for item: ReviewQueueItem,
    sentenceText: String?,
    hasSentence: Bool
  ) -> some View {
    let wordToken = wordSpeechToken(for: item)
    let sentenceToken = sentenceSpeechToken(for: item)
    let isPlayingWord = speech.isPlaying(token: wordToken)
    let isPlayingSentence = speech.isPlaying(token: sentenceToken)

    return VStack(alignment: .leading, spacing: 14) {
      // 卡片顶栏：来源徽章 + 朗读胶囊 + 词汇库跳转
      HStack(spacing: 8) {
        switch item {
        case .vocabulary(let vocab):
          SubtleTagPill(vocab.resolvedFSRSState.displayName, tint: LearningTheme.amber)
          if let app = vocab.primaryCapture?.sourceAppName, !app.isEmpty {
            SubtleTagPill(app, tint: LearningTheme.softBlue, systemImage: "app.badge")
          }
        case .wordbook(let planned):
          SubtleTagPill("今日词书", tint: LearningTheme.accent, systemImage: "book.pages")
          SubtleTagPill(
            planned.reason.shortBadgeText,
            tint: planned.reason.isAnchorLinked ? LearningTheme.brandPink : LearningTheme.secondaryText
          )
        }

        Spacer(minLength: 8)

        Button {
          speech.toggleSpeak(
            item.displayWord,
            accent: speech.preferredAccent,
            rate: SpeechSynthesizerService.normalRate,
            token: wordToken
          )
        } label: {
          HStack(spacing: 4) {
            Image(systemName: isPlayingWord ? "stop.fill" : "speaker.wave.2")
              .font(.caption)
              .symbolEffect(.variableColor.iterative, isActive: isPlayingWord)
            Text(isPlayingWord ? "停止" : "朗读单词")
          }
        }
        .buttonStyle(LearningGlassPillButtonStyle(tint: isPlayingWord ? LearningTheme.accent : nil))
        .keyboardShortcut("r", modifiers: .command)
        .accessibilityLabel(isPlayingWord ? "停止朗读单词" : "朗读单词")

        if hasSentence, let sentenceText {
          Button {
            speech.toggleSpeak(
              sentenceText,
              accent: speech.preferredAccent,
              rate: SpeechSynthesizerService.normalRate,
              token: sentenceToken
            )
          } label: {
            HStack(spacing: 4) {
              Image(systemName: isPlayingSentence ? "stop.fill" : "text.bubble")
                .font(.caption)
                .symbolEffect(.variableColor.iterative, isActive: isPlayingSentence)
              Text(isPlayingSentence ? "停止" : "读原句")
            }
          }
          .buttonStyle(LearningGlassPillButtonStyle(tint: isPlayingSentence ? LearningTheme.accent : nil))
          .keyboardShortcut("r", modifiers: [.command, .shift])
          .accessibilityLabel(isPlayingSentence ? "停止朗读原句" : "朗读原句")
        }

        if case .vocabulary(let vocab) = item, let onNavigateToVocabulary {
          Button {
            flushNoteImmediately()
            speech.stop()
            onNavigateToVocabulary(vocab.id)
          } label: {
            HStack(spacing: 3) {
              Text("词汇库")
              Image(systemName: "arrow.up.right")
                .font(.system(size: 9.5, weight: .semibold))
            }
          }
          .buttonStyle(LearningGlassPillButtonStyle())
          .accessibilityLabel("在词汇库中查看词条")
        }
      }

      // 目标单词/整句 + 词性（正反面位置完全固定，不发生跳跃）
      let isSentenceCard = item.displayWord.split(whereSeparator: \.isWhitespace).count >= 5
      let isDuplicateSentence = isSentenceCard && sentenceText.map {
        $0.trimmingCharacters(in: .whitespacesAndNewlines)
          .caseInsensitiveCompare(item.displayWord.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
      } == true

      HStack(alignment: .firstTextBaseline, spacing: 10) {
        Text(item.displayWord)
          .font(isSentenceCard ? .title2.weight(.bold) : LearningFont.wordDisplay)
          .fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)

        if let pos = item.partOfSpeech, !pos.isEmpty {
          SubtleTagPill(pos, tint: LearningTheme.secondaryText)
        }
      }

      if !isDuplicateSentence, hasSentence, let sentenceText {
        HighlightedSentenceText(
          sentence: sentenceText,
          targetWord: item.displayWord,
          surfaceForm: item.surfaceForm,
          font: .title3,
          lineSpacing: 6
        )
        .padding(.top, 2)
      }

      if isRevealed {
        VStack(alignment: .leading, spacing: 12) {
          Divider()
            .opacity(0.5)
            .padding(.top, 2)

          // 音标 + 词库来源
          if (item.phonetic?.isEmpty == false) || item.lexiconName != nil {
            HStack(spacing: 8) {
              if let phonetic = item.phonetic, !phonetic.isEmpty {
                Text("/\(phonetic)/")
                  .font(.subheadline)
                  .foregroundStyle(LearningTheme.secondaryText)
                  .textSelection(.enabled)
              }
              if let lexicon = item.lexiconName {
                SubtleTagPill(lexicon, tint: LearningTheme.accent)
              }
            }
          }

          // 中文释义
          if let meaning = item.meaning?.trimmingCharacters(in: .whitespacesAndNewlines), !meaning.isEmpty {
            FormattedMeaningText(meaning: meaning, font: .body, lineSpacing: 4)
          } else {
            Text("暂无词库释义，可前往词汇库补充或绑定词库。")
              .font(.callout)
              .foregroundStyle(LearningTheme.secondaryText)
          }

          // 可选展开「个人笔记」区域
          personalNoteSection(for: item)
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
      }
    }
  }

  func personalNoteSection(for item: ReviewQueueItem) -> some View {
    let trimmedNote = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    let boxShape = RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)

    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Button {
          withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
            showNoteEditor.toggle()
            if !showNoteEditor {
              flushNoteImmediately()
              isNoteFocused = false
            }
          }
        } label: {
          HStack(spacing: 5) {
            Image(systemName: showNoteEditor ? "chevron.down" : "chevron.right")
              .font(.system(size: 9.5, weight: .semibold))
            Text("个人笔记")
              .font(.caption.weight(.semibold))
            if !trimmedNote.isEmpty && !showNoteEditor {
              Text("· \(trimmedNote)")
                .font(.caption)
                .foregroundStyle(LearningTheme.secondaryText)
                .lineLimit(1)
            }
          }
          .foregroundStyle(LearningTheme.secondaryText)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        Spacer()

        if isNoteFocused {
          Text("Esc 退出编辑")
            .font(.caption2)
            .foregroundStyle(LearningTheme.tertiaryText)
        }
      }

      if showNoteEditor {
        TextField("记录助记、搭配或易混词（自动静默保存）…", text: $noteDraft, axis: .vertical)
          .textFieldStyle(.plain)
          .font(.callout)
          .lineLimit(1...4)
          .focused($isNoteFocused)
          .padding(9)
          .background(LearningTheme.glassControlFill(for: colorScheme, isHovered: isNoteFocused), in: boxShape)
          .overlay(
            boxShape.strokeBorder(
              isNoteFocused ? LearningTheme.accent.opacity(0.55) : LearningTheme.hairlineBorder,
              lineWidth: isNoteFocused ? 1 : LearningTheme.thinBorderWidth
            )
          )
          .onExitCommand {
            flushNoteImmediately()
            isNoteFocused = false
          }
          .onKeyPress(.escape) {
            flushNoteImmediately()
            isNoteFocused = false
            return .handled
          }
          .onChange(of: noteDraft) { _, _ in
            scheduleNoteDebouncedSave(for: item)
          }
          .transition(.opacity)
      }
    }
    .padding(10)
    .background(LearningTheme.glassControlFill(for: colorScheme), in: boxShape)
    .overlay(
      boxShape.strokeBorder(LearningTheme.hairlineBorder, lineWidth: LearningTheme.thinBorderWidth)
    )
  }

}
