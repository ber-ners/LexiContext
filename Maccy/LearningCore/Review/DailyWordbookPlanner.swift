import Foundation
import NaturalLanguage

/// 昨日剪贴板锚点：用于驱动今日词书的关联出词。
nonisolated public struct WordbookAnchor: Sendable, Hashable, Codable {
  public let normalizedWord: String
  public let displayWord: String
  public let contextSentences: [String]

  public init(normalizedWord: String, displayWord: String, contextSentences: [String] = []) {
    self.normalizedWord = normalizedWord.lowercased()
    self.displayWord = displayWord
    self.contextSentences = contextSentences
  }
}

/// 词书每日选词的关联原因（用于在复习卡片上展示极简来源标签）。
nonisolated public enum WordbookPickReason: Sendable, Hashable, Codable {
  case sentenceCooccurrence(anchorWord: String)
  case wordFamily(anchorWord: String)
  case semanticRelated(anchorWord: String)
  case sequentialFill

  public var shortBadgeText: String {
    switch self {
    case .sentenceCooccurrence:
      return "昨句共现"
    case .wordFamily(let anchorWord):
      return "同族 · \(anchorWord)"
    case .semanticRelated(let anchorWord):
      return "关联 · \(anchorWord)"
    case .sequentialFill:
      return "词书顺序"
    }
  }

  public var isAnchorLinked: Bool {
    switch self {
    case .sequentialFill:
      return false
    case .sentenceCooccurrence, .wordFamily, .semanticRelated:
      return true
    }
  }
}

/// 今日词书计划中的单个待背词条。
nonisolated public struct PlannedWordbookItem: Sendable, Identifiable, Hashable, Codable {
  public var id: String { entry.normalizedWord }
  public let entry: LexiconEntry
  public let sourceName: String
  public let reason: WordbookPickReason

  public init(entry: LexiconEntry, sourceName: String, reason: WordbookPickReason) {
    self.entry = entry
    self.sourceName = sourceName
    self.reason = reason
  }
}

/// 当日已锁定的词书背诵清单快照（按自然日缓存，避免重复打开界面时词表跳动）。
nonisolated public struct DailyWordbookPlanSnapshot: Sendable, Hashable, Codable {
  public let dayKey: String
  public let sourceId: UUID
  public let dailyLimit: Int
  public let anchorSignature: String
  public let items: [PlannedWordbookItem]

  public init(
    dayKey: String,
    sourceId: UUID,
    dailyLimit: Int,
    anchorSignature: String,
    items: [PlannedWordbookItem]
  ) {
    self.dayKey = dayKey
    self.sourceId = sourceId
    self.dailyLimit = dailyLimit
    self.anchorSignature = anchorSignature
    self.items = items
  }
}

/// 语义近邻检索协议（默认使用 macOS 原生离线 `NLEmbedding`，单元测试可注入确定性实现）。
nonisolated public protocol WordSemanticNeighborProvider: Sendable {
  func neighbors(for normalizedWord: String, maxCount: Int) -> [(word: String, distance: Double)]
}

/// 基于 Apple `NaturalLanguage` 框架的离线英文词向量近邻检索。
nonisolated public struct AppleNLEmbeddingNeighborProvider: WordSemanticNeighborProvider {
  public init() {}

  public func neighbors(for normalizedWord: String, maxCount: Int) -> [(word: String, distance: Double)] {
    guard maxCount > 0, let embedding = NLEmbedding.wordEmbedding(for: .english) else {
      return []
    }
    let rawNeighbors = embedding.neighbors(
      for: normalizedWord.lowercased(),
      maximumCount: maxCount,
      distanceType: .cosine
    )
    return rawNeighbors.map { ($0.0.lowercased(), $0.1) }
  }
}

