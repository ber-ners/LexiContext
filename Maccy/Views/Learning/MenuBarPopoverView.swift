import Defaults
import SwiftUI

/// 菜单栏的查词、捕获概览和学习入口。
struct MenuBarPopoverView: View {
  private static let panelWidth: CGFloat = 392
  private static let horizontalInset: CGFloat = 14

  let onOpenMainWindow: () -> Void
  let onOpenReview: () -> Void
  let onOpenLexicons: () -> Void
  let onOpenPreferences: () -> Void
  let onSelectVocabulary: (UUID) -> Void
  let onQuit: () -> Void

  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var coordinator = CaptureCoordinator.shared
  @State private var repository = LearningRepository.shared
  @Default(.ignoreEvents) private var capturePaused
  @Default(.learningVisualStyle) private var visualStyle

  @State private var lookupQuery: String = ""
  @State private var lookupResults: [(entry: LexiconEntry, sourceName: String)] = []
  @State private var optionalSentence: String = ""
  @State private var showSentenceField: Bool = false
  @State private var statusMessage: String?
  @State private var lookupTask: Task<Void, Never>?
  @State private var isLookingUp = false
  @State private var statusClearTask: Task<Void, Never>?

  init(
    onOpenMainWindow: @escaping () -> Void,
    onOpenReview: @escaping () -> Void,
    onOpenLexicons: @escaping () -> Void,
    onOpenPreferences: @escaping () -> Void,
    onSelectVocabulary: @escaping (UUID) -> Void = { _ in },
    onQuit: @escaping () -> Void
  ) {
    self.onOpenMainWindow = onOpenMainWindow
    self.onOpenReview = onOpenReview
    self.onOpenLexicons = onOpenLexicons
    self.onOpenPreferences = onOpenPreferences
    self.onSelectVocabulary = onSelectVocabulary
    self.onQuit = onQuit
  }

  @State private var stats = LearningStatsSnapshot(
    todayCaptures: 0,
    todayReviews: 0,
    dueCount: 0,
    totalVocabulary: 0,
    matchedCount: 0,
    masteredCount: 0,
    dailyTrend: []
  )
  @State private var recentCaptures: [Capture] = []
  @State private var hasEnabledLexicons: Bool = true

  private func reloadPopoverData() {
    stats = repository.computeStatistics(days: 7)
    recentCaptures = repository.fetchRecentCaptures(limit: 8)
    hasEnabledLexicons = repository.fetchLexiconSources().contains(where: \.isEnabled)
  }

  private var hasLookupQuery: Bool {
    !lookupQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 10) {
        captureControls
        lookupField
      }
      .padding(.horizontal, Self.horizontalInset)
      .padding(.vertical, 12)

      Divider().opacity(0.55)

      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          if let warning = Storage.shared.databaseRecoveryWarning {
            LearningBanner(kind: .warning, message: warning)
          }

          if let feedback = statusMessage ?? (coordinator.isShowingTransientFeedback ? coordinator.lastCaptureBanner : nil) {
            LearningBanner(kind: .success, message: feedback)
          }

