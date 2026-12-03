import AppKit
import Defaults
import SwiftUI
import UniformTypeIdentifiers

/// 设置页面 3：学习（学习来源、今日学习计划、选词优先级、释义与 AI）。
struct LearningSettingsPage: View {
  var onStartWordbook: (() -> Void)? = nil
  var dailyReviewPlan: DailyReviewPlan? = nil

  @Environment(\.learningVisualStyle) private var visualStyle
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  // A. 学习来源
  @Default(.learningSourceCapturedEnabled) private var learningSourceCapturedEnabled
  @Default(.learningSourceWordbookEnabled) private var learningSourceWordbookEnabled
  @Default(.learningSourceManualEnabled) private var learningSourceManualEnabled
  @Default(.activeWordbookId) private var activeWordbookId

  // B. 今日学习计划（新词上限与每日学习时长目标统一收口在本页）
  @Default(.dailyWordbookWordLimit) private var dailyWordbookWordLimit
  @Default(.dailyNewWordLimit) private var dailyNewWordLimit
  @Default(.dailyStudyMinutesGoal) private var dailyStudyMinutesGoal

  // C. 选词优先级
  @Default(.wordSelectionPriorities) private var wordSelectionPriorities
  @Default(.wordbookSelectionMode) private var wordbookSelectionMode

  // D. 释义与 AI
  @Default(.localDictionaryFallbackEnabled) private var localDictionaryFallbackEnabled
  @Default(.deepSeekBaseURL) private var deepSeekBaseURL
  @Default(.deepSeekModel) private var deepSeekModel
  @Default(.autoEnrichUnmatchedWithAI) private var autoEnrichUnmatchedWithAI

  @State private var repository = LearningRepository.shared
  @State private var apiKeyStore = DeepSeekAPIKeyStore.shared
  @State private var draggedPriority: WordSelectionPriority? = nil
  @State private var isTestingDeepSeek = false
  @State private var deepSeekTestStatus: (ok: Bool, message: String)? = nil

  var body: some View {
    SettingsPageScrollContainer {
      learningSourcesSection
      dailyPlanSection
      selectionPrioritySection
      definitionAndAISection
    }
    .onAppear {
      let normalized = WordSelectionPriority.normalized(wordSelectionPriorities)
      if normalized != wordSelectionPriorities {
        wordSelectionPriorities = normalized
      }
    }
  }

  // MARK: - A. 学习来源

  private var learningSourcesSection: some View {
    let books = repository.fetchLexiconSources()
    let selectedBookID = books.first { $0.id.uuidString == activeWordbookId }?.id

    return SettingsSectionCard(
      NSLocalizedString("Study Sources", comment: ""),
      subtitle: NSLocalizedString("Captured entries go to the vocabulary library and learning queue first; they are not automatically added to today's tasks and do not consume the daily new-word quota.", comment: "")
    ) {
      SettingsToggleRow(
        title: NSLocalizedString("Words Captured While Reading", comment: ""),
        subtitle: NSLocalizedString("Include English words captured by selection or clipboard as daily study and review sources", comment: ""),
        isOn: $learningSourceCapturedEnabled
      )

      SettingsRowDivider()

      SettingsToggleRow(
        title: NSLocalizedString("Preset Wordbooks", comment: ""),
        subtitle: NSLocalizedString("Pick daily new words from installed wordbooks (CET-6, IELTS, TOEFL, etc.) that have not been collected yet", comment: ""),
        isOn: $learningSourceWordbookEnabled
      )

      if learningSourceWordbookEnabled {
        SettingsRow(
          title: NSLocalizedString("Current Wordbook", comment: ""),
          subtitle: books.isEmpty
            ? NSLocalizedString("No wordbook installed. Enable or import one in Lexicon Management first.", comment: "")
            : NSLocalizedString("Switching wordbooks regenerates today's new-word candidate queue", comment: "")
        ) {
          Picker("Current Wordbook", selection: Binding(
            get: { selectedBookID },
            set: { id in repository.setActiveWordbook(books.first { $0.id == id }) }
          )) {
            Text("No Wordbook Selected").tag(nil as UUID?)
            ForEach(books) { book in
              Text(book.name).tag(Optional(book.id))
            }
          }
          .labelsHidden()
          .frame(width: 210)
        }
      }

      SettingsRowDivider()

      SettingsToggleRow(
        title: NSLocalizedString("Manually Added Words", comment: ""),
        subtitle: NSLocalizedString("Include words you added manually in the vocabulary library or dialogue extraction in the daily learning queue", comment: ""),
        isOn: $learningSourceManualEnabled
      )
    }
  }

