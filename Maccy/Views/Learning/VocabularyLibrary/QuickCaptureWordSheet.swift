import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

// MARK: - Dedicated Quick Capture Sheet (⌘N / + 收录单词)

struct QuickCaptureWordSheet: View {
  let onAdded: (Vocabulary) -> Void
  var onSwitchToDialogueExtractor: ((String) -> Void)? = nil

  @Environment(\.dismiss) var dismiss
  @State var apiKeyStore = DeepSeekAPIKeyStore.shared
  @State var repository = LearningRepository.shared
  @State var speech = SpeechSynthesizerService.shared

  @State var wordInput: String = ""
  @State var sentenceInput: String = ""
  @State var results: [(entry: LexiconEntry, sourceName: String)] = []
  @State var isSearching: Bool = false
  @FocusState var isWordFieldFocused: Bool

  var detectedMultiWordTokens: [String] {
    let trimmed = wordInput.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.split(whereSeparator: \.isWhitespace).count >= 2 else { return [] }
    return CaptureFilterPipeline.extractContentEnglishWords(from: trimmed)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("查词并收录到词汇库")
          .font(.headline)
        Spacer()
        Button("关闭") {
          speech.stop()
          dismiss()
        }
        .keyboardShortcut(.cancelAction)
      }

      // 词头输入栏
      HStack(spacing: 8) {
        Image(systemName: "magnifyingglass")
          .font(.subheadline)
          .foregroundStyle(LearningTheme.secondaryText)
        TextField("输入英文单词或词组，实时检索本地词库…", text: $wordInput)
          .textFieldStyle(.plain)
          .font(.title3)
          .focused($isWordFieldFocused)
          .onSubmit {
            addDirectWord()
          }
        if !wordInput.isEmpty {
          Button {
            wordInput = ""
            results = []
          } label: {
            Image(systemName: "xmark.circle.fill")
              .foregroundStyle(LearningTheme.tertiaryText)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 9)
      .background(LearningTheme.surfaceBackground, in: RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)
          .strokeBorder(LearningTheme.brandPink.opacity(0.35), lineWidth: 1)
      )

      // 多词对话/句子检测提示条：引导提取单词并逐词解释，避免直接把整段对话当一条生词
      if detectedMultiWordTokens.count >= 2, let onSwitchToDialogueExtractor {
        HStack(spacing: 10) {
          Image(systemName: "text.word.spacing")
            .font(.subheadline)
            .foregroundStyle(ColorLearningTheme.brandPink)
          VStack(alignment: .leading, spacing: 2) {
            Text("检测到句子或对话（可提取 \(detectedMultiWordTokens.count) 个核心单词）")
              .font(.caption.weight(.semibold))
              .foregroundStyle(LearningTheme.primaryText)
            Text("建议拆出单词并逐词解释，而非整段直接入库或直译。")
              .font(.caption2)
              .foregroundStyle(LearningTheme.secondaryText)
          }
          Spacer()
          Button("提取单词并解释") {
            let captured = wordInput
            speech.stop()
            dismiss()
            onSwitchToDialogueExtractor(captured)
          }
          .buttonStyle(.borderedProminent)
          .tint(LearningTheme.brandPink)
          .controlSize(.small)
        }
        .padding(10)
        .background(ColorLearningTheme.brandPink.opacity(0.08), in: RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)
            .strokeBorder(ColorLearningTheme.brandPink.opacity(0.24), lineWidth: 0.75)
        )
      }

