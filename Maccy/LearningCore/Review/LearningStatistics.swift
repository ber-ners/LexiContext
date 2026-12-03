import Foundation

// MARK: - Pure Analytics Engine

nonisolated public enum LearningAnalyticsEngine {
  /// 单条复习时长封顶：120,000 ms（2 分钟），防止离开电脑挂机导致时长虚高。
  public static let maxSingleReviewDurationMs: Int = 120_000

  public static func compute(
    vocabularies: [VocabularyAnalyticsRecord],
    captures: [CaptureAnalyticsRecord],
    reviewLogs: [ReviewLogAnalyticsRecord],
    studySessions: [StudySessionAnalyticsRecord] = [],
    liveFocusIntervals: [DateInterval] = [],
    trendDays: Int = 30,
    heatmapSpan: HeatmapSpan = .halfYear,
    heatmapMetric: HeatmapMetricKind = .totalActivity,
    now: Date = .now,
    calendar: Calendar = .current
  ) -> LearningAnalyticsSnapshot {
    let todayStart = calendar.startOfDay(for: now)

    // 1. 按自然日聚合基础桶
    var capturesByDay: [Date: Int] = [:]
    var newWordsByDay: [Date: Int] = [:]
    var masteredDateByDay: [Date: Int] = [:]
    var reviewsByDay: [Date: Int] = [:]
    var passedReviewsByDay: [Date: Int] = [:]
    var studyMsByDay: [Date: Int] = [:]

    for cap in captures {
      let day = calendar.startOfDay(for: cap.capturedAt)
      capturesByDay[day, default: 0] += 1
    }

    for vocab in vocabularies {
      let createdDay = calendar.startOfDay(for: vocab.createdAt)
      newWordsByDay[createdDay, default: 0] += 1
      if vocab.stability >= 21.0 {
        let masteredDay = calendar.startOfDay(for: vocab.updatedAt)
        masteredDateByDay[masteredDay, default: 0] += 1
      }
    }

    let focusIntervals = mergedFocusIntervals(in: studySessions, live: liveFocusIntervals)
    for log in reviewLogs {
      let day = calendar.startOfDay(for: log.reviewedAt)
      let cappedMs = min(max(0, log.durationMs), maxSingleReviewDurationMs)
      reviewsByDay[day, default: 0] += 1
      let overlap = focusOverlapMilliseconds(with: log.reviewedAt, durationMs: cappedMs, in: focusIntervals)
      studyMsByDay[day, default: 0] += cappedMs - overlap
      if log.rating.rawValue >= FSRSRating.hard.rawValue {
        passedReviewsByDay[day, default: 0] += 1
      }
    }

    for session in studySessions where session.durationSeconds > 0 {
      let day = calendar.startOfDay(for: session.date)
      studyMsByDay[day, default: 0] += session.durationSeconds * 1000
    }

    // 2. 热力图：按自然周对齐（每周 7 天，最后一周截止到今天）
    let (heatmapWeeks, heatmapDays) = buildHeatmap(
      span: heatmapSpan,
      metricKind: heatmapMetric,
      capturesByDay: capturesByDay,
      newWordsByDay: newWordsByDay,
      reviewsByDay: reviewsByDay,
      passedReviewsByDay: passedReviewsByDay,
      studyMsByDay: studyMsByDay,
      todayStart: todayStart,
      calendar: calendar
    )

    // 3. 连续学习打卡与专注时长
    let streakAndFocus = buildStreakAndFocus(
      newWordsByDay: newWordsByDay,
      reviewsByDay: reviewsByDay,
      studyMsByDay: studyMsByDay,
      reviewLogs: reviewLogs,
      todayStart: todayStart,
      calendar: calendar
    )

    // 4. 每日学习与累计词汇成长（7 / 30 / 90 天）
    let dailyTrend = buildDailyTrendWithGrowth(
      days: max(1, trendDays),
      capturesByDay: capturesByDay,
      newWordsByDay: newWordsByDay,
      masteredDateByDay: masteredDateByDay,
      reviewsByDay: reviewsByDay,
      studyMsByDay: studyMsByDay,
      vocabularies: vocabularies,
      todayStart: todayStart,
      calendar: calendar
    )

    // 5. 未来 14 天待复习负荷预测
    let upcomingDue = buildUpcomingDueForecast(
      vocabularies: vocabularies,
      now: now,
      todayStart: todayStart,
      calendar: calendar
    )

    // 6. FSRS 记忆健康度与近 30 天评分分布
    let memoryHealth = buildMemoryHealth(
      vocabularies: vocabularies,
      reviewLogs: reviewLogs,
      todayStart: todayStart,
      calendar: calendar
    )

    // 7. 来源应用与词库标签洞察
    let sourceAndTagInsights = buildSourceAndTagInsights(
      vocabularies: vocabularies,
      captures: captures
    )

    let todayCaptures = capturesByDay[todayStart, default: 0]
    let todayNewWords = newWordsByDay[todayStart, default: 0]
    let todayReviews = reviewsByDay[todayStart, default: 0]
    let dueCount = vocabularies.filter { $0.dueAt <= now }.count
    let matchedCount = vocabularies.filter { $0.matchStatus != .unmatched }.count
    let masteredCount = vocabularies.filter { $0.stability >= 21.0 }.count

    return LearningAnalyticsSnapshot(
      todayCaptures: todayCaptures,
      todayNewWords: todayNewWords,
      todayReviews: todayReviews,
      dueCount: dueCount,
      totalVocabulary: vocabularies.count,
      matchedCount: matchedCount,
      masteredCount: masteredCount,
      heatmapWeeks: heatmapWeeks,
      heatmapDays: heatmapDays,
      streakAndFocus: streakAndFocus,
      dailyTrend: dailyTrend,
      upcomingDue: upcomingDue,
      memoryHealth: memoryHealth,
      sourceAndTagInsights: sourceAndTagInsights
    )
  }

  private static func mergedFocusIntervals(
    in sessions: [StudySessionAnalyticsRecord],
    live: [DateInterval]
  ) -> [DateInterval] {
    let persisted = sessions.compactMap { session -> DateInterval? in
      guard session.kind == StudySessionKind.focusTimer.rawValue,
            let start = session.startedAt, session.durationSeconds > 0 else { return nil }
      return DateInterval(start: start, duration: TimeInterval(session.durationSeconds))
    }
    var merged: [DateInterval] = []
    for interval in (persisted + live).sorted(by: { $0.start < $1.start }) {
      if let last = merged.last, interval.start <= last.end {
        merged[merged.count - 1] = DateInterval(start: last.start, end: max(last.end, interval.end))
      } else {
        merged.append(interval)
      }
    }
    return merged
  }

  private static func focusOverlapMilliseconds(
    with end: Date,
    durationMs: Int,
    in intervals: [DateInterval]
  ) -> Int {
    guard durationMs > 0, !intervals.isEmpty else { return 0 }
    let start = end.addingTimeInterval(-Double(durationMs) / 1_000)
    var lower = 0
    var upper = intervals.count
    while lower < upper {
      let middle = lower + (upper - lower) / 2
      if intervals[middle].end <= start {
        lower = middle + 1
      } else {
        upper = middle
      }
    }
    var overlap: TimeInterval = 0
    for interval in intervals[lower...] {
      if interval.start >= end { break }
      overlap += max(0, min(interval.end, end).timeIntervalSince(max(interval.start, start)))
    }
    return min(durationMs, Int((overlap * 1_000).rounded()))
  }

  // MARK: - Heatmap Builder

  private static func buildHeatmap(
    span: HeatmapSpan,
    metricKind: HeatmapMetricKind,
    capturesByDay: [Date: Int],
    newWordsByDay: [Date: Int],
    reviewsByDay: [Date: Int],
    passedReviewsByDay: [Date: Int],
    studyMsByDay: [Date: Int],
    todayStart: Date,
    calendar: Calendar
  ) -> ([HeatmapWeekColumn], [HeatmapDayMetric]) {
    let weekCount = span.weeks
    // 找到包含今天的自然周起始日（按 calendar.firstWeekday 对齐）
    let currentWeekStart: Date
    if let interval = calendar.dateInterval(of: .weekOfYear, for: todayStart) {
      currentWeekStart = calendar.startOfDay(for: interval.start)
    } else {
      let weekday = calendar.component(.weekday, from: todayStart)
      let offset = (weekday - calendar.firstWeekday + 7) % 7
      currentWeekStart = calendar.date(byAdding: .day, value: -offset, to: todayStart) ?? todayStart
    }

    guard let firstWeekStart = calendar.date(byAdding: .weekOfYear, value: -(weekCount - 1), to: currentWeekStart) else {
      return ([], [])
    }

    // 先收集所有有效日期的原始值，计算自适应 1~4 分档阈值
    var rawDays: [(weekIdx: Int, dayIdx: Int, date: Date, metric: HeatmapDayMetric)] = []
    var nonZeroValues: [Double] = []

    for w in 0..<weekCount {
      guard let weekStart = calendar.date(byAdding: .day, value: w * 7, to: firstWeekStart) else { continue }
      for d in 0..<7 {
        guard let date = calendar.date(byAdding: .day, value: d, to: weekStart) else { continue }
        if date > todayStart { continue }

        let cap = capturesByDay[date, default: 0]
        let newW = newWordsByDay[date, default: 0]
        let rev = reviewsByDay[date, default: 0]
        let passed = passedReviewsByDay[date, default: 0]
        let durationSec = studyMsByDay[date, default: 0] / 1000
        let retention: Double? = rev > 0 ? Double(passed) / Double(rev) : nil

        let provisional = HeatmapDayMetric(
          date: date,
          capturesCount: cap,
          newWordsCount: newW,
          reviewsCount: rev,
          studyDurationSeconds: durationSec,
          retentionRate: retention,
          intensityLevel: 0
        )
        let val = provisional.metricValue(for: metricKind)
        if val > 0 {
          nonZeroValues.append(val)
        }
        rawDays.append((w, d, date, provisional))
      }
    }

    let thresholds = computeIntensityThresholds(nonZeroValues: nonZeroValues, kind: metricKind)

    var weekGrid: [[HeatmapDayMetric?]] = Array(repeating: Array(repeating: nil, count: 7), count: weekCount)
    var flatDays: [HeatmapDayMetric] = []
    flatDays.reserveCapacity(rawDays.count)

    for item in rawDays {
      let val = item.metric.metricValue(for: metricKind)
      let level = intensityLevel(for: val, thresholds: thresholds)
      let finalized = HeatmapDayMetric(
        date: item.metric.date,
        capturesCount: item.metric.capturesCount,
        newWordsCount: item.metric.newWordsCount,
        reviewsCount: item.metric.reviewsCount,
        studyDurationSeconds: item.metric.studyDurationSeconds,
        retentionRate: item.metric.retentionRate,
        intensityLevel: level
      )
      weekGrid[item.weekIdx][item.dayIdx] = finalized
      flatDays.append(finalized)
    }

    var columns: [HeatmapWeekColumn] = []
    columns.reserveCapacity(weekCount)
    var lastLabeledMonth: Int?

    for w in 0..<weekCount {
      let weekStart = calendar.date(byAdding: .day, value: w * 7, to: firstWeekStart) ?? firstWeekStart
      let month = calendar.component(.month, from: weekStart)
      let label: String?
      if lastLabeledMonth != month {
        label = String(format: "%@ mo", String(describing: month))
        lastLabeledMonth = month
      } else {
        label = nil
      }
      columns.append(HeatmapWeekColumn(
        weekIndex: w,
        weekStartDate: weekStart,
        days: weekGrid[w],
        monthLabel: label
      ))
    }

    return (columns, flatDays)
  }

  /// 计算 1~4 档自适应强度阈值（结合非零分位数与保底阈值，避免初期少量数据满屏最深色）。
  public static func computeIntensityThresholds(nonZeroValues: [Double], kind: HeatmapMetricKind) -> (Double, Double, Double) {
    let floorMax: Double
    switch kind {
    case .totalActivity: floorMax = 20.0
    case .reviews: floorMax = 16.0
    case .newWords: floorMax = 8.0
    case .studyMinutes: floorMax = 15.0
    }

    let sorted = nonZeroValues.sorted()
    guard !sorted.isEmpty else {
      return (floorMax * 0.25, floorMax * 0.5, floorMax * 0.75)
    }

    func quantile(_ q: Double) -> Double {
      let pos = q * Double(sorted.count - 1)
      let lower = Int(floor(pos))
      let upper = Int(ceil(pos))
      if lower == upper { return sorted[lower] }
      return sorted[lower] + (sorted[upper] - sorted[lower]) * (pos - Double(lower))
    }

    let effectiveScale = max(floorMax, sorted.last ?? floorMax)
    let t1 = max(effectiveScale * 0.20, quantile(0.25))
    let t2 = max(effectiveScale * 0.45, quantile(0.55))
    let t3 = max(effectiveScale * 0.75, quantile(0.82))
    return (t1, max(t1 + 0.001, t2), max(t2 + 0.001, t3))
  }

  public static func intensityLevel(for value: Double, thresholds: (Double, Double, Double)) -> Int {
    guard value > 0 else { return 0 }
    if value <= thresholds.0 { return 1 }
    if value <= thresholds.1 { return 2 }
    if value <= thresholds.2 { return 3 }
    return 4
  }

  // MARK: - Streak & Focus

  private static func buildStreakAndFocus(
    newWordsByDay: [Date: Int],
    reviewsByDay: [Date: Int],
    studyMsByDay: [Date: Int],
    reviewLogs: [ReviewLogAnalyticsRecord],
    todayStart: Date,
    calendar: Calendar
  ) -> StreakAndFocusMetrics {
    let activeDaysSet: Set<Date> = Set(
      newWordsByDay.filter { $0.value > 0 }.keys
    ).union(
      reviewsByDay.filter { $0.value > 0 }.keys
    ).union(
      studyMsByDay.filter { $0.value >= 60_000 }.keys
    )

    let isActiveToday = activeDaysSet.contains(todayStart)
    let yesterdayStart = calendar.date(byAdding: .day, value: -1, to: todayStart) ?? todayStart

    // 当前连续天数：若今日活跃从今日起算；若今日未学习但昨日活跃，从昨日起算并标记 isActiveToday = false
    var currentStreak = 0
    if isActiveToday || activeDaysSet.contains(yesterdayStart) {
      var cursor = isActiveToday ? todayStart : yesterdayStart
      while activeDaysSet.contains(cursor) {
        currentStreak += 1
        guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
        cursor = prev
      }
    }

    // 历史最长连续天数
    let sortedActiveDays = activeDaysSet.sorted()
    var longestStreak = 0
    var running = 0
    var previousDay: Date?
    for day in sortedActiveDays {
      if let prev = previousDay,
         let expectedNext = calendar.date(byAdding: .day, value: 1, to: prev),
         calendar.isDate(day, inSameDayAs: expectedNext) {
        running += 1
      } else {
        running = 1
      }
      longestStreak = max(longestStreak, running)
      previousDay = day
    }

    // 近 30 天活跃天数
    let thirtyDaysAgo = calendar.date(byAdding: .day, value: -29, to: todayStart) ?? todayStart
    let activeDaysLast30 = activeDaysSet.filter { $0 >= thirtyDaysAgo && $0 <= todayStart }.count

    // 今日、近 7 天和本月学习时长（秒）
    let todayStudySeconds = studyMsByDay[todayStart, default: 0] / 1000
    let sevenDaysAgo = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
    let weekStudyMs = studyMsByDay
      .filter { $0.key >= sevenDaysAgo && $0.key <= todayStart }
      .values
      .reduce(0, +)
    let weekStudySeconds = weekStudyMs / 1000
    let monthStart = calendar.dateInterval(of: .month, for: todayStart)?.start ?? todayStart
    let monthStudyMs = studyMsByDay
      .filter { $0.key >= monthStart && $0.key <= todayStart }
      .values
      .reduce(0, +)

    // 封顶后的平均单卡回忆耗时（ms）
    let averageReviewMs: Int
    if reviewLogs.isEmpty {
      averageReviewMs = 0
    } else {
      let totalCappedMs = reviewLogs.reduce(0) { acc, log in
        acc + min(max(0, log.durationMs), maxSingleReviewDurationMs)
      }
      averageReviewMs = totalCappedMs / reviewLogs.count
    }

    return StreakAndFocusMetrics(
      currentStreakDays: currentStreak,
      isActiveToday: isActiveToday,
      longestStreakDays: longestStreak,
      activeDaysLast30: activeDaysLast30,
      todayStudySeconds: todayStudySeconds,
      weekStudySeconds: weekStudySeconds,
      averageReviewMs: averageReviewMs,
      monthStudySeconds: monthStudyMs / 1000
    )
  }

  // MARK: - Daily Trend & Cumulative Growth

  private static func buildDailyTrendWithGrowth(
    days: Int,
    capturesByDay: [Date: Int],
    newWordsByDay: [Date: Int],
    masteredDateByDay: [Date: Int],
    reviewsByDay: [Date: Int],
    studyMsByDay: [Date: Int],
    vocabularies: [VocabularyAnalyticsRecord],
    todayStart: Date,
    calendar: Calendar
  ) -> [DailyLearningMetric] {
    guard let startDay = calendar.date(byAdding: .day, value: -(days - 1), to: todayStart) else {
      return []
    }

    var cumulativeVocab = vocabularies.filter { calendar.startOfDay(for: $0.createdAt) < startDay }.count
    var cumulativeMastered = vocabularies.filter {
      $0.stability >= 21.0 && calendar.startOfDay(for: $0.updatedAt) < startDay
    }.count

    var result: [DailyLearningMetric] = []
    result.reserveCapacity(days)

    for offset in 0..<days {
      guard let day = calendar.date(byAdding: .day, value: offset, to: startDay) else { continue }
      let newW = newWordsByDay[day, default: 0]
      let masteredW = masteredDateByDay[day, default: 0]
      cumulativeVocab += newW
      cumulativeMastered += masteredW

      result.append(DailyLearningMetric(
        date: day,
        capturesCount: capturesByDay[day, default: 0],
        newWordsCount: newW,
        reviewsCount: reviewsByDay[day, default: 0],
        studyDurationSeconds: studyMsByDay[day, default: 0] / 1000,
        cumulativeVocabulary: cumulativeVocab,
        cumulativeMastered: cumulativeMastered
      ))
    }

    return result
  }

  // MARK: - Upcoming 14-Day Due Forecast

  private static func buildUpcomingDueForecast(
    vocabularies: [VocabularyAnalyticsRecord],
    now: Date,
    todayStart: Date,
    calendar: Calendar
  ) -> UpcomingDueForecast {
    let overdueCount = vocabularies.filter { $0.dueAt < todayStart }.count

    var newByDay: [Date: Int] = [:]
    var reviewByDay: [Date: Int] = [:]

    let horizonEnd = calendar.date(byAdding: .day, value: 14, to: todayStart) ?? todayStart
    for vocab in vocabularies {
      guard vocab.dueAt >= todayStart && vocab.dueAt < horizonEnd else { continue }
      let day = calendar.startOfDay(for: vocab.dueAt)
      if vocab.fsrsState == .new {
        newByDay[day, default: 0] += 1
      } else {
        reviewByDay[day, default: 0] += 1
      }
    }

    let days: [UpcomingDueMetric] = (0..<14).compactMap { offset in
      guard let day = calendar.date(byAdding: .day, value: offset, to: todayStart) else { return nil }
      return UpcomingDueMetric(
        date: day,
        newCount: newByDay[day, default: 0],
        reviewCount: reviewByDay[day, default: 0]
      )
    }

    return UpcomingDueForecast(overdueCount: overdueCount, days: days)
  }

  // MARK: - FSRS Memory Health & Ratings

  private static func buildMemoryHealth(
    vocabularies: [VocabularyAnalyticsRecord],
    reviewLogs: [ReviewLogAnalyticsRecord],
    todayStart: Date,
    calendar: Calendar
  ) -> MemoryHealthMetrics {
    var newCount = 0
    var learningCount = 0
    var reviewingCount = 0
    var masteredCount = 0

    for vocab in vocabularies {
      if vocab.stability >= 21.0 {
        masteredCount += 1
      } else {
        switch vocab.fsrsState {
        case .new: newCount += 1
        case .learning, .relearning: learningCount += 1
        case .review: reviewingCount += 1
        }
      }
    }

    let cutoff30d = calendar.date(byAdding: .day, value: -29, to: todayStart) ?? todayStart
    var again = 0
    var hard = 0
    var good = 0
    var easy = 0

    for log in reviewLogs where log.reviewedAt >= cutoff30d {
      switch log.rating {
      case .again: again += 1
      case .hard: hard += 1
      case .good: good += 1
      case .easy: easy += 1
      }
    }

    let total30d = again + hard + good + easy
    let retentionRate30d = total30d > 0 ? Double(hard + good + easy) / Double(total30d) : 0

    return MemoryHealthMetrics(
      newCount: newCount,
      learningCount: learningCount,
      reviewingCount: reviewingCount,
      masteredCount: masteredCount,
      againCount30d: again,
      hardCount30d: hard,
      goodCount30d: good,
      easyCount30d: easy,
      retentionRate30d: retentionRate30d
    )
  }

  // MARK: - Source Apps & Lexicon Tags

  public static func computeSourceAndTagInsights(
    vocabularies: [VocabularyAnalyticsRecord],
    captures: [CaptureAnalyticsRecord]
  ) -> SourceAndTagInsights {
    buildSourceAndTagInsights(vocabularies: vocabularies, captures: captures)
  }

  private static func buildSourceAndTagInsights(
    vocabularies: [VocabularyAnalyticsRecord],
    captures: [CaptureAnalyticsRecord]
  ) -> SourceAndTagInsights {
    let totalCaptures = captures.count
    let fullSentenceCount = captures.filter {
      $0.contextStatus == .fullSentence || $0.contextStatus == .manualAdded
    }.count
    let fullSentenceRate = totalCaptures > 0 ? Double(fullSentenceCount) / Double(totalCaptures) : 0

    // 先为同一应用名称建立非空 bundleId 映射（用于合并历史缺少 bundleId 的同类记录）
    var bundleIdCountsByName: [String: [String: Int]] = [:]
    for cap in captures {
      let trimmedName = cap.sourceAppName?.trimmingCharacters(in: .whitespacesAndNewlines)
      let trimmedBundleId = cap.sourceAppBundleId?.trimmingCharacters(in: .whitespacesAndNewlines)
      if let name = trimmedName, !name.isEmpty, let bundleId = trimmedBundleId, !bundleId.isEmpty {
        bundleIdCountsByName[name, default: [:]][bundleId, default: 0] += 1
      }
    }
    var preferredBundleIdByName: [String: String] = [:]
    for (name, idCounts) in bundleIdCountsByName {
      if let best = idCounts.sorted(by: { lhs, rhs in
        if lhs.value != rhs.value { return lhs.value > rhs.value }
        return lhs.key < rhs.key
      }).first?.key {
        preferredBundleIdByName[name] = best
      }
    }

    struct SourceAppBucket {
      var count: Int = 0
      var bundleId: String?
      var nameCounts: [String: Int] = [:]
    }

    var appBuckets: [String: SourceAppBucket] = [:]
    for cap in captures {
      let trimmedName = cap.sourceAppName?.trimmingCharacters(in: .whitespacesAndNewlines)
      let validName = (trimmedName?.isEmpty == false) ? trimmedName : nil
      let trimmedBundleId = cap.sourceAppBundleId?.trimmingCharacters(in: .whitespacesAndNewlines)
      let validBundleId = (trimmedBundleId?.isEmpty == false) ? trimmedBundleId : nil

      let resolvedBundleId = validBundleId ?? validName.flatMap { preferredBundleIdByName[$0] }
      let displayName = validName ?? NSLocalizedString("Unknown App", comment: "")
      let groupKey = resolvedBundleId ?? displayName

      var bucket = appBuckets[groupKey] ?? SourceAppBucket(count: 0, bundleId: resolvedBundleId, nameCounts: [:])
      bucket.count += 1
      if bucket.bundleId == nil, let resolvedBundleId {
        bucket.bundleId = resolvedBundleId
      }
      bucket.nameCounts[displayName, default: 0] += 1
      appBuckets[groupKey] = bucket
    }

    let topApps: [NamedCountInsight] = appBuckets.values
      .map { bucket -> NamedCountInsight in
        let nonUnknownNames = bucket.nameCounts.filter { $0.key != NSLocalizedString("Unknown App", comment: "") }
        let candidateNames = nonUnknownNames.isEmpty ? bucket.nameCounts : nonUnknownNames
        let resolvedName = candidateNames.sorted { lhs, rhs in
          if lhs.value != rhs.value { return lhs.value > rhs.value }
          return lhs.key < rhs.key
        }.first?.key ?? NSLocalizedString("Unknown App", comment: "")
        return NamedCountInsight(
          name: resolvedName,
          count: bucket.count,
          ratio: totalCaptures > 0 ? Double(bucket.count) / Double(totalCaptures) : 0,
          bundleId: bucket.bundleId
        )
      }
      .sorted { lhs, rhs in
        if lhs.count != rhs.count { return lhs.count > rhs.count }
        if lhs.name != rhs.name { return lhs.name < rhs.name }
        return (lhs.bundleId ?? "") < (rhs.bundleId ?? "")
      }
      .prefix(6)
      .map { $0 }

    var tagCounts: [String: Int] = [:]
    for vocab in vocabularies {
      for tag in Set(vocab.lexiconTags.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }) {
        tagCounts[tag, default: 0] += 1
      }
    }

    let totalVocab = vocabularies.count
    let matchedVocabCount = vocabularies.filter { $0.matchStatus != .unmatched }.count
    let matchRate = totalVocab > 0 ? Double(matchedVocabCount) / Double(totalVocab) : 0

    let topTags: [NamedCountInsight] = tagCounts
      .sorted { lhs, rhs in
        if lhs.value != rhs.value { return lhs.value > rhs.value }
        return Self.compareLexiconTagNames(lhs.key, rhs.key)
      }
      .prefix(8)
      .map { NamedCountInsight(name: $0.key, count: $0.value, ratio: totalVocab > 0 ? Double($0.value) / Double(totalVocab) : 0) }

    return SourceAndTagInsights(
      topSourceApps: topApps,
      fullSentenceCaptureRate: fullSentenceRate,
      topLexiconTags: topTags,
      matchRate: matchRate
    )
  }

  /// 词库标签同频次排序规则：考试/核心词库优先于柯林斯星级，柯林斯星级按高星级优先（5 → 1），其余按自然序排列。
  private static func compareLexiconTagNames(_ lhs: String, _ rhs: String) -> Bool {
    let lhsPriority = lexiconTagSortPriority(lhs)
    let rhsPriority = lexiconTagSortPriority(rhs)
    if lhsPriority != rhsPriority {
      return lhsPriority < rhsPriority
    }
    return lhs.localizedStandardCompare(rhs) == .orderedAscending
  }

  private static func lexiconTagSortPriority(_ name: String) -> Int {
    let lower = name.lowercased()
    if lower.hasPrefix("collins-") || lower.hasPrefix("collins ") {
      let digits = lower.unicodeScalars.filter { CharacterSet.decimalDigits.contains($0) }
      let star = Int(String(String.UnicodeScalarView(digits))) ?? 0
      return 200 - min(max(star, 0), 10)
    }
    let orderedExams = [
      "cet4", "cet6", "ky", "ielts", "toefl", "gre", "gmat", "sat",
      "oxford3000", "oxford5000", "gk", "zk"
    ]
    if let index = orderedExams.firstIndex(of: lower) {
      return index
    }
    return 100
  }
}
