import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

extension VocabularyDetailPane {
  // MARK: - Offline Collocation & Dictionary Parsing Helpers

  /// 从系统词典的 `‹argument, speech, humour›` 搭配括号中提取自然英文词组。
  nonisolated static func extractDictionaryCollocations(
    from raw: String,
    headword: String,
    posHint: String
  ) -> [String] {
    guard !headword.isEmpty, let regex = Self.collocationBracketRegex else { return [] }
    let range = NSRange(raw.startIndex..<raw.endIndex, in: raw)
    let matches = regex.matches(in: raw, options: [], range: range)
    let isAdjective = posHint.contains("adj") || raw.lowercased().contains("adjective")
    let isVerb = !isAdjective && (posHint.contains("v.") || posHint.contains("vt") || posHint.contains("vi"))

    var results: [String] = []
    var seen = Set<String>()

    for match in matches {
      guard match.numberOfRanges > 1,
            let groupRange = Range(match.range(at: 1), in: raw) else { continue }
      let content = String(raw[groupRange])
      let parts = content.components(separatedBy: CharacterSet(charactersIn: ",;/"))
      for part in parts {
        let cleaned = part
          .replacingOccurrences(of: "\\([^)]*\\)", with: "", options: .regularExpression)
          .trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count >= 3, cleaned.count <= 28 else { continue }
        // 仅保留纯英文搭配词（排除纯符号或中文注释）
        let isAsciiWordPhrase = cleaned.unicodeScalars.allSatisfy { scalar in
          CharacterSet.letters.contains(scalar) || scalar == " " || scalar == "-"
        } && cleaned.range(of: "[A-Za-z]{2,}", options: .regularExpression) != nil
        guard isAsciiWordPhrase else { continue }
        guard cleaned.lowercased() != headword.lowercased() else { continue }

        let combined: String
        if cleaned.lowercased().contains(headword.lowercased()) {
          combined = cleaned
        } else if isAdjective || isVerb {
          combined = "\(headword) \(cleaned)"
        } else {
          combined = "\(headword) \(cleaned)"
        }

        if seen.insert(combined.lowercased()).inserted {
          results.append(combined)
          if results.count >= 8 { return results }
        }
      }
    }
    return results
  }

  /// 从捕获原句与词库例句中提取包含目标词的 2 词自然搭配短语（如 `remained ambiguous`）。
  nonisolated static func extractContextChunks(from sentence: String, targetWord: String) -> [String] {
    let stopwords: Set<String> = [
      "a", "an", "the", "and", "or", "but", "of", "to", "in", "on", "at", "for", "with", "by",
      "from", "as", "is", "are", "was", "were", "be", "been", "being", "that", "this", "these",
      "those", "it", "its", "he", "she", "they", "we", "you", "i", "his", "her", "their", "our",
      "my", "your", "very", "so", "too", "quite", "just", "not", "no", "until", "while", "when"
    ]
    let tokens = sentence
      .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-'")).inverted)
      .filter { !$0.isEmpty }
    let targetLower = targetWord.lowercased()
    var chunks: [String] = []

    for index in tokens.indices {
      let token = tokens[index]
      let lower = token.lowercased()
      guard lower == targetLower || (targetLower.count >= 4 && lower.hasPrefix(targetLower)) else { continue }

      if index > 0 {
        let prev = tokens[index - 1]
        if prev.count >= 3 && !stopwords.contains(prev.lowercased()) {
          chunks.append("\(prev.lowercased()) \(token.lowercased())")
        }
      }
      if index + 1 < tokens.count {
        let next = tokens[index + 1]
        if next.count >= 3 && !stopwords.contains(next.lowercased()) {
          chunks.append("\(token.lowercased()) \(next.lowercased())")
        }
      }
    }
    return chunks
  }

  /// 后台构建离线高频搭配列表（避免在主线程 body 重跑正则）。
  nonisolated static func buildCollocations(
    dictText: String?,
    headword: String,
    posHint: String,
    sentences: [String]
  ) -> [String] {
    var seen = Set<String>()
    var phrases: [String] = []
    let trimmedHeadword = headword.trimmingCharacters(in: .whitespacesAndNewlines)
    let lowerPos = posHint.lowercased()

    if let dictText, !dictText.isEmpty {
      let extracted = extractDictionaryCollocations(from: dictText, headword: trimmedHeadword, posHint: lowerPos)
      for phrase in extracted {
        if seen.insert(phrase.lowercased()).inserted {
          phrases.append(phrase)
          if phrases.count >= 8 { return phrases }
        }
      }
    }

    for sentence in sentences {
      for chunk in extractContextChunks(from: sentence, targetWord: trimmedHeadword) {
        if seen.insert(chunk.lowercased()).inserted {
          phrases.append(chunk)
          if phrases.count >= 8 { return phrases }
        }
      }
    }
    return phrases
  }