/// 每日词书选词引擎：以昨日剪贴板捕获词与原句为锚点，按「昨句共现 → 同词族/词根 → 离线语义近邻 → 词书顺序补位」生成每日词书清单。
nonisolated public enum DailyWordbookPlanner {
  private static let derivationalSuffixes: [String] = [
    "ization", "isation", "ational", "fulness", "ousness", "iveness",
    "ication", "ability", "ibility", "ically",
    "ation", "ition", "ment", "ness", "able", "ible", "ious", "eous",
    "ally", "ance", "ence", "ancy", "ency", "ship", "hood", "less",
    "ward", "wise", "ized", "ised", "izing", "ising", "ying",
    "ing", "ied", "ies", "ion", "ity", "ive", "ous", "ful", "ize", "ise",
    "ist", "ism", "ant", "ent", "ary", "ory", "ate", "ify",
    "ed", "er", "or", "ly", "al", "ic", "es", "s"
  ]

  public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
    let comps = calendar.dateComponents([.year, .month, .day], from: date)
    let y = comps.year ?? 1970
    let m = comps.month ?? 1
    let d = comps.day ?? 1
    return String(format: "%04d-%02d-%02d", y, m, d)
  }

  public static func anchorSignature(for anchors: [WordbookAnchor]) -> String {
    anchors
      .map(\.normalizedWord)
      .sorted()
      .joined(separator: ",")
  }

  public static func buildDailyPlan(
    candidates: [LexiconEntry],
    sourceName: String,
    anchors: [WordbookAnchor],
    excludingNormalizedWords: Set<String>,
    dailyLimit: Int,
    semanticProvider: (any WordSemanticNeighborProvider)? = AppleNLEmbeddingNeighborProvider()
  ) -> [PlannedWordbookItem] {
    guard dailyLimit > 0, !candidates.isEmpty else { return [] }

    // 1. 过滤已学词并按词书原序去重
    var seenKeys = Set<String>()
    var unlearned: [LexiconEntry] = []
    unlearned.reserveCapacity(candidates.count)
    for entry in candidates {
      let key = entry.normalizedWord.lowercased()
      guard !key.isEmpty, !excludingNormalizedWords.contains(key), seenKeys.insert(key).inserted else {
        continue
      }
      unlearned.append(entry)
    }
    guard !unlearned.isEmpty else { return [] }

    let targetCount = min(dailyLimit, unlearned.count)
    var unlearnedByWord: [String: LexiconEntry] = [:]
    var unlearnedByLemma: [String: LexiconEntry] = [:]
    unlearnedByWord.reserveCapacity(unlearned.count)
    for entry in unlearned {
      let key = entry.normalizedWord.lowercased()
      unlearnedByWord[key] = entry
      if let lemma = entry.lemma?.lowercased(), !lemma.isEmpty, unlearnedByLemma[lemma] == nil {
        unlearnedByLemma[lemma] = entry
      }
    }

    var pickedKeys = Set<String>()
    var result: [PlannedWordbookItem] = []
    result.reserveCapacity(targetCount)

    func tryPick(_ entry: LexiconEntry, reason: WordbookPickReason) -> Bool {
      guard result.count < targetCount else { return false }
      let key = entry.normalizedWord.lowercased()
      guard pickedKeys.insert(key).inserted else { return false }
      result.append(PlannedWordbookItem(entry: entry, sourceName: sourceName, reason: reason))
      return true
    }

    let anchorSet = Set(anchors.map(\.normalizedWord))

    // 2. Tier 1：昨日原句共现词
    if !anchors.isEmpty && result.count < targetCount {
      for anchor in anchors {
        guard result.count < targetCount else { break }
        for sentence in anchor.contextSentences {
          let tokens = extractEnglishTokens(from: sentence)
          for token in tokens {
            guard token != anchor.normalizedWord, !anchorSet.contains(token) else { continue }
            if let matched = unlearnedByWord[token] ?? unlearnedByLemma[token] {
              _ = tryPick(matched, reason: .sentenceCooccurrence(anchorWord: anchor.displayWord))
              if result.count >= targetCount { break }
            } else {
              // 简单屈折还原兜底（复数/过去式/进行时）
              for fallback in simpleInflectionCandidates(for: token) {
                if let matched = unlearnedByWord[fallback] ?? unlearnedByLemma[fallback] {
                  _ = tryPick(matched, reason: .sentenceCooccurrence(anchorWord: anchor.displayWord))
                  break
                }
              }
              if result.count >= targetCount { break }
            }
          }
          if result.count >= targetCount { break }
        }
      }
    }

    // 3. Tier 2：同词族 / 词根派生词
    if !anchors.isEmpty && result.count < targetCount {
      let anchorStems: [(anchor: WordbookAnchor, stem: String)] = anchors.compactMap { anchor in
        let stem = extractStem(anchor.normalizedWord)
        return stem.count >= 4 ? (anchor, stem) : nil
      }

      if !anchorStems.isEmpty {
        // 为每个锚点收集同族候选词，按轮询方式均衡挑选
        var familyBuckets: [[(LexiconEntry, String)]] = Array(repeating: [], count: anchorStems.count)
        for entry in unlearned {
          let key = entry.normalizedWord.lowercased()
          guard !pickedKeys.contains(key) else { continue }
          let entryStem = extractStem(key)
          for (idx, item) in anchorStems.enumerated() {
            if isSameWordFamily(
              wordA: key,
              stemA: entryStem,
              wordB: item.anchor.normalizedWord,
              stemB: item.stem
            ) {
              familyBuckets[idx].append((entry, item.anchor.displayWord))
              break
            }
          }
        }

        var cursor = 0
        var progressed = true
        while result.count < targetCount && progressed {
          progressed = false
          for bucketIndex in familyBuckets.indices {
            if cursor < familyBuckets[bucketIndex].count {
              let (entry, anchorDisplay) = familyBuckets[bucketIndex][cursor]
              _ = tryPick(entry, reason: .wordFamily(anchorWord: anchorDisplay))
              progressed = true
              if result.count >= targetCount { break }
            }
          }
          cursor += 1
        }
      }
    }

    // 4. Tier 3：离线语义近邻（NLEmbedding，跨锚点轮询保持主题多样性）
    if !anchors.isEmpty && result.count < targetCount, let semanticProvider {
      let maxDistance = 1.05
      let maxNeighborsPerAnchor = 160
      var semanticBuckets: [[(entry: LexiconEntry, anchorDisplay: String, distance: Double)]] = []
      semanticBuckets.reserveCapacity(anchors.count)

      for anchor in anchors.prefix(30) {
        let neighbors = semanticProvider.neighbors(for: anchor.normalizedWord, maxCount: maxNeighborsPerAnchor)
        var bucket: [(entry: LexiconEntry, anchorDisplay: String, distance: Double)] = []
        for (neighborWord, distance) in neighbors {
          guard distance <= maxDistance else { continue }
          if let matched = unlearnedByWord[neighborWord] ?? unlearnedByLemma[neighborWord],
             !pickedKeys.contains(matched.normalizedWord.lowercased()) {
            bucket.append((matched, anchor.displayWord, distance))
          }
        }
        if !bucket.isEmpty {
          bucket.sort { $0.distance < $1.distance }
          semanticBuckets.append(bucket)
        }
      }

      var cursor = 0
      var progressed = true
      while result.count < targetCount && progressed {
        progressed = false
        for bucket in semanticBuckets {
          if cursor < bucket.count {
            let item = bucket[cursor]
            _ = tryPick(item.entry, reason: .semanticRelated(anchorWord: item.anchorDisplay))
            progressed = true
            if result.count >= targetCount { break }
          }
        }
        cursor += 1
      }
    }

    // 5. Tier 4：词书原序补位
    if result.count < targetCount {
      for entry in unlearned {
        guard result.count < targetCount else { break }
        _ = tryPick(entry, reason: .sequentialFill)
      }
    }

    return result
  }

  // MARK: - Helpers

  nonisolated static func extractEnglishTokens(from sentence: String) -> [String] {
    var tokens: [String] = []
    var current = ""
    for scalar in sentence.unicodeScalars {
      if (scalar.value >= 65 && scalar.value <= 90) || (scalar.value >= 97 && scalar.value <= 122) {
        current.unicodeScalars.append(scalar)
      } else if !current.isEmpty {
        if current.count >= 3 {
          tokens.append(current.lowercased())
        }
        current.removeAll(keepingCapacity: true)
      }
    }
    if current.count >= 3 {
      tokens.append(current.lowercased())
    }
    return tokens
  }

  nonisolated static func simpleInflectionCandidates(for token: String) -> [String] {
    var results: [String] = []
    if token.hasSuffix("ies") && token.count > 4 {
      results.append(String(token.dropLast(3)) + "y")
    }
    if token.hasSuffix("ied") && token.count > 4 {
      results.append(String(token.dropLast(3)) + "y")
    }
    if token.hasSuffix("ing") && token.count > 5 {
      let base = String(token.dropLast(3))
      results.append(base)
      results.append(base + "e")
    }
    if token.hasSuffix("ed") && token.count > 4 {
      let base = String(token.dropLast(2))
      results.append(base)
      results.append(base + "e")
    }
    if token.hasSuffix("es") && token.count > 4 {
      results.append(String(token.dropLast(2)))
    }
    if token.hasSuffix("s") && token.count > 3 {
      results.append(String(token.dropLast(1)))
    }
    return results
  }

  nonisolated static func extractStem(_ word: String) -> String {
    let lower = word.lowercased()
    for suffix in derivationalSuffixes {
      if lower.hasSuffix(suffix) {
        let candidate = String(lower.dropLast(suffix.count))
        if candidate.count >= 4 {
          return candidate
        }
      }
    }
    return lower
  }

  nonisolated static func isSameWordFamily(
    wordA: String,
    stemA: String,
    wordB: String,
    stemB: String
  ) -> Bool {
    guard wordA != wordB else { return false }
    if stemA.count >= 4 && stemA == stemB {
      return true
    }
    let minLen = min(wordA.count, wordB.count)
    guard minLen >= 5 else { return false }
    let commonPrefix = sharedPrefixLength(wordA, wordB)
    return commonPrefix >= 5 && Double(commonPrefix) / Double(minLen) >= 0.72
  }

  nonisolated private static func sharedPrefixLength(_ a: String, _ b: String) -> Int {
    var count = 0
    for (ca, cb) in zip(a, b) {
      if ca == cb {
        count += 1
      } else {
        break
      }
    }
    return count
  }
}
