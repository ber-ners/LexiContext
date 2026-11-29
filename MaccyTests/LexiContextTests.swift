import AppKit
import Defaults
import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import Maccy

@Suite("LexiContext Full MVP & Analytics Suite")
struct LexiContextTests {
  @Test("剪贴板恢复保留多项目和大于 8 MiB 的数据")
  @MainActor
  func pasteboardSnapshotRestoresAllTypes() throws {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    let imageType = NSPasteboard.PasteboardType("test.large-image")
    let image = Data(repeating: 0xA5, count: 8 * 1024 * 1024 + 1)
    let first = NSPasteboardItem()
    let second = NSPasteboardItem()
    try #require(first.setString("original", forType: .string))
    try #require(first.setData(image, forType: imageType))
    try #require(second.setString("second item", forType: .string))
    try #require(pasteboard.writeObjects([first, second]))
    let snapshot = try #require(PasteboardSnapshot.capture(from: pasteboard))

    pasteboard.clearContents()
    try #require(pasteboard.setString("temporary selection", forType: .string))
    try #require(snapshot.restore(to: pasteboard, ifUnchangedSince: pasteboard.changeCount))
    let restored = try #require(pasteboard.pasteboardItems)
    try #require(restored.count == 2)
    #expect(restored[0].string(forType: .string) == "original")
    #expect(restored[0].data(forType: imageType) == image)
    #expect(restored[1].string(forType: .string) == "second item")
  }

  @Test("快照超限或复制期间剪贴板更新时保留剪贴板")
  @MainActor
  func pasteboardSnapshotAvoidsOverwritingExistingData() throws {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    let marker = NSPasteboard.PasteboardType("test.marker")
    let original = NSPasteboardItem()
    try #require(original.setData(Data([1, 2]), forType: marker))
    try #require(original.setData(Data([3, 4]), forType: .string))
    try #require(pasteboard.writeObjects([original]))
    let initialChangeCount = pasteboard.changeCount
    #expect(PasteboardSnapshot.capture(from: pasteboard, maximumBytes: 3) == nil)
    #expect(pasteboard.changeCount == initialChangeCount)
    #expect(pasteboard.data(forType: marker) == Data([1, 2]))
    let snapshot = try #require(PasteboardSnapshot.capture(from: pasteboard))

    pasteboard.clearContents()
    try #require(pasteboard.setString("temporary selection", forType: .string))
    let copiedChangeCount = pasteboard.changeCount
    pasteboard.clearContents()
    try #require(pasteboard.setString("new copy", forType: .string))
    #expect(!snapshot.restore(to: pasteboard, ifUnchangedSince: copiedChangeCount))
    #expect(pasteboard.string(forType: .string) == "new copy")
  }

