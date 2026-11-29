import Foundation
import SwiftData

/// FSRS 复习队列与评分提交领域服务。
@MainActor
final class ReviewService {
  private let context: ModelContext
  private let scheduler: FSRSScheduler
  private let save: () -> Void
  private let onReviewDurationCredited: (Int) -> Void

  init(
    context: ModelContext,
    scheduler: FSRSScheduler = FSRSScheduler(),
    save: @escaping () -> Void,
    onReviewDurationCredited: @escaping (Int) -> Void = { StudyTimeTracker.shared.creditSubmittedReview(durationMs: $0) }
  ) {
    self.context = context
    self.scheduler = scheduler
    self.save = save
    self.onReviewDurationCredited = onReviewDurationCredited
  }

  func fetchDueVocabularyCount(now: Date = .now) -> Int {
    let descriptor = FetchDescriptor<Vocabulary>(
      predicate: #Predicate { $0.dueAt <= now }
    )
    return (try? context.fetchCount(descriptor)) ?? 0
  }

  func fetchDueReviewQueue(dailyNewLimit: Int, dailyReviewLimit: Int, now: Date = .now) -> [Vocabulary] {
    let calendar = Calendar.current
    let todayStart = calendar.startOfDay(for: now)
    let todayLogsDescriptor = FetchDescriptor<ReviewLog>(
      predicate: #Predicate { $0.reviewedAt >= todayStart }
    )
    let todayLogs = (try? context.fetch(todayLogsDescriptor)) ?? []

    let completedNewVocabIds = Set(
      todayLogs.filter { $0.stabilityBefore == 0 }.compactMap { $0.vocabulary?.id }
    )
    let completedReviewCount = todayLogs.filter { $0.stabilityBefore > 0 }.count

    let remainingNewQuota = max(0, dailyNewLimit - completedNewVocabIds.count)
    let remainingReviewQuota = max(0, dailyReviewLimit - completedReviewCount)

    let dueDescriptor = FetchDescriptor<Vocabulary>(
      predicate: #Predicate { $0.dueAt <= now },
      sortBy: [SortDescriptor(\.dueAt, order: .forward)]
    )
    let allDue = (try? context.fetch(dueDescriptor)) ?? []

    let newCards = allDue.filter { $0.resolvedFSRSState == .new }.prefix(remainingNewQuota)
    let reviewCards = allDue.filter { $0.resolvedFSRSState != .new }.prefix(remainingReviewQuota)

    return Array(reviewCards) + Array(newCards)
  }

  func submitReview(
    vocabulary: Vocabulary,
    rating: FSRSRating,
    reviewMode: ReviewMode,
    contextCaptureId: UUID?,
    durationMs: Int,
    at now: Date = .now
  ) {
    let beforeState = FSRSCardState(
      state: vocabulary.resolvedFSRSState,
      stability: vocabulary.stability,
      difficulty: vocabulary.difficulty,
      elapsedDays: vocabulary.elapsedDays,
      scheduledDays: vocabulary.scheduledDays,
      reps: vocabulary.reps,
      lapses: vocabulary.lapses,
      lastReviewAt: vocabulary.lastReviewAt,
      dueAt: vocabulary.dueAt
    )

    let result = scheduler.schedule(card: beforeState, rating: rating, at: now)
    let after = result.card

    let log = ReviewLog(
      reviewedAt: now,
      rating: rating,
      reviewMode: reviewMode,
      contextCaptureId: contextCaptureId,
      stabilityBefore: beforeState.stability,
      stabilityAfter: after.stability,
      difficultyBefore: beforeState.difficulty,
      difficultyAfter: after.difficulty,
      scheduledDays: after.scheduledDays,
      durationMs: durationMs,
      vocabulary: vocabulary
    )

    vocabulary.resolvedFSRSState = after.state
    vocabulary.stability = after.stability
    vocabulary.difficulty = after.difficulty
    vocabulary.elapsedDays = after.elapsedDays
    vocabulary.scheduledDays = after.scheduledDays
    vocabulary.reps = after.reps
    vocabulary.lapses = after.lapses
    vocabulary.lastReviewAt = after.lastReviewAt
    vocabulary.dueAt = after.dueAt
    vocabulary.updatedAt = now

    context.insert(log)
    vocabulary.reviewLogs.append(log)
    save()
    onReviewDurationCredited(durationMs)
  }

  func markAsMastered(_ vocabulary: Vocabulary, at now: Date = .now) {
    let stabilityBefore = vocabulary.stability
    let difficultyBefore = vocabulary.difficulty
    let targetStability = max(30.0, stabilityBefore)
    let scheduledDays = 30
    let dueAt = Calendar.current.date(byAdding: .day, value: scheduledDays, to: now)
      ?? now.addingTimeInterval(Double(scheduledDays) * 86_400)

    let log = ReviewLog(
      reviewedAt: now,
      rating: .easy,
      reviewMode: .contextRecall,
      contextCaptureId: vocabulary.primaryCapture?.id,
      stabilityBefore: stabilityBefore,
      stabilityAfter: targetStability,
      difficultyBefore: difficultyBefore,
      difficultyAfter: difficultyBefore,
      scheduledDays: scheduledDays,
      durationMs: 0,
      vocabulary: vocabulary
    )

    vocabulary.resolvedFSRSState = .review
    vocabulary.stability = targetStability
    vocabulary.scheduledDays = scheduledDays
    vocabulary.reps += 1
    vocabulary.lastReviewAt = now
    vocabulary.dueAt = dueAt
    vocabulary.updatedAt = now

    context.insert(log)
    vocabulary.reviewLogs.append(log)
    save()
  }
}
