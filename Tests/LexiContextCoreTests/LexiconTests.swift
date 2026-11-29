import Foundation
import Testing
@testable import LexiContextCore

private func makeTempFile(name: String, content: String) throws -> URL {
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LexiContextTests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  let url = dir.appendingPathComponent(name)
  try content.write(to: url, atomically: true, encoding: .utf8)
  return url
}

@Suite("Lexicon Tests")
struct LexiconTests {
  @Test func ecdictAndPriorityMatching() async throws {
    do {
      let store = try LexiconStore(inMemory: true)
      // 使用较小的 chunkSize 验证流式分块跨越引号和行边界的解析正确性
      let importer = LexiconImporter(store: store, batchSize: 2, chunkSize: 64)
      let sourceId = UUID()

      let csv = """
      word,phonetic,definition,translation,pos,collins,oxford,tag,bnc,frq,exchange
      ephemeral,ɪˈfemərəl,"lasting for a ""very"" short time","adj. 短暂的，转瞬即逝的\\nn. 短命事物",a,2,0,gre toefl,12000,15000,
      run,rʌn,"move at a speed faster than a walk","v. 跑；运行",v,5,1,zk gk cet4,300,280,p:ran/d:ran/i:running/3:runs
      study,ˈstʌdi,"devote time to acquiring knowledge","v. 学习；研究",v,5,1,zk gk cet4,400,350,p:studied/d:studied/i:studying/3:studies
      stop,stɒp,"come to an end","v. 停止",v,5,1,zk gk,250,240,p:stopped/d:stopped/i:stopping/3:stops
      """

      let url = try makeTempFile(name: "ecdict_sample.csv", content: csv)
      let headerInfo = try LexiconImporter.inspectHeaders(at: url)
      #expect(headerInfo.isECDICT, "8KB header inspection should detect ECDICT")

      let summary = try await importer.importFile(at: url, sourceId: sourceId)
      #expect(summary.detectedFormat == .ecdictCSV, "ECDICT format detection")
      #expect(summary.importedCount == 4, "ECDICT imported count")
      let count = try await store.entryCount(forSourceId: sourceId)
      #expect(count == 4, "SQLite entryCount")

      let matcher = LexiconMatcher(store: store)
      let sources = [LexiconSourceDescriptor(id: sourceId, name: "ECDICT", priority: 0, isEnabled: true)]

      let exact = try await matcher.match(surfaceForm: "Ephemeral", sources: sources)
      #expect(exact?.entry.normalizedWord == "ephemeral", "Case-insensitive exact match")
      #expect(exact?.strategy == .exactSurface)
      #expect(exact?.entry.tags.contains("gre") == true, "Tag parsed")
      #expect(exact?.entry.tags.contains("Collins-2") == true, "Collins tag parsed")

      let irregular = try await matcher.match(
        surfaceForm: "ran",
        contextSentence: "She ran across the quiet street before dawn.",
        sources: sources
      )
      #expect(irregular?.entry.normalizedWord == "run", "Irregular verb lemma match")
      #expect(irregular?.strategy == .exactLemma)

      let studies = try await matcher.match(surfaceForm: "studies", sources: sources)
      #expect(studies?.entry.normalizedWord == "study", "Inflection studies -> study")

      let stopped = try await matcher.match(surfaceForm: "stopped", sources: sources)
      #expect(stopped?.entry.normalizedWord == "stop", "Inflection stopped -> stop")

      let adverb = try await matcher.match(surfaceForm: "ephemerally", sources: sources)
      #expect(adverb?.entry.normalizedWord == "ephemeral", "Suffix ephemerally -> ephemeral")
    }

    do {
      let store = try LexiconStore(inMemory: true)
      let importer = LexiconImporter(store: store, batchSize: 2, chunkSize: 32)
      let highPriorityId = UUID()
      let lowPriorityId = UUID()

      let jsonContent = """
      [
        {"word": "resilient", "phonetic": "rɪˈzɪliənt", "pos": "adj.", "meaning": "有韧性的（高优词库）", "tags": ["IELTS"]},
        {"word": "resilience", "phonetic": "rɪˈzɪliəns", "pos": "n.", "meaning": "韧性；恢复力", "tags": ["IELTS"]}
      ]
      """
      let txtContent = """
      # IELTS target list
      resilient\t有弹性的（低优词库）
      ubiquitous\t无处不在的
      """

      let jsonURL = try makeTempFile(name: "custom.json", content: jsonContent)
      let txtURL = try makeTempFile(name: "ielts.txt", content: txtContent)

      let s1 = try await importer.importFile(at: jsonURL, sourceId: highPriorityId)
      let s2 = try await importer.importFile(at: txtURL, sourceId: lowPriorityId)

      #expect(s1.importedCount == 2)
      #expect(s2.importedCount == 2)

      let matcher = LexiconMatcher(store: store)
      let sources = [
        LexiconSourceDescriptor(id: lowPriorityId, name: "TXT词表", priority: 10, isEnabled: true),
        LexiconSourceDescriptor(id: highPriorityId, name: "JSON精编", priority: 1, isEnabled: true)
      ]

      let matched = try await matcher.match(surfaceForm: "resilient", sources: sources)
      #expect(matched?.sourceName == "JSON精编")
      #expect(matched?.entry.meaning == "有韧性的（高优词库）")

      let searchResults = try await matcher.search(query: "resil", sources: sources, limit: 10)
      #expect(searchResults.count >= 2, "Prefix search count")
      #expect(searchResults.first?.entry.normalizedWord == "resilient")

      try await store.deleteEntries(forSourceId: highPriorityId)
      let remaining = try await store.entryCount(forSourceId: highPriorityId)
      #expect(remaining == 0)

      let fallbackMatch = try await matcher.match(surfaceForm: "resilient", sources: sources)
      #expect(fallbackMatch?.sourceName == "TXT词表")
    }
  }

  // MARK: - 2. Capture Filter Pipeline, Window Offset Extraction & Deduplication Tests

}
