import AppKit
import CoreGraphics
import Defaults
import Foundation
import OSLog
import SwiftData

let studyTimeLogger = Logger(
  subsystem: Bundle.main.bundleIdentifier ?? "com.lexicontext.app",
  category: "StudyTimeTracker"
)

/// 后台自动学习时长追踪后端服务：
/// 1. 应用内活跃学习自动计时（词汇库、原句复习、词库管理、统计中心、菜单栏查词），带无操作防挂机暂停、TTS 朗读保持与跨零点切片；
/// 2. 静默划词阅读脉冲拼接（在浏览器/阅读器中连续查词/捕获自动估算并拼接阅读时长）；
/// 3. 单卡复习耗时去重与 30 秒级 SwiftData 增量落盘检查点（防止意外退出丢失时长）；
/// 4. 兼容保留可选的手动专注计时器与手动补录。
@MainActor
@Observable
final class StudyTimeTracker {
  static let shared = StudyTimeTracker()

  // MARK: - Observable State for UI

  var sessions: [StudySessionAnalyticsRecord] = []
  /// 独立于 `LearningRepository.dataVersion` 的学习时长版本号，避免 30 秒检查点触发词汇全表重载。
  var studyTimeVersion: Int = 0
  private(set) var isRunning: Bool = false
  private(set) var isFocusPaused: Bool = false
  private(set) var elapsedSeconds: Int = 0

  private(set) var isAutoTrackingActive: Bool = false
  private(set) var isAutoPausedForIdle: Bool = false
  private(set) var isSilentReadingActive: Bool = false
  private(set) var currentActiveSection: String? = nil

  /// 当前会话实时有效秒数（包含已检查点落盘的同一会话前段 + 未落盘增量，便于侧边栏/顶栏展示）。
  private(set) var liveSessionDisplaySeconds: Int = 0
  /// 尚未持久化到 SwiftData 的增量秒数（与 `todayStudySeconds` 相加即今日实时总学习秒数）。
  private(set) var liveAutoUnsavedSeconds: Int = 0

  /// 当前尚未落盘的活跃计时秒数（用于 UI 实时刷新今日学习环与时长）。
  var liveUnsavedSeconds: Int {
    liveAutoUnsavedSeconds + (isRunning ? elapsedSeconds : 0)
  }

  /// 按各计时来源的结算规则估算指定日期之后的未落盘时长。
  func liveUnsavedSeconds(since start: Date) -> Int {
    let now = Date.now

    func secondsAfterStart(_ seconds: Int, endingAt end: Date) -> Int {
      min(seconds, max(0, Int(end.timeIntervalSince(start))))
    }

    let focusSeconds = secondsAfterStart(isRunning ? elapsedSeconds : 0, endingAt: now)
    let inAppSeconds = secondsAfterStart(
      inAppAccumulator.unpersistedSeconds,
      endingAt: inAppAccumulator.lastActiveAt ?? now
    )
    let readingSeconds = readingAccumulator.pendingSeconds
    let lastPulse = readingAccumulator.lastPulseAt ?? now
    let readingStart = readingAccumulator.sessionStart ?? lastPulse
    let readingEnd = max(lastPulse, readingStart.addingTimeInterval(TimeInterval(readingSeconds)))
    return focusSeconds + inAppSeconds + secondsAfterStart(readingSeconds, endingAt: readingEnd)
  }

  var formattedElapsed: String {
    Self.formatClock(seconds: elapsedSeconds)
  }

  var formattedLiveSession: String {
    Self.formatClock(seconds: liveSessionDisplaySeconds)
  }

  var autoStatusLabel: String {
    if isRunning {
      return isFocusPaused ? "已暂停 \(formattedElapsed)" : "专注计时 \(formattedElapsed)"
    }
    if isAutoTrackingActive {
      return "自动记录中"
    }
    if isAutoPausedForIdle {
      return "待机暂停"
    }
    if isSilentReadingActive {
      return "静默阅读中"
    }
    if !Defaults[.autoTrackInAppStudyTime] && !Defaults[.autoTrackCaptureReadingTime] {
      return "自动记录已关闭"
    }
    return "自动记录就绪"
  }

