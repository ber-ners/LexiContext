import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

extension VocabularyDetailPane {
  // MARK: - 5. Related & Word-Family Comparison Table (Option B Core)

  var relatedWordsSection: some View {
    let collectedMap = collectedVocabByNormalizedWord

    return VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 6) {
        Text("同族与关联词对照")
          .font(.caption.weight(.semibold))
          .foregroundStyle(LearningTheme.secondaryText)
        Text("\(relatedWords.count)")
          .font(.caption2.monospacedDigit())
          .foregroundStyle(LearningTheme.tertiaryText)
        Spacer()
      }

      VStack(spacing: 0) {
        // 表头
        HStack(spacing: 12) {
          Text("词条")
            .frame(width: 155, alignment: .leading)
          Text("核心释义")
            .frame(maxWidth: .infinity, alignment: .leading)
          Text("操作")
            .frame(width: 56, alignment: .trailing)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(LearningTheme.tertiaryText)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(LearningTheme.primaryText.opacity(0.03))

        Divider()
          .opacity(0.6)

        ForEach(Array(relatedWords.enumerated()), id: \.element.id) { index, item in
          let existingId = collectedMap[item.entry.normalizedWord.lowercased()]
          let speakToken = "related:\(item.entry.id)"
          let isPlaying = speech.isPlaying(token: speakToken)

          HStack(alignment: .center, spacing: 12) {
            HStack(spacing: 5) {
              Text(item.word)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(LearningTheme.primaryText)
                .lineLimit(1)

              if let pos = item.pos, !pos.isEmpty {
                Text(pos)
                  .font(.system(size: 10, weight: .medium, design: .monospaced))
                  .foregroundStyle(LearningTheme.secondaryText)
              }

              Spacer(minLength: 2)

              Button {
                speech.toggleSpeak(
                  item.word,
                  accent: speech.preferredAccent,
                  rate: SpeechSynthesizerService.normalRate,
                  token: speakToken
                )
              } label: {
                Image(systemName: isPlaying ? "stop.fill" : "speaker.wave.1")
                  .font(.system(size: 10))
                  .foregroundStyle(isPlaying ? LearningTheme.adaptiveSlate(for: colorScheme) : Color(nsColor: .tertiaryLabelColor))
              }
              .buttonStyle(.plain)
              .accessibilityLabel("朗读 \(item.word)")
            }
            .frame(width: 155, alignment: .leading)

            Text(item.meaning)
              .font(.caption)
              .foregroundStyle(LearningTheme.secondaryText)
              .lineLimit(2)
              .frame(maxWidth: .infinity, alignment: .leading)

            Group {
              if let existingId {
                Button("查看") {
                  onSelectVocabulary(existingId)
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.medium))
                .foregroundStyle(LearningTheme.adaptiveSlate(for: colorScheme))
              } else {
                Button("+ 收录") {
                  let match = LexiconMatchResult(
                    entry: item.entry,
                    sourceName: item.sourceName,
                    strategy: .exactSurface
                  )
                  let created = repository.addManualVocabulary(
                    word: item.entry.word,
                    surfaceForm: item.entry.word,
                    contextSentence: "",
                    matchResult: match
                  )
                  onSelectVocabulary(created.id)
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.medium))
                .foregroundStyle(LearningTheme.secondaryText)
              }
            }
            .frame(width: 56, alignment: .trailing)
          }
          .padding(.horizontal, 12)
          .padding(.vertical, 9)

          if index < relatedWords.count - 1 {
            Divider()
              .opacity(0.35)
              .padding(.leading, 12)
          }
        }
      }
      .background(
        LearningTheme.primaryText.opacity(colorScheme == .dark ? 0.04 : 0.025),
        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
      )
    }
  }

  // MARK: - 6. Structured macOS System Dictionary (De-boxed)

  func systemDictionarySection(formattedLines: [String]) -> some View {
    let visibleLines = isSystemDictionaryExpanded ? formattedLines : Array(formattedLines.prefix(3))
    let canExpand = formattedLines.count > 3

    return VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("系统词典详释")
          .font(.caption.weight(.semibold))
          .foregroundStyle(LearningTheme.secondaryText)
        Spacer()
        Button("在词典中打开") {
          openSystemDictionaryApp()
        }
        .buttonStyle(.plain)
        .font(.caption2)
        .foregroundStyle(LearningTheme.sectionAccent(for: visualStyle))
      }

      VStack(alignment: .leading, spacing: 6) {
        ForEach(Array(visibleLines.enumerated()), id: \.offset) { _, line in
          Text(line)
            .font(.callout)
            .lineSpacing(3.5)
            .foregroundStyle(LearningTheme.primaryText.opacity(0.88))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      if canExpand {
        Button(isSystemDictionaryExpanded ? "收起" : "展开全部 \(formattedLines.count) 条释义") {
          withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
            isSystemDictionaryExpanded.toggle()
          }
        }
        .buttonStyle(.plain)
        .font(.caption.weight(.medium))
        .foregroundStyle(LearningTheme.sectionAccent(for: visualStyle))
      }
    }
  }

  // MARK: - 7. Folded Learning Archive & FSRS Data (De-boxed Footer)

  func learningArchiveExpandedContent(showHeader: Bool) -> some View {
    let sortedLogs = vocabulary.reviewLogs.sorted { $0.reviewedAt > $1.reviewedAt }

    return VStack(alignment: .leading, spacing: 12) {
      if showHeader {
        HStack(spacing: 8) {
          Text("学习档案与记忆数据")
            .font(.caption.weight(.semibold))
            .foregroundStyle(LearningTheme.sectionAccent(for: visualStyle))
          Spacer()
          Text("\(vocabulary.resolvedFSRSState.displayName) · 遇到 \(vocabulary.encounterCount) 次 · 复习 \(vocabulary.reps) 次")
            .font(.caption2.monospacedDigit())
            .foregroundStyle(LearningTheme.tertiaryText)
        }
      }

      HStack(spacing: 20) {
        archiveStatItem("阶段", vocabulary.resolvedFSRSState.displayName)
        archiveStatItem("稳定度 S", String(format: "%.1f 天", vocabulary.stability))
        archiveStatItem("难度 D", String(format: "%.1f", vocabulary.difficulty))
        archiveStatItem("复习 / 遗忘", "\(vocabulary.reps) / \(vocabulary.lapses)")
        archiveStatItem("下次到期", vocabulary.dueAt.formatted(date: .abbreviated, time: .shortened))
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      HStack(spacing: 20) {
        archiveStatItem("累计遇到", "\(vocabulary.encounterCount) 次")
        archiveStatItem("首次收录", vocabulary.createdAt.formatted(date: .abbreviated, time: .omitted))
        if !uniqueSurfaceForms.isEmpty {
          archiveStatItem("出现词形", uniqueSurfaceForms.joined(separator: " / "))
        }
        if !sourceAppBreakdown.isEmpty {
          let summary = sourceAppBreakdown.prefix(3).map { "\($0.name)(\($0.count))" }.joined(separator: " · ")
          archiveStatItem("来源应用", summary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      if !sortedLogs.isEmpty {
        VStack(alignment: .leading, spacing: 5) {
          Text("最近复习记录（\(sortedLogs.count)）")
            .font(.caption2.weight(.medium))
            .foregroundStyle(LearningTheme.secondaryText)

          ForEach(sortedLogs.prefix(5), id: \.id) { log in
            HStack(spacing: 8) {
              SubtleTagPill(log.resolvedRating.title, tint: ratingTint(for: log.resolvedRating))
              Text(String(format: "S %.1f → %.1f 天", log.stabilityBefore, log.stabilityAfter))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(LearningTheme.secondaryText)
              Spacer()
              Text(log.reviewedAt.formatted(date: .abbreviated, time: .shortened))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(LearningTheme.tertiaryText)
            }
          }
        }
        .padding(.top, 4)
      }
    }
  }

  var learningArchiveDisclosure: some View {
    DisclosureGroup(isExpanded: $isArchiveExpanded) {
      learningArchiveExpandedContent(showHeader: false)
        .padding(.top, 8)
        .padding(.bottom, 4)
    } label: {
      HStack(spacing: 8) {
        Text("学习档案与记忆数据")
          .font(.caption.weight(.semibold))
          .foregroundStyle(LearningTheme.secondaryText)
        Spacer()
        Text("\(vocabulary.resolvedFSRSState.displayName) · 遇到 \(vocabulary.encounterCount) 次 · 复习 \(vocabulary.reps) 次")
          .font(.caption2.monospacedDigit())
          .foregroundStyle(LearningTheme.tertiaryText)
      }
    }
  }

}
