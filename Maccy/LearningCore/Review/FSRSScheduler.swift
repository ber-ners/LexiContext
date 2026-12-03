import Foundation

/// 复习学习强度：直接映射为 FSRS-5 算法的目标记忆保持率（desiredRetention）。
nonisolated public enum ReviewIntensity: String, CaseIterable, Codable, Sendable, Identifiable {
  case light
  case standard
  case intensive

  public var id: String { rawValue }

  public var displayName: String {
    switch self {
    case .light: return NSLocalizedString("轻量", comment: "")
    case .standard: return NSLocalizedString("标准", comment: "")
    case .intensive: return NSLocalizedString("高强度", comment: "")
    }
  }

  /// 对应的 FSRS-5 目标记忆保持率。
  public var desiredRetention: Double {
    switch self {
    case .light: return 0.85
    case .standard: return 0.90
    case .intensive: return 0.94
    }
  }

  public var summary: String {
    switch self {
    case .light: return NSLocalizedString("目标保持率 85% · 间隔更舒缓，每日复习压力更轻", comment: "")
    case .standard: return NSLocalizedString("目标保持率 90% · FSRS-5 经典均衡调度（推荐）", comment: "")
    case .intensive: return NSLocalizedString("目标保持率 94% · 间隔更紧凑，考前或高频强化", comment: "")
    }
  }
}

nonisolated public struct FSRSParameters: Sendable, Equatable {
  /// 标准 FSRS-5 默认 19 维权重参数。
  public let weights: [Double]
  public let desiredRetention: Double
  public let maximumIntervalDays: Int

  public init(
    weights: [Double] = [
      0.40255, 1.18385, 3.173, 15.69105,
      7.1949, 0.5345, 1.4604, 0.0046,
      1.54575, 0.1192, 1.01925, 1.9395,
      0.11, 0.29605, 2.2698, 0.2315,
      2.9898, 0.51655, 0.6621
    ],
    desiredRetention: Double = 0.90,
    maximumIntervalDays: Int = 36_500
  ) {
    self.weights = weights
    self.desiredRetention = min(0.99, max(0.70, desiredRetention))
    self.maximumIntervalDays = max(1, maximumIntervalDays)
  }

  public init(intensity: ReviewIntensity) {
    self.init(desiredRetention: intensity.desiredRetention)
  }

  public static let `default` = FSRSParameters()
}

nonisolated public struct FSRSCardState: Sendable, Equatable {
  public var state: FSRSState
  public var stability: Double
  public var difficulty: Double
  public var elapsedDays: Int
  public var scheduledDays: Int
  public var reps: Int
  public var lapses: Int
  public var lastReviewAt: Date?
  public var dueAt: Date

  public init(
    state: FSRSState = .new,
    stability: Double = 0,
    difficulty: Double = 0,
    elapsedDays: Int = 0,
    scheduledDays: Int = 0,
    reps: Int = 0,
    lapses: Int = 0,
    lastReviewAt: Date? = nil,
    dueAt: Date = .now
  ) {
    self.state = state
    self.stability = stability
    self.difficulty = difficulty
    self.elapsedDays = elapsedDays
    self.scheduledDays = scheduledDays
    self.reps = reps
    self.lapses = lapses
    self.lastReviewAt = lastReviewAt
    self.dueAt = dueAt
  }
}

nonisolated public struct FSRSSchedulingResult: Sendable, Equatable {
  public let card: FSRSCardState
  public let intervalDescription: String

  public init(card: FSRSCardState, intervalDescription: String) {
    self.card = card
    self.intervalDescription = intervalDescription
  }
}

