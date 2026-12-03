import Foundation
import Testing
@testable import LexiContextCore

@Suite("Learning Statistics Tests")
struct StatisticsTests {
  @Test func boundedSessionHistoryPreservesStreakAndOverlap() {
    let calendar = Calendar(identifier: .gregorian)
    let today = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
    let sessions = (0..<4).map { offset -> StudySessionAnalyticsRecord in
      let day = calendar.date(byAdding: .day, value: -offset, to: today)!
      return StudySessionAnalyticsRecord(
        date: day.addingTimeInterval(3_600),
        durationSeconds: 600,
        kind: StudySessionKind.focusTimer.rawValue,
        startedAt: day.addingTimeInterval(3_600)
      )
    }
    let snapshot = LearningAnalyticsEngine.compute(
      vocabularies: [], captures: [], reviewLogs: [],
      studySessions: sessions, trendDays: 7,
      heatmapSpan: .halfYear, heatmapMetric: .totalActivity,
      now: today.addingTimeInterval(72_000), calendar: calendar
    )
    #expect(snapshot.streakAndFocus.currentStreakDays >= 4)

    // 两个重叠 focus 会话只计一次重叠时长。
    let overlapStart = today.addingTimeInterval(10_800)
    let overlapSessions = [
      StudySessionAnalyticsRecord(
        date: overlapStart, durationSeconds: 120,
        kind: StudySessionKind.focusTimer.rawValue, startedAt: overlapStart
      ),
      StudySessionAnalyticsRecord(
        date: overlapStart.addingTimeInterval(60), durationSeconds: 120,
        kind: StudySessionKind.focusTimer.rawValue, startedAt: overlapStart.addingTimeInterval(60)
      )
    ]
    let merged = LearningAnalyticsEngine.compute(
      vocabularies: [], captures: [], reviewLogs: [],
      studySessions: overlapSessions, liveFocusIntervals: [],
      trendDays: 7, now: today.addingTimeInterval(72_000), calendar: calendar
    )
    #expect(merged.streakAndFocus.weekStudySeconds <= 240)
    #expect(merged.streakAndFocus.weekStudySeconds >= 180)
  }

  @Test func overlappingFocusAndReviewsCountOnce() {
    let calendar = Calendar(identifier: .gregorian)
    let now = calendar.startOfDay(for: .now).addingTimeInterval(3_600)
    let start = now.addingTimeInterval(-60)
    let focus = StudySessionAnalyticsRecord(
      date: start,
      durationSeconds: 60,
      kind: StudySessionKind.focusTimer.rawValue,
      startedAt: start
    )
    let inside = ReviewLogAnalyticsRecord(reviewedAt: now, rating: .good, durationMs: 30_000)
    let partial = ReviewLogAnalyticsRecord(
      reviewedAt: now.addingTimeInterval(15),
      rating: .hard,
      durationMs: 30_000
    )
    let snapshot = LearningAnalyticsEngine.compute(
      vocabularies: [], captures: [], reviewLogs: [inside, partial], studySessions: [focus],
      now: now.addingTimeInterval(15), calendar: calendar
    )
    #expect(snapshot.streakAndFocus.todayStudySeconds == 75)
    #expect(snapshot.streakAndFocus.averageReviewMs == 30_000)

    let live = LearningAnalyticsEngine.compute(
      vocabularies: [], captures: [], reviewLogs: [inside],
      liveFocusIntervals: [DateInterval(start: start, end: now)],
      now: now, calendar: calendar
    )
    #expect(live.streakAndFocus.todayStudySeconds == 0)
  }

  @Test func analyticsComprehensive() throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    cal.firstWeekday = 1 // Sunday