  // MARK: - Internal Engine & Lifecycle

  var inAppAccumulator = InAppStudyAccumulator()
  var readingAccumulator = ReadingPulseAccumulator()
  var activePersistedRowIDs: [Date: UUID] = [:]

  var focusStartedAt: Date?
  var focusAccumulatedSeconds: Int = 0
  var focusTickTask: Task<Void, Never>?

  var hasStartedBackend = false
  var heartbeatTask: Task<Void, Never>?
  var settingsTasks: [Task<Void, Never>] = []
  var notificationTokens: [NSObjectProtocol] = []
  var workspaceTokens: [NSObjectProtocol] = []

  var mainWindowSection: String? = nil
  var isPopoverVisible: Bool = false

  let legacyStorageURL: URL

  var context: ModelContext { Storage.shared.context }

  private init() {
    let dir = URL.applicationSupportDirectory.appending(path: "LexiContext", directoryHint: .isDirectory)
    self.legacyStorageURL = dir.appending(path: "study_sessions.json")
    syncSettingsToEngine()
    migrateLegacyJSONIfNeeded()
    reloadSessionsFromStore()
  }

  // MARK: - Backend Lifecycle

  /// 启动自动学习时长追踪后端（幂等，应在应用启动时调用）。
  func startBackend() {
    guard !hasStartedBackend else { return }
    hasStartedBackend = true

    syncSettingsToEngine()
    registerLifecycleObservers()
    startSettingUpdatesObserver()
    refreshWindowActivityState()
  }

  func setMainWindowActiveSection(_ section: String?) {
    if !hasStartedBackend {
      #if DEBUG
      if !AppDelegate.isTesting && !Storage.isPreview {
        startBackend()
      }
      #else
      startBackend()
      #endif
    }

    let previous = mainWindowSection
    mainWindowSection = section

    if previous != section {
      flushInAppSession(now: .now)
    }

    refreshWindowActivityState()
  }

  func setPopoverVisible(_ visible: Bool) {
    if !hasStartedBackend {
      #if DEBUG
      if !AppDelegate.isTesting && !Storage.isPreview {
        startBackend()
      }
      #else
      startBackend()
      #endif
    }

    if isPopoverVisible && !visible {
      flushInAppSession(now: .now)
    }
    isPopoverVisible = visible
    refreshWindowActivityState()
  }

  /// 接收外部划词捕获 / 菜单栏快速查词脉冲，自动拼接静默阅读时长。
  func recordExternalLearningPulse(sourceApp: String?, at now: Date = .now) {
    guard Defaults[.autoTrackCaptureReadingTime] else { return }
    guard !isRunning else { return }

    // 若用户当前正在主学习窗口内主动计时，不重复累加外部阅读脉冲
    if inAppAccumulator.isActivelyRecording {
      return
    }

    if let closed = readingAccumulator.recordPulse(at: now, sourceApp: sourceApp) {
      persistSlices(
        closed.slices,
        kind: .autoReading,
        section: "external_capture",
        sourceApp: closed.sourceApp
      )
    }
    syncObservableState()
    updateHeartbeatLoopState()
  }

  /// 抵扣已写入 `ReviewLog.durationMs` 的复习耗时，避免同一时间段被重复计算。
  func creditSubmittedReview(durationMs: Int) {
    let flushedToDeduct = inAppAccumulator.creditReviewDurationMs(durationMs)
    if flushedToDeduct > 0 {
      deductFromActivePersistedRows(seconds: flushedToDeduct)
    }
    syncObservableState()
  }

  /// 手动立即刷新所有未落盘的自动学习时长到 SwiftData。
  func flushAll(now: Date = .now) {
    flushInAppSession(now: now)
    if let closed = readingAccumulator.flush(at: now) {
      persistSlices(
        closed.slices,
        kind: .autoReading,
        section: "external_capture",
        sourceApp: closed.sourceApp
      )
    }
    syncObservableState()
  }

  // MARK: - 主动专注计时器（可选增强）

