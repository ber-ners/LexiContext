import AppKit
import Defaults
import Foundation
import OSLog

private let captureLogger = Logger(
  subsystem: Bundle.main.bundleIdentifier ?? "com.lexicontext.app",
  category: "CaptureCoordinator"
)

/// 捕获层统一协调器：挂载被动剪贴板与主动快捷键捕获，驱动过滤管线、词库自动对应、SwiftData 落库与静默反馈。
@MainActor
@Observable
final class CaptureCoordinator {
  static let shared = CaptureCoordinator()

  var lastCaptureBanner: String?
  var isShowingTransientFeedback: Bool = false
  var isPaused: Bool {
    get { Defaults[.ignoreEvents] }
    set { Defaults[.ignoreEvents] = newValue }
  }

  private let activeCapture = ActiveSelectionCapture()
  private let deduplicator = CaptureDeduplicator(windowSeconds: 60)
  private var feedbackClearTask: Task<Void, Never>?
  private var isProcessing = false
  private var pendingRawEvents: [RawCaptureEvent] = []

  private init() {}

  func start() {
    Clipboard.shared.clearHooks()
    Clipboard.shared.onNewCopy { [weak self] event in
      guard let self else { return }
      Task { @MainActor in
        await self.handlePassiveClipboardEvent(event)
      }
    }
    Clipboard.shared.start()
  }

  func triggerActiveSelectionCapture() {
    guard !isPaused else {
      showTransientFeedback("捕获已暂停")
      return
    }

    Task { @MainActor in
      do {
        let rawEvent = try await activeCapture.captureSelection()
        _ = await processRawEvent(rawEvent)
      } catch ActiveCaptureError.accessibilityPermissionMissing {
        Notifier.notifyAccessibilityRequired()
        showTransientFeedback("请开启辅助功能权限以支持划词捕获")
      } catch ActiveCaptureError.captureInProgress {
        // 防重入：静默忽略并发触发
        return
      } catch ActiveCaptureError.clipboardCannotBePreserved {
        showTransientFeedback("无法安全完成划词捕获，请直接复制选中的文本")
      } catch ActiveCaptureError.nothingSelected {
        showTransientFeedback("未检测到选中的英文文本")
      } catch {
        return
      }
    }
  }

  private func handlePassiveClipboardEvent(_ event: ClipboardTextEvent) async {
    guard !isPaused else { return }

    // 被动模式：尝试只读探测当前前台聚焦元素的原句上下文
    let probed = Accessibility.probeContextSentence(forWord: event.text, sourcePID: event.sourceAppPID)
    let rawEvent = RawCaptureEvent(
      rawText: event.text,
      contextSentence: probed.sentence,
      contextStatus: probed.sentence != nil ? .fullSentence : .wordOnly,
      captureMode: .passiveClipboard,
      sourceAppBundleId: event.sourceAppBundleId,
      sourceAppName: event.sourceAppName,
      sourceWindowTitle: probed.windowTitle,
      capturedAt: event.capturedAt
    )
    _ = await processRawEvent(rawEvent)
  }

