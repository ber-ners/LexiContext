import Foundation
import Testing
@testable import LexiContextCore

@Suite("FSRS Scheduler & Cloze Tests")
struct FSRSTests {
  @Test func fsrsAndClozeBaseline() throws {
    let scheduler = FSRSScheduler()
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    let newCard = FSRSCardState(state: .new, dueAt: t0)

    let previews = scheduler.previewAllRatings(for: newCard, at: t0)
    #expect(previews[.again]!.card.state == .learning)
    #expect(previews[.again]!.card.lapses == 1)
    #expect(previews[.good]!.card.state == .review)
    #expect(previews[.easy]!.card.scheduledDays > previews[.good]!.card.scheduledDays)

    let review2 = scheduler.schedule(card: previews[.good]!.card, rating: .good, at: previews[.good]!.card.dueAt)
    #expect(review2.card.stability > previews[.good]!.card.stability)

    let lapsed = scheduler.schedule(card: review2.card, rating: .again, at: review2.card.dueAt)
    #expect(lapsed.card.state == .relearning)
    #expect(lapsed.card.lapses == 1)

    let cloze = ClozeGenerator.makeCloze(
      sentence: "The beauty of cherry blossoms is notoriously ephemeral in spring.",
      surfaceForm: "ephemeral",
      headword: "ephemeral"
    )
    #expect(cloze.target == "ephemeral")
    #expect(ClozeGenerator.evaluateTyping(input: " Ephemeral ", expectedTarget: "ephemeral", headword: "ephemeral") == .exactMatch)

    let inflectedCloze = ClozeGenerator.makeCloze(sentence: "She studied linguistics for five years.", surfaceForm: "", headword: "study")
    #expect(inflectedCloze.target == "studied")
    #expect(ClozeGenerator.evaluateTyping(input: "study", expectedTarget: "studied", headword: "study") == .lemmaMatch)
  }

  // MARK: - 4. Learning Analytics Center & Heatmap Tests


  @Test(arguments: [
    FSRSState.new,
    FSRSState.learning,
    FSRSState.relearning,
    FSRSState.review
  ])
  func stateTransitionsAndMonotonicIntervals(initialState: FSRSState) {
    let scheduler = FSRSScheduler()
    let now = Date(timeIntervalSince1970: 1_750_000_000)
    let baseCard = FSRSCardState(
      state: initialState,
      stability: initialState == .new ? 0 : 4.5,
      difficulty: initialState == .new ? 0 : 5.0,
      elapsedDays: initialState == .new ? 0 : 5,
      scheduledDays: initialState == .new ? 0 : 4,
      reps: initialState == .new ? 0 : 3,
      lapses: initialState == .relearning ? 1 : 0,
      lastReviewAt: initialState == .new ? nil : now.addingTimeInterval(-5 * 86_400),
      dueAt: now
    )

    let again = scheduler.schedule(card: baseCard, rating: .again, at: now)
    let hard = scheduler.schedule(card: baseCard, rating: .hard, at: now)
    let good = scheduler.schedule(card: baseCard, rating: .good, at: now)
    let easy = scheduler.schedule(card: baseCard, rating: .easy, at: now)

    // 状态转移合法性
    #expect(again.card.lapses == baseCard.lapses + 1)
    #expect(again.card.state == (initialState == .review || initialState == .relearning ? .relearning : .learning))
    #expect(good.card.state == .review)
    #expect(easy.card.state == .review)
    if initialState == .review {
      #expect(hard.card.state == .review)
      // review 状态下 hard <= good < easy
      #expect(hard.card.scheduledDays <= good.card.scheduledDays)
      #expect(good.card.scheduledDays < easy.card.scheduledDays)
      #expect(hard.card.stability <= good.card.stability)
      #expect(good.card.stability < easy.card.stability)
    } else {
      #expect(hard.card.state == (initialState == .relearning ? .relearning : .learning))
      #expect(good.card.scheduledDays >= 1)
      #expect(easy.card.scheduledDays > good.card.scheduledDays)
    }
  }