  func startFocusTimer() {
    guard !isRunning else { return }
    flushAll(now: .now)

    focusStartedAt = .now
    focusAccumulatedSeconds = 0
    elapsedSeconds = 0
    isRunning = true
    isFocusPaused = false
    inAppAccumulator.isManualFocusRunning = true
    syncObservableState()
    startFocusTickLoop()
  }

  func pauseFocusTimer() {
    guard isRunning, !isFocusPaused else { return }
    if let start = focusStartedAt {
      focusAccumulatedSeconds += max(0, Int(Date.now.timeIntervalSince(start)))
    }
    focusStartedAt = nil
    elapsedSeconds = focusAccumulatedSeconds
    isFocusPaused = true
    focusTickTask?.cancel()
    focusTickTask = nil
    syncObservableState()
  }

  func resumeFocusTimer() {
    guard isRunning, isFocusPaused else { return }
    focusStartedAt = .now
    isFocusPaused = false
    syncObservableState()
    startFocusTickLoop()
  }

  @discardableResult
  func stopAndSaveFocusTimer() -> Int {
    guard isRunning else { return 0 }
    let now = Date.now
    let runningSegment = (!isFocusPaused && focusStartedAt != nil)
      ? max(0, Int(now.timeIntervalSince(focusStartedAt!)))
      : 0
    let recorded = max(elapsedSeconds, focusAccumulatedSeconds + runningSegment)

    focusTickTask?.cancel()
    focusTickTask = nil
    focusStartedAt = nil
    focusAccumulatedSeconds = 0
    isRunning = false
    isFocusPaused = false
    elapsedSeconds = 0
    inAppAccumulator.isManualFocusRunning = false
    syncObservableState()

    // 满 5 秒即落盘记入今日学习时长（按零点拆分）
    if recorded >= 5 {
      let sliceStart = now.addingTimeInterval(-TimeInterval(recorded))
      let slices = StudyTimeEngine.splitByCalendarDay(start: sliceStart, end: now)
      persistSlices(slices, kind: .focusTimer, section: mainWindowSection, sourceApp: "LexiContext")
      return recorded
    }
    return 0
  }

  func discardFocusTimer() {
    focusTickTask?.cancel()
    focusTickTask = nil
    focusStartedAt = nil
    focusAccumulatedSeconds = 0
    isRunning = false
    isFocusPaused = false
    elapsedSeconds = 0
    inAppAccumulator.isManualFocusRunning = false
    syncObservableState()
  }