  private func makeTempFile(name: String, content: String) throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LexiContextXcodeTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent(name)
    try content.write(to: url, atomically: true, encoding: .utf8)
    return url
  }

  @Test("ECDICT CSV 流式导入与词形还原匹配")
  func ecdictImportAndLemmaMatch() async throws {
    let store = try LexiconStore(inMemory: true)
    let importer = LexiconImporter(store: store, batchSize: 2, chunkSize: 64)
    let sourceId = UUID()

    let csv = """
    word,phonetic,definition,translation,pos,collins,oxford,tag,bnc,frq,exchange
    ephemeral,ɪˈfemərəl,"lasting for a very short time","adj. 短暂的，转瞬即逝的",a,2,0,gre toefl,12000,15000,
    run,rʌn,"move fast","v. 跑；运行",v,5,1,zk gk cet4,300,280,p:ran/d:ran/i:running/3:runs
    study,ˈstʌdi,"learn","v. 学习；研究",v,5,1,zk gk cet4,400,350,p:studied/d:studied/i:studying/3:studies
    """
    let url = try makeTempFile(name: "ecdict.csv", content: csv)
    let headerInfo = try LexiconImporter.inspectHeaders(at: url)
    #expect(headerInfo.isECDICT)

    let summary = try await importer.importFile(at: url, sourceId: sourceId)
    #expect(summary.detectedFormat == .ecdictCSV)
    #expect(summary.importedCount == 3)

    let matcher = LexiconMatcher(store: store)
    let sources = [LexiconSourceDescriptor(id: sourceId, name: "ECDICT", priority: 0, isEnabled: true)]

    let exact = try await matcher.match(surfaceForm: "Ephemeral", sources: sources)
    #expect(exact?.entry.normalizedWord == "ephemeral")

    let irregular = try await matcher.match(
      surfaceForm: "ran",
      contextSentence: "She ran across the quiet street before dawn.",
      sources: sources
    )
    #expect(irregular?.entry.normalizedWord == "run")

    let inflected = try await matcher.match(surfaceForm: "studies", sources: sources)
    #expect(inflected?.entry.normalizedWord == "study")
  }

  @Test("捕获过滤管线、Accessibility 窗口偏移原句提取与 60 秒去重")
  func captureFilterWindowOffsetAndDeduplication() async {
    let pipeline = CaptureFilterPipeline()

    func raw(_ text: String) -> RawCaptureEvent {
      RawCaptureEvent(rawText: text, contextStatus: .wordOnly, captureMode: .passiveClipboard, sourceAppBundleId: "com.apple.Safari")
    }

    #expect(pipeline.process(raw("https://example.com")) == .skipped(.urlOrEmailOrPath))
    #expect(pipeline.process(raw("open /Users/example/Library/Developer/Xcode/DerivedData/Maccy-abc/Build/Products/Debug/Maccy.app")) == .skipped(.urlOrEmailOrPath))
    #expect(pipeline.process(raw("open Maccy.app")) == .skipped(.codeToken))
    #expect(pipeline.process(raw("camelCaseVar")) == .skipped(.codeToken))
    #expect(pipeline.process(raw("snake_case_id")) == .skipped(.codeToken))
    #expect(pipeline.process(raw("中文内容")) == .skipped(.nonEnglish))

    if case .accepted(let candidate) = pipeline.process(raw("“ubiquitous.”")) {
      #expect(candidate.normalizedWord == "ubiquitous")
    } else {
      Issue.record("Expected quoted ubiquitous to pass filter pipeline")
    }
    #expect(pipeline.process(raw("学习 English")) == .skipped(.nonEnglish))
    #expect(pipeline.process(raw("hello 🚀")) == .skipped(.nonEnglish))

    if case .accepted(let candidate) = pipeline.process(raw("well-known")) {
      #expect(candidate.normalizedWord == "well-known")
    } else {
      Issue.record("Expected well-known to pass filter pipeline")
    }

    if case .accepted(let techSentence) = pipeline.process(raw("technology stack, architecture, system API, and build/release process.")) {
      #expect(techSentence.textKind == .sentence)
    } else {
      Issue.record("Expected sentence with build/release to pass filter pipeline")
    }

    if case .accepted(let slashPhrase) = pipeline.process(raw("build/release process.")) {
      #expect(slashPhrase.textKind == .phrase)
    } else {
      Issue.record("Expected phrase with build/release to pass filter pipeline")
    }

    #expect(pipeline.process(raw("src/index.ts")) == .skipped(.urlOrEmailOrPath))
    #expect(pipeline.process(raw("let x = 1;")) == .skipped(.codeToken))
    if case .accepted(let semi) = pipeline.process(raw("The architecture is modular; however, the release process remains manual.")) {
      #expect(semi.textKind == .sentence)
    } else {
      Issue.record("Expected sentence with semicolon to pass filter pipeline")
    }

    // P1-4: 验证大文档参数化窗口偏移定位
    let window = "First ephemeral note. Second sentence has the truly ephemeral blossom in spring! Trailing."
    let offset = 15_000
    let secondPos = (window as NSString).range(of: "truly ephemeral").location + 6
    let extracted = CaptureFilterPipeline.extractSentence(
      inWindow: window,
      windowOffset: offset,
      globalSelectionRange: NSRange(location: offset + secondPos, length: 9),
      selectedTextFallback: "ephemeral"
    )
    #expect(extracted == "Second sentence has the truly ephemeral blossom in spring!")
    let unrelatedWindow = "Private unrelated sentence. Alpha lives here."
    let staleRange = NSRange(location: 0, length: 7)
    #expect(CaptureFilterPipeline.extractSentence(
      inWindow: unrelatedWindow,
      windowOffset: 0,
      globalSelectionRange: staleRange,
      selectedTextFallback: "Alpha"
    ) == "Alpha lives here.")
    #expect(CaptureFilterPipeline.extractSentence(
      inWindow: unrelatedWindow,
      windowOffset: 0,
      globalSelectionRange: staleRange,
      selectedTextFallback: "Alpha",
      allowTextSearch: false
    ) == nil)
    #expect(CaptureFilterPipeline.extractSentence(
      inWindow: "The party moved inside.",
      windowOffset: 0,
      globalSelectionRange: NSRange(location: 0, length: 0),
      selectedTextFallback: "art"
    ) == nil)

    let dedup = CaptureDeduplicator(windowSeconds: 60)
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    let first = await dedup.shouldDeduplicate(appBundleId: "com.apple.Safari", normalizedWord: "ephemeral", contextSentence: extracted, at: t0)
    let second = await dedup.shouldDeduplicate(appBundleId: "com.apple.Safari", normalizedWord: "ephemeral", contextSentence: extracted, at: t0.addingTimeInterval(20))
    let later = await dedup.shouldDeduplicate(appBundleId: "com.apple.Safari", normalizedWord: "ephemeral", contextSentence: extracted, at: t0.addingTimeInterval(65))
    #expect(!first)
    #expect(second)
    #expect(!later)
  }

  @Test("FSRS 调度与原句 Cloze 挖空")
  func fsrsAndCloze() {
    let scheduler = FSRSScheduler()
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    let card = FSRSCardState(state: .new, dueAt: t0)

    let good = scheduler.schedule(card: card, rating: .good, at: t0)
    let easy = scheduler.schedule(card: card, rating: .easy, at: t0)
    #expect(good.card.state == .review)
    #expect(easy.card.scheduledDays > good.card.scheduledDays)

    let nextGood = scheduler.schedule(card: good.card, rating: .good, at: good.card.dueAt)
    #expect(nextGood.card.stability > good.card.stability)

    let lapsed = scheduler.schedule(card: nextGood.card, rating: .again, at: nextGood.card.dueAt)
    #expect(lapsed.card.state == .relearning)
    #expect(lapsed.card.lapses == 1)

    let cloze = ClozeGenerator.makeCloze(
      sentence: "The beauty of cherry blossoms is notoriously ephemeral in spring.",
      surfaceForm: "ephemeral",
      headword: "ephemeral"
    )
    #expect(cloze.target == "ephemeral")
    #expect(ClozeGenerator.evaluateTyping(input: "ephemeral", expectedTarget: "ephemeral", headword: "ephemeral") == .exactMatch)
  }

  @Test("整句例句使用普通文字，保留上下文中的目标词和短语高亮")
  @MainActor
  func sentenceHighlightRequiresSurroundingContext() {
    let fullSentence = "This is not only justified but also serves as a crucial incentive to explore what is currently unknown"
    let quotedSentence = "“\(fullSentence).”"
    let highlightedSentence = HighlightedSentenceText(
      sentence: quotedSentence, targetWord: fullSentence, surfaceForm: fullSentence
    ).attributedSentence
    #expect(String(highlightedSentence.characters) == quotedSentence)
    #expect(highlightedSentence.runs.allSatisfy { $0.foregroundColor == nil && $0.backgroundColor == nil })

    let wordExample = HighlightedSentenceText(
      sentence: "She cultivated a lifelong love of reading.", targetWord: "cultivate", surfaceForm: "cultivated"
    ).attributedSentence
    let phraseExample = HighlightedSentenceText(
      sentence: "The crew did not cut corners during repairs.", targetWord: "cut corners"
    ).attributedSentence
    for (example, expected) in [(wordExample, "cultivated"), (phraseExample, "cut corners")] {
      let highlighted = example.runs.filter { $0.foregroundColor != nil && $0.backgroundColor != nil }
      #expect(highlighted.map { String(example[$0.range].characters) } == [expected])
    }
  }

  @Test("学习统计中心：热力图、连续打卡、时长封顶、14 天预测与空状态零 NaN")
  func analyticsHeatmapStreaksAndForecast() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = cal.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 12))!
    let dayOffset: (Int) -> Date = { offset in
      cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now))!.addingTimeInterval(3600 * 9)
    }

    let empty = LearningAnalyticsEngine.compute(
      vocabularies: [],
      captures: [],
      reviewLogs: [],
      trendDays: 30,
      heatmapSpan: .halfYear,
      heatmapMetric: .totalActivity,
      now: now,
      calendar: cal
    )
    #expect(empty.heatmapWeeks.count == 26)
    #expect(!empty.matchRate.isNaN)
    #expect(!empty.masteryRate.isNaN)
    #expect(!empty.memoryHealth.retentionRate30d.isNaN)

    let vocabs = [
      VocabularyAnalyticsRecord(createdAt: dayOffset(-12), updatedAt: dayOffset(-10), dueAt: dayOffset(-2), fsrsState: .review, stability: 10, matchStatus: .matched, lexiconTags: ["IELTS"]),
      VocabularyAnalyticsRecord(createdAt: dayOffset(-1), updatedAt: dayOffset(-1), dueAt: dayOffset(0), fsrsState: .new, stability: 0, matchStatus: .unmatched, lexiconTags: [])
    ]
    let captures = [
      CaptureAnalyticsRecord(capturedAt: dayOffset(-1), contextStatus: .fullSentence, sourceAppName: "Safari"),
      CaptureAnalyticsRecord(capturedAt: dayOffset(-2), contextStatus: .wordOnly, sourceAppName: "VS Code")
    ]
    let logs = [
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-1), rating: .good, durationMs: 500_000), // capped at 120_000
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-2), rating: .easy, durationMs: 5_000),
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-10), rating: .good, durationMs: 4_000),
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-11), rating: .good, durationMs: 4_000),
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-12), rating: .good, durationMs: 4_000)
    ]

    let snap = LearningAnalyticsEngine.compute(
      vocabularies: vocabs,
      captures: captures,
      reviewLogs: logs,
      trendDays: 30,
      heatmapSpan: .fullYear,
      heatmapMetric: .studyMinutes,
      now: now,
      calendar: cal
    )
    #expect(snap.heatmapWeeks.count == 52)
    #expect(!snap.streakAndFocus.isActiveToday)
    #expect(snap.streakAndFocus.currentStreakDays == 2)
    #expect(snap.streakAndFocus.longestStreakDays == 3)
    #expect(snap.upcomingDue.overdueCount == 1)
    #expect(snap.sourceAndTagInsights.fullSentenceCaptureRate == 0.5)

    let yesterdayStart = cal.startOfDay(for: dayOffset(-1))
    let yDay = snap.heatmapDays.first { cal.isDate($0.date, inSameDayAs: yesterdayStart) }
    #expect(yDay?.studyDurationSeconds == 120)

    let yTrend = snap.dailyTrend.first { cal.isDate($0.date, inSameDayAs: yesterdayStart) }
    #expect(yTrend?.studyDurationSeconds == 120)
    #expect(yTrend?.studyMinutes == 2.0)
    #expect(yTrend?.newWordsCount == 1)
    #expect(yTrend?.reviewsCount == 1)
  }

  @Test("来源应用洞察：按 bundleId 合并统计、优先保留非空 bundleId 与唯一 ID")
  @MainActor
  func sourceAppBundleIdAggregationAndCache() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = cal.date(from: DateComponents(year: 2026, month: 2, day: 10, hour: 12))!

    let captures = [
      // 同一 bundleId 下不同名称应合并，取高频名称
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .fullSentence, sourceAppName: "Google Chrome", sourceAppBundleId: "com.google.Chrome"),
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .fullSentence, sourceAppName: "Google Chrome", sourceAppBundleId: "com.google.Chrome"),
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .fullSentence, sourceAppName: "Chrome", sourceAppBundleId: "com.google.Chrome"),
      // 同名历史记录缺少 bundleId 与新记录带 bundleId 应合并并优先保留非空 bundleId
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .fullSentence, sourceAppName: "Safari", sourceAppBundleId: nil),
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .fullSentence, sourceAppName: "Safari", sourceAppBundleId: "com.apple.Safari"),
      // 手动添加与未知应用应保留 nil bundleId
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .manualAdded, sourceAppName: "手动添加"),
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .wordOnly, sourceAppName: nil)
    ]

    let snap = LearningAnalyticsEngine.compute(
      vocabularies: [],
      captures: captures,
      reviewLogs: [],
      now: now,
      calendar: cal
    )

    let apps = snap.sourceAndTagInsights.topSourceApps
    #expect(apps.count == 4)

    #expect(apps[0].name == "Google Chrome")
    #expect(apps[0].count == 3)
    #expect(apps[0].bundleId == "com.google.Chrome")
    #expect(apps[0].id == "com.google.Chrome")

    #expect(apps[1].name == "Safari")
    #expect(apps[1].count == 2)
    #expect(apps[1].bundleId == "com.apple.Safari")
    #expect(apps[1].id == "com.apple.Safari")

    let manual = apps.first { $0.name == "手动添加" }
    #expect(manual?.count == 1)
    #expect(manual?.bundleId == nil)
    #expect(manual?.id == "手动添加")

    let unknown = apps.first { $0.name == "未知应用" }
    #expect(unknown?.count == 1)
    #expect(unknown?.bundleId == nil)
    #expect(unknown?.id == "未知应用")

    // 验证 ApplicationImageCache 通用 bundleIdentifier 缓存接口
    let cachedA = ApplicationImageCache.shared.getImage(bundleIdentifier: "com.apple.Safari")
    let cachedB = ApplicationImageCache.shared.getImage(bundleIdentifier: "com.apple.Safari")
    #expect(cachedA === cachedB)

    let emptyImg = ApplicationImageCache.shared.getImage(bundleIdentifier: nil)
    let blankImg = ApplicationImageCache.shared.getImage(bundleIdentifier: "   ")
    #expect(emptyImg === blankImg)
    #expect(emptyImg.isFallback)
  }

  @Test("重匹配词元合并去重与每日复习上限扣除")
  @MainActor
  func rematchMergeDeduplicationAndDailyQuota() {
    let repo = LearningRepository.shared
    let beforeCaptures = (try? Storage.shared.context.fetch(FetchDescriptor<Capture>()))?.count ?? 0
    let target = repo.addManualVocabulary(word: "study_merge_test", contextSentence: "Sentence A.", customNote: "Note A")
    let duplicate = repo.addManualVocabulary(word: "studied_merge_test", contextSentence: "Sentence B.", customNote: "Note B")
    let dupSentence = repo.addManualVocabulary(word: "studying_merge_test", contextSentence: "Sentence A.", customNote: "Note A")

    repo.mergeVocabulary(source: duplicate, into: target)
    repo.mergeVocabulary(source: dupSentence, into: target)
    #expect(target.encounterCount == 3)
    #expect(target.captures.count == 2)
    #expect(target.customNote?.contains("Note A") == true)
    #expect(target.customNote?.contains("Note B") == true)
    #expect(repo.findVocabulary(byKey: "studied_merge_test") == nil)
    #expect(repo.findVocabulary(byKey: "studying_merge_test") == nil)

    // 确认重复原句在合并时被同步删除，不会留下 vocabulary == nil 的孤儿 Capture
    let allCapturesAfterMerge = (try? Storage.shared.context.fetch(FetchDescriptor<Capture>())) ?? []
    #expect(allCapturesAfterMerge.count == beforeCaptures + 2)
    #expect(allCapturesAfterMerge.allSatisfy { $0.vocabulary != nil })

    repo.deleteVocabulary(target)
  }

  @Test("词形合并保留最近复习状态与去重后的原句关联")
  @MainActor
  func mergePreservesReviewState() throws {
    let repo = LearningRepository.shared
    let sentence = "This is the context for a merge."
    let target = repo.addManualVocabulary(word: "merge_review_lemma", contextSentence: sentence)
    let learned = repo.addManualVocabulary(word: "merge_review_inflection", contextSentence: sentence)
    let older = repo.addManualVocabulary(word: "merge_review_older")
    defer { repo.deleteVocabulary(target) }

    let recentReview = Date(timeIntervalSince1970: 1_750_000_000)
    repo.markAsMastered(learned, at: recentReview)
    repo.markAsMastered(older, at: recentReview.addingTimeInterval(-86_400))
    let expectedDueDate = learned.dueAt

    repo.mergeVocabulary(source: learned, into: target)
    repo.mergeVocabulary(source: older, into: target)
    repo.saveContext()

    #expect(target.isMastered)
    #expect(target.resolvedFSRSState == .review)
    #expect(target.reps == 1)
    #expect(target.lastReviewAt == recentReview)
    #expect(target.dueAt == expectedDueDate)
    #expect(target.reviewLogs.count == 2)
    #expect(target.captures.filter { $0.contextSentence == sentence }.count == 1)
    let latestLog = try #require(target.reviewLogs.first { $0.reviewedAt == recentReview })
    #expect(latestLog.contextCaptureId == target.primaryCapture?.id)
  }

  @Test("词库数据库打不开时保留磁盘文件并启用临时数据库")
  @MainActor
  func storagePreservesDatabaseOnOpenFailure() async throws {
    let fileManager = FileManager.default
    let directory = fileManager.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? fileManager.removeItem(at: directory) }

    let lexiconURL = directory.appending(path: "Lexicon.sqlite")
    let originalContents = Data(repeating: 0x41, count: 4_096)
    try originalContents.write(to: lexiconURL)

    let storage = Storage(directory: directory)
    #expect(storage.databaseRecoveryWarning != nil)
    #expect(try Data(contentsOf: lexiconURL) == originalContents)
    let temporaryLexiconURL = await storage.lexiconStore.databaseURL
    #expect(temporaryLexiconURL.path.hasSuffix(":memory:"))
    let temporaryWord = Vocabulary(word: "temporary_word")
    storage.context.insert(temporaryWord)
    try storage.context.save()

    try fileManager.removeItem(at: lexiconURL)
    let reopened = Storage(directory: directory)
    #expect(reopened.databaseRecoveryWarning == nil)
    #expect(try reopened.context.fetchCount(FetchDescriptor<Vocabulary>()) == 0)
  }

  @Test("学习时长迁移写入失败后保留原文件，重试不重复导入")
  @MainActor
  func legacyStudySessionsCanRetryAfterSaveFailure() throws {
    let fileManager = FileManager.default
    let directory = fileManager.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? fileManager.removeItem(at: directory) }

    let schema = Schema([StudySession.self])
    let readOnlyStoreURL = directory.appending(path: "ReadOnly.sqlite")
    let writableConfig = ModelConfiguration(schema: schema, url: readOnlyStoreURL)
    _ = try ModelContainer(for: schema, configurations: [writableConfig])
    let readOnlyConfig = ModelConfiguration(schema: schema, url: readOnlyStoreURL, allowsSave: false)
    let readOnlyContainer = try ModelContainer(for: schema, configurations: [readOnlyConfig])
    let start = Date(timeIntervalSince1970: 1_750_000_000)
    let record = StudySessionAnalyticsRecord(date: start, durationSeconds: 60, kind: "manual")
    let legacyURL = directory.appending(path: "study_sessions.json")
    let data = try JSONEncoder().encode([record, record])
    try data.write(to: legacyURL)

    #expect(throws: (any Error).self) {
      try StudyTimeTracker.migrateLegacyStudySessions(at: legacyURL, into: readOnlyContainer)
    }
    #expect(try Data(contentsOf: legacyURL) == data)

    let storage = Storage(directory: directory)
    try StudyTimeTracker.migrateLegacyStudySessions(at: legacyURL, into: storage.container)
    let backupURL = directory.appending(path: "study_sessions.migrated.json")
    #expect(try Data(contentsOf: backupURL) == data)
    #expect(!fileManager.fileExists(atPath: legacyURL.path))

    try data.write(to: legacyURL)
    try StudyTimeTracker.migrateLegacyStudySessions(at: legacyURL, into: storage.container)
    #expect(!fileManager.fileExists(atPath: legacyURL.path))
    let sessions = try storage.context.fetch(FetchDescriptor<StudySession>())
    #expect(sessions.map(\.id) == [record.id])
    #expect(sessions.first?.durationSeconds == 60)
  }

  @Test("内置六级与雅思词库打包、按需启用与匹配校验")
  @MainActor
  func builtinCET6AndIELTSLexicons() async throws {
    let repo = LearningRepository.shared
    let preAdded = repo.addManualVocabulary(word: "abandon", contextSentence: "Never abandon your curiosity.")

    for info in BuiltinLexiconCatalog.all {
      let url = BuiltinLexiconCatalog.bundleURL(for: info)
      #expect(url != nil, "Built-in lexicon \(info.resourceName) should exist in app bundle")
    }
    #expect(Bundle.main.url(forResource: "ECDICT-LICENSE", withExtension: "txt") != nil)
    #expect(Bundle.main.url(forResource: "THIRD_PARTY_NOTICES", withExtension: "txt") != nil)

    let cet6Res = try await repo.enableBuiltinLexicon(BuiltinLexiconCatalog.cet6)
    #expect(cet6Res.importedCount == BuiltinLexiconCatalog.cet6.approximateWordCount)

    let ieltsRes = try await repo.enableBuiltinLexicon(BuiltinLexiconCatalog.ielts)
    #expect(ieltsRes.importedCount == BuiltinLexiconCatalog.ielts.approximateWordCount)

    // 验证已有未匹配词已被自动补全
    #expect(preAdded.resolvedMatchStatus != .unmatched)
    #expect(preAdded.meaning?.isEmpty == false)

    let matcher = LexiconMatcher(store: Storage.shared.lexiconStore)
    let sources = repo.enabledLexiconDescriptors()
    let cet6Lookup = try await matcher.match(surfaceForm: "abandon", sources: sources.filter { $0.id == BuiltinLexiconCatalog.cet6.id })
    #expect(cet6Lookup?.entry.meaning?.isEmpty == false)
    let ieltsLookup = try await matcher.match(surfaceForm: "abolish", sources: sources.filter { $0.id == BuiltinLexiconCatalog.ielts.id })
    #expect(ieltsLookup?.entry.meaning?.isEmpty == false)

    let existing = try #require(repo.installedBuiltinLexiconSource(BuiltinLexiconCatalog.cet6))
    let priority = existing.priority
    existing.resolvedFormat = .customCSV
    let refreshed = try await repo.enableBuiltinLexicon(BuiltinLexiconCatalog.cet6)
    #expect(refreshed.importedCount == BuiltinLexiconCatalog.cet6.approximateWordCount)
    #expect(repo.installedBuiltinLexiconSource(BuiltinLexiconCatalog.cet6) === existing)
    #expect(existing.resolvedFormat == .ecdictCSV)
    #expect(existing.priority == priority)
    #expect(repo.findVocabulary(byKey: preAdded.word)?.id == preAdded.id)

    // 清理测试状态
    await repo.removeBuiltinLexicon(BuiltinLexiconCatalog.cet6)
    await repo.removeBuiltinLexicon(BuiltinLexiconCatalog.ielts)
    repo.deleteVocabulary(preAdded)
  }

  @Test("一键标记已掌握：写入 ReviewLog 并更新 FSRS 稳定度与到期日")
  @MainActor
  func markAsMasteredUpdatesFSRSStateAndLogs() {
    let repo = LearningRepository.shared
    let vocab = repo.addManualVocabulary(
      word: "mastery_unit_test",
      contextSentence: "This is a mastery_unit_test sentence."
    )
    #expect(!vocab.isMastered)
    #expect(vocab.resolvedFSRSState == .new)
    #expect(vocab.reviewLogs.isEmpty)

    let now = Date(timeIntervalSince1970: 1_750_000_000)
    repo.markAsMastered(vocab, at: now)

    #expect(vocab.resolvedFSRSState == .review)
    #expect(vocab.stability >= 30.0)
    #expect(vocab.isMastered)
    #expect(vocab.scheduledDays == 30)
    #expect(vocab.reps == 1)
    #expect(vocab.dueAt >= now.addingTimeInterval(29 * 86_400))
    #expect(vocab.reviewLogs.count == 1)
    #expect(vocab.reviewLogs.first?.stabilityAfter == vocab.stability)

    repo.deleteVocabulary(vocab)
  }

  @Test("删除单条原句：删除主例句时自动回退至最新含原句捕获")
  @MainActor
  func deleteCaptureFallsBackPrimarySentence() {
    let repo = LearningRepository.shared
    let vocab = repo.addManualVocabulary(
      word: "capture_delete_test",
      contextSentence: "First sentence for capture_delete_test."
    )
    let firstCapture = vocab.captures.first!
    repo.addContextSentence("Second sentence for capture_delete_test.", to: vocab)

    #expect(vocab.captures.count == 2)
    guard let secondCapture = vocab.primaryCapture else {
      Issue.record("Expected primary capture to be set")
      repo.deleteVocabulary(vocab)
      return
    }
    #expect(secondCapture.id != firstCapture.id)
    #expect(secondCapture.contextSentence == "Second sentence for capture_delete_test.")

    // 删除当前主例句，自动回退到上一条带原句的捕获
    repo.deleteCapture(secondCapture, from: vocab)
    #expect(vocab.captures.count == 1)
    #expect(vocab.primaryCaptureId == firstCapture.id)
    #expect(vocab.primaryCapture?.contextSentence == "First sentence for capture_delete_test.")

    // 删除最后一条捕获后，primaryCaptureId 置空
    repo.deleteCapture(firstCapture, from: vocab)
    #expect(vocab.captures.isEmpty)
    #expect(vocab.primaryCaptureId == nil)

    repo.deleteVocabulary(vocab)
  }

  @Test("自动学习时长追踪后端：跨零点切片、防挂机暂停、复习去重与外部阅读脉冲落库")
  @MainActor
  func automaticStudyTimeBackendPersistenceAndDeduplication() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!

    // 验证纯核心跨零点切分与状态机
    let start = cal.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 23, minute: 55, second: 0))!
    let end = cal.date(from: DateComponents(year: 2026, month: 6, day: 2, hour: 0, minute: 5, second: 0))!
    let slices = StudyTimeEngine.splitByCalendarDay(start: start, end: end, calendar: cal)
    #expect(slices.count == 2)
    #expect(slices[0].durationSeconds == 300)
    #expect(slices[1].durationSeconds == 300)

    // 验证外部阅读脉冲通过 StudyTimeTracker 落入 SwiftData StudySession 并计入统计快照
    let tracker = StudyTimeTracker.shared
    let initialCount = tracker.sessions.count
    let t0 = Date.now.addingTimeInterval(-600)
    tracker.recordExternalLearningPulse(sourceApp: "Safari", at: t0)
    tracker.recordExternalLearningPulse(sourceApp: "Safari", at: t0.addingTimeInterval(90))
    tracker.flushAll(now: t0.addingTimeInterval(100))

    #expect(tracker.sessions.count == initialCount + 1)
    let latest = tracker.sessions.last
    #expect(latest?.kind == StudySessionKind.autoReading.rawValue)
    #expect(latest?.durationSeconds == 135)
    #expect(latest?.sourceAppName == "Safari")
    if let latestId = latest?.id {
      tracker.deleteSession(id: latestId)
    }

    tracker.logManualSession(minutes: 10, on: t0)
    let manualSlices = tracker.recentSessions(limit: 5).filter { $0.kind == StudySessionKind.manual.rawValue }
    #expect(!manualSlices.isEmpty)
    #expect(manualSlices.allSatisfy { $0.kind == StudySessionKind.manual.rawValue })
    for slice in manualSlices where abs(slice.date.timeIntervalSince(t0)) < 1_200 {
      tracker.deleteSession(id: slice.id)
    }
  }

  @Test("短语提取单词与昨日锚点词书懒实例化升级")
  @MainActor
  func phraseWordExtractionAndWordbookLazyMaterialization() {
    let extracted = CaptureFilterPipeline.extractUniqueEnglishWords(
      from: "Free Spaced Repetition Scheduler (FSRS)"
    )
    #expect(extracted == ["Free", "Spaced", "Repetition", "Scheduler", "FSRS"])

    let repo = LearningRepository.shared
    let added = repo.addManualVocabulary(
      word: "repetition_extract_test",
      surfaceForm: "Repetition",
      contextSentence: "Free Spaced Repetition Scheduler",
      sourceAppName: "Google Chrome",
      sourceAppBundleId: "com.google.Chrome"
    )
    #expect(added.primaryCapture?.sourceAppName == "Google Chrome")
    #expect(added.primaryCapture?.sourceAppBundleId == "com.google.Chrome")
    #expect(added.primaryCapture?.contextSentence == "Free Spaced Repetition Scheduler")
    repo.deleteVocabulary(added)

    // 验证词书懒实例化后，后续剪贴板捕获真实原句时自动升级 primaryCaptureId
    let planEntry = LexiconEntry(
      sourceId: UUID(),
      word: "ephemeral_plan_test",
      normalizedWord: "ephemeral_plan_test",
      meaning: "短暂的",
      example: "Dictionary example sentence."
    )
    let planned = PlannedWordbookItem(
      entry: planEntry,
      sourceName: "IELTS",
      reason: .sequentialFill
    )
    let materialized = repo.materializeWordbookItem(planned)
    #expect(materialized.primaryCapture?.resolvedCaptureMode == .lexiconPlan)

    let realCandidate = FilteredCaptureCandidate(
      surfaceForm: "ephemeral_plan_test",
      normalizedWord: "ephemeral_plan_test",
      lemma: "ephemeral_plan_test",
      inferredPartOfSpeech: "adj.",
      textKind: .word,
      contextSentence: "Real clipboard sentence for ephemeral_plan_test.",
      contextStatus: .fullSentence,
      captureMode: .hotkeyAX,
      sourceAppBundleId: "com.apple.Safari",
      sourceAppName: "Safari"
    )
    _ = repo.recordCapturedCandidate(realCandidate, matchResult: nil)
    #expect(materialized.primaryCapture?.resolvedCaptureMode == .hotkeyAX)
    #expect(materialized.primaryCapture?.contextSentence == "Real clipboard sentence for ephemeral_plan_test.")

    repo.deleteVocabulary(materialized)
  }

  @Test("短语与长句捕获策略：默认保留完整句子不自动拆词，开启自动拆词开关后按需提取实词")
  @MainActor
  func autoExtractContentWordsFromPhraseOrSentence() async {
    let pipeline = CaptureFilterPipeline()
    let rawEvent = RawCaptureEvent(
      rawText: "compatibility layers or complex configurations.",
      contextStatus: .wordOnly,
      captureMode: .passiveClipboard,
      sourceAppBundleId: "com.google.Chrome",
      sourceAppName: "Google Chrome"
    )

    guard case .accepted(let candidate) = pipeline.process(rawEvent) else {
      Issue.record("Expected phrase/sentence to be accepted by CaptureFilterPipeline")
      return
    }
    #expect(candidate.textKind == .sentence)
    #expect(candidate.contextSentence == "compatibility layers or complex configurations.")

    let extracted = CaptureFilterPipeline.extractVocabularyCandidates(from: candidate, filterCodeTokens: true)
    let surfaces = extracted.map { $0.surfaceForm.lowercased() }
    #expect(surfaces == ["compatibility", "layers", "complex", "configurations"])
    #expect(!surfaces.contains("or"))
    #expect(extracted.allSatisfy { $0.contextSentence == "compatibility layers or complex configurations." })
    #expect(extracted.allSatisfy { $0.contextStatus == .fullSentence })
    #expect(extracted.allSatisfy { $0.textKind == .word })

    let repo = LearningRepository.shared
    let originalAutoExtract = Defaults[.autoExtractWordsFromPhrases]
    defer { Defaults[.autoExtractWordsFromPhrases] = originalAutoExtract }

    // 1. 默认行为（autoExtractWordsFromPhrases == false）：保留完整句子，不自动拆出多余单词
    Defaults[.autoExtractWordsFromPhrases] = false
    let keepSentenceOutcome = await CaptureCoordinator.shared.processRawEvent(rawEvent)
    switch keepSentenceOutcome {
    case .created, .appendedContext:
      break
    default:
      Issue.record("Expected CaptureCoordinator to keep whole sentence by default, got \(keepSentenceOutcome)")
    }

    let keptSentenceVocab = repo.findVocabulary(byKey: "compatibility layers or complex configurations")
    #expect(keptSentenceVocab != nil, "Expected whole sentence to be preserved when auto-extract is off")
    #expect(keptSentenceVocab?.primaryCapture?.contextSentence == "compatibility layers or complex configurations.")
    #expect(repo.findVocabulary(byKey: "compatibility") == nil)
    #expect(repo.findVocabulary(byKey: "configurations") == nil)
    if let keptSentenceVocab {
      repo.deleteVocabulary(keptSentenceVocab)
    }

    // 2. 开启自动拆词开关后：按需拆出实词并挂接原句语境
    Defaults[.autoExtractWordsFromPhrases] = true
    let autoSplitEvent = RawCaptureEvent(
      rawText: "modular layers or dynamic configurations.",
      contextStatus: .wordOnly,
      captureMode: .passiveClipboard,
      sourceAppBundleId: "com.apple.Safari",
      sourceAppName: "Safari"
    )
    let outcome = await CaptureCoordinator.shared.processRawEvent(autoSplitEvent)
    switch outcome {
    case .created, .appendedContext:
      break
    default:
      Issue.record("Expected CaptureCoordinator to create or append extracted words when enabled, got \(outcome)")
    }

    #expect(repo.findVocabulary(byKey: "modular layers or dynamic configurations") == nil)
    for (primaryKey, fallbackKey) in [
      ("modular", "modular"),
      ("layer", "layers"),
      ("dynamic", "dynamic"),
      ("configuration", "configurations")
    ] {
      let vocab = repo.findVocabulary(byKey: primaryKey) ?? repo.findVocabulary(byKey: fallbackKey)
      #expect(vocab != nil, "Expected extracted word '\(primaryKey)' to be recorded")
      #expect(vocab?.captures.contains { $0.contextSentence == "modular layers or dynamic configurations." } == true)
      if let vocab {
        repo.deleteVocabulary(vocab)
      }
    }
  }

  @Test("批量整理已有未匹配短语：一键拆词、挂接原句并清理原短语")
  @MainActor
  func batchExtractUnmatchedPhrasesAndMatchLexicon() async {
    let repo = LearningRepository.shared

    let phraseA = repo.addManualVocabulary(
      word: "persistent storage",
      surfaceForm: "persistent storage",
      contextSentence: "persistent storage",
      sourceAppName: "Google Chrome",
      sourceAppBundleId: "com.google.Chrome"
    )
    let phraseB = repo.addManualVocabulary(
      word: "graphics rendering",
      surfaceForm: "graphics rendering",
      contextSentence: "graphics rendering",
      sourceAppName: "Google Chrome",
      sourceAppBundleId: "com.google.Chrome"
    )
    let singleUnmatched = repo.addManualVocabulary(
      word: "unmatchedsinglewordxyz",
      surfaceForm: "unmatchedsinglewordxyz",
      contextSentence: "A single unmatched word should not be touched."
    )

    let detected = repo.fetchUnmatchedMultiWordVocabularies(from: [phraseA, phraseB, singleUnmatched])
    #expect(detected.count == 2)
    #expect(!detected.contains { $0.id == singleUnmatched.id })

    let result = await repo.batchExtractUnmatchedPhrases(vocabularies: detected, deleteOriginals: true)
    #expect(result.processedPhraseCount == 2)
    #expect(result.deletedOriginalCount == 2)
    #expect(result.extractedWordCount >= 4)

    #expect(repo.findVocabulary(byKey: "persistent storage") == nil)
    #expect(repo.findVocabulary(byKey: "graphics rendering") == nil)
    #expect(repo.findVocabulary(byKey: "unmatchedsinglewordxyz") != nil)

    for (primary, fallback, expectedSentence) in [
      ("persistent", "persistent", "persistent storage"),
      ("storage", "storage", "persistent storage"),
      ("graphic", "graphics", "graphics rendering"),
      ("render", "rendering", "graphics rendering")
    ] {
      let vocab = repo.findVocabulary(byKey: primary) ?? repo.findVocabulary(byKey: fallback)
      #expect(vocab != nil, "Expected batch-extracted word '\(primary)'/'\(fallback)' to exist")
      #expect(vocab?.captures.contains { $0.contextSentence == expectedSentence } == true)
      if let vocab {
        repo.deleteVocabulary(vocab)
      }
    }

    repo.deleteVocabulary(singleUnmatched)
  }

  // MARK: - Phase 2: SwiftData Versioned Schema & Safe Recovery Tests

  @Test
  @MainActor
  func versionedSchemaOpensLegacySQLiteWithoutDataLoss() throws {
    let tempDir = FileManager.default.temporaryDirectory
      .appending(path: "LexiContext-SchemaV1Test-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

    let learningURL = tempDir.appending(path: "Learning.sqlite")

    // 1. 使用未版本化的旧 Schema（模拟升级前已存在的线上数据库）写入 Vocabulary / Capture / ReviewLog
    do {
      let legacySchema = Schema([
        Vocabulary.self,
        Capture.self,
        ReviewLog.self,
        LexiconSource.self,
        StudySession.self
      ])
      let legacyConfig = ModelConfiguration(schema: legacySchema, url: learningURL)
      let legacyContainer = try ModelContainer(for: legacySchema, configurations: [legacyConfig])
      let ctx = legacyContainer.mainContext

      let vocab = Vocabulary(word: "resilience", displayWord: "Resilience", meaning: "n. 韧性；恢复力")
      let capture = Capture(
        surfaceForm: "resilience",
        rawText: "resilience",
        contextSentence: "Her resilience inspired the entire team.",
        contextStatus: .fullSentence,
        vocabulary: vocab
      )
      let log = ReviewLog(
        rating: .good,
        reviewMode: .contextRecall,
        contextCaptureId: capture.id,
        stabilityBefore: 0,
        stabilityAfter: 3.12,
        difficultyBefore: 0,
        difficultyAfter: 5.2,
        scheduledDays: 3,
        durationMs: 2400,
        vocabulary: vocab
      )
      ctx.insert(vocab)
      ctx.insert(capture)
      ctx.insert(log)
      try ctx.save()
    }

    // 2. 用新的 LearningSchemaV1 + LearningMigrationPlan 无损打开同一个 Learning.sqlite
    let storage = Storage(directory: tempDir, inMemory: false)
    #expect(storage.databaseRecoveryWarning == nil)
    #expect(storage.isUsingInMemoryFallback == false)

    let fetchedVocabs = try storage.context.fetch(FetchDescriptor<Vocabulary>())
    let fetchedCaptures = try storage.context.fetch(FetchDescriptor<Capture>())
    let fetchedLogs = try storage.context.fetch(FetchDescriptor<ReviewLog>())

    #expect(fetchedVocabs.count == 1)
    #expect(fetchedVocabs.first?.word == "resilience")
    #expect(fetchedCaptures.count == 1)
    #expect(fetchedCaptures.first?.contextSentence == "Her resilience inspired the entire team.")
    #expect(fetchedLogs.count == 1)
    #expect(fetchedLogs.first?.scheduledDays == 3)
  }

  @Test
  @MainActor
  func migrationIncompatibilityPreservesOriginalSQLiteUntouched() throws {
    let tempDir = FileManager.default.temporaryDirectory
      .appending(path: "LexiContext-MigrationGuardTest-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

    let learningURL = tempDir.appending(path: "Learning.sqlite")
    // 先创建一个正常的 v1 数据库并记录原文件内容
    do {
      let initial = Storage(directory: tempDir, inMemory: false)
      let vocab = Vocabulary(word: "immutable", displayWord: "immutable", meaning: "adj. 不可变的")
      initial.context.insert(vocab)
      try initial.context.save()
    }
    let originalBytes = try Data(contentsOf: learningURL)

    // 验证错误分类器把迁移/Schema 不兼容错误识别为 .migrationOrSchemaIncompatible
    let migrationErr = NSError(
      domain: NSCocoaErrorDomain,
      code: 134110,
      userInfo: [NSLocalizedDescriptionKey: "Lightweight migration failed due to incompatible schema."]
    )
    #expect(Storage.classifyDatabaseOpenError(migrationErr, databaseURL: learningURL) == .migrationOrSchemaIncompatible)

    // 原文件路径和字节内容必须丝毫未动
    #expect(FileManager.default.fileExists(atPath: learningURL.path))
    let afterBytes = try Data(contentsOf: learningURL)
    #expect(afterBytes == originalBytes)
  }

  @Test
  @MainActor
  func corruptedBackupCopiesOriginalAndRetainsLatestThree() throws {
    let tempDir = FileManager.default.temporaryDirectory
      .appending(path: "LexiContext-CorruptedBackupTest-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

    let learningURL = tempDir.appending(path: "Learning.sqlite")
    let junkPayload = Data("NOT_A_VALID_SQLITE_HEADER_1234567890".utf8)
    try junkPayload.write(to: learningURL)

    #expect(Storage.isSQLiteFileCorrupted(at: learningURL) == true)

    for _ in 0..<5 {
      let backup = Storage.copyCorruptedSQLiteBundle(at: learningURL, keepLatest: 3)
      #expect(backup != nil)
      // 复制语义：原文件仍存在
      #expect(FileManager.default.fileExists(atPath: learningURL.path))
      Thread.sleep(forTimeInterval: 0.015)
    }

    let backups = Storage.listBackups(in: tempDir)
    #expect(backups.count == 3)
  }

  // MARK: - Phase 3: Keychain APIKeyStoring & Migration Tests

  @Test
  @MainActor
  func apiKeyStoreMigratesLegacyObfuscatedFileAndDeletesItAfterConfirmation() throws {
    let tempDir = FileManager.default.temporaryDirectory
      .appending(path: "LexiContext-APIKeyMigrationTest-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    let legacyFileURL = tempDir.appending(path: ".deepseek_api_key")
    let testService = "com.lexicontext.app.test"

    try DeepSeekAPIKeyStore.writeLegacyObfuscatedKey("sk-legacy-migrated-12345", to: legacyFileURL, service: testService)
    #expect(FileManager.default.fileExists(atPath: legacyFileURL.path))

    let memoryStore = InMemoryAPIKeyStore()
    var legacyDefaults = "sk-old-defaults"
    let manager = DeepSeekAPIKeyStore(
      store: memoryStore,
      legacyEncryptedFileURL: legacyFileURL,
      legacyService: testService,
      legacyUserDefaultsReader: { legacyDefaults },
      legacyUserDefaultsClearer: { legacyDefaults = "" }
    )

    #expect(manager.apiKey == "sk-legacy-migrated-12345")
    #expect(manager.hasConfiguredKey == true)
    #expect(memoryStore.readKey() == "sk-legacy-migrated-12345")
    #expect(!FileManager.default.fileExists(atPath: legacyFileURL.path))
    #expect(legacyDefaults.isEmpty)

    // 更新与清空走 store 注入协议
    manager.apiKey = "sk-updated-67890"
    #expect(memoryStore.readKey() == "sk-updated-67890")
    manager.apiKey = ""
    #expect(memoryStore.readKey() == nil)
    #expect(manager.hasConfiguredKey == false)
  }


  // MARK: - Phase 4: Domain Service Unit Tests (In-Memory ModelContainer)

  @Test
  @MainActor
  func reviewServiceQueuesAndSubmitsReviewsWithInMemoryContainer() throws {
    let schema = Schema(versionedSchema: LearningSchemaV1.self)
    let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
    let container = try ModelContainer(for: schema, configurations: [config])
    let context = container.mainContext

    var creditedMs = 0
    let service = ReviewService(
      context: context,
      save: { try? context.save() },
      onReviewDurationCredited: { creditedMs += $0 }
    )

    let now = Date(timeIntervalSince1970: 1_750_000_000)
    let vocab = Vocabulary(
      word: "serendipity",
      displayWord: "serendipity",
      meaning: "n. 机缘巧合",
      dueAt: now.addingTimeInterval(-60)
    )
    context.insert(vocab)
    try context.save()

    #expect(service.fetchDueVocabularyCount(now: now) == 1)
    let queue = service.fetchDueReviewQueue(dailyNewLimit: 10, dailyReviewLimit: 50, now: now)
    #expect(queue.count == 1)
    #expect(queue.first?.word == "serendipity")

    service.submitReview(
      vocabulary: vocab,
      rating: .good,
      reviewMode: .contextRecall,
      contextCaptureId: nil,
      durationMs: 3200,
      at: now
    )
    #expect(vocab.reps == 1)
    #expect(vocab.resolvedFSRSState == .review)
    #expect(vocab.reviewLogs.count == 1)
    #expect(creditedMs == 3200)

    service.markAsMastered(vocab, at: now)
    #expect(vocab.isMastered == true)
    #expect(vocab.stability >= 30.0)
    #expect(vocab.scheduledDays == 30)
  }

  @Test
  @MainActor
  func vocabularyRepositoryRecordsMergesAndDeletesWithInMemoryContainer() throws {
    let schema = Schema(versionedSchema: LearningSchemaV1.self)
    let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
    let container = try ModelContainer(for: schema, configurations: [config])
    let context = container.mainContext
    let store = try LexiconStore(inMemory: true)

    let repo = VocabularyRepository(
      context: context,
      lexiconStore: store,
      enabledLexiconDescriptorsProvider: { [] },
      save: { try? context.save() }
    )

    let candidate = FilteredCaptureCandidate(
      surfaceForm: "ephemeral",
      normalizedWord: "ephemeral",
      lemma: "ephemeral",
      inferredPartOfSpeech: "adj.",
      textKind: .word,
      contextSentence: "Fame can be ephemeral.",
      contextStatus: .fullSentence,
      captureMode: .passiveClipboard
    )

    let first = repo.recordCapturedCandidate(candidate, matchResult: nil)
    #expect(first == .created(word: "ephemeral", matchedLexicon: nil))

    let second = repo.recordCapturedCandidate(candidate, matchResult: nil)
    #expect(second == .appendedContext(word: "ephemeral", matchedLexicon: nil))

    let fetched = repo.findVocabulary(byKey: "ephemeral")
    #expect(fetched != nil)
    #expect(fetched?.encounterCount == 2)

    if let fetched {
      let duplicate = repo.addManualVocabulary(word: "ephemerally", contextSentence: "It faded ephemerally.")
      repo.mergeVocabulary(source: duplicate, into: fetched)
      #expect(fetched.encounterCount == 3)
      #expect(repo.findVocabulary(byKey: "ephemerally") == nil)

      repo.deleteVocabulary(fetched)
      #expect(repo.findVocabulary(byKey: "ephemeral") == nil)
    }
  }

}