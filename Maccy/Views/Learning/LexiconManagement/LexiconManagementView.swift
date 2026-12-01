import Defaults
import SwiftUI
import UniformTypeIdentifiers

/// 本地词库管理视图（方案 1 Arc 液态玻璃统一版）：统一顶栏 + 3 联玻璃概览条 + 液态玻璃分段卡片书。
struct LexiconManagementView: View {
  @Environment(\.colorScheme) var colorScheme
  @Environment(\.accessibilityReduceMotion) var reduceMotion

  @State var repository = LearningRepository.shared
  @Default(.activeWordbookId) var activeWordbookId
  @Default(.dailyWordbookWordLimit) var dailyWordbookWordLimit
  @Default(.uninstalledLexiconOrder) var uninstalledLexiconOrder
  @State var activeProgress: LearningRepository.WordbookProgress?
  @State var isImporting = false
  @State var importingFileName: String?
  @State var importProgress: LexiconImportProgress?
  @State var importTask: Task<Void, Never>?
  @State var statusBanner: String?
  @State var errorBanner: String?
  @State var isRematching = false
  @State var loadingBuiltinId: UUID?
  @State var isDropTargeted = false
  @State var sourcePendingDeletion: LexiconSource?

  // 自定义 CSV/TSV 列映射弹窗状态
  @State var pendingCustomImportURL: URL?
  @State var pendingHeaders: [String] = []
  @State var showColumnMappingSheet = false

  @State var sources: [LexiconSource]
  @State var unmatchedVocabularyCount: Int

  init() {
    let repo = LearningRepository.shared
    _sources = State(initialValue: repo.fetchLexiconSources())
    _unmatchedVocabularyCount = State(
      initialValue: repo.fetchAllVocabularies().filter { $0.resolvedMatchStatus == .unmatched }.count
    )
  }

  var enabledSourcesCount: Int {
    sources.filter(\.isEnabled).count
  }

  var activeEntriesCount: Int {
    sources.filter(\.isEnabled).reduce(0) { $0 + $1.entryCount }
  }

  var totalEntriesCount: Int {
    sources.reduce(0) { $0 + $1.entryCount }
  }

  func reloadLexiconData() {
    sources = repository.fetchLexiconSources()
    unmatchedVocabularyCount = repository.fetchAllVocabularies().filter { $0.resolvedMatchStatus == .unmatched }.count
  }

  var uninstalledBuiltins: [BuiltinLexiconInfo] {
    let installedIds = Set(sources.map(\.id))
    let remaining = BuiltinLexiconCatalog.all.filter { !installedIds.contains($0.id) }
    guard !uninstalledLexiconOrder.isEmpty else { return remaining }
    let orderMap = Dictionary(uniqueKeysWithValues: uninstalledLexiconOrder.enumerated().map { ($1, $0) })
    return remaining.sorted { lhs, rhs in
      let lIdx = orderMap[lhs.id.uuidString] ?? Int.max
      let rIdx = orderMap[rhs.id.uuidString] ?? Int.max
      if lIdx != rIdx { return lIdx < rIdx }
      let lDefault = BuiltinLexiconCatalog.all.firstIndex { $0.id == lhs.id } ?? 0
      let rDefault = BuiltinLexiconCatalog.all.firstIndex { $0.id == rhs.id } ?? 0
      return lDefault < rDefault
    }
  }

  enum ShelfBookItem: Identifiable {
    case installed(index: Int, source: LexiconSource)
    case uninstalled(BuiltinLexiconInfo)

    var id: String {
      switch self {
      case .installed(_, let source):
        return "installed-\(source.id.uuidString)"
      case .uninstalled(let info):
        return "uninstalled-\(info.id.uuidString)"
      }
    }
  }

  var shelfItems: [ShelfBookItem] {
    let installed = sources.enumerated().map { ShelfBookItem.installed(index: $0.offset, source: $0.element) }
    let uninstalled = uninstalledBuiltins.map { ShelfBookItem.uninstalled($0) }
    return installed + uninstalled
  }

  let shelfColumns = [
    GridItem(.adaptive(minimum: 176, maximum: 204), spacing: 18, alignment: .top)
  ]