  func startFocusTickLoop() {
    focusTickTask?.cancel()
    focusTickTask = Task { @MainActor [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1))
        guard let self, self.isRunning, !self.isFocusPaused, let start = self.focusStartedAt else { break }
        self.elapsedSeconds = self.focusAccumulatedSeconds + max(0, Int(Date.now.timeIntervalSince(start)))
      }
    }
  }

  // MARK: - 兼容旧版词汇阅读接口

  func beginAutoReading() {
    setMainWindowActiveSection(mainWindowSection ?? "词汇库")
  }

  func endAutoReadingAndFlush() {
    flushInAppSession(now: .now)
  }

  // MARK: - 手动补录学习时长

  func logManualSession(minutes: Int, on date: Date = .now) {
    let clampedMinutes = max(1, min(600, minutes))
    let duration = clampedMinutes * 60
    let calendar = Calendar.current
    let now = Date.now
    let start: Date
    let end: Date
    if calendar.isDate(date, inSameDayAs: now) {
      end = min(date, now)
      start = end.addingTimeInterval(-TimeInterval(duration))
    } else {
      start = date
      end = date.addingTimeInterval(TimeInterval(duration))
    }
    let slices = StudyTimeEngine.splitByCalendarDay(start: start, end: end, calendar: calendar)
    persistSlices(slices, kind: .manual, section: "manual", sourceApp: nil)
  }

  /// 返回按时间倒序排列的近期学习时段记录（用于明细查看与管理）。
  func recentSessions(limit: Int = 20) -> [StudySessionAnalyticsRecord] {
    Array(
      sessions
        .filter { $0.durationSeconds > 0 }
        .sorted { ($0.startedAt ?? $0.date) > ($1.startedAt ?? $1.date) }
        .prefix(max(1, limit))
    )
  }

  /// 删除单条学习时段记录（同步更新 SwiftData 与统计快照）。
  func deleteSession(id: UUID) {
    if let model = fetchStudySession(byId: id) {
      context.delete(model)
    }
    sessions.removeAll { $0.id == id }
    activePersistedRowIDs = activePersistedRowIDs.filter { $0.value != id }
    saveStoreAndBumpVersion()
  }

  // MARK: - Private Heartbeat & Observers

  var shouldRunHeartbeat: Bool {
    hasStartedBackend && (inAppAccumulator.canTrack || readingAccumulator.isActive)
  }

  /// 按需启停 1 秒心跳：仅在主窗口/弹窗活跃学习或存在外部阅读脉冲时运行，纯后台静默态完全零唤醒。
  func updateHeartbeatLoopState() {
    if shouldRunHeartbeat {
      if heartbeatTask == nil {
        startHeartbeatLoop()
      }
    } else {
      heartbeatTask?.cancel()
      heartbeatTask = nil
    }
  }

  func startHeartbeatLoop() {
    heartbeatTask?.cancel()
    heartbeatTask = Task { @MainActor [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1))
        guard let self else { break }
        self.handleHeartbeatTick(now: .now)
        if !self.shouldRunHeartbeat {
          self.heartbeatTask = nil
          break
        }
      }
    }
  }

  func handleHeartbeatTick(now: Date) {
    if mainWindowSection != nil && !isPopoverVisible {
      let activeNow = NSApp.isActive || NSApp.keyWindow != nil || NSApp.windows.contains { $0.isVisible && $0.isKeyWindow }
      if inAppAccumulator.isWindowActive != activeNow {
        inAppAccumulator.isWindowActive = activeNow
      }
    }

    let idleSeconds = currentSystemIdleSeconds()
    let isSpeaking = SpeechSynthesizerService.shared.isSpeaking

    if let checkpoint = inAppAccumulator.tick(
      now: now,
      idleSeconds: idleSeconds,
      isSpeaking: isSpeaking
    ) {
      upsertCheckpointSlices(
        checkpoint.slices,
        kind: .autoInApp,
        section: checkpoint.section
      )
    }

    if let closedReading = readingAccumulator.flushIfTimedOut(at: now) {
      persistSlices(
        closedReading.slices,
        kind: .autoReading,
        section: "external_capture",
        sourceApp: closedReading.sourceApp
      )
    }

    syncObservableState()
  }

  func registerLifecycleObservers() {
    let nc = NotificationCenter.default
    let wnc = NSWorkspace.shared.notificationCenter

    notificationTokens.append(
      nc.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          self?.refreshWindowActivityState()
        }
      }
    )

    notificationTokens.append(
      nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          if !self.isPopoverVisible {
            self.flushInAppSession(now: .now)
          }
          self.refreshWindowActivityState()
        }
      }
    )

    notificationTokens.append(
      nc.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          self?.refreshWindowActivityState()
        }
      }
    )

    notificationTokens.append(
      nc.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          if NSApp.keyWindow == nil && !self.isPopoverVisible {
            self.flushInAppSession(now: .now)
          }
          self.refreshWindowActivityState()
        }
      }
    )

    notificationTokens.append(
      nc.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          if self.isRunning {
            _ = self.stopAndSaveFocusTimer()
          }
          self.flushAll(now: .now)
        }
      }
    )

    workspaceTokens.append(
      wnc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          self.inAppAccumulator.isScreenAwake = false
          self.flushAll(now: .now)
          self.syncObservableState()
        }
      }
    )

    workspaceTokens.append(
      wnc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          self.inAppAccumulator.isScreenAwake = true
          self.refreshWindowActivityState()
        }
      }
    )

    workspaceTokens.append(
      wnc.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          self.inAppAccumulator.isScreenAwake = false
          self.flushAll(now: .now)
          self.syncObservableState()
        }
      }
    )

    workspaceTokens.append(
      wnc.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          self.inAppAccumulator.isScreenAwake = true
          self.refreshWindowActivityState()
        }
      }
    )
  }

  func startSettingUpdatesObserver() {
    settingsTasks.forEach { $0.cancel() }
    settingsTasks.removeAll()

    settingsTasks.append(
      Task { @MainActor [weak self] in
        for await _ in Defaults.updates(.autoTrackInAppStudyTime, initial: false) {
          guard let self else { break }
          if !Defaults[.autoTrackInAppStudyTime] {
            self.flushInAppSession(now: .now)
          }
          self.syncSettingsToEngine()
          self.syncObservableState()
        }
      }
    )

    settingsTasks.append(
      Task { @MainActor [weak self] in
        for await _ in Defaults.updates(.autoStudyIdleThresholdSeconds, initial: false) {
          guard let self else { break }
          self.syncSettingsToEngine()
        }
      }
    )

    settingsTasks.append(
      Task { @MainActor [weak self] in
        for await _ in Defaults.updates(.autoTrackCaptureReadingTime, initial: false) {
          guard let self else { break }
          if !Defaults[.autoTrackCaptureReadingTime] {
            if let closed = self.readingAccumulator.flush(at: .now) {
              self.persistSlices(
                closed.slices,
                kind: .autoReading,
                section: "external_capture",
                sourceApp: closed.sourceApp
              )
            }
            self.syncObservableState()
          }
        }
      }
    )
  }

  func syncSettingsToEngine() {
    inAppAccumulator.isEnabled = Defaults[.autoTrackInAppStudyTime]
    inAppAccumulator.idleThresholdSeconds = TimeInterval(max(15, Defaults[.autoStudyIdleThresholdSeconds]))
  }

  func refreshWindowActivityState() {
    let section: String? = isPopoverVisible ? (mainWindowSection ?? "popover") : mainWindowSection
    inAppAccumulator.setActiveSection(section)

    let hasActiveUI: Bool
    if isPopoverVisible {
      hasActiveUI = true
    } else if mainWindowSection != nil {
      hasActiveUI = NSApp.isActive || NSApp.keyWindow != nil
    } else {
      hasActiveUI = false
    }

    inAppAccumulator.isWindowActive = hasActiveUI
    syncObservableState()
    updateHeartbeatLoopState()
  }

  func flushInAppSession(now: Date) {
    let hadPersistedRows = !activePersistedRowIDs.isEmpty
    if let flushed = inAppAccumulator.flushAndReset(at: now, forceMinimum: !hadPersistedRows) {
      upsertCheckpointSlices(
        flushed.slices,
        kind: .autoInApp,
        section: flushed.section
      )
    }
    activePersistedRowIDs.removeAll()
    syncObservableState()
  }

  func syncObservableState() {
    let nextAutoActive = inAppAccumulator.isActivelyRecording
    if isAutoTrackingActive != nextAutoActive {
      isAutoTrackingActive = nextAutoActive
    }
    let nextPausedForIdle = inAppAccumulator.canTrack && inAppAccumulator.isPausedForIdle
    if isAutoPausedForIdle != nextPausedForIdle {
      isAutoPausedForIdle = nextPausedForIdle
    }
    let nextSilentReading = readingAccumulator.isActive
    if isSilentReadingActive != nextSilentReading {
      isSilentReadingActive = nextSilentReading
    }
    let nextSection = inAppAccumulator.activeSection
    if currentActiveSection != nextSection {
      currentActiveSection = nextSection
    }
    let nextLiveDisplay = inAppAccumulator.liveSessionSeconds
    if liveSessionDisplaySeconds != nextLiveDisplay {
      liveSessionDisplaySeconds = nextLiveDisplay
    }
    let nextUnsaved = inAppAccumulator.unpersistedSeconds + readingAccumulator.pendingSeconds
    if liveAutoUnsavedSeconds != nextUnsaved {
      liveAutoUnsavedSeconds = nextUnsaved
    }
  }

  func currentSystemIdleSeconds() -> TimeInterval {
    let anyInputType = CGEventType(rawValue: ~0) ?? .null
    let seconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInputType)
    if seconds.isNaN || seconds < 0 {
      return 0
    }
    return seconds
  }

}