  // MARK: - B. 今日学习计划

  private var dailyPlanSection: some View {
    let books = repository.fetchLexiconSources()
    let hasSelectedBook = learningSourceWordbookEnabled
      && books.contains { $0.id.uuidString == activeWordbookId }
    let usage = dailyReviewPlan?.usage ?? repository.dailyReviewUsage()
    let remainingFirstNew = max(0, dailyNewWordLimit - usage.firstReviews)

    return SettingsSectionCard(
      NSLocalizedString("Today's Study Plan", comment: ""),
      subtitle: NSLocalizedString("Candidate words over the daily limit stay in the learning queue and are not lost. Configure the due-review limit separately on the Review & Data tab.", comment: "")
    ) {
      if let onStartWordbook {
        Button("Learn New Words", action: onStartWordbook)
          .buttonStyle(LearningPrimaryCTAButtonStyle(cornerRadius: 8))
          .disabled(!hasSelectedBook)
      }
    } content: {
      SettingsStepperRow(
        title: NSLocalizedString("Daily New Word Limit (Wordbook Study)", comment: ""),
        subtitle: NSLocalizedString("Maximum number of new words picked daily from the current wordbook", comment: ""),
        value: Binding(
          get: { dailyWordbookWordLimit },
          set: { repository.updateDailyWordbookLimit($0) }
        ),
        range: 5...200,
        step: 5,
        unit: NSLocalizedString("Word", comment: ""),
        isDisabled: !learningSourceWordbookEnabled
      )

      SettingsRowDivider()

      SettingsStepperRow(
        title: NSLocalizedString("Daily First-Learn Limit (Vocabulary Words)", comment: ""),
        subtitle: String(format: "%@ words studied today · %@ slots remaining (words over the limit stay in the learning queue)", String(describing: usage.firstReviews), String(describing: remainingFirstNew)),
        value: $dailyNewWordLimit,
        range: 5...200,
        step: 5,
        unit: NSLocalizedString("Word", comment: "")
      )

      SettingsRowDivider()

      SettingsStepperRow(
        title: NSLocalizedString("Daily Study Time Goal", comment: ""),
        subtitle: NSLocalizedString("Used to calculate today's study progress rings on Statistics and Review & Data", comment: ""),
        value: $dailyStudyMinutesGoal,
        range: 5...180,
        step: 5,
        unit: NSLocalizedString("minutes", comment: "")
      )
    }
  }

  // MARK: - C. 选词优先级

