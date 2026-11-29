import AppKit
import Defaults

extension CapturePolicyMode: Defaults.Serializable {}
extension DailyWordbookPlanSnapshot: Defaults.Serializable {}
extension LearningVisualStyle: Defaults.Serializable {}

nonisolated extension Defaults.Keys {
#if DEBUG
  static let testingSuiteName = "\(Bundle.main.bundleIdentifier ?? "com.lexicontext.app").uitests"

  nonisolated(unsafe) private static let preferencesSuite: UserDefaults = AppDelegate.isTesting
    ? (UserDefaults(suiteName: testingSuiteName) ?? .standard)
    : .standard
#else
  nonisolated(unsafe) private static let preferencesSuite: UserDefaults = .standard
#endif

  // MARK: - 捕获与过滤配置（兼容复用 IgnoreSettingsPane）
  static let clipboardCheckInterval = Key<Double>("clipboardCheckInterval", default: 0.5, suite: preferencesSuite)
  static let ignoreEvents = Key<Bool>("ignoreEvents", default: false, suite: preferencesSuite)
  static let ignoreOnlyNextEvent = Key<Bool>("ignoreOnlyNextEvent", default: false, suite: preferencesSuite)
  static let ignoreAllAppsExceptListed = Key<Bool>("ignoreAllAppsExceptListed", default: false, suite: preferencesSuite)
  static let ignoredApps = Key<[String]>("ignoredApps", default: [], suite: preferencesSuite)
  static let ignoreRegexp = Key<[String]>("ignoreRegexp", default: [], suite: preferencesSuite)
  static let ignoredPasteboardTypes = Key<Set<String>>(
    "ignoredPasteboardTypes",
    default: Set([
      "Pasteboard generator type",
      "com.agilebits.onepassword",
      "com.typeit4me.clipping",
      "de.petermaurer.TransientPasteboardType",
      "net.antelle.keeweb"
    ]),
    suite: preferencesSuite
  )

  // MARK: - 英语学习系统偏好设置
  static let capturePolicyMode = Key<CapturePolicyMode>("capturePolicyMode", default: .allEnglishWords, suite: preferencesSuite)
  static let filterCodeTokens = Key<Bool>("filterCodeTokens", default: true, suite: preferencesSuite)
  static let captureWholeSentenceOnTier2 = Key<Bool>("captureWholeSentenceOnTier2", default: true, suite: preferencesSuite)
  static let autoExtractWordsFromPhrases = Key<Bool>("autoExtractWordsFromPhrases", default: false, suite: preferencesSuite)
  static let silentNotificationsEnabled = Key<Bool>("silentNotificationsEnabled", default: true, suite: preferencesSuite)
  static let captureSoundEnabled = Key<Bool>("captureSoundEnabled", default: false, suite: preferencesSuite)
  static let dailyNewWordLimit = Key<Int>("dailyNewWordLimit", default: 30, suite: preferencesSuite)
  static let dailyReviewLimit = Key<Int>("dailyReviewLimit", default: 150, suite: preferencesSuite)
  static let activeWordbookId = Key<String?>("activeWordbookId", default: nil, suite: preferencesSuite)
  static let dailyWordbookWordLimit = Key<Int>("dailyWordbookWordLimit", default: 50, suite: preferencesSuite)
  static let cachedDailyWordbookPlan = Key<DailyWordbookPlanSnapshot?>("cachedDailyWordbookPlan", default: nil, suite: preferencesSuite)
  static let uninstalledLexiconOrder = Key<[String]>("uninstalledLexiconOrder", default: [], suite: preferencesSuite)
  static let dailyStudyMinutesGoal = Key<Int>("dailyStudyMinutesGoal", default: 20, suite: preferencesSuite)
  static let autoTrackInAppStudyTime = Key<Bool>("autoTrackInAppStudyTime", default: true, suite: preferencesSuite)
  static let autoTrackCaptureReadingTime = Key<Bool>("autoTrackCaptureReadingTime", default: true, suite: preferencesSuite)
  static let autoStudyIdleThresholdSeconds = Key<Int>("autoStudyIdleThresholdSeconds", default: 90, suite: preferencesSuite)
  static let autoSpeakOnReviewCard = Key<Bool>("autoSpeakOnReviewCard", default: false, suite: preferencesSuite)
  static let showInStatusBar = Key<Bool>("showInStatusBar", default: true, suite: preferencesSuite)
  static let isMainSidebarVisible = Key<Bool>("isMainSidebarVisible", default: true, suite: preferencesSuite)
  static let learningVisualStyle = Key<LearningVisualStyle>("learningVisualStyle", default: .darkPink, suite: preferencesSuite)

  // MARK: - AI 释义增强配置（DeepSeek）
  static let deepSeekAPIKey = Key<String>("deepSeekAPIKey", default: "", suite: preferencesSuite)
  static let deepSeekBaseURL = Key<String>("deepSeekBaseURL", default: "https://api.deepseek.com", suite: preferencesSuite)
  static let deepSeekModel = Key<String>("deepSeekModel", default: "deepseek-chat", suite: preferencesSuite)
  static let autoEnrichUnmatchedWithAI = Key<Bool>("autoEnrichUnmatchedWithAI", default: false, suite: preferencesSuite)
}