  @discardableResult
  func processRawEvent(_ rawEvent: RawCaptureEvent) async -> CaptureOutcome {
    if isProcessing {
      // 串行排队而非丢弃快速连复制事件（限制队列上限防突发积压）
      if pendingRawEvents.count < 8 {
        pendingRawEvents.append(rawEvent)
        return .queued
      }
      captureLogger.warning("Capture queue is full (\(self.pendingRawEvents.count) pending); dropping event.")
      return .skipped(.queueFull)
    }
    isProcessing = true
    defer {
      isProcessing = false
      if !pendingRawEvents.isEmpty {
        let nextEvent = pendingRawEvents.removeFirst()
        Task { @MainActor [weak self] in
          await self?.processRawEvent(nextEvent)
        }
      }
    }

    let allowLongText = Defaults[.autoExtractWordsFromPhrases] || Defaults[.captureWholeSentenceOnTier2]
    let config = CaptureFilterConfig(
      maxLength: allowLongText ? 1500 : 300,
      maxSentenceLength: allowLongText ? 1500 : 400,
      filterCodeTokens: Defaults[.filterCodeTokens],
      allowWholeSentenceCapture: Defaults[.captureWholeSentenceOnTier2],
      customIgnoreRegexPatterns: Defaults[.ignoreRegexp],
      deduplicationWindowSeconds: 60
    )

    let pipeline = CaptureFilterPipeline(config: config)
    let filterResult = pipeline.process(rawEvent)

    guard case .accepted(let candidate) = filterResult else {
      if case .skipped(let reason) = filterResult {
        return .skipped(reason)
      }
      return .skipped(.emptyOrTooShort)
    }

    // 60 秒短时间重复防抖
    let isDuplicate = await deduplicator.shouldDeduplicate(
      appBundleId: candidate.sourceAppBundleId,
      normalizedWord: candidate.lemma ?? candidate.normalizedWord,
      contextSentence: candidate.contextSentence,
      at: candidate.capturedAt
    )
    if isDuplicate {
      return .deduplicated(word: candidate.lemma ?? candidate.normalizedWord)
    }

    // 词库自动对应匹配
    let repository = LearningRepository.shared
    let sources = repository.enabledLexiconDescriptors()
    let matcher = LexiconMatcher(store: Storage.shared.lexiconStore)
    let matchResult = try? await matcher.match(
      surfaceForm: candidate.surfaceForm,
      lemma: candidate.lemma,
      contextSentence: candidate.contextSentence,
      sources: sources
    )

    // 若捕获的是短语/对话/长句（整句始终拆词；短语未直接命中词库时拆词），自动识别并提取其中的英文实词入库（每词挂接各自所在原句）
    if (candidate.textKind == .sentence || (candidate.textKind == .phrase && matchResult == nil)),
       Defaults[.autoExtractWordsFromPhrases] {
      let extractedCandidates = CaptureFilterPipeline.extractVocabularyCandidates(
        from: candidate,
        filterCodeTokens: Defaults[.filterCodeTokens]
      )
      if !extractedCandidates.isEmpty {
        var recordedWords: [String] = []
        var firstOutcome: CaptureOutcome?
        var deduplicatedCount = 0
        var skippedByLexiconPolicyCount = 0

        for wordCandidate in extractedCandidates {
          let wordDup = await deduplicator.shouldDeduplicate(
            appBundleId: wordCandidate.sourceAppBundleId,
            normalizedWord: wordCandidate.lemma ?? wordCandidate.normalizedWord,
            contextSentence: wordCandidate.contextSentence,
            at: wordCandidate.capturedAt
          )
          if wordDup {
            deduplicatedCount += 1
            continue
          }

          let wordMatch = try? await matcher.match(
            surfaceForm: wordCandidate.surfaceForm,
            lemma: wordCandidate.lemma,
            contextSentence: wordCandidate.contextSentence,
            sources: sources
          )

          if Defaults[.capturePolicyMode] == .lexiconOnly && wordMatch == nil {
            skippedByLexiconPolicyCount += 1
            continue
          }

          let wordOutcome = repository.recordCapturedCandidate(wordCandidate, matchResult: wordMatch, deferSave: true)
          if firstOutcome == nil {
            firstOutcome = wordOutcome
          }
          switch wordOutcome {
          case .created(let word, _), .appendedContext(let word, _):
            recordedWords.append(word)
          case .deduplicated, .queued, .skipped:
            break
          }
        }

        if !recordedWords.isEmpty {
          repository.saveContext()
          StudyTimeTracker.shared.recordExternalLearningPulse(sourceApp: candidate.sourceAppName, at: candidate.capturedAt)
          let preview = recordedWords.prefix(3).joined(separator: ", ")
          let moreSuffix = recordedWords.count > 3 ? " 等" : ""
          let message = "已从短语提取 \(recordedWords.count) 词: \(preview)\(moreSuffix)"
          showTransientFeedback(message)
          notifyIfEnabled(message)
          return firstOutcome ?? .created(word: recordedWords[0], matchedLexicon: nil)
        }

        if skippedByLexiconPolicyCount > 0 {
          return .skipped(.notInLexiconPolicy)
        }
        if deduplicatedCount > 0 {
          return .deduplicated(word: candidate.normalizedWord)
        }
      }
    }

    // 检查「仅收录已导入词库中包含的词汇」策略开关
    if Defaults[.capturePolicyMode] == .lexiconOnly && matchResult == nil {
      return .skipped(.notInLexiconPolicy)
    }

    // 写入 SwiftData 学习库
    let outcome = repository.recordCapturedCandidate(candidate, matchResult: matchResult)

    switch outcome {
    case .created(let word, let lexiconName):
      StudyTimeTracker.shared.recordExternalLearningPulse(sourceApp: candidate.sourceAppName, at: candidate.capturedAt)
      let preview = Self.truncatedPreview(word)
      let suffix = lexiconName.map { " [匹配 \($0)]" } ?? (candidate.textKind == .sentence ? " [整句]" : " [未匹配词库]")
      let message = "已收录: \(preview)\(suffix)"
      showTransientFeedback(message)
      notifyIfEnabled(message)
    case .appendedContext(let word, let lexiconName):
      StudyTimeTracker.shared.recordExternalLearningPulse(sourceApp: candidate.sourceAppName, at: candidate.capturedAt)
      let preview = Self.truncatedPreview(word)
      let suffix = lexiconName.map { " [\($0)]" } ?? ""
      let message = "已追加原句: \(preview)\(suffix)"
      showTransientFeedback(message)
      notifyIfEnabled(message)
    case .deduplicated, .queued, .skipped:
      break
    }

    return outcome
  }

  private static func truncatedPreview(_ text: String, maxLength: Int = 42) -> String {
    guard text.count > maxLength else { return text }
    return String(text.prefix(maxLength)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
  }

  private func showTransientFeedback(_ text: String) {
    lastCaptureBanner = text
    isShowingTransientFeedback = true
    feedbackClearTask?.cancel()
    feedbackClearTask = Task { @MainActor in
      try? await Task.sleep(for: .seconds(3.5))
      if !Task.isCancelled {
        self.isShowingTransientFeedback = false
      }
    }
  }

  private func notifyIfEnabled(_ message: String) {
    guard Defaults[.silentNotificationsEnabled] else { return }
    let sound: NSSound? = Defaults[.captureSoundEnabled] ? .write : nil
    Notifier.notify(body: message, sound: sound)
  }
}
