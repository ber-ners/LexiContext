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
}
