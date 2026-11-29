import Foundation
import Testing
@testable import LexiContextCore

@Suite("Capture Filter & Phrase Extraction Tests")
struct CaptureFilterTests {
  @Test(arguments: [
    ("   ", CaptureSkipReason.emptyOrTooShort),
    ("a", CaptureSkipReason.emptyOrTooShort),
    ("https://example.com/test", CaptureSkipReason.urlOrEmailOrPath),
    ("user@example.com", CaptureSkipReason.urlOrEmailOrPath),
    ("/Users/example/Documents/test.txt", CaptureSkipReason.urlOrEmailOrPath),
    ("550e8400-e29b-41d4-a716-446655440000", CaptureSkipReason.uuidOrHex),
    ("123456.78", CaptureSkipReason.numericOrPunctuation),
    ("camelCaseIdentifier", CaptureSkipReason.codeToken),
    ("snake_case_var", CaptureSkipReason.codeToken),
    ("std::vector<int>", CaptureSkipReason.codeToken)
  ])
  func rejectsInvalidNoiseInputs(input: String, expectedReason: CaptureSkipReason) {
    let pipeline = CaptureFilterPipeline()
    let event = RawCaptureEvent(rawText: input, contextStatus: .wordOnly, captureMode: .passiveClipboard)
    #expect(pipeline.process(event) == .skipped(expectedReason))
  }

