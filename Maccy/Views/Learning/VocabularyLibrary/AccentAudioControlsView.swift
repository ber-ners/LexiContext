import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

struct AccentAudioControlsView: View {
  let vocabId: UUID
  let word: String

  @Environment(\.learningVisualStyle) var visualStyle
  @State var speech = SpeechSynthesizerService.shared

  var body: some View {
    let accentColor = LearningTheme.sectionAccent(for: visualStyle)

    HStack(spacing: 6) {
      ForEach(SpeechAccent.allCases) { accent in
        let token = "word:\(vocabId.uuidString):\(accent.rawValue)"
        let playing = speech.isPlaying(token: token)
        let isPreferred = speech.preferredAccent == accent
        Button {
          speech.preferredAccent = accent
          speech.toggleSpeak(
            word,
            accent: accent,
            rate: SpeechSynthesizerService.normalRate,
            token: token
          )
        } label: {
          HStack(spacing: 4) {
            Image(systemName: playing ? "stop.fill" : "speaker.wave.2.fill")
              .font(.system(size: 10, weight: .semibold))
              .symbolEffect(.variableColor.iterative, isActive: playing)
            Text(accent.shortLabel)
              .font(.caption.weight(.semibold))
          }
          .foregroundStyle(
            playing
              ? Color.white
              : (isPreferred ? LearningTheme.accentBadgeForeground(for: visualStyle) : .secondary)
          )
          .padding(.horizontal, 10)
          .padding(.vertical, 5)
          .background(
            playing
              ? accentColor
              : (isPreferred
                  ? LearningTheme.accentBadgeFill(for: visualStyle)
                  : LearningTheme.controlSurfaceFill(for: visualStyle)),
            in: Capsule()
          )
          .overlay(
            Capsule()
              .strokeBorder(
                playing || isPreferred
                  ? LearningTheme.accentBadgeBorder(for: visualStyle)
                  : LearningTheme.controlSurfaceBorder(for: visualStyle),
                lineWidth: 0.75
              )
          )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playing ? "Stop Speaking" : String(format: "Speak %@", String(describing: accent.displayName)))
      }
    }
  }
}

