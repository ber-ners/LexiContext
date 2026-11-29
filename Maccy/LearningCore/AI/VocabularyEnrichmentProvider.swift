import Foundation

/// 从对话、句子或短语中提取出的单个核心词汇及其语境释义。
nonisolated public struct ExtractedWordExplanation: Sendable, Codable, Equatable, Identifiable {
  public var id: String { "\(word.lowercased())-\(surfaceForm.lowercased())" }
  public let word: String
  public let surfaceForm: String
  public let phonetic: String?
  public let partOfSpeech: String?
  public let meaning: String
  public let usageNote: String?
  public let contextSentence: String?

  public init(
    word: String,
    surfaceForm: String,
    phonetic: String? = nil,
    partOfSpeech: String? = nil,
    meaning: String,
    usageNote: String? = nil,
    contextSentence: String? = nil
  ) {
    self.word = word
    self.surfaceForm = surfaceForm
    self.phonetic = phonetic
    self.partOfSpeech = partOfSpeech
    self.meaning = meaning
    self.usageNote = usageNote
    self.contextSentence = contextSentence
  }
}

/// 对话/文本批量拆词与逐词解释结果。
nonisolated public struct DialogueWordExtractionResult: Sendable, Codable, Equatable {
  public let topicSummary: String?
  public let words: [ExtractedWordExplanation]
  public let providerName: String
  public let generatedAt: Date

  public init(
    topicSummary: String? = nil,
    words: [ExtractedWordExplanation],
    providerName: String = "DeepSeek AI",
    generatedAt: Date = .now
  ) {
    self.topicSummary = topicSummary
    self.words = words
    self.providerName = providerName
    self.generatedAt = generatedAt
  }
}

/// Phase 2 AI (DeepSeek) 异步增强结果结构。
nonisolated public struct EnrichedVocabularyResult: Sendable, Codable, Equatable {
  public let contextualMeaning: String
  public let morphologyBreakdown: String?
  public let supplementaryExamples: [String]
  public let extractedWords: [ExtractedWordExplanation]
  public let providerName: String
  public let generatedAt: Date

  public init(
    contextualMeaning: String,
    morphologyBreakdown: String? = nil,
    supplementaryExamples: [String] = [],
    extractedWords: [ExtractedWordExplanation] = [],
    providerName: String,
    generatedAt: Date = .now
  ) {
    self.contextualMeaning = contextualMeaning
    self.morphologyBreakdown = morphologyBreakdown
    self.supplementaryExamples = supplementaryExamples
    self.extractedWords = extractedWords
    self.providerName = providerName
    self.generatedAt = generatedAt
  }
}

nonisolated public enum VocabularyEnrichmentError: Error, LocalizedError, Sendable {
  case notConfigured
  case missingAPIKey
  case invalidEndpoint
  case providerUnavailable
  case httpError(statusCode: Int, message: String?)
  case emptyResponse
  case truncatedResponse
  case invalidResponse
  case networkError(String)

  public var errorDescription: String? {
    switch self {
    case .notConfigured:
      return "AI 增强能力尚未启用。"
    case .missingAPIKey:
      return "尚未配置 DeepSeek API Key，请前往「偏好设置 → 通用与捕获」填写。"
    case .invalidEndpoint:
      return "DeepSeek 接口地址无效，请检查偏好设置中的 Base URL。"
    case .providerUnavailable:
      return "AI 增强服务当前不可用。"
    case .httpError(let statusCode, let message):
      if statusCode == 401 {
        return "DeepSeek API Key 无效或已过期（HTTP 401）。"
      } else if statusCode == 402 {
        return "DeepSeek 账户余额不足（HTTP 402）。"
      } else if statusCode == 429 {
        return "DeepSeek 请求过于频繁，请稍后重试（HTTP 429）。"
      }
      if let message, !message.isEmpty {
        return "DeepSeek 请求失败（HTTP \(statusCode)）：\(message)"
      }
      return "DeepSeek 请求失败（HTTP \(statusCode)）。"
    case .emptyResponse:
      return "DeepSeek 未返回释义内容，请重试或检查所选模型。"
    case .truncatedResponse:
      return "DeepSeek 的回复达到输出长度上限，请缩短输入或切换模型后重试。"
    case .invalidResponse:
      return "DeepSeek 返回内容格式异常，请稍后重试。"
    case .networkError(let detail):
      return "网络连接失败：\(detail)"
    }
  }
}

