import Foundation
import SwiftData

/// 学习统计与分析领域服务。
@MainActor
final class StatisticsService {
  private let context: ModelContext
  private let vocabularyRepository: VocabularyRepository
  private let studySessionsProvider: () -> [StudySessionAnalyticsRecord]

  init(
    context: ModelContext,
    vocabularyRepository: VocabularyRepository,
    studySessionsProvider: @escaping () -> [StudySessionAnalyticsRecord] = { StudyTimeTracker.shared.sessions }
  ) {
    self.context = context
    self.vocabularyRepository = vocabularyRepository
    self.studySessionsProvider = studySessionsProvider
  }

  func computeStatistics(days: Int = 7, now: Date = .now) -> LearningStatsSnapshot {
    let calendar = Calendar.current
    let todayStart = calendar.startOfDay(for: now)

    let vocabs = vocabularyRepository.fetchAllVocabularies()
    let captures = (try? context.fetch(FetchDescriptor<Capture>())) ?? []
    let logs = (try? context.fetch(FetchDescriptor<ReviewLog>())) ?? []

    let todayCaptures = captures.filter { $0.capturedAt >= todayStart }.count
    let todayReviews = logs.filter { $0.reviewedAt >= todayStart }.count
    let dueCount = vocabs.filter { $0.dueAt <= now }.count
    let matchedCount = vocabs.filter { $0.resolvedMatchStatus != .unmatched }.count
    let masteredCount = vocabs.filter { $0.isMastered }.count

    let trend = LearningStatsSnapshot.buildTrend(
      captureDates: captures.map(\.capturedAt),
      reviewDates: logs.map(\.reviewedAt),
      days: days,
      now: now,
      calendar: calendar
    )

    return LearningStatsSnapshot(
      todayCaptures: todayCaptures,
      todayReviews: todayReviews,
      dueCount: dueCount,
      totalVocabulary: vocabs.count,
      matchedCount: matchedCount,
      masteredCount: masteredCount,
      dailyTrend: trend
    )
  }

  func computeAnalytics(
    trendDays: Int = 30,
    heatmapSpan: HeatmapSpan = .halfYear,
    heatmapMetric: HeatmapMetricKind = .totalActivity,
    now: Date = .now
  ) -> LearningAnalyticsSnapshot {
    let vocabs = vocabularyRepository.fetchAllVocabularies()
    let captures = (try? context.fetch(FetchDescriptor<Capture>())) ?? []
    let logs = (try? context.fetch(FetchDescriptor<ReviewLog>())) ?? []

    let vocabRecords = vocabs.map {
      VocabularyAnalyticsRecord(
        createdAt: $0.createdAt,
        updatedAt: $0.updatedAt,
        dueAt: $0.dueAt,
        fsrsState: $0.resolvedFSRSState,
        stability: $0.stability,
        matchStatus: $0.resolvedMatchStatus,
        lexiconTags: $0.lexiconTags
      )
    }
    let captureRecords = captures.map {
      CaptureAnalyticsRecord(
        capturedAt: $0.capturedAt,
        contextStatus: $0.resolvedContextStatus,
        sourceAppName: $0.sourceAppName,
        sourceAppBundleId: $0.sourceAppBundleId
      )
    }
    let logRecords = logs.map {
      ReviewLogAnalyticsRecord(
        reviewedAt: $0.reviewedAt,
        rating: $0.resolvedRating,
        durationMs: $0.durationMs
      )
    }

    return LearningAnalyticsEngine.compute(
      vocabularies: vocabRecords,
      captures: captureRecords,
      reviewLogs: logRecords,
      studySessions: studySessionsProvider(),
      trendDays: trendDays,
      heatmapSpan: heatmapSpan,
      heatmapMetric: heatmapMetric,
      now: now
    )
  }

  func computeSourceAndTagInsights(for day: Date, calendar: Calendar = .current) -> SourceAndTagInsights {
    let vocabs = vocabularyRepository.fetchAllVocabularies().filter {
      vocabularyRepository.isVocabulary($0, activeOn: day, calendar: calendar)
    }
    let captures = ((try? context.fetch(FetchDescriptor<Capture>())) ?? [])
      .filter { calendar.isDate($0.capturedAt, inSameDayAs: day) }

    let vocabRecords = vocabs.map {
      VocabularyAnalyticsRecord(
        createdAt: $0.createdAt,
        updatedAt: $0.updatedAt,
        dueAt: $0.dueAt,
        fsrsState: $0.resolvedFSRSState,
        stability: $0.stability,
        matchStatus: $0.resolvedMatchStatus,
        lexiconTags: $0.lexiconTags
      )
    }
    let captureRecords = captures.map {
      CaptureAnalyticsRecord(
        capturedAt: $0.capturedAt,
        contextStatus: $0.resolvedContextStatus,
        sourceAppName: $0.sourceAppName,
        sourceAppBundleId: $0.sourceAppBundleId
      )
    }

    return LearningAnalyticsEngine.computeSourceAndTagInsights(
      vocabularies: vocabRecords,
      captures: captureRecords
    )
  }
}