      // 可选原句输入
      VStack(alignment: .leading, spacing: 4) {
        Text("附带原句语境（可选）")
          .font(.caption.weight(.medium))
          .foregroundStyle(LearningTheme.secondaryText)
        TextField("粘贴或输入包含该词的原句…", text: $sentenceInput, axis: .vertical)
          .textFieldStyle(.plain)
          .font(.subheadline)
          .lineLimit(2...4)
          .padding(.horizontal, 10)
          .padding(.vertical, 7)
          .background(LearningTheme.surfaceBackground, in: RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)
              .strokeBorder(LearningTheme.hairlineBorder, lineWidth: 1)
          )
      }

      // 竖向完整检索结果列表
      Group {
        if wordInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          ContentUnavailableView(
            "输入英文开始查词",
            systemImage: "character.book.closed",
            description: Text("实时检索本地已启用词库，支持试听发音与一键加入今天的学习列表。")
          )
        } else if isSearching && results.isEmpty {
          HStack(spacing: 8) {
            ProgressView()
              .controlSize(.small)
            Text("正在检索本地词库…")
              .font(.caption)
              .foregroundStyle(LearningTheme.secondaryText)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if results.isEmpty {
          ContentUnavailableView(
            "本地词库未命中",
            systemImage: "doc.text.magnifyingglass",
            description: Text("仍可直接点击右下角「加入词汇库」，后续可手动补充释义或绑定词库。")
          )
        } else {
          List(results, id: \.entry.id) { item in
            let speakToken = "lookup:\(item.entry.id)"
            let isPlaying = speech.isPlaying(token: speakToken)
            HStack(alignment: .top, spacing: 10) {
              VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                  Text(item.entry.word)
                    .font(.headline)
                  if let phonetic = item.entry.phonetic, !phonetic.isEmpty {
                    Text("/\(phonetic)/")
                      .font(.caption)
                      .foregroundStyle(LearningTheme.secondaryText)
                  }
                  if let pos = item.entry.pos, !pos.isEmpty {
                    SubtleTagPill(pos, tint: LearningTheme.secondaryText)
                  }
                  SubtleTagPill(item.sourceName, tint: LearningTheme.accent)
                }

                if let meaning = item.entry.meaning, !meaning.isEmpty {
                  Text(meaning.replacingOccurrences(of: "\\n", with: "\n"))
                    .font(.callout)
                    .foregroundStyle(LearningTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                }
              }

              Spacer(minLength: 8)

              HStack(spacing: 6) {
                Button {
                  speech.toggleSpeak(
                    item.entry.word,
                    accent: speech.preferredAccent,
                    rate: SpeechSynthesizerService.normalRate,
                    token: speakToken
                  )
                } label: {
                  Image(systemName: isPlaying ? "stop.fill" : "speaker.wave.2.fill")
                    .font(.caption)
                    .foregroundStyle(isPlaying ? LearningTheme.brandPink : LearningTheme.secondaryText)
                    .frame(width: 24, height: 24)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("试听发音")

                Button("收录") {
                  addMatchedEntry(item)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
              }
            }
            .padding(.vertical, 6)
          }
          .listStyle(.inset)
          .scrollIndicators(.hidden)
          .clipShape(RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)
              .strokeBorder(LearningTheme.hairlineBorder, lineWidth: 1)
          )
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)

      // 底部操作栏
      HStack {
        Text("按 Enter 可直接收录当前输入的单词")
          .font(.caption)
          .foregroundStyle(LearningTheme.tertiaryText)
        Spacer()
        Button("加入词汇库") {
          addDirectWord()
        }
        .buttonStyle(.borderedProminent)
        .disabled(wordInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }
    .padding(18)
    .frame(width: 560, height: 480)
    .onAppear {
      isWordFieldFocused = true
    }
    .onChange(of: wordInput) { _, newValue in
      runSearch(newValue)
    }
  }

  func runSearch(_ text: String) {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      results = []
      isSearching = false
      return
    }
    let sources = repository.enabledLexiconDescriptors()
    isSearching = true
    Task {
      let matcher = LexiconMatcher(store: Storage.shared.lexiconStore)
      let found = (try? await matcher.search(query: trimmed, sources: sources, limit: 20)) ?? []
      await MainActor.run {
        if wordInput.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed {
          results = found
          isSearching = false
        }
      }
    }
  }

  func addMatchedEntry(_ item: (entry: LexiconEntry, sourceName: String)) {
    let match = LexiconMatchResult(entry: item.entry, sourceName: item.sourceName, strategy: .exactSurface)
    let surface = wordInput.trimmingCharacters(in: .whitespacesAndNewlines)
    let vocab = repository.addManualVocabulary(
      word: item.entry.word,
      surfaceForm: surface.isEmpty ? item.entry.word : surface,
      contextSentence: sentenceInput,
      matchResult: match
    )
    speech.stop()
    onAdded(vocab)
    dismiss()
  }

  func addDirectWord() {
    let trimmed = wordInput.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    let sentence = sentenceInput
    let sources = repository.enabledLexiconDescriptors()
    Task {
      let matcher = LexiconMatcher(store: Storage.shared.lexiconStore)
      let matched = try? await matcher.match(
        surfaceForm: trimmed,
        contextSentence: sentence.isEmpty ? nil : sentence,
        sources: sources
      )
      await MainActor.run {
        let vocab = repository.addManualVocabulary(
          word: trimmed,
          surfaceForm: trimmed,
          contextSentence: sentence,
          matchResult: matched
        )
        speech.stop()
        onAdded(vocab)
        dismiss()
      }
    }
  }
}