          if hasLookupQuery {
            lookupSection
          } else {
            overview
            if !hasEnabledLexicons {
              lexiconLink
            }
            recentSection
          }
        }
        .frame(width: Self.panelWidth - Self.horizontalInset * 2, alignment: .leading)
        .padding(.horizontal, Self.horizontalInset)
        .padding(.vertical, 14)
      }
      .scrollIndicators(.hidden)
      .frame(width: Self.panelWidth, alignment: .leading)
      .clipped()
      .id(hasLookupQuery)

      Divider().opacity(0.55)

      footer
        .padding(.horizontal, Self.horizontalInset)
        .padding(.vertical, 10)
    }
    .animation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion), value: statusMessage)
    .animation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion), value: coordinator.isShowingTransientFeedback)
    .frame(width: Self.panelWidth, height: 430)
    .background(LearningCanvasBackdrop(style: visualStyle))
    .environment(\.learningVisualStyle, visualStyle)
    .tint(visualStyle.isDarkCanvas ? LearningTheme.darkAccent : nil)
    .accentColor(visualStyle.isDarkCanvas ? LearningTheme.darkAccent : nil)
    .preferredColorScheme(visualStyle.preferredColorScheme)
    .onAppear {
      statusMessage = nil
      reloadPopoverData()
      performLookup(lookupQuery)
      StudyTimeTracker.shared.setPopoverVisible(true)
    }
    .onChange(of: repository.dataVersion) {
      reloadPopoverData()
    }
    .onDisappear {
      lookupTask?.cancel()
      statusClearTask?.cancel()
      StudyTimeTracker.shared.setPopoverVisible(false)
    }
    .onChange(of: lookupQuery) { _, newValue in
      performLookup(newValue)
    }
  }

  private var captureControls: some View {
    HStack(spacing: 7) {
      HStack(spacing: 6) {
        Circle()
          .fill(capturePaused ? LearningTheme.amber : LearningTheme.accent)
          .frame(width: 7, height: 7)
        Text("LexiContext")
          .font(.system(size: 14, weight: .bold, design: .rounded))
      }

      SubtleTagPill(
        capturePaused ? "已暂停" : "捕获中",
        tint: capturePaused ? LearningTheme.amber : LearningTheme.accent
      )

      Spacer()

      KeycapBadge("⌘⇧L")

      Toggle("", isOn: Binding(
        get: { !capturePaused },
        set: { capturePaused = !$0 }
      ))
      .labelsHidden()
      .toggleStyle(.switch)
      .controlSize(.mini)
      .tint(LearningTheme.accent)
      .accessibilityLabel(capturePaused ? "恢复静默捕获" : "暂停静默捕获")
      .accessibilityIdentifier("capture-pause-switch")
    }
  }

  private var lookupField: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        LearningSearchField(
          placeholder: "查词或收录英文单词…",
          text: $lookupQuery,
          onSubmit: { quickAddCurrentQuery() },
          accessibilityIdentifier: "quick-add-word-field"
        )

        if hasLookupQuery {
          Button {
            withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
              showSentenceField.toggle()
            }
          } label: {
            Image(systemName: showSentenceField ? "text.quote" : "plus.bubble")
              .font(.caption)
          }
          .buttonStyle(LearningGlassPillButtonStyle())
          .accessibilityLabel(showSentenceField ? "隐藏原句输入框" : "添加原句")

          let isMultiWord = lookupQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace).count >= 2
          let autoSplitEnabled = Defaults[.autoExtractWordsFromPhrases]
          Button(isMultiWord ? (autoSplitEnabled ? "拆词收录" : "收录整句") : "收录") {
            quickAddCurrentQuery()
          }
          .buttonStyle(LearningPrimaryCTAButtonStyle(cornerRadius: 8))
          .accessibilityIdentifier("quick-add-word-button")
        }
      }

      if showSentenceField && hasLookupQuery {
        let sentenceShape = RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)
        TextField("可选：粘贴或输入包含该词的原句…", text: $optionalSentence)
          .textFieldStyle(.plain)
          .font(.caption)
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
          .background(LearningTheme.glassControlFill(for: colorScheme), in: sentenceShape)
          .overlay(
            sentenceShape.strokeBorder(
              LearningTheme.specularRimGradient(for: colorScheme),
              lineWidth: LearningTheme.thinBorderWidth
            )
          )
          .transition(.opacity.combined(with: .move(edge: .top)))
      }
    }
  }

  private var overview: some View {
    HStack(spacing: 8) {
      miniStatCard(title: "今日捕获", value: "\(stats.todayCaptures)", tint: LearningTheme.softBlue)
      miniStatCard(title: "待复习", value: "\(stats.dueCount)", tint: stats.dueCount > 0 ? LearningTheme.amber : LearningTheme.accent)
      miniStatCard(title: "总词汇", value: "\(stats.totalVocabulary)", tint: LearningTheme.primaryText)
    }
  }

  private var lexiconLink: some View {
    Button {
      onOpenLexicons()
    } label: {
      HStack(spacing: 6) {
        Image(systemName: "books.vertical.fill")
          .font(.caption)
          .foregroundStyle(LearningTheme.softBlue)
        Text("启用本地词库")
          .font(.caption)
        Spacer()
        Image(systemName: "chevron.right")
          .font(.caption2)
          .foregroundStyle(LearningTheme.secondaryText)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 7)
      .background(
        LearningTheme.softBlue.opacity(0.10),
        in: RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)
          .strokeBorder(LearningTheme.softBlue.opacity(0.22), lineWidth: LearningTheme.thinBorderWidth)
      )
    }
    .buttonStyle(.plain)
  }

  private var lookupSection: some View {
    VStack(alignment: .leading, spacing: 6) {
      sectionTitle("词库匹配")

      if isLookingUp {
        Text("正在查词…")
          .font(.caption)
          .foregroundStyle(LearningTheme.secondaryText)
      } else if lookupResults.isEmpty {
        Text(hasEnabledLexicons ? "本地词库暂无匹配，可以直接收录。" : "当前未启用本地词库，可以直接收录。")
          .font(.caption)
          .foregroundStyle(LearningTheme.secondaryText)
        if !hasEnabledLexicons {
          lexiconLink
        }
      } else {
        ForEach(lookupResults.prefix(5), id: \.entry.id) { item in
          HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
              HStack(spacing: 5) {
                Text(item.entry.word)
                  .font(.subheadline.weight(.semibold))
                  .lineLimit(1)
                  .layoutPriority(1)
                if let phonetic = item.entry.phonetic, !phonetic.isEmpty {
                  Text("/\(phonetic)/")
                    .font(.caption2)
                    .foregroundStyle(LearningTheme.secondaryText)
                    .lineLimit(1)
                }
                Text(item.sourceName)
                  .font(.caption2.weight(.medium))
                  .foregroundStyle(LearningTheme.secondaryText)
                  .lineLimit(1)
              }
              if let meaning = item.entry.meaning {
                Text(meaning.replacingOccurrences(of: "\n", with: " "))
                  .font(.caption)
                  .foregroundStyle(LearningTheme.secondaryText)
                  .lineLimit(2)
              }
            }
            Spacer(minLength: 4)
            Button {
              addFromLookup(item.entry, sourceName: item.sourceName)
            } label: {
              Image(systemName: "plus.circle.fill")
                .font(.body)
                .foregroundStyle(LearningTheme.accent)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("收录 \(item.entry.word)")
          }
          .padding(.vertical, 6)
          .padding(.horizontal, 8)
          .background(
            LearningTheme.glassControlFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)
          )
          .overlay(
            RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)
              .strokeBorder(
                LearningTheme.specularRimGradient(for: colorScheme),
                lineWidth: LearningTheme.thinBorderWidth
              )
          )
        }
      }
    }
  }

  private var recentSection: some View {
    VStack(alignment: .leading, spacing: 6) {
      sectionTitle("最近捕获")

      if recentCaptures.isEmpty {
        Text(capturePaused ? "暂无捕获，静默捕获已暂停。" : "暂无捕获。复制英文单词即可收录。")
          .font(.caption)
          .foregroundStyle(LearningTheme.secondaryText)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.vertical, 10)
      } else {
        ForEach(recentCaptures, id: \.id) { capture in
          RecentCapturePopoverRow(capture: capture) {
            if let vocabId = capture.vocabulary?.id {
              onSelectVocabulary(vocabId)
            } else {
              onOpenMainWindow()
            }
          }
        }
      }
    }
  }

  private var footer: some View {
    HStack(spacing: 8) {
      Button {
        onOpenMainWindow()
      } label: {
        Label("打开学习窗口", systemImage: "book")
          .font(.caption.weight(.semibold))
      }
      .buttonStyle(LearningPrimaryCTAButtonStyle(cornerRadius: 8))
      .accessibilityIdentifier("open-learning-window")

      if stats.dueCount > 0 {
        Button("开始复习", action: onOpenReview)
          .buttonStyle(LearningGlassPillButtonStyle(tint: LearningTheme.accent))
          .accessibilityLabel("开始复习，待复习 \(stats.dueCount) 词")
      }

      Spacer(minLength: 0)

      Button {
        onOpenPreferences()
      } label: {
        Image(systemName: "gearshape")
      }
      .buttonStyle(LearningGlassPillButtonStyle())
      .accessibilityLabel("偏好设置")

      Button {
        onQuit()
      } label: {
        Image(systemName: "power")
      }
      .buttonStyle(LearningGlassPillButtonStyle())
      .accessibilityLabel("退出 LexiContext")
    }
  }

  private func sectionTitle(_ title: String) -> some View {
    Text(title)
      .font(.caption.weight(.semibold))
      .foregroundStyle(LearningTheme.secondaryText)
      .accessibilityAddTraits(.isHeader)
  }

  private func miniStatCard(title: String, value: String, tint: Color) -> some View {
    VStack(spacing: 2) {
      Text(value)
        .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
        .foregroundStyle(tint)
      Text(title)
        .font(.caption2)
        .foregroundStyle(LearningTheme.secondaryText)
    }
    .frame(maxWidth: .infinity)
    .arcGlassCard(cornerRadius: LearningTheme.itemCornerRadius, padding: 8)
  }

  private func showTransientStatus(_ message: String) {
    statusMessage = message
    statusClearTask?.cancel()
    statusClearTask = Task { @MainActor in
      try? await Task.sleep(for: .seconds(2.5))
      if !Task.isCancelled {
        statusMessage = nil
      }
    }
  }

  private func performLookup(_ query: String) {
    lookupTask?.cancel()
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    lookupResults = []
    isLookingUp = !trimmed.isEmpty
    guard !trimmed.isEmpty else { return }

    let sources = repository.enabledLexiconDescriptors()
    lookupTask = Task {
      try? await Task.sleep(for: .milliseconds(180))
      guard !Task.isCancelled else { return }
      let matcher = LexiconMatcher(store: Storage.shared.lexiconStore)
      let results = (try? await matcher.search(query: trimmed, sources: sources, limit: 8)) ?? []
      guard !Task.isCancelled else { return }
      await MainActor.run {
        if lookupQuery.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed {
          lookupResults = results
          isLookingUp = false
        }
      }
    }
  }

  private func addFromLookup(_ entry: LexiconEntry, sourceName: String) {
    let match = LexiconMatchResult(entry: entry, sourceName: sourceName, strategy: .exactSurface)
    _ = repository.addManualVocabulary(
      word: entry.word,
      surfaceForm: lookupQuery.trimmingCharacters(in: .whitespacesAndNewlines),
      contextSentence: optionalSentence,
      matchResult: match
    )
    showTransientStatus("已收录: \(entry.word) [\(sourceName)]")
    lookupQuery = ""
    optionalSentence = ""
    lookupResults = []
    showSentenceField = false
  }

  private func quickAddCurrentQuery() {
    let trimmed = lookupQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }

    if let first = lookupResults.first, first.entry.normalizedWord == trimmed.lowercased() {
      addFromLookup(first.entry, sourceName: first.sourceName)
      return
    }

    let sources = repository.enabledLexiconDescriptors()
    let sentence = optionalSentence

    let wordTokens = trimmed.split(whereSeparator: \.isWhitespace)
    if wordTokens.count >= 2, Defaults[.autoExtractWordsFromPhrases] {
      let extracted = CaptureFilterPipeline.extractDialogueWords(from: trimmed, filterCodeTokens: Defaults[.filterCodeTokens])
      if !extracted.isEmpty {
        Task {
          let matcher = LexiconMatcher(store: Storage.shared.lexiconStore)
          var savedWords: [String] = []
          for cand in extracted {
            let matched = sources.isEmpty ? nil : (try? await matcher.match(
              surfaceForm: cand.surfaceForm,
              lemma: cand.lemma,
              contextSentence: cand.contextSentence,
              sources: sources
            ))
            await MainActor.run {
              let vocab = repository.addManualVocabulary(
                word: matched?.entry.word ?? cand.lemma ?? cand.surfaceForm,
                surfaceForm: cand.surfaceForm,
                contextSentence: sentence.isEmpty ? cand.contextSentence : sentence,
                matchResult: matched,
                sourceAppName: "对话拆词"
              )
              if matched == nil {
                repository.scheduleAutoAIEnrichmentIfEnabled(for: vocab)
              }
              savedWords.append(vocab.displayWord)
            }
          }
          await MainActor.run {
            let preview = savedWords.prefix(3).joined(separator: ", ")
            let more = savedWords.count > 3 ? " 等" : ""
            showTransientStatus("已提取收录 \(savedWords.count) 词: \(preview)\(more)")
            lookupQuery = ""
            optionalSentence = ""
            lookupResults = []
            showSentenceField = false
          }
        }
        return
      }
    }

    Task {
      let matcher = LexiconMatcher(store: Storage.shared.lexiconStore)
      let matched = try? await matcher.match(surfaceForm: trimmed, contextSentence: sentence.isEmpty ? nil : sentence, sources: sources)
      await MainActor.run {
        let vocab = repository.addManualVocabulary(
          word: trimmed,
          surfaceForm: trimmed,
          contextSentence: sentence,
          matchResult: matched
        )
        let tag = matched.map { " [\($0.sourceName)]" } ?? " [未匹配词库]"
        showTransientStatus("已收录: \(vocab.displayWord)\(tag)")
        lookupQuery = ""
        optionalSentence = ""
        lookupResults = []
        showSentenceField = false
      }
    }
  }
}