    // 固定锚点：2026-01-15（跨年检验 26/52 周热力图）
    let now = cal.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 12, minute: 0))!
    let dayOffset: (Int) -> Date = { offset in
      cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now))!.addingTimeInterval(3600 * 9)
    }

    // Case A: 空数据集零 NaN & 完整灰白热力图网格
    let emptySnapshot = LearningAnalyticsEngine.compute(
      vocabularies: [],
      captures: [],
      reviewLogs: [],
      trendDays: 30,
      heatmapSpan: .halfYear,
      heatmapMetric: .totalActivity,
      now: now,
      calendar: cal
    )
    #expect(emptySnapshot.heatmapWeeks.count == 26, "Half-year heatmap must have 26 week columns")
    #expect(emptySnapshot.heatmapDays.allSatisfy { $0.intensityLevel == 0 }, "Empty data must have intensity 0")
    #expect(!(emptySnapshot.matchRate.isNaN))
    #expect(!(emptySnapshot.masteryRate.isNaN))
    #expect(!(emptySnapshot.memoryHealth.retentionRate30d.isNaN))
    #expect(!(emptySnapshot.sourceAndTagInsights.fullSentenceCaptureRate.isNaN))
    #expect(emptySnapshot.upcomingDue.days.count == 14)
    #expect(emptySnapshot.streakAndFocus.monthStudySeconds == 0)

    // Case B: 完整场景 — 跨年、昨日打卡今日未打卡保留连击、历史最长断签 Streak、durationMs > 120_000 封顶、逾期与 14 天预测、来源应用与原句率
    let vocabs: [VocabularyAnalyticsRecord] = [
      // 逾期旧词
      VocabularyAnalyticsRecord(createdAt: dayOffset(-12), updatedAt: dayOffset(-10), dueAt: dayOffset(-2), fsrsState: .review, stability: 10, matchStatus: .matched, lexiconTags: ["IELTS", "GRE"]),
      // 已掌握词（S >= 21）
      VocabularyAnalyticsRecord(createdAt: dayOffset(-11), updatedAt: dayOffset(-3), dueAt: dayOffset(5), fsrsState: .review, stability: 28, matchStatus: .matched, lexiconTags: ["IELTS", "Oxford3000"]),
      // 今日到期新词
      VocabularyAnalyticsRecord(createdAt: dayOffset(-1), updatedAt: dayOffset(-1), dueAt: dayOffset(0), fsrsState: .new, stability: 0, matchStatus: .unmatched, lexiconTags: []),
      // 未来第 3 天到期复习词
      VocabularyAnalyticsRecord(createdAt: dayOffset(-2), updatedAt: dayOffset(-1), dueAt: dayOffset(3), fsrsState: .learning, stability: 2, matchStatus: .matched, lexiconTags: ["CET6"])
    ]

    let captures: [CaptureAnalyticsRecord] = [
      CaptureAnalyticsRecord(capturedAt: dayOffset(-1), contextStatus: .fullSentence, sourceAppName: "Safari"),
      CaptureAnalyticsRecord(capturedAt: dayOffset(-2), contextStatus: .manualAdded, sourceAppName: "Safari"),
      CaptureAnalyticsRecord(capturedAt: dayOffset(-3), contextStatus: .wordOnly, sourceAppName: "VS Code")
    ]

    // 昨日(-1)、前日(-2)连续活跃（今日 0 无活动 => currentStreakDays = 2, isActiveToday = false）
    // 历史更早连续 4 天活跃：-10, -11, -12, -13（longestStreakDays = 4）
    let logs: [ReviewLogAnalyticsRecord] = [
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-1), rating: .good, durationMs: 500_000), // 应封顶为 120_000ms (120s)
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-1), rating: .again, durationMs: 4_000),
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-2), rating: .easy, durationMs: 6_000),
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-10), rating: .good, durationMs: 5_000),
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-11), rating: .hard, durationMs: 5_000),
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-12), rating: .good, durationMs: 5_000),
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-13), rating: .good, durationMs: 5_000)
    ]

    let fullYear = LearningAnalyticsEngine.compute(
      vocabularies: vocabs,
      captures: captures,
      reviewLogs: logs,
      trendDays: 30,
      heatmapSpan: .fullYear,
      heatmapMetric: .studyMinutes,
      now: now,
      calendar: cal
    )

    #expect(fullYear.heatmapWeeks.count == 52, "Full-year heatmap must have 52 week columns")
    #expect(fullYear.streakAndFocus.isActiveToday == false, "No activity today")
    #expect(fullYear.streakAndFocus.currentStreakDays == 2, "Yesterday + day before streak preserved")
    #expect(fullYear.streakAndFocus.longestStreakDays == 4, "Historical 4-day streak")

    // 验证单条 500_000ms 封顶在 120_000ms：昨日学习时长 = (120_000 + 4_000) / 1000 = 124s
    let yesterdayStart = cal.startOfDay(for: dayOffset(-1))
    let yesterdayMetric = fullYear.heatmapDays.first { cal.isDate($0.date, inSameDayAs: yesterdayStart) }
    #expect(yesterdayMetric?.studyDurationSeconds == 124, "Duration cap at 120_000ms")
    #expect(yesterdayMetric?.retentionRate == 0.5, "1 good + 1 again = 50% retention")
    #expect((yesterdayMetric?.intensityLevel ?? 0) >= 1 && (yesterdayMetric?.intensityLevel ?? 0) <= 4)

    let yesterdayTrend = fullYear.dailyTrend.first { cal.isDate($0.date, inSameDayAs: yesterdayStart) }
    #expect(yesterdayTrend?.studyDurationSeconds == 124, "Daily trend carries studyDurationSeconds")
    #expect(yesterdayTrend?.reviewsCount == 2, "Daily trend carries yesterday reviewsCount")

    // 验证 14 天复习预测与逾期统计
    #expect(fullYear.upcomingDue.overdueCount == 1, "One overdue card")
    #expect(fullYear.upcomingDue.days[0].newCount == 1, "Today due new card")
    #expect(fullYear.upcomingDue.days[3].reviewCount == 1, "Day +3 due review card")
    #expect(fullYear.upcomingDue.days[5].reviewCount == 1, "Day +5 due review card")

    // 验证来源应用与原句率（2/3 fullSentence+manualAdded）
    #expect(fullYear.sourceAndTagInsights.topSourceApps.first?.name == "Safari")
    #expect(fullYear.sourceAndTagInsights.topSourceApps.first?.count == 2)
    #expect(abs(fullYear.sourceAndTagInsights.fullSentenceCaptureRate - (2.0 / 3.0)) < 0.001)
    #expect(fullYear.sourceAndTagInsights.topLexiconTags.first?.name == "IELTS")

    // Case C: 今日活跃时 isActiveToday == true 且累加今日到 currentStreakDays
    let monthStart = cal.dateInterval(of: .month, for: now)!.start
    let logsWithToday = logs + [
      ReviewLogAnalyticsRecord(reviewedAt: now, rating: .good, durationMs: 3_000),
      ReviewLogAnalyticsRecord(reviewedAt: monthStart, rating: .good, durationMs: 600),
      ReviewLogAnalyticsRecord(reviewedAt: dayOffset(-13), rating: .good, durationMs: 600)
    ]
    let activeTodaySnap = LearningAnalyticsEngine.compute(
      vocabularies: vocabs,
      captures: captures,
      reviewLogs: logsWithToday,
      studySessions: [
        StudySessionAnalyticsRecord(date: monthStart.addingTimeInterval(-1), durationSeconds: 1),
        StudySessionAnalyticsRecord(date: monthStart, durationSeconds: 1_800),
        StudySessionAnalyticsRecord(date: dayOffset(1), durationSeconds: 120)
      ],
      trendDays: 7,
      heatmapSpan: .halfYear,
      heatmapMetric: .totalActivity,
      now: now,
      calendar: cal
    )
    #expect(activeTodaySnap.streakAndFocus.isActiveToday == true)
    #expect(activeTodaySnap.streakAndFocus.currentStreakDays == 3)
    #expect(activeTodaySnap.streakAndFocus.todayStudySeconds == 3)
    #expect(activeTodaySnap.streakAndFocus.monthStudySeconds == 1_954, "Calendar month includes the first day and rounds after summing")

    let januaryThird = cal.date(byAdding: .day, value: 2, to: monthStart)!
    let sevenDayStart = cal.date(byAdding: .day, value: -6, to: januaryThird)!
    let outsideSevenDays = cal.date(byAdding: .day, value: -7, to: januaryThird)!
    let boundarySnapshot = LearningAnalyticsEngine.compute(
      vocabularies: [],
      captures: [outsideSevenDays, sevenDayStart, monthStart, januaryThird].map {
        CaptureAnalyticsRecord(capturedAt: $0, contextStatus: .wordOnly, sourceAppName: nil)
      },
      reviewLogs: [],
      now: januaryThird,
      calendar: cal
    )
    #expect(boundarySnapshot.heatmapPeriodSummary(in: januaryThird...januaryThird).totalCaptures == 1)
    #expect(boundarySnapshot.heatmapPeriodSummary(in: monthStart...januaryThird).totalCaptures == 2)
    #expect(boundarySnapshot.heatmapPeriodSummary(in: sevenDayStart...januaryThird).totalCaptures == 3)

    // Case D: 来源应用 bundleId 合并（同 bundleId 合并不同名称、同名优先取非空 bundleId、非真实应用保留 nil）
    let bundleCaptures: [CaptureAnalyticsRecord] = [
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .fullSentence, sourceAppName: "Google Chrome", sourceAppBundleId: "com.google.Chrome"),
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .fullSentence, sourceAppName: "Google Chrome", sourceAppBundleId: "com.google.Chrome"),
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .fullSentence, sourceAppName: "Chrome", sourceAppBundleId: "com.google.Chrome"),
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .fullSentence, sourceAppName: "Safari", sourceAppBundleId: nil),
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .fullSentence, sourceAppName: "Safari", sourceAppBundleId: "com.apple.Safari"),
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .manualAdded, sourceAppName: "手动添加"),
      CaptureAnalyticsRecord(capturedAt: now, contextStatus: .wordOnly, sourceAppName: nil)
    ]
    let bundleSnap = LearningAnalyticsEngine.compute(
      vocabularies: [],
      captures: bundleCaptures,
      reviewLogs: [],
      now: now,
      calendar: cal
    )
    let topBundleApps = bundleSnap.sourceAndTagInsights.topSourceApps
    #expect(topBundleApps.count == 4, "Should merge into 4 unique source app buckets")
    #expect(topBundleApps[0].name == "Google Chrome")
    #expect(topBundleApps[0].count == 3)
    #expect(topBundleApps[0].bundleId == "com.google.Chrome")
    #expect(topBundleApps[0].id == "com.google.Chrome")
    #expect(topBundleApps[1].name == "Safari")
    #expect(topBundleApps[1].count == 2)
    #expect(topBundleApps[1].bundleId == "com.apple.Safari")
    #expect(topBundleApps[1].id == "com.apple.Safari")
    #expect(topBundleApps.first(where: { $0.name == "手动添加" })?.bundleId == nil)
    #expect(topBundleApps.first(where: { $0.name == "未知应用" })?.bundleId == nil)
  }

}