  @Test func captureFilterPipelineComprehensive() async throws {
    let pipeline = CaptureFilterPipeline(config: CaptureFilterConfig(
      maxLength: 300,
      maxSentenceLength: 400,
      filterCodeTokens: true,
      allowWholeSentenceCapture: true,
      customIgnoreRegexPatterns: ["^SECRET_"]
    ))

    func makeEvent(_ text: String, sentence: String? = nil, mode: CaptureMode = .passiveClipboard) -> RawCaptureEvent {
      RawCaptureEvent(
        rawText: text,
        contextSentence: sentence,
        contextStatus: sentence != nil ? .fullSentence : .wordOnly,
        captureMode: mode,
        sourceAppBundleId: "com.apple.Safari",
        sourceAppName: "Safari"
      )
    }

    #expect(pipeline.process(makeEvent("   ")) == .skipped(.emptyOrTooShort))
    #expect(pipeline.process(makeEvent("a")) == .skipped(.emptyOrTooShort))
    #expect(pipeline.process(makeEvent("https://example.com/test")) == .skipped(.urlOrEmailOrPath))
    #expect(pipeline.process(makeEvent("user@example.com")) == .skipped(.urlOrEmailOrPath))
    #expect(pipeline.process(makeEvent("/Users/example/Documents/test.txt")) == .skipped(.urlOrEmailOrPath))
    #expect(pipeline.process(makeEvent("open /Users/example/Library/Developer/Xcode/DerivedData/Maccy-abc/Build/Products/Debug/Maccy.app")) == .skipped(.urlOrEmailOrPath))
    #expect(pipeline.process(makeEvent("open Maccy.app")) == .skipped(.codeToken))
    #expect(pipeline.process(makeEvent("xcodebuild -project Maccy.xcodeproj")) == .skipped(.codeToken))
    #expect(pipeline.process(makeEvent("550e8400-e29b-41d4-a716-446655440000")) == .skipped(.uuidOrHex))
    #expect(pipeline.process(makeEvent("123456.78")) == .skipped(.numericOrPunctuation))
    #expect(pipeline.process(makeEvent("camelCaseIdentifier")) == .skipped(.codeToken))
    #expect(pipeline.process(makeEvent("snake_case_var")) == .skipped(.codeToken))
    #expect(pipeline.process(makeEvent("std::vector<int>")) == .skipped(.codeToken))
    #expect(pipeline.process(makeEvent("let x = 1;")) == .skipped(.codeToken))
    #expect(pipeline.process(makeEvent("src/index.ts")) == .skipped(.urlOrEmailOrPath))
    #expect(pipeline.process(makeEvent("SECRET_TOKEN")) == .skipped(.customRegexMatched))
    #expect(pipeline.process(makeEvent("这是一个中文句子")) == .skipped(.nonEnglish))

    if case .accepted(let hyphen) = pipeline.process(makeEvent("well-known")) {
      #expect(hyphen.normalizedWord == "well-known")
      #expect(hyphen.textKind == .word)
    } else {
      Issue.record("Expected well-known to be accepted")
    }

    // 自然英文中的斜杠并列词（如 build/release）与标准分号不应被误杀为路径或代码
    let shouldAcceptSentences: [(String, CaptureTextKind)] = [
      ("technology stack, architecture, system API, and build/release process.", .sentence),
      ("build/release process.", .phrase),
      ("client/server architecture", .phrase),
      ("input/output handling", .phrase),
      ("The client/server and build/release workflow is well documented.", .sentence),
      ("We support UI/UX improvements and frontend/backend integration.", .sentence),
      ("The architecture is modular; however, the release process remains manual.", .sentence),
      ("First, build the core; second, test the API; third, ship.", .sentence),
      ("API design: key principles (v2) — fast, safe, and modular.", .sentence),
      ("e.g. modular systems", .phrase),
      ("“ubiquitous.”", .word),
      ("don't", .word),
      ("well-known", .word)
    ]
    for (text, expectedKind) in shouldAcceptSentences {
      if case .accepted(let candidate) = pipeline.process(makeEvent(text)) {
        #expect(candidate.textKind == expectedKind, "Unexpected textKind for: \(text)")
      } else {
        Issue.record("Expected natural English text to be accepted: \(text)")
      }
    }

    // 真实路径、URL、邮箱、代码语句、哈希与非英文仍应被精准拦截
    let shouldSkipCases: [(String, CaptureSkipReason)] = [
      ("https://developer.apple.com/documentation/swiftui", .urlOrEmailOrPath),
      ("Check https://example.com for details", .urlOrEmailOrPath),
      ("www.apple.com", .urlOrEmailOrPath),
      ("~/Desktop/notes.md", .urlOrEmailOrPath),
      ("./scripts/build.sh", .urlOrEmailOrPath),
      ("../parent/config.json", .urlOrEmailOrPath),
      (#"C:\Users\example\Documents\report.pdf"#, .urlOrEmailOrPath),
      ("/Users/example/My Very Long Folder Name With Many Spaces/file.txt", .urlOrEmailOrPath),
      ("open /Users/example/My Folder/app.dmg", .urlOrEmailOrPath),
      ("src/index.ts", .urlOrEmailOrPath),
      ("Maccy/Clipboard.swift", .urlOrEmailOrPath),
      ("docs/v2", .urlOrEmailOrPath),
      ("src/", .urlOrEmailOrPath),
      ("a/b/c", .urlOrEmailOrPath),
      ("api/v1?id=1", .urlOrEmailOrPath),
      ("0xdeadbeef12", .uuidOrHex),
      ("---...!!!", .numericOrPunctuation),
      ("return value;", .codeToken),
      ("foo;bar", .codeToken),
      ("foo; bar", .codeToken),
      ("func test() {}", .codeToken),
      ("a => b", .codeToken),
      ("--disable-sandbox", .codeToken),
      ("学习 English", .nonEnglish),
      ("hello 🚀", .nonEnglish)
    ]
    for (text, expectedReason) in shouldSkipCases {
      #expect(pipeline.process(makeEvent(text)) == .skipped(expectedReason), "Unexpected result for: \(text)")
    }

    // 长度边界：被动剪贴板 >300 跳过，主动划词 <=400 放行
    let longSentence340 = String(repeating: "Modular architecture improves maintainability. ", count: 7) + "Done."
    #expect(longSentence340.count > 300 && longSentence340.count <= 400)
    #expect(pipeline.process(makeEvent(longSentence340, mode: .passiveClipboard)) == .skipped(.tooLong))
    if case .accepted(let hotkeyLong) = pipeline.process(makeEvent(longSentence340, mode: .hotkeyAX)) {
      #expect(hotkeyLong.textKind == .sentence)
    } else {
      Issue.record("Expected 340-char English sentence to be accepted in hotkeyAX mode")
    }

    // 短语单词提取：去重、保序、过滤单字母与数字
    let extractedWords = CaptureFilterPipeline.extractUniqueEnglishWords(
      from: "Free Spaced Repetition Scheduler (FSRS v4) - spaced!"
    )
    #expect(extractedWords == ["Free", "Spaced", "Repetition", "Scheduler", "FSRS"])

    // 短语/长句自动识别提取实词：过滤停用词、去重保序并挂接原句语境
    if case .accepted(let configSentence) = pipeline.process(makeEvent("compatibility layers or complex configurations.")) {
      #expect(configSentence.textKind == .sentence)
      let autoExtracted = CaptureFilterPipeline.extractVocabularyCandidates(from: configSentence, filterCodeTokens: true)
      #expect(autoExtracted.map { $0.surfaceForm.lowercased() } == ["compatibility", "layers", "complex", "configurations"])
      #expect(autoExtracted.allSatisfy { $0.textKind == .word })
      #expect(autoExtracted.allSatisfy { $0.contextSentence == "compatibility layers or complex configurations." })
      #expect(autoExtracted.allSatisfy { $0.contextStatus == .fullSentence })
    } else {
      Issue.record("Expected 'compatibility layers or complex configurations.' to be accepted")
    }

    // P1-4: 验证 Accessibility 大文档窗口偏移原句提取（含重名单词精确按偏移定位 + 越界回退）
    let windowSnippet = "First ephemeral note. Second sentence has the truly ephemeral blossom in spring! Trailing text."
    let windowOffset = 10_000
    let targetRangeInWindow = (windowSnippet as NSString).range(of: "truly ephemeral")
    let wordLocationInWindow = targetRangeInWindow.location + 6 // points to second "ephemeral"
    let globalRange = NSRange(location: windowOffset + wordLocationInWindow, length: 9)

    let offsetExtracted = CaptureFilterPipeline.extractSentence(
      inWindow: windowSnippet,
      windowOffset: windowOffset,
      globalSelectionRange: globalRange,
      selectedTextFallback: "ephemeral"
    )
    #expect(offsetExtracted == "Second sentence has the truly ephemeral blossom in spring!", "Window offset must locate second sentence, not first")

    // 越界偏移回退到文本匹配
    let outOfBoundsExtracted = CaptureFilterPipeline.extractSentence(
      inWindow: windowSnippet,
      windowOffset: 50_000,
      globalSelectionRange: NSRange(location: 100, length: 9),
      selectedTextFallback: "ephemeral"
    )
    #expect(outOfBoundsExtracted == "First ephemeral note.", "Out-of-bounds globalRange should fallback to text search")

    // 60s deduplicator
    let dedup = CaptureDeduplicator(windowSeconds: 60)
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    let first = await dedup.shouldDeduplicate(appBundleId: "com.apple.Safari", normalizedWord: "ephemeral", contextSentence: offsetExtracted, at: t0)
    let secondWithinWindow = await dedup.shouldDeduplicate(appBundleId: "com.apple.Safari", normalizedWord: "ephemeral", contextSentence: offsetExtracted, at: t0.addingTimeInterval(30))
    let differentSentence = await dedup.shouldDeduplicate(appBundleId: "com.apple.Safari", normalizedWord: "ephemeral", contextSentence: "Another ephemeral moment.", at: t0.addingTimeInterval(30))
    let afterWindow = await dedup.shouldDeduplicate(appBundleId: "com.apple.Safari", normalizedWord: "ephemeral", contextSentence: offsetExtracted, at: t0.addingTimeInterval(65))

    #expect(!(first))
    #expect(secondWithinWindow)
    #expect(!(differentSentence))
    #expect(!(afterWindow))
  }

  // MARK: - 3. FSRS & Cloze Tests


  @Test func phraseAutoExtractionComprehensive() async throws {
    let repoRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let cet6URL = repoRoot.appendingPathComponent("Maccy/Resources/Lexicons/cet6.csv")
    let ieltsURL = repoRoot.appendingPathComponent("Maccy/Resources/Lexicons/ielts.csv")

    let store = try LexiconStore(inMemory: true)
    let importer = LexiconImporter(store: store, batchSize: 5_000)
    let cet6Id = BuiltinLexiconCatalog.cet6.id
    let ieltsId = BuiltinLexiconCatalog.ielts.id
    _ = try await importer.importFile(at: cet6URL, sourceId: cet6Id, formatOverride: .customCSV)
    _ = try await importer.importFile(at: ieltsURL, sourceId: ieltsId, formatOverride: .customCSV)

    let sources = [
      LexiconSourceDescriptor(id: cet6Id, name: BuiltinLexiconCatalog.cet6.name, priority: 0, isEnabled: true),
      LexiconSourceDescriptor(id: ieltsId, name: BuiltinLexiconCatalog.ielts.name, priority: 1, isEnabled: true)
    ]
    let matcher = LexiconMatcher(store: store)
    let pipeline = CaptureFilterPipeline()

    func acceptAndExtract(_ text: String, filterCodeTokens: Bool = true) throws -> (FilteredCaptureCandidate, [FilteredCaptureCandidate]) {
      let ev = RawCaptureEvent(
        rawText: text,
        contextSentence: nil,
        contextStatus: .wordOnly,
        captureMode: .passiveClipboard,
        sourceAppBundleId: "com.google.Chrome",
        sourceAppName: "Google Chrome"
      )
      guard case .accepted(let cand) = pipeline.process(ev) else {
        Issue.record("Expected '\(text)' to be accepted by CaptureFilterPipeline")
        struct UnexpectedRejection: Error {}
        throw UnexpectedRejection()
      }
      let words = CaptureFilterPipeline.extractVocabularyCandidates(from: cand, filterCodeTokens: filterCodeTokens)
      return (cand, words)
    }

    // Case 1: 截图中的 5 条真实未匹配短语/长句逐一验证
    let (_, c1) = try acceptAndExtract("compatibility layers or complex configurations.")
    #expect(c1.map { $0.surfaceForm.lowercased() } == ["compatibility", "layers", "complex", "configurations"])
    #expect(c1.allSatisfy { $0.contextSentence == "compatibility layers or complex configurations." })

    let (_, c2) = try acceptAndExtract("break down")
    #expect(c2.map { $0.surfaceForm.lowercased() } == ["break"], "'down' stopword should be filtered out")

    let (_, c3) = try acceptAndExtract("persistent storage")
    #expect(c3.map { $0.surfaceForm.lowercased() } == ["persistent", "storage"])

    let (_, c4) = try acceptAndExtract("graphics rendering")
    #expect(c4.map { $0.surfaceForm.lowercased() } == ["graphics", "rendering"])

    let (_, c5) = try acceptAndExtract("Free Spaced Repetition Scheduler (FSRS)")
    #expect(c5.map { $0.surfaceForm.lowercased() } == ["free", "spaced", "repetition", "scheduler", "fsrs"])

    // 验证 5 条短语提取出的实词在真实 CET-6 / IELTS 词库中的命中表现
    var totalExtracted = 0
    var totalMatched = 0
    for batch in [c1, c2, c3, c4, c5] {
      for word in batch {
        totalExtracted += 1
        if let _ = try await matcher.match(
          surfaceForm: word.surfaceForm,
          lemma: word.lemma,
          contextSentence: word.contextSentence,
          sources: sources
        ) {
          totalMatched += 1
        }
      }
    }
    #expect(totalMatched >= 9, "Expected >= 9 matched words across screenshot phrases (got \(totalMatched)/\(totalExtracted))")

    // Case 2: 纯停用词短语不应拆出任何词（保证批量整理时不会误删原记录）
    let (_, stopOnly) = try acceptAndExtract("in or out of the")
    #expect(stopOnly.isEmpty, "Pure stopword phrase should yield 0 extracted candidates")

    // Case 3: 长句混入代码驼峰标识符时，filterCodeTokens 开关生效
    let (_, mixedFiltered) = try acceptAndExtract("use camelCaseVar or persistent storage in the system", filterCodeTokens: true)
    #expect(mixedFiltered.map { $0.surfaceForm.lowercased() } == ["use", "persistent", "storage", "system"])

    let (_, mixedUnfiltered) = try acceptAndExtract("use camelCaseVar or persistent storage in the system", filterCodeTokens: false)
    #expect(mixedUnfiltered.map { $0.surfaceForm }.contains("camelCaseVar"))

    // Case 4: 同句大小写重复词去重保序
    let (_, deduped) = try acceptAndExtract("Complex layers and complex LAYERS for storage")
    #expect(deduped.map { $0.surfaceForm.lowercased() } == ["complex", "layers", "storage"])

    // Case 5: 连字符词与缩写词处理
    let (_, hyphenAndContraction) = try acceptAndExtract("well-known architecture doesn't fail")
    let hyphenSurfaces = hyphenAndContraction.map { $0.surfaceForm.lowercased() }
    #expect(hyphenSurfaces.contains("well-known"))
    #expect(hyphenSurfaces.contains("architecture"))
    #expect(hyphenSurfaces.contains("fail"))

    // Case 6: 60 秒防抖器与多词提取的交互（同句不同词不互相误杀，重复整句触发去重）
    let dedup = CaptureDeduplicator(windowSeconds: 60)
    let t0 = Date(timeIntervalSince1970: 1_760_000_000)
    for word in c1 {
      let isDup = await dedup.shouldDeduplicate(
        appBundleId: word.sourceAppBundleId,
        normalizedWord: word.lemma ?? word.normalizedWord,
        contextSentence: word.contextSentence,
        at: t0
      )
      #expect(!(isDup), "Distinct word '\(word.surfaceForm)' from same sentence must not be deduplicated on first pass")
    }
    for word in c1 {
      let isDupAgain = await dedup.shouldDeduplicate(
        appBundleId: word.sourceAppBundleId,
        normalizedWord: word.lemma ?? word.normalizedWord,
        contextSentence: word.contextSentence,
        at: t0.addingTimeInterval(15)
      )
      #expect(isDupAgain, "Same word '\(word.surfaceForm)' within 60s must be deduplicated")
    }

    // Case 7: 开头列表编号前缀清洗（如 "2. Ravenfield" -> "Ravenfield"）及 UI 实词拆解过滤 "or"
    let (listCand, _) = try acceptAndExtract("2. Ravenfield")
    #expect(listCand.surfaceForm == "Ravenfield")
    #expect(listCand.normalizedWord == "ravenfield")
    #expect(listCand.textKind == .word)

    let contentWords = CaptureFilterPipeline.extractContentEnglishWords(from: "compatibility layers or complex configurations.")
    #expect(contentWords.map { $0.lowercased() } == ["compatibility", "layers", "complex", "configurations"])
  }
}
