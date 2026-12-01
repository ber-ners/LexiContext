import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

extension VocabularyDetailPane {
  // MARK: - 2. Meaning, Match & Personal Note (Editorial Reading Flow)

  var meaningAndNoteSection: some View {
    let hasMeaning = !meaningDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    let accent = LearningTheme.sectionAccent(for: visualStyle)

    return VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 8) {
        Text(isSentence ? "整句释义" : "核心释义")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(accent)

        Spacer()

        if hasMeaning {
          Button {
            triggerAIEnrichment()
          } label: {
            if isEnrichingWithAI {
              HStack(spacing: 4) {
                ProgressView()
                  .controlSize(.mini)
                Text("解析中…")
              }
            } else {
              Label(vocabulary.aiEnrichedAt != nil ? "重新 AI 解析" : "AI 解析", systemImage: "sparkles")
            }
          }
          .buttonStyle(.plain)
          .font(.caption)
          .foregroundStyle(accent)
          .disabled(isEnrichingWithAI)
        }

        if vocabulary.resolvedMatchStatus == .unmatched && hasMeaning {
          Button("匹配词库") {
            flushDraftsImmediately()
            onRequestManualBind()
          }
          .buttonStyle(.plain)
          .font(.caption)
          .foregroundStyle(LearningTheme.secondaryText)
        } else if vocabulary.resolvedMatchStatus != .unmatched {
          Button("切换匹配") {
            flushDraftsImmediately()
            onRequestManualBind()
          }
          .buttonStyle(.plain)
          .font(.caption)
          .foregroundStyle(LearningTheme.secondaryText)
        }

        Button(isEditingMeaning ? "完成" : "编辑") {
          withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
            if isEditingMeaning {
              flushDraftsImmediately()
              isMeaningFieldFocused = false
              isEditingMeaning = false
            } else {
              isEditingMeaning = true
              isMeaningFieldFocused = true
            }
          }
        }
        .buttonStyle(.plain)
        .font(.caption.weight(.medium))
        .foregroundStyle(accent)
      }

      if isEditingMeaning {
        TextEditor(text: $meaningDraft)
          .font(.body)
          .scrollContentBackground(.hidden)
          .scrollIndicators(.hidden)
          .focused($isMeaningFieldFocused)
          .frame(minHeight: 72, maxHeight: 160)
          .padding(8)
          .background(LearningTheme.nestedSurfaceFill(for: visualStyle), in: RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)
              .strokeBorder(accent.opacity(0.55), lineWidth: 1)
          )
          .onChange(of: meaningDraft) { _, _ in
            scheduleDebouncedSave()
          }
      } else if hasMeaning {
        FormattedMeaningText(
          meaning: meaningDraft,
          font: .system(size: 16, weight: .semibold),
          lineSpacing: 5.5
        )

        if let breakdown = vocabulary.aiMorphologyBreakdown?.trimmingCharacters(in: .whitespacesAndNewlines),
           !breakdown.isEmpty {
          if visualStyle.isDarkCanvas {
            HStack(alignment: .top, spacing: 6) {
              Text("✦ \(isSentence ? "句型解析" : "词构解析")：\(breakdown)")
                .font(.callout)
                .lineSpacing(4)
                .foregroundStyle(LearningTheme.brandWhite.opacity(0.76))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
              LearningTheme.nestedSurfaceFill(for: visualStyle),
              in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(LearningTheme.nestedSurfaceBorder(for: visualStyle), lineWidth: 0.75)
            )
          } else {
            Text("\(isSentence ? "句型" : "词构")：\(breakdown)")
              .font(.callout)
              .lineSpacing(4.5)
              .foregroundStyle(LearningTheme.secondaryText)
              .textSelection(.enabled)
              .fixedSize(horizontal: false, vertical: true)
          }
        }

        if let err = aiEnrichError, !isEnrichingWithAI {
          Label(err, systemImage: "exclamationmark.triangle.fill")
            .font(.caption)
            .foregroundStyle(LearningTheme.coral)
        }
      } else if vocabulary.resolvedMatchStatus != .unmatched {
        Text("暂无释义，点击右上角「编辑」补充。")
          .font(.callout)
          .foregroundStyle(LearningTheme.tertiaryText)
      }

      if vocabulary.resolvedMatchStatus == .unmatched && !hasMeaning {
        unmatchedCandidateSection
      }

      personalNoteSection
        .padding(.top, 2)
    }
  }

  var unmatchedCandidateSection: some View {
    let hasConfiguredAI = apiKeyStore.hasConfiguredKey
    let slateColor = LearningTheme.adaptiveSlate(for: colorScheme)

    return VStack(alignment: .leading, spacing: 10) {
      // 顶部精简操作条：统一液态玻璃胶囊风格
      WrappingFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
        Text(isSentence ? "暂无整句释义，可获取离线翻译或 AI 解析" : (phraseBreakdowns.isEmpty ? "暂无本地词典释义" : "短语拆解与释义补全"))
          .font(.caption.weight(.medium))
          .foregroundStyle(LearningTheme.secondaryText)
          .padding(.trailing, 4)

        Button {
          flushDraftsImmediately()
          triggerAIEnrichment()
        } label: {
          if isEnrichingWithAI {
            HStack(spacing: 4) {
              ProgressView()
                .controlSize(.mini)
              Text("解析中…")
            }
          } else {
            Label("AI 释义", systemImage: "sparkles")
          }
        }
        .buttonStyle(LearningGlassPillButtonStyle(tint: hasConfiguredAI ? LearningThemeLearningTheme.brandPink : nil))
        .disabled(isEnrichingWithAI)

        #if canImport(Translation)
        if #available(macOS 15.0, *) {
          Button {
            offlineTranslationError = nil
            isAutoOfflineTranslation = false
            isTranslatingOffline = true
            offlineTranslationTriggerId = UUID()
          } label: {
            if isTranslatingOffline {
              HStack(spacing: 4) {
                ProgressView()
                  .controlSize(.mini)
                Text("翻译中…")
              }
            } else {
              Label("离线翻译", systemImage: "translate")
            }
          }
          .buttonStyle(LearningGlassPillButtonStyle())
          .disabled(isTranslatingOffline)
        }
        #endif

        if !isSentence {
          Button("匹配词库…") {
            flushDraftsImmediately()
            onRequestManualBind()
          }
          .buttonStyle(LearningGlassPillButtonStyle())
        }
      }

      if isEnrichingWithAI {
        HStack(spacing: 6) {
          ProgressView()
            .controlSize(.small)
          Text("正在请求 DeepSeek 解析「\(vocabulary.displayWord)」…")
            .font(.caption)
            .foregroundStyle(LearningTheme.secondaryText)
        }
      } else if let err = aiEnrichError {
        Label(err, systemImage: err.contains("API Key") ? "info.circle" : "exclamationmark.triangle.fill")
          .font(.caption)
          .foregroundStyle(err.contains("API Key") ? LearningTheme.secondaryText : LearningTheme.coral)
      }

      // 兜底 1：Apple 系统离线翻译结果（macOS 15+）
      if let translated = offlineTranslationResult, !translated.isEmpty {
        HStack(alignment: .center, spacing: 10) {
          VStack(alignment: .leading, spacing: 3) {
            SubtleTagPill("系统离线翻译", tint: LearningTheme.softBlue, systemImage: "translate")
            Text(translated)
              .font(.callout)
              .foregroundStyle(LearningTheme.primaryText)
              .textSelection(.enabled)
          }
          Spacer(minLength: 6)
          Button("采纳为核心释义") {
            repository.applyFallbackMeaning(translated, sourceName: "系统离线翻译", to: vocabulary)
            meaningDraft = vocabulary.meaning ?? translated
          }
          .buttonStyle(LearningGlassPillButtonStyle(tint: slateColor))
        }
        .arcGlassCard(cornerRadius: LearningTheme.itemCornerRadius, padding: 10)
      } else if let transErr = offlineTranslationError {
        Text(transErr)
          .font(.caption)
          .foregroundStyle(LearningTheme.secondaryText)
      }

      // 兜底 2：macOS 系统词典速览提权
      if let dictPreview = systemDictionaryPreview {
        HStack(alignment: .top, spacing: 10) {
          VStack(alignment: .leading, spacing: 4) {
            SubtleTagPill("macOS 系统词典", tint: LearningTheme.softBlue, systemImage: "book.closed")
            Text(dictPreview)
              .font(.caption)
              .lineSpacing(3)
              .foregroundStyle(LearningTheme.primaryText.opacity(0.88))
              .lineLimit(3)
              .textSelection(.enabled)
          }
          Spacer(minLength: 6)
          Button("采纳为核心释义") {
            repository.applyFallbackMeaning(dictPreview, sourceName: "系统词典", to: vocabulary)
            meaningDraft = vocabulary.meaning ?? dictPreview
          }
          .buttonStyle(LearningGlassPillButtonStyle(tint: slateColor))
        }
        .arcGlassCard(cornerRadius: LearningTheme.itemCornerRadius, padding: 10)
      }

      // 兜底 4：本地词库近似候选
      if isLoadingCandidates {
        HStack(spacing: 6) {
          ProgressView()
            .controlSize(.small)
          Text("正在检索本地词库候选与离线拆解…")
            .font(.caption)
            .foregroundStyle(LearningTheme.secondaryText)
        }
        .padding(.vertical, 2)
      } else if !matchCandidates.isEmpty {
        VStack(spacing: 6) {
          ForEach(matchCandidates.prefix(3), id: \.entry.id) { item in
            let speakToken = "candidate:\(item.entry.id)"
            let isPlaying = speech.isPlaying(token: speakToken)
            HStack(alignment: .center, spacing: 8) {
              VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                  Text(item.entry.word)
                    .font(.subheadline.weight(.semibold))
                  if let p = item.entry.phonetic, !p.isEmpty {
                    Text("/\(Self.compactPhonetic(p))/")
                      .font(.caption2)
                      .foregroundStyle(LearningTheme.secondaryText)
                  }
                  SubtleTagPill(item.sourceName, tint: LearningTheme.softBlue)
                }
                if let m = item.entry.meaning, !m.isEmpty {
                  Text(m.replacingOccurrences(of: "\n", with: " "))
                    .font(.caption)
                    .foregroundStyle(LearningTheme.secondaryText)
                    .lineLimit(2)
                }
              }

              Spacer(minLength: 6)

              Button {
                speech.toggleSpeak(item.entry.word, accent: speech.preferredAccent, rate: SpeechSynthesizerService.normalRate, token: speakToken)
              } label: {
                Image(systemName: isPlaying ? "stop.fill" : "speaker.wave.1")
                  .font(.caption)
                  .foregroundStyle(isPlaying ? slateColor : LearningTheme.secondaryText)
              }
              .buttonStyle(.plain)
              .accessibilityLabel("试听发音")

              Button("一键绑定") {
                repository.bindLexiconEntry(item.entry, sourceName: item.sourceName, to: vocabulary)
                meaningDraft = vocabulary.meaning ?? ""
              }
              .buttonStyle(LearningGlassPillButtonStyle(tint: slateColor))
            }
            .arcGlassCard(cornerRadius: LearningTheme.itemCornerRadius, padding: 10)
          }
        }
      }
    }
    .arcGlassCard(cornerRadius: LearningTheme.cardCornerRadius, padding: 12)
  }

}