  @Test
  func maximumIntervalDaysCapIsEnforced() {
    let params = FSRSParameters(maximumIntervalDays: 10)
    let scheduler = FSRSScheduler(parameters: params)
    let now = Date(timeIntervalSince1970: 1_750_000_000)
    let matureCard = FSRSCardState(
      state: .review,
      stability: 200.0,
      difficulty: 3.0,
      elapsedDays: 60,
      scheduledDays: 60,
      reps: 12,
      lapses: 0,
      lastReviewAt: now.addingTimeInterval(-60 * 86_400),
      dueAt: now
    )
    for rating in [FSRSRating.hard, .good, .easy] {
      let result = scheduler.schedule(card: matureCard, rating: rating, at: now)
      #expect(result.card.scheduledDays <= 10)
    }
  }

  @Test
  func elapsedDaysUsesCalendarDayDifferenceAcrossMidnight() throws {
    let calendar = Calendar.current
    var comps = DateComponents(year: 2026, month: 6, day: 15, hour: 23, minute: 50, second: 0)
    let lateNight = try #require(calendar.date(from: comps))
    comps.day = 16
    comps.hour = 0
    comps.minute = 10
    let earlyNextDay = try #require(calendar.date(from: comps))

    let scheduler = FSRSScheduler()
    let card = FSRSCardState(
      state: .review,
      stability: 3.0,
      difficulty: 5.0,
      elapsedDays: 0,
      scheduledDays: 1,
      reps: 1,
      lapses: 0,
      lastReviewAt: lateNight,
      dueAt: earlyNextDay
    )
    let result = scheduler.schedule(card: card, rating: .good, at: earlyNextDay)
    #expect(result.card.elapsedDays == 1)
  }

  /// 冻结的 FSRS-5 回归向量：参数、起始时间与评分序列固定后，状态与间隔必须逐项复现。
  /// 版本标签随算法或参数变更一起提升，避免误把有意调整当成回归。
  private struct FSRSReferenceVector: Sendable {
    let version: String
    let rating: FSRSRating
    let state: FSRSState
    let stability: Double
    let difficulty: Double
    let scheduledDays: Int
    let elapsedDays: Int
    let reps: Int
    let lapses: Int
    let intervalDescription: String
  }

  @Test
  func fsrsVersionedReferenceVectors() {
    let version = "fsrs5-regression-v1"
    let vectors: [FSRSReferenceVector] = [
      .init(version: version, rating: .good, state: .review, stability: 3.173, difficulty: 5.282434422, scheduledDays: 3, elapsedDays: 0, reps: 1, lapses: 0, intervalDescription: "3 天"),
      .init(version: version, rating: .good, state: .review, stability: 10.738925846, difficulty: 5.272967931, scheduledDays: 11, elapsedDays: 3, reps: 2, lapses: 0, intervalDescription: "11 天"),
      .init(version: version, rating: .good, state: .review, stability: 34.577623501, difficulty: 5.263544986, scheduledDays: 35, elapsedDays: 11, reps: 3, lapses: 0, intervalDescription: "1.2 个月"),
      .init(version: version, rating: .hard, state: .review, stability: 49.896138085, difficulty: 6.019198737, scheduledDays: 50, elapsedDays: 35, reps: 4, lapses: 0, intervalDescription: "1.7 个月"),
      .init(version: version, rating: .good, state: .review, stability: 128.542882816, difficulty: 6.006343130, scheduledDays: 129, elapsedDays: 50, reps: 5, lapses: 0, intervalDescription: "4.3 个月"),
      .init(version: version, rating: .easy, state: .review, stability: 671.804065869, difficulty: 5.348490243, scheduledDays: 672, elapsedDays: 129, reps: 6, lapses: 0, intervalDescription: "1.8 年"),
      .init(version: version, rating: .again, state: .relearning, stability: 11.887860450, difficulty: 6.841345840, scheduledDays: 0, elapsedDays: 672, reps: 7, lapses: 1, intervalDescription: "10 分钟"),
      .init(version: version, rating: .good, state: .review, stability: 16.735387746, difficulty: 6.824708356, scheduledDays: 17, elapsedDays: 0, reps: 8, lapses: 1, intervalDescription: "17 天")
    ]

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let scheduler = FSRSScheduler(calendar: calendar)
    var card = FSRSCardState(state: .new, dueAt: Date(timeIntervalSince1970: 1_700_000_000))
    var now = card.dueAt

    for vector in vectors {
      #expect(vector.version == version)
      let result = scheduler.schedule(card: card, rating: vector.rating, at: now)
      let next = result.card
      #expect(next.state == vector.state)
      #expect(abs(next.stability - vector.stability) < 1e-6)
      #expect(abs(next.difficulty - vector.difficulty) < 1e-6)
      #expect(next.scheduledDays == vector.scheduledDays)
      #expect(next.elapsedDays == vector.elapsedDays)
      #expect(next.reps == vector.reps)
      #expect(next.lapses == vector.lapses)
      #expect(result.intervalDescription == vector.intervalDescription)
      card = next
      now = next.dueAt
    }
  }

