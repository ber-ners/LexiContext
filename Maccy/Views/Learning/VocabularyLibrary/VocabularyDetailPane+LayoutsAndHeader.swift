import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

extension VocabularyDetailPane {
  // MARK: - Dual-Style Detail Layouts

  /// 风格 1：黑粉工作台（深灰卡片与粉色高亮）
  func obsidianCardsLayout(collocations: [String], dictLines: [String]) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      // Card 1: 词头 + 音标发音 + 核心释义 + AI 解析 + 个人笔记
      VStack(alignment: .leading, spacing: 16) {
        headerSection

        Rectangle()
          .fill(LearningTheme.columnSeparatorColor(for: visualStyle))
          .frame(height: 1)

        meaningAndNoteSection
      }
      .arcGlassCard(cornerRadius: LearningTheme.bookCornerRadius, padding: 20)

      // Card 2: 多词短语/对话的单词提取与逐词解释卡
      if hasExtractedWordsContent {
        extractedWordsSection(showTitleHeader: true)
          .arcGlassCard(cornerRadius: LearningTheme.bookCornerRadius, padding: 18)
      }

      // Card 3: 语境例句与常用搭配卡
      VStack(alignment: .leading, spacing: 14) {
        contextSentencesSection

        if !collocations.isEmpty {
          Rectangle()
            .fill(LearningTheme.columnSeparatorColor(for: visualStyle))
            .frame(height: 1)
          collocationsSection(phrases: collocations)
        }
      }
      .arcGlassCard(cornerRadius: LearningTheme.bookCornerRadius, padding: 18)