private struct RecentCapturePopoverRow: View {
  let capture: Capture
  let onTap: () -> Void

  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isHovered = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)
    Button(action: onTap) {
      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 6) {
          Text(capture.vocabulary?.displayWord ?? capture.surfaceForm)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(LearningTheme.primaryText)
            .lineLimit(1)
            .layoutPriority(1)
          if let lexicon = capture.vocabulary?.matchedLexiconName {
            Text(lexicon)
              .font(.caption2)
              .foregroundStyle(LearningTheme.secondaryText)
              .lineLimit(1)
          }
          Spacer(minLength: 4)
          if let app = capture.sourceAppName {
            Text(app)
              .font(.caption2)
              .foregroundStyle(LearningTheme.secondaryText)
              .lineLimit(1)
              .frame(maxWidth: 96, alignment: .trailing)
          }
          Image(systemName: "chevron.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(LearningTheme.tertiaryText)
        }
        if let sentence = capture.contextSentence, !sentence.isEmpty {
          Text(sentence)
            .font(.caption)
            .foregroundStyle(LearningTheme.secondaryText)
            .lineLimit(1)
        } else if let meaning = capture.vocabulary?.meaning {
          Text(meaning.replacingOccurrences(of: "\n", with: " "))
            .font(.caption)
            .foregroundStyle(LearningTheme.secondaryText)
            .lineLimit(1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 7)
      .padding(.horizontal, 9)
      .background(
        shape.fill(LearningTheme.glassControlFill(for: colorScheme, isHovered: isHovered))
      )
      .overlay(
        shape.strokeBorder(
          LearningTheme.specularRimGradient(for: colorScheme, isHovered: isHovered),
          lineWidth: LearningTheme.thinBorderWidth
        )
      )
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .onHover { hovering in
      withAnimation(LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion)) {
        isHovered = hovering
      }
    }
  }
}

#if DEBUG
#Preview("菜单栏弹窗") {
  LearningRepository.shared.seedPreviewDataIfNeeded()
  return MenuBarPopoverView(
    onOpenMainWindow: {},
    onOpenReview: {},
    onOpenLexicons: {},
    onOpenPreferences: {},
    onSelectVocabulary: { _ in },
    onQuit: {}
  )
}
#endif
