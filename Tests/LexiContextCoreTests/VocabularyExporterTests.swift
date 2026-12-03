import Foundation
import Testing
@testable import LexiContextCore

@Suite("Vocabulary Exporter Tests")
struct VocabularyExporterTests {
  private func makeItem(
    word: String = "resilient",
    lexicon: String? = "IELTS",
    createdAt: Date = Date(timeIntervalSince1970: 1_800_000_000)
  ) -> ExportableVocabulary {
    ExportableVocabulary(
      word: word,
      displayWord: word,
      phonetic: "/rɪˈzɪliənt/",
      partOfSpeech: "adj.",
      meaning: "有韧性的\n能快速恢复的",
      contextSentence: "She stayed resilient\tthrough the setback.\nThen she smiled.",
      sourceAppName: "Safari",
      lexiconName: lexicon,
      tags: ["高频 词", "exam:ielts"],
      fsrsState: "复习中",
      stability: 12.34,
      reps: 5,
      lapses: 1,
      dueAt: Date(timeIntervalSince1970: 1_800_864_000),
      createdAt: createdAt,
      mnemonicNote: "re + silient → 反弹"
    )
  }

  @Test func ankiTSVColumnsAndFieldEscaping() {
    let output = AnkiTSVExporter.export([makeItem()])
    let lines = output.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines.count == 2)
    #expect(lines[0] == AnkiTSVExporter.header.joined(separator: "\t"))

    let columns = lines[1].split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
    #expect(columns.count == AnkiTSVExporter.header.count)
    #expect(columns[0] == "resilient")
    #expect(columns[1] == "/rɪˈzɪliənt/")
    #expect(columns[2] == "有韧性的<br>能快速恢复的")
    #expect(columns[3] == "She stayed resilient&#9;through the setback.<br>Then she smiled.")
    #expect(columns[4] == "Safari")
    #expect(columns[5] == "IELTS")
    #expect(columns[6] == "高频_词 exam_ielts")
    #expect(columns[7] == "复习中")
    #expect(columns[8] == "5")
    #expect(columns[9] == "1")
    #expect(columns[10].isEmpty == false)
    #expect(columns[11] == "re + silient → 反弹")

    #expect(
      AnkiTSVExporter.escape("<b>&</b>\tA\nB\r\nC")
        == "&lt;b&gt;&amp;&lt;/b&gt;&#9;A<br>B<br>C"
    )
    #expect(AnkiTSVExporter.escape(nil) == "")
    #expect(AnkiTSVExporter.sanitizeTag(" 高频 词 ") == "高频_词")
    #expect(AnkiTSVExporter.sanitizeTag("exam:ielts") == "exam_ielts")
    #expect(AnkiTSVExporter.sanitizeTag("  ") == nil)
    #expect(AnkiTSVExporter.sanitizedTags(["", " exam:ielts "]) == ["exam_ielts"])
  }

  @Test func ankiTSVExportsEveryRecord() {
    let output = AnkiTSVExporter.export([makeItem(word: "alpha"), makeItem(word: "beta")])
    let lines = output.split(separator: "\n", omittingEmptySubsequences: false)
    #expect(lines.count == 3)
    #expect(lines[1].hasPrefix("alpha\t"))
    #expect(lines[2].hasPrefix("beta\t"))
  }

  @Test func markdownExportGroupsByDateAndLexicon() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let day1 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 9))!
    let day2 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 21, hour: 9))!
    let items = [
      makeItem(word: "alpha", lexicon: "IELTS", createdAt: day1),
      makeItem(word: "beta", lexicon: "CET-6", createdAt: day2),
      makeItem(word: "gamma", lexicon: nil, createdAt: day2)
    ]

    let byDate = MarkdownExporter.export(items, grouping: .date, calendar: calendar)
    #expect(byDate.hasPrefix("# RiC 复习笔记"))
    #expect(byDate.contains("共 3 条词条"))
    #expect(byDate.contains("## 2026-11-20"))
    #expect(byDate.contains("## 2026-11-21"))
    #expect(byDate.contains("### alpha /rɪˈzɪliənt/"))
    #expect(byDate.contains("- **释义**：有韧性的 能快速恢复的"))
    #expect(byDate.contains("- **原句**：She stayed resilient through the setback. Then she smiled."))
    #expect(byDate.contains("- **来源**：Safari"))
    #expect(byDate.contains("- **FSRS**：复习中 · 复习 5 次 · 遗忘 1 次"))
    #expect(byDate.contains("- **助记**：re + silient → 反弹"))
    #expect(
      byDate.range(of: "## 2026-11-21")!.lowerBound
        < byDate.range(of: "## 2026-11-20")!.lowerBound
    )

    let byLexicon = MarkdownExporter.export(items, grouping: .lexicon, calendar: calendar)
    #expect(byLexicon.contains("## CET-6"))
    #expect(byLexicon.contains("## IELTS"))
    #expect(byLexicon.contains("## 未分类"))
    #expect(byLexicon.contains("- **词库**：IELTS"))
    #expect(byLexicon.contains("- **标签**：高频 词, exam:ielts"))
  }
}