  private var selectionPrioritySection: some View {
    let ordered = WordSelectionPriority.normalized(wordSelectionPriorities)

    return SettingsSectionCard(
      NSLocalizedString("Word Selection Priority", comment: ""),
      subtitle: NSLocalizedString("Drag or use the up/down buttons to reorder; today's wordbook candidates are recalled and sorted strictly in this order.", comment: ""),
      infoText: NSLocalizedString("Changing the priority immediately clears today's unlearned wordbook cache and reselects words in the new order when Today's New Words is next loaded. Words already completed today stay unchanged.", comment: "")
    ) {
      if ordered != WordSelectionPriority.defaultOrder {
        Button("Restore Default Order") {
          updatePriorities(WordSelectionPriority.defaultOrder)
        }
        .buttonStyle(.link)
        .font(.caption)
      }
    } content: {
      VStack(spacing: 6) {
        ForEach(Array(ordered.enumerated()), id: \.element.id) { index, item in
          priorityRow(item: item, index: index, total: ordered.count)
            .onDrag {
              draggedPriority = item
              return NSItemProvider(object: item.rawValue as NSString)
            }
            .onDrop(
              of: [UTType.text],
              delegate: PriorityReorderDropDelegate(
                targetItem: item,
                items: ordered,
                draggedItem: $draggedPriority,
                onReorder: { newOrder in
                  updatePriorities(newOrder)
                }
              )
            )
        }
      }
      .padding(.vertical, 6)

      SettingsRowDivider()

      SettingsRow(
        title: NSLocalizedString("Wordbook Ranking Engine", comment: ""),
        subtitle: wordbookSelectionDetails
      ) {
        Picker("Wordbook Ranking Engine", selection: $wordbookSelectionMode) {
          ForEach(WordbookSelectionMode.allCases, id: \.self) { mode in
            Text(mode.title).tag(mode)
          }
        }
        .labelsHidden()
        .frame(width: 220)
      }

      if wordbookSelectionMode == .contextWithAI {
        DisclosureGroup(NSLocalizedString("Data Sent to DeepSeek", comment: "")) {
          Text("Only candidate words, wordbook definitions, words captured yesterday, sentence excerpts and source app names are sent. No local database files or private information.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.bottom, 6)
      }
    }
  }

  private func priorityRow(item: WordSelectionPriority, index: Int, total: Int) -> some View {
    let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
    let isDragging = draggedPriority == item
    let aiUnavailableNote = (item == .aiRanking && !apiKeyStore.hasConfiguredKey)

    return HStack(spacing: 10) {
      Image(systemName: "line.3.horizontal")
        .font(.caption)
        .foregroundStyle(.tertiary)
        .frame(width: 14)

      Text("\(index + 1)")
        .font(.system(size: 11, weight: .bold).monospacedDigit())
        .foregroundStyle(LearningTheme.sectionAccent(for: visualStyle))
        .frame(width: 20, height: 20)
        .background(
          Circle().fill(LearningTheme.accentBadgeFill(for: visualStyle))
        )

      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 6) {
          Text(item.title)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.primary)
          if aiUnavailableNote {
            SubtleTagPill("No Key Configured · Falls Back to On-Device", tint: LearningTheme.amber)
          }
        }
        Text(item.detail)
          .font(.caption2)
          .foregroundStyle(.secondary)
          .lineLimit(2)
      }

      Spacer(minLength: 8)

      HStack(spacing: 2) {
        Button {
          movePriority(from: index, offset: -1)
        } label: {
          Image(systemName: "chevron.up")
            .font(.system(size: 10, weight: .semibold))
            .frame(width: 22, height: 22)
        }
        .buttonStyle(.plain)
        .foregroundStyle(index == 0 ? .quaternary : .secondary)
        .disabled(index == 0)
        .accessibilityLabel(String(format: "Move Up %@", String(describing: item.title)))

        Button {
          movePriority(from: index, offset: 1)
        } label: {
          Image(systemName: "chevron.down")
            .font(.system(size: 10, weight: .semibold))
            .frame(width: 22, height: 22)
        }
        .buttonStyle(.plain)
        .foregroundStyle(index == total - 1 ? .quaternary : .secondary)
        .disabled(index == total - 1)
        .accessibilityLabel(String(format: "Move Down %@", String(describing: item.title)))
      }
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(
      shape.fill(LearningTheme.nestedSurfaceFill(for: visualStyle, isHovered: isDragging))
    )
    .overlay(
      shape.strokeBorder(
        isDragging
          ? LearningTheme.sectionAccent(for: visualStyle).opacity(0.6)
          : LearningTheme.nestedSurfaceBorder(for: visualStyle),
        lineWidth: 0.75
      )
    )
    .opacity(isDragging ? 0.72 : 1.0)
  }