      // Card 4: 同族关联词、系统词典参考与学习档案
      VStack(alignment: .leading, spacing: 14) {
        if !relatedWords.isEmpty {
          relatedWordsSection
          Rectangle()
            .fill(LearningTheme.columnSeparatorColor(for: visualStyle))
            .frame(height: 1)
        }

        if !dictLines.isEmpty {
          systemDictionarySection(formattedLines: dictLines)
          Rectangle()
            .fill(LearningTheme.columnSeparatorColor(for: visualStyle))
            .frame(height: 1)
        }

        learningArchiveDisclosure
      }
      .arcGlassCard(cornerRadius: LearningTheme.bookCornerRadius, padding: 18)
    }
    .frame(maxWidth: 780, alignment: .leading)
    .padding(.horizontal, 24)
    .padding(.vertical, 20)
    .frame(maxWidth: .infinity, alignment: .center)
  }

  /// 风格 2：精读一体工作台（纯净白单面板阅读面 + 轻量下划线标签切换「逐词解释 / 语境例句 / 词族与档案」）
  func integratedReadingLayout(collocations: [String], dictLines: [String]) -> some View {
    let activeTab = resolvedIntegratedTab

    return VStack(alignment: .leading, spacing: 18) {
      headerSection

      Rectangle()
        .fill(LearningTheme.columnSeparatorColor(for: .integratedReading))
        .frame(height: 1)

      meaningAndNoteSection

      // 轻量标签切换栏
      integratedReadingTabBar(activeTab: activeTab)
        .padding(.top, 4)

      // 标签内容区（直接铺在纯净白阅读面上，无多层嵌套卡片割裂感）
      Group {
        switch activeTab {
        case .words:
          extractedWordsSection(showTitleHeader: false)
        case .examples:
          VStack(alignment: .leading, spacing: 18) {
            contextSentencesSection
            if !collocations.isEmpty {
              Rectangle()
                .fill(LearningTheme.columnSeparatorColor(for: .integratedReading))
                .frame(height: 1)
              collocationsSection(phrases: collocations)
            }
          }
        case .archive:
          VStack(alignment: .leading, spacing: 18) {
            if !relatedWords.isEmpty {
              relatedWordsSection
              Rectangle()
                .fill(LearningTheme.columnSeparatorColor(for: .integratedReading))
                .frame(height: 1)
            }
            if !dictLines.isEmpty {
              systemDictionarySection(formattedLines: dictLines)
              Rectangle()
                .fill(LearningTheme.columnSeparatorColor(for: .integratedReading))
                .frame(height: 1)
            }
            learningArchiveExpandedContent(showHeader: true)
          }
        }
      }
      .transition(.opacity)
      .animation(LearningMotion.resolve(LearningMotion.page, reduceMotion: reduceMotion), value: activeTab)
    }
    .frame(maxWidth: 760, alignment: .leading)
    .padding(.horizontal, 32)
    .padding(.vertical, 26)
    .frame(maxWidth: .infinity, alignment: .center)
  }

  func integratedReadingTabBar(activeTab: IntegratedReadingDetailTab) -> some View {
    let tabs = availableIntegratedTabs
    let accent = LearningTheme.sectionAccent(for: .integratedReading)

    return VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 22) {
        ForEach(tabs) { tab in
          let isSelected = activeTab == tab
          Button {
            withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
              integratedTab = tab
            }
          } label: {
            VStack(spacing: 9) {
              Text(integratedTabTitle(for: tab))
                .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)

              ZStack {
                Color.clear.frame(height: 2.5)
                if isSelected {
                  Capsule()
                    .fill(accent)
                    .frame(height: 2.5)
                    .matchedGeometryEffect(id: "IntegratedReadingTabUnderline", in: integratedTabNamespace)
                }
              }
            }
            .fixedSize()
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
        Spacer(minLength: 8)
      }

      Rectangle()
        .fill(LearningTheme.columnSeparatorColor(for: .integratedReading))
        .frame(height: 1)
    }
  }

  func integratedTabTitle(for tab: IntegratedReadingDetailTab) -> String {
    switch tab {
    case .words:
      let count = phraseBreakdowns.count
      return count > 0 ? String(format: "Word-by-Word Explanations (%@)", String(describing: count)) : NSLocalizedString("Word-by-Word Explanation", comment: "")
    case .examples:
      let count = vocabulary.captures.count + lexiconExamples.count
      return count > 0 ? String(format: "Contextual Examples (%@)", String(describing: count)) : NSLocalizedString("Contextual Example", comment: "")
    case .archive:
      return NSLocalizedString("Word Family & Profile", comment: "")
    }
  }

  // MARK: - 1. Word Header (Dual Style: Dark Pink / Integrated Reading)

  var headerSection: some View {
    let isLongTitle = vocabulary.displayWord.count > 24 || vocabulary.displayWord.contains(" ")

    return VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top, spacing: 12) {
        Text(vocabulary.displayWord)
          .font(.system(size: isSentence ? 20 : (isLongTitle ? 24 : 30), weight: .bold, design: .rounded))
          .foregroundStyle(.primary)
          .lineLimit(isSentence ? nil : 3)
          .fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)
          .layoutPriority(0)

        Spacer(minLength: 8)

        HStack(spacing: 7) {
          Button {
            copyVocabularyCard()
          } label: {
            Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
              .font(.system(size: 11.5, weight: .medium))
              .foregroundStyle(copiedFeedback ? LearningTheme.sectionAccent(for: visualStyle) : .secondary)
              .frame(width: 28, height: 28)
              .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                  .fill(LearningTheme.controlSurfaceFill(for: visualStyle))
              )
              .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                  .strokeBorder(LearningTheme.controlSurfaceBorder(for: visualStyle), lineWidth: 0.75)
              )
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Copy Entry & Primary Example")

          if vocabulary.isMastered {
            SubtleTagPill("Mastered", tint: LearningTheme.sectionAccent(for: visualStyle), systemImage: "checkmark.circle.fill")
          } else {
            Button("Mark as Mastered") {
              repository.markAsMastered(vocabulary)
            }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(
              visualStyle.isDarkCanvas
                ? LearningTheme.primaryCTAForeground(for: .dark)
                : Color.primary.opacity(0.86)
            )
            .padding(.horizontal, 13)
            .padding(.vertical, 6.5)
            .background(
              RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                  visualStyle.isDarkCanvas
                    ? LearningTheme.darkAccent
                    : LearningTheme.controlSurfaceFill(for: .integratedReading)
                )
            )
            .overlay(
              RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                  visualStyle.isDarkCanvas
                    ? Color.clear
                    : LearningTheme.controlSurfaceBorder(for: .integratedReading),
                  lineWidth: 0.75
                )
            )
            .fixedSize()
          }

          Menu {
            Button("Speak Word (⌘R)") {
              let token = "word:\(vocabulary.id.uuidString):\(speech.preferredAccent.rawValue)"
              speech.toggleSpeak(vocabulary.displayWord, accent: speech.preferredAccent, rate: SpeechSynthesizerService.normalRate, token: token)
            }
            if let sentence = vocabulary.primaryCapture?.contextSentence, !sentence.isEmpty {
              Button("Speak Primary Example (⌘⇧R)") {
                let capId = vocabulary.primaryCapture?.id.uuidString ?? "primary"
                speech.toggleSpeak(sentence, accent: speech.preferredAccent, rate: SpeechSynthesizerService.normalRate, token: "sentence:\(capId):normal")
              }
            }
            Divider()
            if extractableWords.count >= 2 {
              Button("Extract Words…") {
                flushDraftsImmediately()
                onRequestExtractWords()
              }
            }
            Button(vocabulary.resolvedMatchStatus == .unmatched ? "Search Lexicon Manually…" : "Switch Lexicon Match…") {
              flushDraftsImmediately()
              onRequestManualBind()
            }
            Button("Look Up in macOS Dictionary") {
              openSystemDictionaryApp()
            }
            Divider()
            Button("Delete Word", role: .destructive) {
              saveDebounceTask?.cancel()
              onDelete()
            }
          } label: {
            Image(systemName: "ellipsis")
              .font(.system(size: 11.5, weight: .semibold))
              .foregroundStyle(.secondary)
              .frame(width: 28, height: 28)
              .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                  .fill(LearningTheme.controlSurfaceFill(for: visualStyle))
              )
              .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                  .strokeBorder(LearningTheme.controlSurfaceBorder(for: visualStyle), lineWidth: 0.75)
              )
          }
          .menuStyle(.borderlessButton)
          .menuIndicator(.hidden)
          .fixedSize()
          .accessibilityLabel("More Actions")
        }
        .fixedSize()
        .layoutPriority(2)
      }

      // 第 2 行：发音控件 + 音标/词性/来源轻量元信息
      WrappingFlowLayout(horizontalSpacing: 10, verticalSpacing: 6) {
        AccentAudioControlsView(vocabId: vocabulary.id, word: vocabulary.displayWord)

        if let phonetic = vocabulary.phonetic, !phonetic.isEmpty {
          Text("/\(Self.compactPhonetic(phonetic))/")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
        }

        let metaParts = buildHeaderMetaParts()
        if !metaParts.isEmpty {
          Text(metaParts.joined(separator: " · "))
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
        }
      }
    }
  }

  func buildHeaderMetaParts() -> [String] {
    var parts: [String] = []
    if let pos = vocabulary.partOfSpeech, !pos.isEmpty {
      parts.append(pos)
    }
    if let source = vocabulary.matchedLexiconName,
       !source.isEmpty,
       source.caseInsensitiveCompare("DeepSeek AI") != .orderedSame {
      parts.append(source)
    }
    for tag in deduplicatedTags {
      parts.append(tag)
    }
    return parts
  }

}
