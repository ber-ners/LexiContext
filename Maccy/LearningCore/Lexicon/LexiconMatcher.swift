import Foundation
import NaturalLanguage

/// 本地词库多级自动对应引擎（支持词库优先级、词形精确匹配、NLTagger 词元匹配、屈折词尾回退）。
nonisolated public struct LexiconMatcher: Sendable {
  public let store: LexiconStore

  public init(store: LexiconStore) {
    self.store = store
  }

  /// 按词库优先级执行多级对应匹配：
  /// 1. `surfaceForm` 忽略大小写精确匹配
  /// 2. `NLTagger` 提取的 `lemma` 精确匹配
  /// 3. 常见英语屈折词尾规则回退并查表校验
  public func match(
    surfaceForm: String,
    lemma: String? = nil,
    contextSentence: String? = nil,
    sources: [LexiconSourceDescriptor]
  ) async throws -> LexiconMatchResult? {
    let enabledSources = sources
      .filter(\.isEnabled)
      .sorted { $0.priority < $1.priority }

    guard !enabledSources.isEmpty else { return nil }

    let normalizedSurface = LexiconImporter.normalizeKey(surfaceForm)
    guard !normalizedSurface.isEmpty else { return nil }

    let resolvedLemma = (lemma.map(LexiconImporter.normalizeKey))
      ?? Self.extractLemma(for: normalizedSurface, in: contextSentence)

    let inflectionCandidates = Self.inflectionCandidates(for: normalizedSurface)
    let sourceIds = enabledSources.map(\.id)

    func firstPriorityEntry(
      in lookups: [LexiconBatchLookup],
      for word: String
    ) -> (source: LexiconSourceDescriptor, entry: LexiconEntry)? {
      let key = word.lowercased()
      // 先按查询词建立「词库 -> 条目」索引，避免对每个词库再线性扫描整批结果。
      let bySource = Dictionary(
        lookups.filter { $0.queryValue == key }.map { ($0.sourceId, $0.entry) },
        uniquingKeysWith: { first, _ in first }
      )
      for source in enabledSources {
        if let entry = bySource[source.id] {
          return (source, entry)
        }
      }
      return nil
    }

    // Tier 1 先行：常见精确命中只付一次批量往返，不无谓查询 lemma 与屈折候选。
    let surfaceLookups = try await store.findExactBatch(normalizedWords: [normalizedSurface], sourceIds: sourceIds)
    if let hit = firstPriorityEntry(in: surfaceLookups, for: normalizedSurface) {
      return LexiconMatchResult(entry: hit.entry, sourceName: hit.source.name, strategy: .exactSurface)
    }

    // 未命中时再一次取回 lemma 与屈折候选，避免「候选 × 词库」的逐次 actor 调用。
    let fallbackWords = Array(Set((resolvedLemma.map { [$0] } ?? []) + inflectionCandidates))
    let lemmaWords = Array(Set([resolvedLemma, normalizedSurface].compactMap { $0 }))
    let exactByKey = Dictionary(
      (try await store.findExactBatch(normalizedWords: fallbackWords, sourceIds: sourceIds))
        .map { ("\($0.queryValue)|\($0.sourceId.uuidString)", $0.entry) },
      uniquingKeysWith: { first, _ in first }
    )
    let lemmaByKey = Dictionary(
      (try await store.findByLemmaBatch(lemmas: lemmaWords, sourceIds: sourceIds))
        .map { ("\($0.queryValue)|\($0.sourceId.uuidString)", $0.entry) },
      uniquingKeysWith: { first, _ in first }
    )
    func firstByPriority(
      _ words: [String],
      in table: [String: LexiconEntry]
    ) -> (source: LexiconSourceDescriptor, entry: LexiconEntry)? {
      for word in words {
        for source in enabledSources {
          if let entry = table["\(word.lowercased())|\(source.id.uuidString)"] {
            return (source, entry)
          }
        }
      }
      return nil
    }

    // Tier 2: NLTagger lemma exact match (normalized_word or lemma index)
    if let resolvedLemma, !resolvedLemma.isEmpty, resolvedLemma != normalizedSurface {
      // 同一 tier 内先按词库优先级，再按精确列 > lemma 索引，与原逐次查询顺序一致。
      for source in enabledSources {
        let key = "\(resolvedLemma)|\(source.id.uuidString)"
        if let entry = exactByKey[key] ?? lemmaByKey[key] {
          return LexiconMatchResult(entry: entry, sourceName: source.name, strategy: .exactLemma)
        }
      }
    }

    // Tier 3: English inflection suffix fallback validated against LexiconStore
    if let hit = firstByPriority(inflectionCandidates, in: exactByKey) {
      return LexiconMatchResult(entry: hit.entry, sourceName: hit.source.name, strategy: .inflectionFallback)
    }

    // Also try lemma index for the surface form itself (e.g. ECDICT exchange-mapped entries)
    if let hit = firstByPriority([normalizedSurface], in: lemmaByKey) {
      return LexiconMatchResult(entry: hit.entry, sourceName: hit.source.name, strategy: .exactLemma)
    }

    return nil
  }

  /// 实时检索词库（用于菜单栏与主窗口快速查词栏），支持精确、词元及前缀模糊检索。
  public func search(
    query: String,
    sources: [LexiconSourceDescriptor],
    limit: Int = 20
  ) async throws -> [(entry: LexiconEntry, sourceName: String)] {
    let enabledSources = sources
      .filter(\.isEnabled)
      .sorted { $0.priority < $1.priority }
    guard !enabledSources.isEmpty else { return [] }

    let sourceMap = Dictionary(uniqueKeysWithValues: enabledSources.map { ($0.id, $0) })
    let enabledIds = enabledSources.map(\.id)

    var entries = try await store.search(prefixOrExact: query, enabledSourceIds: enabledIds, limit: limit)

    // 如果直接前缀/精确检索没命中，尝试先做词元/屈折匹配补全首条结果
    if entries.isEmpty, let matched = try await match(surfaceForm: query, sources: enabledSources) {
      entries = [matched.entry]
    }

    // 比较器会被调用 O(N log N) 次：查询词只小写化一次，避免每次比较都分配新字符串。
    let loweredQuery = query.lowercased()
    let sorted = entries.sorted { lhs, rhs in
      let lp = sourceMap[lhs.sourceId]?.priority ?? Int.max
      let rp = sourceMap[rhs.sourceId]?.priority ?? Int.max
      if lhs.normalizedWord == loweredQuery, rhs.normalizedWord != loweredQuery {
        return true
      }
      if rhs.normalizedWord == loweredQuery, lhs.normalizedWord != loweredQuery {
        return false
      }
      if lp != rp {
        return lp < rp
      }
      return lhs.normalizedWord.count < rhs.normalizedWord.count
    }

    return sorted.prefix(limit).map { entry in
      (entry: entry, sourceName: sourceMap[entry.sourceId]?.name ?? NSLocalizedString("Local Lexicon", comment: ""))
    }
  }

  /// 使用系统原生 `NLTagger` 提取英文词元（支持在原句语境中还原）。
  public static func extractLemma(for word: String, in contextSentence: String? = nil) -> String? {
    let normalizedTarget = LexiconImporter.normalizeKey(word)
    guard !normalizedTarget.isEmpty else { return nil }

    let text = contextSentence ?? word
    let tagger = NLTagger(tagSchemes: [.lemma])
    tagger.string = text
    tagger.setLanguage(.english, range: text.startIndex..<text.endIndex)

    var foundLemma: String?
    tagger.enumerateTags(
      in: text.startIndex..<text.endIndex,
      unit: .word,
      scheme: .lemma,
      options: [.omitWhitespace, .omitPunctuation]
    ) { tag, tokenRange in
      let token = String(text[tokenRange]).lowercased()
      if token == normalizedTarget {
        if let raw = tag?.rawValue, !raw.isEmpty {
          foundLemma = raw.lowercased()
        }
        return false
      }
      return true
    }

    if let foundLemma, !foundLemma.isEmpty {
      return foundLemma
    }

    if let irregular = irregularLemmas[normalizedTarget] {
      return irregular
    }

    if contextSentence != nil {
      return extractLemma(for: word, in: nil)
    }
    return nil
  }

  /// 常见英语不规则动词/名词/形容词词形还原兜底表（在系统 NLP 词元资源未就绪时仍确保高准确率）。
  private static let irregularLemmas: [String: String] = [
    "ran": "run", "running": "run",
    "went": "go", "gone": "go",
    "was": "be", "were": "be", "been": "be", "am": "be", "is": "be", "are": "be",
    "had": "have", "has": "have",
    "did": "do", "done": "do", "does": "do",
    "said": "say", "made": "make", "came": "come", "saw": "see", "seen": "see",
    "knew": "know", "known": "know", "got": "get", "gotten": "get",
    "gave": "give", "given": "give", "found": "find", "thought": "think",
    "told": "tell", "became": "become", "showed": "show", "shown": "show",
    "left": "leave", "felt": "feel", "brought": "bring", "began": "begin", "begun": "begin",
    "kept": "keep", "held": "hold", "wrote": "write", "written": "write",
    "stood": "stand", "heard": "hear", "meant": "mean", "met": "meet",
    "paid": "pay", "sat": "sit", "spoke": "speak", "spoken": "speak",
    "lay": "lie", "lain": "lie", "led": "lead", "grew": "grow", "grown": "grow",
    "lost": "lose", "fell": "fall", "fallen": "fall", "sent": "send", "built": "build",
    "understood": "understand", "drew": "draw", "drawn": "draw", "broke": "break", "broken": "break",
    "spent": "spend", "rose": "rise", "risen": "rise", "drove": "drive", "driven": "drive",
    "bought": "buy", "wore": "wear", "worn": "wear", "chose": "choose", "chosen": "choose",
    "sought": "seek", "caught": "catch", "taught": "teach", "fought": "fight",
    "forgave": "forgive", "forgiven": "forgive", "forgot": "forget", "forgotten": "forget",
    "took": "take", "taken": "take", "ate": "eat", "eaten": "eat",
    "drank": "drink", "drunk": "drink", "sang": "sing", "sung": "sing",
    "swam": "swim", "swum": "swim", "flew": "fly", "flown": "fly",
    "threw": "throw", "thrown": "throw", "blew": "blow", "blown": "blow",
    "shook": "shake", "shaken": "shake", "stole": "steal", "stolen": "steal",
    "woke": "wake", "woken": "wake", "froze": "freeze", "frozen": "freeze",
    "children": "child", "men": "man", "women": "woman", "people": "person",
    "teeth": "tooth", "feet": "foot", "mice": "mouse", "geese": "goose",
    "criteria": "criterion", "phenomena": "phenomenon", "analyses": "analysis",
    "hypotheses": "hypothesis", "crises": "crisis", "theses": "thesis",
    "better": "good", "best": "good", "worse": "bad", "worst": "bad"
  ]

  /// 常见英语屈折词尾规则回退候选列表（按可能性从高到低排序）。
  public static func inflectionCandidates(for word: String) -> [String] {
    let w = word.lowercased()
    guard w.count >= 3 else { return [] }
    var result: [String] = []
    var seen: Set<String> = [w]

    func append(_ candidate: String) {
      guard candidate.count >= 2, !seen.contains(candidate) else { return }
      seen.insert(candidate)
      result.append(candidate)
    }

    // -ies -> -y (studies -> study)
    if w.hasSuffix("ies"), w.count > 3 {
      append(String(w.dropLast(3)) + "y")
    }
    // -ied -> -y (studied -> study)
    if w.hasSuffix("ied"), w.count > 3 {
      append(String(w.dropLast(3)) + "y")
    }
    // -ves -> -f / -fe (leaves -> leaf, knives -> knife)
    if w.hasSuffix("ves"), w.count > 3 {
      let stem = String(w.dropLast(3))
      append(stem + "f")
      append(stem + "fe")
    }
    // -ing (running -> run, making -> make, studying -> study)
    if w.hasSuffix("ing"), w.count > 4 {
      let stem = String(w.dropLast(3))
      append(stem)
      append(stem + "e")
      if stem.count >= 2, let last = stem.last, stem.dropLast().last == last {
        append(String(stem.dropLast()))
      }
      if stem.hasSuffix("y") == false, stem.hasSuffix("i") {
        append(String(stem.dropLast()) + "ie")
      }
    }
    // -ed (stopped -> stop, loved -> love, walked -> walk)
    if w.hasSuffix("ed"), w.count > 3 {
      let stem = String(w.dropLast(2))
      append(stem)
      append(stem + "e")
      if stem.count >= 2, let last = stem.last, stem.dropLast().last == last {
        append(String(stem.dropLast()))
      }
    }
    // -es (watches -> watch, boxes -> box, goes -> go)
    if w.hasSuffix("es"), w.count > 3 {
      append(String(w.dropLast(2)))
      append(String(w.dropLast(1)))
    }
    // -s (cats -> cat, runs -> run)
    if w.hasSuffix("s"), !w.hasSuffix("ss"), w.count > 2 {
      append(String(w.dropLast(1)))
    }
    // -ly (ephemerally -> ephemeral, happily -> happy)
    if w.hasSuffix("ly"), w.count > 4 {
      let stem = String(w.dropLast(2))
      if stem.hasSuffix("i") {
        append(String(stem.dropLast()) + "y")
      }
      append(stem)
      append(stem + "e")
    }
    // -er / -est (bigger -> big, happier -> happy)
    if w.hasSuffix("er"), w.count > 4 {
      let stem = String(w.dropLast(2))
      if stem.hasSuffix("i") {
        append(String(stem.dropLast()) + "y")
      }
      append(stem)
      append(stem + "e")
      if stem.count >= 2, let last = stem.last, stem.dropLast().last == last {
        append(String(stem.dropLast()))
      }
    }
    if w.hasSuffix("est"), w.count > 5 {
      let stem = String(w.dropLast(3))
      if stem.hasSuffix("i") {
        append(String(stem.dropLast()) + "y")
      }
      append(stem)
      append(stem + "e")
      if stem.count >= 2, let last = stem.last, stem.dropLast().last == last {
        append(String(stem.dropLast()))
      }
    }

    return result
  }
}