  private func movePriority(from index: Int, offset: Int) {
    var list = WordSelectionPriority.normalized(wordSelectionPriorities)
    let target = index + offset
    guard list.indices.contains(index), list.indices.contains(target) else { return }
    withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
      list.swapAt(index, target)
      updatePriorities(list)
    }
  }

  private func updatePriorities(_ newOrder: [WordSelectionPriority]) {
    let normalized = WordSelectionPriority.normalized(newOrder)
    wordSelectionPriorities = normalized
    Defaults[.cachedDailyWordbookPlan] = nil
  }

  private var wordbookSelectionDetails: String {
    switch wordbookSelectionMode {
    case .contextWithAI:
      return NSLocalizedString("Combines yesterday's reading with DeepSeek ranking; falls back to on-device priority rules when DeepSeek is unavailable.", comment: "")
    case .contextOnDevice:
      return NSLocalizedString("Selects words entirely on this Mac using the priority order above and reading context; no network access.", comment: "")
    case .wordbookOrder:
      return NSLocalizedString("Follows the original wordbook order, skipping already collected entries.", comment: "")
    }
  }

  // MARK: - D. 释义与 AI

  private var definitionAndAISection: some View {
    let aiAvailable = apiKeyStore.hasConfiguredKey

    return SettingsSectionCard(
      NSLocalizedString("Definitions & AI", comment: ""),
      subtitle: NSLocalizedString("The local dictionary provides zero-latency offline definitions first; when DeepSeek is unavailable or unconfigured, it falls back to the local dictionary automatically.", comment: "")
    ) {
      SettingsStatusPill(
        text: aiAvailable ? NSLocalizedString("DeepSeek Configured", comment: "") : NSLocalizedString("Local Dictionary Only (AI Not Configured)", comment: ""),
        tone: aiAvailable ? .positive : .neutral
      )
    } content: {
      SettingsToggleRow(
        title: NSLocalizedString("Enable Local Dictionary Definitions", comment: ""),
        subtitle: NSLocalizedString("On a lexicon miss, the macOS system dictionary and local phrase breakdown are used as offline fallbacks (no network required)", comment: ""),
        isOn: $localDictionaryFallbackEnabled
      )

      SettingsRowDivider()

      SettingsRow(
        title: "DeepSeek API Key",
        subtitle: NSLocalizedString("Stored encrypted in the macOS Keychain — never written to disk or logs in plain text", comment: "")
      ) {
        SecureField("", text: $apiKeyStore.apiKey, prompt: Text("sk-..."))
          .labelsHidden()
          .textFieldStyle(.roundedBorder)
          .frame(width: 260)
          .onChange(of: apiKeyStore.apiKey) { _, _ in
            deepSeekTestStatus = nil
          }
      }

      SettingsRowDivider()

      SettingsRow(
        title: NSLocalizedString("Model Selection", comment: ""),
        subtitle: NSLocalizedString("deepseek-chat balances speed and cost; choose deepseek-reasoner for deeper analysis", comment: "")
      ) {
        Picker("Model", selection: $deepSeekModel) {
          Text("deepseek-chat (Recommended)").tag("deepseek-chat")
          Text("deepseek-reasoner (Deep Reasoning)").tag("deepseek-reasoner")
        }
        .labelsHidden()
        .frame(width: 220)
        .onChange(of: deepSeekModel) { _, _ in
          deepSeekTestStatus = nil
        }
      }

      SettingsRowDivider()

      SettingsRow(
        title: "API Base URL",
        subtitle: NSLocalizedString("Defaults to https://api.deepseek.com; OpenAI-compatible proxy endpoints are supported", comment: "")
      ) {
        HStack(spacing: 8) {
          TextField("", text: $deepSeekBaseURL, prompt: Text("https://api.deepseek.com"))
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .font(.system(.callout, design: .monospaced))
            .frame(width: 240)
            .onChange(of: deepSeekBaseURL) { _, _ in
              deepSeekTestStatus = nil
            }

          if deepSeekBaseURL.trimmingCharacters(in: .whitespacesAndNewlines) != "https://api.deepseek.com" {
            Button("Restore Defaults") {
              deepSeekBaseURL = "https://api.deepseek.com"
              deepSeekTestStatus = nil
            }
            .buttonStyle(.link)
            .font(.caption)
          }
        }
      }

      SettingsRowDivider()

      SettingsToggleRow(
        title: NSLocalizedString("Generate Fallback Definitions for Unmatched Entries", comment: ""),
        subtitle: NSLocalizedString("When the local lexicon has no match, DeepSeek is called automatically to generate a contextual definition and word breakdown from the original sentence", comment: ""),
        isOn: $autoEnrichUnmatchedWithAI,
        isDisabled: !aiAvailable
      )

      SettingsRowDivider()

      HStack(spacing: 10) {
        Button {
          testDeepSeekConnection()
        } label: {
          if isTestingDeepSeek {
            HStack(spacing: 6) {
              ProgressView()
                .controlSize(.small)
              Text("Testing connection…")
            }
          } else {
            Text("Test Connection")
          }
        }
        .buttonStyle(LearningGlassPillButtonStyle())
        .disabled(isTestingDeepSeek || !aiAvailable)

        if let status = deepSeekTestStatus {
          Label(
            status.message,
            systemImage: status.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
          )
          .font(.caption)
          .foregroundStyle(status.ok ? Color(red: 0.34, green: 0.72, blue: 0.52) : LearningTheme.coral)
          .fixedSize(horizontal: false, vertical: true)
        } else {
          Text(aiAvailable ? "Click to test whether the current key and endpoint are reachable." : "Without an API key, local dictionary definitions are used automatically.")
            .font(.caption)
            .foregroundStyle(.secondary)
        }

        Spacer()
      }
      .padding(.vertical, 8)
    }
  }

  private func testDeepSeekConnection() {
    let config = DeepSeekEnrichmentConfiguration(
      apiKey: apiKeyStore.apiKey,
      baseURL: deepSeekBaseURL,
      model: deepSeekModel
    )
    isTestingDeepSeek = true
    deepSeekTestStatus = nil
    Task {
      let provider = DeepSeekEnrichmentProvider(configuration: config)
      do {
        _ = try await provider.testConnection()
        await MainActor.run {
          isTestingDeepSeek = false
          deepSeekTestStatus = (true, NSLocalizedString("Connected — DeepSeek AI is available", comment: ""))
        }
      } catch {
        await MainActor.run {
          isTestingDeepSeek = false
          deepSeekTestStatus = (false, String(format: "Connection failed (local dictionary still available): %@", String(describing: error.localizedDescription)))
        }
      }
    }
  }
}

/// 支持拖拽重排选词优先级的 DropDelegate。
private struct PriorityReorderDropDelegate: DropDelegate {
  let targetItem: WordSelectionPriority
  let items: [WordSelectionPriority]
  @Binding var draggedItem: WordSelectionPriority?
  let onReorder: ([WordSelectionPriority]) -> Void

  func dropEntered(info: DropInfo) {
    guard let draggedItem,
          draggedItem != targetItem,
          let fromIndex = items.firstIndex(of: draggedItem),
          let toIndex = items.firstIndex(of: targetItem) else {
      return
    }
    var updated = items
    updated.move(fromOffsets: IndexSet(integer: fromIndex), toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex)
    onReorder(updated)
  }

  func performDrop(info: DropInfo) -> Bool {
    draggedItem = nil
    return true
  }

  func dropUpdated(info: DropInfo) -> DropProposal? {
    DropProposal(operation: .move)
  }
}