/// 二期 AI（DeepSeek API）扩展协议。
nonisolated public protocol VocabularyEnrichmentProvider: Sendable {
  func enrich(word: String, surfaceForm: String, contextSentence: String?) async throws -> EnrichedVocabularyResult
}

/// 纯本地无网络占位实现（供单元测试或离线环境使用）。
nonisolated public struct LocalPlaceholderEnrichmentProvider: VocabularyEnrichmentProvider {
  public init() {}

  public func enrich(word: String, surfaceForm: String, contextSentence: String?) async throws -> EnrichedVocabularyResult {
    throw VocabularyEnrichmentError.notConfigured
  }
}

/// DeepSeek API 连接配置。
nonisolated public struct DeepSeekEnrichmentConfiguration: Sendable, Equatable {
  public let apiKey: String
  public let baseURL: String
  public let model: String

  public init(
    apiKey: String,
    baseURL: String = "https://api.deepseek.com",
    model: String = "deepseek-chat"
  ) {
    self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    self.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
    self.model = cleanedModel.isEmpty ? "deepseek-chat" : cleanedModel
  }

  public var chatCompletionsURL: URL? {
    var trimmed = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
    guard !trimmed.isEmpty else { return nil }
    if !trimmed.contains("://") {
      trimmed = "https://\(trimmed)"
    }

    let endpointString: String
    if trimmed.hasSuffix("/chat/completions") {
      endpointString = trimmed
    } else if trimmed.hasSuffix("/v1") {
      endpointString = "\(trimmed)/chat/completions"
    } else {
      endpointString = "\(trimmed)/v1/chat/completions"
    }

    guard let url = URL(string: endpointString),
          let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https",
          let host = url.host, !host.isEmpty else {
      return nil
    }
    return url
  }
}