  /// 推导英文词干前缀，用于在本地词库中离线检索同族/衍生词。
  nonisolated static func deriveWordFamilyStem(from normalizedWord: String) -> String? {
    let word = normalizedWord.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    guard word.count >= 5, !word.contains(" ") else { return nil }
    let suffixes = [
      "iveness", "isation", "ization", "ational", "ibility", "ability",
      "iously", "ously", "ation", "ition", "ment", "ness", "ious", "eous",
      "able", "ible", "ical", "ally", "ance", "ence", "ancy", "ency",
      "ity", "ous", "ive", "ing", "ize", "ise", "ful", "less", "al", "ic", "ly", "ed", "er", "or"
    ]
    for suffix in suffixes {
      if word.hasSuffix(suffix) {
        let candidate = String(word.dropLast(suffix.count))
        if candidate.count >= 4 {
          return candidate
        }
      }
    }
    return String(word.prefix(min(word.count - 1, max(4, word.count - 2))))
  }

  /// 从系统词典文本的 `DERIVATIVES` 区块提取衍生词（如 `ambiguity`, `ambiguously`）。
  nonisolated static func extractDictionaryDerivatives(from raw: String) -> [String] {
    guard let range = raw.range(of: "DERIVATIVES", options: .caseInsensitive) else { return [] }
    let tail = String(raw[range.upperBound...])
    let stopRange = tail.range(of: "ORIGIN", options: .caseInsensitive)
    let slice = stopRange.map { String(tail[..<$0.lowerBound]) } ?? tail
    let tokens = slice
      .components(separatedBy: CharacterSet.letters.inverted)
      .filter { $0.count >= 4 && $0.allSatisfy(\.isASCII) }
    var seen = Set<String>()
    return tokens.filter { seen.insert($0.lowercased()).inserted }
  }

  /// 将 macOS `DCSCopyTextDefinition` 返回的单行原始文本清洗并拆分为清晰的分条释义。
  nonisolated static func formatSystemDictionaryLines(_ raw: String, headword: String) -> [String] {
    var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)

    // 1. 去掉开头重复的词头与 `| BrE ..., AmE ... |` 音标前缀
    if let pipeRegex = Self.pipePrefixRegex {
      let range = NSRange(text.startIndex..<text.endIndex, in: text)
      text = pipeRegex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
    } else if text.lowercased().hasPrefix(headword.lowercased()) {
      text = String(text.dropFirst(headword.count)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // 2. 在带圈序号（①-⑩）、分节符与词性标题前插入换行，避免全部粘连成一段
    let breakRegexes = [Self.breakCircleRegex, Self.breakBulletRegex, Self.breakSectionRegex]
    for regex in breakRegexes {
      if let regex {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "\n$1")
      }
    }

    // 3. 清理牛津英汉词典混排在中文释义后的汉语拼音标注（仅匹配含声调变音符的拼音词串，不误伤英文）
    if let pinyinRegex = Self.pinyinRegex {
      let range = NSRange(text.startIndex..<text.endIndex, in: text)
      text = pinyinRegex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: " ")
    }

    // 4. 规整空白与尖括号搭配间距，拆分为干净的条目数组
    return text
      .components(separatedBy: .newlines)
      .map { line in
        line
          .replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
          .replacingOccurrences(of: "‹", with: " · ‹")
          .replacingOccurrences(of: "  · ", with: " · ")
          .trimmingCharacters(in: .whitespacesAndNewlines)
      }
      .filter { !$0.isEmpty }
  }

  /// 精简多变体音标（如 `/'skedʒul; (canadian) 'ʃedʒul/` 只保留首选音标），避免排版冗长。
  nonisolated static func compactPhonetic(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
    let firstPart = trimmed.components(separatedBy: CharacterSet(charactersIn: ";,")).first?
      .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
    return (firstPart?.isEmpty == false) ? firstPart! : trimmed
  }

  /// 为短语逐词拆解提取系统词典首条有效释义（去除 `A.` / `▸ 例句` 与括号英文说明，保持卡片干净易读）。
  nonisolated static func systemDictionarySummaryLine(_ raw: String, headword: String) -> String? {
    let lines = formatSystemDictionaryLines(raw, headword: headword)
    guard !lines.isEmpty else { return nil }

    let containsCJK: (String) -> Bool = { str in
      str.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
    }

    let cleanLine: (String) -> String = { input in
      var s = input
      // 去掉 `▸` 及之后例句
      if let arrowIdx = s.firstIndex(where: { $0 == "▸" || $0 == "▶" }) {
        s = String(s[..<arrowIdx])
      }
      // 去掉开头 `A. `、`B. `、`① ` 等编号前缀
      s = s.replacingOccurrences(of: #"^(?:[A-Z]\.\s+|[①②③④⑤⑥⑦⑧⑨⑩]\s*)"#, with: "", options: .regularExpression)
      // 去掉带括号的纯英文使用域说明（如 `(from trap, wreckage, rubble)`）
      s = s.replacingOccurrences(of: #"\([A-Za-z0-9,\s;/\-']+\)"#, with: "", options: .regularExpression)
      s = s.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
      return s.trimmingCharacters(in: CharacterSet(charactersIn: " ·;；,"))
    }

    var picked: [String] = []
    for line in lines {
      let cleaned = cleanLine(line)
      guard !cleaned.isEmpty else { continue }
      if containsCJK(cleaned) {
        picked.append(cleaned)
        if picked.count >= 2 { break }
      } else if picked.isEmpty && cleaned.count <= 24 {
        picked.append(cleaned)
      }
    }

    if picked.isEmpty {
      return cleanLine(lines[0])
    }
    return picked.joined(separator: "；")
  }

}