  var activeWordbook: LexiconSource? {
    guard let activeWordbookId, let uuid = UUID(uuidString: activeWordbookId) else { return nil }
    return sources.first { $0.id == uuid }
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        lexiconActions
        summaryStrip
        if let activeWordbook {
          dailyWordbookStrip(for: activeWordbook)
        }
        feedbackBanners
        bookshelfSection
      }
      .padding(24)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .scrollIndicators(.hidden)
    .task(id: "\(activeWordbookId ?? "")-\(repository.dataVersion)") {
      reloadLexiconData()
      guard let activeWordbook else {
        activeProgress = nil
        return
      }
      activeProgress = await repository.wordbookProgress(for: activeWordbook.id)
    }
    .overlay {
      if isDropTargeted {
        RoundedRectangle(cornerRadius: LearningTheme.bookCornerRadius, style: .continuous)
          .strokeBorder(LearningTheme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
          .background(
            LearningTheme.accent.opacity(0.06),
            in: RoundedRectangle(cornerRadius: LearningTheme.bookCornerRadius, style: .continuous)
          )
          .padding(12)
          .allowsHitTesting(false)
          .transition(.opacity)
      }
    }
    .animation(LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion), value: isDropTargeted)
    .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
      handleDroppedProviders(providers)
    }
    .confirmationDialog(
      deleteDialogTitle,
      isPresented: Binding(
        get: { sourcePendingDeletion != nil },
        set: { if !$0 { sourcePendingDeletion = nil } }
      ),
      titleVisibility: .visible
    ) {
      if let target = sourcePendingDeletion {
        let isBuiltin = BuiltinLexiconCatalog.info(for: target.id) != nil
        Button(isBuiltin ? "卸载词库" : "删除词库", role: .destructive) {
          sourcePendingDeletion = nil
          deleteSource(target)
        }
        Button("取消", role: .cancel) {
          sourcePendingDeletion = nil
        }
      }
    } message: {
      if let target = sourcePendingDeletion {
        let isBuiltin = BuiltinLexiconCatalog.info(for: target.id) != nil
        Text(
          isBuiltin
            ? "卸载后将移除本地索引词条，不会影响已收录的生词，随时可重新安装。"
            : "将删除「\(target.name)」及其 \(target.entryCount.formatted()) 条索引词目，已收录的生词释义不受影响。"
        )
      }
    }
    .sheet(isPresented: $showColumnMappingSheet) {
      if let url = pendingCustomImportURL {
        CSVColumnMappingSheet(
          fileName: url.lastPathComponent,
          headers: pendingHeaders,
          onConfirm: { mapping in
            showColumnMappingSheet = false
            startImport(url: url, formatOverride: .customCSV, columnMapping: mapping)
          },
          onCancel: {
            showColumnMappingSheet = false
            pendingCustomImportURL = nil
          }
        )
      }
    }
  }

  var deleteDialogTitle: String {
    guard let target = sourcePendingDeletion else { return "移除词库" }
    let isBuiltin = BuiltinLexiconCatalog.info(for: target.id) != nil
    return isBuiltin ? "卸载内置词库「\(target.name)」？" : "删除词库「\(target.name)」？"
  }

  var lexiconActions: some View {
    HStack(spacing: 8) {
      Button {
        rematchAllUnmatched()
      } label: {
        HStack(spacing: 5) {
          if isRematching {
            ProgressView()
              .controlSize(.mini)
          } else {
            Image(systemName: "arrow.triangle.2.circlepath")
          }
          Text("重新匹配")
        }
      }
      .buttonStyle(LearningGlassPillButtonStyle())
      .disabled(isRematching || isImporting || enabledSourcesCount == 0)

      Button {
        chooseAndImportLexiconFile()
      } label: {
        Label("导入词库…", systemImage: "square.and.arrow.down")
          .font(.caption.weight(.semibold))
      }
      .buttonStyle(LearningPrimaryCTAButtonStyle(cornerRadius: 10))
      .disabled(isImporting)
    }
    .frame(maxWidth: .infinity, alignment: .trailing)
  }

  // MARK: - 2. 轻量状态概览条

  var summaryStrip: some View {
    let disabledCount = sources.count - enabledSourcesCount
    return HStack(spacing: 12) {
      summaryMetricCard(
        title: "已启用词库",
        value: "\(enabledSourcesCount) / \(sources.count)",
        subtitle: sources.isEmpty
          ? "尚未安装词库"
          : (disabledCount > 0 ? "另有 \(disabledCount) 个已停用" : "全部参与自动匹配"),
        icon: "books.vertical.fill",
        tint: enabledSourcesCount > 0 ? LearningTheme.softBlue : LearningTheme.secondaryText
      )

      summaryMetricCard(
        title: "生效索引词条",
        value: activeEntriesCount.formatted(),
        subtitle: totalEntriesCount > activeEntriesCount
          ? "已安装总计 \(totalEntriesCount.formatted()) 条"
          : "离线即时检索",
        icon: "text.magnifyingglass",
        tint: activeEntriesCount > 0 ? LearningTheme.brandPink : LearningTheme.secondaryText
      )

      HStack(alignment: .center, spacing: 10) {
        VStack(alignment: .leading, spacing: 5) {
          HStack(spacing: 6) {
            Image(systemName: unmatchedVocabularyCount > 0 ? "exclamationmark.circle.fill" : "checkmark.seal.fill")
              .font(.caption)
              .foregroundStyle(unmatchedVocabularyCount > 0 ? LearningTheme.amber : LearningTheme.accent)
            Text("未匹配生词")
              .font(.caption)
              .foregroundStyle(LearningTheme.secondaryText)
          }
          Text("\(unmatchedVocabularyCount)")
            .font(LearningFont.metricLarge)
            .monospacedDigit()
            .foregroundStyle(unmatchedVocabularyCount > 0 ? LearningTheme.amber : LearningTheme.primaryText)
          Text(unmatchedVocabularyCount > 0 ? "启用词库后可一键补全" : "全部生词已匹配释义")
            .font(.caption2)
            .foregroundStyle(LearningTheme.tertiaryText)
            .lineLimit(1)
        }

        Spacer(minLength: 4)

        if unmatchedVocabularyCount > 0 && enabledSourcesCount > 0 {
          Button("立即补全") {
            rematchAllUnmatched()
          }
          .buttonStyle(LearningGlassPillButtonStyle(tint: LearningTheme.amber))
          .disabled(isRematching || isImporting)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .arcGlassCard()
      .overlay(
        RoundedRectangle(cornerRadius: LearningTheme.cardCornerRadius, style: .continuous)
          .strokeBorder(
            unmatchedVocabularyCount > 0 ? LearningTheme.amber.opacity(0.32) : Color.clear,
            lineWidth: LearningTheme.hairlineWidth
          )
      )
    }
  }

  func summaryMetricCard(
    title: String,
    value: String,
    subtitle: String,
    icon: String,
    tint: Color
  ) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 6) {
        Image(systemName: icon)
          .font(.caption)
          .foregroundStyle(tint)
        Text(title)
          .font(.caption)
          .foregroundStyle(LearningTheme.secondaryText)
          .lineLimit(1)
      }
      Text(value)
        .font(LearningFont.metricLarge)
        .monospacedDigit()
      Text(subtitle)
        .font(.caption2)
        .foregroundStyle(LearningTheme.tertiaryText)
        .lineLimit(1)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .arcGlassCard()
  }

  // MARK: - 2.5 每日词书计划条

  func dailyWordbookStrip(for book: LexiconSource) -> some View {
    let learned = activeProgress?.learned ?? 0
    let total = max(activeProgress?.total ?? book.entryCount, 1)
    let fraction = min(max(Double(learned) / Double(total), 0), 1)

    return HStack(spacing: 16) {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 8) {
          Image(systemName: "book.closed.fill")
            .font(.caption)
            .foregroundStyle(LearningTheme.accent)
          Text("每日词书")
            .font(.caption.weight(.semibold))
            .foregroundStyle(LearningTheme.accent)
          Text(book.name)
            .font(.callout.weight(.semibold))
            .lineLimit(1)
          Spacer(minLength: 8)
          Text("已学 \(learned.formatted()) / \(total.formatted())")
            .font(.caption.monospacedDigit())
            .foregroundStyle(LearningTheme.secondaryText)
        }
        HairlineProgressBar(progress: fraction, tint: LearningTheme.accent, height: 4)
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      HStack(spacing: 8) {
        Text("每日")
          .font(.caption)
          .foregroundStyle(LearningTheme.secondaryText)
        Stepper(
          value: Binding(
            get: { dailyWordbookWordLimit },
            set: { repository.updateDailyWordbookLimit($0) }
          ),
          in: 5...200,
          step: 5
        ) {
          Text("\(dailyWordbookWordLimit) 词")
            .font(.callout.weight(.semibold).monospacedDigit())
            .frame(minWidth: 46, alignment: .trailing)
        }
        .controlSize(.small)

        Button {
          repository.setActiveWordbook(nil)
        } label: {
          Image(systemName: "xmark")
            .font(.caption2.weight(.semibold))
        }
        .buttonStyle(LearningGlassPillButtonStyle())
        .accessibilityLabel("取消每日词书")
      }
    }
    .arcGlassCard(cornerRadius: LearningTheme.cardCornerRadius, padding: 14)
    .overlay(
      RoundedRectangle(cornerRadius: LearningTheme.cardCornerRadius, style: .continuous)
        .strokeBorder(LearningTheme.accent.opacity(0.35), lineWidth: LearningTheme.hairlineWidth)
    )
  }

  // MARK: - 3. 进度与状态提示条

  @ViewBuilder
  var feedbackBanners: some View {
    VStack(spacing: 8) {
      if isImporting {
        HStack(spacing: 12) {
          Image(systemName: "arrow.down.doc.fill")
            .foregroundStyle(LearningTheme.softBlue)
          VStack(alignment: .leading, spacing: 5) {
            HStack {
              Text("正在索引「\(importingFileName ?? "词库文件")」…")
                .font(.callout.weight(.medium))
              Spacer()
              Text("已导入 \((importProgress?.importedEntries ?? 0).formatted()) 词条")
                .font(.caption.monospacedDigit())
                .foregroundStyle(LearningTheme.secondaryText)
            }
            if let fraction = importProgress?.estimatedFraction {
              HairlineProgressBar(progress: fraction, tint: LearningTheme.accent, height: 4)
            } else {
              ProgressView()
                .controlSize(.small)
            }
          }
          Button("取消") {
            importTask?.cancel()
          }
          .buttonStyle(LearningGlassPillButtonStyle())
        }
        .arcGlassCard(cornerRadius: LearningTheme.cardCornerRadius, padding: 12)
        .transition(.opacity.combined(with: .scale(scale: 0.985)))
      }

      if let statusBanner {
        LearningBanner(kind: .success, message: statusBanner) {
          withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
            self.statusBanner = nil
          }
        }
      }

      if let errorBanner {
        LearningBanner(kind: .error, message: errorBanner) {
          withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
            self.errorBanner = nil
          }
        }
      }
    }
    .animation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion), value: isImporting)
    .animation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion), value: statusBanner)
    .animation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion), value: errorBanner)
  }

  // MARK: - 4. 液态玻璃分段卡片书书架

  var bookshelfSection: some View {
    LazyVGrid(columns: shelfColumns, alignment: .leading, spacing: 20) {
      ForEach(shelfItems) { item in
        switch item {
        case .installed(let index, let source):
          let isDaily = activeWordbookId == source.id.uuidString
          LexiconBookCard(
            index: index,
            totalCount: sources.count,
            source: source,
            builtinInfo: BuiltinLexiconCatalog.info(for: source.id),
            isDailyWordbook: isDaily,
            isBusy: loadingBuiltinId == source.id || isImporting,
            onToggle: {
              repository.toggleLexiconSource(source)
            },
            onToggleDailyWordbook: {
              repository.setActiveWordbook(isDaily ? nil : source)
            },
            onMovePrevious: {
              withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
                repository.moveLexiconPriority(source, delta: -1)
              }
            },
            onMoveNext: {
              withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
                repository.moveLexiconPriority(source, delta: 1)
              }
            },
            onRequestDelete: {
              sourcePendingDeletion = source
            },
            onUpdateBuiltin: {
              if let info = BuiltinLexiconCatalog.info(for: source.id) {
                enableBuiltin(info)
              }
            }
          )
          .modifier(
            LexiconCardDragModifier(
              id: source.id,
              contentType: LexiconCardDragModifier.installedType,
              isEnabled: !isImporting
            ) { draggedId in
              reorderInstalledCard(draggedId: draggedId, targetId: source.id)
            }
          )
        case .uninstalled(let info):
          UninstalledBuiltinBookCard(
            info: info,
            isLoading: loadingBuiltinId == info.id,
            isDisabled: loadingBuiltinId != nil || isImporting,
            onInstall: {
              enableBuiltin(info)
            }
          )
          .modifier(
            LexiconCardDragModifier(
              id: info.id,
              contentType: LexiconCardDragModifier.uninstalledType,
              isEnabled: !isImporting
            ) { draggedId in
              reorderUninstalledCard(draggedId: draggedId, targetId: info.id)
            }
          )
        }
      }
    }
    .padding(.top, 4)
  }

  func reorderInstalledCard(draggedId: UUID, targetId: UUID) {
    guard !isImporting, draggedId != targetId,
          let fromIndex = sources.firstIndex(where: { $0.id == draggedId }),
          let toIndex = sources.firstIndex(where: { $0.id == targetId }) else {
      return
    }
    withAnimation(LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion)) {
      sources.move(
        fromOffsets: IndexSet(integer: fromIndex),
        toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex
      )
    }
    repository.reorderLexiconSources(sources)
  }

  func reorderUninstalledCard(draggedId: UUID, targetId: UUID) {
    var orderedIds = uninstalledBuiltins.map(\.id.uuidString)
    guard !isImporting, draggedId != targetId,
          let fromIndex = orderedIds.firstIndex(of: draggedId.uuidString),
          let toIndex = orderedIds.firstIndex(of: targetId.uuidString) else {
      return
    }
    withAnimation(LearningMotion.resolve(LearningMotion.hover, reduceMotion: reduceMotion)) {
      orderedIds.move(
        fromOffsets: IndexSet(integer: fromIndex),
        toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex
      )
      uninstalledLexiconOrder = orderedIds
    }
  }

}