/// DeepSeek Chat Completions 释义增强实现（兼容 OpenAI Chat Completions JSON 模式）。
nonisolated public struct DeepSeekEnrichmentProvider: VocabularyEnrichmentProvider {
  public let configuration: DeepSeekEnrichmentConfiguration
  private let session: URLSession

  public init(configuration: DeepSeekEnrichmentConfiguration, session: URLSession = .shared) {
    self.configuration = configuration
    self.session = session
  }

  public func enrich(
    word: String,
    surfaceForm: String,
    contextSentence: String?
  ) async throws -> EnrichedVocabularyResult {
    guard !configuration.apiKey.isEmpty else {
      throw VocabularyEnrichmentError.missingAPIKey
    }
    guard let url = configuration.chatCompletionsURL else {
      throw VocabularyEnrichmentError.invalidEndpoint
    }

    let wordCount = word.split(whereSeparator: \.isWhitespace).count
    let isSentence = wordCount >= 5
    let isMultiWord = wordCount >= 2
    let systemPrompt: String
    if isSentence {
      systemPrompt = """
      你是面向中文母语者的专业英语精读与词汇老师。
      用户会提供一段完整的英文句子或段落。请完整保留并给出整句话的准确中文翻译与核心解释，再解析句型/语法或语境要点，并提取其中值得学习的实词供用户自行挑选收录。
      请严格返回合法 JSON 对象，不要包含 Markdown 代码块或多余说明，字段如下：
      {
        "contextualMeaning": "完整句子的自然流畅中文翻译与核心语境解释（不超过 180 字）",
        "morphologyBreakdown": "句型结构、关键短语搭配或语境语法要点（不超过 200 字；无需可返回 null）",
        "supplementaryExamples": ["1条语境相近或包含核心表达的自然英文例句（最多2条）"],
        "extractedWords": [
          {
            "word": "单词原形（如 execute，小写）",
            "surfaceForm": "原文中的词形（如 executed）",
            "phonetic": "常见英/美音标（不含斜杠，未知可为 null）",
            "partOfSpeech": "词性缩写（如 n./v./adj./adv.）",
            "meaning": "该单词在当前语境中的精准中文释义（15~45字）",
            "usageNote": "简短固定搭配、词根或语境用法提示（可选，不超过 40 字）",
            "contextSentence": "该单词所在的具体英文原句（可选）"
          }
        ]
      }
      注意：extractedWords 必须跳过 a/an/the/of/to/in/is/are/and/or/you/I 等基础虚词与人名说话人标签，只保留有学习价值的实词（最多 20 个）。
      """
    } else if isMultiWord {
      systemPrompt = """
      你是面向中文母语者的专业英语词汇老师。
      用户会提供一段英文短语或表达，请给出该短语的完整中文解释，同时提取其中的核心英文单词逐一解释，供用户自行选择收录。
      请严格返回合法 JSON 对象，不要包含 Markdown 代码块或多余说明，字段如下：
      {
        "contextualMeaning": "该短语的完整中文释义与语境说明（不超过 100 字）",
        "morphologyBreakdown": "整体词构/搭配或语境要点（不超过 140 字；无需可返回 null）",
        "supplementaryExamples": ["1条自然地道、包含目标词条或核心表达的英文例句（最多2条）"],
        "extractedWords": [
          {
            "word": "单词原形（如 negotiate，小写）",
            "surfaceForm": "原文中的词形（如 negotiated）",
            "phonetic": "常见英/美音标（不含斜杠，未知可为 null）",
            "partOfSpeech": "词性缩写（如 n./v./adj./adv.）",
            "meaning": "该单词在当前语境中的精准中文释义（15~45字）",
            "usageNote": "简短固定搭配、词根或语境用法提示（可选，不超过 40 字）",
            "contextSentence": "该单词所在的具体英文原句（可选）"
          }
        ]
      }
      注意：extractedWords 必须跳过 a/an/the/of/to/in/is/are/and/or/you/I 等基础虚词与人名说话人标签，只保留有学习价值的实词（最多 16 个）。
      """
    } else {
      systemPrompt = """
      你是面向中文母语者的专业英语词典与语境解析助手。
      用户会提供一个英文单词或专有名词（可能附带上下文原句，或开头误带编号前缀）。
      请严格返回合法 JSON 对象，不要包含 Markdown 代码块或多余说明，字段如下：
      {
        "contextualMeaning": "简洁准确的词典风格中文释义（单词标明词性如 n./v./adj.，专有名词/产品/游戏等直接说明译名与所属类别；若有多种常见义项优先给出当前语境最贴切的一项，不超过 90 字）",
        "morphologyBreakdown": "词根词缀拆解、核心实词拆分或技术/语境背景（若无需拆解可返回 null，不超过 150 字）",
        "supplementaryExamples": ["1条自然地道、长度适中且包含目标词条的英文例句（用于复习造句，最多2条）"],
        "extractedWords": []
      }
      如果无法凭拼写和上下文可靠判断词义，请在 contextualMeaning 中说明这一点，仍然返回上述 JSON 对象。此时将 morphologyBreakdown 设为 null，将 supplementaryExamples 设为空数组。
      """
    }

    var userLines: [String] = [
      "目标词条：\(word)"
    ]
    if !surfaceForm.isEmpty, surfaceForm.caseInsensitiveCompare(word) != .orderedSame {
      userLines.append("原文词形：\(surfaceForm)")
    }
    if let sentence = contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines), !sentence.isEmpty {
      userLines.append("上下文原句：\(sentence)")
    } else {
      userLines.append("上下文原句：（无）")
    }

    let isReasoner = configuration.model.lowercased().contains("reasoner")
    let requestBody = ChatCompletionRequest(
      model: configuration.model,
      messages: [
        .init(role: "system", content: systemPrompt),
        .init(role: "user", content: userLines.joined(separator: "\n"))
      ],
      temperature: isReasoner ? nil : 0.2,
      maxTokens: isReasoner ? 2400 : (isSentence ? 1600 : (isMultiWord ? 1100 : 420)),
      responseFormat: isReasoner ? nil : .init(type: "json_object")
    )

    let parsed: EnrichmentJSONPayload = try await requestStructuredJSON(url: url, body: requestBody)

    let meaning = parsed.contextualMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !meaning.isEmpty else {
      throw VocabularyEnrichmentError.invalidResponse
    }
    let breakdown = parsed.morphologyBreakdown?.trimmingCharacters(in: .whitespacesAndNewlines)
    let examples = (parsed.supplementaryExamples ?? [])
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
    let extracted = Self.normalizeExtractedWords(parsed.extractedWords ?? [], defaultSentence: contextSentence)

    return EnrichedVocabularyResult(
      contextualMeaning: meaning,
      morphologyBreakdown: (breakdown?.isEmpty == false) ? breakdown : nil,
      supplementaryExamples: Array(examples.prefix(2)),
      extractedWords: extracted,
      providerName: "DeepSeek AI",
      generatedAt: .now
    )
  }

  /// 从英文对话或段落中提取核心单词并逐词给出语境释义（避免直接整段机翻）。
  public func extractAndExplainWords(
    from dialogueText: String,
    targetWords: [String] = []
  ) async throws -> DialogueWordExtractionResult {
    guard !configuration.apiKey.isEmpty else {
      throw VocabularyEnrichmentError.missingAPIKey
    }
    guard let url = configuration.chatCompletionsURL else {
      throw VocabularyEnrichmentError.invalidEndpoint
    }
    let trimmedDialogue = dialogueText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedDialogue.isEmpty else {
      throw VocabularyEnrichmentError.invalidResponse
    }

    let systemPrompt = """
    你是面向中文母语者的英语精读与词汇导师。
    不要简单地把整段对话直接翻译成中文。你的核心任务是：从用户提供的英文对话或段落中，提取出值得学习的英文实词（跳过 Alice:/User:/A: 等说话人标签，跳过 the/is/and/to/of/you/I 等基础虚词），按词条原形去重后逐个解释。
    请严格返回合法 JSON 对象，不要包含 Markdown 代码块或多余说明：
    {
      "topicSummary": "用不超过 30 字概括这段对话的讨论主题（非整段逐句翻译）",
      "words": [
        {
          "word": "词条原形（小写，如 negotiate）",
          "surfaceForm": "对话原文中的实际词形（如 negotiated）",
          "phonetic": "常见音标（不含斜杠，未知可为 null）",
          "partOfSpeech": "词性（如 n./v./adj./adv.）",
          "meaning": "该词在当前对话语境中的精准中文释义（15~45字，简明清晰）",
          "usageNote": "常见搭配或在该语境中的用法提示（可选，不超过 40 字）",
          "contextSentence": "该单词在对话中出现的完整英文原句（去掉说话人前缀）"
        }
      ]
    }
    """

    var userPrompt = "请从以下英文对话/文本中提取核心单词并逐一解释：\n\n\(trimmedDialogue)"
    if !targetWords.isEmpty {
      userPrompt += "\n\n参考候选词列表（请优先覆盖这些词并可补充遗漏的关键实词）：\(targetWords.prefix(24).joined(separator: ", "))"
    }

    let isReasoner = configuration.model.lowercased().contains("reasoner")
    let requestBody = ChatCompletionRequest(
      model: configuration.model,
      messages: [
        .init(role: "system", content: systemPrompt),
        .init(role: "user", content: userPrompt)
      ],
      temperature: isReasoner ? nil : 0.2,
      maxTokens: isReasoner ? 4096 : 1600,
      responseFormat: isReasoner ? nil : .init(type: "json_object")
    )

    let parsed: DialogueExtractionJSONPayload = try await requestStructuredJSON(
      url: url,
      body: requestBody,
      timeoutSeconds: isReasoner ? 90 : 60
    )

    let normalizedWords = Self.normalizeExtractedWords(parsed.words, defaultSentence: nil)
    guard !normalizedWords.isEmpty else {
      throw VocabularyEnrichmentError.invalidResponse
    }
    let summary = parsed.topicSummary?.trimmingCharacters(in: .whitespacesAndNewlines)

    return DialogueWordExtractionResult(
      topicSummary: (summary?.isEmpty == false) ? summary : nil,
      words: normalizedWords,
      providerName: "DeepSeek AI",
      generatedAt: .now
    )
  }

  /// 验证当前 API Key 与模型连通性。
  public func testConnection() async throws -> String {
    guard !configuration.apiKey.isEmpty else {
      throw VocabularyEnrichmentError.missingAPIKey
    }
    guard let url = configuration.chatCompletionsURL else {
      throw VocabularyEnrichmentError.invalidEndpoint
    }

    let isReasoner = configuration.model.lowercased().contains("reasoner")
    let requestBody = ChatCompletionRequest(
      model: configuration.model,
      messages: [
        .init(role: "user", content: "Reply with OK.")
      ],
      temperature: isReasoner ? nil : 0.0,
      maxTokens: isReasoner ? 64 : 8,
      responseFormat: nil
    )

    let data = try await sendRequest(url: url, body: requestBody)
    let reply = try extractAssistantContent(from: data)
    return reply.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  // MARK: - Networking Helpers

  private func requestStructuredJSON<T: Decodable>(
    url: URL,
    body: ChatCompletionRequest,
    timeoutSeconds: TimeInterval? = nil
  ) async throws -> T {
    var requestBody = body
    for attempt in 1...2 {
      try Task.checkCancellation()
      let data = try await sendRequest(url: url, body: requestBody, timeoutSeconds: timeoutSeconds)
      do {
        let content = try extractAssistantContent(from: data)
        return try decodeStructuredJSON(from: content)
      } catch VocabularyEnrichmentError.emptyResponse where attempt == 1 {
        // JSON 模式下，DeepSeek 可能用空格替代无法识别为 JSON 的输出。
        continue
      } catch VocabularyEnrichmentError.truncatedResponse where attempt == 1 {
        requestBody.maxTokens *= 2
      }
    }
    throw VocabularyEnrichmentError.invalidResponse
  }

  private func sendRequest(url: URL, body: ChatCompletionRequest, timeoutSeconds: TimeInterval? = nil) async throws -> Data {
    let isReasoner = body.model.lowercased().contains("reasoner")
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.timeoutInterval = timeoutSeconds ?? (isReasoner ? 75 : 30)
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(configuration.apiKey)", forHTTPHeaderField: "Authorization")
    request.httpBody = try JSONEncoder().encode(body)

    let maxAttempts = 2
    var lastError: Error = VocabularyEnrichmentError.providerUnavailable

    for attempt in 1...maxAttempts {
      do {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
          throw VocabularyEnrichmentError.invalidResponse
        }
        if (200..<300).contains(http.statusCode) {
          return data
        }
        let apiMessage = (try? JSONDecoder().decode(APIErrorEnvelope.self, from: data))?.error?.message
        let httpErr = VocabularyEnrichmentError.httpError(statusCode: http.statusCode, message: apiMessage)
        let shouldRetry = attempt < maxAttempts && (http.statusCode == 429 || (500...599).contains(http.statusCode))
        if shouldRetry {
          lastError = httpErr
          try? await Task.sleep(for: .milliseconds(600 * attempt))
          continue
        }
        throw httpErr
      } catch let err as VocabularyEnrichmentError {
        throw err
      } catch is CancellationError {
        throw CancellationError()
      } catch {
        let (netErr, shouldRetry) = Self.classifyNetworkError(error, url: url)
        if shouldRetry && attempt < maxAttempts {
          lastError = netErr
          try? await Task.sleep(for: .milliseconds(600 * attempt))
          continue
        }
        throw netErr
      }
    }

    throw lastError
  }

  private static func classifyNetworkError(_ error: Error, url: URL) -> (VocabularyEnrichmentError, Bool) {
    guard let urlError = error as? URLError else {
      return (.networkError(error.localizedDescription), true)
    }
    let host = url.host() ?? url.absoluteString
    switch urlError.code {
    case .secureConnectionFailed,
         .serverCertificateHasBadDate,
         .serverCertificateUntrusted,
         .serverCertificateHasUnknownRoot,
         .serverCertificateNotYetValid,
         .clientCertificateRejected,
         .clientCertificateRequired:
      return (
        .networkError("\(urlError.localizedDescription)（主机：\(host)；请检查接口地址是否完整，或检查代理/VPN 的 TLS 节点）"),
        false
      )
    case .badURL, .unsupportedURL:
      return (.invalidEndpoint, false)
    default:
      return (.networkError(urlError.localizedDescription), true)
    }
  }

  private func extractAssistantContent(from data: Data) throws -> String {
    guard let decoded = try? JSONDecoder().decode(ChatCompletionResponse.self, from: data),
          let choice = decoded.choices.first else {
      throw VocabularyEnrichmentError.invalidResponse
    }
    switch choice.finishReason {
    case "length":
      throw VocabularyEnrichmentError.truncatedResponse
    case nil, "stop":
      break
    default:
      throw VocabularyEnrichmentError.invalidResponse
    }
    guard let content = choice.message.content,
          !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw VocabularyEnrichmentError.emptyResponse
    }
    return content
  }

  private func decodeStructuredJSON<T: Decodable>(from rawContent: String) throws -> T {
    var cleaned = rawContent.trimmingCharacters(in: .whitespacesAndNewlines)
    if cleaned.hasPrefix("```") {
      if let firstNewline = cleaned.firstIndex(of: "\n") {
        cleaned = String(cleaned[cleaned.index(after: firstNewline)...])
      }
      if cleaned.hasSuffix("```") {
        cleaned = String(cleaned.dropLast(3))
      }
      cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    if let jsonData = cleaned.data(using: .utf8),
       let payload = try? JSONDecoder().decode(T.self, from: jsonData) {
      return payload
    }

    if let start = cleaned.firstIndex(of: "{"),
       let end = cleaned.lastIndex(of: "}"),
       start <= end,
       let sliceData = String(cleaned[start...end]).data(using: .utf8),
       let payload = try? JSONDecoder().decode(T.self, from: sliceData) {
      return payload
    }

    throw VocabularyEnrichmentError.invalidResponse
  }

  private static func normalizeExtractedWords(
    _ rawItems: [ExtractedWordPayload],
    defaultSentence: String?
  ) -> [ExtractedWordExplanation] {
    var seen = Set<String>()
    var results: [ExtractedWordExplanation] = []
    let fallbackSentence = defaultSentence?.trimmingCharacters(in: .whitespacesAndNewlines)

    for item in rawItems {
      let cleanedWord = item.word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      let cleanedMeaning = item.meaning.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !cleanedWord.isEmpty, !cleanedMeaning.isEmpty else { continue }
      guard seen.insert(cleanedWord).inserted else { continue }

      let cleanedSurface = item.surfaceForm?.trimmingCharacters(in: .whitespacesAndNewlines)
      let surface = (cleanedSurface?.isEmpty == false) ? cleanedSurface! : cleanedWord
      let phonetic = item.phonetic?.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
      let pos = item.partOfSpeech?.trimmingCharacters(in: .whitespacesAndNewlines)
      let note = item.usageNote?.trimmingCharacters(in: .whitespacesAndNewlines)
      let sentence = item.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines)
      let resolvedSentence = (sentence?.isEmpty == false) ? sentence : ((fallbackSentence?.isEmpty == false) ? fallbackSentence : nil)

      results.append(ExtractedWordExplanation(
        word: cleanedWord,
        surfaceForm: surface,
        phonetic: (phonetic?.isEmpty == false) ? phonetic : nil,
        partOfSpeech: (pos?.isEmpty == false) ? pos : nil,
        meaning: cleanedMeaning,
        usageNote: (note?.isEmpty == false) ? note : nil,
        contextSentence: resolvedSentence
      ))
    }
    return results
  }

  // MARK: - Wire Models

  private struct ChatCompletionRequest: Encodable {
    struct Message: Encodable {
      let role: String
      let content: String
    }

    struct ResponseFormat: Encodable {
      let type: String
    }

    let model: String
    let messages: [Message]
    let temperature: Double?
    var maxTokens: Int
    let responseFormat: ResponseFormat?

    enum CodingKeys: String, CodingKey {
      case model
      case messages
      case temperature
      case maxTokens = "max_tokens"
      case responseFormat = "response_format"
    }
  }

  private struct ChatCompletionResponse: Decodable {
    struct Choice: Decodable {
      struct Message: Decodable {
        let content: String?
      }
      let message: Message
      let finishReason: String?

      enum CodingKeys: String, CodingKey {
        case message
        case finishReason = "finish_reason"
      }
    }
    let choices: [Choice]
  }

  private struct APIErrorEnvelope: Decodable {
    struct APIError: Decodable {
      let message: String?
    }
    let error: APIError?
  }

  private struct ExtractedWordPayload: Decodable {
    let word: String
    let surfaceForm: String?
    let phonetic: String?
    let partOfSpeech: String?
    let meaning: String
    let usageNote: String?
    let contextSentence: String?
  }

  private struct EnrichmentJSONPayload: Decodable {
    let contextualMeaning: String
    let morphologyBreakdown: String?
    let supplementaryExamples: [String]?
    let extractedWords: [ExtractedWordPayload]?
  }

  private struct DialogueExtractionJSONPayload: Decodable {
    let topicSummary: String?
    let words: [ExtractedWordPayload]
  }
}
