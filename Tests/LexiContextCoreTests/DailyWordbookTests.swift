import Foundation
import Testing
@testable import LexiContextCore

@Suite("Daily Wordbook & End-to-End Pipeline Tests")
struct DailyWordbookTests {
  @Test func dailyWordbookPlanner() async throws {
    let store = try LexiconStore(inMemory: true)
    let sourceId = UUID()
    let entries: [LexiconEntry] = [
      LexiconEntry(sourceId: sourceId, word: "already", normalizedWord: "already", meaning: "已经"),
      LexiconEntry(sourceId: sourceId, word: "sequel", normalizedWord: "sequel", meaning: "续集"),
      LexiconEntry(sourceId: sourceId, word: "fragile", normalizedWord: "fragile", meaning: "脆弱的"),
      LexiconEntry(sourceId: sourceId, word: "resilience", normalizedWord: "resilience", meaning: "韧性"),
      LexiconEntry(sourceId: sourceId, word: "blossom", normalizedWord: "blossom", meaning: "花朵"),
      LexiconEntry(sourceId: sourceId, word: "zenith", normalizedWord: "zenith", meaning: "顶点")
    ]
    try await store.insertBatch(entries)

    // 1. 验证 LexiconStore 按词书顺序读取与归一化集合读取
    let fetched = try await store.fetchEntries(forSourceId: sourceId)
    #expect(fetched.map(\.normalizedWord) == ["already", "sequel", "fragile", "resilience", "blossom", "zenith"])
    let normalizedSet = try await store.fetchNormalizedWords(forSourceId: sourceId)
    #expect(normalizedSet.count == 6)
    #expect(normalizedSet.contains("resilience"))

    // 2. 验证 4 级优先级：昨句共现 -> 同词族 -> 语义近邻 -> 词书顺序补位，且自动跳过已学词
    let anchors = [
      WordbookAnchor(
        normalizedWord: "resilient",
        displayWord: "resilient",
        contextSentences: ["The spring blossoms stayed resilient through the cold storm."]
      )
    ]
    let mockSemantic = MockSemanticNeighborProvider(map: [
      "resilient": [
        (word: "fragile", distance: 0.42),
        (word: "already", distance: 0.10) // 已学词必须跳过
      ]
    ])

    let plan = DailyWordbookPlanner.buildDailyPlan(
      candidates: fetched,
      sourceName: "IELTS",
      anchors: anchors,
      excludingNormalizedWords: ["already"],
      dailyLimit: 4,
      semanticProvider: mockSemantic
    )

    #expect(plan.count == 4)
    #expect(plan[0].entry.normalizedWord == "blossom", "Tier 1: sentence co-occurrence (blossoms -> blossom)")
    #expect(plan[0].reason == .sentenceCooccurrence(anchorWord: "resilient"))
    #expect(plan[1].entry.normalizedWord == "resilience", "Tier 2: word family (resilient -> resilience)")
    #expect(plan[1].reason == .wordFamily(anchorWord: "resilient"))
    #expect(plan[2].entry.normalizedWord == "fragile", "Tier 3: semantic neighbor")
    #expect(plan[2].reason == .semanticRelated(anchorWord: "resilient"))
    #expect(plan[3].entry.normalizedWord == "sequel", "Tier 4: sequential fill in book order")
    #expect(plan[3].reason == .sequentialFill)

    // 3. 验证昨日无捕获时直接按词书顺序补位并去重
    let noAnchorPlan = DailyWordbookPlanner.buildDailyPlan(
      candidates: fetched,
      sourceName: "IELTS",
      anchors: [],
      excludingNormalizedWords: ["already", "sequel"],
      dailyLimit: 2,
      semanticProvider: mockSemantic
    )
    #expect(noAnchorPlan.map(\.entry.normalizedWord) == ["fragile", "resilience"])
    #expect(noAnchorPlan.allSatisfy { $0.reason == WordbookPickReason.sequentialFill })

    // 4. 验证 dayKey 与 anchorSignature 稳定性
    var utcCal = Calendar(identifier: .gregorian)
    utcCal.timeZone = TimeZone(secondsFromGMT: 0)!
    let sampleDate = utcCal.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 8))!
    #expect(DailyWordbookPlanner.dayKey(for: sampleDate, calendar: utcCal) == "2026-11-27")
    let sigA = DailyWordbookPlanner.anchorSignature(for: anchors)
    let sigB = DailyWordbookPlanner.anchorSignature(for: anchors)
    #expect(sigA == sigB, "anchorSignature should be deterministic")
  }

  // MARK: - 6. Full End-to-End Pipeline Test (From Capture/Import to Daily Wordbook & Review)


  @Test func endToEndPipelineFromCapture() async throws {
    let repoRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let cet6URL = repoRoot.appendingPathComponent("Maccy/Resources/Lexicons/cet6.csv")
    let ieltsURL = repoRoot.appendingPathComponent("Maccy/Resources/Lexicons/ielts.csv")

    #expect(FileManager.default.fileExists(atPath: cet6URL.path), "cet6.csv must exist")
    #expect(FileManager.default.fileExists(atPath: ieltsURL.path), "ielts.csv must exist")

    // Stage 1: 导入真实内置六级 + 雅思词库
    let store = try LexiconStore(inMemory: true)
    let importer = LexiconImporter(store: store, batchSize: 5_000)
    let cet6Id = BuiltinLexiconCatalog.cet6.id
    let ieltsId = BuiltinLexiconCatalog.ielts.id

    let cet6Summary = try await importer.importFile(at: cet6URL, sourceId: cet6Id)
    let ieltsSummary = try await importer.importFile(at: ieltsURL, sourceId: ieltsId)
    #expect(cet6Summary.detectedFormat == .ecdictCSV)
    #expect(ieltsSummary.detectedFormat == .ecdictCSV)
    #expect(cet6Summary.importedCount == BuiltinLexiconCatalog.cet6.approximateWordCount)
    #expect(ieltsSummary.importedCount == BuiltinLexiconCatalog.ielts.approximateWordCount)

    // 验证全部内置词书 CSV 存在、可按 ECDICT 格式导入且 SQLite 唯一词条数与 approximateWordCount 精确一致
    for info in BuiltinLexiconCatalog.all where info.id != cet6Id && info.id != ieltsId {
      let url = repoRoot.appendingPathComponent("Maccy/Resources/Lexicons/\(info.resourceName).\(info.resourceExtension)")
      #expect(FileManager.default.fileExists(atPath: url.path), "\(info.resourceName).\(info.resourceExtension) must exist")
      let staging = try LexiconStore(inMemory: true)
      let bookImporter = LexiconImporter(store: staging, batchSize: 5_000)
      let summary = try await bookImporter.importFile(at: url, sourceId: info.id, formatOverride: .ecdictCSV)
      let entries = try await staging.fetchEntries(forSourceId: info.id)
      #expect(summary.detectedFormat == .ecdictCSV, "\(info.slug) format")
      #expect(entries.count == info.approximateWordCount, "\(info.slug) exact entry count mismatch")
    }

    let sources = [
      LexiconSourceDescriptor(id: cet6Id, name: BuiltinLexiconCatalog.cet6.name, priority: 0, isEnabled: true),
      LexiconSourceDescriptor(id: ieltsId, name: BuiltinLexiconCatalog.ielts.name, priority: 1, isEnabled: true)
    ]
    let matcher = LexiconMatcher(store: store)
    let pipeline = CaptureFilterPipeline()

    // Stage 2: 模拟真实剪贴板录入（包含噪声拦截、单词、短语、带原句捕获）
    let noiseSamples = [
      "https://github.com/sindresorhus/Defaults",
      "let dailyLimit = 50;",
      "snake_case_token",
      "中文剪贴板内容",
      "a"
    ]
    for noise in noiseSamples {
      let res = pipeline.process(RawCaptureEvent(rawText: noise, contextStatus: .wordOnly, captureMode: .passiveClipboard))
      if case .accepted(let unexpected) = res {
        Issue.record("Noise '\(noise)' should be filtered out, got \(unexpected.normalizedWord)")
      }
    }

    let phraseEvent = RawCaptureEvent(
      rawText: "Free Spaced Repetition Scheduler",
      contextSentence: nil,
      contextStatus: .wordOnly,
      captureMode: .passiveClipboard,
      sourceAppBundleId: "com.google.Chrome",
      sourceAppName: "Google Chrome"
    )
    guard case .accepted(let phraseCandidate) = pipeline.process(phraseEvent) else {
      Issue.record("Expected phrase 'Free Spaced Repetition Scheduler' to be accepted")
      return
    }
    #expect(phraseCandidate.textKind == .phrase)
    #expect(phraseCandidate.inferredPartOfSpeech == "phrase")

    // 短语整串在单词词库中未命中 -> 进入阶段 3 提取单词
    let directPhraseMatch = try await matcher.match(surfaceForm: phraseCandidate.surfaceForm, sources: sources)
    #expect(directPhraseMatch == nil, "Multi-word phrase should not match single-word lexicon")

    // Stage 3: 从短语提取独立单词并自动匹配真实词库
    let extracted = CaptureFilterPipeline.extractUniqueEnglishWords(from: phraseCandidate.surfaceForm)
    #expect(extracted == ["Free", "Spaced", "Repetition", "Scheduler"])

    var matchedExtractedCount = 0
    var learnedKeys = Set<String>()
    for token in extracted {
      if let m = try await matcher.match(
        surfaceForm: token,
        contextSentence: phraseCandidate.surfaceForm,
        sources: sources
      ) {
        matchedExtractedCount += 1
        learnedKeys.insert(m.entry.normalizedWord.lowercased())
      } else {
        learnedKeys.insert(token.lowercased())
      }
    }
    #expect(matchedExtractedCount >= 2, "At least 2 extracted words from phrase should match CET-6/IELTS (got \(matchedExtractedCount))")

    // 验证其他短语/长句（compatibility layers or complex configurations. / persistent storage / graphics rendering）自动拆词与词库匹配
    if case .accepted(let configSentence) = pipeline.process(
      RawCaptureEvent(
        rawText: "compatibility layers or complex configurations.",
        contextSentence: nil,
        contextStatus: .wordOnly,
        captureMode: .passiveClipboard,
        sourceAppBundleId: "com.google.Chrome",
        sourceAppName: "Google Chrome"
      )
    ) {
      let extractedCandidates = CaptureFilterPipeline.extractVocabularyCandidates(from: configSentence, filterCodeTokens: true)
      #expect(extractedCandidates.map { $0.surfaceForm.lowercased() } == ["compatibility", "layers", "complex", "configurations"])
      var matchedNormalized: [String] = []
      for wordCand in extractedCandidates {
        if let m = try await matcher.match(
          surfaceForm: wordCand.surfaceForm,
          lemma: wordCand.lemma,
          contextSentence: wordCand.contextSentence,
          sources: sources
        ) {
          matchedNormalized.append(m.entry.normalizedWord)
          learnedKeys.insert(m.entry.normalizedWord.lowercased())
        }
      }
      #expect(matchedNormalized.contains("layer"), "layers should match 'layer' in CET-6/IELTS (got \(matchedNormalized))")
      #expect(matchedNormalized.contains("complex"), "complex should match 'complex' in CET-6/IELTS (got \(matchedNormalized))")
      #expect(matchedNormalized.contains("configuration"), "configurations should match 'configuration' in CET-6/IELTS (got \(matchedNormalized))")
    } else {
      Issue.record("Expected 'compatibility layers or complex configurations.' to pass filter pipeline")
    }

    for samplePhrase in ["persistent storage", "graphics rendering"] {
      let tokens = CaptureFilterPipeline.extractUniqueEnglishWords(from: samplePhrase)
      #expect(tokens.count == 2, "Expected 2 tokens from '\(samplePhrase)'")
      for token in tokens {
        if let m = try await matcher.match(surfaceForm: token, contextSentence: samplePhrase, sources: sources) {
          learnedKeys.insert(m.entry.normalizedWord.lowercased())
        }
      }
    }

    // Stage 4: 以昨日剪贴板捕获为锚点，从真实 IELTS 词书生成今日 50 词计划（含真实 NLEmbedding 语义近邻）
    let ieltsEntries = try await store.fetchEntries(forSourceId: ieltsId)
    #expect(ieltsEntries.count == ieltsSummary.importedCount)

    let yesterdayAnchors = [
      WordbookAnchor(
        normalizedWord: "persistent",
        displayWord: "persistent",
        contextSentences: ["Persistent storage ensures data remains intact after a sudden outage."]
      ),
      WordbookAnchor(
        normalizedWord: "repetition",
        displayWord: "repetition",
        contextSentences: ["Spaced repetition dramatically improves long-term retention."]
      )
    ]
    learnedKeys.insert("persistent")
    learnedKeys.insert("repetition")

    let dailyPlan = DailyWordbookPlanner.buildDailyPlan(
      candidates: ieltsEntries,
      sourceName: BuiltinLexiconCatalog.ielts.name,
      anchors: yesterdayAnchors,
      excludingNormalizedWords: learnedKeys,
      dailyLimit: 50,
      semanticProvider: AppleNLEmbeddingNeighborProvider()
    )

    #expect(dailyPlan.count == 50, "Daily IELTS plan should contain 50 words")
    let plannedKeys = Set(dailyPlan.map { $0.entry.normalizedWord.lowercased() })
    #expect(plannedKeys.count == 50, "Daily plan must have 50 unique words")
    #expect(plannedKeys.isDisjoint(with: learnedKeys), "Daily plan must exclude all already-learned words")

    let anchorLinkedCount = dailyPlan.filter(\.reason.isAnchorLinked).count
    #expect(anchorLinkedCount > 0, "Yesterday anchors should produce at least 1 linked word in real IELTS book")

    // Stage 5: 模拟对今日词书首词评分并验证 FSRS 推进
    let scheduler = FSRSScheduler()
    let now = Date()
    let firstReview = scheduler.schedule(card: FSRSCardState(state: .new, dueAt: now), rating: .good, at: now)
    #expect(firstReview.card.state == .review)
    #expect(firstReview.card.scheduledDays >= 1)
  }

  // MARK: - 7. AI 精排：候选词过滤、理由映射与离线兜底

  @Test func aiRerankFiltersHallucinatedWordsAndMapsBadges() {
    let sourceId = UUID()
    let entries: [LexiconEntry] = [
      LexiconEntry(sourceId: sourceId, word: "resilient", normalizedWord: "resilient", meaning: "有韧性的"),
      LexiconEntry(sourceId: sourceId, word: "resilience", normalizedWord: "resilience", lemma: "resilient", pos: "n.", meaning: "韧性", example: "词典原例句"),
      LexiconEntry(sourceId: sourceId, word: "fragile", normalizedWord: "fragile", meaning: "脆弱的"),
      LexiconEntry(sourceId: sourceId, word: "blossom", normalizedWord: "blossom", meaning: "花朵"),
      LexiconEntry(sourceId: sourceId, word: "zenith", normalizedWord: "zenith", meaning: "顶点")
    ]
    let anchor = WordbookAnchor(
      normalizedWord: "resilient",
      displayWord: "resilient",
      contextSentences: ["The spring blossoms stayed resilient through the cold storm."],
      captureCount: 3,
      sourceAppNames: ["Xcode"]
    )
    let recalled = DailyWordbookPlanner.recallCandidates(
      candidates: entries,
      sourceName: "IELTS",
      anchors: [anchor],
      excludingNormalizedWords: [],
      targetCount: 3,
      semanticProvider: nil
    )
    #expect(recalled.count == 5, "本地召回应覆盖全部未学词")

    let plan = DailyWordbookAIPlan(
      yesterdayTopicSummary: "韧性主题阅读",
      selectedWords: [
        DailyWordbookAIPick(
          word: "resilience",
          reasonType: "word_family",
          anchorWord: "resilient",
          reasonText: "你昨天在 Xcode 多次复制 resilient，顺带巩固同族词 resilience。",
          matchedContextSentence: "The spring blossoms stayed resilient through the cold storm.",
          personalizedExample: "Strong network resilience helps teams recover quickly from unexpected outages."
        ),
        DailyWordbookAIPick(word: "hallucinated_word", reasonType: "cooccurrence", anchorWord: "resilient"),
        DailyWordbookAIPick(word: "RESILIENCE", reasonType: "high_value"),
        DailyWordbookAIPick(
          word: "fragile",
          reasonType: "topic_related",
          anchorWord: "resilient",
          matchedContextSentence: "Fragile systems often fail under retry storms."
        )
      ]
    )

    let applied = DailyWordbookPlanner.applyAIPlan(plan, to: recalled, targetCount: 3, sourceName: "IELTS", anchors: [anchor])
    #expect(applied.count == 3)
    #expect(applied[0].entry.normalizedWord == "resilience")
    #expect(applied[0].reason == .wordFamily(anchorWord: "resilient"))
    #expect(applied[0].reasonText == "你昨天在 Xcode 多次复制 resilient，顺带巩固同族词 resilience。")
    #expect(applied[0].entry.example == "词典原例句")
    #expect(applied[0].copiedSentence == anchor.contextSentences.first)
    #expect(applied[0].personalizedExample == "Strong network resilience helps teams recover quickly from unexpected outages.")
    #expect(applied[0].practiceExample == applied[0].personalizedExample)
    #expect(applied[1].entry.normalizedWord == "fragile")
    #expect(applied[1].reason == .semanticRelated(anchorWord: "resilient"))
    #expect(applied[1].copiedSentence == nil, "模型返回的句子必须确实存在于昨日复制记录中")
    #expect(applied[1].entry.example == nil)
    #expect(applied.map(\.entry.normalizedWord).contains("hallucinated_word") == false)
    #expect(Set(applied.map(\.entry.normalizedWord)).count == 3, "选词不可重复")
    #expect(applied[2].entry.normalizedWord == "blossom", "剩余槽位按本地召回顺序补位")
    #expect(applied[2].reason == .sentenceCooccurrence(anchorWord: "resilient"))
    #expect(applied[2].copiedSentence == anchor.contextSentences.first)

    let emptyPlan = DailyWordbookAIPlan(selectedWords: [])
    #expect(DailyWordbookPlanner.applyAIPlan(emptyPlan, to: recalled, targetCount: 3, sourceName: "IELTS").isEmpty,
            "空 AI 计划应触发调用方回退到本地排序")
  }

  @Test func aiPromptBuilderCarriesYesterdayContextAndCandidateBounds() {
    let system = DailyWordbookAIPromptBuilder.systemPrompt()
    #expect(system.contains("yesterdayTopicSummary"))
    #expect(system.contains("word_family"))
    #expect(system.contains("只能从用户提供的 candidates 列表中选词"))

    let anchor = WordbookAnchor(
      normalizedWord: "resilient",
      displayWord: "resilient",
      contextSentences: ["The spring blossoms stayed resilient through the cold storm."],
      captureCount: 3,
      sourceAppNames: ["Xcode"],
      contextSentenceSources: ["Xcode"]
    )
    let candidate = LexiconEntry(
      sourceId: UUID(), word: "resilience", normalizedWord: "resilience", pos: "n.", meaning: "韧性"
    )
    let user = DailyWordbookAIPromptBuilder.userPrompt(
      wordbookName: "IELTS",
      yesterdayDate: "2026-12-01",
      anchors: [anchor],
      candidates: [candidate],
      targetCount: 5
    )
    #expect(user.contains("复制 3 次"))
    #expect(user.contains("[Xcode]"))
    #expect(user.contains("resilience (n. 韧性)"))
    #expect(user.contains("共 1 个"))
  }

  @Test func dailyPlanSnapshotStaysCompatibleWithLegacyCache() throws {
    let legacyJSON = """
    {"dayKey":"2026-12-01","sourceId":"00000000-0000-0000-0000-000000000001","dailyLimit":50,"anchorSignature":"resilient","items":[]}
    """
    let snapshot = try JSONDecoder().decode(DailyWordbookPlanSnapshot.self, from: Data(legacyJSON.utf8))
    #expect(snapshot.usedAI == false)
    #expect(snapshot.selectionMode == .contextWithAI)
    #expect(snapshot.yesterdayTopicSummary == nil)
    let reloaded = try JSONDecoder().decode(
      DailyWordbookPlanSnapshot.self,
      from: try JSONEncoder().encode(snapshot)
    )
    #expect(reloaded == snapshot)
  }

  @Test func wordSelectionPrioritiesAffectCandidateRecallOrder() {
    let sourceId = UUID()
    let highFreqEntry = LexiconEntry(
      sourceId: sourceId,
      word: "ubiquitous",
      normalizedWord: "ubiquitous",
      pos: "adj.",
      meaning: "无处不在的",
      tags: ["IELTS", "TOEFL", "GRE", "CET6"]
    )
    let readingAnchorEntry = LexiconEntry(
      sourceId: sourceId,
      word: "resilience",
      normalizedWord: "resilience",
      pos: "n.",
      meaning: "韧性；恢复力",
      tags: ["IELTS"]
    )
    let anchors = [
      WordbookAnchor(
        normalizedWord: "resilient",
        displayWord: "resilient",
        contextSentences: ["Resilient teams recover quickly."],
        captureCount: 2,
        sourceAppNames: ["Safari"],
        contextSentenceSources: ["Safari"]
      )
    ]

    let freqFirst = DailyWordbookPlanner.buildDailyPlan(
      candidates: [readingAnchorEntry, highFreqEntry],
      sourceName: "IELTS",
      anchors: anchors,
      excludingNormalizedWords: [],
      dailyLimit: 1,
      priorities: [.wordFrequency, .readingRelevance, .recentCaptureTime, .aiRanking]
    )
    #expect(freqFirst.first?.entry.normalizedWord == "ubiquitous")

    let relevanceFirst = DailyWordbookPlanner.buildDailyPlan(
      candidates: [highFreqEntry, readingAnchorEntry],
      sourceName: "IELTS",
      anchors: anchors,
      excludingNormalizedWords: [],
      dailyLimit: 1,
      priorities: [.readingRelevance, .recentCaptureTime, .wordFrequency, .aiRanking]
    )
    #expect(relevanceFirst.first?.entry.normalizedWord == "resilience")
  }
}
