import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

// MARK: - Context Sentence Row (De-boxed Editorial Quote Style with Normal + 0.8x Slow Listening)

struct CaptureSentenceCardRow: View {
  let vocabulary: Vocabulary
  let capture: Capture
  let isPrimary: Bool
  let isHighlightedDay: Bool
  let onTogglePrimary: () -> Void
  let onDelete: () -> Void

  @Environment(\.learningVisualStyle) var visualStyle
  @Environment(\.colorScheme) var colorScheme
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State var speech = SpeechSynthesizerService.shared
  @State var isHovered = false

  var hasSentence: Bool {
    !(capture.contextSentence?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
  }

  var body: some View {
    let normalToken = "sentence:\(capture.id.uuidString):normal"
    let slowToken = "sentence:\(capture.id.uuidString):slow"
    let playingNormal = speech.isPlaying(token: normalToken)
    let playingSlow = speech.isPlaying(token: slowToken)
    let slateColor = LearningTheme.adaptiveSlate(for: colorScheme)

    VStack(alignment: .leading, spacing: 6) {
      if let sentence = capture.contextSentence, !sentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        HighlightedSentenceText(
          sentence: sentence,
          targetWord: vocabulary.displayWord,
          surfaceForm: capture.surfaceForm,
          font: .body,
          lineSpacing: 4.5
        )
      } else {
        Text(capture.surfaceForm)
          .font(.body)
          .foregroundStyle(LearningTheme.primaryText)
          .textSelection(.enabled)
      }

      HStack(spacing: 7) {
        if isPrimary {
          Button(action: onTogglePrimary) {
            HStack(spacing: 3) {
              Image(systemName: "star.fill")
                .font(.system(size: 9))
              Text("主例句")
                .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(LearningTheme.amber)
          }
          .buttonStyle(.plain)
          .accessibilityLabel("取消主例句")
        } else if hasSentence {
          Button(action: onTogglePrimary) {
            Label("设为主例句", systemImage: "star")
              .font(.caption2)
              .foregroundStyle(LearningTheme.secondaryText)
          }
          .buttonStyle(.plain)
          .opacity(isHovered ? 1 : 0.6)
        }

        if isHighlightedDay {
          Text((isPrimary || hasSentence) ? "· 当日" : "当日")
            .font(.caption2.weight(.medium))
            .foregroundStyle(slateColor)
        }

        if let app = capture.sourceAppName, !app.isEmpty {
          HStack(spacing: 4) {
            SourceAppIconView(bundleId: capture.sourceAppBundleId, appName: app, size: 12, fallbackTint: LearningTheme.secondaryText)
            Text(app)
              .font(.caption2)
              .foregroundStyle(LearningTheme.tertiaryText)
              .lineLimit(1)
          }
        }

        Text(capture.capturedAt.formatted(date: isHighlightedDay ? .omitted : .abbreviated, time: .shortened))
          .font(.caption2.monospacedDigit())
          .foregroundStyle(LearningTheme.tertiaryText)

        Spacer()

        if hasSentence, let sentence = capture.contextSentence {
          Button {
            speech.toggleSpeak(
              sentence,
              accent: speech.preferredAccent,
              rate: SpeechSynthesizerService.normalRate,
              token: normalToken
            )
          } label: {
            Image(systemName: playingNormal ? "stop.fill" : "speaker.wave.1")
              .font(.caption2)
              .foregroundStyle(playingNormal ? slateColor : LearningTheme.secondaryText)
          }
          .buttonStyle(.plain)
          .opacity(isHovered || playingNormal ? 1 : 0.65)
          .accessibilityLabel(playingNormal ? "停止朗读" : "朗读原句")

          Button {
            speech.toggleSpeak(
              sentence,
              accent: speech.preferredAccent,
              rate: SpeechSynthesizerService.slowRate,
              token: slowToken
            )
          } label: {
            Text(playingSlow ? "停止" : "0.8×")
              .font(.system(size: 10, weight: .medium, design: .monospaced))
              .foregroundStyle(playingSlow ? slateColor : LearningTheme.secondaryText)
              .padding(.horizontal, 5)
              .padding(.vertical, 1.5)
              .background(
                playingSlow ? slateColor.opacity(0.14) : LearningTheme.primaryText.opacity(0.05),
                in: RoundedRectangle(cornerRadius: 4, style: .continuous)
              )
          }
          .buttonStyle(.plain)
          .opacity(isHovered || playingSlow ? 1 : 0.7)
          .accessibilityLabel(playingSlow ? "停止慢速朗读" : "慢速朗读原句")
        }

        Button(role: .destructive, action: onDelete) {
          Image(systemName: "trash")
            .font(.caption2)
            .foregroundStyle(LearningTheme.secondaryText)
        }
        .buttonStyle(.plain)
        .opacity(isHovered ? 1 : 0.3)
        .accessibilityLabel("删除此条原句")
      }
    }
    .padding(12)
    .background(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .fill(LearningTheme.nestedSurfaceFill(for: visualStyle, isHovered: isHovered))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .strokeBorder(LearningTheme.nestedSurfaceBorder(for: visualStyle), lineWidth: 0.75)
    )
    .onHover { hovering in
      withAnimation(LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion)) {
        isHovered = hovering
      }
    }
    .contextMenu {
      if hasSentence {
        Button(isPrimary ? "取消主例句" : "设为主例句", action: onTogglePrimary)
        if let sentence = capture.contextSentence {
          Button("正常语速朗读原句") {
            speech.toggleSpeak(sentence, accent: speech.preferredAccent, rate: SpeechSynthesizerService.normalRate, token: normalToken)
          }
          Button("慢速精听 (0.8×)") {
            speech.toggleSpeak(sentence, accent: speech.preferredAccent, rate: SpeechSynthesizerService.slowRate, token: slowToken)
          }
        }
      }
      Divider()
      Button("删除此条原句", role: .destructive, action: onDelete)
    }
  }
}

