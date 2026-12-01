import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

extension VocabularyDetailPane {
  // MARK: - 3. Context Sentences & Lexicon Examples (De-boxed Quote Rows)

  var contextSentencesSection: some View {
    let accent = LearningTheme.sectionAccent(for: visualStyle)

    return VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("情境例句")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(accent)
        Text("\(vocabulary.captures.count)")
          .font(.caption.weight(.medium).monospacedDigit())
          .foregroundStyle(LearningTheme.primaryText.opacity(0.55))
        Spacer()
        if !showAddSentenceField {
          Button {
            withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
              showAddSentenceField = true
            }
            isNewSentenceFocused = true
          } label: {
            Label("补充原句", systemImage: "plus")
              .font(.caption)
          }
          .buttonStyle(.plain)
          .foregroundStyle(accent)
        }
      }

      if sortedCaptures.isEmpty {
        Text("暂无捕获原句，可点击右上角「+ 补充原句」手动记录。")
          .font(.caption)
          .foregroundStyle(LearningTheme.tertiaryText)
          .padding(.vertical, 2)
      } else {
        VStack(alignment: .leading, spacing: 10) {
          ForEach(sortedCaptures, id: \.id) { capture in
            let isHighlightedDayCapture = highlightedDay.map { calendar.isDate(capture.capturedAt, inSameDayAs: $0) } ?? false
            CaptureSentenceCardRow(
              vocabulary: vocabulary,
              capture: capture,
              isPrimary: vocabulary.primaryCaptureId == capture.id,
              isHighlightedDay: isHighlightedDayCapture,
              onTogglePrimary: {
                if vocabulary.primaryCaptureId == capture.id {
                  vocabulary.primaryCaptureId = nil
                } else {
                  vocabulary.primaryCaptureId = capture.id
                }
                repository.saveContext()
              },
              onDelete: {
                repository.deleteCapture(capture, from: vocabulary)
              }
            )
          }
        }
      }

      if showAddSentenceField {
        HStack(spacing: 8) {
          TextField("输入或粘贴包含「\(vocabulary.displayWord)」的原句…", text: $newSentenceText)
            .textFieldStyle(.plain)
            .font(.subheadline)
            .focused($isNewSentenceFocused)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(LearningTheme.controlSurfaceFill(for: visualStyle), in: RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous))
            .overlay(
              RoundedRectangle(cornerRadius: LearningTheme.itemCornerRadius, style: .continuous)
                .strokeBorder(LearningTheme.sectionAccent(for: visualStyle).opacity(0.50), lineWidth: 1)
            )
            .onSubmit {
              submitNewSentence()
            }

          Button("添加") {
            submitNewSentence()
          }
          .buttonStyle(LearningGlassPillButtonStyle(tint: LearningTheme.adaptiveSlate(for: colorScheme)))
          .disabled(newSentenceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

          Button("取消") {
            withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
              newSentenceText = ""
              showAddSentenceField = false
            }
          }
          .buttonStyle(LearningGlassPillButtonStyle())
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
      }

      // 词库附带例句（轻量化内嵌展示）
      if !lexiconExamples.isEmpty {
        VStack(alignment: .leading, spacing: 8) {
          Text("词库例句")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(LearningTheme.tertiaryText)
            .padding(.top, 4)

          ForEach(lexiconExamples, id: \.sentence) { item in
            let alreadyAdded = addedExampleSentences.contains(item.sentence.lowercased())
              || vocabulary.captures.contains { $0.contextSentence?.caseInsensitiveCompare(item.sentence) == .orderedSame }
            let normalToken = "lexicon-ex:\(item.sentence.hashValue):normal"
            let slowToken = "lexicon-ex:\(item.sentence.hashValue):slow"
            let playingNormal = speech.isPlaying(token: normalToken)
            let playingSlow = speech.isPlaying(token: slowToken)

            VStack(alignment: .leading, spacing: 5) {
              HighlightedSentenceText(
                sentence: item.sentence,
                targetWord: vocabulary.displayWord,
                surfaceForm: vocabulary.displayWord,
                font: .callout,
                lineSpacing: 4
              )

              HStack(spacing: 8) {
                Text(item.sourceName)
                  .font(.caption2)
                  .foregroundStyle(LearningTheme.tertiaryText)

                Spacer()

                Button {
                  speech.toggleSpeak(item.sentence, accent: speech.preferredAccent, rate: SpeechSynthesizerService.normalRate, token: normalToken)
                } label: {
                  Image(systemName: playingNormal ? "stop.fill" : "speaker.wave.1")
                    .font(.caption2)
                    .foregroundStyle(playingNormal ? LearningTheme.adaptiveSlate(for: colorScheme) : LearningTheme.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(playingNormal ? "停止朗读" : "正常语速朗读")

                Button {
                  speech.toggleSpeak(item.sentence, accent: speech.preferredAccent, rate: SpeechSynthesizerService.slowRate, token: slowToken)
                } label: {
                  Text(playingSlow ? "停止" : "0.8×")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(playingSlow ? LearningTheme.adaptiveSlate(for: colorScheme) : LearningTheme.secondaryText)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(
                      playingSlow ? LearningTheme.adaptiveSlate(for: colorScheme).opacity(0.14) : LearningTheme.primaryText.opacity(0.05),
                      in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("慢速朗读")

                Button {
                  repository.addContextSentence(item.sentence, to: vocabulary)
                  addedExampleSentences.insert(item.sentence.lowercased())
                } label: {
                  Label(alreadyAdded ? "已加入" : "收为原句", systemImage: alreadyAdded ? "checkmark" : "plus")
                    .font(.caption2)
                }
                .buttonStyle(LearningGlassPillButtonStyle(tint: alreadyAdded ? LearningTheme.accent : nil))
                .disabled(alreadyAdded)
              }
            }
            .padding(10)
            .background(
              LearningTheme.primaryText.opacity(colorScheme == .dark ? 0.04 : 0.025),
              in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
          }
        }
      }
    }
  }

  // MARK: - 4. High-Frequency Collocations (Option B Core — Clickable Audio Pills)

  func collocationsSection(phrases: [String]) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 6) {
        Text("高频搭配")
          .font(.caption.weight(.semibold))
          .foregroundStyle(LearningTheme.secondaryText)
        Text("\(phrases.count)")
          .font(.caption2.monospacedDigit())
          .foregroundStyle(LearningTheme.tertiaryText)
        Spacer()
        Text("点击发音")
          .font(.caption2)
          .foregroundStyle(LearningTheme.tertiaryText)
      }

      WrappingFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
        ForEach(phrases, id: \.self) { phrase in
          let token = "collocation:\(vocabulary.id.uuidString):\(phrase.lowercased())"
          let isPlaying = speech.isPlaying(token: token)

          Button {
            speech.toggleSpeak(
              phrase,
              accent: speech.preferredAccent,
              rate: SpeechSynthesizerService.normalRate,
              token: token
            )
          } label: {
            let accent = LearningTheme.sectionAccent(for: visualStyle)
            HStack(spacing: 5) {
              Text(phrase)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(isPlaying ? accent : LearningTheme.primaryText)
                .lineLimit(1)
              Image(systemName: isPlaying ? "stop.fill" : "speaker.wave.1")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(isPlaying ? accent : LearningTheme.secondaryText)
                .symbolEffect(.variableColor.iterative, isActive: isPlaying)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
              isPlaying
                ? LearningTheme.accentBadgeFill(for: visualStyle)
                : LearningTheme.controlSurfaceFill(for: visualStyle),
              in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(
                  isPlaying
                    ? LearningTheme.accentBadgeBorder(for: visualStyle)
                    : LearningTheme.controlSurfaceBorder(for: visualStyle),
                  lineWidth: 0.75
                )
            )
          }
          .buttonStyle(.plain)
          .accessibilityLabel(isPlaying ? "停止朗读" : "朗读搭配：\(phrase)")
        }
      }
    }
  }

}
