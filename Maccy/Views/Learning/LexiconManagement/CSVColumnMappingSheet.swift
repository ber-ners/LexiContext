import Defaults
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 自定义 CSV/TSV 列映射 Sheet

struct CSVColumnMappingSheet: View {
  let fileName: String
  let headers: [String]
  let onConfirm: (LexiconColumnMapping) -> Void
  let onCancel: () -> Void

  @State var wordCol: String = ""
  @State var phoneticCol: String = ""
  @State var posCol: String = ""
  @State var meaningCol: String = ""
  @State var tagsCol: String = ""
  @State var exampleCol: String = ""

  let noneOption = "（不映射）"

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("配置 CSV/TSV 列映射：\(fileName)")
        .font(.headline)
      Text("请指定各学习字段对应的表头列名：")
        .font(.caption)
        .foregroundStyle(LearningTheme.secondaryText)

      Form {
        Picker("单词列（必填）", selection: $wordCol) {
          ForEach(headers, id: \.self) { Text($0).tag($0) }
        }
        Picker("音标列", selection: $phoneticCol) {
          Text(noneOption).tag("")
          ForEach(headers, id: \.self) { Text($0).tag($0) }
        }
        Picker("词性列", selection: $posCol) {
          Text(noneOption).tag("")
          ForEach(headers, id: \.self) { Text($0).tag($0) }
        }
        Picker("释义列", selection: $meaningCol) {
          Text(noneOption).tag("")
          ForEach(headers, id: \.self) { Text($0).tag($0) }
        }
        Picker("标签列", selection: $tagsCol) {
          Text(noneOption).tag("")
          ForEach(headers, id: \.self) { Text($0).tag($0) }
        }
        Picker("例句列", selection: $exampleCol) {
          Text(noneOption).tag("")
          ForEach(headers, id: \.self) { Text($0).tag($0) }
        }
      }
      .formStyle(.grouped)
      .scrollIndicators(.hidden)

      HStack {
        Spacer()
        Button("取消", action: onCancel)
          .buttonStyle(LearningGlassPillButtonStyle())
        Button("开始导入") {
          let mapping = LexiconColumnMapping(
            wordColumn: wordCol,
            phoneticColumn: phoneticCol.isEmpty ? nil : phoneticCol,
            posColumn: posCol.isEmpty ? nil : posCol,
            meaningColumn: meaningCol.isEmpty ? nil : meaningCol,
            fallbackMeaningColumn: nil,
            tagsColumn: tagsCol.isEmpty ? nil : tagsCol,
            exampleColumn: exampleCol.isEmpty ? nil : exampleCol
          )
          onConfirm(mapping)
        }
        .buttonStyle(LearningPrimaryCTAButtonStyle())
        .disabled(wordCol.isEmpty)
      }
    }
    .padding(20)
    .frame(width: 440)
    .onAppear {
      wordCol = headers.first { ["word", "headword", "term"].contains($0.lowercased()) } ?? headers.first ?? ""
      phoneticCol = headers.first { ["phonetic", "ipa"].contains($0.lowercased()) } ?? ""
      posCol = headers.first { ["pos", "partofspeech"].contains($0.lowercased()) } ?? ""
      meaningCol = headers.first { ["translation", "meaning", "definition", "def"].contains($0.lowercased()) } ?? ""
      tagsCol = headers.first { ["tag", "tags", "level"].contains($0.lowercased()) } ?? ""
      exampleCol = headers.first { ["example", "sentence"].contains($0.lowercased()) } ?? ""
    }
  }
}

#if DEBUG
#Preview("词库管理") {
  LearningRepository.shared.seedPreviewDataIfNeeded()
  return LexiconManagementView()
    .frame(width: 820, height: 620)
}
#endif