  @Test
  func injectedCalendarRespectsDSTAndTimezoneBoundary() {
    // 同一对绝对时间：纽约落在两个自然日，UTC 仍在同一天。
    let last = Date(timeIntervalSince1970: 1_772_935_200)  // 2026-03-08 02:00 UTC / 03-07 21:00 EST
    let current = Date(timeIntervalSince1970: 1_772_951_400) // 2026-03-08 06:30 UTC / 03-08 01:30 EST
    let card = FSRSCardState(
      state: .review, stability: 5, difficulty: 5, elapsedDays: 0,
      scheduledDays: 1, reps: 2, lapses: 0, lastReviewAt: last, dueAt: current
    )

    func elapsedDays(in zoneID: String) -> Int {
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = TimeZone(identifier: zoneID)!
      return FSRSScheduler(calendar: calendar).schedule(card: card, rating: .good, at: current).card.elapsedDays
    }

    #expect(elapsedDays(in: "America/New_York") == 1)
    #expect(elapsedDays(in: "UTC") == 0)

    // 春季跳表：墙钟只过了 13 小时，但自然日仍相差 1 天。
    var newYork = Calendar(identifier: .gregorian)
    newYork.timeZone = TimeZone(identifier: "America/New_York")!
    let beforeSpringForward = newYork.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 23, minute: 30))!
    let afterSpringForward = newYork.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12, minute: 30))!
    let springCard = FSRSCardState(
      state: .review, stability: 5, difficulty: 5, reps: 2,
      lastReviewAt: beforeSpringForward, dueAt: afterSpringForward
    )
    let springResult = FSRSScheduler(calendar: newYork).schedule(card: springCard, rating: .good, at: afterSpringForward)
    #expect(springResult.card.elapsedDays == 1)
    #expect(afterSpringForward.timeIntervalSince(beforeSpringForward) < 14 * 3_600)
  }

  @Test
  func reviewIntensityControlsIntervalLength() {
    let now = Date(timeIntervalSince1970: 1_770_000_000)
    let card = FSRSCardState(
      state: .review,
      stability: 12.0,
      difficulty: 5.0,
      elapsedDays: 10,
      scheduledDays: 10,
      reps: 4,
      lapses: 0,
      lastReviewAt: now.addingTimeInterval(-10 * 86_400),
      dueAt: now
    )

    let lightDays = FSRSScheduler(parameters: FSRSParameters(intensity: .light)).schedule(card: card, rating: .good, at: now).card.scheduledDays
    let standardDays = FSRSScheduler(parameters: FSRSParameters(intensity: .standard)).schedule(card: card, rating: .good, at: now).card.scheduledDays
    let intensiveDays = FSRSScheduler(parameters: FSRSParameters(intensity: .intensive)).schedule(card: card, rating: .good, at: now).card.scheduledDays

    #expect(lightDays > standardDays)
    #expect(standardDays > intensiveDays)
  }
}