/// 纯 Swift 实现的 FSRS-4.5 / FSRS-5 间隔重复调度算法。
nonisolated public struct FSRSScheduler: Sendable {
  public let parameters: FSRSParameters
  /// 用于按自然日计算 elapsedDays；注入固定时区后可在任意机器上复现 DST 边界行为。
  public let calendar: Calendar

  private static let decay: Double = -0.5
  private static let factor: Double = 19.0 / 81.0

  public init(parameters: FSRSParameters = .default, calendar: Calendar = .current) {
    self.parameters = parameters
    self.calendar = calendar
  }

  /// 计算当前时刻的记忆可提取概率 R(t, S) = (1 + factor * t / S)^decay。
  public func retrievability(elapsedDays: Double, stability: Double) -> Double {
    guard stability > 0 else { return 0 }
    return pow(1.0 + Self.factor * max(0, elapsedDays) / stability, Self.decay)
  }

  /// 预览 4 档评分（Again / Hard / Good / Easy）的下次复习状态与间隔文案。
  public func previewAllRatings(for card: FSRSCardState, at now: Date = .now) -> [FSRSRating: FSRSSchedulingResult] {
    var previews: [FSRSRating: FSRSSchedulingResult] = [:]
    for rating in FSRSRating.allCases {
      previews[rating] = schedule(card: card, rating: rating, at: now)
    }
    return previews
  }

  /// 执行一次评分转移，返回更新后的 `FSRSCardState` 与人类可读间隔描述。
  public func schedule(card: FSRSCardState, rating: FSRSRating, at now: Date = .now) -> FSRSSchedulingResult {
    let elapsedDays: Int
    if let lastReview = card.lastReviewAt, card.state != .new {
      let startOfLast = calendar.startOfDay(for: lastReview)
      let startOfNow = calendar.startOfDay(for: now)
      let dayDiff = calendar.dateComponents([.day], from: startOfLast, to: startOfNow).day ?? 0
      elapsedDays = max(0, dayDiff)
    } else {
      elapsedDays = 0
    }

    var next = card
    next.elapsedDays = elapsedDays
    next.lastReviewAt = now
    next.reps += 1

    switch card.state {
    case .new:
      let s = initialStability(for: rating)
      let d = initialDifficulty(for: rating)
      next.stability = s
      next.difficulty = d

      switch rating {
      case .again:
        next.state = .learning
        next.lapses += 1
        next.scheduledDays = 0
        next.dueAt = now.addingTimeInterval(60) // 1 分钟
        return FSRSSchedulingResult(card: next, intervalDescription: NSLocalizedString("1 分钟", comment: ""))
      case .hard:
        next.state = .learning
        next.scheduledDays = 0
        next.dueAt = now.addingTimeInterval(5 * 60) // 5 分钟
        return FSRSSchedulingResult(card: next, intervalDescription: NSLocalizedString("5 分钟", comment: ""))
      case .good:
        let days = min(parameters.maximumIntervalDays, max(1, nextIntervalDays(stability: s)))
        next.state = .review
        next.scheduledDays = days
        next.dueAt = now.addingTimeInterval(Double(days) * 86_400)
        return FSRSSchedulingResult(card: next, intervalDescription: Self.formatDays(days))
      case .easy:
        let days = min(parameters.maximumIntervalDays, max(2, nextIntervalDays(stability: s)))
        next.state = .review
        next.scheduledDays = days
        next.dueAt = now.addingTimeInterval(Double(days) * 86_400)
        return FSRSSchedulingResult(card: next, intervalDescription: Self.formatDays(days))
      }

    case .learning, .relearning:
      let baseS = card.stability > 0 ? card.stability : initialStability(for: rating)
      let baseD = card.difficulty > 0 ? card.difficulty : initialDifficulty(for: rating)
      let newD = nextDifficulty(current: baseD, rating: rating)
      let newS = shortTermStability(current: baseS, rating: rating)
      next.difficulty = newD
      next.stability = newS

      switch rating {
      case .again:
        next.state = card.state == .relearning ? .relearning : .learning
        next.lapses += 1
        next.scheduledDays = 0
        next.dueAt = now.addingTimeInterval(5 * 60)
        return FSRSSchedulingResult(card: next, intervalDescription: NSLocalizedString("5 分钟", comment: ""))
      case .hard:
        next.state = card.state == .relearning ? .relearning : .learning
        next.scheduledDays = 0
        next.dueAt = now.addingTimeInterval(10 * 60)
        return FSRSSchedulingResult(card: next, intervalDescription: NSLocalizedString("10 分钟", comment: ""))
      case .good:
        let days = min(parameters.maximumIntervalDays, max(1, nextIntervalDays(stability: newS)))
        next.state = .review
        next.scheduledDays = days
        next.dueAt = now.addingTimeInterval(Double(days) * 86_400)
        return FSRSSchedulingResult(card: next, intervalDescription: Self.formatDays(days))
      case .easy:
        let goodDays = min(parameters.maximumIntervalDays, max(1, nextIntervalDays(stability: newS)))
        let easyDays = min(parameters.maximumIntervalDays, max(goodDays + 1, nextIntervalDays(stability: newS * parameters.weights[16])))
        next.state = .review
        next.scheduledDays = easyDays
        next.dueAt = now.addingTimeInterval(Double(easyDays) * 86_400)
        return FSRSSchedulingResult(card: next, intervalDescription: Self.formatDays(easyDays))
      }

    case .review:
      let s = max(0.1, card.stability)
      let d = clampDifficulty(card.difficulty > 0 ? card.difficulty : 5.0)
      let r = retrievability(elapsedDays: Double(elapsedDays), stability: s)
      let newD = nextDifficulty(current: d, rating: rating)
      next.difficulty = newD

      if rating == .again {
        let forgetS = nextForgetStability(difficulty: d, stability: s, retrievability: r)
        next.stability = forgetS
        next.state = .relearning
        next.lapses += 1
        next.scheduledDays = 0
        next.dueAt = now.addingTimeInterval(10 * 60)
        return FSRSSchedulingResult(card: next, intervalDescription: NSLocalizedString("10 分钟", comment: ""))
      } else {
        let hardS = nextRecallStability(difficulty: d, stability: s, retrievability: r, rating: .hard)
        let goodS = nextRecallStability(difficulty: d, stability: s, retrievability: r, rating: .good)
        let easyS = nextRecallStability(difficulty: d, stability: s, retrievability: r, rating: .easy)

        let hardDays = nextIntervalDays(stability: hardS)
        let goodDays = min(parameters.maximumIntervalDays, max(hardDays, nextIntervalDays(stability: goodS)))
        let easyDays = min(parameters.maximumIntervalDays, max(goodDays + 1, nextIntervalDays(stability: easyS)))

        let finalDays: Int
        switch rating {
        case .hard:
          next.stability = hardS
          finalDays = hardDays
        case .good:
          next.stability = goodS
          finalDays = goodDays
        case .easy:
          next.stability = easyS
          finalDays = easyDays
        case .again:
          finalDays = 0
        }

        next.state = .review
        next.scheduledDays = finalDays
        next.dueAt = now.addingTimeInterval(Double(finalDays) * 86_400)
        return FSRSSchedulingResult(card: next, intervalDescription: Self.formatDays(finalDays))
      }
    }
  }

  // MARK: - Core FSRS Equations

  private func initialStability(for rating: FSRSRating) -> Double {
    max(0.1, parameters.weights[rating.rawValue - 1])
  }

  private func initialDifficulty(for rating: FSRSRating) -> Double {
    let w = parameters.weights
    let raw = w[4] - exp(w[5] * Double(rating.rawValue - 1)) + 1.0
    return clampDifficulty(raw)
  }

  private func nextDifficulty(current d: Double, rating: FSRSRating) -> Double {
    let w = parameters.weights
    let deltaD = -w[6] * Double(rating.rawValue - 3)
    let linearDamped = d + deltaD * (10.0 - d) / 9.0
    let d0Easy = initialDifficulty(for: .easy)
    let meanReverted = w[7] * d0Easy + (1.0 - w[7]) * linearDamped
    return clampDifficulty(meanReverted)
  }

  private func shortTermStability(current s: Double, rating: FSRSRating) -> Double {
    let w = parameters.weights
    let updated = s * exp(w[17] * (Double(rating.rawValue - 3) + w[18]))
    return max(0.1, updated)
  }

  private func nextRecallStability(difficulty d: Double, stability s: Double, retrievability r: Double, rating: FSRSRating) -> Double {
    let w = parameters.weights
    let hardPenalty = rating == .hard ? w[15] : 1.0
    let easyBonus = rating == .easy ? w[16] : 1.0
    let multiplier = 1.0 + exp(w[8])
      * (11.0 - d)
      * pow(s, -w[9])
      * (exp((1.0 - r) * w[10]) - 1.0)
      * hardPenalty
      * easyBonus
    return max(0.1, s * multiplier)
  }

  private func nextForgetStability(difficulty d: Double, stability s: Double, retrievability r: Double) -> Double {
    let w = parameters.weights
    let updated = w[11]
      * pow(d, -w[12])
      * (pow(s + 1.0, w[13]) - 1.0)
      * exp((1.0 - r) * w[14])
    return max(0.1, min(s, updated))
  }

  private func nextIntervalDays(stability s: Double) -> Int {
    let raw = (s / Self.factor) * (pow(parameters.desiredRetention, 1.0 / Self.decay) - 1.0)
    let rounded = Int(round(raw))
    return min(parameters.maximumIntervalDays, max(1, rounded))
  }

  private func clampDifficulty(_ d: Double) -> Double {
    min(10.0, max(1.0, d))
  }

  public static func formatDays(_ days: Int) -> String {
    if days < 1 {
      return NSLocalizedString("< 1 天", comment: "")
    } else if days < 30 {
      return String(format: "%@ 天", String(describing: days))
    } else if days < 365 {
      let months = Double(days) / 30.0
      return String(format: NSLocalizedString("%.1f 个月", comment: ""), months)
    } else {
      let years = Double(days) / 365.0
      return String(format: NSLocalizedString("%.1f 年", comment: ""), years)
    }
  }
}
